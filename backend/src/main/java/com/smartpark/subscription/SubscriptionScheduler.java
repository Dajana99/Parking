package com.smartpark.subscription;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

/** FR-21: periodicno prebacuje pretplate kojima je istekao period u stanje ISTEKLA. */
@Component
public class SubscriptionScheduler {

    private static final Logger log = LoggerFactory.getLogger(SubscriptionScheduler.class);

    private final SubscriptionService subscriptionService;

    public SubscriptionScheduler(SubscriptionService subscriptionService) {
        this.subscriptionService = subscriptionService;
    }

    @Scheduled(fixedDelayString = "${smartpark.reservation.check-interval-ms:60000}",
               initialDelayString = "${smartpark.reservation.initial-delay-ms:30000}")
    public void run() {
        int expired = subscriptionService.expireOverdue();
        if (expired > 0) {
            log.info("Pretplate: isteklo {}", expired);
        }
    }
}
