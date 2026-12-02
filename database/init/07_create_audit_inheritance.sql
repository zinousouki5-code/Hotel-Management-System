-- =====================================================
-- Hotel Management System
-- 07: Audit Log Table Inheritance Hierarchy (Chapter 3)
--
-- Justification:
-- Append-only audit logs naturally share common metadata
-- (audit_id, event_time, action, performed_by, notes) while
-- adding event-specific columns per domain entity. Because
-- nothing references an audit log with a foreign key,
-- PostgreSQL INHERITS works cleanly without hitting PG's
-- cross-table FK/UNIQUE limitation, and allows querying all
-- audit events uniformly via SELECT * FROM hotel_audit_log.
-- =====================================================

-- Parent audit log table
CREATE TABLE hotel_audit_log (
    audit_id     BIGSERIAL,
    event_time   TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    action       VARCHAR(30)  NOT NULL,
    performed_by VARCHAR(100) NOT NULL DEFAULT CURRENT_USER,
    notes        TEXT,

    CONSTRAINT pk_hotel_audit_log
        PRIMARY KEY (audit_id)
);

-- Child 1: Reservation status change audit events
CREATE TABLE reservation_audit_log (
    reservation_id INTEGER     NOT NULL,
    old_status     VARCHAR(20),
    new_status     VARCHAR(20) NOT NULL,

    CONSTRAINT pk_reservation_audit_log
        PRIMARY KEY (audit_id),

    CONSTRAINT fk_res_audit_reservation
        FOREIGN KEY (reservation_id)
        REFERENCES reservation(reservation_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT
) INHERITS (hotel_audit_log);

-- Child 2: Payment recording audit events
CREATE TABLE payment_audit_log (
    payment_id     INTEGER       NOT NULL,
    invoice_id     INTEGER       NOT NULL,
    amount         NUMERIC(10,2) NOT NULL,
    payment_status VARCHAR(20)   NOT NULL,

    CONSTRAINT pk_payment_audit_log
        PRIMARY KEY (audit_id),

    CONSTRAINT fk_pay_audit_payment
        FOREIGN KEY (payment_id)
        REFERENCES payment(payment_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT fk_pay_audit_invoice
        FOREIGN KEY (invoice_id)
        REFERENCES invoice(invoice_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,

    CONSTRAINT chk_pay_audit_amount
        CHECK (amount > 0)
) INHERITS (hotel_audit_log);
