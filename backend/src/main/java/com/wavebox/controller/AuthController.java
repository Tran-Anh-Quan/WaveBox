package com.wavebox.controller;

import com.wavebox.dto.*;
import com.wavebox.model.User;
import com.wavebox.repository.UserRepository;
import com.wavebox.security.JwtUtils;
import com.wavebox.service.UserService;
import jakarta.validation.Valid;
import org.springframework.http.ResponseEntity;
import org.springframework.security.authentication.BadCredentialsException;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.web.bind.annotation.*;

import java.security.Principal;
import java.util.Map;

@RestController
@RequestMapping("/api")
@CrossOrigin(origins = "*")
public class AuthController {
    private final UserRepository userRepository;
    private final UserService users;
    private final PasswordEncoder passwords;
    private final JwtUtils jwt;

    public AuthController(UserRepository userRepository, UserService users,
                          PasswordEncoder passwords, JwtUtils jwt) {
        this.userRepository = userRepository;
        this.users = users;
        this.passwords = passwords;
        this.jwt = jwt;
    }

    @PostMapping("/auth/login")
    public ResponseEntity<AuthResponse> login(@Valid @RequestBody LoginRequest request) {
        User user = users.findByEmail(request.email()).orElseThrow(this::badCredentials);
        if (request.password().getBytes(java.nio.charset.StandardCharsets.UTF_8).length > 72
                || !passwords.matches(request.password(), user.getPassword())) {
            throw badCredentials();
        }
        return ResponseEntity.ok(authResponse(user));
    }

    @PostMapping("/auth/register")
    public ResponseEntity<?> register(@Valid @RequestBody RegisterRequest request) {
        if (userRepository.existsByEmail(request.email())) {
            return ResponseEntity.status(409).body(Map.of("message", "Email đã được đăng ký"));
        }
        String name = request.displayName() != null ? request.displayName() : request.email().split("@")[0];
        User user = users.createUser(request.email(), request.password(), name);
        return ResponseEntity.ok(authResponse(user));
    }

    @GetMapping("/auth/me")
    public UserResponse me(Principal principal) {
        return users.toResponse(users.findByEmail(principal.getName()).orElseThrow(this::badCredentials));
    }

    @PutMapping("/auth/profile")
    public UserResponse profile(Principal principal, @Valid @RequestBody ProfileRequest request) {
        return users.updateProfile(principal.getName(), request);
    }

    private AuthResponse authResponse(User user) {
        UserResponse dto = users.toResponse(user);
        // Giữ fallback của login hiện hữu và role USER/ADMIN trên wire.
        dto = new UserResponse(dto.email(), dto.displayName() == null ? dto.email().split("@")[0] : dto.displayName(),
                dto.photoUrl() == null ? "" : dto.photoUrl(), dto.uuid(), dto.role());
        return new AuthResponse(jwt.generateToken(user.getEmail(), user.getRole().name(), user.getUuid()), dto);
    }

    private BadCredentialsException badCredentials() {
        return new BadCredentialsException("Sai email hoặc mật khẩu");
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
