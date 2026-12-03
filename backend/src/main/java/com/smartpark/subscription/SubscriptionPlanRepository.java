package com.smartpark.subscription;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;

import java.util.List;

public interface SubscriptionPlanRepository extends JpaRepository<SubscriptionPlan, Long> {

    /** Planova je malo, pa se filtriranje (lokacija, aktivni) radi u servisu. */
    @Query("select p from SubscriptionPlan p join fetch p.lot l order by l.name, p.durationDays")
    List<SubscriptionPlan> findAllWithLot();
}
