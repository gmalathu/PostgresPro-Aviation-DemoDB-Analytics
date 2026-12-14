# Airline Operations Data Analytics & Predictive Modeling Portfolio

## Overview
This repository presents an end-to-end data analytics and machine learning portfolio addressing **five high-impact operational challenges** faced by airline network planning, revenue management, and fleet operations teams. Using a two-year transactional airline relational database (`demo_2y` in PostgreSQL), the project progresses from exploratory data analysis (EDA) and itinerary destination inference to synthetic data augmentation and distributed time-series machine learning on Databricks.

---

## Executive Business Problem Statements
Airline executives must transform raw transactional tables (`bookings`, `tickets`, `segments`, `flights`, `timetable`, `routes`, `aircraft`, `seats`) into strategic operational decisions across five core problem areas:

1. **Optimizing Route Validity Dates Against Seasonal Demand Inflections (Primary Focus)**
   * **Challenge:** Keeping seasonal routes active too far into low-demand periods or launching them too late erodes route profitability.
   * **Solution:** Combine historical ticket yields, forward-looking booking velocity curves, and segment geography to detect structural demand inflections relative to route operating cost baselines using **Temporal Fusion Transformers (TFT)** / **NeuralProphet** and **Change Point Detection (PELT via `ruptures`)**.
2. **Fleet-to-Route Capacity and "Spill" Optimization**
   * **Challenge:** Under-fleeting causes spilled passenger revenue, while over-fleeting burns excess fuel on empty seats.
   * **Solution:** Pair **XGBoost** unconstrained demand modeling and **Truncated Normal** spill/recapture estimation with **Mixed-Integer Linear Programming (MILP)** (`gurobipy` / `PuLP`) for optimal fleet assignment.
3. **Multi-Segment Connecting Itinerary and Network Leakage Mitigation**
   * **Challenge:** Poorly timed layovers cause high-yield connecting passengers to abandon the network for competitors.
   * **Solution:** Model the airport-segment network as a directed graph using **Graph Neural Networks (GraphSAGE)** and optimize hub bank schedules via **Reinforcement Learning (PPO / Q-Learning)**.
4. **Dynamic Overbooking Threshold Estimation by Route and Seasonality**
   * **Challenge:** Static overbooking averages lead to either spoiled empty seats or costly denied-boarding compensations.
   * **Solution:** Apply **Survival Analysis (Cox Proportional Hazards / `lifelines`)** for time-to-cancellation modeling alongside **Beta-Binomial Bayesian Updating (`PyMC`)** to dynamically set flight-level overbooking limits.
5. **High-Yield Fare Dilution and Aircraft Seat Configuration Matching**
   * **Challenge:** Early low-fare leisure bookings can exhaust cabin inventory before late-booking, high-yield business travelers purchase tickets.
   * **Solution:** Formulate seat inventory control as a Markov Decision Process using **Deep Reinforcement Learning (DQN)** and model fare-tier price elasticity with **Nested Logit** discrete choice models.

---

## Progress Summary (as of 12/14/26): Optimizing Route Validity Dates (Problem Statement #1)

Significant foundational data engineering, distributed pipeline migration, and analytical modeling progress has been completed toward resolving our primary operational challenge (**Optimizing Route Validity Dates Against Seasonal Demand Inflections**):

* **Foundational SQL Profiling & Passenger Destination Inference (Phase 1):** Rigorous structural validation across the `demo_2y` PostgreSQL transactional tables (`bookings`, `tickets`, `segments`, `flights`, `timetable`, and `routes`) resolved key itinerary ambiguities—such as split-ticket bookings and true one-way trips—that previously misclassified layover hubs as final destinations. By engineering the `booking_destination` and `routes_ext` datasets, the pipeline calculates layover dwell hours, compares home origins against terminal arrivals to distinguish authentic origin-to-destination demand (such as true Orlando/`MCO` leisure intent) from connecting transit traffic, and captures historical route validity gaps (`days_valid`, `contiguous_ind`, `suspend_start`, and `suspend_end`).
* **Databricks Lakehouse Migration & Time-Series Feature Engineering (Phase 2):** To overcome single-node relational bottlenecks and scale across millions of flight segments, the curated PostgreSQL tables were re-platformed into **Databricks Serverless Compute** and **Unity Catalog** (`workspace.default`) via managed Volumes and Delta Lake ingestion. Using **PySpark SQL**, transactional records are flattened into an ACID-compliant, partitioned, and `ZORDER`-optimized time-series panel (`workspace.default.route_demand_timeseries`) capturing `days_to_departure` booking velocity cohorts, `average_segment_yield`, `daily_segment_revenue`, and 7-day rolling revenue averages (`rolling_7d_revenue`).
* **Change Point Detection Prototyping & Current Work-in-Progress (Phase 3):** The analytical workflow in `notebooks/pg airline analytics.ipynb` implements offline **Change Point Detection (CPD)** using the **Pruned Exact Linear Time (`PELT`)** algorithm via the Python `ruptures` library (`rpt.Pelt(model="l2")`) to detect structural breaks in daily route revenue curves and classify optimal seasonal start and end dates. **This solution remains actively in progress:** work is currently underway to research and integrate reasonably estimated aircraft fleet operational cost baseline data into new **Delta Lake** tables within Unity Catalog. Incorporating realistic, fleet- and route-calibrated operating cost thresholds—replacing placeholder static values—is essential to ensure accurate baseline-crossing classifications in the **Step 5: Run Change Point Detection for Route Validity (Phase 3)** workflow (corresponding to the CPD inflection analysis cell in the Databricks notebook).

---

## Repository Folder Structure

```text
airline-operations-analytics/
├── README.md                          # Project overview, architecture, setup & execution guide
├── sql/
│   └── PG_DEMO_EDA_Data_Profiling.sql # Consolidated PostgreSQL EDA, profiling, destination inference & classification pipeline
├── notebooks/
│   ├── demo_airline_py_20261030.ipynb # Local Python extraction, destination parity check & Faker synthetic data generator
│   └── pg airline analytics.ipynb     # Databricks Serverless Delta Lake ingestion, PySpark feature panel & Ruptures CPD
└── data/
    └── staging/                       # Local CSV export staging directory (gitignored for large tables)
        ├── bookings.csv
        ├── tickets.csv
        ├── segments.csv
        ├── timetable.csv
        ├── routes_ext.csv
        └── booking_destination.csv
```

---

## Repository Deliverables

| File | Environment | Description |
| :--- | :--- | :--- |
| `README.md` | Documentation | Executive overview, business problem definitions, repository layout, and setup instructions. |
| `sql/PG_DEMO_EDA_Data_Profiling.sql` | PostgreSQL (`demo_2y`) | Consolidated SQL pipeline covering schema profiling, route validity gap engineering (`routes_ext`), itinerary dwell-time destination inference (`booking_destination`, `booking_destination_all`), itinerary classification (`MCO_BOOKING_CLASS_FEAT`), and synthetic Q3 2027 data ingestion. |
| `notebooks/demo_airline_py_20261030.ipynb` | Python / Jupyter | Connects to local PostgreSQL (`demo_2y`), extracts relational tables into `pandas` DataFrames, implements Python/NumPy itinerary destination inference, and generates realistic anonymized synthetic bookings and tickets (`Faker`) to augment Q3 2027 test/training datasets. |
| `notebooks/pg airline analytics.ipynb` | Databricks (PySpark / Unity Catalog) | Distributed Lakehouse pipeline that ingests exported CSVs into Unity Catalog Delta tables, constructs a Z-Ordered time-series demand & rolling yield panel via PySpark SQL, and runs PELT Change Point Detection (`ruptures`) to pinpoint optimal seasonal start and end dates. |

---

## Environment Setup & Execution Guide

### 1. PostgreSQL WSL Setup & Non-Interactive CSV Export
Because Databricks Free Edition runs exclusively on **Serverless Compute** (which prohibits inbound JDBC tunnels to a local WSL PostgreSQL instance), tables are exported locally to CSVs using a non-interactive Bash loop with `-h localhost` and `PGPASSWORD` to bypass peer-authentication prompts.

> **Note on `timetable`:** In `demo_2y.bookings`, `timetable` is a database view. Materialize it as a physical table (`tbl_timetable`) or export via `SELECT * FROM bookings.timetable` so `\COPY` succeeds cleanly.

```bash
# 1. Materialize the timetable view in PostgreSQL (if not already created)
export PGPASSWORD="your_postgres_password"
psql -h localhost -U postgres -d demo_2y -c "CREATE TABLE IF NOT EXISTS bookings.tbl_timetable AS SELECT * FROM bookings.timetable;"

# 2. Export core and engineered tables to local WSL staging directory
mkdir -p ~/pg_export

for tbl in bookings tickets segments routes_ext booking_destination; do
  echo "Exporting bookings.${tbl}..."
  psql -h localhost -U postgres -d demo_2y     -c "\COPY bookings.${tbl} TO '$HOME/pg_export/${tbl}.csv' WITH (FORMAT csv, HEADER true);"
done

# Export timetable view using SELECT query syntax
echo "Exporting bookings.timetable..."
psql -h localhost -U postgres -d demo_2y   -c "\COPY (SELECT * FROM bookings.timetable) TO '$HOME/pg_export/timetable.csv' WITH (FORMAT csv, HEADER true);"
```

### 2. Databricks Unity Catalog Volume & CLI Upload Setup
In Databricks Free Edition, **Unity Catalog Volumes** (`workspace.default`) replace legacy DBFS root storage for raw file staging.

#### Step A: Create the Managed Unity Catalog Volume
1. Log into your **Databricks Free Edition** workspace and open **Catalog** in the left navigation sidebar.
2. Expand **`workspace`** $
ightarrow$ **`default`**.
3. Click **Create** (top right) $
ightarrow$ **Create volume**.
4. Enter **`local_ingest`** as the volume name, keep the volume type set to **Managed**, and click **Create**.
   * Target Volume Path: `/Volumes/workspace/default/local_ingest/`

#### Step B: Upload Exported CSVs via Databricks CLI (Recommended for Large Files)
For multi-gigabyte tables (`segments.csv` at 27.5M+ rows and `tickets.csv` at 21.1M+ rows), upload from WSL using the Databricks CLI:

```bash
# 1. Install Databricks CLI in Ubuntu WSL (if not installed)
curl -fsSL https://raw.githubusercontent.com/databricks/setup-cli/main/install.sh | sh

# 2. Configure authentication against your Databricks workspace host
# (Use Personal Access Token or standard OAuth when prompted)
databricks configure --host https://<your-workspace-instance>.cloud.databricks.com

# 3. Bulk copy all exported CSVs into the Unity Catalog Volume
databricks fs cp ~/pg_export/ dbfs:/Volumes/workspace/default/local_ingest/ --recursive

# 4. Verify uploaded files in the Volume
databricks fs ls dbfs:/Volumes/workspace/default/local_ingest/
```

### 3. Running the Databricks Serverless Pipeline
1. Import `notebooks/pg airline analytics.ipynb` into your Databricks workspace.
2. Ensure **Serverless** is selected in the top-right compute selector.
3. Run the notebook cells sequentially to:
   * Install `ruptures==1.1.9` via `%pip install` and restart Python (`dbutils.library.restartPython()`).
   * Ingest CSVs from `/Volumes/workspace/default/local_ingest/` into managed Delta tables (`workspace.default.*`).
   * Build and `ZORDER` the `workspace.default.route_demand_timeseries` panel table via PySpark SQL.
   * Execute PELT Change Point Detection (`rpt.Pelt(model="l2")`) to output optimal seasonal validity start and end dates.

---

## End-to-End Analytics Workflow Summary

* **Phase 1 — PostgreSQL EDA, Profiling & Itinerary Inference (`PG_DEMO_EDA_Data_Profiling.sql`):** Profiles 9.7M+ bookings, 21.1M+ tickets, and 27.5M+ segments (`2025-08-01` to `2027-08-01`); engineers `routes_ext` validity gaps (`LAG`/`LEAD` over `tstzrange`); infers true destination intent (`booking_destination`, `booking_destination_all`) using layover dwell hours, origin penalties, and terminal-segment rules; and classifies round-trip vs. one-way itineraries (`MCO_BOOKING_CLASS_FEAT`).
* **Phase 2 — Python Extraction & Synthetic Data Augmentation (`demo_airline_py_20261030.ipynb`):** Mirrors SQL destination inference in `pandas`/`numpy` and generates collision-free synthetic Q3 2027 bookings and tickets using `Faker`.
* **Phase 3 — Databricks Lakehouse & Change Point Detection (`pg airline analytics.ipynb`):** Materializes Delta tables in Unity Catalog, computes 7-day rolling revenue and `days_to_departure` cohorts, and applies `ruptures` PELT Change Point Detection against route operating cost baselines.

---

## Tech Stack
* **Relational Database:** PostgreSQL (`tstzrange`, Window Functions, CTEs, `\copy`)
* **Data Engineering & Lakehouse:** Databricks Free Edition (Serverless Compute), Apache Spark / PySpark SQL, Delta Lake, Unity Catalog Volumes, Databricks CLI
* **Data Science & ML:** Python (`pandas`, `numpy`, `SQLAlchemy`, `psycopg2`, `Faker`, `ruptures`, `matplotlib`)
