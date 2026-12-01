package com.wavebox.dto;

import com.wavebox.model.Song;

/** Snapshot scalar; không serialize entity/proxy JPA hoặc tạo URL media. */
public record SongResponse(Long id, String title, String artist, String album, String genre,
                           String streamUrl, String coverUrl, Long durationMs, Long fileSize,
                           String format, String uploadedBy, Long createdAt) {
    public static SongResponse from(Song song) {
        return from(song, song.getStreamUrl());
    }

    /** streamUrl/coverUrl do caller cung cấp (presigned URL cho bài trên bucket private). */
    public static SongResponse from(Song song, String streamUrl, String coverUrl) {
        return new SongResponse(song.getId(), song.getTitle(), song.getArtist(), song.getAlbum(),
                song.getGenre(), streamUrl, coverUrl, song.getDurationMs(),
                song.getFileSize(), song.getFormat(), song.getUploadedBy(), song.getCreatedAt());
    }

    public static SongResponse from(Song song, String streamUrl) {
        return from(song, streamUrl, song.getCoverUrl());
    }
}
