package com.smartpark.session.dto;

import com.smartpark.reservation.Reservation;
import com.smartpark.session.ParkingSession;
import com.smartpark.session.SessionStatus;
import com.smartpark.session.StartedBy;

import java.math.BigDecimal;
import java.time.Instant;

public record SessionResponse(
        Long id,
        Long reservationId,
        Long lotId,
        String lotName,
        Long spotId,
        String spotNumber,
        String plateNumber,
        Instant reservedFrom,
        Instant reservedUntil,
        Instant startedAt,
        Instant endedAt,
        BigDecimal amount,
        SessionStatus status,
        StartedBy startedBy,
        /** true kad je vozilo izaslo, a placanje jos nije uspelo - klijent nudi dugme "Plati". */
        boolean awaitingPayment,
        Long coveredBySubscriptionId,
        String resolutionNote
) {
    public static SessionResponse from(ParkingSession s) {
        Reservation r = s.getReservation();
        return new SessionResponse(
                s.getId(),
                r.getId(),
                r.getSpot().getLot().getId(),
                r.getSpot().getLot().getName(),
                r.getSpot().getId(),
                r.getSpot().getSpotNumber(),
                r.getPlateNumber(),
                r.getStartAt(),
                r.getEndAt(),
                s.getStartedAt(),
                s.getEndedAt(),
                s.getAmount(),
                s.getStatus(),
                s.getStartedBy(),
                s.isAwaitingPayment(),
                s.getCoveredBySubscriptionId(),
                s.getResolutionNote());
    }
}
