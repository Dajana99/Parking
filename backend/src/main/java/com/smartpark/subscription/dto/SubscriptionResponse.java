package com.smartpark.subscription.dto;

import com.smartpark.subscription.Subscription;
import com.smartpark.subscription.SubscriptionStatus;

import java.math.BigDecimal;
import java.time.Instant;

public record SubscriptionResponse(
        Long id,
        Long planId,
        String planName,
        Long lotId,
        String lotName,
        BigDecimal price,
        Instant startDate,
        Instant endDate,
        SubscriptionStatus status,
        Instant createdAt
) {
    public static SubscriptionResponse from(Subscription s) {
        return new SubscriptionResponse(
                s.getId(),
                s.getPlan().getId(),
                s.getPlan().getName(),
                s.getPlan().getLot().getId(),
                s.getPlan().getLot().getName(),
                s.getPlan().getPrice(),
                s.getStartDate(),
                s.getEndDate(),
                s.getStatus(),
                s.getCreatedAt());
    }
}
