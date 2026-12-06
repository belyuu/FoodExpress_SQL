-- FOOD-109. Выполнить от имени администратора PostgreSQL после создания объектов.
-- Роль создаётся только при отсутствии, чтобы файл можно было повторно выполнить
-- после восстановления базы на том же PostgreSQL-кластере.

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'inspector') THEN
        CREATE ROLE inspector LOGIN PASSWORD 'NetoSQL2025';
    END IF;
END
$$;

GRANT ALL PRIVILEGES ON SCHEMA grukhin_food TO inspector;
GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA grukhin_food TO inspector;
GRANT EXECUTE ON ALL ROUTINES IN SCHEMA grukhin_food TO inspector;

GRANT USAGE ON TYPE grukhin_food.restaurant_status TO inspector;
GRANT USAGE ON TYPE grukhin_food.product_status TO inspector;
GRANT USAGE ON TYPE grukhin_food.courier_status TO inspector;
GRANT USAGE ON TYPE grukhin_food.order_status TO inspector;
GRANT USAGE ON TYPE grukhin_food.order_pay_status TO inspector;
GRANT USAGE ON TYPE grukhin_food.payment_status TO inspector;
GRANT USAGE ON TYPE grukhin_food.payment_type TO inspector;
GRANT USAGE ON TYPE grukhin_food.review_entity_type TO inspector;

GRANT USAGE ON SCHEMA exts TO inspector;
GRANT EXECUTE ON FUNCTION exts.uuid_generate_v4() TO inspector;
GRANT USAGE ON SCHEMA information_schema, pg_catalog TO inspector;
