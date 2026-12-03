package com.smartpark.penalty;

import com.smartpark.common.exception.InvalidStateTransitionException;
import com.smartpark.reservation.Reservation;
import jakarta.persistence.*;

import java.math.BigDecimal;
import java.time.Instant;

/** Kazna (FR-23, FR-24): vezana za rezervaciju, iznos se uzima iz cenovnika lokacije. */
@Entity
@Table(name = "penalties")
public class Penalty {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    @Column(name = "penalty_id")
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "reservation_id", nullable = false)
    private Reservation reservation;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 30)
    private PenaltyType type;

    @Column(nullable = false, precision = 10, scale = 2)
    private BigDecimal amount;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 20)
    private PenaltyStatus status = PenaltyStatus.NEPLACENA;

    /** Obrazlozenje operatera pri ponistavanju. */
    @Column(length = 500)
    private String reason;

    @Column(name = "created_at", nullable = false, updatable = false)
    private Instant createdAt;

    @Column(name = "voided_by")
    private Long voidedBy;

    @Column(name = "voided_at")
    private Instant voidedAt;

    protected Penalty() {
        // za JPA
    }

    public Penalty(Reservation reservation, PenaltyType type, BigDecimal amount, Instant createdAt) {
        this.reservation = reservation;
        this.type = type;
        this.amount = amount;
        this.createdAt = createdAt;
    }

    public void markPaid() {
        assertUnpaid(PenaltyStatus.PLACENA);
        status = PenaltyStatus.PLACENA;
    }

    public void voidBy(Long operatorId, String reason, Instant at) {
        assertUnpaid(PenaltyStatus.PONISTENA);
        this.status = PenaltyStatus.PONISTENA;
        this.voidedBy = operatorId;
        this.reason = reason;
        this.voidedAt = at;
    }

    private void assertUnpaid(PenaltyStatus target) {
        if (status != PenaltyStatus.NEPLACENA) {
            throw new InvalidStateTransitionException(status, target);
        }
    }

    public Long getId() { return id; }
    public void setId(Long id) { this.id = id; }
    public Reservation getReservation() { return reservation; }
    public PenaltyType getType() { return type; }
    public BigDecimal getAmount() { return amount; }
    public PenaltyStatus getStatus() { return status; }
    public String getReason() { return reason; }
    public Instant getCreatedAt() { return createdAt; }
    public Long getVoidedBy() { return voidedBy; }
    public Instant getVoidedAt() { return voidedAt; }
}
