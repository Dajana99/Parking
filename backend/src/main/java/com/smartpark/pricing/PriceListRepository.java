package com.smartpark.pricing;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.Instant;
import java.util.List;
import java.util.Optional;

public interface PriceListRepository extends JpaRepository<PriceList, Long> {

    /** Vazeca verzija u trenutku "at": poslednja ciji je valid_from <= at. */
    Optional<PriceList> findFirstByLotIdAndValidFromLessThanEqualOrderByValidFromDesc(Long lotId, Instant at);

    List<PriceList> findByLotIdOrderByValidFromDesc(Long lotId);

    boolean existsByLotIdAndValidFrom(Long lotId, Instant validFrom);

    /** Vazeca verzija cenovnika za svaku lokaciju u trenutku "at" (jedan upit za ceo spisak lokacija). */
    @Query("""
            select p from PriceList p
            where p.validFrom = (select max(p2.validFrom) from PriceList p2
                                 where p2.lot = p.lot and p2.validFrom <= :at)
            """)
    List<PriceList> findAllValidAt(@Param("at") Instant at);
}
