package com.smartpark.payment;

import jakarta.persistence.*;

import java.math.BigDecimal;
import java.time.Instant;

/**
 * Jedan pokusaj simuliranog placanja (FR-17). Odnosi se na tacno jednu stvar:
 * parking sesiju, pretplatu ili kaznu (CHECK chk_payment_target u bazi).
 * Cuvaju se samo ID-jevi, bez veza na entitete, da moduli ostanu nezavisni.
 */
@Entity
@Table(name = "payments")
public class Payment {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    @Column(name = "payment_id")
    private Long id;

    @Column(name = "session_id")
    private Long sessionId;

    @Column(name = "subscription_id")
    private Long subscriptionId;

    @Column(name = "penalty_id")
    private Long penaltyId;

    @Column(nullable = false, precision = 10, scale = 2)
    private BigDecimal amount;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 20)
    private PaymentStatus status;

    @Column(name = "failure_reason")
    private String failureReason;

    @Column(name = "created_at", nullable = false, updatable = false)
    private Instant createdAt;

    protected Payment() {
        // za JPA
    }

    private Payment(BigDecimal amount, boolean success, String failureReason) {
        this.amount = amount;
        this.status = success ? PaymentStatus.USPESNO : PaymentStatus.NEUSPESNO;
        this.failureReason = success ? null : failureReason;
    }

    public static Payment forSession(Long sessionId, BigDecimal amount, boolean success, String failureReason) {
        Payment p = new Payment(amount, success, failureReason);
        p.sessionId = sessionId;
        return p;
    }

    public static Payment forSubscription(Long subscriptionId, BigDecimal amount) {
        Payment p = new Payment(amount, true, null);
        p.subscriptionId = subscriptionId;
        return p;
    }

    public static Payment forPenalty(Long penaltyId, BigDecimal amount, boolean success, String failureReason) {
        Payment p = new Payment(amount, success, failureReason);
        p.penaltyId = penaltyId;
        return p;
    }

    @PrePersist
    void onCreate() {
        if (createdAt == null) {
            createdAt = Instant.now();
        }
    }

    public boolean isSuccessful() {
        return status == PaymentStatus.USPESNO;
    }

    public Long getId() { return id; }
    public Long getSessionId() { return sessionId; }
    public Long getSubscriptionId() { return subscriptionId; }
    public Long getPenaltyId() { return penaltyId; }
    public BigDecimal getAmount() { return amount; }
    public PaymentStatus getStatus() { return status; }
    public String getFailureReason() { return failureReason; }
    public Instant getCreatedAt() { return createdAt; }
}
