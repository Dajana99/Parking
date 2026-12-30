package com.smartpark.iot;

import jakarta.persistence.LockModeType;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.Instant;
import java.util.Collection;
import java.util.List;
import java.util.Optional;

public interface AlertRepository extends JpaRepository<Alert, Long> {

    // da li vec postoji nezatvoreno upozorenje iste vrste - da se ne prave duplikati

    boolean existsByTypeAndSpotIdAndStatusIn(AlertType type, Long spotId, Collection<AlertStatus> statuses);

    boolean existsByTypeAndDeviceIdAndStatusIn(AlertType type, Long deviceId, Collection<AlertStatus> statuses);

    boolean existsByTypeAndLotIdAndDeviceIdIsNullAndStatusIn(AlertType type, Long lotId,
                                                             Collection<AlertStatus> statuses);

    // da li je za istu tisinu upozorenje vec bilo, makar bilo i zatvoreno

    boolean existsByTypeAndDeviceIdAndCreatedAtAfter(AlertType type, Long deviceId, Instant after);

    boolean existsByTypeAndLotIdAndDeviceIdIsNullAndCreatedAtAfter(AlertType type, Long lotId, Instant after);

    List<Alert> findByTypeAndLotIdAndStatusIn(AlertType type, Long lotId, Collection<AlertStatus> statuses);

    List<Alert> findByStatusInOrderByCreatedAtDescIdDesc(Collection<AlertStatus> statuses, Pageable page);

    /** Zakljucava upozorenje, da ga dva operatera ne obrade istovremeno. */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select a from Alert a where a.id = :id")
    Optional<Alert> findByIdForUpdate(@Param("id") Long id);
}
