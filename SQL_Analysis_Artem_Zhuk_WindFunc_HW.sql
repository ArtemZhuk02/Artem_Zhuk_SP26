

-- =============================================================================
-- HOMEWORK: SQL Window Functions
-- Database: SH (Sales History), schema: sh
-- Student: Artem Zhuk
-- =============================================================================


-- =============================================================================
-- TASK 1
-- Goal: Show top 5 customers per sales channel and their share of channel sales.
--
-- We aggregate sales by customer and channel in the first CTE.
-- We group by cust_id because two different people can have the same name.
-- This way each person is counted separately.
-- Then we apply two window functions:
--   - RANK() with PARTITION BY channel_desc ranks customers inside each channel
--     by total sales. We use RANK() instead of ROW_NUMBER() because customers
--     with equal sales should get the same position. It would not be fair to
--     put one of them above the other randomly.
--   - SUM() OVER (PARTITION BY channel_desc) gives the channel total in every
--     row without removing any rows. This is the main benefit of window
--     functions: we can see the customer detail and the group total together,
--     which is not possible with a plain GROUP BY.
-- We filter to rank <= 5 and format numbers as required.
-- No window frames (ROWS / RANGE) are used.
-- =============================================================================

WITH customer_channel_sales AS (
    SELECT
        ch.channel_desc,
        cu.cust_last_name,
        cu.cust_first_name,
        SUM(s.amount_sold) AS amount_sold
    FROM sh.sales     s
    INNER JOIN sh.channels  ch ON s.channel_id = ch.channel_id
    INNER JOIN sh.customers cu ON s.cust_id    = cu.cust_id
    GROUP BY ch.channel_desc,
             cu.cust_id,
             cu.cust_last_name,
             cu.cust_first_name
),
ranked AS (
    SELECT
        channel_desc,
        cust_last_name,
        cust_first_name,
        amount_sold,
        SUM(amount_sold) OVER (PARTITION BY channel_desc) AS channel_total,
        RANK()           OVER (PARTITION BY channel_desc
                               ORDER BY amount_sold DESC) AS rnk
    FROM customer_channel_sales
)
SELECT
    channel_desc,
    cust_last_name,
    cust_first_name,
    ROUND(amount_sold, 2)                                              AS amount_sold,
    LTRIM(TO_CHAR((amount_sold / channel_total) * 100, 'FM990.00000'), '0') || ' %' AS sales_percentage
FROM ranked
WHERE rnk <= 5
ORDER BY channel_desc,
         amount_sold DESC;

-- =============================================================================
-- TASK 2
-- Goal: Show total sales for Photo products in Asia for year 2000,
--       split by quarter into four columns (Q1, Q2, Q3, Q4).
--       Add a YEAR_SUM column with the total per product across all quarters.
--
-- We use the crosstab() function from the tablefunc extension.
-- crosstab() takes rows with a category column and turns those category
-- values into separate columns. Here it turns one row per product+quarter
-- into one row per product with four quarter columns side by side.
-- This matches the layout of the required report.
--
-- YEAR_SUM is the sum of all four quarters for each product row.
-- We use COALESCE(q, 0) so that NULL values (no sales in that quarter)
-- are treated as zero and do not make the total NULL.
--
-- LOWER() is used on all text filters so the comparison works correctly
-- no matter how the text is stored in the database.
-- No window frames (ROWS / RANGE) are used.
-- =============================================================================

CREATE EXTENSION IF NOT EXISTS tablefunc;

WITH quarterly_sales AS (
    SELECT *
    FROM crosstab(
        $ct$
        SELECT
            p.prod_name AS product_name,
            t.calendar_quarter_desc,
            ROUND(SUM(s.amount_sold), 2)
        FROM sh.sales s
        INNER JOIN sh.products  p  ON s.prod_id     = p.prod_id
        INNER JOIN sh.times     t  ON s.time_id     = t.time_id
        INNER JOIN sh.customers cu ON s.cust_id     = cu.cust_id
        INNER JOIN sh.countries co ON cu.country_id = co.country_id
        WHERE LOWER(p.prod_category)   = LOWER('Photo')
          AND LOWER(co.country_region) = LOWER('Asia')
          AND t.calendar_year          = 2000
        GROUP BY p.prod_name, t.calendar_quarter_desc
        ORDER BY p.prod_name, t.calendar_quarter_desc
        $ct$,
        $ct$ VALUES ('2000-01'), ('2000-02'), ('2000-03'), ('2000-04') $ct$
    ) AS ct(
        product_name TEXT,
        q1           NUMERIC,
        q2           NUMERIC,
        q3           NUMERIC,
        q4           NUMERIC
    )
)
SELECT
    product_name,
    ROUND(q1, 2) AS q1,
    ROUND(q2, 2) AS q2,
    ROUND(q3, 2) AS q3,
    ROUND(q4, 2) AS q4,
    ROUND(COALESCE(q1, 0) + COALESCE(q2, 0) + COALESCE(q3, 0) + COALESCE(q4, 0), 2) AS year_sum
FROM quarterly_sales
ORDER BY year_sum DESC;


-- =============================================================================
-- TASK 3
-- Goal: Show sales for customers who were in the top 300 of their sales
--       channel in each of the years 1998, 1999, and 2001 separately.
--       Only customers who reached top 300 in all three years within the
--       same channel are included in the report.
--
-- Step 1 (ranked_per_channel_year): we use RANK() with PARTITION BY channel
--   and year to rank each customer inside their channel for each year.
--   RANK() is used so that customers with equal yearly sales both keep their
--   position and neither one is removed unfairly.
--
-- Step 2 (qualifying): we keep only customer+channel pairs where the customer
--   was in rank <= 300 for all three years.
--   HAVING COUNT(DISTINCT calendar_year) = 3 checks this: it counts how many
--   of the three years the customer appears in, and only keeps those with all
--   three.
--
-- Step 3: we join back to sales to sum the totals for those customers,
--   keeping only the purchases from the same channel and the same three years.
-- No window frames (ROWS / RANGE) are used.
-- =============================================================================

WITH ranked_per_channel_year AS (
    SELECT
        s.cust_id,
        ch.channel_desc,
        t.calendar_year,
        RANK() OVER (PARTITION BY ch.channel_desc, t.calendar_year
                     ORDER BY SUM(s.amount_sold) DESC) AS rnk
    FROM sh.sales    s
    INNER JOIN sh.channels ch ON s.channel_id = ch.channel_id
    INNER JOIN sh.times    t  ON s.time_id    = t.time_id
    WHERE t.calendar_year IN (1998, 1999, 2001)
    GROUP BY s.cust_id,
             ch.channel_desc,
             t.calendar_year
),
qualifying AS (
    SELECT cust_id, channel_desc
    FROM ranked_per_channel_year
    WHERE rnk <= 300
    GROUP BY cust_id, channel_desc
    HAVING COUNT(DISTINCT calendar_year) = 3
)
SELECT
    ch.channel_desc,
    cu.cust_id,
    cu.cust_last_name,
    cu.cust_first_name,
    ROUND(SUM(s.amount_sold), 2) AS amount_sold
FROM sh.sales     s
INNER JOIN sh.channels  ch ON s.channel_id   = ch.channel_id
INNER JOIN sh.customers cu ON s.cust_id      = cu.cust_id
INNER JOIN sh.times     t  ON s.time_id      = t.time_id
INNER JOIN qualifying   q  ON s.cust_id      = q.cust_id
                    AND ch.channel_desc = q.channel_desc
WHERE t.calendar_year IN (1998, 1999, 2001)
GROUP BY ch.channel_desc,
         cu.cust_id,
         cu.cust_last_name,
         cu.cust_first_name
ORDER BY ch.channel_desc,
         amount_sold DESC;


-- =============================================================================
-- TASK 4
-- Goal: Show sales for Q1 2000 in Europe and Americas with two separate
--       columns -- one for each region. Rows are sorted by month (January
--       first) and then by product category name from A to Z.
--
-- We use SUM() with a CASE expression inside the window function.
-- CASE checks the region for each row and passes the sales amount only
-- when the region matches. SUM() OVER (PARTITION BY month, category) then
-- adds up those values inside each month+category group.
-- We do this twice -- once for Americas and once for Europe -- to get two
-- columns in the same row.
--
-- SELECT DISTINCT removes the duplicate rows that the window function
-- creates, giving one clean row per month+category combination.
--
-- TO_CHAR with 'FM999,999' formats numbers with comma separators and no
-- leading spaces, matching the format shown in the sample report.
--
-- calendar_month_desc in this database has the format '2000-01', '2000-02',
-- '2000-03', so sorting by it already gives the correct chronological order.
--
-- LOWER() is used on all text filters for case-insensitive comparison.
-- No window frames (ROWS / RANGE) are used.
-- =============================================================================

SELECT DISTINCT
    t.calendar_month_desc                                                       AS calendar_month_desc,
    p.prod_category,
    TO_CHAR(
        SUM(CASE WHEN LOWER(co.country_region) = LOWER('Americas')
                 THEN s.amount_sold END)
        OVER (PARTITION BY t.calendar_month_desc, p.prod_category),
    'FM999,999')                                                                AS "Americas SALES",
    TO_CHAR(
        SUM(CASE WHEN LOWER(co.country_region) = LOWER('Europe')
                 THEN s.amount_sold END)
        OVER (PARTITION BY t.calendar_month_desc, p.prod_category),
    'FM999,999')                                                                AS "Europe SALES"
FROM sh.sales     s
INNER JOIN sh.products  p  ON s.prod_id      = p.prod_id
INNER JOIN sh.times     t  ON s.time_id      = t.time_id
INNER JOIN sh.customers cu ON s.cust_id      = cu.cust_id
INNER JOIN sh.countries co ON cu.country_id  = co.country_id
WHERE t.calendar_year          = 2000
  AND t.calendar_month_number  BETWEEN 1 AND 3
  AND LOWER(co.country_region) IN (LOWER('Europe'), LOWER('Americas'))
ORDER BY t.calendar_month_desc,
         p.prod_category;
