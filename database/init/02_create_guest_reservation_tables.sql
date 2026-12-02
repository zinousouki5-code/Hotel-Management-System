-- =====================================================
-- Hotel Management System
-- 02: Guest and Reservation Tables + Overlap Protection
-- =====================================================

-- 1. GUEST (uses composite type address_type)
CREATE TABLE guest (
    guest_id        INTEGER GENERATED ALWAYS AS IDENTITY,
    first_name      VARCHAR(50)  NOT NULL,
    last_name       VARCHAR(50)  NOT NULL,
    email           VARCHAR(150),
    phone           VARCHAR(20),
    nationality     VARCHAR(50),
    identity_number VARCHAR(50),
    address         address_type,

    CONSTRAINT pk_guest
        PRIMARY KEY (guest_id),

    CONSTRAINT uq_guest_email
        UNIQUE (email),

    CONSTRAINT uq_guest_identity
        UNIQUE (identity_number)
);

-- 2. RESERVATION
CREATE TABLE reservation (
    reservation_id     INTEGER GENERATED ALWAYS AS IDENTITY,
    guest_id           INTEGER     NOT NULL,
    booking_date       DATE        NOT NULL DEFAULT CURRENT_DATE,
    reservation_status VARCHAR(20) NOT NULL DEFAULT 'pending',

    CONSTRAINT pk_reservation
        PRIMARY KEY (reservation_id),

    CONSTRAINT fk_reservation_guest
        FOREIGN KEY (guest_id)
        REFERENCES guest(guest_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT chk_reservation_status
        CHECK (reservation_status IN ('pending', 'confirmed', 'cancelled', 'completed'))
);

-- 3. RESERVATION_ROOM (with GiST exclusion constraint against overlapping dates)
CREATE TABLE reservation_room (
    reservation_room_id  INTEGER GENERATED ALWAYS AS IDENTITY,
    reservation_id       INTEGER       NOT NULL,
    room_id              INTEGER       NOT NULL,
    check_in_date        DATE          NOT NULL,
    check_out_date       DATE          NOT NULL,
    agreed_nightly_price NUMERIC(10,2) NOT NULL,
    reservation_status   VARCHAR(20)   NOT NULL DEFAULT 'pending',

    CONSTRAINT pk_reservation_room
        PRIMARY KEY (reservation_room_id),

    CONSTRAINT fk_reservation_room_reservation
        FOREIGN KEY (reservation_id)
        REFERENCES reservation(reservation_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT fk_reservation_room_room
        FOREIGN KEY (room_id)
        REFERENCES room(room_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT uq_reservation_room
        UNIQUE (reservation_id, room_id),

    CONSTRAINT chk_reservation_dates
        CHECK (check_out_date > check_in_date),

    CONSTRAINT chk_agreed_nightly_price
        CHECK (agreed_nightly_price >= 0),

    CONSTRAINT chk_reservation_room_status
        CHECK (reservation_status IN ('pending', 'confirmed', 'cancelled', 'completed')),

    -- Prevents concurrent or sequential double-booking on the same room.
    -- Half-open interval [) allows same-day checkout and next guest check-in.
    CONSTRAINT excl_room_reservation_overlap
        EXCLUDE USING GIST (
            room_id WITH =,
            daterange(check_in_date, check_out_date, '[)') WITH &&
        )
        WHERE (reservation_status <> 'cancelled')
);
