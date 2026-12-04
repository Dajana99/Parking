package com.smartpark.user.dto;

import com.smartpark.user.RoleName;
import jakarta.validation.constraints.NotNull;

/** FR-05: primer {"role": "OPERATER"} */
public record ChangeRoleRequest(
        @NotNull(message = "Uloga je obavezna.") RoleName role
) {
}
