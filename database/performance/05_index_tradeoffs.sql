-- =====================================================
-- Hotel Management System — Part C Index Trade-Offs
-- Measures:
--   1. Storage overhead (table heap vs B-tree vs GIN sizes)
--   2. Write amplification (20,000 INSERTs WITH vs WITHOUT indexes)
-- =====================================================

\echo '=== 1. STORAGE TRADE-OFF: Table Heap vs Index Disk Size ==='
SELECT
    relname AS table_name,
    pg_size_pretty(pg_relation_size(relid))       AS heap_size,
    pg_size_pretty(pg_indexes_size(relid))        AS total_index_size,
    pg_size_pretty(pg_total_relation_size(relid)) AS total_disk_size,
    ROUND(100.0 * pg_indexes_size(relid) / NULLIF(pg_relation_size(relid), 0), 1) AS index_pct_of_heap
FROM pg_stat_user_tables
WHERE relname IN ('service_request', 'restaurant_order')
ORDER BY relname;

SELECT
    indexrelname AS index_name,
    relname      AS table_name,
    pg_size_pretty(pg_relation_size(indexrelid)) AS index_size
FROM pg_stat_user_indexes
WHERE indexrelname IN (
    'idx_service_request_status_date',
    'idx_restaurant_order_stay_date',
    'idx_service_request_tags_gin'
)
ORDER BY pg_relation_size(indexrelid) DESC;

\echo '=== 2A. WRITE COST WITH INDEXES (20,000 service_request INSERTs, rolled back) ==='
BEGIN;
DO $$
DECLARE
    v_start TIMESTAMP;
    v_ms    NUMERIC;
BEGIN
    v_start := clock_timestamp();

    INSERT INTO service_request (
        stay_id, service_id, assigned_staff_id, request_date,
        quantity, request_status, unit_price, request_tags
    )
    SELECT
        1 + (gs % 4000),
        1 + (gs % 30),
        1 + (gs % 150),
        TIMESTAMP '2026-01-01 09:00:00' + (gs * INTERVAL '1 minute'),
        1,
        CASE WHEN gs % 50 = 0 THEN 'pending' ELSE 'completed' END,
        500.00,
        CASE WHEN gs % 100 = 0 THEN ARRAY['urgent', 'vip']::VARCHAR[] ELSE ARRAY['standard']::VARCHAR[] END
    FROM generate_series(1, 20000) AS gs;

    v_ms := EXTRACT(EPOCH FROM (clock_timestamp() - v_start)) * 1000.0;
    RAISE NOTICE 'WITH B-tree + GIN indexes: 20,000 INSERTs took % ms', ROUND(v_ms, 2);
END
$$;
ROLLBACK;

\echo '=== Dropping Part C service_request indexes temporarily to measure un-indexed write speed ==='
DROP INDEX IF EXISTS idx_service_request_status_date;
DROP INDEX IF EXISTS idx_service_request_tags_gin;

\echo '=== 2B. WRITE COST WITHOUT PART C INDEXES (20,000 INSERTs, rolled back) ==='
BEGIN;
DO $$
DECLARE
    v_start TIMESTAMP;
    v_ms    NUMERIC;
BEGIN
    v_start := clock_timestamp();

    INSERT INTO service_request (
        stay_id, service_id, assigned_staff_id, request_date,
        quantity, request_status, unit_price, request_tags
    )
    SELECT
        1 + (gs % 4000),
        1 + (gs % 30),
        1 + (gs % 150),
        TIMESTAMP '2026-01-01 09:00:00' + (gs * INTERVAL '1 minute'),
        1,
        CASE WHEN gs % 50 = 0 THEN 'pending' ELSE 'completed' END,
        500.00,
        CASE WHEN gs % 100 = 0 THEN ARRAY['urgent', 'vip']::VARCHAR[] ELSE ARRAY['standard']::VARCHAR[] END
    FROM generate_series(1, 20000) AS gs;

    v_ms := EXTRACT(EPOCH FROM (clock_timestamp() - v_start)) * 1000.0;
    RAISE NOTICE 'WITHOUT Part C indexes: 20,000 INSERTs took % ms', ROUND(v_ms, 2);
END
$$;
ROLLBACK;

\echo '=== Restoring Part C indexes so DB stays tuned ==='
CREATE INDEX IF NOT EXISTS idx_service_request_status_date
ON public.service_request USING BTREE (request_status, request_date);

CREATE INDEX IF NOT EXISTS idx_service_request_tags_gin
ON public.service_request USING GIN (request_tags);

ANALYZE public.service_request;
