-- ============================================================
-- 07_reservation_overlap_protection.sql
-- Hotel Management System
-- Purpose: prevent overlapping room reservations and synchronize
-- reservation status between reservation and reservation_room.
--
-- Run after scripts 01 and 02 on a FRESH database.
-- This is a one-time setup script, not a repeatable migration.
-- Do not run it on the current database where these objects
-- have already been created.
-- ============================================================

-- 1. Required GiST operator class.
CREATE EXTENSION IF NOT EXISTS btree_gist;

-- 2. Add and populate the mirrored status column.
ALTER TABLE reservation_room
    ADD COLUMN reservation_status VARCHAR(20);

UPDATE reservation_room AS rr
SET reservation_status = r.reservation_status
FROM reservation AS r
WHERE r.reservation_id = rr.reservation_id;

ALTER TABLE reservation_room
    ALTER COLUMN reservation_status SET NOT NULL;

ALTER TABLE reservation_room
    ADD CONSTRAINT chk_reservation_room_status
    CHECK (reservation_status IN ('pending', 'confirmed', 'cancelled', 'completed'));

-- 3. Prevent overlapping reservations for the same room.
-- [) means check-in is included and check-out is excluded.
-- Pending and confirmed reservations block the room.
-- Cancelled reservations do not block the room.
ALTER TABLE reservation_room
    ADD CONSTRAINT excl_room_reservation_overlap
    EXCLUDE USING GIST (
        room_id WITH =,
        daterange(check_in_date, check_out_date, '[)') WITH &&
    )
    WHERE (reservation_status <> 'cancelled');

-- 4. Synchronize room-reservation rows when parent status changes.
CREATE OR REPLACE FUNCTION sync_reservation_room_status()
RETURNS TRIGGER AS $function$
BEGIN
    IF NEW.reservation_status IS DISTINCT FROM OLD.reservation_status THEN
        UPDATE reservation_room
        SET reservation_status = NEW.reservation_status
        WHERE reservation_id = NEW.reservation_id;
    END IF;

    RETURN NEW;
END;
$function$ LANGUAGE plpgsql;

CREATE TRIGGER trg_sync_reservation_room_status
AFTER UPDATE OF reservation_status ON reservation
FOR EACH ROW
EXECUTE FUNCTION sync_reservation_room_status();

-- 5. Automatically derive the child status from its parent
-- when a reservation_room row is inserted or its reservation_id changes.
CREATE OR REPLACE FUNCTION set_reservation_room_status()
RETURNS TRIGGER AS $function$
BEGIN
    SELECT reservation_status
    INTO NEW.reservation_status
    FROM reservation
    WHERE reservation_id = NEW.reservation_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Reservation % does not exist', NEW.reservation_id;
    END IF;

    RETURN NEW;
END;
$function$ LANGUAGE plpgsql;

CREATE TRIGGER trg_set_reservation_room_status
BEFORE INSERT OR UPDATE OF reservation_id
ON reservation_room
FOR EACH ROW
EXECUTE FUNCTION set_reservation_room_status();

-- Optional verification:
-- SELECT conname, contype
-- FROM pg_constraint
-- WHERE conrelid = 'reservation_room'::regclass
--   AND conname IN ('chk_reservation_room_status',
--                   'excl_room_reservation_overlap');
--
-- SELECT tgname
-- FROM pg_trigger
-- WHERE NOT tgisinternal
--   AND tgname IN ('trg_sync_reservation_room_status',
--                  'trg_set_reservation_room_status');
