package com.wavebox.controller;

import com.wavebox.model.Song;
import com.wavebox.repository.*;
import com.wavebox.security.JwtUtils;
import com.wavebox.service.BackblazeB2Service;
import org.springframework.core.io.support.ResourceRegion;
import org.springframework.core.io.FileSystemResource;
import org.springframework.http.*;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import java.io.IOException;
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
        if (s.getStorageKey() != null && !s.getStorageKey().isBlank()) {
            // Bucket private: chuyển hướng tới presigned URL (TTL 2 giờ), không lộ credential.
            return ResponseEntity.status(HttpStatus.FOUND)
                    .header(HttpHeaders.LOCATION, storage.presignedUrlForKey(s.getStorageKey()))
                    .header(HttpHeaders.CACHE_CONTROL, "no-store")
                    .build();
        }
        var resource = new FileSystemResource(storage.localAudio(s.getStreamUrl()));
        long length = resource.contentLength();
        var builder = ResponseEntity.ok().header(HttpHeaders.ACCEPT_RANGES, "bytes")
                .contentType(MediaTypeFactory.getMediaType(resource).orElse(MediaType.APPLICATION_OCTET_STREAM));
        String range = headers.getFirst(HttpHeaders.RANGE);
        if (range == null) return builder.contentLength(length).body(resource);
        try {
            var ranges = HttpRange.parseRanges(range);
            if (ranges.size() != 1 || length == 0) throw new IllegalArgumentException();
            long start = ranges.get(0).getRangeStart(length), end = ranges.get(0).getRangeEnd(length);
            if (start >= length || start > end) throw new IllegalArgumentException();
            byte[] segment;
            try (var input = resource.getInputStream()) {
                input.skipNBytes(start);
                segment = input.readNBytes(Math.toIntExact(end - start + 1));
            }
            return ResponseEntity.status(206).header(HttpHeaders.ACCEPT_RANGES, "bytes")
                    .header(HttpHeaders.CONTENT_RANGE, "bytes " + start + "-" + end + "/" + length)
                    .contentType(MediaTypeFactory.getMediaType(resource).orElse(MediaType.APPLICATION_OCTET_STREAM))
                    .contentLength(segment.length).body(segment);
        } catch (IllegalArgumentException ex) {
            return ResponseEntity.status(416).header(HttpHeaders.CONTENT_RANGE, "bytes */" + length)
                    .header(HttpHeaders.ACCEPT_RANGES, "bytes").build();
        }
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
}
