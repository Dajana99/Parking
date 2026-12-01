package com.smartpark.session.dto;

import jakarta.validation.constraints.NotNull;

/** Primer: {"reservationId": 12} */
public record StartSessionRequest(
        @NotNull(message = "Rezervacija je obavezna") Long reservationId
) {
}
