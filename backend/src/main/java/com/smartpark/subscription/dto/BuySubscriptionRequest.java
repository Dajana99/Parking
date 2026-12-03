package com.smartpark.subscription.dto;

import jakarta.validation.constraints.NotNull;

/** Primer: {"planId": 2} ili {"planId": 2, "simulateDecline": true} */
public record BuySubscriptionRequest(
        @NotNull(message = "Tip pretplate je obavezan") Long planId,
        Boolean simulateDecline
) {
    public boolean declineRequested() {
        return Boolean.TRUE.equals(simulateDecline);
    }
}
