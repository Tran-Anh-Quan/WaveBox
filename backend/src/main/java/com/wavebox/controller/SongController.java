package com.wavebox.controller;

import com.wavebox.model.Song;
import com.wavebox.repository.SongRepository;
import com.wavebox.service.BackblazeB2Service;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.io.FileSystemResource;
import org.springframework.core.io.Resource;
import org.springframework.core.io.support.ResourceRegion;
import org.springframework.http.*;
import org.springframework.web.bind.annotation.*;
import software.amazon.awssdk.services.s3.model.S3Object;

import java.io.File;
import java.io.IOException;
import java.util.List;
import java.util.Set;
import java.util.stream.Collectors;

@RestController
@RequestMapping("/api")
@CrossOrigin(origins = "*")
public class SongController {

    @Autowired
    private SongRepository songRepository;

    @Autowired
    private BackblazeB2Service backblazeB2Service;

    @Value("${backblaze.b2.mock-storage-dir:./data/cloud_mock}")
    private String mockStorageDir;

    private volatile long lastB2SyncAt = 0L;

    /**
     * Đồng bộ các file MP3 có sẵn trên Backblaze B2 Bucket vào CSDL (nếu chưa được ghi nhận)
     */
    private synchronized void syncFromBackblazeIfNeeded() {
        if (!backblazeB2Service.isConnectedToB2()) return;
        long now = System.currentTimeMillis();
        if (now - lastB2SyncAt < 5_000) return;
        lastB2SyncAt = now;

        List<S3Object> objects = backblazeB2Service.listAudioObjectsOrNull();
        if (objects == null) return;

        Set<String> liveKeys = objects.stream()
                .map(S3Object::key)
                .collect(Collectors.toSet());

        List<Song> existing = songRepository.findAll();
        // Xóa khỏi CSDL các bài hát trỏ tới Backblaze B2 nhưng file không còn trên bucket
        for (Song s : existing) {
            String url = s.getStreamUrl();
            if (url == null || !url.contains("backblazeb2.com")) continue;
            boolean stillOnB2 = liveKeys.stream()
                    .anyMatch(k -> url.endsWith("/" + k) || url.equals(backblazeB2Service.buildObjectUrl(k)));
            if (!stillOnB2) {
                songRepository.delete(s);
            }
        }

        List<Song> remaining = songRepository.findAll();
        Set<String> existingUrls = remaining.stream()
                .map(Song::getStreamUrl)
                .filter(u -> u != null)
                .collect(Collectors.toSet());

        for (S3Object obj : objects) {
            String key = obj.key();
            String url = backblazeB2Service.buildObjectUrl(key);
            boolean alreadyExists = existingUrls.stream().anyMatch(u -> u.endsWith("/" + key) || u.equals(url));
            if (alreadyExists) continue;

            String fileName = key.contains("/") ? key.substring(key.lastIndexOf('/') + 1) : key;
            int dotIdx = fileName.lastIndexOf('.');
            String ext = dotIdx != -1 ? fileName.substring(dotIdx + 1).toLowerCase() : "mp3";
            String baseName = dotIdx != -1 ? fileName.substring(0, dotIdx) : fileName;

            String artist = "Backblaze Cloud";
            String title = baseName.replace('_', ' ').trim();
            if (baseName.contains(" - ")) {
                String[] parts = baseName.split(" - ", 2);
                artist = parts[0].trim();
                title = parts[1].trim();
            }

            Song song = Song.builder()
                    .title(title.isEmpty() ? fileName : title)
                    .artist(artist)
                    .album("Cloud Storage")
                    .genre("Pop")
                    .streamUrl(url)
                    .fileSize(obj.size() != null ? obj.size() : 0L)
                    .format(ext)
                    .uploadedBy("backblaze-b2")
                    .createdAt(obj.lastModified() != null ? obj.lastModified().toEpochMilli() : now)
                    .build();
            songRepository.save(song);
        }
    }

    /**
     * Lấy danh sách tất cả bài hát trên Cloud (tự động tạo Presigned URL cho Bucket Private)
     */
    @GetMapping("/songs")
    public ResponseEntity<List<Song>> getAllSongs(HttpServletRequest request) {
        syncFromBackblazeIfNeeded();
        List<Song> songs = songRepository.findAllByOrderByCreatedAtDesc()
                .stream()
                .map(s -> withSignedUrls(s, request))
                .toList();
        return ResponseEntity.ok(songs);
    }

    /**
     * Lấy chi tiết bài hát theo ID
     */
    @GetMapping("/songs/{id}")
    public ResponseEntity<?> getSongById(@PathVariable Long id, HttpServletRequest request) {
        return songRepository.findById(id)
                .map(s -> withSignedUrls(s, request))
                .map(ResponseEntity::ok)
                .orElse(ResponseEntity.notFound().build());
    }

    private Song withSignedUrls(Song s, HttpServletRequest request) {
        String streamUrl = backblazeB2Service.generatePresignedUrl(s.getStreamUrl());
        String coverUrl = backblazeB2Service.generatePresignedUrl(s.getCoverUrl());

        if (request != null && streamUrl != null && streamUrl.startsWith("http://localhost:8080/api/files/")) {
            String base = request.getScheme() + "://" + request.getServerName() + ":" + request.getServerPort();
            streamUrl = streamUrl.replace("http://localhost:8080", base);
        }

        return Song.builder()
                .id(s.getId())
                .title(s.getTitle())
                .artist(s.getArtist())
                .album(s.getAlbum())
                .genre(s.getGenre())
                .streamUrl(streamUrl)
                .coverUrl(coverUrl)
                .durationMs(s.getDurationMs())
                .fileSize(s.getFileSize())
                .format(s.getFormat())
                .uploadedBy(s.getUploadedBy())
                .createdAt(s.getCreatedAt())
                .build();
    }

    /**
     * Endpoint phát nhạc hỗ trợ Range Request (Seek Bar / Tua nhạc)
     * khi chạy ở chế độ lưu trữ cục bộ
     */
    @GetMapping("/files/**")
    public ResponseEntity<ResourceRegion> streamMockFile(HttpServletRequest request,
                                                         @RequestHeader HttpHeaders headers) throws IOException {
        String path = request.getRequestURI().replaceFirst("^/api/files/", "");
        File file = new File(mockStorageDir, path);

        if (!file.exists()) {
            return ResponseEntity.notFound().build();
        }

        Resource resource = new FileSystemResource(file);
        long contentLength = file.length();
        HttpRange range = headers.getRange().isEmpty() ? null : headers.getRange().get(0);

        ResourceRegion region;
        if (range != null) {
            long start = range.getRangeStart(contentLength);
            long end = range.getRangeEnd(contentLength);
            long rangeLength = Math.min(1024 * 1024, end - start + 1); // 1MB chunk
            region = new ResourceRegion(resource, start, rangeLength);
            return ResponseEntity.status(HttpStatus.PARTIAL_CONTENT)
                    .contentType(MediaTypeFactory.getMediaType(resource).orElse(MediaType.APPLICATION_OCTET_STREAM))
                    .body(region);
        } else {
            long rangeLength = Math.min(1024 * 1024, contentLength);
            region = new ResourceRegion(resource, 0, rangeLength);
            return ResponseEntity.status(HttpStatus.OK)
                    .contentType(MediaTypeFactory.getMediaType(resource).orElse(MediaType.APPLICATION_OCTET_STREAM))
                    .body(region);
        }
    }
}
