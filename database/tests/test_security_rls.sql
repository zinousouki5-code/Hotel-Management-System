-- =====================================================
-- Hotel Management System
-- Test: Role Permissions (GRANT/REVOKE) & Row-Level Security
-- Run: psql -U hotel_admin -d hotel_management -f /tests/test_security_rls.sql
-- =====================================================

\echo '=== 1. Testing hotel_manager (full ops + read-only audit/views + all RLS rows) ==='
BEGIN;
SET LOCAL ROLE hotel_manager;

DO $$
DECLARE
    v_cnt INTEGER;
BEGIN
    SELECT COUNT(*) INTO v_cnt FROM service_request;
    IF v_cnt <> 3 THEN
        RAISE EXCEPTION 'FAIL: hotel_manager expected 3 service_request rows, got %', v_cnt;
    END IF;
    RAISE NOTICE 'PASS: hotel_manager sees all % service_request rows', v_cnt;

    PERFORM * FROM v_room_availability LIMIT 1;
    PERFORM * FROM mv_monthly_revenue LIMIT 1;
    SELECT COUNT(*) INTO v_cnt FROM hotel_audit_log;
    RAISE NOTICE 'PASS: hotel_manager can read views, MVs, and % inherited audit rows', v_cnt;

    BEGIN
        DELETE FROM payment_audit_log;
        RAISE EXCEPTION 'FAIL: hotel_manager should NOT be allowed to DELETE payment_audit_log';
    EXCEPTION WHEN insufficient_privilege THEN
        RAISE NOTICE 'PASS: hotel_manager blocked from deleting immutable payment_audit_log';
    END;
END
$$;
ROLLBACK;

\echo '=== 2. Testing hotel_receptionist (RLS on service_request + blocked from payment) ==='
BEGIN;
SET LOCAL ROLE hotel_receptionist;

DO $$
DECLARE
    v_cnt INTEGER;
BEGIN
    -- Unset app.staff_id -> must see 0 rows
    PERFORM set_config('app.staff_id', '', true);
    SELECT COUNT(*) INTO v_cnt FROM service_request;
    IF v_cnt <> 0 THEN
        RAISE EXCEPTION 'FAIL: unset app.staff_id expected 0 rows, got %', v_cnt;
    END IF;
    RAISE NOTICE 'PASS: receptionist with unset app.staff_id sees 0 service_request rows';

    -- app.staff_id = 1 -> must see 2 rows
    PERFORM set_config('app.staff_id', '1', true);
    SELECT COUNT(*) INTO v_cnt FROM service_request;
    IF v_cnt <> 2 THEN
        RAISE EXCEPTION 'FAIL: staff_id=1 expected 2 rows, got %', v_cnt;
    END IF;
    RAISE NOTICE 'PASS: receptionist with app.staff_id=1 sees % service_request rows', v_cnt;

    -- app.staff_id = 2 -> must see 1 row
    PERFORM set_config('app.staff_id', '2', true);
    SELECT COUNT(*) INTO v_cnt FROM service_request;
    IF v_cnt <> 1 THEN
        RAISE EXCEPTION 'FAIL: staff_id=2 expected 1 row, got %', v_cnt;
    END IF;
    RAISE NOTICE 'PASS: receptionist with app.staff_id=2 sees % service_request row', v_cnt;

    -- Must be blocked from payment table
    BEGIN
        PERFORM * FROM payment LIMIT 1;
        RAISE EXCEPTION 'FAIL: hotel_receptionist should NOT read payment';
    EXCEPTION WHEN insufficient_privilege THEN
        RAISE NOTICE 'PASS: hotel_receptionist blocked from reading payment';
    END;
END
$$;
ROLLBACK;

\echo '=== 3. Testing hotel_restaurant (menu/orders only, blocked from guest/invoice) ==='
BEGIN;
SET LOCAL ROLE hotel_restaurant;

DO $$
DECLARE
    v_cnt INTEGER;
BEGIN
    SELECT COUNT(*) INTO v_cnt FROM menu_item;
    RAISE NOTICE 'PASS: hotel_restaurant can read menu_item (% rows)', v_cnt;

    BEGIN
        PERFORM * FROM guest LIMIT 1;
        RAISE EXCEPTION 'FAIL: hotel_restaurant should NOT read guest';
    EXCEPTION WHEN insufficient_privilege THEN
        RAISE NOTICE 'PASS: hotel_restaurant blocked from reading guest';
    END;

    BEGIN
        PERFORM * FROM invoice LIMIT 1;
        RAISE EXCEPTION 'FAIL: hotel_restaurant should NOT read invoice';
    EXCEPTION WHEN insufficient_privilege THEN
        RAISE NOTICE 'PASS: hotel_restaurant blocked from reading invoice';
    END;
END
$$;
ROLLBACK;
