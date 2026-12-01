package com.wavebox.controller;

import com.wavebox.service.B2SongImportService;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.security.Principal;
import java.util.Map;

@RestController
@RequestMapping("/api/admin/storage")
public class AdminStorageImportController {

    private final B2SongImportService importService;

    public AdminStorageImportController(B2SongImportService importService) {
        this.importService = importService;
    }

    /** Quét bucket B2 private và thêm các bài mới vào bảng songs (idempotent theo storage_key). */
    @PostMapping("/import")
    @PreAuthorize("hasAuthority('ROLE_ADMIN')")
    public ResponseEntity<?> importFromBucket(Principal principal) {
        var result = importService.importAll(principal.getName());
        return ResponseEntity.ok(Map.of(
                "message", "Đã quét bucket B2",
                "scanned", result.scanned(),
                "inserted", result.inserted(),
                "skipped", result.skipped(),
                "failed", result.failed()));
    }
}
