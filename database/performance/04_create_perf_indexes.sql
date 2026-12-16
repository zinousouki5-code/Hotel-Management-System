-- =====================================================
-- Hotel Management System — Part C Performance Indexes
-- Creates 2 composite B-tree indexes + 1 GIN array index.
-- =====================================================

-- 1. Equality + range composite B-tree on service_request
CREATE INDEX IF NOT EXISTS idx_service_request_status_date
ON public.service_request USING BTREE (request_status, request_date);

-- 2. Foreign-key + descending sort B-tree on restaurant_order
CREATE INDEX IF NOT EXISTS idx_restaurant_order_stay_date
ON public.restaurant_order USING BTREE (stay_id, order_date DESC);

-- 3. GIN index for fast array containment (@>) on service_request.request_tags
CREATE INDEX IF NOT EXISTS idx_service_request_tags_gin
ON public.service_request USING GIN (request_tags);

-- Refresh planner statistics after index creation
ANALYZE public.service_request;
ANALYZE public.restaurant_order;
