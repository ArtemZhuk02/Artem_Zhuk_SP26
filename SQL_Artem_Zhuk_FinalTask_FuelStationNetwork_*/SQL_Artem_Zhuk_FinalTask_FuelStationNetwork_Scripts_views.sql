
-- =============================================================================
-- 7. SQL VIEWS FOR POWER BI DASHBOARD (PAGES 1 - 4)
-- =============================================================================

-- =============================================================================
-- FSN: VIEWS FOR THE 4-PAGE POWER BI DASHBOARD
-- Run after 01_load_data.sql:
--     psql -d fuel_station_network -f 02_views.sql
--
-- The old view vw_last_quarter_analytics stays untouched (it only shows the
-- last quarter). These views have NO time limits, so year / month / day
-- slicers in Power BI can filter the whole history 2024-2026.
--
--   Page 1  Overview ................ vw_overview_analytics
--   Page 2  Price vs Demand ......... vw_price_vs_demand
--   Page 3  Unit Economics .......... vw_station_efficiency
--   Page 4  HR & Bonuses ............ vw_station_bonus  (leaderboard + bonus)
--                                     vw_hourly_traffic (heatmap)
--                                     vw_station_employees (hall of fame)
-- =============================================================================

SET search_path TO fsn;

-- Index that makes "price valid on a given date" lookups fast.
CREATE INDEX IF NOT EXISTS idx_fuel_prices_lookup
    ON fsn.fuel_prices (station_id, fuel_type_id, valid_from DESC);


-- =============================================================================
-- PAGE 1: vw_overview_analytics
-- Grain: one row per day + station + fuel type.
-- Used for: KPI cards, region map, monthly line chart, fuel donut (Top 3),
--           stacked bar of fuels by region.
-- =============================================================================
CREATE OR REPLACE VIEW fsn.vw_overview_analytics AS
SELECT
    t.transaction_date,
    EXTRACT(YEAR  FROM t.transaction_date)::INT   AS year,
    EXTRACT(MONTH FROM t.transaction_date)::INT   AS month_no,
    TO_CHAR(t.transaction_date, 'Mon')            AS month_name,
    DATE_TRUNC('month', t.transaction_date)::DATE AS month_start,
    EXTRACT(DAY   FROM t.transaction_date)::INT   AS day_of_month,
    r.name                                        AS region_name,
    r.country                                     AS country,
    s.name                                        AS station_name,
    ft.name                                       AS fuel_type,
    COUNT(*)                                      AS total_transactions,
    SUM(t.liters)                                 AS total_liters,
    SUM(t.total_amount)                           AS total_revenue
FROM fsn.transactions t
JOIN fsn.stations   s  ON s.station_id   = t.station_id
JOIN fsn.regions    r  ON r.region_id    = s.region_id
JOIN fsn.fuel_types ft ON ft.fuel_type_id = t.fuel_type_id
GROUP BY t.transaction_date, r.name, r.country, s.name, ft.name;


-- =============================================================================
-- PAGE 2: vw_price_vs_demand
-- Grain: one row per month + station + fuel type.
-- Joins actual sales (transactions) with the price history (fuel_prices).
-- The price columns are TIME-WEIGHTED: every price is counted for the number
-- of days it was valid inside the month (prices change 2-3 times per week).
-- Used for: average price KPI, line (price) + column (liters) chart,
--           price variance table by station.
-- Inactive stations: their prices stop after their last sale.
-- =============================================================================
CREATE OR REPLACE VIEW fsn.vw_price_vs_demand AS
WITH bounds AS (
    SELECT DATE_TRUNC('month', MIN(transaction_date))::DATE AS first_month,
           MAX(transaction_date)                            AS last_day
    FROM fsn.transactions
),
station_cap AS (
    SELECT s.station_id,
           CASE WHEN s.is_active = 1
                THEN (SELECT last_day FROM bounds) + 1
                ELSE COALESCE((SELECT MAX(t.transaction_date) FROM fsn.transactions t
                               WHERE t.station_id = s.station_id),
                              (SELECT last_day FROM bounds)) + 1
           END AS price_end
    FROM fsn.stations s
),
price_intervals AS (
    -- Each price row is valid until the next price row of the same station + fuel.
    SELECT fp.station_id, fp.fuel_type_id, fp.price_per_liter, fp.valid_from,
           LEAST(COALESCE(LEAD(fp.valid_from) OVER (
                              PARTITION BY fp.station_id, fp.fuel_type_id
                              ORDER BY fp.valid_from), sc.price_end),
                 sc.price_end) AS valid_to
    FROM fsn.fuel_prices fp
    JOIN station_cap sc ON sc.station_id = fp.station_id
),
months AS (
    SELECT GENERATE_SERIES(b.first_month::TIMESTAMP,
                           DATE_TRUNC('month', b.last_day)::TIMESTAMP,
                           INTERVAL '1 month')::DATE AS month_start
    FROM bounds b
),
monthly_prices AS (
    SELECT pi.station_id, pi.fuel_type_id, m.month_start,
           SUM(pi.price_per_liter * ov.days) / NULLIF(SUM(ov.days), 0) AS avg_price_per_liter,
           MIN(pi.price_per_liter) AS min_price_per_liter,
           MAX(pi.price_per_liter) AS max_price_per_liter,
           COUNT(*) FILTER (WHERE pi.valid_from >= m.month_start
                              AND pi.valid_from <  (m.month_start + INTERVAL '1 month')::DATE) AS price_changes
    FROM price_intervals pi
    JOIN months m
      ON pi.valid_from < (m.month_start + INTERVAL '1 month')::DATE
     AND pi.valid_to   > m.month_start
    CROSS JOIN LATERAL (
        SELECT GREATEST(0, LEAST(pi.valid_to, (m.month_start + INTERVAL '1 month')::DATE)
                           - GREATEST(pi.valid_from, m.month_start)) AS days
    ) ov
    WHERE pi.valid_to > pi.valid_from
    GROUP BY pi.station_id, pi.fuel_type_id, m.month_start
),
monthly_sales AS (
    SELECT t.station_id, t.fuel_type_id,
           DATE_TRUNC('month', t.transaction_date)::DATE AS month_start,
           COUNT(*)            AS total_transactions,
           SUM(t.liters)       AS total_liters,
           SUM(t.total_amount) AS total_revenue
    FROM fsn.transactions t
    GROUP BY t.station_id, t.fuel_type_id, DATE_TRUNC('month', t.transaction_date)::DATE
)
SELECT
    mp.month_start,
    EXTRACT(YEAR  FROM mp.month_start)::INT AS year,
    EXTRACT(MONTH FROM mp.month_start)::INT AS month_no,
    TO_CHAR(mp.month_start, 'Mon')          AS month_name,
    r.name                                  AS region_name,
    s.name                                  AS station_name,
    ft.name                                 AS fuel_type,
    ROUND(mp.avg_price_per_liter, 2)        AS avg_price_per_liter,
    mp.min_price_per_liter,
    mp.max_price_per_liter,
    mp.price_changes,
    COALESCE(ms.total_transactions, 0)      AS total_transactions,
    COALESCE(ms.total_liters, 0)            AS total_liters,
    COALESCE(ms.total_revenue, 0)           AS total_revenue,
    ROUND(ms.total_revenue / NULLIF(ms.total_liters, 0), 2) AS avg_selling_price
FROM monthly_prices mp
JOIN fsn.stations   s  ON s.station_id    = mp.station_id
JOIN fsn.regions    r  ON r.region_id     = s.region_id
JOIN fsn.fuel_types ft ON ft.fuel_type_id = mp.fuel_type_id
LEFT JOIN monthly_sales ms
       ON ms.station_id = mp.station_id
      AND ms.fuel_type_id = mp.fuel_type_id
      AND ms.month_start = mp.month_start;


-- =============================================================================
-- PAGE 3: vw_station_efficiency
-- Grain: one row per month + station (ALL stations, also months with 0 sales).
-- Used for: revenue per station in a region, region market share,
--           payment methods by region.
-- Useful columns:
--   station_active_in_month  1 if the station was working that month
--   region_active_stations   number of working stations in that region/month
--   network_active_stations  number of working stations in the whole network
-- In Power BI:  Revenue per station = Revenue / region_active_stations
--               (use DAX, see powerbi_measures.txt)
-- =============================================================================
CREATE OR REPLACE VIEW fsn.vw_station_efficiency AS
WITH bounds AS (
    SELECT DATE_TRUNC('month', MIN(transaction_date))::DATE AS first_month,
           DATE_TRUNC('month', MAX(transaction_date))::DATE AS last_month
    FROM fsn.transactions
),
months AS (
    SELECT GENERATE_SERIES(b.first_month::TIMESTAMP, b.last_month::TIMESTAMP,
                           INTERVAL '1 month')::DATE AS month_start
    FROM bounds b
),
station_last_sale AS (
    SELECT station_id, DATE_TRUNC('month', MAX(transaction_date))::DATE AS last_sale_month
    FROM fsn.transactions
    GROUP BY station_id
),
sales AS (
    SELECT t.station_id,
           DATE_TRUNC('month', t.transaction_date)::DATE AS month_start,
           COUNT(*)            AS total_transactions,
           SUM(t.liters)       AS total_liters,
           SUM(t.total_amount) AS total_revenue,
           COUNT(*) FILTER (WHERE lower(t.payment_method) = 'card') AS paid_by_card,
           COUNT(*) FILTER (WHERE lower(t.payment_method) = 'cash') AS paid_by_cash,
           COUNT(*) FILTER (WHERE lower(t.payment_method) = 'app')  AS paid_by_app,
           COALESCE(SUM(t.total_amount) FILTER (WHERE lower(t.payment_method) = 'card'), 0) AS revenue_by_card,
           COALESCE(SUM(t.total_amount) FILTER (WHERE lower(t.payment_method) = 'cash'), 0) AS revenue_by_cash,
           COALESCE(SUM(t.total_amount) FILTER (WHERE lower(t.payment_method) = 'app'),  0) AS revenue_by_app
    FROM fsn.transactions t
    GROUP BY t.station_id, DATE_TRUNC('month', t.transaction_date)::DATE
),
skeleton AS (
    SELECT m.month_start, s.station_id, s.name AS station_name, s.region_id, s.is_active,
           CASE WHEN s.is_active = 1 OR m.month_start <= sl.last_sale_month THEN 1 ELSE 0 END
               AS station_active_in_month
    FROM months m
    CROSS JOIN fsn.stations s
    LEFT JOIN station_last_sale sl ON sl.station_id = s.station_id
)
SELECT
    sk.month_start,
    EXTRACT(YEAR  FROM sk.month_start)::INT AS year,
    EXTRACT(MONTH FROM sk.month_start)::INT AS month_no,
    TO_CHAR(sk.month_start, 'Mon')          AS month_name,
    sk.station_id,
    r.name                                  AS region_name,
    sk.station_name,
    sk.is_active,
    sk.station_active_in_month,
    SUM(sk.station_active_in_month) OVER (PARTITION BY r.name, sk.month_start) AS region_active_stations,
    SUM(sk.station_active_in_month) OVER (PARTITION BY sk.month_start)         AS network_active_stations,
    COALESCE(sa.total_transactions, 0) AS total_transactions,
    COALESCE(sa.total_liters, 0)       AS total_liters,
    COALESCE(sa.total_revenue, 0)      AS total_revenue,
    COALESCE(sa.paid_by_card, 0)       AS paid_by_card,
    COALESCE(sa.paid_by_cash, 0)       AS paid_by_cash,
    COALESCE(sa.paid_by_app, 0)        AS paid_by_app,
    COALESCE(sa.revenue_by_card, 0)    AS revenue_by_card,
    COALESCE(sa.revenue_by_cash, 0)    AS revenue_by_cash,
    COALESCE(sa.revenue_by_app, 0)     AS revenue_by_app
FROM skeleton sk
JOIN fsn.regions r ON r.region_id = sk.region_id
LEFT JOIN sales sa ON sa.station_id = sk.station_id AND sa.month_start = sk.month_start;


-- =============================================================================
-- PAGE 4a: vw_station_bonus
-- Grain: one row per month + station.
-- Bonus per employee = station profit / number of employees on the station.
-- ASSUMPTION: the database has no cost data, so profit is estimated as
--             revenue * gross_margin. Change the number in "params" if needed.
-- employee_count = current headcount of the station (table employees).
-- =============================================================================
CREATE OR REPLACE VIEW fsn.vw_station_bonus AS
WITH params AS (
    SELECT 0.08::NUMERIC AS gross_margin          -- 8% of revenue (assumption)
),
headcount AS (
    SELECT station_id, COUNT(*) AS employee_count
    FROM fsn.employees
    GROUP BY station_id
)
SELECT
    e.month_start,
    e.year,
    e.month_no,
    e.month_name,
    e.region_name,
    e.station_name,
    e.is_active,
    COALESCE(h.employee_count, 0)                            AS employee_count,
    e.total_transactions,
    e.total_liters,
    e.total_revenue,
    ROUND(e.total_revenue * p.gross_margin, 2)               AS estimated_profit,
    ROUND(e.total_revenue * p.gross_margin
          / NULLIF(h.employee_count, 0), 2)                  AS bonus_per_employee,
    RANK() OVER (PARTITION BY e.month_start
                 ORDER BY e.total_revenue DESC)              AS rank_in_month
FROM fsn.vw_station_efficiency e
CROSS JOIN params p
LEFT JOIN headcount h ON h.station_id = e.station_id;


-- =============================================================================
-- PAGE 4b: vw_hourly_traffic
-- Grain: one row per day + station + hour of day + payment method.
-- The table transactions has only a DATE column, so the hour comes from
-- record_ts (the moment the purchase was recorded), in Kyiv time.
-- Used for: heatmap hours (0-23) x weekdays (Mon-Sun).
-- =============================================================================
CREATE OR REPLACE VIEW fsn.vw_hourly_traffic AS
SELECT
    t.transaction_date,
    EXTRACT(YEAR  FROM t.transaction_date)::INT  AS year,
    EXTRACT(MONTH FROM t.transaction_date)::INT  AS month_no,
    TO_CHAR(t.transaction_date, 'Mon')           AS month_name,
    EXTRACT(ISODOW FROM t.transaction_date)::INT AS weekday_no,      -- 1 = Mon ... 7 = Sun
    TO_CHAR(t.transaction_date, 'Dy')            AS weekday_name,
    EXTRACT(HOUR FROM t.record_ts AT TIME ZONE 'Europe/Kyiv')::INT AS hour_of_day,
    r.name                                       AS region_name,
    s.name                                       AS station_name,
    lower(t.payment_method)                      AS payment_method,
    COUNT(*)                                     AS total_transactions,
    SUM(t.liters)                                AS total_liters,
    SUM(t.total_amount)                          AS total_revenue
FROM fsn.transactions t
JOIN fsn.stations s ON s.station_id = t.station_id
JOIN fsn.regions  r ON r.region_id  = s.region_id
GROUP BY t.transaction_date, r.name, s.name, lower(t.payment_method),
         EXTRACT(HOUR FROM t.record_ts AT TIME ZONE 'Europe/Kyiv');


-- =============================================================================
-- PAGE 4c: vw_station_employees
-- Grain: one row per employee ("hall of fame" list for the chosen station).
-- =============================================================================
CREATE OR REPLACE VIEW fsn.vw_station_employees AS
SELECT
    s.name        AS station_name,
    r.name        AS region_name,
    s.is_active,
    e.first_name,
    e.last_name,
    e.position,
    e.hire_date,
    e.salary
FROM fsn.employees e
JOIN fsn.stations s ON s.station_id = e.station_id
JOIN fsn.regions  r ON r.region_id  = s.region_id;