package com.wavebox.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.wavebox.model.Role;
import com.wavebox.model.User;
import com.wavebox.repository.UserRepository;
import org.junit.jupiter.api.Test;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;

import static org.assertj.core.api.Assertions.*;
import static org.mockito.Mockito.*;

class UserServiceTest {
    private final UserRepository repository = mock(UserRepository.class);
    private final BCryptPasswordEncoder encoder = new BCryptPasswordEncoder();
    private final UserService service = new UserService(repository, encoder);

    @Test
    void createsNormalizedUserWithBcryptAndPublicDto() throws Exception {
        when(repository.save(any(User.class))).thenAnswer(call -> call.getArgument(0));
        String rawPassword = java.util.UUID.randomUUID().toString();
        User user = service.createUser(" Listener@Example.test ", rawPassword, "Người nghe");
        assertThat(user.getEmail()).isEqualTo("listener@example.test");
        assertThat(user.getRole()).isEqualTo(Role.ROLE_USER);
        assertThat(user.getUuid()).isNotBlank();
        assertThat(user.getPassword()).isNotEqualTo(rawPassword);
        assertThat(encoder.matches(rawPassword, user.getPassword())).isTrue();
        assertThat(encoder.matches(rawPassword + "x", user.getPassword())).isFalse();
        var json = new ObjectMapper().valueToTree(service.toResponse(user));
        assertThat(json.has("password")).isFalse();
        assertThat(json.get("role").asText()).isEqualTo("USER");
    }

    @Test
    void invalidInputDoesNotWrite() {
        assertThatThrownBy(() -> service.createUser("bad", "short", "Name"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> service.createUser("a@example.test", "a".repeat(73), "Name"))
                .isInstanceOf(IllegalArgumentException.class);
        verifyNoInteractions(repository);
    }

    @Test
    void normalizesLookup() {
        service.findByEmail(" A@Example.test ");
        verify(repository).findByEmail("a@example.test");
    }
}
