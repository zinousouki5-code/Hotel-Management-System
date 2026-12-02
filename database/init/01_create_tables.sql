-- =====================================================
-- Hotel Management System
-- 01: Core Inventory Tables (ROOM_TYPE and ROOM)
-- =====================================================

-- 1. ROOM_TYPE
CREATE TABLE room_type (
    room_type_id INTEGER GENERATED ALWAYS AS IDENTITY,
    type_name    VARCHAR(50)    NOT NULL,
    description  TEXT,
    max_capacity INTEGER        NOT NULL,
    base_price   NUMERIC(10,2)  NOT NULL,

    CONSTRAINT pk_room_type
        PRIMARY KEY (room_type_id),

    CONSTRAINT uq_room_type_name
        UNIQUE (type_name),

    CONSTRAINT chk_room_type_capacity
        CHECK (max_capacity > 0),

    CONSTRAINT chk_room_type_price
        CHECK (base_price >= 0)
);

-- 2. ROOM
CREATE TABLE room (
    room_id      INTEGER GENERATED ALWAYS AS IDENTITY,
    room_number  VARCHAR(10) NOT NULL,
    floor_number INTEGER     NOT NULL,
    room_type_id INTEGER     NOT NULL,
    room_status  VARCHAR(20) NOT NULL DEFAULT 'ready',
    is_active    BOOLEAN     NOT NULL DEFAULT TRUE,

    CONSTRAINT pk_room
        PRIMARY KEY (room_id),

    CONSTRAINT uq_room_number
        UNIQUE (room_number),

    CONSTRAINT chk_room_floor
        CHECK (floor_number >= 0),

    CONSTRAINT chk_room_status
        CHECK (room_status IN ('ready', 'maintenance', 'out_of_service')),

    CONSTRAINT fk_room_room_type
        FOREIGN KEY (room_type_id)
        REFERENCES room_type(room_type_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT
);
