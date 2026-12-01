package com.wavebox.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;
import static org.assertj.core.api.Assertions.*;

class SyncReceiptExecutorTest {
    private final ObjectMapper mapper=new ObjectMapper();
    @Test void objectKeyOrderDoesNotChangeFingerprint() throws Exception {
        assertThat(SyncReceiptExecutor.fingerprint("PUSH_HISTORY",mapper.readTree("{\"songId\":1,\"nested\":{\"b\":2,\"a\":1}}")))
                .isEqualTo(SyncReceiptExecutor.fingerprint("PUSH_HISTORY",mapper.readTree("{\"nested\":{\"a\":1,\"b\":2},\"songId\":1}")));
    }
    @Test void operationOrPayloadChangeChangesFingerprint() throws Exception {
        var payload=mapper.readTree("{\"songId\":1}");
        String hash=SyncReceiptExecutor.fingerprint("PUSH_HISTORY",payload);
        assertThat(hash).hasSize(64).isNotEqualTo(SyncReceiptExecutor.fingerprint("DOWNLOAD_SONG",payload))
                .isNotEqualTo(SyncReceiptExecutor.fingerprint("PUSH_HISTORY",mapper.readTree("{\"songId\":2}")));
    }
}
