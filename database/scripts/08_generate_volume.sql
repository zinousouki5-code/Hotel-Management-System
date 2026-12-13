-- =====================================================
-- Hotel Management System
-- Part C - Step 1: generate a realistic data volume
--
-- Run ONCE on a freshly built database, before the indexes
-- of 09_performance_indexes.sql. It adds to the small seed:
--   room              200
--   guest           5,000
--   staff          10,000   (test volume, for the GIN index)
--   reservation    66,600
--   reservation_room 66,600
--   guest_stay     66,600
--   service_request 999,000  <- main event table tuned in Part C
--
-- Run the scripts of database/tests BEFORE this one: they expect
-- the small seed (for example exactly 3 service requests).
--
-- Everything is in one transaction: if a step fails,
-- nothing is kept.
-- =====================================================

\set ON_ERROR_STOP on

BEGIN;

-- Same "random" data at every run, so results can be reproduced.
SELECT setseed(0.42);

-- Stop if the script was already run.
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM guest WHERE identity_number LIKE 'GEN-%') THEN
        RAISE EXCEPTION 'Volume data already loaded. Rebuild with docker compose down -v first.';
    END IF;
END
$$;

-- 1. Rooms: G001..G200, spread over 10 floors and the 3 room types
INSERT INTO room (room_number, floor_number, room_type_id, room_status)
SELECT 'G' || lpad(n::text, 3, '0'),
       4 + (n - 1) / 20,
       1 + n % 3,
       'ready'
FROM generate_series(1, 200) AS n;

-- 2. Guests
INSERT INTO guest (first_name, last_name, email, phone, nationality, identity_number, address)
SELECT (ARRAY['Ahmed','Sara','Yacine','Nadia','Omar','Lina','Karim','Amina'])[1 + floor(random() * 8)::int],
       (ARRAY['Benali','Mansouri','Khelifi','Bouzid','Haddad','Merabet','Ziani','Toumi'])[1 + floor(random() * 8)::int],
       'guest' || n || '@example.com',
       '05' || lpad(n::text, 8, '0'),
       'Algerian',
       'GEN-' || n,
       ROW('Rue ' || n,
           (ARRAY['Constantine','Algiers','Oran','Annaba'])[1 + n % 4],
           (ARRAY['25000','16000','31000','23000'])[1 + n % 4],
           'Algeria')::address_type
FROM generate_series(1, 5000) AS n;

-- 3. Staff: everyone speaks Arabic, half speak French, a third English,
--    and only 1 in 200 speaks Japanese (a rare value, where GIN is useful)
INSERT INTO staff (first_name, last_name, email, job_title, languages)
SELECT 'Staff' || n,
       'Generated',
       'staff' || n || '@hotel.local',
       (ARRAY['Receptionist','Housekeeping','Waiter'])[1 + n % 3],
       ARRAY['Arabic']::VARCHAR[]
         || CASE WHEN n % 2   = 0 THEN ARRAY['French']::VARCHAR[]   ELSE '{}'::VARCHAR[] END
         || CASE WHEN n % 3   = 0 THEN ARRAY['English']::VARCHAR[]  ELSE '{}'::VARCHAR[] END
         || CASE WHEN n % 200 = 0 THEN ARRAY['Japanese']::VARCHAR[] ELSE '{}'::VARCHAR[] END
FROM generate_series(1, 10000) AS n;

-- 4. Bookings: 200 rooms x 333 past stays = 66,600 (about 6 years).
--    Each room gets one stay every 7 days and a stay lasts 1 to 5 nights,
--    so two stays in the same room never overlap (GiST constraint).
--    The new reservation ids are kept here to link the three tables.
--    random() is called on rows in a fixed order (ORDER BY), otherwise
--    setseed() would not give the same data at every run.
CREATE TEMP TABLE gen_booking ON COMMIT DROP AS
WITH slots AS MATERIALIZED (
    SELECT o.room_id, o.base_price, o.slot,
           1 + floor(random() * 5)::int    AS nights,
           1 + floor(random() * 5000)::int AS guest_no
    FROM (SELECT r.room_id, rt.base_price, slot
          FROM room r
          JOIN room_type rt ON rt.room_type_id = r.room_type_id
          CROSS JOIN generate_series(1, 333) AS slot
          WHERE r.room_number LIKE 'G%'
          ORDER BY slot DESC, r.room_id) AS o
),
numbered_guest AS (
    SELECT guest_id, row_number() OVER (ORDER BY guest_id) AS guest_no
    FROM guest
    WHERE identity_number LIKE 'GEN-%'
)
SELECT nextval(pg_get_serial_sequence('reservation', 'reservation_id'))::int AS reservation_id,
       b.*
FROM (SELECT s.room_id, s.base_price, g.guest_id,
             CURRENT_DATE - 7 * s.slot            AS check_in,
             CURRENT_DATE - 7 * s.slot + s.nights AS check_out
      FROM slots s
      JOIN numbered_guest g ON g.guest_no = s.guest_no
      ORDER BY s.slot DESC, s.room_id) AS b;

INSERT INTO reservation (reservation_id, guest_id, booking_date, reservation_status)
OVERRIDING SYSTEM VALUE
SELECT reservation_id, guest_id, check_in - 10, 'completed'
FROM gen_booking
ORDER BY reservation_id;

INSERT INTO reservation_room (reservation_id, room_id, check_in_date, check_out_date, agreed_nightly_price)
SELECT reservation_id, room_id, check_in, check_out, base_price
FROM gen_booking
ORDER BY reservation_id;

INSERT INTO guest_stay (reservation_room_id, actual_check_in, actual_check_out, stay_status)
SELECT rr.reservation_room_id,
       rr.check_in_date  + TIME '14:00',
       rr.check_out_date + TIME '11:00',
       'completed'
FROM reservation_room rr
JOIN gen_booking b ON b.reservation_id = rr.reservation_id
ORDER BY rr.reservation_room_id;

-- 5. Service requests: 66,600 stays x 15 requests = 999,000.
--    The date is always between check-in and check-out.
--    About 94% completed, 5% cancelled, 1% pending.
--    Rows are inserted in date order, like in a real hotel.
INSERT INTO service_request (stay_id, service_id, assigned_staff_id, request_date, quantity, request_status, unit_price)
WITH draws AS MATERIALIZED (
    SELECT o.stay_id, o.k,
           o.actual_check_in + random() * (o.actual_check_out - o.actual_check_in) AS request_date,
           1 + floor(random() * 3)::int     AS quantity,
           random()                         AS p,
           1 + floor(random() * 4)::int     AS service_no,
           1 + floor(random() * 10000)::int AS staff_no
    FROM (SELECT gs.stay_id, gs.actual_check_in, gs.actual_check_out, k
          FROM guest_stay gs
          JOIN reservation_room rr ON rr.reservation_room_id = gs.reservation_room_id
          JOIN gen_booking b ON b.reservation_id = rr.reservation_id
          CROSS JOIN generate_series(1, 15) AS k
          ORDER BY gs.stay_id, k) AS o
),
numbered_service AS (
    SELECT service_id, service_price, row_number() OVER (ORDER BY service_id) AS service_no
    FROM hotel_service
),
numbered_staff AS (
    SELECT staff_id, row_number() OVER (ORDER BY staff_id) AS staff_no
    FROM staff
    WHERE last_name = 'Generated'
)
SELECT d.stay_id, hs.service_id, st.staff_id, d.request_date, d.quantity,
       CASE WHEN d.p < 0.94 THEN 'completed'
            WHEN d.p < 0.99 THEN 'cancelled'
            ELSE 'pending' END,
       hs.service_price
FROM draws d
JOIN numbered_service hs ON hs.service_no = d.service_no
JOIN numbered_staff   st ON st.staff_no   = d.staff_no
ORDER BY d.request_date, d.stay_id, d.k;

COMMIT;

-- Fresh statistics for the query planner, and fresh reports.
VACUUM ANALYZE;
REFRESH MATERIALIZED VIEW mv_room_occupancy;

-- Summary
SELECT 'room' AS table_name, count(*) FROM room
UNION ALL SELECT 'guest',            count(*) FROM guest
UNION ALL SELECT 'staff',            count(*) FROM staff
UNION ALL SELECT 'reservation',      count(*) FROM reservation
UNION ALL SELECT 'reservation_room', count(*) FROM reservation_room
UNION ALL SELECT 'guest_stay',       count(*) FROM guest_stay
UNION ALL SELECT 'service_request',  count(*) FROM service_request;
