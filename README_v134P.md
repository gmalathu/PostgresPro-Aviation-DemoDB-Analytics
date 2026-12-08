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

## Repository Architecture & Deliverables

| File | Environment | Description |
| :--- | :--- | :--- |
| `README.md` | Documentation | Executive overview, business problem definitions, architecture summary, and workflow guide. |
| `PG_DEMO_EDA_Data_Profiling.sql` | PostgreSQL (`demo_2y`) | Consolidated SQL pipeline covering schema profiling, route validity gap engineering (`routes_ext`), itinerary dwell-time destination inference (`booking_destination`, `booking_destination_all`), itinerary classification (`MCO_BOOKING_CLASS_FEAT`), and synthetic Q3 2027 data ingestion. |
| `demo_airline_py_20261030.ipynb` | Python / Jupyter | Connects to local PostgreSQL (`demo_2y`), extracts relational tables into `pandas` DataFrames, implements Python/NumPy itinerary destination inference, and generates realistic anonymized synthetic bookings and tickets (`Faker`) to augment Q3 2027 test/training datasets. |
| `pg airline analytics.ipynb` | Databricks (PySpark / Unity Catalog) | Distributed Lakehouse pipeline that ingests exported CSVs into Unity Catalog Delta tables, constructs a Z-Ordered time-series demand & rolling yield panel via PySpark SQL, and runs PELT Change Point Detection (`ruptures`) to pinpoint optimal seasonal start and end dates. |

---

## End-to-End Analytics Workflow

### Phase 1: PostgreSQL EDA, Profiling & Itinerary Inference (`PG_DEMO_EDA_Data_Profiling.sql`)
* **Database Profiling:** Audits table row counts across 9.7M+ bookings, 21.1M+ tickets, and 27.5M+ flight segments (`2025-08-01` to `2027-08-01`).
* **Route Validity Engineering (`routes_ext`):** Uses `LAG()` and `LEAD()` window functions over `tstzrange` validity intervals to compute `days_valid`, `contiguous_ind`, `suspend_start`, `suspend_end`, and `days_suspended`.
* **True Destination Inference (`booking_destination` & `booking_destination_all`):** Reconstructs multi-segment passenger journeys across split tickets and one-way/round-trip itineraries using ground layover dwell-time analysis (`EXTRACT(EPOCH FROM ...)`), origin penalties, and terminal-segment overrides to isolate true destination demand (e.g., Orlando `MCO`) from connecting transit traffic.
* **Itinerary Feature Engineering (`MCO_BOOKING_CLASS_FEAT`):** Classifies bookings into `round` vs. `1-way`, passenger counts, and outbound/inbound leg counts.

### Phase 2: Python Extraction & Synthetic Data Augmentation (`demo_airline_py_20261030.ipynb`)
* **Relational Extraction & Parity Validation:** Mirrors SQL destination inference logic in `pandas` and `numpy` for rapid local experimentation.
* **Synthetic Transaction Generation:** Uses `Faker` and empirical booking distributions to generate collision-free `book_ref` and `ticket_no` records (`bookings_q3_2027`, `tickets_q3_2027`) extending coverage through Q3/Q4 2027.

### Phase 3: Databricks Lakehouse & Change Point Detection (`pg airline analytics.ipynb`)
* **Delta Lake Ingestion:** Loads staged CSV exports from a Unity Catalog Volume (`/Volumes/workspace/default/local_ingest`) into managed Delta tables (`workspace.default.*`).
* **Time-Series Feature Panel (`route_demand_timeseries`):** Aggregates daily booking cohorts, `days_to_departure` curves, average segment yields, and 7-day rolling revenue windows (`ROWS BETWEEN 6 PRECEDING AND CURRENT ROW`), optimized with `ZORDER BY (route_no)`.
* **Change Point Detection (`ruptures`):** Applies the Pruned Exact Linear Time (`Pelt(model="l2")`) algorithm to daily route revenue signals to detect structural breaks crossing the route's daily operational cost baseline, outputting actionable **Optimal Season Start** and **Optimal Season End** dates.

---

## Tech Stack
* **Relational Database:** PostgreSQL (`tstzrange`, Window Functions, CTEs, `\copy`)
* **Data Engineering & Lakehouse:** Databricks Free Edition (Serverless Compute), Apache Spark / PySpark SQL, Delta Lake, Unity Catalog Volumes
* **Data Science & ML:** Python (`pandas`, `numpy`, `SQLAlchemy`, `psycopg2`, `Faker`, `ruptures`, `matplotlib`)
