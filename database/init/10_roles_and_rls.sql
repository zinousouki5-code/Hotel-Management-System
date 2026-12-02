-- =====================================================
-- Hotel Management System
-- 10: Security Model — Roles, GRANT/REVOKE, and RLS
-- =====================================================

-- 1. Lock down default PUBLIC privileges
REVOKE ALL ON ALL TABLES IN SCHEMA public FROM PUBLIC;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM PUBLIC;
REVOKE ALL ON PROCEDURE check_in_guest(INTEGER) FROM PUBLIC;

-- 2. Create three domain roles (NOLOGIN; exercised via SET ROLE in tests/demos)
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'hotel_manager') THEN
        CREATE ROLE hotel_manager NOLOGIN;
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'hotel_receptionist') THEN
        CREATE ROLE hotel_receptionist NOLOGIN;
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'hotel_restaurant') THEN
        CREATE ROLE hotel_restaurant NOLOGIN;
    END IF;
END
$$;

-- 3. Manager role: full operational access, read-only views/MVs and audit logs
GRANT SELECT, INSERT, UPDATE, DELETE
ON ALL TABLES IN SCHEMA public
TO hotel_manager;

GRANT USAGE, SELECT
ON ALL SEQUENCES IN SCHEMA public
TO hotel_manager;

REVOKE INSERT, UPDATE, DELETE
ON hotel_audit_log,
   reservation_audit_log,
   payment_audit_log,
   v_room_availability,
   v_invoice_details,
   v_guest_stay_invoice_details
FROM hotel_manager;

GRANT SELECT
ON mv_monthly_revenue, mv_room_occupancy
TO hotel_manager;

GRANT EXECUTE ON PROCEDURE check_in_guest(INTEGER) TO hotel_manager;

-- 4. Receptionist role: front-desk bookings, check-in, and own service requests
GRANT SELECT
ON room, room_type, v_room_availability, service_request
TO hotel_receptionist;

GRANT SELECT, INSERT, UPDATE
ON guest, reservation, reservation_room, guest_stay
TO hotel_receptionist;

GRANT USAGE, SELECT
ON SEQUENCE
    guest_guest_id_seq,
    reservation_reservation_id_seq,
    reservation_room_reservation_room_id_seq,
    guest_stay_stay_id_seq
TO hotel_receptionist;

GRANT EXECUTE ON PROCEDURE check_in_guest(INTEGER) TO hotel_receptionist;

-- 5. Restaurant role: menu reading and order entry only (no guest/billing access)
GRANT SELECT
ON menu_category, menu_item, restaurant_order, order_item
TO hotel_restaurant;

GRANT INSERT, UPDATE
ON restaurant_order, order_item
TO hotel_restaurant;

GRANT USAGE, SELECT
ON SEQUENCE
    restaurant_order_order_id_seq,
    order_item_order_item_id_seq
TO hotel_restaurant;

-- 6. Row-Level Security (RLS) on service_request
ALTER TABLE service_request ENABLE ROW LEVEL SECURITY;

-- Managers can view and manage all service requests
CREATE POLICY manager_all_service_requests
ON service_request
FOR ALL
TO hotel_manager
USING (true)
WITH CHECK (true);

-- Receptionists/staff only see service requests assigned to their app.staff_id
CREATE POLICY staff_own_service_requests
ON service_request
FOR SELECT
TO hotel_receptionist
USING (
    assigned_staff_id = NULLIF(current_setting('app.staff_id', true), '')::INTEGER
);
