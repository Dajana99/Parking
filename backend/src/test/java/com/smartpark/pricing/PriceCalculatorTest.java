package com.smartpark.pricing;

import org.junit.jupiter.api.Test;

import java.math.BigDecimal;
import java.time.Duration;
import java.time.Instant;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class PriceCalculatorTest {

    private static final Instant START = Instant.parse("2026-12-01T09:00:00Z");

    private final PriceCalculator calculator = new PriceCalculator();

    private static PriceList priceList(String perHour, String minCharge) {
        PriceList p = new PriceList();
        p.setPricePerHour(new BigDecimal(perHour));
        p.setMinCharge(new BigDecimal(minCharge));
        p.setOverstayFine(BigDecimal.ZERO);
        p.setNoShowFine(BigDecimal.ZERO);
        return p;
    }

    @Test
    void naplacujeSrazmernoTrajanju() {
        BigDecimal price = calculator.parkingPrice(priceList("120.00", "50.00"),
                START, START.plus(Duration.ofMinutes(90)));

        assertThat(price).isEqualByComparingTo("180.00");
    }

    @Test
    void kratkoParkiranjePlacaMinimalnuNaplatu() {
        BigDecimal price = calculator.parkingPrice(priceList("120.00", "50.00"),
                START, START.plus(Duration.ofMinutes(5)));

        assertThat(price).isEqualByComparingTo("50.00");
    }

    @Test
    void zapocetiMinutSeNaplacujeCeo() {
        assertThat(PriceCalculator.billableMinutes(START, START)).isZero();
        assertThat(PriceCalculator.billableMinutes(START, START.plusSeconds(1))).isEqualTo(1);
        assertThat(PriceCalculator.billableMinutes(START, START.plusSeconds(61))).isEqualTo(2);
    }

    @Test
    void zaokruzujeNaDveDecimale() {
        // 100 din/h, 7 minuta = 11.666... -> 11.67
        BigDecimal price = calculator.parkingPrice(priceList("100.00", "0.00"),
                START, START.plus(Duration.ofMinutes(7)));

        assertThat(price).isEqualByComparingTo("11.67");
        assertThat(price.scale()).isEqualTo(2);
    }

    @Test
    void besplatnaLokacijaDajeNulu() {
        BigDecimal price = calculator.parkingPrice(priceList("0.00", "0.00"),
                START, START.plus(Duration.ofHours(3)));

        assertThat(price).isEqualByComparingTo("0");
    }

    @Test
    void krajPrePocetkaJeGreska() {
        assertThatThrownBy(() -> PriceCalculator.billableMinutes(START, START.minusSeconds(1)))
                .isInstanceOf(IllegalArgumentException.class);
    }
}
