package com.smartpark.payment.dto;

import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.AssertTrue;

/**
 * Placanje parkiranja ili kazne - popunjava se tacno jedno od sessionId / penaltyId.
 * Primeri: {"sessionId": 3}, {"penaltyId": 8}, {"sessionId": 3, "simulateDecline": true}.
 * Brojevi kartica se ne salju ni ne cuvaju (spec. 8.2). Pretplata se placa pri kupovini (/api/subscriptions).
 */
public record PaymentRequest(
        Long sessionId,
        Long penaltyId,
        Boolean simulateDecline
) {
    public boolean declineRequested() {
        return Boolean.TRUE.equals(simulateDecline);
    }

    @AssertTrue(message = "Popunite tacno jedno: sessionId ili penaltyId")
    @Schema(hidden = true)
    public boolean isExactlyOneTarget() {
        return (sessionId == null) != (penaltyId == null);
    }
}
