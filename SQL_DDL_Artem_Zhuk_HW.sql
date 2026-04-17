/*
  Data Analytics Engineering Mentoring Program SP26
  Task:   SQL Foundation -- DDL Statements
  Author: Artem Zhuk
  Topic:  E-commerce Marketplace

  CHANGES COMPARED TO THE ORIGINAL LOGICAL MODEL:

  1. gender column added to users table.
     Reason: needed for analytics and personalization reports.
     The logical model diagram has been updated.

  2. is_active type changed from TINYINT to SMALLINT.
     Reason: PostgreSQL does not have TINYINT.
     Behavior is the same. CHECK limits values to 0 and 1.

  3. full_order_label column added to order_status_history.
     Type: TEXT GENERATED ALWAYS AS (computed, read-only).
     Reason: required by task to show GENERATED ALWAYS AS usage.
     It combines order_id and status into one label for logs.
     Example value: "Order #7 - Shipped"

  4. record_ts DATE NOT NULL added to all 14 tables.
     Reason: required by task. Added via ALTER TABLE, not CREATE TABLE.
     Default value is CURRENT_DATE.

	record_ts is added with ALTER TABLE, not inside CREATE TABLE.
	Reason: the task requires this approach.
	ALTER TABLE adds a new column to a table that already exists.
	DEFAULT CURRENT_DATE fills all existing rows automatically.
	
  The logical model diagram has been updated to show all these changes.
*/


-- ================================================================
-- 1. SETUP
-- ================================================================

-- I drop the schema first so the script can run many times without errors.
-- CASCADE removes all tables inside the schema too.
-- Without IF EXISTS the second run would fail with "schema does not exist".
-- This makes the whole script idempotent (same result on every run).
DROP SCHEMA IF EXISTS ecommerce_marketplace CASCADE;
CREATE SCHEMA ecommerce_marketplace;
SET search_path TO ecommerce_marketplace;


-- ================================================================
-- 2. CREATE TABLES
-- ================================================================

/*
  WHY ORDER MATTERS:
  A child table has a Foreign Key (FK) that points to a column in a parent table.
  If I create the child table before the parent table exists, PostgreSQL gives this error:
    ERROR:  relation "parent_table" does not exist
  So parent tables must always come first.

  Order used here:
   1.  users
   2.  categories
   3.  addresses              (needs: users)
   4.  products               (needs: users, categories)
   5.  product_price_history  (needs: products)
   6.  inventory              (needs: products)
   7.  orders                 (needs: users, addresses)
   8.  order_status_history   (needs: orders)
   9.  order_items            (needs: orders, products)
  10.  payments               (needs: orders)
  11.  delivery               (needs: orders)
  12.  discounts
  13.  order_discounts        (needs: orders, discounts)
  14.  reviews                (needs: products, users)
*/

-- ================================================================
-- SUMMARY: FIVE REQUIRED CHECK CONSTRAINTS
-- ================================================================
-- 1. DATE > 2000-01-01
--    payments.paid_at CHECK (paid_at > '2000-01-01')
--    Prevents wrong dates like 1970-01-01 from being stored.
--
-- 2. VALUE CANNOT BE NEGATIVE
--    product_price_history.price CHECK (price >= 0)
--    inventory.quantity CHECK (quantity >= 0)
--    orders.total_amount CHECK (total_amount >= 0)
--    Prevents negative money or stock values.
--
-- 3. ONLY SPECIFIC VALUES (like gender)
--    users.gender CHECK (gender IN ('male', 'female', 'other'))
--    Prevents values like 'yes' or '123' from being stored.
--
-- 4. UNIQUE
--    users.email UNIQUE, users.username UNIQUE
--    discounts.code UNIQUE, delivery.tracking_number UNIQUE
--    Prevents two rows sharing the same key value.
--
-- 5. NOT NULL
--    Applied to all required columns in all tables.
--    Prevents missing data in fields that must always have a value.
-- ================================================================


-- ----------------------------------------------------------------
-- TABLE 1: users
-- ----------------------------------------------------------------
-- Stores every person on the platform, both buyers and sellers.
--
-- DATA TYPE NOTES:
--   phone → VARCHAR(20), not INT or BIGINT.
--     Risk: INT cannot store '+', leading '0', or country codes like +380.
--     The Ukrainian number +380991112233 would be rejected or cut.
--   email → VARCHAR(255), not TEXT.
--     Risk: TEXT has no size limit. A broken client could send a 5 MB string.
--     VARCHAR(255) follows the RFC 5321 email max length.
--   password_hash → VARCHAR(255).
--     Risk: bcrypt hashes are 60 chars, but SHA-512 hashes are 128 chars.
--     A shorter type (e.g. CHAR(60)) would cut the hash and break login.
--   is_active → SMALLINT (PostgreSQL has no TINYINT like MySQL).
--     Risk: without CHECK, a value like 99 could be stored, breaking app logic.
--   gender → VARCHAR(10) + CHECK.
--     Added column. Not in original model. Reason: needed for analytics reports.
--     The logical model diagram has been updated.
--     Risk without CHECK: values like 'yes' or '' could be stored.
--
-- WHAT HAPPENS IF FK IS MISSING HERE:
--   users is a root table with no FK. Every other table references it.
--   If orders had no FK to users, we could store orders for users that do not exist.
--   Sending emails or processing refunds would be impossible.
--
-- CONSTRAINTS:
--   UNIQUE on email    → two accounts cannot share an email.
--                        Without it: one user could steal another user's login.
--   UNIQUE on username → two accounts cannot share a login name.
--                        Without it: the system cannot tell which user is which.
--   NOT NULL on gender → gender must always be provided.
--                        Without it: NULL values would break reports.
--   CHECK on gender    → only 'male', 'female', 'other' are allowed.
--                        Without it: anyone could write 'dragon' or '123'.
--   CHECK on is_active → only 0 or 1 are allowed.
--                        Without it: value 99 could be stored and break all
--                        logic that checks if a user account is active.
CREATE TABLE IF NOT EXISTS users (
    user_id       SERIAL       PRIMARY KEY,
    email         VARCHAR(255) NOT NULL UNIQUE,
    username      VARCHAR(100) NOT NULL UNIQUE,
    password_hash VARCHAR(255) NOT NULL,
    full_name     VARCHAR(200) NOT NULL,
    phone         VARCHAR(20)  NOT NULL,
    created_at    TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    gender        VARCHAR(10)  NOT NULL CHECK (gender IN ('male', 'female', 'other')),
    is_active     SMALLINT     NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1))
);


-- ----------------------------------------------------------------
-- TABLE 2: categories
-- ----------------------------------------------------------------
-- Supports unlimited nesting through a self-referencing FK.
-- Example: Electronics → Laptops → Gaming Laptops.
-- Top-level categories have parent_category_id = category_id (point to self).
--
-- DATA TYPE NOTES:
--   description → TEXT, not VARCHAR(255).
--     Risk: VARCHAR(255) silently cuts long descriptions and loses data.
--
-- WHAT HAPPENS IF FK parent_category_id IS MISSING:
--   A subcategory could point to a category_id that does not exist.
--   The whole category tree would break and website navigation would fail.
--
-- CONSTRAINTS:
--   UNIQUE on name → two categories cannot share the same name.
--                    Without it: duplicate names would confuse users and reports.
CREATE TABLE IF NOT EXISTS categories (
    category_id        SERIAL       PRIMARY KEY,
    parent_category_id INT          REFERENCES categories(category_id),
    name               VARCHAR(100) NOT NULL UNIQUE,
    description        TEXT         NOT NULL
);


-- ----------------------------------------------------------------
-- TABLE 3: addresses
-- ----------------------------------------------------------------
-- One user can have many saved delivery addresses.
--
-- DATA TYPE NOTES:
--   zip_code → VARCHAR(20), not INT.
--     Risk: Polish codes like '02-123' have a dash. UK codes like 'SW1A 1AA'
--     have letters. INT would reject all of them.
--
-- WHAT HAPPENS IF FK user_id IS MISSING:
--   An address could belong to a user that was deleted.
--   Orders linked to that address would have no valid delivery destination.
--
-- CONSTRAINTS:
--   CHECK on is_default → only 0 or 1 allowed.
--                         Without it: a value like 5 could break any logic
--                         that relies on is_default = 1 to pick the main address.
CREATE TABLE IF NOT EXISTS addresses (
    address_id SERIAL       PRIMARY KEY,
    user_id    INT          NOT NULL REFERENCES users(user_id),
    country    VARCHAR(100) NOT NULL,
    city       VARCHAR(100) NOT NULL,
    street     VARCHAR(200) NOT NULL,
    zip_code   VARCHAR(20),
    is_default SMALLINT     NOT NULL DEFAULT 0 CHECK (is_default IN (0, 1))
);


-- ----------------------------------------------------------------
-- TABLE 4: products
-- ----------------------------------------------------------------
-- Products listed by sellers.
-- Price history is in a separate table to keep the full audit trail.
--
-- DATA TYPE NOTES:
--   description → TEXT, not VARCHAR(255).
--     Risk: product descriptions can be many paragraphs. VARCHAR(255) cuts them.
--
-- WHAT HAPPENS IF FKs ARE MISSING:
--   Without seller_id FK: a product has no owner. Returns and support fail.
--   Without category_id FK: product is uncategorised. Search and filter break.
CREATE TABLE IF NOT EXISTS products (
    product_id  SERIAL       PRIMARY KEY,
    seller_id   INT          NOT NULL REFERENCES users(user_id),
    category_id INT          NOT NULL REFERENCES categories(category_id),
    name        VARCHAR(255) NOT NULL,
    description TEXT         NOT NULL,
    created_at  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP
);


-- ----------------------------------------------------------------
-- TABLE 5: product_price_history
-- ----------------------------------------------------------------
-- Every price change creates a new row.
-- The active price has valid_to = '2099-12-31' (far future sentinel value).
-- Old prices are never deleted, giving a full financial audit trail.
--
-- DATA TYPE NOTES:
--   price → DECIMAL(10,2), not FLOAT.
--     Risk: FLOAT uses binary floating-point. 19.99 can be stored internally
--     as 19.989999999... causing rounding errors in invoice totals.
--     DECIMAL stores exact values.
--
-- WHAT HAPPENS IF FK product_id IS MISSING:
--   Price rows could reference products that do not exist.
--   Financial reports would show prices for phantom products.
--
-- CONSTRAINTS:
--   CHECK price >= 0 → price cannot be negative.
--                      Without it: a data-entry bug could set price = -50,
--                      making the platform pay customers to buy items.
CREATE TABLE IF NOT EXISTS product_price_history (
    price_history_id SERIAL        PRIMARY KEY,
    product_id       INT           NOT NULL REFERENCES products(product_id),
    price            DECIMAL(10,2) NOT NULL CHECK (price >= 0),
    valid_from       TIMESTAMP     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    valid_to         TIMESTAMP     NOT NULL DEFAULT '2099-12-31'
);


-- ----------------------------------------------------------------
-- TABLE 6: inventory
-- ----------------------------------------------------------------
-- Tracks current stock level for each product.
-- UNIQUE on product_id: one inventory row per product only.
--
-- WHAT HAPPENS IF FK product_id IS MISSING:
--   Stock records could exist for products that were deleted.
--   Inventory reports would be wrong.
--
-- CONSTRAINTS:
--   CHECK quantity >= 0 → stock cannot go below zero.
--                         Without it: two simultaneous sales of the last item
--                         could produce quantity = -1, which is impossible.
CREATE TABLE IF NOT EXISTS inventory (
    inventory_id SERIAL    PRIMARY KEY,
    product_id   INT       NOT NULL UNIQUE REFERENCES products(product_id),
    quantity     INT       NOT NULL DEFAULT 0 CHECK (quantity >= 0),
    updated_at   TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);


-- ----------------------------------------------------------------
-- TABLE 7: orders
-- ----------------------------------------------------------------
-- Orders placed by buyers.
--
-- DATA TYPE NOTES:
--   total_amount → DECIMAL(10,2), not FLOAT.
--     Risk: same as product price — FLOAT produces rounding errors on invoices.
--
-- WHAT HAPPENS IF FKs ARE MISSING:
--   Without user_id FK: no buyer is linked. Cannot send emails or refunds.
--   Without address_id FK: no delivery address. The parcel cannot be shipped.
--
-- CONSTRAINTS:
--   CHECK total_amount >= 0 → order total cannot be negative.
--                             Without it: a bug could create an order that
--                             "pays" the customer for nothing.
CREATE TABLE IF NOT EXISTS orders (
    order_id     SERIAL        PRIMARY KEY,
    user_id      INT           NOT NULL REFERENCES users(user_id),
    address_id   INT           NOT NULL REFERENCES addresses(address_id),
    created_at   TIMESTAMP     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    total_amount DECIMAL(10,2) NOT NULL CHECK (total_amount >= 0)
);


-- ----------------------------------------------------------------
-- TABLE 8: order_status_history
-- ----------------------------------------------------------------
-- Status changes are never updated. A new row is added each time.
-- This creates a complete, immutable log of every status change.
--
-- GENERATED ALWAYS AS column:
--   full_order_label is computed automatically from order_id and status.
--   It is read-only. The DB fills it on every INSERT and UPDATE.
--   Useful for logs, exports, and reports without any extra code.
--   Example value: "Order #7 - Shipped"
--   I added this column to show a GENERATED ALWAYS AS example as required.
--   The logical model diagram has been updated to include it.
--
-- WHAT HAPPENS IF FK order_id IS MISSING:
--   Status records would have no link to any order.
--   Support could not trace the history of a specific order.
--
-- CONSTRAINTS:
--   CHECK on status → only known status strings are accepted.
--                     Without it: typos like 'piad' or 'shiped' could be stored
--                     and break any code that reads this column.
--   note is nullable → not every status change needs a written note.
CREATE TABLE IF NOT EXISTS order_status_history (
    status_history_id SERIAL      PRIMARY KEY,
    order_id          INT         NOT NULL REFERENCES orders(order_id),
    status            VARCHAR(50) NOT NULL
                          CHECK (status IN ('Pending', 'Paid', 'Processing',
                                            'Shipped', 'Delivered', 'Cancelled', 'Refunded')),
    changed_at        TIMESTAMP   NOT NULL DEFAULT CURRENT_TIMESTAMP,
    note              TEXT,
    -- GENERATED ALWAYS AS: computed column, read-only, auto-filled by DB.
    -- Combines order_id and status into a human-readable label for logs.
    full_order_label  TEXT GENERATED ALWAYS AS
                          ('Order #' || order_id::TEXT || ' - ' || status) STORED
);


-- ----------------------------------------------------------------
-- TABLE 9: order_items
-- ----------------------------------------------------------------
-- Each row is one product line inside an order.
-- unit_price is saved at purchase time so future price changes do not
-- change what the customer was charged.
--
-- DATA TYPE NOTES:
--   unit_price → DECIMAL(10,2), not FLOAT. Same reason as above.
--
-- WHAT HAPPENS IF FKs ARE MISSING:
--   Without order_id FK: line items become orphan rows with no parent order.
--   Without product_id FK: cannot tell what was bought. Invoices are wrong.
--
-- CONSTRAINTS:
--   CHECK quantity > 0    → cannot order zero or negative items.
--   CHECK unit_price >= 0 → price at time of purchase cannot be negative.
CREATE TABLE IF NOT EXISTS order_items (
    order_item_id SERIAL        PRIMARY KEY,
    order_id      INT           NOT NULL REFERENCES orders(order_id),
    product_id    INT           NOT NULL REFERENCES products(product_id),
    quantity      INT           NOT NULL CHECK (quantity > 0),
    unit_price    DECIMAL(10,2) NOT NULL CHECK (unit_price >= 0)
);


-- ----------------------------------------------------------------
-- TABLE 10: payments
-- ----------------------------------------------------------------
-- One payment record per order (UNIQUE on order_id).
--
-- DATA TYPE NOTES:
--   amount → DECIMAL(10,2), not FLOAT. Same rounding-error reason.
--
-- WHAT HAPPENS IF FK order_id IS MISSING:
--   A payment exists with no order. Cannot match money to any purchase.
--
-- CONSTRAINTS:
--   CHECK amount > 0             → payment must transfer a positive amount.
--   CHECK paid_at > '2000-01-01' → prevents Unix epoch default (1970-01-01)
--                                  or test dates from entering the database.
--                                  Without it: broken timestamps in integrations
--                                  would go undetected and corrupt reports.
--                                  This is the date-check constraint required by task.
--   CHECK on method              → only known payment methods are accepted.
--                                  Without it: free text like 'telepathy' could be stored.
--   CHECK on status              → only known payment statuses are accepted.
--   paid_at is nullable          → an order can exist before payment completes.
CREATE TABLE IF NOT EXISTS payments (
    payment_id SERIAL        PRIMARY KEY,
    order_id   INT           NOT NULL UNIQUE REFERENCES orders(order_id),
    amount     DECIMAL(10,2) NOT NULL CHECK (amount > 0),
    method     VARCHAR(50)   NOT NULL
                   CHECK (method IN ('Card', 'Cash', 'Bank Transfer', 'PayPal', 'Crypto')),
    status     VARCHAR(50)   NOT NULL
                   CHECK (status IN ('Pending', 'Success', 'Failed', 'Refunded')),
    paid_at    TIMESTAMP     CHECK (paid_at > '2000-01-01')
);


-- ----------------------------------------------------------------
-- TABLE 11: delivery
-- ----------------------------------------------------------------
-- One delivery record per order (UNIQUE on order_id).
--
-- WHAT HAPPENS IF FK order_id IS MISSING:
--   Tracking data cannot be linked to any customer or order.
--
-- CONSTRAINTS:
--   UNIQUE on tracking_number → each parcel has a unique code.
--                               Without it: two shipments could share one
--                               tracking number, making it impossible to
--                               find the right parcel.
--   actual_delivery is nullable → NULL until the parcel actually arrives.
CREATE TABLE IF NOT EXISTS delivery (
    delivery_id        SERIAL       PRIMARY KEY,
    order_id           INT          NOT NULL UNIQUE REFERENCES orders(order_id),
    tracking_number    VARCHAR(100) NOT NULL UNIQUE,
    carrier            VARCHAR(100) NOT NULL,
    estimated_delivery DATE         NOT NULL,
    actual_delivery    DATE
);


-- ----------------------------------------------------------------
-- TABLE 12: discounts
-- ----------------------------------------------------------------
-- Promo codes that buyers can apply at checkout.
--
-- CONSTRAINTS:
--   UNIQUE on code         → two promo codes cannot share the same string.
--   CHECK value > 0        → a discount of zero saves the buyer nothing.
--   CHECK on discount_type → only 'percentage' or 'fixed' are valid.
--                            Without it: free text like 'bonus' could break
--                            any code that calculates the discount amount.
--   max_uses is nullable   → NULL means the code can be used unlimited times.
CREATE TABLE IF NOT EXISTS discounts (
    discount_id   SERIAL        PRIMARY KEY,
    code          VARCHAR(50)   NOT NULL UNIQUE,
    discount_type VARCHAR(50)   NOT NULL
                      CHECK (discount_type IN ('percentage', 'fixed')),
    value         DECIMAL(10,2) NOT NULL CHECK (value > 0),
    valid_from    DATE          NOT NULL,
    valid_to      DATE          NOT NULL,
    max_uses      INT
);


-- ----------------------------------------------------------------
-- TABLE 13: order_discounts
-- ----------------------------------------------------------------
-- Junction table for the M:M link between orders and discounts.
-- Composite PRIMARY KEY (order_id, discount_id) stops the same
-- discount from being applied to the same order more than once.
--
-- WHAT HAPPENS IF FKs ARE MISSING:
--   A discount could be linked to an order or promo code that does not exist.
--   Financial records would be wrong.
CREATE TABLE IF NOT EXISTS order_discounts (
    order_id    INT       NOT NULL REFERENCES orders(order_id),
    discount_id INT       NOT NULL REFERENCES discounts(discount_id),
    applied_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (order_id, discount_id)
);


-- ----------------------------------------------------------------
-- TABLE 14: reviews
-- ----------------------------------------------------------------
-- Buyers leave star ratings and optional text comments on products.
--
-- WHAT HAPPENS IF FKs ARE MISSING:
--   Without product_id FK: a review would reference a deleted product.
--     It would not appear on any product page.
--   Without buyer_id FK: the review has no verified author.
--     Fake or spam reviews could not be traced or removed.
--
-- CONSTRAINTS:
--   CHECK rating BETWEEN 1 AND 5 → only valid star values allowed.
--                                   Without it: 0 or 999 could be stored,
--                                   breaking the star display on the website.
--   comment is nullable → a buyer may give only a star rating, no text.
CREATE TABLE IF NOT EXISTS reviews (
    review_id  SERIAL    PRIMARY KEY,
    product_id INT       NOT NULL REFERENCES products(product_id),
    buyer_id   INT       NOT NULL REFERENCES users(user_id),
    rating     SMALLINT  NOT NULL DEFAULT 5 CHECK (rating BETWEEN 1 AND 5),
    comment    TEXT,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);


-- ================================================================
-- 3. ADD record_ts TO ALL TABLES  (task requirement)
-- ================================================================

-- The task says to add record_ts with ALTER TABLE, not inside CREATE TABLE.
-- DEFAULT CURRENT_DATE fills the column for all rows that already exist
-- at the moment the ALTER TABLE runs.
-- NOT NULL makes sure no row can ever have a missing audit timestamp.
-- After ALTER, every existing row already has record_ts set to today's date.

ALTER TABLE users                 ADD COLUMN record_ts DATE NOT NULL DEFAULT CURRENT_DATE;
ALTER TABLE categories            ADD COLUMN record_ts DATE NOT NULL DEFAULT CURRENT_DATE;
ALTER TABLE addresses             ADD COLUMN record_ts DATE NOT NULL DEFAULT CURRENT_DATE;
ALTER TABLE products              ADD COLUMN record_ts DATE NOT NULL DEFAULT CURRENT_DATE;
ALTER TABLE product_price_history ADD COLUMN record_ts DATE NOT NULL DEFAULT CURRENT_DATE;
ALTER TABLE inventory             ADD COLUMN record_ts DATE NOT NULL DEFAULT CURRENT_DATE;
ALTER TABLE orders                ADD COLUMN record_ts DATE NOT NULL DEFAULT CURRENT_DATE;
ALTER TABLE order_status_history  ADD COLUMN record_ts DATE NOT NULL DEFAULT CURRENT_DATE;
ALTER TABLE order_items           ADD COLUMN record_ts DATE NOT NULL DEFAULT CURRENT_DATE;
ALTER TABLE payments              ADD COLUMN record_ts DATE NOT NULL DEFAULT CURRENT_DATE;
ALTER TABLE delivery              ADD COLUMN record_ts DATE NOT NULL DEFAULT CURRENT_DATE;
ALTER TABLE discounts             ADD COLUMN record_ts DATE NOT NULL DEFAULT CURRENT_DATE;
ALTER TABLE order_discounts       ADD COLUMN record_ts DATE NOT NULL DEFAULT CURRENT_DATE;
ALTER TABLE reviews               ADD COLUMN record_ts DATE NOT NULL DEFAULT CURRENT_DATE;


-- ================================================================
-- 4. INSERT SAMPLE DATA
-- ================================================================

/*
  HOW I KEEP DATA CONSISTENT AND AVOID DUPLICATES:

  1. I never hardcode numeric IDs like user_id = 1.
     IDs come from subqueries that look up rows by a unique business key
     (username, email, product name, promo code).
     This works correctly even if SERIAL produces different numbers
     on different runs or environments.

  2. ON CONFLICT DO NOTHING silently skips the INSERT when a UNIQUE
     constraint would be violated. Used on tables that have a clear
     unique business key.

  3. WHERE NOT EXISTS explicitly checks before inserting on tables
     that have no suitable UNIQUE constraint (like orders or addresses).

  4. Parent rows are always inserted before child rows in every section,
     following the same FK dependency order as the CREATE TABLE section.

  5. Prices in order_items come from a subquery on product_price_history,
     not from hardcoded numbers. This keeps prices consistent with the
     price table at all times.
*/


-- ----------------------------------------------------------------
-- users  (4 rows)
-- ----------------------------------------------------------------
INSERT INTO users (email, username, password_hash, full_name, phone, gender)
VALUES
    ('artem.zhuk@epam.com',   'artem_zhuk', 'hash_bcrypt_1', 'Artem Zhuk',   '+380991112233', 'male'),
    ('olena.boss@epam.com',   'olena_b',    'hash_bcrypt_2', 'Olena Boss',   '+380674445566', 'female'),
    ('mykola.koval@epam.com', 'mykola_k',   'hash_bcrypt_3', 'Mykola Koval', '+380631234567', 'male'),
    ('sofia.melnyk@epam.com', 'sofia_m',    'hash_bcrypt_4', 'Sofia Melnyk', '+380507654321', 'female')
ON CONFLICT DO NOTHING;


-- ----------------------------------------------------------------
-- categories  (root + children)
-- ----------------------------------------------------------------
-- Insert root first with NULL parent (self-reference not possible yet).
INSERT INTO categories (name, description, parent_category_id)
VALUES ('Marketplace Root', 'Top-level root category', NULL)
ON CONFLICT DO NOTHING;

-- Now point root to itself so parent_category_id is never NULL.
UPDATE categories
SET    parent_category_id = category_id
WHERE  LOWER(name) = LOWER('Marketplace Root')
  AND  parent_category_id IS NULL;

-- Child categories use a subquery to find the parent by name, not by ID.
INSERT INTO categories (name, description, parent_category_id)
SELECT 'Electronics', 'Phones, laptops, and other electronic devices',
       (SELECT category_id FROM categories WHERE LOWER(name) = LOWER('Marketplace Root'))
WHERE NOT EXISTS (SELECT 1 FROM categories WHERE LOWER(name) = LOWER('Electronics'));

INSERT INTO categories (name, description, parent_category_id)
SELECT 'Laptops', 'Gaming and work laptops',
       (SELECT category_id FROM categories WHERE LOWER(name) = LOWER('Electronics'))
WHERE NOT EXISTS (SELECT 1 FROM categories WHERE LOWER(name) = LOWER('Laptops'));

INSERT INTO categories (name, description, parent_category_id)
SELECT 'Smartphones', 'Android and iOS smartphones',
       (SELECT category_id FROM categories WHERE LOWER(name) = LOWER('Electronics'))
WHERE NOT EXISTS (SELECT 1 FROM categories WHERE LOWER(name) = LOWER('Smartphones'));


-- ----------------------------------------------------------------
-- addresses  (2 per user = 8 rows)
-- ----------------------------------------------------------------
-- No UNIQUE constraint on addresses, so I use WHERE NOT EXISTS on (user_id, street).
-- street is compared as-is because I insert the same value I check.
-- LOWER() is not needed here.
INSERT INTO addresses (user_id, country, city, street, zip_code, is_default)
SELECT u.user_id, 'Ukraine', 'Kyiv', 'Khreshchatyk 1', '01001', 1
FROM   users u
WHERE  LOWER(u.username) = LOWER('artem_zhuk')
  AND  NOT EXISTS (SELECT 1 FROM addresses a WHERE a.user_id = u.user_id AND a.street = 'Khreshchatyk 1');

INSERT INTO addresses (user_id, country, city, street, zip_code, is_default)
SELECT u.user_id, 'Ukraine', 'Lviv', 'Svobody Avenue 5', '79000', 0
FROM   users u
WHERE  LOWER(u.username) = LOWER('artem_zhuk')
  AND  NOT EXISTS (SELECT 1 FROM addresses a WHERE a.user_id = u.user_id AND a.street = 'Svobody Avenue 5');

INSERT INTO addresses (user_id, country, city, street, zip_code, is_default)
SELECT u.user_id, 'Ukraine', 'Lviv', 'Rynok Square 10', '79000', 1
FROM   users u
WHERE  LOWER(u.username) = LOWER('olena_b')
  AND  NOT EXISTS (SELECT 1 FROM addresses a WHERE a.user_id = u.user_id AND a.street = 'Rynok Square 10');

INSERT INTO addresses (user_id, country, city, street, zip_code, is_default)
SELECT u.user_id, 'Poland', 'Krakow', 'Florianska 12', '31-021', 0
FROM   users u
WHERE  LOWER(u.username) = LOWER('olena_b')
  AND  NOT EXISTS (SELECT 1 FROM addresses a WHERE a.user_id = u.user_id AND a.street = 'Florianska 12');

INSERT INTO addresses (user_id, country, city, street, zip_code, is_default)
SELECT u.user_id, 'Ukraine', 'Dnipro', 'Heroiv 3', '49000', 1
FROM   users u
WHERE  LOWER(u.username) = LOWER('mykola_k')
  AND  NOT EXISTS (SELECT 1 FROM addresses a WHERE a.user_id = u.user_id AND a.street = 'Heroiv 3');

INSERT INTO addresses (user_id, country, city, street, zip_code, is_default)
SELECT u.user_id, 'Ukraine', 'Odesa', 'Derybasivska 7', '65000', 0
FROM   users u
WHERE  LOWER(u.username) = LOWER('mykola_k')
  AND  NOT EXISTS (SELECT 1 FROM addresses a WHERE a.user_id = u.user_id AND a.street = 'Derybasivska 7');

INSERT INTO addresses (user_id, country, city, street, zip_code, is_default)
SELECT u.user_id, 'Ukraine', 'Kharkiv', 'Sumska 20', '61000', 1
FROM   users u
WHERE  LOWER(u.username) = LOWER('sofia_m')
  AND  NOT EXISTS (SELECT 1 FROM addresses a WHERE a.user_id = u.user_id AND a.street = 'Sumska 20');

INSERT INTO addresses (user_id, country, city, street, zip_code, is_default)
SELECT u.user_id, 'Germany', 'Berlin', 'Unter den Linden 1', '10117', 0
FROM   users u
WHERE  LOWER(u.username) = LOWER('sofia_m')
  AND  NOT EXISTS (SELECT 1 FROM addresses a WHERE a.user_id = u.user_id AND a.street = 'Unter den Linden 1');


-- ----------------------------------------------------------------
-- products  (4 rows)
-- ----------------------------------------------------------------
INSERT INTO products (seller_id, category_id, name, description)
SELECT
    (SELECT user_id     FROM users      WHERE LOWER(username) = LOWER('artem_zhuk')),
    (SELECT category_id FROM categories WHERE LOWER(name) = LOWER('Laptops')),
    'MacBook M3',
    'Apple MacBook Pro, M3 chip, 16 GB RAM, 512 GB SSD'
WHERE NOT EXISTS (SELECT 1 FROM products WHERE LOWER(name) = LOWER('MacBook M3'));

INSERT INTO products (seller_id, category_id, name, description)
SELECT
    (SELECT user_id     FROM users      WHERE LOWER(username) = LOWER('artem_zhuk')),
    (SELECT category_id FROM categories WHERE LOWER(name) = LOWER('Smartphones')),
    'iPhone 15',
    'Apple iPhone 15, 128 GB, Midnight Black'
WHERE NOT EXISTS (SELECT 1 FROM products WHERE LOWER(name) = LOWER('iPhone 15'));

INSERT INTO products (seller_id, category_id, name, description)
SELECT
    (SELECT user_id     FROM users      WHERE LOWER(username) = LOWER('mykola_k')),
    (SELECT category_id FROM categories WHERE LOWER(name) = LOWER('Laptops')),
    'Dell XPS 15',
    'Dell XPS 15, Intel i7, 32 GB RAM, 1 TB SSD'
WHERE NOT EXISTS (SELECT 1 FROM products WHERE LOWER(name) = LOWER('Dell XPS 15'));

INSERT INTO products (seller_id, category_id, name, description)
SELECT
    (SELECT user_id     FROM users      WHERE LOWER(username) = LOWER('mykola_k')),
    (SELECT category_id FROM categories WHERE LOWER(name) = LOWER('Smartphones')),
    'Samsung Galaxy S24',
    'Samsung Galaxy S24, 256 GB, Phantom Black'
WHERE NOT EXISTS (SELECT 1 FROM products WHERE LOWER(name) = LOWER('Samsung Galaxy S24'));


-- ----------------------------------------------------------------
-- product_price_history  (2 rows per product = 8 rows)
-- ----------------------------------------------------------------
-- Each product has one old price (valid_to in the past) and one active price
-- (valid_to = '2099-12-31'). This pattern keeps a full price audit trail.
INSERT INTO product_price_history (product_id, price, valid_from, valid_to)
SELECT product_id, 1800.00,
       CURRENT_TIMESTAMP - INTERVAL '30 days',
       CURRENT_TIMESTAMP - INTERVAL '1 day'
FROM   products WHERE LOWER(name) = LOWER('MacBook M3')
  AND  NOT EXISTS (SELECT 1 FROM product_price_history p2
                   WHERE p2.product_id = products.product_id AND p2.price = 1800.00);

INSERT INTO product_price_history (product_id, price, valid_from, valid_to)
SELECT product_id, 2000.00, CURRENT_TIMESTAMP, '2099-12-31'
FROM   products WHERE LOWER(name) = LOWER('MacBook M3')
  AND  NOT EXISTS (SELECT 1 FROM product_price_history p2
                   WHERE p2.product_id = products.product_id AND p2.price = 2000.00);

INSERT INTO product_price_history (product_id, price, valid_from, valid_to)
SELECT product_id, 950.00,
       CURRENT_TIMESTAMP - INTERVAL '60 days',
       CURRENT_TIMESTAMP - INTERVAL '1 day'
FROM   products WHERE LOWER(name) = LOWER('iPhone 15')
  AND  NOT EXISTS (SELECT 1 FROM product_price_history p2
                   WHERE p2.product_id = products.product_id AND p2.price = 950.00);

INSERT INTO product_price_history (product_id, price, valid_from, valid_to)
SELECT product_id, 1000.00, CURRENT_TIMESTAMP, '2099-12-31'
FROM   products WHERE LOWER(name) = LOWER('iPhone 15')
  AND  NOT EXISTS (SELECT 1 FROM product_price_history p2
                   WHERE p2.product_id = products.product_id AND p2.price = 1000.00);

INSERT INTO product_price_history (product_id, price, valid_from, valid_to)
SELECT product_id, 1500.00,
       CURRENT_TIMESTAMP - INTERVAL '15 days',
       CURRENT_TIMESTAMP - INTERVAL '1 day'
FROM   products WHERE LOWER(name) = LOWER('Dell XPS 15')
  AND  NOT EXISTS (SELECT 1 FROM product_price_history p2
                   WHERE p2.product_id = products.product_id AND p2.price = 1500.00);

INSERT INTO product_price_history (product_id, price, valid_from, valid_to)
SELECT product_id, 1600.00, CURRENT_TIMESTAMP, '2099-12-31'
FROM   products WHERE LOWER(name) = LOWER('Dell XPS 15')
  AND  NOT EXISTS (SELECT 1 FROM product_price_history p2
                   WHERE p2.product_id = products.product_id AND p2.price = 1600.00);

INSERT INTO product_price_history (product_id, price, valid_from, valid_to)
SELECT product_id, 700.00,
       CURRENT_TIMESTAMP - INTERVAL '90 days',
       CURRENT_TIMESTAMP - INTERVAL '1 day'
FROM   products WHERE LOWER(name) = LOWER('Samsung Galaxy S24')
  AND  NOT EXISTS (SELECT 1 FROM product_price_history p2
                   WHERE p2.product_id = products.product_id AND p2.price = 700.00);

INSERT INTO product_price_history (product_id, price, valid_from, valid_to)
SELECT product_id, 750.00, CURRENT_TIMESTAMP, '2099-12-31'
FROM   products WHERE LOWER(name) = LOWER('Samsung Galaxy S24')
  AND  NOT EXISTS (SELECT 1 FROM product_price_history p2
                   WHERE p2.product_id = products.product_id AND p2.price = 750.00);


-- ----------------------------------------------------------------
-- inventory  (1 row per product = 4 rows)
-- ----------------------------------------------------------------
-- ON CONFLICT DO NOTHING works here because product_id is UNIQUE.
INSERT INTO inventory (product_id, quantity)
SELECT product_id, 5  FROM products WHERE LOWER(name) = LOWER('MacBook M3')       ON CONFLICT DO NOTHING;

INSERT INTO inventory (product_id, quantity)
SELECT product_id, 15 FROM products WHERE LOWER(name) = LOWER('iPhone 15')         ON CONFLICT DO NOTHING;

INSERT INTO inventory (product_id, quantity)
SELECT product_id, 8  FROM products WHERE LOWER(name) = LOWER('Dell XPS 15')        ON CONFLICT DO NOTHING;

INSERT INTO inventory (product_id, quantity)
SELECT product_id, 20 FROM products WHERE LOWER(name) = LOWER('Samsung Galaxy S24') ON CONFLICT DO NOTHING;


-- ----------------------------------------------------------------
-- orders  (2 per buyer = 4 rows)
-- ----------------------------------------------------------------
-- orders has no UNIQUE business key, so I use WHERE NOT EXISTS on (user_id, total_amount).
-- LIMIT 1 is added to the address join to avoid multiple rows if more
-- than one default address exists (defensive coding).
INSERT INTO orders (user_id, address_id, total_amount)
SELECT u.user_id, a.address_id, 2000.00
FROM   users u
JOIN   addresses a ON a.user_id = u.user_id AND a.is_default = 1
WHERE  LOWER(u.username) = LOWER('olena_b')
  AND  NOT EXISTS (SELECT 1 FROM orders o2 WHERE o2.user_id = u.user_id AND o2.total_amount = 2000.00)
LIMIT  1;

INSERT INTO orders (user_id, address_id, total_amount)
SELECT u.user_id, a.address_id, 750.00
FROM   users u
JOIN   addresses a ON a.user_id = u.user_id AND a.is_default = 1
WHERE  LOWER(u.username) = LOWER('olena_b')
  AND  NOT EXISTS (SELECT 1 FROM orders o2 WHERE o2.user_id = u.user_id AND o2.total_amount = 750.00)
LIMIT  1;

INSERT INTO orders (user_id, address_id, total_amount)
SELECT u.user_id, a.address_id, 1000.00
FROM   users u
JOIN   addresses a ON a.user_id = u.user_id AND a.is_default = 1
WHERE  LOWER(u.username) = LOWER('artem_zhuk')
  AND  NOT EXISTS (SELECT 1 FROM orders o2 WHERE o2.user_id = u.user_id AND o2.total_amount = 1000.00)
LIMIT  1;

INSERT INTO orders (user_id, address_id, total_amount)
SELECT u.user_id, a.address_id, 1600.00
FROM   users u
JOIN   addresses a ON a.user_id = u.user_id AND a.is_default = 1
WHERE  LOWER(u.username) = LOWER('artem_zhuk')
  AND  NOT EXISTS (SELECT 1 FROM orders o2 WHERE o2.user_id = u.user_id AND o2.total_amount = 1600.00)
LIMIT  1;


-- ----------------------------------------------------------------
-- order_status_history  (2 rows per order = 8 rows)
-- ----------------------------------------------------------------
-- Note: full_order_label is GENERATED, so I do not include it in the INSERT.
-- PostgreSQL fills it automatically.
-- status is not wrapped in LOWER() because the table has a CHECK constraint.
-- PostgreSQL only allows exact values like 'Paid', 'Shipped' etc.
-- So 'paid' or 'PAID' can never be in the database.
INSERT INTO order_status_history (order_id, status, note)
SELECT o.order_id, 'Paid', 'Payment confirmed via card'
FROM   orders o JOIN users u ON o.user_id = u.user_id
WHERE  LOWER(u.username) = LOWER('olena_b') AND o.total_amount = 2000.00
  AND  NOT EXISTS (SELECT 1 FROM order_status_history s WHERE s.order_id = o.order_id AND s.status = 'Paid');

INSERT INTO order_status_history (order_id, status, note)
SELECT o.order_id, 'Shipped', 'Handed to DHL'
FROM   orders o JOIN users u ON o.user_id = u.user_id
WHERE  LOWER(u.username) = LOWER('olena_b') AND o.total_amount = 2000.00
  AND  NOT EXISTS (SELECT 1 FROM order_status_history s WHERE s.order_id = o.order_id AND s.status = 'Shipped');

INSERT INTO order_status_history (order_id, status, note)
SELECT o.order_id, 'Paid', 'Payment via PayPal'
FROM   orders o JOIN users u ON o.user_id = u.user_id
WHERE  LOWER(u.username) = LOWER('olena_b') AND o.total_amount = 750.00
  AND  NOT EXISTS (SELECT 1 FROM order_status_history s WHERE s.order_id = o.order_id AND s.status = 'Paid');

INSERT INTO order_status_history (order_id, status, note)
SELECT o.order_id, 'Delivered', 'Package collected by customer'
FROM   orders o JOIN users u ON o.user_id = u.user_id
WHERE  LOWER(u.username) = LOWER('olena_b') AND o.total_amount = 750.00
  AND  NOT EXISTS (SELECT 1 FROM order_status_history s WHERE s.order_id = o.order_id AND s.status = 'Delivered');

INSERT INTO order_status_history (order_id, status, note)
SELECT o.order_id, 'Paid', 'Cash on delivery confirmed'
FROM   orders o JOIN users u ON o.user_id = u.user_id
WHERE  LOWER(u.username) = LOWER('artem_zhuk') AND o.total_amount = 1000.00
  AND  NOT EXISTS (SELECT 1 FROM order_status_history s WHERE s.order_id = o.order_id AND s.status = 'Paid');

INSERT INTO order_status_history (order_id, status, note)
SELECT o.order_id, 'Delivered', 'Package arrived'
FROM   orders o JOIN users u ON o.user_id = u.user_id
WHERE  LOWER(u.username) = LOWER('artem_zhuk') AND o.total_amount = 1000.00
  AND  NOT EXISTS (SELECT 1 FROM order_status_history s WHERE s.order_id = o.order_id AND s.status = 'Delivered');

INSERT INTO order_status_history (order_id, status, note)
SELECT o.order_id, 'Pending', 'Awaiting payment'
FROM   orders o JOIN users u ON o.user_id = u.user_id
WHERE  LOWER(u.username) = LOWER('artem_zhuk') AND o.total_amount = 1600.00
  AND  NOT EXISTS (SELECT 1 FROM order_status_history s WHERE s.order_id = o.order_id AND s.status = 'Pending');

INSERT INTO order_status_history (order_id, status, note)
SELECT o.order_id, 'Processing', 'Payment received, preparing shipment'
FROM   orders o JOIN users u ON o.user_id = u.user_id
WHERE  LOWER(u.username) = LOWER('artem_zhuk') AND o.total_amount = 1600.00
  AND  NOT EXISTS (SELECT 1 FROM order_status_history s WHERE s.order_id = o.order_id AND s.status = 'Processing');


-- ----------------------------------------------------------------
-- order_items  (1 row per order = 4 rows)
-- ----------------------------------------------------------------
-- unit_price is read from product_price_history (active row, valid_to = '2099-12-31').
-- This avoids hardcoding prices and keeps everything consistent with the price table.
INSERT INTO order_items (order_id, product_id, quantity, unit_price)
SELECT
    (SELECT o.order_id FROM orders o JOIN users u ON o.user_id = u.user_id
     WHERE LOWER(u.username) = LOWER('olena_b') AND o.total_amount = 2000.00 LIMIT 1),
    (SELECT product_id FROM products WHERE LOWER(name) = LOWER('MacBook M3')),
    1,
    (SELECT price FROM product_price_history
     WHERE  product_id = (SELECT product_id FROM products WHERE LOWER(name) = LOWER('MacBook M3'))
       AND  valid_to = '2099-12-31' LIMIT 1)
WHERE NOT EXISTS (
    SELECT 1 FROM order_items oi
    WHERE oi.order_id   = (SELECT o.order_id FROM orders o JOIN users u ON o.user_id = u.user_id
                           WHERE LOWER(u.username) = LOWER('olena_b') AND o.total_amount = 2000.00 LIMIT 1)
      AND oi.product_id = (SELECT product_id FROM products WHERE LOWER(name) = LOWER('MacBook M3'))
);

INSERT INTO order_items (order_id, product_id, quantity, unit_price)
SELECT
    (SELECT o.order_id FROM orders o JOIN users u ON o.user_id = u.user_id
     WHERE LOWER(u.username) = LOWER('olena_b') AND o.total_amount = 750.00 LIMIT 1),
    (SELECT product_id FROM products WHERE LOWER(name) = LOWER('Samsung Galaxy S24')),
    1,
    (SELECT price FROM product_price_history
     WHERE  product_id = (SELECT product_id FROM products WHERE LOWER(name) = LOWER('Samsung Galaxy S24'))
       AND  valid_to = '2099-12-31' LIMIT 1)
WHERE NOT EXISTS (
    SELECT 1 FROM order_items oi
    WHERE oi.order_id   = (SELECT o.order_id FROM orders o JOIN users u ON o.user_id = u.user_id
                           WHERE LOWER(u.username) = LOWER('olena_b') AND o.total_amount = 750.00 LIMIT 1)
      AND oi.product_id = (SELECT product_id FROM products WHERE LOWER(name) = LOWER('Samsung Galaxy S24'))
);

INSERT INTO order_items (order_id, product_id, quantity, unit_price)
SELECT
    (SELECT o.order_id FROM orders o JOIN users u ON o.user_id = u.user_id
     WHERE LOWER(u.username) = LOWER('artem_zhuk') AND o.total_amount = 1000.00 LIMIT 1),
    (SELECT product_id FROM products WHERE LOWER(name) = LOWER('iPhone 15')),
    1,
    (SELECT price FROM product_price_history
     WHERE  product_id = (SELECT product_id FROM products WHERE LOWER(name) = LOWER('iPhone 15'))
       AND  valid_to = '2099-12-31' LIMIT 1)
WHERE NOT EXISTS (
    SELECT 1 FROM order_items oi
    WHERE oi.order_id   = (SELECT o.order_id FROM orders o JOIN users u ON o.user_id = u.user_id
                           WHERE LOWER(u.username) = LOWER('artem_zhuk') AND o.total_amount = 1000.00 LIMIT 1)
      AND oi.product_id = (SELECT product_id FROM products WHERE LOWER(name) = LOWER('iPhone 15'))
);

INSERT INTO order_items (order_id, product_id, quantity, unit_price)
SELECT
    (SELECT o.order_id FROM orders o JOIN users u ON o.user_id = u.user_id
     WHERE LOWER(u.username) = LOWER('artem_zhuk') AND o.total_amount = 1600.00 LIMIT 1),
    (SELECT product_id FROM products WHERE LOWER(name) = LOWER('Dell XPS 15')),
    1,
    (SELECT price FROM product_price_history
     WHERE  product_id = (SELECT product_id FROM products WHERE LOWER(name) = LOWER('Dell XPS 15'))
       AND  valid_to = '2099-12-31' LIMIT 1)
WHERE NOT EXISTS (
    SELECT 1 FROM order_items oi
    WHERE oi.order_id   = (SELECT o.order_id FROM orders o JOIN users u ON o.user_id = u.user_id
                           WHERE LOWER(u.username) = LOWER('artem_zhuk') AND o.total_amount = 1600.00 LIMIT 1)
      AND oi.product_id = (SELECT product_id FROM products WHERE LOWER(name) = LOWER('Dell XPS 15'))
);


-- ----------------------------------------------------------------
-- payments  (1 per order = 4 rows)
-- ----------------------------------------------------------------
-- ON CONFLICT DO NOTHING works because order_id is UNIQUE in payments.
INSERT INTO payments (order_id, amount, method, status, paid_at)
SELECT o.order_id, o.total_amount, 'Card', 'Success', CURRENT_TIMESTAMP
FROM   orders o JOIN users u ON o.user_id = u.user_id
WHERE  LOWER(u.username) = LOWER('olena_b') AND o.total_amount = 2000.00
ON CONFLICT DO NOTHING;

INSERT INTO payments (order_id, amount, method, status, paid_at)
SELECT o.order_id, o.total_amount, 'PayPal', 'Success', CURRENT_TIMESTAMP
FROM   orders o JOIN users u ON o.user_id = u.user_id
WHERE  LOWER(u.username) = LOWER('olena_b') AND o.total_amount = 750.00
ON CONFLICT DO NOTHING;

INSERT INTO payments (order_id, amount, method, status, paid_at)
SELECT o.order_id, o.total_amount, 'Cash', 'Success', CURRENT_TIMESTAMP
FROM   orders o JOIN users u ON o.user_id = u.user_id
WHERE  LOWER(u.username) = LOWER('artem_zhuk') AND o.total_amount = 1000.00
ON CONFLICT DO NOTHING;

-- paid_at is NULL here because payment has not been made yet (status = Pending).
-- The CHECK (paid_at > '2000-01-01') only applies when paid_at is not NULL.
INSERT INTO payments (order_id, amount, method, status, paid_at)
SELECT o.order_id, o.total_amount, 'Bank Transfer', 'Pending', NULL
FROM   orders o JOIN users u ON o.user_id = u.user_id
WHERE  LOWER(u.username) = LOWER('artem_zhuk') AND o.total_amount = 1600.00
ON CONFLICT DO NOTHING;


-- ----------------------------------------------------------------
-- delivery  (1 per order = 4 rows)
-- ----------------------------------------------------------------
-- tracking_number is built from order_id using LPAD so it is unique
-- per order and no value is hardcoded.
INSERT INTO delivery (order_id, tracking_number, carrier, estimated_delivery, actual_delivery)
SELECT o.order_id,
       'TRK-' || LPAD(o.order_id::TEXT, 6, '0'),
       'DHL',
       CURRENT_DATE + INTERVAL '7 days',
       NULL
FROM   orders o JOIN users u ON o.user_id = u.user_id
WHERE  LOWER(u.username) = LOWER('olena_b') AND o.total_amount = 2000.00
ON CONFLICT DO NOTHING;

INSERT INTO delivery (order_id, tracking_number, carrier, estimated_delivery, actual_delivery)
SELECT o.order_id,
       'TRK-' || LPAD(o.order_id::TEXT, 6, '0'),
       'Nova Poshta',
       CURRENT_DATE + INTERVAL '3 days',
       CURRENT_DATE - INTERVAL '1 day'
FROM   orders o JOIN users u ON o.user_id = u.user_id
WHERE  LOWER(u.username) = LOWER('olena_b') AND o.total_amount = 750.00
ON CONFLICT DO NOTHING;

INSERT INTO delivery (order_id, tracking_number, carrier, estimated_delivery, actual_delivery)
SELECT o.order_id,
       'TRK-' || LPAD(o.order_id::TEXT, 6, '0'),
       'Nova Poshta',
       CURRENT_DATE + INTERVAL '5 days',
       CURRENT_DATE
FROM   orders o JOIN users u ON o.user_id = u.user_id
WHERE  LOWER(u.username) = LOWER('artem_zhuk') AND o.total_amount = 1000.00
ON CONFLICT DO NOTHING;

INSERT INTO delivery (order_id, tracking_number, carrier, estimated_delivery, actual_delivery)
SELECT o.order_id,
       'TRK-' || LPAD(o.order_id::TEXT, 6, '0'),
       'Meest Express',
       CURRENT_DATE + INTERVAL '10 days',
       NULL
FROM   orders o JOIN users u ON o.user_id = u.user_id
WHERE  LOWER(u.username) = LOWER('artem_zhuk') AND o.total_amount = 1600.00
ON CONFLICT DO NOTHING;


-- ----------------------------------------------------------------
-- discounts  (2 rows)
-- ----------------------------------------------------------------
-- valid_to uses CURRENT_DATE + INTERVAL so no future year is hardcoded.
INSERT INTO discounts (code, discount_type, value, valid_from, valid_to, max_uses)
VALUES
    ('WELCOME10', 'percentage', 10.00, CURRENT_DATE, CURRENT_DATE + INTERVAL '1 year', 1000),
    ('SAVE50',    'fixed',      50.00, CURRENT_DATE, CURRENT_DATE + INTERVAL '1 year', NULL)
ON CONFLICT DO NOTHING;


-- ----------------------------------------------------------------
-- order_discounts  (2 rows)
-- ----------------------------------------------------------------
-- Primary key is composite (order_id, discount_id), so ON CONFLICT DO NOTHING works.
INSERT INTO order_discounts (order_id, discount_id)
SELECT
    (SELECT o.order_id FROM orders o JOIN users u ON o.user_id = u.user_id
     WHERE LOWER(u.username) = LOWER('olena_b') AND o.total_amount = 2000.00 LIMIT 1),
    (SELECT discount_id FROM discounts WHERE LOWER(code) = LOWER('WELCOME10'))
ON CONFLICT DO NOTHING;

INSERT INTO order_discounts (order_id, discount_id)
SELECT
    (SELECT o.order_id FROM orders o JOIN users u ON o.user_id = u.user_id
     WHERE LOWER(u.username) = LOWER('artem_zhuk') AND o.total_amount = 1000.00 LIMIT 1),
    (SELECT discount_id FROM discounts WHERE LOWER(code) = LOWER('SAVE50'))
ON CONFLICT DO NOTHING;


-- ----------------------------------------------------------------
-- reviews  (2 per product = 8 rows)
-- ----------------------------------------------------------------
-- Sellers do not review their own products.
-- Each product is reviewed by two different buyers.
INSERT INTO reviews (product_id, buyer_id, rating, comment)
SELECT
    (SELECT product_id FROM products WHERE LOWER(name) = LOWER('MacBook M3')),
    (SELECT user_id    FROM users    WHERE LOWER(username) = LOWER('olena_b')),
    5, 'Very good laptop. Works fast. Happy with it.'
WHERE NOT EXISTS (
    SELECT 1 FROM reviews
    WHERE product_id = (SELECT product_id FROM products WHERE LOWER(name) = LOWER('MacBook M3'))
      AND buyer_id   = (SELECT user_id    FROM users    WHERE LOWER(username) = LOWER('olena_b'))
);

INSERT INTO reviews (product_id, buyer_id, rating, comment)
SELECT
    (SELECT product_id FROM products WHERE LOWER(name) = LOWER('MacBook M3')),
    (SELECT user_id    FROM users    WHERE LOWER(username) = LOWER('sofia_m')),
    4, 'Great performance. A bit expensive but worth it.'
WHERE NOT EXISTS (
    SELECT 1 FROM reviews
    WHERE product_id = (SELECT product_id FROM products WHERE LOWER(name) = LOWER('MacBook M3'))
      AND buyer_id   = (SELECT user_id    FROM users    WHERE LOWER(username) = LOWER('sofia_m'))
);

INSERT INTO reviews (product_id, buyer_id, rating, comment)
SELECT
    (SELECT product_id FROM products WHERE LOWER(name) = LOWER('iPhone 15')),
    (SELECT user_id    FROM users    WHERE LOWER(username) = LOWER('artem_zhuk')),
    4, 'Good phone. Camera is nice. Price is ok.'
WHERE NOT EXISTS (
    SELECT 1 FROM reviews
    WHERE product_id = (SELECT product_id FROM products WHERE LOWER(name) = LOWER('iPhone 15'))
      AND buyer_id   = (SELECT user_id    FROM users    WHERE LOWER(username) = LOWER('artem_zhuk'))
);

INSERT INTO reviews (product_id, buyer_id, rating, comment)
SELECT
    (SELECT product_id FROM products WHERE LOWER(name) = LOWER('iPhone 15')),
    (SELECT user_id    FROM users    WHERE LOWER(username) = LOWER('mykola_k')),
    3, 'Battery life could be better.'
WHERE NOT EXISTS (
    SELECT 1 FROM reviews
    WHERE product_id = (SELECT product_id FROM products WHERE LOWER(name) = LOWER('iPhone 15'))
      AND buyer_id   = (SELECT user_id    FROM users    WHERE LOWER(username) = LOWER('mykola_k'))
);

INSERT INTO reviews (product_id, buyer_id, rating, comment)
SELECT
    (SELECT product_id FROM products WHERE LOWER(name) = LOWER('Dell XPS 15')),
    (SELECT user_id    FROM users    WHERE LOWER(username) = LOWER('olena_b')),
    5, 'Perfect for work. Screen quality is excellent.'
WHERE NOT EXISTS (
    SELECT 1 FROM reviews
    WHERE product_id = (SELECT product_id FROM products WHERE LOWER(name) = LOWER('Dell XPS 15'))
      AND buyer_id   = (SELECT user_id    FROM users    WHERE LOWER(username) = LOWER('olena_b'))
);

INSERT INTO reviews (product_id, buyer_id, rating, comment)
SELECT
    (SELECT product_id FROM products WHERE LOWER(name) = LOWER('Dell XPS 15')),
    (SELECT user_id    FROM users    WHERE LOWER(username) = LOWER('sofia_m')),
    4, 'Solid build quality. Fan noise is a minor issue.'
WHERE NOT EXISTS (
    SELECT 1 FROM reviews
    WHERE product_id = (SELECT product_id FROM products WHERE LOWER(name) = LOWER('Dell XPS 15'))
      AND buyer_id   = (SELECT user_id    FROM users    WHERE LOWER(username) = LOWER('sofia_m'))
);

INSERT INTO reviews (product_id, buyer_id, rating, comment)
SELECT
    (SELECT product_id FROM products WHERE LOWER(name) = LOWER('Samsung Galaxy S24')),
    (SELECT user_id    FROM users    WHERE LOWER(username) = LOWER('artem_zhuk')),
    5, 'Amazing display and camera. Very happy.'
WHERE NOT EXISTS (
    SELECT 1 FROM reviews
    WHERE product_id = (SELECT product_id FROM products WHERE LOWER(name) = LOWER('Samsung Galaxy S24'))
      AND buyer_id   = (SELECT user_id    FROM users    WHERE LOWER(username) = LOWER('artem_zhuk'))
);

INSERT INTO reviews (product_id, buyer_id, rating, comment)
SELECT
    (SELECT product_id FROM products WHERE LOWER(name) = LOWER('Samsung Galaxy S24')),
    (SELECT user_id    FROM users    WHERE LOWER(username) = LOWER('olena_b')),
    4, 'Good Android phone. Prefer iOS but solid device.'
WHERE NOT EXISTS (
    SELECT 1 FROM reviews
    WHERE product_id = (SELECT product_id FROM products WHERE LOWER(name) = LOWER('Samsung Galaxy S24'))
      AND buyer_id   = (SELECT user_id    FROM users    WHERE LOWER(username) = LOWER('olena_b'))
);


-- ================================================================
-- 5. VERIFY ALL TABLES
-- ================================================================
SELECT * FROM users;
SELECT * FROM categories;
SELECT * FROM products;
SELECT * FROM product_price_history;
SELECT * FROM inventory;
SELECT * FROM addresses;
SELECT * FROM orders;
SELECT * FROM order_status_history;
SELECT * FROM order_items;
SELECT * FROM payments;
SELECT * FROM delivery;
SELECT * FROM discounts;
SELECT * FROM order_discounts;
SELECT * FROM reviews;


-- ================================================================
-- 6. CHECK record_ts IS NOT NULL IN ALL TABLES
-- ================================================================
-- Every row must return null_count = 0.
-- If any row shows > 0, the DEFAULT was not applied correctly.
SELECT 'users'                 AS tbl, COUNT(*) AS null_count FROM users                 WHERE record_ts IS NULL
UNION ALL
SELECT 'categories',                   COUNT(*) FROM categories                          WHERE record_ts IS NULL
UNION ALL
SELECT 'addresses',                    COUNT(*) FROM addresses                           WHERE record_ts IS NULL
UNION ALL
SELECT 'products',                     COUNT(*) FROM products                            WHERE record_ts IS NULL
UNION ALL
SELECT 'product_price_history',        COUNT(*) FROM product_price_history               WHERE record_ts IS NULL
UNION ALL
SELECT 'inventory',                    COUNT(*) FROM inventory                           WHERE record_ts IS NULL
UNION ALL
SELECT 'orders',                       COUNT(*) FROM orders                              WHERE record_ts IS NULL
UNION ALL
SELECT 'order_status_history',         COUNT(*) FROM order_status_history                WHERE record_ts IS NULL
UNION ALL
SELECT 'order_items',                  COUNT(*) FROM order_items                         WHERE record_ts IS NULL
UNION ALL
SELECT 'payments',                     COUNT(*) FROM payments                            WHERE record_ts IS NULL
UNION ALL
SELECT 'delivery',                     COUNT(*) FROM delivery                            WHERE record_ts IS NULL
UNION ALL
SELECT 'discounts',                    COUNT(*) FROM discounts                           WHERE record_ts IS NULL
UNION ALL
SELECT 'order_discounts',              COUNT(*) FROM order_discounts                     WHERE record_ts IS NULL
UNION ALL
SELECT 'reviews',                      COUNT(*) FROM reviews                             WHERE record_ts IS NULL;
