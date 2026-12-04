package com.smartpark;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.context.annotation.Import;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

import java.time.Duration;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.UUID;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Zajednicka osnova za integracione testove API-ja (spec. 8.3): cela aplikacija nad PostgreSQL-om
 * u Docker-u. Lokacije, mesta i cenovnici se upisuju direktno u bazu, a korisnici kroz API.
 */
@SpringBootTest
@AutoConfigureMockMvc
@Import(TestcontainersConfiguration.class)
@ActiveProfiles("test")
public abstract class ApiIntegrationTestSupport {

    protected static final String PASSWORD = "tajna1234";

    @Autowired protected MockMvc mvc;
    @Autowired protected ObjectMapper objectMapper;
    @Autowired protected JdbcTemplate jdbc;

    /** Prijavljen korisnik: token, ID i e-mail. */
    protected record TestUser(String token, long id, String email) {
        public String bearer() {
            return "Bearer " + token;
        }
    }

    /** Lokacija sa jednim mestom i cenovnikom: 120/h, minimum 50, prekoracenje 500, neiskoriscena 300. */
    protected record TestLot(long lotId, long spotId) {
    }

    protected TestLot createLotWithSpot() {
        Long lotId = jdbc.queryForObject(
                "insert into parking_lots (name, address, capacity) values (?, ?, ?) returning lot_id",
                Long.class, "Test " + UUID.randomUUID(), "Bulevar 1", 5);
        Long spotId = jdbc.queryForObject(
                "insert into parking_spots (lot_id, spot_number) values (?, ?) returning spot_id",
                Long.class, lotId, "A1");
        jdbc.update("""
                insert into price_lists (lot_id, price_per_hour, min_charge, overstay_fine, no_show_fine, valid_from)
                values (?, 120.00, 50.00, 500.00, 300.00, now() - interval '1 day')
                """, lotId);
        return new TestLot(lotId, spotId);
    }

    protected TestUser register() throws Exception {
        String email = "korisnik-" + UUID.randomUUID() + "@example.com";
        JsonNode body = json(mvc.perform(post("/api/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {"name":"Test Korisnik","email":"%s","password":"%s"}
                                """.formatted(email, PASSWORD)))
                .andExpect(status().isCreated()));
        return new TestUser(body.get("token").asText(), body.get("user").get("id").asLong(), email);
    }

    /** Uloga se menja direktno u bazi; vazi odmah jer JWT filter ucitava korisnika pri svakom zahtevu. */
    protected TestUser registerAs(String role) throws Exception {
        TestUser user = register();
        jdbc.update("update users set role_id = (select role_id from roles where role_name = ?) where user_id = ?",
                role, user.id());
        return user;
    }

    /** Rezervacija koja pocinje za minut i traje 2 sata. */
    protected long reserve(TestUser driver, long spotId) throws Exception {
        Instant start = Instant.now().plus(Duration.ofMinutes(1)).truncatedTo(ChronoUnit.SECONDS);
        return json(mvc.perform(post("/api/reservations")
                        .header("Authorization", driver.bearer())
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(reservationJson(spotId, start, start.plus(Duration.ofHours(2)))))
                .andExpect(status().isCreated()))
                .get("id").asLong();
    }

    protected static String reservationJson(long spotId, Instant start, Instant end) {
        return """
                {"spotId":%d,"plateNumber":"NS-123-AB","startAt":"%s","endAt":"%s"}
                """.formatted(spotId, start, end);
    }

    protected ResultActions perform(TestUser user, MockHttpServletRequestBuilder request, String jsonBody)
            throws Exception {
        if (user != null) {
            request.header("Authorization", user.bearer());
        }
        if (jsonBody != null) {
            request.contentType(MediaType.APPLICATION_JSON).content(jsonBody);
        }
        return mvc.perform(request);
    }

    protected ResultActions getAs(TestUser user, String url) throws Exception {
        return perform(user, get(url), null);
    }

    protected ResultActions postAs(TestUser user, String url, String jsonBody) throws Exception {
        return perform(user, post(url), jsonBody);
    }

    protected JsonNode json(ResultActions result) throws Exception {
        return objectMapper.readTree(result.andReturn().getResponse().getContentAsString());
    }
}
