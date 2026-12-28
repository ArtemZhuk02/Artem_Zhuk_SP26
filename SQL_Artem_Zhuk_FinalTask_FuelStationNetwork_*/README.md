# Fuel Station Network — Database & Power BI Analytics

End-to-end data analytics project featuring a normalized **PostgreSQL** database built from scratch and a **4-page Power BI** dashboard modeling a network of fuel stations across regions of Ukraine.

- **Author / LinkedIn:** [Artem Zhuk on LinkedIn](https://www.linkedin.com/in/artem-zhuk-95579a276/ "Open LinkedIn Profile")
- **GitHub Folder:** [SQL & Project Files on GitHub](https://github.com/ArtemZhuk02/Artem_Zhuk_SP26/tree/main/SQL_Artem_Zhuk_FinalTask_FuelStationNetwork_* "View SQL & Project on GitHub")
- **Video Walkthrough:** [Watch Dashboard Video Demo on YouTube](https://www.youtube.com/watch?v=M3A7xzu9Sps "Watch Dashboard Video Demo")

## Project Goals

The database and reporting layer are designed to answer key operational and commercial questions:
- Which stations and regions generate the highest revenue and fuel volume?
- How do fuel price changes impact customer demand over time?
- What is the unit economics per station, and how do payment methods (`card`, `cash`, `app`) split across locations?
- How can station staff bonuses be calculated transparently, and when do peak traffic hours occur?

## Repository Structure

- `SQL_Artem_Zhuk_FinalTask_FuelStationNetwork_Scripts.sql` — Creates the `fsn` schema, 7 normalized tables (3NF), 15 `CHECK` constraints, helper PL/pgSQL functions, and a read-only manager role.
- `SQL_Artem_Zhuk_FinalTask_FuelStationNetwork_Scripts_views.sql` — Analytical SQL views tailored for Power BI (including time-weighted fuel prices and dynamic quarters).
- `Fuel_Station_Network_Dashboard.pbix` — Interactive 4-page Power BI report connected to the SQL views.
- `docs/` — Conceptual, logical, and physical ERD diagrams along with project documentation.

## Database Architecture

Designed step by step: **Conceptual Model → Logical Model (3NF) → Physical Schema (PostgreSQL)**.

- **Core Tables (7, 3NF):** `regions`, `stations`, `employees`, `customers`, `fuel_types`, `fuel_prices`, and `transactions` under the `fsn` schema.
- **Analytical Views (9):** Power BI reporting layer covering overall sales, price vs. demand, unit economics, payment splits, bonuses, hourly traffic, and geo/directory lookups (`fsn.vw_*`).
- **Data Integrity:** 15 `CHECK` constraints blocking invalid data (negative prices, inverted hours, unrealistic fuel volumes).
- **Idempotent Scripts:** Uses `DROP SCHEMA IF EXISTS` / `WHERE NOT EXISTS` so scripts can be re-run safely without duplicates.
- **PL/pgSQL Functions:**
  - `update_employee_column()` — dynamic updates with a column whitelist (`format()`) to prevent SQL injection.
  - `add_transaction()` — inserts purchases using natural keys (station name, customer email) instead of hardcoded IDs.
- **Security (DCL):** `fsn_manager_readonly` role with a `SECURITY DEFINER` function for safe read-only analytics.

## Power BI Dashboard Overview

Built on top of the analytical SQL views using dynamic date logic rather than hardcoded date cutoffs:

1. **Overview:** Headline KPIs, regional revenue map, monthly sales trends, and top-performing fuel grades.
2. **Price vs Demand:** Tracks time-weighted average fuel prices alongside liters sold to evaluate price elasticity and demand shifts.
3. **Unit Economics:** Compares revenue per active station across regions and breaks down payment method share (`card`, `cash`, `app`).
4. **HR & Bonuses:** Station performance leaderboard, estimated employee bonus calculations, day-of-week by hour traffic heatmap, and staff overview.

## Quick Start

1. Execute `SQL_Artem_Zhuk_FinalTask_FuelStationNetwork_Scripts.sql` in PostgreSQL to create the `fsn` schema, tables, constraints, functions, and roles.
2. Execute `SQL_Artem_Zhuk_FinalTask_FuelStationNetwork_Scripts_views.sql` to create the reporting views.
3. Open `Fuel_Station_Network_Dashboard.pbix` in Power BI Desktop and point the data source to your PostgreSQL instance.
