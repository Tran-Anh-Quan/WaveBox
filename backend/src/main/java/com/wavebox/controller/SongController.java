package com.wavebox.controller;

import com.wavebox.dto.PageResponse;
import com.wavebox.dto.SongResponse;
import com.wavebox.service.CatalogService;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.io.FileSystemResource;
import org.springframework.core.io.Resource;
import org.springframework.core.io.support.ResourceRegion;
import org.springframework.http.*;
import org.springframework.web.bind.annotation.*;

import java.io.File;
import java.io.IOException;

@RestController
@RequestMapping("/api")
@CrossOrigin(origins = "*")
public class SongController {
    private final CatalogService catalog;

    public SongController(CatalogService catalog) { this.catalog = catalog; }

    @Value("${backblaze.b2.mock-storage-dir:./data/cloud_mock}")
    private String mockStorageDir;

    @GetMapping("/songs")
    public PageResponse<SongResponse> getAllSongs(
            @RequestParam(defaultValue = "") String search,
            @RequestParam(defaultValue = "") String genre,
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "20") int size,
            @RequestParam(defaultValue = "createdAt") String sort,
            @RequestParam(defaultValue = "desc") String order,
            @RequestParam(required = false) Long artistId,
            @RequestParam(required = false) Long albumId) {
        if (artistId != null || albumId != null) {
            if ((artistId != null && artistId <= 0) || (albumId != null && albumId <= 0)) {
                throw new IllegalArgumentException("ID phải dương");
            }
            throw new org.springframework.web.server.ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE,
                    "Bộ lọc quan hệ catalog chưa sẵn sàng");
        }
        return catalog.list(search, genre, page, size, sort, order);
    }

    @GetMapping("/songs/new-releases")
    public PageResponse<SongResponse> newReleases(@RequestParam(defaultValue = "0") int page,
                                                 @RequestParam(defaultValue = "20") int size) {
        return catalog.newReleases(page, size);
    }

    @GetMapping("/songs/{id}")
    public SongResponse getSongById(@PathVariable Long id) { return catalog.detail(id); }

    /* Route cũ bị đóng; media chỉ truy cập qua songId. */
    @GetMapping("/files/**")
    public ResponseEntity<ResourceRegion> streamMockFile(HttpServletRequest request,
                                                         @RequestHeader HttpHeaders headers) throws IOException {
        return ResponseEntity.notFound().build();
    }
}
