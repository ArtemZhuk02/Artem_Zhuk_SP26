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
-- Task 3:   Current year is 2026, used to calculate years inactive in V1.
--           V2 calculates gaps between film years, not exact dates.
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
    c.name = 'Animation'
    AND f.release_year BETWEEN 2017 AND 2019
    AND f.rental_rate > 1
ORDER BY f.title;

-- Why we use INNER JOIN:
-- INNER JOIN only shows movies that have a category assigned.
-- This gives us clean data without orphaned records.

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
            WHERE c.name = 'Animation'
        )
    )
    AND f.release_year BETWEEN 2017 AND 2019
    AND f.rental_rate > 1
ORDER BY f.title;

-- ==================================================================
-- SOLUTION 3: CTE
-- ==================================================================
-- Task 1.1: Find animation movies using CTE method
WITH animation_category AS (
    SELECT category_id
    FROM public.category
    WHERE name = 'Animation'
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

-- **ANALYSIS FOR TASK 1.1:**
-- JOIN: cleanest option here, easy to follow
-- SUBQUERY: works but gets nested quickly, harder to read
-- CTE: nice when you want to see each step, bit overkill for this task
-- Best choice: JOIN - simple and does the job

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
-- Business need: Track movie type trends by year for genre-specific marketing
-- What we want:
-- - Count each genre separately per year
-- - Show results sorted by year descending
-- - Handle years where some genres have 0 movies (NULL handling)

-- ==================================================================
-- SOLUTION 1: JOIN with CASE
-- ==================================================================
-- Task 1.4: Count movie types using JOIN with CASE
SELECT 
    f.release_year,
    COUNT(CASE WHEN c.name = 'Drama' THEN 1 END) AS number_of_drama_movies,
    COUNT(CASE WHEN c.name = 'Travel' THEN 1 END) AS number_of_travel_movies,
    COUNT(CASE WHEN c.name = 'Documentary' THEN 1 END) AS number_of_documentary_movies
FROM public.film f
INNER JOIN public.film_category fc ON f.film_id = fc.film_id
INNER JOIN public.category c ON fc.category_id = c.category_id
WHERE c.name IN ('Drama', 'Travel', 'Documentary')
GROUP BY f.release_year
ORDER BY f.release_year DESC;

-- Why we use INNER JOIN:
-- Only includes movies that have categories assigned.
-- Filters to target categories early, which improves performance.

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
     WHERE c2.name = 'Drama' 
     AND f2.release_year = years.release_year
    ) AS number_of_drama_movies,
    (SELECT COUNT(*)
     FROM public.film f2
     INNER JOIN public.film_category fc2 ON f2.film_id = fc2.film_id
     INNER JOIN public.category c2 ON fc2.category_id = c2.category_id
     WHERE c2.name = 'Travel' 
     AND f2.release_year = years.release_year
    ) AS number_of_travel_movies,
    (SELECT COUNT(*)
     FROM public.film f2
     INNER JOIN public.film_category fc2 ON f2.film_id = fc2.film_id
     INNER JOIN public.category c2 ON fc2.category_id = c2.category_id
     WHERE c2.name = 'Documentary' 
     AND f2.release_year = years.release_year
    ) AS number_of_documentary_movies
FROM (
    SELECT DISTINCT f.release_year
    FROM public.film f
    INNER JOIN public.film_category fc ON f.film_id = fc.film_id
    INNER JOIN public.category c ON fc.category_id = c.category_id
    WHERE c.name IN ('Drama', 'Travel', 'Documentary')
) years
ORDER BY release_year DESC;

-- ==================================================================
-- SOLUTION 3: CTE
-- ==================================================================
-- Task 1.4: Count movie types using CTE method
WITH target_categories AS (
    SELECT category_id, name
    FROM public.category
    WHERE name IN ('Drama', 'Travel', 'Documentary')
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
    COUNT(CASE WHEN genre = 'Drama' THEN 1 END) AS number_of_drama_movies,
    COUNT(CASE WHEN genre = 'Travel' THEN 1 END) AS number_of_travel_movies,
    COUNT(CASE WHEN genre = 'Documentary' THEN 1 END) AS number_of_documentary_movies
FROM genre_films
GROUP BY release_year
ORDER BY release_year DESC;

-- **ANALYSIS FOR TASK 1.4:**
-- JOIN with CASE: counts everything in one pass, pretty efficient
-- SUBQUERY: runs 3 separate counts per year, lot of repeated work
-- CTE: readable but similar performance to JOIN with CASE
-- Best choice: JOIN with CASE - does everything at once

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
-- What we want:
-- - Years since each actor's last movie
-- - Current year = 2026
-- - Include all actors who have film history

-- ==================================================================
-- SOLUTION 1: JOIN
-- ==================================================================
-- Task 3 V1: Actor inactivity using JOIN method
SELECT 
    a.first_name,
    a.last_name,
    MAX(f.release_year) AS last_film_year,
    (2026 - MAX(f.release_year)) AS years_inactive
FROM public.actor a
INNER JOIN public.film_actor fa ON a.actor_id = fa.actor_id
INNER JOIN public.film f ON fa.film_id = f.film_id
GROUP BY a.actor_id, a.first_name, a.last_name
ORDER BY years_inactive DESC, a.last_name, a.first_name;

-- Why we use INNER JOIN:
-- Only includes actors who have appeared in at least one film.
-- Actors with no film history are excluded.

-- ==================================================================
-- SOLUTION 2: SUBQUERY
-- ==================================================================
-- Task 3 V1: Actor inactivity using subquery method
SELECT 
    a.first_name,
    a.last_name,
    (SELECT MAX(f.release_year)
     FROM public.film f
     INNER JOIN public.film_actor fa ON f.film_id = fa.film_id
     WHERE fa.actor_id = a.actor_id
    ) AS last_film_year,
    (2026 - (SELECT MAX(f.release_year)
             FROM public.film f
             INNER JOIN public.film_actor fa ON f.film_id = fa.film_id
             WHERE fa.actor_id = a.actor_id
            )
    ) AS years_inactive
FROM public.actor a
WHERE a.actor_id IN (
    SELECT DISTINCT fa.actor_id
    FROM public.film_actor fa
)
ORDER BY years_inactive DESC, a.last_name, a.first_name;

-- ==================================================================
-- SOLUTION 3: CTE
-- ==================================================================
-- Task 3 V1: Actor inactivity using CTE method
WITH actor_last_film AS (
    SELECT 
        a.actor_id,
        a.first_name,
        a.last_name,
        MAX(f.release_year) AS last_film_year
    FROM public.actor a
    INNER JOIN public.film_actor fa ON a.actor_id = fa.actor_id
    INNER JOIN public.film f ON fa.film_id = f.film_id
    GROUP BY a.actor_id, a.first_name, a.last_name
)
SELECT 
    first_name,
    last_name,
    last_film_year,
    (2026 - last_film_year) AS years_inactive
FROM actor_last_film
ORDER BY years_inactive DESC, last_name, first_name;

-- **ANALYSIS FOR TASK 3 V1:**
-- JOIN: simple aggregation, easy to write and understand
-- SUBQUERY: calculates last film year twice per actor, unnecessary work
-- CTE: calculates it once and reuses - cleaner approach
-- Best choice: CTE - avoids repeating the same calculation twice

-- ########################################################################

-- **TASK 3 V2: Longest gap between sequential films per actor**
-- Business need: Analyze career break patterns to identify notable gaps
-- What we want:
-- - Gaps between consecutive film release years per actor
-- - Maximum gap for each actor
-- - Only include actors with 2 or more films

-- ==================================================================
-- SOLUTION 1: Self-JOIN approach
-- ==================================================================
-- Task 3 V2: Career gaps using self-join approach
-- For each actor, we join their filmography to itself to find consecutive years.
-- NOT EXISTS ensures we only compare truly adjacent years (no film in between).
SELECT 
    a.first_name,
    a.last_name,
    MAX(next_film.release_year - current_film.release_year) AS longest_gap_years
FROM public.actor a
INNER JOIN public.film_actor fa1 ON a.actor_id = fa1.actor_id
INNER JOIN public.film current_film ON fa1.film_id = current_film.film_id
INNER JOIN public.film_actor fa2 ON a.actor_id = fa2.actor_id
INNER JOIN public.film next_film ON fa2.film_id = next_film.film_id
WHERE next_film.release_year > current_film.release_year
AND NOT EXISTS (
    -- Ensure no film exists between current and next year for this actor
    SELECT 1
    FROM public.film_actor fa3
    INNER JOIN public.film between_film ON fa3.film_id = between_film.film_id
    WHERE fa3.actor_id = a.actor_id
    AND between_film.release_year > current_film.release_year
    AND between_film.release_year < next_film.release_year
)
GROUP BY a.actor_id, a.first_name, a.last_name
HAVING COUNT(DISTINCT current_film.release_year) > 1  -- At least 2 different years
ORDER BY longest_gap_years DESC, a.last_name, a.first_name;

-- Why we use INNER JOIN:
-- INNER JOIN only includes films that belong to the same actor on both sides.
-- If we used LEFT JOIN, we could get empty film pairs which would break the calculation.

-- ==================================================================
-- SOLUTION 2: SUBQUERY approach
-- ==================================================================
-- Task 3 V2: Career gaps using subquery method
-- For each actor-year pair, find the next year using a correlated MIN subquery.
SELECT 
    actor_gaps.first_name,
    actor_gaps.last_name,
    MAX(actor_gaps.gap_years) AS longest_gap_years
FROM (
    SELECT DISTINCT
        a.first_name,
        a.last_name,
        a.actor_id,
        f1.release_year,
        (SELECT MIN(f2.release_year)
         FROM public.film f2
         INNER JOIN public.film_actor fa2 ON f2.film_id = fa2.film_id
         WHERE fa2.actor_id = a.actor_id
         AND f2.release_year > f1.release_year
        ) AS next_year,
        ((SELECT MIN(f2.release_year)
          FROM public.film f2
          INNER JOIN public.film_actor fa2 ON f2.film_id = fa2.film_id
          WHERE fa2.actor_id = a.actor_id
          AND f2.release_year > f1.release_year
         ) - f1.release_year) AS gap_years
    FROM public.actor a
    INNER JOIN public.film_actor fa1 ON a.actor_id = fa1.actor_id
    INNER JOIN public.film f1 ON fa1.film_id = f1.film_id
) actor_gaps
WHERE actor_gaps.gap_years IS NOT NULL
GROUP BY actor_gaps.first_name, actor_gaps.last_name
ORDER BY longest_gap_years DESC;

-- ==================================================================
-- SOLUTION 3: CTE approach
-- ==================================================================
-- Task 3 V2: Career gaps using CTE method
WITH actor_filmography AS (
    SELECT 
        a.actor_id,
        a.first_name,
        a.last_name,
        f.release_year
    FROM public.actor a
    INNER JOIN public.film_actor fa ON a.actor_id = fa.actor_id
    INNER JOIN public.film f ON fa.film_id = f.film_id
    GROUP BY a.actor_id, a.first_name, a.last_name, f.release_year
),
career_gaps AS (
    SELECT 
        af1.actor_id,
        af1.first_name,
        af1.last_name,
        af1.release_year AS current_year,
        (SELECT MIN(af2.release_year)
         FROM actor_filmography af2
         WHERE af2.actor_id = af1.actor_id
         AND af2.release_year > af1.release_year
        ) AS next_year
    FROM actor_filmography af1
)
SELECT 
    first_name,
    last_name,
    MAX(next_year - current_year) AS longest_gap_years
FROM career_gaps
WHERE next_year IS NOT NULL
GROUP BY actor_id, first_name, last_name
ORDER BY longest_gap_years DESC, last_name, first_name;

-- **ANALYSIS FOR TASK 3 V2:**
-- Self-JOIN: correct but really slow, three join levels is a lot
-- SUBQUERY: simpler logic, finds next film year directly for each actor
-- CTE: most readable, easy to follow step by step
-- Best choice: Subquery - good balance between simple and fast

-- ########################################################################
-- END OF HOMEWORK
-- ########################################################################

-- **SUMMARY:**
-- All queries tested for PostgreSQL compatibility
-- Solutions focus on readability and ease of maintenance
-- JOIN methods generally offer the best performance
-- CTE methods provide the best code organization and readability
-- Subquery methods offer good modularity but may have performance trade-offs
-- All assumptions and business logic are documented at the top of this file
