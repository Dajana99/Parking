package com.smartpark.iot;

import jakarta.persistence.*;

import java.time.Instant;

/**
 * Jedna primljena poruka uredjaja. Cuva se svaka (i heartbeat), jer na istoriji
 * rade pravila za anomalije i izvestaji. Lokacija i mesto se cuvaju kao ID-jevi.
 */
@Entity
@Table(name = "sensor_readings")
public class SensorReading {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    @Column(name = "reading_id")
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "device_id", nullable = false)
    private Device device;

    @Column(name = "lot_id", nullable = false)
    private Long lotId;

    @Column(name = "spot_id")
    private Long spotId;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 20)
    private ReadingKind kind;

    /** Samo za ZAUZETOST. */
    @Column
    private Boolean occupied;

    @Column(nullable = false)
    private long seq;

    @Column(name = "device_ts", nullable = false)
    private Instant deviceTs;

    @Column(name = "received_at", nullable = false)
    private Instant receivedAt;

    protected SensorReading() {
    }

    public SensorReading(Device device, Long lotId, Long spotId, ReadingKind kind, Boolean occupied,
                         long seq, Instant deviceTs, Instant receivedAt) {
        this.device = device;
        this.lotId = lotId;
        this.spotId = spotId;
        this.kind = kind;
        this.occupied = occupied;
        this.seq = seq;
        this.deviceTs = deviceTs;
        this.receivedAt = receivedAt;
    }

    public Long getId() { return id; }
    public Device getDevice() { return device; }
    public Long getLotId() { return lotId; }
    public Long getSpotId() { return spotId; }
    public ReadingKind getKind() { return kind; }
    public Boolean getOccupied() { return occupied; }
    public long getSeq() { return seq; }
    public Instant getDeviceTs() { return deviceTs; }
    public Instant getReceivedAt() { return receivedAt; }
}
