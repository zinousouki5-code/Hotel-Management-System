-- Hotel Management System
-- Performance indexes
-- PostgreSQL
--
-- Creates the indexes evaluated in the performance tests:
--   1. B-tree composite index on service_request
--   2. GIN index on staff.languages
--
-- IF NOT EXISTS makes this script safe to rerun.
-- ============================================================

-- B-tree: supports filtering by request status and request date.
CREATE INDEX IF NOT EXISTS idx_service_request_status_date
ON public.service_request USING BTREE (request_status, request_date);

-- GIN: supports array containment searches on staff languages,
-- for example: WHERE languages @> ARRAY['English']::VARCHAR[].
CREATE INDEX IF NOT EXISTS idx_staff_languages_gin
ON public.staff USING GIN (languages);

-- Refresh planner statistics after creating the indexes.
ANALYZE public.service_request;
ANALYZE public.staff;
