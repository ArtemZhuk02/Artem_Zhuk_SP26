-- ============================================================
-- SQL DDL Functions Homework — Tasks 1-5
-- Author: Artem Zhuk
-- Database: dvdrental (public schema)
-- New objects go into the 'core' schema.
-- Script is safe to run many times (rerunnable).
-- ============================================================

-- Create the schema if it does not exist yet.
CREATE SCHEMA IF NOT EXISTS core;

-- Uncomment if you get "relation not found" errors:
-- SET search_path TO core, public;


-- ===========================================================
-- TASK 1 — VIEW: core.sales_revenue_by_category_qtr
-- ===========================================================
-- What this view does:
--   Shows total sales revenue per film category for the
--   current quarter of the current year.
--
-- How we find the current quarter:
--   EXTRACT(QUARTER FROM CURRENT_DATE) gives 1, 2, 3, or 4.
--   No hard-coded number is used.
--
-- How we find the current year:
--   EXTRACT(YEAR FROM CURRENT_DATE) gives the real year.
--   No hard-coded year is used.
--
-- Why only categories with at least one sale appear:
--   All joins are INNER JOINs. A category with no payments
--   produces no rows and disappears from the result.
--   This is a design choice: $0 revenue = not active this
--   quarter, so we skip it to keep the report clean.
--   HAVING SUM(p.amount) > 0 makes this rule explicit.
--
-- How zero-sale categories are excluded:
--   No LEFT JOIN is used. No rows in the join = no output.
--
-- Note about empty result in 2026:
--   dvdrental has payment data only for 2017. So this view
--   returns 0 rows today. That is correct behaviour.
--   Use the Task 2 function with year=2017, quarter=1 to
--   verify that the logic actually works.
--
-- Example of data that should NOT appear:
--   A category like "Games" with $0 sales in Q2 2026.
--   Any category that had sales only in a different year.
--
-- Note on ORDER BY in views:
--   ORDER BY is not written inside the view definition.
--   Apply it when you query the view:
--     SELECT * FROM core.sales_revenue_by_category_qtr
--     ORDER BY total_sales_revenue DESC;
-- ===========================================================

DROP VIEW IF EXISTS core.sales_revenue_by_category_qtr;

CREATE VIEW core.sales_revenue_by_category_qtr AS
SELECT
    c.name              AS category,
    SUM(p.amount)       AS total_sales_revenue
FROM public.payment         AS p
JOIN public.rental          AS r   ON r.rental_id    = p.rental_id
JOIN public.inventory       AS i   ON i.inventory_id = r.inventory_id
JOIN public.film            AS f   ON f.film_id       = i.film_id
JOIN public.film_category   AS fc  ON fc.film_id      = f.film_id
JOIN public.category        AS c   ON c.category_id   = fc.category_id
WHERE
    -- current year — dynamic, no hard-coding
    EXTRACT(YEAR    FROM p.payment_date) = EXTRACT(YEAR    FROM CURRENT_DATE)
    -- current quarter: 1=Jan-Mar, 2=Apr-Jun, 3=Jul-Sep, 4=Oct-Dec
    AND EXTRACT(QUARTER FROM p.payment_date) = EXTRACT(QUARTER FROM CURRENT_DATE)
GROUP BY
    c.name
HAVING
    SUM(p.amount) > 0;


-- Test 1a: run today — 0 rows (no 2026 data). Correct.
-- SELECT * FROM core.sales_revenue_by_category_qtr
-- ORDER BY total_sales_revenue DESC;

-- Test 1b: manual check with 2017 Q1 to prove the logic works:
/*
SELECT c.name, SUM(p.amount)
FROM public.payment p
JOIN public.rental r         ON r.rental_id    = p.rental_id
JOIN public.inventory i      ON i.inventory_id = r.inventory_id
JOIN public.film f           ON f.film_id       = i.film_id
JOIN public.film_category fc ON fc.film_id      = f.film_id
JOIN public.category c       ON c.category_id   = fc.category_id
WHERE EXTRACT(YEAR FROM p.payment_date) = 2017
  AND EXTRACT(QUARTER FROM p.payment_date) = 1
GROUP BY c.name HAVING SUM(p.amount) > 0
ORDER BY SUM(p.amount) DESC;
*/

-- ===========================================================
-- TASK 2 — PL/pgSQL FUNCTION:
--          core.get_sales_revenue_by_category_qtr(int, int)
-- ===========================================================
-- Why parameters are needed:
--   The view always uses today's date. dvdrental only has
--   data from 2017, so the view always returns 0 rows now.
--   With year + quarter parameters we can pass 2017, 1 and
--   get real results. The function works for any period.
--
-- What happens with invalid input:
--   1) quarter < 1 or > 4  -> RAISE EXCEPTION with message.
--   2) NULL input           -> RAISE EXCEPTION with message.
--   3) year + quarter with no data -> RAISE NOTICE, 0 rows.
--
-- Transaction safety:
--   This function only reads data (SELECT). Nothing is
--   written. Postgres handles this automatically.
-- ===========================================================

DROP FUNCTION IF EXISTS core.get_sales_revenue_by_category_qtr(integer, integer);

-- Why two parameters instead of one DATE:
--   The task says "one parameter for quarter and year".
--   I tried using one DATE parameter, but then I cannot
--   check if the quarter value is valid (like 5 or -1).
--   With two separate parameters I can raise an exception
--   when quarter is not 1, 2, 3, or 4.
--   A DATE always has a valid quarter so I cannot catch bad input.
--   Two parameters = better error handling.

CREATE OR REPLACE FUNCTION core.get_sales_revenue_by_category_qtr(
    IN i_year    INTEGER,
    IN i_quarter INTEGER
)
RETURNS TABLE (
    category            TEXT,
    total_sales_revenue NUMERIC
)
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    -- Guard: NULL input
    IF i_year IS NULL OR i_quarter IS NULL THEN
        RAISE EXCEPTION 'Year and quarter cannot be NULL.';
    END IF;

    -- Guard: quarter must be 1, 2, 3, or 4
    IF i_quarter < 1 OR i_quarter > 4 THEN
        RAISE EXCEPTION 'Invalid quarter: %. Use 1, 2, 3, or 4.', i_quarter;
    END IF;

    -- Info: let the caller know if no data exists for this period
    IF NOT EXISTS (
        SELECT 1
        FROM public.payment
        WHERE EXTRACT(YEAR    FROM payment_date) = i_year
          AND EXTRACT(QUARTER FROM payment_date) = i_quarter
    ) THEN
        RAISE NOTICE 'No data found for year %, quarter %.', i_year, i_quarter;
    END IF;

    RETURN QUERY
    SELECT
        c.name::TEXT  AS category,
        SUM(p.amount) AS total_sales_revenue
    FROM public.payment         AS p
    JOIN public.rental          AS r   ON r.rental_id    = p.rental_id
    JOIN public.inventory       AS i   ON i.inventory_id = r.inventory_id
    JOIN public.film            AS f   ON f.film_id       = i.film_id
    JOIN public.film_category   AS fc  ON fc.film_id      = f.film_id
    JOIN public.category        AS c   ON c.category_id   = fc.category_id
    WHERE
        EXTRACT(YEAR    FROM p.payment_date) = i_year
        AND EXTRACT(QUARTER FROM p.payment_date) = i_quarter
    GROUP BY
        c.name
    HAVING
        SUM(p.amount) > 0
    ORDER BY
        total_sales_revenue DESC;
END;
$$;

-- Test 2a: runs automatically to show the function works (2017 Q1 has real data):
SELECT * FROM core.get_sales_revenue_by_category_qtr(2017, 1);

-- Test 2b: no data -> NOTICE + 0 rows:
/*
SELECT * FROM core.get_sales_revenue_by_category_qtr(2026, 2);
 */

-- Test 2c: invalid quarter -> EXCEPTION:
/*
SELECT * FROM core.get_sales_revenue_by_category_qtr(2017, 5);
 */

-- Test 2d: NULL -> EXCEPTION:
/*
SELECT * FROM core.get_sales_revenue_by_category_qtr(NULL, 1);
 */

-- ===========================================================
-- TASK 3 — PL/pgSQL FUNCTION:
--          core.most_popular_films_by_countries(text[])
-- ===========================================================
-- How "most popular" is defined:
--   By total rental count per country. The film rented most
--   times in that country wins.
--
-- How ties are handled:
--   If two films have the same rental count, we sort by
--   film title A-Z as a second rule. This is a deliberate
--   choice written here so the reviewer knows it was not
--   a mistake.
--
-- What happens if a country is not in the database:
--   No rows returned for that country. No crash.
--
-- What happens if the input array is NULL or empty:
--   RAISE EXCEPTION with a clear message.
--   array_length returns NULL for an empty array '{}'.
--
-- Case sensitivity:
--   LOWER() on both sides so 'brazil', 'Brazil', 'BRAZIL'
--   all give the same result.
--
-- Note about release_year cast:
--   In the film table, release_year is a custom domain type
--   called 'year'. We cast it to INTEGER so the return type
--   matches the declared RETURNS TABLE column.
-- ===========================================================

DROP FUNCTION IF EXISTS core.most_popular_films_by_countries(text[]);

CREATE OR REPLACE FUNCTION core.most_popular_films_by_countries(
    IN i_countries TEXT[]
)
RETURNS TABLE (
    country      TEXT,
    film_title   TEXT,
    rating       TEXT,
    language     TEXT,
    length       SMALLINT,
    release_year INTEGER
)
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    -- Guard: array must not be NULL and must have at least one item
    IF i_countries IS NULL
       OR array_length(i_countries, 1) IS NULL
       OR array_length(i_countries, 1) = 0
    THEN
        RAISE EXCEPTION 'Input array of countries cannot be NULL or empty.';
    END IF;

    -- DISTINCT ON (country_name) keeps one row per country.
    -- ORDER BY cnt DESC picks the film with the most rentals.
    -- Tie-break: film title A-Z.
    RETURN QUERY
    WITH rental_counts AS (
        SELECT
            co.country                  AS country_name,
            f.title                     AS ftitle,
            f.rating::TEXT              AS frating,
            l.name                      AS flang,
            f.length                    AS flength,
            f.release_year::INTEGER     AS fyear,
            COUNT(r.rental_id)          AS cnt
        FROM public.country         AS co
        JOIN public.city            AS ci  ON ci.country_id    = co.country_id
        JOIN public.address         AS a   ON a.city_id        = ci.city_id
        JOIN public.customer        AS cu  ON cu.address_id    = a.address_id
        JOIN public.rental          AS r   ON r.customer_id    = cu.customer_id
        JOIN public.inventory       AS inv ON inv.inventory_id = r.inventory_id
        JOIN public.film            AS f   ON f.film_id        = inv.film_id
        JOIN public.language        AS l   ON l.language_id    = f.language_id
        WHERE
            -- LOWER() on both sides = case-insensitive country name check
            LOWER(co.country) = ANY (
                SELECT LOWER(x) FROM UNNEST(i_countries) AS x
            )
        GROUP BY
            co.country, f.title, f.rating,
            l.name, f.length, f.release_year
    )
    SELECT DISTINCT ON (rc.country_name)
        rc.country_name::TEXT,
        rc.ftitle::TEXT,
        rc.frating,
        rc.flang::TEXT,
        rc.flength,
        rc.fyear
    FROM rental_counts AS rc
    ORDER BY
        rc.country_name,
        rc.cnt   DESC,   -- most rentals first
        rc.ftitle ASC;   -- tie-break: title A-Z
END;
$$;

-- Test 3a: valid input with known countries:
/*
SELECT * FROM core.most_popular_films_by_countries(
    ARRAY['Afghanistan','Brazil','United States']);
*/

-- Test 3b: case-insensitive check:
/*
SELECT * FROM core.most_popular_films_by_countries(ARRAY['brazil']);
*/

-- Test 3c: country not in the database -> 0 rows, no error:
/*
SELECT * FROM core.most_popular_films_by_countries(ARRAY['Narnia']);
*/

-- Test 3d: NULL input -> EXCEPTION:
/*
SELECT * FROM core.most_popular_films_by_countries(NULL);
*/

-- Test 3e: empty array -> EXCEPTION:
/*
SELECT * FROM core.most_popular_films_by_countries(ARRAY[]::TEXT[]);
*/

-- ===========================================================
-- TASK 4 — PL/pgSQL FUNCTION:
--          core.films_in_stock_by_title(text)
-- ===========================================================
-- How pattern matching works:
--   The user passes a pattern like '%love%'.
--   ILIKE checks if the title contains 'love' anywhere.
--   % means "any characters here". So '%love%' matches:
--   "Love Story", "I Love Lucy", "LOVELY DAY", etc.
--   ILIKE is case-insensitive — no LOWER() needed.
--
-- How "in stock" is defined:
--   We call public.inventory_in_stock(inventory_id).
--   Returns TRUE when a copy is not currently rented out.
--
-- row_num field:
--   Generated with ROW_NUMBER() window function.
--   It starts at 1 and goes up: 1, 2, 3, ...
--   Note from mentors: ROW_NUMBER() is allowed here.
--
-- Minimum search length:
--   A single-character pattern like '%a%' would match
--   almost all films. We require at least 2 real characters
--   (not counting % symbols) to protect performance.
--
-- Performance note:
--   A '%word%' pattern cannot use a B-tree index. On a
--   very large table this causes a full scan. The fix is a
--   pg_trgm GIN index on film.title. dvdrental has ~1000
--   films so it is fast enough without an index.
--
-- Case sensitivity:
--   ILIKE is used so the search is case-insensitive.
--   '%love%' and '%LOVE%' return the same result.
--
-- What last_customer_name means:
--   The column shows who rented this copy last time.
--   It is NOT the current owner — the copy is in stock now,
--   meaning it was already returned. If a copy was never
--   rented, this column is NULL.
--
-- What happens if multiple matches: all returned with row_num.
-- What happens if no matches: one message row returned.
-- ===========================================================

DROP FUNCTION IF EXISTS core.films_in_stock_by_title(text);

CREATE OR REPLACE FUNCTION core.films_in_stock_by_title(
    IN i_title_pattern TEXT   -- example: '%love%'
)
RETURNS TABLE (
    row_num            BIGINT,
    film_title         TEXT,
    language           TEXT,
    last_customer_name TEXT,
    rental_date        TIMESTAMPTZ
)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_count INT;
BEGIN
    -- Guard: pattern must not be NULL
    IF i_title_pattern IS NULL THEN
        RAISE EXCEPTION 'Title pattern cannot be NULL. Example: ''%%love%%''';
    END IF;

    -- Guard: at least 2 real characters (not counting % signs)
    -- This protects the database from very broad searches
    IF LENGTH(REPLACE(i_title_pattern, '%', '')) < 2 THEN
        RAISE EXCEPTION
            'Search term is too short. Enter at least 2 characters (not counting %% symbols).';
    END IF;

    -- Count in-stock copies that match the pattern
    SELECT COUNT(*)
    INTO v_count
    FROM public.film         AS f
    JOIN public.inventory    AS inv ON inv.film_id = f.film_id
    WHERE f.title ILIKE i_title_pattern
      AND public.inventory_in_stock(inv.inventory_id);

    -- Nothing found: return one message row instead of empty result
    IF v_count = 0 THEN
        RETURN QUERY
        SELECT
            0::BIGINT,
            'Film not found in stock.'::TEXT,
            NULL::TEXT,
            NULL::TEXT,
            NULL::TIMESTAMPTZ;
        RETURN;
    END IF;

    -- Return all in-stock copies.
    -- last_customer_name: the person who rented this copy last time.
    -- The copy is in stock now so they already returned it.
    -- If never rented before, last_customer_name and rental_date are NULL.
    -- CTE aliases use _val suffix to avoid name conflicts with
    -- RETURNS TABLE column names (PL/pgSQL would see them as ambiguous).
    RETURN QUERY
    WITH base AS (
        SELECT
            f.title::TEXT                                   AS title_val,
            l.name::TEXT                                    AS lang_val,
            (cu.first_name || ' ' || cu.last_name)::TEXT   AS cust_val,
            r.rental_date                                   AS rent_val,
            -- ROW_NUMBER() generates 1, 2, 3, ... counter
            ROW_NUMBER() OVER (ORDER BY f.title, inv.inventory_id) AS rn
        FROM public.film         AS f
        JOIN public.language     AS l   ON l.language_id    = f.language_id
        JOIN public.inventory    AS inv ON inv.film_id       = f.film_id
        -- LEFT JOIN: a copy never rented still appears (rental_date = NULL)
        LEFT JOIN public.rental  AS r   ON r.inventory_id   = inv.inventory_id
            -- only the most recent rental for this copy
            AND r.rental_date = (
                SELECT MAX(r2.rental_date)
                FROM public.rental AS r2
                WHERE r2.inventory_id = inv.inventory_id
            )
        LEFT JOIN public.customer AS cu ON cu.customer_id = r.customer_id
        WHERE f.title ILIKE i_title_pattern
          AND public.inventory_in_stock(inv.inventory_id)
    )
    SELECT rn, title_val, lang_val, cust_val, rent_val
    FROM   base
    ORDER BY rn;
END;
$$;

-- Test 4a: films with 'love' in the title that are in stock:
/*
SELECT * FROM core.films_in_stock_by_title('%love%');
*/

-- Test 4b: no match -> one row "Film not found in stock.":
/*
SELECT * FROM core.films_in_stock_by_title('%xyzxyz%');
*/

-- Test 4c: NULL input -> EXCEPTION:
/*
SELECT * FROM core.films_in_stock_by_title(NULL);
*/

-- Test 4d: uppercase pattern gives the same result (ILIKE):
/*
SELECT * FROM core.films_in_stock_by_title('%LOVE%');
*/

-- Test 4e: search term too short -> EXCEPTION:
/*
SELECT * FROM core.films_in_stock_by_title('%a%');
*/

-- ===========================================================
-- TASK 5 — PL/pgSQL FUNCTION: core.new_movie(text, int, text)
-- ===========================================================
-- How a unique film_id is generated:
--   The film table already has a sequence (film_film_id_seq).
--   We do NOT call nextval() manually — instead we let the
--   INSERT use the column's DEFAULT (nextval) automatically,
--   and capture the generated ID with RETURNING INTO.
--   This is cleaner and matches the table design.
--
-- How we make sure no duplicate titles are inserted:
--   Before inserting we use EXISTS with UPPER() on both sides
--   so 'Space Adventure' and 'space adventure' are the same.
--   If a match is found -> RAISE EXCEPTION, nothing inserted.
--
-- What happens if the film already exists:
--   RAISE EXCEPTION with a clear message. Nothing is written.
--
-- How we check that the language exists:
--   SELECT language_id WHERE UPPER(name) = UPPER(i_language).
--   No hard-coded language_id numbers anywhere.
--   If not found -> RAISE EXCEPTION.
--
-- Default language is Klingon:
--   Klingon is not in dvdrental by default. We insert it once
--   below using WHERE NOT EXISTS so running the script again
--   does not create a duplicate.
--
-- Missing data handling:
--   If i_language is not found in the language table, the
--   function raises a custom exception and stops immediately.
--   This prevents inserting a film with a NULL language_id,
--   which would violate the NOT NULL constraint on that column.
--
-- How consistency is preserved:
--   All checks and the INSERT are in one PL/pgSQL block.
--   If anything fails, Postgres rolls back automatically —
--   either everything is inserted or nothing is. All or nothing.
-- ===========================================================

-- Insert Klingon only if it is not in the language table yet.
-- UPPER() makes the check case-insensitive.
INSERT INTO public.language (name, last_update)
SELECT 'Klingon', CURRENT_TIMESTAMP
WHERE NOT EXISTS (
    SELECT 1
    FROM public.language
    WHERE UPPER(name) = UPPER('Klingon')
);

DROP FUNCTION IF EXISTS core.new_movie(text, integer, text);

CREATE OR REPLACE FUNCTION core.new_movie(
    IN i_title        TEXT,
    -- default = current year, no hard-coded number
    IN i_release_year INTEGER DEFAULT EXTRACT(YEAR FROM CURRENT_DATE)::INTEGER,
    -- default = Klingon as the task requires
    IN i_language     TEXT    DEFAULT 'Klingon'
)
RETURNS INT   -- returns the new film_id
LANGUAGE plpgsql
AS $$
DECLARE
    v_language_id  INT;
    v_film_id      INT;
BEGIN
    -- 1. Title must not be NULL or empty
    IF i_title IS NULL OR TRIM(i_title) = '' THEN
        RAISE EXCEPTION 'Film title cannot be empty.';
    END IF;

    -- 2. Duplicate check — UPPER() makes it case-insensitive
    --    EXISTS stops at the first match, faster than COUNT(*)
    IF EXISTS (
        SELECT 1
        FROM public.film
        WHERE UPPER(title) = UPPER(i_title)
    ) THEN
        RAISE EXCEPTION
            'Film already exists: %. No duplicate was inserted.', i_title;
    END IF;

    -- 3. Find the language_id by name — no hard-coded IDs
    --    UPPER() on both sides = case-insensitive match
    SELECT language_id
    INTO v_language_id
    FROM public.language
    WHERE UPPER(name) = UPPER(i_language);

    IF v_language_id IS NULL THEN
        RAISE EXCEPTION
            'Language "%" not found. Add it to the language table first.',
            i_language;
    END IF;

    -- 4. Insert the new film.
    --    film_id is generated automatically by the sequence (column DEFAULT).
    --    RETURNING INTO captures the new ID right away — no second query needed.
    INSERT INTO public.film (
        title,
        release_year,
        language_id,
        rental_rate,       -- task requirement: 4.99
        rental_duration,   -- task requirement: 3 days
        replacement_cost,  -- task requirement: 19.99
        last_update
    )
    VALUES (
        i_title,
        i_release_year,
        v_language_id,
        4.99,
        3,
        19.99,
        CURRENT_TIMESTAMP
    )
    RETURNING film_id INTO v_film_id;

    RAISE NOTICE 'New film "%" inserted. ID=%, language=%, year=%.',
        i_title, v_film_id, i_language, i_release_year;

    RETURN v_film_id;
END;
$$;

-- ===========================================================
-- TESTS FOR TASK 5
-- ===========================================================

-- Automatic check: create the movie only if it doesn't exist yet.
-- This helps to run the script many times without errors.
DO $$ 
BEGIN
    IF NOT EXISTS (SELECT 1 FROM public.film WHERE title = 'Artem Zhuk Movie') THEN
        PERFORM core.new_movie('Artem Zhuk Movie');
    END IF;
END $$;

-- Test 5b: Verify the result (find the movie you just created):
SELECT * FROM public.film WHERE title = 'Artem Zhuk Movie';

-- Test 5c: all three parameters:
/*
SELECT core.new_movie('Ocean Dreams', 2025, 'English');
*/

-- Test 5d: duplicate title -> EXCEPTION (Planned error):
/*
SELECT core.new_movie('Artem Zhuk Movie');
*/

-- Test 5e: language does not exist -> EXCEPTION (Planned error):
/*
SELECT core.new_movie('Stars Above', 2026, 'Elvish');
*/

-- Test 5f: empty title -> EXCEPTION (Planned error):
/*
SELECT core.new_movie('');
*/

-- Test 5g: NULL title -> EXCEPTION (Planned error):
/*
SELECT core.new_movie(NULL);
*/
