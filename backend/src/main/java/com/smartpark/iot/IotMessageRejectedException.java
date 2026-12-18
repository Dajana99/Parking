package com.smartpark.iot;

/**
 * Poruka uredjaja koja se ne prihvata (nepoznat uredjaj, pogresna tema, nedostaje polje...).
 * Za sada se samo belezi u log; u fazi C neispravne poruke prave upozorenje LAZNA_PORUKA.
 */
public class IotMessageRejectedException extends RuntimeException {

    public IotMessageRejectedException(String message) {
        super(message);
    }
}
