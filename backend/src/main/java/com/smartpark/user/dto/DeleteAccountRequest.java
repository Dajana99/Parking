package com.smartpark.user.dto;

import jakarta.validation.constraints.NotBlank;

/** FR-04: brisanje sopstvenog naloga trazi potvrdu lozinkom. */
public record DeleteAccountRequest(
        @NotBlank(message = "Lozinka je obavezna.") String password
) {
}
