BEGIN;

CREATE SCHEMA variant_17;
SET LOCAL search_path TO variant_17;

CREATE TABLE clients (
    client_id bigint GENERATED ALWAYS AS IDENTITY,
    full_name varchar(150) NOT NULL,
    birth_date date NOT NULL,
    phone varchar(20),
    CONSTRAINT pk_clients PRIMARY KEY (client_id),
    CONSTRAINT chk_clients_full_name CHECK (length(trim(full_name)) > 0)
);

CREATE TABLE branches (
    branch_id bigint GENERATED ALWAYS AS IDENTITY,
    name varchar(120) NOT NULL,
    address varchar(250) NOT NULL,
    CONSTRAINT pk_branches PRIMARY KEY (branch_id),
    CONSTRAINT chk_branches_name CHECK (length(trim(name)) > 0),
    CONSTRAINT chk_branches_address CHECK (length(trim(address)) > 0)
);

CREATE TABLE currencies (
    currency_id bigint GENERATED ALWAYS AS IDENTITY,
    code varchar(3) NOT NULL,
    name varchar(80) NOT NULL,
    CONSTRAINT pk_currencies PRIMARY KEY (currency_id),
    CONSTRAINT uq_currencies_code UNIQUE (code),
    CONSTRAINT chk_currencies_code CHECK (code ~ '^[A-Z]{3}$'),
    CONSTRAINT chk_currencies_name CHECK (length(trim(name)) > 0)
);

CREATE TABLE accounts (
    account_id bigint GENERATED ALWAYS AS IDENTITY,
    account_number varchar(20) NOT NULL,
    branch_id bigint NOT NULL,
    currency_id bigint NOT NULL,
    opening_balance numeric(18,2) NOT NULL,
    opened_on date NOT NULL,
    CONSTRAINT pk_accounts PRIMARY KEY (account_id),
    CONSTRAINT uq_accounts_account_number UNIQUE (account_number),
    CONSTRAINT chk_accounts_number CHECK (account_number ~ '^[0-9]{20}$'),
    CONSTRAINT chk_accounts_opening_balance CHECK (opening_balance >= 0 AND opening_balance <> 'NaN'::numeric),
    CONSTRAINT fk_accounts_branch FOREIGN KEY (branch_id) REFERENCES branches (branch_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_accounts_currency FOREIGN KEY (currency_id) REFERENCES currencies (currency_id) ON DELETE RESTRICT ON UPDATE RESTRICT
);

CREATE TABLE account_clients (
    account_id bigint NOT NULL,
    client_id bigint NOT NULL,
    CONSTRAINT pk_account_clients PRIMARY KEY (account_id, client_id),
    CONSTRAINT fk_account_clients_account FOREIGN KEY (account_id) REFERENCES accounts (account_id) ON DELETE CASCADE ON UPDATE RESTRICT,
    CONSTRAINT fk_account_clients_client FOREIGN KEY (client_id) REFERENCES clients (client_id) ON DELETE RESTRICT ON UPDATE RESTRICT
);

CREATE TABLE cards (
    card_id bigint GENERATED ALWAYS AS IDENTITY,
    account_id bigint NOT NULL,
    last_four varchar(4) NOT NULL,
    expires_on date NOT NULL,
    CONSTRAINT pk_cards PRIMARY KEY (card_id),
    CONSTRAINT chk_cards_last_four CHECK (last_four ~ '^[0-9]{4}$'),
    CONSTRAINT fk_cards_account FOREIGN KEY (account_id) REFERENCES accounts (account_id) ON DELETE RESTRICT ON UPDATE RESTRICT
);

CREATE TABLE transfers (
    transfer_id bigint GENERATED ALWAYS AS IDENTITY,
    created_by_client_id bigint NOT NULL,
    created_at timestamptz NOT NULL,
    CONSTRAINT pk_transfers PRIMARY KEY (transfer_id),
    CONSTRAINT fk_transfers_client FOREIGN KEY (created_by_client_id) REFERENCES clients (client_id) ON DELETE RESTRICT ON UPDATE RESTRICT
);

CREATE TABLE postings (
    posting_id bigint GENERATED ALWAYS AS IDENTITY,
    transfer_id bigint NOT NULL,
    account_id bigint NOT NULL,
    direction varchar(6) NOT NULL,
    amount numeric(18,2) NOT NULL,
    CONSTRAINT pk_postings PRIMARY KEY (posting_id),
    CONSTRAINT uq_postings_transfer_direction UNIQUE (transfer_id, direction),
    CONSTRAINT chk_postings_direction CHECK (direction IN ('debit', 'credit')),
    CONSTRAINT chk_postings_amount CHECK (amount > 0 AND amount <> 'NaN'::numeric),
    CONSTRAINT fk_postings_transfer FOREIGN KEY (transfer_id) REFERENCES transfers (transfer_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_postings_account FOREIGN KEY (account_id) REFERENCES accounts (account_id) ON DELETE RESTRICT ON UPDATE RESTRICT
);

CREATE TABLE loans (
    loan_id bigint GENERATED ALWAYS AS IDENTITY,
    client_id bigint NOT NULL,
    branch_id bigint NOT NULL,
    currency_id bigint NOT NULL,
    principal numeric(18,2) NOT NULL,
    issued_on date NOT NULL,
    CONSTRAINT pk_loans PRIMARY KEY (loan_id),
    CONSTRAINT chk_loans_principal CHECK (principal > 0 AND principal <> 'NaN'::numeric),
    CONSTRAINT fk_loans_client FOREIGN KEY (client_id) REFERENCES clients (client_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_loans_branch FOREIGN KEY (branch_id) REFERENCES branches (branch_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_loans_currency FOREIGN KEY (currency_id) REFERENCES currencies (currency_id) ON DELETE RESTRICT ON UPDATE RESTRICT
);

CREATE TABLE loan_payments (
    loan_payment_id bigint GENERATED ALWAYS AS IDENTITY,
    loan_id bigint NOT NULL,
    amount numeric(18,2) NOT NULL,
    paid_at timestamptz NOT NULL,
    CONSTRAINT pk_loan_payments PRIMARY KEY (loan_payment_id),
    CONSTRAINT chk_loan_payments_amount CHECK (amount > 0 AND amount <> 'NaN'::numeric),
    CONSTRAINT fk_loan_payments_loan FOREIGN KEY (loan_id) REFERENCES loans (loan_id) ON DELETE RESTRICT ON UPDATE RESTRICT
);

CREATE TABLE exchange_rates (
    exchange_rate_id bigint GENERATED ALWAYS AS IDENTITY,
    base_currency_id bigint NOT NULL,
    quote_currency_id bigint NOT NULL,
    rate_date date NOT NULL,
    rate numeric(18,6) NOT NULL,
    CONSTRAINT pk_exchange_rates PRIMARY KEY (exchange_rate_id),
    CONSTRAINT uq_exchange_rates_pair_date UNIQUE (base_currency_id, quote_currency_id, rate_date),
    CONSTRAINT chk_exchange_rates_distinct_currencies CHECK (base_currency_id <> quote_currency_id),
    CONSTRAINT chk_exchange_rates_rate CHECK (rate > 0 AND rate <> 'NaN'::numeric),
    CONSTRAINT fk_exchange_rates_base FOREIGN KEY (base_currency_id) REFERENCES currencies (currency_id) ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_exchange_rates_quote FOREIGN KEY (quote_currency_id) REFERENCES currencies (currency_id) ON DELETE RESTRICT ON UPDATE RESTRICT
);

CREATE INDEX ix_accounts_branch ON accounts (branch_id);
CREATE INDEX ix_accounts_currency ON accounts (currency_id);
CREATE INDEX ix_account_clients_client_account ON account_clients (client_id, account_id);
CREATE INDEX ix_cards_account ON cards (account_id);
CREATE INDEX ix_transfers_client ON transfers (created_by_client_id);
CREATE INDEX ix_postings_account_transfer ON postings (account_id, transfer_id);
CREATE INDEX ix_loans_client ON loans (client_id);
CREATE INDEX ix_loans_branch ON loans (branch_id);
CREATE INDEX ix_loans_currency ON loans (currency_id);
CREATE INDEX ix_loan_payments_loan_paid_at ON loan_payments (loan_id, paid_at);
CREATE INDEX ix_exchange_rates_quote ON exchange_rates (quote_currency_id);

COMMIT;
