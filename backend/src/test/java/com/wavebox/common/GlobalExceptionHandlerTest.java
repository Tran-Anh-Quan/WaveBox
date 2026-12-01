package com.wavebox.common;

import com.wavebox.common.exception.GlobalExceptionHandler;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.bind.annotation.*;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

class GlobalExceptionHandlerTest {
    private MockMvc mvc;

    @BeforeEach
    void setup() {
        mvc = MockMvcBuilders.standaloneSetup(new Probe())
                .setControllerAdvice(new GlobalExceptionHandler()).build();
    }

    @Test
    void validationAndMalformedJsonKeepMessage() throws Exception {
        mvc.perform(post("/probe").contentType(MediaType.APPLICATION_JSON).content("{}"))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.message").isNotEmpty());
        mvc.perform(post("/probe").contentType(MediaType.APPLICATION_JSON).content("{"))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.message").isNotEmpty());
    }

    @Test
    void conflictDoesNotExposeDatabaseDetailOrQuery() throws Exception {
        mvc.perform(get("/probe/conflict?streamToken=redacted-test-marker"))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.path").value("/probe/conflict"))
                .andExpect(jsonPath("$.message").value("Dữ liệu xung đột với ràng buộc hiện có"))
                .andExpect(jsonPath("$.trace").doesNotExist());
    }

    @Test
    void unexpectedErrorIsGenericAndMethodNotAllowedStays405() throws Exception {
        mvc.perform(get("/probe/failure"))
                .andExpect(status().isInternalServerError())
                .andExpect(jsonPath("$.message").value("Lỗi hệ thống"));
        mvc.perform(put("/probe"))
                .andExpect(status().isMethodNotAllowed())
                .andExpect(jsonPath("$.message").isNotEmpty());
    }

    @RestController
    static class Probe {
        record Input(@NotBlank String name) {}
        @PostMapping("/probe") Object validate(@Valid @RequestBody Input input) { return input; }
        @GetMapping("/probe/conflict") void conflict() { throw new DataIntegrityViolationException("internal detail"); }
        @GetMapping("/probe/failure") void failure() { throw new IllegalStateException("internal detail"); }
    }
}
