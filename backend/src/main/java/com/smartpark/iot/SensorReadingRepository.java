package com.smartpark.iot;

import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;

public interface SensorReadingRepository extends JpaRepository<SensorReading, Long> {

    /** Istorija poruka jedne vrste za mesto, najnovija prva (operater). */
    List<SensorReading> findBySpotIdAndKindOrderByReceivedAtDescIdDesc(Long spotId, ReadingKind kind, Pageable page);
}
