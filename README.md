# Hotel Management System (Polyglot Persistence Capstone)

A database capstone project (UEF11 — Université Constantine 2) for managing hotel operations using **PostgreSQL 18** (object-relational ACID core) and **MongoDB 8.0** (document-native room catalog & guest reviews), orchestrated via Docker Compose.

> **Current Scope:** Parts **A** (PostgreSQL Object-Relational Core) and **B** (MongoDB Native Store) are ready for clean rebuild. Part **C** (performance study) is run with the scripts of `database/scripts`; see section 6.

---

## 1. Technologies

- **PostgreSQL 18 (`postgres:18-alpine`)** — 3NF schema, composite types, arrays, table inheritance, PL/pgSQL functions/triggers/procedures, GiST exclusion & `FOR UPDATE` locking, views, materialized views, RBAC, and Row-Level Security (RLS).
- **MongoDB 8.0 (`mongo:8.0`)** — Native document store (`room_catalog` + 10,000 `guest_reviews`) with nested documents, polymorphic sub-documents, multikey indexes, and aggregation pipelines.
- **Docker & Docker Compose** — Single-command clean initialization (`docker compose down -v && docker compose up -d`).

---

## 2. Project Structure

```text
Hotel-Management-System/
├── database/
│   ├── init/                                  # Auto-executed in order on fresh PG startup
│   │   ├── 00_extensions_and_types.sql        # btree_gist + address_type composite type
│   │   ├── 01_create_tables.sql               # room_type, room
│   │   ├── 02_create_guest_reservation_tables.sql # guest, reservation, reservation_room (GiST)
│   │   ├── 03_create_stay_customer_tables.sql # guest_stay, external_customer
│   │   ├── 04_create_restaurant_tables.sql    # menu_category, menu_item, restaurant_order, order_item
│   │   ├── 05_create_services_staff_tables.sql# hotel_service, staff (languages[]), service_request
│   │   ├── 06_create_invoice_payment_tables.sql # invoice, invoice_item, payment
│   │   ├── 07_create_audit_inheritance.sql   # INHERITS hierarchy: hotel_audit_log -> children
│   │   ├── 08_functions_procedures_triggers.sql # PL/pgSQL business logic & audit triggers
│   │   ├── 09_views_and_materialized_views.sql # 3 views + 2 materialized views
│   │   ├── 10_roles_and_rls.sql               # 3 roles, GRANT/REVOKE, RLS on service_request
│   │   └── 11_seed_sample_data.sql            # Clean relative-date seed + MV refresh
│   ├── mongodb/
│   │   ├── seed.js                            # Auto-seeded on fresh MongoDB startup (10,008 docs)
│   │   ├── index_study.js                     # Index measures with explain()
│   │   └── queries.js                         # 5 meaningful MQL & aggregation queries
│   ├── tests/
│   │   ├── test_security_rls.sql              # Automated RBAC + RLS verification
│   │   └── test_concurrency.sql               # Automated & two-terminal concurrency demo
│   └── scripts/                               # Part C: volume, indexes, measures
├── docs/
│   ├── design_justifications.md               # Written defense justifications (Parts A & B)
│   ├── mongodb_index_study.md                # Part B: MongoDB indexes, explain() before/after
│   ├── er_diagram.png / .svg                 # ER diagram (20 tables)
│   └── performance_study.md                  # Part C: before/after measures
├── .env.example
├── docker-compose.yml
└── README.md
```

---

### ER diagram

![ER diagram of the 20 PostgreSQL tables](docs/er_diagram.png)

---

## 3. Quick Start (Clean Rebuild)

Optional: copy `.env.example` to `.env` and customize passwords. Safe local defaults (`hotel_admin` / `hotel_pg_pass`, `hotel_mongo_admin` / `hotel_mongo_pass`) are already configured in `docker-compose.yml` so clean rebuilds work out of the box.

```powershell
# Remove old volumes and rebuild both databases cleanly from scratch
docker compose down -v
docker compose up -d

# Check container health
docker compose ps
```

Both `hotel_management_db` (PostgreSQL 18) and `hotel_management_mongodb` (MongoDB 8.0) initialize and seed automatically on startup.

---

## 4. Verify & Showcase Part A (PostgreSQL)

### 4.1 Check Schema, Views, Materialized Views, and Inheritance
```powershell
docker compose exec postgres psql -U hotel_admin -d hotel_management -c "\dt+"
docker compose exec postgres psql -U hotel_admin -d hotel_management -c "SELECT * FROM v_room_availability;"
docker compose exec postgres psql -U hotel_admin -d hotel_management -c "SELECT * FROM v_invoice_details;"
docker compose exec postgres psql -U hotel_admin -d hotel_management -c "SELECT * FROM mv_room_occupancy;"
docker compose exec postgres psql -U hotel_admin -d hotel_management -c "SELECT * FROM mv_monthly_revenue;"
docker compose exec postgres psql -U hotel_admin -d hotel_management -c "SELECT audit_id, tableoid::regclass AS source_table, action, performed_by, event_time FROM hotel_audit_log ORDER BY audit_id;"
```

### 4.2 Run Security & Row-Level Security Tests
```powershell
docker compose exec postgres psql -U hotel_admin -d hotel_management -f /tests/test_security_rls.sql
```

### 4.3 Run Concurrency & Transaction-Safety Tests
```powershell
docker compose exec postgres psql -U hotel_admin -d hotel_management -f /tests/test_concurrency.sql
```
To demonstrate live two-session blocking during the oral defense, follow **Part 2** inside `database/tests/test_concurrency.sql` across two separate terminals.

### 4.4 Live Procedure Demo (`check_in_guest`)
Reservation room `3` (Room `301`, confirmed for `CURRENT_DATE`) is seeded ready for check-in:
```powershell
docker compose exec postgres psql -U hotel_admin -d hotel_management -c "CALL check_in_guest(3);"
```

---

## 5. Verify & Showcase Part B (MongoDB)

### 5.1 Check Seeded Document Counts
```powershell
docker compose exec mongodb mongosh -u hotel_mongo_admin -p hotel_mongo_pass --authenticationDatabase admin hotel_management_nosql --eval "print('room_catalog:', db.room_catalog.countDocuments(), 'guest_reviews:', db.guest_reviews.countDocuments())"
```
Expected: `room_catalog: 8 guest_reviews: 10000`.

### 5.2 Run the 5 Meaningful MongoDB Queries
```powershell
docker compose exec mongodb mongosh -u hotel_mongo_admin -p hotel_mongo_pass --authenticationDatabase admin --file /scripts/queries.js
```

Queries demonstrated in `database/mongodb/queries.js`:
1. **Nested Dot Notation:** Top 5 business reviews with `ratings.cleanliness >= 4` and `trip_details.wifi_rating >= 4`.
2. **`$elemMatch` Array Query:** Rooms in `room_catalog` with a summer seasonal discount $\ge 10\%$.
3. **Aggregation (`$group` + `$avg`):** Review count and average sub-ratings by `room_type`.
4. **Aggregation (`$unwind` + `$group` + `$sort`):** Top 5 most frequent review tags and their average rating.
5. **Aggregation (`$group` + `$cond`):** Review volume and management reply rate (%) by `trip_type`.

### 5.3 Index Study
```powershell
docker compose exec mongodb mongosh -u hotel_mongo_admin -p hotel_mongo_pass --authenticationDatabase admin --file /scripts/index_study.js
```

Compares three review queries without and with indexes using `explain("executionStats")`. Results: [docs/mongodb_index_study.md](docs/mongodb_index_study.md).

---

## 6. Part C: Load the Large Data Volume (PostgreSQL)

The normal startup loads only the small demo data. For the performance study, run this once on a fresh build, **after** the tests of section 4 (they expect the small seed):

```powershell
docker compose exec postgres psql -U hotel_admin -d hotel_management -f /scripts/08_generate_volume.sql
```

It uses `generate_series` to add 200 rooms, 5,000 guests, 10,000 staff, 66,600 reservations and stays, and 999,000 service requests (about 25 seconds). `setseed` makes the data identical when rebuilt on the same day; dates are relative to the current day. To return to the small demo data, rebuild with `docker compose down -v` then `up -d`.

The measures before and after the indexes, and the commands to reproduce them, are in [docs/performance_study.md](docs/performance_study.md).

---

## 7. Design Justifications
See [docs/design_justifications.md](docs/design_justifications.md) for the complete write-up of the object-relational modeling choices, table inheritance rationale, concurrency anomalies prevented, RBAC/RLS security model, and the half-page MongoDB justification.
