package com.wavebox.controller;

import com.wavebox.model.Song;
import com.wavebox.repository.*;
import com.wavebox.security.JwtUtils;
import com.wavebox.service.BackblazeB2Service;
import org.springframework.core.io.AbstractResource;
import org.springframework.core.io.FileSystemResource;
import org.springframework.core.io.Resource;
import org.springframework.http.*;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import java.io.FileNotFoundException;
import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.security.Principal;
import java.util.Map;

@RestController
@RequestMapping("/api/songs")
public class MediaController {
    private final SongRepository songs;
    private final UserRepository users;
    private final JwtUtils jwt;
    private final BackblazeB2Service storage;
    public MediaController(SongRepository songs, UserRepository users, JwtUtils jwt, BackblazeB2Service storage) {
        this.songs = songs; this.users = users; this.jwt = jwt; this.storage = storage;
    }
    private Song song(long id) {
        if (id <= 0) throw new IllegalArgumentException();
        return songs.findById(id).orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND));
    }
    @GetMapping("/{id}/stream-token")
    public Map<String, Object> token(@PathVariable long id, Principal principal) {
        song(id);
        var user = users.findByEmail(principal.getName()).orElseThrow(() -> new ResponseStatusException(HttpStatus.UNAUTHORIZED));
        if (user.getUuid() == null || user.getUuid().isBlank()) throw new ResponseStatusException(HttpStatus.UNAUTHORIZED);
        String token = jwt.generateStreamToken(user.getUuid(), id);
        return Map.of("streamToken", token, "expiresAt", jwt.parseStreamClaims(token, id).getExpiration().getTime());
    }
    @GetMapping("/{id}/stream")
    public ResponseEntity<?> stream(@PathVariable long id, @RequestHeader HttpHeaders headers) throws IOException {
        Song s = song(id);
        // Chỉ dùng đường dẫn presigned khi thực sự đang dùng B2 cloud.
        // Ở chế độ local storage, storageKey vẫn được giữ để tra cứu file trên
        // đĩa, nhưng không có presigner -> phải phục vụ trực tiếp từ filesystem.
        if (storage.isConnectedToB2()
                && s.getStorageKey() != null && !s.getStorageKey().isBlank()) {
            // Bucket private: chuyển hướng tới presigned URL (TTL 2 giờ), không lộ credential.
            return ResponseEntity.status(HttpStatus.FOUND)
                    .header(HttpHeaders.LOCATION, storage.presignedUrlForKey(s.getStorageKey()))
                    .header(HttpHeaders.CACHE_CONTROL, "no-store")
                    .build();
        }
        var resource = new FileSystemResource(storage.localAudio(s.getStreamUrl()));
        long length = resource.contentLength();
        var contentType = MediaTypeFactory.getMediaType(resource).orElse(MediaType.APPLICATION_OCTET_STREAM);
        String range = headers.getFirst(HttpHeaders.RANGE);
        if (range == null) {
            return ResponseEntity.ok()
                    .header(HttpHeaders.ACCEPT_RANGES, "bytes")
                    .contentType(contentType)
                    .contentLength(length)
                    .body(resource);
        }
        try {
            var ranges = HttpRange.parseRanges(range);
            if (ranges.size() != 1 || length == 0) throw new IllegalArgumentException();
            long start = ranges.get(0).getRangeStart(length), end = ranges.get(0).getRangeEnd(length);
            if (start >= length || start > end) throw new IllegalArgumentException();
            // Trả về đúng vùng byte yêu cầu và **stream thẳng từ file**, không
            // nạp toàn bộ file vào RAM.
            //
            // Trước đây đoạn này đọc hết file bằng `readNBytes(...)`. Với file
            // .m4a/.flac vài chục MB, mỗi request (ExoPlayer gửi `Range: bytes=0-`
            // rồi các range tiếp theo) đều tốn hàng giây và vài chục MB heap ->
            // player timeout, hiện tượng "không phát được". `ResourceRegion` để
            // Spring stream đúng vùng cần đọc, byte đầu tiên về tới client ngay.
            var region = new RangeResource(resource, start, end - start + 1);
            return ResponseEntity.status(HttpStatus.PARTIAL_CONTENT)
                    .header(HttpHeaders.ACCEPT_RANGES, "bytes")
                    .header(HttpHeaders.CONTENT_RANGE, "bytes " + start + "-" + end + "/" + length)
                    .contentType(contentType)
                    .contentLength(end - start + 1)
                    .body(region);
        } catch (IllegalArgumentException ex) {
            return ResponseEntity.status(HttpStatus.REQUESTED_RANGE_NOT_SATISFIABLE)
                    .header(HttpHeaders.CONTENT_RANGE, "bytes */" + length)
                    .header(HttpHeaders.ACCEPT_RANGES, "bytes")
                    .build();
        }
    }
    /**
     * Phục vụ ảnh bìa từ storage local.
     *
     * <p>Ở chế độ local storage, backend trả về đường dẫn tương đối
     * {@code /api/songs/{id}/cover} để client ở máy khác ghép được với base
     * URL của nó. Endpoint này ánh xạ về file trong thư mục
     * {@code covers/} của storage.
     */
    @GetMapping("/{id}/cover")
    public ResponseEntity<?> cover(@PathVariable long id) throws IOException {
        Song s = song(id);
        String coverUrl = s.getCoverUrl();
        if (coverUrl == null || coverUrl.isBlank()) {
            return ResponseEntity.notFound().build();
        }
        var resource = new FileSystemResource(storage.localCover(coverUrl));
        return ResponseEntity.ok()
                .contentLength(resource.contentLength())
                .contentType(MediaTypeFactory.getMediaType(resource).orElse(MediaType.APPLICATION_OCTET_STREAM))
                .body(resource);
    }
    @GetMapping("/{id}/download")
    public ResponseEntity<?> download(@PathVariable long id) throws IOException {
        Song song = song(id);
        var resource = new FileSystemResource(storage.localAudio(song.getStreamUrl()));
        String title = song.getTitle() == null ? "audio" : song.getTitle();
        title = title.replaceAll("[\\p{Cntrl}\\\\/:*?\"<>|]", "_");
        if (title.length() > 100) title = title.substring(0, 100);
        String name = resource.getFilename();
        String ext = name.substring(name.lastIndexOf('.'));
        return ResponseEntity.ok().contentLength(resource.contentLength())
                .contentType(MediaTypeFactory.getMediaType(resource).orElse(MediaType.APPLICATION_OCTET_STREAM))
                .header(HttpHeaders.CONTENT_DISPOSITION, ContentDisposition.attachment()
                        .filename(title + ext, StandardCharsets.UTF_8).build().toString()).body(resource);
    }

    /**
     * Resource chỉ chứa một đoạn byte của file trên đĩa.
     *
     * <p>Dùng cho HTTP Range: {@code ResourceHttpMessageConverter} sẽ stream
     * đúng số byte yêu cầu xuống client thay vì nạp cả file vào RAM. Đây là
     * điều kiện cần để phát file nhạc lớn (.m4a/.flac vài chục MB) qua mạng
     * mà không bị treo.
     */
    static final class RangeResource extends AbstractResource {
        private final Resource source;
        private final long position;
        private final long count;

        RangeResource(Resource source, long position, long count) {
            this.source = source;
            this.position = position;
            this.count = count;
        }

        @Override
        public InputStream getInputStream() throws IOException {
            InputStream in = source.getInputStream();
            long skipped = 0;
            while (skipped < position) {
                long s = in.skip(position - skipped);
                if (s > 0) {
                    skipped += s;
                } else if (in.read() < 0) {
                    break;
                } else {
                    skipped++;
                }
            }
            return new BoundedInputStream(in, count);
        }

        @Override
        public long contentLength() {
            return count;
        }

        @Override
        public String getFilename() {
            return source.getFilename();
        }

        @Override
        public String getDescription() {
            return "RangeResource[" + position + "/" + count + "]";
        }
    }

    /** InputStream chỉ cho đọc tối đa {@code limit} byte rồi kết thúc. */
    static final class BoundedInputStream extends InputStream {
        private final InputStream delegate;
        private long remaining;

        BoundedInputStream(InputStream delegate, long limit) {
            this.delegate = delegate;
            this.remaining = limit;
        }

        @Override
        public int read() throws IOException {
            if (remaining <= 0) return -1;
            int b = delegate.read();
            if (b >= 0) remaining--;
            return b;
        }

        @Override
        public int read(byte[] b, int off, int len) throws IOException {
            if (remaining <= 0) return -1;
            int n = delegate.read(b, off, (int) Math.min(len, remaining));
            if (n > 0) remaining -= n;
            return n;
        }

        @Override
        public void close() throws IOException {
            delegate.close();
        }
    }
}
