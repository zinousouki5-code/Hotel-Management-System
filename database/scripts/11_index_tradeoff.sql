-- =====================================================
-- Hotel Management System
-- Part C - Step 5: the cost of the indexes
-- Run before and after 09_performance_indexes.sql.
-- =====================================================

\echo '===== Storage ====='
SELECT relname AS table_name,
       pg_size_pretty(pg_relation_size(relid)) AS table_size,
       pg_size_pretty(pg_indexes_size(relid))  AS all_indexes_size
FROM pg_stat_user_tables
WHERE relname IN ('service_request', 'staff');

SELECT indexrelname AS index_name,
       pg_size_pretty(pg_relation_size(indexrelid)) AS index_size
FROM pg_stat_user_indexes
WHERE relname IN ('service_request', 'staff')
ORDER BY relname, indexrelname;

\echo '===== Write cost: insert 50,000 requests (rolled back) ====='
BEGIN;
EXPLAIN (ANALYZE, BUFFERS)
INSERT INTO service_request (stay_id, service_id, assigned_staff_id, request_date, quantity, request_status, unit_price)
SELECT stay_id, service_id, assigned_staff_id, CURRENT_TIMESTAMP, quantity, request_status, unit_price
FROM service_request
WHERE request_id BETWEEN 1001 AND 51000;
ROLLBACK;

-- Remove the rolled back rows.
VACUUM service_request;
