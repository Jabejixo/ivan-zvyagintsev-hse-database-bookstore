-- Rebuild twice, then change a sale and reconcile with the source. Every change is rolled back.
BEGIN;
SET LOCAL TIME ZONE 'Pacific/Honolulu';
CALL analytics.refresh_sales();
CALL analytics.refresh_sales();
DO $$
BEGIN
    IF (SELECT count(*) FROM analytics.fact_sales) <> 4 OR
       (SELECT sum(line_revenue) FROM analytics.fact_sales) IS DISTINCT FROM 8800.00 THEN
        RAISE EXCEPTION 'Expected four unique sales lines totalling 8800.00';
    END IF;
    RAISE NOTICE 'PASS: two refreshes preserve four facts and 8800.00';
END $$;
UPDATE orders SET status = 'cancelled' WHERE order_id = 2;
UPDATE orders SET ordered_at = '2025-05-01 00:01:00+00' WHERE order_id = 1;
CALL analytics.refresh_sales();
DO $$
BEGIN
    IF EXISTS (SELECT FROM analytics.fact_sales WHERE order_id = 2) OR
       EXISTS (SELECT FROM analytics.fact_sales WHERE order_id = 1 AND date_key <> 20250501) OR
       (SELECT sum(line_revenue) FROM analytics.fact_sales) IS DISTINCT FROM 6600.00 THEN
        RAISE EXCEPTION 'Cancelled order or UTC boundary not reflected correctly';
    END IF;
    RAISE NOTICE 'PASS: cancellation removes 2200.00; UTC month boundary preserved';
END $$;
ROLLBACK;
