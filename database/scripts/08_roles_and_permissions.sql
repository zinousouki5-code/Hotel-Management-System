-- ============================================
-- 08 - Roles and Permissions
-- Hotel Management System
-- ============================================

-- 1. Create roles if they do not exist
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

-- 2. Manager permissions
GRANT SELECT, INSERT, UPDATE, DELETE
ON ALL TABLES IN SCHEMA public
TO hotel_manager;

GRANT USAGE, SELECT
ON ALL SEQUENCES IN SCHEMA public
TO hotel_manager;

REVOKE INSERT, UPDATE, DELETE
ON v_guest_stay_invoice_details,
   v_invoice_details,
   v_room_availability
FROM hotel_manager;

-- 3. Receptionist permissions
GRANT SELECT ON room, room_type
TO hotel_receptionist;

GRANT SELECT, INSERT, UPDATE
ON guest, reservation, reservation_room, guest_stay
TO hotel_receptionist;

GRANT SELECT ON service_request
TO hotel_receptionist;

GRANT USAGE, SELECT
ON ALL SEQUENCES IN SCHEMA public
TO hotel_receptionist;

-- 4. Restaurant permissions
GRANT SELECT
ON menu_category, menu_item, restaurant_order, order_item
TO hotel_restaurant;

GRANT INSERT, UPDATE
ON restaurant_order, order_item
TO hotel_restaurant;

GRANT USAGE, SELECT
ON ALL SEQUENCES IN SCHEMA public
TO hotel_restaurant;
