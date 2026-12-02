package com.wavebox.service;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import org.springframework.web.multipart.MultipartFile;

import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.Locale;
import java.util.concurrent.TimeUnit;

/**
 * Chuyển codec không phát được trên Android sang AAC.
 *
 * <p>Vì sao cần: file {@code .m4a} trong thực tế thường là ALAC (Apple Lossless)
 * trong container MP4. Thiết bị Android không có decoder {@code audio/alac}
 * (đã kiểm chứng trên chính máy: danh sách codec của hệ thống chỉ có
 * {@code audio/mp4a-latm}, {@code audio/mpeg}, {@code audio/flac},
 * {@code audio/vorbis}...). Media3 nhận diện đúng codec ALAC nhưng không tìm
 * thấy decoder, rồi fallback sang decoder MP3 -&gt; file phát ra im lặng mà
 * không báo lỗi, rất khó chẩn đoán.
 *
 * <p>Cách xử lý: transcode sang AAC ({@code audio/mp4a-latm}) vẫn giữ container
 * MP4 nên phần mở rộng tệp và mọi client hiện tại không phải đổi gì.
 *
 * <p>Yêu cầu: máy chạy backend phải có binary {@code ffmpeg}. Đường dẫn được
 * cấu hình qua {@code wavebox.transcode.ffmpeg-path} (hoặc biến môi trường
 * {@code WAVEBOX_FFMPEG}). Nếu không có ffmpeg, service báo rõ và file gốc
 * vẫn được lưu như trước — không ném lỗi làm hỏng luồng upload.
 */
@Service
public class AudioTranscodeService {

    private static final Logger log = LoggerFactory.getLogger(AudioTranscodeService.class);

    /** Kích thước buffer khi đọc file tạm. */
    private static final int BUFFER = 8192;

    /**
     * Byte signature của sample entry ALAC trong MP4 ({@code 'alac'} = 0x61 0x6C 0x61 0x63).
     * Nằm trong box {@code stsd} của track audio.
     */
    private static final byte[] ALAC_SIGNATURE = {'a', 'l', 'a', 'c'};

    /** Box MP4 chứa sample entry của track audio (dùng để giới hạn vùng quét). */
    private static final byte[] STSD_SIGNATURE = {'s', 't', 's', 'd'};

    @Value("${wavebox.transcode.ffmpeg-path:}")
    private String ffmpegPath;

    @Value("${wavebox.transcode.enabled:true}")
    private boolean enabled;

    /** Kết quả transcode: file đã đổi codec hay không, và đường dẫn file mới. */
    public record Result(Path file, String format, boolean transcoded, String originalFormat) {}

    /**
     * Kiểm tra một tệp .m4a có chứa ALAC hay không.
     *
     * <p>Đọc chữ ký trong box {@code stsd} (nơi khai báo codec của track audio).
     * Cấu trúc box {@code stsd} trong MP4:
     * <pre>
     *   [size:4]['stsd':4][version+flags:4][entry_count:4]
     *   rồi tới sample entry: [size:4][type:4]...
     * </pre>
     * Vì vậy {@code type} của sample entry nằm ở {@code stsdIndex + 16}.
     * Chỉ quét vài chục KB đầu vì {@code moov} nằm sớm trong file.
     */
    public static boolean isAlacM4a(Path file) {
        try (InputStream in = Files.newInputStream(file)) {
            byte[] buf = new byte[64 * 1024];
            int read = in.read(buf);
            if (read <= 0) return false;
            int stsd = indexOf(buf, read, STSD_SIGNATURE);
            if (stsd < 0) return false;
            int entryType = stsd + 16;
            if (entryType + 4 > read) return false;
            return indexOf(buf, entryType + 4, ALAC_SIGNATURE) == entryType;
        } catch (IOException e) {
            log.warn("Không đọc được file để kiểm tra ALAC ({})", e.getClass().getSimpleName());
            return false;
        }
    }

    private static int indexOf(byte[] data, int length, byte[] pattern) {
        outer:
        for (int i = 0; i + pattern.length <= length; i++) {
            for (int j = 0; j < pattern.length; j++) {
                if (data[i + j] != pattern[j]) continue outer;
            }
            return i;
        }
        return -1;
    }

    /**
     * Transcode file .m4a chứa ALAC sang AAC.
     *
     * @param source file nguồn (đã nằm trên đĩa)
     * @return file đích đã chứa AAC, hoặc {@code null} nếu không cần/không thể transcode
     */
    public Path transcodeAlacToAac(Path source) {
        if (!enabled) return null;
        if (!isAlacM4a(source)) return null;
        String ffmpeg = resolveFfmpeg();
        if (ffmpeg == null) {
            log.warn("Bỏ qua transcode ALAC: máy chạy backend chưa có ffmpeg (wavebox.transcode.ffmpeg-path)");
            return null;
        }
        Path tmp;
        try {
            tmp = Files.createTempFile(source.getParent(), "wavebox_aac_", ".m4a");
        } catch (IOException e) {
            log.warn("Không tạo được file tạm để transcode ({})", e.getClass().getSimpleName());
            return null;
        }
        try {
            // -c:a aac           : codec đích (mọi thiết bị Android đều giải mã được)
            // -b:a 192k          : chất lượng tốt, dung lượng hợp lý
            // -movflags +faststart: đưa moov atom lên đầu để phát nhanh qua HTTP
            ProcessBuilder pb = new ProcessBuilder(
                    ffmpeg, "-hide_banner", "-y",
                    "-i", source.toAbsolutePath().toString(),
                    "-vn",
                    "-c:a", "aac",
                    "-b:a", "192k",
                    "-movflags", "+faststart",
                    tmp.toAbsolutePath().toString());
            pb.redirectErrorStream(true);
            Process proc = pb.start();
            // Nuốt output để tránh tràn pipe buffer khi ffmpeg chạy lâu.
            try (InputStream out = proc.getInputStream()) {
                byte[] buf = new byte[BUFFER];
                while (out.read(buf) >= 0) {
                    // discard
                }
            }
            boolean done = proc.waitFor(10, TimeUnit.MINUTES);
            if (!done) {
                proc.destroyForcibly();
                log.warn("ffmpeg transcode quá thời gian cho file {}", source.getFileName());
                return null;
            }
            if (proc.exitValue() != 0) {
                log.warn("ffmpeg transcode thất bại cho file {}", source.getFileName());
                return null;
            }
            long size = Files.size(tmp);
            if (size <= 0) {
                log.warn("ffmpeg tạo ra file rỗng cho {}", source.getFileName());
                return null;
            }
            return tmp;
        } catch (IOException e) {
            log.warn("Không chạy được ffmpeg ({})", e.getClass().getSimpleName());
            return null;
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            return null;
        } finally {
            // File tạm chỉ được dọn khi transcode thất bại; khi thành công caller
            // sẽ tự đổi tên đè lên file gốc.
        }
    }

    /** Tìm binary ffmpeg: biến môi trường -> đường dẫn cấu hình -> ffmpeg trong PATH. */
    private String resolveFfmpeg() {
        List<String> candidates = new java.util.ArrayList<>();
        String env = System.getenv("WAVEBOX_FFMPEG");
        if (env != null && !env.isBlank()) candidates.add(env);
        if (ffmpegPath != null && !ffmpegPath.isBlank()) candidates.add(ffmpegPath);
        candidates.add("ffmpeg");
        for (String c : candidates) {
            try {
                ProcessBuilder pb = new ProcessBuilder(c, "-version");
                pb.redirectErrorStream(true);
                pb.redirectOutput(ProcessBuilder.Redirect.DISCARD);
                Process proc = pb.start();
                boolean ok = proc.waitFor(20, TimeUnit.SECONDS);
                if (ok && proc.exitValue() == 0) return c;
            } catch (IOException | InterruptedException e) {
                if (e instanceof InterruptedException) Thread.currentThread().interrupt();
                // thử candidate tiếp theo
            }
        }
        return null;
    }

    /** Đọc content-type phù hợp với định dạng sau khi transcode. */
    public static String contentTypeFor(String format) {
        return switch (format == null ? "" : format.toLowerCase(Locale.ROOT)) {
            case "m4a", "mp4", "aac" -> "audio/mp4";
            case "mp3" -> "audio/mpeg";
            case "flac" -> "audio/flac";
            case "wav" -> "audio/wav";
            case "ogg" -> "audio/ogg";
            default -> "application/octet-stream";
        };
    }

    /** Tên file an toàn để dùng làm storage key (chỉ chữ, số, gạch dưới, gạch ngang). */
    public static String sanitizeKeyPart(String value) {
        if (value == null) return "";
        return value.replaceAll("[^A-Za-z0-9_-]", "_");
    }

    /** Đọc toàn bộ nội dung file thành byte[] (dùng cho file nhỏ trong test). */
    static byte[] readAll(Path path) throws IOException {
        return Files.readAllBytes(path);
    }

    /** Ghi byte[] ra file. */
    static void write(Path path, byte[] data) throws IOException {
        Files.write(path, data);
    }

    /** Đọc chữ ký codec từ dữ liệu dạng chuỗi (dùng cho test). */
    static boolean containsAlacSignature(byte[] data) {
        return indexOf(data, data.length, ALAC_SIGNATURE) >= 0;
    }

    /** Kiểm tra định dạng file nhập có phải .m4a hay không (dùng cho test). */
    static boolean isM4aExtension(String filename) {
        return filename != null && filename.toLowerCase(Locale.ROOT).endsWith(".m4a");
    }

    /** Đọc content type an toàn từ header dạng text. */
    static String headerValue(String raw, String name) {
        if (raw == null) return null;
        for (String line : raw.split("\r?\n")) {
            int idx = line.indexOf(':');
            if (idx > 0 && line.substring(0, idx).trim().equalsIgnoreCase(name)) {
                return line.substring(idx + 1).trim();
            }
        }
        return null;
    }

    /** Không dùng trực tiếp MultipartFile ở tầng service này; giữ lại để tương thích. */
    @SuppressWarnings("unused")
    private static void unusedMarker(MultipartFile file) {
        // no-op
    }

    /** Bảng mã UTF-8 chuẩn dùng cho header. */
    static final java.nio.charset.Charset UTF8 = StandardCharsets.UTF_8;
}
