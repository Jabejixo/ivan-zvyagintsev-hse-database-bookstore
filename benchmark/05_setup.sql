-- Run only in the separate bookstore_benchmark database.
-- The generated data is deterministic and is not mixed with the teaching sample.
DO $$
BEGIN
    IF current_database() <> 'bookstore_benchmark' THEN
        RAISE EXCEPTION 'Run setup in database bookstore_benchmark';
    END IF;
END $$;
DROP SCHEMA IF EXISTS perf CASCADE;
CREATE SCHEMA perf;

CREATE TABLE perf.categories (
    category_id INTEGER PRIMARY KEY,
    category_name TEXT NOT NULL UNIQUE
);

CREATE TABLE perf.products (
    product_id INTEGER PRIMARY KEY,
    category_id INTEGER NOT NULL REFERENCES perf.categories(category_id),
    sku TEXT NOT NULL UNIQUE
);

CREATE TABLE perf.orders (
    order_id BIGINT PRIMARY KEY,
    customer_id INTEGER NOT NULL,
    ordered_at TIMESTAMPTZ NOT NULL,
    status TEXT NOT NULL
);

CREATE TABLE perf.order_items (
    order_id BIGINT NOT NULL REFERENCES perf.orders(order_id),
    line_no SMALLINT NOT NULL,
    product_id INTEGER NOT NULL REFERENCES perf.products(product_id),
    quantity SMALLINT NOT NULL,
    unit_price NUMERIC(10,2) NOT NULL,
    PRIMARY KEY (order_id, line_no)
);

INSERT INTO perf.categories(category_id, category_name)
SELECT category_id, 'Category ' || lpad(category_id::text, 2, '0')
FROM generate_series(1, 50) AS series(category_id);

INSERT INTO perf.products(product_id, category_id, sku)
SELECT product_id, ((product_id - 1) % 50) + 1,
       'SKU-' || lpad(product_id::text, 5, '0')
FROM generate_series(1, 5000) AS series(product_id);

INSERT INTO perf.orders(order_id, customer_id, ordered_at, status)
SELECT order_id,
       ((order_id - 1) % 30000) + 1,
       TIMESTAMPTZ '2024-01-01 00:00:00+00'
         + (((order_id * 37) % 730) * INTERVAL '1 day')
         + (((order_id::bigint * 7919) % 86400) * INTERVAL '1 second'),
       CASE
           WHEN order_id % 100 < 60 THEN 'delivered'
           WHEN order_id % 100 < 68 THEN 'shipped'
           WHEN order_id % 100 < 78 THEN 'paid'
           WHEN order_id % 100 < 85 THEN 'new'
           ELSE 'cancelled'
       END
FROM generate_series(1, 400000) AS series(order_id);

INSERT INTO perf.order_items(order_id, line_no, product_id, quantity, unit_price)
SELECT o.order_id,
       item.line_no,
       ((o.order_id * 17 + item.line_no * 97) % 5000) + 1,
       ((o.order_id + item.line_no) % 4) + 1,
       (100 + ((o.order_id * 13 + item.line_no * 71) % 90000))::numeric / 100
FROM perf.orders o
CROSS JOIN generate_series(1, 3) AS item(line_no);

ANALYZE perf.categories;
ANALYZE perf.products;
ANALYZE perf.orders;
ANALYZE perf.order_items;
