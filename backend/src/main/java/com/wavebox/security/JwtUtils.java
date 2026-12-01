package com.wavebox.security;

import io.jsonwebtoken.Claims;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

import javax.crypto.SecretKey;
import java.nio.charset.StandardCharsets;
import java.util.Date;

@Component
public class JwtUtils {

    @Value("${security.jwt.secret}")
    private String jwtSecret;

    @Value("${security.jwt.expiration-ms:86400000}")
    private long jwtExpirationMs;

    @jakarta.annotation.PostConstruct
    void verifyConfiguration() {
        getSigningKey();
        if (jwtExpirationMs <= 0) {
            throw new IllegalStateException("JWT expiration phải là số dương");
        }
    }

    private SecretKey getSigningKey() {
        return Keys.hmacShaKeyFor(jwtSecret.getBytes(StandardCharsets.UTF_8));
    }

    public String generateToken(String email, String role, String uuid) {
        return Jwts.builder()
                .subject(email)
                .claim("typ", "access")
                .claim("role", role)
                .claim("uuid", uuid)
                .issuedAt(new Date())
                .expiration(new Date(System.currentTimeMillis() + jwtExpirationMs))
                .signWith(getSigningKey())
                .compact();
    }

    public String getEmailFromToken(String token) {
        return getClaims(token).getSubject();
    }

    public String getRoleFromToken(String token) {
        Object role = getClaims(token).get("role");
        return role != null ? role.toString() : null;
    }

    public boolean validateToken(String token) {
        try {
            parseAccessClaims(token);
            return true;
        } catch (Exception e) {
            return false;
        }
    }

    public String generateStreamToken(String uuid, long songId) {
        long now = System.currentTimeMillis();
        return Jwts.builder().subject(uuid).claim("typ", "stream").claim("songId", songId)
                .issuedAt(new Date(now)).expiration(new Date(now + 300000L))
                .signWith(getSigningKey()).compact();
    }

    public Claims parseStreamClaims(String token, long songId) {
        Claims claims = getClaims(token);
        Number id = claims.get("songId", Number.class);
        if (!"stream".equals(claims.get("typ", String.class)) || id == null || id.longValue() != songId
                || claims.getSubject() == null || claims.getSubject().isBlank()
                || claims.getExpiration() == null || claims.getIssuedAt() == null
                || claims.getExpiration().getTime() - claims.getIssuedAt().getTime() > 300000L) {
            throw new io.jsonwebtoken.MalformedJwtException("Stream token không hợp lệ");
        }
        return claims;
    }

    public Claims parseAccessClaims(String token) {
        Claims claims = getClaims(token);
        String role = claims.get("role", String.class);
        String uuid = claims.get("uuid", String.class);
        if (!"access".equals(claims.get("typ", String.class))
                || claims.getExpiration() == null || claims.getIssuedAt() == null
                || claims.getSubject() == null || claims.getSubject().isBlank()
                || uuid == null || uuid.isBlank()
                || !("ROLE_USER".equals(role) || "ROLE_ADMIN".equals(role))) {
            throw new io.jsonwebtoken.MalformedJwtException("Access token không hợp lệ");
        }
        return claims;
    }

    private Claims getClaims(String token) {
        return Jwts.parser()
                .verifyWith(getSigningKey())
                .build()
                .parseSignedClaims(token)
                .getPayload();
    }
}
