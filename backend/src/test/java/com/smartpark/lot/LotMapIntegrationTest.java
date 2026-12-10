package com.smartpark.lot;

import com.fasterxml.jackson.databind.JsonNode;
import com.smartpark.ApiIntegrationTestSupport;
import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** Integracioni test: koordinate lokacija i cena po satu za prikaz parkinga na mapi. */
class LotMapIntegrationTest extends ApiIntegrationTestSupport {

    @Test
    void administratorOznacavaLokacijuNaMapiAVozacJeVidiSaCenom() throws Exception {
        TestUser admin = registerAs("ADMINISTRATOR");
        TestUser driver = register();

        JsonNode created = json(postAs(admin, "/api/lots", """
                {"name":"Mapa centar","address":"Kralja Petra I 1","capacity":10,
                 "latitude":44.0128,"longitude":20.9114}
                """)
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.latitude").value(44.0128))
                .andExpect(jsonPath("$.longitude").value(20.9114))
                .andExpect(jsonPath("$.pricePerHour").doesNotExist()));
        long lotId = created.get("id").asLong();

        jdbc.update("""
                insert into price_lists (lot_id, price_per_hour, min_charge, overstay_fine, no_show_fine, valid_from)
                values (?, 80.00, 40.00, 500.00, 300.00, now() - interval '2 day'),
                       (?, 100.00, 50.00, 500.00, 300.00, now() - interval '1 day'),
                       (?, 999.00, 50.00, 500.00, 300.00, now() + interval '5 day')
                """, lotId, lotId, lotId);

        // spisak za mapu: vazeca cena (ne buduca, ne stara)
        JsonNode lot = findLot(json(getAs(driver, "/api/lots").andExpect(status().isOk())), lotId);
        assertThat(lot.get("latitude").asDouble()).isEqualTo(44.0128);
        assertThat(lot.get("longitude").asDouble()).isEqualTo(20.9114);
        assertThat(lot.get("pricePerHour").decimalValue()).isEqualByComparingTo("100.00");

        getAs(driver, "/api/lots/" + lotId)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.pricePerHour").value(100.0));

        // pomeranje pina
        perform(admin, put("/api/lots/" + lotId), """
                {"name":"Mapa centar","address":"Kralja Petra I 1","capacity":10,
                 "latitude":44.0200,"longitude":20.9200}
                """)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.latitude").value(44.02))
                .andExpect(jsonPath("$.longitude").value(20.92));

        // izmena bez koordinata (stari klijent) ne brise postojecu lokaciju na mapi
        perform(admin, put("/api/lots/" + lotId), """
                {"name":"Mapa centar 2","address":"Kralja Petra I 1","capacity":10}
                """)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.latitude").value(44.02));
    }

    @Test
    void neispravneKoordinateSeOdbijaju() throws Exception {
        TestUser admin = registerAs("ADMINISTRATOR");

        postAs(admin, "/api/lots", """
                {"name":"Losa","address":"Ulica 1","capacity":5,"latitude":95.0,"longitude":20.9}
                """).andExpect(status().isBadRequest());
        postAs(admin, "/api/lots", """
                {"name":"Losa","address":"Ulica 1","capacity":5,"latitude":44.0}
                """).andExpect(status().isBadRequest());
    }

    @Test
    void lokacijaBezKoordinataIDaljeRadi() throws Exception {
        TestUser admin = registerAs("ADMINISTRATOR");

        postAs(admin, "/api/lots", """
                {"name":"Bez mape","address":"Ulica 2","capacity":5}
                """)
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.latitude").doesNotExist())
                .andExpect(jsonPath("$.longitude").doesNotExist());
    }

    private static JsonNode findLot(JsonNode lots, long lotId) {
        for (JsonNode l : lots) {
            if (l.get("id").asLong() == lotId) {
                return l;
            }
        }
        throw new AssertionError("Lokacija " + lotId + " nije u spisku");
    }
}
