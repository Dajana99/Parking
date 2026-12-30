package com.smartpark.iot;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;

/**
 * Poruka brojaca vozila, tema smartpark/{lotId}/counters/{counterId}/events.
 *
 * <pre>
 * {"deviceId":"brojac-3","type":"ENTRY","ts":1766070000000,"seq":42,"sig":"..."}
 * </pre>
 *
 * type je ENTRY (vozilo je uslo), EXIT (izaslo) ili HEARTBEAT.
 */
@JsonIgnoreProperties(ignoreUnknown = true)
public record CounterMessage(
        String deviceId,
        String type,
        Long ts,
        Long seq,
        String sig) {
}
