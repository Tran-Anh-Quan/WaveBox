package com.wavebox.security;

import com.wavebox.config.SecurityConfig;
import com.wavebox.controller.*;
import com.wavebox.model.*;
import com.wavebox.repository.*;
import com.wavebox.service.*;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.WebMvcTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.context.annotation.Import;
import org.springframework.http.MediaType;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.web.servlet.MockMvc;
import java.util.Optional;
import java.util.UUID;
import static org.mockito.Mockito.*;
import static org.assertj.core.api.Assertions.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@WebMvcTest(controllers = {AuthController.class, AdminSongController.class},
        excludeAutoConfiguration = org.springframework.boot.autoconfigure.security.servlet.UserDetailsServiceAutoConfiguration.class)
@Import({SecurityConfig.class, JwtAuthFilter.class, JwtUtils.class, UserService.class})
class AuthSecurityTest {
    @Autowired MockMvc mvc;
    @Autowired JwtUtils jwt;
    @Autowired PasswordEncoder encoder;
    @MockBean UserRepository users;
    @MockBean SongRepository songs;
    @MockBean Id3MetadataService metadata;
    @MockBean BackblazeB2Service storage;
    @MockBean AudioTranscodeService audioTranscode;
    private User user;
    private final String password = UUID.randomUUID().toString();
    @DynamicPropertySource static void properties(DynamicPropertyRegistry registry) {
        String secret = UUID.randomUUID().toString() + UUID.randomUUID();
        registry.add("security.jwt.secret", () -> secret);
    }
    @BeforeEach void setup() {
        user = User.builder().id(1L).email("user@example.test").uuid("public-user")
                .password(encoder.encode(password)).displayName("User").role(Role.ROLE_USER).build();
        when(users.findByEmail(user.getEmail())).thenReturn(Optional.of(user));
        when(users.save(any(User.class))).thenAnswer(call -> call.getArgument(0));
    }
    private String token() { return jwt.generateToken(user.getEmail(), user.getRole().name(), user.getUuid()); }

    @Test void registerIgnoresRoleAndKeepsResponse() throws Exception {
        mvc.perform(post("/api/auth/register").contentType(MediaType.APPLICATION_JSON)
                .content("{\"email\":\"new@example.test\",\"password\":\"" + password + "\",\"role\":\"ADMIN\"}"))
                .andExpect(status().isOk()).andExpect(jsonPath("$.token").isString())
                .andExpect(jsonPath("$.user.role").value("USER"))
                .andExpect(jsonPath("$.user.password").doesNotExist());
        var capture = org.mockito.ArgumentCaptor.forClass(User.class);
        verify(users).save(capture.capture());
        assertThat(capture.getValue().getRole()).isEqualTo(Role.ROLE_USER);
        assertThat(encoder.matches(password, capture.getValue().getPassword())).isTrue();
    }
    @Test void duplicateAndShortPassword() throws Exception {
        when(users.existsByEmail("new@example.test")).thenReturn(true);
        mvc.perform(post("/api/auth/register").contentType(MediaType.APPLICATION_JSON)
                .content("{\"email\":\"new@example.test\",\"password\":\"" + password + "\"}"))
                .andExpect(status().isConflict());
        mvc.perform(post("/api/auth/register").contentType(MediaType.APPLICATION_JSON)
                .content("{\"email\":\"new@example.test\",\"password\":\"abc\"}"))
                .andExpect(status().isBadRequest());
    }
    @Test void loginSuccessAndGenericFailure() throws Exception {
        mvc.perform(post("/api/auth/login").contentType(MediaType.APPLICATION_JSON)
                .content("{\"email\":\"user@example.test\",\"password\":\"" + password + "\"}"))
                .andExpect(status().isOk()).andExpect(jsonPath("$.user.uuid").value("public-user"));
        for (String email : new String[]{"user@example.test", "missing@example.test"}) {
            mvc.perform(post("/api/auth/login").contentType(MediaType.APPLICATION_JSON)
                    .content("{\"email\":\"" + email + "\",\"password\":\"wrong-password\"}"))
                    .andExpect(status().isUnauthorized())
                    .andExpect(jsonPath("$.message").value("Sai email hoặc mật khẩu"));
        }
    }
    @Test void meRequiresTokenAndReturnsOwner() throws Exception {
        mvc.perform(get("/api/auth/me")).andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.message").isNotEmpty());
        mvc.perform(get("/api/auth/me").header("Authorization", "Bearer " + token()))
                .andExpect(status().isOk()).andExpect(jsonPath("$.uuid").value("public-user"));
    }
    @Test void profileCannotAssignIdentityOrRole() throws Exception {
        mvc.perform(put("/api/auth/profile").header("Authorization", "Bearer " + token())
                .contentType(MediaType.APPLICATION_JSON).content("{\"displayName\":\"Updated\",\"role\":\"ADMIN\",\"email\":\"other@example.test\",\"uuid\":\"other\"}"))
                .andExpect(status().isOk()).andExpect(jsonPath("$.displayName").value("Updated"))
                .andExpect(jsonPath("$.role").value("USER"));
        assertThat(user.getEmail()).isEqualTo("user@example.test");
        assertThat(user.getUuid()).isEqualTo("public-user");
        verify(users, never()).findByEmail("other@example.test");
    }
    @Test void uploadSecurityMatrixWithoutCallingStorage() throws Exception {
        var file = new MockMultipartFile("file", "empty.mp3", "audio/mpeg", new byte[0]);
        mvc.perform(multipart("/api/admin/songs/upload").file(file)).andExpect(status().isUnauthorized());
        mvc.perform(multipart("/api/admin/songs/upload").file(file).header("Authorization", "Bearer " + token()))
                .andExpect(status().isForbidden());
        user.setRole(Role.ROLE_ADMIN);
        mvc.perform(multipart("/api/admin/songs/upload").file(file).header("Authorization", "Bearer " + token()))
                .andExpect(status().isBadRequest()); // Đã qua security, controller từ chối file rỗng.
        verifyNoInteractions(storage);
    }
    @Test void signedWrongTypeSignatureExpiryAndRoleReturn401() throws Exception {
        org.springframework.test.util.ReflectionTestUtils.setField(jwt, "jwtExpirationMs", -60000L);
        String expired = token();
        org.springframework.test.util.ReflectionTestUtils.setField(jwt, "jwtExpirationMs", 86400000L);
        var key = io.jsonwebtoken.security.Keys.hmacShaKeyFor(
                ((String) org.springframework.test.util.ReflectionTestUtils.getField(jwt, "jwtSecret"))
                        .getBytes(java.nio.charset.StandardCharsets.UTF_8));
        var other = io.jsonwebtoken.security.Keys.hmacShaKeyFor((UUID.randomUUID().toString() + UUID.randomUUID())
                .getBytes(java.nio.charset.StandardCharsets.UTF_8));
        for (String type : new String[]{"refresh", "stream", "access"}) {
            String signed = io.jsonwebtoken.Jwts.builder().subject(user.getEmail()).claim("uuid", user.getUuid())
                    .claim("role", type.equals("access") ? "SUPER_ADMIN" : "ROLE_USER").claim("typ", type)
                    .issuedAt(new java.util.Date()).expiration(new java.util.Date(System.currentTimeMillis() + 60000))
                    .signWith(key).compact();
            mvc.perform(get("/api/auth/me").header("Authorization", "Bearer " + signed))
                    .andExpect(status().isUnauthorized());
        }
        String wrongSignature = io.jsonwebtoken.Jwts.builder().subject(user.getEmail()).claim("uuid", user.getUuid())
                .claim("role", "ROLE_USER").claim("typ", "access").issuedAt(new java.util.Date())
                .expiration(new java.util.Date(System.currentTimeMillis() + 60000)).signWith(other).compact();
        for (String rejected : new String[]{expired, wrongSignature}) {
            mvc.perform(get("/api/auth/me").header("Authorization", "Bearer " + rejected))
                    .andExpect(status().isUnauthorized());
        }
    }

    @Test void streamTokensAreScopedAndLegacyFilesClosed() throws Exception {
        when(users.findAllByUuid(user.getUuid())).thenReturn(java.util.List.of(user));
        String stream = jwt.generateStreamToken(user.getUuid(), 1);
        // Route chưa import MediaController ở MVC slice này; auth hợp lệ đi tới404, không401.
        mvc.perform(get("/api/songs/1/stream").param("streamToken", stream)).andExpect(status().isNotFound());
        mvc.perform(get("/api/songs/2/stream").param("streamToken", stream)).andExpect(status().isUnauthorized());
        mvc.perform(get("/api/songs/1/download").param("streamToken", stream)).andExpect(status().isUnauthorized());
        mvc.perform(get("/api/auth/me").param("streamToken", stream)).andExpect(status().isUnauthorized());
        mvc.perform(get("/api/songs/1/stream")).andExpect(status().isUnauthorized());
        mvc.perform(get("/api/files/songs/test.mp3").header("Authorization", "Bearer " + token()))
                .andExpect(status().isForbidden());
    }

    @Test void anonymousSyncIsRejected() throws Exception {
        mvc.perform(post("/api/sync").contentType("application/json").content("{\"operations\":[]}"))
                .andExpect(status().isUnauthorized());
    }

    @Test void invalidTokenIdentityAndRoleAreRejected() throws Exception {
        String token = token();
        mvc.perform(get("/api/auth/me").header("Authorization", "Bearer malformed"))
                .andExpect(status().isUnauthorized());
        user.setRole(Role.ROLE_ADMIN);
        mvc.perform(get("/api/auth/me").header("Authorization", "Bearer " + token))
                .andExpect(status().isUnauthorized());
        user.setRole(Role.ROLE_USER);
        user.setUuid("changed");
        mvc.perform(get("/api/auth/me").header("Authorization", "Bearer " + token))
                .andExpect(status().isUnauthorized());
        when(users.findByEmail(user.getEmail())).thenReturn(Optional.empty());
        mvc.perform(get("/api/auth/me").header("Authorization", "Bearer " + token))
                .andExpect(status().isUnauthorized());
    }
}
