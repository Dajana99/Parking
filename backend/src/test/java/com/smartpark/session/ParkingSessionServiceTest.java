package com.smartpark.session;

import com.smartpark.common.exception.ConflictException;
import com.smartpark.common.exception.ForbiddenException;
import com.smartpark.lot.ParkingLot;
import com.smartpark.lot.ParkingSpot;
import com.smartpark.payment.Payment;
import com.smartpark.payment.PaymentRepository;
import com.smartpark.penalty.PenaltyService;
import com.smartpark.pricing.PriceCalculator;
import com.smartpark.pricing.PriceList;
import com.smartpark.pricing.PriceListService;
import com.smartpark.reservation.Reservation;
import com.smartpark.reservation.ReservationService;
import com.smartpark.reservation.ReservationStatus;
import com.smartpark.session.dto.SessionResponse;
import com.smartpark.subscription.SubscriptionService;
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
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.*;

@ExtendWith(MockitoExtension.class)
class ParkingSessionServiceTest {

    private static final Instant NOW = Instant.parse("2026-12-01T10:00:00Z");
    private static final Long DRIVER = 7L;
    private static final Long OTHER = 8L;

    @Mock ParkingSessionRepository sessionRepository;
    @Mock ReservationService reservationService;
    @Mock PriceListService priceListService;
    @Mock PaymentRepository paymentRepository;
    @Mock SubscriptionService subscriptionService;
    @Mock PenaltyService penaltyService;

    ParkingSessionService service;
    Reservation reservation;

    @BeforeEach
    void setUp() {
        service = new ParkingSessionService(sessionRepository, reservationService, priceListService,
                new PriceCalculator(), paymentRepository, subscriptionService, penaltyService,
                Clock.fixed(NOW, ZoneOffset.UTC));

        ParkingLot lot = new ParkingLot();
        lot.setId(1L);
        lot.setName("Centar");
        ParkingSpot spot = new ParkingSpot();
        spot.setId(5L);
        spot.setLot(lot);
        spot.setSpotNumber("A1");

        reservation = new Reservation();
        reservation.setId(100L);
        reservation.setUserId(DRIVER);
        reservation.setSpot(spot);
        reservation.setPlateNumber("NS123AB");
        reservation.setStartAt(NOW.minus(Duration.ofHours(2)));
        reservation.setEndAt(NOW.plus(Duration.ofHours(1)));
        reservation.transitionTo(ReservationStatus.POTVRDJENA);
    }

    private ParkingSession activeSession(Duration startedAgo) {
        ParkingSession s = new ParkingSession();
        s.setId(50L);
        s.setReservation(reservation);
        s.setStartedAt(NOW.minus(startedAgo));
        return s;
    }

    private void priceList(String perHour, String minCharge) {
        PriceList p = new PriceList();
        p.setPricePerHour(new BigDecimal(perHour));
        p.setMinCharge(new BigDecimal(minCharge));
        when(priceListService.validAt(eq(1L), any())).thenReturn(p);
    }

    // ---------------------------------------------------------------- start (FR-13)

    @Test
    void startOtvaraSesijuPoSopstvenojRezervaciji() {
        when(reservationService.getEntity(100L)).thenReturn(reservation);
        when(sessionRepository.existsByReservationId(100L)).thenReturn(false);
        when(sessionRepository.save(any())).thenAnswer(inv -> inv.getArgument(0));

        SessionResponse res = service.start(DRIVER, 100L);

        assertThat(res.status()).isEqualTo(SessionStatus.AKTIVNA);
        assertThat(res.startedAt()).isEqualTo(NOW);
        assertThat(res.startedBy()).isEqualTo(StartedBy.APLIKACIJA);
        assertThat(res.awaitingPayment()).isFalse();
        verify(reservationService).changeStatus(100L, ReservationStatus.AKTIVNA);
    }

    @Test
    void startPoTudjojRezervacijiJeZabranjen() {
        when(reservationService.getEntity(100L)).thenReturn(reservation);

        assertThatThrownBy(() -> service.start(OTHER, 100L)).isInstanceOf(ForbiddenException.class);
        verify(reservationService, never()).changeStatus(any(), any());
    }

    @Test
    void dvostrukiStartVraca409() {
        when(reservationService.getEntity(100L)).thenReturn(reservation);
        when(sessionRepository.existsByReservationId(100L)).thenReturn(true);

        assertThatThrownBy(() -> service.start(DRIVER, 100L)).isInstanceOf(ConflictException.class);
    }

    @Test
    void uredjajPokreceSesijuBezProvereVlasnika() {
        when(reservationService.getEntity(100L)).thenReturn(reservation);
        when(sessionRepository.save(any())).thenAnswer(inv -> inv.getArgument(0));

        ParkingSession s = service.startByDevice(100L);

        assertThat(s.getStartedBy()).isEqualTo(StartedBy.UREDJAJ);
    }

    // ---------------------------------------------------------------- end (FR-14, FR-16)

    @Test
    void endObracunavaCenuIOslobadjaMesto() {
        ParkingSession s = activeSession(Duration.ofMinutes(90));
        when(sessionRepository.findById(50L)).thenReturn(Optional.of(s));
        priceList("120.00", "50.00");

        SessionResponse res = service.end(DRIVER, 50L);

        assertThat(res.amount()).isEqualByComparingTo("180.00");
        assertThat(res.endedAt()).isEqualTo(NOW);
        assertThat(res.status()).isEqualTo(SessionStatus.AKTIVNA);
        assertThat(res.awaitingPayment()).isTrue();
        verify(reservationService).releaseSpot(100L);
        verifyNoInteractions(paymentRepository);
    }

    @Test
    void kratkoParkiranjePlacaMinimum() {
        ParkingSession s = activeSession(Duration.ofMinutes(5));
        when(sessionRepository.findById(50L)).thenReturn(Optional.of(s));
        priceList("120.00", "50.00");

        assertThat(service.end(DRIVER, 50L).amount()).isEqualByComparingTo("50.00");
    }

    @Test
    void besplatnoParkiranjeSeOdmahZatvara() {
        ParkingSession s = activeSession(Duration.ofMinutes(30));
        when(sessionRepository.findById(50L)).thenReturn(Optional.of(s));
        priceList("0.00", "0.00");

        SessionResponse res = service.end(DRIVER, 50L);

        assertThat(res.status()).isEqualTo(SessionStatus.ZAVRSENA);
        verify(paymentRepository).save(any(Payment.class));
        verify(reservationService).changeStatusAfterExit(100L, ReservationStatus.ZAVRSENA);
    }

    @Test
    void vazecaPretplataPokrivaCenu() {
        ParkingSession s = activeSession(Duration.ofMinutes(90));
        when(sessionRepository.findById(50L)).thenReturn(Optional.of(s));
        when(subscriptionService.findCoveringSubscriptionId(DRIVER, 1L, s.getStartedAt()))
                .thenReturn(Optional.of(33L));

        SessionResponse res = service.end(DRIVER, 50L);

        assertThat(res.amount()).isEqualByComparingTo("0");
        assertThat(res.coveredBySubscriptionId()).isEqualTo(33L);
        assertThat(res.status()).isEqualTo(SessionStatus.ZAVRSENA);
        verifyNoInteractions(priceListService);
    }

    @Test
    void zavrsetakProveravaPrekoracenje() {
        ParkingSession s = activeSession(Duration.ofMinutes(90));
        when(sessionRepository.findById(50L)).thenReturn(Optional.of(s));
        priceList("120.00", "50.00");

        service.end(DRIVER, 50L);

        verify(penaltyService).issueOverstayIfNeeded(reservation, NOW);
    }

    @Test
    void neMozeSeZavrsitiParkiranjeKojeNijeUToku() {
        ParkingSession s = activeSession(Duration.ofMinutes(30));
        s.setEndedAt(NOW.minusSeconds(10));
        when(sessionRepository.findById(50L)).thenReturn(Optional.of(s));

        assertThatThrownBy(() -> service.end(DRIVER, 50L)).isInstanceOf(ConflictException.class);
    }

    @Test
    void tudjeParkiranjeNeMozeDaSeZavrsi() {
        when(sessionRepository.findById(50L)).thenReturn(Optional.of(activeSession(Duration.ofMinutes(30))));

        assertThatThrownBy(() -> service.end(OTHER, 50L)).isInstanceOf(ForbiddenException.class);
    }

    // ---------------------------------------------------------------- placanje i operater (FR-18)

    @Test
    void neuspesnoPlacanjePrelaziUPlacanjeNeuspesno() {
        ParkingSession s = activeSession(Duration.ofMinutes(30));
        s.setEndedAt(NOW);

        service.markPaymentFailed(s);
        service.markPaymentFailed(s); // ponovljen neuspeh ne menja nista

        assertThat(s.getStatus()).isEqualTo(SessionStatus.PLACANJE_NEUSPESNO);
        verify(reservationService, times(1))
                .changeStatusAfterExit(100L, ReservationStatus.PLACANJE_NEUSPESNO);
    }

    @Test
    void operaterZatvaraSlucajNeuspesnogPlacanja() {
        ParkingSession s = activeSession(Duration.ofMinutes(30));
        s.setEndedAt(NOW);
        s.transitionTo(SessionStatus.PLACANJE_NEUSPESNO);
        when(sessionRepository.findById(50L)).thenReturn(Optional.of(s));

        SessionResponse res = service.resolve(50L, 2L, "  Placeno gotovinom  ");

        assertThat(res.status()).isEqualTo(SessionStatus.ZAVRSENA);
        assertThat(res.resolutionNote()).isEqualTo("Placeno gotovinom");
        assertThat(s.getResolvedBy()).isEqualTo(2L);
    }

    @Test
    void operaterNeMozeDaZatvoriAktivnoParkiranje() {
        when(sessionRepository.findById(50L)).thenReturn(Optional.of(activeSession(Duration.ofMinutes(30))));

        assertThatThrownBy(() -> service.resolve(50L, 2L, "napomena")).isInstanceOf(ConflictException.class);
    }
}
