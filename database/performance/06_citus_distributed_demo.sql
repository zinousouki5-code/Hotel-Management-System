-- =====================================================
-- Hotel Management System — Optional Bonus: Citus Distribution
-- Start cluster: docker compose --profile citus up -d
-- Run on coordinator (port 5433):
--   docker compose exec citus_coordinator psql -U hotel_admin -d hotel_management -f /performance/06_citus_distributed_demo.sql
--
-- Compares distributed Citus execution (2 workers, 32 shards)
-- against single-node PostgreSQL 18 on 300,000 service requests.
-- =====================================================

CREATE EXTENSION IF NOT EXISTS citus;

-- 1. Register worker nodes idempotently
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_dist_node WHERE nodename = 'citus_worker_1') THEN
        PERFORM citus_add_node('citus_worker_1', 5432);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_dist_node WHERE nodename = 'citus_worker_2') THEN
        PERFORM citus_add_node('citus_worker_2', 5432);
    END IF;
END
$$;

\echo '=== 1. Active Citus Worker Nodes ==='
SELECT * FROM citus_get_active_worker_nodes();

-- 2. Create reference lookup table & distributed hot event table
DROP TABLE IF EXISTS citus_service_request;
DROP TABLE IF EXISTS citus_hotel_service;

CREATE TABLE citus_hotel_service (
    service_id   INTEGER PRIMARY KEY,
    service_name VARCHAR(100) NOT NULL
);

-- Citus distributed tables require the distribution column (stay_id) in the PRIMARY KEY
CREATE TABLE citus_service_request (
    request_id        INTEGER       NOT NULL,
    stay_id           INTEGER       NOT NULL,
    service_id        INTEGER       NOT NULL,
    assigned_staff_id INTEGER       NOT NULL,
    request_date      TIMESTAMP     NOT NULL,
    quantity          INTEGER       NOT NULL,
    request_status    VARCHAR(20)   NOT NULL,
    unit_price        NUMERIC(10,2) NOT NULL,
    request_tags      VARCHAR[]     NOT NULL DEFAULT '{}',
    PRIMARY KEY (stay_id, request_id)
);

SELECT create_reference_table('citus_hotel_service');
SELECT create_distributed_table('citus_service_request', 'stay_id');

-- 3. Populate 30 reference services + 300,000 distributed service requests
INSERT INTO citus_hotel_service (service_id, service_name)
SELECT gs, 'Hotel Service #' || gs
FROM generate_series(1, 30) AS gs;

INSERT INTO citus_service_request (
    request_id, stay_id, service_id, assigned_staff_id,
    request_date, quantity, request_status, unit_price, request_tags
)
SELECT
    gs,
    1 + (gs % 4950),
    1 + (gs % 30),
    1 + (gs % 150),
    TIMESTAMP '2020-01-01 08:00:00' + ((gs % 2490) * INTERVAL '1 day') + ((gs % 14) * INTERVAL '1 hour'),
    1 + (gs % 3),
    CASE
        WHEN (gs % 50) = 0        THEN 'pending'
        WHEN (gs % 50) IN (1, 2)  THEN 'in_progress'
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

CREATE INDEX idx_citus_sr_status_date ON citus_service_request USING BTREE (request_status, request_date);
CREATE INDEX idx_citus_sr_tags_gin    ON citus_service_request USING GIN (request_tags);
ANALYZE citus_hotel_service;
ANALYZE citus_service_request;

\echo '=== 2. Shard Distribution Across Workers ==='
SELECT nodename, COUNT(*) AS shard_count
FROM citus_shards
WHERE table_name = 'citus_service_request'::regclass
GROUP BY nodename
ORDER BY nodename;

\echo '=== 3A. Distributed Cross-Shard Aggregation (Join with Reference Table) ==='
EXPLAIN (ANALYZE, BUFFERS)
SELECT
    hs.service_name,
    sr.request_status,
    COUNT(*) AS total_requests,
    SUM(sr.quantity * sr.unit_price) AS total_revenue
FROM citus_service_request sr
JOIN citus_hotel_service hs ON sr.service_id = hs.service_id
GROUP BY hs.service_name, sr.request_status
ORDER BY total_revenue DESC
LIMIT 10;

\echo '=== 3B. Single-Shard Routed Lookup (Co-located on stay_id = 1250) ==='
EXPLAIN (ANALYZE, BUFFERS)
SELECT request_id, service_id, request_date, request_status, unit_price
FROM citus_service_request
WHERE stay_id = 1250
ORDER BY request_date DESC;
