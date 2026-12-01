package com.smartpark.payment;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

import java.math.BigDecimal;

/**
 * FR-17: simulirani platni sistem - nema prave kartice ni spoljnog servisa.
 * Odbija placanje kad klijent to zatrazi (simulateDecline=true, "odbijena kartica")
 * ili kad iznos predje podesivu granicu (za demonstraciju bez menjanja klijenta).
 */
@Component
public class PaymentSimulator {

    private final BigDecimal declineAbove;

    public PaymentSimulator(@Value("${smartpark.payment.decline-above:0}") BigDecimal declineAbove) {
        this.declineAbove = declineAbove;
    }

    public Result charge(BigDecimal amount, boolean simulateDecline) {
        if (simulateDecline) {
            return Result.declined("Kartica je odbijena (simulacija)");
        }
        if (declineAbove.signum() > 0 && amount.compareTo(declineAbove) > 0) {
            return Result.declined("Iznos prelazi limit kartice (simulacija)");
        }
        return Result.ok();
    }

    public record Result(boolean success, String failureReason) {
        static Result ok() {
            return new Result(true, null);
        }

        static Result declined(String reason) {
            return new Result(false, reason);
        }
    }
}
