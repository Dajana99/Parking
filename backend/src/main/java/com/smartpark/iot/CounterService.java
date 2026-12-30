package com.smartpark.iot;

import com.smartpark.common.exception.NotFoundException;
import com.smartpark.iot.dto.VehicleCountResponse;
import com.smartpark.lot.ParkingLotRepository;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;

/** Brojac na ulazu/izlazu (F3): prijem dogadjaja i broj vozila na lokaciji. */
@Service
public class CounterService {

    private final DeviceRepository deviceRepository;
    private final SensorReadingRepository readingRepository;
    private final ParkingLotRepository lotRepository;
    private final Clock clock;
    private final Duration silence;

    public CounterService(DeviceRepository deviceRepository,
                          SensorReadingRepository readingRepository,
                          ParkingLotRepository lotRepository,
                          Clock clock,
                          @Value("${smartpark.iot.silence-minutes:3}") long silenceMinutes) {
        this.deviceRepository = deviceRepository;
        this.readingRepository = readingRepository;
        this.lotRepository = lotRepository;
        this.clock = clock;
        this.silence = Duration.ofMinutes(silenceMinutes);
    }

    /**
     * @param lotId     {lotId} iz MQTT teme
     * @param counterId {counterId} iz MQTT teme
     * @throws IotMessageRejectedException ako poruka nije ispravna; tada se nista ne upisuje
     */
    @Transactional
    public SensorReading handleEvent(long lotId, String counterId, CounterMessage msg) {
        ReadingKind kind = kindOf(msg);
        Device counter = deviceRepository.findByCodeForUpdate(msg.deviceId())
                .orElseThrow(() -> new IotMessageRejectedException("Nepoznat uredjaj " + msg.deviceId()));
        checkCounterOfLot(counter, lotId, counterId);

        Instant now = clock.instant();
        updateVehicleCount(counter, kind, now);
        counter.markSeen(now, msg.seq());
        if (kind == ReadingKind.HEARTBEAT) {
            counter.markHeartbeat(now, silence);
        }
        return readingRepository.save(new SensorReading(
                counter, lotId, null, kind, null, msg.seq(), Instant.ofEpochMilli(msg.ts()), now));
    }

    /** Broj vozila na lokaciji, za operatera. */
    @Transactional(readOnly = true)
    public VehicleCountResponse vehicles(Long lotId) {
        if (!lotRepository.existsById(lotId)) {
            throw new NotFoundException("Lokacija " + lotId + " ne postoji");
        }
        return deviceRepository.findFirstByLotIdAndTypeOrderByIdAsc(lotId, DeviceType.BROJAC)
                .map(c -> new VehicleCountResponse(lotId, c.getVehicleCount(), c.getLastSeenAt()))
                .orElseGet(() -> new VehicleCountResponse(lotId, 0, null));
    }

    /**
     * Ulaz dodaje, a izlaz oduzima jedno vozilo. Ako se brojac dugo nije javljao, mozda je propustio
     * prolaske, pa se krece od broja mesta koja su po senzorima zauzeta. Vozilo koje tada izlazi
     * vec je oslobodilo mesto, pa se ne oduzima jos jednom.
     */
    private void updateVehicleCount(Device counter, ReadingKind kind, Instant now) {
        boolean afterBreak = counter.getLastSeenAt() == null
                || counter.getLastSeenAt().isBefore(now.minus(silence));
        int count = afterBreak
                ? (int) deviceRepository.countByLotIdAndLastOccupiedTrue(counter.getLot().getId())
                : counter.getVehicleCount();
        if (kind == ReadingKind.ULAZ) {
            count++;
        } else if (kind == ReadingKind.IZLAZ && !afterBreak) {
            count = Math.max(0, count - 1);
        }
        counter.setVehicleCount(count);
    }

    private static ReadingKind kindOf(CounterMessage msg) {
        if (msg.deviceId() == null || msg.deviceId().isBlank()) {
            throw new IotMessageRejectedException("Poruka bez deviceId");
        }
        if (msg.ts() == null || msg.seq() == null || msg.type() == null) {
            throw new IotMessageRejectedException("Poruka uredjaja " + msg.deviceId() + " bez type, ts ili seq");
        }
        return switch (msg.type()) {
            case "ENTRY" -> ReadingKind.ULAZ;
            case "EXIT" -> ReadingKind.IZLAZ;
            case "HEARTBEAT" -> ReadingKind.HEARTBEAT;
            default -> throw new IotMessageRejectedException("Nepoznat dogadjaj brojaca: " + msg.type());
        };
    }

    /** Uredjaj mora biti aktivan brojac bas te lokacije. */
    private static void checkCounterOfLot(Device device, long lotId, String counterId) {
        if (!device.isActive()) {
            throw new IotMessageRejectedException("Uredjaj " + device.getCode() + " nije aktivan");
        }
        if (device.getType() != DeviceType.BROJAC) {
            throw new IotMessageRejectedException("Uredjaj " + device.getCode() + " nije brojac");
        }
        if (device.getLot().getId() != lotId || !device.getCounterCode().equals(counterId)) {
            throw new IotMessageRejectedException("Uredjaj " + device.getCode() + " nije brojac "
                    + counterId + " na lokaciji " + lotId);
        }
    }
}
