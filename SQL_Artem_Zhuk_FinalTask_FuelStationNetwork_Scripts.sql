-- =============================================================================
-- FINAL TASK: Fuel Station Network Database
-- Author: Artem Zhuk
-- Topic: Fuel Station Network
-- Description:
--   This script creates a full database for a fuel station network.
--   It includes DDL (tables, constraints), DML (insert data),
--   functions, a view, and a read-only role.
--   All parts are written for PostgreSQL.
-- =============================================================================


-- =============================================================================
-- PART 1: CREATE DATABASE AND SCHEMA
-- =============================================================================

-- I do not drop the database here because PostgreSQL does not allow
-- DROP DATABASE inside a transaction or when you are connected to it.
-- Please run this manually before running the script:
--   DROP DATABASE IF EXISTS fuel_station_network;
--   CREATE DATABASE fuel_station_network;
-- Then connect to the new database and run the rest of this script.

-- I drop the schema with CASCADE to remove all old tables cleanly.
-- This makes the script idempotent (safe to run many times).
DROP SCHEMA IF EXISTS fsn CASCADE;

-- I create a separate schema called 'fsn' (short for fuel station network).
-- Using a schema keeps all objects organized and separate from 'public'.
CREATE SCHEMA fsn;

-- Set the search path so we don't have to write 'fsn.' before every table name.
SET search_path TO fsn;


-- =============================================================================
-- PART 2: DDL - CREATE TABLES
-- Parent tables must come before child tables to avoid foreign key errors.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Table: fuel_types
-- Stores the different kinds of fuel that stations sell (e.g. Diesel, LPG).
-- I use a lookup table here instead of putting fuel names directly in other
-- tables. This avoids typos and makes updates easier.
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS fuel_types (
    fuel_type_id   INT          GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name           VARCHAR(50)  NOT NULL,
    description    TEXT,
    record_ts      TIMESTAMPTZ  NOT NULL DEFAULT NOW(),

    -- Name must be unique so we don't store the same fuel twice.
    CONSTRAINT uq_fuel_types_name UNIQUE (name)
);

-- -----------------------------------------------------------------------------
-- Table: regions
-- A region is a geographic area (like a city or district).
-- I store regions separately so stations can be grouped for reports.
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS regions (
    region_id      INT          GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name           VARCHAR(100) NOT NULL,
    country        VARCHAR(100) NOT NULL DEFAULT 'Ukraine',
    record_ts      TIMESTAMPTZ  NOT NULL DEFAULT NOW(),

    CONSTRAINT uq_regions_name UNIQUE (name)
);

-- -----------------------------------------------------------------------------
-- Table: stations
-- Each row is one physical fuel station in the network.
-- A station belongs to one region.
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS stations (
    station_id     INT          GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name           VARCHAR(100) NOT NULL,
    address        VARCHAR(255) NOT NULL,
    region_id      INT          NOT NULL,
    phone          VARCHAR(20),
    is_active      SMALLINT     NOT NULL DEFAULT 1,
    open_time      TIME         NOT NULL DEFAULT '06:00',
    close_time     TIME         NOT NULL DEFAULT '22:00',
    record_ts      TIMESTAMPTZ  NOT NULL DEFAULT NOW(),

    CONSTRAINT fk_stations_region
        FOREIGN KEY (region_id) REFERENCES regions (region_id),

    -- is_active can only be 0 (closed) or 1 (open).
    -- Any other number like 5 or -1 would break reporting logic.
    CONSTRAINT chk_stations_is_active
        CHECK (is_active IN (0, 1)),

    -- A station must close after it opens. Open at 06:00, close at 22:00 is OK.
    -- But close at 05:00 and open at 22:00 would be wrong data.
    CONSTRAINT chk_stations_open_close_time
        CHECK (close_time > open_time)
);

-- -----------------------------------------------------------------------------
-- Table: employees
-- Each employee works at one station.
-- One station can have many employees (one-to-many).
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS employees (
    employee_id    INT          GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    station_id     INT          NOT NULL,
    first_name     VARCHAR(100) NOT NULL,
    last_name      VARCHAR(100) NOT NULL,
    position       VARCHAR(50)  NOT NULL,
    salary         NUMERIC(10,2) NOT NULL,
    hire_date      DATE         NOT NULL,
    record_ts      TIMESTAMPTZ  NOT NULL DEFAULT NOW(),

    CONSTRAINT fk_employees_station
        FOREIGN KEY (station_id) REFERENCES stations (station_id),

    -- Salary cannot be zero or negative.
    -- A person who earns nothing or has a negative salary is bad data.
    CONSTRAINT chk_employees_salary_positive
        CHECK (salary > 0),

    -- Hire date must be after Jan 1 2026 (as required by task).
    -- This keeps data for the current operational period only.
    CONSTRAINT chk_employees_hire_date_after_2026
        CHECK (hire_date >= DATE '2026-01-01')
);

-- -----------------------------------------------------------------------------
-- Table: fuel_prices
-- Stores the price of each fuel type at each station over time.
-- One station can have many fuel prices, and one fuel type can be at many
-- stations. This is a many-to-many relationship between stations and fuel_types,
-- with extra data (price, valid_from).
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS fuel_prices (
    fuel_price_id  INT          GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    station_id     INT          NOT NULL,
    fuel_type_id   INT          NOT NULL,
    price_per_liter NUMERIC(6,2) NOT NULL,
    valid_from     DATE         NOT NULL,
    record_ts      TIMESTAMPTZ  NOT NULL DEFAULT NOW(),

    CONSTRAINT fk_fuel_prices_station
        FOREIGN KEY (station_id) REFERENCES stations (station_id),

    CONSTRAINT fk_fuel_prices_fuel_type
        FOREIGN KEY (fuel_type_id) REFERENCES fuel_types (fuel_type_id),

    -- Price must be greater than 0. Free fuel or negative price is wrong.
    CONSTRAINT chk_fuel_prices_price_positive
        CHECK (price_per_liter > 0),

    -- Price must be valid from Jan 1 2026 or later.
    -- Older prices are not relevant for this operational period.
    CONSTRAINT chk_fuel_prices_valid_from_after_2026
        CHECK (valid_from >= DATE '2026-01-01')
);

-- -----------------------------------------------------------------------------
-- Table: customers
-- People who register in the loyalty program.
-- A customer can make many transactions at different stations.
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS customers (
    customer_id    INT          GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    first_name     VARCHAR(100) NOT NULL,
    last_name      VARCHAR(100) NOT NULL,
    email          VARCHAR(150) NOT NULL,
    phone          VARCHAR(20),
    registered_on  DATE         NOT NULL DEFAULT CURRENT_DATE,
    record_ts      TIMESTAMPTZ  NOT NULL DEFAULT NOW(),

    -- Email must be unique. Two customers cannot share one email.
    CONSTRAINT uq_customers_email UNIQUE (email),

    -- Registered date must be in 2026 or later (current period).
    CONSTRAINT chk_customers_registered_after_2026
        CHECK (registered_on >= DATE '2026-01-01')
);

-- -----------------------------------------------------------------------------
-- Table: transactions
-- This is the main fact table. Each row is one fuel purchase.
-- A transaction links a customer, a station, and a fuel type.
-- This also makes fuel_types and customers a many-to-many relation
-- (one customer can buy many fuel types; one fuel type can be bought by many
-- customers) — via this transactions table.
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS transactions (
    transaction_id  INT          GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    station_id      INT          NOT NULL,
    customer_id     INT          NOT NULL,
    fuel_type_id    INT          NOT NULL,
    liters          NUMERIC(8,2) NOT NULL,
    total_amount    NUMERIC(10,2) NOT NULL,
    transaction_date DATE        NOT NULL DEFAULT CURRENT_DATE,
    payment_method  VARCHAR(20)  NOT NULL DEFAULT 'cash',
    record_ts       TIMESTAMPTZ  NOT NULL DEFAULT NOW(),

    CONSTRAINT fk_transactions_station
        FOREIGN KEY (station_id) REFERENCES stations (station_id),

    CONSTRAINT fk_transactions_customer
        FOREIGN KEY (customer_id) REFERENCES customers (customer_id),

    CONSTRAINT fk_transactions_fuel_type
        FOREIGN KEY (fuel_type_id) REFERENCES fuel_types (fuel_type_id),

    -- Liters must be more than 0. You cannot buy 0 or negative liters.
    CONSTRAINT chk_transactions_liters_positive
        CHECK (liters > 0),

    -- Total amount must be more than 0.
    CONSTRAINT chk_transactions_amount_positive
        CHECK (total_amount > 0),

    -- Payment method can only be one of these known values.
    -- This prevents typos like 'cassh' or 'bcard' from being stored.
    CONSTRAINT chk_transactions_payment_method
        CHECK (lower(payment_method) IN ('cash', 'card', 'app')),

    -- Transaction must happen in 2026 or later.
    CONSTRAINT chk_transactions_date_after_2026
        CHECK (transaction_date >= DATE '2026-01-01')
);


-- =============================================================================
-- PART 3: ADD EXTRA CHECK CONSTRAINTS WITH ALTER TABLE
-- The task says to add at least 5 CHECK constraints using ALTER TABLE.
-- I already added many inline above, and here I add a few more with ALTER TABLE
-- to follow the task requirement exactly.
-- =============================================================================

-- Make sure station name is not just empty spaces.
ALTER TABLE stations
    ADD CONSTRAINT chk_stations_name_not_blank
        CHECK (trim(name) <> '');

-- Fuel type name should not be just spaces.
ALTER TABLE fuel_types
    ADD CONSTRAINT chk_fuel_types_name_not_blank
        CHECK (trim(name) <> '');

-- Employee position should not be just spaces.
ALTER TABLE employees
    ADD CONSTRAINT chk_employees_position_not_blank
        CHECK (trim(position) <> '');

-- Customer email must contain '@' symbol (basic format check).
-- This does not validate the full email, but catches obvious wrong values.
ALTER TABLE customers
    ADD CONSTRAINT chk_customers_email_format
        CHECK (email LIKE '%@%');

-- Liters should not be more than 10000 per transaction.
-- A realistic tank size is much less. This catches obvious data entry errors.
ALTER TABLE transactions
    ADD CONSTRAINT chk_transactions_liters_max
        CHECK (liters <= 10000);


-- =============================================================================
-- PART 4: DML - INSERT DATA
-- I use WHERE NOT EXISTS with LOWER() for case-insensitive duplicate checks.
-- I never hardcode surrogate key IDs — I always use subqueries.
-- Data covers the last 3 months (Jan-Apr 2026).
-- I wrap all inserts in one transaction block.
-- If one insert fails, the whole block rolls back cleanly.
-- =============================================================================

BEGIN;

-- --- fuel_types ---
INSERT INTO fuel_types (name, description)
SELECT 'Petrol 95', 'Standard unleaded petrol, octane 95'
WHERE NOT EXISTS (SELECT 1 FROM fuel_types WHERE lower(name) = lower('Petrol 95'));

INSERT INTO fuel_types (name, description)
SELECT 'Petrol 98', 'Premium unleaded petrol, octane 98'
WHERE NOT EXISTS (SELECT 1 FROM fuel_types WHERE lower(name) = lower('Petrol 98'));

INSERT INTO fuel_types (name, description)
SELECT 'Diesel', 'Standard diesel fuel for diesel engines'
WHERE NOT EXISTS (SELECT 1 FROM fuel_types WHERE lower(name) = lower('Diesel'));

INSERT INTO fuel_types (name, description)
SELECT 'LPG', 'Liquefied petroleum gas, also called autogas'
WHERE NOT EXISTS (SELECT 1 FROM fuel_types WHERE lower(name) = lower('LPG'));

INSERT INTO fuel_types (name, description)
SELECT 'AdBlue', 'Diesel exhaust fluid for reducing truck emissions'
WHERE NOT EXISTS (SELECT 1 FROM fuel_types WHERE lower(name) = lower('AdBlue'));

INSERT INTO fuel_types (name, description)
SELECT 'E10', 'Petrol blend with 10% ethanol, eco-friendly option'
WHERE NOT EXISTS (SELECT 1 FROM fuel_types WHERE lower(name) = lower('E10'));


-- --- regions ---
INSERT INTO regions (name, country)
SELECT 'Kyiv', 'Ukraine'
WHERE NOT EXISTS (SELECT 1 FROM regions WHERE lower(name) = lower('Kyiv'));

INSERT INTO regions (name, country)
SELECT 'Lviv', 'Ukraine'
WHERE NOT EXISTS (SELECT 1 FROM regions WHERE lower(name) = lower('Lviv'));

INSERT INTO regions (name, country)
SELECT 'Odesa', 'Ukraine'
WHERE NOT EXISTS (SELECT 1 FROM regions WHERE lower(name) = lower('Odesa'));

INSERT INTO regions (name, country)
SELECT 'Kharkiv', 'Ukraine'
WHERE NOT EXISTS (SELECT 1 FROM regions WHERE lower(name) = lower('Kharkiv'));

INSERT INTO regions (name, country)
SELECT 'Dnipro', 'Ukraine'
WHERE NOT EXISTS (SELECT 1 FROM regions WHERE lower(name) = lower('Dnipro'));

INSERT INTO regions (name, country)
SELECT 'Poltava', 'Ukraine'
WHERE NOT EXISTS (SELECT 1 FROM regions WHERE lower(name) = lower('Poltava'));


-- --- stations ---
INSERT INTO stations (name, address, region_id, phone, is_active, open_time, close_time)
SELECT 'FSN Station Kyiv Central',
       'Khreshchatyk St 1, Kyiv',
       (SELECT region_id FROM regions WHERE lower(name) = lower('Kyiv')),
       '+380441234567', 1, '05:00', '23:00'
WHERE NOT EXISTS (
    SELECT 1 FROM stations WHERE lower(name) = lower('FSN Station Kyiv Central')
);

INSERT INTO stations (name, address, region_id, phone, is_active, open_time, close_time)
SELECT 'FSN Station Kyiv North',
       'Obolon Ave 44, Kyiv',
       (SELECT region_id FROM regions WHERE lower(name) = lower('Kyiv')),
       '+380442345678', 1, '06:00', '22:00'
WHERE NOT EXISTS (
    SELECT 1 FROM stations WHERE lower(name) = lower('FSN Station Kyiv North')
);

INSERT INTO stations (name, address, region_id, phone, is_active, open_time, close_time)
SELECT 'FSN Station Lviv Main',
       'Svobody Ave 5, Lviv',
       (SELECT region_id FROM regions WHERE lower(name) = lower('Lviv')),
       '+380323456789', 1, '06:00', '22:00'
WHERE NOT EXISTS (
    SELECT 1 FROM stations WHERE lower(name) = lower('FSN Station Lviv Main')
);

INSERT INTO stations (name, address, region_id, phone, is_active, open_time, close_time)
SELECT 'FSN Station Odesa Port',
       'Derybasivska St 10, Odesa',
       (SELECT region_id FROM regions WHERE lower(name) = lower('Odesa')),
       '+380487654321', 1, '00:00', '23:59'
WHERE NOT EXISTS (
    SELECT 1 FROM stations WHERE lower(name) = lower('FSN Station Odesa Port')
);

INSERT INTO stations (name, address, region_id, phone, is_active, open_time, close_time)
SELECT 'FSN Station Kharkiv East',
       'Nauky Ave 20, Kharkiv',
       (SELECT region_id FROM regions WHERE lower(name) = lower('Kharkiv')),
       '+380579876543', 0, '07:00', '21:00'
WHERE NOT EXISTS (
    SELECT 1 FROM stations WHERE lower(name) = lower('FSN Station Kharkiv East')
);

INSERT INTO stations (name, address, region_id, phone, is_active, open_time, close_time)
SELECT 'FSN Station Dnipro West',
       'Gagarin Ave 3, Dnipro',
       (SELECT region_id FROM regions WHERE lower(name) = lower('Dnipro')),
       '+380561234567', 1, '06:00', '22:00'
WHERE NOT EXISTS (
    SELECT 1 FROM stations WHERE lower(name) = lower('FSN Station Dnipro West')
);

INSERT INTO stations (name, address, region_id, phone, is_active, open_time, close_time)
SELECT 'FSN Station Poltava South',
       'European Sq 7, Poltava',
       (SELECT region_id FROM regions WHERE lower(name) = lower('Poltava')),
       '+380532345678', 1, '06:00', '22:00'
WHERE NOT EXISTS (
    SELECT 1 FROM stations WHERE lower(name) = lower('FSN Station Poltava South')
);


-- --- employees ---
-- hire_date must be >= 2026-01-01 as required by our constraint.
INSERT INTO employees (station_id, first_name, last_name, position, salary, hire_date)
SELECT
    (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Kyiv Central')),
    'Olena', 'Kovalenko', 'Manager', 32000.00, '2026-01-15'
WHERE NOT EXISTS (
    SELECT 1 FROM employees
    WHERE lower(first_name) = lower('Olena')
      AND lower(last_name) = lower('Kovalenko')
      AND station_id = (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Kyiv Central'))
);

INSERT INTO employees (station_id, first_name, last_name, position, salary, hire_date)
SELECT
    (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Kyiv Central')),
    'Dmytro', 'Petrenko', 'Cashier', 18000.00, '2026-02-01'
WHERE NOT EXISTS (
    SELECT 1 FROM employees
    WHERE lower(first_name) = lower('Dmytro')
      AND lower(last_name) = lower('Petrenko')
      AND station_id = (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Kyiv Central'))
);

INSERT INTO employees (station_id, first_name, last_name, position, salary, hire_date)
SELECT
    (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Kyiv North')),
    'Iryna', 'Shevchenko', 'Manager', 30000.00, '2026-01-20'
WHERE NOT EXISTS (
    SELECT 1 FROM employees
    WHERE lower(first_name) = lower('Iryna')
      AND lower(last_name) = lower('Shevchenko')
      AND station_id = (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Kyiv North'))
);

INSERT INTO employees (station_id, first_name, last_name, position, salary, hire_date)
SELECT
    (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Lviv Main')),
    'Vasyl', 'Melnyk', 'Operator', 16000.00, '2026-01-10'
WHERE NOT EXISTS (
    SELECT 1 FROM employees
    WHERE lower(first_name) = lower('Vasyl')
      AND lower(last_name) = lower('Melnyk')
      AND station_id = (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Lviv Main'))
);

INSERT INTO employees (station_id, first_name, last_name, position, salary, hire_date)
SELECT
    (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Odesa Port')),
    'Natalia', 'Bondarenko', 'Manager', 31000.00, '2026-01-05'
WHERE NOT EXISTS (
    SELECT 1 FROM employees
    WHERE lower(first_name) = lower('Natalia')
      AND lower(last_name) = lower('Bondarenko')
      AND station_id = (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Odesa Port'))
);

INSERT INTO employees (station_id, first_name, last_name, position, salary, hire_date)
SELECT
    (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Dnipro West')),
    'Serhii', 'Kravchenko', 'Operator', 15500.00, '2026-02-10'
WHERE NOT EXISTS (
    SELECT 1 FROM employees
    WHERE lower(first_name) = lower('Serhii')
      AND lower(last_name) = lower('Kravchenko')
      AND station_id = (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Dnipro West'))
);

INSERT INTO employees (station_id, first_name, last_name, position, salary, hire_date)
SELECT
    (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Poltava South')),
    'Tetiana', 'Sydorenko', 'Cashier', 17000.00, '2026-03-01'
WHERE NOT EXISTS (
    SELECT 1 FROM employees
    WHERE lower(first_name) = lower('Tetiana')
      AND lower(last_name) = lower('Sydorenko')
      AND station_id = (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Poltava South'))
);


-- --- fuel_prices ---
-- Each station has prices for different fuels. valid_from >= 2026-01-01.
INSERT INTO fuel_prices (station_id, fuel_type_id, price_per_liter, valid_from)
SELECT
    (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Kyiv Central')),
    (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('Petrol 95')),
    52.50, '2026-01-01'
WHERE NOT EXISTS (
    SELECT 1 FROM fuel_prices
    WHERE station_id = (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Kyiv Central'))
      AND fuel_type_id = (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('Petrol 95'))
      AND valid_from = '2026-01-01'
);

INSERT INTO fuel_prices (station_id, fuel_type_id, price_per_liter, valid_from)
SELECT
    (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Kyiv Central')),
    (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('Diesel')),
    50.20, '2026-01-01'
WHERE NOT EXISTS (
    SELECT 1 FROM fuel_prices
    WHERE station_id = (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Kyiv Central'))
      AND fuel_type_id = (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('Diesel'))
      AND valid_from = '2026-01-01'
);

INSERT INTO fuel_prices (station_id, fuel_type_id, price_per_liter, valid_from)
SELECT
    (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Kyiv North')),
    (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('Petrol 95')),
    51.80, '2026-02-01'
WHERE NOT EXISTS (
    SELECT 1 FROM fuel_prices
    WHERE station_id = (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Kyiv North'))
      AND fuel_type_id = (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('Petrol 95'))
      AND valid_from = '2026-02-01'
);

INSERT INTO fuel_prices (station_id, fuel_type_id, price_per_liter, valid_from)
SELECT
    (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Kyiv North')),
    (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('LPG')),
    28.00, '2026-02-01'
WHERE NOT EXISTS (
    SELECT 1 FROM fuel_prices
    WHERE station_id = (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Kyiv North'))
      AND fuel_type_id = (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('LPG'))
      AND valid_from = '2026-02-01'
);

INSERT INTO fuel_prices (station_id, fuel_type_id, price_per_liter, valid_from)
SELECT
    (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Lviv Main')),
    (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('Petrol 98')),
    58.00, '2026-01-15'
WHERE NOT EXISTS (
    SELECT 1 FROM fuel_prices
    WHERE station_id = (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Lviv Main'))
      AND fuel_type_id = (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('Petrol 98'))
      AND valid_from = '2026-01-15'
);

INSERT INTO fuel_prices (station_id, fuel_type_id, price_per_liter, valid_from)
SELECT
    (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Odesa Port')),
    (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('Diesel')),
    49.90, '2026-03-01'
WHERE NOT EXISTS (
    SELECT 1 FROM fuel_prices
    WHERE station_id = (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Odesa Port'))
      AND fuel_type_id = (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('Diesel'))
      AND valid_from = '2026-03-01'
);

INSERT INTO fuel_prices (station_id, fuel_type_id, price_per_liter, valid_from)
SELECT
    (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Dnipro West')),
    (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('E10')),
    48.50, '2026-02-15'
WHERE NOT EXISTS (
    SELECT 1 FROM fuel_prices
    WHERE station_id = (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Dnipro West'))
      AND fuel_type_id = (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('E10'))
      AND valid_from = '2026-02-15'
);

INSERT INTO fuel_prices (station_id, fuel_type_id, price_per_liter, valid_from)
SELECT
    (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Poltava South')),
    (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('Petrol 95')),
    51.00, '2026-03-10'
WHERE NOT EXISTS (
    SELECT 1 FROM fuel_prices
    WHERE station_id = (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Poltava South'))
      AND fuel_type_id = (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('Petrol 95'))
      AND valid_from = '2026-03-10'
);


-- --- customers ---
INSERT INTO customers (first_name, last_name, email, phone, registered_on)
SELECT 'Anna', 'Marchenko', 'anna.marchenko@email.com', '+380991112233', '2026-01-10'
WHERE NOT EXISTS (SELECT 1 FROM customers WHERE lower(email) = lower('anna.marchenko@email.com'));

INSERT INTO customers (first_name, last_name, email, phone, registered_on)
SELECT 'Bohdan', 'Lysenko', 'bohdan.lysenko@email.com', '+380992223344', '2026-01-20'
WHERE NOT EXISTS (SELECT 1 FROM customers WHERE lower(email) = lower('bohdan.lysenko@email.com'));

INSERT INTO customers (first_name, last_name, email, phone, registered_on)
SELECT 'Oksana', 'Rudenko', 'oksana.rudenko@email.com', '+380993334455', '2026-02-05'
WHERE NOT EXISTS (SELECT 1 FROM customers WHERE lower(email) = lower('oksana.rudenko@email.com'));

INSERT INTO customers (first_name, last_name, email, phone, registered_on)
SELECT 'Mykola', 'Savchenko', 'mykola.savchenko@email.com', '+380994445566', '2026-02-15'
WHERE NOT EXISTS (SELECT 1 FROM customers WHERE lower(email) = lower('mykola.savchenko@email.com'));

INSERT INTO customers (first_name, last_name, email, phone, registered_on)
SELECT 'Yulia', 'Tkachenko', 'yulia.tkachenko@email.com', '+380995556677', '2026-03-01'
WHERE NOT EXISTS (SELECT 1 FROM customers WHERE lower(email) = lower('yulia.tkachenko@email.com'));

INSERT INTO customers (first_name, last_name, email, phone, registered_on)
SELECT 'Pavlo', 'Moroz', 'pavlo.moroz@email.com', '+380996667788', '2026-03-15'
WHERE NOT EXISTS (SELECT 1 FROM customers WHERE lower(email) = lower('pavlo.moroz@email.com'));

INSERT INTO customers (first_name, last_name, email, phone, registered_on)
SELECT 'Larysa', 'Hrytsenko', 'larysa.hrytsenko@email.com', '+380997778899', '2026-04-01'
WHERE NOT EXISTS (SELECT 1 FROM customers WHERE lower(email) = lower('larysa.hrytsenko@email.com'));

INSERT INTO customers (first_name, last_name, email, phone, registered_on)
SELECT 'Andrii', 'Karpenko', 'andrii.karpenko@email.com', '+380998889900', '2026-04-10'
WHERE NOT EXISTS (SELECT 1 FROM customers WHERE lower(email) = lower('andrii.karpenko@email.com'));


-- --- transactions ---
-- I use subqueries everywhere instead of hardcoded IDs.
-- This makes the script work on any database, not just mine.
INSERT INTO transactions (station_id, customer_id, fuel_type_id, liters, total_amount, transaction_date, payment_method)
SELECT
    (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Kyiv Central')),
    (SELECT customer_id FROM customers WHERE lower(email) = lower('anna.marchenko@email.com')),
    (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('Petrol 95')),
    40.00, 2100.00, '2026-01-25', 'card'
WHERE NOT EXISTS (
    SELECT 1 FROM transactions
    WHERE customer_id = (SELECT customer_id FROM customers WHERE lower(email) = lower('anna.marchenko@email.com'))
      AND transaction_date = '2026-01-25'
      AND station_id = (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Kyiv Central'))
      AND fuel_type_id = (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('Petrol 95'))
);

INSERT INTO transactions (station_id, customer_id, fuel_type_id, liters, total_amount, transaction_date, payment_method)
SELECT
    (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Kyiv North')),
    (SELECT customer_id FROM customers WHERE lower(email) = lower('bohdan.lysenko@email.com')),
    (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('Diesel')),
    60.00, 3012.00, '2026-02-03', 'cash'
WHERE NOT EXISTS (
    SELECT 1 FROM transactions
    WHERE customer_id = (SELECT customer_id FROM customers WHERE lower(email) = lower('bohdan.lysenko@email.com'))
      AND transaction_date = '2026-02-03'
      AND station_id = (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Kyiv North'))
      AND fuel_type_id = (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('Diesel'))
);

INSERT INTO transactions (station_id, customer_id, fuel_type_id, liters, total_amount, transaction_date, payment_method)
SELECT
    (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Lviv Main')),
    (SELECT customer_id FROM customers WHERE lower(email) = lower('oksana.rudenko@email.com')),
    (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('Petrol 98')),
    35.00, 2030.00, '2026-02-10', 'app'
WHERE NOT EXISTS (
    SELECT 1 FROM transactions
    WHERE customer_id = (SELECT customer_id FROM customers WHERE lower(email) = lower('oksana.rudenko@email.com'))
      AND transaction_date = '2026-02-10'
      AND station_id = (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Lviv Main'))
      AND fuel_type_id = (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('Petrol 98'))
);

INSERT INTO transactions (station_id, customer_id, fuel_type_id, liters, total_amount, transaction_date, payment_method)
SELECT
    (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Odesa Port')),
    (SELECT customer_id FROM customers WHERE lower(email) = lower('mykola.savchenko@email.com')),
    (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('Diesel')),
    80.00, 3992.00, '2026-02-20', 'card'
WHERE NOT EXISTS (
    SELECT 1 FROM transactions
    WHERE customer_id = (SELECT customer_id FROM customers WHERE lower(email) = lower('mykola.savchenko@email.com'))
      AND transaction_date = '2026-02-20'
      AND station_id = (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Odesa Port'))
      AND fuel_type_id = (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('Diesel'))
);

INSERT INTO transactions (station_id, customer_id, fuel_type_id, liters, total_amount, transaction_date, payment_method)
SELECT
    (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Kyiv Central')),
    (SELECT customer_id FROM customers WHERE lower(email) = lower('yulia.tkachenko@email.com')),
    (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('LPG')),
    50.00, 1400.00, '2026-03-05', 'cash'
WHERE NOT EXISTS (
    SELECT 1 FROM transactions
    WHERE customer_id = (SELECT customer_id FROM customers WHERE lower(email) = lower('yulia.tkachenko@email.com'))
      AND transaction_date = '2026-03-05'
      AND station_id = (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Kyiv Central'))
      AND fuel_type_id = (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('LPG'))
);

INSERT INTO transactions (station_id, customer_id, fuel_type_id, liters, total_amount, transaction_date, payment_method)
SELECT
    (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Dnipro West')),
    (SELECT customer_id FROM customers WHERE lower(email) = lower('pavlo.moroz@email.com')),
    (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('E10')),
    45.00, 2182.50, '2026-03-18', 'app'
WHERE NOT EXISTS (
    SELECT 1 FROM transactions
    WHERE customer_id = (SELECT customer_id FROM customers WHERE lower(email) = lower('pavlo.moroz@email.com'))
      AND transaction_date = '2026-03-18'
      AND station_id = (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Dnipro West'))
      AND fuel_type_id = (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('E10'))
);

INSERT INTO transactions (station_id, customer_id, fuel_type_id, liters, total_amount, transaction_date, payment_method)
SELECT
    (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Poltava South')),
    (SELECT customer_id FROM customers WHERE lower(email) = lower('larysa.hrytsenko@email.com')),
    (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('Petrol 95')),
    30.00, 1530.00, '2026-04-02', 'card'
WHERE NOT EXISTS (
    SELECT 1 FROM transactions
    WHERE customer_id = (SELECT customer_id FROM customers WHERE lower(email) = lower('larysa.hrytsenko@email.com'))
      AND transaction_date = '2026-04-02'
      AND station_id = (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Poltava South'))
      AND fuel_type_id = (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('Petrol 95'))
);

INSERT INTO transactions (station_id, customer_id, fuel_type_id, liters, total_amount, transaction_date, payment_method)
SELECT
    (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Kyiv Central')),
    (SELECT customer_id FROM customers WHERE lower(email) = lower('andrii.karpenko@email.com')),
    (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('Petrol 95')),
    55.00, 2887.50, '2026-04-15', 'app'
WHERE NOT EXISTS (
    SELECT 1 FROM transactions
    WHERE customer_id = (SELECT customer_id FROM customers WHERE lower(email) = lower('andrii.karpenko@email.com'))
      AND transaction_date = '2026-04-15'
      AND station_id = (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Kyiv Central'))
      AND fuel_type_id = (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('Petrol 95'))
);

INSERT INTO transactions (station_id, customer_id, fuel_type_id, liters, total_amount, transaction_date, payment_method)
SELECT
    (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Lviv Main')),
    (SELECT customer_id FROM customers WHERE lower(email) = lower('anna.marchenko@email.com')),
    (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('Diesel')),
    70.00, 3514.00, '2026-03-22', 'card'
WHERE NOT EXISTS (
    SELECT 1 FROM transactions
    WHERE customer_id = (SELECT customer_id FROM customers WHERE lower(email) = lower('anna.marchenko@email.com'))
      AND transaction_date = '2026-03-22'
      AND station_id = (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Lviv Main'))
      AND fuel_type_id = (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('Diesel'))
);

INSERT INTO transactions (station_id, customer_id, fuel_type_id, liters, total_amount, transaction_date, payment_method)
SELECT
    (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Kyiv North')),
    (SELECT customer_id FROM customers WHERE lower(email) = lower('bohdan.lysenko@email.com')),
    (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('LPG')),
    90.00, 2520.00, '2026-04-08', 'cash'
WHERE NOT EXISTS (
    SELECT 1 FROM transactions
    WHERE customer_id = (SELECT customer_id FROM customers WHERE lower(email) = lower('bohdan.lysenko@email.com'))
      AND transaction_date = '2026-04-08'
      AND station_id = (SELECT station_id FROM stations WHERE lower(name) = lower('FSN Station Kyiv North'))
      AND fuel_type_id = (SELECT fuel_type_id FROM fuel_types WHERE lower(name) = lower('LPG'))
);


COMMIT;


-- =============================================================================
-- PART 5: FUNCTIONS
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Function 5.1: update_employee_column
-- This function updates one column in one row of the employees table.
-- It takes: the primary key value, the column name, and the new value.
-- I use EXECUTE with format() to build dynamic SQL safely.
-- I chose this approach because the task says the column name is a parameter —
-- so I cannot write a normal UPDATE without dynamic SQL.
-- I also check the column name against a whitelist to prevent SQL injection.
-- All values come in as TEXT and are cast to the right type inside the query.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fsn.update_employee_column(
    p_employee_id INT,
    p_column_name TEXT,
    p_new_value   TEXT
)
RETURNS TEXT
LANGUAGE plpgsql
AS $$
DECLARE
    v_rows_updated INT;
    v_cast_type    TEXT;
BEGIN
    -- I check that the column name is one of the allowed columns.
    -- This prevents SQL injection — we never let users put any random
    -- text into a column name in a dynamic query.
    -- I also keep the correct SQL type for each column so the cast works.
    CASE p_column_name
        WHEN 'first_name'  THEN v_cast_type := 'VARCHAR';
        WHEN 'last_name'   THEN v_cast_type := 'VARCHAR';
        WHEN 'position'    THEN v_cast_type := 'VARCHAR';
        WHEN 'salary'      THEN v_cast_type := 'NUMERIC';
        WHEN 'hire_date'   THEN v_cast_type := 'DATE';
        ELSE
            RETURN 'Error: column "' || p_column_name || '" is not allowed to update.';
    END CASE;

    -- Build and run the dynamic UPDATE statement.
    -- format() with %I safely quotes the column name as an identifier.
    -- I cast p_new_value to the right type so PostgreSQL accepts the value.
    EXECUTE format(
        'UPDATE fsn.employees SET %I = $1::%s WHERE employee_id = $2',
        p_column_name,
        v_cast_type
    )
    USING p_new_value, p_employee_id;

    GET DIAGNOSTICS v_rows_updated = ROW_COUNT;

    IF v_rows_updated = 0 THEN
        RETURN 'No rows updated. Check if employee_id = ' || p_employee_id || ' exists.';
    END IF;

    RETURN 'Success: employee ' || p_employee_id || ' updated. Column: ' || p_column_name;
END;
$$;

-- Example usage (commented out so it does not run automatically):
-- SELECT fsn.update_employee_column(1, 'position', 'Senior Manager');
-- SELECT fsn.update_employee_column(1, 'salary', '35000');


-- -----------------------------------------------------------------------------
-- Function 5.2: add_transaction
-- This function adds a new fuel purchase transaction.
-- All foreign keys are resolved by natural keys (names/emails),
-- not hardcoded IDs. This makes the function universal.
-- The function returns a text message to confirm the insert worked.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fsn.add_transaction(
    p_station_name     TEXT,
    p_customer_email   TEXT,
    p_fuel_type_name   TEXT,
    p_liters           NUMERIC,
    p_total_amount     NUMERIC,
    p_transaction_date DATE,
    p_payment_method   TEXT
)
RETURNS TEXT
LANGUAGE plpgsql
AS $$
DECLARE
    v_station_id    INT;
    v_customer_id   INT;
    v_fuel_type_id  INT;
    v_new_id        INT;
BEGIN
    -- Resolve station by name (case insensitive).
    SELECT station_id INTO v_station_id
    FROM fsn.stations
    WHERE lower(name) = lower(p_station_name);

    IF v_station_id IS NULL THEN
        RETURN 'Error: station "' || p_station_name || '" not found.';
    END IF;

    -- Resolve customer by email (case insensitive).
    SELECT customer_id INTO v_customer_id
    FROM fsn.customers
    WHERE lower(email) = lower(p_customer_email);

    IF v_customer_id IS NULL THEN
        RETURN 'Error: customer with email "' || p_customer_email || '" not found.';
    END IF;

    -- Resolve fuel type by name (case insensitive).
    SELECT fuel_type_id INTO v_fuel_type_id
    FROM fsn.fuel_types
    WHERE lower(name) = lower(p_fuel_type_name);

    IF v_fuel_type_id IS NULL THEN
        RETURN 'Error: fuel type "' || p_fuel_type_name || '" not found.';
    END IF;

    -- Insert the new transaction. The ID is generated by the database.
    INSERT INTO fsn.transactions
        (station_id, customer_id, fuel_type_id, liters, total_amount, transaction_date, payment_method)
    VALUES
        (v_station_id, v_customer_id, v_fuel_type_id, p_liters, p_total_amount, p_transaction_date, p_payment_method)
    RETURNING transaction_id INTO v_new_id;

    RETURN 'Success: new transaction created with ID = ' || v_new_id || '.';
END;
$$;

-- Example usage (commented out so it does not run automatically):
-- SELECT fsn.add_transaction(
--     'FSN Station Kyiv Central',
--     'anna.marchenko@email.com',
--     'Petrol 95',
--     45.00,
--     2362.50,
--     '2026-04-20',
--     'card'
-- );


-- =============================================================================
-- PART 6: VIEW - Analytics for the last quarter in the database
-- This view shows sales analytics grouped by station and fuel type.
-- "Last quarter" means the most recent 3-month period found in the data.
-- I use a CTE to find the last quarter dynamically — no hardcoded dates.
-- I exclude surrogate keys and duplicate fields as required.
-- =============================================================================
CREATE OR REPLACE VIEW fsn.vw_last_quarter_analytics AS
WITH last_quarter AS (
    -- Find the start of the latest quarter that exists in transactions.
    -- DATE_TRUNC('quarter', ...) rounds a date down to the first day of that quarter.
    SELECT DATE_TRUNC('quarter', MAX(transaction_date))::DATE AS quarter_start
    FROM fsn.transactions
),
quarter_data AS (
    SELECT
        t.transaction_date,
        s.name           AS station_name,
        r.name           AS region_name,
        ft.name          AS fuel_type,
        t.liters,
        t.total_amount,
        t.payment_method,
        c.first_name     AS customer_first_name,
        c.last_name      AS customer_last_name
    FROM fsn.transactions t
    JOIN fsn.stations    s  ON t.station_id    = s.station_id
    JOIN fsn.regions     r  ON s.region_id     = r.region_id
    JOIN fsn.fuel_types  ft ON t.fuel_type_id  = ft.fuel_type_id
    JOIN fsn.customers   c  ON t.customer_id   = c.customer_id
    WHERE t.transaction_date >= (SELECT quarter_start FROM last_quarter)
      AND t.transaction_date <  (SELECT quarter_start FROM last_quarter) + INTERVAL '3 months'
)
SELECT
    station_name,
    region_name,
    fuel_type,
    COUNT(*)                   AS total_transactions,
    SUM(liters)                AS total_liters_sold,
    SUM(total_amount)          AS total_revenue,
    ROUND(AVG(total_amount), 2) AS avg_transaction_amount,
    -- Show how many people paid by each method.
    COUNT(*) FILTER (WHERE lower(payment_method) = 'card') AS paid_by_card,
    COUNT(*) FILTER (WHERE lower(payment_method) = 'cash') AS paid_by_cash,
    COUNT(*) FILTER (WHERE lower(payment_method) = 'app')  AS paid_by_app
FROM quarter_data
GROUP BY station_name, region_name, fuel_type
ORDER BY total_revenue DESC;


-- =============================================================================
-- PART 7: DCL - READ-ONLY ROLE FOR MANAGER
-- I create a role that can only SELECT from tables.
-- I follow security best practices:
--   - No superuser rights
--   - No create table or create schema rights
--   - Only SELECT on the specific schema, not the whole database
--
-- Note: GRANT cannot run inside a plain DO $$ block in PostgreSQL.
-- To put role creation AND grants in one single transaction,
-- I use a function with SECURITY DEFINER.
-- Inside a function, GRANT works correctly.
-- This is the same approach used in the DCL homework.
-- =============================================================================

-- Step 1: Create a helper function that creates the role and grants all rights.
-- SECURITY DEFINER means the function runs with the rights of the owner (superuser),
-- so GRANT works correctly inside it.
CREATE OR REPLACE FUNCTION fsn.create_manager_role(
    p_role_name TEXT
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
    -- Only create the role if it does not exist yet.
    -- This makes the script safe to run many times.
    IF NOT EXISTS (
        SELECT 1 FROM pg_roles WHERE rolname = p_role_name
    ) THEN
        -- Create the role dynamically using the name from the parameter.
        -- We use EXECUTE so the role name is not hardcoded.
        EXECUTE format(
            'CREATE ROLE %I
                LOGIN
                NOSUPERUSER
                NOCREATEDB
                NOCREATEROLE
                NOINHERIT
                PASSWORD ''ReadOnly#2026!''',
            p_role_name
        );

        -- Allow the role to see and use the fsn schema.
        EXECUTE format(
            'GRANT USAGE ON SCHEMA fsn TO %I', p_role_name
        );

        -- Allow SELECT on all current tables in the fsn schema.
        EXECUTE format(
            'GRANT SELECT ON ALL TABLES IN SCHEMA fsn TO %I', p_role_name
        );

        -- Allow the role to read sequences (needed for IDENTITY columns).
        EXECUTE format(
            'GRANT USAGE ON ALL SEQUENCES IN SCHEMA fsn TO %I', p_role_name
        );

        RAISE NOTICE 'Role % created and all permissions granted.', p_role_name;
    ELSE
        RAISE NOTICE 'Role % already exists. Skipping.', p_role_name;
    END IF;
END;
$$;

-- Step 2: Call the function to create the manager role.
-- The role name comes from the database logic, not hardcoded in the main script.
-- This is the same pattern the reviewer asked for in the DCL homework.
SELECT fsn.create_manager_role('fsn_manager_readonly');

-- Step 3: Allow SELECT on any NEW tables added to the schema in the future.
-- ALTER DEFAULT PRIVILEGES cannot run inside a function in PostgreSQL,
-- so this one statement stays outside. We add a comment to explain why.
-- This is a known PostgreSQL limitation — not a design choice.
ALTER DEFAULT PRIVILEGES IN SCHEMA fsn
    GRANT SELECT ON TABLES TO fsn_manager_readonly;

-- =============================================================================
-- END OF SCRIPT
-- =============================================================================
