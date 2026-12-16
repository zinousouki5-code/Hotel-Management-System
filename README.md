# Hotel Management System (Polyglot Persistence Capstone)

A database capstone project (UEF11 — Université Constantine 2) for managing hotel operations using **PostgreSQL 18** (object-relational ACID core + performance tuning), **MongoDB 8.0** (document-native room catalog & guest reviews), and optional **Citus** horizontal distribution, orchestrated via Docker Compose.

---

## 1. Technologies

- **PostgreSQL 18 (`postgres:18-alpine`)** — 3NF schema, composite types, arrays, table inheritance, PL/pgSQL functions/triggers/procedures, GiST exclusion & `FOR UPDATE` locking, views, materialized views, RBAC, Row-Level Security (RLS), and B-tree/GIN indexing.
- **MongoDB 8.0 (`mongo:8.0`)** — Native document store (`room_catalog` + 10,000 `guest_reviews`) with nested documents, polymorphic sub-documents, multikey indexes, and aggregation pipelines.
- **Citus (`citusdata/citus:14.2.0-pg17`, optional `--profile citus`)** — Distributed coordinator + 2 workers for comparing single-node vs. sharded query execution.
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
│   │   ├── 05_create_services_staff_tables.sql# hotel_service, staff (languages[]), service_request (request_tags[])
│   │   ├── 06_create_invoice_payment_tables.sql # invoice, invoice_item, payment
│   │   ├── 07_create_audit_inheritance.sql   # INHERITS hierarchy: hotel_audit_log -> children
│   │   ├── 08_functions_procedures_triggers.sql # PL/pgSQL business logic & audit triggers
│   │   ├── 09_views_and_materialized_views.sql # 3 views + 2 materialized views
│   │   ├── 10_roles_and_rls.sql               # 3 roles, GRANT/REVOKE, RLS on service_request
│   │   └── 11_seed_sample_data.sql            # Clean relative-date seed + MV refresh
│   ├── mongodb/
│   │   ├── seed.js                            # Auto-seeded on fresh MongoDB startup (10,008 docs)
│   │   └── queries.js                         # 5 meaningful MQL & aggregation queries
│   ├── performance/                           # Part C & Citus Bonus
│   │   ├── 01_seed_bulk_volume.sql            # generate_series loader (~512k rows)
│   │   ├── 02_drop_perf_indexes.sql           # Reset to un-indexed baseline
│   │   ├── 03_explain_queries.sql             # 3 EXPLAIN (ANALYZE, BUFFERS) benchmark queries
│   │   ├── 04_create_perf_indexes.sql         # 2 composite B-tree + 1 GIN index
│   │   ├── 05_index_tradeoffs.sql             # Storage size + 20k INSERT write-cost comparison
│   │   └── 06_citus_distributed_demo.sql      # Optional 300k-row Citus sharding & comparison
│   └── tests/
│       ├── test_security_rls.sql              # Automated RBAC + RLS verification
│       └── test_concurrency.sql               # Automated & two-terminal concurrency demo
├── docs/
│   └── design_justifications.md               # Written defense justifications (Parts A, B & C)
├── .env.example
├── docker-compose.yml
└── README.md
```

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

---

## 6. Verify & Showcase Part C (Performance & Tuning)

> **Tip:** Run Part A tests (`test_security_rls.sql` and `test_concurrency.sql`) **before** scaling up to 500k+ rows, since `test_security_rls.sql` asserts the exact initial reference row counts.

### 6.1 Load Realistic Volume (~512,000 rows via `generate_series`)
```powershell
docker compose exec postgres psql -U hotel_admin -d hotel_management -f /performance/01_seed_bulk_volume.sql
```

### 6.2 Measure BEFORE Indexing (`EXPLAIN (ANALYZE, BUFFERS)`)
```powershell
docker compose exec postgres psql -U hotel_admin -d hotel_management -f /performance/02_drop_perf_indexes.sql
docker compose exec postgres psql -U hotel_admin -d hotel_management -f /performance/03_explain_queries.sql
```

### 6.3 Add Indexes (2 Composite B-tree + 1 GIN) and Measure AFTER
```powershell
docker compose exec postgres psql -U hotel_admin -d hotel_management -f /performance/04_create_perf_indexes.sql
docker compose exec postgres psql -U hotel_admin -d hotel_management -f /performance/03_explain_queries.sql
```

### 6.4 Measure Storage & Write-Cost Trade-Offs
```powershell
docker compose exec postgres psql -U hotel_admin -d hotel_management -f /performance/05_index_tradeoffs.sql
```

---

## 7. Optional Bonus — Citus Distributed Table Comparison

Start the 3-node Citus profile alongside the main lab (`citus_coordinator` exposed on port `5433`):

```powershell
docker compose --profile citus up -d
docker compose ps
```

Run the distributed setup, 300k-row shard load, and distributed `EXPLAIN (ANALYZE, BUFFERS)` queries:

```powershell
docker compose exec citus_coordinator psql -U hotel_admin -d hotel_management -f /performance/06_citus_distributed_demo.sql
```

Compare directly with the same analytical aggregation on single-node PostgreSQL 18 (after loading `01_seed_bulk_volume.sql`):

```powershell
docker compose exec postgres psql -U hotel_admin -d hotel_management -c "EXPLAIN (ANALYZE, BUFFERS) SELECT hs.service_name, sr.request_status, COUNT(*) AS total_requests, SUM(sr.quantity * sr.unit_price) AS total_revenue FROM service_request sr JOIN hotel_service hs ON sr.service_id = hs.service_id GROUP BY hs.service_name, sr.request_status ORDER BY total_revenue DESC LIMIT 10;"
```

---

## 8. Design Justifications
See [docs/design_justifications.md](docs/design_justifications.md) for the complete write-up of the object-relational modeling choices, table inheritance rationale, concurrency anomalies prevented, RBAC/RLS security model, half-page MongoDB justification, Part C performance study, and Citus bonus.
