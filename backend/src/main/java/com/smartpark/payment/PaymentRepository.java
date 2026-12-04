package com.smartpark.payment;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.List;

public interface PaymentRepository extends JpaRepository<Payment, Long> {

    List<Payment> findBySessionIdOrderByCreatedAtDesc(Long sessionId);

    /** FR-19: sva placanja vozaca - parkiranja, pretplate i kazne. */
    @Query("""
            select p from Payment p
            where p.sessionId in (select s.id from ParkingSession s where s.reservation.userId = :userId)
               or p.subscriptionId in (select sub.id from Subscription sub where sub.userId = :userId)
               or p.penaltyId in (select pe.id from Penalty pe where pe.reservation.userId = :userId)
            order by p.createdAt desc
            """)
    List<Payment> findByUser(@Param("userId") Long userId);
}
