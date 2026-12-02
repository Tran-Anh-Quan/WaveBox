package com.wavebox.service;

import jakarta.servlet.http.HttpServletRequest;
import org.springframework.stereotype.Service;

import java.time.Instant;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.concurrent.atomic.AtomicLong;

/**
 * Ghi nhận log kết nối từ app Flutter trên điện thoại tới máy host.
 *
 * <p>Mục đích: khi người dùng nói "app không chạy được nhạc", cần biết app có
 * thực sự gọi tới host hay không, gọi endpoint nào, từ IP nào và kết quả ra
 * sao. Log nằm trong RAM (giới hạn số dòng) nên không tốn đĩa và không cần
 * cấu hình thêm.
 *
 * <p>Chỉ ghi các endpoint mang ý nghĩa nghiệp vụ (đăng nhập, danh sách bài,
 * phát nhạc, tải file). Health check và request tĩnh bị bỏ qua để log không
 * bị nhiễu.
 */
@Service
public class ConnectionLogService {

    /** Số dòng log giữ lại trong RAM. */
    private static final int MAX_ENTRIES = 500;

    private static final DateTimeFormatter TIME_FMT =
            DateTimeFormatter.ofPattern("HH:mm:ss", Locale.ROOT).withZone(ZoneId.systemDefault());

    /** Log đầy độc lập với danh sách hiển thị, giữ nguyên thứ tự cũ. */
    private final List<Map<String, Object>> entries = new CopyOnWriteArrayList<>();

    /** Đếm số request theo từng IP, để GUI hiển thị cột "số lần". */
    private final ConcurrentHashMap<String, AtomicLong> hitsByIp = new ConcurrentHashMap<>();

    /** Số request bị từ chối (401/403/404/5xx). */
    private final AtomicLong errorCount = new AtomicLong();

    /** Số request tổng cộng. */
    private final AtomicLong totalCount = new AtomicLong();

    /** Timestamp khởi động service, dùng để tính thời gian hoạt động. */
    private final long startedAt = System.currentTimeMillis();

    /**
     * Ghi một request đã hoàn tất.
     *
     * @param request  request hiện tại (dùng để lấy IP, path, user agent)
     * @param status   HTTP status trả về
     * @param userEmail email người dùng đã xác thực, null nếu khách
     * @param note     ghi chú thêm (ví dụ "đăng nhập thành công", "token hết hạn")
     */
    public void record(HttpServletRequest request, int status, String userEmail, String note) {
        try {
            String path = request.getRequestURI();
            if (!isInteresting(path)) return;

            String ip = clientIp(request);
            long now = System.currentTimeMillis();
            totalCount.incrementAndGet();
            if (status >= 400) errorCount.incrementAndGet();
            hitsByIp.computeIfAbsent(ip, k -> new AtomicLong()).incrementAndGet();

            Map<String, Object> item = new java.util.LinkedHashMap<>();
            item.put("time", TIME_FMT.format(Instant.ofEpochMilli(now)));
            item.put("ts", now);
            item.put("ip", ip);
            item.put("method", request.getMethod());
            item.put("path", path);
            item.put("status", status);
            item.put("user", userEmail == null ? "-" : userEmail);
            item.put("device", describeDevice(request.getHeader("User-Agent")));
            item.put("note", note == null ? "" : note);

            entries.add(item);
            // Giữ đúng MAX_ENTRIES dòng mới nhất.
            while (entries.size() > MAX_ENTRIES) {
                entries.remove(0);
            }
        } catch (RuntimeException e) {
            // Log lỗi không được làm hỏng luồng request chính.
        }
    }

    /**
     * Lấy log mới nhất, kèm thống kê tổng quan.
     */
    public Map<String, Object> snapshot(int limit) {
        int n = Math.max(1, Math.min(limit, MAX_ENTRIES));
        List<Map<String, Object>> list;
        synchronized (entries) {
            int from = Math.max(0, entries.size() - n);
            list = new ArrayList<>(entries.subList(from, entries.size()));
        }
        Collections.reverse(list);

        List<Map<String, Object>> ipStats = new ArrayList<>();
        for (Map.Entry<String, AtomicLong> e : hitsByIp.entrySet()) {
            Map<String, Object> m = new java.util.LinkedHashMap<>();
            m.put("ip", e.getKey());
            m.put("hits", e.getValue().get());
            ipStats.add(m);
        }
        ipStats.sort((a, b) -> Long.compare((Long) b.get("hits"), (Long) a.get("hits")));

        Map<String, Object> out = new java.util.LinkedHashMap<>();
        out.put("entries", list);
        out.put("total", totalCount.get());
        out.put("errors", errorCount.get());
        out.put("clients", ipStats);
        out.put("uptimeMs", System.currentTimeMillis() - startedAt);
        return out;
    }

    /** Xoá toàn bộ log đã ghi. */
    public void clear() {
        entries.clear();
        hitsByIp.clear();
        errorCount.set(0);
        totalCount.set(0);
    }

    /**
     * Chỉ ghi các endpoint có ý nghĩa nghiệp vụ để log khỏi nhiễu bởi
     * health check, OPTIONS preflight hay request tĩnh.
     */
    private boolean isInteresting(String path) {
        if (path == null) return false;
        if (path.startsWith("/api/health")) return false;
        if (path.startsWith("/api/admin/connections")) return false;
        return path.startsWith("/api/");
    }

    /**
     * Lấy IP thật của client. Khi đi qua Tailscale hoặc reverse proxy,
     * {@code X-Forwarded-For} giữ IP gốc.
     */
    private String clientIp(HttpServletRequest request) {
        String fwd = request.getHeader("X-Forwarded-For");
        if (fwd != null && !fwd.isBlank()) {
            return fwd.split(",")[0].trim();
        }
        String real = request.getHeader("X-Real-IP");
        if (real != null && !real.isBlank()) return real.trim();
        return request.getRemoteAddr();
    }

    /**
     * Rút gọn User-Agent thành mô tả dễ đọc: dòng điện thoại, trình duyệt...
     */
    private String describeDevice(String ua) {
        if (ua == null || ua.isBlank()) return "unknown";
        String s = ua.toLowerCase(Locale.ROOT);
        if (s.contains("okhttp")) return "Flutter app (OkHttp)";
        if (s.contains("dart")) return "Flutter app";
        if (s.contains("android")) return "Android";
        if (s.contains("iphone") || s.contains("ipad")) return "iOS";
        if (s.contains("windows")) return "Windows";
        if (s.contains("chrome")) return "Chrome";
        if (s.contains("safari")) return "Safari";
        if (s.contains("firefox")) return "Firefox";
        return ua.length() > 40 ? ua.substring(0, 40) + "..." : ua;
    }
}
