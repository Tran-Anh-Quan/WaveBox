package com.wavebox.controller;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.wavebox.common.exception.GlobalExceptionHandler;
import com.wavebox.service.BatchSyncService;
import org.junit.jupiter.api.Test;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

class SyncControllerTest {
    private final ObjectMapper mapper=new ObjectMapper();
    private final org.springframework.test.web.servlet.MockMvc mvc=MockMvcBuilders.standaloneSetup(new SyncController(new BatchSyncService()))
            .setControllerAdvice(new GlobalExceptionHandler()).build();
    @Test void legacyEmptyAndTooLargeBatchesAre400() throws Exception {
        var large=mapper.createObjectNode(); var items=large.putArray("operations");
        for(int i=0;i<51;i++) items.addObject();
        for(String json:new String[]{"{}","{\"op\":\"FOO\"}","{\"operations\":[]}",large.toString()}) {
            mvc.perform(post("/api/sync").contentType("application/json").content(json))
                    .andExpect(status().isBadRequest()).andExpect(jsonPath("$.message").isNotEmpty());
        }
    }
    @Test void unknownOperationFailsWithoutRecursiveDispatch() throws Exception {
        mvc.perform(post("/api/sync").contentType("application/json").content("{\"operations\":[{\"operationId\":\"00000000-0000-4000-8000-000000000001\",\"op\":\"FOO\",\"payload\":{}}]}"))
                .andExpect(status().isOk()).andExpect(jsonPath("$.results[0].status").value("FAILED"))
                .andExpect(jsonPath("$.results[0].code").value("UNKNOWN_OP"));
    }
    @Test void mixedValidationReportsEveryItemAndNeverClaimsSuccess() throws Exception {
        var body=mapper.createObjectNode(); var ops=body.putArray("operations");
        ops.addObject().put("operationId","bad").put("op","PUSH_HISTORY");
        ops.addObject().put("operationId","00000000-0000-4000-8000-000000000002").put("op","PUSH_HISTORY");
        ops.addObject().put("operationId","00000000-0000-4000-8000-000000000003").put("op","PUSH_HISTORY").putObject("payload").put("userId",999);
        mvc.perform(post("/api/sync").contentType("application/json").content(body.toString()))
                .andExpect(status().isOk()).andExpect(jsonPath("$.results.length()").value(3))
                .andExpect(jsonPath("$.results[0].code").value("INVALID_OPERATION_ID"))
                .andExpect(jsonPath("$.results[1].code").value("INVALID_PAYLOAD"))
                .andExpect(jsonPath("$.results[2].code").value("DEPENDENCY_NOT_READY"));
    }
}
