# Hotel Booking Platform — DevOps Assessment

  Infrastructure, database, and operational tooling for a hotel booking platform, built to a real-production standard as a DevOps
  assessment.

  ## Architecture

  Internet → ALB → ECS/Fargate → RDS (PostgreSQL)

  - **VPC** with public subnets (ALB) and two tiers of private subnets (ECS app tier, RDS data tier), spread across 2 Availability
  Zones
  - **Security group chaining**: `alb-sg → ecs-sg → rds-sg` — each tier only accepts traffic from the security group of the tier
  directly above it, never from an IP range
  - **RDS is fully private** — no public IP, no internet route in or out, reachable only from ECS tasks
  - Single NAT Gateway for outbound-only internet access from the app tier (deliberate cost/HA trade-off — see *Known Trade-offs*
  below)

  ## Tech Stack

  - **Terraform** — AWS infrastructure as code (VPC, ALB, ECS/Fargate, RDS)
  - **Docker Compose** — local PostgreSQL for database development and testing
  - **PostgreSQL 16** — `hotel_bookings` / `booking_events` schema
  - **Bash** — backup and restore scripts

## Repository Structure

  devops-assessment/
  ├── infra/
  │   ├── modules/
  │   │   ├── network/   # VPC, subnets, NAT gateway, security groups
  │   │   ├── ecs/       # ALB, ECS/Fargate service, IAM roles
  │   │   └── rds/       # RDS instance, DB subnet group
  │   └── envs/
  │       ├── dev/       # smaller instance, shorter backup retention, deletion protection off
  │       └── prod/      # larger instance, multi-AZ, longer retention, deletion protection on
  ├── sql/
  │   ├── 001_create_tables.sql
  │   ├── 002_seed_data.sql
  │   └── 003_add_indexes.sql
  ├── scripts/
  │   ├── backup.sh
  │   └── restore.sh
  ├── docker-compose.yml
  └── README.md

  ## Prerequisites

  - Terraform >= 1.7
  - Docker Desktop (includes Docker Compose)
  - Git Bash or another Unix-style shell, for running `scripts/*.sh` on Windows
  - AWS CLI — only needed if actually deploying to AWS; not required to complete or review this assessment (see *Known Trade-offs*)

## Terraform: Format, Init, Validate

  Every module (`network`, `ecs`, `rds`) and both environments (`dev`, `prod`) have been independently validated.

  Format the entire infra tree in one pass:
  ```bash
  terraform fmt -recursive infra/

  Validate each environment (this also validates the modules it composes):
  cd infra/envs/dev
  terraform init
  terraform validate

  cd ../prod
  terraform init
  terraform validate

  Both environments compose the exact same three modules with different variable values — see infra/envs/<env>/variables.tf for the
  dev/prod differences (RDS instance class, Multi-AZ, backup retention, deletion protection; ECS desired task count and CPU/memory
  sizing).

  terraform plan

  This submission intentionally does not include a real AWS deployment or a captured terraform plan output — no AWS credentials were
  configured, by design, to avoid unnecessary cloud spend during development (see Known Trade-offs). Both environments pass terraform
  validate cleanly and are structured to run terraform plan -refresh=false successfully given real AWS credentials and a populated
  terraform.tfvars.

  To actually run a plan:
  cd infra/envs/dev
  cp terraform.tfvars.example terraform.tfvars   # fill in real values
  export TF_VAR_db_password="<a-real-password>"  # never put this in a file


● ## Local Database Setup

  1. Start PostgreSQL via Docker Compose:
     ```bash
     docker compose up -d

  2. Apply the schema and seed data, in order:
  cat sql/001_create_tables.sql | docker exec -i hotel-booking-db psql -U app_admin -d hotel_bookings
  cat sql/002_seed_data.sql    | docker exec -i hotel-booking-db psql -U app_admin -d hotel_bookings
  cat sql/003_add_indexes.sql | docker exec -i hotel-booking-db psql -U app_admin -d hotel_bookings

  2. This creates hotel_bookings and booking_events, seeds 100,000 bookings (5 cities, 5 organizations, 4 statuses) plus ~40,000
  booking events, and adds the query optimization index described below.

  2. (On Windows PowerShell, replace cat file | with Get-Content file -Raw |.)
  3. Verify:
  docker exec -it hotel-booking-db psql -U app_admin -d hotel_bookings -c "SELECT COUNT(*) FROM hotel_bookings;"
  docker exec -it hotel-booking-db psql -U app_admin -d hotel_bookings -c "SELECT COUNT(*) FROM booking_events;"
  3. Expected: 100000 and roughly 40000 rows respectively.

## Query Optimization

  Target query (from the assessment):
  ```sql
  SELECT org_id, status, COUNT(*), SUM(amount)
  FROM hotel_bookings
  WHERE city = 'delhi'
    AND created_at >= NOW() - INTERVAL '30 days'
  GROUP BY org_id, status;

  Index added

  CREATE INDEX idx_hotel_bookings_city_created_at
    ON hotel_bookings (city, created_at);

  Why this index, and why this column order

  The WHERE clause combines an equality condition (city = 'delhi') with a range condition (created_at >= ...). For a composite B-tree
  index, equality columns should come before range columns: the index is sorted first by city, then by created_at within each city.
  This lets Postgres jump directly to the 'delhi' slice of the index, then perform a contiguous range scan within that slice for the
  last 30 days — without touching any other city, and without scanning delhi rows outside the date window.

  Putting created_at first would force Postgres to narrow by date across all cities before filtering out non-delhi rows — less
  selective, less efficient for this access pattern.

  Measured results (100,000 seeded rows, ~20,000 per city)

  Before the index — sequential scan across the entire table:
  Seq Scan on hotel_bookings (actual time=0.034..10.089 rows=6693 loops=1)
    Filter: city = 'delhi' AND created_at >= now() - '30 days'
    Rows Removed by Filter: 93307
  Execution Time: 11.457 ms

  After the index — bitmap index scan, touching only matching rows:
  Bitmap Heap Scan on hotel_bookings (actual time=0.786..2.435 rows=6693 loops=1)
    ->  Bitmap Index Scan on idx_hotel_bookings_city_created_at (actual time=0.671..0.672 rows=6693 loops=1)
  Execution Time: 3.657 ms

  ~3x faster at 100,000 rows, and the gap widens with table size — sequential scan cost grows linearly with total table size, while
  this index's cost grows only with the size of the matching subset. At millions of rows, this becomes the difference between a fast
  query and a timeout.

  To reproduce:
  docker exec -it hotel-booking-db psql -U app_admin -d hotel_bookings -c "EXPLAIN ANALYZE SELECT org_id, status, COUNT(*),
  SUM(amount) FROM hotel_bookings WHERE city = 'delhi' AND created_at >= NOW() - INTERVAL '30 days' GROUP BY org_id, status;"

## Backup & Restore

  Create a timestamped backup:
  ```bash
  ./scripts/backup.sh
  Runs pg_dump inside the container and writes a timestamped .sql dump to backups/ (gitignored — dumps aren't committed to version
  control).

  Restore a backup into a fresh database — this never overwrites the live hotel_bookings database:
  ./scripts/restore.sh backups/hotel_bookings_<timestamp>.sql
  Creates (or recreates) a separate hotel_bookings_restore database inside the same container and restores the dump into it.

  Verifying a restore worked

  Compare row counts between the original and restored databases — they should match exactly:
  docker exec -it hotel-booking-db psql -U app_admin -d hotel_bookings         -c "SELECT COUNT(*) FROM hotel_bookings;"
  docker exec -it hotel-booking-db psql -U app_admin -d hotel_bookings_restore -c "SELECT COUNT(*) FROM hotel_bookings;"
  A successful restore means these two counts are identical (verified during development: 100,000 rows in both, plus matching
  booking_events counts).

## Known Trade-offs

  Deliberate decisions made during this assessment, stated upfront rather than left implicit:

  - **No real AWS deployment.** No AWS credentials were configured for this submission — infrastructure is validated (`terraform fmt`
  / `init` / `validate`) but not applied, to avoid unnecessary cloud spend during development. All Terraform code is written to be
  realistic and deployable as-is, given real credentials and a populated `terraform.tfvars`.
  - **Local Terraform state backend**, not S3 + DynamoDB. The real remote-backend pattern (with state locking) is fully written out as
  a commented reference in `infra/envs/*/versions.tf`, not enabled live, since it requires a pre-existing S3 bucket and DynamoDB
  table this exercise didn't provision.
  - **Single NAT Gateway**, not one per Availability Zone. Halves the cost, but means an outage in the NAT Gateway's own AZ takes down
  outbound internet for the *other* AZ's private subnets too. A production setup handling real traffic would use one NAT Gateway per
  AZ.
  - **ALB is HTTP-only** (port 80), no HTTPS/TLS listener. Production would add an ACM certificate and an HTTPS listener, with HTTP
  redirecting to HTTPS.
  - **ECS task IAM role has no attached policies**, by design (least privilege) — permissions should be added only once the
  application's actual AWS API needs are known.
  - **RDS master password is never stored in any file** — supplied via the `TF_VAR_db_password` environment variable at apply time,
  not `terraform.tfvars`.


● ## Submission Checklist

  - [x] Terraform infrastructure code — `infra/modules/{network,ecs,rds}`
  - [x] Dev and prod Terraform environment examples — `infra/envs/{dev,prod}`
  - [x] Docker Compose database setup — `docker-compose.yml`
  - [x] SQL migration files — `sql/001_create_tables.sql`, `sql/003_add_indexes.sql`
  - [x] Seed data script — `sql/002_seed_data.sql`
  - [x] Database backup script — `scripts/backup.sh`
  - [x] Database restore script — `scripts/restore.sh`
  - [x] README.md with setup and verification steps — this file