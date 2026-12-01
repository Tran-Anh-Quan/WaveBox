package com.wavebox.dto;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import jakarta.validation.constraints.Size;

/** Chỉ bind các trường được phép; role/email/uuid/ownerId không được dùng. */
@JsonIgnoreProperties(ignoreUnknown = true)
public record ProfileRequest(@Size(max = 255) String displayName,
                             @Size(max = 255) String photoUrl) {
}
