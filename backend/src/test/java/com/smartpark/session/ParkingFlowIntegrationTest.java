package com.smartpark.session;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.smartpark.TestcontainersConfiguration;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.context.annotation.Import;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;

import java.time.Duration;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.UUID;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Integracioni test (spec. 8.3): tok pocetak, zavrsetak i placanje parkiranja,
 * ukljucujuci neuspesno placanje, ponovni pokusaj i obradu slucaja od strane operatera.
 */
@SpringBootTest
@AutoConfigureMockMvc
@Import(TestcontainersConfiguration.class)
@ActiveProfiles("test")
class ParkingFlowIntegrationTest {

    @Autowired MockMvc mvc;
    @Autowired ObjectMapper objectMapper;
    @Autowired JdbcTemplate jdbc;

    Long spotId;

    @BeforeEach
    void lokacijaSaMestomICenovnikom() {
        Long lotId = jdbc.queryForObject(
                "insert into parking_lots (name, address, capacity) values (?, ?, ?) returning lot_id",
                Long.class, "Test " + UUID.randomUUID(), "Bulevar 1", 5);
        spotId = jdbc.queryForObject(
                "insert into parking_spots (lot_id, spot_number) values (?, ?) returning spot_id",
                Long.class, lotId, "A1");
        jdbc.update("""
                insert into price_lists (lot_id, price_per_hour, min_charge, overstay_fine, no_show_fine, valid_from)
                values (?, 120.00, 50.00, 500.00, 300.00, now() - interval '1 day')
                """, lotId);
    }

    // ---------------------------------------------------------------- pomocne

    private String register() throws Exception {
        String email = "vozac-" + UUID.randomUUID() + "@example.com";
        String body = mvc.perform(post("/api/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {"name":"Test Vozac","email":"%s","password":"tajna1234"}
                                """.formatted(email)))
                .andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        return objectMapper.readTree(body).get("token").asText();
    }

    private void promoteToOperator(String token) throws Exception {
        long userId = json(mvc.perform(get("/api/me").header("Authorization", bearer(token)))).get("id").asLong();
        jdbc.update("update users set role_id = (select role_id from roles where role_name = 'OPERATER') "
                + "where user_id = ?", userId);
    }

    private long reserve(String token) throws Exception {
        Instant start = Instant.now().plus(Duration.ofMinutes(1)).truncatedTo(ChronoUnit.SECONDS);
        return json(mvc.perform(post("/api/reservations")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {"spotId":%d,"plateNumber":"NS-123-AB","startAt":"%s","endAt":"%s"}
                                """.formatted(spotId, start, start.plus(Duration.ofHours(2)))))
                .andExpect(status().isCreated()))
                .get("id").asLong();
    }

    private long startSession(String token, long reservationId) throws Exception {
        return json(mvc.perform(post("/api/sessions/start")
                        .header("Authorization", bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"reservationId\":" + reservationId + "}"))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.status").value("AKTIVNA")))
                .get("id").asLong();
    }

    private ResultActions pay(String token, long sessionId, boolean decline) throws Exception {
        return mvc.perform(post("/api/payments")
                .header("Authorization", bearer(token))
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"sessionId\":%d,\"simulateDecline\":%s}".formatted(sessionId, decline)));
    }

    private JsonNode json(ResultActions result) throws Exception {
        return objectMapper.readTree(result.andReturn().getResponse().getContentAsString());
    }

    private static String bearer(String token) {
        return "Bearer " + token;
    }

    // ---------------------------------------------------------------- testovi

    @Test
    void pocetakZavrsetakNeuspesnoIPonovljenoPlacanje() throws Exception {
        String driver = register();
        long reservationId = reserve(driver);
        long sessionId = startSession(driver, reservationId);

        // mesto je zauzeto dok parkiranje traje
        mvc.perform(get("/api/reservations/" + reservationId).header("Authorization", bearer(driver)))
                .andExpect(jsonPath("$.status").value("AKTIVNA"));

        // placanje pre zavrsetka i dvostruki start nisu dozvoljeni
        pay(driver, sessionId, false).andExpect(status().isConflict());
        mvc.perform(post("/api/sessions/start")
                        .header("Authorization", bearer(driver))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"reservationId\":" + reservationId + "}"))
                .andExpect(status().isConflict());

        // zavrsetak: kratko parkiranje -> minimalna naplata
        mvc.perform(post("/api/sessions/" + sessionId + "/end").header("Authorization", bearer(driver)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.amount").value(50.0))
                .andExpect(jsonPath("$.awaitingPayment").value(true));

        // odbijena kartica -> PLACANJE_NEUSPESNO
        pay(driver, sessionId, true)
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.status").value("NEUSPESNO"));
        mvc.perform(get("/api/sessions/" + sessionId).header("Authorization", bearer(driver)))
                .andExpect(jsonPath("$.status").value("PLACANJE_NEUSPESNO"));

        // ponovni pokusaj uspeva -> ZAVRSENA
        pay(driver, sessionId, false)
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.status").value("USPESNO"));
        mvc.perform(get("/api/sessions/" + sessionId).header("Authorization", bearer(driver)))
                .andExpect(jsonPath("$.status").value("ZAVRSENA"))
                .andExpect(jsonPath("$.awaitingPayment").value(false));
        mvc.perform(get("/api/reservations/" + reservationId).header("Authorization", bearer(driver)))
                .andExpect(jsonPath("$.status").value("ZAVRSENA"));

        // nedozvoljeni prelazi posle zavrsetka -> 409
        mvc.perform(post("/api/sessions/" + sessionId + "/end").header("Authorization", bearer(driver)))
                .andExpect(status().isConflict());
        pay(driver, sessionId, false).andExpect(status().isConflict());

        // istorija placanja: oba pokusaja
        mvc.perform(get("/api/payments/my").header("Authorization", bearer(driver)))
                .andExpect(jsonPath("$.length()").value(2));
    }

    @Test
    void drugiVozacNemaPristupTudjemParkiranju() throws Exception {
        String driver = register();
        String other = register();
        long sessionId = startSession(driver, reserve(driver));

        mvc.perform(get("/api/sessions/" + sessionId).header("Authorization", bearer(other)))
                .andExpect(status().isForbidden());
        mvc.perform(post("/api/sessions/" + sessionId + "/end").header("Authorization", bearer(other)))
                .andExpect(status().isForbidden());
    }

    @Test
    void operaterObradjujeNeuspesnoPlacanje() throws Exception {
        String driver = register();
        String operator = register();
        promoteToOperator(operator);

        long sessionId = startSession(driver, reserve(driver));
        mvc.perform(post("/api/sessions/" + sessionId + "/end").header("Authorization", bearer(driver)))
                .andExpect(status().isOk());
        pay(driver, sessionId, true).andExpect(jsonPath("$.status").value("NEUSPESNO"));

        // vozac ne sme da zatvori slucaj sam
        mvc.perform(post("/api/sessions/" + sessionId + "/resolve")
                        .header("Authorization", bearer(driver))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"note\":\"placeno\"}"))
                .andExpect(status().isForbidden());

        mvc.perform(get("/api/sessions?status=PLACANJE_NEUSPESNO").header("Authorization", bearer(operator)))
                .andExpect(status().isOk());

        mvc.perform(post("/api/sessions/" + sessionId + "/resolve")
                        .header("Authorization", bearer(operator))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"note\":\"Placeno gotovinom na kasi\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("ZAVRSENA"))
                .andExpect(jsonPath("$.resolutionNote").value("Placeno gotovinom na kasi"));
    }
}
