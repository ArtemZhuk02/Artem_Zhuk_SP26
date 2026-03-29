-- ==================================================================
-- SQL TCL & DML Homework - Artem Zhuk - EPAM SP26
-- Database: DVD Rental (PostgreSQL)
-- Task 2: DELETE vs TRUNCATE Investigation
-- ==================================================================

-- ==================================================================
-- STEP 1: Create table_to_delete
-- ==================================================================

CREATE TABLE table_to_delete AS
SELECT 'veeeeeeery_long_string' || x AS col
FROM generate_series(1,(10^7)::int) x;
-- generate_series() creates 10^7 rows (10 million rows)

-- ==================================================================
-- STEP 2: Check initial table size
-- ==================================================================

SELECT *,
    pg_size_pretty(total_bytes)  AS total,
    pg_size_pretty(index_bytes)  AS INDEX,
    pg_size_pretty(toast_bytes)  AS toast,
    pg_size_pretty(table_bytes)  AS TABLE
FROM (
    SELECT *,
        total_bytes - index_bytes - COALESCE(toast_bytes, 0) AS table_bytes
    FROM (
        SELECT
            c.oid,
            nspname        AS table_schema,
            relname        AS TABLE_NAME,
            c.reltuples    AS row_estimate,
            pg_total_relation_size(c.oid)       AS total_bytes,
            pg_indexes_size(c.oid)              AS index_bytes,
            pg_total_relation_size(reltoastrelid) AS toast_bytes
        FROM pg_class c
        LEFT JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE relkind = 'r'
    ) a
) a
WHERE table_name LIKE '%table_to_delete%';

-- RESULT after CREATE:
-- total = 575 MB
-- table = 575 MB


-- ==================================================================
-- STEP 3: DELETE 1/3 of all rows
-- ==================================================================

DELETE FROM table_to_delete
WHERE REPLACE(col, 'veeeeeeery_long_string', '')::int % 3 = 0;

-- RESULT:
-- Deleted rows : 3,333,333
-- Execution time: 3.184s

-- ==================================================================
-- STEP 3b: Check table size AFTER DELETE
-- ==================================================================

SELECT *,
    pg_size_pretty(total_bytes)  AS total,
    pg_size_pretty(index_bytes)  AS INDEX,
    pg_size_pretty(toast_bytes)  AS toast,
    pg_size_pretty(table_bytes)  AS TABLE
FROM (
    SELECT *,
        total_bytes - index_bytes - COALESCE(toast_bytes, 0) AS table_bytes
    FROM (
        SELECT
            c.oid,
            nspname        AS table_schema,
            relname        AS TABLE_NAME,
            c.reltuples    AS row_estimate,
            pg_total_relation_size(c.oid)       AS total_bytes,
            pg_indexes_size(c.oid)              AS index_bytes,
            pg_total_relation_size(reltoastrelid) AS toast_bytes
        FROM pg_class c
        LEFT JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE relkind = 'r'
    ) a
) a
WHERE table_name LIKE '%table_to_delete%';

-- RESULT after DELETE:
-- total = 575 MB  <-- same as before DELETE!
-- table = 575 MB
--
-- CONCLUSION: DELETE does NOT free disk space immediately.
-- PostgreSQL uses MVCC (Multi-Version Concurrency Control).
-- Deleted rows are only marked as "dead" but remain on disk.
-- This allows other active transactions to still see the old data.


-- ==================================================================
-- STEP 3c: Run VACUUM FULL to reclaim space
-- ==================================================================

VACUUM FULL VERBOSE table_to_delete;
-- In DBeaver: press Ctrl+Shift+O to see server output

-- RESULT:
-- Execution time: 1.469s

-- ==================================================================
-- STEP 3d: Check table size AFTER VACUUM FULL
-- ==================================================================

SELECT *,
    pg_size_pretty(total_bytes)  AS total,
    pg_size_pretty(index_bytes)  AS INDEX,
    pg_size_pretty(toast_bytes)  AS toast,
    pg_size_pretty(table_bytes)  AS TABLE
FROM (
    SELECT *,
        total_bytes - index_bytes - COALESCE(toast_bytes, 0) AS table_bytes
    FROM (
        SELECT
            c.oid,
            nspname        AS table_schema,
            relname        AS TABLE_NAME,
            c.reltuples    AS row_estimate,
            pg_total_relation_size(c.oid)       AS total_bytes,
            pg_indexes_size(c.oid)              AS index_bytes,
            pg_total_relation_size(reltoastrelid) AS toast_bytes
        FROM pg_class c
        LEFT JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE relkind = 'r'
    ) a
) a
WHERE table_name LIKE '%table_to_delete%';

-- RESULT after VACUUM FULL:
-- total = 383 MB  <-- reduced from 575 MB!
-- table = 383 MB
--
-- CONCLUSION: VACUUM FULL physically rewrites the entire table,
-- removing all dead rows and returning space to the OS.
-- Regular VACUUM (without FULL) only marks space as reusable
-- for new data but does NOT return it to the OS.


-- ==================================================================
-- STEP 3e: Recreate table_to_delete
-- ==================================================================

DROP TABLE table_to_delete;

CREATE TABLE table_to_delete AS
SELECT 'veeeeeeery_long_string' || x AS col
FROM generate_series(1,(10^7)::int) x;

-- RESULT:
-- 10,000,000 rows inserted
-- Execution time: 4.737s


-- ==================================================================
-- STEP 4: TRUNCATE the table
-- ==================================================================

TRUNCATE table_to_delete;

-- RESULT:
-- Execution time: 1.084s  <-- much faster than DELETE (3.184s)!

-- ==================================================================
-- STEP 4c: Check table size AFTER TRUNCATE
-- ==================================================================

SELECT *,
    pg_size_pretty(total_bytes)  AS total,
    pg_size_pretty(index_bytes)  AS INDEX,
    pg_size_pretty(toast_bytes)  AS toast,
    pg_size_pretty(table_bytes)  AS TABLE
FROM (
    SELECT *,
        total_bytes - index_bytes - COALESCE(toast_bytes, 0) AS table_bytes
    FROM (
        SELECT
            c.oid,
            nspname        AS table_schema,
            relname        AS TABLE_NAME,
            c.reltuples    AS row_estimate,
            pg_total_relation_size(c.oid)       AS total_bytes,
            pg_indexes_size(c.oid)              AS index_bytes,
            pg_total_relation_size(reltoastrelid) AS toast_bytes
        FROM pg_class c
        LEFT JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE relkind = 'r'
    ) a
) a
WHERE table_name LIKE '%table_to_delete%';

-- RESULT after TRUNCATE:
-- total = 8192 bytes  <-- nearly zero!
-- table = 0 bytes
--
-- CONCLUSION: TRUNCATE freed all space immediately.
-- It does not process rows one by one.
-- Instead it drops the data files and creates new empty ones.


-- ==================================================================
-- INVESTIGATION RESULTS SUMMARY
-- ==================================================================

-- ---------------------------------------------------------------
-- A) Space consumption at each stage:
-- ---------------------------------------------------------------
-- After CREATE (10M rows)  : 575 MB
-- After DELETE (3.3M rows) : 575 MB  (no change!)
-- After VACUUM FULL        : 383 MB  (space reclaimed)
-- After TRUNCATE           : 8192 bytes (~0)

-- ---------------------------------------------------------------
-- B) DELETE vs TRUNCATE comparison:
-- ---------------------------------------------------------------

-- Execution time:
--   DELETE  : 3.184s (processes every row individually)
--   TRUNCATE: 1.084s (drops data files instantly)
--   --> TRUNCATE is ~3x faster for full table removal

-- Disk space usage:
--   DELETE  : does NOT free space immediately (575 MB → 575 MB)
--             requires VACUUM FULL to reclaim space (→ 383 MB)
--   TRUNCATE: frees space immediately (575 MB → 8192 bytes)

-- Transaction behavior:
--   DELETE  : standard DML - fully transactional, can be rolled back
--   TRUNCATE: in PostgreSQL it is transactional (can be rolled back),
--             but in most other DBMS (MySQL, Oracle) it is DDL
--             and cannot be rolled back - important difference!

-- Rollback possibility:
--   DELETE  : YES - always possible within a transaction
--   TRUNCATE: YES in PostgreSQL, NO in most other databases

-- ---------------------------------------------------------------
-- C) Explanations:
-- ---------------------------------------------------------------

-- Why DELETE does not free space immediately:
--   PostgreSQL uses MVCC (Multi-Version Concurrency Control).
--   When a row is deleted, it is only marked as "dead" (invisible),
--   not physically removed. Other transactions that started before
--   the DELETE can still read the old row. The physical space is
--   only reclaimed by VACUUM after all transactions that could
--   see the row have finished.

-- Why VACUUM FULL changes table size:
--   Regular VACUUM marks dead rows as reusable for new inserts
--   but does NOT return space to the OS.
--   VACUUM FULL physically rewrites the entire table into a new file,
--   skipping all dead rows. This returns space to the OS.
--   Downside: VACUUM FULL locks the table during the operation,
--   so it cannot be run on production tables during peak hours.

-- Why TRUNCATE behaves differently:
--   TRUNCATE does not process rows at all.
--   It simply removes the data files of the table and creates
--   new empty ones. This is why it is instant and frees all space
--   immediately. It also resets sequences if RESTART IDENTITY is used.

-- How these operations affect performance and storage:
--   DELETE: generates WAL (Write-Ahead Log) records for every row.
--           This slows down replication and increases I/O load.
--           After large DELETE, table bloat occurs until VACUUM runs.
--           Use DELETE when you need to remove specific rows
--           and want rollback capability.
--   TRUNCATE: generates minimal WAL (only one record per table).
--             Much faster for removing all data from a table.
--             Use TRUNCATE when you want to clear the entire table
--             and don't need row-level rollback.

-- ==================================================================
-- END OF INVESTIGATION
-- ==================================================================
