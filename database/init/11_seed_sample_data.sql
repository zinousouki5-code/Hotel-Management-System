-- =====================================================
-- Hotel Management System
-- 11: Clean Reference & Sample Data Seed
-- Uses relative dates (CURRENT_DATE) so demos work on any day.
-- =====================================================

-- 1. Room Types (IDs 1..3)
INSERT INTO room_type (type_name, description, max_capacity, base_price) VALUES
    ('Single', 'Cozy single room for solo travelers', 1, 5000.00),
    ('Double', 'Spacious double room for two guests', 2, 8000.00),
    ('Suite',  'Luxury suite for up to four guests',  4, 15000.00);

-- 2. Rooms (IDs 1..8)
INSERT INTO room (room_number, floor_number, room_type_id, room_status, is_active) VALUES
    ('101', 1, 1, 'ready',       TRUE),
    ('102', 1, 1, 'ready',       TRUE),
    ('103', 1, 1, 'ready',       TRUE),
    ('201', 2, 2, 'ready',       TRUE),
    ('202', 2, 2, 'ready',       TRUE),
    ('203', 2, 2, 'ready',       TRUE),
    ('301', 3, 3, 'ready',       TRUE),
    ('302', 3, 3, 'maintenance', TRUE);

-- 3. Guests (IDs 1..5, using composite address_type)
INSERT INTO guest (first_name, last_name, email, phone, nationality, identity_number, address) VALUES
    ('Ahmed',  'Benali',   'ahmed.benali@example.com',   '0550000001', 'Algerian', 'ID-DZ-1001', ROW('Rue Didouche Mourad', 'Constantine', '25000', 'Algeria')::address_type),
    ('Sara',   'Mansouri', 'sara.mansouri@example.com',  '0550000002', 'Algerian', 'ID-DZ-1002', ROW('Rue des Freres',      'Constantine', '25000', 'Algeria')::address_type),
    ('Yacine', 'Khelifi',  'yacine.khelifi@example.com', '0550000003', 'Algerian', 'ID-DZ-1003', ROW('Boulevard Mohamed V', 'Algiers',     '16000', 'Algeria')::address_type),
    ('Nadia',  'Bouzid',   'nadia.bouzid@example.com',   '0550000004', 'Algerian', 'ID-DZ-1004', ROW('Avenue de l''ALN',    'Oran',        '31000', 'Algeria')::address_type),
    ('Omar',   'Haddad',   'omar.haddad@example.com',    '0550000005', 'Algerian', 'ID-DZ-1005', ROW('Rue de la Liberte',   'Annaba',      '23000', 'Algeria')::address_type);

-- 4. External Restaurant Customers (IDs 1..2)
INSERT INTO external_customer (first_name, last_name, phone, email) VALUES
    ('Karim', 'Mansouri', '0550000010', 'karim.walkin@example.com'),
    ('Lina',  'Merabet',  '0550000011', 'lina.walkin@example.com');

-- 5. Staff (IDs 1..4, using VARCHAR[] languages array)
INSERT INTO staff (first_name, last_name, email, phone, job_title, is_active, languages) VALUES
    ('Amine',  'Boudiaf', 'amine.staff@hotel.local',  '0661000001', 'Receptionist', TRUE, ARRAY['Arabic', 'French', 'English']::VARCHAR[]),
    ('Salma',  'Ziani',   'salma.staff@hotel.local',  '0661000002', 'Housekeeping', TRUE, ARRAY['Arabic', 'French']::VARCHAR[]),
    ('Riad',   'Toumi',   'riad.staff@hotel.local',   '0661000003', 'Waiter',       TRUE, ARRAY['Arabic', 'English']::VARCHAR[]),
    ('Meriem', 'Rahmani', 'meriem.staff@hotel.local', '0661000004', 'Manager',      TRUE, ARRAY['Arabic', 'French', 'English', 'Spanish']::VARCHAR[]);

-- 6. Hotel Services (IDs 1..4)
INSERT INTO hotel_service (service_name, description, service_price, is_available) VALUES
    ('Room Cleaning',   'Extra daily room cleaning and linen refresh', 500.00,  TRUE),
    ('Laundry Service', 'Wash, press, and fold laundry bag',           300.00,  TRUE),
    ('Airport Shuttle', 'Private transfer to/from Mohamed Boudiaf',    2000.00, TRUE),
    ('Spa Access',      'Full-day sauna and hammam pass',              2500.00, TRUE);

-- 7. Menu Categories (IDs 1..3) and Menu Items (IDs 1..6)
INSERT INTO menu_category (category_name, description) VALUES
    ('Starters',        'Salads and warm appetizers'),
    ('Main Dishes',     'Grilled and traditional Algerian mains'),
    ('Drinks & Sweets', 'Fresh juices and desserts');

INSERT INTO menu_item (category_id, item_name, description, price, is_available) VALUES
    (1, 'Caesar Salad',       'Romaine lettuce, grilled chicken strips, parmesan', 800.00,  TRUE),
    (1, 'Chorba Frik',        'Traditional Algerian cracked-wheat soup',           600.00,  TRUE),
    (2, 'Grilled Chicken',    'Herb-marinated chicken served with saffron rice',   1200.00, TRUE),
    (2, 'Beef Tagine',        'Slow-cooked beef with prunes and almonds',          1800.00, TRUE),
    (3, 'Fresh Orange Juice', 'Cold-pressed seasonal oranges',                     400.00,  TRUE),
    (3, 'Chocolate Cake',     'Warm dark chocolate fondant',                       600.00,  TRUE);

-- 8. Reservations (IDs 1..5; triggers auto-log creation to reservation_audit_log)
INSERT INTO reservation (guest_id, booking_date, reservation_status) VALUES
    (1, CURRENT_DATE - 5, 'confirmed'),
    (2, CURRENT_DATE - 4, 'confirmed'),
    (3, CURRENT_DATE - 2, 'confirmed'),
    (4, CURRENT_DATE - 1, 'pending'),
    (5, CURRENT_DATE - 3, 'cancelled');

-- 9. Reservation Rooms (IDs 1..5)
-- Note: rr 3 is confirmed for today and NOT checked in yet -> ready for live check_in_guest(3) demo!
-- Note: rr 5 is cancelled -> proves cancelled bookings do not block Room 202.
INSERT INTO reservation_room (reservation_id, room_id, check_in_date, check_out_date, agreed_nightly_price) VALUES
    (1, 1, CURRENT_DATE - 2, CURRENT_DATE + 2, 5000.00),
    (2, 4, CURRENT_DATE - 1, CURRENT_DATE + 3, 8000.00),
    (3, 7, CURRENT_DATE,     CURRENT_DATE + 3, 15000.00),
    (4, 2, CURRENT_DATE + 5, CURRENT_DATE + 8, 5000.00),
    (5, 5, CURRENT_DATE,     CURRENT_DATE + 2, 8000.00);

-- 10. Guest Stays (IDs 1..2 for rr 1 and rr 2)
INSERT INTO guest_stay (reservation_room_id, actual_check_in, stay_status) VALUES
    (1, CURRENT_TIMESTAMP - INTERVAL '2 days', 'active'),
    (2, CURRENT_TIMESTAMP - INTERVAL '1 day',  'active');

-- 11. Service Requests (IDs 1..3; staff 1 has 2 rows, staff 2 has 1 row for RLS demo)
INSERT INTO service_request (stay_id, service_id, assigned_staff_id, request_date, quantity, request_status, unit_price, request_tags) VALUES
    (1, 1, 1, CURRENT_TIMESTAMP - INTERVAL '1 day',   1, 'completed',   500.00,  ARRAY['eco_friendly']::VARCHAR[]),
    (2, 2, 1, CURRENT_TIMESTAMP - INTERVAL '4 hours', 2, 'pending',     300.00,  ARRAY['express']::VARCHAR[]),
    (1, 4, 2, CURRENT_TIMESTAMP - INTERVAL '2 hours', 1, 'in_progress', 2500.00, ARRAY['vip', 'urgent']::VARCHAR[]);

-- 12. Restaurant Orders (IDs 1..2) and Order Items (IDs 1..3)
INSERT INTO restaurant_order (stay_id, external_customer_id, handled_by_staff_id, order_date, order_status, order_type) VALUES
    (1,    NULL, 3, CURRENT_TIMESTAMP - INTERVAL '1 day',   'served', 'room_service'),
    (NULL, 1,    3, CURRENT_TIMESTAMP - INTERVAL '3 hours', 'served', 'dine_in');

INSERT INTO order_item (order_id, item_id, quantity, unit_price) VALUES
    (1, 3, 2, 1200.00),
    (1, 5, 2, 400.00),
    (2, 4, 2, 1800.00);

-- 13. Invoices (IDs 1..2) & Invoice Items (triggers calculate total_amount automatically)
INSERT INTO invoice (stay_id, external_customer_id, external_order_id, invoice_date, invoice_status) VALUES
    (1,    NULL, NULL, CURRENT_DATE, 'issued'),
    (NULL, 1,    2,    CURRENT_DATE, 'issued');

INSERT INTO invoice_item (invoice_id, reservation_room_id, order_item_id, request_id, description, item_type, quantity, unit_price, line_total) VALUES
    (1, 1,    NULL, NULL, 'Room 101 accommodation (4 nights)', 'accommodation', 4, 5000.00, 20000.00),
    (1, NULL, 1,    NULL, 'Grilled Chicken x2 (room service)',  'restaurant',    2, 1200.00, 2400.00),
    (1, NULL, NULL, 1,    'Room Cleaning service',              'service',       1, 500.00,  500.00),
    (2, NULL, 3,    NULL, 'Beef Tagine x2 (dine-in)',           'restaurant',    2, 1800.00, 3600.00);

-- 14. Payments (triggers validate no overpayment, update invoice_status, and log to payment_audit_log)
-- Invoice 1 total = 22900.00 -> paid in two installments -> status becomes 'paid'
-- Invoice 2 total = 3600.00  -> partial payment 1600.00   -> status becomes 'partially_paid' (2000.00 remaining)
INSERT INTO payment (invoice_id, amount, payment_method, payment_status) VALUES
    (1, 10000.00, 'card', 'completed'),
    (1, 12900.00, 'cash', 'completed'),
    (2, 1600.00,  'cash', 'completed');

-- 15. Populate Materialized Views with the seeded data
REFRESH MATERIALIZED VIEW mv_monthly_revenue;
REFRESH MATERIALIZED VIEW mv_room_occupancy;
