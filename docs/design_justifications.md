# Design Justifications — Polyglot Persistence Capstone (Parts A, B & C)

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
- **Array / Collection (`staff.languages VARCHAR[]` & `service_request.request_tags VARCHAR[]`):**  
  `staff.languages` avoids an extra join table for spoken languages, while `service_request.request_tags` captures multi-valued operational flags (`'urgent'`, `'vip'`, `'eco_friendly'`, `'late_night'`) directly on high-volume service events so GIN indexing can be benchmarked realistically at 300,000 rows.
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

---

## Part C — PostgreSQL Performance & Tuning Study

### 1. Realistic Data Volume (`database/performance/01_seed_bulk_volume.sql`)
To ensure sequential scans are genuinely expensive, PostgreSQL is scaled natively with `generate_series()`:
- **Lookups / Entities:** 150 rooms, 30 services, 120 menu items, 150 staff, 5,000 guests, 2,000 external customers, and 4,950 historical completed stays (non-overlapping dates in 2020–2024).
- **Main Event Tables (Tuned):** **300,000 `service_request`** rows (skewed statuses: 88% `completed`, 6% `cancelled`, 4% `in_progress`, 2% `pending`; rare tag pair `{'urgent', 'vip'}` on ~0.33% of rows) and **200,000 `restaurant_order`** rows.

### 2. Three Representative Queries & Index Choices (`03_explain_queries.sql`, `04_create_perf_indexes.sql`)
1. **Q1 — Composite B-tree `(request_status, request_date)` on `service_request`:**  
   Filters pending requests inside a 1-month window (`WHERE request_status = 'pending' AND request_date >= '2025-06-01' AND request_date < '2025-07-01'`). Putting equality column `request_status` before range column `request_date` allows a single tight B-tree range scan (~0.03% of 300k rows) instead of scanning the entire table.
2. **Q2 — Composite B-tree `(stay_id, order_date DESC)` on `restaurant_order`:**  
   PostgreSQL does **not** automatically create indexes on Foreign Keys. Querying all orders for `stay_id = 1250 ORDER BY order_date DESC` without an index forces a 200k-row `Seq Scan` plus a `Sort`. The composite index eliminates both the full scan and the sort step.
3. **Q3 — GIN Index `(request_tags)` on `service_request`:**  
   Filters array containment (`WHERE request_tags @> ARRAY['urgent', 'vip']::VARCHAR[]`). Standard B-trees cannot accelerate `@>` containment over arbitrary array elements; a **GIN** index indexes every distinct tag posting list and intersects `'urgent'` and `'vip'` via a fast `Bitmap Index Scan`.

### 3. Before / After Benchmark Results Template
Run `02_drop_perf_indexes.sql`, `03_explain_queries.sql`, `04_create_perf_indexes.sql`, and `03_explain_queries.sql` against Docker to record the live numbers in your report:

| Query | Index Used | Before Plan & Timing | After Plan & Timing | Buffers (Before vs. After) |
| :--- | :--- | :--- | :--- | :--- |
| **Q1** (`service_request` status + date) | `idx_service_request_status_date` (B-tree) | `Seq Scan` *(record ms)* | `Index Scan` *(record ms)* | *(record shared hit/read)* |
| **Q2** (`restaurant_order` stay + sort) | `idx_restaurant_order_stay_date` (B-tree) | `Seq Scan` + `Sort` *(record ms)* | `Index Scan` *(record ms)* | *(record shared hit/read)* |
| **Q3** (`service_request.request_tags @>`) | `idx_service_request_tags_gin` (GIN) | `Seq Scan` *(record ms)* | `Bitmap Index Scan` *(record ms)* | *(record shared hit/read)* |

### 4. Index Trade-Offs (`05_index_tradeoffs.sql`)
Indexes speed up selective reads at two measurable costs:
- **Storage Overhead:** Each B-tree and GIN index consumes additional disk pages (`pg_indexes_size` vs. `pg_relation_size`).
- **Write Amplification:** Every `INSERT` (or indexed-column `UPDATE`) on `service_request` must update both the heap and all active B-tree/GIN index structures—especially GIN, which updates posting lists for every tag in the array. `05_index_tradeoffs.sql` times 20,000 `INSERT`s **with** vs. **without** the Part C indexes to quantify the exact write overhead.

---

## Optional Bonus — Citus Horizontal Distribution (`--profile citus`)

When started with `docker compose --profile citus up -d`, an optional 3-node Citus cluster (`citus_coordinator` on port `5433` + `citus_worker_1` + `citus_worker_2`, running `citusdata/citus:14.2.0-pg17`) runs alongside the standard stack. Script `06_citus_distributed_demo.sql`:
- Marks `citus_hotel_service` as a **reference table** (`create_reference_table`) replicated to all workers.
- Shards `citus_service_request` (300,000 rows) across 32 distributed shards by `stay_id` (`create_distributed_table('citus_service_request', 'stay_id')`).
- Demonstrates both **parallel multi-shard aggregation** (pushed down to workers) and **single-shard routing** (`WHERE stay_id = 1250`), enabling a direct comparison with single-node PostgreSQL 18.
