package com.smartpark.pricing;

import org.springframework.stereotype.Component;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.time.Duration;
import java.time.Instant;

/**
 * FR-16: cena parkiranja iz trajanja i cenovnika.
 *
 * Pravila (jednostavna, po spec. 9.3):
 *  - naplacuje se svaki zapoceti minut: cena = cenaPoSatu * minuti / 60, zaokruzeno na 2 decimale;
 *  - ako je tako dobijen iznos manji od minimalne naplate, naplacuje se minimalna naplata;
 *  - pretplata i kazna za prekoracenje se ne racunaju ovde (pretplata pokriva celu cenu,
 *    a prekoracenje je zasebna kazna), vec u modulu za parking sesije.
 */
@Component
public class PriceCalculator {

    private static final BigDecimal MINUTES_PER_HOUR = BigDecimal.valueOf(60);

    public BigDecimal parkingPrice(PriceList priceList, Instant startedAt, Instant endedAt) {
        long minutes = billableMinutes(startedAt, endedAt);
        BigDecimal byTime = priceList.getPricePerHour()
                .multiply(BigDecimal.valueOf(minutes))
                .divide(MINUTES_PER_HOUR, 2, RoundingMode.HALF_UP);
        return byTime.max(priceList.getMinCharge().setScale(2, RoundingMode.HALF_UP));
    }

    /** Broj zapocetih minuta; 0 sekundi = 0 minuta, 61 sekunda = 2 minuta. */
    public static long billableMinutes(Instant from, Instant to) {
        if (to.isBefore(from)) {
            throw new IllegalArgumentException("Kraj je pre pocetka");
        }
        long seconds = Duration.between(from, to).getSeconds();
        return (seconds + 59) / 60;
    }
}
