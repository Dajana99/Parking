package com.smartpark.penalty.dto;

import com.smartpark.penalty.Penalty;
import com.smartpark.penalty.PenaltyStatus;
import com.smartpark.penalty.PenaltyType;
import com.smartpark.reservation.Reservation;

import java.math.BigDecimal;
import java.time.Instant;

public record PenaltyResponse(
        Long id,
        Long reservationId,
        String lotName,
        String spotNumber,
        String plateNumber,
        PenaltyType type,
        BigDecimal amount,
        PenaltyStatus status,
        String reason,
        Instant createdAt,
        Instant voidedAt
) {
    public static PenaltyResponse from(Penalty p) {
        Reservation r = p.getReservation();
        return new PenaltyResponse(
                p.getId(),
                r.getId(),
                r.getSpot().getLot().getName(),
                r.getSpot().getSpotNumber(),
                r.getPlateNumber(),
                p.getType(),
                p.getAmount(),
                p.getStatus(),
                p.getReason(),
                p.getCreatedAt(),
                p.getVoidedAt());
    }
}
