-- FOOD-101. Enum-типы по бизнес-правилам.

CREATE TYPE grukhin_food.restaurant_status AS ENUM (
    'активен', 'неактивен'
);

CREATE TYPE grukhin_food.product_status AS ENUM (
    'доступно', 'нет_в_наличии', 'архив'
);

CREATE TYPE grukhin_food.courier_status AS ENUM (
    'свободен', 'занят', 'на_доставке', 'уволен'
);

CREATE TYPE grukhin_food.order_status AS ENUM (
    'создан', 'готовится', 'в_доставке', 'доставлен', 'отменён'
);

CREATE TYPE grukhin_food.order_pay_status AS ENUM (
    'ожидает', 'оплачен', 'ошибка'
);

CREATE TYPE grukhin_food.payment_status AS ENUM (
    'успех', 'ошибка', 'в_обработке'
);

CREATE TYPE grukhin_food.payment_type AS ENUM (
    'карта', 'наличные', 'безнал'
);

CREATE TYPE grukhin_food.review_entity_type AS ENUM (
    'блюдо', 'ресторан', 'заказ'
);
