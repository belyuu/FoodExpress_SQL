-- FOOD-108. Отчёт по месяцам.
-- Рекурсивный CTE строит непрерывный ряд месяцев, включая месяцы без заказов.

CREATE VIEW grukhin_food.how_much_money AS
WITH RECURSIVE delivered_order_data AS MATERIALIZED (
    SELECT delivery_timestamp, order_amount, total_amount
    FROM grukhin_food."order"
    WHERE status = 'доставлен'
),
bounds AS (
    SELECT min(delivery_timestamp) AS first_delivery,
           max(delivery_timestamp) AS last_delivery
    FROM delivered_order_data
),
months(month_start) AS (
    SELECT date_trunc('month', first_delivery)
    FROM bounds
    WHERE first_delivery IS NOT NULL

    UNION ALL

    SELECT m.month_start + interval '1 month'
    FROM months m
    CROSS JOIN bounds b
    WHERE m.month_start < date_trunc('month', b.last_delivery)
),
monthly_orders AS (
    SELECT date_trunc('month', delivery_timestamp) AS month_start,
           sum(order_amount) AS sum_no_commission,
           sum(total_amount) AS sum_with_commission
    FROM delivered_order_data
    GROUP BY date_trunc('month', delivery_timestamp)
),
monthly_pay AS (
    SELECT year, month, sum(amount) AS courier_pay
    FROM grukhin_food.courier_pay
    GROUP BY year, month
),
monthly_values AS (
    SELECT m.month_start,
           coalesce(o.sum_no_commission, 0)::numeric AS sum_no_commission,
           coalesce(o.sum_with_commission, 0)::numeric AS sum_with_commission,
           coalesce(o.sum_with_commission, 0)::numeric
             - coalesce(o.sum_no_commission, 0)::numeric AS commission,
           coalesce(p.courier_pay, 0)::numeric AS courier_pay
    FROM months m
    LEFT JOIN monthly_orders o ON o.month_start = m.month_start
    LEFT JOIN monthly_pay p
      ON p.year = extract(year FROM m.month_start)::integer
     AND p.month = extract(month FROM m.month_start)::integer
),
with_previous AS (
    SELECT month_start,
           sum_no_commission,
           sum_with_commission,
           commission,
           lag(commission) OVER (ORDER BY month_start) AS prev_commission,
           courier_pay
    FROM monthly_values
)
SELECT (
           extract(year FROM month_start)::integer::text || '-' ||
           CASE
               WHEN extract(month FROM month_start)::integer < 10
                   THEN '0' || extract(month FROM month_start)::integer::text
               ELSE extract(month FROM month_start)::integer::text
           END
       )::text AS year_month,
       sum_no_commission,
       sum_with_commission,
       commission,
       prev_commission,
       commission - prev_commission AS commission_diff,
       courier_pay,
       commission - courier_pay AS net_profit
FROM with_previous;
