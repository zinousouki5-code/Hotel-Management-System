-- =====================================================
-- Hotel Management System — Part C Benchmark Queries
-- Run BEFORE 04_create_perf_indexes.sql and AGAIN AFTER
-- to compare EXPLAIN (ANALYZE, BUFFERS) plans & timings.
-- =====================================================

\echo '=== QUERY 1: Pending service requests in June 2025 (Composite B-tree) ==='
EXPLAIN (ANALYZE, BUFFERS)
SELECT request_id, stay_id, service_id, assigned_staff_id, request_date
FROM service_request
WHERE request_status = 'pending'
  AND request_date >= TIMESTAMP '2025-06-01'
  AND request_date <  TIMESTAMP '2025-07-01';

\echo '=== QUERY 2: Order history for stay_id = 1250 newest-first (FK + Sort B-tree) ==='
EXPLAIN (ANALYZE, BUFFERS)
SELECT order_id, order_date, order_status, order_type
FROM restaurant_order
WHERE stay_id = 1250
ORDER BY order_date DESC;

\echo '=== QUERY 3: Urgent VIP service requests across 300k rows (GIN Array) ==='
EXPLAIN (ANALYZE, BUFFERS)
SELECT request_id, stay_id, request_date, request_status, request_tags
FROM service_request
WHERE request_tags @> ARRAY['urgent', 'vip']::VARCHAR[];
