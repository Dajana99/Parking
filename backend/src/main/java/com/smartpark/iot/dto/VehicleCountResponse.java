package com.smartpark.iot.dto;

import java.time.Instant;

/** Broj vozila na lokaciji po brojacu; lastSeenAt je null ako se brojac jos nije javio. */
public record VehicleCountResponse(Long lotId, int vehicles, Instant lastSeenAt) {
}
