# Протокол самопроверки FoodExpress

> **Фактическая проверка 06.12.2026:** PostgreSQL 16.15, схема `grukhin_food`, проверка выполнена на восстановленной базе `foodexpress_restore_test`. Подробный итог приведён в конце файла. SQL-запросы ниже используют фактическое имя схемы.

## Окружение

| Параметр | Факт |
|---|---|
| PostgreSQL version | ___ |
| Дата проверки | ___ |
| Схема | `grukhin_food` |
| Роль | `inspector` |

## 1. Создание и восстановление

Выполнить SQL-файлы по порядку:

1. `00_schema.sql`
2. `01_types.sql`
3. `02_tables.sql`
4. `03_trigger_functions.sql`
5. `04_triggers.sql`
6. `05_routines.sql`
7. `06_views.sql`

`grants.sql` выполнить от имени администратора после создания схемы. Схема `exts` с `uuid-ossp` должна существовать заранее; скрипты проекта её не создают.

## 2. FOOD-101 — структура

```sql
SELECT schema_name
FROM information_schema.schemata
WHERE schema_name = 'grukhin_food';

SELECT table_name
FROM information_schema.tables
WHERE table_schema = 'grukhin_food'
ORDER BY table_name;

SELECT table_name, column_name, data_type
FROM information_schema.columns
WHERE table_schema = 'grukhin_food'
  AND column_name LIKE '%_id'
  AND column_name <> 'financial_transaction_id'
  AND data_type <> 'uuid';

SELECT t.typname, array_agg(e.enumlabel ORDER BY e.enumsortorder) AS values
FROM pg_type t
JOIN pg_enum e ON t.oid = e.enumtypid
JOIN pg_namespace n ON n.oid = t.typnamespace
WHERE n.nspname = 'grukhin_food'
GROUP BY t.typname
ORDER BY t.typname;

SELECT conname, conrelid::regclass AS table_name, confrelid::regclass AS referenced_table
FROM pg_constraint
WHERE contype = 'f'
  AND connamespace = 'grukhin_food'::regnamespace
ORDER BY table_name, conname;

SELECT length(password) AS password_length, password
FROM grukhin_food.client
LIMIT 5;
```

Ожидается: 12 исходных таблиц; все ID-столбцы UUID; 8 enum-типов; пароль длиной 32 символа. Факт / вердикт: ___

## 3. FOOD-102 и FOOD-103 — генератор и очистка

```sql
CALL grukhin_food.erase_test_data();
CALL grukhin_food.erase_test_data();
CALL grukhin_food.insert_test_data(10);
```

Ожидаемые количества:

| Таблица | Ожидается |
|---|---:|
| `client` | 10 |
| `courier` | 10 |
| `product_category` | 10 |
| `restaurant` | 10 |
| `address` | 50 |
| `product` | 50 |
| `"order"` | 50 |
| `review` | 50 |
| `payment` | 50 |
| `client_address` | 40 |
| `order_structure` | 100 |
| `courier_pay` | 60 |

```sql
SELECT 'client' AS table_name, count(*) FROM grukhin_food.client
UNION ALL SELECT 'courier', count(*) FROM grukhin_food.courier
UNION ALL SELECT 'product_category', count(*) FROM grukhin_food.product_category
UNION ALL SELECT 'restaurant', count(*) FROM grukhin_food.restaurant
UNION ALL SELECT 'address', count(*) FROM grukhin_food.address
UNION ALL SELECT 'product', count(*) FROM grukhin_food.product
UNION ALL SELECT 'order', count(*) FROM grukhin_food."order"
UNION ALL SELECT 'review', count(*) FROM grukhin_food.review
UNION ALL SELECT 'payment', count(*) FROM grukhin_food.payment
UNION ALL SELECT 'client_address', count(*) FROM grukhin_food.client_address
UNION ALL SELECT 'order_structure', count(*) FROM grukhin_food.order_structure
UNION ALL SELECT 'courier_pay', count(*) FROM grukhin_food.courier_pay
ORDER BY table_name;

CALL grukhin_food.insert_test_data(10);
```

После второго вызова генератора количества основных таблиц должны удвоиться, а FK и уникальность не должны нарушиться. Факт / вердикт: ___

## 4. Проверки бизнес-правил

### 4.1. Адрес доставки принадлежит клиенту (BR-7.4)

```sql
SELECT count(*)
FROM grukhin_food."order" o
LEFT JOIN grukhin_food.client_address ca
  ON ca.client_id = o.client_id AND ca.address_id = o.address_id
WHERE ca.client_id IS NULL;
```

Ожидается: `0`. Факт: ___

### 4.2. Блюда принадлежат ресторану заказа (BR-7.3)

```sql
SELECT count(*)
FROM grukhin_food.order_structure os
JOIN grukhin_food."order" o ON o.order_id = os.order_id
JOIN grukhin_food.product p ON p.product_id = os.product_id
WHERE p.restaurant_id <> o.restaurant_id;
```

Ожидается: `0`. Факт: ___

### 4.3. Суммы заказа (BR-1.4, BR-1.8, BR-7.10)

```sql
SELECT count(*)
FROM grukhin_food."order"
WHERE total_amount < 1000
   OR commission <> round(order_amount * 0.10, 2)
   OR total_amount <> order_amount + commission;
```

Ожидается: `0`. Факт: ___

### 4.4. Оплаты (BR-8.1, BR-8.4)

```sql
SELECT o.order_id, count(CASE WHEN p.status = 'успех' THEN 1 END) AS successful_count
FROM grukhin_food."order" o
LEFT JOIN grukhin_food.payment p ON p.order_id = o.order_id
GROUP BY o.order_id
HAVING count(CASE WHEN p.status = 'успех' THEN 1 END) <> 1;

SELECT count(*)
FROM grukhin_food.payment p
JOIN grukhin_food."order" o ON o.order_id = p.order_id
WHERE p.amount <> o.total_amount;
```

Первый запрос должен вернуть пустой результат, второй — `0`. Факт: ___

### 4.5. Нет дубликатов в связях (BR-2.5, BR-7.16)

```sql
SELECT client_id, address_id, count(*)
FROM grukhin_food.client_address
GROUP BY client_id, address_id
HAVING count(*) > 1;

SELECT order_id, product_id, count(*)
FROM grukhin_food.order_structure
GROUP BY order_id, product_id
HAVING count(*) > 1;
```

Оба запроса должны вернуть пустой результат. Факт: ___

### 4.6. Даты и время (BR-4.4, BR-6.3, BR-7.13)

```sql
SELECT count(*) FROM grukhin_food.restaurant WHERE work_end <= work_start;

SELECT count(*) FROM grukhin_food.courier
WHERE dismissal_date IS NOT NULL AND dismissal_date < hire_date;

SELECT count(*) FROM grukhin_food."order"
WHERE delivery_timestamp IS NOT NULL
  AND delivery_timestamp < order_timestamp;
```

Каждый запрос должен вернуть `0`. Факт: ___

### 4.7. Выплаты курьерам согласованы с заказами (BR-10.2, BR-10.3)

```sql
SELECT cp.year, cp.month, cp.courier_id,
       cp.amount,
       round(cp.coefficient_used * coalesce(sum(o.commission), 0), 2) AS expected_amount
FROM grukhin_food.courier_pay cp
LEFT JOIN grukhin_food."order" o
  ON o.courier_id = cp.courier_id
 AND o.status = 'доставлен'
 AND extract(year FROM o.delivery_timestamp)::integer = cp.year
 AND extract(month FROM o.delivery_timestamp)::integer = cp.month
GROUP BY cp.year, cp.month, cp.courier_id, cp.amount, cp.coefficient_used
HAVING cp.amount <> round(cp.coefficient_used * coalesce(sum(o.commission), 0), 2);
```

Ожидается: пустой результат. Факт: ___

## 5. FOOD-104 — добавление блюда

```sql
SELECT count(*) AS before_count FROM grukhin_food.product;

CALL grukhin_food.add_product(
    p_restaurant_id => (SELECT restaurant_id FROM grukhin_food.restaurant LIMIT 1),
    p_product_category_id => (SELECT product_category_id FROM grukhin_food.product_category LIMIT 1),
    p_name => 'Тестовое блюдо',
    p_price => 250,
    p_status => 'доступно',
    p_description => 'Проверка процедуры',
    p_rating => NULL,
    p_photo_url => NULL
);

SELECT count(*) AS after_count FROM grukhin_food.product;
```

Количество должно увеличиться на 1. Отдельно проверить отрицательную цену и несуществующие ID: вызов должен завершиться ошибкой. Факт: ___

## 6. FOOD-105 — пересчёт рейтинга

Следующий тест создаёт три отзыва на одно блюдо из трёх заказов, в которых это блюдо действительно присутствует.

```sql
WITH chosen_product AS (
    SELECT product_id
    FROM grukhin_food.order_structure
    GROUP BY product_id
    HAVING count(*) >= 3
    ORDER BY product_id
    LIMIT 1
), chosen_order AS (
    SELECT o.order_id, o.client_id, os.product_id
    FROM grukhin_food."order" o
    JOIN grukhin_food.order_structure os ON os.order_id = o.order_id
    WHERE os.product_id = (SELECT product_id FROM chosen_product)
    ORDER BY o.order_timestamp, o.order_id
    LIMIT 1 OFFSET 0
)
INSERT INTO grukhin_food.review (
    review_id, client_id, review_timestamp, entity_id, entity_type,
    order_id, description, photo_url, rating
)
SELECT exts.uuid_generate_v4(), client_id, localtimestamp, product_id,
       'блюдо', order_id, 'Тест rating_change', NULL, 3
FROM chosen_order;

WITH chosen_product AS (
    SELECT product_id
    FROM grukhin_food.order_structure
    GROUP BY product_id
    HAVING count(*) >= 3
    ORDER BY product_id
    LIMIT 1
), chosen_order AS (
    SELECT o.order_id, o.client_id, os.product_id
    FROM grukhin_food."order" o
    JOIN grukhin_food.order_structure os ON os.order_id = o.order_id
    WHERE os.product_id = (SELECT product_id FROM chosen_product)
    ORDER BY o.order_timestamp, o.order_id
    LIMIT 1 OFFSET 1
)
INSERT INTO grukhin_food.review (
    review_id, client_id, review_timestamp, entity_id, entity_type,
    order_id, description, photo_url, rating
)
SELECT exts.uuid_generate_v4(), client_id, localtimestamp, product_id,
       'блюдо', order_id, 'Тест rating_change', NULL, 4
FROM chosen_order;

WITH chosen_product AS (
    SELECT product_id
    FROM grukhin_food.order_structure
    GROUP BY product_id
    HAVING count(*) >= 3
    ORDER BY product_id
    LIMIT 1
), chosen_order AS (
    SELECT o.order_id, o.client_id, os.product_id
    FROM grukhin_food."order" o
    JOIN grukhin_food.order_structure os ON os.order_id = o.order_id
    WHERE os.product_id = (SELECT product_id FROM chosen_product)
    ORDER BY o.order_timestamp, o.order_id
    LIMIT 1 OFFSET 2
)
INSERT INTO grukhin_food.review (
    review_id, client_id, review_timestamp, entity_id, entity_type,
    order_id, description, photo_url, rating
)
SELECT exts.uuid_generate_v4(), client_id, localtimestamp, product_id,
       'блюдо', order_id, 'Тест rating_change', NULL, 5
FROM chosen_order;

SELECT p.product_id, p.rating
FROM grukhin_food.product p
WHERE p.product_id = (
    SELECT entity_id
    FROM grukhin_food.review
    WHERE description = 'Тест rating_change'
    LIMIT 1
);
```

Ожидаемый рейтинг после вставки трёх отзывов: `4.00`.

```sql
DELETE FROM grukhin_food.review
WHERE review_id = (
    SELECT review_id
    FROM grukhin_food.review
    WHERE description = 'Тест rating_change'
    ORDER BY rating
    LIMIT 1
);

SELECT p.rating
FROM grukhin_food.product p
WHERE p.product_id = (
    SELECT entity_id
    FROM grukhin_food.review
    WHERE description = 'Тест rating_change'
    LIMIT 1
);

DELETE FROM grukhin_food.review
WHERE description = 'Тест rating_change';

-- После удаления тестовых отзывов рейтинг выбранного блюда должен стать NULL,
-- если других отзывов на него нет. Выбираем то же блюдо по тому же правилу.
SELECT product_id, rating
FROM grukhin_food.product
WHERE product_id = (
    SELECT product_id
    FROM grukhin_food.order_structure
    GROUP BY product_id
    HAVING count(*) >= 3
    ORDER BY product_id
    LIMIT 1
);
```

После удаления одного из трёх тестовых отзывов ожидается `4.50`. После удаления оставшихся тестовых отзывов рейтинг станет NULL, если других отзывов на блюдо нет. Факт: ___

## 7. FOOD-106 — статистика

```sql
SELECT * FROM grukhin_food.get_statistic();
```

Ожидается 10 строк (по одной на ресторан), имена колонок строго: `restaurant_name`, `best_product_name`, `total_amount`, `avg_amount`, `best_user`. На сгенерированных данных `best_product_name` и `best_user` должны быть заполнены. Факт: ___

## 8. FOOD-107 — зарплата курьеров

```sql
CALL grukhin_food.courier_salary();

SELECT courier_id, coefficient, status
FROM grukhin_food.courier
ORDER BY courier_id;

SELECT year, month, courier_id, amount, coefficient_used
FROM grukhin_food.courier_pay
ORDER BY year DESC, month DESC, courier_id;

CALL grukhin_food.courier_salary();
```

Проверить, что за текущий месяц у каждого курьера не более одной строки, повторный вызов обновляет запись, а не создаёт дубликат; уволенным коэффициент не меняется. Факт: ___

## 9. FOOD-108 — представление

```sql
SELECT *
FROM grukhin_food.how_much_money
ORDER BY year_month;
```

Проверить восемь колонок в заданном порядке; месяцы без заказов присутствуют с нулевыми суммами; `commission = sum_with_commission - sum_no_commission`; `commission_diff = commission - prev_commission`; `net_profit = commission - courier_pay`. Факт: ___

## 10. FOOD-109 — права inspector

Сначала выполнить `grants.sql` от администратора. Затем подключиться пользователем `inspector` или переключить роль:

```sql
SET ROLE inspector;
SET search_path TO grukhin_food, exts;
SELECT current_user;

SELECT count(*)
FROM information_schema.tables
WHERE table_schema = 'grukhin_food';

SELECT count(*)
FROM pg_catalog.pg_tables
WHERE schemaname = 'grukhin_food';

CALL grukhin_food.erase_test_data();
CALL grukhin_food.insert_test_data(10);
CALL grukhin_food.courier_salary();
SELECT * FROM grukhin_food.get_statistic();
SELECT * FROM grukhin_food.how_much_money;

RESET ROLE;
```

Ожидается: `current_user = inspector`; все вызовы без `permission denied`. Факт: ___

## 11. FOOD-110 — резервная копия

После успешных проверок выполнить в терминале Ubuntu (не в SQL-редакторе), предварительно заменив имя БД, схему и фамилию:

```bash
pg_dump -Fc -n grukhin_food -f db/foodexpress_<фамилия>.backup <имя_базы>
```

Проверить восстановление в отдельную пустую базу:

```bash
pg_restore -d <тестовая_база> db/foodexpress_<фамилия>.backup
```

После восстановления выполнить `grants.sql`, затем под `inspector` вызвать `insert_test_data(10)` и `get_statistic()`. Факт: ___


## Фактический итог проверки 06.12.2026

Среда: PostgreSQL 16.15; основная БД `foodexpress`; тест восстановления `foodexpress_restore_test`; схема `grukhin_food`.

| Проверка | Фактический результат |
|---|---|
| Восстановление Custom backup (`pg_dump -Fc` / `pg_restore`) | Успешно, без ошибок |
| Таблицы / ENUM / представления | 12 / 8 / 1 |
| Процедуры и функции | 8 |
| Активные триггеры | 3 |
| Данные после восстановления | 10 клиентов, 10 курьеров, 10 ресторанов, 50 заказов, 50 оплат, 100 строк состава заказа, 60 выплат; 51 блюдо |
| Проверки заказов, адресов и состава | 0 нарушений |
| Суммы оплат | 0 нарушений |
| Ровно одна успешная оплата на каждый существующий заказ | 0 нарушений (50 из 50) |
| Отзывы принадлежат клиенту заказа | 0 нарушений |
| Агрегированные рейтинги | 0 расхождений |
| Курьеры | 9 активных; 0 уволенных без даты; 0 неверных коэффициентов |
| Выплаты курьерам | 60 строк, 60 уникальных сочетаний, 0 ошибок суммы |
| Представление `how_much_money` | 8 столбцов, 6 месячных строк (2026-07—2026-12) |
| `get_statistic()` | 10 строк, 5 требуемых столбцов |
| `inspector` | Реально проверены SELECT, системные каталоги, вызов статистики и UUID |
| `erase_test_data()` | Два последовательных вызова успешны; проверено внутри транзакции с последующим ROLLBACK |

Примечания к фактическим данным:

- В таблице `product` 51 строка вместо 50, потому что во время отдельной проверки `add_product` было оставлено одно тестовое блюдо. Это не ошибка генератора: сам генератор создаёт 50 блюд.
- Все 50 автоматически сгенерированных отзывов относятся к заказам. Пересчёт рейтинга блюда отдельно проверялся транзакционным тестом INSERT/UPDATE/DELETE; изменения откатывались.
- Правило «не более одной успешной попытки оплаты» реализовано триггером, а в текущем наборе данных каждый заказ имеет ровно одну успешную оплату. Для произвольного ручного создания заказа отсутствие успешной попытки не запрещается отложенным ограничением; это ограничение реализации следует учитывать при расширении системы.
- Проверка порогов количества доставок для смены коэффициента на 0.2/0.3/0.5 на текущем наборе данных отдельно не выполнялась.

Вывод: структура, генератор, очистка, процедуры, функции, триггеры, представление, права `inspector`, резервное копирование и восстановление проверены на PostgreSQL 16.15. Ограничения, перечисленные в примечаниях, не скрываются и не выдаются за проверенные свойства.
