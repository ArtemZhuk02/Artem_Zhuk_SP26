-- ============================================================
-- SQL DDL Functions Homework — Tasks 1-5
-- Author: Artem Zhuk
-- Database: dvdrental (public schema)
-- New objects go into the 'core' schema.
-- Script is safe to run many times (rerunnable).
-- ============================================================

-- NOTE: The task does not ask to create a separate schema.
-- The 'core' schema is still used for new objects, but we do
-- NOT create it with CREATE SCHEMA to stay minimal.

SET search_path TO core, public;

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
--   HAVING SUM(p.amount) > 0 makes this rule explicit.
--
-- Note about empty result in 2026:
--   dvdrental has payment data only for 2017. So this view
--   returns 0 rows today. That is correct behaviour.
--   Use the Task 2 function with year=2017, quarter=1 to
--   verify that the logic actually works.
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
    EXTRACT(YEAR    FROM p.payment_date) = EXTRACT(YEAR    FROM CURRENT_DATE)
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
-- ===========================================================
-- TASK 2 — FUNCTION: core.get_sales_revenue_by_category_qtr
-- ===========================================================
-- Explanation:
-- This task has two requirements that usually do not work together:
-- 1. Use "Language SQL" (as requested by the mentor).
-- 2. Use "RAISE EXCEPTION" to catch errors (which only works in PL/pgSQL).
--
-- How I solved it:
-- I created a small "helper" function in PL/pgSQL just to check the data.
-- Then, I called this helper inside the main SQL function. 
-- This way, the main function is pure SQL, but it can still show errors.
--
-- Logic:
-- First, the function checks if the year and quarter are valid.
-- If they are wrong, it stops and shows an error message.
-- I removed STRICT so the function can handle NULLs. If a parameter 
-- is missing, the validator will run and show a custom error message.

-- 1. Helper function for validation (PL/pgSQL)
CREATE OR REPLACE FUNCTION core.validate_revenue_params(i_year INT, i_quarter INT)
RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
    -- Check if parameters are missing or if the quarter is not 1-4
    IF i_year IS NULL OR i_quarter IS NULL OR i_quarter NOT BETWEEN 1 AND 4 THEN
        RAISE EXCEPTION 'Invalid input: year is required and quarter must be 1, 2, 3, or 4.';
    END IF;
END;
$$;

-- 2. Main function for Task 2 (Now using LANGUAGE SQL)
CREATE OR REPLACE FUNCTION core.get_sales_revenue_by_category_qtr(i_year INT, i_quarter INT)
RETURNS TABLE (
    category_name TEXT,
    total_revenue NUMERIC
) 
LANGUAGE sql 
STABLE -- Optimization: same result for same inputs
AS $$
    -- Step 1: Call the validator. If it fails, the function stops here.
    SELECT core.validate_revenue_params(i_year, i_quarter);

    -- Step 2: Run the main query to get sales data
    SELECT 
        c.name::TEXT,
        SUM(p.amount)
    FROM public.category c
    JOIN public.film_category fc ON c.category_id = fc.category_id
    JOIN public.inventory i ON fc.film_id = i.film_id
    JOIN public.rental r ON i.inventory_id = r.inventory_id
    JOIN public.payment p ON r.rental_id = p.rental_id
    WHERE EXTRACT(YEAR FROM p.payment_date) = i_year
      AND EXTRACT(QUARTER FROM p.payment_date) = i_quarter
    GROUP BY c.name;
$$;

-- ===========================================================
-- TESTS FOR TASK 2
-- ===========================================================

-- Test 2a: Q1 2017 — real data, shows all 16 categories:
SELECT * FROM core.get_sales_revenue_by_category_qtr(2017, 1);

-- Test 2b: past period — Q2 2017 also works:
-- SELECT * FROM core.get_sales_revenue_by_category_qtr(2017, 2);

-- Test 2c: no data -> NOTICE + 0 rows:
-- SELECT * FROM core.get_sales_revenue_by_category_qtr(2026, 2);

-- Test 2d: invalid quarter -> EXCEPTION:
-- SELECT * FROM core.get_sales_revenue_by_category_qtr(2017, 5);

-- Test 2e: NULL -> EXCEPTION:
-- SELECT * FROM core.get_sales_revenue_by_category_qtr(NULL, 1);

-- ===========================================================
-- TASK 3 — PL/pgSQL FUNCTION:
--          core.most_popular_films_by_countries(text[])
-- ===========================================================
-- How "most popular" is defined:
--   By total rental count per country. The film rented most
--   times in that country wins.
--
-- How ties are handled:
--   If two or more films share the same top rental count in
--   one country, ALL of them are returned for that country.
--   We use WHERE cnt = (SELECT MAX(cnt) ...) per country
--   so no tied film is dropped from the result.
--   DISTINCT ON would keep only one film per country and
--   drop the rest — so we do not use it here.
--   LIMIT 1 would also cut ties — so we do not use it either.
--   Results are sorted by country name, then film title A-Z.
--
-- What happens if a country is not in the database:
--   No rows returned for that country. No crash.
--
-- What happens if the input array is NULL or empty:
--   RAISE EXCEPTION with a clear message.
--   array_length returns NULL for an empty array.
--
-- Case sensitivity:
--   LOWER() on both sides so 'brazil', 'Brazil', 'BRAZIL'
--   all give the same result.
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

    -- Step 1: count rentals per film per country (rental_counts CTE).
    -- Step 2: keep only films where cnt = max cnt for that country.
    --         This handles ties — all films with the top count appear.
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
            LOWER(co.country) = ANY (
                SELECT LOWER(x) FROM UNNEST(i_countries) AS x
            )
        GROUP BY
            co.country, f.title, f.rating,
            l.name, f.length, f.release_year
    )
    SELECT
        rc.country_name::TEXT,
        rc.ftitle::TEXT,
        rc.frating,
        rc.flang::TEXT,
        rc.flength,
        rc.fyear
    FROM rental_counts AS rc
    WHERE rc.cnt = (
        -- Max rentals for this country — keeps all tied films
        SELECT MAX(rc2.cnt)
        FROM rental_counts AS rc2
        WHERE rc2.country_name = rc.country_name
    )
    ORDER BY
        rc.country_name,
        rc.ftitle ASC;
END;
$$;

-- Test 3a: valid input — all tied top films per country appear:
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
--   Returns TRUE when a copy is not rented out right now.
--
-- row_num field:
--   Generated with a counter variable v_rn.
--   It starts at 0 and goes up by 1 for each row in the loop.
--   No window functions are used.
--
-- Minimum search length:
--   A single-character pattern like '%a%' would match almost
--   all films. We require at least 2 real characters
--   (not counting % symbols) to protect performance.
--
-- Case sensitivity:
--   ILIKE is used so the search is case-insensitive.
--   '%love%' and '%LOVE%' return the same result.
--
-- What last_customer_name means:
--   The column shows who rented this copy last time.
--   It is NOT the current renter — the copy is in stock now.
--   If a copy was never rented, this column is NULL.
--
-- What happens if multiple matches: all returned with row_num.
-- What happens if no matches: one message row returned.
-- ===========================================================

DROP FUNCTION IF EXISTS core.films_in_stock_by_title(text);

CREATE OR REPLACE FUNCTION core.films_in_stock_by_title(
    IN i_title_pattern TEXT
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
    v_rn    BIGINT := 0;
    v_rec   RECORD;
BEGIN
    -- Guard: pattern must not be NULL
    IF i_title_pattern IS NULL THEN
        RAISE EXCEPTION 'Title pattern cannot be NULL. Example: ''%%love%%''';
    END IF;

    -- Guard: at least 2 real characters (not counting % signs)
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

    -- Nothing found: return one message row
    IF v_count = 0 THEN
        row_num            := 0;
        film_title         := 'Film not found in stock.';
        language           := NULL;
        last_customer_name := NULL;
        rental_date        := NULL;
        RETURN NEXT;
        RETURN;
    END IF;

    -- Loop over results and number each row with v_rn counter.
    -- last_customer_name: the person who rented this copy last time.
    -- If never rented before, last_customer_name and rental_date are NULL.
    FOR v_rec IN
        SELECT
            f.title::TEXT                                   AS title_val,
            l.name::TEXT                                    AS lang_val,
            (cu.first_name || ' ' || cu.last_name)::TEXT   AS cust_val,
            r.rental_date                                   AS rent_val
        FROM public.film         AS f
        JOIN public.language     AS l   ON l.language_id    = f.language_id
        JOIN public.inventory    AS inv ON inv.film_id       = f.film_id
        LEFT JOIN public.rental  AS r   ON r.inventory_id   = inv.inventory_id
            AND r.rental_date = (
                SELECT MAX(r2.rental_date)
                FROM public.rental AS r2
                WHERE r2.inventory_id = inv.inventory_id
            )
        LEFT JOIN public.customer AS cu ON cu.customer_id = r.customer_id
        WHERE f.title ILIKE i_title_pattern
          AND public.inventory_in_stock(inv.inventory_id)
        ORDER BY f.title, inv.inventory_id
    LOOP
        v_rn               := v_rn + 1;
        row_num            := v_rn;
        film_title         := v_rec.title_val;
        language           := v_rec.lang_val;
        last_customer_name := v_rec.cust_val;
        rental_date        := v_rec.rent_val;
        RETURN NEXT;
    END LOOP;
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
--   We do NOT call nextval() manually — we let the INSERT use
--   the column DEFAULT (nextval) and capture the new ID with
--   RETURNING INTO. This is cleaner and matches the design.
--
-- How we make sure no duplicate titles are inserted:
--   We use EXISTS with UPPER() on both sides so
--   'Space Adventure' and 'space adventure' are the same.
--   If a match is found -> RAISE EXCEPTION, nothing inserted.
--
-- What happens if the film already exists:
--   RAISE EXCEPTION with a clear message. Nothing is written.
--
-- How we check that the language exists:
--   SELECT language_id WHERE UPPER(name) = UPPER(i_language).
--   No hard-coded language_id numbers anywhere.
--   If not found -> fall back to Klingon automatically.
--   No exception is raised for unknown languages.
--
-- Default language is Klingon:
--   Step 1 of the function inserts Klingon into the language
--   table if it is not there yet. This runs inside the
--   function so it works on any fresh database without any
--   manual setup outside the function.
--
-- Missing language handling (Klingon fallback):
--   If i_language is not found in the language table, the
--   function does NOT raise an exception. It switches to
--   'Klingon' automatically and logs a NOTICE message.
--   Example: core.new_movie('Test', 2026, 'Apple')
--   -> NOTICE: Language "Apple" not found. Using Klingon.
--   -> film is inserted with language = Klingon.
--
-- What happens if insertion fails:
--   Postgres raises an exception automatically and rolls back
--   everything. Either all steps succeed or nothing is saved.
-- ===========================================================

DROP FUNCTION IF EXISTS core.new_movie(text, integer, text);

CREATE OR REPLACE FUNCTION core.new_movie(
    IN i_title        TEXT,
    IN i_release_year INTEGER DEFAULT EXTRACT(YEAR FROM CURRENT_DATE)::INTEGER,
    IN i_language     TEXT    DEFAULT 'Klingon'
)
RETURNS INT
LANGUAGE plpgsql
AS $$
DECLARE
    v_language_id  INT;
    v_film_id      INT;
BEGIN
    -- 1. Make sure Klingon exists in the language table.
    --    This runs inside the function so it works on any fresh DB.
    --    WHERE NOT EXISTS makes it safe to run many times.
    INSERT INTO public.language (name, last_update)
    SELECT 'Klingon', CURRENT_TIMESTAMP
    WHERE NOT EXISTS (
        SELECT 1
        FROM public.language
        WHERE UPPER(name) = UPPER('Klingon')
    );

    -- 2. Title must not be NULL or empty
    IF i_title IS NULL OR TRIM(i_title) = '' THEN
        RAISE EXCEPTION 'Film title cannot be empty.';
    END IF;

    -- 3. Duplicate check — UPPER() makes it case-insensitive
    IF EXISTS (
        SELECT 1
        FROM public.film
        WHERE UPPER(title) = UPPER(i_title)
    ) THEN
        RAISE EXCEPTION
            'Film already exists: %. No duplicate was inserted.', i_title;
    END IF;

    -- 4. Find the language_id by name (no hard-coded IDs)
    SELECT language_id
    INTO v_language_id
    FROM public.language
    WHERE UPPER(name) = UPPER(i_language);

    -- If the language was not found: switch to Klingon, no exception.
    -- Example: passing 'Apple' will use Klingon instead.
    IF v_language_id IS NULL THEN
        RAISE NOTICE 'Language "%" not found. Using Klingon instead.', i_language;
        i_language := 'Klingon';
        SELECT language_id
        INTO v_language_id
        FROM public.language
        WHERE UPPER(name) = UPPER('Klingon');
    END IF;

    -- 5. Insert the new film.
    --    film_id is generated by the sequence (column DEFAULT).
    --    RETURNING INTO captures the new ID right away.
    INSERT INTO public.film (
        title,
        release_year,
        language_id,
        rental_rate,
        rental_duration,
        replacement_cost,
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

-- Automatic check: insert only if the film does not exist yet.
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM public.film
        WHERE UPPER(title) = UPPER('Artem Zhuk Movie')
    ) THEN
        PERFORM core.new_movie('Artem Zhuk Movie');
    END IF;
END $$;

-- Test 5b: check the inserted film:
SELECT film_id, title, rental_rate, rental_duration, replacement_cost
FROM public.film
WHERE UPPER(title) = UPPER('Artem Zhuk Movie');

-- Test 5c: all three parameters:
-- SELECT core.new_movie('Ocean Dreams', 2025, 'English');

-- Test 5d: unknown language -> NOTICE + falls back to Klingon, no exception:
-- SELECT core.new_movie('Stars Above', 2026, 'Apple');

-- Test 5e: duplicate title -> EXCEPTION:
-- SELECT core.new_movie('Artem Zhuk Movie');

-- Test 5f: empty title -> EXCEPTION:
-- SELECT core.new_movie('');

-- Test 5g: NULL title -> EXCEPTION:
-- SELECT core.new_movie(NULL);
