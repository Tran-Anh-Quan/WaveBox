package com.wavebox.dto;

/** DTO công khai, không chứa password/hash hoặc khóa nội bộ. */
public record UserResponse(String email, String displayName, String photoUrl,
                           String uuid, String role) {
}
