# Design Justifications — Polyglot Persistence Capstone (Parts A & B)

This document summarizes the architectural and database modeling decisions for the **Hotel Management System** so every team member can explain and defend them clearly during the oral defense.

---

## Part A — PostgreSQL Object-Relational Core

### 1. Why Relational 3NF Is the Backbone
Bookings, guest stays, restaurant orders, service charges, invoices, and payments require strict **ACID transactions**, **referential integrity**, and **business constraints**:
- Rooms cannot be double-booked on overlapping dates.
- An invoice item must point to **exactly one** valid charge source (`num_nonnulls(reservation_room_id, order_item_id, request_id) = 1`).
- Completed payments must never exceed `invoice.total_amount`.

Keeping these 17 tables in **3NF** prevents update anomalies (e.g., changing a room type's `base_price` does not corrupt historical `agreed_nightly_price` on `reservation_room`).

### 2. Object-Relational Features (Chapter 3)
Each PostgreSQL object-relational feature is used only where it fits naturally:
- **Composite Type (`address_type` on `guest.address`):**  
  A guest's `(street, city, postal_code, country)` is a single structured value always read and updated together as part of the guest profile. Modeling it as a composite type avoids creating a separate `address` table and extra joins while keeping individual fields (`(address).city`) queryable.
- **Array / Collection (`staff.languages VARCHAR[]`):**  
  Each employee speaks a short list of languages. Storing `languages VARCHAR[]` eliminates a `language` + `staff_language` join table for a low-cardinality attribute while supporting fast containment queries (`languages @> ARRAY['English']::VARCHAR[]`).
- **Table Inheritance (`hotel_audit_log` -> `reservation_audit_log`, `payment_audit_log`):**  
  - *Why inheritance fits here:* Append-only audit logs share common columns (`audit_id`, `event_time`, `action`, `performed_by`, `notes`) while adding event-specific fields (`reservation_id`, `old_status`, `new_status` vs. `payment_id`, `invoice_id`, `amount`, `payment_status`). Crucially, **no other table references an audit log with a foreign key**, so PostgreSQL's `INHERITS` limitation (foreign keys and `UNIQUE` constraints do not span parent/child tables) does not cause any problem, and managers can query all audit history in one shot via `SELECT * FROM hotel_audit_log`.
  - *Why `guest`, `external_customer`, and `staff` do NOT inherit from a `person` parent:* Those tables are targets of foreign keys from `reservation`, `restaurant_order`, `service_request`, and `invoice`. Using PostgreSQL `INHERITS` on them would break `FOREIGN KEY` enforcement across child tables.

### 3. PL/pgSQL Logic & Transaction-Safe Concurrency Control
- **Business Logic:**
  - `calculate_invoice_paid_amount`, `update_invoice_payment_status`, and `recalculate_invoice_total` keep `invoice.total_amount` and `invoice.invoice_status` automatically consistent whenever items or payments change.
  - Triggers automatically sync `reservation_room.reservation_status`, validate `invoice_item` ownership, enforce payment caps, and write immutable records into `reservation_audit_log` and `payment_audit_log`.
  - Procedure `check_in_guest(p_reservation_room_id)` atomically checks confirmation, room operational status, current date window, and duplicate-stay absence before inserting `guest_stay`.
- **Concurrency Anomalies Prevented:**
  1. **Double-Booking (Write Skew / Phantom Overlap Anomaly):**  
     Under PostgreSQL's default `READ COMMITTED` isolation, two concurrent sessions checking that Room 101 is free and inserting overlapping dates would both pass an application-level `SELECT` check. We prevent this structurally with `excl_room_reservation_overlap` (`EXCLUDE USING GIST (room_id WITH =, daterange(check_in_date, check_out_date, '[)') WITH &&) WHERE (reservation_status <> 'cancelled')`), which acquires GiST index-level conflict locks and immediately rejects the second overlapping transaction.
  2. **Overpayment & Duplicate Check-In (Lost Update / Check-Then-Act Anomaly):**  
     Two concurrent cashiers inserting payments on the same invoice could each read `existing_paid = 1600` and both allow a `1500` payment on a `3600` invoice (totaling `4600`). Inside `validate_payment_amount()` and `recalculate_invoice_total()`, we execute `SELECT ... FROM invoice ... FOR UPDATE` (ordered by `invoice_id` to prevent deadlocks), serializing concurrent modifications on that invoice. Similarly, `check_in_guest()` locks `rr, r` with `FOR UPDATE OF rr, r` so two receptionists cannot check in the same reservation twice.

### 4. Views, Materialized Views, and Security Model
- **Views (`v_room_availability`, `v_invoice_details`, `v_guest_stay_invoice_details`)** provide always-fresh operational summaries without duplicating data.
- **Materialized Views (`mv_monthly_revenue`, `mv_room_occupancy`)** pre-aggregate reporting metrics with `UNIQUE` indexes enabling `REFRESH MATERIALIZED VIEW CONCURRENTLY`.
- **RBAC + RLS:** Three least-privilege roles (`hotel_manager`, `hotel_receptionist`, `hotel_restaurant`) restrict table, sequence, and procedure access. Row-Level Security (`service_request`) ensures receptionists can only view service requests assigned to their active session's `app.staff_id`, while managers have full visibility and audit tables remain read-only (`REVOKE INSERT, UPDATE, DELETE`) even for managers (populated only via `SECURITY DEFINER` triggers).

---

## Part B — MongoDB Native Document Store (Half-Page Justification)

### Sub-Domain Moved to MongoDB
While PostgreSQL handles reservations, stays, orders, and billing, **MongoDB (`hotel_management_nosql`)** owns the guest-facing **`room_catalog`** (8 rich room showcase documents) and **`guest_reviews`** (10,000 post-stay review documents), referencing PostgreSQL IDs (`room_id`, `guest_id`, `stay_id`).

### Access Patterns & Why MongoDB Fits Better
1. **Single-Fetch Self-Contained Documents:** Displaying a room page or a guest review feed reads nested ratings (`ratings.cleanliness`, `ratings.service`, `ratings.food`), `tags[]` arrays, `seasonal_packages[]`, and an optional embedded `management_reply` in **one document lookup** without multi-table JOINs.
2. **Polymorphic / Evolving Schemas:** Different room categories and trip types carry different attributes: Suites include `suite_extras: { jacuzzi, lounge_area_sqm, panoramic_view }`, accessible rooms include `accessibility: { roll_in_shower, door_width_cm }`, `"business"` reviews embed `{ wifi_rating, workspace_ok }`, and `"family"` reviews embed `{ kids_friendly, extra_bed_used }`. MongoDB stores these cleanly in native documents without schema migrations.
3. **Flexible Array & Aggregation Analytics:** Multikey indexes on `tags` and MongoDB's aggregation pipeline (`$unwind`, `$group`, `$elemMatch`, `$cond`) compute tag trends, per-room-type rating averages, and management reply rates naturally.

### What PostgreSQL Would Lose Here
Modeling these same requirements in relational 3NF PostgreSQL would force either:
- **Sparse nullable columns** across `room` and `review` tables for attributes that only apply to suites, accessible rooms, or specific trip types;
- **Extra child/EAV tables** (`review_tags`, `review_replies`, `room_amenities`, `room_seasonal_packages`) requiring 4–5 JOINs just to render one review list or room card; or
- **Opaque `JSONB` columns**, which sacrifice native array-element pipelines like `$unwind` / `$elemMatch` and schema ergonomics for document-centric workloads.
