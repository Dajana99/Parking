package com.smartpark.subscription;

import com.smartpark.common.exception.ConflictException;
import com.smartpark.common.exception.ForbiddenException;
import com.smartpark.common.exception.InvalidStateTransitionException;
import com.smartpark.common.exception.PaymentDeclinedException;
import com.smartpark.lot.ParkingLot;
import com.smartpark.lot.ParkingLotService;
import com.smartpark.payment.Payment;
import com.smartpark.payment.PaymentRepository;
import com.smartpark.payment.PaymentSimulator;
import com.smartpark.subscription.dto.BuySubscriptionRequest;
import com.smartpark.subscription.dto.SubscriptionResponse;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;

import java.math.BigDecimal;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.*;

@ExtendWith(MockitoExtension.class)
class SubscriptionServiceTest {

    private static final Instant NOW = Instant.parse("2026-12-03T12:00:00Z");
    private static final Long DRIVER = 7L;

    @Mock SubscriptionPlanRepository planRepository;
    @Mock SubscriptionRepository subscriptionRepository;
    @Mock ParkingLotService lotService;
    @Mock PaymentRepository paymentRepository;

    SubscriptionService service;
    SubscriptionPlan plan;

    @BeforeEach
    void setUp() {
        service = new SubscriptionService(planRepository, subscriptionRepository, lotService, paymentRepository,
                new PaymentSimulator(BigDecimal.ZERO), Clock.fixed(NOW, ZoneOffset.UTC));

        ParkingLot lot = new ParkingLot();
        lot.setId(1L);
        lot.setName("Centar");
        lot.setActive(true);

        plan = new SubscriptionPlan();
        plan.setId(2L);
        plan.setLot(lot);
        plan.setName("Mesecna");
        plan.setDurationDays(30);
        plan.setPrice(new BigDecimal("4500.00"));
    }

    @Test
    void kupovinaPraviAktivnuPretplatuIPlacanje() {
        when(planRepository.findById(2L)).thenReturn(Optional.of(plan));
        when(subscriptionRepository.save(any())).thenAnswer(inv -> inv.getArgument(0));

        SubscriptionResponse res = service.buy(DRIVER, new BuySubscriptionRequest(2L, null));

        assertThat(res.status()).isEqualTo(SubscriptionStatus.AKTIVNA);
        assertThat(res.startDate()).isEqualTo(NOW);
        assertThat(res.endDate()).isEqualTo(NOW.plus(Duration.ofDays(30)));
        verify(paymentRepository).save(any(Payment.class));
    }

    @Test
    void odbijenaKarticaNeCuvaNista() {
        when(planRepository.findById(2L)).thenReturn(Optional.of(plan));

        assertThatThrownBy(() -> service.buy(DRIVER, new BuySubscriptionRequest(2L, true)))
                .isInstanceOf(PaymentDeclinedException.class);
        verify(subscriptionRepository, never()).save(any());
        verifyNoInteractions(paymentRepository);
    }

    @Test
    void drugaAktivnaPretplataZaIstuLokacijuVraca409() {
        when(planRepository.findById(2L)).thenReturn(Optional.of(plan));
        when(subscriptionRepository.existsActiveForLot(DRIVER, 1L, NOW)).thenReturn(true);

        assertThatThrownBy(() -> service.buy(DRIVER, new BuySubscriptionRequest(2L, null)))
                .isInstanceOf(ConflictException.class);
    }

    @Test
    void neaktivanPlanSeNeProdaje() {
        plan.setActive(false);
        when(planRepository.findById(2L)).thenReturn(Optional.of(plan));

        assertThatThrownBy(() -> service.buy(DRIVER, new BuySubscriptionRequest(2L, null)))
                .isInstanceOf(ConflictException.class);
    }

    private Subscription active(Instant start, Instant end) {
        Subscription s = new Subscription();
        s.setId(33L);
        s.setUserId(DRIVER);
        s.setPlan(plan);
        s.setStartDate(start);
        s.setEndDate(end);
        return s;
    }

    @Test
    void pretplataPokrivaSamoSvojPeriod() {
        Subscription s = active(NOW, NOW.plus(Duration.ofDays(30)));

        assertThat(s.covers(NOW)).isTrue();
        assertThat(s.covers(NOW.minusSeconds(1))).isFalse();
        assertThat(s.covers(NOW.plus(Duration.ofDays(30)))).isFalse();
    }

    @Test
    void istekPrebacujeUIsteklaIViseNePokriva() {
        Subscription s = active(NOW.minus(Duration.ofDays(31)), NOW.minus(Duration.ofDays(1)));
        when(subscriptionRepository.findByStatusAndEndDateLessThanEqual(SubscriptionStatus.AKTIVNA, NOW))
                .thenReturn(List.of(s));

        assertThat(service.expireOverdue()).isEqualTo(1);
        assertThat(s.getStatus()).isEqualTo(SubscriptionStatus.ISTEKLA);
        assertThatThrownBy(() -> s.transitionTo(SubscriptionStatus.OTKAZANA))
                .isInstanceOf(InvalidStateTransitionException.class);
    }

    @Test
    void otkazujeSeSamoSopstvenaPretplata() {
        Subscription s = active(NOW, NOW.plus(Duration.ofDays(30)));
        when(subscriptionRepository.findById(33L)).thenReturn(Optional.of(s));

        assertThatThrownBy(() -> service.cancel(8L, 33L)).isInstanceOf(ForbiddenException.class);
        assertThat(service.cancel(DRIVER, 33L).status()).isEqualTo(SubscriptionStatus.OTKAZANA);
    }

    @Test
    void bezKorisnikaNemaPokrivanja() {
        assertThat(service.findCoveringSubscriptionId(null, 1L, NOW)).isEmpty();
        verifyNoInteractions(subscriptionRepository);
    }
}
