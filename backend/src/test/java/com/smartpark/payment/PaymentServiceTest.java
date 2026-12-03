package com.smartpark.payment;

import com.smartpark.common.exception.ConflictException;
import com.smartpark.payment.dto.PaymentRequest;
import com.smartpark.payment.dto.PaymentResponse;
import com.smartpark.penalty.Penalty;
import com.smartpark.penalty.PenaltyService;
import com.smartpark.penalty.PenaltyStatus;
import com.smartpark.penalty.PenaltyType;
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
    @Mock PenaltyService penaltyService;

    PaymentService service;
    ParkingSession session;

    @BeforeEach
    void setUp() {
        service = new PaymentService(paymentRepository, sessionService, penaltyService,
                new PaymentSimulator(BigDecimal.ZERO));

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

        PaymentResponse res = service.pay(DRIVER, new PaymentRequest(50L, null, null));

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

        PaymentResponse res = service.pay(DRIVER, new PaymentRequest(50L, null, true));

        assertThat(res.status()).isEqualTo(PaymentStatus.NEUSPESNO);
        assertThat(res.failureReason()).isNotBlank();
        verify(sessionService).markPaymentFailed(session);
        verify(sessionService, never()).markPaid(any());
    }

    @Test
    void placanjeDokParkiranjeTrajeVraca409() {
        when(sessionService.getOwned(50L, DRIVER)).thenReturn(session); // endedAt == null

        assertThatThrownBy(() -> service.pay(DRIVER, new PaymentRequest(50L, null, null)))
                .isInstanceOf(ConflictException.class);
        verifyNoInteractions(paymentRepository);
    }

    @Test
    void vecPlacenoParkiranjeVraca409() {
        endedWithAmount("180.00");
        session.transitionTo(SessionStatus.ZAVRSENA);

        assertThatThrownBy(() -> service.pay(DRIVER, new PaymentRequest(50L, null, null)))
                .isInstanceOf(ConflictException.class);
    }

    // ---------------------------------------------------------------- kazne (FR-24)

    private Penalty penalty() {
        Penalty p = new Penalty(session.getReservation(), PenaltyType.NEISKORISCENA_REZERVACIJA,
                new BigDecimal("300.00"), NOW);
        p.setId(9L);
        when(penaltyService.getOwned(9L, DRIVER)).thenReturn(p);
        return p;
    }

    @Test
    void placanjeKazneJeOznacavaKaoPlacenu() {
        Penalty p = penalty();
        when(paymentRepository.save(any())).thenAnswer(inv -> inv.getArgument(0));

        PaymentResponse res = service.pay(DRIVER, new PaymentRequest(null, 9L, null));

        assertThat(res.status()).isEqualTo(PaymentStatus.USPESNO);
        assertThat(res.penaltyId()).isEqualTo(9L);
        assertThat(p.getStatus()).isEqualTo(PenaltyStatus.PLACENA);
    }

    @Test
    void odbijenoPlacanjeKazneOstavljaKazniNeplacenu() {
        Penalty p = penalty();
        when(paymentRepository.save(any())).thenAnswer(inv -> inv.getArgument(0));

        PaymentResponse res = service.pay(DRIVER, new PaymentRequest(null, 9L, true));

        assertThat(res.status()).isEqualTo(PaymentStatus.NEUSPESNO);
        assertThat(p.getStatus()).isEqualTo(PenaltyStatus.NEPLACENA);
    }

    @Test
    void ponistenaKaznaSeNePlaca() {
        Penalty p = penalty();
        p.voidBy(2L, "neosnovano", NOW);

        assertThatThrownBy(() -> service.pay(DRIVER, new PaymentRequest(null, 9L, null)))
                .isInstanceOf(ConflictException.class);
        verifyNoInteractions(paymentRepository);
    }

    @Test
    void zahtevMoraImatiTacnoJedanCilj() {
        assertThat(new PaymentRequest(1L, null, null).isExactlyOneTarget()).isTrue();
        assertThat(new PaymentRequest(null, 1L, null).isExactlyOneTarget()).isTrue();
        assertThat(new PaymentRequest(1L, 1L, null).isExactlyOneTarget()).isFalse();
        assertThat(new PaymentRequest(null, null, null).isExactlyOneTarget()).isFalse();
    }

    @Test
    void simulatorOdbijaIznosIznadGranice() {
        PaymentSimulator limited = new PaymentSimulator(new BigDecimal("100.00"));

        assertThat(limited.charge(new BigDecimal("100.00"), false).success()).isTrue();
        assertThat(limited.charge(new BigDecimal("100.01"), false).success()).isFalse();
        assertThat(limited.charge(BigDecimal.ONE, true).success()).isFalse();
    }
}
