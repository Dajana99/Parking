-- SmartPark: koordinate parking lokacija za prikaz na mapi (vozac bira parking na mapi,
-- administrator oznacava lokaciju klikom na mapu).
-- Kolone su opcione: lokacije napravljene pre ove migracije nemaju koordinate dok ih
-- administrator ne izmeni. Ili su zadate obe koordinate ili nijedna.

ALTER TABLE parking_lots ADD COLUMN IF NOT EXISTS latitude  DOUBLE PRECISION;
ALTER TABLE parking_lots ADD COLUMN IF NOT EXISTS longitude DOUBLE PRECISION;

ALTER TABLE parking_lots DROP CONSTRAINT IF EXISTS chk_lot_coordinates;
ALTER TABLE parking_lots ADD CONSTRAINT chk_lot_coordinates CHECK (
    (latitude IS NULL AND longitude IS NULL)
    OR (latitude IS NOT NULL AND longitude IS NOT NULL
        AND latitude BETWEEN -90 AND 90 AND longitude BETWEEN -180 AND 180)
);
