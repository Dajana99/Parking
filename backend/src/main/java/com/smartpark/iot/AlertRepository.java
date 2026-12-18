package com.smartpark.iot;

import org.springframework.data.jpa.repository.JpaRepository;

import java.util.Collection;
import java.util.List;

public interface AlertRepository extends JpaRepository<Alert, Long> {

    /** Da li za mesto vec postoji nezatvoreno upozorenje iste vrste - da se ne prave duplikati. */
    boolean existsByTypeAndSpotIdAndStatusIn(AlertType type, Long spotId, Collection<AlertStatus> statuses);

    List<Alert> findByStatusInOrderByCreatedAtDesc(Collection<AlertStatus> statuses);
}
