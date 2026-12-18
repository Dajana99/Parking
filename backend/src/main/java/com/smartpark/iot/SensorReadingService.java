package com.smartpark.iot;

import com.smartpark.lot.ParkingSpot;
import com.smartpark.lot.SpotStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Clock;
import java.time.Instant;

/**
 * Prijem ocitavanja senzora zauzetosti (F3). Proverava da poruka zaista dolazi od senzora
 * tog mesta, upisuje je u sensor_readings i menja status mesta.
 * Ulaz je nezavisan od MQTT-a, pa ga testovi i simulacije mogu zvati direktno.
 */
@Service
public class SensorReadingService {

    private final DeviceRepository deviceRepository;
    private final SensorReadingRepository readingRepository;
    private final Clock clock;

    public SensorReadingService(DeviceRepository deviceRepository,
                                SensorReadingRepository readingRepository,
                                Clock clock) {
        this.deviceRepository = deviceRepository;
        this.readingRepository = readingRepository;
        this.clock = clock;
    }

    /**
     * @param lotId  {lotId} iz MQTT teme
     * @param spotId {spotId} iz MQTT teme
     * @throws IotMessageRejectedException ako poruka nije ispravna; tada se nista ne upisuje
     */
    @Transactional
    public SensorReading handleOccupancy(long lotId, long spotId, OccupancyMessage msg) {
        validateFields(msg);
        Device device = deviceRepository.findByCode(msg.deviceId())
                .orElseThrow(() -> new IotMessageRejectedException("Nepoznat uredjaj " + msg.deviceId()));
        ParkingSpot spot = checkSensorOfSpot(device, lotId, spotId);

        Instant now = clock.instant();
        boolean heartbeat = msg.isHeartbeat();
        SensorReading reading = readingRepository.save(new SensorReading(
                device, lotId, spotId,
                heartbeat ? ReadingKind.HEARTBEAT : ReadingKind.ZAUZETOST,
                heartbeat ? null : msg.occupied(),
                msg.seq(), Instant.ofEpochMilli(msg.ts()), now));
        device.markSeen(now, msg.seq());

        if (!heartbeat) {
            applyOccupancy(spot, msg.occupied());
        }
        return reading;
    }

    /** Status mesta prati senzor; mesto van upotrebe se ne dira. */
    private void applyOccupancy(ParkingSpot spot, boolean occupied) {
        if (spot.getStatus() == SpotStatus.VAN_UPOTREBE) {
            return;
        }
        if (occupied) {
            spot.setStatus(SpotStatus.ZAUZETO);
        } else if (spot.getStatus() == SpotStatus.ZAUZETO) {
            spot.setStatus(SpotStatus.SLOBODNO);
        }
    }

    private static void validateFields(OccupancyMessage msg) {
        if (msg.deviceId() == null || msg.deviceId().isBlank()) {
            throw new IotMessageRejectedException("Poruka bez deviceId");
        }
        if (msg.ts() == null || msg.seq() == null) {
            throw new IotMessageRejectedException("Poruka uredjaja " + msg.deviceId() + " bez ts ili seq");
        }
        if (!msg.isHeartbeat() && msg.occupied() == null) {
            throw new IotMessageRejectedException("Ocitavanje uredjaja " + msg.deviceId() + " bez polja occupied");
        }
    }

    /** Uredjaj mora biti aktivan senzor bas tog mesta na toj lokaciji. */
    private static ParkingSpot checkSensorOfSpot(Device device, long lotId, long spotId) {
        if (!device.isActive()) {
            throw new IotMessageRejectedException("Uredjaj " + device.getCode() + " nije aktivan");
        }
        if (device.getType() != DeviceType.SENZOR_MESTA) {
            throw new IotMessageRejectedException("Uredjaj " + device.getCode() + " nije senzor mesta");
        }
        ParkingSpot spot = device.getSpot();
        if (spot.getId() != spotId || device.getLot().getId() != lotId) {
            throw new IotMessageRejectedException("Uredjaj " + device.getCode() + " ne prati mesto "
                    + spotId + " na lokaciji " + lotId);
        }
        return spot;
    }
}
