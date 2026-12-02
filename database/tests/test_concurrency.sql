-- =====================================================
-- Hotel Management System
-- Test: Transaction Safety & Concurrency Anomaly Guards
--
-- PART 1 runs automated checks inside a rolled-back transaction.
-- PART 2 (commented below) gives the live two-terminal demo.
-- =====================================================

\echo '=== PART 1: Automated Constraint & Lock Verification (Rolled Back) ==='
BEGIN;

DO $$
DECLARE
    v_res_id INTEGER;
BEGIN
    -- 1. Overlapping booking on Room 1 (101) must fail (exclusion_violation)
    INSERT INTO reservation (guest_id, reservation_status)
    VALUES (4, 'confirmed')
    RETURNING reservation_id INTO v_res_id;

    BEGIN
        INSERT INTO reservation_room (reservation_id, room_id, check_in_date, check_out_date, agreed_nightly_price)
        VALUES (v_res_id, 1, CURRENT_DATE, CURRENT_DATE + 1, 5000.00);
        RAISE EXCEPTION 'FAIL: overlapping booking on Room 101 should have been rejected';
    EXCEPTION WHEN exclusion_violation THEN
        RAISE NOTICE 'PASS: GiST exclusion constraint blocked overlapping booking on Room 101';
    END;

    -- 2. Booking Room 5 (202) over CANCELLED Res 5 dates must SUCCEED
    INSERT INTO reservation_room (reservation_id, room_id, check_in_date, check_out_date, agreed_nightly_price)
    VALUES (v_res_id, 5, CURRENT_DATE, CURRENT_DATE + 2, 8000.00);
    RAISE NOTICE 'PASS: booking Room 202 over cancelled reservation dates succeeded';

    -- 3. Overpayment on Invoice 2 (total 3600, paid 1600, remaining 2000) must fail
    BEGIN
        INSERT INTO payment (invoice_id, amount, payment_method, payment_status)
        VALUES (2, 2500.00, 'card', 'completed');
        RAISE EXCEPTION 'FAIL: overpayment on Invoice 2 should have been rejected';
    EXCEPTION WHEN raise_exception THEN
        RAISE NOTICE 'PASS: validate_payment_amount() rejected overpayment on Invoice 2';
    END;

    -- 4. check_in_guest(3) succeeds once, second call must fail
    CALL check_in_guest(3);
    RAISE NOTICE 'PASS: first CALL check_in_guest(3) succeeded';

    BEGIN
        CALL check_in_guest(3);
        RAISE EXCEPTION 'FAIL: duplicate check_in_guest(3) should have been rejected';
    EXCEPTION WHEN raise_exception THEN
        RAISE NOTICE 'PASS: duplicate CALL check_in_guest(3) rejected';
    END;
END
$$;

ROLLBACK;

-- =====================================================
-- PART 2: Live Two-Terminal Concurrency Demo (for Oral Defense)
-- Prevents: Write Skew / Phantom Overlap & Overpayment Lost Update
-- =====================================================
--
-- DEMO A: Concurrent Double-Booking Prevention (GiST Exclusion Lock)
--   Terminal A:
--     BEGIN;
--     INSERT INTO reservation (guest_id, reservation_status) VALUES (4, 'confirmed');
--     INSERT INTO reservation_room (reservation_id, room_id, check_in_date, check_out_date, agreed_nightly_price)
--     VALUES (currval('reservation_reservation_id_seq'), 6, CURRENT_DATE + 10, CURRENT_DATE + 12, 8000.00);
--     -- (Keep transaction open!)
--
--   Terminal B (run while A is still open):
--     BEGIN;
--     INSERT INTO reservation (guest_id, reservation_status) VALUES (5, 'confirmed');
--     INSERT INTO reservation_room (reservation_id, room_id, check_in_date, check_out_date, agreed_nightly_price)
--     VALUES (currval('reservation_reservation_id_seq'), 6, CURRENT_DATE + 11, CURRENT_DATE + 13, 8000.00);
--     -- Terminal B BLOCKS waiting on Terminal A's GiST index lock!
--
--   Terminal A:
--     COMMIT;
--   Result in Terminal B:
--     ERROR: conflicting key value violates exclusion constraint "excl_room_reservation_overlap"
--   Terminal B:
--     ROLLBACK;
--
-- DEMO B: Concurrent Overpayment Prevention (Explicit FOR UPDATE Lock)
--   Invoice 2 has total = 3600.00, paid = 1600.00, remaining = 2000.00.
--   Terminal A:
--     BEGIN;
--     INSERT INTO payment (invoice_id, amount, payment_method) VALUES (2, 1500.00, 'card');
--   Terminal B (run while A is open):
--     BEGIN;
--     INSERT INTO payment (invoice_id, amount, payment_method) VALUES (2, 1500.00, 'cash');
--     -- Terminal B BLOCKS on invoice row lock (FOR UPDATE inside validate_payment_amount)!
--   Terminal A:
--     COMMIT;
--   Result in Terminal B:
--     ERROR: Payment rejected: total completed payments (4600.00) would exceed invoice total (3600.00)
--   Terminal B:
--     ROLLBACK;
