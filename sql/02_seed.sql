INSERT INTO customers(customer_id,email,full_name,registered_at) VALUES
(1,'anna@example.test','Анна Смирнова','2025-01-10'),
(2,'petr@example.test','Пётр Иванов','2025-02-02'),
(3,'elena@example.test','Елена Ким','2025-03-15');
INSERT INTO customer_addresses(address_id,customer_id,city,street,postal_code,is_default) VALUES
(1,1,'Москва','Тверская, 1','101000',true),(2,2,'Пермь','Ленина, 10','614000',true),
(3,3,'Казань','Баумана, 5','420000',true);
INSERT INTO categories(category_id,name) VALUES (1,'Программирование'),(2,'Базы данных'),(3,'Дизайн');
INSERT INTO products(product_id,category_id,sku,title,unit_price) VALUES
(1,1,'JS-101','JavaScript для начинающих',1200),(2,2,'DB-202','Практика PostgreSQL',1800),
(3,3,'UX-303','Основы UX-дизайна',1500),(4,1,'JS-404','Современный JavaScript',2200);
INSERT INTO orders(order_id,customer_id,address_id,ordered_at,status) VALUES
(1,1,1,'2025-04-01 10:00+03','delivered'),(2,1,1,'2025-05-04 12:00+03','paid'),
(3,2,2,'2025-05-10 09:00+03','shipped'),(4,3,3,'2025-06-02 14:00+03','cancelled');
INSERT INTO order_items(order_id,line_no,product_id,quantity,unit_price) VALUES
(1,1,1,1,1200),(1,2,2,1,1800),(2,1,4,1,2200),(3,1,2,2,1800),(4,1,3,1,1500);
INSERT INTO payments(order_id,paid_at,amount,method,status) VALUES
(1,'2025-04-01 10:05+03',3000,'card','succeeded'),(2,'2025-05-04 12:10+03',2200,'card','succeeded'),
(3,'2025-05-10 09:10+03',3600,'transfer','succeeded'),(4,NULL,1500,'card','failed');
INSERT INTO shipments(order_id,shipped_at,delivered_at,tracking_code) VALUES
(1,'2025-04-02','2025-04-04','TRK-0001'),(3,'2025-05-11',NULL,'TRK-0003');
SELECT setval(pg_get_serial_sequence('customers','customer_id'), (SELECT max(customer_id) FROM customers));
SELECT setval(pg_get_serial_sequence('categories','category_id'), (SELECT max(category_id) FROM categories));
SELECT setval(pg_get_serial_sequence('products','product_id'), (SELECT max(product_id) FROM products));
SELECT setval(pg_get_serial_sequence('orders','order_id'), (SELECT max(order_id) FROM orders));
SELECT setval(pg_get_serial_sequence('customer_addresses','address_id'), (SELECT max(address_id) FROM customer_addresses));
