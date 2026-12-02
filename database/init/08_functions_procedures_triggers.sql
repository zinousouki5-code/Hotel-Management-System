-- =====================================================
-- Hotel Management System
-- 08: PL/pgSQL Functions, Triggers, and Procedures
-- =====================================================

-- 1. Function: calculate completed payments for an invoice
CREATE OR REPLACE FUNCTION calculate_invoice_paid_amount(p_invoice_id INTEGER)
RETURNS NUMERIC(10,2)
LANGUAGE plpgsql
AS $$
DECLARE
    v_total_paid NUMERIC(10,2);
BEGIN
    SELECT COALESCE(SUM(amount), 0)
    INTO v_total_paid
    FROM payment
    WHERE invoice_id = p_invoice_id
      AND payment_status = 'completed';

    RETURN v_total_paid;
END;
$$;

-- 2. Function: synchronize invoice_status from completed payments
CREATE OR REPLACE FUNCTION update_invoice_payment_status(p_invoice_id INTEGER)
RETURNS VOID
LANGUAGE plpgsql
AS $$
DECLARE
    v_total_amount   NUMERIC(10,2);
    v_total_paid     NUMERIC(10,2);
    v_invoice_status VARCHAR(20);
BEGIN
    -- Lock the invoice row to serialize concurrent status updates
    SELECT total_amount, invoice_status
    INTO v_total_amount, v_invoice_status
    FROM invoice
    WHERE invoice_id = p_invoice_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Invoice % does not exist', p_invoice_id;
    END IF;

    -- Preserve draft and cancelled invoices
    IF v_invoice_status IN ('draft', 'cancelled') THEN
        RETURN;
    END IF;

    v_total_paid := calculate_invoice_paid_amount(p_invoice_id);

    IF v_total_paid = 0 THEN
        v_invoice_status := 'issued';
    ELSIF v_total_paid < v_total_amount THEN
        v_invoice_status := 'partially_paid';
    ELSE
        v_invoice_status := 'paid';
    END IF;

    UPDATE invoice
    SET invoice_status = v_invoice_status
    WHERE invoice_id = p_invoice_id;
END;
$$;

-- 3. Function: recalculate invoice.total_amount from invoice_item rows
CREATE OR REPLACE FUNCTION recalculate_invoice_total(p_invoice_id INTEGER)
RETURNS VOID
LANGUAGE plpgsql
AS $$
DECLARE
    v_new_total  NUMERIC(10,2);
    v_total_paid NUMERIC(10,2);
BEGIN
    -- Lock the parent invoice row first to prevent lost updates
    PERFORM invoice_id
    FROM invoice
    WHERE invoice_id = p_invoice_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Invoice % does not exist', p_invoice_id;
    END IF;

    SELECT COALESCE(SUM(line_total), 0)
    INTO v_new_total
    FROM invoice_item
    WHERE invoice_id = p_invoice_id;

    v_total_paid := calculate_invoice_paid_amount(p_invoice_id);

    IF v_new_total < v_total_paid THEN
        RAISE EXCEPTION
            'Invoice update rejected: new total (%) is lower than completed payments (%)',
            v_new_total, v_total_paid;
    END IF;

    UPDATE invoice
    SET total_amount = v_new_total
    WHERE invoice_id = p_invoice_id;

    PERFORM update_invoice_payment_status(p_invoice_id);
END;
$$;

-- 4. Trigger functions: keep reservation_room.reservation_status in sync
-- (Needed so the partial GiST exclusion constraint can ignore cancelled rows.)
CREATE OR REPLACE FUNCTION set_reservation_room_status()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    SELECT reservation_status
    INTO NEW.reservation_status
    FROM reservation
    WHERE reservation_id = NEW.reservation_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Reservation % does not exist', NEW.reservation_id;
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_set_reservation_room_status
BEFORE INSERT OR UPDATE OF reservation_id
ON reservation_room
FOR EACH ROW
EXECUTE FUNCTION set_reservation_room_status();

CREATE OR REPLACE FUNCTION sync_reservation_room_status()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.reservation_status IS DISTINCT FROM OLD.reservation_status THEN
        UPDATE reservation_room
        SET reservation_status = NEW.reservation_status
        WHERE reservation_id = NEW.reservation_id;
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_sync_reservation_room_status
AFTER UPDATE OF reservation_status
ON reservation
FOR EACH ROW
EXECUTE FUNCTION sync_reservation_room_status();

-- 5. Trigger function: validate that invoice_item matches invoice owner
CREATE OR REPLACE FUNCTION validate_invoice_item_source()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_invoice_stay_id     INTEGER;
    v_invoice_customer_id INTEGER;
    v_invoice_order_id    INTEGER;
    v_source_stay_id      INTEGER;
    v_order_id            INTEGER;
    v_order_stay_id       INTEGER;
    v_order_customer_id   INTEGER;
BEGIN
    SELECT stay_id, external_customer_id, external_order_id
    INTO v_invoice_stay_id, v_invoice_customer_id, v_invoice_order_id
    FROM invoice
    WHERE invoice_id = NEW.invoice_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Invoice % does not exist', NEW.invoice_id;
    END IF;

    IF NEW.reservation_room_id IS NOT NULL THEN
        IF NEW.item_type <> 'accommodation' THEN
            RAISE EXCEPTION 'reservation_room source requires item_type = accommodation';
        END IF;

        SELECT gs.stay_id
        INTO v_source_stay_id
        FROM guest_stay gs
        WHERE gs.reservation_room_id = NEW.reservation_room_id;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Reservation room % has no guest stay', NEW.reservation_room_id;
        END IF;

        IF v_invoice_stay_id IS NULL OR v_invoice_stay_id <> v_source_stay_id THEN
            RAISE EXCEPTION 'Accommodation source does not belong to invoice stay';
        END IF;

    ELSIF NEW.order_item_id IS NOT NULL THEN
        IF NEW.item_type <> 'restaurant' THEN
            RAISE EXCEPTION 'order_item source requires item_type = restaurant';
        END IF;

        SELECT ro.order_id, ro.stay_id, ro.external_customer_id
        INTO v_order_id, v_order_stay_id, v_order_customer_id
        FROM order_item oi
        JOIN restaurant_order ro ON ro.order_id = oi.order_id
        WHERE oi.order_item_id = NEW.order_item_id;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Restaurant order item % does not exist', NEW.order_item_id;
        END IF;

        IF v_order_stay_id IS NOT NULL THEN
            IF v_invoice_stay_id IS NULL OR v_invoice_stay_id <> v_order_stay_id THEN
                RAISE EXCEPTION 'Restaurant order does not belong to invoice stay';
            END IF;
        ELSE
            IF v_invoice_stay_id IS NOT NULL
               OR v_invoice_order_id IS NULL
               OR v_invoice_order_id <> v_order_id
               OR v_invoice_customer_id IS DISTINCT FROM v_order_customer_id THEN
                RAISE EXCEPTION 'External restaurant order does not match invoice owner';
            END IF;
        END IF;

    ELSIF NEW.request_id IS NOT NULL THEN
        IF NEW.item_type <> 'service' THEN
            RAISE EXCEPTION 'request_id source requires item_type = service';
        END IF;

        SELECT stay_id
        INTO v_source_stay_id
        FROM service_request
        WHERE request_id = NEW.request_id;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Service request % does not exist', NEW.request_id;
        END IF;

        IF v_invoice_stay_id IS NULL OR v_invoice_stay_id <> v_source_stay_id THEN
            RAISE EXCEPTION 'Service request does not belong to invoice stay';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_validate_invoice_item_source
BEFORE INSERT OR UPDATE OF invoice_id, reservation_room_id, order_item_id, request_id, item_type
ON invoice_item
FOR EACH ROW
EXECUTE FUNCTION validate_invoice_item_source();

-- 6. Trigger: keep invoice.total_amount synced with invoice_item changes
CREATE OR REPLACE FUNCTION trg_recalculate_invoice_total()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        PERFORM recalculate_invoice_total(OLD.invoice_id);
        RETURN OLD;
    ELSIF TG_OP = 'UPDATE' THEN
        PERFORM recalculate_invoice_total(OLD.invoice_id);
        IF OLD.invoice_id IS DISTINCT FROM NEW.invoice_id THEN
            PERFORM recalculate_invoice_total(NEW.invoice_id);
        END IF;
        RETURN NEW;
    ELSIF TG_OP = 'INSERT' THEN
        PERFORM recalculate_invoice_total(NEW.invoice_id);
        RETURN NEW;
    END IF;

    RETURN NULL;
END;
$$;

CREATE TRIGGER trg_update_invoice_total
AFTER INSERT OR UPDATE OR DELETE
ON invoice_item
FOR EACH ROW
EXECUTE FUNCTION trg_recalculate_invoice_total();

-- 7. Trigger: transaction-safe payment validation (prevents overpayment write skew)
CREATE OR REPLACE FUNCTION validate_payment_amount()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_invoice_total  NUMERIC(10,2);
    v_invoice_status VARCHAR(20);
    v_existing_paid  NUMERIC(10,2);
    v_new_total      NUMERIC(10,2);
BEGIN
    -- Lock affected invoice row(s) in deterministic order to serialize concurrent payments
    PERFORM invoice_id
    FROM invoice
    WHERE invoice_id = NEW.invoice_id
       OR (TG_OP = 'UPDATE' AND invoice_id = OLD.invoice_id)
    ORDER BY invoice_id
    FOR UPDATE;

    SELECT total_amount, invoice_status
    INTO v_invoice_total, v_invoice_status
    FROM invoice
    WHERE invoice_id = NEW.invoice_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Invoice % does not exist', NEW.invoice_id;
    END IF;

    IF v_invoice_status IN ('draft', 'cancelled') THEN
        RAISE EXCEPTION
            'Payment rejected: invoice % has status %',
            NEW.invoice_id, v_invoice_status;
    END IF;

    v_existing_paid := calculate_invoice_paid_amount(NEW.invoice_id);

    IF TG_OP = 'UPDATE'
       AND OLD.invoice_id = NEW.invoice_id
       AND OLD.payment_status = 'completed' THEN
        v_existing_paid := v_existing_paid - OLD.amount;
    END IF;

    v_new_total := v_existing_paid;

    IF NEW.payment_status = 'completed' THEN
        v_new_total := v_new_total + NEW.amount;
    END IF;

    IF v_new_total > v_invoice_total THEN
        RAISE EXCEPTION
            'Payment rejected: total completed payments (%) would exceed invoice total (%)',
            v_new_total, v_invoice_total;
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_validate_payment_amount
BEFORE INSERT OR UPDATE OF invoice_id, amount, payment_status
ON payment
FOR EACH ROW
EXECUTE FUNCTION validate_payment_amount();

-- 8. Trigger: keep invoice.invoice_status synced when payments change
CREATE OR REPLACE FUNCTION trg_sync_invoice_payment_status()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        PERFORM update_invoice_payment_status(OLD.invoice_id);
        RETURN OLD;
    ELSIF TG_OP = 'UPDATE' THEN
        IF OLD.invoice_id <> NEW.invoice_id THEN
            PERFORM update_invoice_payment_status(OLD.invoice_id);
        END IF;
        PERFORM update_invoice_payment_status(NEW.invoice_id);
        RETURN NEW;
    ELSIF TG_OP = 'INSERT' THEN
        PERFORM update_invoice_payment_status(NEW.invoice_id);
        RETURN NEW;
    END IF;

    RETURN NULL;
END;
$$;

CREATE TRIGGER trg_sync_invoice_payment_status
AFTER INSERT OR UPDATE OR DELETE
ON payment
FOR EACH ROW
EXECUTE FUNCTION trg_sync_invoice_payment_status();

-- 9. Audit Triggers populating the inherited audit tables
CREATE OR REPLACE FUNCTION audit_reservation_status_change()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_actor VARCHAR(100);
BEGIN
    v_actor := COALESCE(NULLIF(current_setting('role', true), 'none'), SESSION_USER);

    IF TG_OP = 'INSERT' THEN
        INSERT INTO reservation_audit_log (
            action, performed_by, notes, reservation_id, old_status, new_status
        )
        VALUES (
            'RESERVATION_CREATED',
            v_actor,
            'Initial reservation created',
            NEW.reservation_id,
            NULL,
            NEW.reservation_status
        );
    ELSIF TG_OP = 'UPDATE' AND NEW.reservation_status IS DISTINCT FROM OLD.reservation_status THEN
        INSERT INTO reservation_audit_log (
            action, performed_by, notes, reservation_id, old_status, new_status
        )
        VALUES (
            'STATUS_CHANGED',
            v_actor,
            'Reservation status updated',
            NEW.reservation_id,
            OLD.reservation_status,
            NEW.reservation_status
        );
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_audit_reservation_status
AFTER INSERT OR UPDATE OF reservation_status
ON reservation
FOR EACH ROW
EXECUTE FUNCTION audit_reservation_status_change();

CREATE OR REPLACE FUNCTION audit_payment_insert()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_actor VARCHAR(100);
BEGIN
    v_actor := COALESCE(NULLIF(current_setting('role', true), 'none'), SESSION_USER);

    INSERT INTO payment_audit_log (
        action, performed_by, notes, payment_id, invoice_id, amount, payment_status
    )
    VALUES (
        'PAYMENT_RECORDED',
        v_actor,
        'Payment method: ' || NEW.payment_method,
        NEW.payment_id,
        NEW.invoice_id,
        NEW.amount,
        NEW.payment_status
    );

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_audit_payment_insert
AFTER INSERT
ON payment
FOR EACH ROW
EXECUTE FUNCTION audit_payment_insert();

-- 10. Procedure: transaction-safe guest check-in
CREATE OR REPLACE PROCEDURE check_in_guest(IN p_reservation_room_id INTEGER)
LANGUAGE plpgsql
AS $$
DECLARE
    v_reservation_status VARCHAR(20);
    v_check_in_date      DATE;
    v_check_out_date     DATE;
    v_room_status        VARCHAR(20);
    v_is_active          BOOLEAN;
BEGIN
    -- Explicit row locks prevent concurrent duplicate check-ins or status races
    SELECT
        rr.reservation_status,
        rr.check_in_date,
        rr.check_out_date,
        r.room_status,
        r.is_active
    INTO
        v_reservation_status,
        v_check_in_date,
        v_check_out_date,
        v_room_status,
        v_is_active
    FROM reservation_room rr
    JOIN room r ON rr.room_id = r.room_id
    WHERE rr.reservation_room_id = p_reservation_room_id
    FOR UPDATE OF rr, r;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Reservation room ID % does not exist', p_reservation_room_id;
    END IF;

    IF v_reservation_status <> 'confirmed' THEN
        RAISE EXCEPTION 'Check-in rejected: reservation status must be confirmed';
    END IF;

    IF v_room_status <> 'ready' OR v_is_active = FALSE THEN
        RAISE EXCEPTION 'Check-in rejected: room is not operational';
    END IF;

    IF CURRENT_DATE < v_check_in_date OR CURRENT_DATE >= v_check_out_date THEN
        RAISE EXCEPTION 'Check-in rejected: today is outside the reservation period';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM guest_stay
        WHERE reservation_room_id = p_reservation_room_id
    ) THEN
        RAISE EXCEPTION 'Check-in rejected: a guest stay already exists';
    END IF;

    INSERT INTO guest_stay (
        reservation_room_id,
        actual_check_in,
        stay_status
    )
    VALUES (
        p_reservation_room_id,
        CURRENT_TIMESTAMP,
        'active'
    );

    RAISE NOTICE 'Check-in completed successfully for reservation room ID %', p_reservation_room_id;
END;
$$;
