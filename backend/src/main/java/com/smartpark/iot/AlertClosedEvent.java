package com.smartpark.iot;

/** Operater je zatvorio upozorenje; objavljuje se u istoj transakciji. */
public record AlertClosedEvent(AlertType type, Long lotId) {
}
