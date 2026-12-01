package com.smartpark.payment;

import com.smartpark.common.exception.ConflictException;
import com.smartpark.payment.dto.PaymentRequest;
import com.smartpark.payment.dto.PaymentResponse;
import com.smartpark.reservation.Reservation;
import com.smartpark.session.ParkingSession;
import com.smartpark.session.ParkingSessionService;
import com.smartpark.session.SessionStatus;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;

import java.math.BigDecimal;
import java.time.Instant;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.*;

@ExtendWith(MockitoExtension.class)
class PaymentServiceTest {

    private static final Long DRIVER = 7L;
    private static final Instant NOW = Instant.parse("2026-12-01T10:00:00Z");

    @Mock PaymentRepository paymentRepository;
    @Mock ParkingSessionService sessionService;

    PaymentService service;
    ParkingSession session;

    @BeforeEach
    void setUp() {
        service = new PaymentService(paymentRepository, sessionService, new PaymentSimulator(BigDecimal.ZERO));

        Reservation r = new Reservation();
        r.setId(100L);
        r.setUserId(DRIVER);

        session = new ParkingSession();
        session.setId(50L);
        session.setReservation(r);
        session.setStartedAt(NOW.minusSeconds(3600));
    }

    private void endedWithAmount(String amount) {
        session.setEndedAt(NOW);
        session.setAmount(new BigDecimal(amount));
        when(sessionService.getOwned(50L, DRIVER)).thenReturn(session);
    }

    @Test
    void uspesnoPlacanjeZatvaraParkiranje() {
        endedWithAmount("180.00");
        when(paymentRepository.save(any())).thenAnswer(inv -> inv.getArgument(0));

        PaymentResponse res = service.pay(DRIVER, new PaymentRequest(50L, null));

        assertThat(res.status()).isEqualTo(PaymentStatus.USPESNO);
        assertThat(res.amount()).isEqualByComparingTo("180.00");
        assertThat(res.sessionId()).isEqualTo(50L);
        verify(sessionService).markPaid(session);
        verify(sessionService, never()).markPaymentFailed(any());
    }

    @Test
    void odbijenaKarticaBelziNeuspehBezIzuzetka() {
        endedWithAmount("180.00");
        when(paymentRepository.save(any())).thenAnswer(inv -> inv.getArgument(0));

        PaymentResponse res = service.pay(DRIVER, new PaymentRequest(50L, true));

        assertThat(res.status()).isEqualTo(PaymentStatus.NEUSPESNO);
        assertThat(res.failureReason()).isNotBlank();
        verify(sessionService).markPaymentFailed(session);
        verify(sessionService, never()).markPaid(any());
    }

    @Test
    void placanjeDokParkiranjeTrajeVraca409() {
        when(sessionService.getOwned(50L, DRIVER)).thenReturn(session); // endedAt == null

        assertThatThrownBy(() -> service.pay(DRIVER, new PaymentRequest(50L, null)))
                .isInstanceOf(ConflictException.class);
        verifyNoInteractions(paymentRepository);
    }

    @Test
    void vecPlacenoParkiranjeVraca409() {
        endedWithAmount("180.00");
        session.transitionTo(SessionStatus.ZAVRSENA);

        assertThatThrownBy(() -> service.pay(DRIVER, new PaymentRequest(50L, null)))
                .isInstanceOf(ConflictException.class);
    }

    @Test
    void simulatorOdbijaIznosIznadGranice() {
        PaymentSimulator limited = new PaymentSimulator(new BigDecimal("100.00"));

        assertThat(limited.charge(new BigDecimal("100.00"), false).success()).isTrue();
        assertThat(limited.charge(new BigDecimal("100.01"), false).success()).isFalse();
        assertThat(limited.charge(BigDecimal.ONE, true).success()).isFalse();
    }
}
