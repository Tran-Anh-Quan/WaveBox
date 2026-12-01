package com.wavebox.service;

import com.wavebox.dto.PersonalDataRequest;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;
import java.util.*;

/** SQL luôn bind parameter; khóa user trước mutation để tuần tự hóa cùng owner. */
@Service
@ConditionalOnProperty(name = "wavebox.personal-data.enabled", havingValue = "true")
@Transactional
public class PersonalDataService {
    private final JdbcTemplate db;
    public PersonalDataService(JdbcTemplate db) { this.db = db; }
    private ResponseStatusException missing() { return new ResponseStatusException(HttpStatus.NOT_FOUND); }
    public long owner(String email, boolean lock) {
        var ids = db.queryForList("SELECT id FROM users WHERE email=?" + (lock ? " FOR UPDATE" : ""), Long.class, email);
        if (ids.size() != 1) throw new ResponseStatusException(HttpStatus.UNAUTHORIZED);
        return ids.get(0);
    }
    private long song(Long id) {
        if (id == null || id <= 0) throw new IllegalArgumentException();
        if (db.queryForList("SELECT id FROM songs WHERE id=? FOR KEY SHARE", Long.class, id).isEmpty()) throw missing();
        return id;
    }
    private Map<String,Object> playlist(long uid, String key) {
        UUID uuid;
        try { uuid = UUID.fromString(key); } catch (IllegalArgumentException ex) { throw missing(); }
        var rows = db.queryForList("SELECT id,uuid,local_id AS \"localId\",name,description,cover_url AS \"coverUrl\",created_at AS \"createdAt\",updated_at AS \"updatedAt\" FROM playlists WHERE user_id=? AND uuid=?", uid, uuid);
        if (rows.isEmpty()) throw missing();
        return rows.get(0);
    }
    private static String name(String input) {
        if (input == null || input.isBlank() || input.length()>255) throw new IllegalArgumentException();
        return input.trim();
    }
    private void limits(int page,int size) {
        if(page<0 || size<1 || size>50 || (long)page*size>Integer.MAX_VALUE) throw new IllegalArgumentException();
    }
    private void noReceipt(PersonalDataRequest r) {
        // Receipt/replay theo operationId thuộc quyết định Phase7; không bỏ qua rồi hứa exactly-once.
        if(r.operationId()!=null) throw new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE,"Receipt chưa sẵn sàng");
    }
    @Transactional(readOnly=true)
    public List<Map<String,Object>> playlists(String email) {
        long uid=owner(email,false);
        return db.queryForList("SELECT id,uuid,local_id AS \"localId\",name,description,cover_url AS \"coverUrl\",created_at AS \"createdAt\",updated_at AS \"updatedAt\" FROM playlists WHERE user_id=? ORDER BY updated_at DESC,id DESC",uid);
    }
    public Map<String,Object> create(String email,PersonalDataRequest r) {
        noReceipt(r); long uid=owner(email,true);
        String clean=name(r.name());
        if(r.localId()!=null && r.localId()<=0) throw new IllegalArgumentException();
        UUID uuid=r.playlistUuid()==null?UUID.randomUUID():UUID.fromString(r.playlistUuid());
        if(r.localId()!=null) {
            var prior=db.queryForList("SELECT uuid FROM playlists WHERE user_id=? AND local_id=?",uid,r.localId());
            if(!prior.isEmpty()) return playlist(uid,prior.get(0).get("uuid").toString());
        }
        var prior=db.queryForList("SELECT uuid FROM playlists WHERE user_id=? AND uuid=?",uid,uuid);
        if(!prior.isEmpty()) return playlist(uid,uuid.toString());
        long now=System.currentTimeMillis();
        db.update("INSERT INTO playlists(user_id,uuid,local_id,name,description,cover_url,created_at,updated_at) VALUES(?,?,?,?,?,?,?,?)",uid,uuid,r.localId(),clean,r.description(),r.coverUrl(),r.createdAt()==null?now:r.createdAt(),now);
        return playlist(uid,uuid.toString());
    }
    @Transactional(readOnly=true)
    public Map<String,Object> detail(String email,String key) {
        long uid=owner(email,false); var row=new LinkedHashMap<>(playlist(uid,key));
        row.put("songs",db.queryForList("SELECT s.id,s.title,s.artist,s.album,s.genre,s.stream_url AS \"streamUrl\",s.cover_url AS \"coverUrl\",s.duration_ms AS \"durationMs\",s.format FROM songs s JOIN playlist_songs ps ON ps.song_id=s.id JOIN playlists p ON p.id=ps.playlist_id WHERE p.user_id=? AND p.uuid=? ORDER BY ps.position,s.id",uid,UUID.fromString(key)));
        return row;
    }
    public Map<String,Object> rename(String email,String key,PersonalDataRequest r) {
        noReceipt(r); long uid=owner(email,true); var row=playlist(uid,key); long id=((Number)row.get("id")).longValue();
        if(r.name()!=null) db.update("UPDATE playlists SET name=? WHERE id=? AND user_id=?",name(r.name()),id,uid);
        if(r.coverUrl()!=null) db.update("UPDATE playlists SET cover_url=? WHERE id=? AND user_id=?",r.coverUrl(),id,uid);
        db.update("UPDATE playlists SET updated_at=? WHERE id=? AND user_id=?",System.currentTimeMillis(),id,uid);
        return playlist(uid,key);
    }
    public void delete(String email,String key) {
        long uid=owner(email,true); var row=playlist(uid,key);
        db.update("DELETE FROM playlists WHERE id=? AND user_id=?",row.get("id"),uid);
    }
    public void membership(String email,String key,Long sid,boolean add) {
        long uid=owner(email,true); var p=playlist(uid,key);
        if(sid==null || sid<=0) throw new IllegalArgumentException();
        if(add) {
            song(sid);
            db.update("INSERT INTO playlist_songs(playlist_id,song_id,position,added_at) SELECT ?,?,COALESCE(MAX(position),0)+1,? FROM playlist_songs WHERE playlist_id=? ON CONFLICT(playlist_id,song_id) DO NOTHING",p.get("id"),sid,System.currentTimeMillis(),p.get("id"));
        } else db.update("DELETE FROM playlist_songs WHERE playlist_id=? AND song_id=?",p.get("id"),sid);
        db.update("UPDATE playlists SET updated_at=? WHERE id=? AND user_id=?",System.currentTimeMillis(),p.get("id"),uid);
    }
    private static final String RESTORE="s.id AS \"songId\",s.title,s.artist,s.album,s.genre,s.stream_url AS data,s.duration_ms AS \"durationMs\"";
    @Transactional(readOnly=true)
    public List<Map<String,Object>> favorites(String email) {
        long uid=owner(email,false);
        return db.queryForList("SELECT "+RESTORE+",f.liked_at AS \"likedAt\" FROM favorites f JOIN songs s ON s.id=f.song_id WHERE f.user_id=? AND f.fav=true ORDER BY f.liked_at DESC,s.id DESC",uid);
    }
    public void favorite(String email,PersonalDataRequest r) {
        noReceipt(r); boolean fav=r.favoriteValue(); long uid=owner(email,true); long sid=song(r.songId());
        db.update("INSERT INTO favorites(user_id,song_id,fav,liked_at) VALUES(?,?,?,?) ON CONFLICT(user_id,song_id) DO UPDATE SET fav=EXCLUDED.fav,liked_at=EXCLUDED.liked_at",uid,sid,fav,System.currentTimeMillis());
    }
    public void history(String email,PersonalDataRequest r) {
        noReceipt(r);
        if("CLEAR_HISTORY".equals(r.op())) { clear(email); return; }
        if(!"PUSH_HISTORY".equals(r.op()) || r.playedAt()==null || r.playedAt()<0 || (r.durationPlayedMs()!=null && r.durationPlayedMs()<0)) throw new IllegalArgumentException();
        long uid=owner(email,true); long sid=song(r.songId());
        db.update("INSERT INTO history(user_id,song_id,played_at,duration_played_ms) VALUES(?,?,?,?)",uid,sid,r.playedAt(),r.durationPlayedMs()==null?0:r.durationPlayedMs());
        db.update("UPDATE songs SET play_count=COALESCE(play_count,0)+1 WHERE id=?",sid);
        db.update("DELETE FROM history WHERE user_id=? AND id IN (SELECT id FROM history WHERE user_id=? ORDER BY played_at DESC,id DESC OFFSET 500)",uid,uid);
    }
    public void clear(String email) { long uid=owner(email,true); db.update("DELETE FROM history WHERE user_id=?",uid); }
    @Transactional(readOnly=true)
    public Slice history(String email,int page,int size) {
        limits(page,size); long uid=owner(email,false);
        var rows=db.queryForList("SELECT "+RESTORE+",h.played_at AS \"playedAt\" FROM history h JOIN songs s ON s.id=h.song_id WHERE h.user_id=? ORDER BY h.played_at DESC,h.id DESC LIMIT ? OFFSET ?",uid,size+1,(long)page*size);
        return slice(rows,page,size);
    }
    public void download(String email,PersonalDataRequest r) {
        noReceipt(r);
        if(!Set.of("DOWNLOAD_SONG","DELETE_DOWNLOAD").contains(r.op()==null?"":r.op())) throw new IllegalArgumentException();
        if(r.songId()==null || r.songId()<=0) throw new IllegalArgumentException();
        long uid=owner(email,true);
        if("DELETE_DOWNLOAD".equals(r.op())) db.update("DELETE FROM downloads WHERE user_id=? AND song_id=?",uid,r.songId());
        else { long sid=song(r.songId()); db.update("INSERT INTO downloads(user_id,song_id,status,downloaded_at) VALUES(?,?,'DOWNLOADED',?) ON CONFLICT(user_id,song_id) DO UPDATE SET status=EXCLUDED.status,downloaded_at=EXCLUDED.downloaded_at",uid,sid,System.currentTimeMillis()); }
    }
    @Transactional(readOnly=true)
    public Slice downloads(String email,int page,int size) {
        limits(page,size); long uid=owner(email,false);
        var rows=db.queryForList("SELECT d.song_id AS \"songId\",d.status,d.downloaded_at AS \"downloadedAt\" FROM downloads d WHERE d.user_id=? ORDER BY d.downloaded_at DESC,d.song_id DESC LIMIT ? OFFSET ?",uid,size+1,(long)page*size);
        return slice(rows,page,size);
    }
    private Slice slice(List<Map<String,Object>> rows,int page,int size) { return new Slice(List.copyOf(rows.subList(0,Math.min(size,rows.size()))),page,size,rows.size()>size); }
    public record Slice(List<Map<String,Object>> rows,int page,int size,boolean hasNext) {}
}
