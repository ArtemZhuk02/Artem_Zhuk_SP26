# Fuel Station Network — Database & Power BI Analytics

This is my end-to-end data project where I built a PostgreSQL database from scratch and created a 4-page Power BI dashboard on top of it. The project models a network of fuel stations operating across different regions of Ukraine.

> **Video Walkthrough:** [Watch the full project & 4-page Power BI dashboard demo on YouTube](https://www.youtube.com/watch?v=M3A7xzu9Sps)

## Project Goals
The main idea was to design a clean, reliable database and answer real business questions:
* Which stations and regions generate the most revenue and sell the highest volume of fuel?
* How do fuel price changes affect customer demand?
* What is the unit economics per station, and how do customers prefer to pay (card, cash, or app)?
* How can we calculate fair monthly bonuses for station staff and track peak hours?

## Repository Structure
* `SQL_Artem_Zhuk_FinalTask_FuelStationNetwork_Scripts.sql` — PostgreSQL script that creates the `fsn` schema, 7 normalized tables (3NF), 15 `CHECK` constraints, helper functions, and a read-only manager role.
* `SQL_Artem_Zhuk_FinalTask_FuelStationNetwork_Scripts_views.sql` — SQL views designed specifically for Power BI reporting (including time-weighted prices and dynamic quarters).
* `Fuel_Station_Network_Dashboard.pbix` — Interactive Power BI report with 4 analytical pages.
* `docs/` — Conceptual, logical, and physical ERD diagrams, plus full project documentation.

## Database Architecture
I designed the database in three steps: Conceptual -> Logical (3NF) -> Physical (PostgreSQL). 

### Key Technical Features:
* **Data Integrity:** Added 15 `CHECK` constraints to block bad data (for example, negative prices, closing time earlier than opening time, or unrealistic fuel amounts).
* **Idempotent Scripts:** The setup script uses `DROP SCHEMA IF EXISTS` and `WHERE NOT EXISTS`, so you can run it multiple times without errors or duplicate rows.
* **PL/pgSQL Functions:** 
  * `update_employee_column()` — updates employee records dynamically using `format()` and a column whitelist to prevent SQL injection.
  * `add_transaction()` — inserts new fuel purchases using natural keys (station name, customer email) instead of hardcoded IDs.
* **Security (DCL):** Created a `fsn_manager_readonly` role via a `SECURITY DEFINER` function so managers can safely read data for analytics without modifying tables.

## Power BI Dashboard Overview
The dashboard connects to the SQL views and covers historical data without hardcoded date limits:
1. **Overview:** Main KPIs, revenue by region map, monthly sales trends, and top fuel types.
2. **Price vs Demand:** Compares time-weighted average fuel prices against liters sold to see how price changes impact sales.
3. **Unit Economics:** Tracks revenue per active station in each region and breaks down payment methods (card, cash, app).
4. **HR & Bonuses:** Station leaderboard, estimated employee bonus calculation, hourly traffic heatmap (by day of the week), and staff list.

*(Tip: Add screenshots of your 4 Power BI pages here!)*
