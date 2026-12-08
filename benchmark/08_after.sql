CREATE INDEX idx_perf_orders_status_date ON perf.orders(status, ordered_at);
ANALYZE perf.orders;

\echo 'После добавления индекса, запуск 1'
-- The benchmark uses the same category-sales CTE as 03_analysis.sql,
-- restricted to a one-month period on a deterministic 400,000-order set.
EXPLAIN (ANALYZE, BUFFERS, TIMING ON)
WITH category_sales AS (
    SELECT c.category_id, c.category_name,
           SUM(oi.quantity * oi.unit_price) AS revenue
    FROM perf.categories c
    JOIN perf.products p USING (category_id)
    JOIN perf.order_items oi USING (product_id)
    JOIN perf.orders o USING (order_id)
    WHERE o.status = 'delivered'
      AND o.ordered_at >= TIMESTAMPTZ '2025-06-01 00:00:00+00'
      AND o.ordered_at < TIMESTAMPTZ '2025-07-01 00:00:00+00'
    GROUP BY c.category_id, c.category_name
), overall AS (
    SELECT AVG(revenue) AS avg_revenue FROM category_sales
)
SELECT cs.category_name, cs.revenue
FROM category_sales cs CROSS JOIN overall
WHERE cs.revenue >= overall.avg_revenue
ORDER BY cs.revenue DESC;

\echo 'После добавления индекса, запуск 2'
-- The benchmark uses the same category-sales CTE as 03_analysis.sql,
-- restricted to a one-month period on a deterministic 400,000-order set.
EXPLAIN (ANALYZE, BUFFERS, TIMING ON)
WITH category_sales AS (
    SELECT c.category_id, c.category_name,
           SUM(oi.quantity * oi.unit_price) AS revenue
    FROM perf.categories c
    JOIN perf.products p USING (category_id)
    JOIN perf.order_items oi USING (product_id)
    JOIN perf.orders o USING (order_id)
    WHERE o.status = 'delivered'
      AND o.ordered_at >= TIMESTAMPTZ '2025-06-01 00:00:00+00'
      AND o.ordered_at < TIMESTAMPTZ '2025-07-01 00:00:00+00'
    GROUP BY c.category_id, c.category_name
), overall AS (
    SELECT AVG(revenue) AS avg_revenue FROM category_sales
)
SELECT cs.category_name, cs.revenue
FROM category_sales cs CROSS JOIN overall
WHERE cs.revenue >= overall.avg_revenue
ORDER BY cs.revenue DESC;

\echo 'После добавления индекса, запуск 3'
-- The benchmark uses the same category-sales CTE as 03_analysis.sql,
-- restricted to a one-month period on a deterministic 400,000-order set.
EXPLAIN (ANALYZE, BUFFERS, TIMING ON)
WITH category_sales AS (
    SELECT c.category_id, c.category_name,
           SUM(oi.quantity * oi.unit_price) AS revenue
    FROM perf.categories c
    JOIN perf.products p USING (category_id)
    JOIN perf.order_items oi USING (product_id)
    JOIN perf.orders o USING (order_id)
    WHERE o.status = 'delivered'
      AND o.ordered_at >= TIMESTAMPTZ '2025-06-01 00:00:00+00'
      AND o.ordered_at < TIMESTAMPTZ '2025-07-01 00:00:00+00'
    GROUP BY c.category_id, c.category_name
), overall AS (
    SELECT AVG(revenue) AS avg_revenue FROM category_sales
)
SELECT cs.category_name, cs.revenue
FROM category_sales cs CROSS JOIN overall
WHERE cs.revenue >= overall.avg_revenue
ORDER BY cs.revenue DESC;

\echo 'После добавления индекса, запуск 4'
-- The benchmark uses the same category-sales CTE as 03_analysis.sql,
-- restricted to a one-month period on a deterministic 400,000-order set.
EXPLAIN (ANALYZE, BUFFERS, TIMING ON)
WITH category_sales AS (
    SELECT c.category_id, c.category_name,
           SUM(oi.quantity * oi.unit_price) AS revenue
    FROM perf.categories c
    JOIN perf.products p USING (category_id)
    JOIN perf.order_items oi USING (product_id)
    JOIN perf.orders o USING (order_id)
    WHERE o.status = 'delivered'
      AND o.ordered_at >= TIMESTAMPTZ '2025-06-01 00:00:00+00'
      AND o.ordered_at < TIMESTAMPTZ '2025-07-01 00:00:00+00'
    GROUP BY c.category_id, c.category_name
), overall AS (
    SELECT AVG(revenue) AS avg_revenue FROM category_sales
)
SELECT cs.category_name, cs.revenue
FROM category_sales cs CROSS JOIN overall
WHERE cs.revenue >= overall.avg_revenue
ORDER BY cs.revenue DESC;

\echo 'После добавления индекса, запуск 5'
-- The benchmark uses the same category-sales CTE as 03_analysis.sql,
-- restricted to a one-month period on a deterministic 400,000-order set.
EXPLAIN (ANALYZE, BUFFERS, TIMING ON)
WITH category_sales AS (
    SELECT c.category_id, c.category_name,
           SUM(oi.quantity * oi.unit_price) AS revenue
    FROM perf.categories c
    JOIN perf.products p USING (category_id)
    JOIN perf.order_items oi USING (product_id)
    JOIN perf.orders o USING (order_id)
    WHERE o.status = 'delivered'
      AND o.ordered_at >= TIMESTAMPTZ '2025-06-01 00:00:00+00'
      AND o.ordered_at < TIMESTAMPTZ '2025-07-01 00:00:00+00'
    GROUP BY c.category_id, c.category_name
), overall AS (
    SELECT AVG(revenue) AS avg_revenue FROM category_sales
)
SELECT cs.category_name, cs.revenue
FROM category_sales cs CROSS JOIN overall
WHERE cs.revenue >= overall.avg_revenue
ORDER BY cs.revenue DESC;
