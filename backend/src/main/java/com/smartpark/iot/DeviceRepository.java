package com.smartpark.iot;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.List;
import java.util.Optional;

public interface DeviceRepository extends JpaRepository<Device, Long> {

    /** Uredjaj po oznaci iz poruke (deviceId), zajedno sa lokacijom i mestom. */
    @Query("select d from Device d join fetch d.lot left join fetch d.spot where d.code = :code")
    Optional<Device> findByCode(@Param("code") String code);

    List<Device> findByLotIdOrderByCodeAsc(Long lotId);
}
