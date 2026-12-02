-- =====================================================
-- Hotel Management System
-- 04: Restaurant Tables
-- =====================================================

-- 1. MENU_CATEGORY
CREATE TABLE menu_category (
    category_id   INTEGER GENERATED ALWAYS AS IDENTITY,
    category_name VARCHAR(50) NOT NULL,
    description   TEXT,

    CONSTRAINT pk_menu_category
        PRIMARY KEY (category_id),

    CONSTRAINT uq_menu_category_name
        UNIQUE (category_name)
);

-- 2. MENU_ITEM
CREATE TABLE menu_item (
    item_id      INTEGER GENERATED ALWAYS AS IDENTITY,
    category_id  INTEGER       NOT NULL,
    item_name    VARCHAR(100)  NOT NULL,
    description  TEXT,
    price        NUMERIC(10,2) NOT NULL,
    is_available BOOLEAN       NOT NULL DEFAULT TRUE,

    CONSTRAINT pk_menu_item
        PRIMARY KEY (item_id),

    CONSTRAINT fk_menu_item_category
        FOREIGN KEY (category_id)
        REFERENCES menu_category(category_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT chk_menu_item_price
        CHECK (price >= 0)
);

-- 3. RESTAURANT_ORDER
CREATE TABLE restaurant_order (
    order_id             INTEGER GENERATED ALWAYS AS IDENTITY,
    stay_id              INTEGER,
    external_customer_id INTEGER,
    handled_by_staff_id  INTEGER,
    order_date           TIMESTAMP   NOT NULL DEFAULT CURRENT_TIMESTAMP,
    order_status         VARCHAR(20) NOT NULL DEFAULT 'pending',
    order_type           VARCHAR(30) NOT NULL,

    CONSTRAINT pk_restaurant_order
        PRIMARY KEY (order_id),

    CONSTRAINT fk_restaurant_order_stay
        FOREIGN KEY (stay_id)
        REFERENCES guest_stay(stay_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT fk_restaurant_order_external_customer
        FOREIGN KEY (external_customer_id)
        REFERENCES external_customer(external_customer_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT chk_restaurant_order_owner
        CHECK (
            (stay_id IS NOT NULL AND external_customer_id IS NULL)
            OR
            (stay_id IS NULL AND external_customer_id IS NOT NULL)
        ),

    CONSTRAINT chk_restaurant_order_status
        CHECK (order_status IN ('pending', 'preparing', 'ready', 'served', 'cancelled')),

    CONSTRAINT chk_restaurant_order_type
        CHECK (order_type IN ('dine_in', 'room_service', 'takeaway', 'external'))
);

-- 4. ORDER_ITEM
CREATE TABLE order_item (
    order_item_id INTEGER GENERATED ALWAYS AS IDENTITY,
    order_id      INTEGER       NOT NULL,
    item_id       INTEGER       NOT NULL,
    quantity      INTEGER       NOT NULL,
    unit_price    NUMERIC(10,2) NOT NULL,

    CONSTRAINT pk_order_item
        PRIMARY KEY (order_item_id),

    CONSTRAINT fk_order_item_order
        FOREIGN KEY (order_id)
        REFERENCES restaurant_order(order_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT fk_order_item_menu_item
        FOREIGN KEY (item_id)
        REFERENCES menu_item(item_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT chk_order_item_quantity
        CHECK (quantity > 0),

    CONSTRAINT chk_order_item_price
        CHECK (unit_price >= 0)
);
