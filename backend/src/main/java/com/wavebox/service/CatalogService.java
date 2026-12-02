package com.wavebox.service;

import com.wavebox.dto.PageResponse;
import com.wavebox.dto.SongResponse;
import com.wavebox.model.Song;
import com.wavebox.repository.SongRepository;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

import java.util.Locale;
import java.util.Set;

@Service
@Transactional(readOnly = true)
public class CatalogService {
    private final SongRepository songs;
    private final BackblazeB2Service storage;
    private static final Set<String> SORTS = Set.of("id", "title", "artist", "album", "genre", "createdAt", "durationMs");

    public CatalogService(SongRepository songs, BackblazeB2Service storage) { this.songs = songs; this.storage = storage; }

    public PageResponse<SongResponse> list(String search, String genre, int page, int size,
                                           String sort, String order) {
        return query(search, genre, page, size, sort, order, 100);
    }

    public PageResponse<SongResponse> newReleases(int page, int size) {
        return query(null, null, page, size, "createdAt", "desc", 50);
    }

    private PageResponse<SongResponse> query(String search, String genre, int page, int size,
                                             String sort, String order, int maxSize) {
        if (page < 0 || size < 1 || size > maxSize || !SORTS.contains(sort)
                || !("asc".equalsIgnoreCase(order) || "desc".equalsIgnoreCase(order))) {
            throw new IllegalArgumentException("Tham số phân trang/sắp xếp không hợp lệ");
        }
        if ((search != null && search.length() > 255) || (genre != null && genre.length() > 255)) {
            throw new IllegalArgumentException("Bộ lọc tối đa 255 ký tự");
        }
        Specification<Song> spec = (root, query, cb) -> cb.conjunction();
        if (search != null && !search.isBlank()) {
            String pattern = "%" + escapeLike(search.trim().toLowerCase(Locale.ROOT)) + "%";
            spec = spec.and((root, query, cb) -> cb.like(cb.lower(root.get("title")), pattern, '\\'));
        }
        if (genre != null && !genre.isBlank()) {
            String value = genre.trim().toLowerCase(Locale.ROOT);
            spec = spec.and((root, query, cb) -> cb.equal(cb.lower(root.get("genre")), value));
        }
        Sort.Direction direction = Sort.Direction.fromString(order);
        Sort ordering = Sort.by(new Sort.Order(direction, sort));
        if (!"id".equals(sort)) ordering = ordering.and(Sort.by(direction, "id"));
        return PageResponse.from(songs.findAll(spec, PageRequest.of(page, size, ordering)).map(this::toResponse));
    }

    /**
     * Bài có storage_key (bucket private) trả presigned URL TTL 2 giờ; bài cũ giữ stream_url.
     *
     * <p>Ở chế độ local storage (không có B2), trả về **đường dẫn tương đối**
     * {@code /api/songs/{id}/stream} thay vì URL tuyệt đối trỏ về
     * {@code localhost}. Nhờ vậy client ở máy khác (điện thoại qua Tailscale
     * hay LAN) ghép được với base URL của nó, thay vì cố truy cập localhost
     * của chính thiết bị đó.
     */
    private SongResponse toResponse(Song song) {
        String key = song.getStorageKey();
        String coverKey = coverKeyOf(song.getCoverUrl());
        if (key != null && !key.isBlank() && storage != null) {
            try {
                String signedCover = coverKey == null ? song.getCoverUrl() : storage.presignedUrlForKey(coverKey);
                return SongResponse.from(song, storage.presignedUrlForKey(key), signedCover);
            } catch (RuntimeException ignored) {
                // Không lộ lỗi/URL; trả stream_url gốc.
            }
        }
        if (storage != null && !storage.isConnectedToB2()) {
            // Local storage: dùng đường dẫn tương đối do backend phục vụ.
            String cover = coverKey == null ? null : "/api/songs/" + song.getId() + "/cover";
            return SongResponse.from(song, "/api/songs/" + song.getId() + "/stream", cover);
        }
        return SongResponse.from(song);
    }

    /** Lấy object key `covers/...` từ coverUrl đã lưu (URL B2 thô hoặc đường dẫn `/covers/...`). */
    static String coverKeyOf(String coverUrl) {
        if (coverUrl == null || coverUrl.isBlank()) return null;
        int idx = coverUrl.indexOf("covers/");
        if (idx < 0) return null;
        String key = coverUrl.substring(idx);
        int q = key.indexOf('?');
        return q >= 0 ? key.substring(0, q) : key;
    }

    public SongResponse detail(long id) {
        if (id <= 0) throw new IllegalArgumentException("ID phải dương");
        return toResponse(songs.findById(id).orElseThrow(() ->
                new ResponseStatusException(HttpStatus.NOT_FOUND, "Không tìm thấy bài hát")));
    }

    static String escapeLike(String value) {
        return value.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_");
    }
}
