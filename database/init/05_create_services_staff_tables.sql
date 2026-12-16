-- =====================================================
-- Hotel Management System
-- 05: Services, Staff (with Array Column), and Requests
-- =====================================================

-- 1. HOTEL_SERVICE
CREATE TABLE hotel_service (
    service_id    INTEGER GENERATED ALWAYS AS IDENTITY,
    service_name  VARCHAR(100)  NOT NULL,
    description   TEXT,
    service_price NUMERIC(10,2) NOT NULL,
    is_available  BOOLEAN       NOT NULL DEFAULT TRUE,

    CONSTRAINT pk_hotel_service
        PRIMARY KEY (service_id),

    CONSTRAINT uq_hotel_service_name
        UNIQUE (service_name),

    CONSTRAINT chk_hotel_service_price
        CHECK (service_price >= 0)
);

-- 2. STAFF (uses VARCHAR[] collection column for spoken languages)
CREATE TABLE staff (
    staff_id   INTEGER GENERATED ALWAYS AS IDENTITY,
    first_name VARCHAR(50)  NOT NULL,
    last_name  VARCHAR(50)  NOT NULL,
    email      VARCHAR(150),
    phone      VARCHAR(20),
    job_title  VARCHAR(50)  NOT NULL,
    is_active  BOOLEAN      NOT NULL DEFAULT TRUE,
    languages  VARCHAR[]    NOT NULL DEFAULT '{}',

    CONSTRAINT pk_staff
        PRIMARY KEY (staff_id),

    CONSTRAINT uq_staff_email
        UNIQUE (email)
);

-- Link restaurant_order.handled_by_staff_id now that staff exists
ALTER TABLE restaurant_order
    ADD CONSTRAINT fk_restaurant_order_staff
    FOREIGN KEY (handled_by_staff_id)
    REFERENCES staff(staff_id)
    ON UPDATE CASCADE
    ON DELETE RESTRICT;

-- 3. SERVICE_REQUEST (protected by Row-Level Security in 10_roles_and_rls.sql)
CREATE TABLE service_request (
    request_id        INTEGER GENERATED ALWAYS AS IDENTITY,
    stay_id           INTEGER       NOT NULL,
    service_id        INTEGER       NOT NULL,
    assigned_staff_id INTEGER,
    request_date      TIMESTAMP     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    quantity          INTEGER       NOT NULL DEFAULT 1,
    request_status    VARCHAR(20)   NOT NULL DEFAULT 'pending',
    unit_price        NUMERIC(10,2) NOT NULL,
    request_tags      VARCHAR[]     NOT NULL DEFAULT '{}',

    CONSTRAINT pk_service_request
        PRIMARY KEY (request_id),

    CONSTRAINT fk_service_request_stay
        FOREIGN KEY (stay_id)
        REFERENCES guest_stay(stay_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT fk_service_request_service
        FOREIGN KEY (service_id)
        REFERENCES hotel_service(service_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT fk_service_request_staff
        FOREIGN KEY (assigned_staff_id)
        REFERENCES staff(staff_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT chk_service_request_quantity
        CHECK (quantity > 0),

    CONSTRAINT chk_service_request_price
        CHECK (unit_price >= 0),

    CONSTRAINT chk_service_request_status
        CHECK (request_status IN ('pending', 'in_progress', 'completed', 'cancelled'))
);
