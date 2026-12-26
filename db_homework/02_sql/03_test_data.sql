BEGIN;
SET LOCAL search_path TO variant_17, pg_catalog;

DO $$
DECLARE
    client_one bigint;
    client_two bigint;
    branch bigint;
    rub bigint;
    usd bigint;
    source_account bigint;
    destination_account bigint;
    transfer bigint;
    loan bigint;
BEGIN
    INSERT INTO clients (full_name, birth_date, phone)
    VALUES ('Иванов Иван Иванович', '1990-03-14', '+79991234567') RETURNING client_id INTO client_one;
    INSERT INTO clients (full_name, birth_date)
    VALUES ('Петрова Анна Сергеевна', '1992-09-23') RETURNING client_id INTO client_two;
    INSERT INTO branches (name, address)
    VALUES ('Центральное', 'Москва, ул. Примерная, д. 1') RETURNING branch_id INTO branch;
    INSERT INTO currencies (code, name)
    VALUES ('RUB', 'Российский рубль') RETURNING currency_id INTO rub;
    INSERT INTO currencies (code, name)
    VALUES ('USD', 'Доллар США') RETURNING currency_id INTO usd;
    INSERT INTO accounts (account_number, branch_id, currency_id, opening_balance, opened_on)
    VALUES ('40817810000000000001', branch, rub, 1000.00, '2026-01-15') RETURNING account_id INTO source_account;
    INSERT INTO accounts (account_number, branch_id, currency_id, opening_balance, opened_on)
    VALUES ('40817810000000000002', branch, rub, 200.00, '2026-01-16') RETURNING account_id INTO destination_account;
    INSERT INTO account_clients (account_id, client_id)
    VALUES (source_account, client_one), (source_account, client_two), (destination_account, client_two);
    INSERT INTO cards (account_id, last_four, expires_on)
    VALUES (source_account, '1234', '2029-01-31');
    INSERT INTO transfers (created_by_client_id, created_at)
    VALUES (client_one, '2026-03-01 10:00:00+03') RETURNING transfer_id INTO transfer;
    INSERT INTO postings (transfer_id, account_id, direction, amount)
    VALUES (transfer, source_account, 'debit', 250.00), (transfer, destination_account, 'credit', 250.00);
    INSERT INTO loans (client_id, branch_id, currency_id, principal, issued_on)
    VALUES (client_one, branch, rub, 100000.00, '2026-01-15') RETURNING loan_id INTO loan;
    INSERT INTO loan_payments (loan_id, amount, paid_at)
    VALUES (loan, 5000.00, '2026-02-15 12:00:00+03');
    INSERT INTO exchange_rates (base_currency_id, quote_currency_id, rate_date, rate)
    VALUES (usd, rub, '2026-03-01', 90.500000);
END
$$;

COMMIT;

SET search_path TO variant_17, pg_catalog;
\echo CONSTRAINT_CHECKS_BEGIN
DO $$
DECLARE
    expected boolean;
    constraint_name text;
    account_row accounts%ROWTYPE;
    payment_loan_id bigint;
BEGIN
    SELECT * INTO STRICT account_row FROM accounts WHERE account_number = '40817810000000000001';
    expected := false;
    BEGIN
        INSERT INTO accounts (account_number, branch_id, currency_id, opening_balance, opened_on)
        VALUES (account_row.account_number, account_row.branch_id, account_row.currency_id, 0, '2026-01-01');
    EXCEPTION WHEN unique_violation THEN
        GET STACKED DIAGNOSTICS constraint_name = CONSTRAINT_NAME;
        IF constraint_name <> 'uq_accounts_account_number' THEN RAISE; END IF;
        expected := true;
    END;
    IF NOT expected THEN RAISE EXCEPTION 'UNIQUE account number unexpectedly accepted'; END IF;
    RAISE NOTICE 'PASS unique_violation: uq_accounts_account_number';

    SELECT loan_id INTO STRICT payment_loan_id FROM loans WHERE principal = 100000.00;
    expected := false;
    BEGIN
        INSERT INTO loan_payments (loan_id, amount, paid_at) VALUES (payment_loan_id, 0, now());
    EXCEPTION WHEN check_violation THEN
        GET STACKED DIAGNOSTICS constraint_name = CONSTRAINT_NAME;
        IF constraint_name <> 'chk_loan_payments_amount' THEN RAISE; END IF;
        expected := true;
    END;
    IF NOT expected THEN RAISE EXCEPTION 'CHECK payment amount unexpectedly accepted'; END IF;
    RAISE NOTICE 'PASS check_violation: chk_loan_payments_amount';

    expected := false;
    BEGIN
        INSERT INTO account_clients (account_id, client_id)
        VALUES (account_row.account_id, (SELECT coalesce(min(client_id), 0) - 1 FROM clients));
    EXCEPTION WHEN foreign_key_violation THEN
        GET STACKED DIAGNOSTICS constraint_name = CONSTRAINT_NAME;
        IF constraint_name <> 'fk_account_clients_client' THEN RAISE; END IF;
        expected := true;
    END;
    IF NOT expected THEN RAISE EXCEPTION 'FK client unexpectedly accepted'; END IF;
    RAISE NOTICE 'PASS foreign_key_violation: fk_account_clients_client';
END
$$;
\echo CONSTRAINT_CHECKS_END
