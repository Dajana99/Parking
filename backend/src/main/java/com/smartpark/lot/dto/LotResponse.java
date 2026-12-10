package com.smartpark.lot.dto;

import java.math.BigDecimal;

/**
 * Lokacija sa brojem mesta po statusu, koordinatama za mapu i cenom po satu iz vazeceg cenovnika.
 * latitude/longitude su null ako lokacija nije oznacena na mapi, pricePerHour ako nema cenovnika.
 */
public record LotResponse(
        Long id,
        String name,
        String address,
        int capacity,
        boolean active,
        long totalSpots,
        long freeSpots,
        long reservedSpots,
        long occupiedSpots,
        long outOfServiceSpots,
        Double latitude,
        Double longitude,
        BigDecimal pricePerHour
) {
}
