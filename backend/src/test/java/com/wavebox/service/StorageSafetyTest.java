package com.wavebox.service;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.test.util.ReflectionTestUtils;
import software.amazon.awssdk.services.s3.S3Client;
import software.amazon.awssdk.services.s3.model.PutObjectRequest;
import software.amazon.awssdk.core.sync.RequestBody;
import java.nio.file.Path;
import static org.mockito.Mockito.*;
import static org.assertj.core.api.Assertions.*;

class StorageSafetyTest {
    @TempDir Path root;
    private BackblazeB2Service storage(S3Client client, boolean enabled) {
        var service = new BackblazeB2Service(client, null);
        ReflectionTestUtils.setField(service, "localEnabled", enabled);
        ReflectionTestUtils.setField(service, "mockStorageDir", root.toString());
        ReflectionTestUtils.setField(service, "bucketName", "test-only");
        return service;
    }
    @Test void filenameNeverBecomesStoragePath() throws Exception {
        var service = storage(null, true);
        var file = new MockMultipartFile("file", "../../secret.mp3", "audio/mpeg", new byte[]{'I','D','3',0});
        String url = service.uploadAudio(file, "songs");
        assertThat(url).doesNotContain("..").matches("http://localhost:8080/api/files/songs/[a-f0-9-]+\\.mp3");
        assertThat(service.localAudio(url)).exists();
    }
    @Test void rejectsMagicMismatchAndPathKeys() {
        var service = storage(null, true);
        var file = new MockMultipartFile("file", "evil.mp3", "audio/mpeg", new byte[]{'M','Z',0,0});
        assertThatThrownBy(() -> service.uploadAudio(file, "songs")).isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> service.uploadBytes("../secret.mp3", new byte[1], "audio/mpeg"))
                .isInstanceOf(IllegalArgumentException.class);
    }
    @Test void b2FailureNeverWritesLocalAndNoPresignFallback() {
        S3Client client = mock(S3Client.class);
        when(client.putObject(any(PutObjectRequest.class), any(RequestBody.class))).thenThrow(new RuntimeException("sensitive internal detail"));
        var service = storage(client, true);
        assertThatThrownBy(() -> service.uploadBytes("songs/test.mp3", new byte[1], "audio/mpeg"))
                .isInstanceOf(java.io.IOException.class).hasMessage("Storage không khả dụng");
        assertThat(root.resolve("songs/test.mp3")).doesNotExist();
        assertThatThrownBy(() -> service.generatePresignedUrl("private-key.mp3"))
                .isInstanceOf(org.springframework.web.server.ResponseStatusException.class);
    }
    @Test void localMustBeExplicitAndBadCoverRejected() {
        assertThatThrownBy(() -> storage(null, false).uploadBytes("songs/test.mp3", new byte[1], "audio/mpeg"))
                .isInstanceOf(java.io.IOException.class);
        assertThatThrownBy(() -> MediaValidation.cover(new byte[]{'G','I','F'}, "image/gif"))
                .isInstanceOf(IllegalArgumentException.class);
    }
}
