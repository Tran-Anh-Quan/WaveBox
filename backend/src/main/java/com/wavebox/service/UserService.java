package com.wavebox.service;

import com.wavebox.dto.UserResponse;
import com.wavebox.model.Role;
import com.wavebox.model.User;
import com.wavebox.repository.UserRepository;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.Locale;
import java.util.Optional;

@Service
@Transactional(readOnly = true)
public class UserService {
    private final UserRepository users;
    private final PasswordEncoder passwords;

    public UserService(UserRepository users, PasswordEncoder passwords) {
        this.users = users;
        this.passwords = passwords;
    }

    @Transactional
    public User createUser(String email, String rawPassword, String displayName) {
        String normalizedEmail = normalizeEmail(email);
        if (!normalizedEmail.contains("@") || normalizedEmail.length() > 255) {
            throw new IllegalArgumentException("Email không hợp lệ");
        }
        // BCrypt chỉ xử lý tối đa 72 byte; không chấp nhận việc cắt mật khẩu âm thầm.
        if (rawPassword == null || rawPassword.length() < 6
                || rawPassword.getBytes(java.nio.charset.StandardCharsets.UTF_8).length > 72) {
            throw new IllegalArgumentException("Mật khẩu phải có ít nhất 6 ký tự và tối đa 72 byte UTF-8");
        }
        if (displayName != null && displayName.length() > 255) {
            throw new IllegalArgumentException("Tên hiển thị tối đa 255 ký tự");
        }
        User user = User.builder()
                .email(normalizedEmail)
                .password(passwords.encode(rawPassword))
                .displayName(displayName)
                .role(Role.ROLE_USER)
                .build();
        return users.save(user);
    }

    public Optional<User> findByEmail(String email) {
        return users.findByEmail(normalizeEmail(email));
    }

    @Transactional
    public UserResponse updateProfile(String principalEmail, com.wavebox.dto.ProfileRequest request) {
        User user = findByEmail(principalEmail).orElseThrow(() ->
                new org.springframework.security.authentication.BadCredentialsException("Tài khoản không hợp lệ"));
        if (request.displayName() != null) {
            user.setDisplayName(request.displayName());
        }
        if (request.photoUrl() != null) {
            user.setPhotoUrl(request.photoUrl());
        }
        return toResponse(users.save(user));
    }

    public UserResponse toResponse(User user) {
        return new UserResponse(user.getEmail(), user.getDisplayName(), user.getPhotoUrl(),
                user.getUuid(), user.getRole().name().replace("ROLE_", ""));
    }

    private String normalizeEmail(String email) {
        if (email == null || email.isBlank()) {
            throw new IllegalArgumentException("Email không được để trống");
        }
        return email.trim().toLowerCase(Locale.ROOT);
    }
}
