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
            String streamUrl = backblazeB2Service.uploadAudio(file, "songs");

            String coverUrl = null;
            if (customCover != null && !customCover.isEmpty()) {
                String mime = customCover.getContentType();
                coverUrl = backblazeB2Service.uploadCoverArt(
                        customCover.getBytes(),
                        mime != null ? mime : "image/jpeg",
                        "covers"
                );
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
                    .streamUrl(streamUrl)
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
            response.put("role", "ADMIN");
            response.put("storage", backblazeB2Service.isConnectedToB2() ? "Backblaze B2 Cloud" : "Local Mock Storage");
            response.put("bucket", backblazeB2Service.getBucketName());
            response.put("song", saved);

            return ResponseEntity.ok(response);
        } catch (Exception e) {
            e.printStackTrace();
            return ResponseEntity.internalServerError().body(Map.of(
                    "message", "Lỗi trong quá trình upload: " + e.getMessage()
            ));
        }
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
                        "message", "Lỗi cập nhật ảnh bìa: " + e.getMessage()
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
            backblazeB2Service.deleteObjectByUrl(song.getStreamUrl());
            backblazeB2Service.deleteObjectByUrl(song.getCoverUrl());
            songRepository.delete(song);
            return ResponseEntity.ok(Map.of(
                    "message", "Đã xóa bài hát khỏi Cloud và Database!",
                    "deletedId", id
            ));
        }).orElseGet(() -> ResponseEntity.notFound().build());
    }
}
