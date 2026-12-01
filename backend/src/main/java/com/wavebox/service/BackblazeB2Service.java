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
import java.time.Duration;
import java.util.List;
import java.util.UUID;

@Service
public class BackblazeB2Service {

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
        String ext = "mp3";
        String original = file.getOriginalFilename();
        if (original != null && original.contains(".")) {
            ext = original.substring(original.lastIndexOf('.') + 1).toLowerCase();
        }

        String s3Key = folder + "/" + UUID.randomUUID() + "." + ext;
        return uploadBytes(s3Key, file.getBytes(), "audio/mpeg");
    }

    /**
     * Tải ảnh bìa Album lên Backblaze B2
     */
    public String uploadCoverArt(byte[] imageBytes, String mimeType, String folder) throws IOException {
        String ext = (mimeType != null && mimeType.contains("png")) ? "png" : "jpg";
        String s3Key = folder + "/" + UUID.randomUUID() + "." + ext;
        return uploadBytes(s3Key, imageBytes, mimeType != null ? mimeType : "image/jpeg");
    }

    /**
     * Đẩy byte data lên Backblaze B2 qua AWS S3 SDK
     */
    public String uploadBytes(String s3Key, byte[] data, String contentType) throws IOException {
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
                System.err.println("[Backblaze B2] Loi upload len B2: " + e.getMessage() + ". Chuyen sang che do Mock Storage.");
            }
        }

        // Chế độ dự phòng khi chưa nhập Key B2: Lưu cục bộ và cung cấp link streaming
        File dir = new File(mockStorageDir, new File(s3Key).getParent());
        if (!dir.exists()) {
            dir.mkdirs();
        }
        File targetFile = new File(mockStorageDir, s3Key);
        try (FileOutputStream fos = new FileOutputStream(targetFile)) {
            fos.write(data);
        }

        // Link stream cục bộ qua Backend
        return "http://localhost:8080/api/files/" + s3Key.replace('\\', '/');
    }

    /**
     * Tạo Presigned URL có chữ ký (hiệu lực 2 giờ) để phát nhạc/tải ảnh từ Bucket Private
     */
    public String generatePresignedUrl(String storedUrlOrKey) {
        if (storedUrlOrKey == null || storedUrlOrKey.isBlank() || s3Presigner == null) {
            return storedUrlOrKey;
        }
        // Không ký nếu là link mock cục bộ
        if (storedUrlOrKey.contains("/api/files/")) {
            return storedUrlOrKey;
        }

        String s3Key = extractS3Key(storedUrlOrKey);
        if (s3Key == null || s3Key.isBlank()) {
            return storedUrlOrKey;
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
            System.err.println("[Backblaze B2] Loi tao Presigned URL: " + e.getMessage());
            return storedUrlOrKey;
        }
    }

    private String extractS3Key(String urlOrKey) {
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
     * Liệt kê các file âm thanh đang có trên Backblaze B2 Bucket.
     * Trả về {@code null} nếu không kết nối được B2 (để phân biệt với bucket rỗng).
     */
    public List<S3Object> listAudioObjectsOrNull() {
        if (s3Client == null) return null;
        try {
            ListObjectsV2Response res = s3Client.listObjectsV2(ListObjectsV2Request.builder()
                    .bucket(bucketName)
                    .build());
            return res.contents().stream()
                    .filter(obj -> {
                        String k = obj.key().toLowerCase();
                        return k.endsWith(".mp3") || k.endsWith(".m4a") || k.endsWith(".flac")
                                || k.endsWith(".wav") || k.endsWith(".ogg");
                    })
                    .toList();
        } catch (Exception e) {
            System.err.println("[Backblaze B2] Loi list objects: " + e.getMessage());
            return null;
        }
    }

    public List<S3Object> listAudioObjects() {
        List<S3Object> res = listAudioObjectsOrNull();
        return res != null ? res : List.of();
    }

    public String buildObjectUrl(String s3Key) {
        String base = downloadUrl.replaceAll("/+$", "");
        return base + "/" + s3Key.replaceFirst("^/+", "");
    }

    /**
     * Xóa object trên Backblaze B2 từ URL (bỏ qua nếu không tồn tại hoặc dùng mock).
     */
    public void deleteObjectByUrl(String url) {
        if (s3Client == null || url == null || url.isBlank()) return;
        try {
            String path = java.net.URI.create(url.trim()).getPath();
            if (path == null) return;
            String cleanPath = path.replaceFirst("^/+", "");
            String prefix = bucketName + "/";
            String key = cleanPath.startsWith(prefix)
                    ? cleanPath.substring(prefix.length())
                    : cleanPath;
            if (key.isBlank()) return;
            s3Client.deleteObject(software.amazon.awssdk.services.s3.model.DeleteObjectRequest.builder()
                    .bucket(bucketName)
                    .key(key)
                    .build());
        } catch (Exception e) {
            System.err.println("[Backblaze B2] Loi xoa object (" + url + "): " + e.getMessage());
        }
    }

    public boolean isConnectedToB2() {
        return s3Client != null;
    }

    public String getBucketName() {
        return bucketName;
    }
}
