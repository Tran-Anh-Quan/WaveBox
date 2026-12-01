package com.wavebox.service;

import com.fasterxml.jackson.databind.*;
import com.fasterxml.jackson.databind.node.ObjectNode;
import com.wavebox.dto.*;
import jakarta.validation.Validator;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.stereotype.Service;
import java.util.*;

/** Cùng dispatcher cho endpoint chuyên biệt và batch, receipt bao trọn service mutation. */
@Service
@ConditionalOnProperty(name="wavebox.sync.receipts-enabled",havingValue="true")
public class SyncMutationService {
    private final SyncReceiptExecutor receipts;
    private final PersonalDataService personal;
    private final UserService users;
    private final ObjectMapper mapper;
    private final Validator validator;
    public SyncMutationService(SyncReceiptExecutor receipts,PersonalDataService personal,UserService users,ObjectMapper mapper,Validator validator) {
        this.receipts=receipts;this.personal=personal;this.users=users;this.mapper=mapper;this.validator=validator;
    }
    public JsonNode execute(String email,String id,String op,JsonNode raw) {
        if(!BatchSyncService.OPS.contains(op) || raw==null || !raw.isObject()) throw new IllegalArgumentException();
        ObjectNode payload=mapper.createObjectNode();
        List<String> fields=switch(op) {
            case "CREATE_PLAYLIST" -> List.of("playlistUuid","localId","name","description","coverUrl","createdAt");
            case "RENAME_PLAYLIST" -> List.of("playlistUuid","name","coverUrl");
            case "DELETE_PLAYLIST" -> List.of("playlistUuid");
            case "ADD_TO_PLAYLIST","REMOVE_FROM_PLAYLIST" -> List.of("playlistUuid","songId");
            case "TOGGLE_FAVORITE" -> List.of("songId","fav");
            case "PUSH_HISTORY" -> List.of("songId","playedAt","durationPlayedMs");
            case "CLEAR_HISTORY" -> List.of();
            case "DOWNLOAD_SONG","DELETE_DOWNLOAD" -> List.of("songId");
            case "UPDATE_PROFILE" -> List.of("displayName","photoUrl");
            default -> throw new IllegalArgumentException();
        };
        fields.forEach(key->{ if(raw.hasNonNull(key)) payload.set(key,raw.get(key)); });
        if(op.equals("TOGGLE_FAVORITE")) payload.put("fav",mapper.convertValue(payload,PersonalDataRequest.class).favoriteValue());
        if(op.equals("PUSH_HISTORY")&&!payload.has("durationPlayedMs")) payload.put("durationPlayedMs",0L);
        java.util.function.Supplier<JsonNode> mutation=()->dispatch(email,op,payload);
        if(id==null) return mutation.get();
        UUID uuid=UUID.fromString(id);
        if(!uuid.toString().equalsIgnoreCase(id)) throw new IllegalArgumentException();
        return receipts.execute(email,uuid,op,payload,mutation);
    }
    private JsonNode dispatch(String email,String op,ObjectNode payload) {
        ObjectNode body=payload.deepCopy();body.put("op",op);
        PersonalDataRequest request=mapper.convertValue(body,PersonalDataRequest.class);
        Object response=Map.of("message","Thao tác thành công");
        switch(op) {
            case "CREATE_PLAYLIST" -> response=personal.create(email,request);
            case "RENAME_PLAYLIST" -> response=personal.rename(email,request.playlistUuid(),request);
            case "DELETE_PLAYLIST" -> personal.delete(email,request.playlistUuid());
            case "ADD_TO_PLAYLIST" -> personal.membership(email,request.playlistUuid(),request.songId(),true);
            case "REMOVE_FROM_PLAYLIST" -> personal.membership(email,request.playlistUuid(),request.songId(),false);
            case "TOGGLE_FAVORITE" -> personal.favorite(email,request);
            case "PUSH_HISTORY","CLEAR_HISTORY" -> personal.history(email,request);
            case "DOWNLOAD_SONG","DELETE_DOWNLOAD" -> personal.download(email,request);
            case "UPDATE_PROFILE" -> {
                ProfileRequest profile=mapper.convertValue(payload,ProfileRequest.class);
                if(!validator.validate(profile).isEmpty()) throw new IllegalArgumentException();
                response=users.updateProfile(email,profile);
            }
            default -> throw new IllegalArgumentException();
        }
        return mapper.valueToTree(response);
    }
}
