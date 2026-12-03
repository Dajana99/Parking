package com.smartpark.session;

import com.smartpark.common.exception.ConflictException;
import com.smartpark.common.exception.ForbiddenException;
import com.smartpark.common.exception.NotFoundException;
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
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.math.BigDecimal;
import java.time.Clock;
import java.time.Instant;
import java.util.EnumSet;
import java.util.List;
import java.util.Optional;

/**
 * Parking sesije: FR-13 (pocetak), FR-14 (zavrsetak i obracun), FR-18 (neuspesno placanje).
 *
 * Tok: POTVRDJENA --start--> AKTIVNA --end (obracun, mesto se oslobadja)--> ceka placanje
 *      --placanje uspelo--> ZAVRSENA  |  --odbijeno--> PLACANJE_NEUSPESNO --ponovo / operater--> ZAVRSENA
 *
 * Obracun (FR-16): cena po cenovniku, osim ako vazeca pretplata za lokaciju pokriva parkiranje (FR-21);
 * zavrsetak posle kraja rezervacije izdaje kaznu za prekoracenje (FR-23).
 *
 * Stanje rezervacije se menja iskljucivo kroz ReservationService (FR-12).
 * Metode *ByDevice su ulaz za IoT modul (F3): ocitavanje senzora pokrece i zavrsava parkiranje.
 */
@Service
public class ParkingSessionService {

    private final ParkingSessionRepository sessionRepository;
    private final ReservationService reservationService;
    private final PriceListService priceListService;
    private final PriceCalculator priceCalculator;
    private final PaymentRepository paymentRepository;
    private final SubscriptionService subscriptionService;
    private final PenaltyService penaltyService;
    private final Clock clock;

    public ParkingSessionService(ParkingSessionRepository sessionRepository,
                                 ReservationService reservationService,
                                 PriceListService priceListService,
                                 PriceCalculator priceCalculator,
                                 PaymentRepository paymentRepository,
                                 SubscriptionService subscriptionService,
                                 PenaltyService penaltyService,
                                 Clock clock) {
        this.sessionRepository = sessionRepository;
        this.reservationService = reservationService;
        this.priceListService = priceListService;
        this.priceCalculator = priceCalculator;
        this.paymentRepository = paymentRepository;
        this.subscriptionService = subscriptionService;
        this.penaltyService = penaltyService;
        this.clock = clock;
    }

    // ------------------------------------------------------------------ FR-13

    @Transactional
    public SessionResponse start(Long userId, Long reservationId) {
        return SessionResponse.from(open(reservationId, userId, StartedBy.APLIKACIJA));
    }

    /** F3: zauzeto ocitavanje na rezervisanom mestu u dozvoljenom roku. */
    @Transactional
    public ParkingSession startByDevice(Long reservationId) {
        return open(reservationId, null, StartedBy.UREDJAJ);
    }

    private ParkingSession open(Long reservationId, Long userId, StartedBy startedBy) {
        Reservation r = reservationService.getEntity(reservationId);
        if (userId != null && !userId.equals(r.getUserId())) {
            throw new ForbiddenException("Parkiranje mozete zapoceti samo po sopstvenoj rezervaciji");
        }
        if (sessionRepository.existsByReservationId(reservationId)) {
            throw new ConflictException("Parkiranje po ovoj rezervaciji je vec zapoceto");
        }
        // POTVRDJENA -> AKTIVNA; proverava i vremenski prozor rezervacije, mesto postaje ZAUZETO
        reservationService.changeStatus(reservationId, ReservationStatus.AKTIVNA);

        ParkingSession s = new ParkingSession();
        s.setReservation(r);
        s.setStartedAt(clock.instant());
        s.setStartedBy(startedBy);
        return sessionRepository.save(s);
    }

    // ------------------------------------------------------------------ FR-14

    @Transactional
    public SessionResponse end(Long userId, Long sessionId) {
        ParkingSession s = getOwned(sessionId, userId);
        close(s);
        return SessionResponse.from(s);
    }

    /** F3: slobodno ocitavanje na mestu sa aktivnom sesijom. */
    @Transactional
    public ParkingSession endByDevice(Long sessionId) {
        ParkingSession s = getEntity(sessionId);
        close(s);
        return s;
    }

    private void close(ParkingSession s) {
        if (s.getStatus() != SessionStatus.AKTIVNA || s.getEndedAt() != null) {
            // FR-14: ne moze se zavrsiti parkiranje koje nije u toku
            throw new ConflictException("Parkiranje nije u toku, pa ne moze da se zavrsi");
        }
        Reservation r = s.getReservation();
        Instant now = clock.instant();
        s.setEndedAt(now);
        s.setAmount(calculateAmount(s, r, now));

        reservationService.releaseSpot(r.getId());
        penaltyService.issueOverstayIfNeeded(r, now);

        if (s.getAmount().signum() == 0) {
            // nema sta da se naplati - belezimo placanje od 0 i zatvaramo sesiju
            paymentRepository.save(Payment.forSession(s.getId(), BigDecimal.ZERO, true, null));
            markPaid(s);
        }
    }

    /** FR-16: cena iz trajanja i cenovnika koji je vazio na pocetku parkiranja, uz pretplatu. */
    BigDecimal calculateAmount(ParkingSession s, Reservation r, Instant endedAt) {
        Optional<Long> subscriptionId = subscriptionService.findCoveringSubscriptionId(
                r.getUserId(), r.getSpot().getLot().getId(), s.getStartedAt());
        if (subscriptionId.isPresent()) {
            s.setCoveredBySubscriptionId(subscriptionId.get());
            return BigDecimal.ZERO.setScale(2);
        }
        PriceList priceList = priceListService.validAt(r.getSpot().getLot().getId(), s.getStartedAt());
        return priceCalculator.parkingPrice(priceList, s.getStartedAt(), endedAt);
    }

    // ------------------------------------------------------------------ placanje (FR-17, FR-18)

    /** Poziva PaymentService posle uspesnog placanja. */
    public void markPaid(ParkingSession s) {
        reservationService.changeStatusAfterExit(s.getReservation().getId(), ReservationStatus.ZAVRSENA);
        s.transitionTo(SessionStatus.ZAVRSENA);
    }

    /** Poziva PaymentService posle odbijenog placanja; ponovljen neuspeh ne menja stanje. */
    public void markPaymentFailed(ParkingSession s) {
        if (s.getStatus() == SessionStatus.AKTIVNA) {
            reservationService.changeStatusAfterExit(
                    s.getReservation().getId(), ReservationStatus.PLACANJE_NEUSPESNO);
            s.transitionTo(SessionStatus.PLACANJE_NEUSPESNO);
        }
    }

    /** FR-18: operater zatvara slucaj neuspesnog placanja (npr. vozac je platio na kasi). */
    @Transactional
    public SessionResponse resolve(Long sessionId, Long operatorId, String note) {
        ParkingSession s = getEntity(sessionId);
        if (s.getStatus() != SessionStatus.PLACANJE_NEUSPESNO) {
            throw new ConflictException("Rucno se zatvaraju samo parkiranja sa neuspesnim placanjem");
        }
        s.setResolvedBy(operatorId);
        s.setResolutionNote(note.trim());
        markPaid(s);
        return SessionResponse.from(s);
    }

    // ------------------------------------------------------------------ pregled

    @Transactional(readOnly = true)
    public List<SessionResponse> mySessions(Long userId) {
        return sessionRepository.findByUser(userId).stream().map(SessionResponse::from).toList();
    }

    @Transactional(readOnly = true)
    public SessionResponse getForUser(Long sessionId, Long userId, boolean staff) {
        ParkingSession s = getEntity(sessionId);
        if (!staff && !userId.equals(s.getReservation().getUserId())) {
            throw new ForbiddenException("Nemate pristup ovom parkiranju");
        }
        return SessionResponse.from(s);
    }

    /** Operater: podrazumevano otvorene sesije (aktivne i sa neuspesnim placanjem). */
    @Transactional(readOnly = true)
    public List<SessionResponse> search(SessionStatus status) {
        EnumSet<SessionStatus> statuses = status == null
                ? EnumSet.of(SessionStatus.AKTIVNA, SessionStatus.PLACANJE_NEUSPESNO)
                : EnumSet.of(status);
        return sessionRepository.findByStatuses(statuses).stream().map(SessionResponse::from).toList();
    }

    // ------------------------------------------------------------------ pomocne

    public ParkingSession getEntity(Long sessionId) {
        return sessionRepository.findById(sessionId)
                .orElseThrow(() -> new NotFoundException("Parkiranje " + sessionId + " ne postoji"));
    }

    public ParkingSession getOwned(Long sessionId, Long userId) {
        ParkingSession s = getEntity(sessionId);
        if (!userId.equals(s.getReservation().getUserId())) {
            throw new ForbiddenException("Nemate pristup ovom parkiranju");
        }
        return s;
    }
}
