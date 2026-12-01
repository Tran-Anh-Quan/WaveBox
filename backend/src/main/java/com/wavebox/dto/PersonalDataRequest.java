package com.wavebox.dto;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import com.fasterxml.jackson.databind.JsonNode;

/** Không bind userId/ownerId/filePath; whitelist từng mutation trong service. */
@JsonIgnoreProperties(ignoreUnknown = true)
public record PersonalDataRequest(String playlistUuid, Long localId, String name, String description,
        String coverUrl, Long songId, JsonNode fav, String op, Long playedAt, Long durationPlayedMs,
        Long createdAt, String operationId) {
    public boolean favoriteValue() {
        if (fav != null && fav.isBoolean()) return fav.booleanValue();
        if (fav != null && fav.isIntegralNumber() && (fav.bigIntegerValue().equals(java.math.BigInteger.ZERO)
                || fav.bigIntegerValue().equals(java.math.BigInteger.ONE))) return fav.intValue() == 1;
        throw new IllegalArgumentException("fav phải là boolean hoặc số nguyên 0/1");
    }
}
