package com.smartpark.subscription.dto;

import jakarta.validation.constraints.*;

import java.math.BigDecimal;

/** Primer: {"lotId": 1, "name": "Mesecna - Centar", "durationDays": 30, "price": 4500.00} */
public record PlanRequest(
        @NotNull(message = "Lokacija je obavezna") Long lotId,
        @NotBlank(message = "Naziv je obavezan")
        @Size(max = 100, message = "Naziv moze imati najvise 100 karaktera")
        String name,
        @Min(value = 1, message = "Trajanje mora biti bar 1 dan")
        @Max(value = 366, message = "Trajanje moze biti najvise 366 dana")
        int durationDays,
        @NotNull(message = "Cena je obavezna")
        @DecimalMin(value = "0.00", message = "Cena ne moze biti negativna")
        @Digits(integer = 8, fraction = 2, message = "Cena moze imati najvise 2 decimale")
        BigDecimal price,
        /** null = aktivan */
        Boolean active
) {
}
