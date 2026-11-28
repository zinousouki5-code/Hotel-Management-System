
-- ============================================================
-- Hotel Management System
-- Performance Evaluation Tests
-- PostgreSQL
--
-- Run with:
-- EXPLAIN ANALYZE
--
-- These queries were evaluated before and after indexing.
-- ============================================================

-- TEST 1: Search by request status
-- Evaluates filtering using request_status.
EXPLAIN ANALYZE
SELECT *
FROM service_request
WHERE request_status = 'completed';


-- TEST 2: Search by request status and date range
-- Evaluates the composite B-tree index.
EXPLAIN ANALYZE
SELECT *
FROM service_request
WHERE request_status = 'completed'
  AND request_date >= TIMESTAMP '2020-06-01'
  AND request_date < TIMESTAMP '2020-07-01';


-- TEST 3: Search inside the staff languages array
-- Evaluates the GIN index.
EXPLAIN ANALYZE
SELECT staff_id, first_name, last_name
FROM staff
WHERE languages @> ARRAY['English']::VARCHAR[];
