package com.wavebox.security;

import com.wavebox.repository.UserRepository;
import io.jsonwebtoken.Claims;
import io.jsonwebtoken.JwtException;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;
import java.util.List;

@Component
public class JwtAuthFilter extends OncePerRequestFilter {
    private final JwtUtils jwt;
    private final UserRepository users;

    public JwtAuthFilter(JwtUtils jwt, UserRepository users) {
        this.jwt = jwt;
        this.users = users;
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response,
                                    FilterChain chain) throws ServletException, IOException {
        String header = request.getHeader("Authorization");
        String streamToken = request.getParameter("streamToken");
        if (header == null && streamToken != null) {
            try {
                String path = request.getServletPath();
                if (path.isEmpty()) path = request.getRequestURI();
                if (!"GET".equals(request.getMethod()) || !path.matches("/api/songs/[1-9][0-9]*/stream")) {
                    throw new IllegalArgumentException();
                }
                long songId = Long.parseLong(path.split("/")[3]);
                Claims claims = jwt.parseStreamClaims(streamToken, songId);
                var matches = users.findAllByUuid(claims.getSubject());
                if (matches.size() != 1 || matches.get(0).getRole() == null) throw new IllegalArgumentException();
                var user = matches.get(0);
                SecurityContextHolder.getContext().setAuthentication(new UsernamePasswordAuthenticationToken(
                        user.getEmail(), null, List.of(new SimpleGrantedAuthority(user.getRole().name()))));
            } catch (JwtException | IllegalArgumentException ex) {
                reject(response, 401);
                return;
            } catch (org.springframework.dao.DataAccessException ex) {
                reject(response, 503);
                return;
            }
        }
        if (header != null) {
            Claims claims;
            try {
                if (!header.startsWith("Bearer ")) {
                    throw new IllegalArgumentException();
                }
                claims = jwt.parseAccessClaims(header.substring(7).trim());
            } catch (JwtException | IllegalArgumentException ex) {
                reject(response, 401);
                return;
            }
            // Lỗi datasource không được ngụy trang thành token không hợp lệ.
            com.wavebox.model.User user;
            try {
                user = users.findByEmail(claims.getSubject()).orElse(null);
            } catch (org.springframework.dao.DataAccessException ex) {
                reject(response, 503);
                return;
            }
            if (user == null || user.getRole() == null
                    || !claims.get("uuid", String.class).equals(user.getUuid())
                    || !claims.get("role", String.class).equals(user.getRole().name())) {
                reject(response, 401);
                return;
            }
            var authentication = new UsernamePasswordAuthenticationToken(user.getEmail(), null,
                    List.of(new SimpleGrantedAuthority(user.getRole().name())));
            SecurityContextHolder.getContext().setAuthentication(authentication);
        }
        chain.doFilter(request, response);
    }

    private void reject(HttpServletResponse response, int status) throws IOException {
        SecurityContextHolder.clearContext();
        response.setStatus(status);
        response.setContentType("application/json;charset=UTF-8");
        response.getWriter().write(status == 401 ? "{\"message\":\"Thông tin xác thực không hợp lệ\"}"
                : "{\"message\":\"Dịch vụ xác thực tạm thời không khả dụng\"}");
    }
}
