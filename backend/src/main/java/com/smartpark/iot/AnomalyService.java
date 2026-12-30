package com.smartpark.iot;

import com.smartpark.lot.ParkingLot;
import com.smartpark.lot.ParkingSpot;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.event.EventListener;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Isolation;
import org.springframework.transaction.annotation.Transactional;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.Comparator;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.stream.Collectors;

/**
 * Pravila za anomalije (F3):
 * <ul>
 *   <li>TREPERENJE - senzor za kratko vreme mnogo puta promeni zauzeto/slobodno; proverava se pri svakoj promeni</li>
 *   <li>SENZOR_CUTI - uredjaj se ne javlja, a ostali na lokaciji rade; ako cute svi, jedno upozorenje za lokaciju</li>
 *   <li>NESLAGANJE_BROJACA - broj vozila po brojacu nije jednak broju zauzetih mesta po senzorima</li>
 * </ul>
 * Cetvrto pravilo, ZAUZETO_BEZ_REZERVACIJE, je u SpotOccupancyHandler-u.
 * Poslednja dva periodicno pokrece AnomalyScheduler.
 */
@Service
public class AnomalyService {

    private final DeviceRepository deviceRepository;
    private final SensorReadingRepository readingRepository;
    private final AlertRepository alertRepository;
    private final AlertService alertService;
    private final Clock clock;
    private final Duration silence;
    private final Duration flickerWindow;
    private final int flickerChanges;
    private final Duration counterQuiet;

    public AnomalyService(DeviceRepository deviceRepository,
                          SensorReadingRepository readingRepository,
                          AlertRepository alertRepository,
                          AlertService alertService,
                          Clock clock,
                          @Value("${smartpark.iot.silence-minutes:3}") long silenceMinutes,
                          @Value("${smartpark.iot.flicker-window-seconds:60}") long flickerWindowSeconds,
                          @Value("${smartpark.iot.flicker-changes:6}") int flickerChanges,
                          @Value("${smartpark.iot.counter-quiet-seconds:5}") long counterQuietSeconds) {
        this.deviceRepository = deviceRepository;
        this.readingRepository = readingRepository;
        this.alertRepository = alertRepository;
        this.alertService = alertService;
        this.clock = clock;
        this.silence = Duration.ofMinutes(silenceMinutes);
        this.flickerWindow = Duration.ofSeconds(flickerWindowSeconds);
        this.flickerChanges = flickerChanges;
        this.counterQuiet = Duration.ofSeconds(counterQuietSeconds);
    }

    // ------------------------------------------------------------------ treperenje

    /** Poziva SensorReadingService kad senzor promeni stanje, u istoj transakciji. */
    @Transactional
    public void checkFlicker(Device sensor, Instant now) {
        if (isFlickering(sensor.getId(), now)) {
            ParkingSpot spot = sensor.getSpot();
            alertService.raise(AlertType.TREPERENJE, sensor.getLot().getId(), spot.getId(), sensor.getId(),
                    "Senzor mesta " + spot.getSpotNumber() + " (" + sensor.getLot().getName()
                            + ") stalno menja zauzeto/slobodno");
        }
    }

    private boolean isFlickering(Long deviceId, Instant now) {
        List<SensorReading> recent = readingRepository.findByDeviceIdAndKindAndReceivedAtAfterOrderByIdAsc(
                deviceId, ReadingKind.ZAUZETOST, now.minus(flickerWindow));
        int changes = 0;
        for (int i = 1; i < recent.size(); i++) {
            if (!recent.get(i).getOccupied().equals(recent.get(i - 1).getOccupied())) {
                changes++;
            }
        }
        return changes >= flickerChanges;
    }

    // ------------------------------------------------------------------ senzor cuti

    /** Proverava samo lokacije sa kojih je heartbeat bar jednom stigao. */
    @Transactional
    public void checkSilence(Instant now) {
        Map<ParkingLot, List<Device>> byLot = deviceRepository.findActiveOnMonitoredLots().stream()
                .collect(Collectors.groupingBy(Device::getLot));
        byLot.forEach((lot, devices) -> checkLotSilence(lot, devices, now));
    }

    private void checkLotSilence(ParkingLot lot, List<Device> devices, Instant now) {
        Instant limit = now.minus(silence);
        Instant lastHeartbeat = devices.stream().map(Device::getLastHeartbeatAt)
                .filter(Objects::nonNull).max(Comparator.naturalOrder()).orElseThrow();
        if (lastHeartbeat.isBefore(limit)) {
            // verovatno je pao broker ili mreza, pa je jedno upozorenje dovoljno
            if (!alertRepository.existsByTypeAndLotIdAndDeviceIdIsNullAndCreatedAtAfter(
                    AlertType.SENZOR_CUTI, lot.getId(), lastHeartbeat)) {
                alertService.raise(AlertType.SENZOR_CUTI, lot.getId(), null, null,
                        lot.getName() + ": nijedan uredjaj se ne javlja vise od " + silence.toMinutes() + " min");
            }
            return;
        }
        // posle pokretanja se svim uredjajima ostavlja isto vreme da se jave
        boolean runningLongEnough = devices.stream().anyMatch(d -> d.getLastHeartbeatAt() != null
                && !d.getLastHeartbeatAt().isBefore(limit) && d.getHeartbeatSince().isBefore(limit));
        if (runningLongEnough) {
            devices.stream()
                    .filter(d -> d.getLastSeenAt() == null || d.getLastSeenAt().isBefore(limit))
                    .forEach(this::raiseSilent);
        }
    }

    private void raiseSilent(Device device) {
        Instant silentSince = device.getLastSeenAt() == null ? device.getCreatedAt() : device.getLastSeenAt();
        if (alertRepository.existsByTypeAndDeviceIdAndCreatedAtAfter(
                AlertType.SENZOR_CUTI, device.getId(), silentSince)) {
            return;
        }
        ParkingSpot spot = device.getSpot();
        String what = spot == null ? "Brojac vozila" : "Senzor mesta " + spot.getSpotNumber();
        alertService.raise(AlertType.SENZOR_CUTI, device.getLot().getId(), spot == null ? null : spot.getId(),
                device.getId(), what + " (" + device.getLot().getName() + ") se ne javlja vise od "
                        + silence.toMinutes() + " min");
    }

    // ------------------------------------------------------------------ neslaganje brojaca

    /** REPEATABLE_READ: broj vozila i zauzeta mesta moraju biti iz istog trenutka. */
    @Transactional(isolation = Isolation.REPEATABLE_READ)
    public void checkCounters(Instant now) {
        for (Device counter : deviceRepository.findByTypeAndActiveTrueAndLastHeartbeatAtAfter(
                DeviceType.BROJAC, now.minus(silence))) {
            Long lotId = counter.getLot().getId();
            Set<Long> flickering = flickeringSensors(lotId, now);
            // dok se neko krece, vozilo je mozda izmedju ulaza i mesta, pa se brojevi privremeno razlikuju
            boolean movement = readingRepository.findDevicesWithMovement(lotId, now.minus(counterQuiet)).stream()
                    .anyMatch(id -> !flickering.contains(id));
            if (movement) {
                continue;
            }
            int occupied = occupiedSpots(lotId, flickering);
            if (counter.getVehicleCount() != occupied) {
                alertService.raise(AlertType.NESLAGANJE_BROJACA, lotId, null, counter.getId(),
                        counter.getLot().getName() + ": brojac vidi " + counter.getVehicleCount()
                                + " vozila, a senzori " + occupied + " zauzetih mesta");
            }
        }
    }

    /** Operater je proverio parking i zatvorio neslaganje, pa brojac krece od stanja senzora. */
    @EventListener
    public void onAlertClosed(AlertClosedEvent event) {
        if (event.type() == AlertType.NESLAGANJE_BROJACA) {
            int occupied = occupiedSpots(event.lotId(), flickeringSensors(event.lotId(), clock.instant()));
            deviceRepository.findCounterForUpdate(event.lotId()).ifPresent(c -> c.setVehicleCount(occupied));
        }
    }

    private int occupiedSpots(Long lotId, Set<Long> ignoredSensors) {
        return (int) deviceRepository.findByLotIdAndLastOccupiedTrue(lotId).stream()
                .filter(d -> !ignoredSensors.contains(d.getId()))
                .count();
    }

    /** Senzori koji upravo trepere: njihovo stanje nije pouzdano, pa se ne racuna. */
    private Set<Long> flickeringSensors(Long lotId, Instant now) {
        return alertRepository.findByTypeAndLotIdAndStatusIn(AlertType.TREPERENJE, lotId, AlertService.NOT_CLOSED)
                .stream().map(Alert::getDeviceId)
                .filter(id -> isFlickering(id, now))
                .collect(Collectors.toSet());
    }
}
