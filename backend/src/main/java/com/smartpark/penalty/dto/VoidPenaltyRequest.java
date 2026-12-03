package com.smartpark.penalty.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

/** FR-24: operater ponistava neosnovanu kaznu uz obrazlozenje. */
public record VoidPenaltyRequest(
        @NotBlank(message = "Obrazlozenje je obavezno")
        @Size(max = 500, message = "Obrazlozenje moze imati najvise 500 karaktera")
        String reason
) {
}
