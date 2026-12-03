package com.smartpark.subscription;

import com.smartpark.common.exception.InvalidStateTransitionException;
import jakarta.persistence.*;

import java.time.Instant;

/** FR-20, FR-21: kupljena pretplata vozaca; vazi u intervalu [startDate, endDate). */
@Entity
@Table(name = "subscriptions")
public class Subscription {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    @Column(name = "subscription_id")
    private Long id;

    /** Samo ID, kao kod rezervacije - pri brisanju naloga postaje NULL. */
    @Column(name = "user_id")
    private Long userId;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "plan_id", nullable = false)
    private SubscriptionPlan plan;

    @Column(name = "start_date", nullable = false)
    private Instant startDate;

    @Column(name = "end_date", nullable = false)
    private Instant endDate;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 20)
    private SubscriptionStatus status = SubscriptionStatus.AKTIVNA;

    @Column(name = "created_at", nullable = false, updatable = false)
    private Instant createdAt;

    @PrePersist
    void onCreate() {
        if (createdAt == null) {
            createdAt = Instant.now();
        }
    }

    /** Iz stanja AKTIVNA se prelazi u ISTEKLA ili OTKAZANA; ostala stanja su konacna. */
    public void transitionTo(SubscriptionStatus target) {
        if (status != SubscriptionStatus.AKTIVNA || target == SubscriptionStatus.AKTIVNA) {
            throw new InvalidStateTransitionException(status, target);
        }
        status = target;
    }

    public boolean covers(Instant at) {
        return status == SubscriptionStatus.AKTIVNA && !at.isBefore(startDate) && at.isBefore(endDate);
    }

    public Long getId() { return id; }
    public void setId(Long id) { this.id = id; }
    public Long getUserId() { return userId; }
    public void setUserId(Long userId) { this.userId = userId; }
    public SubscriptionPlan getPlan() { return plan; }
    public void setPlan(SubscriptionPlan plan) { this.plan = plan; }
    public Instant getStartDate() { return startDate; }
    public void setStartDate(Instant startDate) { this.startDate = startDate; }
    public Instant getEndDate() { return endDate; }
    public void setEndDate(Instant endDate) { this.endDate = endDate; }
    public SubscriptionStatus getStatus() { return status; }
    public Instant getCreatedAt() { return createdAt; }
}
