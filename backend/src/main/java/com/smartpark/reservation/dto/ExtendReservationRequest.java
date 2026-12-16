package com.smartpark.reservation.dto;

import jakarta.validation.constraints.NotNull;

import java.time.OffsetDateTime;

/**
 * Novi kraj rezervacije (ne broj minuta), pa dvostruki klik na "Produzi" ne produzava dva puta.
 * Primer: {"endAt": "2026-12-01T12:30:00+01:00"}
 */
public record ExtendReservationRequest(
        @NotNull(message = "Novi kraj je obavezan") OffsetDateTime endAt
) {
}
