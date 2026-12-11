-- SmartPark: 10 parking lokacija u centru Kragujevca i okolini, sa koordinatama za mapu,
-- parking mestima, cenovnikom i mesecnom pretplatom.
-- Koordinate su priblizne; administrator ih moze pomeriti klikom na mapu u izmeni parkinga.
-- Migracija se ne ponavlja i ne dira lokacije sa istim nazivom koje vec postoje.

-- 1) Lokacije
INSERT INTO parking_lots (name, address, capacity, active, latitude, longitude)
SELECT v.name, v.address, v.capacity, TRUE, v.lat, v.lng
FROM (VALUES
    (1, 'Parking Centar',              'Kralja Petra I 12',                30, 44.01430, 20.91180),
    (2, 'Parking Velika pijaca',       'Kneza Mihaila 2',                  24, 44.01250, 20.91650),
    (3, 'Parking FIN',                 'Sestre Janjić 6',                  20, 44.01810, 20.90680),
    (4, 'Parking Klinički centar',     'Zmaj Jovina 30',                   40, 44.01060, 20.92620),
    (5, 'Parking Plaza',               'Kraljevića Marka 2',               50, 44.01680, 20.92300),
    (6, 'Parking Autobuska stanica',   'Šumadijska bb',                    25, 44.00980, 20.92180),
    (7, 'Parking Stadion Čika Dača',   'Lole Ribara 1',                    30, 44.02120, 20.91760),
    (8, 'Parking Šumarice',            'Spomen park Kragujevački oktobar', 30, 44.02750, 20.94050),
    (9, 'Parking Sajmište',            'Sajmište bb',                      20, 44.02620, 20.90000),
    (10, 'Parking Aerodrom',            'Aerodrom bb',                      20, 44.00150, 20.90300)
) AS v(ord, name, address, capacity, lat, lng)
WHERE NOT EXISTS (SELECT 1 FROM parking_lots p WHERE p.name = v.name)
ORDER BY v.ord;

-- 2) Parking mesta: redovi po 10 mesta (A1..A10, B1..B10, ...), koliko je kapacitet lokacije
INSERT INTO parking_spots (lot_id, spot_number, status)
SELECT l.lot_id,
       chr(65 + (n - 1) / 10) || ((n - 1) % 10 + 1),
       'SLOBODNO'
FROM parking_lots l
JOIN generate_series(1, 50) AS n ON n <= l.capacity
WHERE l.name IN ('Parking Centar', 'Parking Velika pijaca', 'Parking FIN', 'Parking Klinički centar',
                 'Parking Plaza', 'Parking Autobuska stanica', 'Parking Stadion Čika Dača',
                 'Parking Šumarice', 'Parking Sajmište', 'Parking Aerodrom')
  AND NOT EXISTS (SELECT 1 FROM parking_spots s WHERE s.lot_id = l.lot_id)
ORDER BY l.lot_id, n;

-- par mesta van upotrebe, da se na mapi i u pregledu vidi i to stanje
UPDATE parking_spots s
SET status = 'VAN_UPOTREBE', out_of_service_reason = 'Radovi na oznakama'
FROM parking_lots l
WHERE s.lot_id = l.lot_id AND l.name = 'Parking Centar' AND s.spot_number IN ('C9', 'C10')
  AND s.status = 'SLOBODNO';

UPDATE parking_spots s
SET status = 'VAN_UPOTREBE', out_of_service_reason = 'Oštećena rampa'
FROM parking_lots l
WHERE s.lot_id = l.lot_id AND l.name = 'Parking Plaza' AND s.spot_number = 'E10'
  AND s.status = 'SLOBODNO';

-- 3) Cenovnik (RSD): centar skuplji, okolina jeftinija
INSERT INTO price_lists (lot_id, price_per_hour, min_charge, overstay_fine, no_show_fine, valid_from)
SELECT l.lot_id, v.price, v.min_charge, v.overstay, v.no_show, TIMESTAMPTZ '2026-01-01 00:00:00+01'
FROM (VALUES
    ('Parking Centar',              120.00, 60.00, 600.00, 300.00),
    ('Parking Velika pijaca',       100.00, 50.00, 500.00, 300.00),
    ('Parking FIN',                  80.00, 40.00, 400.00, 200.00),
    ('Parking Klinički centar',     100.00, 50.00, 500.00, 300.00),
    ('Parking Plaza',                90.00, 45.00, 500.00, 300.00),
    ('Parking Autobuska stanica',    90.00, 45.00, 500.00, 300.00),
    ('Parking Stadion Čika Dača',    70.00, 35.00, 400.00, 200.00),
    ('Parking Šumarice',             50.00, 30.00, 300.00, 150.00),
    ('Parking Sajmište',             60.00, 30.00, 300.00, 150.00),
    ('Parking Aerodrom',             60.00, 30.00, 300.00, 150.00)
) AS v(name, price, min_charge, overstay, no_show)
JOIN parking_lots l ON l.name = v.name
WHERE NOT EXISTS (SELECT 1 FROM price_lists p WHERE p.lot_id = l.lot_id);

-- 4) Mesecna pretplata za svaku lokaciju (oko 60 sati parkiranja)
INSERT INTO subscription_plans (lot_id, name, duration_days, price, active)
SELECT l.lot_id, 'Mesečna pretplata', 30, round(p.price_per_hour * 60, -2), TRUE
FROM parking_lots l
JOIN price_lists p ON p.lot_id = l.lot_id
WHERE l.name IN ('Parking Centar', 'Parking Velika pijaca', 'Parking FIN', 'Parking Klinički centar',
                 'Parking Plaza', 'Parking Autobuska stanica', 'Parking Stadion Čika Dača',
                 'Parking Šumarice', 'Parking Sajmište', 'Parking Aerodrom')
  AND NOT EXISTS (SELECT 1 FROM subscription_plans s WHERE s.lot_id = l.lot_id);
