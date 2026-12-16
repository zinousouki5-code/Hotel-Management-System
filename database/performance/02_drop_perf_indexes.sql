-- =====================================================
-- Hotel Management System — Part C Baseline Reset
-- Drops Part C tuning indexes so BEFORE plans run as Seq Scans.
-- =====================================================

DROP INDEX IF EXISTS idx_service_request_status_date;
DROP INDEX IF EXISTS idx_restaurant_order_stay_date;
DROP INDEX IF EXISTS idx_service_request_tags_gin;

ANALYZE service_request;
ANALYZE restaurant_order;
