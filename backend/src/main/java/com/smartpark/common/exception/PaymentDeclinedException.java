package com.smartpark.common.exception;

import org.springframework.http.HttpStatus;

/**
 * Simulirano placanje je odbijeno tamo gde nema stanja za ponovni pokusaj (kupovina pretplate) - 402.
 * Za parkiranje se neuspeh ne baca, vec se belezi PLACANJE_NEUSPESNO (FR-18).
 */
public class PaymentDeclinedException extends ApiException {

    public PaymentDeclinedException(String message) {
        super(HttpStatus.PAYMENT_REQUIRED, message);
    }
}
