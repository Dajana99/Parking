package com.smartpark.session;

import com.smartpark.reservation.ReservationStatus;

/**
 * Stanje parking sesije. Prati stanje rezervacije (odeljak 4): sesija postoji samo
 * od AKTIVNA nadalje, a svaki prelaz se validira kroz ReservationStateMachine.
 */
public enum SessionStatus {
    AKTIVNA,
    PLACANJE_NEUSPESNO,
    ZAVRSENA;

    public ReservationStatus toReservationStatus() {
        return ReservationStatus.valueOf(name());
    }
}
