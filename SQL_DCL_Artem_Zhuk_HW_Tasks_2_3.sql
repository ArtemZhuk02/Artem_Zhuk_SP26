-- Author: Artem Zhuk
-- ==========================================================
-- Tasks 2 and 3: Roles and Row-Level Security
-- Database: dvdrental
-- ==========================================================


-- ==========================================================
-- TASK 2: Role-based authentication model
-- ==========================================================


-- ----------------------------------------------------------
-- Step 1: Create rentaluser with login and connect permission
-- ----------------------------------------------------------

-- I use a DO block so the script does not fail if the role
-- already exists. This way I can run it more than once safely.
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'rentaluser') THEN
        CREATE ROLE rentaluser WITH LOGIN PASSWORD 'rentalpassword';
    END IF;
END $$;

GRANT CONNECT ON DATABASE dvdrental TO rentaluser;

-- At this point rentaluser can connect but cannot do anything else.


-- ----------------------------------------------------------
-- Step 2: Grant SELECT on customer table to rentaluser
-- ----------------------------------------------------------

GRANT SELECT ON TABLE customer TO rentaluser;

-- CHECK SUCCESS:
-- SET ROLE rentaluser;
-- SELECT customer_id, first_name, last_name FROM customer LIMIT 3;
-- RESET ROLE;
--
-- Output:
--  customer_id | first_name | last_name
-- -------------+------------+-----------
--            1 | MARY       | SMITH
--            2 | PATRICIA   | JOHNSON
--            3 | LINDA      | WILLIAMS
-- (3 rows)

-- CHECK DENIAL (rentaluser has no INSERT on customer):
-- SET ROLE rentaluser;
-- INSERT INTO customer (store_id, first_name, last_name, email, address_id, activebool, create_date)
-- VALUES (1, 'Test', 'User', 'test@test.com', 1, true, CURRENT_DATE);
-- RESET ROLE;
--
-- Error:
-- ERROR:  permission denied for table customer


-- ----------------------------------------------------------
-- Step 3: Create group role 'rental' and add rentaluser
-- ----------------------------------------------------------

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'rental') THEN
        CREATE ROLE rental;
    END IF;
END $$;

GRANT rental TO rentaluser;


-- ----------------------------------------------------------
-- Step 4: Grant INSERT and UPDATE on rental table to the group
-- ----------------------------------------------------------

GRANT INSERT, UPDATE ON TABLE rental TO rental;
GRANT SELECT ON TABLE rental TO rental;
GRANT USAGE ON SEQUENCE rental_rental_id_seq TO rental;

-- Grant SELECT on inventory and staff so the INSERT subquery works.
-- I use subqueries instead of hardcoded IDs so the script works on
-- any copy of the database, not just my local one.
GRANT SELECT ON TABLE inventory TO rentaluser;
GRANT SELECT ON TABLE staff TO rentaluser;

-- CHECK SUCCESS (INSERT):
-- SET ROLE rentaluser;
-- INSERT INTO rental (rental_date, inventory_id, customer_id, staff_id)
-- VALUES (
--     NOW(),
--     (SELECT inventory_id FROM inventory ORDER BY inventory_id LIMIT 1),
--     (SELECT customer_id  FROM customer  ORDER BY customer_id  LIMIT 1),
--     (SELECT staff_id     FROM staff     ORDER BY staff_id     LIMIT 1)
-- )
-- RETURNING rental_id, rental_date, inventory_id, customer_id;
-- RESET ROLE;
--
-- Output:
--  rental_id |          rental_date          | inventory_id | customer_id
-- -----------+-------------------------------+--------------+-------------
--      32298 | 2026-04-18 08:56:08.561934+00 |            1 |           1
-- (1 row)

-- CHECK SUCCESS (UPDATE):
-- SET ROLE rentaluser;
-- UPDATE rental
-- SET    return_date = NOW()
-- WHERE  rental_id = (SELECT MAX(rental_id) FROM rental)
-- RETURNING rental_id, return_date;
-- RESET ROLE;
--
-- Output:
--  rental_id |          return_date
-- -----------+-------------------------------
--      32298 | 2026-04-18 08:56:08.570573+00
-- (1 row)


-- ----------------------------------------------------------
-- Step 5: Revoke INSERT from rental group and verify denial
-- ----------------------------------------------------------

REVOKE INSERT ON TABLE rental FROM rental;

-- CHECK DENIAL:
-- SET ROLE rentaluser;
-- INSERT INTO rental (rental_date, inventory_id, customer_id, staff_id)
-- VALUES (NOW(), 1, 1, 1);
-- RESET ROLE;
--
-- Error:
-- ERROR:  permission denied for table rental


-- ----------------------------------------------------------
-- Step 6: Create a personalized role for customer Eleanor Hunt
-- ----------------------------------------------------------
-- I checked which customer has the most rental and payment history:
--
-- SELECT c.customer_id, c.first_name, c.last_name,
--        COUNT(DISTINCT r.rental_id)  AS rentals,
--        COUNT(DISTINCT p.payment_id) AS payments
-- FROM   customer c
-- JOIN   rental  r ON c.customer_id = r.customer_id
-- JOIN   payment p ON c.customer_id = p.customer_id
-- GROUP  BY c.customer_id, c.first_name, c.last_name
-- ORDER  BY rentals DESC
-- LIMIT  3;
--
-- Output:
--  customer_id | first_name | last_name | rentals | payments
-- -------------+------------+-----------+---------+----------
--          148 | ELEANOR    | HUNT      |      92 |       92
--          526 | KARL       | SEAL      |      90 |       90
--          144 | CLARA      | SHAW      |      84 |       84
--
-- I chose the customer with the most rentals.
-- The role name is built dynamically from first_name and last_name.
-- Pattern: client_{first_name}_{last_name} (all lowercase).

-- This function accepts first_name and last_name as parameters,
-- builds the role name dynamically, and creates the role if it
-- does not exist. The role name is never hardcoded.
CREATE OR REPLACE FUNCTION create_client_role(p_first_name TEXT, p_last_name TEXT)
RETURNS VOID AS $$
DECLARE
    v_role_name TEXT;
BEGIN
    v_role_name := 'client_' || LOWER(p_first_name) || '_' || LOWER(p_last_name);

    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = v_role_name) THEN
        EXECUTE format('CREATE ROLE %I WITH LOGIN PASSWORD %L',
                       v_role_name, 'password123');
    END IF;

    -- Grant SELECT on rental and payment in the same block so that
    -- role creation and grants are executed in one single transaction.
    EXECUTE format('GRANT SELECT ON rental  TO %I', v_role_name);
    EXECUTE format('GRANT SELECT ON payment TO %I', v_role_name);
END;
$$ LANGUAGE plpgsql;

-- Find the customer with the most rentals dynamically and call the function.
-- No customer_id or role name is hardcoded anywhere.
DO $$
DECLARE
    v_first_name TEXT;
    v_last_name  TEXT;
BEGIN
    SELECT c.first_name, c.last_name
    INTO   v_first_name, v_last_name
    FROM   customer c
    JOIN   rental   r ON c.customer_id = r.customer_id
    GROUP  BY c.customer_id, c.first_name, c.last_name
    ORDER  BY COUNT(r.rental_id) DESC
    LIMIT  1;

    PERFORM create_client_role(v_first_name, v_last_name);
END $$;



-- ==========================================================
-- TASK 3: Row-Level Security (RLS)
-- ==========================================================


-- ----------------------------------------------------------
-- Enable RLS on rental and payment tables
-- ----------------------------------------------------------

ALTER TABLE rental  ENABLE ROW LEVEL SECURITY;
ALTER TABLE payment ENABLE ROW LEVEL SECURITY;

-- CHECK:
-- SELECT tablename, rowsecurity
-- FROM   pg_tables
-- WHERE  schemaname = 'public' AND tablename IN ('rental', 'payment');
--
-- Output:
--  tablename | rowsecurity
-- -----------+-------------
--  payment   | t
--  rental    | t
-- (2 rows)


-- ----------------------------------------------------------
-- Helper function to find customer_id from the role name
-- ----------------------------------------------------------

-- I need to connect the login role name (like 'client_eleanor_hunt')
-- to the matching customer_id in the customer table.
-- The naming pattern is: client_{first_name}_{last_name} (lowercase).
--
-- Why I use a function here:
-- If I put the subquery directly in the policy USING clause, the client
-- role needs SELECT on the customer table to run it. 
--
-- Why SECURITY DEFINER:
-- This makes the function run as its owner (postgres), not as the caller.
-- So it can read the customer table even if the client role cannot.
--
-- Why session_user and not current_user:
-- Inside a SECURITY DEFINER function, current_user returns 'postgres'
-- (the function owner), not the person who called it. session_user
-- returns the original login name.

CREATE OR REPLACE FUNCTION get_customer_id_from_role()
RETURNS INTEGER AS $$
    SELECT customer_id
    FROM   public.customer
    WHERE  LOWER('client_' || first_name || '_' || last_name) = LOWER(session_user)
    LIMIT  1;
$$ LANGUAGE sql SECURITY DEFINER SET search_path = public;


-- ----------------------------------------------------------
-- Create RLS policies
-- ----------------------------------------------------------

-- Drop old policies first so the script can be run again.
DROP POLICY IF EXISTS rental_personal_policy  ON rental;
DROP POLICY IF EXISTS payment_personal_policy ON payment;

-- Each user sees only rows where customer_id matches their own ID.
CREATE POLICY rental_personal_policy ON rental
    FOR SELECT
    USING (customer_id = get_customer_id_from_role());

CREATE POLICY payment_personal_policy ON payment
    FOR SELECT
    USING (customer_id = get_customer_id_from_role());

-- ----------------------------------------------------------
-- Demonstration: allowed and denied access
-- ----------------------------------------------------------

-- To test, connect directly as client_eleanor_hunt:
--   psql -h 127.0.0.1 -d dvdrental -U client_eleanor_hunt


-- ALLOWED: client sees only her own rental rows.
--
-- SELECT rental_id, rental_date, customer_id
-- FROM   rental
-- ORDER  BY rental_id
-- LIMIT  5;
--
-- Output (all rows have customer_id = 148):
--  rental_id |      rental_date       | customer_id
-- -----------+------------------------+-------------
--        682 | 2005-05-28 20:53:18+00 |         148
--       1501 | 2005-06-15 19:02:35+00 |         148
--       1517 | 2005-06-15 20:20:26+00 |         148
--       2751 | 2005-06-19 13:39:23+00 |         148
--       2843 | 2005-06-19 19:36:39+00 |         148
-- (5 rows)


-- ALLOWED: total count matches Eleanor's full history.
--
-- SELECT COUNT(*) AS my_rental_count FROM rental;
--
-- Output:
--  my_rental_count
-- -----------------
--               92
-- (1 row)


-- DENIED: trying to read another customer's rows returns 0.
-- RLS hides rows that do not belong to this user.
--
/*
SELECT COUNT(*) AS other_rows
FROM   rental
WHERE  customer_id = 1; -- Using ID 1 (Mary Smith) directly to avoid 'Permission Denied' on customer table
*/
--
-- Output:
--  other_rows
-- ------------
--           0
-- (1 row)


-- ALLOWED: client sees only her own payment rows.
--
-- SELECT payment_id, amount, customer_id
-- FROM   payment
-- ORDER  BY payment_id
-- LIMIT  5;
--
-- Output (all rows have customer_id = 148):
--  payment_id | amount | customer_id
-- ------------+--------+-------------
--       16970 |   4.99 |         148
--       19073 |   1.99 |         148
--       19074 |   6.99 |         148
--       19075 |   3.99 |         148
--       19076 |   3.99 |         148
-- (5 rows)


-- DENIED: trying to read another customer's payments returns 0.
--
-- SELECT COUNT(*) AS other_rows FROM payment WHERE customer_id = 1;
--
-- Output:
--  other_rows
-- ------------
--           0
-- (1 row)
-- ==========================================================
-- FINAL VERIFICATION
-- ==========================================================
-- Verify the dynamic role exists and has SELECT on rental/payment
DO $$
DECLARE
    v_role_name TEXT;
BEGIN
    SELECT 'client_' || LOWER(c.first_name) || '_' || LOWER(c.last_name)
    INTO   v_role_name
    FROM   customer c
    JOIN   rental   r ON c.customer_id = r.customer_id
    GROUP  BY c.customer_id, c.first_name, c.last_name
    ORDER  BY COUNT(r.rental_id) DESC
    LIMIT  1;

    RAISE NOTICE 'RLS policies apply to role: %', v_role_name;
END $$;
