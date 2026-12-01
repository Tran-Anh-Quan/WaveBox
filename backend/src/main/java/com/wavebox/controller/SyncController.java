package com.wavebox.controller;

import com.fasterxml.jackson.databind.JsonNode;
import com.wavebox.service.BatchSyncService;
import org.springframework.web.bind.annotation.*;
import java.util.Map;

@RestController
@RequestMapping("/api/sync")
public class SyncController {
    private final BatchSyncService batches;
    public SyncController(BatchSyncService batches) { this.batches=batches; }
    @PostMapping public Map<String,Object> sync(java.security.Principal principal,@RequestBody JsonNode body) {
        return principal==null?batches.process(body):batches.process(principal.getName(),body);
    }
}
