-- One statement: the register, detail and reconciliation share an MVCC snapshot.
WITH register AS (
    SELECT o.order_id, (o.ordered_at AT TIME ZONE 'UTC')::date AS ordered_on, o.status, c.full_name,
           COALESCE(SUM(i.quantity * i.unit_price), 0) AS amount
    FROM orders o
    JOIN customers c USING (customer_id)
    LEFT JOIN order_items i USING (order_id)
    GROUP BY o.order_id, c.full_name
), visible AS (
    SELECT * FROM register
    WHERE :'month' = '' OR to_char(ordered_on, 'YYYY-MM') = :'month'
), selected AS (
    SELECT * FROM visible
    WHERE NULLIF(:'selected', '') IS NULL OR order_id = NULLIF(:'selected', '')::bigint
    ORDER BY ordered_on, order_id LIMIT 1
), lines AS (
    SELECT i.line_no, p.title, i.quantity, i.unit_price, i.quantity * i.unit_price AS amount,
           f.line_revenue AS fact
    FROM selected s
    JOIN order_items i USING (order_id)
    JOIN products p USING (product_id)
    LEFT JOIN analytics.fact_sales f ON f.order_id = i.order_id AND f.line_no = i.line_no
), categories AS (
    SELECT p.category_name, SUM(f.line_revenue) AS revenue
    FROM analytics.fact_sales f
    JOIN analytics.dim_product p USING (product_key)
    JOIN analytics.dim_date d USING (date_key)
    WHERE :'month' = '' OR to_char(d.calendar_date,'YYYY-MM') = :'month'
    GROUP BY p.category_name
), card AS (
    SELECT s.*, p.status AS payment, p.amount AS payment_amount, sh.tracking_code
    FROM selected s LEFT JOIN payments p USING (order_id) LEFT JOIN shipments sh USING (order_id)
)
SELECT json_build_object(
    'months', (SELECT json_agg(m ORDER BY m) FROM (SELECT DISTINCT to_char(ordered_on,'YYYY-MM') m FROM register) t),
    'orders', (SELECT json_agg(r ORDER BY ordered_on, order_id) FROM
               (SELECT * FROM visible ORDER BY ordered_on,order_id LIMIT 100) r),
    'count', (SELECT COUNT(*) FROM visible),
    'recognized', (SELECT COALESCE(SUM(amount),0) FROM visible WHERE status IN ('paid','shipped','delivered')),
    'fact', (SELECT COALESCE(SUM(revenue),0) FROM categories),
    'categories', (SELECT json_agg(c ORDER BY revenue DESC,category_name) FROM categories c),
    'card', (SELECT row_to_json(c) FROM card c),
    'lines', (SELECT json_agg(l ORDER BY line_no) FROM lines l)
);
