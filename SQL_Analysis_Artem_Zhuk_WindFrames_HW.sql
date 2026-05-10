-- =============================================================================
-- Homework: SQL Analysis - Window Frames
-- Student: Artem Zhuk
-- Database: SH (Sales History), schema: sh
-- =============================================================================


-- =============================================================================
-- TASK 1
-- Goal: Show annual sales for 1999-2001 across regions Americas, Asia, Europe.
--       For each channel show: total sales, share of region total,
--       the same share from the previous year, and the difference.
--
-- Step 1: we group sales by region, year, and channel in the first CTE.
--         We use INNER JOIN everywhere to be explicit about the join type.
--         We use UPPER() on the region filter so the comparison works
--         correctly no matter how the data is stored in the database.
--         IMPORTANT: we include year 1998 in this step so that LAG()
--         can find the previous year for 1999. Without 1998 in the data,
--         the "% PREVIOUS PERIOD" column for 1999 would always be NULL.
--         We filter out 1998 from the final SELECT in step 4.
--
-- Step 2: we calculate each channel's share of the region+year total.
--         SUM() OVER (PARTITION BY country_region, calendar_year) gives
--         the 100% base for each group without removing any rows.
--
-- Step 3: LAG() looks one row back within the same region and channel,
--         ordered by year. This gives the previous year's share.
--         The difference column shows how the share changed year over year.
--
-- Step 4: TO_CHAR formats the percentage values with a % sign,
--         matching the sample report format (e.g. 63.64%).
--
-- Result is sorted by country_region ASC, calendar_year ASC, channel_desc ASC.
-- =============================================================================

WITH sales_base AS (
    SELECT
        cu.country_region,
        t.calendar_year,
        ch.channel_desc,
        SUM(s.amount_sold) AS amount_sold
    FROM sh.sales     s
    INNER JOIN sh.times     t  ON s.time_id    = t.time_id
    INNER JOIN sh.channels  ch ON s.channel_id = ch.channel_id
    INNER JOIN sh.customers c  ON s.cust_id    = c.cust_id
    INNER JOIN sh.countries cu ON c.country_id = cu.country_id
    WHERE t.calendar_year BETWEEN 1998 AND 2001
      AND UPPER(cu.country_region) IN ('AMERICAS', 'ASIA', 'EUROPE')
    GROUP BY
        cu.country_region,
        t.calendar_year,
        ch.channel_desc
),
shares AS (
    SELECT
        country_region,
        calendar_year,
        channel_desc,
        amount_sold,
        ROUND(
            amount_sold
            / SUM(amount_sold) OVER (PARTITION BY country_region, calendar_year)
            * 100,
            2
        ) AS pct_by_channels
    FROM sales_base
)
SELECT
    country_region,
    calendar_year,
    channel_desc,
    ROUND(amount_sold, 2)                                     AS "AMOUNT_SOLD",
    TO_CHAR(pct_by_channels, 'FM990.00') || '%'               AS "% BY CHANNELS",
    TO_CHAR(
        LAG(pct_by_channels) OVER (
            PARTITION BY country_region, channel_desc
            ORDER BY calendar_year ASC
        ),
        'FM990.00'
    ) || '%'                                                  AS "% PREVIOUS PERIOD",
    TO_CHAR(
        pct_by_channels
        - LAG(pct_by_channels) OVER (
            PARTITION BY country_region, channel_desc
            ORDER BY calendar_year ASC
        ),
        'FM990.00'
    ) || '%'                                                  AS "% DIFF"
FROM shares
WHERE calendar_year BETWEEN 1999 AND 2001
ORDER BY
    country_region ASC,
    calendar_year  ASC,
    channel_desc   ASC;


-- =============================================================================
-- TASK 2
-- Goal: Daily sales report for weeks 49, 50, and 51 of 1999.
--       Columns: week number, date, day name, sales, CUM_SUM,
--       CENTERED_3_DAY_AVG.
--
-- CUM_SUM resets at the start of each week.
--   We use PARTITION BY calendar_week_number so the running total
--   starts from zero at the beginning of each new week.
--   Frame: ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW.
--
-- CENTERED_3_DAY_AVG uses a CASE statement with three window functions.
--   The task requires different frame sizes depending on the day:
--   - Monday:          Sat + Sun + Mon + Tue  -> 2 PRECEDING AND 1 FOLLOWING
--   - Friday:          Thu + Fri + Sat + Sun  -> 1 PRECEDING AND 2 FOLLOWING
--   - All other days:  prev + current + next  -> 1 PRECEDING AND 1 FOLLOWING
--   SQL does not allow a dynamic frame per row inside one OVER() clause,
--   so we use CASE WHEN to pick the right pre-calculated value per day.
--   We use UPPER() on day_name so the comparison works correctly
--   no matter how the day name is stored in the database.
--
--   We do NOT use PARTITION BY here on purpose: the window must cross
--   week boundaries so that Monday of week 50 includes Sunday of week 49,
--   and Friday of week 49 includes Saturday.
-- =============================================================================

WITH daily_sales AS (
    SELECT
        t.calendar_week_number,
        s.time_id,
        t.day_name,
        SUM(s.amount_sold) AS sales
    FROM sh.sales s
    INNER JOIN sh.times t ON s.time_id = t.time_id
    WHERE t.calendar_year        = 1999
      AND t.calendar_week_number BETWEEN 49 AND 51
    GROUP BY
        t.calendar_week_number,
        s.time_id,
        t.day_name
)
SELECT
    calendar_week_number,
    time_id,
    day_name,
    sales,

    SUM(sales) OVER (
        PARTITION BY calendar_week_number
        ORDER BY time_id ASC
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    )                                                         AS "CUM_SUM",

    -- Different frame per day, as required by the task.
    -- Monday:     2 preceding (Sat, Sun) + current + 1 following (Tue)
    -- Friday:     1 preceding (Thu) + current + 2 following (Sat, Sun)
    -- Other days: standard 3-day centered average
    ROUND(
        CASE
            WHEN UPPER(day_name) = 'MONDAY'
            THEN AVG(sales) OVER (
                    ORDER BY time_id ASC
                    ROWS BETWEEN 2 PRECEDING AND 1 FOLLOWING
                 )
            WHEN UPPER(day_name) = 'FRIDAY'
            THEN AVG(sales) OVER (
                    ORDER BY time_id ASC
                    ROWS BETWEEN 1 PRECEDING AND 2 FOLLOWING
                 )
            ELSE AVG(sales) OVER (
                    ORDER BY time_id ASC
                    ROWS BETWEEN 1 PRECEDING AND 1 FOLLOWING
                 )
        END,
        2
    )                                                         AS "CENTERED_3_DAY_AVG"

FROM daily_sales
ORDER BY time_id ASC;

-- =============================================================================
-- TASK 3
-- Three examples of window functions with an explicit frame clause.
-- Modes used: ROWS, RANGE, GROUPS.
-- =============================================================================


-- -----------------------------------------------------------------------------
-- Example 1: ROWS frame
-- 5-day moving average of daily sales for year 2001.
--
-- Why ROWS?
-- ROWS counts physical rows, not values.
-- We want exactly 5 consecutive records from the result set,
-- no matter whether some dates are missing from the data.
-- The frame size is always fixed at 5 rows.
-- With RANGE, the frame size could change because RANGE works
-- on values, not row counts. If a date is missing, RANGE would
-- still include rows based on value distance, not row count.
-- -----------------------------------------------------------------------------

SELECT
    s.time_id,
    SUM(s.amount_sold)                                        AS day_sales,
    ROUND(
        AVG(SUM(s.amount_sold)) OVER (
            ORDER BY s.time_id ASC
            ROWS BETWEEN 4 PRECEDING AND CURRENT ROW
        ),
        2
    )                                                         AS moving_avg_5_days
FROM sh.sales s
INNER JOIN sh.times t ON s.time_id = t.time_id
WHERE t.calendar_year = 2001
GROUP BY s.time_id
ORDER BY s.time_id ASC;


-- -----------------------------------------------------------------------------
-- Example 2: RANGE frame
-- Rolling 7-day sales total for year 2000.
--
-- Why RANGE?
-- RANGE works with value intervals, not row counts.
-- We want a true 7-day calendar window based on actual date values.
-- If a day has no sales and is missing from the result,
-- RANGE still covers the correct 7-day period.
-- With ROWS, a missing day would shift the frame and pull in
-- a wrong date on the other side of the window.
-- -----------------------------------------------------------------------------

SELECT
    t.time_id,
    SUM(s.amount_sold)                                        AS day_sales,
    SUM(SUM(s.amount_sold)) OVER (
        ORDER BY t.time_id ASC
        RANGE BETWEEN INTERVAL '6' DAY PRECEDING AND CURRENT ROW
    )                                                         AS rolling_7_day_total
FROM sh.sales s
INNER JOIN sh.times t ON s.time_id = t.time_id
WHERE t.calendar_year = 2000
GROUP BY t.time_id
ORDER BY t.time_id ASC;


-- -----------------------------------------------------------------------------
-- Example 3: GROUPS frame
-- Average list price of the current and two previous price tiers
-- per product category.
--
-- Why GROUPS?
-- GROUPS counts distinct ORDER BY values, not individual rows.
-- Many products share the same list price.
-- GROUPS treats all products with the same price as one tier
-- and steps through tiers one by one.
-- With ROWS, the frame would split products that share a price
-- and return different averages for products that should be equal.
-- With RANGE, we would need to know the exact price difference
-- in advance, which is not practical when prices vary.
-- -----------------------------------------------------------------------------

SELECT
    p.prod_name,
    p.prod_category,
    p.prod_list_price,
    ROUND(
        AVG(p.prod_list_price) OVER (
            PARTITION BY p.prod_category
            ORDER BY p.prod_list_price ASC
            GROUPS BETWEEN 2 PRECEDING AND CURRENT ROW
        ),
        2
    )                                                         AS avg_price_last_3_tiers
FROM sh.products p
ORDER BY
    p.prod_category   ASC,
    p.prod_list_price ASC;
