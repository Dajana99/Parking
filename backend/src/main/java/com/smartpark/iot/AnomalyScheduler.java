package com.smartpark.iot;

import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import java.time.Clock;

/** Periodicno pokrece pravila koja ne zavise od jedne poruke: tisinu i neslaganje brojaca. */
@Component
public class AnomalyScheduler {

    private final AnomalyService anomalyService;
    private final Clock clock;

    public AnomalyScheduler(AnomalyService anomalyService, Clock clock) {
        this.anomalyService = anomalyService;
        this.clock = clock;
    }

    @Scheduled(fixedDelayString = "${smartpark.iot.check-interval-ms:10000}",
               initialDelayString = "${smartpark.iot.initial-delay-ms:30000}")
    public void run() {
        anomalyService.checkSilence(clock.instant());
        anomalyService.checkCounters(clock.instant());
    }
}
