--
-- PostgreSQL database dump
--

\restrict Oblfz6eHDj1K5TzOPVAEtJ7Y0gAfRyqa1UX94OI78ig5FZ6woB5g6EhakWpX9TC

-- Dumped from database version 17.12
-- Dumped by pg_dump version 17.12

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: btree_gist; Type: EXTENSION; Schema: -; Owner: -
--

CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA public;


--
-- Name: EXTENSION btree_gist; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON EXTENSION btree_gist IS 'support for indexing common datatypes in GiST';


--
-- Name: address_type; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.address_type AS (
	street character varying(150),
	city character varying(100),
	postal_code character varying(20),
	country character varying(100)
);


--
-- Name: calculate_invoice_paid_amount(integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.calculate_invoice_paid_amount(p_invoice_id integer) RETURNS numeric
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


--
-- Name: check_in_guest(integer); Type: PROCEDURE; Schema: public; Owner: -
--

CREATE PROCEDURE public.check_in_guest(IN p_reservation_room_id integer)
    LANGUAGE plpgsql
    AS $$
DECLARE
    v_reservation_status VARCHAR(20);
    v_check_in_date DATE;
    v_check_out_date DATE;
    v_room_status VARCHAR(20);
    v_is_active BOOLEAN;
BEGIN
    -- 1. Retrieve reservation and room information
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

    -- 2. Check whether the reservation exists
    IF NOT FOUND THEN
        RAISE EXCEPTION
            'Reservation room ID % does not exist',
            p_reservation_room_id;
    END IF;

    -- 3. Check reservation status
    IF v_reservation_status <> 'confirmed' THEN
        RAISE EXCEPTION
            'Check-in rejected: reservation status must be confirmed';
    END IF;

    -- 4. Check room operational status
    IF v_room_status <> 'ready' OR v_is_active = FALSE THEN
        RAISE EXCEPTION
            'Check-in rejected: room is not operational';
    END IF;

    -- 5. Check reservation dates
    IF CURRENT_DATE < v_check_in_date
       OR CURRENT_DATE >= v_check_out_date THEN
        RAISE EXCEPTION
            'Check-in rejected: today is outside the reservation period';
    END IF;

    -- 6. Prevent duplicate check-in
    IF EXISTS (
        SELECT 1
        FROM guest_stay
        WHERE reservation_room_id = p_reservation_room_id
    ) THEN
        RAISE EXCEPTION
            'Check-in rejected: a guest stay already exists';
    END IF;

    -- 7. Create the guest stay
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

    RAISE NOTICE
        'Check-in completed successfully for reservation room ID %',
        p_reservation_room_id;
END;
$$;


--
-- Name: recalculate_invoice_total(integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.recalculate_invoice_total(p_invoice_id integer) RETURNS void
    LANGUAGE plpgsql
    AS $$
DECLARE
    v_new_total NUMERIC(10,2);
    v_total_paid NUMERIC(10,2);
BEGIN
    -- Calculate the new invoice total.
    SELECT COALESCE(SUM(line_total), 0)
    INTO v_new_total
    FROM invoice_item
    WHERE invoice_id = p_invoice_id;

    -- Calculate completed payments only.
    SELECT COALESCE(SUM(amount), 0)
    INTO v_total_paid
    FROM payment
    WHERE invoice_id = p_invoice_id
      AND payment_status = 'completed';

    -- Prevent the invoice total from becoming lower than paid amount.
    IF v_new_total < v_total_paid THEN
        RAISE EXCEPTION
            'Invoice update rejected: new total (%) is lower than completed payments (%)',
            v_new_total, v_total_paid;
    END IF;

    -- Update the invoice total.
    UPDATE invoice
    SET total_amount = v_new_total
    WHERE invoice_id = p_invoice_id;

    -- Recalculate invoice payment status.
    PERFORM update_invoice_payment_status(p_invoice_id);
END;
$$;


--
-- Name: set_reservation_room_status(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.set_reservation_room_status() RETURNS trigger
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


--
-- Name: sync_reservation_room_status(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.sync_reservation_room_status() RETURNS trigger
    LANGUAGE plpgsql
    AS $$ BEGIN IF NEW.reservation_status IS DISTINCT FROM OLD.reservation_status THEN UPDATE reservation_room SET reservation_status = NEW.reservation_status WHERE reservation_id = NEW.reservation_id; END IF; RETURN NEW; END; $$;


--
-- Name: trg_recalculate_invoice_total(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.trg_recalculate_invoice_total() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        PERFORM recalculate_invoice_total(OLD.invoice_id);
        RETURN OLD;

    ELSIF TG_OP = 'UPDATE' THEN
        -- Recalculate the old invoice
        PERFORM recalculate_invoice_total(OLD.invoice_id);

        -- If the item moved to another invoice, recalculate the new one too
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


--
-- Name: trg_sync_invoice_payment_status(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.trg_sync_invoice_payment_status() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        PERFORM update_invoice_payment_status(OLD.invoice_id);
        RETURN OLD;

    ELSIF TG_OP = 'UPDATE' THEN
        -- Update the old invoice if the payment moved to another invoice.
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


--
-- Name: update_invoice_payment_status(integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.update_invoice_payment_status(p_invoice_id integer) RETURNS void
    LANGUAGE plpgsql
    AS $$
DECLARE
    v_total_amount NUMERIC(10,2);
    v_total_paid NUMERIC(10,2);
    v_invoice_status VARCHAR(20);
BEGIN
    -- Get the invoice information and lock its row.
    SELECT total_amount, invoice_status
    INTO v_total_amount, v_invoice_status
    FROM invoice
    WHERE invoice_id = p_invoice_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Invoice % does not exist', p_invoice_id;
    END IF;

    -- Preserve draft and cancelled invoices.
    IF v_invoice_status IN ('draft', 'cancelled') THEN
        RETURN;
    END IF;

    -- Calculate completed payments only.
    SELECT COALESCE(SUM(amount), 0)
    INTO v_total_paid
    FROM payment
    WHERE invoice_id = p_invoice_id
      AND payment_status = 'completed';

    -- Determine the new invoice status.
    IF v_total_paid = 0 THEN
        v_invoice_status := 'issued';

    ELSIF v_total_paid < v_total_amount THEN
        v_invoice_status := 'partially_paid';

    ELSE
        v_invoice_status := 'paid';
    END IF;

    -- Update the invoice status.
    UPDATE invoice
    SET invoice_status = v_invoice_status
    WHERE invoice_id = p_invoice_id;
END;
$$;


--
-- Name: validate_invoice_item_source(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.validate_invoice_item_source() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE
    v_invoice_stay_id INTEGER;
    v_invoice_customer_id INTEGER;
    v_invoice_order_id INTEGER;

    v_source_stay_id INTEGER;

    v_order_id INTEGER;
    v_order_stay_id INTEGER;
    v_order_customer_id INTEGER;
BEGIN
    -- Retrieve invoice ownership information.
    SELECT stay_id, external_customer_id, external_order_id
    INTO v_invoice_stay_id, v_invoice_customer_id, v_invoice_order_id
    FROM invoice
    WHERE invoice_id = NEW.invoice_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Invoice % does not exist', NEW.invoice_id;
    END IF;

    -- CASE 1: Accommodation
    IF NEW.reservation_room_id IS NOT NULL THEN

        IF NEW.item_type <> 'accommodation' THEN
            RAISE EXCEPTION
                'reservation_room source requires item_type = accommodation';
        END IF;

        SELECT gs.stay_id
        INTO v_source_stay_id
        FROM guest_stay gs
        JOIN reservation_room rr
            ON rr.reservation_room_id = gs.reservation_room_id
        WHERE rr.reservation_room_id = NEW.reservation_room_id;

        IF NOT FOUND THEN
            RAISE EXCEPTION
                'Reservation room % has no guest stay',
                NEW.reservation_room_id;
        END IF;

        IF v_invoice_stay_id IS NULL
           OR v_invoice_stay_id <> v_source_stay_id THEN
            RAISE EXCEPTION
                'Accommodation source does not belong to invoice stay';
        END IF;

    -- CASE 2: Restaurant
    ELSIF NEW.order_item_id IS NOT NULL THEN

        IF NEW.item_type <> 'restaurant' THEN
            RAISE EXCEPTION
                'order_item source requires item_type = restaurant';
        END IF;

        SELECT ro.order_id, ro.stay_id, ro.external_customer_id
        INTO v_order_id, v_order_stay_id, v_order_customer_id
        FROM order_item oi
        JOIN restaurant_order ro
            ON ro.order_id = oi.order_id
        WHERE oi.order_item_id = NEW.order_item_id;

        IF NOT FOUND THEN
            RAISE EXCEPTION
                'Restaurant order item % does not exist',
                NEW.order_item_id;
        END IF;

        IF v_order_stay_id IS NOT NULL THEN
            -- Restaurant order belongs to a hotel guest.
            IF v_invoice_stay_id IS NULL
               OR v_invoice_stay_id <> v_order_stay_id THEN
                RAISE EXCEPTION
                    'Restaurant order does not belong to invoice stay';
            END IF;
        ELSE
            -- Restaurant order belongs to an external customer.
            IF v_invoice_stay_id IS NOT NULL
               OR v_invoice_order_id IS NULL
               OR v_invoice_order_id <> v_order_id
               OR v_invoice_customer_id IS DISTINCT FROM v_order_customer_id THEN
                RAISE EXCEPTION
                    'External restaurant order does not match invoice owner';
            END IF;
        END IF;

    -- CASE 3: Hotel service
    ELSIF NEW.request_id IS NOT NULL THEN

        IF NEW.item_type <> 'service' THEN
            RAISE EXCEPTION
                'request_id source requires item_type = service';
        END IF;

        SELECT stay_id
        INTO v_source_stay_id
        FROM service_request
        WHERE request_id = NEW.request_id;

        IF NOT FOUND THEN
            RAISE EXCEPTION
                'Service request % does not exist',
                NEW.request_id;
        END IF;

        IF v_invoice_stay_id IS NULL
           OR v_invoice_stay_id <> v_source_stay_id THEN
            RAISE EXCEPTION
                'Service request does not belong to invoice stay';
        END IF;

    END IF;

    RETURN NEW;
END;
$$;


--
-- Name: validate_payment_amount(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.validate_payment_amount() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE
    v_invoice_total NUMERIC(10,2);
    v_invoice_status VARCHAR(20);
    v_existing_paid NUMERIC(10,2);
    v_new_total NUMERIC(10,2);
BEGIN
    -- Lock affected invoice rows in a consistent order.
    PERFORM invoice_id
    FROM invoice
    WHERE invoice_id = NEW.invoice_id
       OR (
            TG_OP = 'UPDATE'
            AND invoice_id = OLD.invoice_id
       )
    ORDER BY invoice_id
    FOR UPDATE;

    -- Get the target invoice information.
    SELECT total_amount, invoice_status
    INTO v_invoice_total, v_invoice_status
    FROM invoice
    WHERE invoice_id = NEW.invoice_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Invoice % does not exist', NEW.invoice_id;
    END IF;

    -- Reject payments for draft or cancelled invoices.
    IF v_invoice_status IN ('draft', 'cancelled') THEN
        RAISE EXCEPTION
            'Payment rejected: invoice % has status %',
            NEW.invoice_id, v_invoice_status;
    END IF;

    -- Calculate existing completed payments.
    SELECT COALESCE(SUM(amount), 0)
    INTO v_existing_paid
    FROM payment
    WHERE invoice_id = NEW.invoice_id
      AND payment_status = 'completed';

    -- Exclude the old payment when updating it.
    IF TG_OP = 'UPDATE'
       AND OLD.invoice_id = NEW.invoice_id
       AND OLD.payment_status = 'completed' THEN
        v_existing_paid := v_existing_paid - OLD.amount;
    END IF;

    v_new_total := v_existing_paid;

    IF NEW.payment_status = 'completed' THEN
        v_new_total := v_new_total + NEW.amount;
    END IF;

    -- Prevent completed payments from exceeding invoice total.
    IF v_new_total > v_invoice_total THEN
        RAISE EXCEPTION
            'Payment rejected: total completed payments (%) would exceed invoice total (%)',
            v_new_total, v_invoice_total;
    END IF;

    RETURN NEW;
END;
$$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: external_customer; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.external_customer (
    external_customer_id integer NOT NULL,
    first_name character varying(50) NOT NULL,
    last_name character varying(50) NOT NULL,
    phone character varying(20),
    email character varying(150)
);


--
-- Name: external_customer_external_customer_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.external_customer ALTER COLUMN external_customer_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.external_customer_external_customer_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: guest; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.guest (
    guest_id integer NOT NULL,
    first_name character varying(50) NOT NULL,
    last_name character varying(50) NOT NULL,
    email character varying(150),
    phone character varying(20),
    nationality character varying(50),
    identity_number character varying(50),
    address public.address_type
);


--
-- Name: guest_guest_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.guest ALTER COLUMN guest_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.guest_guest_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: guest_stay; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.guest_stay (
    stay_id integer NOT NULL,
    reservation_room_id integer NOT NULL,
    actual_check_in timestamp without time zone NOT NULL,
    actual_check_out timestamp without time zone,
    stay_status character varying(20) DEFAULT 'active'::character varying NOT NULL,
    CONSTRAINT chk_guest_stay_dates CHECK (((actual_check_out IS NULL) OR (actual_check_out > actual_check_in))),
    CONSTRAINT chk_guest_stay_status CHECK (((stay_status)::text = ANY ((ARRAY['active'::character varying, 'completed'::character varying, 'cancelled'::character varying])::text[])))
);


--
-- Name: guest_stay_stay_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.guest_stay ALTER COLUMN stay_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.guest_stay_stay_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: hotel_service; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.hotel_service (
    service_id integer NOT NULL,
    service_name character varying(100) NOT NULL,
    description text,
    service_price numeric(10,2) NOT NULL,
    is_available boolean DEFAULT true NOT NULL,
    CONSTRAINT chk_hotel_service_price CHECK ((service_price >= (0)::numeric))
);


--
-- Name: hotel_service_service_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.hotel_service ALTER COLUMN service_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.hotel_service_service_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: invoice; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.invoice (
    invoice_id integer NOT NULL,
    stay_id integer,
    external_customer_id integer,
    external_order_id integer,
    invoice_date date DEFAULT CURRENT_DATE NOT NULL,
    total_amount numeric(10,2) DEFAULT 0 NOT NULL,
    invoice_status character varying(20) DEFAULT 'draft'::character varying NOT NULL,
    CONSTRAINT chk_invoice_owner CHECK ((((stay_id IS NOT NULL) AND (external_customer_id IS NULL) AND (external_order_id IS NULL)) OR ((stay_id IS NULL) AND (external_customer_id IS NOT NULL) AND (external_order_id IS NOT NULL)))),
    CONSTRAINT chk_invoice_status CHECK (((invoice_status)::text = ANY ((ARRAY['draft'::character varying, 'issued'::character varying, 'partially_paid'::character varying, 'paid'::character varying, 'cancelled'::character varying])::text[]))),
    CONSTRAINT chk_invoice_total CHECK ((total_amount >= (0)::numeric))
);


--
-- Name: invoice_invoice_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.invoice ALTER COLUMN invoice_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.invoice_invoice_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: invoice_item; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.invoice_item (
    invoice_item_id integer NOT NULL,
    invoice_id integer NOT NULL,
    reservation_room_id integer,
    order_item_id integer,
    request_id integer,
    description text NOT NULL,
    item_type character varying(20) NOT NULL,
    quantity integer NOT NULL,
    unit_price numeric(10,2) NOT NULL,
    line_total numeric(10,2) NOT NULL,
    CONSTRAINT chk_invoice_item_line_total CHECK (((line_total >= (0)::numeric) AND (line_total = ((quantity)::numeric * unit_price)))),
    CONSTRAINT chk_invoice_item_quantity CHECK ((quantity > 0)),
    CONSTRAINT chk_invoice_item_source CHECK ((num_nonnulls(reservation_room_id, order_item_id, request_id) = 1)),
    CONSTRAINT chk_invoice_item_type CHECK (((item_type)::text = ANY ((ARRAY['accommodation'::character varying, 'restaurant'::character varying, 'service'::character varying])::text[]))),
    CONSTRAINT chk_invoice_item_unit_price CHECK ((unit_price >= (0)::numeric))
);


--
-- Name: invoice_item_invoice_item_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.invoice_item ALTER COLUMN invoice_item_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.invoice_item_invoice_item_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: menu_category; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.menu_category (
    category_id integer NOT NULL,
    category_name character varying(50) NOT NULL,
    description text
);


--
-- Name: menu_category_category_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.menu_category ALTER COLUMN category_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.menu_category_category_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: menu_item; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.menu_item (
    item_id integer NOT NULL,
    category_id integer NOT NULL,
    item_name character varying(100) NOT NULL,
    description text,
    price numeric(10,2) NOT NULL,
    is_available boolean DEFAULT true NOT NULL,
    CONSTRAINT chk_menu_item_price CHECK ((price >= (0)::numeric))
);


--
-- Name: menu_item_item_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.menu_item ALTER COLUMN item_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.menu_item_item_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: payment; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.payment (
    payment_id integer NOT NULL,
    invoice_id integer NOT NULL,
    payment_date timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    amount numeric(10,2) NOT NULL,
    payment_method character varying(30) NOT NULL,
    payment_status character varying(20) DEFAULT 'completed'::character varying NOT NULL,
    CONSTRAINT chk_payment_amount CHECK ((amount > (0)::numeric)),
    CONSTRAINT chk_payment_method CHECK (((payment_method)::text = ANY ((ARRAY['cash'::character varying, 'card'::character varying, 'bank_transfer'::character varying, 'online'::character varying])::text[]))),
    CONSTRAINT chk_payment_status CHECK (((payment_status)::text = ANY ((ARRAY['pending'::character varying, 'completed'::character varying, 'failed'::character varying, 'refunded'::character varying])::text[])))
);


--
-- Name: mv_monthly_revenue; Type: MATERIALIZED VIEW; Schema: public; Owner: -
--

CREATE MATERIALIZED VIEW public.mv_monthly_revenue AS
 SELECT (date_trunc('month'::text, payment_date))::date AS revenue_month,
    sum(amount) AS total_revenue,
    count(payment_id) AS payment_count
   FROM public.payment
  WHERE ((payment_status)::text = 'completed'::text)
  GROUP BY ((date_trunc('month'::text, payment_date))::date)
  WITH NO DATA;


--
-- Name: reservation_room; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.reservation_room (
    reservation_room_id integer NOT NULL,
    reservation_id integer NOT NULL,
    room_id integer NOT NULL,
    check_in_date date NOT NULL,
    check_out_date date NOT NULL,
    agreed_nightly_price numeric(10,2) NOT NULL,
    reservation_status character varying(20) NOT NULL,
    CONSTRAINT chk_agreed_nightly_price CHECK ((agreed_nightly_price >= (0)::numeric)),
    CONSTRAINT chk_reservation_dates CHECK ((check_out_date > check_in_date)),
    CONSTRAINT chk_reservation_room_status CHECK (((reservation_status)::text = ANY ((ARRAY['pending'::character varying, 'confirmed'::character varying, 'cancelled'::character varying, 'completed'::character varying])::text[])))
);


--
-- Name: room; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.room (
    room_id integer NOT NULL,
    room_number character varying(10) NOT NULL,
    floor_number integer NOT NULL,
    room_type_id integer NOT NULL,
    room_status character varying(20) NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    CONSTRAINT chk_room_floor CHECK ((floor_number >= 0)),
    CONSTRAINT chk_room_status CHECK (((room_status)::text = ANY ((ARRAY['ready'::character varying, 'maintenance'::character varying, 'out_of_service'::character varying])::text[])))
);


--
-- Name: room_type; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.room_type (
    room_type_id integer NOT NULL,
    type_name character varying(50) NOT NULL,
    description text,
    max_capacity integer NOT NULL,
    base_price numeric(10,2) NOT NULL,
    CONSTRAINT chk_room_type_capacity CHECK ((max_capacity > 0)),
    CONSTRAINT chk_room_type_price CHECK ((base_price >= (0)::numeric))
);


--
-- Name: mv_room_occupancy; Type: MATERIALIZED VIEW; Schema: public; Owner: -
--

CREATE MATERIALIZED VIEW public.mv_room_occupancy AS
 SELECT rt.type_name AS room_type,
    count(r.room_id) AS total_rooms,
    count(r.room_id) FILTER (WHERE (((r.room_status)::text = 'ready'::text) AND (r.is_active = true))) AS operational_rooms,
    count(DISTINCT r.room_id) FILTER (WHERE ((gs.stay_status)::text = 'active'::text)) AS occupied_rooms,
    round(((100.0 * (count(DISTINCT r.room_id) FILTER (WHERE ((gs.stay_status)::text = 'active'::text)))::numeric) / (NULLIF(count(r.room_id) FILTER (WHERE (((r.room_status)::text = 'ready'::text) AND (r.is_active = true))), 0))::numeric), 2) AS occupancy_rate
   FROM (((public.room r
     JOIN public.room_type rt ON ((r.room_type_id = rt.room_type_id)))
     LEFT JOIN public.reservation_room rr ON ((r.room_id = rr.room_id)))
     LEFT JOIN public.guest_stay gs ON ((rr.reservation_room_id = gs.reservation_room_id)))
  GROUP BY rt.type_name
  ORDER BY rt.type_name
  WITH NO DATA;


--
-- Name: order_item; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.order_item (
    order_item_id integer NOT NULL,
    order_id integer NOT NULL,
    item_id integer NOT NULL,
    quantity integer NOT NULL,
    unit_price numeric(10,2) NOT NULL,
    CONSTRAINT chk_order_item_price CHECK ((unit_price >= (0)::numeric)),
    CONSTRAINT chk_order_item_quantity CHECK ((quantity > 0))
);


--
-- Name: order_item_order_item_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.order_item ALTER COLUMN order_item_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.order_item_order_item_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: payment_payment_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.payment ALTER COLUMN payment_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.payment_payment_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: reservation; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.reservation (
    reservation_id integer NOT NULL,
    guest_id integer NOT NULL,
    booking_date date DEFAULT CURRENT_DATE NOT NULL,
    reservation_status character varying(20) DEFAULT 'pending'::character varying NOT NULL,
    CONSTRAINT chk_reservation_status CHECK (((reservation_status)::text = ANY ((ARRAY['pending'::character varying, 'confirmed'::character varying, 'cancelled'::character varying, 'completed'::character varying])::text[])))
);


--
-- Name: reservation_reservation_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.reservation ALTER COLUMN reservation_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.reservation_reservation_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: reservation_room_reservation_room_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.reservation_room ALTER COLUMN reservation_room_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.reservation_room_reservation_room_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: restaurant_order; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.restaurant_order (
    order_id integer NOT NULL,
    stay_id integer,
    external_customer_id integer,
    handled_by_staff_id integer,
    order_date timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    order_status character varying(20) DEFAULT 'pending'::character varying NOT NULL,
    order_type character varying(30) NOT NULL,
    CONSTRAINT chk_restaurant_order_owner CHECK ((((stay_id IS NOT NULL) AND (external_customer_id IS NULL)) OR ((stay_id IS NULL) AND (external_customer_id IS NOT NULL)))),
    CONSTRAINT chk_restaurant_order_status CHECK (((order_status)::text = ANY ((ARRAY['pending'::character varying, 'preparing'::character varying, 'ready'::character varying, 'served'::character varying, 'cancelled'::character varying])::text[])))
);


--
-- Name: restaurant_order_order_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.restaurant_order ALTER COLUMN order_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.restaurant_order_order_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: room_room_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.room ALTER COLUMN room_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.room_room_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: room_type_room_type_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.room_type ALTER COLUMN room_type_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.room_type_room_type_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: service_request; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.service_request (
    request_id integer NOT NULL,
    stay_id integer NOT NULL,
    service_id integer NOT NULL,
    assigned_staff_id integer,
    request_date timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    quantity integer DEFAULT 1 NOT NULL,
    request_status character varying(20) DEFAULT 'pending'::character varying NOT NULL,
    unit_price numeric(10,2) NOT NULL,
    CONSTRAINT chk_service_request_price CHECK ((unit_price >= (0)::numeric)),
    CONSTRAINT chk_service_request_quantity CHECK ((quantity > 0)),
    CONSTRAINT chk_service_request_status CHECK (((request_status)::text = ANY ((ARRAY['pending'::character varying, 'in_progress'::character varying, 'completed'::character varying, 'cancelled'::character varying])::text[])))
);


--
-- Name: service_request_request_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.service_request ALTER COLUMN request_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.service_request_request_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: staff; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.staff (
    staff_id integer NOT NULL,
    first_name character varying(50) NOT NULL,
    last_name character varying(50) NOT NULL,
    email character varying(150),
    phone character varying(20),
    job_title character varying(50) NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    languages character varying[]
);


--
-- Name: staff_staff_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.staff ALTER COLUMN staff_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.staff_staff_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: v_guest_stay_invoice_details; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.v_guest_stay_invoice_details AS
 SELECT gs.stay_id,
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
    COALESCE(sum(p.amount) FILTER (WHERE ((p.payment_status)::text = 'completed'::text)), (0)::numeric) AS total_paid,
    (COALESCE(i.total_amount, (0)::numeric) - COALESCE(sum(p.amount) FILTER (WHERE ((p.payment_status)::text = 'completed'::text)), (0)::numeric)) AS remaining_amount
   FROM ((((((public.guest_stay gs
     JOIN public.reservation_room rr ON ((gs.reservation_room_id = rr.reservation_room_id)))
     JOIN public.reservation res ON ((rr.reservation_id = res.reservation_id)))
     JOIN public.guest g ON ((res.guest_id = g.guest_id)))
     JOIN public.room r ON ((rr.room_id = r.room_id)))
     LEFT JOIN public.invoice i ON ((gs.stay_id = i.stay_id)))
     LEFT JOIN public.payment p ON ((i.invoice_id = p.invoice_id)))
  GROUP BY gs.stay_id, g.guest_id, g.first_name, g.last_name, g.phone, r.room_number, rr.check_in_date, rr.check_out_date, gs.actual_check_in, gs.actual_check_out, gs.stay_status, i.invoice_id, i.invoice_date, i.total_amount, i.invoice_status;


--
-- Name: v_invoice_details; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.v_invoice_details AS
 SELECT i.invoice_id,
        CASE
            WHEN (i.stay_id IS NOT NULL) THEN 'accommodation'::text
            WHEN (i.external_order_id IS NOT NULL) THEN 'restaurant'::text
            ELSE NULL::text
        END AS invoice_type,
        CASE
            WHEN (i.stay_id IS NOT NULL) THEN concat(g.first_name, ' ', g.last_name)
            WHEN (i.external_order_id IS NOT NULL) THEN concat(ec.first_name, ' ', ec.last_name)
            ELSE NULL::text
        END AS customer_name,
    i.invoice_date,
    i.total_amount,
    COALESCE(sum(p.amount) FILTER (WHERE ((p.payment_status)::text = 'completed'::text)), (0)::numeric) AS total_paid,
    (i.total_amount - COALESCE(sum(p.amount) FILTER (WHERE ((p.payment_status)::text = 'completed'::text)), (0)::numeric)) AS remaining_amount,
    i.invoice_status
   FROM ((((((public.invoice i
     LEFT JOIN public.guest_stay gs ON ((i.stay_id = gs.stay_id)))
     LEFT JOIN public.reservation_room rr ON ((gs.reservation_room_id = rr.reservation_room_id)))
     LEFT JOIN public.reservation res ON ((rr.reservation_id = res.reservation_id)))
     LEFT JOIN public.guest g ON ((res.guest_id = g.guest_id)))
     LEFT JOIN public.external_customer ec ON ((i.external_customer_id = ec.external_customer_id)))
     LEFT JOIN public.payment p ON ((i.invoice_id = p.invoice_id)))
  GROUP BY i.invoice_id, i.stay_id, i.external_order_id, i.external_customer_id, g.first_name, g.last_name, ec.first_name, ec.last_name, i.invoice_date, i.total_amount, i.invoice_status;


--
-- Name: v_room_availability; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.v_room_availability AS
 SELECT r.room_id,
    r.room_number,
    r.floor_number,
    rt.type_name AS room_type,
    rt.base_price,
    r.room_status,
    r.is_active,
    COALESCE(count(rr.reservation_room_id), (0)::bigint) AS reservation_count,
    max(rr.check_in_date) FILTER (WHERE ((rr.check_in_date <= CURRENT_DATE) AND (rr.check_out_date > CURRENT_DATE) AND ((rr.reservation_status)::text = ANY ((ARRAY['pending'::character varying, 'confirmed'::character varying])::text[])))) AS current_check_in,
    max(rr.check_out_date) FILTER (WHERE ((rr.check_in_date <= CURRENT_DATE) AND (rr.check_out_date > CURRENT_DATE) AND ((rr.reservation_status)::text = ANY ((ARRAY['pending'::character varying, 'confirmed'::character varying])::text[])))) AS current_check_out,
    min(rr.check_in_date) FILTER (WHERE ((rr.check_in_date > CURRENT_DATE) AND ((rr.reservation_status)::text = ANY ((ARRAY['pending'::character varying, 'confirmed'::character varying])::text[])))) AS next_check_in,
        CASE
            WHEN ((r.room_status)::text = 'maintenance'::text) THEN 'maintenance'::text
            WHEN ((r.room_status)::text = 'out_of_service'::text) THEN 'out_of_service'::text
            WHEN (r.is_active = false) THEN 'inactive'::text
            WHEN (count(rr.reservation_room_id) FILTER (WHERE ((rr.reservation_status)::text = ANY ((ARRAY['pending'::character varying, 'confirmed'::character varying])::text[]))) > 0) THEN 'reserved'::text
            ELSE 'available'::text
        END AS availability_status
   FROM ((public.room r
     JOIN public.room_type rt ON ((r.room_type_id = rt.room_type_id)))
     LEFT JOIN public.reservation_room rr ON (((r.room_id = rr.room_id) AND (rr.check_out_date > CURRENT_DATE) AND ((rr.reservation_status)::text = ANY ((ARRAY['pending'::character varying, 'confirmed'::character varying])::text[])))))
  GROUP BY r.room_id, r.room_number, r.floor_number, rt.type_name, rt.base_price, r.room_status, r.is_active
  ORDER BY r.room_number;


--
-- Name: reservation_room excl_room_reservation_overlap; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reservation_room
    ADD CONSTRAINT excl_room_reservation_overlap EXCLUDE USING gist (room_id WITH =, daterange(check_in_date, check_out_date, '[)'::text) WITH &&) WHERE (((reservation_status)::text <> 'cancelled'::text));


--
-- Name: external_customer pk_external_customer; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.external_customer
    ADD CONSTRAINT pk_external_customer PRIMARY KEY (external_customer_id);


--
-- Name: guest pk_guest; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.guest
    ADD CONSTRAINT pk_guest PRIMARY KEY (guest_id);


--
-- Name: guest_stay pk_guest_stay; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.guest_stay
    ADD CONSTRAINT pk_guest_stay PRIMARY KEY (stay_id);


--
-- Name: hotel_service pk_hotel_service; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.hotel_service
    ADD CONSTRAINT pk_hotel_service PRIMARY KEY (service_id);


--
-- Name: invoice pk_invoice; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.invoice
    ADD CONSTRAINT pk_invoice PRIMARY KEY (invoice_id);


--
-- Name: invoice_item pk_invoice_item; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.invoice_item
    ADD CONSTRAINT pk_invoice_item PRIMARY KEY (invoice_item_id);


--
-- Name: menu_category pk_menu_category; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.menu_category
    ADD CONSTRAINT pk_menu_category PRIMARY KEY (category_id);


--
-- Name: menu_item pk_menu_item; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.menu_item
    ADD CONSTRAINT pk_menu_item PRIMARY KEY (item_id);


--
-- Name: order_item pk_order_item; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_item
    ADD CONSTRAINT pk_order_item PRIMARY KEY (order_item_id);


--
-- Name: payment pk_payment; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment
    ADD CONSTRAINT pk_payment PRIMARY KEY (payment_id);


--
-- Name: reservation pk_reservation; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reservation
    ADD CONSTRAINT pk_reservation PRIMARY KEY (reservation_id);


--
-- Name: reservation_room pk_reservation_room; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reservation_room
    ADD CONSTRAINT pk_reservation_room PRIMARY KEY (reservation_room_id);


--
-- Name: restaurant_order pk_restaurant_order; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.restaurant_order
    ADD CONSTRAINT pk_restaurant_order PRIMARY KEY (order_id);


--
-- Name: room pk_room; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.room
    ADD CONSTRAINT pk_room PRIMARY KEY (room_id);


--
-- Name: room_type pk_room_type; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.room_type
    ADD CONSTRAINT pk_room_type PRIMARY KEY (room_type_id);


--
-- Name: service_request pk_service_request; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.service_request
    ADD CONSTRAINT pk_service_request PRIMARY KEY (request_id);


--
-- Name: staff pk_staff; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.staff
    ADD CONSTRAINT pk_staff PRIMARY KEY (staff_id);


--
-- Name: guest uq_guest_email; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.guest
    ADD CONSTRAINT uq_guest_email UNIQUE (email);


--
-- Name: guest uq_guest_identity; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.guest
    ADD CONSTRAINT uq_guest_identity UNIQUE (identity_number);


--
-- Name: guest_stay uq_guest_stay_reservation_room; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.guest_stay
    ADD CONSTRAINT uq_guest_stay_reservation_room UNIQUE (reservation_room_id);


--
-- Name: hotel_service uq_hotel_service_name; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.hotel_service
    ADD CONSTRAINT uq_hotel_service_name UNIQUE (service_name);


--
-- Name: invoice uq_invoice_external_order; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.invoice
    ADD CONSTRAINT uq_invoice_external_order UNIQUE (external_order_id);


--
-- Name: invoice_item uq_invoice_item_order_item; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.invoice_item
    ADD CONSTRAINT uq_invoice_item_order_item UNIQUE (order_item_id);


--
-- Name: invoice_item uq_invoice_item_reservation_room; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.invoice_item
    ADD CONSTRAINT uq_invoice_item_reservation_room UNIQUE (reservation_room_id);


--
-- Name: invoice_item uq_invoice_item_service_request; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.invoice_item
    ADD CONSTRAINT uq_invoice_item_service_request UNIQUE (request_id);


--
-- Name: invoice uq_invoice_stay; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.invoice
    ADD CONSTRAINT uq_invoice_stay UNIQUE (stay_id);


--
-- Name: menu_category uq_menu_category_name; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.menu_category
    ADD CONSTRAINT uq_menu_category_name UNIQUE (category_name);


--
-- Name: reservation_room uq_reservation_room; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reservation_room
    ADD CONSTRAINT uq_reservation_room UNIQUE (reservation_id, room_id);


--
-- Name: room uq_room_number; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.room
    ADD CONSTRAINT uq_room_number UNIQUE (room_number);


--
-- Name: room_type uq_room_type_name; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.room_type
    ADD CONSTRAINT uq_room_type_name UNIQUE (type_name);


--
-- Name: staff uq_staff_email; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.staff
    ADD CONSTRAINT uq_staff_email UNIQUE (email);


--
-- Name: idx_service_request_status_date; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_service_request_status_date ON public.service_request USING btree (request_status, request_date);


--
-- Name: idx_staff_languages_gin; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_staff_languages_gin ON public.staff USING gin (languages);


--
-- Name: reservation_room trg_set_reservation_room_status; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_set_reservation_room_status BEFORE INSERT OR UPDATE OF reservation_id ON public.reservation_room FOR EACH ROW EXECUTE FUNCTION public.set_reservation_room_status();


--
-- Name: payment trg_sync_invoice_payment_status; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_sync_invoice_payment_status AFTER INSERT OR DELETE OR UPDATE ON public.payment FOR EACH ROW EXECUTE FUNCTION public.trg_sync_invoice_payment_status();


--
-- Name: reservation trg_sync_reservation_room_status; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_sync_reservation_room_status AFTER UPDATE OF reservation_status ON public.reservation FOR EACH ROW EXECUTE FUNCTION public.sync_reservation_room_status();


--
-- Name: invoice_item trg_update_invoice_total; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_update_invoice_total AFTER INSERT OR DELETE OR UPDATE ON public.invoice_item FOR EACH ROW EXECUTE FUNCTION public.trg_recalculate_invoice_total();


--
-- Name: invoice_item trg_validate_invoice_item_source; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_validate_invoice_item_source BEFORE INSERT OR UPDATE OF invoice_id, reservation_room_id, order_item_id, request_id, item_type ON public.invoice_item FOR EACH ROW EXECUTE FUNCTION public.validate_invoice_item_source();


--
-- Name: payment trg_validate_payment_amount; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_validate_payment_amount BEFORE INSERT OR UPDATE OF invoice_id, amount, payment_status ON public.payment FOR EACH ROW EXECUTE FUNCTION public.validate_payment_amount();


--
-- Name: guest_stay fk_guest_stay_reservation_room; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.guest_stay
    ADD CONSTRAINT fk_guest_stay_reservation_room FOREIGN KEY (reservation_room_id) REFERENCES public.reservation_room(reservation_room_id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: invoice fk_invoice_external_customer; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.invoice
    ADD CONSTRAINT fk_invoice_external_customer FOREIGN KEY (external_customer_id) REFERENCES public.external_customer(external_customer_id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: invoice fk_invoice_external_order; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.invoice
    ADD CONSTRAINT fk_invoice_external_order FOREIGN KEY (external_order_id) REFERENCES public.restaurant_order(order_id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: invoice_item fk_invoice_item_invoice; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.invoice_item
    ADD CONSTRAINT fk_invoice_item_invoice FOREIGN KEY (invoice_id) REFERENCES public.invoice(invoice_id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: invoice_item fk_invoice_item_order_item; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.invoice_item
    ADD CONSTRAINT fk_invoice_item_order_item FOREIGN KEY (order_item_id) REFERENCES public.order_item(order_item_id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: invoice_item fk_invoice_item_reservation_room; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.invoice_item
    ADD CONSTRAINT fk_invoice_item_reservation_room FOREIGN KEY (reservation_room_id) REFERENCES public.reservation_room(reservation_room_id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: invoice_item fk_invoice_item_service_request; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.invoice_item
    ADD CONSTRAINT fk_invoice_item_service_request FOREIGN KEY (request_id) REFERENCES public.service_request(request_id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: invoice fk_invoice_stay; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.invoice
    ADD CONSTRAINT fk_invoice_stay FOREIGN KEY (stay_id) REFERENCES public.guest_stay(stay_id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: menu_item fk_menu_item_category; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.menu_item
    ADD CONSTRAINT fk_menu_item_category FOREIGN KEY (category_id) REFERENCES public.menu_category(category_id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: order_item fk_order_item_menu_item; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_item
    ADD CONSTRAINT fk_order_item_menu_item FOREIGN KEY (item_id) REFERENCES public.menu_item(item_id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: order_item fk_order_item_order; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_item
    ADD CONSTRAINT fk_order_item_order FOREIGN KEY (order_id) REFERENCES public.restaurant_order(order_id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: payment fk_payment_invoice; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment
    ADD CONSTRAINT fk_payment_invoice FOREIGN KEY (invoice_id) REFERENCES public.invoice(invoice_id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: reservation fk_reservation_guest; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reservation
    ADD CONSTRAINT fk_reservation_guest FOREIGN KEY (guest_id) REFERENCES public.guest(guest_id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: reservation_room fk_reservation_room_reservation; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reservation_room
    ADD CONSTRAINT fk_reservation_room_reservation FOREIGN KEY (reservation_id) REFERENCES public.reservation(reservation_id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: reservation_room fk_reservation_room_room; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reservation_room
    ADD CONSTRAINT fk_reservation_room_room FOREIGN KEY (room_id) REFERENCES public.room(room_id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: restaurant_order fk_restaurant_order_external_customer; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.restaurant_order
    ADD CONSTRAINT fk_restaurant_order_external_customer FOREIGN KEY (external_customer_id) REFERENCES public.external_customer(external_customer_id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: restaurant_order fk_restaurant_order_staff; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.restaurant_order
    ADD CONSTRAINT fk_restaurant_order_staff FOREIGN KEY (handled_by_staff_id) REFERENCES public.staff(staff_id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: restaurant_order fk_restaurant_order_stay; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.restaurant_order
    ADD CONSTRAINT fk_restaurant_order_stay FOREIGN KEY (stay_id) REFERENCES public.guest_stay(stay_id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: room fk_room_room_type; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.room
    ADD CONSTRAINT fk_room_room_type FOREIGN KEY (room_type_id) REFERENCES public.room_type(room_type_id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: service_request fk_service_request_service; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.service_request
    ADD CONSTRAINT fk_service_request_service FOREIGN KEY (service_id) REFERENCES public.hotel_service(service_id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: service_request fk_service_request_staff; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.service_request
    ADD CONSTRAINT fk_service_request_staff FOREIGN KEY (assigned_staff_id) REFERENCES public.staff(staff_id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: service_request fk_service_request_stay; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.service_request
    ADD CONSTRAINT fk_service_request_stay FOREIGN KEY (stay_id) REFERENCES public.guest_stay(stay_id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: service_request manager_all_service_requests; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY manager_all_service_requests ON public.service_request TO hotel_manager USING (true) WITH CHECK (true);


--
-- Name: service_request; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.service_request ENABLE ROW LEVEL SECURITY;

--
-- Name: service_request staff_own_service_requests; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY staff_own_service_requests ON public.service_request FOR SELECT TO hotel_receptionist USING ((assigned_staff_id = (NULLIF(current_setting('app.staff_id'::text, true), ''::text))::integer));


--
-- PostgreSQL database dump complete
--

\unrestrict Oblfz6eHDj1K5TzOPVAEtJ7Y0gAfRyqa1UX94OI78ig5FZ6woB5g6EhakWpX9TC

