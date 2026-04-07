-- ============================================================
-- SQL DML HOMEWORK - TASK 1
-- Student: Artem Zhuk
-- Database: DVD Rental (PostgreSQL)
-- ============================================================

SET search_path TO dvdrental;

-- ============================================================
-- SUBTASK 1: Check if my favorite films already exist
-- ============================================================
-- UPPER() + LIKE '%...%' makes the check case-insensitive.
-- % on both sides catches any casing variation in the database.

SELECT film_id, title, release_year, rental_rate, length
FROM public.film
WHERE UPPER(title) LIKE '%INTERSTELLAR%'
   OR UPPER(title) LIKE '%HOME ALONE%'
   OR UPPER(title) LIKE '%THE DIAMOND ARM%';

-- Expected: 0 rows. These films are not in the default dvdrental database.


-- ============================================================
-- SUBTASK 2: Add 3 favorite films to the film table
-- ============================================================
-- All 3 inserts are in one transaction. If one fails, all roll back.
-- No partial data is saved. Rollback is possible before COMMIT.
--
-- INSERT INTO ... SELECT is used instead of INSERT INTO ... VALUES
-- because it lets me use subqueries inside. That way language_id is
-- found dynamically and no IDs are hardcoded anywhere.
--
-- WHERE NOT EXISTS with UPPER() LIKE prevents duplicates.
-- Script is safe to run more than once.
--
-- Referential integrity:
-- language_id comes from a subquery so it is always a valid FK value.

BEGIN;

INSERT INTO public.film (title, release_year, language_id, rental_duration, rental_rate, replacement_cost, rating, last_update)
SELECT 'INTERSTELLAR', 2014,
       (SELECT language_id FROM public.language WHERE UPPER(name) LIKE '%ENGLISH%' LIMIT 1),
       21, 19.99, 29.99, 'PG-13'::public.mpaa_rating, CURRENT_DATE
WHERE NOT EXISTS (SELECT 1 FROM public.film WHERE UPPER(title) LIKE '%INTERSTELLAR%')
RETURNING *;

-- rental_duration = 21 days = 3 weeks (matches rental_rate 19.99 per task)

INSERT INTO public.film (title, release_year, language_id, rental_duration, rental_rate, replacement_cost, rating, last_update)
SELECT 'HOME ALONE', 1990,
       (SELECT language_id FROM public.language WHERE UPPER(name) LIKE '%ENGLISH%' LIMIT 1),
       7, 4.99, 14.99, 'PG'::public.mpaa_rating, CURRENT_DATE
WHERE NOT EXISTS (SELECT 1 FROM public.film WHERE UPPER(title) LIKE '%HOME ALONE%')
RETURNING *;

-- rental_duration = 7 days = 1 week (matches rental_rate 4.99 per task)

INSERT INTO public.film (title, release_year, language_id, rental_duration, rental_rate, replacement_cost, rating, last_update)
SELECT 'THE DIAMOND ARM', 1969,
       (SELECT language_id FROM public.language WHERE UPPER(name) LIKE '%ENGLISH%' LIMIT 1),
       14, 9.99, 19.99, 'G'::public.mpaa_rating, CURRENT_DATE
WHERE NOT EXISTS (SELECT 1 FROM public.film WHERE UPPER(title) LIKE '%THE DIAMOND ARM%')
RETURNING *;

-- rental_duration = 14 days = 2 weeks (matches rental_rate 9.99 per task)

COMMIT;

-- Verification: expect 3 rows with correct titles, years, rates, durations
SELECT film_id, title, release_year, rental_duration, rental_rate, rating
FROM public.film
WHERE UPPER(title) LIKE '%INTERSTELLAR%'
   OR UPPER(title) LIKE '%HOME ALONE%'
   OR UPPER(title) LIKE '%THE DIAMOND ARM%'
ORDER BY title;


-- ============================================================
-- SUBTASK 2b: Add films to categories
-- ============================================================
-- Every film needs a category in film_category.
-- Without this link the film has no genre in the system.
--
-- film_id and category_id are found by name using UPPER() LIKE.
-- WHERE NOT EXISTS prevents inserting the same link twice.
--
-- Separate transaction: if this fails, the films are still in the film table.
-- I can fix the problem and rerun only this block.

BEGIN;

INSERT INTO public.film_category (film_id, category_id, last_update)
SELECT
    (SELECT film_id FROM public.film WHERE UPPER(title) LIKE '%INTERSTELLAR%' LIMIT 1),
    (SELECT category_id FROM public.category WHERE UPPER(name) LIKE '%SCI%' LIMIT 1),
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT 1 FROM public.film_category
    WHERE film_id = (SELECT film_id FROM public.film WHERE UPPER(title) LIKE '%INTERSTELLAR%' LIMIT 1)
)
RETURNING *;

INSERT INTO public.film_category (film_id, category_id, last_update)
SELECT
    (SELECT film_id FROM public.film WHERE UPPER(title) LIKE '%HOME ALONE%' LIMIT 1),
    (SELECT category_id FROM public.category WHERE UPPER(name) LIKE '%FAMILY%' LIMIT 1),
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT 1 FROM public.film_category
    WHERE film_id = (SELECT film_id FROM public.film WHERE UPPER(title) LIKE '%HOME ALONE%' LIMIT 1)
)
RETURNING *;

INSERT INTO public.film_category (film_id, category_id, last_update)
SELECT
    (SELECT film_id FROM public.film WHERE UPPER(title) LIKE '%THE DIAMOND ARM%' LIMIT 1),
    (SELECT category_id FROM public.category WHERE UPPER(name) LIKE '%COMEDY%' LIMIT 1),
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT 1 FROM public.film_category
    WHERE film_id = (SELECT film_id FROM public.film WHERE UPPER(title) LIKE '%THE DIAMOND ARM%' LIMIT 1)
)
RETURNING *;

COMMIT;

-- Verification: expect each film with its correct category
SELECT f.title, c.name AS category
FROM public.film f
JOIN public.film_category fc ON f.film_id = fc.film_id
JOIN public.category c ON fc.category_id = c.category_id
WHERE UPPER(f.title) LIKE '%INTERSTELLAR%'
   OR UPPER(f.title) LIKE '%HOME ALONE%'
   OR UPPER(f.title) LIKE '%THE DIAMOND ARM%'
ORDER BY f.title;


-- ============================================================
-- SUBTASK 3: Add actors and link them to films
-- ============================================================
-- I check first_name + last_name together with UPPER() LIKE.
-- If the actor already exists the insert is skipped.
-- This prevents adding the same person twice.
--
-- film_actor links actors to films via FK to both tables.
-- Both actor_id and film_id come from subqueries, no hardcoded IDs.
-- WHERE NOT EXISTS prevents duplicate links as well.
--
-- If the transaction fails:
-- All inserts roll back. No actors added, no links created.

BEGIN;

INSERT INTO public.actor (first_name, last_name, last_update)
SELECT 'MATTHEW', 'MCCONAUGHEY', CURRENT_DATE
WHERE NOT EXISTS (
    SELECT 1 FROM public.actor
    WHERE UPPER(first_name) = 'MATTHEW' AND UPPER(last_name) = 'MCCONAUGHEY')
RETURNING *;

INSERT INTO public.actor (first_name, last_name, last_update)
SELECT 'ANNE', 'HATHAWAY', CURRENT_DATE
WHERE NOT EXISTS (
    SELECT 1 FROM public.actor
    WHERE UPPER(first_name) = 'ANNE' AND UPPER(last_name) = 'HATHAWAY')
RETURNING *;

INSERT INTO public.actor (first_name, last_name, last_update)
SELECT 'MACAULAY', 'CULKIN', CURRENT_DATE
WHERE NOT EXISTS (
    SELECT 1 FROM public.actor
    WHERE UPPER(first_name) = 'MACAULAY' AND UPPER(last_name) = 'CULKIN')
RETURNING *;

INSERT INTO public.actor (first_name, last_name, last_update)
SELECT 'JOE', 'PESCI', CURRENT_DATE
WHERE NOT EXISTS (
    SELECT 1 FROM public.actor
    WHERE UPPER(first_name) = 'JOE' AND UPPER(last_name) = 'PESCI')
RETURNING *;

INSERT INTO public.actor (first_name, last_name, last_update)
SELECT 'YURI', 'NIKULIN', CURRENT_DATE
WHERE NOT EXISTS (
    SELECT 1 FROM public.actor
    WHERE UPPER(first_name) = 'YURI' AND UPPER(last_name) = 'NIKULIN')
RETURNING *;

INSERT INTO public.actor (first_name, last_name, last_update)
SELECT 'ANDREI', 'MIRONOV', CURRENT_DATE
WHERE NOT EXISTS (
    SELECT 1 FROM public.actor
    WHERE UPPER(first_name) = 'ANDREI' AND UPPER(last_name) = 'MIRONOV')
RETURNING *;

-- Link actors to Interstellar
INSERT INTO public.film_actor (actor_id, film_id, last_update)
SELECT
    (SELECT actor_id FROM public.actor WHERE UPPER(first_name) = 'MATTHEW' AND UPPER(last_name) = 'MCCONAUGHEY' LIMIT 1),
    (SELECT film_id FROM public.film WHERE UPPER(title) LIKE '%INTERSTELLAR%' LIMIT 1),
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT 1 FROM public.film_actor
    WHERE actor_id = (SELECT actor_id FROM public.actor WHERE UPPER(first_name) = 'MATTHEW' AND UPPER(last_name) = 'MCCONAUGHEY' LIMIT 1)
      AND film_id  = (SELECT film_id  FROM public.film  WHERE UPPER(title) LIKE '%INTERSTELLAR%' LIMIT 1)
)
RETURNING *;

INSERT INTO public.film_actor (actor_id, film_id, last_update)
SELECT
    (SELECT actor_id FROM public.actor WHERE UPPER(first_name) = 'ANNE' AND UPPER(last_name) = 'HATHAWAY' LIMIT 1),
    (SELECT film_id FROM public.film WHERE UPPER(title) LIKE '%INTERSTELLAR%' LIMIT 1),
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT 1 FROM public.film_actor
    WHERE actor_id = (SELECT actor_id FROM public.actor WHERE UPPER(first_name) = 'ANNE' AND UPPER(last_name) = 'HATHAWAY' LIMIT 1)
      AND film_id  = (SELECT film_id  FROM public.film  WHERE UPPER(title) LIKE '%INTERSTELLAR%' LIMIT 1)
)
RETURNING *;

-- Link actors to Home Alone
INSERT INTO public.film_actor (actor_id, film_id, last_update)
SELECT
    (SELECT actor_id FROM public.actor WHERE UPPER(first_name) = 'MACAULAY' AND UPPER(last_name) = 'CULKIN' LIMIT 1),
    (SELECT film_id FROM public.film WHERE UPPER(title) LIKE '%HOME ALONE%' LIMIT 1),
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT 1 FROM public.film_actor
    WHERE actor_id = (SELECT actor_id FROM public.actor WHERE UPPER(first_name) = 'MACAULAY' AND UPPER(last_name) = 'CULKIN' LIMIT 1)
      AND film_id  = (SELECT film_id  FROM public.film  WHERE UPPER(title) LIKE '%HOME ALONE%' LIMIT 1)
)
RETURNING *;

INSERT INTO public.film_actor (actor_id, film_id, last_update)
SELECT
    (SELECT actor_id FROM public.actor WHERE UPPER(first_name) = 'JOE' AND UPPER(last_name) = 'PESCI' LIMIT 1),
    (SELECT film_id FROM public.film WHERE UPPER(title) LIKE '%HOME ALONE%' LIMIT 1),
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT 1 FROM public.film_actor
    WHERE actor_id = (SELECT actor_id FROM public.actor WHERE UPPER(first_name) = 'JOE' AND UPPER(last_name) = 'PESCI' LIMIT 1)
      AND film_id  = (SELECT film_id  FROM public.film  WHERE UPPER(title) LIKE '%HOME ALONE%' LIMIT 1)
)
RETURNING *;

-- Link actors to The Diamond Arm
INSERT INTO public.film_actor (actor_id, film_id, last_update)
SELECT
    (SELECT actor_id FROM public.actor WHERE UPPER(first_name) = 'YURI' AND UPPER(last_name) = 'NIKULIN' LIMIT 1),
    (SELECT film_id FROM public.film WHERE UPPER(title) LIKE '%THE DIAMOND ARM%' LIMIT 1),
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT 1 FROM public.film_actor
    WHERE actor_id = (SELECT actor_id FROM public.actor WHERE UPPER(first_name) = 'YURI' AND UPPER(last_name) = 'NIKULIN' LIMIT 1)
      AND film_id  = (SELECT film_id  FROM public.film  WHERE UPPER(title) LIKE '%THE DIAMOND ARM%' LIMIT 1)
)
RETURNING *;

INSERT INTO public.film_actor (actor_id, film_id, last_update)
SELECT
    (SELECT actor_id FROM public.actor WHERE UPPER(first_name) = 'ANDREI' AND UPPER(last_name) = 'MIRONOV' LIMIT 1),
    (SELECT film_id FROM public.film WHERE UPPER(title) LIKE '%THE DIAMOND ARM%' LIMIT 1),
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT 1 FROM public.film_actor
    WHERE actor_id = (SELECT actor_id FROM public.actor WHERE UPPER(first_name) = 'ANDREI' AND UPPER(last_name) = 'MIRONOV' LIMIT 1)
      AND film_id  = (SELECT film_id  FROM public.film  WHERE UPPER(title) LIKE '%THE DIAMOND ARM%' LIMIT 1)
)
RETURNING *;

COMMIT;

-- Verification: expect each film with its 2 actors
SELECT f.title, a.first_name, a.last_name
FROM public.film f
JOIN public.film_actor fa ON f.film_id = fa.film_id
JOIN public.actor a ON fa.actor_id = a.actor_id
WHERE UPPER(f.title) LIKE '%INTERSTELLAR%'
   OR UPPER(f.title) LIKE '%HOME ALONE%'
   OR UPPER(f.title) LIKE '%THE DIAMOND ARM%'
ORDER BY f.title;


-- ============================================================
-- SUBTASK 4: Add films to store inventory
-- ============================================================
-- A film must be in inventory so a customer can rent it.
-- store_id is found by UPPER() LIKE on address, not hardcoded.
-- WHERE NOT EXISTS prevents adding the same film to the same store twice.
--
-- Referential integrity:
-- inventory has FKs to film and store. Both IDs come from subqueries.

BEGIN;

INSERT INTO public.inventory (film_id, store_id, last_update)
SELECT
    (SELECT film_id FROM public.film WHERE UPPER(title) LIKE '%INTERSTELLAR%' LIMIT 1),
    (SELECT s.store_id FROM public.store s
     JOIN public.address a ON s.address_id = a.address_id
     WHERE UPPER(a.address) LIKE '%47 MYSAKILA DRIVE%' LIMIT 1),
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT 1 FROM public.inventory
    WHERE film_id  = (SELECT film_id FROM public.film WHERE UPPER(title) LIKE '%INTERSTELLAR%' LIMIT 1)
      AND store_id = (SELECT s.store_id FROM public.store s
                      JOIN public.address a ON s.address_id = a.address_id
                      WHERE UPPER(a.address) LIKE '%47 MYSAKILA DRIVE%' LIMIT 1)
)
RETURNING *;

INSERT INTO public.inventory (film_id, store_id, last_update)
SELECT
    (SELECT film_id FROM public.film WHERE UPPER(title) LIKE '%HOME ALONE%' LIMIT 1),
    (SELECT s.store_id FROM public.store s
     JOIN public.address a ON s.address_id = a.address_id
     WHERE UPPER(a.address) LIKE '%47 MYSAKILA DRIVE%' LIMIT 1),
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT 1 FROM public.inventory
    WHERE film_id  = (SELECT film_id FROM public.film WHERE UPPER(title) LIKE '%HOME ALONE%' LIMIT 1)
      AND store_id = (SELECT s.store_id FROM public.store s
                      JOIN public.address a ON s.address_id = a.address_id
                      WHERE UPPER(a.address) LIKE '%47 MYSAKILA DRIVE%' LIMIT 1)
)
RETURNING *;

INSERT INTO public.inventory (film_id, store_id, last_update)
SELECT
    (SELECT film_id FROM public.film WHERE UPPER(title) LIKE '%THE DIAMOND ARM%' LIMIT 1),
    (SELECT s.store_id FROM public.store s
     JOIN public.address a ON s.address_id = a.address_id
     WHERE UPPER(a.address) LIKE '%47 MYSAKILA DRIVE%' LIMIT 1),
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT 1 FROM public.inventory
    WHERE film_id  = (SELECT film_id FROM public.film WHERE UPPER(title) LIKE '%THE DIAMOND ARM%' LIMIT 1)
      AND store_id = (SELECT s.store_id FROM public.store s
                      JOIN public.address a ON s.address_id = a.address_id
                      WHERE UPPER(a.address) LIKE '%47 MYSAKILA DRIVE%' LIMIT 1)
)
RETURNING *;

COMMIT;

-- Verification: expect 3 rows, one per film, all in the same store
SELECT i.inventory_id, f.title, i.store_id
FROM public.inventory i
JOIN public.film f ON i.film_id = f.film_id
WHERE UPPER(f.title) LIKE '%INTERSTELLAR%'
   OR UPPER(f.title) LIKE '%HOME ALONE%'
   OR UPPER(f.title) LIKE '%THE DIAMOND ARM%'
ORDER BY f.title;


-- ============================================================
-- SUBTASK 5: Update customer data
-- ============================================================
-- A subquery finds a customer with 43+ rentals AND 43+ payments dynamically.
-- ORDER BY + LIMIT 1 ensures only one row is updated at a time.
-- This makes the script universal and works on any copy of the database.
--
-- Idempotency guard: the UPDATE is skipped entirely if a customer with
-- first_name='ARTEM' and last_name='ZHUK' already exists.
-- Without this guard, a second run would find a DIFFERENT customer
-- (because after subtask 6 the original customer has 0 rentals)
-- and incorrectly overwrite their data.
--
-- address_id is found by subquery using UPPER() LIKE — not hardcoded.
-- I confirmed '47 MySakila Drive' exists in the address table.
--
-- If the transaction fails: UPDATE rolls back, old data stays intact.
-- Note: the address table itself is never modified, only the FK reference.

-- SELECT before UPDATE to confirm which row will be changed:
SELECT customer_id, first_name, last_name, email, address_id
FROM public.customer
WHERE customer_id = (
    SELECT r.customer_id
    FROM public.rental r
    JOIN public.payment p ON r.customer_id = p.customer_id
    GROUP BY r.customer_id
    HAVING COUNT(DISTINCT r.rental_id) >= 43
       AND COUNT(DISTINCT p.payment_id) >= 43
    ORDER BY r.customer_id
    LIMIT 1
);

BEGIN;

-- Idempotency: only update if ARTEM ZHUK does not already exist in the table.
-- On the first run the guard is false and UPDATE proceeds.
-- On any subsequent run the guard is true and UPDATE is safely skipped.
UPDATE public.customer
SET
    first_name  = 'ARTEM',
    last_name   = 'ZHUK',
    email       = 'artem.zhuk@epam.com',
    address_id  = (SELECT address_id FROM public.address
                   WHERE UPPER(address) LIKE '%47 MYSAKILA DRIVE%' LIMIT 1),
    last_update = CURRENT_DATE
WHERE customer_id = (
    SELECT r.customer_id
    FROM public.rental r
    JOIN public.payment p ON r.customer_id = p.customer_id
    GROUP BY r.customer_id
    HAVING COUNT(DISTINCT r.rental_id) >= 43
       AND COUNT(DISTINCT p.payment_id) >= 43
    ORDER BY r.customer_id
    LIMIT 1
)
AND NOT EXISTS (
    SELECT 1 FROM public.customer
    WHERE UPPER(first_name) LIKE '%ARTEM%'
      AND UPPER(last_name)  LIKE '%ZHUK%'
)
RETURNING *;

COMMIT;

-- Verification: expect my name and email
SELECT customer_id, first_name, last_name, email, address_id
FROM public.customer
WHERE UPPER(first_name) LIKE '%ARTEM%' AND UPPER(last_name) LIKE '%ZHUK%';


-- ============================================================
-- SUBTASK 6: Delete old rental and payment records
-- ============================================================
-- customer_id is found by email using UPPER(), not hardcoded.
--
-- Payments are deleted first because payment has a FK to rental.
-- If I delete rentals first PostgreSQL raises a FK violation error
-- because payments still reference those rental_ids.
-- Deleting payments first removes the dependency, then rentals are safe.
--
-- IMPORTANT - date filter (< '2017-01-01'):
-- Subtask 7 inserts new rentals/payments dated in early 2017.
-- Without the date filter, a second run would delete those freshly
-- inserted 2017 records, breaking idempotency entirely.
-- The filter ensures only the original pre-2017 history is removed,
-- while the 2017 records created in subtask 7 are always preserved.
--
-- Why this is safe:
-- Only rows for this one customer, before 2017, are targeted.
-- The customer row stays in public.customer (required by task).
-- Inventory rows also stay (required by task).
--
-- If the transaction fails: all deletes roll back, records are restored.

-- SELECT before DELETE to confirm what will be removed:
SELECT COUNT(*) AS payments_to_delete
FROM public.payment
WHERE customer_id = (SELECT customer_id FROM public.customer
                     WHERE UPPER(first_name) LIKE '%ARTEM%' AND UPPER(last_name) LIKE '%ZHUK%'
                       AND UPPER(email) LIKE '%ARTEM.ZHUK@EPAM.COM%')
  AND payment_date < '2017-01-01';

SELECT COUNT(*) AS rentals_to_delete
FROM public.rental
WHERE customer_id = (SELECT customer_id FROM public.customer
                     WHERE UPPER(first_name) LIKE '%ARTEM%' AND UPPER(last_name) LIKE '%ZHUK%'
                       AND UPPER(email) LIKE '%ARTEM.ZHUK@EPAM.COM%')
  AND rental_date < '2017-01-01';

BEGIN;

DELETE FROM public.payment
WHERE customer_id = (SELECT customer_id FROM public.customer
                     WHERE UPPER(first_name) LIKE '%ARTEM%' AND UPPER(last_name) LIKE '%ZHUK%'
                       AND UPPER(email) LIKE '%ARTEM.ZHUK@EPAM.COM%')
  AND payment_date < '2017-01-01';

DELETE FROM public.rental
WHERE customer_id = (SELECT customer_id FROM public.customer
                     WHERE UPPER(first_name) LIKE '%ARTEM%' AND UPPER(last_name) LIKE '%ZHUK%'
                       AND UPPER(email) LIKE '%ARTEM.ZHUK@EPAM.COM%')
  AND rental_date < '2017-01-01';

COMMIT;

-- Verification: both must return 0 rows
SELECT rental_id  FROM public.rental
WHERE customer_id = (SELECT customer_id FROM public.customer
                     WHERE UPPER(first_name) LIKE '%ARTEM%' AND UPPER(last_name) LIKE '%ZHUK%'
                       AND UPPER(email) LIKE '%ARTEM.ZHUK@EPAM.COM%');

SELECT payment_id FROM public.payment
WHERE customer_id = (SELECT customer_id FROM public.customer
                     WHERE UPPER(first_name) LIKE '%ARTEM%' AND UPPER(last_name) LIKE '%ZHUK%'
                       AND UPPER(email) LIKE '%ARTEM.ZHUK@EPAM.COM%');


-- ============================================================
-- SUBTASK 7: Add new rentals and payments
-- ============================================================
-- Rentals are inserted first because payment has a FK to rental.
-- Inserting payments before rentals causes a FK violation error.
--
-- Dates are from early 2017 to fit the existing payment table partition.
-- Dates outside the first half of 2017 cause insert errors.
--
-- staff_id is found by store_id (via UPPER() LIKE on address), not hardcoded.
-- inventory_id is found by UPPER() film title + UPPER() store address.
--
-- WHERE NOT EXISTS makes the whole section rerunnable.
-- Rentals and payments are in separate transactions so that if
-- payments fail, rentals still exist and only the payment block
-- needs to be rerun.

BEGIN;

INSERT INTO public.rental (rental_date, inventory_id, customer_id, return_date, staff_id, last_update)
SELECT
    '2017-01-10 10:00:00',
    (SELECT i.inventory_id FROM public.inventory i
     JOIN public.store s ON i.store_id = s.store_id
     JOIN public.address a ON s.address_id = a.address_id
     WHERE i.film_id = (SELECT film_id FROM public.film WHERE UPPER(title) LIKE '%INTERSTELLAR%' LIMIT 1)
       AND UPPER(a.address) LIKE '%47 MYSAKILA DRIVE%'
     LIMIT 1),
    (SELECT customer_id FROM public.customer
     WHERE UPPER(first_name) LIKE '%ARTEM%' AND UPPER(last_name) LIKE '%ZHUK%'
       AND UPPER(email) LIKE '%ARTEM.ZHUK@EPAM.COM%'),
    '2017-02-01 10:00:00',
    (SELECT st.staff_id FROM public.staff st
     WHERE st.store_id = (SELECT s.store_id FROM public.store s
                          JOIN public.address a ON s.address_id = a.address_id
                          WHERE UPPER(a.address) LIKE '%47 MYSAKILA DRIVE%')
     LIMIT 1),
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT 1 FROM public.rental
    WHERE customer_id = (SELECT customer_id FROM public.customer
                         WHERE UPPER(first_name) LIKE '%ARTEM%' AND UPPER(last_name) LIKE '%ZHUK%'
                           AND UPPER(email) LIKE '%ARTEM.ZHUK@EPAM.COM%')
      AND inventory_id = (SELECT i.inventory_id FROM public.inventory i
                          JOIN public.store s ON i.store_id = s.store_id
                          JOIN public.address a ON s.address_id = a.address_id
                          WHERE i.film_id = (SELECT film_id FROM public.film WHERE UPPER(title) LIKE '%INTERSTELLAR%' LIMIT 1)
                            AND UPPER(a.address) LIKE '%47 MYSAKILA DRIVE%'
                          LIMIT 1)
)
RETURNING *;

INSERT INTO public.rental (rental_date, inventory_id, customer_id, return_date, staff_id, last_update)
SELECT
    '2017-02-10 10:00:00',
    (SELECT i.inventory_id FROM public.inventory i
     JOIN public.store s ON i.store_id = s.store_id
     JOIN public.address a ON s.address_id = a.address_id
     WHERE i.film_id = (SELECT film_id FROM public.film WHERE UPPER(title) LIKE '%HOME ALONE%' LIMIT 1)
       AND UPPER(a.address) LIKE '%47 MYSAKILA DRIVE%'
     LIMIT 1),
    (SELECT customer_id FROM public.customer
     WHERE UPPER(first_name) LIKE '%ARTEM%' AND UPPER(last_name) LIKE '%ZHUK%'
       AND UPPER(email) LIKE '%ARTEM.ZHUK@EPAM.COM%'),
    '2017-02-17 10:00:00',
    (SELECT st.staff_id FROM public.staff st
     WHERE st.store_id = (SELECT s.store_id FROM public.store s
                          JOIN public.address a ON s.address_id = a.address_id
                          WHERE UPPER(a.address) LIKE '%47 MYSAKILA DRIVE%')
     LIMIT 1),
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT 1 FROM public.rental
    WHERE customer_id = (SELECT customer_id FROM public.customer
                         WHERE UPPER(first_name) LIKE '%ARTEM%' AND UPPER(last_name) LIKE '%ZHUK%'
                           AND UPPER(email) LIKE '%ARTEM.ZHUK@EPAM.COM%')
      AND inventory_id = (SELECT i.inventory_id FROM public.inventory i
                          JOIN public.store s ON i.store_id = s.store_id
                          JOIN public.address a ON s.address_id = a.address_id
                          WHERE i.film_id = (SELECT film_id FROM public.film WHERE UPPER(title) LIKE '%HOME ALONE%' LIMIT 1)
                            AND UPPER(a.address) LIKE '%47 MYSAKILA DRIVE%'
                          LIMIT 1)
)
RETURNING *;

INSERT INTO public.rental (rental_date, inventory_id, customer_id, return_date, staff_id, last_update)
SELECT
    '2017-03-10 10:00:00',
    (SELECT i.inventory_id FROM public.inventory i
     JOIN public.store s ON i.store_id = s.store_id
     JOIN public.address a ON s.address_id = a.address_id
     WHERE i.film_id = (SELECT film_id FROM public.film WHERE UPPER(title) LIKE '%THE DIAMOND ARM%' LIMIT 1)
       AND UPPER(a.address) LIKE '%47 MYSAKILA DRIVE%'
     LIMIT 1),
    (SELECT customer_id FROM public.customer
     WHERE UPPER(first_name) LIKE '%ARTEM%' AND UPPER(last_name) LIKE '%ZHUK%'
       AND UPPER(email) LIKE '%ARTEM.ZHUK@EPAM.COM%'),
    '2017-03-24 10:00:00',
    (SELECT st.staff_id FROM public.staff st
     WHERE st.store_id = (SELECT s.store_id FROM public.store s
                          JOIN public.address a ON s.address_id = a.address_id
                          WHERE UPPER(a.address) LIKE '%47 MYSAKILA DRIVE%')
     LIMIT 1),
    CURRENT_DATE
WHERE NOT EXISTS (
    SELECT 1 FROM public.rental
    WHERE customer_id = (SELECT customer_id FROM public.customer
                         WHERE UPPER(first_name) LIKE '%ARTEM%' AND UPPER(last_name) LIKE '%ZHUK%'
                           AND UPPER(email) LIKE '%ARTEM.ZHUK@EPAM.COM%')
      AND inventory_id = (SELECT i.inventory_id FROM public.inventory i
                          JOIN public.store s ON i.store_id = s.store_id
                          JOIN public.address a ON s.address_id = a.address_id
                          WHERE i.film_id = (SELECT film_id FROM public.film WHERE UPPER(title) LIKE '%THE DIAMOND ARM%' LIMIT 1)
                            AND UPPER(a.address) LIKE '%47 MYSAKILA DRIVE%'
                          LIMIT 1)
)
RETURNING *;

COMMIT;

-- Verification: expect 3 rental rows with correct films and dates
SELECT r.rental_id, f.title, r.rental_date, r.return_date
FROM public.rental r
JOIN public.inventory i ON r.inventory_id = i.inventory_id
JOIN public.film f ON i.film_id = f.film_id
WHERE r.customer_id = (SELECT customer_id FROM public.customer
                       WHERE UPPER(first_name) LIKE '%ARTEM%' AND UPPER(last_name) LIKE '%ZHUK%'
                         AND UPPER(email) LIKE '%ARTEM.ZHUK@EPAM.COM%')
ORDER BY r.rental_date;

-- Payments in a separate transaction.
-- If this fails, rentals still exist. Only this block needs to be rerun.
BEGIN;

INSERT INTO public.payment (customer_id, staff_id, rental_id, amount, payment_date)
SELECT
    (SELECT customer_id FROM public.customer
     WHERE UPPER(first_name) LIKE '%ARTEM%' AND UPPER(last_name) LIKE '%ZHUK%'
       AND UPPER(email) LIKE '%ARTEM.ZHUK@EPAM.COM%'),
    (SELECT st.staff_id FROM public.staff st
     WHERE st.store_id = (SELECT s.store_id FROM public.store s
                          JOIN public.address a ON s.address_id = a.address_id
                          WHERE UPPER(a.address) LIKE '%47 MYSAKILA DRIVE%')
     LIMIT 1),
    (SELECT r.rental_id FROM public.rental r
     JOIN public.inventory i ON r.inventory_id = i.inventory_id
     WHERE r.customer_id = (SELECT customer_id FROM public.customer
                             WHERE UPPER(first_name) LIKE '%ARTEM%' AND UPPER(last_name) LIKE '%ZHUK%'
                               AND UPPER(email) LIKE '%ARTEM.ZHUK@EPAM.COM%')
       AND i.film_id = (SELECT film_id FROM public.film WHERE UPPER(title) LIKE '%INTERSTELLAR%' LIMIT 1)
     LIMIT 1),
    19.99,
    '2017-01-10 10:00:00'
WHERE NOT EXISTS (
    SELECT 1 FROM public.payment
    WHERE customer_id = (SELECT customer_id FROM public.customer
                         WHERE UPPER(first_name) LIKE '%ARTEM%' AND UPPER(last_name) LIKE '%ZHUK%'
                           AND UPPER(email) LIKE '%ARTEM.ZHUK@EPAM.COM%')
      AND rental_id = (SELECT r.rental_id FROM public.rental r
                       JOIN public.inventory i ON r.inventory_id = i.inventory_id
                       WHERE r.customer_id = (SELECT customer_id FROM public.customer
                                              WHERE UPPER(first_name) LIKE '%ARTEM%' AND UPPER(last_name) LIKE '%ZHUK%'
                                                AND UPPER(email) LIKE '%ARTEM.ZHUK@EPAM.COM%')
                         AND i.film_id = (SELECT film_id FROM public.film WHERE UPPER(title) LIKE '%INTERSTELLAR%' LIMIT 1)
                       LIMIT 1)
)
RETURNING *;

INSERT INTO public.payment (customer_id, staff_id, rental_id, amount, payment_date)
SELECT
    (SELECT customer_id FROM public.customer
     WHERE UPPER(first_name) LIKE '%ARTEM%' AND UPPER(last_name) LIKE '%ZHUK%'
       AND UPPER(email) LIKE '%ARTEM.ZHUK@EPAM.COM%'),
    (SELECT st.staff_id FROM public.staff st
     WHERE st.store_id = (SELECT s.store_id FROM public.store s
                          JOIN public.address a ON s.address_id = a.address_id
                          WHERE UPPER(a.address) LIKE '%47 MYSAKILA DRIVE%')
     LIMIT 1),
    (SELECT r.rental_id FROM public.rental r
     JOIN public.inventory i ON r.inventory_id = i.inventory_id
     WHERE r.customer_id = (SELECT customer_id FROM public.customer
                             WHERE UPPER(first_name) LIKE '%ARTEM%' AND UPPER(last_name) LIKE '%ZHUK%'
                               AND UPPER(email) LIKE '%ARTEM.ZHUK@EPAM.COM%')
       AND i.film_id = (SELECT film_id FROM public.film WHERE UPPER(title) LIKE '%HOME ALONE%' LIMIT 1)
     LIMIT 1),
    4.99,
    '2017-02-10 10:00:00'
WHERE NOT EXISTS (
    SELECT 1 FROM public.payment
    WHERE customer_id = (SELECT customer_id FROM public.customer
                         WHERE UPPER(first_name) LIKE '%ARTEM%' AND UPPER(last_name) LIKE '%ZHUK%'
                           AND UPPER(email) LIKE '%ARTEM.ZHUK@EPAM.COM%')
      AND rental_id = (SELECT r.rental_id FROM public.rental r
                       JOIN public.inventory i ON r.inventory_id = i.inventory_id
                       WHERE r.customer_id = (SELECT customer_id FROM public.customer
                                              WHERE UPPER(first_name) LIKE '%ARTEM%' AND UPPER(last_name) LIKE '%ZHUK%'
                                                AND UPPER(email) LIKE '%ARTEM.ZHUK@EPAM.COM%')
                         AND i.film_id = (SELECT film_id FROM public.film WHERE UPPER(title) LIKE '%HOME ALONE%' LIMIT 1)
                       LIMIT 1)
)
RETURNING *;

INSERT INTO public.payment (customer_id, staff_id, rental_id, amount, payment_date)
SELECT
    (SELECT customer_id FROM public.customer
     WHERE UPPER(first_name) LIKE '%ARTEM%' AND UPPER(last_name) LIKE '%ZHUK%'
       AND UPPER(email) LIKE '%ARTEM.ZHUK@EPAM.COM%'),
    (SELECT st.staff_id FROM public.staff st
     WHERE st.store_id = (SELECT s.store_id FROM public.store s
                          JOIN public.address a ON s.address_id = a.address_id
                          WHERE UPPER(a.address) LIKE '%47 MYSAKILA DRIVE%')
     LIMIT 1),
    (SELECT r.rental_id FROM public.rental r
     JOIN public.inventory i ON r.inventory_id = i.inventory_id
     WHERE r.customer_id = (SELECT customer_id FROM public.customer
                             WHERE UPPER(first_name) LIKE '%ARTEM%' AND UPPER(last_name) LIKE '%ZHUK%'
                               AND UPPER(email) LIKE '%ARTEM.ZHUK@EPAM.COM%')
       AND i.film_id = (SELECT film_id FROM public.film WHERE UPPER(title) LIKE '%THE DIAMOND ARM%' LIMIT 1)
     LIMIT 1),
    9.99,
    '2017-03-10 10:00:00'
WHERE NOT EXISTS (
    SELECT 1 FROM public.payment
    WHERE customer_id = (SELECT customer_id FROM public.customer
                         WHERE UPPER(first_name) LIKE '%ARTEM%' AND UPPER(last_name) LIKE '%ZHUK%'
                           AND UPPER(email) LIKE '%ARTEM.ZHUK@EPAM.COM%')
      AND rental_id = (SELECT r.rental_id FROM public.rental r
                       JOIN public.inventory i ON r.inventory_id = i.inventory_id
                       WHERE r.customer_id = (SELECT customer_id FROM public.customer
                                              WHERE UPPER(first_name) LIKE '%ARTEM%' AND UPPER(last_name) LIKE '%ZHUK%'
                                                AND UPPER(email) LIKE '%ARTEM.ZHUK@EPAM.COM%')
                         AND i.film_id = (SELECT film_id FROM public.film WHERE UPPER(title) LIKE '%THE DIAMOND ARM%' LIMIT 1)
                       LIMIT 1)
)
RETURNING *;

COMMIT;

-- Final verification: my name, all 3 films, correct amounts and dates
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
WHERE UPPER(c.first_name) LIKE '%ARTEM%' AND UPPER(c.last_name) LIKE '%ZHUK%'
ORDER BY p.payment_date;

-- ============================================================
-- SUMMARY:
-- 1. Added 3 real films with correct prices and rental durations.
-- 2. Added each film to correct category in film_category.
-- 3. Added 6 real actors and linked them to films.
-- 4. Added films to store inventory (store found by address, no hardcoded IDs).
-- 5. Updated customer record using dynamic subquery (43+ rentals/payments, no hardcoded ID).
--    Idempotency guard: UPDATE is skipped if ARTEM ZHUK already exists,
--    preventing a second run from overwriting a different customer.
-- 6. Deleted old rentals/payments in ONE transaction (payments first: FK dependency).
--    Date filter (< '2017-01-01'): protects 2017 records from subtask 7 on re-run.
-- 7. Added new rentals and payments for 2017 partition.
-- 8. All string comparisons use UPPER() LIKE '%...%' throughout.
-- 9. All IDs found dynamically via subqueries — none hardcoded anywhere.
-- 10. All transactions use BEGIN/COMMIT. Script is fully rerunnable.
-- ============================================================
