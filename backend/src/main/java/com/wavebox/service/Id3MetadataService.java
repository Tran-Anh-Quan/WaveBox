package com.wavebox.service;

import com.mpatric.mp3agic.ID3v1;
import com.mpatric.mp3agic.ID3v2;
import com.mpatric.mp3agic.Mp3File;
import org.springframework.stereotype.Service;
import org.springframework.web.multipart.MultipartFile;

import java.io.File;
import java.io.FileOutputStream;

@Service
public class Id3MetadataService {

    public Id3MetadataResult extractMetadata(MultipartFile file) {
        String originalFilename = file.getOriginalFilename() != null ? file.getOriginalFilename() : "unknown.mp3";
        String format = "mp3";
        if (originalFilename.contains(".")) {
            format = originalFilename.substring(originalFilename.lastIndexOf('.') + 1).toLowerCase();
        }

        Id3MetadataResult.Id3MetadataResultBuilder builder = Id3MetadataResult.builder()
                .fileSize(file.getSize())
                .format(format);

        // Giá trị mặc định từ tên file
        String baseName = originalFilename.replaceAll("\\.[^.]+$", "");
        if (baseName.contains("-")) {
            String[] parts = baseName.split("-", 2);
            builder.artist(parts[0].trim());
            builder.title(parts[1].trim());
        } else {
            builder.title(baseName);
            builder.artist("Unknown Artist");
        }
        builder.album("Single");
        builder.genre("Pop");
        builder.durationMs(0);

        // Chỉ đọc ID3 tag nếu file là định dạng MP3
        if (!format.equalsIgnoreCase("mp3")) {
            return builder.build();
        }

        File tempFile = null;
        try {
            tempFile = File.createTempFile("wavebox_id3_", ".mp3");
            try (FileOutputStream fos = new FileOutputStream(tempFile)) {
                fos.write(file.getBytes());
            }

            Mp3File mp3File = new Mp3File(tempFile.getAbsolutePath());
            builder.durationMs(mp3File.getLengthInMilliseconds());
            builder.bitrate(mp3File.getBitrate());

            if (mp3File.hasId3v2Tag()) {
                ID3v2 id3v2 = mp3File.getId3v2Tag();
                if (id3v2.getTitle() != null && !id3v2.getTitle().isBlank()) {
                    builder.title(id3v2.getTitle().trim());
                }
                if (id3v2.getArtist() != null && !id3v2.getArtist().isBlank()) {
                    builder.artist(id3v2.getArtist().trim());
                } else if (id3v2.getAlbumArtist() != null && !id3v2.getAlbumArtist().isBlank()) {
                    builder.artist(id3v2.getAlbumArtist().trim());
                }
                if (id3v2.getAlbum() != null && !id3v2.getAlbum().isBlank()) {
                    builder.album(id3v2.getAlbum().trim());
                }
                if (id3v2.getGenreDescription() != null && !id3v2.getGenreDescription().isBlank()) {
                    builder.genre(id3v2.getGenreDescription().trim());
                }

                // Trích xuất ảnh bìa Album (Cover Art) nếu có trong tag ID3v2
                byte[] albumImageData = id3v2.getAlbumImage();
                if (albumImageData != null && albumImageData.length > 0) {
                    builder.coverArtBytes(albumImageData);
                    builder.coverArtMimeType(id3v2.getAlbumImageMimeType() != null 
                            ? id3v2.getAlbumImageMimeType() 
                            : "image/jpeg");
                }
            } else if (mp3File.hasId3v1Tag()) {
                ID3v1 id3v1 = mp3File.getId3v1Tag();
                if (id3v1.getTitle() != null && !id3v1.getTitle().isBlank()) {
                    builder.title(id3v1.getTitle().trim());
                }
                if (id3v1.getArtist() != null && !id3v1.getArtist().isBlank()) {
                    builder.artist(id3v1.getArtist().trim());
                }
                if (id3v1.getAlbum() != null && !id3v1.getAlbum().isBlank()) {
                    builder.album(id3v1.getAlbum().trim());
                }
            }
        } catch (Exception e) {
            System.err.println("[ID3 Parser] Khong the doc toan bo ID3 tag: " + e.getMessage());
        } finally {
            if (tempFile != null && tempFile.exists()) {
                tempFile.delete();
            }
        }

        return builder.build();
    }
}
