-- =====================================================
-- Hotel Management System — Part C Bulk Volume Seeder
-- Scales PostgreSQL 18 via generate_series() to realistic
-- Capstone volumes (~512,000 rows total) for performance tuning.
--
-- Target counts:
--   Lookups / Entities : 150 rooms, 30 services, 150 staff,
--                        5,000 guests, 2,000 external_customers,
--                        4,950 historical stays (non-overlapping)
--   Main Event Tables  : 300,000 service_request rows
--                        200,000 restaurant_order rows
-- =====================================================

DO $$
DECLARE
    v_existing_sr   BIGINT;
    v_room_ids      INTEGER[];
    v_guest_ids     INTEGER[];
    v_stay_ids      INTEGER[];
    v_service_ids   INTEGER[];
    v_staff_ids     INTEGER[];
    v_ext_ids       INTEGER[];
    v_room_cnt      INTEGER;
    v_guest_cnt     INTEGER;
    v_stay_cnt      INTEGER;
    v_service_cnt   INTEGER;
    v_staff_cnt     INTEGER;
    v_ext_cnt       INTEGER;
BEGIN
    SELECT COUNT(*) INTO v_existing_sr FROM service_request;
    IF v_existing_sr >= 100000 THEN
        RAISE NOTICE 'Bulk volume already loaded (service_request count = %). Skipping.', v_existing_sr;
        RETURN;
    END IF;

    RAISE NOTICE 'Starting Part C bulk data generation...';

    -- 1. Scale Rooms from 8 -> 150
    INSERT INTO room (room_number, floor_number, room_type_id, room_status, is_active)
    SELECT
        'R-' || LPAD(gs::TEXT, 3, '0'),
        1 + ((gs - 1) / 25),
        1 + ((gs - 1) % 3),
        'ready',
        TRUE
    FROM generate_series(9, 150) AS gs;

    -- 2. Scale Hotel Services from 4 -> 30
    INSERT INTO hotel_service (service_name, description, service_price, is_available)
    SELECT
        'Hotel Service #' || gs,
        'Generated hotel service package ' || gs,
        (250 + (gs * 150))::NUMERIC(10,2),
        TRUE
    FROM generate_series(5, 30) AS gs;

    -- 3. Scale Menu Categories (3 -> 10) & Menu Items (6 -> 120)
    INSERT INTO menu_category (category_name, description)
    SELECT
        'Menu Category #' || gs,
        'Generated culinary category ' || gs
    FROM generate_series(4, 10) AS gs;

    INSERT INTO menu_item (category_id, item_name, description, price, is_available)
    SELECT
        1 + ((gs - 1) % 10),
        'Dish #' || gs,
        'Generated restaurant dish ' || gs,
        (400 + ((gs % 20) * 100))::NUMERIC(10,2),
        TRUE
    FROM generate_series(7, 120) AS gs;

    -- 4. Scale Staff from 4 -> 150
    INSERT INTO staff (first_name, last_name, email, phone, job_title, is_active, languages)
    SELECT
        'StaffFirst' || gs,
        'StaffLast' || gs,
        'staff' || gs || '@hotel.local',
        '0661' || LPAD(gs::TEXT, 6, '0'),
        CASE (gs % 4)
            WHEN 0 THEN 'Receptionist'
            WHEN 1 THEN 'Housekeeping'
            WHEN 2 THEN 'Waiter'
            ELSE 'Concierge'
        END,
        TRUE,
        CASE (gs % 4)
            WHEN 0 THEN ARRAY['Arabic', 'French']::VARCHAR[]
            WHEN 1 THEN ARRAY['Arabic', 'English']::VARCHAR[]
            WHEN 2 THEN ARRAY['Arabic', 'French', 'English']::VARCHAR[]
            ELSE ARRAY['Arabic', 'French', 'Spanish']::VARCHAR[]
        END
    FROM generate_series(5, 150) AS gs;

    -- 5. Scale Guests from 5 -> 5,000
    INSERT INTO guest (first_name, last_name, email, phone, nationality, identity_number, address)
    SELECT
        'GuestFirst' || gs,
        'GuestLast' || gs,
        'guest' || gs || '@example.com',
        '0551' || LPAD(gs::TEXT, 6, '0'),
        'Algerian',
        'ID-DZ-BULK-' || gs,
        ROW(
            'Street ' || gs,
            CASE (gs % 5)
                WHEN 0 THEN 'Constantine'
                WHEN 1 THEN 'Algiers'
                WHEN 2 THEN 'Oran'
                WHEN 3 THEN 'Annaba'
                ELSE 'Setif'
            END,
            (10000 + (gs % 40) * 1000)::TEXT,
            'Algeria'
        )::address_type
    FROM generate_series(6, 5000) AS gs;

    -- 6. Scale External Customers from 2 -> 2,000
    INSERT INTO external_customer (first_name, last_name, phone, email)
    SELECT
        'WalkInFirst' || gs,
        'WalkInLast' || gs,
        '0771' || LPAD(gs::TEXT, 6, '0'),
        'walkin' || gs || '@example.com'
    FROM generate_series(3, 2000) AS gs;

    -- Cache lookup ID arrays
    SELECT ARRAY(SELECT room_id FROM room ORDER BY room_id) INTO v_room_ids;
    SELECT ARRAY(SELECT guest_id FROM guest ORDER BY guest_id) INTO v_guest_ids;
    SELECT ARRAY(SELECT service_id FROM hotel_service ORDER BY service_id) INTO v_service_ids;
    SELECT ARRAY(SELECT staff_id FROM staff ORDER BY staff_id) INTO v_staff_ids;
    SELECT ARRAY(SELECT external_customer_id FROM external_customer ORDER BY external_customer_id) INTO v_ext_ids;

    v_room_cnt    := array_length(v_room_ids, 1);
    v_guest_cnt   := array_length(v_guest_ids, 1);
    v_service_cnt := array_length(v_service_ids, 1);
    v_staff_cnt   := array_length(v_staff_ids, 1);
    v_ext_cnt     := array_length(v_ext_ids, 1);

    -- 7. Create 4,950 historical completed reservations, non-overlapping room slots, and stays
    -- Dates stay strictly in 2020-01-01 .. 2024-11-01 so they never collide with Part A CURRENT_DATE demos.
    WITH new_res AS (
        INSERT INTO reservation (guest_id, booking_date, reservation_status)
        SELECT
            v_guest_ids[1 + (n % v_guest_cnt)],
            (DATE '2020-01-01' + ((n / v_room_cnt) * 55)) - 5,
            'completed'
        FROM generate_series(0, 4949) AS n
        RETURNING reservation_id
    ),
    numbered_res AS (
        SELECT reservation_id, ROW_NUMBER() OVER (ORDER BY reservation_id) - 1 AS idx
        FROM new_res
    ),
    new_rr AS (
        INSERT INTO reservation_room (reservation_id, room_id, check_in_date, check_out_date, agreed_nightly_price)
        SELECT
            nr.reservation_id,
            v_room_ids[1 + (nr.idx % v_room_cnt)],
            DATE '2020-01-01' + ((nr.idx / v_room_cnt) * 55),
            DATE '2020-01-01' + ((nr.idx / v_room_cnt) * 55) + 3,
            (5000 + ((nr.idx % 3) * 3000))::NUMERIC(10,2)
        FROM numbered_res nr
        RETURNING reservation_room_id, check_in_date, check_out_date
    )
    INSERT INTO guest_stay (reservation_room_id, actual_check_in, actual_check_out, stay_status)
    SELECT
        reservation_room_id,
        check_in_date + TIME '14:00:00',
        check_out_date + TIME '11:00:00',
        'completed'
    FROM new_rr;

    SELECT ARRAY(SELECT stay_id FROM guest_stay ORDER BY stay_id) INTO v_stay_ids;
    v_stay_cnt := array_length(v_stay_ids, 1);

    -- 8. Main Event Table #1: 300,000 service_request rows
    -- Realistic skew: 88% completed, 6% cancelled, 4% in_progress, 2% pending
    -- Tags skew: ~0.33% have BOTH 'urgent' and 'vip' for selective GIN testing
    INSERT INTO service_request (
        stay_id, service_id, assigned_staff_id, request_date,
        quantity, request_status, unit_price, request_tags
    )
    SELECT
        v_stay_ids[1 + (gs % v_stay_cnt)],
        v_service_ids[1 + (gs % v_service_cnt)],
        v_staff_ids[1 + (gs % v_staff_cnt)],
        TIMESTAMP '2020-01-01 08:00:00' + ((gs % 2490) * INTERVAL '1 day') + ((gs % 14) * INTERVAL '1 hour'),
        1 + (gs % 3),
        CASE
            WHEN (gs % 50) = 0       THEN 'pending'
            WHEN (gs % 50) IN (1, 2) THEN 'in_progress'
            WHEN (gs % 50) IN (3,4,5) THEN 'cancelled'
            ELSE 'completed'
        END,
        (300 + ((gs % 10) * 200))::NUMERIC(10,2),
        CASE
            WHEN (gs % 300) = 0 THEN ARRAY['urgent', 'vip', 'priority']::VARCHAR[]
            WHEN (gs % 10)  = 1 THEN ARRAY['urgent', 'housekeeping']::VARCHAR[]
            WHEN (gs % 10)  = 2 THEN ARRAY['vip', 'welcome']::VARCHAR[]
            WHEN (gs % 5)   = 3 THEN ARRAY['eco_friendly']::VARCHAR[]
            WHEN (gs % 5)   = 4 THEN ARRAY['late_night']::VARCHAR[]
            ELSE ARRAY['standard']::VARCHAR[]
        END
    FROM generate_series(1, 300000) AS gs;

    -- 9. Main Event Table #2: 200,000 restaurant_order rows
    INSERT INTO restaurant_order (
        stay_id, external_customer_id, handled_by_staff_id,
        order_date, order_status, order_type
    )
    SELECT
        CASE WHEN (gs % 10) < 7 THEN v_stay_ids[1 + (gs % v_stay_cnt)] ELSE NULL END,
        CASE WHEN (gs % 10) >= 7 THEN v_ext_ids[1 + (gs % v_ext_cnt)] ELSE NULL END,
        v_staff_ids[1 + (gs % v_staff_cnt)],
        TIMESTAMP '2020-01-01 12:00:00' + ((gs % 2490) * INTERVAL '1 day') + ((gs % 10) * INTERVAL '1 hour'),
        CASE
            WHEN (gs % 20) = 0 THEN 'cancelled'
            WHEN (gs % 20) = 1 THEN 'pending'
            ELSE 'served'
        END,
        CASE
            WHEN (gs % 10) < 7 THEN (CASE WHEN (gs % 2) = 0 THEN 'room_service' ELSE 'dine_in' END)
            ELSE (CASE WHEN (gs % 2) = 0 THEN 'external' ELSE 'takeaway' END)
        END
    FROM generate_series(1, 200000) AS gs;

    RAISE NOTICE 'Bulk load completed! Running ANALYZE...';
END
$$;

ANALYZE room;
ANALYZE guest;
ANALYZE guest_stay;
ANALYZE staff;
ANALYZE service_request;
ANALYZE restaurant_order;

SELECT table_name, row_count
FROM (
    SELECT 'room' AS table_name, COUNT(*) AS row_count FROM room
    UNION ALL SELECT 'guest', COUNT(*) FROM guest
    UNION ALL SELECT 'external_customer', COUNT(*) FROM external_customer
    UNION ALL SELECT 'staff', COUNT(*) FROM staff
    UNION ALL SELECT 'guest_stay', COUNT(*) FROM guest_stay
    UNION ALL SELECT 'service_request', COUNT(*) FROM service_request
    UNION ALL SELECT 'restaurant_order', COUNT(*) FROM restaurant_order
) counts
ORDER BY row_count DESC;
