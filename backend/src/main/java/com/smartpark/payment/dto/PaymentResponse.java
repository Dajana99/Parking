package com.smartpark.payment.dto;

import com.smartpark.payment.Payment;
import com.smartpark.payment.PaymentStatus;

import java.math.BigDecimal;
import java.time.Instant;

public record PaymentResponse(
        Long id,
        Long sessionId,
        Long subscriptionId,
        Long penaltyId,
        BigDecimal amount,
        PaymentStatus status,
        String failureReason,
        Instant createdAt
) {
    public static PaymentResponse from(Payment p) {
        return new PaymentResponse(
                p.getId(),
                p.getSessionId(),
                p.getSubscriptionId(),
                p.getPenaltyId(),
                p.getAmount(),
                p.getStatus(),
                p.getFailureReason(),
                p.getCreatedAt());
    }
}
