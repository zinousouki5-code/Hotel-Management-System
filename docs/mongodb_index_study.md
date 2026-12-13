# Part B: MongoDB Index Study

## Setup

- MongoDB 8.0 (`mongo:8.0`) in Docker, default settings.
- Collection `guest_reviews`: 10,000 documents (4.5 MB).
- Script: `database/mongodb/index_study.js`. It drops the indexes, measures, creates them again and measures again.
- Plans and documents read come from `explain("executionStats")`. Times are the median of 200 executions, measured from `mongosh`. The script was run 3 times and the tables show the middle value.

## Before / after

| Query | Index | Plan before | Plan after | Documents read | Time |
|---|---|---|---|---|---|
| A. Latest 5 good business reviews | `{ trip_type: 1, created_at: -1 }` | COLLSCAN + SORT | IXSCAN + FETCH | 10,000 → 7 | 6.9 → 0.7 ms |
| B. Latest 10 reviews with the tag `parking` | `{ tags: 1, created_at: -1 }` (multikey) | COLLSCAN + SORT | IXSCAN + FETCH | 10,000 → 10 | 6.8 → 0.7 ms |
| C. Best 10 reviews of the suites | `{ room_type: 1, overall_rating: -1 }` | COLLSCAN + SORT | IXSCAN + FETCH | 10,000 → 10 | 5.5 → 0.6 ms |
| D. Average rating per tag | none can help | COLLSCAN | COLLSCAN | 10,000 → 10,000 | about 17 ms both |

## Why each index

- **Filter field first, sort field second.** MongoDB goes directly to the matching entries, already sorted. The SORT stage disappears and it stops after the first 5 or 10 results.
- **Multikey index.** `tags` is an array, so the index stores one entry per tag. This is the same idea as the GIN index on `staff.languages` in PostgreSQL.
- **Query A** reads 7 documents for 5 results: `cleanliness` and `wifi_rating` are not in the index, so they are checked after the document is read.

## When the index does not help

Query D computes an average over all the reviews. It has no filter, so every document must be read and MongoDB keeps the COLLSCAN.

## Cost

| | Without the indexes | With them |
|---|---|---|
| Insert 10,000 reviews | 108 ms | 188 ms (1.7x slower) |
| Storage of the three indexes | 0 | 540 KB (12% of the data) |

The multikey index is the largest (308 KB) because each review has several tags. We accept the cost because reviews are read much more often than they are written.

## Change in the seed data

In the first version of `seed.js`, the trip type, the cleanliness and the Wi-Fi rating all depended on `i % 3`. They were always linked, so query 1 returned no result. They now use different counters, and query 1 returns 5 reviews. The old index on `tags` alone was replaced by `{ tags: 1, created_at: -1 }`, which also covers searches on `tags` alone.

## Reproduce

`seed.js` runs only when the MongoDB volume is empty, so start from a clean rebuild (README section 3), then:

```powershell
docker compose exec mongodb mongosh -u hotel_mongo_admin -p hotel_mongo_pass --authenticationDatabase admin --file /scripts/index_study.js
```
