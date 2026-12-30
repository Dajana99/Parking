package com.smartpark.iot;

import com.smartpark.lot.ParkingSpot;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;

/**
 * Prijem ocitavanja senzora zauzetosti (F3). Proverava da poruka zaista dolazi od senzora
 * tog mesta, upisuje je u sensor_readings i prosledjuje promenu zauzetosti poslovnom procesu
 * (SpotOccupancyHandler: pocetak/kraj parkiranja, upozorenja).
 * Ulaz je nezavisan od MQTT-a, pa ga testovi i simulacije mogu zvati direktno.
 */
@Service
public class SensorReadingService {

    private final DeviceRepository deviceRepository;
    private final SensorReadingRepository readingRepository;
    private final SpotOccupancyHandler occupancyHandler;
    private final AnomalyService anomalyService;
    private final Clock clock;
    private final Duration silence;

    public SensorReadingService(DeviceRepository deviceRepository,
                                SensorReadingRepository readingRepository,
                                SpotOccupancyHandler occupancyHandler,
                                AnomalyService anomalyService,
                                Clock clock,
                                @Value("${smartpark.iot.silence-minutes:3}") long silenceMinutes) {
        this.deviceRepository = deviceRepository;
        this.readingRepository = readingRepository;
        this.occupancyHandler = occupancyHandler;
        this.anomalyService = anomalyService;
        this.clock = clock;
        this.silence = Duration.ofMinutes(silenceMinutes);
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

        if (heartbeat) {
            device.markHeartbeat(now, silence);
        } else {
            boolean changed = !msg.occupied().equals(device.getLastOccupied());
            device.setLastOccupied(msg.occupied());
            if (changed) {
                anomalyService.checkFlicker(device, now);
            }
            occupancyHandler.apply(spot, device, msg.occupied());
        }
        return reading;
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
