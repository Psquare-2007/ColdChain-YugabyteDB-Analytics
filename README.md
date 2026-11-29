# Cold Chain Logistics Monitoring & Traceability System — DA3

**Course:** BACSE202 Database Systems · Fall Semester 2026–27  
**DA3 technology:** YugabyteDB (YSQL API)  
**Frontend:** Flask + HTML/CSS · **Database driver:** psycopg2

This project extends the team's DA2 PostgreSQL cold-chain schema into YugabyteDB's PostgreSQL-compatible YSQL layer. It demonstrates a relational, distributed SQL database with an interactive web frontend and five business-analytics reports that run only after the user clicks **Run Analysis**. The provided schema is a focused runnable DA3 slice of the same DA2 model (shipments, cargo, thresholds, facilities, transport units, sensor readings, delivery records and compliance audits); it is not a replacement for your full DA2 SQL files.

## Features

- Overview dashboard: shipment counts, in-transit shipments, sensor log count, non-compliant audit count and shipment register.
- Shipment management: list shipments and insert a new shipment record.
- Environmental monitoring: list latest readings, classify temperature relative to the first cargo's assigned threshold profile, and insert a reading.
- Five interactive analytics reports: choose a business question and click **Run Analysis** to execute its whitelisted SQL against YugabyteDB. Results, row count, query execution time, execution timestamp, a data-driven business insight, and the SQL used are shown only after the query completes.
- YSQL-compatible schema, foreign keys, checks, indexes and sample records.

## 1. Start YugabyteDB

Use a local YugabyteDB installation or a YugabyteDB Managed cluster. For a local cluster, make sure the YSQL endpoint is reachable (commonly `localhost:5433`). Create/use a database, for example `yugabyte`.

## 2. Create tables and sample data

From the project directory, run:

```bash
y sqlsh -h 127.0.0.1 -p 5433 -U yugabyte -d yugabyte -f schema.sql
```

If the command on your installation is `ysqlsh` (usual spelling), use:

```bash
ysqlsh -h 127.0.0.1 -p 5433 -U yugabyte -d yugabyte -f schema.sql
```

**Warning:** `schema.sql` clears and reloads the demo rows in the listed DA3 tables. Do not run it against a database containing real data. Use a separate demo database.

For a cloud cluster, use its host, port, database, user, password and SSL settings. Keep credentials out of source control.

## 3. Start the frontend

Python 3.10+ recommended.

```bash
python -m venv .venv
# macOS/Linux
source .venv/bin/activate
# Windows PowerShell: .venv\Scripts\Activate.ps1
pip install -r requirements.txt
```

Set the connection environment variables using `.env.example` as a reference. The application reads `YB_HOST`, `YB_PORT`, `YB_DATABASE`, `YB_USER`, `YB_PASSWORD`, and `YB_SSLMODE`. It does not automatically load `.env.example`; export/set variables in your terminal.

```bash
# macOS/Linux example
export YB_HOST=127.0.0.1 YB_PORT=5433 YB_DATABASE=yugabyte YB_USER=yugabyte
python app.py
```

Open **http://127.0.0.1:5000**. `/health` provides a small connection check. If the dashboard reports a database error, verify the cluster is running, credentials are correct, and `schema.sql` completed.

## 4. Analytics queries

The same five query examples are in `analytics.sql`. On the main **Overview** dashboard, choose a report in the **Run business analytics** section and click **Run Analysis**; or open the full **Business analytics** workspace to use the larger report selector. Choose a report, then click **Run Analysis**. The selected query executes on the connected YugabyteDB database only after the button is clicked; the browser posts the report key to the Flask API (`POST /api/analytics`), which selects SQL from a fixed whitelist, executes it through YSQL, and returns its result rows. The page displays the returned table, execution timing, a data-driven business insight, and the executed SQL. Query 1 compares readings with cargo-specific temperature ranges. Query 2 groups shipment value by month. Query 3 compares facility throughput. Query 4 compares cargo category value and perishability. Query 5 compares actual delivery date with required date.

## YugabyteDB-specific explanation for the viva

- **YSQL** is YugabyteDB's PostgreSQL-compatible SQL API, so a large portion of the existing PostgreSQL DDL/DML and SQL reporting logic can be reused with compatibility testing.
- **Distributed SQL:** YugabyteDB distributes data across nodes while exposing relational SQL, transactions, indexes and constraints. This is relevant when the tracking platform needs to scale sensor ingestion and operational queries across regions.
- **Resilience and scale:** A multi-node deployment can replicate data and continue operating through some node failures, depending on replication configuration and cluster health. A local single-node demo does not demonstrate high availability.
- **Trade-offs:** More operational complexity than a single PostgreSQL server; latency, transaction patterns and indexes should be tested under realistic ingest volumes. This small sample demonstrates compatibility and query workflows, not production-scale performance.
- **Important distinction:** The application currently performs inserts and reporting on page requests. It is a student prototype, not a production alerting service; production alerts need a background consumer/streaming process, authentication, access control, TLS and audit-hardening.

## DA3 handwritten report outline

1. Title, team members, course and objective.
2. Problem statement and how it continues the DA1/DA2 project.
3. Why YugabyteDB: distributed SQL, YSQL compatibility, scale-out and resilience; limitations/trade-offs.
4. Architecture: browser → Flask application → psycopg2 → YugabyteDB YSQL cluster.
5. Schema/model: explain the retained entities and relationships; include the ER diagram and map primary/foreign keys.
6. Implementation: schema loading, sample data, frontend modules and insert/list operations.
7. Five analytics queries: business question, SQL concept, screenshot/output, and interpretation.
8. Technology comparison: PostgreSQL single-node baseline vs YugabyteDB distributed SQL; avoid claiming benchmark results unless measured.
9. Test evidence: successful connection, shipment creation, sensor log insertion, threshold assessment, and five report outputs.
10. Limitations, conclusion and future work.

## Suggested demo sequence

1. Show the database connection and overview KPIs.
2. Open Shipments and add a unique test shipment (e.g. `S06`).
3. Open Sensor readings and add a reading for a shipment.
4. Open the risk leaderboard and explain threshold breach percentage.
5. Demonstrate monthly value, facility throughput, cargo category and delivery timeliness reports.
6. Explain how YSQL compatibility eases migration while distributed deployment supports future scale.

## Important implementation notes

- The sensor form inserts a log row; the page classifies it for display. The provided DA2 trigger logic is not silently copied into this focused DA3 schema. If you want database-side automated compliance alerts, port and test the trigger against the full DA2 schema in YSQL, then demonstrate it separately.
- The current threshold assessment uses the first associated cargo profile for the display row. For shipments containing mixed cargo with different limits, implement per-cargo threshold evaluation before production use.
- Demo dates and values are synthetic and intended only for coursework.

## Output Drive Link
  https://drive.google.com/drive/folders/1Hav22I91sc6L2cVzbUtrDBJLZmCy0HH3?usp=sharing
  File name : Cold_Chain_Logistics_Output.mp4
