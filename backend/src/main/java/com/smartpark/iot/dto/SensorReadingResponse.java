package com.smartpark.iot.dto;

import com.smartpark.iot.SensorReading;

import java.time.Instant;

/** Jedno ocitavanje u istoriji mesta: occupied je true za zauzeto, false za slobodno. */
public record SensorReadingResponse(
        Long id,
        boolean occupied,
        Instant deviceTs,
        Instant receivedAt
) {
    public static SensorReadingResponse from(SensorReading r) {
        return new SensorReadingResponse(r.getId(), r.getOccupied(), r.getDeviceTs(), r.getReceivedAt());
    }
}
