package com.smartpark.iot;

import com.fasterxml.jackson.databind.JsonNode;
import com.smartpark.ApiIntegrationTestSupport;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

import java.time.Instant;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** Pravila za anomalije i put upozorenja: OTVORENO -> POTVRDJENO -> ZATVORENO. */
class AlertsIntegrationTest extends ApiIntegrationTestSupport {

    @Autowired private SensorReadingService readingService;
    @Autowired private CounterService counterService;
    @Autowired private AnomalyService anomalyService;

    private long seq;

    @Test
    void senzorKojiTreperiPraviJednoUpozorenje() {
        TestLot lot = createLotWithDevices();
        for (int i = 0; i < 5; i++) {
            occupancy(lot, i % 2 == 0);
        }
        assertThat(alerts(lot, "TREPERENJE")).isEmpty();
        for (int i = 5; i < 12; i++) {
            occupancy(lot, i % 2 == 0);
        }
        assertThat(alerts(lot, "TREPERENJE")).hasSize(1);
    }

    @Test
    void ponovljenaIstaPorukaNijeTreperenje() {
        TestLot lot = createLotWithDevices();
        for (int i = 0; i < 10; i++) {
            occupancy(lot, true);
        }
        assertThat(alerts(lot, "TREPERENJE")).isEmpty();
    }

    @Test
    void senzorKojiCutiDokOstaliRade() {
        TestLot lot = createLotWithDevices();
        counter(lot, "HEARTBEAT");
        Instant now = Instant.now();

        // brojac radi tek od malopre, pa senzor jos ima vremena da se javi
        anomalyService.checkSilence(now);
        assertThat(alerts(lot, "SENZOR_CUTI")).isEmpty();

        jdbc.update("update devices set heartbeat_since = now() - interval '4 minutes' "
                + "where lot_id = ? and type = 'BROJAC'", lot.lotId());
        anomalyService.checkSilence(now);
        anomalyService.checkSilence(now);
        assertThat(alerts(lot, "SENZOR_CUTI")).singleElement().asString().contains("Senzor mesta A1");
    }

    @Test
    void kadCuteSviJednoUpozorenjeZaLokaciju() {
        TestLot lot = createLotWithDevices();
        counter(lot, "HEARTBEAT");
        heartbeat(lot);

        Instant later = Instant.now().plusSeconds(240);
        anomalyService.checkSilence(later);
        anomalyService.checkSilence(later);
        assertThat(alerts(lot, "SENZOR_CUTI")).singleElement().asString().contains("nijedan uredjaj");
    }

    @Test
    void neslaganjeBrojacaSeZatvaraIBrojacKreceOdSenzora() throws Exception {
        TestLot lot = createLotWithDevices();
        counter(lot, "HEARTBEAT");
        counter(lot, "ENTRY");

        anomalyService.checkCounters(Instant.now()); // vozilo mozda jos vozi do mesta
        assertThat(alerts(lot, "NESLAGANJE_BROJACA")).isEmpty();
        occupancy(lot, true);
        anomalyService.checkCounters(Instant.now().plusSeconds(10));
        assertThat(alerts(lot, "NESLAGANJE_BROJACA")).isEmpty();

        counter(lot, "ENTRY"); // vozilo koje nijedan senzor ne vidi
        anomalyService.checkCounters(Instant.now().plusSeconds(10));
        assertThat(alerts(lot, "NESLAGANJE_BROJACA")).hasSize(1);

        TestUser operator = registerAs("OPERATER");
        long id = alertId(operator, lot, "NESLAGANJE_BROJACA");
        postAs(operator, "/api/alerts/" + id + "/acknowledge", null).andExpect(status().isOk());
        postAs(operator, "/api/alerts/" + id + "/close", "{\"note\":\"Provereno\"}").andExpect(status().isOk());
        getAs(operator, "/api/lots/" + lot.lotId() + "/vehicles").andExpect(jsonPath("$.vehicles").value(1));

        anomalyService.checkCounters(Instant.now().plusSeconds(10));
        assertThat(alerts(lot, "NESLAGANJE_BROJACA")).hasSize(1);
    }

    @Test
    void operaterPotvrdjujePaZatvaraUzNapomenu() throws Exception {
        TestLot lot = createLotWithDevices();
        occupancy(lot, true);
        TestUser operator = registerAs("OPERATER");
        String url = "/api/alerts/" + alertId(operator, lot, "ZAUZETO_BEZ_REZERVACIJE");

        postAs(operator, url + "/close", "{\"note\":\"Prerano\"}").andExpect(status().isConflict());
        postAs(operator, url + "/acknowledge", null)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("POTVRDJENO"))
                .andExpect(jsonPath("$.spotNumber").value("A1"));
        postAs(operator, url + "/acknowledge", null).andExpect(status().isConflict());
        postAs(operator, url + "/close", "{\"note\":\" \"}").andExpect(status().isBadRequest());
        postAs(operator, url + "/close", "{\"note\":\"Vozilo uklonjeno\"}")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("ZATVORENO"))
                .andExpect(jsonPath("$.resolutionNote").value("Vozilo uklonjeno"));
    }

    @Test
    void neispravniZahteviSeOdbijaju() throws Exception {
        TestUser operator = registerAs("OPERATER");
        getAs(null, "/api/alerts").andExpect(status().isUnauthorized());
        getAs(register(), "/api/alerts").andExpect(status().isForbidden());
        getAs(operator, "/api/alerts?status=NEPOSTOJI").andExpect(status().isBadRequest());
        postAs(operator, "/api/alerts/999999999/acknowledge", null).andExpect(status().isNotFound());
    }

    private TestLot createLotWithDevices() {
        TestLot lot = createLotWithSpot();
        jdbc.update("insert into devices (device_code, type, lot_id, spot_id) values (?, 'SENZOR_MESTA', ?, ?)",
                "senzor-" + lot.spotId(), lot.lotId(), lot.spotId());
        jdbc.update("insert into devices (device_code, type, lot_id, counter_code) values (?, 'BROJAC', ?, 'ulaz-1')",
                "brojac-" + lot.lotId(), lot.lotId());
        return lot;
    }

    private void occupancy(TestLot lot, boolean occupied) {
        sensor(lot, "OCCUPANCY", occupied);
    }

    private void heartbeat(TestLot lot) {
        sensor(lot, "HEARTBEAT", null);
    }

    private void sensor(TestLot lot, String type, Boolean occupied) {
        readingService.handleOccupancy(lot.lotId(), lot.spotId(), new OccupancyMessage(
                "senzor-" + lot.spotId(), type, occupied, System.currentTimeMillis(), ++seq, ""));
    }

    private void counter(TestLot lot, String type) {
        counterService.handleEvent(lot.lotId(), "ulaz-1",
                new CounterMessage("brojac-" + lot.lotId(), type, System.currentTimeMillis(), ++seq, ""));
    }

    private List<String> alerts(TestLot lot, String type) {
        return jdbc.queryForList("select message from alerts where lot_id = ? and type = ?",
                String.class, lot.lotId(), type);
    }

    private long alertId(TestUser operator, TestLot lot, String type) throws Exception {
        for (JsonNode a : json(getAs(operator, "/api/alerts?status=OTVORENO").andExpect(status().isOk()))) {
            if (a.get("lotId").asLong() == lot.lotId() && a.get("type").asText().equals(type)) {
                return a.get("id").asLong();
            }
        }
        throw new AssertionError("Nema upozorenja " + type);
    }
}
