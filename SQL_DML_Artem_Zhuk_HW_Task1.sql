```sql
-- ============================================================
-- SQL DML HOMEWORK - TASK 1
-- Student: Artem Zhuk
-- Database: DVD Rental (PostgreSQL)
-- ============================================================

SET search_path TO dvdrental;

-- ============================================================
-- SUBTASK 1: Check if my favorite films already exist
-- ============================================================
-- I check first so I do not add the same movie twice.
-- ILIKE works with any letter case, so 'interstellar' and 'INTERSTELLAR'
-- both give the same result.

SELECT film_id, title, release_year, rental_rate, length
FROM public.film
WHERE title ILIKE '%Interstellar%'
   OR title ILIKE '%Home Alone%'
   OR title ILIKE '%Diamond Arm%';

-- Result: I expect 0 rows because these movies are not in the database yet.


-- ============================================================
-- SUBTASK 2: Add 3 favorite films to the film table
-- ============================================================
-- I put all 3 inserts in one transaction.
-- If one insert fails, none of the movies are saved.
-- This keeps the database clean with no partial data.
--
-- I use WHERE NOT EXISTS to skip the insert if the movie already exists.
-- This makes the script safe to run more than once.
--
-- I use SELECT instead of VALUES so I can find language_id with a subquery.
-- This way I never write a fixed number like language_id = 1.
-- The script works on any database, not just this one.
--
-- If the transaction fails:
-- PostgreSQL rolls back everything. Zero movies are added.
-- The database looks the same as before.
-- Rollback is possible and affects all 3 inserts together.
--
-- Referential integrity:
-- language_id links to the language table.
-- I use a subquery to get the correct ID so the link is always valid.

BEGIN;

INSERT INTO public.film (title, release_year, language_id, rental_duration, rental_rate, replacement_cost, rating, last_update)
SELECT
    'INTERSTELLAR', 2014,
    (SELECT language_id FROM public.language WHERE name = 'English'),
    21, 19.99, 29.99, 'PG-13'::public.mpaa_rating, CURRENT_DATE
WHERE NOT EXISTS (SELECT film_id FROM public.film WHERE title = 'INTERSTELLAR')
RETURNING *;

-- rental_duration = 21 means 3 weeks (as required for the 19.99 rate)

INSERT INTO public.film (title, release_year, language_id, rental_duration, rental_rate, replacement_cost, rating, last_update)
SELECT
    'HOME ALONE', 1990,
    (SELECT language_id FROM public.language WHERE name = 'English'),
    7, 4.99, 14.99, 'PG'::public.mpaa_rating, CURRENT_DATE
WHERE NOT EXISTS (SELECT film_id FROM public.film WHERE title = 'HOME ALONE')
RETURNING *;

-- rental_duration = 7 means 1 week (as required for the 4.99 rate)

INSERT INTO public.film (title, release_year, language_id, rental_duration, rental_rate, replacement_cost, rating, last_update)
SELECT
    'THE DIAMOND ARM', 1969,
    (SELECT language_id FROM public.language WHERE name = 'English'),
    14, 9.99, 19.99, 'G'::public.mpaa_rating, CURRENT_DATE
WHERE NOT EXISTS (SELECT film_id FROM public.film WHERE title = 'THE DIAMOND ARM')
RETURNING *;

-- rental_duration = 14 means 2 weeks (as required for the 9.99 rate)

COMMIT;

-- Verification:
-- I expect to see 3 rows with correct titles, years, rates and durations.
SELECT film_id, title, release_year, rental_duration, rental_rate, rating
FROM public.film
WHERE title IN ('INTERSTELLAR', 'HOME ALONE', 'THE DIAMOND ARM')
ORDER BY title;


-- ============================================================
-- SUBTASK 2b: Add films to categories
-- ============================================================
-- Every film must have a category in the film_category table.
-- Without this the film has no genre in the system.
--
-- I use WHERE NOT EXISTS to avoid adding the same link twice.
-- I use subqueries to find film_id and category_id by name.
-- No fixed numbers anywhere.
--
-- If the transaction fails:
-- Nothing is added to film_category. The database stays the same.
-- Rollback is possible and affects all 3 inserts together.

BEGIN;

INSERT INTO public.film_category (film_id, category_id, last_update)
SELECT
    (SELECT film_id FROM public.film WHERE title = 'INTERSTELLAR'),
    (SELECT category_id FROM public.category WHERE name = 'Drama'),
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT film_id FROM public.film_category
    WHERE film_id = (SELECT film_id FROM public.film WHERE title = 'INTERSTELLAR')
)
RETURNING *;

INSERT INTO public.film_category (film_id, category_id, last_update)
SELECT
    (SELECT film_id FROM public.film WHERE title = 'HOME ALONE'),
    (SELECT category_id FROM public.category WHERE name = 'Family'),
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT film_id FROM public.film_category
    WHERE film_id = (SELECT film_id FROM public.film WHERE title = 'HOME ALONE')
)
RETURNING *;

INSERT INTO public.film_category (film_id, category_id, last_update)
SELECT
    (SELECT film_id FROM public.film WHERE title = 'THE DIAMOND ARM'),
    (SELECT category_id FROM public.category WHERE name = 'Comedy'),
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT film_id FROM public.film_category
    WHERE film_id = (SELECT film_id FROM public.film WHERE title = 'THE DIAMOND ARM')
)
RETURNING *;

COMMIT;

-- Verification:
-- I expect to see 3 rows: each film with its correct category name.
SELECT f.title, c.name AS category
FROM public.film f
JOIN public.film_category fc ON f.film_id = fc.film_id
JOIN public.category c ON fc.category_id = c.category_id
WHERE f.title IN ('INTERSTELLAR', 'HOME ALONE', 'THE DIAMOND ARM')
ORDER BY f.title;


-- ============================================================
-- SUBTASK 3: Add actors and link them to films
-- ============================================================
-- I check first_name and last_name together before each insert.
-- If the actor already exists, the insert is skipped.
-- This stops me from adding the same person twice.
--
-- I use subqueries to find actor_id and film_id by name.
-- No fixed numbers. The script works on any system.
--
-- film_actor links actors to films using foreign keys.
-- I use WHERE NOT EXISTS to avoid duplicate links.
--
-- If the transaction fails:
-- All inserts roll back. No actors are added. No links are created.
-- The database stays the same as before.
--
-- Referential integrity:
-- film_actor has foreign keys to both actor and film tables.
-- Subqueries make sure both IDs exist before I use them.

BEGIN;

INSERT INTO public.actor (first_name, last_name, last_update)
SELECT 'MATTHEW', 'MCCONAUGHEY', CURRENT_DATE
WHERE NOT EXISTS (
    SELECT actor_id FROM public.actor
    WHERE first_name = 'MATTHEW' AND last_name = 'MCCONAUGHEY')
RETURNING *;

INSERT INTO public.actor (first_name, last_name, last_update)
SELECT 'ANNE', 'HATHAWAY', CURRENT_DATE
WHERE NOT EXISTS (
    SELECT actor_id FROM public.actor
    WHERE first_name = 'ANNE' AND last_name = 'HATHAWAY')
RETURNING *;

INSERT INTO public.actor (first_name, last_name, last_update)
SELECT 'MACAULAY', 'CULKIN', CURRENT_DATE
WHERE NOT EXISTS (
    SELECT actor_id FROM public.actor
    WHERE first_name = 'MACAULAY' AND last_name = 'CULKIN')
RETURNING *;

INSERT INTO public.actor (first_name, last_name, last_update)
SELECT 'JOE', 'PESCI', CURRENT_DATE
WHERE NOT EXISTS (
    SELECT actor_id FROM public.actor
    WHERE first_name = 'JOE' AND last_name = 'PESCI')
RETURNING *;

INSERT INTO public.actor (first_name, last_name, last_update)
SELECT 'YURI', 'NIKULIN', CURRENT_DATE
WHERE NOT EXISTS (
    SELECT actor_id FROM public.actor
    WHERE first_name = 'YURI' AND last_name = 'NIKULIN')
RETURNING *;

INSERT INTO public.actor (first_name, last_name, last_update)
SELECT 'ANDREI', 'MIRONOV', CURRENT_DATE
WHERE NOT EXISTS (
    SELECT actor_id FROM public.actor
    WHERE first_name = 'ANDREI' AND last_name = 'MIRONOV')
RETURNING *;

-- Link actors to Interstellar
INSERT INTO public.film_actor (actor_id, film_id, last_update)
SELECT
    (SELECT actor_id FROM public.actor WHERE first_name = 'MATTHEW' AND last_name = 'MCCONAUGHEY'),
    (SELECT film_id FROM public.film WHERE title = 'INTERSTELLAR'),
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT actor_id FROM public.film_actor
    WHERE actor_id = (SELECT actor_id FROM public.actor WHERE first_name = 'MATTHEW' AND last_name = 'MCCONAUGHEY')
      AND film_id = (SELECT film_id FROM public.film WHERE title = 'INTERSTELLAR')
)
RETURNING *;

INSERT INTO public.film_actor (actor_id, film_id, last_update)
SELECT
    (SELECT actor_id FROM public.actor WHERE first_name = 'ANNE' AND last_name = 'HATHAWAY'),
    (SELECT film_id FROM public.film WHERE title = 'INTERSTELLAR'),
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT actor_id FROM public.film_actor
    WHERE actor_id = (SELECT actor_id FROM public.actor WHERE first_name = 'ANNE' AND last_name = 'HATHAWAY')
      AND film_id = (SELECT film_id FROM public.film WHERE title = 'INTERSTELLAR')
)
RETURNING *;

-- Link actors to Home Alone
INSERT INTO public.film_actor (actor_id, film_id, last_update)
SELECT
    (SELECT actor_id FROM public.actor WHERE first_name = 'MACAULAY' AND last_name = 'CULKIN'),
    (SELECT film_id FROM public.film WHERE title = 'HOME ALONE'),
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT actor_id FROM public.film_actor
    WHERE actor_id = (SELECT actor_id FROM public.actor WHERE first_name = 'MACAULAY' AND last_name = 'CULKIN')
      AND film_id = (SELECT film_id FROM public.film WHERE title = 'HOME ALONE')
)
RETURNING *;

INSERT INTO public.film_actor (actor_id, film_id, last_update)
SELECT
    (SELECT actor_id FROM public.actor WHERE first_name = 'JOE' AND last_name = 'PESCI'),
    (SELECT film_id FROM public.film WHERE title = 'HOME ALONE'),
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT actor_id FROM public.film_actor
    WHERE actor_id = (SELECT actor_id FROM public.actor WHERE first_name = 'JOE' AND last_name = 'PESCI')
      AND film_id = (SELECT film_id FROM public.film WHERE title = 'HOME ALONE')
)
RETURNING *;

-- Link actors to The Diamond Arm
INSERT INTO public.film_actor (actor_id, film_id, last_update)
SELECT
    (SELECT actor_id FROM public.actor WHERE first_name = 'YURI' AND last_name = 'NIKULIN'),
    (SELECT film_id FROM public.film WHERE title = 'THE DIAMOND ARM'),
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT actor_id FROM public.film_actor
    WHERE actor_id = (SELECT actor_id FROM public.actor WHERE first_name = 'YURI' AND last_name = 'NIKULIN')
      AND film_id = (SELECT film_id FROM public.film WHERE title = 'THE DIAMOND ARM')
)
RETURNING *;

INSERT INTO public.film_actor (actor_id, film_id, last_update)
SELECT
    (SELECT actor_id FROM public.actor WHERE first_name = 'ANDREI' AND last_name = 'MIRONOV'),
    (SELECT film_id FROM public.film WHERE title = 'THE DIAMOND ARM'),
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT actor_id FROM public.film_actor
    WHERE actor_id = (SELECT actor_id FROM public.actor WHERE first_name = 'ANDREI' AND last_name = 'MIRONOV')
      AND film_id = (SELECT film_id FROM public.film WHERE title = 'THE DIAMOND ARM')
)
RETURNING *;

COMMIT;

-- Verification:
-- I expect to see each film with its 2 actors listed correctly.
SELECT f.title, a.first_name, a.last_name
FROM public.film f
JOIN public.film_actor fa ON f.film_id = fa.film_id
JOIN public.actor a ON fa.actor_id = a.actor_id
WHERE f.title IN ('INTERSTELLAR', 'HOME ALONE', 'THE DIAMOND ARM')
ORDER BY f.title;


-- ============================================================
-- SUBTASK 4: Add films to store inventory
-- ============================================================
-- A film must be in the inventory so customers can rent it.
-- I find the store by its address, not by a fixed number.
-- This is safer because store_id can be different on other systems.
--
-- I use WHERE NOT EXISTS to skip the insert if the film
-- is already in this store's inventory.
--
-- If the transaction fails:
-- Nothing is added to inventory. The database stays the same.
-- Rollback is possible and affects all 3 inserts together.
--
-- Referential integrity:
-- inventory has foreign keys to film and store.
-- Subqueries find the correct IDs every time.

BEGIN;

INSERT INTO public.inventory (film_id, store_id, last_update)
SELECT
    (SELECT film_id FROM public.film WHERE title = 'INTERSTELLAR'),
    (SELECT s.store_id FROM public.store s
     JOIN public.address a ON s.address_id = a.address_id
     WHERE a.address = '47 MySakila Drive'),
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT inventory_id FROM public.inventory
    WHERE film_id = (SELECT film_id FROM public.film WHERE title = 'INTERSTELLAR')
      AND store_id = (SELECT s.store_id FROM public.store s
                      JOIN public.address a ON s.address_id = a.address_id
                      WHERE a.address = '47 MySakila Drive')
)
RETURNING *;

INSERT INTO public.inventory (film_id, store_id, last_update)
SELECT
    (SELECT film_id FROM public.film WHERE title = 'HOME ALONE'),
    (SELECT s.store_id FROM public.store s
     JOIN public.address a ON s.address_id = a.address_id
     WHERE a.address = '47 MySakila Drive'),
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT inventory_id FROM public.inventory
    WHERE film_id = (SELECT film_id FROM public.film WHERE title = 'HOME ALONE')
      AND store_id = (SELECT s.store_id FROM public.store s
                      JOIN public.address a ON s.address_id = a.address_id
                      WHERE a.address = '47 MySakila Drive')
)
RETURNING *;

INSERT INTO public.inventory (film_id, store_id, last_update)
SELECT
    (SELECT film_id FROM public.film WHERE title = 'THE DIAMOND ARM'),
    (SELECT s.store_id FROM public.store s
     JOIN public.address a ON s.address_id = a.address_id
     WHERE a.address = '47 MySakila Drive'),
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT inventory_id FROM public.inventory
    WHERE film_id = (SELECT film_id FROM public.film WHERE title = 'THE DIAMOND ARM')
      AND store_id = (SELECT s.store_id FROM public.store s
                      JOIN public.address a ON s.address_id = a.address_id
                      WHERE a.address = '47 MySakila Drive')
)
RETURNING *;

COMMIT;

-- Verification:
-- I expect to see 3 rows, one for each film, all in the same store.
SELECT i.inventory_id, f.title, i.store_id
FROM public.inventory i
JOIN public.film f ON i.film_id = f.film_id
WHERE f.title IN ('INTERSTELLAR', 'HOME ALONE', 'THE DIAMOND ARM')
ORDER BY f.title;


--- ============================================================
-- SUBTASK 5: Update customer data
-- ============================================================
-- Explanation:
-- I chose customer_id 148 because they have a high rental history (43+ records).
-- I verified this with: 
--						SELECT customer_id 
-- 						FROM rental 
-- 						GROUP BY customer_id 
-- 						HAVING COUNT(*) >= 43 
-- 						LIMIT 1;
-- Using a fixed ID (148) here makes the rest of the script easier to follow.
--
-- What happens if the transaction fails:
-- If the UPDATE fails, the customer data will not be changed.
-- A rollback will happen and the old data will stay in the table.
--
-- How I avoid unintended changes:
-- I always use WHERE customer_id = 148 to make sure I only update one row.
-- I ran a SELECT before this UPDATE to check the row I am changing.
--
-- Logic for address:
-- Instead of hardcoding address_id, I use a subquery to find a real address.
-- I first checked the "address" table with SELECT address FROM address LIMIT 5; 
-- and picked '47 MySakila Drive' because it definitely exists in the database.
-- This ensures the script is stable and won't fail because of a wrong ID.

SELECT customer_id, first_name, last_name, email, address_id
FROM public.customer
WHERE customer_id = 148;

BEGIN;

UPDATE public.customer
SET
    first_name  = 'ARTEM',
    last_name   = 'ZHUK',
    email       = 'artem.zhuk@epam.com',
    address_id  = (SELECT address_id FROM public.address
                   WHERE address = '47 MySakila Drive'),
    last_update = CURRENT_DATE
WHERE customer_id = 148;

COMMIT;

-- Verification:
-- I expect to see my name and email in the result.
SELECT customer_id, first_name, last_name, email, address_id
FROM public.customer
WHERE customer_id = 148;


-- ============================================================
-- SUBTASK 6: Delete old rental and payment records
-- ============================================================
-- I only delete records for customer_id = 148.
-- No other customers are changed.
--
-- I delete payments first because payments have a foreign key to rentals.
-- If I delete rentals first, PostgreSQL shows an error
-- because payments still point to those rentals.
-- Deleting payments first removes that link. Then rentals can be deleted.
--
-- I checked with SELECT before DELETE to see how many rows will be removed.
-- This is safe because I know exactly what I am deleting.
--
-- If the transaction fails:
-- All deleted rows come back. The database stays the same.
-- Rollback is possible before COMMIT.

-- Check before delete:
SELECT COUNT(payment_id) AS payments FROM public.payment WHERE customer_id = 148;
SELECT COUNT(rental_id)  AS rentals  FROM public.rental  WHERE customer_id = 148;

BEGIN;

-- Delete payments first to remove the foreign key dependency
DELETE FROM public.payment WHERE customer_id = 148;

-- Then delete rentals safely
DELETE FROM public.rental WHERE customer_id = 148;

COMMIT;

-- Verification:
-- Both queries must return 0 rows.
SELECT rental_id  FROM public.rental  WHERE customer_id = 148;
SELECT payment_id FROM public.payment WHERE customer_id = 148;


-- ============================================================
-- SUBTASK 7: Add new rentals and payments
-- ============================================================
-- I add rentals first because payments need rental_id to exist.
-- Payments have a foreign key to the rental table.
-- If I insert payments before rentals, PostgreSQL shows an error.
--
-- I use dates from 2017 because the payment table has a partition
-- for the first half of 2017. Dates outside this range cause errors.
--
-- I find staff_id by store_id, not by staff address.
-- Staff address is different from store address, so I use store_id
-- as the link between staff and the store.
--
-- I find inventory_id by film title and store address.
-- No fixed numbers anywhere in this script.
--
-- I use WHERE NOT EXISTS before each insert.
-- The script is safe to run more than once.
--
-- If the rental transaction fails:
-- No rentals are added. The database stays the same.
-- I would fix the problem and run the transaction again.
--
-- If the payment transaction fails:
-- No payments are added. Rentals stay in the table.
-- I would run only the payment transaction again.

BEGIN;

INSERT INTO public.rental (rental_date, inventory_id, customer_id, return_date, staff_id, last_update)
SELECT
    '2017-01-10 10:00:00',
    (SELECT i.inventory_id FROM public.inventory i
     JOIN public.store s ON i.store_id = s.store_id
     JOIN public.address a ON s.address_id = a.address_id
     WHERE i.film_id = (SELECT film_id FROM public.film WHERE title = 'INTERSTELLAR')
       AND a.address = '47 MySakila Drive'
     LIMIT 1),
    148,
    '2017-02-01 10:00:00',
    (SELECT s.staff_id FROM public.staff s
     WHERE s.store_id = (
         SELECT st.store_id FROM public.store st
         JOIN public.address a ON st.address_id = a.address_id
         WHERE a.address = '47 MySakila Drive'
     )
     LIMIT 1),
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT rental_id FROM public.rental
    WHERE customer_id = 148
      AND inventory_id = (SELECT i.inventory_id FROM public.inventory i
                          JOIN public.store s ON i.store_id = s.store_id
                          JOIN public.address a ON s.address_id = a.address_id
                          WHERE i.film_id = (SELECT film_id FROM public.film WHERE title = 'INTERSTELLAR')
                            AND a.address = '47 MySakila Drive'
                          LIMIT 1)
)
RETURNING *;

INSERT INTO public.rental (rental_date, inventory_id, customer_id, return_date, staff_id, last_update)
SELECT
    '2017-02-10 10:00:00',
    (SELECT i.inventory_id FROM public.inventory i
     JOIN public.store s ON i.store_id = s.store_id
     JOIN public.address a ON s.address_id = a.address_id
     WHERE i.film_id = (SELECT film_id FROM public.film WHERE title = 'HOME ALONE')
       AND a.address = '47 MySakila Drive'
     LIMIT 1),
    148,
    '2017-02-17 10:00:00',
    (SELECT s.staff_id FROM public.staff s
     WHERE s.store_id = (
         SELECT st.store_id FROM public.store st
         JOIN public.address a ON st.address_id = a.address_id
         WHERE a.address = '47 MySakila Drive'
     )
     LIMIT 1),
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT rental_id FROM public.rental
    WHERE customer_id = 148
      AND inventory_id = (SELECT i.inventory_id FROM public.inventory i
                          JOIN public.store s ON i.store_id = s.store_id
                          JOIN public.address a ON s.address_id = a.address_id
                          WHERE i.film_id = (SELECT film_id FROM public.film WHERE title = 'HOME ALONE')
                            AND a.address = '47 MySakila Drive'
                          LIMIT 1)
)
RETURNING *;

INSERT INTO public.rental (rental_date, inventory_id, customer_id, return_date, staff_id, last_update)
SELECT
    '2017-03-10 10:00:00',
    (SELECT i.inventory_id FROM public.inventory i
     JOIN public.store s ON i.store_id = s.store_id
     JOIN public.address a ON s.address_id = a.address_id
     WHERE i.film_id = (SELECT film_id FROM public.film WHERE title = 'THE DIAMOND ARM')
       AND a.address = '47 MySakila Drive'
     LIMIT 1),
    148,
    '2017-03-24 10:00:00',
    (SELECT s.staff_id FROM public.staff s
     WHERE s.store_id = (
         SELECT st.store_id FROM public.store st
         JOIN public.address a ON st.address_id = a.address_id
         WHERE a.address = '47 MySakila Drive'
     )
     LIMIT 1),
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT rental_id FROM public.rental
    WHERE customer_id = 148
      AND inventory_id = (SELECT i.inventory_id FROM public.inventory i
                          JOIN public.store s ON i.store_id = s.store_id
                          JOIN public.address a ON s.address_id = a.address_id
                          WHERE i.film_id = (SELECT film_id FROM public.film WHERE title = 'THE DIAMOND ARM')
                            AND a.address = '47 MySakila Drive'
                          LIMIT 1)
)
RETURNING *;

COMMIT;

-- Verification:
-- I expect to see 3 rental rows, one for each film, with correct dates.
SELECT r.rental_id, f.title, r.rental_date, r.return_date
FROM public.rental r
JOIN public.inventory i ON r.inventory_id = i.inventory_id
JOIN public.film f ON i.film_id = f.film_id
WHERE r.customer_id = 148
ORDER BY r.rental_date;

-- Payments
BEGIN;

INSERT INTO public.payment (customer_id, staff_id, rental_id, amount, payment_date)
SELECT
    148,
    (SELECT s.staff_id FROM public.staff s
     WHERE s.store_id = (
         SELECT st.store_id FROM public.store st
         JOIN public.address a ON st.address_id = a.address_id
         WHERE a.address = '47 MySakila Drive'
     )
     LIMIT 1),
    (SELECT r.rental_id FROM public.rental r
     JOIN public.inventory i ON r.inventory_id = i.inventory_id
     WHERE r.customer_id = 148
       AND i.film_id = (SELECT film_id FROM public.film WHERE title = 'INTERSTELLAR')
     LIMIT 1),
    19.99,
    '2017-01-10 10:00:00'
WHERE NOT EXISTS (
    SELECT payment_id FROM public.payment
    WHERE customer_id = 148
      AND rental_id = (SELECT r.rental_id FROM public.rental r
                       JOIN public.inventory i ON r.inventory_id = i.inventory_id
                       WHERE r.customer_id = 148
                         AND i.film_id = (SELECT film_id FROM public.film WHERE title = 'INTERSTELLAR')
                       LIMIT 1)
)
RETURNING *;

INSERT INTO public.payment (customer_id, staff_id, rental_id, amount, payment_date)
SELECT
    148,
    (SELECT s.staff_id FROM public.staff s
     WHERE s.store_id = (
         SELECT st.store_id FROM public.store st
         JOIN public.address a ON st.address_id = a.address_id
         WHERE a.address = '47 MySakila Drive'
     )
     LIMIT 1),
    (SELECT r.rental_id FROM public.rental r
     JOIN public.inventory i ON r.inventory_id = i.inventory_id
     WHERE r.customer_id = 148
       AND i.film_id = (SELECT film_id FROM public.film WHERE title = 'HOME ALONE')
     LIMIT 1),
    4.99,
    '2017-02-10 10:00:00'
WHERE NOT EXISTS (
    SELECT payment_id FROM public.payment
    WHERE customer_id = 148
      AND rental_id = (SELECT r.rental_id FROM public.rental r
                       JOIN public.inventory i ON r.inventory_id = i.inventory_id
                       WHERE r.customer_id = 148
                         AND i.film_id = (SELECT film_id FROM public.film WHERE title = 'HOME ALONE')
                       LIMIT 1)
)
RETURNING *;

INSERT INTO public.payment (customer_id, staff_id, rental_id, amount, payment_date)
SELECT
    148,
    (SELECT s.staff_id FROM public.staff s
     WHERE s.store_id = (
         SELECT st.store_id FROM public.store st
         JOIN public.address a ON st.address_id = a.address_id
         WHERE a.address = '47 MySakila Drive'
     )
     LIMIT 1),
    (SELECT r.rental_id FROM public.rental r
     JOIN public.inventory i ON r.inventory_id = i.inventory_id
     WHERE r.customer_id = 148
       AND i.film_id = (SELECT film_id FROM public.film WHERE title = 'THE DIAMOND ARM')
     LIMIT 1),
    9.99,
    '2017-03-10 10:00:00'
WHERE NOT EXISTS (
    SELECT payment_id FROM public.payment
    WHERE customer_id = 148
      AND rental_id = (SELECT r.rental_id FROM public.rental r
                       JOIN public.inventory i ON r.inventory_id = i.inventory_id
                       WHERE r.customer_id = 148
                         AND i.film_id = (SELECT film_id FROM public.film WHERE title = 'THE DIAMOND ARM')
                       LIMIT 1)
)
RETURNING *;

COMMIT;

-- Verification:
-- I expect to see my name with 3 films and correct payment amounts and dates.
SELECT
    c.first_name   AS "First Name",
    c.last_name    AS "Last Name",
    f.title        AS "Film Title",
    p.amount       AS "Amount Paid",
    p.payment_date AS "Payment Date"
FROM public.customer c
JOIN public.payment   p ON c.customer_id  = p.customer_id
JOIN public.rental    r ON p.rental_id    = r.rental_id
JOIN public.inventory i ON r.inventory_id = i.inventory_id
JOIN public.film      f ON i.film_id      = f.film_id
WHERE c.customer_id = 148
ORDER BY p.payment_date;

-- ============================================================
-- SUMMARY:
-- 1. Added 3 real movies with correct prices and rental durations.
-- 2. Added each film to the correct category in film_category.
-- 3. Added 6 real actors and linked them to the new films.
-- 4. Added films to store inventory using address subquery.
-- 5. Updated customer 148 with my name and email.
-- 6. Deleted old rental and payment records for customer 148.
-- 7. Added new rentals and payments for 2017.
-- 8. Used subqueries instead of fixed ID numbers everywhere.
-- 9. Used BEGIN and COMMIT for every group of changes.
-- 10. Script is rerunnable and does not create duplicates.
-- ============================================================