\set ON_ERROR_STOP on
\pset pager off
BEGIN;
SET LOCAL TIME ZONE 'UTC';
-- A relation with fixed distribution, isolated from both working databases.
CREATE TEMP TABLE path_sales (
    order_id integer PRIMARY KEY,
    ordered_at timestamptz NOT NULL,
    status text NOT NULL,
    amount numeric(10,2) NOT NULL
) ON COMMIT DROP;
INSERT INTO path_sales
SELECT n, TIMESTAMPTZ '2025-01-01 00:00+00'
       + INTERVAL '1 day' * ((n-1) % 365)
       + INTERVAL '1 second' * ((n*7) % 86400),
       CASE WHEN n % 5 = 0 THEN 'cancelled' ELSE 'delivered' END,
       100 + (n % 701)
FROM generate_series(1,120000) AS g(n);
ANALYZE path_sales;
CREATE TEMP TABLE path_plan(label text PRIMARY KEY, tree jsonb);
CREATE TEMP TABLE path_answer(label text PRIMARY KEY, orders bigint, amount numeric);
CREATE FUNCTION pg_temp.measure(label text, predicate text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE statement text; tree jsonb;
BEGIN
  statement := 'SELECT COUNT(*) AS orders, SUM(amount) AS amount FROM path_sales WHERE ' || predicate;
  EXECUTE format('EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON) %s',statement) INTO tree;
  INSERT INTO path_plan VALUES (label,tree->0);
  EXECUTE format('INSERT INTO path_answer SELECT %L, t.* FROM (%s) t',label,statement);
END; $$;
SELECT pg_temp.measure('A / cast', $p$(ordered_at AT TIME ZONE 'UTC')::date=DATE '2025-06-12'$p$);
SELECT pg_temp.measure('B / range', $p$ordered_at >= TIMESTAMPTZ '2025-06-12 00:00+00'
 AND ordered_at < TIMESTAMPTZ '2025-06-13 00:00+00'$p$);
CREATE INDEX path_sales_ordered_at ON path_sales(ordered_at);
ANALYZE path_sales;
SELECT pg_temp.measure('C / cast, index', $p$(ordered_at AT TIME ZONE 'UTC')::date=DATE '2025-06-12'$p$);
SELECT pg_temp.measure('D / range, index', $p$ordered_at >= TIMESTAMPTZ '2025-06-12 00:00+00'
 AND ordered_at < TIMESTAMPTZ '2025-06-13 00:00+00'$p$);
SELECT pg_temp.measure('E / broad, index', $p$ordered_at >= TIMESTAMPTZ '2025-01-01 00:00+00'
 AND ordered_at < TIMESTAMPTZ '2026-01-01 00:00+00'$p$);
DO $$
BEGIN
  IF (SELECT COUNT(*) FROM path_answer)<>5
     OR (SELECT COUNT(DISTINCT (orders,amount)) FROM path_answer WHERE label NOT LIKE 'E%')<>1
     OR (SELECT orders FROM path_answer WHERE label LIKE 'A%')<>329
     OR (SELECT orders FROM path_answer WHERE label LIKE 'E%')<>120000
  THEN RAISE EXCEPTION 'Cardinality or amount differs between equivalent predicates'; END IF;
  RAISE NOTICE 'PASS equivalent day queries and full-year coverage';
END; $$;
SELECT label, orders, amount FROM path_answer ORDER BY label;
SELECT label,tree->>'Planning Time' AS planning_ms,tree->>'Execution Time' AS execution_ms
FROM path_plan ORDER BY label;
WITH RECURSIVE nodes(label,depth,node) AS (
  SELECT label,0,tree->'Plan' FROM path_plan
  UNION ALL
  SELECT n.label,n.depth+1,child
  FROM nodes n CROSS JOIN LATERAL jsonb_array_elements(n.node->'Plans') AS child
)
SELECT label,depth,node->>'Node Type' AS node_type,node->>'Index Name' AS index_name,
       node->>'Plan Rows' AS estimated,node->>'Actual Rows' AS actual,
       COALESCE(node->>'Rows Removed by Filter','0') AS removed,
       node->>'Local Hit Blocks' AS local_hits
FROM nodes ORDER BY label,depth;
-- Preserve each full plan with conditions, loops and block counters.
\pset format unaligned
\pset tuples_only on
SELECT jsonb_build_object('label',label,'explain',tree)::text FROM path_plan ORDER BY label;
ROLLBACK;
