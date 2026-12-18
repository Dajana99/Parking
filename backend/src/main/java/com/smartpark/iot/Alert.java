package com.smartpark.iot;

import jakarta.persistence.*;

import java.time.Instant;

/** Upozorenje za operatera: OTVORENO -> POTVRDJENO -> ZATVORENO (uz napomenu). */
@Entity
@Table(name = "alerts")
public class Alert {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    @Column(name = "alert_id")
    private Long id;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 40)
    private AlertType type;

    @Column(name = "lot_id", nullable = false)
    private Long lotId;

    @Column(name = "spot_id")
    private Long spotId;

    @Column(name = "device_id")
    private Long deviceId;

    @Column(nullable = false, length = 500)
    private String message;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 20)
    private AlertStatus status = AlertStatus.OTVORENO;

    @Column(name = "created_at", nullable = false, updatable = false)
    private Instant createdAt;

    @Column(name = "acknowledged_by")
    private Long acknowledgedBy;

    @Column(name = "acknowledged_at")
    private Instant acknowledgedAt;

    @Column(name = "closed_by")
    private Long closedBy;

    @Column(name = "closed_at")
    private Instant closedAt;

    @Column(name = "resolution_note", length = 500)
    private String resolutionNote;

    protected Alert() {
    }

    public Alert(AlertType type, Long lotId, Long spotId, Long deviceId, String message, Instant createdAt) {
        this.type = type;
        this.lotId = lotId;
        this.spotId = spotId;
        this.deviceId = deviceId;
        this.message = message;
        this.createdAt = createdAt;
    }

    public void acknowledge(Long operatorId, Instant at) {
        this.status = AlertStatus.POTVRDJENO;
        this.acknowledgedBy = operatorId;
        this.acknowledgedAt = at;
    }

    public void close(Long operatorId, Instant at, String note) {
        this.status = AlertStatus.ZATVORENO;
        this.closedBy = operatorId;
        this.closedAt = at;
        this.resolutionNote = note;
    }

    public Long getId() { return id; }
    public AlertType getType() { return type; }
    public Long getLotId() { return lotId; }
    public Long getSpotId() { return spotId; }
    public Long getDeviceId() { return deviceId; }
    public String getMessage() { return message; }
    public AlertStatus getStatus() { return status; }
    public Instant getCreatedAt() { return createdAt; }
    public Long getAcknowledgedBy() { return acknowledgedBy; }
    public Instant getAcknowledgedAt() { return acknowledgedAt; }
    public Long getClosedBy() { return closedBy; }
    public Instant getClosedAt() { return closedAt; }
    public String getResolutionNote() { return resolutionNote; }
}
