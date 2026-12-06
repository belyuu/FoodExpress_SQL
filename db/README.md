# FoodExpress — порядок запуска и сдачи

## Схема и окружение

Используется схема `grukhin_food`. Требуется PostgreSQL 15+ и заранее созданные `exts` / `uuid-ossp` (в проектных SQL они намеренно не пересоздаются).

## Порядок запуска SQL

1. `schema/00_schema.sql`
2. `schema/01_types.sql`
3. `schema/02_tables.sql`
4. `schema/03_trigger_functions.sql`
5. `schema/04_triggers.sql`
6. `schema/05_routines.sql`
7. `schema/06_views.sql`
8. `schema/grants.sql` — от администратора PostgreSQL.

После этого запустить генератор и статистику:

```sql
CALL grukhin_food.erase_test_data();
CALL grukhin_food.insert_test_data(10);
SELECT * FROM grukhin_food.get_statistic();
SELECT * FROM grukhin_food.how_much_money;
```

Полный протокол фактической проверки находится в `db/tests.md`.

## Резервная копия

Резервная копия формата Custom создаётся в терминале Ubuntu:

```bash
pg_dump -Fc -n grukhin_food -f foodexpress_grukhin.backup foodexpress
```

Проверенное восстановление выполнялось в отдельную базу `foodexpress_restore_test`. После восстановления необходимо выполнить `grants.sql`.
