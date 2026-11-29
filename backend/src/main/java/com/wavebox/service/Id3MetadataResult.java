package com.wavebox.service;

import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
public class Id3MetadataResult {
    private String title;
    private String artist;
    private String album;
    private String genre;
    private long durationMs;
    private int bitrate;
    private byte[] coverArtBytes;
    private String coverArtMimeType;
    private long fileSize;
    private String format;
}
