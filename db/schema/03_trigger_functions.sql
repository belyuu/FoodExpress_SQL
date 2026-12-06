-- FOOD-101 / FOOD-105. Проверки связей, агрегированный статус оплаты и рейтинг.
-- Полиморфный review.entity_id проверяется здесь, так как один обычный FK
-- не может ссылаться одновременно на product, restaurant и "order".

CREATE FUNCTION grukhin_food.check_order_product_restaurant()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM grukhin_food."order" o
        JOIN grukhin_food.product p
          ON p.product_id = NEW.product_id
        WHERE o.order_id = NEW.order_id
          AND o.restaurant_id = p.restaurant_id
    ) THEN
        RAISE EXCEPTION 'Блюдо должно принадлежать ресторану заказа';
    END IF;

    RETURN NEW;
END;
$$;

CREATE FUNCTION grukhin_food.payment_status_change()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    v_order_id uuid;
    v_payment_count integer;
    v_success_count integer;
    v_processing_count integer;
    v_new_status grukhin_food.order_pay_status;
    v_order_total numeric(12,2);
BEGIN
    IF TG_OP <> 'DELETE' THEN
        SELECT total_amount INTO v_order_total
        FROM grukhin_food."order"
        WHERE order_id = NEW.order_id;

        IF NEW.amount <> v_order_total THEN
            RAISE EXCEPTION 'Сумма попытки оплаты должна совпадать с total_amount заказа';
        END IF;
    END IF;

    IF TG_OP = 'DELETE' THEN
        v_order_id := OLD.order_id;
    ELSIF TG_OP = 'UPDATE' AND OLD.order_id <> NEW.order_id THEN
        -- Если попытку перенесли в другой заказ, пересчитываем старый заказ.
        SELECT count(*),
               count(CASE WHEN status = 'успех' THEN 1 END),
               count(CASE WHEN status = 'в_обработке' THEN 1 END)
        INTO v_payment_count, v_success_count, v_processing_count
        FROM grukhin_food.payment
        WHERE order_id = OLD.order_id;

        IF v_success_count > 1 THEN
            RAISE EXCEPTION 'У заказа может быть только одна успешная попытка оплаты';
        ELSIF v_success_count = 1 THEN
            v_new_status := 'оплачен';
        ELSIF v_payment_count = 0 OR v_processing_count > 0 THEN
            v_new_status := 'ожидает';
        ELSE
            v_new_status := 'ошибка';
        END IF;

        UPDATE grukhin_food."order"
        SET pay_status = v_new_status
        WHERE order_id = OLD.order_id;
        v_order_id := NEW.order_id;
    ELSE
        v_order_id := NEW.order_id;
    END IF;

    -- Пересчитываем статус для текущего заказа.
    SELECT count(*),
           count(CASE WHEN status = 'успех' THEN 1 END),
           count(CASE WHEN status = 'в_обработке' THEN 1 END)
    INTO v_payment_count, v_success_count, v_processing_count
    FROM grukhin_food.payment
    WHERE order_id = v_order_id;

    IF v_success_count > 1 THEN
        RAISE EXCEPTION 'У заказа может быть только одна успешная попытка оплаты';
    ELSIF v_success_count = 1 THEN
        v_new_status := 'оплачен';
    ELSIF v_payment_count = 0 OR v_processing_count > 0 THEN
        v_new_status := 'ожидает';
    ELSE
        v_new_status := 'ошибка';
    END IF;

    UPDATE grukhin_food."order"
    SET pay_status = v_new_status
    WHERE order_id = v_order_id;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;
    RETURN NEW;
END;
$$;

CREATE FUNCTION grukhin_food.rating_change()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    v_exists integer;
BEGIN
    -- Сначала проверяем, что новый отзыв относится к объекту именно этого заказа.
    IF TG_OP <> 'DELETE' THEN
        IF NEW.entity_type = 'блюдо' THEN
            SELECT count(*) INTO v_exists
            FROM grukhin_food.order_structure os
            JOIN grukhin_food.product p ON p.product_id = os.product_id
            WHERE os.order_id = NEW.order_id
              AND p.product_id = NEW.entity_id;

            IF v_exists = 0 THEN
                RAISE EXCEPTION 'Нельзя оставить отзыв на блюдо, которого нет в заказе';
            END IF;
        ELSIF NEW.entity_type = 'ресторан' THEN
            SELECT count(*) INTO v_exists
            FROM grukhin_food."order" o
            WHERE o.order_id = NEW.order_id
              AND o.restaurant_id = NEW.entity_id;

            IF v_exists = 0 THEN
                RAISE EXCEPTION 'Нельзя оставить отзыв на ресторан, не связанный с заказом';
            END IF;
        ELSIF NEW.entity_type = 'заказ' THEN
            IF NEW.entity_id <> NEW.order_id THEN
                RAISE EXCEPTION 'Для отзыва на заказ entity_id должен совпадать с order_id';
            END IF;
        END IF;
    END IF;

    -- При удалении или смене объекта пересчитываем рейтинг старого объекта.
    IF TG_OP = 'DELETE'
       OR (TG_OP = 'UPDATE' AND
           (OLD.entity_id <> NEW.entity_id OR OLD.entity_type <> NEW.entity_type)) THEN
        IF OLD.entity_type = 'блюдо' THEN
            UPDATE grukhin_food.product
            SET rating = (
                SELECT round(avg(r.rating), 2)
                FROM grukhin_food.review r
                WHERE r.entity_type = 'блюдо'
                  AND r.entity_id = OLD.entity_id
            )
            WHERE product_id = OLD.entity_id;
        ELSIF OLD.entity_type = 'ресторан' THEN
            UPDATE grukhin_food.restaurant
            SET rating = (
                SELECT round(avg(r.rating), 2)
                FROM grukhin_food.review r
                WHERE r.entity_type = 'ресторан'
                  AND r.entity_id = OLD.entity_id
            )
            WHERE restaurant_id = OLD.entity_id;
        END IF;
    END IF;

    -- Для INSERT и UPDATE пересчитываем рейтинг нового объекта.
    IF TG_OP <> 'DELETE' THEN
        IF NEW.entity_type = 'блюдо' THEN
            UPDATE grukhin_food.product
            SET rating = (
                SELECT round(avg(r.rating), 2)
                FROM grukhin_food.review r
                WHERE r.entity_type = 'блюдо'
                  AND r.entity_id = NEW.entity_id
            )
            WHERE product_id = NEW.entity_id;
        ELSIF NEW.entity_type = 'ресторан' THEN
            UPDATE grukhin_food.restaurant
            SET rating = (
                SELECT round(avg(r.rating), 2)
                FROM grukhin_food.review r
                WHERE r.entity_type = 'ресторан'
                  AND r.entity_id = NEW.entity_id
            )
            WHERE restaurant_id = NEW.entity_id;
        END IF;
    END IF;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;
    RETURN NEW;
END;
$$;
