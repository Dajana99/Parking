package com.smartpark.iot;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;

/**
 * Poruka senzora zauzetosti, tema smartpark/{lotId}/spots/{spotId}/occupancy.
 *
 * <pre>
 * {"deviceId":"senzor-12","type":"OCCUPANCY","occupied":true,"ts":1766070000000,"seq":42,"sig":"..."}
 * {"deviceId":"senzor-12","type":"HEARTBEAT","ts":1766070030000,"seq":43,"sig":"..."}
 * </pre>
 *
 * ts je vreme na uredjaju u milisekundama od 1.1.1970 (UTC), seq raste sa svakom porukom uredjaja.
 * sig (HMAC potpis) se proverava tek u fazi C; do tada se prima, ali ne proverava.
 */
@JsonIgnoreProperties(ignoreUnknown = true)
public record OccupancyMessage(
        String deviceId,
        String type,
        Boolean occupied,
        Long ts,
        Long seq,
        String sig) {

    public static final String TYPE_OCCUPANCY = "OCCUPANCY";
    public static final String TYPE_HEARTBEAT = "HEARTBEAT";

    /** Heartbeat samo ako je tako oznaceno; bez polja type poruka je ocitavanje zauzetosti. */
    public boolean isHeartbeat() {
        return TYPE_HEARTBEAT.equalsIgnoreCase(type);
    }
}
