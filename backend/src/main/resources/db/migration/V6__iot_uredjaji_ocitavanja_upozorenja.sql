-- SmartPark F3 (IoT): uredjaji, ocitavanja i upozorenja (spec. odeljak 7)
--
-- Dve vrste uredjaja:
--   SENZOR_MESTA  - jedan po parking mestu, salje zauzeto/slobodno i heartbeat
--                   tema: smartpark/{lotId}/spots/{spotId}/occupancy
--   BROJAC        - na ulazu/izlazu lokacije, salje ENTRY ili EXIT
--                   tema: smartpark/{lotId}/counters/{counterId}/events
-- Svaka poruka nosi deviceId, ts, seq i sig (HMAC potpis, proverava se u fazi C).

-- ------------------------------------------------------------------ uredjaji

CREATE TABLE devices (
    device_id     BIGSERIAL PRIMARY KEY,
    -- oznaka koju uredjaj salje u polju deviceId (npr. "senzor-12", "brojac-1-ulaz")
    device_code   VARCHAR(64)  NOT NULL UNIQUE,
    type          VARCHAR(20)  NOT NULL CHECK (type IN ('SENZOR_MESTA', 'BROJAC')),
    lot_id        BIGINT       NOT NULL REFERENCES parking_lots (lot_id),
    -- samo za senzor: mesto koje prati (najvise jedan senzor po mestu)
    spot_id       BIGINT       UNIQUE REFERENCES parking_spots (spot_id),
    -- samo za brojac: {counterId} iz MQTT teme (npr. "ulaz-1")
    counter_code  VARCHAR(40),
    -- tajni kljuc za HMAC potpis; popunjava se u fazi C (bezbednost)
    hmac_key      VARCHAR(128),
    active        BOOLEAN      NOT NULL DEFAULT TRUE,
    -- poslednja poruka (ocitavanje ili heartbeat) - za pravilo "senzor cuti"
    last_seen_at  TIMESTAMPTZ,
    -- poslednji primljeni redni broj - za odbijanje ponovljenih poruka (faza C)
    last_seq      BIGINT,
    created_at    TIMESTAMPTZ  NOT NULL DEFAULT now(),
    CONSTRAINT chk_device_kind CHECK (
        (type = 'SENZOR_MESTA' AND spot_id IS NOT NULL AND counter_code IS NULL)
        OR (type = 'BROJAC' AND spot_id IS NULL AND counter_code IS NOT NULL)
    ),
    CONSTRAINT uq_counter_per_lot UNIQUE (lot_id, counter_code)
);

CREATE INDEX idx_devices_lot ON devices (lot_id);

-- ------------------------------------------------------------------ ocitavanja

CREATE TABLE sensor_readings (
    reading_id   BIGSERIAL PRIMARY KEY,
    device_id    BIGINT       NOT NULL REFERENCES devices (device_id),
    lot_id       BIGINT       NOT NULL REFERENCES parking_lots (lot_id),
    -- mesto (za senzor); NULL za dogadjaje brojaca
    spot_id      BIGINT       REFERENCES parking_spots (spot_id),
    kind         VARCHAR(20)  NOT NULL
                 CHECK (kind IN ('ZAUZETOST', 'HEARTBEAT', 'ULAZ', 'IZLAZ')),
    -- samo za ZAUZETOST: TRUE zauzeto, FALSE slobodno
    occupied     BOOLEAN,
    seq          BIGINT       NOT NULL,
    -- vreme koje je poslao uredjaj (polje ts) i vreme prijema na serveru
    device_ts    TIMESTAMPTZ  NOT NULL,
    received_at  TIMESTAMPTZ  NOT NULL DEFAULT now(),
    CONSTRAINT chk_reading_occupied CHECK ((kind = 'ZAUZETOST') = (occupied IS NOT NULL))
);

-- istorija ocitavanja po mestu (operater) i dogadjaji po lokaciji (brojac, izvestaji)
CREATE INDEX idx_readings_spot_time ON sensor_readings (spot_id, received_at DESC);
CREATE INDEX idx_readings_lot_time  ON sensor_readings (lot_id, received_at DESC);
CREATE INDEX idx_readings_device    ON sensor_readings (device_id, received_at DESC);

-- ------------------------------------------------------------------ upozorenja

CREATE TABLE alerts (
    alert_id         BIGSERIAL PRIMARY KEY,
    type             VARCHAR(40)  NOT NULL
                     CHECK (type IN ('ZAUZETO_BEZ_REZERVACIJE', 'SENZOR_CUTI', 'TREPERENJE',
                                     'NESLAGANJE_BROJACA', 'LAZNA_PORUKA')),
    lot_id           BIGINT       NOT NULL REFERENCES parking_lots (lot_id),
    spot_id          BIGINT       REFERENCES parking_spots (spot_id),
    device_id        BIGINT       REFERENCES devices (device_id),
    message          VARCHAR(500) NOT NULL,
    status           VARCHAR(20)  NOT NULL DEFAULT 'OTVORENO'
                     CHECK (status IN ('OTVORENO', 'POTVRDJENO', 'ZATVORENO')),
    created_at       TIMESTAMPTZ  NOT NULL DEFAULT now(),
    -- operater potvrdjuje da je video upozorenje, pa ga zatvara uz napomenu
    acknowledged_by  BIGINT       REFERENCES users (user_id) ON DELETE SET NULL,
    acknowledged_at  TIMESTAMPTZ,
    closed_by        BIGINT       REFERENCES users (user_id) ON DELETE SET NULL,
    closed_at        TIMESTAMPTZ,
    resolution_note  VARCHAR(500)
);

CREATE INDEX idx_alerts_status ON alerts (status, created_at DESC);
CREATE INDEX idx_alerts_spot   ON alerts (spot_id, type, status);

-- ------------------------------------------------------------------ pocetni uredjaji

-- Senzor na svakom postojecem mestu: deviceId = "senzor-{spotId}"
INSERT INTO devices (device_code, type, lot_id, spot_id)
SELECT 'senzor-' || s.spot_id, 'SENZOR_MESTA', s.lot_id, s.spot_id
FROM parking_spots s
ORDER BY s.spot_id;

-- Jedan brojac (ulaz/izlaz) po lokaciji: deviceId = "brojac-{lotId}", counterId = "ulaz-1"
INSERT INTO devices (device_code, type, lot_id, counter_code)
SELECT 'brojac-' || l.lot_id, 'BROJAC', l.lot_id, 'ulaz-1'
FROM parking_lots l
ORDER BY l.lot_id;
