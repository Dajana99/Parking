-- SmartPark: test podaci za demonstraciju
--
-- NIJE Flyway migracija - pokrece se rucno, kad nam trebaju podaci za demo.
-- Koristi 10 parkinga u Kragujevcu iz migracije V5 (sa koordinatama, mestima, cenovnikom i pretplatom),
-- a dodaje samo demo naloge, rezervacije, parkiranja, placanja, kazne i pretplate.
-- Svaki put prvo obrise stare demo podatke, pa ih ubaci ponovo (moze da se pokrene vise puta).
--
-- Pokretanje (PowerShell, iz foldera Parking, baza i backend moraju bar jednom da se pokrenu,
-- da Flyway napravi tabele i V5 lokacije):
--   docker cp demo\demo-podaci.sql smartpark-db:/tmp/demo-podaci.sql
--   docker exec smartpark-db psql -U smartpark -d smartpark -f /tmp/demo-podaci.sql
--
-- Svi demo nalozi imaju lozinku: demo1234

SET client_encoding = 'UTF8';
SET TIME ZONE 'Europe/Belgrade';

DO $$
DECLARE
    -- BCrypt hes lozinke "demo1234"
    pw CONSTANT TEXT := '$2a$10$mpCADcMtAmTrXteMNQo1Du7YS1iEvU7hg9xTjFMZkerK2.CgqFu1G';

    d TIMESTAMPTZ := greatest(TIMESTAMPTZ '2026-12-19 00:00', date_trunc('day', now()));
    t TIMESTAMPTZ := greatest(date_trunc('minute', now()), d + interval '8 hours');

    r_vozac BIGINT; r_operater BIGINT; r_admin BIGINT;
    u_admin BIGINT; u_operater BIGINT; u_vesna BIGINT; u_petar BIGINT; u_jelena BIGINT; u_marko BIGINT;
    l_centar BIGINT; l_fin BIGINT; l_plaza BIGINT; l_bolnica BIGINT;
    p_fin BIGINT;
    sub_petar BIGINT;
    hidden INT;
    res BIGINT; ses BIGINT;
BEGIN
    -- ------------------------------------------------------------ parkinzi iz V5 (Kragujevac)
    SELECT lot_id INTO l_centar FROM parking_lots WHERE name = 'Parking Centar';
    SELECT lot_id INTO l_fin    FROM parking_lots WHERE name = 'Parking FIN';
    SELECT lot_id INTO l_plaza  FROM parking_lots WHERE name = 'Parking Plaza';
    IF l_centar IS NULL OR l_fin IS NULL OR l_plaza IS NULL THEN
        RAISE EXCEPTION 'Nema parkinga iz migracije V5. Prvo pokrenite backend, da Flyway primeni migracije.';
    END IF;

    -- ------------------------------------------------------------ brisanje starih demo podataka
    -- demo lokacije: stare beogradske (iz ranije verzije skripte) i neaktivna "u izgradnji"
    CREATE TEMP TABLE demo_lots ON COMMIT DROP AS
        SELECT lot_id FROM parking_lots
        WHERE name IN ('Centar – Knez Mihailova', 'Novi Beograd – Arena', 'Aerodrom Nikola Tesla',
                       'Zemun – Kej (u izgradnji)', 'Parking Bolnica (u izgradnji)');
    CREATE TEMP TABLE demo_users ON COMMIT DROP AS
        SELECT user_id FROM users WHERE email LIKE '%@demo.rs';
    CREATE TEMP TABLE demo_res ON COMMIT DROP AS
        SELECT reservation_id FROM reservations
        WHERE spot_id IN (SELECT spot_id FROM parking_spots WHERE lot_id IN (SELECT lot_id FROM demo_lots))
           OR user_id IN (SELECT user_id FROM demo_users);
    -- demo tip pretplate (neaktivan) se brise i pravi ponovo
    CREATE TEMP TABLE demo_plans ON COMMIT DROP AS
        SELECT plan_id FROM subscription_plans
        WHERE lot_id IN (SELECT lot_id FROM demo_lots) OR name = 'Godišnja pretplata (povučena)';
    CREATE TEMP TABLE demo_subs ON COMMIT DROP AS
        SELECT subscription_id FROM subscriptions
        WHERE user_id IN (SELECT user_id FROM demo_users)
           OR plan_id IN (SELECT plan_id FROM demo_plans);

    -- mesta koja su demo vozaci zauzeli na V5 parkinzima vracaju se na "slobodno"
    UPDATE parking_spots SET status = 'SLOBODNO'
    WHERE status IN ('ZAUZETO', 'REZERVISANO')
      AND spot_id IN (SELECT spot_id FROM reservations WHERE reservation_id IN (SELECT * FROM demo_res));

    DELETE FROM payments
    WHERE session_id IN (SELECT session_id FROM parking_sessions WHERE reservation_id IN (SELECT * FROM demo_res))
       OR penalty_id IN (SELECT penalty_id FROM penalties WHERE reservation_id IN (SELECT * FROM demo_res))
       OR subscription_id IN (SELECT * FROM demo_subs);
    DELETE FROM penalties WHERE reservation_id IN (SELECT * FROM demo_res);
    DELETE FROM parking_sessions WHERE reservation_id IN (SELECT * FROM demo_res);
    DELETE FROM subscriptions WHERE subscription_id IN (SELECT * FROM demo_subs);
    DELETE FROM reservations WHERE reservation_id IN (SELECT * FROM demo_res);
    DELETE FROM subscription_plans WHERE plan_id IN (SELECT * FROM demo_plans);
    -- demo buduci cenovnik za Parking Centar (140 din/h)
    DELETE FROM price_lists WHERE lot_id = l_centar AND valid_from > now() AND price_per_hour = 140;
    DELETE FROM price_lists WHERE lot_id IN (SELECT * FROM demo_lots);
    -- IoT (V6): uredjaji i njihova ocitavanja na demo lokacijama
    DELETE FROM alerts WHERE lot_id IN (SELECT * FROM demo_lots);
    DELETE FROM sensor_readings WHERE lot_id IN (SELECT * FROM demo_lots);
    DELETE FROM devices WHERE lot_id IN (SELECT * FROM demo_lots);
    DELETE FROM parking_spots WHERE lot_id IN (SELECT * FROM demo_lots);
    DELETE FROM parking_lots WHERE lot_id IN (SELECT * FROM demo_lots);
    DELETE FROM users WHERE user_id IN (SELECT * FROM demo_users);

    -- parkinzi bez koordinata (npr. ranije test lokacije) se sakrivaju, da se na mapi vide samo pravi
    -- parkinzi u Kragujevcu. Ne brisu se: admin moze da ih aktivira ili im postavi lokaciju na mapi.
    UPDATE parking_lots SET active = FALSE WHERE latitude IS NULL AND active;
    GET DIAGNOSTICS hidden = ROW_COUNT;

    -- ------------------------------------------------------------ nalozi
    SELECT role_id INTO r_vozac    FROM roles WHERE role_name = 'VOZAC';
    SELECT role_id INTO r_operater FROM roles WHERE role_name = 'OPERATER';
    SELECT role_id INTO r_admin    FROM roles WHERE role_name = 'ADMINISTRATOR';

    INSERT INTO users (name, email, password_hash, role_id) VALUES ('Ana Administrator', 'admin@demo.rs', pw, r_admin)
        RETURNING user_id INTO u_admin;
    INSERT INTO users (name, email, password_hash, role_id) VALUES ('Ognjen Operater', 'operater@demo.rs', pw, r_operater)
        RETURNING user_id INTO u_operater;
    -- vozac za demonstraciju uzivo - bez istorije, sve radimo pred profesorom
    INSERT INTO users (name, email, password_hash, role_id) VALUES ('Vesna Vozač', 'vesna@demo.rs', pw, r_vozac)
        RETURNING user_id INTO u_vesna;
    -- vozac sa "zivom" istorijom: pretplata, placanja, kazne, neuspelo placanje
    INSERT INTO users (name, email, password_hash, role_id) VALUES ('Petar Petrović', 'petar@demo.rs', pw, r_vozac)
        RETURNING user_id INTO u_petar;
    -- jos dva vozaca, da stanje mesta i lista rezervacija ne budu prazni
    INSERT INTO users (name, email, password_hash, role_id) VALUES ('Jelena Jović', 'jelena@demo.rs', pw, r_vozac)
        RETURNING user_id INTO u_jelena;
    -- vozac kog admin u demonstraciji pretvara u operatera
    INSERT INTO users (name, email, password_hash, role_id) VALUES ('Marko Marković', 'marko@demo.rs', pw, r_vozac)
        RETURNING user_id INTO u_marko;

    -- ------------------------------------------------------------ dodaci za administratora
    -- neaktivna lokacija u Kragujevcu - vozaci je ne vide, admin moze da je aktivira
    INSERT INTO parking_lots (name, address, capacity, active, latitude, longitude)
    VALUES ('Parking Bolnica (u izgradnji)', 'Zmaj Jovina 30', 10, FALSE, 44.00860, 20.92900)
        RETURNING lot_id INTO l_bolnica;
    INSERT INTO parking_spots (lot_id, spot_number) SELECT l_bolnica, 'A' || g FROM generate_series(1, 10) g;
    -- senzori i brojac za tu lokaciju, isto kao sto V6 pravi za postojece
    INSERT INTO devices (device_code, type, lot_id, spot_id)
    SELECT 'senzor-' || spot_id, 'SENZOR_MESTA', lot_id, spot_id FROM parking_spots WHERE lot_id = l_bolnica;
    INSERT INTO devices (device_code, type, lot_id, counter_code)
    VALUES ('brojac-' || l_bolnica, 'BROJAC', l_bolnica, 'ulaz-1');

    -- buduci cenovnik: admin vidi oznaku "Budući", a vozaci i dalje placaju 120 din/h
    INSERT INTO price_lists (lot_id, price_per_hour, min_charge, overstay_fine, no_show_fine, valid_from)
    VALUES (l_centar, 140, 70, 700, 350, d + interval '1 month');

    -- tip pretplate povucen iz ponude (siv u listi kod admina)
    INSERT INTO subscription_plans (lot_id, name, duration_days, price, active)
    VALUES (l_centar, 'Godišnja pretplata (povučena)', 365, 60000, FALSE);

    -- mesecna pretplata za Parking FIN iz V5
    SELECT plan_id INTO p_fin FROM subscription_plans WHERE lot_id = l_fin AND active ORDER BY plan_id LIMIT 1;

    -- ------------------------------------------------------------ Petar: istorija
    -- pretplata za Parking FIN, kupljena pre 10 dana
    INSERT INTO subscriptions (user_id, plan_id, start_date, end_date, status, created_at)
    VALUES (u_petar, p_fin, d - interval '10 days', d + interval '20 days', 'AKTIVNA', d - interval '10 days' + interval '9 hours')
        RETURNING subscription_id INTO sub_petar;
    INSERT INTO payments (subscription_id, amount, status, created_at)
    SELECT sub_petar, price, 'USPESNO', d - interval '10 days' + interval '9 hours' FROM subscription_plans WHERE plan_id = p_fin;

    -- 1) Parking Centar A3, pre 3 dana: prvo odbijena kartica, pa uspesno placanje (95 min x 120 din/h = 190 din)
    INSERT INTO reservations (user_id, spot_id, plate_number, start_at, end_at, status, created_at)
    VALUES (u_petar, (SELECT spot_id FROM parking_spots WHERE lot_id = l_centar AND spot_number = 'A3'), 'KG-123-AB',
            d - interval '3 days' + interval '10 hours', d - interval '3 days' + interval '12 hours', 'ZAVRSENA',
            d - interval '4 days')
        RETURNING reservation_id INTO res;
    INSERT INTO parking_sessions (reservation_id, started_at, ended_at, amount, status)
    VALUES (res, d - interval '3 days' + interval '10 hours 5 minutes', d - interval '3 days' + interval '11 hours 40 minutes', 190, 'ZAVRSENA')
        RETURNING session_id INTO ses;
    INSERT INTO payments (session_id, amount, status, failure_reason, created_at) VALUES
        (ses, 190, 'NEUSPESNO', 'Kartica je odbijena (simulacija)', d - interval '3 days' + interval '11 hours 41 minutes'),
        (ses, 190, 'USPESNO', NULL, d - interval '3 days' + interval '11 hours 43 minutes');

    -- 2) Parking FIN A2, pre 2 dana: pokriveno pretplatom (0 din)
    INSERT INTO reservations (user_id, spot_id, plate_number, start_at, end_at, status, created_at)
    VALUES (u_petar, (SELECT spot_id FROM parking_spots WHERE lot_id = l_fin AND spot_number = 'A2'), 'KG-123-AB',
            d - interval '2 days' + interval '9 hours', d - interval '2 days' + interval '17 hours', 'ZAVRSENA',
            d - interval '3 days')
        RETURNING reservation_id INTO res;
    INSERT INTO parking_sessions (reservation_id, started_at, ended_at, amount, status, covered_by_subscription_id)
    VALUES (res, d - interval '2 days' + interval '9 hours', d - interval '2 days' + interval '16 hours 30 minutes', 0, 'ZAVRSENA', sub_petar)
        RETURNING session_id INTO ses;
    INSERT INTO payments (session_id, amount, status, created_at) VALUES (ses, 0, 'USPESNO', d - interval '2 days' + interval '16 hours 30 minutes');

    -- 3) Parking Plaza A2, pre 2 dana: zakasnio 40 min -> kazna za prekoracenje (operater je u demou ponistava)
    --    parkiranje 160 min x 90 din/h = 240 din, placeno
    INSERT INTO reservations (user_id, spot_id, plate_number, start_at, end_at, status, created_at)
    VALUES (u_petar, (SELECT spot_id FROM parking_spots WHERE lot_id = l_plaza AND spot_number = 'A2'), 'KG-123-AB',
            d - interval '2 days' + interval '6 hours', d - interval '2 days' + interval '8 hours', 'ZAVRSENA',
            d - interval '3 days')
        RETURNING reservation_id INTO res;
    INSERT INTO parking_sessions (reservation_id, started_at, ended_at, amount, status)
    VALUES (res, d - interval '2 days' + interval '6 hours', d - interval '2 days' + interval '8 hours 40 minutes', 240, 'ZAVRSENA')
        RETURNING session_id INTO ses;
    INSERT INTO payments (session_id, amount, status, created_at) VALUES (ses, 240, 'USPESNO', d - interval '2 days' + interval '8 hours 41 minutes');
    INSERT INTO penalties (reservation_id, type, amount, status, created_at)
    VALUES (res, 'PREKORACENJE', 500, 'NEPLACENA', d - interval '2 days' + interval '8 hours 40 minutes');

    -- 4) Parking Centar A5, juce: nije dosao -> rezervacija istekla i kazna za neiskoriscenu rezervaciju
    --    (Petar je placa u demou)
    INSERT INTO reservations (user_id, spot_id, plate_number, start_at, end_at, status, created_at)
    VALUES (u_petar, (SELECT spot_id FROM parking_spots WHERE lot_id = l_centar AND spot_number = 'A5'), 'KG-123-AB',
            d - interval '1 day' + interval '14 hours', d - interval '1 day' + interval '15 hours', 'ISTEKLA',
            d - interval '1 day' + interval '9 hours')
        RETURNING reservation_id INTO res;
    INSERT INTO penalties (reservation_id, type, amount, status, created_at)
    VALUES (res, 'NEISKORISCENA_REZERVACIJA', 300, 'NEPLACENA', d - interval '1 day' + interval '14 hours 15 minutes');

    -- 5) Parking Centar A7, juce: izasao, kartica odbijena -> PLACANJE_NEUSPESNO (operater zatvara slucaj u demou)
    --    90 min x 120 din/h = 180 din
    INSERT INTO reservations (user_id, spot_id, plate_number, start_at, end_at, status, created_at)
    VALUES (u_petar, (SELECT spot_id FROM parking_spots WHERE lot_id = l_centar AND spot_number = 'A7'), 'KG-123-AB',
            d - interval '1 day' + interval '17 hours', d - interval '1 day' + interval '19 hours', 'PLACANJE_NEUSPESNO',
            d - interval '1 day' + interval '12 hours')
        RETURNING reservation_id INTO res;
    INSERT INTO parking_sessions (reservation_id, started_at, ended_at, amount, status)
    VALUES (res, d - interval '1 day' + interval '17 hours', d - interval '1 day' + interval '18 hours 30 minutes', 180, 'PLACANJE_NEUSPESNO')
        RETURNING session_id INTO ses;
    INSERT INTO payments (session_id, amount, status, failure_reason, created_at)
    VALUES (ses, 180, 'NEUSPESNO', 'Kartica je odbijena (simulacija)', d - interval '1 day' + interval '18 hours 31 minutes');

    -- 6) otkazana rezervacija, da se vidi i taj status
    INSERT INTO reservations (user_id, spot_id, plate_number, start_at, end_at, status, created_at)
    VALUES (u_petar, (SELECT spot_id FROM parking_spots WHERE lot_id = l_fin AND spot_number = 'A5'), 'KG-123-AB',
            d + interval '3 days' + interval '8 hours', d + interval '3 days' + interval '10 hours', 'OTKAZANA',
            d - interval '1 day');

    -- ------------------------------------------------------------ Jelena: parkirana je upravo sada (mesto ZAUZETO)
    INSERT INTO reservations (user_id, spot_id, plate_number, start_at, end_at, status, created_at)
    VALUES (u_jelena, (SELECT spot_id FROM parking_spots WHERE lot_id = l_centar AND spot_number = 'A1'), 'KG-456-CD',
            t - interval '1 hour', t + interval '6 hours', 'AKTIVNA', t - interval '2 hours')
        RETURNING reservation_id INTO res;
    INSERT INTO parking_sessions (reservation_id, started_at, status) VALUES (res, t - interval '55 minutes', 'AKTIVNA');
    UPDATE parking_spots SET status = 'ZAUZETO' WHERE lot_id = l_centar AND spot_number = 'A1';

    -- Jelena: rezervacija za sutra (operater je vidi u pretrazi)
    INSERT INTO reservations (user_id, spot_id, plate_number, start_at, end_at, status, created_at)
    VALUES (u_jelena, (SELECT spot_id FROM parking_spots WHERE lot_id = l_fin AND spot_number = 'A1'), 'KG-456-CD',
            d + interval '1 day' + interval '8 hours', d + interval '1 day' + interval '16 hours', 'POTVRDJENA', now());

    -- Marko: parkiran na Plazi (mesto ZAUZETO)
    INSERT INTO reservations (user_id, spot_id, plate_number, start_at, end_at, status, created_at)
    VALUES (u_marko, (SELECT spot_id FROM parking_spots WHERE lot_id = l_plaza AND spot_number = 'A1'), 'KG-789-EF',
            t - interval '2 hours', t + interval '20 hours', 'AKTIVNA', t - interval '1 day')
        RETURNING reservation_id INTO res;
    INSERT INTO parking_sessions (reservation_id, started_at, status) VALUES (res, t - interval '2 hours', 'AKTIVNA');
    UPDATE parking_spots SET status = 'ZAUZETO' WHERE lot_id = l_plaza AND spot_number = 'A1';

    -- Vesna: jedna rezervacija za prekosutra, da u demou pokazemo otkazivanje
    INSERT INTO reservations (user_id, spot_id, plate_number, start_at, end_at, status, created_at)
    VALUES (u_vesna, (SELECT spot_id FROM parking_spots WHERE lot_id = l_centar AND spot_number = 'A9'), 'KG-555-VV',
            d + interval '2 days' + interval '10 hours', d + interval '2 days' + interval '12 hours', 'POTVRDJENA', now());

    RAISE NOTICE 'Demo podaci su ubaceni. Nalozi: admin@demo.rs, operater@demo.rs, vesna@demo.rs, petar@demo.rs, jelena@demo.rs, marko@demo.rs (lozinka demo1234)';
    RAISE NOTICE 'Sakriveno parkinga bez koordinata: %', hidden;
END $$;
