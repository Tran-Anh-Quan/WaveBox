package com.wavebox.controller;

import com.fasterxml.jackson.databind.*;
import com.fasterxml.jackson.databind.node.ObjectNode;
import com.wavebox.dto.PersonalDataRequest;
import com.wavebox.service.*;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.http.*;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import java.security.Principal;
import java.util.*;

@RestController
@RequestMapping("/api")
public class PersonalDataController {
    private final ObjectProvider<PersonalDataService> services;
    private final ObjectProvider<SyncMutationService> mutations;
    private final ObjectMapper mapper;
    public PersonalDataController(ObjectProvider<PersonalDataService> services,ObjectProvider<SyncMutationService> mutations,ObjectMapper mapper) {
        this.services=services;this.mutations=mutations;this.mapper=mapper;
    }
    private PersonalDataService service() {
        var s=services.getIfAvailable();
        if(s==null) throw new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE);
        return s;
    }
    private Object mutation(Principal p,String op,String id,PersonalDataRequest r,String key,Long songId) {
        var s=mutations.getIfAvailable();
        if(s==null) throw new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE);
        ObjectNode body=r==null?mapper.createObjectNode():mapper.valueToTree(r);
        if(key!=null) body.put("playlistUuid",key);
        if(songId!=null) body.put("songId",songId);
        return s.execute(p.getName(),id,op,body);
    }
    @GetMapping("/playlists") public Object playlists(Principal p) { return service().playlists(p.getName()); }
    @PostMapping("/playlists") public ResponseEntity<?> create(Principal p,@RequestBody PersonalDataRequest r) {
        return ResponseEntity.status(201).body(mutation(p,"CREATE_PLAYLIST",r.operationId(),r,null,null));
    }
    @GetMapping("/playlists/{key}") public Object detail(Principal p,@PathVariable String key) { return service().detail(p.getName(),key); }
    @PutMapping("/playlists/{key}") public Object rename(Principal p,@PathVariable String key,@RequestBody PersonalDataRequest r) { return mutation(p,"RENAME_PLAYLIST",r.operationId(),r,key,null); }
    @DeleteMapping("/playlists/{key}") public Object delete(Principal p,@PathVariable String key,@RequestParam(required=false) String operationId) { return mutation(p,"DELETE_PLAYLIST",operationId,null,key,null); }
    @PostMapping("/playlists/{key}/songs") public Object add(Principal p,@PathVariable String key,@RequestBody PersonalDataRequest r) { return mutation(p,"ADD_TO_PLAYLIST",r.operationId(),r,key,null); }
    @DeleteMapping("/playlists/{key}/songs/{songId}") public Object remove(Principal p,@PathVariable String key,@PathVariable Long songId,@RequestParam(required=false) String operationId) { return mutation(p,"REMOVE_FROM_PLAYLIST",operationId,null,key,songId); }
    @GetMapping("/favorites") public Object favorites(Principal p) { return service().favorites(p.getName()); }
    @PostMapping("/favorites") public Object favorite(Principal p,@RequestBody PersonalDataRequest r) { return mutation(p,"TOGGLE_FAVORITE",r.operationId(),r,null,null); }
    @GetMapping("/history") public ResponseEntity<?> history(Principal p,@RequestParam(defaultValue="0") int page,@RequestParam(defaultValue="20") int size) { return page(service().history(p.getName(),page,size)); }
    @PostMapping("/history") public Object history(Principal p,@RequestBody PersonalDataRequest r) {
        if(!Set.of("PUSH_HISTORY","CLEAR_HISTORY").contains(r.op()==null?"":r.op())) throw new IllegalArgumentException();
        return mutation(p,r.op(),r.operationId(),r,null,null);
    }
    @DeleteMapping("/history") public Object clear(Principal p,@RequestParam(required=false) String operationId) { return mutation(p,"CLEAR_HISTORY",operationId,null,null,null); }
    @GetMapping("/downloads") public ResponseEntity<?> downloads(Principal p,@RequestParam(defaultValue="0") int page,@RequestParam(defaultValue="20") int size) { return page(service().downloads(p.getName(),page,size)); }
    @PostMapping("/downloads") public Object download(Principal p,@RequestBody PersonalDataRequest r) {
        if(!Set.of("DOWNLOAD_SONG","DELETE_DOWNLOAD").contains(r.op()==null?"":r.op())) throw new IllegalArgumentException();
        return mutation(p,r.op(),r.operationId(),r,null,null);
    }
    private ResponseEntity<?> page(PersonalDataService.Slice slice) {
        return ResponseEntity.ok().header("X-Page",Integer.toString(slice.page()))
                .header("X-Page-Size",Integer.toString(slice.size()))
                .header("X-Has-Next",Boolean.toString(slice.hasNext())).body(slice.rows());
    }
}
