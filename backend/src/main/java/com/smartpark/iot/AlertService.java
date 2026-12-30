package com.smartpark.iot;

import com.smartpark.common.exception.ConflictException;
import com.smartpark.common.exception.NotFoundException;
import com.smartpark.iot.dto.AlertResponse;
import com.smartpark.lot.ParkingLot;
import com.smartpark.lot.ParkingLotRepository;
import com.smartpark.lot.ParkingSpot;
import com.smartpark.lot.ParkingSpotRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.data.domain.PageRequest;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Clock;
import java.util.Collection;
import java.util.EnumSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import java.util.stream.Collectors;

/**
 * Upozorenja za operatera: pravljenje, pregled, potvrda i zatvaranje uz napomenu.
 * Za isto mesto (ili uredjaj) i istu vrstu postoji najvise jedno nezatvoreno upozorenje,
 * pa ponovljena ocitavanja ne prave gomilu duplikata.
 */
@Service
public class AlertService {

    static final Collection<AlertStatus> NOT_CLOSED = EnumSet.of(AlertStatus.OTVORENO, AlertStatus.POTVRDJENO);

    private static final Logger log = LoggerFactory.getLogger(AlertService.class);
    private static final int MAX_RESULTS = 200;

    private final AlertRepository alertRepository;
    private final ParkingLotRepository lotRepository;
    private final ParkingSpotRepository spotRepository;
    private final ApplicationEventPublisher events;
    private final Clock clock;

    public AlertService(AlertRepository alertRepository,
                        ParkingLotRepository lotRepository,
                        ParkingSpotRepository spotRepository,
                        ApplicationEventPublisher events,
                        Clock clock) {
        this.alertRepository = alertRepository;
        this.lotRepository = lotRepository;
        this.spotRepository = spotRepository;
        this.events = events;
        this.clock = clock;
    }

    /** @return novo upozorenje, ili prazno ako vec postoji nezatvoreno iste vrste */
    @Transactional
    public Optional<Alert> raise(AlertType type, Long lotId, Long spotId, Long deviceId, String message) {
        if (alreadyOpen(type, lotId, spotId, deviceId)) {
            return Optional.empty();
        }
        Alert alert = alertRepository.save(new Alert(type, lotId, spotId, deviceId, message, clock.instant()));
        log.info("Upozorenje {}: {}", type, message);
        return Optional.of(alert);
    }

    private boolean alreadyOpen(AlertType type, Long lotId, Long spotId, Long deviceId) {
        if (spotId != null) {
            return alertRepository.existsByTypeAndSpotIdAndStatusIn(type, spotId, NOT_CLOSED);
        }
        if (deviceId != null) {
            return alertRepository.existsByTypeAndDeviceIdAndStatusIn(type, deviceId, NOT_CLOSED);
        }
        return alertRepository.existsByTypeAndLotIdAndDeviceIdIsNullAndStatusIn(type, lotId, NOT_CLOSED);
    }

    /** Bez statusa vraca sva nezatvorena. */
    @Transactional(readOnly = true)
    public List<AlertResponse> search(AlertStatus status) {
        Collection<AlertStatus> statuses = status == null ? NOT_CLOSED : List.of(status);
        return toResponses(alertRepository.findByStatusInOrderByCreatedAtDescIdDesc(
                statuses, PageRequest.of(0, MAX_RESULTS)));
    }

    @Transactional
    public AlertResponse acknowledge(Long id, Long operatorId) {
        Alert alert = getForUpdate(id);
        if (alert.getStatus() != AlertStatus.OTVORENO) {
            throw new ConflictException("Samo otvoreno upozorenje moze da se potvrdi, a ovo je " + alert.getStatus());
        }
        alert.acknowledge(operatorId, clock.instant());
        return toResponses(List.of(alert)).get(0);
    }

    @Transactional
    public AlertResponse close(Long id, Long operatorId, String note) {
        Alert alert = getForUpdate(id);
        if (alert.getStatus() != AlertStatus.POTVRDJENO) {
            throw new ConflictException("Samo potvrdjeno upozorenje moze da se zatvori, a ovo je " + alert.getStatus());
        }
        alert.close(operatorId, clock.instant(), note);
        events.publishEvent(new AlertClosedEvent(alert.getType(), alert.getLotId()));
        return toResponses(List.of(alert)).get(0);
    }

    private Alert getForUpdate(Long id) {
        return alertRepository.findByIdForUpdate(id)
                .orElseThrow(() -> new NotFoundException("Upozorenje " + id + " ne postoji"));
    }

    /** Nazivi lokacija i mesta se citaju odjednom, a ne posebnim upitom za svako upozorenje. */
    private List<AlertResponse> toResponses(List<Alert> alerts) {
        Map<Long, String> lots = lotRepository.findAllById(
                        alerts.stream().map(Alert::getLotId).distinct().toList()).stream()
                .collect(Collectors.toMap(ParkingLot::getId, ParkingLot::getName));
        Map<Long, String> spots = spotRepository.findAllById(
                        alerts.stream().map(Alert::getSpotId).filter(Objects::nonNull).distinct().toList()).stream()
                .collect(Collectors.toMap(ParkingSpot::getId, ParkingSpot::getSpotNumber));
        return alerts.stream()
                .map(a -> AlertResponse.from(a, lots.get(a.getLotId()),
                        a.getSpotId() == null ? null : spots.get(a.getSpotId())))
                .toList();
    }
}
