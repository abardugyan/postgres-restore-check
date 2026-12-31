-- Stable row order makes the content comparison independent of storage order.
SELECT count(*), sum(amount), sum(amount) FILTER (WHERE status='paid'),
       (SELECT count(*) FROM customers),
       (SELECT string_agg(row_to_json(c)::text, ',' ORDER BY id) FROM customers c),
       string_agg(row_to_json(o)::text, ',' ORDER BY id)
FROM orders o;
