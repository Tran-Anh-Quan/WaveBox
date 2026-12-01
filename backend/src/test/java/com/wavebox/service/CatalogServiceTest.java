package com.wavebox.service;

import com.wavebox.model.Song;
import com.wavebox.repository.SongRepository;
import org.junit.jupiter.api.Test;
import org.springframework.data.domain.*;
import org.springframework.data.jpa.domain.Specification;
import java.util.*;
import static org.assertj.core.api.Assertions.*;
import static org.mockito.Mockito.*;

class CatalogServiceTest {
    private final SongRepository songs = mock(SongRepository.class);
    private final CatalogService catalog = new CatalogService(songs, null);

    @Test void pagesAndMapsStoredValuesWithoutWriting() {
        Song song = Song.builder().id(1L).title("Bài hát").streamUrl("https://example.test/audio")
                .genre("Pop").createdAt(100L).build();
        when(songs.findAll(any(Specification.class), any(Pageable.class)))
                .thenAnswer(call -> new PageImpl<>(List.of(song), call.getArgument(1), 1));
        var result = catalog.list("Bài", "Pop", 0, 20, "createdAt", "desc");
        assertThat(result.content().get(0).streamUrl()).isEqualTo(song.getStreamUrl());
        assertThat(result.totalElements()).isEqualTo(1);
        var pageable = org.mockito.ArgumentCaptor.forClass(Pageable.class);
        verify(songs).findAll(any(Specification.class), pageable.capture());
        assertThat(pageable.getValue().getSort().getOrderFor("createdAt").getDirection()).isEqualTo(Sort.Direction.DESC);
        assertThat(pageable.getValue().getSort().getOrderFor("id")).isNotNull();
        verifyNoMoreInteractions(songs);
    }

    @Test void invalidPaginationAndSortNeverQueries() {
        for (int size : new int[]{0, -1, 101}) {
            assertThatThrownBy(() -> catalog.list(null, null, 0, size, "createdAt", "desc"))
                    .isInstanceOf(IllegalArgumentException.class);
        }
        assertThatThrownBy(() -> catalog.list(null, null, -1, 20, "id", "asc"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> catalog.list(null, null, 0, 20, "id; drop table songs", "asc"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> catalog.list(null, null, 0, 20, "id", "invalid"))
                .isInstanceOf(IllegalArgumentException.class);
        verifyNoInteractions(songs);
    }

    @Test void newReleasesUsesCreatedAtDescAndMax50() {
        when(songs.findAll(any(Specification.class), any(Pageable.class)))
                .thenAnswer(call -> Page.empty(call.getArgument(1)));
        catalog.newReleases(0, 50);
        var pageable = org.mockito.ArgumentCaptor.forClass(Pageable.class);
        verify(songs).findAll(any(Specification.class), pageable.capture());
        assertThat(pageable.getValue().getSort().getOrderFor("createdAt").getDirection()).isEqualTo(Sort.Direction.DESC);
        assertThatThrownBy(() -> catalog.newReleases(0, 51)).isInstanceOf(IllegalArgumentException.class);
    }

    @Test void missingOrInvalidId() {
        when(songs.findById(99L)).thenReturn(Optional.empty());
        assertThatThrownBy(() -> catalog.detail(99)).isInstanceOf(org.springframework.web.server.ResponseStatusException.class);
        assertThatThrownBy(() -> catalog.detail(0)).isInstanceOf(IllegalArgumentException.class);
    }

    @Test void literalWildcardEscapingKeepsApostropheAsData() {
        assertThat(CatalogService.escapeLike("100%_rock\\'" )).isEqualTo("100\\%\\_rock\\\\'");
    }

    @Test @SuppressWarnings("unchecked")
    void specificationUsesLiteralLikeAndExactGenreParameters() {
        when(songs.findAll(any(Specification.class), any(Pageable.class))).thenReturn(Page.empty());
        catalog.list("100%_'", "Pop", 0, 20, "id", "asc");
        var capture = org.mockito.ArgumentCaptor.forClass(Specification.class);
        verify(songs).findAll(capture.capture(), any(Pageable.class));
        jakarta.persistence.criteria.Root<Song> root = mock(jakarta.persistence.criteria.Root.class);
        var query = mock(jakarta.persistence.criteria.CriteriaQuery.class);
        var builder = mock(jakarta.persistence.criteria.CriteriaBuilder.class);
        jakarta.persistence.criteria.Path<String> title = mock(jakarta.persistence.criteria.Path.class);
        jakarta.persistence.criteria.Path<String> genre = mock(jakarta.persistence.criteria.Path.class);
        when(root.<String>get("title")).thenReturn(title);
        when(root.<String>get("genre")).thenReturn(genre);
        when(builder.lower(title)).thenReturn(title);
        when(builder.lower(genre)).thenReturn(genre);
        capture.getValue().toPredicate(root, query, builder);
        verify(builder).like(title, "%100\\%\\_'%", '\\');
        verify(builder).equal(genre, "pop");
    }
}
