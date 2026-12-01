package com.wavebox.service;

import com.wavebox.model.Role;
import com.wavebox.model.User;
import com.wavebox.repository.UserRepository;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

import java.nio.charset.StandardCharsets;
import java.util.Locale;

@Component
public class AdminBootstrap implements ApplicationRunner {
    private final UserRepository users;
    private final PasswordEncoder encoder;
    private final boolean enabled;
    private final String email;
    private final String password;
    private static final org.slf4j.Logger log = org.slf4j.LoggerFactory.getLogger(AdminBootstrap.class);

    public AdminBootstrap(UserRepository users, PasswordEncoder encoder,
            @Value("${ADMIN_BOOTSTRAP_ENABLED:false}") boolean enabled,
            @Value("${ADMIN_BOOTSTRAP_EMAIL:}") String email,
            @Value("${ADMIN_BOOTSTRAP_PASSWORD:}") String password) {
        this.users = users;
        this.encoder = encoder;
        this.enabled = enabled;
        this.email = email;
        this.password = password;
    }

    @Override
    @Transactional
    public void run(ApplicationArguments args) {
        if (!enabled) return;
        if (password == null || password.isBlank() || password.length() < 6
                || password.getBytes(StandardCharsets.UTF_8).length > 72) {
            throw new IllegalStateException("ADMIN_BOOTSTRAP_PASSWORD bắt buộc, tối thiểu 6 ký tự, tối đa 72 byte UTF-8");
        }
        String normalized = email == null ? "" : email.trim().toLowerCase(Locale.ROOT);
        if (normalized.length() > 255 || !normalized.matches("[^\\s@]+@[^\\s@]+\\.[^\\s@]+")) {
            throw new IllegalStateException("ADMIN_BOOTSTRAP_EMAIL không hợp lệ");
        }
        // PostgreSQL transaction advisory lock: tuần tự hóa bootstrap giữa các instance.
        // Không tạo bảng/migration và không thay role của tài khoản hiện hữu.
        usersBootstrapLock();
        if (users.existsByRole(Role.ROLE_ADMIN)) {
            log.info("Đã có Admin; bỏ qua bootstrap");
            return;
        }
        if (users.existsByEmail(normalized)) {
            throw new IllegalStateException("Email bootstrap đã tồn tại; không tự nâng quyền");
        }
        users.saveAndFlush(User.builder().email(normalized).password(encoder.encode(password))
                .displayName("WaveBox Administrator").role(Role.ROLE_ADMIN).build());
        log.info("Đã tạo Admin; đặt ADMIN_BOOTSTRAP_ENABLED=false ở lần triển khai kế tiếp");
    }

    @jakarta.persistence.PersistenceContext
    private jakarta.persistence.EntityManager entityManager;

    private void usersBootstrapLock() {
        entityManager.createNativeQuery("SELECT 1 FROM pg_advisory_xact_lock(87130291)").getSingleResult();
    }
}
