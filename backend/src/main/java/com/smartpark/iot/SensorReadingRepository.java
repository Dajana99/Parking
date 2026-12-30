package com.smartpark.iot;

import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.Instant;
import java.util.List;

public interface SensorReadingRepository extends JpaRepository<SensorReading, Long> {

    /** Istorija poruka jedne vrste za mesto, najnovija prva (operater). */
    List<SensorReading> findBySpotIdAndKindOrderByReceivedAtDescIdDesc(Long spotId, ReadingKind kind, Pageable page);

    /** Skorasnja ocitavanja jednog senzora, po redu prijema (pravilo "treperenje"). */
    List<SensorReading> findByDeviceIdAndKindAndReceivedAtAfterOrderByIdAsc(Long deviceId, ReadingKind kind,
                                                                            Instant after);

    /** Uredjaji na lokaciji koji su posle datog trenutka javili prolazak ili promenu na mestu. */
    @Query("""
            select distinct r.device.id from SensorReading r
            where r.lotId = :lotId and r.receivedAt > :after
              and r.kind <> com.smartpark.iot.ReadingKind.HEARTBEAT
            """)
    List<Long> findDevicesWithMovement(@Param("lotId") Long lotId, @Param("after") Instant after);
}
