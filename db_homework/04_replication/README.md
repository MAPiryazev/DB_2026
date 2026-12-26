# Лабораторная работа 4. Логическая репликация PostgreSQL

## Состав

```
04_replication/
├── compose.yaml               # publisher + subscriber (PostgreSQL 16)
├── publisher-init/01_init.sql # схема app, app.products, 3 строки, replicator, products_pub
├── subscriber-init/01_init.sql# только структура app.products
├── README.md
└── report.pdf
```

## Запуск

Все команды выполняются из `db_homework/04_replication`.

```sh
docker compose up -d
docker compose ps
```

Ожидание: `pg-publisher` (5433→5432) и `pg-subscriber` (5434→5432) в состоянии `healthy`.
Если образ `postgres:16` уже есть локально, а Docker Hub недоступен: `docker compose up -d --pull never`.

## Проверки

Проверка издания и публикации:

```sh
docker compose exec -T publisher psql -U postgres -d appdb -c "SHOW wal_level;" -c "SELECT pubname, puballtables, pubinsert, pubupdate, pubdelete FROM pg_publication;" -c "TABLE app.products;"
docker compose exec -T subscriber psql -U postgres -d appdb -c "SELECT count(*) AS rows_before_subscription FROM app.products;"
```

Ожидание: `wal_level = logical`, `products_pub` с `t/t/t`, на publisher 3 строки, на subscriber 0.

Создание подписки (имя сервиса `publisher`, не `localhost`):

```sh
docker compose exec -T subscriber psql -U postgres -d appdb -c "CREATE SUBSCRIPTION products_sub CONNECTION 'host=publisher port=5432 dbname=appdb user=replicator password=repl_pass' PUBLICATION products_pub;"
sleep 2
docker compose exec -T subscriber psql -U postgres -d appdb -c "SELECT * FROM app.products ORDER BY product_id;" -c "SELECT subname, subenabled, subslotname, subpublications FROM pg_subscription;"
docker compose exec -T publisher psql -U postgres -d appdb -c "SELECT slot_name, slot_type, active, database, confirmed_flush_lsn FROM pg_replication_slots;"
```

Транзакция INSERT/UPDATE/DELETE:

```sh
docker compose exec -T publisher psql -U postgres -d appdb -c "BEGIN; INSERT INTO app.products (product_id, sku, name, price, stock) VALUES (4, 'SKU-004', 'Док-станция', 12800.00, 7); UPDATE app.products SET price = 2400.00, stock = 12, updated_at = now() WHERE product_id = 2; DELETE FROM app.products WHERE product_id = 3; COMMIT;"
docker compose exec -T publisher psql -U postgres -d appdb -c "SELECT product_id, sku, price, stock FROM app.products ORDER BY product_id;"
docker compose exec -T subscriber psql -U postgres -d appdb -c "SELECT product_id, sku, price, stock FROM app.products ORDER BY product_id;"
```

Мониторинг:

```sh
docker compose exec -T publisher psql -U postgres -d appdb -c "SELECT pid, usename, application_name, state, sync_state, sent_lsn, write_lsn, flush_lsn FROM pg_stat_replication;" -c "SELECT slot_name, slot_type, active, database, confirmed_flush_lsn FROM pg_replication_slots;"
docker compose exec -T subscriber psql -U postgres -d appdb -c "SELECT subname, received_lsn, last_msg_send_time, last_msg_receipt_time, latest_end_lsn, latest_end_time FROM pg_stat_subscription;"
```

Пауза подписчика:

```sh
docker compose stop subscriber
docker compose exec -T publisher psql -U postgres -d appdb -c "INSERT INTO app.products VALUES (5, 'SKU-005', 'Веб-камера', 6900.00, 9, now());"
docker compose exec -T publisher psql -U postgres -d appdb -c "SELECT slot_name, active, database, confirmed_flush_lsn FROM pg_replication_slots;" -c "SELECT count(*) AS wal_files, pg_size_pretty(sum(size)) AS total FROM pg_ls_waldir();"
docker compose start subscriber
sleep 3
docker compose exec -T subscriber psql -U postgres -d appdb -c "SELECT * FROM app.products WHERE product_id = 5;"
```

Границы репликации (DDL не реплицируется):

```sh
docker compose exec -T publisher psql -U postgres -d appdb -c "CREATE TABLE app.audit_notes (note_id integer PRIMARY KEY, note_text text NOT NULL);" -c "INSERT INTO app.audit_notes VALUES (1, 'Проверка DDL');"
docker compose exec -T subscriber psql -U postgres -d appdb -c "\dt app.*"
docker compose exec -T subscriber psql -U postgres -d appdb -c "CREATE TABLE app.audit_notes (note_id integer PRIMARY KEY, note_text text NOT NULL);"
docker compose exec -T publisher psql -U postgres -d appdb -c "ALTER PUBLICATION products_pub ADD TABLE app.audit_notes;" -c "GRANT SELECT ON app.audit_notes TO replicator;"
docker compose exec -T subscriber psql -U postgres -d appdb -c "ALTER SUBSCRIPTION products_sub REFRESH PUBLICATION;"
sleep 2
docker compose exec -T subscriber psql -U postgres -d appdb -c "SELECT * FROM app.audit_notes;"
```

## Повторный запуск и очистка

```sh
docker compose down      # остановить, тома сохраняются (подписка и данные остаются)
docker compose up -d     # запустить ранее настроенный стенд
docker compose down -v   # полная очистка: тома удаляются, init-скрипты выполнятся заново,
                         # подписку products_sub придётся создать вручную повторно
```

Init-скрипты выполняются образом PostgreSQL только при первой инициализации пустого тома.

## Фактические наблюдения

- PostgreSQL 16.16 (образ `postgres:16`), Docker 29.6.0, Compose v5.0.2.
- `wal_level = logical`; публикация `products_pub` — `puballtables = f`, `pubinsert/pubupdate/pubdelete = t`.
- После `CREATE SUBSCRIPTION` создан слот `products_sub` (`logical`, `appdb`), начальное копирование перенесло 3 строки.
- Транзакция INSERT/UPDATE/DELETE применена на subscriber; итоговые выборки совпали (строки 1, 2, 4; строки 3 нет).
- Мониторинг: `state = streaming`, `sync_state = async`, `usename = replicator`, `application_name = products_sub`; LSN совпал на всех этапах, задержка `last_msg_receipt_time − last_msg_send_time ≈ 0.14 мс`.
- Во время паузы subscriber слот стал `active = f`, `confirmed_flush_lsn` не продвигался; после запуска строка 5 появилась на subscriber.
- `CREATE TABLE app.audit_notes` публикацией не перенесён; после ручного создания таблицы на subscriber, `ALTER PUBLICATION ... ADD TABLE`, `GRANT SELECT` и `ALTER SUBSCRIPTION ... REFRESH PUBLICATION` строка `(1, 'Проверка DDL')` доехала.

Подробный отчёт: `report.pdf`.
