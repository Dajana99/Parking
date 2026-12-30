-- Pravila za anomalije (F3): pracenje heartbeat poruka po uredjaju

-- poslednji heartbeat i od kada stize bez prekida
ALTER TABLE devices ADD COLUMN last_heartbeat_at TIMESTAMPTZ;
ALTER TABLE devices ADD COLUMN heartbeat_since   TIMESTAMPTZ;

-- pravila trazena po uredjaju
CREATE INDEX idx_alerts_device ON alerts (device_id, type, created_at DESC);
