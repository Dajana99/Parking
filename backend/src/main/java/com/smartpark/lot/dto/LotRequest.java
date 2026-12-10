package com.smartpark.lot.dto;

import jakarta.validation.constraints.AssertTrue;
import jakarta.validation.constraints.DecimalMax;
import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

/**
 * Nova lokacija ili izmena lokacije. Koordinate (WGS84) su opcione, ali se zadaju u paru:
 * administrator ih bira klikom na mapu.
 */
public record LotRequest(
        @NotBlank(message = "Naziv je obavezan") @Size(max = 100) String name,
        @NotBlank(message = "Adresa je obavezna") @Size(max = 255) String address,
        @Min(value = 1, message = "Kapacitet mora biti najmanje 1")
        @Max(value = 5000, message = "Kapacitet je prevelik") int capacity,
        @DecimalMin(value = "-90.0", message = "Geografska sirina mora biti izmedju -90 i 90")
        @DecimalMax(value = "90.0", message = "Geografska sirina mora biti izmedju -90 i 90") Double latitude,
        @DecimalMin(value = "-180.0", message = "Geografska duzina mora biti izmedju -180 i 180")
        @DecimalMax(value = "180.0", message = "Geografska duzina mora biti izmedju -180 i 180") Double longitude
) {

    /** Klijent bez mape moze da izostavi obe koordinate, ali ne samo jednu. */
    @AssertTrue(message = "Geografska sirina i duzina se zadaju zajedno")
    public boolean isCoordinatesPaired() {
        return (latitude == null) == (longitude == null);
    }
}
