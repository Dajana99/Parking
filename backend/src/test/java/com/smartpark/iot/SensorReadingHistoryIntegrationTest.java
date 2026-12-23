package com.smartpark.iot;

import com.smartpark.ApiIntegrationTestSupport;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

import static org.hamcrest.Matchers.hasSize;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** Istorija ocitavanja po mestu: redosled, bez heartbeat-a, i ko sme da je vidi. */
class SensorReadingHistoryIntegrationTest extends ApiIntegrationTestSupport {

    @Autowired private SensorReadingService readingService;

    @Test
    void operaterVidiPromeneNajnovijePrvoBezHeartbeata() throws Exception {
        TestLot lot = createLotWithSpot();
        send(lot, "OCCUPANCY", true, 1);
        send(lot, "HEARTBEAT", null, 2);
        send(lot, "OCCUPANCY", false, 3);
        TestUser operator = registerAs("OPERATER");
        String url = "/api/spots/" + lot.spotId() + "/readings";

        getAs(operator, url)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$", hasSize(2)))
                .andExpect(jsonPath("$[0].occupied").value(false))
                .andExpect(jsonPath("$[1].occupied").value(true));
        getAs(operator, url + "?limit=1").andExpect(jsonPath("$", hasSize(1)));
    }

    @Test
    void neispravniZahteviSeOdbijaju() throws Exception {
        TestLot lot = createLotWithSpot();
        TestUser operator = registerAs("OPERATER");
        String url = "/api/spots/" + lot.spotId() + "/readings";

        getAs(register(), url).andExpect(status().isForbidden());
        getAs(null, url).andExpect(status().isUnauthorized());
        getAs(operator, "/api/spots/999999999/readings").andExpect(status().isNotFound());
        getAs(operator, url + "?limit=0").andExpect(status().isBadRequest());
        getAs(operator, url + "?limit=201").andExpect(status().isBadRequest());
    }

    private void send(TestLot lot, String type, Boolean occupied, long seq) {
        String code = "test-senzor-" + lot.spotId();
        jdbc.update("""
                insert into devices (device_code, type, lot_id, spot_id) values (?, 'SENZOR_MESTA', ?, ?)
                on conflict (device_code) do nothing
                """, code, lot.lotId(), lot.spotId());
        readingService.handleOccupancy(lot.lotId(), lot.spotId(),
                new OccupancyMessage(code, type, occupied, System.currentTimeMillis(), seq, ""));
    }
}
