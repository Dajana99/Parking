package com.smartpark.reservation;

import com.smartpark.ApiIntegrationTestSupport;
import org.junit.jupiter.api.Test;

import java.time.Duration;
import java.time.Instant;
import java.time.temporal.ChronoUnit;

import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** Integracioni test: produzenje parkiranja koje je u toku. */
class ReservationExtendIntegrationTest extends ApiIntegrationTestSupport {

    private long startParking(TestUser driver, long reservationId) throws Exception {
        return json(postAs(driver, "/api/sessions/start", "{\"reservationId\":" + reservationId + "}")
                .andExpect(status().isCreated())).get("id").asLong();
    }

    private Instant endOf(TestUser driver, long reservationId) throws Exception {
        return Instant.parse(json(getAs(driver, "/api/reservations/" + reservationId)).get("endAt").asText());
    }

    private static String extendJson(Instant end) {
        return "{\"endAt\":\"" + end + "\"}";
    }

    @Test
    void produzenjeJeMogucoSamoDoSledeceRezervacije() throws Exception {
        TestLot lot = createLotWithSpot();
        TestUser driver = register();
        TestUser next = register();
        long id = reserve(driver, lot.spotId());
        String url = "/api/reservations/" + id + "/extend";
        Instant end = endOf(driver, id);

        // parkiranje jos nije pocelo
        postAs(driver, url, extendJson(end.plus(Duration.ofMinutes(30)))).andExpect(status().isConflict());
        startParking(driver, id);

        // sledeci vozac dolazi sat vremena posle kraja
        Instant nextStart = end.plus(Duration.ofHours(1));
        postAs(next, "/api/reservations", reservationJson(lot.spotId(), nextStart, nextStart.plus(Duration.ofHours(1))))
                .andExpect(status().isCreated());

        postAs(driver, url, extendJson(end.plus(Duration.ofHours(2)))).andExpect(status().isConflict());
        postAs(next, url, extendJson(nextStart)).andExpect(status().isForbidden());
        postAs(driver, url, "{}").andExpect(status().isBadRequest());

        // tacno do pocetka sledece rezervacije - dozvoljeno (interval je [start, end))
        postAs(driver, url, extendJson(nextStart))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.endAt").value(nextStart.toString()))
                .andExpect(jsonPath("$.status").value("AKTIVNA"));
    }

    @Test
    void zavrsenoParkiranjeKojeCekaPlacanjeNeMozeDaSeProduzi() throws Exception {
        TestLot lot = createLotWithSpot();
        TestUser driver = register();
        long id = reserve(driver, lot.spotId());
        Instant end = endOf(driver, id);
        long sessionId = startParking(driver, id);
        postAs(driver, "/api/sessions/" + sessionId + "/end", null).andExpect(status().isOk());

        postAs(driver, "/api/reservations/" + id + "/extend", extendJson(end.plus(Duration.ofMinutes(30))))
                .andExpect(status().isConflict());
    }

    @Test
    void produzenjeUTolerancijiSprecavaKaznuAPosleTolerancijeNijeMoguce() throws Exception {
        TestLot lot = createLotWithSpot();
        TestUser driver = register();
        long id = reserve(driver, lot.spotId());
        long sessionId = startParking(driver, id);
        String url = "/api/reservations/" + id + "/extend";
        Instant newEnd = Instant.now().plus(Duration.ofMinutes(30)).truncatedTo(ChronoUnit.SECONDS);

        moveEndToPast(id, 11);
        postAs(driver, url, extendJson(newEnd)).andExpect(status().isConflict());

        moveEndToPast(id, 5);
        postAs(driver, url, extendJson(newEnd)).andExpect(status().isOk());

        postAs(driver, "/api/sessions/" + sessionId + "/end", null).andExpect(status().isOk());
        getAs(driver, "/api/penalties/my").andExpect(jsonPath("$.length()").value(0));
    }

    private void moveEndToPast(long reservationId, int minutesAgo) {
        jdbc.update("update reservations set start_at = now() - interval '2 hours', "
                + "end_at = now() - make_interval(mins => ?) where reservation_id = ?", minutesAgo, reservationId);
    }
}
