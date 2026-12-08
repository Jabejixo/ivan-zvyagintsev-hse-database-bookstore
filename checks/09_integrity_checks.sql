-- Expected-failure checks. Each inner block is a savepoint; the expected
-- constraint violation is caught and reported as PASS. An unexpected success
-- raises an uncaught P0001 and fails the script.
DO $$
BEGIN
    BEGIN
        INSERT INTO orders(order_id, customer_id, address_id, status)
        VALUES (990001, 1, 2, 'new'); -- address 2 belongs to customer 2
        RAISE EXCEPTION 'TEST FAILED: foreign customer address was accepted';
    EXCEPTION WHEN foreign_key_violation THEN
        RAISE NOTICE 'PASS: order cannot use another customer address';
    END;
END $$;

DO $$
BEGIN
    BEGIN
        INSERT INTO order_items(order_id, line_no, product_id, quantity, unit_price)
        VALUES (1, 99, 1, 0, 1200);
        RAISE EXCEPTION 'TEST FAILED: zero quantity was accepted';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'PASS: zero quantity is rejected';
    END;
END $$;

DO $$
BEGIN
    BEGIN
        INSERT INTO orders(order_id, customer_id, address_id, status)
        VALUES (990002, 1, 1, 'processing');
        RAISE EXCEPTION 'TEST FAILED: unknown order status was accepted';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'PASS: unknown order status is rejected';
    END;
END $$;

DO $$
BEGIN
    BEGIN
        INSERT INTO products(category_id, sku, title, unit_price)
        VALUES (1, 'JS-101', 'Duplicate SKU check', 1);
        RAISE EXCEPTION 'TEST FAILED: duplicate SKU was accepted';
    EXCEPTION WHEN unique_violation THEN
        RAISE NOTICE 'PASS: duplicate SKU is rejected';
    END;
END $$;

DO $$
BEGIN
    BEGIN
        INSERT INTO shipments(order_id, shipped_at, delivered_at, tracking_code)
        VALUES (2, NULL, '2025-01-02', 'CHECK-INVALID-DATES');
        RAISE EXCEPTION 'TEST FAILED: delivery without shipment was accepted';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'PASS: delivery timestamp requires shipment timestamp';
    END;
END $$;

DO $$
BEGIN
    BEGIN
        INSERT INTO shipments(order_id, shipped_at, delivered_at)
        VALUES (2, '2025-01-03', '2025-01-02');
        RAISE EXCEPTION 'Delivery before shipment was accepted';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'PASS: delivery cannot precede shipment';
    END;
    BEGIN
        INSERT INTO customer_addresses(customer_id, address_id, city, street, postal_code, is_default)
        VALUES (1, 990003, 'Москва', 'Тестовая', '101000', true);
        RAISE EXCEPTION 'Two default addresses were accepted';
    EXCEPTION WHEN unique_violation THEN
        RAISE NOTICE 'PASS: a customer cannot have two default addresses';
    END;
END $$;
