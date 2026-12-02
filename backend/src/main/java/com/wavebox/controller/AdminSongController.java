package com.wavebox.controller;

import com.wavebox.model.Song;
import com.wavebox.repository.SongRepository;
import com.wavebox.service.BackblazeB2Service;
import com.wavebox.service.Id3MetadataResult;
import com.wavebox.service.Id3MetadataService;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;

import java.security.Principal;
import java.util.HashMap;
import java.util.Map;

@RestController
@RequestMapping("/api/admin")
@CrossOrigin(origins = "*")
public class AdminSongController {

    @Autowired
    private Id3MetadataService id3MetadataService;

    @Autowired
    private BackblazeB2Service backblazeB2Service;

    @Autowired
    private SongRepository songRepository;

    @Autowired
    private com.wavebox.service.AudioTranscodeService audioTranscodeService;

    /**
     * Quy trình 6 bước tải nhạc lên Cloud cho Admin:
     * 1. Nhận file MP3 từ Admin (App / Swagger / Postman)
     * 2. Đọc ID3 Tags (Tên bài, Ca sĩ, Album, Thời lượng, Ảnh bìa)
     * 3. Upload file MP3 lên Backblaze B2 Object Storage
     * 4. Upload ảnh bìa (nếu có trong ID3) lên Backblaze B2
     * 5. Lưu thông tin & liên kết URL Backblaze vào Database
     * 6. Trả về thông tin hoàn tất để Client hiển thị
     */
    @PostMapping(value = "/songs/upload", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    @PreAuthorize("hasAuthority('ROLE_ADMIN')")
    public ResponseEntity<?> uploadSong(
            @RequestParam("file") MultipartFile file,
            @RequestParam(value = "cover", required = false) MultipartFile customCover,
            @RequestParam(value = "title", required = false) String customTitle,
            @RequestParam(value = "artist", required = false) String customArtist,
            @RequestParam(value = "album", required = false) String customAlbum,
            @RequestParam(value = "genre", required = false) String customGenre,
            Principal principal
    ) {
        if (file.isEmpty()) {
            return ResponseEntity.badRequest().body(Map.of("message", "File MP3 không được để trống"));
        }

        try {
            com.wavebox.service.MediaValidation.audio(file);
        } catch (IllegalArgumentException ex) {
            return ResponseEntity.badRequest().body(Map.of("message", ex.getMessage()));
        } catch (java.io.IOException ex) {
            return ResponseEntity.status(503).body(Map.of("message", "Không thể đọc audio"));
        }
        String uploadedKey = null;
        try {
            // Bước 2: Đọc ID3 Tags từ file âm thanh
            Id3MetadataResult id3 = id3MetadataService.extractMetadata(file);

            String finalTitle = (customTitle != null && !customTitle.isBlank()) ? customTitle.trim() : id3.getTitle();
            boolean hasCustomArtist = customArtist != null && !customArtist.isBlank()
                    && !customArtist.trim().equalsIgnoreCase("Unknown Artist");
            String finalArtist = hasCustomArtist ? customArtist.trim() : id3.getArtist();
            boolean hasCustomAlbum = customAlbum != null && !customAlbum.isBlank()
                    && !(customAlbum.trim().equalsIgnoreCase("Single")
                        && id3.getAlbum() != null && !id3.getAlbum().equalsIgnoreCase("Single"));
            String finalAlbum = hasCustomAlbum ? customAlbum.trim() : id3.getAlbum();
            String finalGenre = (customGenre != null && !customGenre.isBlank()) ? customGenre.trim() : id3.getGenre();

            // Bước 3 & 4: Upload file MP3 và Ảnh bìa lên Backblaze B2
            // File .m4a chứa ALAC sẽ được transcode sang AAC ở đây vì Android
            // không có decoder audio/alac (xem AudioTranscodeService).
            String streamUrl = backblazeB2Service.uploadAudioTranscoding(file, "songs", audioTranscodeService);
            uploadedKey = backblazeB2Service.keyFromStoredUrl(streamUrl);

            String coverUrl = null;
            if (customCover != null && !customCover.isEmpty()) {
                String mime = customCover.getContentType();
                byte[] coverBytes = customCover.getBytes();
                String effectiveMime = (mime == null || mime.isBlank() || "application/octet-stream".equals(mime))
                        ? guessCoverMime(customCover.getOriginalFilename())
                        : mime;
                com.wavebox.service.MediaValidation.cover(coverBytes, effectiveMime);
                coverUrl = backblazeB2Service.uploadCoverArt(coverBytes, effectiveMime, "covers");
            } else if (id3.getCoverArtBytes() != null && id3.getCoverArtBytes().length > 0) {
                coverUrl = backblazeB2Service.uploadCoverArt(
                        id3.getCoverArtBytes(),
                        id3.getCoverArtMimeType(),
                        "covers"
                );
            }

            // Bước 5: Lưu thông tin và URL Backblaze vào Database
            String adminEmail = principal != null ? principal.getName() : "admin@wavebox.com";
            Song song = Song.builder()
                    .title(finalTitle)
                    .artist(finalArtist)
                    .album(finalAlbum)
                    .genre(finalGenre)
                    .streamUrl(backblazeB2Service.buildObjectUrl(uploadedKey))
                    .storageKey(uploadedKey)
                    .coverUrl(coverUrl)
                    .durationMs(id3.getDurationMs())
                    .fileSize(file.getSize())
                    .format(id3.getFormat())
                    .uploadedBy(adminEmail)
                    .build();

            Song saved = songRepository.save(song);

            Map<String, Object> response = new HashMap<>();
            response.put("message", "Tải lên Backblaze B2 và lưu vào CSDL thành công!");
            response.put("uploadedBy", adminEmail);
            response.put("role", "ROLE_ADMIN");
            response.put("storage", backblazeB2Service.isConnectedToB2() ? "Backblaze B2 Cloud" : "Local Mock Storage");
            response.put("bucket", backblazeB2Service.getBucketName());
            response.put("song", saved);

            return ResponseEntity.ok(response);
        } catch (IllegalArgumentException ex) {
            // Lỗi dữ liệu do client (ví dụ ảnh bìa sai định dạng): không phải lỗi hệ thống.
            if (uploadedKey != null) backblazeB2Service.deleteObjectQuietly(uploadedKey);
            return ResponseEntity.badRequest().body(Map.of("message", ex.getMessage()));
        } catch (Exception e) {
            // Bù trừ: nếu đã đẩy file lên B2 nhưng không lưu được DB thì xóa file để tránh file mồ côi.
            if (uploadedKey != null) backblazeB2Service.deleteObjectQuietly(uploadedKey);
            org.slf4j.LoggerFactory.getLogger(AdminSongController.class).error("Upload bài hát thất bại", e);
            return ResponseEntity.status(503).body(Map.of("message", "Không thể hoàn tất upload: " + e.getClass().getSimpleName()));
        }
    }

    private static String guessCoverMime(String name) {
        String n = name == null ? "" : name.toLowerCase(java.util.Locale.ROOT);
        if (n.endsWith(".png")) return "image/png";
        if (n.endsWith(".webp")) return "image/webp";
        return "image/jpeg";
    }

    /**
     * Cập nhật ảnh bìa mới cho bài hát đã có trong Database.
     */
    @PostMapping(value = "/songs/{id}/cover", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    @PreAuthorize("hasAuthority('ROLE_ADMIN')")
    public ResponseEntity<?> updateSongCover(
            @PathVariable Long id,
            @RequestParam("cover") MultipartFile cover
    ) {
        if (cover.isEmpty()) {
            return ResponseEntity.badRequest().body(Map.of("message", "File ảnh bìa không được để trống"));
        }
        // Giới hạn ảnh và transaction bù trừ storage/DB chưa chốt: không ghi object.
        return songRepository.findById(id).<ResponseEntity<?>>map(song -> {
            try {
                String mime = cover.getContentType();
                String coverUrl = backblazeB2Service.uploadCoverArt(
                        cover.getBytes(),
                        mime != null ? mime : "image/jpeg",
                        "covers"
                );
                song.setCoverUrl(coverUrl);
                Song saved = songRepository.save(song);
                return ResponseEntity.ok(Map.of(
                        "message", "Đã cập nhật ảnh bìa thành công!",
                        "coverUrl", coverUrl,
                        "song", saved
                ));
            } catch (Exception e) {
                return ResponseEntity.internalServerError().body(Map.of(
                        "message", "Không thể cập nhật ảnh bìa"
                ));
            }
        }).orElseGet(() -> ResponseEntity.notFound().build());
    }

    /**
     * Xóa bài hát khỏi Database và xóa luôn file nhạc/ảnh bìa trên Backblaze B2.
     */
    @DeleteMapping("/songs/{id}")
    @PreAuthorize("hasAuthority('ROLE_ADMIN')")
    public ResponseEntity<?> deleteSong(@PathVariable Long id) {
        return songRepository.findById(id).<ResponseEntity<?>>map(song -> {
            if (song.getStorageKey() != null && !song.getStorageKey().isBlank()) {
                backblazeB2Service.deleteObjectQuietly(song.getStorageKey());
            }
            backblazeB2Service.deleteObjectQuietly(backblazeB2Service.keyFromStoredUrl(song.getStreamUrl()));
            backblazeB2Service.deleteObjectQuietly(backblazeB2Service.keyFromStoredUrl(song.getCoverUrl()));
            songRepository.delete(song);
            return ResponseEntity.ok(Map.of(
                    "message", "Đã xóa bài hát khỏi Cloud và Database!",
                    "deletedId", id
            ));
        }).orElseGet(() -> ResponseEntity.notFound().build());
    }
}
