-- CTE: category revenue, then retain categories above the overall average.
WITH category_sales AS (
    SELECT c.category_id, c.name, SUM(oi.quantity * oi.unit_price) AS revenue
    FROM categories c
    JOIN products p USING (category_id)
    JOIN order_items oi USING (product_id)
    JOIN orders o USING (order_id)
    WHERE o.status IN ('paid','shipped','delivered')
      AND o.ordered_at >= TIMESTAMPTZ '2025-01-01 00:00:00+00'
      AND o.ordered_at < TIMESTAMPTZ '2026-01-01 00:00:00+00'
    GROUP BY c.category_id, c.name
), overall AS (
    SELECT AVG(revenue) AS avg_revenue FROM category_sales
)
SELECT cs.name, cs.revenue
FROM category_sales cs CROSS JOIN overall
WHERE cs.revenue >= overall.avg_revenue
ORDER BY cs.revenue DESC;

-- Customer, orders and products, with optional payment information.
SELECT c.full_name, o.order_id, o.ordered_at, o.status,
       p.title, oi.quantity, pay.status AS payment_status
FROM customers c
JOIN orders o ON o.customer_id = c.customer_id
LEFT JOIN order_items oi ON oi.order_id = o.order_id
LEFT JOIN products p ON p.product_id = oi.product_id
LEFT JOIN payments pay ON pay.order_id = o.order_id
ORDER BY c.full_name, o.ordered_at, o.order_id, oi.line_no;

-- Number recognized orders chronologically for each customer and show cumulative spend.
WITH order_totals AS (
    SELECT o.order_id, o.customer_id, o.ordered_at,
           SUM(oi.quantity * oi.unit_price) AS order_total
    FROM orders o JOIN order_items oi USING(order_id)
    WHERE o.status IN ('paid','shipped','delivered')
    GROUP BY o.order_id, o.customer_id, o.ordered_at
)
SELECT customer_id, order_id, order_total,
       ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY ordered_at, order_id) AS order_number,
       SUM(order_total) OVER (PARTITION BY customer_id ORDER BY ordered_at, order_id
                                 ROWS UNBOUNDED PRECEDING) AS running_spend
FROM order_totals
ORDER BY customer_id, ordered_at, order_id;

-- Analyze the CTE query above to inspect its actual execution plan.
EXPLAIN (ANALYZE, BUFFERS)
WITH category_sales AS (
    SELECT c.category_id, c.name, SUM(oi.quantity * oi.unit_price) AS revenue
    FROM categories c
    JOIN products p USING (category_id)
    JOIN order_items oi USING (product_id)
    JOIN orders o USING (order_id)
    WHERE o.status IN ('paid','shipped','delivered')
      AND o.ordered_at >= TIMESTAMPTZ '2025-01-01 00:00:00+00'
      AND o.ordered_at < TIMESTAMPTZ '2026-01-01 00:00:00+00'
    GROUP BY c.category_id, c.name
), overall AS (
    SELECT AVG(revenue) AS avg_revenue FROM category_sales
)
SELECT cs.name, cs.revenue
FROM category_sales cs CROSS JOIN overall
WHERE cs.revenue >= overall.avg_revenue
ORDER BY cs.revenue DESC;
