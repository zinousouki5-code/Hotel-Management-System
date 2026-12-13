# Part C: Performance Study

## Setup

- PostgreSQL 17 (the course lab image `postgres:17`) in Docker, default settings.
- Data from `database/scripts/08_generate_volume.sql`: 999,003 rows in `service_request` (77 MB) and 10,004 rows in `staff`.
- Each script was run 6 times before and 6 times after the indexes. The tables show the **median** execution time. All pages were already in memory (`shared hit`, no disk read).

## Before / after

| Query | Index | Plan before | Plan after | Time before | Time after | Pages before | Pages after |
|---|---|---|---|---|---|---|---|
| 1. Pending requests of the last 30 days | B-tree `(request_status, request_date)` | Parallel Seq Scan | Index Scan | 24.6 ms | 0.16 ms (about 150x faster) | 9,337 | 83 |
| 2. Last 20 requests of one receptionist, through RLS | B-tree `(assigned_staff_id)` | Parallel Seq Scan + Sort | Bitmap Index Scan + Sort | 56.5 ms | 0.43 ms (about 130x faster) | 9,411 | 104 |
| 3. Staff who speak Japanese | GIN `(languages)` | Seq Scan | Bitmap Index Scan | 2.0 ms | 0.15 ms (about 14x faster) | 167 | 52 |

## Why each index

1. **Composite B-tree.** The equality column (`request_status`) comes first and the range column (`request_date`) second, so the matching rows are next to each other in the index.
2. **B-tree for the RLS policy.** The query has no `WHERE`: the policy adds `assigned_staff_id = app.staff_id`. Without this index, every receptionist query reads the whole table.
3. **GIN on the array.** A B-tree stores the whole array as one value and cannot answer `languages @> ARRAY['Japanese']`. A GIN index has one entry per language.

## When the index does not help

`WHERE request_status = 'completed'` returns 94% of the table. PostgreSQL keeps the Seq Scan even with the index (102 ms before and after), because reading the whole table is cheaper than jumping through the index for almost every row.

## Trade-off: the cost of the indexes

| | Without the new indexes | With them | Difference |
|---|---|---|---|
| Insert 50,000 requests | 701 ms | 860 ms | +23% |
| Size of the indexes on `service_request` | 24 MB | 69 MB | +45 MB |

Each insert must also update every index, and the indexes are now almost as large as the table (77 MB). We accept this cost because a hotel reads its requests much more often than it writes them. For the same reason we did not index every column.

## Limits

- Our "before" times are tens of milliseconds, not hundreds, because the whole table is in memory and PostgreSQL uses parallel workers. The number of pages read shows the gain independently of the machine.
- 10,000 staff members is not realistic for one hotel. This volume exists only to test the GIN index.

## Reproduce

On a fresh build, in this order:

```powershell
docker compose exec postgres psql -U hotel_admin -d hotel_management -f /scripts/08_generate_volume.sql
docker compose exec postgres psql -U hotel_admin -d hotel_management -f /scripts/10_performance_tests.sql
docker compose exec postgres psql -U hotel_admin -d hotel_management -f /scripts/11_index_tradeoff.sql
docker compose exec postgres psql -U hotel_admin -d hotel_management -f /scripts/09_performance_indexes.sql
docker compose exec postgres psql -U hotel_admin -d hotel_management -f /scripts/10_performance_tests.sql
docker compose exec postgres psql -U hotel_admin -d hotel_management -f /scripts/11_index_tradeoff.sql
```

Times change from one machine to another; the plans and the gain should stay similar.
