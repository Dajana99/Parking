-- SmartPark: parking sesije, pretplate, kazne i placanja (FR-13 do FR-24, spec. odeljak 5)
-- Sve preostale tabele poslovnog procesa prave se odjednom, a kod za pretplate i kazne
-- dolazi u sledecem koraku (tabele bez entiteta ne smetaju ddl-auto=validate).

-- ------------------------------------------------------------------ pretplate (FR-20 do FR-22)

CREATE TABLE subscription_plans (
    plan_id        BIGSERIAL PRIMARY KEY,
    lot_id         BIGINT        NOT NULL REFERENCES parking_lots (lot_id),
    name           VARCHAR(100)  NOT NULL,
    duration_days  INTEGER       NOT NULL CHECK (duration_days > 0),
    price          NUMERIC(10,2) NOT NULL CHECK (price >= 0),
    active         BOOLEAN       NOT NULL DEFAULT TRUE,
    created_at     TIMESTAMPTZ   NOT NULL DEFAULT now()
);

-- start_date i end_date su trenuci (TIMESTAMPTZ): pretplata vazi u intervalu [start_date, end_date)
CREATE TABLE subscriptions (
    subscription_id  BIGSERIAL PRIMARY KEY,
    user_id          BIGINT      REFERENCES users (user_id) ON DELETE SET NULL,
    plan_id          BIGINT      NOT NULL REFERENCES subscription_plans (plan_id),
    start_date       TIMESTAMPTZ NOT NULL,
    end_date         TIMESTAMPTZ NOT NULL,
    status           VARCHAR(20) NOT NULL CHECK (status IN ('AKTIVNA', 'ISTEKLA', 'OTKAZANA')),
    created_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT chk_subscription_interval CHECK (end_date > start_date)
);

CREATE INDEX idx_subscriptions_user   ON subscriptions (user_id, status);
CREATE INDEX idx_subscriptions_status ON subscriptions (status, end_date);

-- ------------------------------------------------------------------ parking sesije (FR-13, FR-14, FR-18)

CREATE TABLE parking_sessions (
    session_id                  BIGSERIAL PRIMARY KEY,
    reservation_id              BIGINT        NOT NULL UNIQUE REFERENCES reservations (reservation_id),
    started_at                  TIMESTAMPTZ   NOT NULL,
    ended_at                    TIMESTAMPTZ,
    amount                      NUMERIC(10,2) CHECK (amount >= 0),
    status                      VARCHAR(25)   NOT NULL
                                CHECK (status IN ('AKTIVNA', 'PLACANJE_NEUSPESNO', 'ZAVRSENA')),
    -- ko je zapoceo parkiranje: vozac iz aplikacije ili IoT uredjaj (F3)
    started_by                  VARCHAR(20)   NOT NULL DEFAULT 'APLIKACIJA'
                                CHECK (started_by IN ('APLIKACIJA', 'UREDJAJ')),
    -- pretplata koja je pokrila cenu (FR-16, FR-21); NULL ako je placeno po cenovniku
    covered_by_subscription_id  BIGINT        REFERENCES subscriptions (subscription_id),
    -- operater koji je rucno zatvorio slucaj neuspesnog placanja (FR-18)
    resolved_by                 BIGINT        REFERENCES users (user_id) ON DELETE SET NULL,
    resolution_note             VARCHAR(500),
    CONSTRAINT chk_session_interval CHECK (ended_at IS NULL OR ended_at >= started_at)
);

CREATE INDEX idx_sessions_status ON parking_sessions (status);

-- ------------------------------------------------------------------ kazne (FR-23, FR-24)

CREATE TABLE penalties (
    penalty_id      BIGSERIAL PRIMARY KEY,
    reservation_id  BIGINT        NOT NULL REFERENCES reservations (reservation_id),
    type            VARCHAR(30)   NOT NULL
                    CHECK (type IN ('PREKORACENJE', 'NEISKORISCENA_REZERVACIJA')),
    amount          NUMERIC(10,2) NOT NULL CHECK (amount >= 0),
    status          VARCHAR(20)   NOT NULL DEFAULT 'NEPLACENA'
                    CHECK (status IN ('NEPLACENA', 'PLACENA', 'PONISTENA')),
    -- obrazlozenje operatera pri ponistavanju
    reason          VARCHAR(500),
    created_at      TIMESTAMPTZ   NOT NULL DEFAULT now(),
    voided_by       BIGINT        REFERENCES users (user_id) ON DELETE SET NULL,
    voided_at       TIMESTAMPTZ,
    -- najvise jedna kazna istog tipa po rezervaciji (zastita od dvostrukog izdavanja)
    CONSTRAINT uq_penalty_per_reservation UNIQUE (reservation_id, type)
);

CREATE INDEX idx_penalties_status ON penalties (status, created_at);

-- ------------------------------------------------------------------ placanja (FR-17, FR-18)

CREATE TABLE payments (
    payment_id       BIGSERIAL PRIMARY KEY,
    session_id       BIGINT        REFERENCES parking_sessions (session_id),
    subscription_id  BIGINT        REFERENCES subscriptions (subscription_id),
    penalty_id       BIGINT        REFERENCES penalties (penalty_id),
    amount           NUMERIC(10,2) NOT NULL CHECK (amount >= 0),
    status           VARCHAR(20)   NOT NULL CHECK (status IN ('USPESNO', 'NEUSPESNO')),
    failure_reason   VARCHAR(255),
    created_at       TIMESTAMPTZ   NOT NULL DEFAULT now(),
    -- placanje se odnosi na tacno jednu stvar: sesiju, pretplatu ili kaznu
    CONSTRAINT chk_payment_target CHECK (num_nonnulls(session_id, subscription_id, penalty_id) = 1)
);

CREATE INDEX idx_payments_session      ON payments (session_id);
CREATE INDEX idx_payments_subscription ON payments (subscription_id);
CREATE INDEX idx_payments_penalty      ON payments (penalty_id);
CREATE INDEX idx_payments_created      ON payments (created_at);
