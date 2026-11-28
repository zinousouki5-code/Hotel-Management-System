# Hotel Management System

A database project for managing the operations of a single hotel using PostgreSQL and Docker.

## 1. Technologies

- PostgreSQL 17 (Alpine)
- Docker and Docker Compose
- SQL and PL/pgSQL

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
│   │   └── 08_roles_and_permissions.sql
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

```env
POSTGRES_DB=hotel_management
POSTGRES_USER=hotel_admin
POSTGRES_PASSWORD=YOUR_STRONG_PASSWORD
POSTGRES_PORT=5432
```

Replace `YOUR_STRONG_PASSWORD` with a strong local password.

**Important:** Never commit the `.env` file or expose database credentials in a public repository.

## 5. Start PostgreSQL

From the project root, run:

```powershell
docker compose up -d
```

Check the container:

```powershell
docker compose ps
```

Check PostgreSQL readiness:

```powershell
docker compose exec postgres pg_isready -U hotel_admin -d hotel_management
```

## 6. Database Initialization

The SQL files inside `database/init` are automatically executed when PostgreSQL initializes a new, empty data directory.

They are not executed again when an existing Docker volume is reused.

## 7. Restore the Complete Database Backup

The complete database backup consists of two files:

- `database/schema_backup.sql`: database structure, types, functions, procedures, triggers, views, materialized views, and RLS policies.
- `database/data_backup.sql`: sample data and identity sequence values.

For a new database, restore the schema first:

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

## 8. Connect to PostgreSQL

Open a PostgreSQL shell:

```powershell
docker compose exec postgres psql -U hotel_admin -d hotel_management
```

Exit the shell:

```sql
\q
```

## 9. Stop the Project

Stop the container without deleting the database volume:

```powershell
docker compose down
```

To remove the container and its database volume permanently:

```powershell
docker compose down -v
```

**Warning:** The `-v` option permanently deletes the PostgreSQL data stored in the Docker volume.

## 10. Database Features

The project demonstrates:

- Relational database design and integrity constraints.
- PostgreSQL composite types and arrays.
- Table inheritance demonstration.
- PL/pgSQL functions and stored procedures.
- Triggers for validation and automatic updates.
- Transaction isolation and concurrency anomalies.
- Views and materialized views.
- Database roles, privileges, and Row-Level Security (RLS).
- Backup and restoration using SQL dump files.

## 11. Notes

- The database is designed for a single hotel.
- PostgreSQL is the primary relational database.
- The schema and data backup files provide a tested restoration path.
- The `hotel_manager`, `hotel_receptionist`, and `hotel_restaurant` roles are created without login privileges. They are intended to be granted to application login users or used through `SET ROLE` during testing.