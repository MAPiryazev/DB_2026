\echo ACCESS_CHECKS_BEGIN

SELECT rolname, rolcanlogin, rolsuper, rolcreatedb, rolcreaterole
FROM pg_roles WHERE rolname IN ('variant_17_owner', 'variant_17_rw', 'variant_17_ro', 'variant_17_admin', 'variant_17_writer', 'variant_17_reader')
ORDER BY rolname;

SELECT c.relname, pg_get_userbyid(c.relowner) AS owner
FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'variant_17' AND c.relkind IN ('r', 'S')
ORDER BY c.relkind, c.relname;

BEGIN;
SET LOCAL ROLE variant_17_admin;
\echo ADMIN_CREATE_FUTURE_OBJECTS
SET LOCAL ROLE variant_17_owner;
CREATE TABLE variant_17.access_probe (probe_id bigint, label text);
CREATE SEQUENCE variant_17.access_probe_seq;
RESET ROLE;
SET LOCAL ROLE variant_17_admin;
DO $$
DECLARE denied boolean := false;
BEGIN
    BEGIN
        CREATE TABLE public.variant_17_forbidden (id integer);
    EXCEPTION WHEN insufficient_privilege THEN
        denied := true;
    END;
    IF NOT denied THEN RAISE EXCEPTION 'admin unexpectedly created object in public'; END IF;
    RAISE NOTICE 'PASS admin cannot create in public';
END
$$;
RESET ROLE;

SET LOCAL ROLE variant_17_writer;
\echo WRITER_EXISTING_TABLE_CRUD
SELECT count(*) AS existing_clients FROM variant_17.clients;
INSERT INTO variant_17.clients (full_name, birth_date) VALUES ('Проверка доступа', '1990-01-01') RETURNING client_id AS probe_client_id \gset
UPDATE variant_17.clients SET phone = '+70000000000' WHERE client_id = :probe_client_id;
DELETE FROM variant_17.clients WHERE client_id = :probe_client_id;
SELECT nextval('variant_17.clients_client_id_seq') AS existing_sequence_value;
\echo WRITER_FUTURE_OBJECTS
INSERT INTO variant_17.access_probe VALUES (nextval('variant_17.access_probe_seq'), 'writer');
SELECT count(*) AS probe_count FROM variant_17.access_probe;
UPDATE variant_17.access_probe SET label = 'updated' WHERE label = 'writer';
DELETE FROM variant_17.access_probe WHERE label = 'updated';
DO $$
DECLARE denied boolean := false;
BEGIN
    BEGIN
        CREATE TABLE variant_17.forbidden_writer (id integer);
    EXCEPTION WHEN insufficient_privilege THEN
        denied := true;
    END;
    IF NOT denied THEN RAISE EXCEPTION 'writer unexpectedly created table'; END IF;
    RAISE NOTICE 'PASS writer cannot create table';
END
$$;
RESET ROLE;

SET LOCAL ROLE variant_17_reader;
\echo READER_EXISTING_AND_FUTURE_SELECT
SELECT count(*) AS existing_clients FROM variant_17.clients;
SELECT count(*) AS probe_count FROM variant_17.access_probe;
DO $$
DECLARE denied boolean := false;
BEGIN
    BEGIN
        INSERT INTO variant_17.clients (full_name, birth_date) VALUES ('Недопустимая запись', '1990-01-01');
    EXCEPTION WHEN insufficient_privilege THEN
        denied := true;
    END;
    IF NOT denied THEN RAISE EXCEPTION 'reader unexpectedly inserted existing table'; END IF;
    RAISE NOTICE 'PASS reader cannot insert existing table';
    denied := false;
    BEGIN
        INSERT INTO variant_17.access_probe VALUES (1, 'reader');
    EXCEPTION WHEN insufficient_privilege THEN
        denied := true;
    END;
    IF NOT denied THEN RAISE EXCEPTION 'reader unexpectedly inserted future table'; END IF;
    RAISE NOTICE 'PASS reader cannot insert future table';
    denied := false;
    BEGIN
        PERFORM nextval('variant_17.access_probe_seq');
    EXCEPTION WHEN insufficient_privilege THEN
        denied := true;
    END;
    IF NOT denied THEN RAISE EXCEPTION 'reader unexpectedly used future sequence'; END IF;
    RAISE NOTICE 'PASS reader cannot advance future sequence';
END
$$;
RESET ROLE;
ROLLBACK;

\echo SAMPLE_BALANCES
SELECT a.account_number,
       a.opening_balance + coalesce(sum(CASE p.direction WHEN 'credit' THEN p.amount WHEN 'debit' THEN -p.amount END), 0) AS current_balance
FROM variant_17.accounts a LEFT JOIN variant_17.postings p ON p.account_id = a.account_id
GROUP BY a.account_id, a.account_number, a.opening_balance
ORDER BY a.account_number;

\echo SAMPLE_TRANSFER
SELECT t.transfer_id, count(*) AS postings_count,
       count(*) FILTER (WHERE p.direction = 'debit') AS debit_count,
       count(*) FILTER (WHERE p.direction = 'credit') AS credit_count,
       min(p.amount) AS min_amount, max(p.amount) AS max_amount,
       count(DISTINCT p.account_id) AS accounts_count,
       count(DISTINCT a.currency_id) AS currency_count,
       bool_or(ac.client_id IS NOT NULL) FILTER (WHERE p.direction = 'debit') AS initiator_owns_debit
FROM variant_17.transfers t
JOIN variant_17.postings p ON p.transfer_id = t.transfer_id
JOIN variant_17.accounts a ON a.account_id = p.account_id
LEFT JOIN variant_17.account_clients ac ON ac.account_id = a.account_id AND ac.client_id = t.created_by_client_id
GROUP BY t.transfer_id
ORDER BY t.transfer_id;

\echo ACCESS_CHECKS_END
