package com.smartpark.session.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

/** FR-18: operater zatvara slucaj neuspesnog placanja uz napomenu (npr. "placeno gotovinom na kasi"). */
public record ResolveSessionRequest(
        @NotBlank(message = "Napomena je obavezna")
        @Size(max = 500, message = "Napomena moze imati najvise 500 karaktera")
        String note
) {
}
