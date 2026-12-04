package com.smartpark.subscription;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.Instant;
import java.util.List;

public interface SubscriptionRepository extends JpaRepository<Subscription, Long> {

    @Query("""
            select s from Subscription s join fetch s.plan p join fetch p.lot
            where s.userId = :userId
            order by s.startDate desc
            """)
    List<Subscription> findByUser(@Param("userId") Long userId);

    /** FR-16, FR-21: aktivna pretplata vozaca za lokaciju koja vazi u trenutku "at". */
    @Query("""
            select s from Subscription s
            where s.userId = :userId
              and s.plan.lot.id = :lotId
              and s.status = com.smartpark.subscription.SubscriptionStatus.AKTIVNA
              and s.startDate <= :at and s.endDate > :at
            order by s.endDate desc
            """)
    List<Subscription> findCovering(@Param("userId") Long userId,
                                    @Param("lotId") Long lotId,
                                    @Param("at") Instant at);

    @Query("""
            select case when count(s) > 0 then true else false end from Subscription s
            where s.userId = :userId
              and s.plan.lot.id = :lotId
              and s.status = com.smartpark.subscription.SubscriptionStatus.AKTIVNA
              and s.endDate > :now
            """)
    boolean existsActiveForLot(@Param("userId") Long userId, @Param("lotId") Long lotId, @Param("now") Instant now);

    List<Subscription> findByStatusAndEndDateLessThanEqual(SubscriptionStatus status, Instant now);

    List<Subscription> findByUserIdAndStatus(Long userId, SubscriptionStatus status);
}
