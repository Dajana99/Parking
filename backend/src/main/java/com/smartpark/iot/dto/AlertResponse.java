package com.smartpark.iot.dto;

import com.smartpark.iot.Alert;
import com.smartpark.iot.AlertStatus;
import com.smartpark.iot.AlertType;

import java.time.Instant;

/** Upozorenje za operatera. spotId i spotNumber su null kad se ne odnosi na jedno mesto. */
public record AlertResponse(
        Long id,
        AlertType type,
        Long lotId,
        String lotName,
        Long spotId,
        String spotNumber,
        String message,
        AlertStatus status,
        Instant createdAt,
        Instant acknowledgedAt,
        Instant closedAt,
        String resolutionNote
) {
    public static AlertResponse from(Alert a, String lotName, String spotNumber) {
        return new AlertResponse(a.getId(), a.getType(), a.getLotId(), lotName, a.getSpotId(), spotNumber,
                a.getMessage(), a.getStatus(), a.getCreatedAt(), a.getAcknowledgedAt(), a.getClosedAt(),
                a.getResolutionNote());
    }
}
