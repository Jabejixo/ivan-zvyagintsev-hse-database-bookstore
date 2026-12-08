BEGIN;
UPDATE products SET unit_price=1950 WHERE sku='DB-202';
SELECT p.sku, p.unit_price AS catalog, sum(i.quantity) AS sold,
       sum(i.quantity*i.unit_price) AS historical,
       sum(i.quantity*p.unit_price) AS at_current_price
FROM products p JOIN order_items i USING(product_id) JOIN orders o USING(order_id)
WHERE p.sku='DB-202' AND o.status IN ('paid','shipped','delivered')
GROUP BY p.sku,p.unit_price;
ROLLBACK;
SELECT sku,unit_price FROM products WHERE sku='DB-202';
BEGIN;
DELETE FROM payments WHERE order_id=2;
SELECT o.order_id,o.status,p.status AS payment FROM orders o
LEFT JOIN payments p USING(order_id) WHERE o.order_id=2;
ROLLBACK;
