package com.wavebox.config;

import com.wavebox.service.ConnectionLogService;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.core.Ordered;
import org.springframework.core.annotation.Order;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;

/**
 * Bắt mọi request tới backend để GUI host hiển thị log kết nối từ app.
 *
 * <p>Filter chạy sau {@code JwtAuthFilter} nên {@code SecurityContext} đã có
 * sẵn danh tính người dùng khi request đi qua. Thời gian xử lý được đo bằng
 * nanoTime và ghi kèm vào log để thấy ngay request nào bị chậm.
 *
 * <p>{@code ConnectionLogService} được lấy qua {@link ObjectProvider} để
 * filter vẫn khởi tạo được trong các test slice {@code @WebMvcTest} (nơi không
 * có bean service). Khi thiếu service, filter bỏ qua việc ghi log.
 */
@Component
@Order(Ordered.LOWEST_PRECEDENCE - 10)
public class ConnectionLoggingFilter extends OncePerRequestFilter {

    private final ObjectProvider<ConnectionLogService> connectionLogProvider;

    public ConnectionLoggingFilter(ObjectProvider<ConnectionLogService> connectionLogProvider) {
        this.connectionLogProvider = connectionLogProvider;
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response,
                                    FilterChain chain) throws ServletException, IOException {
        long start = System.nanoTime();
        try {
            chain.doFilter(request, response);
        } finally {
            ConnectionLogService connectionLog = connectionLogProvider.getIfAvailable();
            if (connectionLog == null) return;

            long ms = (System.nanoTime() - start) / 1_000_000;
            Authentication auth = SecurityContextHolder.getContext().getAuthentication();
            String email = null;
            if (auth != null && auth.isAuthenticated() && auth.getName() != null
                    && !"anonymousUser".equals(auth.getName())) {
                email = auth.getName();
            }
            connectionLog.record(request, response.getStatus(), email, ms + "ms");
        }
    }
}
