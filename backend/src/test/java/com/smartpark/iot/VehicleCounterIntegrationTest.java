package com.smartpark.iot;

import com.smartpark.ApiIntegrationTestSupport;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** Brojac na ulazu/izlazu: broj vozila, odbijanje pogresnih poruka i uredjaji za nova mesta. */
class VehicleCounterIntegrationTest extends ApiIntegrationTestSupport {

    @Autowired private CounterService counterService;
    @Autowired private SensorReadingService readingService;

    private long seq;

    @Test
    void ulazIIzlazMenjajuBrojVozila() throws Exception {
        TestLot lot = createLotWithDevices();
        send(lot, "ENTRY");
        send(lot, "ENTRY");
        send(lot, "HEARTBEAT");
        assertVehicles(lot, 2);

        send(lot, "EXIT");
        assertVehicles(lot, 1);

        send(lot, "EXIT");
        send(lot, "EXIT"); // ne ide ispod nule
        assertVehicles(lot, 0);
    }

    @Test
    void poslePrekidaSeKreceOdZauzetihMesta() throws Exception {
        TestLot lot = createLotWithDevices();
        readingService.handleOccupancy(lot.lotId(), lot.spotId(), new OccupancyMessage(
                "senzor-" + lot.spotId(), "OCCUPANCY", true, System.currentTimeMillis(), ++seq, ""));
        send(lot, "HEARTBEAT");
        assertVehicles(lot, 1);

        jdbc.update("update devices set vehicle_count = 9, last_seen_at = now() - interval '10 minutes' "
                + "where lot_id = ? and type = 'BROJAC'", lot.lotId());
        send(lot, "ENTRY");
        assertVehicles(lot, 2);
    }

    @Test
    void porukaDrugogUredjajaSeOdbija() {
        TestLot lot = createLotWithDevices();
        TestLot other = createLotWithDevices();
        String code = "brojac-" + lot.lotId();

        assertThatThrownBy(() -> counterService.handleEvent(other.lotId(), "ulaz-1", message(code, "ENTRY")))
                .isInstanceOf(IotMessageRejectedException.class);
        assertThatThrownBy(() -> counterService.handleEvent(lot.lotId(), "ulaz-1", message(code, "SKOK")))
                .isInstanceOf(IotMessageRejectedException.class);
        assertThatThrownBy(() -> counterService.handleEvent(lot.lotId(), "ulaz-1",
                message("senzor-" + lot.spotId(), "ENTRY")))
                .isInstanceOf(IotMessageRejectedException.class);
    }

    @Test
    void novaLokacijaIMestaDobijajuUredjaje() throws Exception {
        TestUser admin = registerAs("ADMINISTRATOR");
        long lotId = json(postAs(admin, "/api/lots",
                "{\"name\":\"Nova lokacija\",\"address\":\"Ulica 1\",\"capacity\":10}")
                .andExpect(status().isCreated())).get("id").asLong();
        postAs(admin, "/api/lots/" + lotId + "/spots", "{\"spotNumber\":\"A1\"}").andExpect(status().isCreated());
        postAs(admin, "/api/lots/" + lotId + "/spots/bulk", "{\"prefix\":\"B\",\"count\":3}")
                .andExpect(status().isCreated());

        assertThat(countDevices(lotId, "BROJAC")).isEqualTo(1);
        assertThat(countDevices(lotId, "SENZOR_MESTA")).isEqualTo(4);
    }

    @Test
    void brojVozilaVideSamoOperaterIAdministrator() throws Exception {
        TestLot lot = createLotWithDevices();
        getAs(register(), "/api/lots/" + lot.lotId() + "/vehicles").andExpect(status().isForbidden());
        getAs(registerAs("OPERATER"), "/api/lots/999999999/vehicles").andExpect(status().isNotFound());
    }

    private TestLot createLotWithDevices() {
        TestLot lot = createLotWithSpot();
        jdbc.update("insert into devices (device_code, type, lot_id, spot_id) values (?, 'SENZOR_MESTA', ?, ?)",
                "senzor-" + lot.spotId(), lot.lotId(), lot.spotId());
        jdbc.update("insert into devices (device_code, type, lot_id, counter_code) values (?, 'BROJAC', ?, 'ulaz-1')",
                "brojac-" + lot.lotId(), lot.lotId());
        return lot;
    }

    private void send(TestLot lot, String type) {
        counterService.handleEvent(lot.lotId(), "ulaz-1", message("brojac-" + lot.lotId(), type));
    }

    private CounterMessage message(String code, String type) {
        return new CounterMessage(code, type, System.currentTimeMillis(), ++seq, "");
    }

    private void assertVehicles(TestLot lot, int expected) throws Exception {
        getAs(registerAs("OPERATER"), "/api/lots/" + lot.lotId() + "/vehicles")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.vehicles").value(expected));
    }

    private int countDevices(long lotId, String type) {
        return jdbc.queryForObject("select count(*) from devices where lot_id = ? and type = ?",
                Integer.class, lotId, type);
    }
}
