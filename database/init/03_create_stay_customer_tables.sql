
-- =====================================================
-- Hotel Management System
-- PostgreSQL - Table Creation
-- Group 3: GUEST_STAY and EXTERNAL_CUSTOMER
-- =====================================================

-- 1. GUEST_STAY
CREATE TABLE guest_stay (
    stay_id INTEGER GENERATED ALWAYS AS IDENTITY,
    reservation_room_id INTEGER NOT NULL,
    actual_check_in TIMESTAMP NOT NULL,
    actual_check_out TIMESTAMP,
    stay_status VARCHAR(20) NOT NULL DEFAULT 'active',

    CONSTRAINT pk_guest_stay
        PRIMARY KEY (stay_id),

    CONSTRAINT uq_guest_stay_reservation_room
        UNIQUE (reservation_room_id),

    CONSTRAINT fk_guest_stay_reservation_room
        FOREIGN KEY (reservation_room_id)
        REFERENCES reservation_room(reservation_room_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT chk_guest_stay_status
        CHECK (
            stay_status IN (
                'active',
                'completed',
                'cancelled'
            )
        ),

    CONSTRAINT chk_guest_stay_dates
        CHECK (
            actual_check_out IS NULL
            OR actual_check_out > actual_check_in
        )
);


-- 2. EXTERNAL_CUSTOMER
CREATE TABLE external_customer (
    external_customer_id INTEGER GENERATED ALWAYS AS IDENTITY,
    first_name VARCHAR(50) NOT NULL,
    last_name VARCHAR(50) NOT NULL,
    phone VARCHAR(20),
    email VARCHAR(150),

    CONSTRAINT pk_external_customer
        PRIMARY KEY (external_customer_id)
);
