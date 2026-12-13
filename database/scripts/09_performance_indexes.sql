-- =====================================================
-- Hotel Management System
-- Part C - Step 3: indexes evaluated in the performance study
-- Run after 08_generate_volume.sql and after a first run of
-- 10_performance_tests.sql (the "before" measure).
-- IF NOT EXISTS makes this script safe to rerun.
-- =====================================================

-- Query 1 - composite B-tree: equality column first (status),
-- then the range column (date).
CREATE INDEX IF NOT EXISTS idx_service_request_status_date
ON service_request USING BTREE (request_status, request_date);

-- Query 2 - B-tree on the column used by the RLS policy.
-- Without it, every receptionist query reads the whole table.
CREATE INDEX IF NOT EXISTS idx_service_request_staff
ON service_request USING BTREE (assigned_staff_id);

-- Query 3 - GIN: one entry per array element, for languages @> ARRAY[...].
CREATE INDEX IF NOT EXISTS idx_staff_languages_gin
ON staff USING GIN (languages);

-- Refresh planner statistics after creating the indexes.
ANALYZE service_request;
ANALYZE staff;
