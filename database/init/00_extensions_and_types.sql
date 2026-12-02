-- =====================================================
-- Hotel Management System
-- 00: Extensions and Object-Relational Types
-- =====================================================

-- Required for EXCLUDE USING GIST on (room_id, daterange)
CREATE EXTENSION IF NOT EXISTS btree_gist;

-- Composite type for structured guest addresses (Chapter 3 OR feature)
CREATE TYPE address_type AS (
    street      VARCHAR(150),
    city        VARCHAR(100),
    postal_code VARCHAR(20),
    country     VARCHAR(100)
);
