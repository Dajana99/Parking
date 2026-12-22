package com.smartpark.iot;

import com.smartpark.reservation.Reservation;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.Repository;
import org.springframework.data.repository.query.Param;

import java.time.Instant;
import java.util.List;

/** Upiti nad rezervacijama koji su potrebni samo IoT modulu (F3). */
public interface IotReservationRepository extends Repository<Reservation, Long> {

    /**
     * Potvrdjene rezervacije mesta kod kojih parkiranje sada sme da pocne - isti prozor kao u
     * ReservationService.changeStatus(AKTIVNA): od pocetka - grace do kraja. latestStart = now + grace.
     */
    @Query("""
            select r from Reservation r
            where r.spot.id = :spotId
              and r.status = com.smartpark.reservation.ReservationStatus.POTVRDJENA
              and r.startAt <= :latestStart
              and r.endAt > :now
            order by r.startAt asc
            """)
    List<Reservation> findStartableOnSpot(@Param("spotId") Long spotId,
                                          @Param("now") Instant now,
                                          @Param("latestStart") Instant latestStart);
}
