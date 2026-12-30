package com.smartpark.iot;

import jakarta.persistence.LockModeType;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.Instant;
import java.util.List;
import java.util.Optional;

public interface DeviceRepository extends JpaRepository<Device, Long> {

    /** Uredjaj po oznaci iz poruke (deviceId), zajedno sa lokacijom i mestom. */
    @Query("select d from Device d join fetch d.lot left join fetch d.spot where d.code = :code")
    Optional<Device> findByCode(@Param("code") String code);

    /** Zakljucava red brojaca, da se broj vozila ne menja sa dva mesta istovremeno. */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select d from Device d where d.code = :code")
    Optional<Device> findByCodeForUpdate(@Param("code") String code);

    Optional<Device> findFirstByLotIdAndTypeOrderByIdAsc(Long lotId, DeviceType type);

    /** Koliko mesta na lokaciji senzori vide kao zauzeta. */
    long countByLotIdAndLastOccupiedTrue(Long lotId);

    List<Device> findByLotIdAndLastOccupiedTrue(Long lotId);

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select d from Device d where d.lot.id = :lotId and d.type = com.smartpark.iot.DeviceType.BROJAC")
    Optional<Device> findCounterForUpdate(@Param("lotId") Long lotId);

    /** Aktivni uredjaji na lokacijama sa kojih je heartbeat bar jednom stigao. */
    @Query("""
            select d from Device d join fetch d.lot left join fetch d.spot
            where d.active = true and d.lot.active = true
              and d.lot.id in (select x.lot.id from Device x where x.active = true and x.lastHeartbeatAt is not null)
            """)
    List<Device> findActiveOnMonitoredLots();

    List<Device> findByTypeAndActiveTrueAndLastHeartbeatAtAfter(DeviceType type, Instant after);

    List<Device> findByLotIdOrderByCodeAsc(Long lotId);
}
