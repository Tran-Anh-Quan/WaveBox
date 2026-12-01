package com.wavebox.service;

import com.fasterxml.jackson.databind.JsonNode;
import org.springframework.stereotype.Service;
import java.util.*;

/** Boundary batch: không dispatch mutation khi endpoint/receipt chung chưa nghiệm thu. */
@Service
public class BatchSyncService {
    public static final Set<String> OPS=Set.of("CREATE_PLAYLIST","RENAME_PLAYLIST","DELETE_PLAYLIST",
            "ADD_TO_PLAYLIST","REMOVE_FROM_PLAYLIST","TOGGLE_FAVORITE","PUSH_HISTORY","CLEAR_HISTORY",
            "DOWNLOAD_SONG","DELETE_DOWNLOAD","UPDATE_PROFILE");
    @org.springframework.beans.factory.annotation.Autowired
    private org.springframework.beans.factory.ObjectProvider<SyncMutationService> mutations;
    private final ThreadLocal<String> principal=new ThreadLocal<>();
    public Map<String,Object> process(String email,JsonNode request) {
        principal.set(email);
        try { return process(request); } finally { principal.remove(); }
    }
    public record Result(String operationId,String status,String code,String message) {}
    public Map<String,Object> process(JsonNode request) {
        if(request==null || !request.isObject() || !request.has("operations") || !request.get("operations").isArray()
                || request.size()!=1 || request.get("operations").size()>50 || request.get("operations").isEmpty()) {
            throw new IllegalArgumentException("Batch phải có 1–50 operations; không nhận object legacy");
        }
        List<Result> results=new ArrayList<>();
        for(JsonNode item:request.get("operations")) results.add(operation(item));
        return Map.of("results",List.copyOf(results));
    }
    private Result operation(JsonNode item) {
        String id=item.path("operationId").isTextual()?item.path("operationId").asText():null;
        try { if(id==null || !UUID.fromString(id).toString().equalsIgnoreCase(id)) throw new IllegalArgumentException(); }
        catch(IllegalArgumentException ex) { return new Result(id,"FAILED","INVALID_OPERATION_ID","operationId phải là UUID"); }
        String op=item.path("op").isTextual()?item.path("op").asText():"";
        if(!OPS.contains(op)) return new Result(id,"FAILED","UNKNOWN_OP","Thao tác không được hỗ trợ");
        if(!item.path("payload").isObject()) return new Result(id,"FAILED","INVALID_PAYLOAD","payload phải là object");
        var service=mutations==null?null:mutations.getIfAvailable();
        if(service==null || principal.get()==null) return new Result(id,"FAILED","DEPENDENCY_NOT_READY","Schema và receipt chung chưa được nghiệm thu");
        try {
            service.execute(principal.get(),id,op,item.get("payload"));
            return new Result(id,"SUCCESS","OK","Thao tác thành công");
        } catch(org.springframework.web.server.ResponseStatusException ex) {
            String code=ex.getStatusCode().value()==409?"IDEMPOTENCY_CONFLICT":"OPERATION_REJECTED";
            return new Result(id,"FAILED",code,"Thao tác bị từ chối");
        } catch(IllegalArgumentException ex) {
            return new Result(id,"FAILED","INVALID_PAYLOAD","Dữ liệu không hợp lệ");
        } catch(RuntimeException ex) {
            return new Result(id,"FAILED","OPERATION_FAILED","Không thể thực hiện thao tác");
        }
    }
}
