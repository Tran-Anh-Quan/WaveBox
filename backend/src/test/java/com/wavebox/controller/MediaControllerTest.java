package com.wavebox.controller;

import com.wavebox.common.exception.GlobalExceptionHandler;
import com.wavebox.model.Song;
import com.wavebox.repository.*;
import com.wavebox.security.JwtUtils;
import com.wavebox.service.BackblazeB2Service;
import org.junit.jupiter.api.*;
import org.junit.jupiter.api.io.TempDir;
import org.springframework.test.util.ReflectionTestUtils;
import org.springframework.test.web.servlet.*;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import java.nio.file.*;
import java.util.Optional;
import static org.mockito.Mockito.*;
import static org.assertj.core.api.Assertions.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

class MediaControllerTest {
    @TempDir Path root;
    private MockMvc mvc;
    private SongRepository songs;
    private BackblazeB2Service storage;
    private byte[] bytes;
    @BeforeEach void setup() throws Exception {
        songs = mock(SongRepository.class);
        storage = new BackblazeB2Service(null, null);
        ReflectionTestUtils.setField(storage, "localEnabled", true);
        ReflectionTestUtils.setField(storage, "mockStorageDir", root.toString());
        bytes = new byte[2 * 1024 * 1024 + 3];
        for (int i = 0; i < bytes.length; i++) bytes[i] = (byte) (i % 251);
        Files.createDirectories(root.resolve("songs"));
        Files.write(root.resolve("songs/test.mp3"), bytes);
        when(songs.findById(1L)).thenReturn(Optional.of(Song.builder().id(1L).title("Nhạc/\r\nTest")
                .streamUrl("http://localhost:8080/api/files/songs/test.mp3").build()));
        mvc = MockMvcBuilders.standaloneSetup(new MediaController(songs, mock(UserRepository.class), new JwtUtils(), storage))
                .setControllerAdvice(new GlobalExceptionHandler()).build();
    }
    @Test void fullBodyIsNotCappedAt1MB() throws Exception {
        mvc.perform(get("/api/songs/1/stream")).andExpect(status().isOk())
                .andExpect(header().string("Accept-Ranges", "bytes"))
                .andExpect(header().longValue("Content-Length", bytes.length)).andExpect(content().bytes(bytes));
    }
    @Test void rangesAnd416() throws Exception {
        mvc.perform(get("/api/songs/1/stream").header("Range", "bytes=100-1123"))
                .andExpect(status().isPartialContent()).andExpect(header().string("Content-Range", "bytes 100-1123/" + bytes.length))
                .andExpect(content().bytes(java.util.Arrays.copyOfRange(bytes, 100, 1124)));
        for (String invalid : new String[]{"bytes=999999999-", "invalid", "bytes=0-1,4-5"}) {
            mvc.perform(get("/api/songs/1/stream").header("Range", invalid)).andExpect(status().isRequestedRangeNotSatisfiable())
                    .andExpect(header().string("Content-Range", "bytes */" + bytes.length));
        }
    }
    @Test void missingFileAndTraversal() throws Exception {
        Files.delete(root.resolve("songs/test.mp3"));
        mvc.perform(get("/api/songs/1/stream")).andExpect(status().isNotFound());
        when(songs.findById(1L)).thenReturn(Optional.of(Song.builder().streamUrl("http://localhost:8080/api/files/../secret").build()));
        mvc.perform(get("/api/songs/1/stream")).andExpect(status().isNotFound());
    }
    @Test void privateB2SongRedirectsToPresignedUrlWithoutCaching() throws Exception {
        var presignStorage = mock(BackblazeB2Service.class);
        // Kịch bản "file nằm trong bucket B2 riêng": chỉ khi backend thực sự
        // kết nối B2 thì mới chuyển hướng sang presigned URL. Ở chế độ local
        // storage, storageKey vẫn có nhưng phải phục vụ trực tiếp từ đĩa.
        when(presignStorage.isConnectedToB2()).thenReturn(true);
        when(presignStorage.presignedUrlForKey("songs/private.mp3")).thenReturn("https://signed.example/songs/private.mp3?X-Amz=1");
        when(songs.findById(2L)).thenReturn(Optional.of(Song.builder().id(2L).title("Private")
                .streamUrl("https://f005.example/file/b/songs/private.mp3").storageKey("songs/private.mp3").build()));
        var local = MockMvcBuilders.standaloneSetup(new MediaController(songs, mock(UserRepository.class), new JwtUtils(), presignStorage)).build();
        local.perform(get("/api/songs/2/stream")).andExpect(status().isFound())
                .andExpect(header().string("Location", "https://signed.example/songs/private.mp3?X-Amz=1"))
                .andExpect(header().string("Cache-Control", "no-store"));
    }

    @Test void downloadHasSafeAttachmentAndFullBody() throws Exception {
        var response = mvc.perform(get("/api/songs/1/download")).andExpect(status().isOk())
                .andExpect(content().bytes(bytes)).andReturn().getResponse();
        assertThat(response.getHeader("Content-Disposition")).startsWith("attachment;").doesNotContain("\r", "\n");
    }

    @Test void largeFileRangeIsStreamedWithoutBufferingWholeFile() throws Exception {
        // File .m4a/.flac vài chục MB: phải trả đúng vùng byte yêu cầu mà không
        // nạp toàn bộ file vào RAM, nếu không trình phát sẽ timeout.
        byte[] big = new byte[6 * 1024 * 1024];
        for (int i = 0; i < big.length; i++) big[i] = (byte) (i % 251);
        Files.write(root.resolve("songs/big.m4a"), big);
        when(songs.findById(3L)).thenReturn(Optional.of(Song.builder().id(3L).title("Big")
                .streamUrl("http://localhost:8080/api/files/songs/big.m4a").build()));
        mvc.perform(get("/api/songs/3/stream").header("Range", "bytes=1048576-2097151"))
                .andExpect(status().isPartialContent())
                .andExpect(header().string("Content-Range", "bytes 1048576-2097151/" + big.length))
                .andExpect(header().longValue("Content-Length", 1048576))
                .andExpect(content().bytes(java.util.Arrays.copyOfRange(big, 1048576, 2097152)));
    }
}
