-- Brojac vozila (F3): broj vozila po lokaciji i uredjaji za mesta dodata posle V6

-- samo za brojac: koliko je vozila trenutno na lokaciji (ulazi - izlazi)
ALTER TABLE devices ADD COLUMN vehicle_count INTEGER NOT NULL DEFAULT 0 CHECK (vehicle_count >= 0);

-- samo za senzor: poslednje javljeno stanje; NULL dok se senzor ne javi
ALTER TABLE devices ADD COLUMN last_occupied BOOLEAN;

UPDATE devices d
SET last_occupied = (SELECT r.occupied FROM sensor_readings r
                     WHERE r.device_id = d.device_id AND r.kind = 'ZAUZETOST'
                     ORDER BY r.received_at DESC, r.reading_id DESC LIMIT 1)
WHERE d.type = 'SENZOR_MESTA';

-- V6 je napravila uredjaje samo za tada postojeca mesta i lokacije
INSERT INTO devices (device_code, type, lot_id, spot_id)
SELECT 'senzor-' || s.spot_id, 'SENZOR_MESTA', s.lot_id, s.spot_id
FROM parking_spots s
WHERE NOT EXISTS (SELECT 1 FROM devices d WHERE d.spot_id = s.spot_id);

INSERT INTO devices (device_code, type, lot_id, counter_code)
SELECT 'brojac-' || l.lot_id, 'BROJAC', l.lot_id, 'ulaz-1'
FROM parking_lots l
WHERE NOT EXISTS (SELECT 1 FROM devices d WHERE d.lot_id = l.lot_id AND d.type = 'BROJAC');
