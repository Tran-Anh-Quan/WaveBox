package com.wavebox.service;

import com.wavebox.model.Song;
import com.wavebox.repository.SongRepository;
import org.junit.jupiter.api.Test;
import software.amazon.awssdk.services.s3.model.S3Object;

import java.util.List;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.*;

class B2SongImportServiceTest {

    @Test
    void parsesArtistAndTitleFromFileName() {
        var storage = mock(BackblazeB2Service.class);
        when(storage.buildObjectUrl(any())).thenReturn("https://example.test/file/b/songs/x.mp3");
        var importer = new B2SongImportService(storage, mock(SongRepository.class), mock(AudioTranscodeService.class));
        Song s = importer.buildSong("songs/Sơn Tùng - Chạy ngay đi.mp3", 1234L, "admin@wavebox.com", null);
        assertThat(s.getArtist()).isEqualTo("Sơn Tùng");
        assertThat(s.getTitle()).isEqualTo("Chạy ngay đi");
        assertThat(s.getStorageKey()).isEqualTo("songs/Sơn Tùng - Chạy ngay đi.mp3");
        assertThat(s.getFormat()).isEqualTo("mp3");
    }

    @Test
    void id3TagsOverrideFileNameDefaults() {
        var storage = mock(BackblazeB2Service.class);
        when(storage.buildObjectUrl(any())).thenReturn("https://example.test/file/b/songs/x.mp3");
        var importer = new B2SongImportService(storage, mock(SongRepository.class), mock(AudioTranscodeService.class));
        var tags = new B2SongImportService.Id3Tags("Tiêu đề ID3", "Ca sĩ ID3", "Album ID3", "Pop", 215000L);
        Song s = importer.buildSong("songs/abc.mp3", 99L, "admin@wavebox.com", tags);
        assertThat(s.getTitle()).isEqualTo("Tiêu đề ID3");
        assertThat(s.getArtist()).isEqualTo("Ca sĩ ID3");
        assertThat(s.getAlbum()).isEqualTo("Album ID3");
        assertThat(s.getGenre()).isEqualTo("Pop");
        assertThat(s.getDurationMs()).isEqualTo(215000L);
    }

    @Test
    void mp4UsesFileNameWithoutId3() {
        var storage = mock(BackblazeB2Service.class);
        when(storage.buildObjectUrl(any())).thenReturn("https://example.test/file/b/songs/clip.mp4");
        var importer = new B2SongImportService(storage, mock(SongRepository.class), mock(AudioTranscodeService.class));
        Song s = importer.buildSong("songs/clip.mp4", 5L, "admin@wavebox.com", null);
        assertThat(s.getFormat()).isEqualTo("mp4");
        assertThat(s.getTitle()).isEqualTo("clip");
    }

    @Test
    void importIsIdempotentByStorageKey() {
        var storage = mock(BackblazeB2Service.class);
        var songs = mock(SongRepository.class);
        S3Object existing = S3Object.builder().key("songs/a.mp3").size(10L).build();
        S3Object fresh = S3Object.builder().key("songs/b.mp4").size(20L).build();
        when(storage.listAudioObjects()).thenReturn(List.of(existing, fresh));
        when(storage.buildObjectUrl(any())).thenReturn("https://example.test/file/b/x");
        when(songs.findByStorageKey("songs/a.mp3")).thenReturn(Optional.of(new Song()));
        when(songs.findByStorageKey("songs/b.mp4")).thenReturn(Optional.empty());

        var result = new B2SongImportService(storage, songs, mock(AudioTranscodeService.class)).importAll("admin@wavebox.com");

        assertThat(result.scanned()).isEqualTo(2);
        assertThat(result.inserted()).isEqualTo(1);
        assertThat(result.skipped()).isEqualTo(1);
        assertThat(result.failed()).isZero();
        verify(songs, times(1)).save(any(Song.class));
    }

    @Test
    void skipsKeysOutsideSongsFolderOrTraversal() {
        var storage = mock(BackblazeB2Service.class);
        var songs = mock(SongRepository.class);
        when(storage.listAudioObjects()).thenReturn(List.of(
                S3Object.builder().key("other/x.mp3").build(),
                S3Object.builder().key("songs/../secret.mp3").build()));
        var result = new B2SongImportService(storage, songs, mock(AudioTranscodeService.class)).importAll("admin@wavebox.com");
        assertThat(result.inserted()).isZero();
        verify(songs, never()).save(any());
    }
}
