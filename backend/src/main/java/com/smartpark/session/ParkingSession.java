package com.smartpark.session;

import com.smartpark.reservation.Reservation;
import com.smartpark.reservation.ReservationStateMachine;
import jakarta.persistence.*;

import java.math.BigDecimal;
import java.time.Instant;

/** Parking sesija (FR-13, FR-14): otvara se pri pocetku parkiranja, jedna po rezervaciji. */
@Entity
@Table(name = "parking_sessions")
public class ParkingSession {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    @Column(name = "session_id")
    private Long id;

    @OneToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "reservation_id", nullable = false, unique = true)
    private Reservation reservation;

    @Column(name = "started_at", nullable = false)
    private Instant startedAt;

    @Column(name = "ended_at")
    private Instant endedAt;

    /** Iznos za naplatu; poznat tek posle zavrsetka parkiranja. */
    @Column(precision = 10, scale = 2)
    private BigDecimal amount;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 25)
    private SessionStatus status = SessionStatus.AKTIVNA;

    @Enumerated(EnumType.STRING)
    @Column(name = "started_by", nullable = false, length = 20)
    private StartedBy startedBy = StartedBy.APLIKACIJA;

    @Column(name = "covered_by_subscription_id")
    private Long coveredBySubscriptionId;

    @Column(name = "resolved_by")
    private Long resolvedBy;

    @Column(name = "resolution_note", length = 500)
    private String resolutionNote;

    /** Menja stanje uz istu proveru kao rezervacija (FR-12). */
    public void transitionTo(SessionStatus target) {
        ReservationStateMachine.assertTransition(status.toReservationStatus(), target.toReservationStatus());
        this.status = target;
    }

    /** Vozilo je izaslo, ceka se placanje. */
    public boolean isAwaitingPayment() {
        return endedAt != null && status != SessionStatus.ZAVRSENA;
    }

    public Long getId() { return id; }
    public void setId(Long id) { this.id = id; }
    public Reservation getReservation() { return reservation; }
    public void setReservation(Reservation reservation) { this.reservation = reservation; }
    public Instant getStartedAt() { return startedAt; }
    public void setStartedAt(Instant startedAt) { this.startedAt = startedAt; }
    public Instant getEndedAt() { return endedAt; }
    public void setEndedAt(Instant endedAt) { this.endedAt = endedAt; }
    public BigDecimal getAmount() { return amount; }
    public void setAmount(BigDecimal amount) { this.amount = amount; }
    public SessionStatus getStatus() { return status; }
    public StartedBy getStartedBy() { return startedBy; }
    public void setStartedBy(StartedBy startedBy) { this.startedBy = startedBy; }
    public Long getCoveredBySubscriptionId() { return coveredBySubscriptionId; }
    public void setCoveredBySubscriptionId(Long id) { this.coveredBySubscriptionId = id; }
    public Long getResolvedBy() { return resolvedBy; }
    public void setResolvedBy(Long resolvedBy) { this.resolvedBy = resolvedBy; }
    public String getResolutionNote() { return resolutionNote; }
    public void setResolutionNote(String resolutionNote) { this.resolutionNote = resolutionNote; }
}
