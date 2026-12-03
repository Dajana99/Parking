package com.smartpark.penalty;

import com.smartpark.common.exception.ConflictException;
import com.smartpark.common.exception.ForbiddenException;
import com.smartpark.lot.ParkingLot;
import com.smartpark.lot.ParkingSpot;
import com.smartpark.pricing.PriceList;
import com.smartpark.pricing.PriceListRepository;
import com.smartpark.reservation.Reservation;
import com.smartpark.reservation.ReservationExpiredEvent;
import com.smartpark.reservation.ReservationService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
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
class PenaltyServiceTest {

    private static final Instant NOW = Instant.parse("2026-12-03T12:00:00Z");
    private static final Long DRIVER = 7L;

    @Mock PenaltyRepository penaltyRepository;
    @Mock ReservationService reservationService;
    @Mock PriceListRepository priceListRepository;

    PenaltyService service;
    Reservation reservation;

    @BeforeEach
    void setUp() {
        service = new PenaltyService(penaltyRepository, reservationService, priceListRepository,
                Clock.fixed(NOW, ZoneOffset.UTC), 10);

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
        reservation.setStartAt(NOW.minus(Duration.ofHours(3)));
        reservation.setEndAt(NOW.minus(Duration.ofHours(1)));
    }

    private void priceList(String overstay, String noShow) {
        PriceList p = new PriceList();
        p.setPricePerHour(new BigDecimal("120.00"));
        p.setMinCharge(new BigDecimal("50.00"));
        p.setOverstayFine(new BigDecimal(overstay));
        p.setNoShowFine(new BigDecimal(noShow));
        when(priceListRepository.findFirstByLotIdAndValidFromLessThanEqualOrderByValidFromDesc(eq(1L), any()))
                .thenReturn(Optional.of(p));
    }

    // ---------------------------------------------------------------- FR-23

    @Test
    void istekleRezervacijeDobijajuKazniZaNeiskoriscenuRezervaciju() {
        when(reservationService.getEntity(100L)).thenReturn(reservation);
        priceList("500.00", "300.00");
        when(penaltyRepository.save(any())).thenAnswer(inv -> inv.getArgument(0));

        service.onReservationExpired(new ReservationExpiredEvent(100L, DRIVER, 1L));

        ArgumentCaptor<Penalty> saved = ArgumentCaptor.forClass(Penalty.class);
        verify(penaltyRepository).save(saved.capture());
        assertThat(saved.getValue().getType()).isEqualTo(PenaltyType.NEISKORISCENA_REZERVACIJA);
        assertThat(saved.getValue().getAmount()).isEqualByComparingTo("300.00");
        assertThat(saved.getValue().getStatus()).isEqualTo(PenaltyStatus.NEPLACENA);
    }

    @Test
    void kaznaSeNeIzdajeDvaput() {
        when(reservationService.getEntity(100L)).thenReturn(reservation);
        priceList("500.00", "300.00");
        when(penaltyRepository.existsByReservationIdAndType(100L, PenaltyType.NEISKORISCENA_REZERVACIJA))
                .thenReturn(true);

        assertThat(service.issueNoShow(100L)).isEmpty();
        verify(penaltyRepository, never()).save(any());
    }

    @Test
    void kaznaOdNulaSeNeIzdaje() {
        when(reservationService.getEntity(100L)).thenReturn(reservation);
        priceList("0.00", "0.00");

        assertThat(service.issueNoShow(100L)).isEmpty();
    }

    @Test
    void bezCenovnikaNemaKazne() {
        when(reservationService.getEntity(100L)).thenReturn(reservation);

        assertThat(service.issueNoShow(100L)).isEmpty();
        verifyNoInteractions(penaltyRepository);
    }

    @Test
    void prekoracenjePrekoTolerancijeDajeKaznu() {
        priceList("500.00", "300.00");
        when(penaltyRepository.save(any())).thenAnswer(inv -> inv.getArgument(0));

        Optional<Penalty> p = service.issueOverstayIfNeeded(reservation, reservation.getEndAt().plus(Duration.ofMinutes(11)));

        assertThat(p).isPresent();
        assertThat(p.get().getType()).isEqualTo(PenaltyType.PREKORACENJE);
        assertThat(p.get().getAmount()).isEqualByComparingTo("500.00");
    }

    @Test
    void prekoracenjeUTolerancijiNijeKaznjeno() {
        Optional<Penalty> p = service.issueOverstayIfNeeded(reservation, reservation.getEndAt().plus(Duration.ofMinutes(10)));

        assertThat(p).isEmpty();
        verifyNoInteractions(priceListRepository, penaltyRepository);
    }

    // ---------------------------------------------------------------- FR-24

    private Penalty unpaid() {
        Penalty p = new Penalty(reservation, PenaltyType.PREKORACENJE, new BigDecimal("500.00"), NOW);
        p.setId(9L);
        when(penaltyRepository.findById(9L)).thenReturn(Optional.of(p));
        return p;
    }

    @Test
    void operaterPonistavaKazniUzObrazlozenje() {
        unpaid();

        var res = service.voidPenalty(9L, 2L, "  Kvar rampe  ");

        assertThat(res.status()).isEqualTo(PenaltyStatus.PONISTENA);
        assertThat(res.reason()).isEqualTo("Kvar rampe");
        assertThat(res.voidedAt()).isEqualTo(NOW);
    }

    @Test
    void placenaKaznaSeNePonistava() {
        unpaid().markPaid();

        assertThatThrownBy(() -> service.voidPenalty(9L, 2L, "razlog")).isInstanceOf(ConflictException.class);
    }

    @Test
    void vozacNeVidiTudjuKaznu() {
        unpaid();

        assertThatThrownBy(() -> service.getOwned(9L, 8L)).isInstanceOf(ForbiddenException.class);
    }
}
