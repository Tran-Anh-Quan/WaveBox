package com.wavebox.service;

import com.fasterxml.jackson.databind.*;
import com.fasterxml.jackson.databind.node.*;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.TransactionDefinition;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.web.server.ResponseStatusException;
import org.springframework.http.HttpStatus;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.*;
import java.util.function.Supplier;

/** Khung receipt chưa nối vào endpoint: chỉ bật sau migration và integration/concurrency tests. */
@Service
@ConditionalOnProperty(name="wavebox.sync.receipts-enabled",havingValue="true")
public class SyncReceiptExecutor {
    private final JdbcTemplate db;
    private final ObjectMapper mapper;
    private final TransactionTemplate tx;
    public SyncReceiptExecutor(JdbcTemplate db,ObjectMapper mapper,PlatformTransactionManager manager) {
        this.db=db; this.mapper=mapper; tx=new TransactionTemplate(manager);
        tx.setPropagationBehavior(TransactionDefinition.PROPAGATION_REQUIRES_NEW);
    }
    public JsonNode execute(String email,UUID id,String op,JsonNode semanticPayload,Supplier<JsonNode> mutation) {
        String hash=fingerprint(op,semanticPayload);
        return tx.execute(status->{
            var users=db.queryForList("SELECT id FROM users WHERE email=? FOR UPDATE",Long.class,email);
            if(users.size()!=1) throw new ResponseStatusException(HttpStatus.UNAUTHORIZED);
            long uid=users.get(0);
            var prior=db.queryForList("SELECT payload_hash,result_json FROM sync_operations WHERE user_id=? AND operation_id=?",uid,id);
            if(!prior.isEmpty()) {
                if(!hash.equals(prior.get(0).get("payload_hash"))) throw new ResponseStatusException(HttpStatus.CONFLICT,"IDEMPOTENCY_CONFLICT");
                try { return mapper.readTree((String)prior.get(0).get("result_json")); }
                catch(java.io.IOException ex) { throw new IllegalStateException("Receipt không hợp lệ"); }
            }
            JsonNode result=mutation.get();
            if(result==null) throw new IllegalStateException("Thiếu kết quả mutation");
            db.update("INSERT INTO sync_operations(user_id,operation_id,op,payload_hash,status,processed_at,result_code,result_json) VALUES(?,?,?,?,'SUCCESS',?,'OK',?)",uid,id,op,hash,System.currentTimeMillis(),result.toString());
            return result;
        });
    }
    public static String fingerprint(String op,JsonNode semanticPayload) {
        if(op==null || semanticPayload==null || !semanticPayload.isObject()) throw new IllegalArgumentException();
        try {
            byte[] data=(op+"\n"+canonical(semanticPayload)).getBytes(StandardCharsets.UTF_8);
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(data));
        } catch(java.security.NoSuchAlgorithmException ex) { throw new IllegalStateException(ex); }
    }
    private static JsonNode canonical(JsonNode node) {
        if(node.isObject()) {
            ObjectNode result=JsonNodeFactory.instance.objectNode();
            TreeSet<String> keys=new TreeSet<>(); node.fieldNames().forEachRemaining(keys::add);
            keys.forEach(key->result.set(key,canonical(node.get(key)))); return result;
        }
        if(node.isArray()) { ArrayNode result=JsonNodeFactory.instance.arrayNode(); node.forEach(item->result.add(canonical(item))); return result; }
        return node;
    }
}
