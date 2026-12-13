-- =====================================================
-- Hotel Management System
-- Part C - Steps 2 and 4: the three measured queries
-- Run once BEFORE 09_performance_indexes.sql and once AFTER,
-- then compare the plans, the buffers and the times.
-- =====================================================

\echo '===== Query 1: pending requests of the last 30 days ====='
EXPLAIN (ANALYZE, BUFFERS)
SELECT *
FROM service_request
WHERE request_status = 'pending'
  AND request_date >= CURRENT_DATE - 30;

\echo '===== Query 2: last 20 requests of one receptionist (filtered by RLS) ====='
BEGIN;
SET LOCAL ROLE hotel_receptionist;
SET LOCAL app.staff_id = '5000';
-- No WHERE here: the RLS policy adds assigned_staff_id = 5000.
EXPLAIN (ANALYZE, BUFFERS)
SELECT *
FROM service_request
ORDER BY request_date DESC
LIMIT 20;
ROLLBACK;

\echo '===== Query 3: staff members who speak Japanese ====='
EXPLAIN (ANALYZE, BUFFERS)
SELECT staff_id, first_name, last_name
FROM staff
WHERE languages @> ARRAY['Japanese']::VARCHAR[];

\echo '===== Counter-example: completed = 94% of the rows, the index is not useful ====='
EXPLAIN (ANALYZE, BUFFERS)
SELECT *
FROM service_request
WHERE request_status = 'completed';
