package com.wavebox.security;

import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;
import java.nio.charset.StandardCharsets;
import java.util.Date;
import java.util.UUID;
import static org.assertj.core.api.Assertions.*;

class JwtUtilsTest {
    private final String secret = UUID.randomUUID().toString() + UUID.randomUUID();

    private JwtUtils jwt() {
        JwtUtils jwt = new JwtUtils();
        ReflectionTestUtils.setField(jwt, "jwtSecret", secret);
        ReflectionTestUtils.setField(jwt, "jwtExpirationMs", 86400000L);
        jwt.verifyConfiguration();
        return jwt;
    }

    private String signed(String type, String role, long expires, String key) {
        return Jwts.builder().subject("user@example.test").claim("uuid", "public-id")
                .claim("role", role).claim("typ", type).issuedAt(new Date())
                .expiration(new Date(expires)).signWith(Keys.hmacShaKeyFor(key.getBytes(StandardCharsets.UTF_8)))
                .compact();
    }

    @Test void accessRoundTrip() {
        JwtUtils jwt = jwt();
        String token = jwt.generateToken("user@example.test", "ROLE_USER", "public-id");
        assertThat(jwt.validateToken(token)).isTrue();
        assertThat(jwt.parseAccessClaims(token).get("typ")).isEqualTo("access");
        assertThat(jwt.getEmailFromToken(token)).isEqualTo("user@example.test");
        assertThat(jwt.getRoleFromToken(token)).isEqualTo("ROLE_USER");
    }

    @Test void rejectsWrongSignatureExpiryTypeAndRole() {
        JwtUtils jwt = jwt();
        long future = System.currentTimeMillis() + 60000;
        assertThat(jwt.validateToken(signed("access", "ROLE_USER", future, secret + "other"))).isFalse();
        assertThat(jwt.validateToken(signed("access", "ROLE_USER", System.currentTimeMillis() - 60000, secret))).isFalse();
        for (String type : new String[]{"refresh", "stream", "", null}) {
            assertThat(jwt.validateToken(signed(type, "ROLE_USER", future, secret))).isFalse();
        }
        for (String role : new String[]{"SUPER_ADMIN", "", null}) {
            assertThat(jwt.validateToken(signed("access", role, future, secret))).isFalse();
        }
        assertThat(jwt.validateToken("malformed")).isFalse();
    }

    @Test void rejectsMissingExpirationAndIdentity() {
        String token = Jwts.builder().subject("user@example.test").claim("typ", "access")
                .claim("role", "ROLE_USER").signWith(Keys.hmacShaKeyFor(secret.getBytes(StandardCharsets.UTF_8))).compact();
        assertThat(jwt().validateToken(token)).isFalse();
    }

    @Test void streamTokenTtlAndExpiry() {
        JwtUtils jwt = jwt();
        String token = jwt.generateStreamToken("public-id", 7);
        var claims = jwt.parseStreamClaims(token, 7);
        assertThat(claims.getExpiration().getTime() - claims.getIssuedAt().getTime()).isEqualTo(300000);
        assertThat(jwt.validateToken(token)).isFalse();
        assertThatThrownBy(() -> jwt.parseStreamClaims(token, 8)).isInstanceOf(io.jsonwebtoken.JwtException.class);
        String expired = Jwts.builder().subject("public-id").claim("typ", "stream").claim("songId", 7)
                .issuedAt(new Date(System.currentTimeMillis() - 400000))
                .expiration(new Date(System.currentTimeMillis() - 100000))
                .signWith(Keys.hmacShaKeyFor(secret.getBytes(StandardCharsets.UTF_8))).compact();
        assertThatThrownBy(() -> jwt.parseStreamClaims(expired, 7)).isInstanceOf(io.jsonwebtoken.ExpiredJwtException.class);
    }

    @Test void weakKeyFailsConfiguration() {
        JwtUtils jwt = jwt();
        ReflectionTestUtils.setField(jwt, "jwtSecret", "short");
        assertThatThrownBy(jwt::verifyConfiguration).isInstanceOf(io.jsonwebtoken.security.WeakKeyException.class);
    }
}
