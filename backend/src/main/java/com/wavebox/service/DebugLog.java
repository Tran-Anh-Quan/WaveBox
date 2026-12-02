package com.wavebox.service;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.nio.file.StandardOpenOption;
import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * Tiện ích ghi log debug NDJSON (chỉ dùng trong quá trình debug).
 *
 * <p>Ghi thẳng ra file trên đĩa của máy host vì backend chạy cùng máy với
 * GUI quản lý. File nằm ở {@code .cursor/debug-<sessionId>.log} và mỗi dòng
 * là một JSON object (NDJSON) theo chuẩn của debug session.
 *
 * <p>Không bao giờ được để lỗi logging làm hỏng luồng chính: mọi exception
 * đều bị nuốt.
 */
public final class DebugLog {

    private DebugLog() {}

    /** Session id của debug session hiện tại. */
    public static final String SESSION_ID = "0e453f";

    /** Đường dẫn file log tương đối tới thư mục gốc của project. */
    private static final String LOG_RELATIVE_PATH = ".cursor/debug-" + SESSION_ID + ".log";

    /**
     * Ghi một dòng NDJSON.
     *
     * @param hypothesisId mã giả thuyết mà log này kiểm chứng
     * @param location     vị trí trong mã nguồn
     * @param message      mô tả ngắn
     * @param data         dữ liệu bổ sung (không chứa bí mật)
     */
    public static void write(String hypothesisId, String location, String message, Map<String, String> data) {
        try {
            Path logPath = resolveLogPath();
            Path parent = logPath.getParent();
            if (parent != null) Files.createDirectories(parent);

            Map<String, Object> payload = new LinkedHashMap<>();
            payload.put("sessionId", SESSION_ID);
            payload.put("runId", "run1");
            payload.put("hypothesisId", hypothesisId);
            payload.put("location", location);
            payload.put("message", message);
            payload.put("data", data == null ? Map.of() : data);
            payload.put("timestamp", Instant.now().toEpochMilli());
            payload.put("id", "log_" + System.currentTimeMillis() + "_" + Math.abs(hypothesisId.hashCode()));

            String json = toJson(payload);
            Files.writeString(
                    logPath,
                    json + "\n",
                    StandardCharsets.UTF_8,
                    StandardOpenOption.CREATE,
                    StandardOpenOption.APPEND);
        } catch (IOException | RuntimeException e) {
            // Không để lỗi logging làm hỏng app.
        }
    }

    /** Tìm thư mục gốc project (nơi chứa `backend/` và `host_admin/`). */
    private static Path resolveLogPath() {
        Path cur = Paths.get("").toAbsolutePath();
        for (int i = 0; i < 6 && cur != null; i++) {
            Path candidate = cur.resolve(LOG_RELATIVE_PATH);
            if (Files.exists(candidate.getParent()) || Files.exists(cur.resolve("backend"))) {
                return candidate;
            }
            cur = cur.getParent();
        }
        return Paths.get("").toAbsolutePath().resolve(LOG_RELATIVE_PATH);
    }

    /** Kích thước file, trả về -1 nếu lỗi. */
    public static String safeSize(Path p) {
        try {
            return String.valueOf(Files.size(p));
        } catch (IOException e) {
            return "-1";
        }
    }

    /** Chuyển Map thành JSON tối giản (đủ cho dữ liệu log dạng chuỗi/số). */
    private static String toJson(Map<String, Object> map) {
        StringBuilder sb = new StringBuilder("{");
        boolean first = true;
        for (Map.Entry<String, Object> e : map.entrySet()) {
            if (!first) sb.append(',');
            first = false;
            sb.append(quote(e.getKey())).append(':');
            Object v = e.getValue();
            if (v instanceof Map) {
                sb.append(toJson(castMap(v)));
            } else if (v instanceof String) {
                sb.append(quote((String) v));
            } else {
                sb.append(v);
            }
        }
        return sb.append('}').toString();
    }

    @SuppressWarnings("unchecked")
    private static Map<String, Object> castMap(Object o) {
        return (Map<String, Object>) o;
    }

    /** Escape chuỗi JSON. */
    private static String quote(String s) {
        StringBuilder sb = new StringBuilder("\"");
        for (int i = 0; i < s.length(); i++) {
            char c = s.charAt(i);
            switch (c) {
                case '"':  sb.append("\\\""); break;
                case '\\': sb.append("\\\\"); break;
                case '\n': sb.append("\\n"); break;
                case '\r': sb.append("\\r"); break;
                case '\t': sb.append("\\t"); break;
                default:
                    if (c < 0x20) sb.append(String.format("\\u%04x", (int) c));
                    else sb.append(c);
            }
        }
        return sb.append('"').toString();
    }
}
