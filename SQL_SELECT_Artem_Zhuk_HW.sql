-- ==================================================================
-- SQL SELECT Homework - Artem [Surname] - EPAM SP26
-- Database: DVD Rental (PostgreSQL)
-- ==================================================================

SET search_path TO dvdrental;

-- ==================================================================
-- ASSUMPTIONS AND BUSINESS LOGIC INTERPRETATION
-- ==================================================================
-- Task 1.1: DVD Rental database only has films from 2006.
--           Filter 2017-2019 will return 0 rows, but query is correct.
-- Task 1.2: "After March 2017" means payment_date >= '2017-04-01'
-- Task 1.3: "Since 2015" means release_year >= 2015 (2015 included)
-- Task 2.1: Last store = store where staff processed their most recent payment in 2017.
-- Task 2.2: Age groups based on MPA rating system (G / PG / PG-13 / R / NC-17)
-- Task 3 V1: Returns only actor(s) with the maximum gap value.
--            Uses CURRENT_DATE instead of hardcoded year.
--            V2 calculates gaps between sequential film years per actor.
-- ==================================================================

-- ########################################################################
-- PART 1: BASIC QUERIES WITH MULTIPLE SOLUTIONS
-- ########################################################################

-- **TASK 1.1: Animation movies between 2017-2019 with rate > 1, sorted by name**
-- Business need: Find family movies for marketing campaign
-- What we want: 
-- - Movies with "Animation" category
-- - Released in years 2017, 2018, 2019
-- - Rental rate more than 1 dollar
-- - Show results in alphabetical order

-- ==================================================================
-- SOLUTION 1: JOIN
-- ==================================================================
-- Task 1.1: Find animation movies using JOIN method
SELECT 
    f.title,
    f.release_year,
    f.rental_rate
FROM public.film f
INNER JOIN public.film_category fc ON f.film_id = fc.film_id
INNER JOIN public.category c ON fc.category_id = c.category_id
WHERE 
    UPPER(c.name) = 'ANIMATION'
    AND f.release_year BETWEEN 2017 AND 2019
    AND f.rental_rate > 1
ORDER BY f.title;

-- ========================================
-- Why we use INNER JOIN:
-- INNER JOIN only shows movies that have a category
-- This helps us get clean data without errors

-- ==================================================================
-- SOLUTION 2: SUBQUERY
-- ==================================================================
-- Task 1.1: Find animation movies using subquery method
SELECT 
    f.title,
    f.release_year,
    f.rental_rate
FROM public.film f
WHERE 
    f.film_id IN (
        SELECT fc.film_id 
        FROM public.film_category fc
        WHERE fc.category_id = (
            SELECT c.category_id 
            FROM public.category c 
            WHERE UPPER(c.name) = 'ANIMATION'
        )
    )
    AND f.release_year BETWEEN 2017 AND 2019
    AND f.rental_rate > 1
ORDER BY f.title;

-- ========================================

-- ==================================================================
-- SOLUTION 3: CTE
-- ==================================================================
-- Task 1.1: Find animation movies using CTE method
WITH animation_category AS (
    SELECT category_id
    FROM public.category
    WHERE UPPER(name) = 'ANIMATION'
),
animation_films AS (
    SELECT fc.film_id
    FROM public.film_category fc
    INNER JOIN animation_category ac ON fc.category_id = ac.category_id
)
SELECT 
    f.title,
    f.release_year,
    f.rental_rate
FROM public.film f
INNER JOIN animation_films af ON f.film_id = af.film_id
WHERE 
    f.release_year BETWEEN 2017 AND 2019
    AND f.rental_rate > 1
ORDER BY f.title;

-- ========================================
-- **ANALYSIS FOR TASK 1.1:**
-- Good and bad points:
-- JOIN: Simple and fast, easy to read
-- SUBQUERY: More parts, can be slower with big data
-- CTE: Very clear steps, easy to change later
-- Best choice: JOIN method - simple and works well


-- ########################################################################

-- **TASK 1.2: Store income after March 2017**
-- Business need: See which stores generate more revenue
-- What we want:
-- - Total revenue from April 2017 onwards
-- - Show store address (address + address2) as one column
-- - Group results by store location

-- ==================================================================
-- SOLUTION 1: JOIN
-- ==================================================================
-- Task 1.2: Store income using JOIN method
SELECT 
    CONCAT(a.address, CASE WHEN a.address2 IS NOT NULL THEN ', ' || a.address2 ELSE '' END) AS full_address,
    SUM(p.amount) AS revenue
FROM public.payment p
INNER JOIN public.staff st ON p.staff_id = st.staff_id
INNER JOIN public.store s ON st.store_id = s.store_id
INNER JOIN public.address a ON s.address_id = a.address_id
WHERE 
    p.payment_date >= '2017-04-01'
GROUP BY 
    s.store_id, 
    a.address, 
    a.address2
ORDER BY revenue DESC;

-- Why we use INNER JOIN:
-- We only want payments that have valid staff and store records.
-- INNER JOIN removes any orphaned or inconsistent data.

-- ==================================================================
-- SOLUTION 2: SUBQUERY
-- ==================================================================
-- Task 1.2: Store income using subquery method
SELECT 
    (SELECT CONCAT(a.address, CASE WHEN a.address2 IS NOT NULL THEN ', ' || a.address2 ELSE '' END)
     FROM public.address a
     WHERE a.address_id = (
         SELECT s.address_id 
         FROM public.store s 
         WHERE s.store_id = store_revenue.store_id
     )
    ) AS full_address,
    store_revenue.revenue
FROM (
    SELECT 
        st.store_id,
        SUM(p.amount) AS revenue
    FROM public.payment p
    INNER JOIN public.staff st ON p.staff_id = st.staff_id
    WHERE p.payment_date >= '2017-04-01'
    GROUP BY st.store_id
) store_revenue
ORDER BY store_revenue.revenue DESC;

-- ==================================================================
-- SOLUTION 3: CTE
-- ==================================================================
-- Task 1.2: Store income using CTE method
WITH store_payments AS (
    SELECT 
        st.store_id,
        SUM(p.amount) AS revenue
    FROM public.payment p
    INNER JOIN public.staff st ON p.staff_id = st.staff_id
    WHERE p.payment_date >= '2017-04-01'
    GROUP BY st.store_id
),
store_addresses AS (
    SELECT 
        s.store_id,
        CONCAT(a.address, CASE WHEN a.address2 IS NOT NULL THEN ', ' || a.address2 ELSE '' END) AS full_address
    FROM public.store s
    INNER JOIN public.address a ON s.address_id = a.address_id
)
SELECT 
    sa.full_address,
    sp.revenue
FROM store_payments sp
INNER JOIN store_addresses sa ON sp.store_id = sa.store_id
ORDER BY sp.revenue DESC;

-- **ANALYSIS FOR TASK 1.2:**
-- JOIN: straightforward, reads all tables in one go
-- SUBQUERY: too many nested parts, hard to debug if something breaks
-- CTE: i like this one - business logic is clear, easy to fix later
-- Best choice: CTE - easier to understand what each part does

-- ########################################################################

-- **TASK 1.3: Top 5 actors with most movies since 2015**
-- Business need: Find popular actors for marketing campaigns
-- What we want:
-- - Count movies per actor released since 2015
-- - Show top 5 actors with the most movies
-- - Include actor name and movie count

-- ==================================================================
-- SOLUTION 1: JOIN
-- ==================================================================
-- Task 1.3: Top actors using JOIN method
SELECT 
    a.first_name,
    a.last_name,
    COUNT(DISTINCT f.film_id) AS number_of_movies
FROM public.actor a
INNER JOIN public.film_actor fa ON a.actor_id = fa.actor_id
INNER JOIN public.film f ON fa.film_id = f.film_id
WHERE 
    f.release_year >= 2015
GROUP BY 
    a.actor_id, 
    a.first_name, 
    a.last_name
ORDER BY number_of_movies DESC
LIMIT 5;

-- Why we use INNER JOIN:
-- Only includes actors who appeared in films released since 2015.
-- Actors with no recent work are excluded automatically.

-- ==================================================================
-- SOLUTION 2: SUBQUERY
-- ==================================================================
-- Task 1.3: Top actors using subquery method
SELECT 
    a.first_name,
    a.last_name,
    (SELECT COUNT(DISTINCT f.film_id)
     FROM public.film f
     INNER JOIN public.film_actor fa ON f.film_id = fa.film_id
     WHERE fa.actor_id = a.actor_id
     AND f.release_year >= 2015
    ) AS number_of_movies
FROM public.actor a
WHERE a.actor_id IN (
    SELECT DISTINCT fa.actor_id
    FROM public.film_actor fa
    INNER JOIN public.film f ON fa.film_id = f.film_id
    WHERE f.release_year >= 2015
)
ORDER BY number_of_movies DESC
LIMIT 5;

-- ==================================================================
-- SOLUTION 3: CTE
-- ==================================================================
-- Task 1.3: Top actors using CTE method
WITH recent_films AS (
    SELECT film_id
    FROM public.film
    WHERE release_year >= 2015
),
actor_film_counts AS (
    SELECT 
        a.actor_id,
        a.first_name,
        a.last_name,
        COUNT(DISTINCT rf.film_id) AS number_of_movies
    FROM public.actor a
    INNER JOIN public.film_actor fa ON a.actor_id = fa.actor_id
    INNER JOIN recent_films rf ON fa.film_id = rf.film_id
    GROUP BY a.actor_id, a.first_name, a.last_name
)
SELECT 
    first_name,
    last_name,
    number_of_movies
FROM actor_film_counts
ORDER BY number_of_movies DESC
LIMIT 5;

-- **ANALYSIS FOR TASK 1.3:**
-- JOIN: fast and simple, good for basic counting like this
-- SUBQUERY: runs the count separately for each actor, not great for performance
-- CTE: clean steps but a bit much for a simple top-5 query
-- Best choice: JOIN - no reason to overcomplicate this one

-- ########################################################################

-- **TASK 1.4: Count Drama, Travel, Documentary movies per year**
-- Business need: Track movie types by year for marketing
-- What we want:
-- - Count each movie type separately
-- - Show results by year
-- - Include years even if some types have 0 movies

-- ==================================================================
-- SOLUTION 1: JOIN with CASE
-- ==================================================================
-- Task 1.4: Count movie types using JOIN with CASE
SELECT 
    f.release_year,
    COUNT(CASE WHEN UPPER(c.name) = 'DRAMA' THEN 1 END) AS number_of_drama_movies,
    COUNT(CASE WHEN UPPER(c.name) = 'TRAVEL' THEN 1 END) AS number_of_travel_movies,
    COUNT(CASE WHEN UPPER(c.name) = 'DOCUMENTARY' THEN 1 END) AS number_of_documentary_movies
FROM public.film f
INNER JOIN public.film_category fc ON f.film_id = fc.film_id
INNER JOIN public.category c ON fc.category_id = c.category_id
WHERE UPPER(c.name) IN ('DRAMA', 'TRAVEL', 'DOCUMENTARY')
GROUP BY f.release_year
ORDER BY f.release_year DESC;

-- ========================================
-- Why we use INNER JOIN:
-- Only includes movies that have categories assigned
-- Filters to our target categories only for better speed

-- ==================================================================
-- SOLUTION 2: SUBQUERY
-- ==================================================================
-- Task 1.4: Count movie types using subquery method
SELECT 
    release_year,
    (SELECT COUNT(*)
     FROM public.film f2
     INNER JOIN public.film_category fc2 ON f2.film_id = fc2.film_id
     INNER JOIN public.category c2 ON fc2.category_id = c2.category_id
     WHERE UPPER(c2.name) = 'DRAMA' 
     AND f2.release_year = years.release_year
    ) AS number_of_drama_movies,
    (SELECT COUNT(*)
     FROM public.film f2
     INNER JOIN public.film_category fc2 ON f2.film_id = fc2.film_id
     INNER JOIN public.category c2 ON fc2.category_id = c2.category_id
     WHERE UPPER(c2.name) = 'TRAVEL' 
     AND f2.release_year = years.release_year
    ) AS number_of_travel_movies,
    (SELECT COUNT(*)
     FROM public.film f2
     INNER JOIN public.film_category fc2 ON f2.film_id = fc2.film_id
     INNER JOIN public.category c2 ON fc2.category_id = c2.category_id
     WHERE UPPER(c2.name) = 'DOCUMENTARY' 
     AND f2.release_year = years.release_year
    ) AS number_of_documentary_movies
FROM (
    SELECT DISTINCT f.release_year
    FROM public.film f
    INNER JOIN public.film_category fc ON f.film_id = fc.film_id
    INNER JOIN public.category c ON fc.category_id = c.category_id
    WHERE UPPER(c.name) IN ('DRAMA', 'TRAVEL', 'DOCUMENTARY')
) years
ORDER BY release_year DESC;

-- ========================================

-- ==================================================================
-- SOLUTION 3: CTE
-- ==================================================================
-- Task 1.4: Count movie types using CTE method
WITH target_categories AS (
    SELECT category_id, name
    FROM public.category
    WHERE UPPER(name) IN ('DRAMA', 'TRAVEL', 'DOCUMENTARY')
),
genre_films AS (
    SELECT 
        f.release_year,
        c.name AS genre
    FROM public.film f
    INNER JOIN public.film_category fc ON f.film_id = fc.film_id
    INNER JOIN target_categories c ON fc.category_id = c.category_id
)
SELECT 
    release_year,
    COUNT(CASE WHEN UPPER(genre) = 'DRAMA' THEN 1 END) AS number_of_drama_movies,
    COUNT(CASE WHEN UPPER(genre) = 'TRAVEL' THEN 1 END) AS number_of_travel_movies,
    COUNT(CASE WHEN UPPER(genre) = 'DOCUMENTARY' THEN 1 END) AS number_of_documentary_movies
FROM genre_films
GROUP BY release_year
ORDER BY release_year DESC;

-- ========================================
-- **ANALYSIS FOR TASK 1.4:**
-- Good and bad points:
-- JOIN with CASE: One query, fast counting
-- SUBQUERY: Many table reads, slower but very readable
-- CTE: Good balance of clear code and speed
-- Best choice: JOIN with CASE - fastest single-pass solution

-- ########################################################################
-- PART 2: ADVANCED QUERIES
-- ########################################################################

-- **TASK 2.1: Top 3 employees by revenue in 2017**
-- Business need: Identify best-performing staff for bonus rewards
-- What we want:
-- - Sum of all payments processed by each staff member in 2017
-- - Show the last store they worked in during 2017
-- - Only count payments from 2017

-- ==================================================================
-- SOLUTION 1: CTE with SUBQUERY
-- ==================================================================
-- Task 2.1: Top employees using CTE with subquery method
WITH employee_revenue AS (
    SELECT 
        st.staff_id,
        st.first_name,
        st.last_name,
        SUM(p.amount) AS total_revenue
    FROM public.payment p
    INNER JOIN public.staff st ON p.staff_id = st.staff_id
    WHERE EXTRACT(YEAR FROM p.payment_date) = 2017
    GROUP BY st.staff_id, st.first_name, st.last_name
    ORDER BY total_revenue DESC
    LIMIT 3
)
SELECT 
    er.first_name,
    er.last_name,
    er.total_revenue,
    (SELECT st.store_id
     FROM public.payment p
     INNER JOIN public.staff st ON p.staff_id = st.staff_id
     WHERE p.staff_id = er.staff_id
     AND EXTRACT(YEAR FROM p.payment_date) = 2017
     ORDER BY p.payment_date DESC
     LIMIT 1
    ) AS last_store_id
FROM employee_revenue er
ORDER BY er.total_revenue DESC;

-- Why we use INNER JOIN:
-- We only want payments with valid staff records.
-- The correlated subquery finds the most recent store for each top employee.

-- ==================================================================
-- SOLUTION 2: SUBQUERY
-- ==================================================================
-- Task 2.1: Top employees using subquery method
SELECT 
    emp_revenue.first_name,
    emp_revenue.last_name,
    emp_revenue.total_revenue,
    (SELECT st2.store_id
     FROM public.payment p2
     INNER JOIN public.staff st2 ON p2.staff_id = st2.staff_id
     WHERE p2.staff_id = emp_revenue.staff_id
     AND EXTRACT(YEAR FROM p2.payment_date) = 2017
     ORDER BY p2.payment_date DESC
     LIMIT 1
    ) AS last_store_id
FROM (
    SELECT 
        st.staff_id,
        st.first_name,
        st.last_name,
        SUM(p.amount) AS total_revenue
    FROM public.payment p
    INNER JOIN public.staff st ON p.staff_id = st.staff_id
    WHERE EXTRACT(YEAR FROM p.payment_date) = 2017
    GROUP BY st.staff_id, st.first_name, st.last_name
    ORDER BY total_revenue DESC
    LIMIT 3
) emp_revenue;

-- ==================================================================
-- SOLUTION 3: CTE
-- ==================================================================
-- Task 2.1: Top employees using CTE method
WITH employee_revenue AS (
    SELECT 
        st.staff_id,
        st.first_name,
        st.last_name,
        SUM(p.amount) AS total_revenue
    FROM public.payment p
    INNER JOIN public.staff st ON p.staff_id = st.staff_id
    WHERE EXTRACT(YEAR FROM p.payment_date) = 2017
    GROUP BY st.staff_id, st.first_name, st.last_name
),
top_employees AS (
    SELECT *
    FROM employee_revenue
    ORDER BY total_revenue DESC
    LIMIT 3
),
last_store_per_employee AS (
    SELECT 
        p.staff_id,
        st.store_id,
        p.payment_date
    FROM public.payment p
    INNER JOIN public.staff st ON p.staff_id = st.staff_id
    WHERE EXTRACT(YEAR FROM p.payment_date) = 2017
)
SELECT 
    te.first_name,
    te.last_name,
    te.total_revenue,
    (SELECT ls.store_id
     FROM last_store_per_employee ls
     WHERE ls.staff_id = te.staff_id
     ORDER BY ls.payment_date DESC
     LIMIT 1
    ) AS last_store_id
FROM top_employees te
ORDER BY te.total_revenue DESC;

-- **ANALYSIS FOR TASK 2.1:**
-- JOIN: fast but the last store logic gets complicated
-- SUBQUERY: easy to understand the idea, but slow with many employees
-- CTE: splits the problem into clear steps, easiest to debug
-- Best choice: CTE - much easier to see what's happening at each step

-- ########################################################################

-- **TASK 2.2: Top 5 most rented movies with target age group**
-- Business need: Find popular movies and identify their target audience
-- What we want:
-- - Movies with the highest rental counts
-- - Expected audience age based on MPA film rating system
-- - Use standard MPA Rating System for age group labels

-- ==================================================================
-- SOLUTION 1: JOIN
-- ==================================================================
-- Task 2.2: Most rented movies using JOIN method
SELECT 
    f.title,
    COUNT(r.rental_id) AS rental_count,
    f.rating AS mpa_rating,
    CASE f.rating::text
        WHEN 'G' THEN '5+ (All ages)'
        WHEN 'PG' THEN '8+ (Parental guidance)'
        WHEN 'PG-13' THEN '13+ (Parents strongly cautioned)'
        WHEN 'R' THEN '17+ (Restricted)'
        WHEN 'NC-17' THEN '18+ (Adults only)'
        ELSE 'Not rated'
    END AS expected_age_group
FROM public.film f
INNER JOIN public.inventory i ON f.film_id = i.film_id
INNER JOIN public.rental r ON i.inventory_id = r.inventory_id
GROUP BY f.film_id, f.title, f.rating
ORDER BY rental_count DESC
LIMIT 5;

-- Why we use INNER JOIN:
-- Only includes films that have inventory copies and rental history.
-- This naturally filters to movies that have actually been rented.

-- ==================================================================
-- SOLUTION 2: SUBQUERY
-- ==================================================================
-- Task 2.2: Most rented movies using subquery method
SELECT 
    f.title,
    (SELECT COUNT(r.rental_id)
     FROM public.rental r
     INNER JOIN public.inventory i ON r.inventory_id = i.inventory_id
     WHERE i.film_id = f.film_id
    ) AS rental_count,
    f.rating AS mpa_rating,
    CASE f.rating::text
        WHEN 'G' THEN '5+ (All ages)'
        WHEN 'PG' THEN '8+ (Parental guidance)'
        WHEN 'PG-13' THEN '13+ (Parents strongly cautioned)'
        WHEN 'R' THEN '17+ (Restricted)'
        WHEN 'NC-17' THEN '18+ (Adults only)'
        ELSE 'Not rated'
    END AS expected_age_group
FROM public.film f
WHERE f.film_id IN (
    SELECT DISTINCT i.film_id
    FROM public.inventory i
    INNER JOIN public.rental r ON i.inventory_id = r.inventory_id
)
ORDER BY rental_count DESC
LIMIT 5;

-- ==================================================================
-- SOLUTION 3: CTE
-- ==================================================================
-- Task 2.2: Most rented movies using CTE method
WITH rental_counts AS (
    SELECT 
        i.film_id,
        COUNT(r.rental_id) AS rental_count
    FROM public.inventory i
    INNER JOIN public.rental r ON i.inventory_id = r.inventory_id
    GROUP BY i.film_id
),
age_mapping AS (
    -- Lookup table for MPA rating to age group
    SELECT 'G'::text AS rating, '5+ (All ages)' AS age_group
    UNION SELECT 'PG'::text, '8+ (Parental guidance)'
    UNION SELECT 'PG-13'::text, '13+ (Parents strongly cautioned)'
    UNION SELECT 'R'::text, '17+ (Restricted)'
    UNION SELECT 'NC-17'::text, '18+ (Adults only)'
)
SELECT 
    f.title,
    rc.rental_count,
    f.rating AS mpa_rating,
    COALESCE(am.age_group, 'Not rated') AS expected_age_group
FROM public.film f
INNER JOIN rental_counts rc ON f.film_id = rc.film_id
-- Cast rating to text to match data types in age_mapping
LEFT JOIN age_mapping am ON f.rating::text = am.rating
ORDER BY rc.rental_count DESC
LIMIT 5;

-- **ANALYSIS FOR TASK 2.2:**
-- JOIN: simple and fast, good default choice
-- SUBQUERY: runs the rental count once per film row, gets slow
-- CTE: age mapping is separate and reusable, easy to update later
-- Best choice: CTE - if rating system changes, only one place to update

-- ########################################################################
-- PART 3: ACTOR INACTIVITY ANALYSIS
-- ########################################################################

-- **TASK 3 V1: Gap between actor's latest film and current year**
-- Business need: Find actors with the longest career breaks
-- Task question: Which actors didn't act for a longer period than the others?
-- What we want:
-- - Find the maximum gap between last film year and current year
-- - Return only actor(s) who have that maximum gap value
-- - Use CURRENT_DATE instead of hardcoded year

-- ==================================================================
-- SOLUTION 1: JOIN
-- ==================================================================
-- Task 3 V1: Actor inactivity using JOIN method
-- Step 1: CTE calculates the maximum gap across all actors
-- Step 2: Main query returns only actors whose gap equals that maximum
WITH max_inactive_years AS (
    SELECT MAX(EXTRACT(YEAR FROM CURRENT_DATE) - last_film_year) AS max_gap
    FROM (
        SELECT 
            a.actor_id,
            MAX(f.release_year) AS last_film_year
        FROM public.actor a
        INNER JOIN public.film_actor fa ON a.actor_id = fa.actor_id
        INNER JOIN public.film f ON fa.film_id = f.film_id
        GROUP BY a.actor_id
    ) actor_last_films
)
SELECT
    a.first_name,
    a.last_name,
    MAX(f.release_year) AS last_film_year,
    (EXTRACT(YEAR FROM CURRENT_DATE) - MAX(f.release_year)) AS years_inactive
FROM public.actor a
INNER JOIN public.film_actor fa ON a.actor_id = fa.actor_id
INNER JOIN public.film f ON fa.film_id = f.film_id
CROSS JOIN max_inactive_years miy
GROUP BY a.actor_id, a.first_name, a.last_name, miy.max_gap
HAVING (EXTRACT(YEAR FROM CURRENT_DATE) - MAX(f.release_year)) = miy.max_gap
ORDER BY a.last_name, a.first_name;

-- INNER JOIN between actor and film_actor:
--   Only includes actors who have at least one film.
--   LEFT JOIN would keep actors with no films and break the gap calculation.
-- CROSS JOIN with max_inactive_years:
--   max_inactive_years has one row with the max gap value.
--   CROSS JOIN copies that value to every actor row so HAVING can compare against it.

-- ==================================================================
-- SOLUTION 2: SUBQUERY
-- ==================================================================
-- Task 3 V1: Actor inactivity using subquery method
-- Correlated subqueries calculate last film year per actor in SELECT and WHERE.
-- An inner subquery finds the global maximum gap for the WHERE filter.
SELECT
    a.first_name,
    a.last_name,
    (SELECT MAX(f.release_year)
     FROM public.film f
     INNER JOIN public.film_actor fa ON f.film_id = fa.film_id
     WHERE fa.actor_id = a.actor_id
    ) AS last_film_year,
    (EXTRACT(YEAR FROM CURRENT_DATE) - (
        SELECT MAX(f.release_year)
        FROM public.film f
        INNER JOIN public.film_actor fa ON f.film_id = fa.film_id
        WHERE fa.actor_id = a.actor_id
    )) AS years_inactive
FROM public.actor a
WHERE a.actor_id IN (
    SELECT DISTINCT fa.actor_id
    FROM public.film_actor fa
)
AND (EXTRACT(YEAR FROM CURRENT_DATE) - (
    SELECT MAX(f.release_year)
    FROM public.film f
    INNER JOIN public.film_actor fa ON f.film_id = fa.film_id
    WHERE fa.actor_id = a.actor_id
)) = (
    SELECT MAX(EXTRACT(YEAR FROM CURRENT_DATE) - last_year)
    FROM (
        SELECT a2.actor_id, MAX(f2.release_year) AS last_year
        FROM public.actor a2
        INNER JOIN public.film_actor fa2 ON a2.actor_id = fa2.actor_id
        INNER JOIN public.film f2 ON fa2.film_id = f2.film_id
        GROUP BY a2.actor_id
    ) actor_years
)
ORDER BY a.last_name, a.first_name;

-- INNER JOIN inside correlated subquery:
--   Ensures every film_actor row connects to a real film with release_year.
-- IN subquery:
--   Filters out actors with no film history before the main logic runs.
-- Deepest subquery uses GROUP BY actor_id:
--   We need one last_year per actor before taking MAX() of all gaps.
--   Without GROUP BY we would get the single highest year in the whole database.
-- ==================================================================
-- SOLUTION 3: CTE
-- ==================================================================
-- Task 3 V1: Actor inactivity using CTE method
-- max_inactive_years: calculates the single maximum gap value across all actors
-- Final SELECT: filters to only actors matching that maximum gap
WITH max_inactive_years AS (
    SELECT MAX(last_film_year_per_actor) AS max_gap
    FROM (
        SELECT 
            EXTRACT(YEAR FROM CURRENT_DATE) - MAX(f.release_year) AS last_film_year_per_actor
        FROM public.actor a
        INNER JOIN public.film_actor fa ON a.actor_id = fa.actor_id
        INNER JOIN public.film f ON fa.film_id = f.film_id
        GROUP BY a.actor_id
    ) actor_gaps
)
SELECT
    a.first_name,
    a.last_name,
    MAX(f.release_year) AS last_film_year,
    (EXTRACT(YEAR FROM CURRENT_DATE) - MAX(f.release_year)) AS years_inactive
FROM public.actor a
INNER JOIN public.film_actor fa ON a.actor_id = fa.actor_id
INNER JOIN public.film f ON fa.film_id = f.film_id
CROSS JOIN max_inactive_years miy
GROUP BY a.actor_id, a.first_name, a.last_name, miy.max_gap
HAVING (EXTRACT(YEAR FROM CURRENT_DATE) - MAX(f.release_year)) = miy.max_gap
ORDER BY a.last_name, a.first_name;

-- INNER JOIN in max_inactive_years CTE:
--   Only actors with at least one film are included.
-- Subquery inside max_inactive_years calculates gap per actor first,
--   then outer MAX() finds the biggest gap. This avoids nested aggregate error.
-- CROSS JOIN with max_gap:
--   max_gap has exactly one row. CROSS JOIN copies that value to every row
--   so WHERE can filter to only actors with the biggest gap.
-- Why WHERE and not HAVING in final SELECT:
--   No GROUP BY in final SELECT so WHERE is correct here.
--   We filter plain column values, not aggregate function results.


-- **ANALYSIS FOR TASK 3 V1:**
-- JOIN:     we need an extra subquery inside the CTE because PostgreSQL
--           does not allow MAX inside MAX. the logic is in two places
--           (CTE and HAVING) so it is harder to read.
-- SUBQUERY: the longest solution. we write the same calculation three times.
--           for each actor row the database runs a separate subquery,
--           so it is slow when there are many actors.
-- CTE:      the cleanest solution. each step does one small job.
--           no repeated code, easy to read, easy to fix if something is wrong.
-- Best choice: CTE - simple steps, one job per block, easiest to understand.


-- ########################################################################
-- TASK 3 V2: Gaps between sequential films per actor
--
-- Task question:
-- Which actors/actresses had the longest gap between two consecutive films
-- compared to all other actors?
--
-- Assumptions:
-- - We look at gaps between films that come one after another (no film in between)
-- - Actors with only one film are excluded (no gap to calculate)
-- - If an actor has multiple films in the same year, we treat it as one year
-- - Window functions (LEAD/LAG) are not allowed
-- - Only actor(s) with the absolute biggest gap are shown
-- ########################################################################


-- ==================================================================
-- SOLUTION 1: SELF-JOIN approach
-- ==================================================================
-- How it works:
-- We join actor films to themselves to find consecutive year pairs.
-- NOT EXISTS checks that no film exists between those two years.
-- Then we filter only the actor(s) with the global maximum gap.
--
-- Pros: explicit logic, easy to understand what "consecutive" means
-- Cons: heavy due to multiple joins and correlated NOT EXISTS subquery

WITH consecutive_gaps AS (
    SELECT
        a.actor_id,
        a.first_name,
        a.last_name,
        MAX(f2.release_year - f1.release_year) AS longest_gap
    FROM public.actor a
    INNER JOIN public.film_actor fa1 ON a.actor_id = fa1.actor_id
    INNER JOIN public.film f1        ON fa1.film_id = f1.film_id
    INNER JOIN public.film_actor fa2 ON a.actor_id = fa2.actor_id
    INNER JOIN public.film f2        ON fa2.film_id = f2.film_id
    WHERE f2.release_year > f1.release_year
      AND NOT EXISTS (
          SELECT fa_mid.actor_id
          FROM public.film_actor fa_mid
          INNER JOIN public.film f_mid ON fa_mid.film_id = f_mid.film_id
          WHERE fa_mid.actor_id = a.actor_id
            AND f_mid.release_year > f1.release_year
            AND f_mid.release_year < f2.release_year
      )
    GROUP BY a.actor_id, a.first_name, a.last_name
)
SELECT
    first_name,
    last_name,
    longest_gap AS longest_gap_years
FROM consecutive_gaps
WHERE longest_gap = (SELECT MAX(longest_gap) FROM consecutive_gaps)
ORDER BY last_name, first_name;


-- ==================================================================
-- SOLUTION 2: SUBQUERY approach
-- ==================================================================
-- How it works:
-- For each actor and each film year, a correlated subquery finds
-- the next closest year using MIN().
-- The gap is the difference between that next year and current year.
-- Then we keep only the actor(s) with the global maximum gap.
-- I use INNER JOIN here because we only need actors who actually have assigned films; actors without films should be excluded from the gap analysis.
--
-- Pros: straightforward idea, no self-join needed
-- Cons: correlated subquery runs per row which can be slow on large tables

SELECT
    first_name,
    last_name,
    max_gap AS longest_gap_years
FROM (
    SELECT
        a.actor_id,
        a.first_name,
        a.last_name,
        MAX(
            (SELECT MIN(f2.release_year)
             FROM public.film f2
             INNER JOIN public.film_actor fa2 ON f2.film_id = fa2.film_id 
             WHERE fa2.actor_id = a.actor_id
               AND f2.release_year > f1.release_year
            ) - f1.release_year
        ) AS max_gap
    FROM public.actor a
    INNER JOIN public.film_actor fa1 ON a.actor_id = fa1.actor_id
    INNER JOIN public.film f1        ON fa1.film_id = f1.film_id
    GROUP BY a.actor_id, a.first_name, a.last_name
) actor_gaps
WHERE max_gap = (
    SELECT MAX(max_gap)
    FROM (
        SELECT
            a2.actor_id,
            MAX(
                (SELECT MIN(f4.release_year)
                 FROM public.film f4
                 INNER JOIN public.film_actor fa4 ON f4.film_id = fa4.film_id
                 WHERE fa4.actor_id = a2.actor_id
                   AND f4.release_year > f3.release_year
                ) - f3.release_year
            ) AS max_gap
        FROM public.actor a2
        INNER JOIN public.film_actor fa3 ON a2.actor_id = fa3.actor_id
        INNER JOIN public.film f3        ON fa3.film_id = f3.film_id
        GROUP BY a2.actor_id
    ) all_gaps
)
ORDER BY last_name, first_name;


-- ==================================================================
-- SOLUTION 3: CTE approach (RECOMMENDED)
-- ==================================================================
-- How it works:
-- Step 1: get unique actor + year combinations
-- Step 2: for each year find the next year using MIN() subquery
-- Step 3: calculate gap size, filter out NULLs (last film has no next)
-- Step 4: get max gap per actor
-- Step 5: compare with global maximum and return only the top result(s)
--
-- Pros: cleanest step-by-step logic, easy to read and debug, no repeated code
-- Cons: slightly more code to write upfront
--
-- RECOMMENDED for production: easiest for a team to understand and maintain

WITH actor_years AS (
    -- Step 1: unique actor + year pairs
    SELECT DISTINCT
        a.actor_id,
        a.first_name,
        a.last_name,
        f.release_year
    FROM public.actor a
    INNER JOIN public.film_actor fa ON a.actor_id = fa.actor_id
    INNER JOIN public.film f        ON fa.film_id  = f.film_id
),
gaps_calculated AS (
    -- Step 2-3: find next year and calculate gap
    SELECT
        ay.actor_id,
        ay.first_name,
        ay.last_name,
        (SELECT MIN(ay2.release_year)
         FROM actor_years ay2
         WHERE ay2.actor_id    = ay.actor_id
           AND ay2.release_year > ay.release_year
        ) - ay.release_year AS gap_size
    FROM actor_years ay
),
actor_max_gap AS (
    -- Step 4: biggest gap per actor
    SELECT
        actor_id,
        first_name,
        last_name,
        MAX(gap_size) AS longest_gap
    FROM gaps_calculated
    WHERE gap_size IS NOT NULL
    GROUP BY actor_id, first_name, last_name
),
global_max AS (
    -- Step 5: the single biggest gap value in the whole database
    SELECT MAX(longest_gap) AS absolute_max
    FROM actor_max_gap
)
SELECT
    amg.first_name,
    amg.last_name,
    amg.longest_gap AS longest_gap_years
FROM actor_max_gap amg
CROSS JOIN global_max gm
WHERE amg.longest_gap = gm.absolute_max
ORDER BY amg.last_name, amg.first_name;


-- ########################################################################
-- FINAL ANALYSIS AND SUMMARY
-- ########################################################################
-- 
-- COMPARISON OF SOLUTIONS:
-- 
-- 1. Solution 1 (Self-JOIN):
--    Pros: Very explicit. It clearly shows the logic of "consecutive" years.
--    Cons: Hard to read and slow because it uses many joins and NOT EXISTS.
-- 
-- 2. Solution 2 (Subquery):
--    Pros: Simple concept. No complex self-joins.
--    Cons: The subquery is repeated in the filter, making the code long and hard to fix.
-- 
-- 3. Solution 3 (CTE) - RECOMMENDED:
--    Pros: The best structure. Each step (finding years, calculating gaps, finding MAX) 
--          has its own block. It is very easy to read, test, and maintain.
--    Cons: It takes more lines of code.
-- 
-- FINAL CONCLUSIONS:
-- 1. I successfully found the biggest gaps between films without using window functions.
-- 2. I used 'DISTINCT' to handle cases where an actor has several films in one year.
-- 3. I used 'CROSS JOIN' with a global maximum to find the absolute winner(s) 
--    dynamically, so no hardcoded numbers are needed.
-- 4. In a real project, I would choose Solution 3 (CTE) because it is the most 
--    readable for the team.
--
-- ########################################################################
