package com.wavebox.service;

import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import org.springframework.web.multipart.MultipartFile;
import software.amazon.awssdk.core.sync.RequestBody;
import software.amazon.awssdk.services.s3.S3Client;
import software.amazon.awssdk.services.s3.model.GetObjectRequest;
import software.amazon.awssdk.services.s3.model.ListObjectsV2Request;
import software.amazon.awssdk.services.s3.model.ListObjectsV2Response;
import software.amazon.awssdk.services.s3.model.PutObjectRequest;
import software.amazon.awssdk.services.s3.model.S3Object;
import software.amazon.awssdk.services.s3.presigner.S3Presigner;
import software.amazon.awssdk.services.s3.presigner.model.GetObjectPresignRequest;

import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.time.Duration;
import java.util.List;
import java.util.UUID;

@Service
public class BackblazeB2Service {

    @Value("${backblaze.b2.local-enabled:false}")
    private boolean localEnabled;

    private final S3Client s3Client;
    private final S3Presigner s3Presigner;

    @Value("${backblaze.b2.bucket-name:wavebox-music-storage}")
    private String bucketName;

    @Value("${backblaze.b2.download-url:https://f005.backblazeb2.com/file/wavebox-music-storage}")
    private String downloadUrl;

    @Value("${backblaze.b2.mock-storage-dir:./data/cloud_mock}")
    private String mockStorageDir;

    @Autowired
    public BackblazeB2Service(
            @Autowired(required = false) S3Client s3Client,
            @Autowired(required = false) S3Presigner s3Presigner) {
        this.s3Client = s3Client;
        this.s3Presigner = s3Presigner;
    }

    /**
     * Tải file âm thanh MP3 lên Backblaze B2 Object Storage
     *
     * @param file File MP3 tải lên
     * @param folder Thư mục phân loại (ví dụ: "songs")
     * @return URL truy cập hoặc phát trực tuyến từ Backblaze B2
     */
    public String uploadAudio(MultipartFile file, String folder) throws IOException {
        String ext = MediaValidation.audio(file);
        if (!"songs".equals(folder)) throw new IllegalArgumentException("Storage folder không hợp lệ");
        String s3Key = folder + "/" + UUID.randomUUID() + "." + ext;
        return uploadBytes(s3Key, file.getBytes(), file.getContentType());
    }

    /**
     * Upload audio cho file .m4a, tự động transcode ALAC sang AAC.
     *
     * <p>File .m4a thực tế thường là ALAC (Apple Lossless) trong container MP4.
     * Android không có decoder {@code audio/alac} nên client sẽ phát ra im lặng
     * mà không báo lỗi. Ở đây ta transcode sang AAC trước khi lưu lên storage
     * để mọi client đều phát được.
     *
     * @return key của object đã lưu (đã transcode nếu cần)
     */
    public String uploadAudioTranscoding(MultipartFile file, String folder, AudioTranscodeService transcode)
            throws IOException {
        String ext = MediaValidation.audio(file);
        if (!"songs".equals(folder)) throw new IllegalArgumentException("Storage folder không hợp lệ");

        Path temp = null;
        try {
            temp = Files.createTempFile("wavebox_up_", "." + ext);
            try (InputStream in = file.getInputStream()) {
                Files.copy(in, temp, StandardCopyOption.REPLACE_EXISTING);
            }
            if (!"m4a".equals(ext)) {
                String key = folder + "/" + UUID.randomUUID() + "." + ext;
                return uploadBytes(key, Files.readAllBytes(temp), file.getContentType());
            }
            Path aac = transcode.transcodeAlacToAac(temp);
            if (aac != null) {
                try {
                    String key = folder + "/" + UUID.randomUUID() + ".m4a";
                    return uploadBytes(key, Files.readAllBytes(aac), AudioTranscodeService.contentTypeFor("m4a"));
                } finally {
                    Files.deleteIfExists(aac);
                }
            }
            // Không transcode được (thiếu ffmpeg hoặc không phải ALAC): vẫn lưu
            // file gốc để không mất dữ liệu của người dùng.
            String key = folder + "/" + UUID.randomUUID() + "." + ext;
            return uploadBytes(key, Files.readAllBytes(temp), file.getContentType());
        } finally {
            if (temp != null) Files.deleteIfExists(temp);
        }
    }

    /**
     * Tải ảnh bìa Album lên Backblaze B2
     */
    public String uploadCoverArt(byte[] imageBytes, String mimeType, String folder) throws IOException {
        if (!"covers".equals(folder)) throw new IllegalArgumentException("Storage folder không hợp lệ");
        String ext = MediaValidation.cover(imageBytes, mimeType);
        String s3Key = folder + "/" + UUID.randomUUID() + "." + ext;
        return uploadBytes(s3Key, imageBytes, mimeType != null ? mimeType : "image/jpeg");
    }

    /**
     * Đẩy byte data lên Backblaze B2 qua AWS S3 SDK
     */
    public String uploadBytes(String s3Key, byte[] data, String contentType) throws IOException {
        validateKey(s3Key);
        if (s3Client != null) {
            try {
                PutObjectRequest putRequest = PutObjectRequest.builder()
                        .bucket(bucketName)
                        .key(s3Key)
                        .contentType(contentType)
                        .build();

                s3Client.putObject(putRequest, RequestBody.fromBytes(data));

                // Định dạng link Backblaze: https://f004.backblazeb2.com/file/<bucket-name>/<key>
                String base = downloadUrl.replaceAll("/+$", "");
                return base + "/" + s3Key;
            } catch (Exception e) {
                throw new IOException("Storage không khả dụng");
            }
        }

        if (!localEnabled) throw new IOException("Local storage chưa được bật rõ ràng");
        var root = java.nio.file.Path.of(mockStorageDir).toAbsolutePath().normalize();
        java.nio.file.Files.createDirectories(root);
        var target = root.resolve(s3Key).normalize();
        java.nio.file.Files.createDirectories(target.getParent());
        if (!target.getParent().toRealPath().startsWith(root.toRealPath())) throw new IOException("Storage key không hợp lệ");
        java.nio.file.Files.write(target, data, java.nio.file.StandardOpenOption.CREATE_NEW);

        // Link stream cục bộ qua Backend
        return "http://localhost:8080/api/files/" + s3Key.replace('\\', '/');
    }

    /**
     * Tạo Presigned URL có chữ ký (hiệu lực 2 giờ) để phát nhạc/tải ảnh từ Bucket Private
     */
    public String generatePresignedUrl(String storedUrlOrKey) {
        if (storedUrlOrKey == null || storedUrlOrKey.isBlank()) return null;
        if (s3Presigner == null) throw new org.springframework.web.server.ResponseStatusException(
                org.springframework.http.HttpStatus.SERVICE_UNAVAILABLE, "Presign chưa khả dụng");
        // Không ký nếu là link mock cục bộ
        if (storedUrlOrKey.contains("/api/files/")) {
            throw new org.springframework.web.server.ResponseStatusException(org.springframework.http.HttpStatus.SERVICE_UNAVAILABLE, "Không thể cấp URL media");
        }

        String s3Key = extractS3Key(storedUrlOrKey);
        if (s3Key == null || s3Key.isBlank()) {
            throw new org.springframework.web.server.ResponseStatusException(org.springframework.http.HttpStatus.SERVICE_UNAVAILABLE, "Không thể cấp URL media");
        }

        try {
            GetObjectRequest getRequest = GetObjectRequest.builder()
                    .bucket(bucketName)
                    .key(s3Key)
                    .build();

            GetObjectPresignRequest presignRequest = GetObjectPresignRequest.builder()
                    .signatureDuration(Duration.ofHours(2))
                    .getObjectRequest(getRequest)
                    .build();

            return s3Presigner.presignGetObject(presignRequest).url().toString();
        } catch (Exception e) {
            // Không log exception chứa URL hoặc credentials.
            throw new org.springframework.web.server.ResponseStatusException(org.springframework.http.HttpStatus.SERVICE_UNAVAILABLE, "Không thể cấp URL media");
        }
    }

    /** Presign trực tiếp theo object key đã lưu (bucket private), TTL 2 giờ. */
    public String presignedUrlForKey(String s3Key) {
        if (s3Presigner == null) throw new org.springframework.web.server.ResponseStatusException(
                org.springframework.http.HttpStatus.SERVICE_UNAVAILABLE, "Presign chưa khả dụng");
        if (s3Key == null || s3Key.isBlank() || s3Key.contains("..")) {
            throw new org.springframework.web.server.ResponseStatusException(org.springframework.http.HttpStatus.NOT_FOUND);
        }
        try {
            GetObjectRequest getRequest = GetObjectRequest.builder().bucket(bucketName).key(s3Key).build();
            GetObjectPresignRequest presignRequest = GetObjectPresignRequest.builder()
                    .signatureDuration(Duration.ofHours(2))
                    .getObjectRequest(getRequest)
                    .build();
            return s3Presigner.presignGetObject(presignRequest).url().toString();
        } catch (Exception e) {
            // Không log exception vì có thể chứa URL/credential.
            throw new org.springframework.web.server.ResponseStatusException(org.springframework.http.HttpStatus.SERVICE_UNAVAILABLE, "Không thể cấp URL media");
        }
    }

    private String extractS3Key(String urlOrKey) {
        // Local storage: URL trả về có dạng http://localhost:8080/api/files/<key>.
        // Phải nhận biết trước, nếu không sẽ trả null và gây NullPointerException
        // ở buildObjectUrl() khi upload bằng local storage.
        String localMarker = "/api/files/";
        int idxLocal = urlOrKey.indexOf(localMarker);
        if (idxLocal != -1) {
            return urlOrKey.substring(idxLocal + localMarker.length());
        }

        String marker1 = "/file/" + bucketName + "/";
        int idx1 = urlOrKey.indexOf(marker1);
        if (idx1 != -1) {
            return urlOrKey.substring(idx1 + marker1.length());
        }

        String marker2 = "/" + bucketName + "/";
        int idx2 = urlOrKey.indexOf(marker2);
        if (idx2 != -1) {
            return urlOrKey.substring(idx2 + marker2.length());
        }

        if (!urlOrKey.startsWith("http")) {
            return urlOrKey.replaceFirst("^/+", "");
        }
        return null;
    }

    /**
     * Liệt kê các file âm thanh đang có trên Backblaze B2 Bucket
     */
    public List<S3Object> listAudioObjects() {
        if (s3Client == null) return List.of();
        try {
            ListObjectsV2Response res = s3Client.listObjectsV2(ListObjectsV2Request.builder()
                    .bucket(bucketName)
                    .build());
            return res.contents().stream()
                    .filter(obj -> {
                        String k = obj.key().toLowerCase();
                        if (k.contains("..") || k.startsWith("covers/")) return false;
                        return k.endsWith(".mp3") || k.endsWith(".m4a") || k.endsWith(".mp4")
                                || k.endsWith(".flac") || k.endsWith(".wav") || k.endsWith(".ogg");
                    })
                    .toList();
        } catch (Exception e) {
            throw new org.springframework.web.server.ResponseStatusException(org.springframework.http.HttpStatus.SERVICE_UNAVAILABLE, "Storage không khả dụng");
        }
    }

    /** Tải nội dung object (bucket private) để đọc ID3 khi import. Không log nội dung hay URL. */
    public byte[] downloadBytes(String s3Key) {
        if (s3Client == null) throw new org.springframework.web.server.ResponseStatusException(
                org.springframework.http.HttpStatus.SERVICE_UNAVAILABLE, "Storage không khả dụng");
        if (s3Key == null || s3Key.isBlank() || s3Key.contains("..")) throw new IllegalArgumentException("Storage key không hợp lệ");
        try {
            return s3Client.getObjectAsBytes(GetObjectRequest.builder().bucket(bucketName).key(s3Key).build()).asByteArray();
        } catch (Exception e) {
            throw new org.springframework.web.server.ResponseStatusException(org.springframework.http.HttpStatus.SERVICE_UNAVAILABLE, "Không đọc được object");
        }
    }

    /** Xóa object trên B2 (dùng để bù trừ khi upload/lưu DB thất bại). Không log key hay lỗi chi tiết. */
    public void deleteObjectQuietly(String s3Key) {
        if (s3Client == null || s3Key == null || s3Key.isBlank() || s3Key.contains("..")) return;
        try {
            s3Client.deleteObject(software.amazon.awssdk.services.s3.model.DeleteObjectRequest.builder()
                    .bucket(bucketName).key(s3Key).build());
        } catch (Exception e) {
            org.slf4j.LoggerFactory.getLogger(BackblazeB2Service.class)
                    .warn("Không xóa được object B2 sau khi bù trừ ({})", e.getClass().getSimpleName());
        }
    }

    /** Lấy key từ URL đã lưu (dạng https://.../file/<bucket>/<key>). */
    public String keyFromStoredUrl(String stored) {
        if (stored == null || stored.isBlank()) return null;
        return extractS3Key(stored);
    }

    /**
     * Dựng URL công khai cho một storage key.
     *
     * <p>Ở chế độ local storage (không có B2), link trả về dùng tiền tố
     * {@code http://localhost:8080/api/files/}. Đây chỉ là "chìa khoá" nội bộ
     * để {@link #localAudio(String)} tra cứu file trên đĩa — client không
     * dùng trực tiếp link này mà đi qua {@code /api/songs/{id}/stream}.
     */
    public String buildObjectUrl(String s3Key) {
        if (s3Key == null) return null;
        String key = s3Key.replaceFirst("^/+", "");
        if (s3Client == null) {
            return "http://localhost:8080/api/files/" + key;
        }
        String base = downloadUrl.replaceAll("/+$", "");
        return base + "/" + key;
    }

    public boolean isConnectedToB2() {
        return s3Client != null;
    }

    private static void validateKey(String key) {
        if (key == null || !key.matches("(?:songs|covers)/[A-Za-z0-9_-]+\\.[a-z0-9]+")) {
            throw new IllegalArgumentException("Storage key không hợp lệ");
        }
    }

    public java.nio.file.Path localAudio(String stored) throws IOException {
        if (!localEnabled || s3Client != null) throw new org.springframework.web.server.ResponseStatusException(
                org.springframework.http.HttpStatus.SERVICE_UNAVAILABLE, "Local media chưa khả dụng");
        // Dùng chung hàm trích key với upload/delete nên không phụ thuộc cứng
        // vào một tiền tố URL cụ thể.
        String key = keyFromStoredUrl(stored);
        if (key == null || key.isBlank()) throw new org.springframework.web.server.ResponseStatusException(
                org.springframework.http.HttpStatus.SERVICE_UNAVAILABLE, "Storage mapping chưa hỗ trợ");
        try { validateKey(key); } catch (IllegalArgumentException ex) {
            throw new org.springframework.web.server.ResponseStatusException(org.springframework.http.HttpStatus.NOT_FOUND);
        }
        if (!key.startsWith("songs/")) throw new org.springframework.web.server.ResponseStatusException(org.springframework.http.HttpStatus.NOT_FOUND);
        var root = java.nio.file.Path.of(mockStorageDir).toAbsolutePath().normalize();
        var target = root.resolve(key).normalize();
        if (!java.nio.file.Files.isRegularFile(target)) throw new org.springframework.web.server.ResponseStatusException(org.springframework.http.HttpStatus.NOT_FOUND);
        if (!target.toRealPath().startsWith(root.toRealPath())) throw new org.springframework.web.server.ResponseStatusException(org.springframework.http.HttpStatus.NOT_FOUND);
        return target.toRealPath();
    }

    /**
     * Tra cứu file ảnh bìa trên đĩa (chế độ local storage).
     *
     * <p>Chỉ phục vụ key thuộc thư mục {@code covers/}. URL lưu trong DB có
     * thể dạng {@code http://localhost:8080/api/files/covers/xxx.jpg} — hàm
     * {@link #keyFromStoredUrl(String)} tách ra đúng {@code covers/xxx.jpg}.
     */
    public java.nio.file.Path localCover(String stored) throws IOException {
        if (!localEnabled || s3Client != null) throw new org.springframework.web.server.ResponseStatusException(
                org.springframework.http.HttpStatus.SERVICE_UNAVAILABLE, "Local media chưa khả dụng");
        String key = keyFromStoredUrl(stored);
        if (key == null || key.isBlank()) throw new org.springframework.web.server.ResponseStatusException(
                org.springframework.http.HttpStatus.NOT_FOUND);
        try { validateKey(key); } catch (IllegalArgumentException ex) {
            throw new org.springframework.web.server.ResponseStatusException(org.springframework.http.HttpStatus.NOT_FOUND);
        }
        if (!key.startsWith("covers/")) throw new org.springframework.web.server.ResponseStatusException(
                org.springframework.http.HttpStatus.NOT_FOUND);
        var root = java.nio.file.Path.of(mockStorageDir).toAbsolutePath().normalize();
        var target = root.resolve(key).normalize();
        if (!java.nio.file.Files.isRegularFile(target)) throw new org.springframework.web.server.ResponseStatusException(
                org.springframework.http.HttpStatus.NOT_FOUND);
        if (!target.toRealPath().startsWith(root.toRealPath())) throw new org.springframework.web.server.ResponseStatusException(
                org.springframework.http.HttpStatus.NOT_FOUND);
        return target.toRealPath();
    }

    public String getBucketName() {
        return bucketName;
    }
}
