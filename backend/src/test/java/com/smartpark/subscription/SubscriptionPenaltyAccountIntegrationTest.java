package com.smartpark.subscription;

import com.smartpark.ApiIntegrationTestSupport;
import com.smartpark.reservation.ReservationService;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Integracioni test za pretplate (FR-20 do FR-22), kazne (FR-23, FR-24),
 * istoriju (FR-19) i brisanje naloga sa anonimizacijom (FR-04, spec. 8.2).
 */
class SubscriptionPenaltyAccountIntegrationTest extends ApiIntegrationTestSupport {

    @Autowired ReservationService reservationService;

    @Test
    void pretplataPokrivaParkiranje() throws Exception {
        TestLot lot = createLotWithSpot();
        TestUser admin = registerAs("ADMINISTRATOR");
        TestUser driver = register();

        long planId = json(postAs(admin, "/api/subscription-plans", """
                        {"lotId":%d,"name":"Mesecna","durationDays":30,"price":4500.00}
                        """.formatted(lot.lotId()))
                .andExpect(status().isCreated()))
                .get("id").asLong();

        getAs(driver, "/api/subscription-plans?lotId=" + lot.lotId())
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.length()").value(1));

        // odbijena kartica -> 402, nista se ne pravi
        postAs(driver, "/api/subscriptions", "{\"planId\":%d,\"simulateDecline\":true}".formatted(planId))
                .andExpect(status().isPaymentRequired());

        postAs(driver, "/api/subscriptions", "{\"planId\":%d}".formatted(planId))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.status").value("AKTIVNA"));
        postAs(driver, "/api/subscriptions", "{\"planId\":%d}".formatted(planId))
                .andExpect(status().isConflict());

        // parkiranje na lokaciji sa pretplatom: iznos 0 i odmah ZAVRSENA
        long reservationId = reserve(driver, lot.spotId());
        long sessionId = json(postAs(driver, "/api/sessions/start", "{\"reservationId\":" + reservationId + "}")
                .andExpect(status().isCreated())).get("id").asLong();
        postAs(driver, "/api/sessions/" + sessionId + "/end", null)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.amount").value(0.0))
                .andExpect(jsonPath("$.status").value("ZAVRSENA"))
                .andExpect(jsonPath("$.coveredBySubscriptionId").isNumber());

        // istorija: 1 parkiranje, 2 placanja (pretplata + parkiranje od 0), 1 pretplata
        getAs(driver, "/api/me/history")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.sessions.length()").value(1))
                .andExpect(jsonPath("$.payments.length()").value(2))
                .andExpect(jsonPath("$.subscriptions.length()").value(1))
                .andExpect(jsonPath("$.penalties.length()").value(0));
    }

    @Test
    void neiskoriscenaRezervacijaKaznaPonistavanjeIBrisanjeNaloga() throws Exception {
        TestLot lot = createLotWithSpot();
        TestUser driver = register();
        TestUser operator = registerAs("OPERATER");

        // rezervacija koja je pocela pre sat vremena, a vozac nije stigao
        Long reservationId = jdbc.queryForObject("""
                insert into reservations (user_id, spot_id, plate_number, start_at, end_at, status)
                values (?, ?, 'NS123AB', now() - interval '1 hour', now() + interval '1 hour', 'POTVRDJENA')
                returning reservation_id
                """, Long.class, driver.id(), lot.spotId());
        reservationService.expireOverdue();

        long penaltyId = json(getAs(driver, "/api/penalties/my")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$[0].type").value("NEISKORISCENA_REZERVACIJA"))
                .andExpect(jsonPath("$[0].amount").value(300.0))
                .andExpect(jsonPath("$[0].status").value("NEPLACENA")))
                .get(0).get("id").asLong();

        // nalog sa neplacenom kaznom ne moze da se obrise
        String deleteBody = "{\"password\":\"%s\"}".formatted(PASSWORD);
        perform(driver, delete("/api/me"), deleteBody).andExpect(status().isConflict());

        // odbijeno placanje kazne ostavlja kaznu neplacenom
        postAs(driver, "/api/payments", "{\"penaltyId\":%d,\"simulateDecline\":true}".formatted(penaltyId))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.status").value("NEUSPESNO"));

        // vozac ne ponistava sam; operater ponistava uz obrazlozenje
        postAs(driver, "/api/penalties/" + penaltyId + "/void", "{\"reason\":\"x\"}")
                .andExpect(status().isForbidden());
        postAs(operator, "/api/penalties/" + penaltyId + "/void", "{\"reason\":\"Kvar ulazne rampe\"}")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("PONISTENA"));
        postAs(driver, "/api/payments", "{\"penaltyId\":%d}".formatted(penaltyId))
                .andExpect(status().isConflict());

        // pogresna lozinka, pa uspesno brisanje
        perform(driver, delete("/api/me"), "{\"password\":\"pogresna123\"}").andExpect(status().isBadRequest());
        perform(driver, delete("/api/me"), deleteBody).andExpect(status().isNoContent());

        // licni podaci su obrisani, oznaka anonimizovana, iznos kazne ostaje za izvestaje
        mvc.perform(post("/api/auth/login")
                        .contentType("application/json")
                        .content("{\"email\":\"%s\",\"password\":\"%s\"}".formatted(driver.email(), PASSWORD)))
                .andExpect(status().isUnauthorized());
        Map<String, Object> row = jdbc.queryForMap(
                "select user_id, plate_number from reservations where reservation_id = ?", reservationId);
        assertThat(row.get("user_id")).isNull();
        assertThat(row.get("plate_number")).isEqualTo("OBRISANO");
        assertThat(jdbc.queryForObject("select count(*) from penalties where penalty_id = ?",
                Integer.class, penaltyId)).isEqualTo(1);
    }

    @Test
    void vozacMenjaImeILozinku() throws Exception {
        TestUser driver = register();

        perform(driver, put("/api/me"),
                "{\"name\":\"Novo Ime\",\"currentPassword\":\"pogresna123\",\"newPassword\":\"novaTajna99\"}")
                .andExpect(status().isBadRequest());

        perform(driver, put("/api/me"),
                "{\"name\":\"Novo Ime\",\"currentPassword\":\"%s\",\"newPassword\":\"novaTajna99\"}".formatted(PASSWORD))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.name").value("Novo Ime"));

        mvc.perform(post("/api/auth/login")
                        .contentType("application/json")
                        .content("{\"email\":\"%s\",\"password\":\"novaTajna99\"}".formatted(driver.email())))
                .andExpect(status().isOk());
    }
}
