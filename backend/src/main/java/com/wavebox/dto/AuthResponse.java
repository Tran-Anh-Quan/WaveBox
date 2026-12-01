package com.wavebox.dto;

public record AuthResponse(String token, UserResponse user) {
    @Override public String toString() { return "AuthResponse[redacted]"; }
}
