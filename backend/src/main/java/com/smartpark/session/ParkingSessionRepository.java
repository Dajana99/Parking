package com.smartpark.session;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.Collection;
import java.util.List;
import java.util.Optional;

public interface ParkingSessionRepository extends JpaRepository<ParkingSession, Long> {

    boolean existsByReservationId(Long reservationId);

    Optional<ParkingSession> findByReservationId(Long reservationId);

    @Query("""
            select s from ParkingSession s join fetch s.reservation r join fetch r.spot sp join fetch sp.lot
            where r.userId = :userId
            order by s.startedAt desc
            """)
    List<ParkingSession> findByUser(@Param("userId") Long userId);

    @Query("""
            select s from ParkingSession s join fetch s.reservation r join fetch r.spot sp join fetch sp.lot
            where s.status in :statuses
            order by s.startedAt desc
            """)
    List<ParkingSession> findByStatuses(@Param("statuses") Collection<SessionStatus> statuses);

    /** F3: parkiranje koje je u toku na mestu (vozilo jos nije izaslo). */
    @Query("""
            select s from ParkingSession s
            where s.reservation.spot.id = :spotId
              and s.endedAt is null
              and s.status = com.smartpark.session.SessionStatus.AKTIVNA
            """)
    Optional<ParkingSession> findOngoingOnSpot(@Param("spotId") Long spotId);

    /** Da li korisnik ima otvorenu sesiju (aktivna ili neplacena) - koristi se i pri brisanju naloga (FR-04). */
    @Query("""
            select case when count(s) > 0 then true else false end from ParkingSession s
            where s.reservation.userId = :userId and s.status <> com.smartpark.session.SessionStatus.ZAVRSENA
            """)
    boolean existsOpenForUser(@Param("userId") Long userId);
}
