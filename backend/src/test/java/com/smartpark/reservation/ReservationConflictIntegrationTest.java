package com.smartpark.reservation;

import com.smartpark.ApiIntegrationTestSupport;
import org.junit.jupiter.api.Test;

import java.time.Duration;
import java.time.Instant;
import java.time.temporal.ChronoUnit;

import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** Integracioni test (spec. 8.3): rezervacija i konflikt pri dvostrukoj rezervaciji (FR-09, 409). */
class ReservationConflictIntegrationTest extends ApiIntegrationTestSupport {

    @Test
    void preklapanjeIstogMestaVraca409() throws Exception {
        TestLot lot = createLotWithSpot();
        TestUser first = register();
        TestUser second = register();
        Instant start = Instant.now().plus(Duration.ofHours(2)).truncatedTo(ChronoUnit.SECONDS);

        postAs(first, "/api/reservations", reservationJson(lot.spotId(), start, start.plus(Duration.ofHours(2))))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.status").value("POTVRDJENA"));

        // delimicno preklapanje
        postAs(second, "/api/reservations", reservationJson(lot.spotId(),
                start.plus(Duration.ofHours(1)), start.plus(Duration.ofHours(3))))
                .andExpect(status().isConflict());

        // odmah posle kraja prve - dozvoljeno (interval je [start, end))
        postAs(second, "/api/reservations", reservationJson(lot.spotId(),
                start.plus(Duration.ofHours(2)), start.plus(Duration.ofHours(3))))
                .andExpect(status().isCreated());
    }

    @Test
    void otkazanaRezervacijaOslobadjaTermin() throws Exception {
        TestLot lot = createLotWithSpot();
        TestUser first = register();
        TestUser second = register();
        Instant start = Instant.now().plus(Duration.ofHours(2)).truncatedTo(ChronoUnit.SECONDS);
        String body = reservationJson(lot.spotId(), start, start.plus(Duration.ofHours(1)));

        long id = json(postAs(first, "/api/reservations", body).andExpect(status().isCreated())).get("id").asLong();
        postAs(second, "/api/reservations", body).andExpect(status().isConflict());

        postAs(first, "/api/reservations/" + id + "/cancel", null).andExpect(status().isOk());
        postAs(second, "/api/reservations", body).andExpect(status().isCreated());

        // ponovno otkazivanje je nedozvoljen prelaz
        postAs(first, "/api/reservations/" + id + "/cancel", null).andExpect(status().isConflict());
    }
}
