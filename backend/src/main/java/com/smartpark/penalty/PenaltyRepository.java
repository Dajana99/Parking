package com.smartpark.penalty;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.Collection;
import java.util.List;

public interface PenaltyRepository extends JpaRepository<Penalty, Long> {

    boolean existsByReservationIdAndType(Long reservationId, PenaltyType type);

    @Query("""
            select p from Penalty p join fetch p.reservation r join fetch r.spot s join fetch s.lot
            where r.userId = :userId
            order by p.createdAt desc
            """)
    List<Penalty> findByUser(@Param("userId") Long userId);

    @Query("""
            select p from Penalty p join fetch p.reservation r join fetch r.spot s join fetch s.lot
            where p.status in :statuses
            order by p.createdAt desc
            """)
    List<Penalty> findByStatuses(@Param("statuses") Collection<PenaltyStatus> statuses);

    /** FR-04: nalog sa neplacenom kaznom ne moze da se obrise. */
    @Query("""
            select case when count(p) > 0 then true else false end from Penalty p
            where p.reservation.userId = :userId and p.status = com.smartpark.penalty.PenaltyStatus.NEPLACENA
            """)
    boolean existsUnpaidForUser(@Param("userId") Long userId);
}
