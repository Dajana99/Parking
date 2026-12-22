package com.smartpark.iot;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Clock;
import java.util.EnumSet;
import java.util.Optional;

/**
 * Pravljenje upozorenja za operatera. Za isto mesto i istu vrstu postoji najvise jedno
 * nezatvoreno upozorenje, pa ponovljena ocitavanja ne prave gomilu duplikata.
 * API za pregled, potvrdu i zatvaranje dolazi u fazi B.
 */
@Service
public class AlertService {

    private static final Logger log = LoggerFactory.getLogger(AlertService.class);
    private static final EnumSet<AlertStatus> NOT_CLOSED = EnumSet.of(AlertStatus.OTVORENO, AlertStatus.POTVRDJENO);

    private final AlertRepository alertRepository;
    private final Clock clock;

    public AlertService(AlertRepository alertRepository, Clock clock) {
        this.alertRepository = alertRepository;
        this.clock = clock;
    }

    /** @return novo upozorenje, ili prazno ako za to mesto vec postoji nezatvoreno iste vrste */
    @Transactional
    public Optional<Alert> raise(AlertType type, Long lotId, Long spotId, Long deviceId, String message) {
        if (spotId != null && alertRepository.existsByTypeAndSpotIdAndStatusIn(type, spotId, NOT_CLOSED)) {
            return Optional.empty();
        }
        Alert alert = alertRepository.save(new Alert(type, lotId, spotId, deviceId, message, clock.instant()));
        log.info("Upozorenje {}: {}", type, message);
        return Optional.of(alert);
    }
}
