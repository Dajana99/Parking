package com.smartpark.payment.dto;

import jakarta.validation.constraints.NotNull;

/**
 * Primer: {"sessionId": 3} ili {"sessionId": 3, "simulateDecline": true} za odbijenu karticu.
 * Brojevi kartica se ne salju ni ne cuvaju (spec. 8.2).
 */
public record PaymentRequest(
        @NotNull(message = "Parkiranje je obavezno") Long sessionId,
        Boolean simulateDecline
) {
    public boolean declineRequested() {
        return Boolean.TRUE.equals(simulateDecline);
    }
}
