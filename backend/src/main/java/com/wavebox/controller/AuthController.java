package com.wavebox.controller;

import com.wavebox.model.Role;
import com.wavebox.model.User;
import com.wavebox.repository.UserRepository;
import com.wavebox.security.JwtUtils;
import jakarta.annotation.PostConstruct;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.ResponseEntity;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.web.bind.annotation.*;

import java.util.HashMap;
import java.util.Map;
import java.util.UUID;

@RestController
@RequestMapping("/api")
@CrossOrigin(origins = "*")
public class AuthController {

    @Autowired
    private UserRepository userRepository;

    @Autowired
    private PasswordEncoder passwordEncoder;

    @Autowired
    private JwtUtils jwtUtils;

    @PostConstruct
    public void seedInitialUsers() {
        if (!userRepository.existsByEmail("admin@wavebox.com")) {
            User admin = User.builder()
                    .email("admin@wavebox.com")
                    .password(passwordEncoder.encode("admin123"))
                    .displayName("WaveBox Administrator")
                    .role(Role.ROLE_ADMIN)
                    .uuid(UUID.randomUUID().toString())
                    .build();
            userRepository.save(admin);
            System.out.println("[DB Seed] Khoi tao tai khoan Admin: admin@wavebox.com / admin123 (ROLE_ADMIN)");
        }

        if (!userRepository.existsByEmail("user@wavebox.com")) {
            User user = User.builder()
                    .email("user@wavebox.com")
                    .password(passwordEncoder.encode("user123"))
                    .displayName("Standard Listener")
                    .role(Role.ROLE_USER)
                    .uuid(UUID.randomUUID().toString())
                    .build();
            userRepository.save(user);
            System.out.println("[DB Seed] Khoi tao tai khoan User: user@wavebox.com / user123 (ROLE_USER)");
        }
    }

    @PostMapping("/auth/login")
    public ResponseEntity<?> login(@RequestBody Map<String, String> body) {
        String email = body.getOrDefault("email", "").trim().toLowerCase();
        String password = body.getOrDefault("password", "");

        User user = userRepository.findByEmail(email).orElse(null);
        if (user == null || !passwordEncoder.matches(password, user.getPassword())) {
            return ResponseEntity.status(401).body(Map.of("message", "Sai email hoặc mật khẩu"));
        }

        String roleStr = user.getRole().name().replace("ROLE_", ""); // "ADMIN" hoặc "USER"
        String token = jwtUtils.generateToken(user.getEmail(), user.getRole().name(), user.getUuid());

        Map<String, Object> response = new HashMap<>();
        response.put("token", token);
        response.put("user", Map.of(
                "email", user.getEmail(),
                "displayName", user.getDisplayName() != null ? user.getDisplayName() : user.getEmail().split("@")[0],
                "photoUrl", user.getPhotoUrl() != null ? user.getPhotoUrl() : "",
                "uuid", user.getUuid(),
                "role", roleStr
        ));

        return ResponseEntity.ok(response);
    }

    @PostMapping("/auth/register")
    public ResponseEntity<?> register(@RequestBody Map<String, String> body) {
        String email = body.getOrDefault("email", "").trim().toLowerCase();
        String password = body.getOrDefault("password", "");
        String displayName = body.getOrDefault("displayName", email.split("@")[0]);

        if (email.isBlank() || !email.contains("@")) {
            return ResponseEntity.badRequest().body(Map.of("message", "Email không hợp lệ"));
        }
        if (password.length() < 6) {
            return ResponseEntity.badRequest().body(Map.of("message", "Mật khẩu phải có ít nhất 6 ký tự"));
        }
        if (userRepository.existsByEmail(email)) {
            return ResponseEntity.status(409).body(Map.of("message", "Email đã được đăng ký"));
        }

        User newUser = User.builder()
                .email(email)
                .password(passwordEncoder.encode(password))
                .displayName(displayName)
                .role(Role.ROLE_USER)
                .uuid(UUID.randomUUID().toString())
                .build();
        userRepository.save(newUser);

        String token = jwtUtils.generateToken(newUser.getEmail(), newUser.getRole().name(), newUser.getUuid());
        return ResponseEntity.ok(Map.of(
                "token", token,
                "user", Map.of(
                        "email", newUser.getEmail(),
                        "displayName", newUser.getDisplayName(),
                        "uuid", newUser.getUuid(),
                        "role", "USER"
                )
        ));
    }

    @GetMapping("/health")
    public ResponseEntity<?> health() {
        return ResponseEntity.ok(Map.of(
                "status", "UP",
                "framework", "Java Spring Boot 3",
                "cloudStorage", "Backblaze B2 (S3-Compatible)",
                "totalUsers", userRepository.count()
        ));
    }
}
