package com.smartpark.history;

import com.smartpark.payment.dto.PaymentResponse;
import com.smartpark.penalty.dto.PenaltyResponse;
import com.smartpark.session.dto.SessionResponse;
import com.smartpark.subscription.dto.SubscriptionResponse;

import java.util.List;

/** FR-19: istorija parkiranja, placanja i kazni (i pretplata) prijavljenog vozaca u jednom odgovoru. */
public record HistoryResponse(
        List<SessionResponse> sessions,
        List<PaymentResponse> payments,
        List<PenaltyResponse> penalties,
        List<SubscriptionResponse> subscriptions
) {
}
