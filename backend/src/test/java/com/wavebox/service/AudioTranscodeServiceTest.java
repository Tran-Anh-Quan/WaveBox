package com.wavebox.service;

import org.junit.jupiter.api.Test;

import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.charset.StandardCharsets;

import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * Kiểm tra việc nhận diện ALAC trong file .m4a.
 *
 * <p>Đây là kiểm tra quyết định việc backend có transcode file sang AAC hay
 * không. Nếu nhận diện sai thì:
 * - false negative: file ALAC vẫn được lưu nguyên -&gt; client phát im lặng.
 * - false positive: file AAC bị transcode lại -&gt; tốn tài nguyên, mất chất lượng.
 */
class AudioTranscodeServiceTest {

    /** Tạo file MP4 tối thiểu với sample entry audio cho trước. */
    private static Path writeM4a(String name, String sampleEntryType) throws Exception {
        Path dir = Files.createTempDirectory("wavebox_codec_");
        Path file = dir.resolve(name);

        // ftyp box
        byte[] ftyp = new byte[16];
        ftyp[3] = 16; // size
        System.arraycopy("ftyp".getBytes(StandardCharsets.ISO_8859_1), 0, ftyp, 4, 4);
        System.arraycopy("M4A ".getBytes(StandardCharsets.ISO_8859_1), 0, ftyp, 8, 4);

        // stsd box: size(4) 'stsd'(4) ver+flags(4) entry_count(4) + entry[ size(4) type(4) ]
        byte[] stsd = new byte[28];
        int size = stsd.length;
        stsd[0] = (byte) (size >>> 24);
        stsd[1] = (byte) (size >>> 16);
        stsd[2] = (byte) (size >>> 8);
        stsd[3] = (byte) size;
        System.arraycopy("stsd".getBytes(StandardCharsets.ISO_8859_1), 0, stsd, 4, 4);
        // entry_count = 1
        stsd[11] = 1;
        // sample entry size = 12
        stsd[16] = 12;
        System.arraycopy(sampleEntryType.getBytes(StandardCharsets.ISO_8859_1), 0, stsd, 20, 4);

        byte[] out = new byte[ftyp.length + stsd.length];
        System.arraycopy(ftyp, 0, out, 0, ftyp.length);
        System.arraycopy(stsd, 0, out, ftyp.length, stsd.length);
        Files.write(file, out);
        return file;
    }

    @Test
    void alacSampleEntry_isDetected() throws Exception {
        Path file = writeM4a("alac.m4a", "alac");
        assertTrue(AudioTranscodeService.isAlacM4a(file), "File ALAC phải được nhận diện");
    }

    @Test
    void aacSampleEntry_isNotAlac() throws Exception {
        Path file = writeM4a("aac.m4a", "mp4a");
        assertFalse(AudioTranscodeService.isAlacM4a(file), "File AAC không được nhận là ALAC");
    }

    @Test
    void nonMp4File_isNotAlac() throws Exception {
        Path file = Files.createTempFile("wavebox_not_mp4_", ".m4a");
        Files.write(file, "this is definitely not an mp4 container".getBytes(StandardCharsets.UTF_8));
        assertFalse(AudioTranscodeService.isAlacM4a(file));
    }

    @Test
    void alacStringOutsideSampleEntry_doesNotFalsePositive() throws Exception {
        // Box stsd có sample entry 'mp4a' nhưng chuỗi "alac" nằm ở vùng khác
        // (ví dụ metadata) -> không được báo nhầm là ALAC.
        Path dir = Files.createTempDirectory("wavebox_codec_meta_");
        Path file = dir.resolve("meta.m4a");
        byte[] base = Files.readAllBytes(writeM4a("base.m4a", "mp4a"));
        byte[] out = new byte[base.length + 32];
        System.arraycopy(base, 0, out, 0, base.length);
        System.arraycopy("alac".getBytes(StandardCharsets.ISO_8859_1), 0,
                out, base.length + 4, 4);
        Files.write(file, out);
        assertFalse(AudioTranscodeService.isAlacM4a(file),
                "Chuỗi 'alac' ngoài sample entry không được nhận nhầm");
    }
}