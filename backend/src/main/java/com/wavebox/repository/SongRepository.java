package com.wavebox.repository;

import com.wavebox.model.Song;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.util.List;

@Repository
public interface SongRepository extends JpaRepository<Song, Long>, org.springframework.data.jpa.repository.JpaSpecificationExecutor<Song> {
    List<Song> findAllByOrderByCreatedAtDesc();
    java.util.Optional<Song> findByStorageKey(String storageKey);
}
