package com.smartpark.iot;

import com.smartpark.lot.ParkingSpot;
import com.smartpark.lot.SpotStatus;
import com.smartpark.reservation.Reservation;
import com.smartpark.reservation.ReservationRepository;
import com.smartpark.reservation.ReservationService;
import com.smartpark.reservation.ReservationStatus;
import com.smartpark.session.ParkingSession;
import com.smartpark.session.ParkingSessionRepository;
import com.smartpark.session.ParkingSessionService;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;

import java.time.Clock;
import java.time.Instant;
import java.util.EnumSet;
import java.util.List;
import java.util.Optional;

/**
 * Veza senzora sa poslovnim procesom (F3, spec. odeljak 7):
 * <ul>
 *   <li>zauzeto + potvrdjena rezervacija u vremenskom prozoru -> pocinje parkiranje (startByDevice)</li>
 *   <li>zauzeto bez takve rezervacije -> mesto ZAUZETO i upozorenje ZAUZETO_BEZ_REZERVACIJE</li>
 *   <li>slobodno + parkiranje u toku -> parkiranje se zavrsava i obracunava (endByDevice)</li>
 *   <li>slobodno bez parkiranja -> mesto SLOBODNO, ili REZERVISANO ako uskoro stize vozac sa rezervacijom</li>
 * </ul>
 * Reaguje samo na promenu: ponovljeno "zauzeto" na zauzetom mestu ne radi nista.
 * Radi u transakciji SensorReadingService-a, zajedno sa upisom ocitavanja.
 */
@Component
public class SpotOccupancyHandler {

    private static final Logger log = LoggerFactory.getLogger(SpotOccupancyHandler.class);

    private final ReservationRepository reservationRepository;
    private final IotReservationRepository iotReservationRepository;
    private final ReservationService reservationService;
    private final ParkingSessionRepository sessionRepository;
    private final ParkingSessionService sessionService;
    private final AlertService alertService;
    private final Clock clock;

    public SpotOccupancyHandler(ReservationRepository reservationRepository,
                                IotReservationRepository iotReservationRepository,
                                ReservationService reservationService,
                                ParkingSessionRepository sessionRepository,
                                ParkingSessionService sessionService,
                                AlertService alertService,
                                Clock clock) {
        this.reservationRepository = reservationRepository;
        this.iotReservationRepository = iotReservationRepository;
        this.reservationService = reservationService;
        this.sessionRepository = sessionRepository;
        this.sessionService = sessionService;
        this.alertService = alertService;
        this.clock = clock;
    }

    public OccupancyOutcome apply(ParkingSpot spot, Device device, boolean occupied) {
        OccupancyOutcome outcome = occupied ? onOccupied(spot, device) : onFree(spot);
        if (outcome != OccupancyOutcome.BEZ_PROMENE) {
            log.info("Mesto {} (lokacija {}): {}", spot.getSpotNumber(), spot.getLot().getId(), outcome);
        }
        return outcome;
    }

    private OccupancyOutcome onOccupied(ParkingSpot spot, Device device) {
        if (spot.getStatus() == SpotStatus.ZAUZETO) {
            return OccupancyOutcome.BEZ_PROMENE;
        }
        Instant now = clock.instant();
        if (spot.getStatus() != SpotStatus.VAN_UPOTREBE) {
            // ista provera prozora kao u ReservationService.changeStatus(AKTIVNA), pa start ne moze da padne
            List<Reservation> startable = iotReservationRepository.findStartableOnSpot(
                    spot.getId(), now, now.plus(reservationService.grace()));
            if (!startable.isEmpty()) {
                ParkingSession session = sessionService.startByDevice(startable.get(0).getId());
                log.info("Parkiranje {} zapoceto senzorom (rezervacija {})",
                        session.getId(), startable.get(0).getId());
                return OccupancyOutcome.PARKIRANJE_ZAPOCETO;
            }
            spot.setStatus(SpotStatus.ZAUZETO);
        }
        // i vozilo na mestu van upotrebe je zauzece bez rezervacije, ali status mesta ostaje isti
        alertService.raise(AlertType.ZAUZETO_BEZ_REZERVACIJE, spot.getLot().getId(), spot.getId(), device.getId(),
                "Mesto " + spot.getSpotNumber() + " (" + spot.getLot().getName() + ") je zauzeto bez vazece rezervacije");
        return OccupancyOutcome.ZAUZETO_BEZ_REZERVACIJE;
    }

    private OccupancyOutcome onFree(ParkingSpot spot) {
        Optional<ParkingSession> ongoing = sessionRepository.findOngoingOnSpot(spot.getId());
        if (ongoing.isPresent()) {
            // obracun, oslobadjanje mesta i kazna za prekoracenje - isto kao kad vozac zavrsi u aplikaciji
            sessionService.endByDevice(ongoing.get().getId());
            return OccupancyOutcome.PARKIRANJE_ZAVRSENO;
        }
        if (spot.getStatus() != SpotStatus.ZAUZETO) {
            return OccupancyOutcome.BEZ_PROMENE;
        }
        Instant now = clock.instant();
        boolean heldByUpcoming = reservationRepository.existsOtherHoldingSpot(
                spot.getId(), -1L, EnumSet.of(ReservationStatus.POTVRDJENA),
                now, now.plus(reservationService.grace()));
        spot.setStatus(heldByUpcoming ? SpotStatus.REZERVISANO : SpotStatus.SLOBODNO);
        return OccupancyOutcome.MESTO_OSLOBODJENO;
    }
}
