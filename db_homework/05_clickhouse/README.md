# Лабораторная работа 5. Витрина в ClickHouse через PostgreSQL Engine

## Состав

```text
05_clickhouse/
├── compose.yaml                         # PostgreSQL 16 + ClickHouse 24.8
├── postgres-init/01_init.sql            # схема app, тестовые данные, пользователь clickhouse_reader
├── clickhouse/01_engine_and_mart.sql    # PostgreSQL Engine, факт и витрина
├── clickhouse/02_refresh.sql            # ручное обновление факта и витрины
├── report.html
└── report.pdf
```

## Запуск

Все команды выполняются из `db_homework/05_clickhouse`.

```sh
docker compose up -d
docker compose ps
```

Ожидание: контейнеры `ch-lab-postgres` и `ch-lab-clickhouse` в состоянии `healthy`.

Если образы уже есть локально, а Docker Hub недоступен:

```sh
docker compose up -d --pull never
```

## Проверка PostgreSQL-источника

```sh
docker compose exec postgres psql -U postgres -d shop -c "
SELECT
    status,
    count(*) AS orders_cnt,
    sum(quantity) AS items_sold,
    sum(quantity * unit_price) AS revenue
FROM app.orders
GROUP BY status
ORDER BY status;
"
```

До добавления заказа 1009 ожидается:

```text
cancelled | 1 | 1  | 6000.00
paid      | 7 | 10 | 244000.00
```

## Создание объектов ClickHouse

```sh
docker compose exec -T clickhouse clickhouse-client --multiquery < clickhouse/01_engine_and_mart.sql
```

Проверка таблиц и движков:

```sh
docker compose exec clickhouse clickhouse-client --query "
SELECT database, name, engine
FROM system.tables
WHERE database = 'analytics'
ORDER BY name;
"
```

Ожидание:

```text
analytics    fact_orders           ReplacingMergeTree
analytics    mart_daily_category   ReplacingMergeTree
analytics    pg_orders             PostgreSQL
analytics    pg_products           PostgreSQL
```

## Проверка PostgreSQL Engine

```sh
docker compose exec clickhouse clickhouse-client --query "
SELECT
    o.order_id,
    p.category,
    o.quantity,
    o.unit_price,
    o.status
FROM analytics.pg_orders AS o
INNER JOIN analytics.pg_products AS p
    ON o.product_id = p.product_id
ORDER BY o.order_id;
"
```

`analytics.pg_orders` и `analytics.pg_products` не хранят данные в ClickHouse, а читают таблицы `app.orders` и `app.products` из PostgreSQL во время выполнения запроса.

## Первичный refresh

```sh
docker compose exec -T clickhouse clickhouse-client --multiquery < clickhouse/02_refresh.sql
```

Проверка факта:

```sh
docker compose exec clickhouse clickhouse-client --query "
SELECT
    count(*) AS fact_rows,
    countIf(status = 'paid') AS paid_rows
FROM analytics.fact_orders FINAL;
"
```

Ожидание: `8 | 7`.

Проверка витрины:

```sh
docker compose exec clickhouse clickhouse-client --query "
SELECT
    order_date,
    category,
    orders_cnt,
    items_sold,
    revenue
FROM analytics.mart_daily_category FINAL
ORDER BY order_date, category;
"
```

Суммарная сверка до нового заказа:

```sh
docker compose exec clickhouse clickhouse-client --query "
SELECT
    sum(orders_cnt) AS orders_cnt,
    sum(items_sold) AS items_sold,
    sum(revenue) AS revenue
FROM analytics.mart_daily_category FINAL;
"
```

Ожидание: `7 | 10 | 244000`.

## Добавление заказа и демонстрация ручного refresh

Добавить заказ в PostgreSQL:

```sh
docker compose exec postgres psql -U postgres -d shop -c "
INSERT INTO app.orders VALUES
    (1009, 1, 5, 2, 5500.00, '2026-01-16 18:00', 'paid');
"
```

Проверить, что PostgreSQL Engine сразу видит 9 строк:

```sh
docker compose exec clickhouse clickhouse-client --query "
SELECT count(*) AS pg_orders_rows
FROM analytics.pg_orders;
"
```

Проверить, что локальный факт до refresh ещё содержит 8 логических строк:

```sh
docker compose exec clickhouse clickhouse-client --query "
SELECT count(*) AS fact_rows
FROM analytics.fact_orders FINAL;
"
```

Повторить refresh:

```sh
docker compose exec -T clickhouse clickhouse-client --multiquery < clickhouse/02_refresh.sql
```

Проверить строку нового дня:

```sh
docker compose exec clickhouse clickhouse-client --query "
SELECT order_date, category, orders_cnt, items_sold, revenue
FROM analytics.mart_daily_category FINAL
WHERE order_date = '2026-01-16'
ORDER BY category;
"
```

Ожидание: `2026-01-16 | Периферия | 1 | 2 | 11000`.

Итог после refresh:

```sh
docker compose exec clickhouse clickhouse-client --query "
SELECT
    sum(orders_cnt) AS orders_cnt,
    sum(items_sold) AS items_sold,
    sum(revenue) AS revenue
FROM analytics.mart_daily_category FINAL;
"
```

Ожидание: `8 | 12 | 255000`.

## Метаданные и физические строки

```sh
docker compose exec clickhouse clickhouse-client --query "
SELECT
    table,
    sum(rows) AS rows_in_parts,
    count() AS active_parts
FROM system.parts
WHERE database = 'analytics'
  AND active
GROUP BY table
ORDER BY table;
"
```

Физических строк может быть больше логических, потому что повторный refresh добавляет новые версии строк. `ReplacingMergeTree(loaded_at)` и чтение с `FINAL` возвращают последние логические версии.

## Очистка

Остановить контейнеры с сохранением данных:

```sh
docker compose down
```

Полная очистка контейнеров и томов:

```sh
docker compose down -v
```

После `down -v` PostgreSQL заново создаст исходные данные из `postgres-init/01_init.sql`, а таблицы ClickHouse нужно создать повторно скриптом `clickhouse/01_engine_and_mart.sql`.
