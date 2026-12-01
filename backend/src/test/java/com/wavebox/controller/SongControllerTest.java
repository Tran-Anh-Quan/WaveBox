package com.wavebox.controller;

import com.wavebox.common.exception.GlobalExceptionHandler;
import com.wavebox.model.Song;
import com.wavebox.repository.SongRepository;
import com.wavebox.service.CatalogService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.data.domain.*;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import java.util.*;
import static org.mockito.Mockito.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

class SongControllerTest {
    private final SongRepository songs = mock(SongRepository.class);
    private MockMvc mvc;
    @BeforeEach void setup() {
        mvc = MockMvcBuilders.standaloneSetup(new SongController(new CatalogService(songs, null)))
                .setControllerAdvice(new GlobalExceptionHandler()).build();
        when(songs.findAll(any(Specification.class), any(Pageable.class)))
                .thenAnswer(call -> Page.empty(call.getArgument(1)));
    }
    @Test void defaultPageAndNewReleases() throws Exception {
        mvc.perform(get("/api/songs")).andExpect(status().isOk())
                .andExpect(jsonPath("$.content").isArray()).andExpect(jsonPath("$.page").value(0))
                .andExpect(jsonPath("$.size").value(20));
        mvc.perform(get("/api/songs/new-releases")).andExpect(status().isOk());
        verify(songs, times(2)).findAll(any(Specification.class), any(Pageable.class));
        verifyNoMoreInteractions(songs);
    }
    @Test void invalidInputsAndBlockedRelationsAreExplicit() throws Exception {
        for (String query : new String[]{"size=101", "page=-1", "sort=password", "order=invalid", "artistId=0", "artistId=abc"}) {
            mvc.perform(get("/api/songs?" + query)).andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.message").isNotEmpty());
        }
        mvc.perform(get("/api/songs?artistId=1")).andExpect(status().isServiceUnavailable());
        verifyNoInteractions(songs);
    }
    @Test void detailReturnsDtoAnd404Message() throws Exception {
        when(songs.findById(1L)).thenReturn(Optional.of(Song.builder().id(1L).title("Track")
                .streamUrl("https://example.test/stored.mp3").build()));
        mvc.perform(get("/api/songs/1")).andExpect(status().isOk())
                .andExpect(jsonPath("$.id").value(1))
                .andExpect(jsonPath("$.streamUrl").value("https://example.test/stored.mp3"));
        mvc.perform(get("/api/songs/99")).andExpect(status().isNotFound())
                .andExpect(jsonPath("$.message").isNotEmpty());
    }
}
