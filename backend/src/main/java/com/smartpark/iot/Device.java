package com.smartpark.iot;

import com.smartpark.lot.ParkingLot;
import com.smartpark.lot.ParkingSpot;
import jakarta.persistence.*;

import java.time.Duration;
import java.time.Instant;

/** IoT uredjaj: senzor jednog mesta ili brojac na ulazu/izlazu lokacije. */
@Entity
@Table(name = "devices")
public class Device {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    @Column(name = "device_id")
    private Long id;

    /** Oznaka koju uredjaj salje u polju deviceId. */
    @Column(name = "device_code", nullable = false, unique = true, length = 64)
    private String code;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 20)
    private DeviceType type;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "lot_id", nullable = false)
    private ParkingLot lot;

    /** Samo za senzor. */
    @OneToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "spot_id", unique = true)
    private ParkingSpot spot;

    /** Samo za brojac: {counterId} iz MQTT teme. */
    @Column(name = "counter_code", length = 40)
    private String counterCode;

    /** Kljuc za HMAC potpis (faza C). */
    @Column(name = "hmac_key", length = 128)
    private String hmacKey;

    @Column(nullable = false)
    private boolean active = true;

    @Column(name = "last_seen_at")
    private Instant lastSeenAt;

    /** Poslednji heartbeat i od kada stize bez prekida (pravilo "senzor cuti"). */
    @Column(name = "last_heartbeat_at")
    private Instant lastHeartbeatAt;

    @Column(name = "heartbeat_since")
    private Instant heartbeatSince;

    @Column(name = "last_seq")
    private Long lastSeq;

    /** Samo za brojac: koliko je vozila trenutno na lokaciji. */
    @Column(name = "vehicle_count", nullable = false)
    private int vehicleCount;

    /** Samo za senzor: poslednje javljeno stanje, null dok se ne javi. */
    @Column(name = "last_occupied")
    private Boolean lastOccupied;

    @Column(name = "created_at", nullable = false, updatable = false)
    private Instant createdAt;

    @PrePersist
    void onCreate() {
        if (createdAt == null) {
            createdAt = Instant.now();
        }
    }

    /** Belezi da se uredjaj javio (ocitavanje ili heartbeat). */
    public void markSeen(Instant at, long seq) {
        this.lastSeenAt = at;
        this.lastSeq = seq;
    }

    /** @param maxGap razmak posle kog se racuna da je uredjaj bio u prekidu */
    public void markHeartbeat(Instant at, Duration maxGap) {
        if (lastHeartbeatAt == null || lastHeartbeatAt.isBefore(at.minus(maxGap))) {
            heartbeatSince = at;
        }
        lastHeartbeatAt = at;
    }

    public Long getId() { return id; }
    public void setId(Long id) { this.id = id; }
    public String getCode() { return code; }
    public void setCode(String code) { this.code = code; }
    public DeviceType getType() { return type; }
    public void setType(DeviceType type) { this.type = type; }
    public ParkingLot getLot() { return lot; }
    public void setLot(ParkingLot lot) { this.lot = lot; }
    public ParkingSpot getSpot() { return spot; }
    public void setSpot(ParkingSpot spot) { this.spot = spot; }
    public String getCounterCode() { return counterCode; }
    public void setCounterCode(String counterCode) { this.counterCode = counterCode; }
    public String getHmacKey() { return hmacKey; }
    public void setHmacKey(String hmacKey) { this.hmacKey = hmacKey; }
    public boolean isActive() { return active; }
    public void setActive(boolean active) { this.active = active; }
    public Instant getLastSeenAt() { return lastSeenAt; }
    public Instant getLastHeartbeatAt() { return lastHeartbeatAt; }
    public Instant getHeartbeatSince() { return heartbeatSince; }
    public Long getLastSeq() { return lastSeq; }
    public int getVehicleCount() { return vehicleCount; }
    public void setVehicleCount(int vehicleCount) { this.vehicleCount = vehicleCount; }
    public Boolean getLastOccupied() { return lastOccupied; }
    public void setLastOccupied(Boolean lastOccupied) { this.lastOccupied = lastOccupied; }
    public Instant getCreatedAt() { return createdAt; }
}
