# Part C: Performance Study

## Setup

- PostgreSQL 18 (`postgres:18-alpine`, the version of the project and of the course lab) in Docker, default settings.
- Data from `database/scripts/08_generate_volume.sql`: 999,003 rows in `service_request` (73 MB) and 10,004 rows in `staff`.
- Each script was run 6 times before and 6 times after the indexes. The tables show the **median** execution time. All pages were already in memory (`shared hit`, no disk read).

## Before / after

| Query | Index | Plan before | Plan after | Time before | Time after | Pages before | Pages after |
|---|---|---|---|---|---|---|---|
| 1. Pending requests of the last 30 days | B-tree `(request_status, request_date)` | Parallel Seq Scan | Index Scan | 22.7 ms | 0.22 ms (about 100x faster) | 9,337 | 83 |
| 2. Last 20 requests of one receptionist, through RLS | B-tree `(assigned_staff_id)` | Parallel Seq Scan + Sort | Bitmap Index Scan + Sort | 54.6 ms | 0.45 ms (about 120x faster) | 9,413 | 104 |
| 3. Staff who speak Japanese | GIN `(languages)` | Seq Scan | Bitmap Index Scan | 1.6 ms | 0.15 ms (about 11x faster) | 167 | 52 |

## Why each index

1. **Composite B-tree.** The equality column (`request_status`) comes first and the range column (`request_date`) second, so the matching rows are next to each other in the index.
2. **B-tree for the RLS policy.** The query has no `WHERE`: the policy adds `assigned_staff_id = app.staff_id`. Without this index, every receptionist query reads the whole table.
3. **GIN on the array.** A B-tree stores the whole array as one value and cannot answer `languages @> ARRAY['Japanese']`. A GIN index has one entry per language.

## When the index does not help

`WHERE request_status = 'completed'` returns 94% of the table. PostgreSQL keeps the Seq Scan even with the index (94 ms before, 95 ms after), because reading the whole table is cheaper than jumping through the index for almost every row.

## Trade-off: the cost of the indexes

| | Without the new indexes | With them | Difference |
|---|---|---|---|
| Insert 50,000 requests: writing the rows and indexes | 100 ms | 261 ms | 2.6x slower |
| Same insert, total time with the foreign key checks | 2,200 ms | 2,319 ms | +5% |
| Storage of the two new indexes on `service_request` | 0 | 46 MB (39 + 7) | +46 MB |

Each insert must also update every index, so the write itself is 2.6 times slower. The total grows much less because most of the insert time is spent checking the three foreign keys, which the new indexes do not change. The new indexes also use more than half the size of the table (73 MB).

We accept this cost because a hotel reads its requests much more often than it writes them. For the same reason we did not index every column.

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
