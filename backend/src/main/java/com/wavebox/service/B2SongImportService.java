package com.wavebox.service;

import com.mpatric.mp3agic.ID3v1;
import com.mpatric.mp3agic.ID3v2;
import com.mpatric.mp3agic.Mp3File;
import com.wavebox.model.Song;
import com.wavebox.repository.SongRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import software.amazon.awssdk.services.s3.model.S3Object;

import java.io.File;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.Locale;

/**
 * Import các file âm thanh/video đang có trong bucket B2 private vào bảng songs.
 * - Idempotent theo storage_key (object key).
 * - Đọc ID3 (mp3) để lấy title/artist/album/duration; mp4/m4a dùng metadata từ tên file.
 * - Không log URL, credential, presigned URL hay nội dung file.
 */
@Service
public class B2SongImportService {

    private static final Logger log = LoggerFactory.getLogger(B2SongImportService.class);
    private static final String FOLDER_PREFIX = "songs/";

    private final BackblazeB2Service storage;
    private final SongRepository songs;
    private final AudioTranscodeService transcode;

    public B2SongImportService(BackblazeB2Service storage, SongRepository songs, AudioTranscodeService transcode) {
        this.storage = storage;
        this.songs = songs;
        this.transcode = transcode;
    }

    public record Result(int scanned, int inserted, int skipped, int failed) {}

    @Transactional
    public Result importAll(String adminEmail) {
        List<S3Object> objects = storage.listAudioObjects();
        int inserted = 0, skipped = 0, failed = 0;
        for (S3Object obj : objects) {
            String key = obj.key();
            if (key == null || !key.startsWith(FOLDER_PREFIX) || key.startsWith("covers/") || key.contains("..")) {
                skipped++;
                continue;
            }
            if (songs.findByStorageKey(key).isPresent()) {
                skipped++;
                continue;
            }
            try {
                Song song = buildSong(key, obj.size(), adminEmail, readTags(key));
                // File .m4a chứa ALAC không phát được trên Android (không có
                // decoder audio/alac). Ghi nhận codec thật để admin biết cần
                // transcode; file gốc trên bucket vẫn được giữ nguyên.
                song.setFormat(resolveFormat(song.getFormat(), key));
                songs.save(song);
                inserted++;
            } catch (Exception e) {
                // Không log message vì có thể chứa thông tin object; chỉ ghi loại lỗi.
                log.warn("B2 import: bỏ qua một object do lỗi {}", e.getClass().getSimpleName());
                failed++;
            }
        }
        log.info("B2 import: quét {} object, thêm {}, bỏ qua {}, lỗi {}", objects.size(), inserted, skipped, failed);
        return new Result(objects.size(), inserted, skipped, failed);
    }

    /** Đọc ID3 từ file mp3 trên B2. Trả null nếu không phải mp3 hoặc không đọc được. */
    Id3Tags readTags(String key) {
        if (!key.toLowerCase(Locale.ROOT).endsWith(".mp3")) return null;
        File temp = null;
        try {
            byte[] data = storage.downloadBytes(key);
            temp = File.createTempFile("wavebox_import_", ".mp3");
            Files.write(temp.toPath(), data);
            Mp3File mp3 = new Mp3File(temp.getAbsolutePath());
            String title = null, artist = null, album = null, genre = null;
            if (mp3.hasId3v2Tag()) {
                ID3v2 t = mp3.getId3v2Tag();
                title = t.getTitle(); artist = t.getArtist(); album = t.getAlbum(); genre = t.getGenreDescription();
            } else if (mp3.hasId3v1Tag()) {
                ID3v1 t = mp3.getId3v1Tag();
                title = t.getTitle(); artist = t.getArtist(); album = t.getAlbum(); genre = t.getGenreDescription();
            }
            return new Id3Tags(clean(title), clean(artist), clean(album), clean(genre), mp3.getLengthInMilliseconds());
        } catch (Exception e) {
            log.warn("B2 import: không đọc được ID3, dùng tên file ({})", e.getClass().getSimpleName());
            return null;
        } finally {
            if (temp != null) temp.delete();
        }
    }

    record Id3Tags(String title, String artist, String album, String genre, long durationMs) {}

    /**
     * Xác định định dạng thực tế của object để client hiển thị đúng.
     *
     * <p>Với file .m4a, ta kiểm tra codec trong container MP4: nếu là ALAC thì
     * ghi nhận là "alac" thay vì "m4a", để admin GUI hiển thị cảnh báo codec
     * không được hỗ trợ thay vì im lặng khi phát.
     */
    private String resolveFormat(String declaredFormat, String key) {
        if (declaredFormat == null || !"m4a".equals(declaredFormat.toLowerCase(Locale.ROOT))) {
            return declaredFormat;
        }
        try {
            var bytes = storage.downloadBytes(key);
            Path temp = Files.createTempFile("wavebox_fmt_", ".m4a");
            try {
                Files.write(temp, bytes);
                if (AudioTranscodeService.isAlacM4a(temp)) return "alac";
            } finally {
                Files.deleteIfExists(temp);
            }
        } catch (Exception e) {
            log.warn("B2 import: không xác định được codec của object ({})", e.getClass().getSimpleName());
        }
        return declaredFormat;
    }

    Song buildSong(String key, Long size, String adminEmail, Id3Tags tags) {
        String fileName = key.substring(key.lastIndexOf('/') + 1);
        String base = fileName.replaceAll("\\.[^.]+$", "");
        String ext = fileName.contains(".")
                ? fileName.substring(fileName.lastIndexOf('.') + 1).toLowerCase(Locale.ROOT) : "mp3";

        String title = base, artist = "Unknown Artist", album = "Single", genre = null;
        long duration = 0L;
        if (base.contains(" - ")) {
            String[] parts = base.split(" - ");
            if (!parts[0].isBlank()) artist = parts[0].trim();
            if (parts.length > 1 && !parts[1].isBlank()) title = parts[1].trim();
        }
        if (tags != null) {
            if (tags.title() != null) title = tags.title();
            if (tags.artist() != null) artist = tags.artist();
            if (tags.album() != null) album = tags.album();
            genre = tags.genre();
            duration = tags.durationMs();
        }
        return Song.builder()
                .title(title.isBlank() ? fileName : title)
                .artist(artist)
                .album(album)
                .genre(genre)
                .storageKey(key)
                // stream_url NOT NULL: tham chiếu URL B2; bucket private nên phát qua presign theo storage_key.
                .streamUrl(storage.buildObjectUrl(key))
                .durationMs(duration)
                .fileSize(size == null ? 0L : size)
                .format(ext)
                .uploadedBy(adminEmail)
                .build();
    }

    private static String clean(String v) {
        return v == null || v.isBlank() ? null : v.trim();
    }
}
