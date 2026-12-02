-- =====================================================
-- Hotel Management System
-- 09: Views and Materialized Views
-- =====================================================

-- 1. View: live room availability status
CREATE OR REPLACE VIEW v_room_availability AS
SELECT
    r.room_id,
    r.room_number,
    r.floor_number,
    rt.type_name AS room_type,
    rt.base_price,
    r.room_status,
    r.is_active,
    COALESCE(COUNT(rr.reservation_room_id), 0) AS reservation_count,
    MAX(rr.check_in_date) FILTER (
        WHERE rr.check_in_date <= CURRENT_DATE
          AND rr.check_out_date > CURRENT_DATE
          AND rr.reservation_status IN ('pending', 'confirmed')
    ) AS current_check_in,
    MAX(rr.check_out_date) FILTER (
        WHERE rr.check_in_date <= CURRENT_DATE
          AND rr.check_out_date > CURRENT_DATE
          AND rr.reservation_status IN ('pending', 'confirmed')
    ) AS current_check_out,
    MIN(rr.check_in_date) FILTER (
        WHERE rr.check_in_date > CURRENT_DATE
          AND rr.reservation_status IN ('pending', 'confirmed')
    ) AS next_check_in,
    CASE
        WHEN r.room_status = 'maintenance'    THEN 'maintenance'
        WHEN r.room_status = 'out_of_service' THEN 'out_of_service'
        WHEN r.is_active = FALSE              THEN 'inactive'
        WHEN COUNT(rr.reservation_room_id) FILTER (
            WHERE rr.check_in_date <= CURRENT_DATE
              AND rr.check_out_date > CURRENT_DATE
              AND rr.reservation_status IN ('pending', 'confirmed')
        ) > 0 THEN 'occupied_or_reserved_today'
        WHEN COUNT(rr.reservation_room_id) FILTER (
            WHERE rr.reservation_status IN ('pending', 'confirmed')
        ) > 0 THEN 'upcoming_reservation'
        ELSE 'available'
    END AS availability_status
FROM room r
JOIN room_type rt ON r.room_type_id = rt.room_type_id
LEFT JOIN reservation_room rr
    ON r.room_id = rr.room_id
   AND rr.check_out_date > CURRENT_DATE
   AND rr.reservation_status IN ('pending', 'confirmed')
GROUP BY
    r.room_id, r.room_number, r.floor_number,
    rt.type_name, rt.base_price, r.room_status, r.is_active
ORDER BY r.room_number;

-- 2. View: unified invoice summary (in-house stays + external restaurant orders)
CREATE OR REPLACE VIEW v_invoice_details AS
SELECT
    i.invoice_id,
    CASE
        WHEN i.stay_id IS NOT NULL THEN 'accommodation'
        WHEN i.external_order_id IS NOT NULL THEN 'restaurant'
        ELSE NULL
    END AS invoice_type,
    CASE
        WHEN i.stay_id IS NOT NULL THEN CONCAT(g.first_name, ' ', g.last_name)
        WHEN i.external_order_id IS NOT NULL THEN CONCAT(ec.first_name, ' ', ec.last_name)
        ELSE NULL
    END AS customer_name,
    i.invoice_date,
    i.total_amount,
    COALESCE(SUM(p.amount) FILTER (WHERE p.payment_status = 'completed'), 0) AS total_paid,
    i.total_amount - COALESCE(SUM(p.amount) FILTER (WHERE p.payment_status = 'completed'), 0) AS remaining_amount,
    i.invoice_status
FROM invoice i
LEFT JOIN guest_stay gs ON i.stay_id = gs.stay_id
LEFT JOIN reservation_room rr ON gs.reservation_room_id = rr.reservation_room_id
LEFT JOIN reservation res ON rr.reservation_id = res.reservation_id
LEFT JOIN guest g ON res.guest_id = g.guest_id
LEFT JOIN external_customer ec ON i.external_customer_id = ec.external_customer_id
LEFT JOIN payment p ON i.invoice_id = p.invoice_id
GROUP BY
    i.invoice_id, i.stay_id, i.external_order_id, i.external_customer_id,
    g.first_name, g.last_name, ec.first_name, ec.last_name,
    i.invoice_date, i.total_amount, i.invoice_status;

-- 3. View: guest stay joined with invoice payment balance
CREATE OR REPLACE VIEW v_guest_stay_invoice_details AS
SELECT
    gs.stay_id,
    g.guest_id,
    g.first_name,
    g.last_name,
    g.phone,
    r.room_number,
    rr.check_in_date,
    rr.check_out_date,
    gs.actual_check_in,
    gs.actual_check_out,
    gs.stay_status,
    i.invoice_id,
    i.invoice_date,
    i.total_amount,
    i.invoice_status,
    COALESCE(SUM(p.amount) FILTER (WHERE p.payment_status = 'completed'), 0) AS total_paid,
    COALESCE(i.total_amount, 0) - COALESCE(SUM(p.amount) FILTER (WHERE p.payment_status = 'completed'), 0) AS remaining_amount
FROM guest_stay gs
JOIN reservation_room rr ON gs.reservation_room_id = rr.reservation_room_id
JOIN reservation res ON rr.reservation_id = res.reservation_id
JOIN guest g ON res.guest_id = g.guest_id
JOIN room r ON rr.room_id = r.room_id
LEFT JOIN invoice i ON gs.stay_id = i.stay_id
LEFT JOIN payment p ON i.invoice_id = p.invoice_id
GROUP BY
    gs.stay_id, g.guest_id, g.first_name, g.last_name, g.phone,
    r.room_number, rr.check_in_date, rr.check_out_date,
    gs.actual_check_in, gs.actual_check_out, gs.stay_status,
    i.invoice_id, i.invoice_date, i.total_amount, i.invoice_status;

-- 4. Materialized View: monthly completed payment revenue
CREATE MATERIALIZED VIEW mv_monthly_revenue AS
SELECT
    DATE_TRUNC('month', payment_date)::DATE AS revenue_month,
    SUM(amount) AS total_revenue,
    COUNT(payment_id) AS payment_count
FROM payment
WHERE payment_status = 'completed'
GROUP BY DATE_TRUNC('month', payment_date)::DATE
WITH DATA;

CREATE UNIQUE INDEX uq_mv_monthly_revenue_month
ON mv_monthly_revenue (revenue_month);

-- 5. Materialized View: occupancy rate by room type
CREATE MATERIALIZED VIEW mv_room_occupancy AS
SELECT
    rt.type_name AS room_type,
    COUNT(DISTINCT r.room_id) AS total_rooms,
    COUNT(DISTINCT r.room_id) FILTER (WHERE r.room_status = 'ready' AND r.is_active = TRUE) AS operational_rooms,
    COUNT(DISTINCT r.room_id) FILTER (WHERE gs.stay_status = 'active') AS occupied_rooms,
    ROUND(
        100.0 * COUNT(DISTINCT r.room_id) FILTER (WHERE gs.stay_status = 'active')::NUMERIC
        / NULLIF(COUNT(DISTINCT r.room_id) FILTER (WHERE r.room_status = 'ready' AND r.is_active = TRUE), 0)::NUMERIC,
        2
    ) AS occupancy_rate
FROM room r
JOIN room_type rt ON r.room_type_id = rt.room_type_id
LEFT JOIN reservation_room rr ON r.room_id = rr.room_id
LEFT JOIN guest_stay gs ON rr.reservation_room_id = gs.reservation_room_id
GROUP BY rt.type_name
ORDER BY rt.type_name
WITH DATA;

CREATE UNIQUE INDEX uq_mv_room_occupancy_type
ON mv_room_occupancy (room_type);
