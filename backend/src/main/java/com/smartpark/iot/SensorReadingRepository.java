package com.smartpark.iot;

import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;

public interface SensorReadingRepository extends JpaRepository<SensorReading, Long> {

    /** Istorija ocitavanja jednog mesta, najnovija prva (operater). */
    List<SensorReading> findBySpotIdOrderByReceivedAtDesc(Long spotId, Pageable page);
}
