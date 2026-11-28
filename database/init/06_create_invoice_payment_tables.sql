
-- =====================================================
-- GROUP 6: INVOICE, INVOICE_ITEM, PAYMENT
-- =====================================================

-- 1. INVOICE
CREATE TABLE invoice (
    invoice_id INTEGER GENERATED ALWAYS AS IDENTITY,

    stay_id INTEGER,
    external_customer_id INTEGER,
    external_order_id INTEGER,

    invoice_date DATE NOT NULL DEFAULT CURRENT_DATE,
    total_amount NUMERIC(10,2) NOT NULL DEFAULT 0,
    invoice_status VARCHAR(20) NOT NULL DEFAULT 'draft',

    CONSTRAINT pk_invoice
        PRIMARY KEY (invoice_id),

    CONSTRAINT fk_invoice_stay
        FOREIGN KEY (stay_id)
        REFERENCES guest_stay(stay_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,

    CONSTRAINT fk_invoice_external_customer
        FOREIGN KEY (external_customer_id)
        REFERENCES external_customer(external_customer_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,

    CONSTRAINT fk_invoice_external_order
        FOREIGN KEY (external_order_id)
        REFERENCES restaurant_order(order_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,

    CONSTRAINT uq_invoice_stay
        UNIQUE (stay_id),

    CONSTRAINT uq_invoice_external_order
        UNIQUE (external_order_id),

    CONSTRAINT chk_invoice_owner
        CHECK (
            (stay_id IS NOT NULL
             AND external_customer_id IS NULL
             AND external_order_id IS NULL)
            OR
            (stay_id IS NULL
             AND external_customer_id IS NOT NULL
             AND external_order_id IS NOT NULL)
        ),

    CONSTRAINT chk_invoice_total
        CHECK (total_amount >= 0),

    CONSTRAINT chk_invoice_status
        CHECK (
            invoice_status IN (
                'draft',
                'issued',
                'partially_paid',
                'paid',
                'cancelled'
            )
        )
);


-- 2. INVOICE_ITEM
CREATE TABLE invoice_item (
    invoice_item_id INTEGER GENERATED ALWAYS AS IDENTITY,

    invoice_id INTEGER NOT NULL,

    reservation_room_id INTEGER,
    order_item_id INTEGER,
    request_id INTEGER,

    description TEXT NOT NULL,
    item_type VARCHAR(20) NOT NULL,

    quantity INTEGER NOT NULL,
    unit_price NUMERIC(10,2) NOT NULL,
    line_total NUMERIC(10,2) NOT NULL,

    CONSTRAINT pk_invoice_item
        PRIMARY KEY (invoice_item_id),

    CONSTRAINT fk_invoice_item_invoice
        FOREIGN KEY (invoice_id)
        REFERENCES invoice(invoice_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,

    CONSTRAINT fk_invoice_item_reservation_room
        FOREIGN KEY (reservation_room_id)
        REFERENCES reservation_room(reservation_room_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,

    CONSTRAINT fk_invoice_item_order_item
        FOREIGN KEY (order_item_id)
        REFERENCES order_item(order_item_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,

    CONSTRAINT fk_invoice_item_service_request
        FOREIGN KEY (request_id)
        REFERENCES service_request(request_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,

    CONSTRAINT uq_invoice_item_reservation_room
        UNIQUE (reservation_room_id),

    CONSTRAINT uq_invoice_item_order_item
        UNIQUE (order_item_id),

    CONSTRAINT uq_invoice_item_service_request
        UNIQUE (request_id),

    CONSTRAINT chk_invoice_item_source
        CHECK (
            num_nonnulls(
                reservation_room_id,
                order_item_id,
                request_id
            ) = 1
        ),

    CONSTRAINT chk_invoice_item_type
        CHECK (
            item_type IN (
                'accommodation',
                'restaurant',
                'service'
            )
        ),

    CONSTRAINT chk_invoice_item_quantity
        CHECK (quantity > 0),

    CONSTRAINT chk_invoice_item_unit_price
        CHECK (unit_price >= 0),

    CONSTRAINT chk_invoice_item_line_total
        CHECK (
            line_total >= 0
            AND line_total = quantity * unit_price
        )
);


-- 3. PAYMENT
CREATE TABLE payment (
    payment_id INTEGER GENERATED ALWAYS AS IDENTITY,

    invoice_id INTEGER NOT NULL,

    payment_date TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    amount NUMERIC(10,2) NOT NULL,

    payment_method VARCHAR(30) NOT NULL,
    payment_status VARCHAR(20) NOT NULL DEFAULT 'completed',

    CONSTRAINT pk_payment
        PRIMARY KEY (payment_id),

    CONSTRAINT fk_payment_invoice
        FOREIGN KEY (invoice_id)
        REFERENCES invoice(invoice_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,

    CONSTRAINT chk_payment_amount
        CHECK (amount > 0),

    CONSTRAINT chk_payment_method
        CHECK (
            payment_method IN (
                'cash',
                'card',
                'bank_transfer',
                'online'
            )
        ),

    CONSTRAINT chk_payment_status
        CHECK (
            payment_status IN (
                'pending',
                'completed',
                'failed',
                'refunded'
            )
        )
);
