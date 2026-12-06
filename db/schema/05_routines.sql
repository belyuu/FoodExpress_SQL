-- FOOD-102 / FOOD-103. Очистка и генератор тестовых данных.

CREATE PROCEDURE grukhin_food.erase_test_data()
LANGUAGE plpgsql
AS $$
BEGIN
    -- Удаляем дочерние записи раньше родительских из-за внешних ключей.
    DELETE FROM grukhin_food.order_structure;
    DELETE FROM grukhin_food.payment;
    DELETE FROM grukhin_food.review;
    DELETE FROM grukhin_food.courier_pay;
    DELETE FROM grukhin_food."order";
    DELETE FROM grukhin_food.product;
    DELETE FROM grukhin_food.restaurant;
    DELETE FROM grukhin_food.client_address;
    DELETE FROM grukhin_food.courier;
    DELETE FROM grukhin_food.product_category;
    DELETE FROM grukhin_food.address;
    DELETE FROM grukhin_food.client;
END;
$$;

CREATE PROCEDURE grukhin_food.insert_test_data(p_value integer)
LANGUAGE plpgsql
AS $$
DECLARE
    v_client_ids uuid[] := ARRAY[]::uuid[];
    v_courier_ids uuid[] := ARRAY[]::uuid[];
    v_category_ids uuid[] := ARRAY[]::uuid[];
    v_restaurant_ids uuid[] := ARRAY[]::uuid[];
    v_address_ids uuid[] := ARRAY[]::uuid[];
    v_product_ids uuid[] := ARRAY[]::uuid[];
    v_order_id uuid;
    v_uuid uuid;
    v_client_idx integer;
    v_restaurant_idx integer;
    v_courier_idx integer;
    v_product_idx_1 integer;
    v_product_idx_2 integer;
    v_order_amount numeric(12,2);
    v_commission numeric(12,2);
    v_total_amount numeric(12,2);
    v_order_timestamp timestamp;
    v_delivery_timestamp timestamp;
    v_courier_status grukhin_food.courier_status;
    v_coefficient numeric(3,2);
    v_new_coefficient numeric(3,2);
    v_delivery_count integer;
    v_commission_sum numeric(12,2);
    v_month_start timestamp;
    v_hire_date date;
    v_dismissal_date date;
    v_phone varchar(12);
    v_i integer;
BEGIN
    IF p_value IS NULL OR p_value < 1 THEN
        RAISE EXCEPTION 'Параметр insert_test_data должен быть положительным целым числом';
    END IF;

    -- 1. Клиенты. UUID в логине и телефоне исключает совпадения при повторных вызовах.
    FOR v_i IN 1..p_value LOOP
        v_uuid := exts.uuid_generate_v4();
        v_client_ids := v_client_ids || v_uuid;
        v_phone := '7' || substring(v_uuid::text, 1, 10);

        INSERT INTO grukhin_food.client (
            client_id, login, password, phone_number
        ) VALUES (
            v_uuid,
            'client_' || substring(v_uuid::text, 1, 12),
            md5(random()::text),
            v_phone
        );
    END LOOP;

    -- 2. Курьеры. При p_value > 1 последний курьер уволен, остальные работают.
    -- Первый курьер всегда активен: выполняется BR-6.6.
    FOR v_i IN 1..p_value LOOP
        v_uuid := exts.uuid_generate_v4();
        v_courier_ids := v_courier_ids || v_uuid;
        v_phone := '7' || substring(v_uuid::text, 1, 10);
        v_hire_date := current_date - 180;

        IF p_value > 1 AND v_i = p_value THEN
            v_courier_status := 'уволен';
            v_dismissal_date := current_date;
        ELSE
            v_courier_status := (enum_range(NULL::grukhin_food.courier_status))[1];
            v_dismissal_date := NULL;
        END IF;

        INSERT INTO grukhin_food.courier (
            courier_id, fio, phone_number, status, hire_date,
            dismissal_date, coefficient
        ) VALUES (
            v_uuid,
            'Курьер ' || v_i || ' ' || substring(v_uuid::text, 1, 8),
            v_phone,
            v_courier_status,
            v_hire_date,
            v_dismissal_date,
            0.10
        );
    END LOOP;

    -- 3. Категории.
    FOR v_i IN 1..p_value LOOP
        v_uuid := exts.uuid_generate_v4();
        v_category_ids := v_category_ids || v_uuid;
        INSERT INTO grukhin_food.product_category (
            product_category_id, product_category_name
        ) VALUES (
            v_uuid,
            'Категория_' || v_i || '_' || substring(v_uuid::text, 1, 8)
        );
    END LOOP;

    -- 4. Адреса: первые p_value предназначены ресторанам,
    -- остальные 4 * p_value связываются с клиентами.
    FOR v_i IN 1..(p_value * 5) LOOP
        v_uuid := exts.uuid_generate_v4();
        v_address_ids := v_address_ids || v_uuid;
        INSERT INTO grukhin_food.address (
            address_id, street, house_number, apartment_office
        ) VALUES (
            v_uuid,
            'Улица ' || v_i || '_' || substring(v_uuid::text, 1, 8),
            (floor(random() * 100)::integer + 1)::varchar,
            CASE
                WHEN random() < 0.7 THEN (floor(random() * 200)::integer + 1)::varchar
                ELSE NULL
            END
        );
    END LOOP;

    -- 5. Рестораны: каждому выделяется отдельный адрес.
    FOR v_i IN 1..p_value LOOP
        v_uuid := exts.uuid_generate_v4();
        v_restaurant_ids := v_restaurant_ids || v_uuid;
        INSERT INTO grukhin_food.restaurant (
            restaurant_id, restaurant_name, address_id, description,
            work_start, work_end, company_details, rating, status
        ) VALUES (
            v_uuid,
            'Ресторан_' || v_i || '_' || substring(v_uuid::text, 1, 8),
            v_address_ids[v_i],
            'Тестовое описание ресторана ' || v_i,
            time '08:00',
            time '23:00',
            'Тестовые юридические реквизиты ' || substring(v_uuid::text, 1, 12),
            NULL,
            (enum_range(NULL::grukhin_food.restaurant_status))[1]
        );
    END LOOP;

    -- 6. Каждый клиент связан со всеми четырьмя выделенными ему адресами.
    FOR v_i IN 1..p_value LOOP
        FOR v_client_idx IN 1..4 LOOP
            INSERT INTO grukhin_food.client_address (client_id, address_id)
            VALUES (
                v_client_ids[v_i],
                v_address_ids[p_value + (v_i - 1) * 4 + v_client_idx]
            );
        END LOOP;
    END LOOP;

    -- 7. Пять блюд на ресторан. Цена каждого не меньше 600 ₽,
    -- поэтому две позиции заказа гарантированно дают сумму не менее 1200 ₽.
    FOR v_i IN 1..(p_value * 5) LOOP
        v_uuid := exts.uuid_generate_v4();
        v_product_ids := v_product_ids || v_uuid;
        v_restaurant_idx := ((v_i - 1) / 5) + 1;

        INSERT INTO grukhin_food.product (
            product_id, product_name, product_category_id, price,
            restaurant_id, photo_url, rating, status, description
        ) VALUES (
            v_uuid,
            'Блюдо_' || v_i || '_' || substring(v_uuid::text, 1, 8),
            v_category_ids[mod(v_i - 1, p_value) + 1],
            (600 + floor(random() * 901))::numeric(10,2),
            v_restaurant_ids[v_restaurant_idx],
            NULL,
            NULL,
            (enum_range(NULL::grukhin_food.product_status))[1],
            'Тестовое описание блюда ' || v_i
        );
    END LOOP;

    -- 8. Заказы: все доставлены, имеют две позиции из одного ресторана,
    -- адрес выбран из client_address того же клиента.
    FOR v_i IN 1..(p_value * 5) LOOP
        v_client_idx := mod(v_i - 1, p_value) + 1;
        v_restaurant_idx := mod(v_i - 1, p_value) + 1;
        v_courier_idx := mod(v_i - 1, p_value) + 1;
        v_product_idx_1 := (v_restaurant_idx - 1) * 5 + 1;
        v_product_idx_2 := (v_restaurant_idx - 1) * 5 + 2;

        SELECT sum(price) INTO v_order_amount
        FROM grukhin_food.product
        WHERE product_id = v_product_ids[v_product_idx_1]
           OR product_id = v_product_ids[v_product_idx_2];

        v_commission := round(v_order_amount * 0.10, 2);
        v_total_amount := v_order_amount + v_commission;
        v_order_timestamp := localtimestamp
            - floor(random() * 140)::integer * interval '1 day'
            - interval '1 day'
            - interval '1 hour';
        v_delivery_timestamp := v_order_timestamp + interval '45 minutes';
        v_order_id := exts.uuid_generate_v4();

        INSERT INTO grukhin_food."order" (
            order_id, courier_id, client_id, address_id, restaurant_id,
            order_timestamp, delivery_timestamp, order_amount, commission,
            total_amount, status, pay_status, description
        ) VALUES (
            v_order_id,
            v_courier_ids[v_courier_idx],
            v_client_ids[v_client_idx],
            v_address_ids[p_value + (v_client_idx - 1) * 4 + 1],
            v_restaurant_ids[v_restaurant_idx],
            v_order_timestamp,
            v_delivery_timestamp,
            v_order_amount,
            v_commission,
            v_total_amount,
            (enum_range(NULL::grukhin_food.order_status))[4],
            (enum_range(NULL::grukhin_food.order_pay_status))[2],
            'Тестовый заказ ' || v_i
        );

        INSERT INTO grukhin_food.order_structure (order_id, product_id, quantity)
        VALUES (v_order_id, v_product_ids[v_product_idx_1], 1.000);

        INSERT INTO grukhin_food.order_structure (order_id, product_id, quantity)
        VALUES (v_order_id, v_product_ids[v_product_idx_2], 1.000);

        -- Одна успешная попытка на каждый заказ: BR-8.1.
        INSERT INTO grukhin_food.payment (
            payment_id, order_id, payment_type, amount,
            financial_transaction_id, transaction_timestamp, status
        ) VALUES (
            exts.uuid_generate_v4(),
            v_order_id,
            (enum_range(NULL::grukhin_food.payment_type))[
                floor(random() * cardinality(enum_range(NULL::grukhin_food.payment_type)))::integer + 1
            ],
            v_total_amount,
            exts.uuid_generate_v4()::varchar,
            v_order_timestamp,
            (enum_range(NULL::grukhin_food.payment_status))[1]
        );

        -- Генерируем отзыв на заказ. Поэтому у блюд и ресторанов без отзывов
        -- агрегированный рейтинг остаётся NULL. Отдельные типы отзывов
        -- проверяются в tests.md.
        INSERT INTO grukhin_food.review (
            review_id, client_id, review_timestamp, entity_id, entity_type,
            order_id, description, photo_url, rating
        ) VALUES (
            exts.uuid_generate_v4(),
            v_client_ids[v_client_idx],
            v_delivery_timestamp,
            v_order_id,
            (enum_range(NULL::grukhin_food.review_entity_type))[3],
            v_order_id,
            'Тестовый отзыв на заказ ' || v_i,
            NULL,
            (floor(random() * 5)::integer + 1)::numeric(2,1)
        );
    END LOOP;

    -- 9. История выплат за шесть месяцев. Коэффициент каждого месяца
    -- применяется к сумме комиссий этого месяца; новый коэффициент
    -- рассчитывается на следующий месяц. Другие процедуры не вызываются.
    FOR v_i IN 1..p_value LOOP
        v_coefficient := 0.10;

        FOR v_month_start IN
            SELECT month_start
            FROM generate_series(
                date_trunc('month', current_date - interval '5 months'),
                date_trunc('month', current_date),
                interval '1 month'
            ) AS months(month_start)
        LOOP
            SELECT count(*), coalesce(sum(commission), 0)
            INTO v_delivery_count, v_commission_sum
            FROM grukhin_food."order"
            WHERE courier_id = v_courier_ids[v_i]
              AND status = 'доставлен'
              AND delivery_timestamp >= v_month_start
              AND delivery_timestamp < v_month_start + interval '1 month';

            INSERT INTO grukhin_food.courier_pay (
                year, month, courier_id, amount, coefficient_used
            ) VALUES (
                extract(year FROM v_month_start)::integer,
                extract(month FROM v_month_start)::integer,
                v_courier_ids[v_i],
                round(v_coefficient * v_commission_sum, 2),
                v_coefficient
            );

            IF v_delivery_count <= 150 THEN
                v_new_coefficient := 0.10;
            ELSIF v_delivery_count <= 250 THEN
                v_new_coefficient := 0.20;
            ELSIF v_delivery_count <= 500 THEN
                v_new_coefficient := 0.30;
            ELSE
                v_new_coefficient := 0.50;
            END IF;

            v_coefficient := v_new_coefficient;
        END LOOP;

        -- В поле courier.coefficient хранится коэффициент на следующий месяц.
        -- Уволенному курьеру новый коэффициент не назначаем (BR-10.6).
        UPDATE grukhin_food.courier
        SET coefficient = v_coefficient
        WHERE courier_id = v_courier_ids[v_i]
          AND status <> 'уволен';
    END LOOP;
END;
$$;

-- FOOD-104. Добавление блюда. FK и CHECK остаются последним уровнем проверки.
CREATE PROCEDURE grukhin_food.add_product(
    p_restaurant_id uuid,
    p_product_category_id uuid,
    p_name varchar(150),
    p_price numeric(10,2),
    p_status grukhin_food.product_status,
    p_description text,
    p_rating numeric(3,2) DEFAULT NULL,
    p_photo_url text DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM grukhin_food.restaurant
        WHERE restaurant_id = p_restaurant_id
    ) THEN
        RAISE EXCEPTION 'Ресторан с указанным restaurant_id не существует';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM grukhin_food.product_category
        WHERE product_category_id = p_product_category_id
    ) THEN
        RAISE EXCEPTION 'Категория с указанным product_category_id не существует';
    END IF;

    INSERT INTO grukhin_food.product (
        product_id, product_name, product_category_id, price,
        restaurant_id, photo_url, rating, status, description
    ) VALUES (
        exts.uuid_generate_v4(), p_name, p_product_category_id, p_price,
        p_restaurant_id, p_photo_url, p_rating, p_status, p_description
    );
END;
$$;

-- FOOD-107. Выплата за текущий месяц и коэффициент на следующий месяц.
CREATE PROCEDURE grukhin_food.courier_salary()
LANGUAGE plpgsql
AS $$
DECLARE
    v_courier_ids uuid[];
    v_courier_status grukhin_food.courier_status;
    v_courier_coefficient numeric(3,2);
    v_courier_id uuid;
    v_i integer;
    v_month_start timestamp;
    v_delivery_count integer;
    v_commission_sum numeric(12,2);
    v_amount numeric(12,2);
    v_coefficient_used numeric(3,2);
    v_new_coefficient numeric(3,2);
    v_year integer;
    v_month integer;
BEGIN
    v_month_start := date_trunc('month', current_date);
    v_year := extract(year FROM v_month_start)::integer;
    v_month := extract(month FROM v_month_start)::integer;

    SELECT array_agg(courier_id) INTO v_courier_ids
    FROM grukhin_food.courier;

    FOR v_i IN 1..coalesce(array_length(v_courier_ids, 1), 0) LOOP
        v_courier_id := v_courier_ids[v_i];

        SELECT coefficient, status
        INTO v_courier_coefficient, v_courier_status
        FROM grukhin_food.courier
        WHERE courier_id = v_courier_id;

        SELECT count(*), coalesce(sum(commission), 0)
        INTO v_delivery_count, v_commission_sum
        FROM grukhin_food."order"
        WHERE courier_id = v_courier_id
          AND status = 'доставлен'
          AND delivery_timestamp >= v_month_start
          AND delivery_timestamp < v_month_start + interval '1 month';

        -- Если генератор уже создал выплату за этот месяц, используем
        -- сохранённый коэффициент этого месяца, а не коэффициент следующего.
        SELECT coefficient_used INTO v_coefficient_used
        FROM grukhin_food.courier_pay
        WHERE year = v_year AND month = v_month
          AND courier_id = v_courier_id;

        IF NOT FOUND THEN
            v_coefficient_used := v_courier_coefficient;
        END IF;

        v_amount := round(v_coefficient_used * v_commission_sum, 2);

        IF v_delivery_count <= 150 THEN
            v_new_coefficient := 0.10;
        ELSIF v_delivery_count <= 250 THEN
            v_new_coefficient := 0.20;
        ELSIF v_delivery_count <= 500 THEN
            v_new_coefficient := 0.30;
        ELSE
            v_new_coefficient := 0.50;
        END IF;

        UPDATE grukhin_food.courier_pay
        SET amount = v_amount,
            coefficient_used = v_coefficient_used
        WHERE year = v_year
          AND month = v_month
          AND courier_id = v_courier_id;

        IF NOT FOUND THEN
            INSERT INTO grukhin_food.courier_pay (
                year, month, courier_id, amount, coefficient_used
            ) VALUES (
                v_year, v_month, v_courier_id,
                v_amount, v_coefficient_used
            );
        END IF;

        IF v_courier_status <> 'уволен' THEN
            UPDATE grukhin_food.courier
            SET coefficient = v_new_coefficient
            WHERE courier_id = v_courier_id;
        END IF;
    END LOOP;
END;
$$;

-- FOOD-106. Агрегация доставленных заказов по ресторану.
CREATE FUNCTION grukhin_food.get_statistic()
RETURNS TABLE (
    restaurant_name varchar(150),
    best_product_name varchar(150),
    total_amount numeric,
    avg_amount numeric,
    best_user varchar(50)
)
LANGUAGE sql
AS $$
WITH delivered_orders AS MATERIALIZED (
    SELECT order_id, restaurant_id, client_id, total_amount
    FROM grukhin_food."order"
    WHERE status = 'доставлен'
),
restaurant_totals AS (
    SELECT r.restaurant_id,
           r.restaurant_name,
           coalesce(sum(d.total_amount), 0) AS total_amount,
           coalesce(avg(d.total_amount), 0) AS avg_amount
    FROM grukhin_food.restaurant r
    LEFT JOIN delivered_orders d ON d.restaurant_id = r.restaurant_id
    GROUP BY r.restaurant_id, r.restaurant_name
),
product_sales AS (
    SELECT d.restaurant_id,
           p.product_id,
           p.product_name,
           sum(os.quantity) AS total_quantity
    FROM delivered_orders d
    JOIN grukhin_food.order_structure os ON os.order_id = d.order_id
    JOIN grukhin_food.product p ON p.product_id = os.product_id
    GROUP BY d.restaurant_id, p.product_id, p.product_name
),
best_products AS (
    SELECT restaurant_id,
           (array_agg(product_name ORDER BY total_quantity DESC, random()))[1] AS product_name
    FROM product_sales
    GROUP BY restaurant_id
),
client_sales AS (
    SELECT d.restaurant_id,
           c.client_id,
           c.login,
           count(*) AS order_count
    FROM delivered_orders d
    JOIN grukhin_food.client c ON c.client_id = d.client_id
    GROUP BY d.restaurant_id, c.client_id, c.login
),
best_clients AS (
    SELECT restaurant_id,
           (array_agg(login ORDER BY order_count DESC, random()))[1] AS login
    FROM client_sales
    GROUP BY restaurant_id
)
SELECT rt.restaurant_name,
       rp.product_name,
       rt.total_amount,
       rt.avg_amount,
       rc.login
FROM restaurant_totals rt
LEFT JOIN best_products rp
       ON rp.restaurant_id = rt.restaurant_id
LEFT JOIN best_clients rc
       ON rc.restaurant_id = rt.restaurant_id;
$$;
