\set ON_ERROR_STOP on
\pset pager off
BEGIN ISOLATION LEVEL REPEATABLE READ;
SET LOCAL TIME ZONE 'UTC';
SET LOCAL search_path=pg_temp,public;
-- Each scenario starts from the same snapshot and rolls back to its own savepoint.
-- Compare complete multisets of rows (including NULLs and duplicate rows).
CREATE FUNCTION pg_temp.assert_case(label text, expected jsonb)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE cols text; actual jsonb; wanted jsonb;
BEGIN
  SELECT string_agg(quote_ident(attname),', ' ORDER BY attnum) INTO cols
  FROM pg_attribute WHERE attrelid='pg_temp.case_result'::regclass
    AND attnum>0 AND NOT attisdropped;
  EXECUTE format('SELECT COALESCE(jsonb_agg(r ORDER BY r),''[]'')
    FROM (SELECT jsonb_build_array(%s) AS r FROM pg_temp.case_result) t',cols)
    INTO actual;
  SELECT COALESCE(jsonb_agg(value ORDER BY value),'[]') INTO wanted
  FROM jsonb_array_elements(expected);
  IF actual IS DISTINCT FROM wanted THEN
    RAISE EXCEPTION 'Case % expected % but got %',label,wanted,actual;
  END IF;
  RAISE NOTICE 'PASS % (% rows)',label,jsonb_array_length(actual);
END; $$;


\echo CASE 01 — Заказ, позиция и экземпляр книги
SAVEPOINT one_case;

CREATE TEMP VIEW case_result AS
SELECT o.order_id, COUNT(i.line_no) AS lines,
       COALESCE(SUM(i.quantity),0) AS copies,
       COALESCE(SUM(i.quantity*i.unit_price),0) AS amount
FROM orders o LEFT JOIN order_items i USING (order_id)
GROUP BY o.order_id
ORDER BY o.order_id;
SELECT * FROM pg_temp.case_result;
SELECT pg_temp.assert_case('01', '[[1, 2, 2, 3000], [2, 1, 1, 2200], [3, 1, 2, 3600], [4, 1, 1, 1500]]'::jsonb);
ROLLBACK TO SAVEPOINT one_case;
RELEASE SAVEPOINT one_case;

\echo CASE 02 — Идентификатор адреса внутри покупателя
SAVEPOINT one_case;
INSERT INTO customer_addresses(customer_id,address_id,city,street,postal_code)
VALUES (2,1,'Тула','Садовая, 4','300000');
CREATE TEMP VIEW case_result AS
SELECT o.order_id,
       COUNT(*) AS by_number,
       COUNT(*) FILTER (WHERE a.customer_id=o.customer_id) AS by_owner
FROM orders o
JOIN customer_addresses a ON a.address_id=o.address_id
GROUP BY o.order_id
ORDER BY o.order_id;
SELECT * FROM pg_temp.case_result;
SELECT pg_temp.assert_case('02', '[[1, 2, 1], [2, 2, 1], [3, 1, 1], [4, 1, 1]]'::jsonb);
ROLLBACK TO SAVEPOINT one_case;
RELEASE SAVEPOINT one_case;

\echo CASE 03 — Необязательный адрес по умолчанию
SAVEPOINT one_case;
UPDATE customer_addresses SET is_default=false WHERE customer_id=1;
INSERT INTO customer_addresses(customer_id,address_id,city,street,postal_code)
VALUES (1,99,'Москва','Лесная, 8','125000');
CREATE TEMP VIEW case_result AS
SELECT c.customer_id, COUNT(a.address_id) AS addresses,
       COUNT(a.address_id) FILTER (WHERE a.is_default) AS preferred,
       COUNT(a.address_id) FILTER (WHERE NOT a.is_default) AS other
FROM customers c LEFT JOIN customer_addresses a USING (customer_id)
GROUP BY c.customer_id
ORDER BY c.customer_id;
SELECT * FROM pg_temp.case_result;
SELECT pg_temp.assert_case('03', '[[1, 2, 0, 2], [2, 1, 1, 0], [3, 1, 1, 0]]'::jsonb);
ROLLBACK TO SAVEPOINT one_case;
RELEASE SAVEPOINT one_case;

\echo CASE 04 — Кандидатный ключ книги и совпадающие названия
SAVEPOINT one_case;
INSERT INTO products(product_id,category_id,sku,title,unit_price)
VALUES (90,2,'DB-202-2','Практика PostgreSQL',2100);
CREATE TEMP VIEW case_result AS
SELECT title, COUNT(*) AS cards, COUNT(DISTINCT sku) AS sku_count,
       MIN(unit_price) AS lowest, MAX(unit_price) AS highest
FROM products
WHERE title='Практика PostgreSQL'
GROUP BY title;
SELECT * FROM pg_temp.case_result;
SELECT pg_temp.assert_case('04', '[["Практика PostgreSQL", 2, 2, 1800, 2100]]'::jsonb);
ROLLBACK TO SAVEPOINT one_case;
RELEASE SAVEPOINT one_case;

\echo CASE 05 — Цена продажи как свойство конкретной позиции
SAVEPOINT one_case;
INSERT INTO order_items(order_id,line_no,product_id,quantity,unit_price)
VALUES (1,3,2,1,1500);
CREATE TEMP VIEW case_result AS
SELECT order_id, product_id, COUNT(*) AS lines, SUM(quantity) AS copies,
       MIN(unit_price) AS min_price, MAX(unit_price) AS max_price,
       SUM(quantity*unit_price) AS amount
FROM order_items
WHERE order_id=1 AND product_id=2
GROUP BY order_id,product_id;
SELECT * FROM pg_temp.case_result;
SELECT pg_temp.assert_case('05', '[[1, 2, 2, 2, 1500, 1800, 3300]]'::jsonb);
ROLLBACK TO SAVEPOINT one_case;
RELEASE SAVEPOINT one_case;

\echo CASE 06 — Переименование категории и история классификации
SAVEPOINT one_case;
UPDATE categories SET name='Системы баз данных' WHERE category_id=2;
CALL analytics.refresh_sales();
CREATE TEMP VIEW case_result AS
SELECT d.calendar_date, p.category_name, SUM(f.line_revenue) AS amount
FROM analytics.fact_sales f
JOIN analytics.dim_product p USING (product_key)
JOIN analytics.dim_date d USING (date_key)
WHERE p.product_id=2
GROUP BY d.calendar_date,p.category_name
ORDER BY d.calendar_date;
SELECT * FROM pg_temp.case_result;
SELECT pg_temp.assert_case('06', '[["2025-04-01", "Системы баз данных", 1800], ["2025-05-10", "Системы баз данных", 3600]]'::jsonb);
ROLLBACK TO SAVEPOINT one_case;
RELEASE SAVEPOINT one_case;

\echo CASE 07 — Несовпадение оплаты и стоимости заказа
SAVEPOINT one_case;
UPDATE payments SET amount=2100 WHERE order_id=2;
CREATE TEMP VIEW case_result AS
WITH billed AS (
  SELECT order_id,SUM(quantity*unit_price) AS due
  FROM order_items GROUP BY order_id
)
SELECT b.order_id, b.due,
       COALESCE(p.amount,0) AS received,
       b.due-COALESCE(p.amount,0) AS difference
FROM billed b LEFT JOIN payments p
  ON p.order_id=b.order_id AND p.status='succeeded'
WHERE b.due<>COALESCE(p.amount,0)
ORDER BY b.order_id;
SELECT * FROM pg_temp.case_result;
SELECT pg_temp.assert_case('07', '[[2, 2200, 2100, 100], [4, 1500, 0, 1500]]'::jsonb);
ROLLBACK TO SAVEPOINT one_case;
RELEASE SAVEPOINT one_case;

\echo CASE 08 — Каскад строки и защита оплаченного заказа
SAVEPOINT one_case;
INSERT INTO orders(order_id,customer_id,address_id,ordered_at,status)
VALUES (90,1,1,'2025-04-12 10:00+00','new');
INSERT INTO order_items(order_id,line_no,product_id,quantity,unit_price)
VALUES (90,1,1,2,1200);
DELETE FROM orders WHERE order_id=90;
DO $$ BEGIN
  BEGIN
    DELETE FROM orders WHERE order_id=1;
    RAISE EXCEPTION 'Paid order unexpectedly deleted';
  EXCEPTION WHEN foreign_key_violation THEN NULL;
  END;
END; $$;
CREATE TEMP VIEW case_result AS
SELECT (SELECT COUNT(*) FROM orders WHERE order_id=90) AS draft,
       (SELECT COUNT(*) FROM order_items WHERE order_id=90) AS draft_lines,
       (SELECT COUNT(*) FROM orders WHERE order_id=1) AS sold,
       (SELECT COUNT(*) FROM payments WHERE order_id=1) AS payment;
SELECT * FROM pg_temp.case_result;
SELECT pg_temp.assert_case('08', '[[0, 0, 1, 1]]'::jsonb);
ROLLBACK TO SAVEPOINT one_case;
RELEASE SAVEPOINT one_case;

\echo CASE 09 — Что изменяет знаменатель средней выручки
SAVEPOINT one_case;

CREATE TEMP VIEW case_result AS
WITH sold AS (
  SELECT p.category_id,SUM(i.quantity*i.unit_price) AS amount
  FROM order_items i JOIN orders o USING(order_id)
  JOIN products p USING(product_id)
  WHERE o.status IN ('paid','shipped','delivered')
  GROUP BY p.category_id
)
SELECT COUNT(*) AS catalog_count, COUNT(s.amount) AS selling_count,
       ROUND(AVG(s.amount),2) AS active_average,
       ROUND(AVG(COALESCE(s.amount,0)),2) AS all_average
FROM categories c LEFT JOIN sold s USING(category_id);
SELECT * FROM pg_temp.case_result;
SELECT pg_temp.assert_case('09', '[[3, 2, 4400, 2933.33]]'::jsonb);
ROLLBACK TO SAVEPOINT one_case;
RELEASE SAVEPOINT one_case;

\echo CASE 10 — Пустой месяц на календарной оси
SAVEPOINT one_case;

CREATE TEMP VIEW case_result AS
WITH months AS (
  SELECT generate_series(DATE '2025-04-01',
    DATE '2025-07-01',INTERVAL '1 month')::date AS month
), sales AS (
  SELECT date_trunc('month',o.ordered_at AT TIME ZONE 'UTC')::date AS month,
    COUNT(DISTINCT o.order_id) AS orders_seen,
    SUM(i.quantity*i.unit_price) FILTER
      (WHERE o.status IN ('paid','shipped','delivered')) AS amount
  FROM orders o JOIN order_items i USING(order_id) GROUP BY 1
)
SELECT m.month,COALESCE(s.orders_seen,0) AS orders_seen,
       COALESCE(s.amount,0) AS amount
FROM months m LEFT JOIN sales s USING(month)
ORDER BY m.month;
SELECT * FROM pg_temp.case_result;
SELECT pg_temp.assert_case('10', '[["2025-04-01", 1, 3000], ["2025-05-01", 2, 5800], ["2025-06-01", 1, 0], ["2025-07-01", 0, 0]]'::jsonb);
ROLLBACK TO SAVEPOINT one_case;
RELEASE SAVEPOINT one_case;

\echo CASE 11 — Одинаковое время двух покупок
SAVEPOINT one_case;
UPDATE orders SET ordered_at=(SELECT ordered_at FROM orders WHERE order_id=1)
WHERE order_id=2;
CREATE TEMP VIEW case_result AS
WITH totals AS (
  SELECT o.order_id,o.ordered_at,SUM(i.quantity*i.unit_price) AS amount
  FROM orders o JOIN order_items i USING(order_id)
  WHERE o.customer_id=1 GROUP BY o.order_id
)
SELECT order_id,
  ROW_NUMBER() OVER(ORDER BY ordered_at,order_id) AS n,
  SUM(amount) OVER(ORDER BY ordered_at,order_id
    ROWS UNBOUNDED PRECEDING) AS running,
  SUM(amount) OVER(ORDER BY ordered_at) AS peer_sum
FROM totals ORDER BY ordered_at,order_id;
SELECT * FROM pg_temp.case_result;
SELECT pg_temp.assert_case('11', '[[1, 1, 3000, 5200], [2, 2, 5200, 5200]]'::jsonb);
ROLLBACK TO SAVEPOINT one_case;
RELEASE SAVEPOINT one_case;

\echo CASE 12 — Заказы без единого успешного платежа
SAVEPOINT one_case;
DELETE FROM payments WHERE order_id=2;
CREATE TEMP VIEW case_result AS
SELECT o.order_id,o.status,
       CASE WHEN EXISTS (SELECT 1 FROM payments p
                          WHERE p.order_id=o.order_id)
            THEN 'attempted' ELSE 'missing' END AS evidence
FROM orders o
WHERE NOT EXISTS (SELECT 1 FROM payments p
  WHERE p.order_id=o.order_id AND p.status='succeeded')
ORDER BY o.order_id;
SELECT * FROM pg_temp.case_result;
SELECT pg_temp.assert_case('12', '[[2, "paid", "missing"], [4, "cancelled", "attempted"]]'::jsonb);
ROLLBACK TO SAVEPOINT one_case;
RELEASE SAVEPOINT one_case;

\echo CASE 13 — Совпавшие максимальные суммы
SAVEPOINT one_case;
UPDATE order_items SET unit_price=3600 WHERE order_id=2 AND line_no=1;
CREATE TEMP VIEW case_result AS
WITH totals AS (
  SELECT o.order_id,SUM(i.quantity*i.unit_price) AS amount
  FROM orders o JOIN order_items i USING(order_id)
  WHERE o.status IN ('paid','shipped','delivered')
  GROUP BY o.order_id
), ranked AS (
  SELECT *,DENSE_RANK() OVER(ORDER BY amount DESC) AS pos FROM totals
)
SELECT order_id,amount,pos FROM ranked
WHERE pos=1 ORDER BY order_id;
SELECT * FROM pg_temp.case_result;
SELECT pg_temp.assert_case('13', '[[2, 3600, 1], [3, 3600, 1]]'::jsonb);
ROLLBACK TO SAVEPOINT one_case;
RELEASE SAVEPOINT one_case;

\echo CASE 14 — Умножение платежа при соединении с позициями
SAVEPOINT one_case;

CREATE TEMP VIEW case_result AS
SELECT o.order_id,COUNT(*) AS joined_rows,
       SUM(i.quantity*i.unit_price) AS item_total,
       SUM(p.amount) AS repeated_payment,
       MAX(p.amount) AS single_payment
FROM orders o JOIN order_items i USING(order_id)
JOIN payments p USING(order_id)
WHERE p.status='succeeded'
GROUP BY o.order_id ORDER BY o.order_id;
SELECT * FROM pg_temp.case_result;
SELECT pg_temp.assert_case('14', '[[1, 2, 3000, 6000, 3000], [2, 1, 2200, 2200, 2200], [3, 1, 3600, 3600, 3600]]'::jsonb);
ROLLBACK TO SAVEPOINT one_case;
RELEASE SAVEPOINT one_case;

\echo CASE 15 — Взвешенная средняя цена экземпляра
SAVEPOINT one_case;

CREATE TEMP VIEW case_result AS
SELECT COUNT(*) AS lines,SUM(i.quantity) AS copies,
       ROUND(AVG(i.unit_price),2) AS per_line,
       ROUND(SUM(i.quantity*i.unit_price)/
             NULLIF(SUM(i.quantity),0),2) AS per_copy
FROM order_items i JOIN orders o USING(order_id)
WHERE o.status IN ('paid','shipped','delivered');
SELECT * FROM pg_temp.case_result;
SELECT pg_temp.assert_case('15', '[[4, 5, 1750, 1760]]'::jsonb);
ROLLBACK TO SAVEPOINT one_case;
RELEASE SAVEPOINT one_case;

\echo CASE 16 — Срок доставки и незавершённые отправления
SAVEPOINT one_case;

CREATE TEMP VIEW case_result AS
WITH detail AS (
  SELECT o.order_id,
    CASE WHEN s.shipment_id IS NULL THEN 'none'
         WHEN s.delivered_at IS NULL THEN 'in_transit'
         ELSE 'delivered' END AS stage,
    EXTRACT(EPOCH FROM (s.delivered_at-s.shipped_at))/3600 AS hours
  FROM orders o LEFT JOIN shipments s USING(order_id)
)
SELECT stage,COUNT(*) AS orders_seen,COUNT(hours) AS measured,
       ROUND(AVG(hours),1) AS mean_hours
FROM detail GROUP BY stage ORDER BY stage;
SELECT * FROM pg_temp.case_result;
SELECT pg_temp.assert_case('16', '[["delivered", 1, 1, 48], ["in_transit", 1, 0, null], ["none", 2, 0, null]]'::jsonb);
ROLLBACK TO SAVEPOINT one_case;
RELEASE SAVEPOINT one_case;

\echo CASE 17 — Источник фактов и двусторонняя сверка
SAVEPOINT one_case;

CREATE TEMP VIEW case_result AS
WITH expected AS (
  SELECT i.order_id,i.line_no,i.quantity*i.unit_price AS amount
  FROM order_items i JOIN orders o USING(order_id)
  WHERE o.status IN ('paid','shipped','delivered')
)
SELECT COUNT(*) FILTER (WHERE e.order_id IS NULL) AS extra,
       COUNT(*) FILTER (WHERE f.order_id IS NULL) AS missing,
       COUNT(*) FILTER (WHERE e.amount<>f.line_revenue) AS mismatch,
       COUNT(*) AS examined
FROM expected e FULL JOIN analytics.fact_sales f USING(order_id,line_no);
SELECT * FROM pg_temp.case_result;
SELECT pg_temp.assert_case('17', '[[0, 0, 0, 4]]'::jsonb);
ROLLBACK TO SAVEPOINT one_case;
RELEASE SAVEPOINT one_case;

\echo CASE 18 — Контролируемая ошибка загрузки
SAVEPOINT one_case;
UPDATE analytics.fact_sales
SET line_revenue=line_revenue+
  CASE WHEN line_no=1 THEN 100 ELSE -100 END
WHERE order_id=1;
CREATE TEMP VIEW case_result AS
SELECT f.order_id,f.line_no,f.line_revenue AS stored,
       i.quantity*i.unit_price AS expected,
       f.line_revenue-i.quantity*i.unit_price AS difference
FROM analytics.fact_sales f JOIN order_items i USING(order_id,line_no)
WHERE f.line_revenue<>i.quantity*i.unit_price
ORDER BY f.order_id,f.line_no;
SELECT * FROM pg_temp.case_result;
SELECT pg_temp.assert_case('18', '[[1, 1, 1300, 1200, 100], [1, 2, 1700, 1800, -100]]'::jsonb);
ROLLBACK TO SAVEPOINT one_case;
RELEASE SAVEPOINT one_case;

\echo CASE 19 — Окно между изменением OLTP и обновлением витрины
SAVEPOINT one_case;
UPDATE orders SET status='cancelled' WHERE order_id=2;
CREATE TEMP TABLE previous_amount AS
SELECT SUM(line_revenue) AS amount FROM analytics.fact_sales;
CALL analytics.refresh_sales();
CREATE TEMP VIEW case_result AS
SELECT (SELECT amount FROM previous_amount) AS before_refresh,
       SUM(f.line_revenue) AS after_refresh,
       COUNT(*) AS facts,
       COUNT(*) FILTER (WHERE order_id=2) AS cancelled_facts
FROM analytics.fact_sales f;
SELECT * FROM pg_temp.case_result;
SELECT pg_temp.assert_case('19', '[[8800, 6600, 3, 0]]'::jsonb);
ROLLBACK TO SAVEPOINT one_case;
RELEASE SAVEPOINT one_case;

\echo CASE 20 — Граница календарного месяца в UTC
SAVEPOINT one_case;
UPDATE orders SET ordered_at=TIMESTAMPTZ '2025-06-01 00:15:00+03' WHERE order_id=2;
SET LOCAL TIME ZONE 'Europe/Moscow';
CALL analytics.refresh_sales();
CREATE TEMP VIEW case_result AS
SELECT o.order_id,
       (o.ordered_at AT TIME ZONE 'Europe/Moscow')::date AS local_day,
       (o.ordered_at AT TIME ZONE 'UTC')::date AS utc_day,
       d.calendar_date AS report_day, f.date_key
FROM orders o JOIN analytics.fact_sales f USING(order_id)
JOIN analytics.dim_date d USING(date_key)
WHERE o.order_id=2;
SELECT * FROM pg_temp.case_result;
SELECT pg_temp.assert_case('20', '[[2, "2025-06-01", "2025-05-31", "2025-05-31", 20250531]]'::jsonb);
ROLLBACK TO SAVEPOINT one_case;
RELEASE SAVEPOINT one_case;

\echo CASE 21 — Измерение без продаж и пустая категория
SAVEPOINT one_case;

CREATE TEMP VIEW case_result AS
SELECT p.product_id,p.sku,p.category_name,
       COUNT(f.sales_key) AS facts,
       COALESCE(SUM(f.line_revenue),0) AS revenue
FROM analytics.dim_product p
LEFT JOIN analytics.fact_sales f USING(product_key)
GROUP BY p.product_id,p.sku,p.category_name
HAVING COUNT(f.sales_key)=0
ORDER BY p.product_id;
SELECT * FROM pg_temp.case_result;
SELECT pg_temp.assert_case('21', '[[3, "UX-303", "Дизайн", 0, 0]]'::jsonb);
ROLLBACK TO SAVEPOINT one_case;
RELEASE SAVEPOINT one_case;

\echo CASE 22 — Переход нового заказа в признанную продажу
SAVEPOINT one_case;
INSERT INTO orders(order_id,customer_id,address_id,ordered_at,status)
VALUES (90,1,1,'2025-06-20 10:00+00','new');
INSERT INTO order_items(order_id,line_no,product_id,quantity,unit_price)
VALUES (90,1,2,2,1750);
CALL analytics.refresh_sales();
CREATE TEMP TABLE draft_count AS SELECT COUNT(*) AS n FROM analytics.fact_sales WHERE order_id=90;
INSERT INTO payments(payment_id,order_id,paid_at,amount,method,status)
VALUES (90,90,'2025-06-20 10:02+00',3500,'card','succeeded');
UPDATE orders SET status='paid' WHERE order_id=90;
CALL analytics.refresh_sales();
CREATE TEMP VIEW case_result AS
SELECT (SELECT n FROM draft_count) AS when_new,
       COUNT(*) FILTER (WHERE order_id=90) AS when_paid,
       SUM(line_revenue) FILTER (WHERE order_id=90) AS new_amount,
       SUM(line_revenue) AS total
FROM analytics.fact_sales;
SELECT * FROM pg_temp.case_result;
SELECT pg_temp.assert_case('22', '[[0, 1, 3500, 12300]]'::jsonb);
ROLLBACK TO SAVEPOINT one_case;
RELEASE SAVEPOINT one_case;

\echo CASE 23 — Сверка измерений с исходными владельцами
SAVEPOINT one_case;
UPDATE analytics.fact_sales SET customer_key=(
  SELECT customer_key FROM analytics.dim_customer WHERE customer_id=2)
WHERE order_id=1 AND line_no=1;
CREATE TEMP VIEW case_result AS
SELECT f.order_id,f.line_no,o.customer_id AS source_customer,
       dc.customer_id AS report_customer,i.product_id AS source_product,
       dp.product_id AS report_product,f.line_revenue
FROM analytics.fact_sales f JOIN order_items i USING(order_id,line_no)
JOIN orders o USING(order_id)
JOIN analytics.dim_customer dc USING(customer_key)
JOIN analytics.dim_product dp USING(product_key)
WHERE o.customer_id<>dc.customer_id OR i.product_id<>dp.product_id
ORDER BY f.order_id,f.line_no;
SELECT * FROM pg_temp.case_result;
SELECT pg_temp.assert_case('23', '[[1, 1, 1, 2, 1, 1, 1200]]'::jsonb);
ROLLBACK TO SAVEPOINT one_case;
RELEASE SAVEPOINT one_case;

\echo CASE 24 — Аддитивность мер по месяцу и категории
SAVEPOINT one_case;

CREATE TEMP VIEW case_result AS
SELECT CASE WHEN GROUPING(d.month_number)=0 THEN 'month'
            WHEN GROUPING(p.category_name)=0 THEN 'category' ELSE 'total' END AS level,
       COALESCE(d.month_number::text,p.category_name,'all') AS segment,
       SUM(f.quantity) AS copies,SUM(f.line_revenue) AS amount
FROM analytics.fact_sales f
JOIN analytics.dim_date d USING(date_key)
JOIN analytics.dim_product p USING(product_key)
GROUP BY GROUPING SETS ((d.month_number),(p.category_name),())
ORDER BY level,segment;
SELECT * FROM pg_temp.case_result;
SELECT pg_temp.assert_case('24', '[["category", "Базы данных", 3, 5400], ["category", "Программирование", 2, 3400], ["month", "4", 2, 3000], ["month", "5", 3, 5800], ["total", "all", 5, 8800]]'::jsonb);
ROLLBACK TO SAVEPOINT one_case;
RELEASE SAVEPOINT one_case;
ROLLBACK;
SELECT COUNT(*) AS facts_after_rollback,SUM(line_revenue) AS revenue_after_rollback FROM analytics.fact_sales;
