-- FOOD-101 / FOOD-105. Триггеры бизнес-правил.

CREATE TRIGGER trg_order_structure_restaurant
BEFORE INSERT OR UPDATE ON grukhin_food.order_structure
FOR EACH ROW
EXECUTE FUNCTION grukhin_food.check_order_product_restaurant();

CREATE TRIGGER trg_payment_status_change
AFTER INSERT OR UPDATE OR DELETE ON grukhin_food.payment
FOR EACH ROW
EXECUTE FUNCTION grukhin_food.payment_status_change();

CREATE TRIGGER trg_rating_change
AFTER INSERT OR UPDATE OR DELETE ON grukhin_food.review
FOR EACH ROW
EXECUTE FUNCTION grukhin_food.rating_change();
