package com.wavebox.dto;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import jakarta.validation.constraints.*;
import java.util.Locale;

@JsonIgnoreProperties(ignoreUnknown = true)
public record RegisterRequest(@NotBlank @Email @Size(max = 255) String email,
                              @NotBlank @Size(min = 6, max = 72) String password,
                              @Size(max = 255) String displayName) {
    public RegisterRequest {
        email = email == null ? null : email.trim().toLowerCase(Locale.ROOT);
    }
    @Override public String toString() { return "RegisterRequest[redacted]"; }
}
