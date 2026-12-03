package com.smartpark.subscription.dto;

import com.smartpark.subscription.SubscriptionPlan;

import java.math.BigDecimal;

public record PlanResponse(
        Long id,
        Long lotId,
        String lotName,
        String name,
        int durationDays,
        BigDecimal price,
        boolean active
) {
    public static PlanResponse from(SubscriptionPlan p) {
        return new PlanResponse(p.getId(), p.getLot().getId(), p.getLot().getName(), p.getName(),
                p.getDurationDays(), p.getPrice(), p.isActive());
    }
}
