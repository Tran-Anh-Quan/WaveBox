package com.wavebox.model;

import jakarta.persistence.*;
import lombok.*;

@Entity
@Table(name = "songs")
@Getter
@Setter
@NoArgsConstructor
@AllArgsConstructor
@Builder
public class Song {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(nullable = false)
    private String title;

    private String artist;

    private String album;

    private String genre;

    /**
     * Đường dẫn âm thanh trực tuyến trên Backblaze B2 Object Storage
     */
    @Column(nullable = false, length = 1000)
    private String streamUrl;

    /**
     * Đường dẫn ảnh bìa bài hát lưu trên Backblaze B2
     */
    @Column(length = 1000)
    private String coverUrl;

    /** Khóa object trên Backblaze B2 (bucket private). Dùng để presign và import idempotent. */
    @Column(name = "storage_key", length = 512, unique = true)
    private String storageKey;

    @Builder.Default
    private Long durationMs = 0L;

    @Builder.Default
    private Long fileSize = 0L;

    @Builder.Default
    private String format = "mp3";

    private String uploadedBy;

    @Builder.Default
    private Long createdAt = System.currentTimeMillis();
}
