package com.wavebox.controller;

import com.wavebox.service.BackblazeB2Service;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.*;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Quản lý trực tiếp các file nhạc nằm trên đĩa của host.
 *
 * <p>Backend đã có {@code /api/admin/songs/*} để thao tác trên bản ghi Database.
 * Controller này bổ sung phần quản lý *file vật lý* trong thư mục storage:
 * liệt kê, xoá file rời (file không còn bản ghi trong DB) và tải file về máy.
 * Đây là phần GUI quản lý file nhạc trên host dùng đến.
 */
@RestController
@RequestMapping("/api/admin/files")
@CrossOrigin(origins = "*")
public class AdminFileController {

    @Autowired
    private BackblazeB2Service backblazeB2Service;

    /**
     * Liệt kê file trong thư mục storage của host.
     *
     * @param folder "songs" (mặc định) hoặc "covers"
     */
    @GetMapping
    @PreAuthorize("hasAuthority('ROLE_ADMIN')")
    public ResponseEntity<?> list(@RequestParam(value = "folder", defaultValue = "songs") String folder) {
        String safeFolder = sanitizeFolder(folder);
        if (safeFolder == null) {
            return ResponseEntity.badRequest().body(Map.of("message", "Thư mục không hợp lệ"));
        }
        try {
            Path root = storageRoot();
            Path dir = root.resolve(safeFolder);
            List<Map<String, Object>> items = new ArrayList<>();
            if (Files.isDirectory(dir)) {
                try (var stream = Files.list(dir)) {
                    stream.filter(Files::isRegularFile)
                            .sorted(Comparator.comparingLong(p -> p.toFile().lastModified()))
                            .forEach(p -> {
                                Map<String, Object> m = new HashMap<>();
                                m.put("name", p.getFileName().toString());
                                m.put("folder", safeFolder);
                                m.put("size", p.toFile().length());
                                m.put("modified", p.toFile().lastModified());
                                m.put("key", safeFolder + "/" + p.getFileName());
                                items.add(m);
                            });
                }
            }
            return ResponseEntity.ok(Map.of(
                    "root", root.toString(),
                    "folder", safeFolder,
                    "items", items
            ));
        } catch (IOException e) {
            return ResponseEntity.status(500).body(Map.of("message", "Không đọc được thư mục storage"));
        }
    }

    /**
     * Xoá một file vật lý khỏi storage. File vẫn còn bản ghi trong Database
     * sẽ được gỡ liên kết; GUI hiển thị cảnh báo trước khi gọi.
     */
    @DeleteMapping("/{folder}/{name}")
    @PreAuthorize("hasAuthority('ROLE_ADMIN')")
    public ResponseEntity<?> delete(@PathVariable String folder, @PathVariable String name) {
        String safeFolder = sanitizeFolder(folder);
        if (safeFolder == null || name.contains("/") || name.contains("\\") || name.contains("..")) {
            return ResponseEntity.badRequest().body(Map.of("message", "Đường dẫn file không hợp lệ"));
        }
        try {
            Path root = storageRoot();
            Path target = root.resolve(safeFolder).resolve(name).normalize();
            // Chặn path traversal: file phải nằm trong thư mục storage.
            if (!target.getParent().toRealPath().startsWith(root.toRealPath())) {
                return ResponseEntity.badRequest().body(Map.of("message", "Đường dẫn file không hợp lệ"));
            }
            if (!Files.exists(target)) {
                return ResponseEntity.status(404).body(Map.of("message", "Không tìm thấy file"));
            }
            long size = Files.size(target);
            Files.delete(target);
            return ResponseEntity.ok(Map.of(
                    "message", "Đã xoá file",
                    "name", name,
                    "folder", safeFolder,
                    "freedBytes", size
            ));
        } catch (IOException e) {
            return ResponseEntity.status(500).body(Map.of("message", "Không xoá được file"));
        }
    }

    /**
     * Thống kê dung lượng storage: tổng số file nhạc, số ảnh bìa và tổng dung lượng.
     */
    @GetMapping("/stats")
    @PreAuthorize("hasAuthority('ROLE_ADMIN')")
    public ResponseEntity<?> stats() {
        try {
            Path root = storageRoot();
            long audioCount = 0, audioBytes = 0, coverCount = 0, coverBytes = 0;
            Path songsDir = root.resolve("songs");
            if (Files.isDirectory(songsDir)) {
                try (var s = Files.list(songsDir)) {
                    for (Path p : s.filter(Files::isRegularFile).toList()) {
                        audioCount++;
                        audioBytes += Files.size(p);
                    }
                }
            }
            Path coversDir = root.resolve("covers");
            if (Files.isDirectory(coversDir)) {
                try (var s = Files.list(coversDir)) {
                    for (Path p : s.filter(Files::isRegularFile).toList()) {
                        coverCount++;
                        coverBytes += Files.size(p);
                    }
                }
            }
            return ResponseEntity.ok(Map.of(
                    "root", root.toString(),
                    "audioCount", audioCount,
                    "audioBytes", audioBytes,
                    "coverCount", coverCount,
                    "coverBytes", coverBytes
            ));
        } catch (IOException e) {
            return ResponseEntity.status(500).body(Map.of("message", "Không đọc được storage"));
        }
    }

    private Path storageRoot() {
        // mockStorageDir là đường dẫn tương đối so với thư mục chạy của backend.
        String dir = System.getProperty("wavebox.storage.dir");
        if (dir == null || dir.isBlank()) {
            dir = System.getenv().getOrDefault("B2_MOCK_STORAGE_DIR", "./data/cloud_mock");
        }
        return Paths.get(dir).toAbsolutePath().normalize();
    }

    private String sanitizeFolder(String folder) {
        if (folder == null) return null;
        String f = folder.trim().toLowerCase();
        return (f.equals("songs") || f.equals("covers")) ? f : null;
    }
}
