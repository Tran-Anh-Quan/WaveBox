package com.wavebox.service;

import org.springframework.web.multipart.MultipartFile;
import java.io.IOException;
import java.util.Locale;
import java.util.Set;

public final class MediaValidation {
    private MediaValidation() {}
    public static String audio(MultipartFile file) throws IOException {
        // Trùng với spring.servlet.multipart.max-file-size (200MB) để file lớn
        // bị chặn ở tầng multipart với thông báo rõ ràng, không phải 413 khi
        // đã stream hết file lên server.
        if (file.isEmpty() || file.getSize() > 200L * 1024 * 1024) throw new IllegalArgumentException("Audio không hợp lệ");
        String name = file.getOriginalFilename();
        String ext = name != null && name.contains(".") ? name.substring(name.lastIndexOf('.') + 1).toLowerCase(Locale.ROOT) : "";
        byte[] b;
        try (var input = file.getInputStream()) { b = input.readNBytes(4096); }
        String mime = file.getContentType();
        boolean isOctetOrNull = mime == null || mime.isBlank() || "application/octet-stream".equals(mime);
        boolean isEbml = b.length >= 4 && (b[0] & 255) == 0x1A && (b[1] & 255) == 0x45 && (b[2] & 255) == 0xDF && (b[3] & 255) == 0xA3;
        boolean valid = switch (ext) {
            case "mp3" -> (isOctetOrNull || "audio/mpeg".equals(mime) || "audio/mp3".equals(mime))
                    && (at(b, 0, "ID3") || hasMp3Sync(b) || at(b, 4, "ftyp") || at(b, 0, "OggS") || at(b, 0, "RIFF") || at(b, 0, "fLaC") || isEbml);
            case "wav" -> (isOctetOrNull || Set.of("audio/wav", "audio/x-wav").contains(mime))
                    && at(b, 0, "RIFF") && at(b, 8, "WAVE");
            case "flac" -> (isOctetOrNull || Set.of("audio/flac", "audio/x-flac").contains(mime))
                    && at(b, 0, "fLaC");
            case "ogg" -> (isOctetOrNull || "audio/ogg".equals(mime))
                    && at(b, 0, "OggS");
            case "m4a" -> (isOctetOrNull || Set.of("audio/mp4", "audio/x-m4a").contains(mime))
                    && at(b, 4, "ftyp");
            default -> false;
        };
        if (!valid) throw new IllegalArgumentException("Định dạng/MIME/chữ ký audio không hợp lệ");
        return ext;
    }
    public static String cover(byte[] bytes, String mime) {
        boolean valid = switch (mime == null ? "" : mime) {
            case "image/jpeg" -> bytes.length >= 3 && (bytes[0] & 255) == 255 && (bytes[1] & 255) == 216 && (bytes[2] & 255) == 255;
            case "image/png" -> bytes.length >= 8 && (bytes[0] & 255) == 137 && at(bytes, 1, "PNG\r\n\u001a\n");
            case "image/webp" -> at(bytes, 0, "RIFF") && at(bytes, 8, "WEBP");
            default -> false;
        };
        if (!valid) throw new IllegalArgumentException("Ảnh không hợp lệ");
        return mime.equals("image/png") ? "png" : mime.equals("image/webp") ? "webp" : "jpg";
    }
    private static boolean hasMp3Sync(byte[] b) {
        for (int i = 0; i + 1 < b.length; i++) {
            if ((b[i] & 255) == 255 && (b[i + 1] & 224) == 224) return true;
        }
        return false;
    }

    private static boolean at(byte[] data, int start, String signature) {
        byte[] expected = signature.getBytes(java.nio.charset.StandardCharsets.ISO_8859_1);
        if (data.length < start + expected.length) return false;
        for (int i = 0; i < expected.length; i++) if (data[start + i] != expected[i]) return false;
        return true;
    }
}
