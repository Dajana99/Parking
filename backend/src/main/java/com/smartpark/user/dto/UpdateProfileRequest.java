package com.smartpark.user.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

/**
 * FR-04: izmena profila. Za promenu lozinke salju se i trenutna i nova lozinka.
 * Primer: {"name": "Ana Anic"} ili {"name": "Ana Anic", "currentPassword": "...", "newPassword": "..."}
 */
public record UpdateProfileRequest(
        @NotBlank(message = "Ime je obavezno.")
        @Size(max = 100, message = "Ime moze imati najvise 100 karaktera.")
        @Pattern(regexp = "^[\\p{L} .'-]+$", message = "Ime sme da sadrzi samo slova, razmak, tacku, apostrof i crticu.")
        String name,

        String currentPassword,

        @Size(min = 8, max = 72, message = "Lozinka mora imati izmedju 8 i 72 karaktera.")
        String newPassword
) {
}
