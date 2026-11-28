# Hotel Management System

A database project for managing the operations of a single hotel using PostgreSQL, MongoDB, and Docker.

## 1. Technologies

- PostgreSQL 17 (Alpine)
- MongoDB 8.0
- Docker and Docker Compose
- SQL and PL/pgSQL
- MongoDB Query Language (MQL)
- JavaScript (MongoDB seed and query scripts)

## 2. Project Structure

```text
Hotel-Management-System/
├── database/
│   ├── init/
│   │   ├── 01_create_tables.sql
│   │   ├── 02_create_guest_reservation_tables.sql
│   │   ├── 03_create_stay_customer_tables.sql
│   │   ├── 04_create_restaurant_tables.sql
│   │   ├── 05_create_services_staff_tables.sql
│   │   └── 06_create_invoice_payment_tables.sql
│   ├── scripts/
│   │   ├── 07_reservation_overlap_protection.sql
│   │   ├── 08_roles_and_permissions.sql
│   │   ├── 09_performance_indexes.sql
│   │   └── 10_performance_tests.sql
│   ├── mongodb/
│   │   ├── seed.js
│   │   └── queries.js
│   ├── schema_backup.sql
│   └── data_backup.sql
├── .env.example
├── .gitignore
├── docker-compose.yml
└── README.md
```

## 3. Prerequisites

Install the following tools:

- Docker Desktop
- Docker Compose

## 4. Environment Configuration

Create a `.env` file in the project root by copying `.env.example`.

Configure the following variables:

```env
POSTGRES_DB=hotel_management
POSTGRES_USER=hotel_admin
POSTGRES_PASSWORD=YOUR_STRONG_PASSWORD
POSTGRES_PORT=5432

MONGO_ROOT_USERNAME=hotel_mongo_admin
MONGO_ROOT_PASSWORD=YOUR_MONGO_STRONG_PASSWORD
MONGO_PORT=27017
```

Replace the placeholder passwords with strong local passwords.

**Important:** Never commit the `.env` file or expose database credentials in a public repository.

## 5. Start the Databases

From the project root, run:

```powershell
docker compose up -d
```

Check the containers:

```powershell
docker compose ps
```

Both PostgreSQL and MongoDB should be running and healthy.

### PostgreSQL readiness

```powershell
docker compose exec postgres pg_isready -U hotel_admin -d hotel_management
```

### MongoDB readiness

```powershell
docker compose exec mongodb mongosh -u hotel_mongo_admin -p --authenticationDatabase admin --eval "db.adminCommand({ ping: 1 })"
```

Enter the MongoDB password when prompted.

## 6. PostgreSQL Initialization

The SQL files inside `database/init` are automatically executed when PostgreSQL initializes a new, empty data directory.

They are not executed again when an existing Docker volume is reused.

## 7. Restore the Complete PostgreSQL Database Backup

The complete database backup consists of two files:

- `database/schema_backup.sql`: database structure, types, functions, procedures, triggers, views, materialized views, and RLS policies.
- `database/data_backup.sql`: sample data and identity sequence values.

For a new, empty database, restore the schema first:

```powershell
Get-Content .\database\schema_backup.sql -Raw |
docker compose exec -T postgres psql -U hotel_admin -d hotel_management
```

Then restore the data:

```powershell
cmd /c "docker compose exec -T postgres psql -U hotel_admin -d hotel_management < database\data_backup.sql"
```

Apply the roles and permissions:

```powershell
Get-Content .\database\scripts\08_roles_and_permissions.sql -Raw |
docker compose exec -T postgres psql -U hotel_admin -d hotel_management
```

The backup restore procedure should be used with a new, empty database. Do not restore it over an existing populated database.

## 8. MongoDB Database and Sample Data

MongoDB uses a separate database named `hotel_management_nosql`.

The database contains five collections:

| Collection | Description |
|---|---|
| `guests` | Guest information and embedded addresses |
| `reservations` | Reservations with embedded room details |
| `menu_items` | Restaurant menu items |
| `restaurant_orders` | Guest and external restaurant orders |
| `service_requests` | Guest service requests |

The sample dataset contains 12 documents.

### 8.1 Initialize MongoDB Sample Data

The file `database/mongodb/seed.js` creates and populates the five collections.

From the project root, copy the seed file into the MongoDB container:

```powershell
docker cp .\database\mongodb\seed.js hotel_management_mongodb:/tmp/seed.js
```

Execute the seed script:

```powershell
docker compose exec mongodb mongosh -u hotel_mongo_admin -p --authenticationDatabase admin hotel_management_nosql --file /tmp/seed.js
```

Enter the MongoDB password when prompted.

The script clears the existing documents in the five collections before inserting the sample data. It can therefore be executed repeatedly without accumulating duplicate sample documents.

Expected result:

```text
MongoDB seed completed successfully!
Guests: 2
Reservations: 2
Menu Items: 4
Restaurant Orders: 2
Service Requests: 2
Total Documents: 12
```

### 8.2 Connect to MongoDB

Open a MongoDB shell:

```powershell
docker compose exec mongodb mongosh -u hotel_mongo_admin -p --authenticationDatabase admin
```

Select the project database:

```javascript
use hotel_management_nosql
```

Display the collections:

```javascript
show collections
```

Exit the shell:

```javascript
exit
```

### 8.3 MongoDB Queries

The file `database/mongodb/queries.js` contains five tested queries demonstrating different MongoDB querying and aggregation capabilities.

| Query | Operation | Description |
|---|---|---|
| Query 1 | Nested Field Query | Finds guests based on their embedded address city. |
| Query 2 | `$elemMatch` | Finds reservations containing rooms with a nightly price of at least 4500. |
| Query 3 | `$unwind` and `$group` | Calculates restaurant order totals using item quantities and unit prices. |
| Query 4 | `$lookup` | Joins reservations with guest information from the `guests` collection. |
| Query 5 | `$group` and `$multiply` | Groups service requests by status and calculates the total cost for each status. |

#### Execute the queries

From the project root, copy the query file into the MongoDB container:

```powershell
docker cp .\database\mongodb\queries.js hotel_management_mongodb:/tmp/queries.js
```

Execute all five queries:

```powershell
docker compose exec mongodb sh -c 'mongosh -u "$MONGO_INITDB_ROOT_USERNAME" -p --authenticationDatabase admin hotel_management_nosql --file /tmp/queries.js'
```

Enter the MongoDB password when prompted.

The script displays the results of each query with a descriptive heading.

**Verified sample results:**

- Query 1: Two guests found in Constantine.
- Query 2: Reservation 1 found with a nightly room price of 5000.
- Query 3: Restaurant order totals calculated as 3200 and 2200.
- Query 4: Reservations successfully associated with Ahmed Benali and Sara Mansouri.
- Query 5: Completed requests total 500, while pending requests total 600.

All five queries were executed successfully against the sample dataset.

## 9. Connect to PostgreSQL

Open a PostgreSQL shell:

```powershell
docker compose exec postgres psql -U hotel_admin -d hotel_management
```

Exit the shell:

```sql
\q
```

## 10. Stop the Project

Stop the containers without deleting the database volumes:

```powershell
docker compose down
```

To remove the containers and their database volumes permanently:

```powershell
docker compose down -v
```

**Warning:** The `-v` option permanently deletes the PostgreSQL and MongoDB data stored in their Docker volumes.

## 11. Database Features

### PostgreSQL

The project demonstrates:

- Relational database design and integrity constraints.
- Composite types and arrays.
- Table inheritance demonstration.
- PL/pgSQL functions and stored procedures.
- Triggers for validation and automatic updates.
- Transaction isolation and concurrency anomalies.
- Views and materialized views.
- Database roles, privileges, and Row-Level Security (RLS).
- B-tree and GIN indexes.
- Query performance evaluation using `EXPLAIN ANALYZE`.
- Backup and restoration using SQL dump files.

### MongoDB

The project demonstrates:

- Document-oriented database design.
- Embedded documents and arrays.
- Referenced documents between collections.
- Filtering and querying nested fields.
- Array queries using `$elemMatch`.
- Aggregation pipelines using `$unwind`, `$group`, and `$multiply`.
- Collection joins using `$lookup`.
- Query execution through a JavaScript file.
- Reproducible sample data using a JavaScript seed script.

## 12. Notes

- The system is designed for a single hotel.
- PostgreSQL is the primary relational database.
- MongoDB is used as a separate NoSQL database to demonstrate document-oriented data modeling and querying.
- The PostgreSQL schema and data backup files provide a tested restoration path.
- The MongoDB `seed.js` file provides a reproducible sample dataset.
- The MongoDB `queries.js` file contains five tested queries.
- The `hotel_manager`, `hotel_receptionist`, and `hotel_restaurant` roles are created without login privileges. They are intended to be granted to application login users or used through `SET ROLE` during testing.