package com.smartpark.penalty;

import com.smartpark.common.exception.ForbiddenException;
import com.smartpark.common.exception.NotFoundException;
import com.smartpark.penalty.dto.PenaltyResponse;
import com.smartpark.pricing.PriceList;
import com.smartpark.pricing.PriceListRepository;
import com.smartpark.reservation.Reservation;
import com.smartpark.reservation.ReservationExpiredEvent;
import com.smartpark.reservation.ReservationService;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.event.EventListener;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.math.BigDecimal;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.EnumSet;
import java.util.List;
import java.util.Optional;

/**
 * Kazne: FR-23 (automatsko izdavanje), FR-24 (pregled, placanje, ponistavanje).
 *
 * Pravila (jednostavna, po spec. 9.3):
 *  - NEISKORISCENA_REZERVACIJA: rezervacija je istekla (vozac nije stigao) -> iznos no_show_fine;
 *  - PREKORACENJE: parkiranje je zavrseno posle kraja rezervacije + tolerancija -> iznos overstay_fine.
 * Iznosi se uzimaju iz cenovnika koji je vazio na pocetku rezervacije. Iznos 0 = kazna se ne izdaje.
 */
@Service
public class PenaltyService {

    private final PenaltyRepository penaltyRepository;
    private final ReservationService reservationService;
    private final PriceListRepository priceListRepository;
    private final Clock clock;
    private final Duration overstayTolerance;

    public PenaltyService(PenaltyRepository penaltyRepository,
                          ReservationService reservationService,
                          PriceListRepository priceListRepository,
                          Clock clock,
                          @Value("${smartpark.penalty.overstay-tolerance-minutes:10}") long toleranceMinutes) {
        this.penaltyRepository = penaltyRepository;
        this.reservationService = reservationService;
        this.priceListRepository = priceListRepository;
        this.clock = clock;
        this.overstayTolerance = Duration.ofMinutes(toleranceMinutes);
    }

    // ------------------------------------------------------------------ FR-23

    /** Rezervacija je istekla u ReservationService.expireOverdue - ista transakcija. */
    @EventListener
    public void onReservationExpired(ReservationExpiredEvent event) {
        issueNoShow(event.reservationId());
    }

    @Transactional
    public Optional<Penalty> issueNoShow(Long reservationId) {
        Reservation r = reservationService.getEntity(reservationId);
        return priceAt(r).flatMap(p -> issue(r, PenaltyType.NEISKORISCENA_REZERVACIJA, p.getNoShowFine()));
    }

    /** Poziva ParkingSessionService pri zavrsetku parkiranja. */
    @Transactional
    public Optional<Penalty> issueOverstayIfNeeded(Reservation r, Instant endedAt) {
        if (!endedAt.isAfter(r.getEndAt().plus(overstayTolerance))) {
            return Optional.empty();
        }
        return priceAt(r).flatMap(p -> issue(r, PenaltyType.PREKORACENJE, p.getOverstayFine()));
    }

    /**
     * Cenovnik sa pocetka rezervacije. Repozitorijum (Optional) umesto PriceListService.validAt namerno:
     * izuzetak iz transakcionog servisa bi oznacio celu transakciju planera za ponistavanje.
     * Bez cenovnika nema iznosa, pa se kazna ne izdaje.
     */
    private Optional<PriceList> priceAt(Reservation r) {
        return priceListRepository.findFirstByLotIdAndValidFromLessThanEqualOrderByValidFromDesc(
                r.getSpot().getLot().getId(), r.getStartAt());
    }

    private Optional<Penalty> issue(Reservation r, PenaltyType type, BigDecimal amount) {
        if (amount == null || amount.signum() <= 0 || penaltyRepository.existsByReservationIdAndType(r.getId(), type)) {
            return Optional.empty();
        }
        return Optional.of(penaltyRepository.save(new Penalty(r, type, amount, clock.instant())));
    }

    // ------------------------------------------------------------------ FR-24

    @Transactional(readOnly = true)
    public List<PenaltyResponse> myPenalties(Long userId) {
        return penaltyRepository.findByUser(userId).stream().map(PenaltyResponse::from).toList();
    }

    /** Operater: podrazumevano neplacene kazne. */
    @Transactional(readOnly = true)
    public List<PenaltyResponse> search(PenaltyStatus status) {
        EnumSet<PenaltyStatus> statuses = status == null ? EnumSet.of(PenaltyStatus.NEPLACENA) : EnumSet.of(status);
        return penaltyRepository.findByStatuses(statuses).stream().map(PenaltyResponse::from).toList();
    }

    @Transactional
    public PenaltyResponse voidPenalty(Long penaltyId, Long operatorId, String reason) {
        Penalty p = getEntity(penaltyId);
        p.voidBy(operatorId, reason.trim(), clock.instant()); // PLACENA / PONISTENA -> 409
        return PenaltyResponse.from(p);
    }

    public Penalty getOwned(Long penaltyId, Long userId) {
        Penalty p = getEntity(penaltyId);
        if (!userId.equals(p.getReservation().getUserId())) {
            throw new ForbiddenException("Nemate pristup ovoj kazni");
        }
        return p;
    }

    private Penalty getEntity(Long penaltyId) {
        return penaltyRepository.findById(penaltyId)
                .orElseThrow(() -> new NotFoundException("Kazna " + penaltyId + " ne postoji"));
    }
}
