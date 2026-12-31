USE kodes_retail;
SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci;

ANALYZE TABLE countries, customers, products, inventory, invoices, invoice_lines;

SELECT COUNT(*)        AS products_below_5,
       MIN(unit_price) AS lowest_price,
       MAX(unit_price) AS highest_price
FROM products
WHERE unit_price < 5.00;

START TRANSACTION;

CREATE TEMPORARY TABLE q1_old_prices AS
SELECT stock_code, unit_price AS old_price
FROM products
WHERE unit_price < 5.00;

UPDATE products
SET unit_price = ROUND(unit_price * 1.08, 2)
WHERE unit_price < 5.00;

SELECT ROW_COUNT() AS products_repriced;

COMMIT;

SELECT o.stock_code,
       p.description,
       o.old_price,
       p.unit_price                                       AS new_price,
       ROUND((p.unit_price - o.old_price) / o.old_price * 100, 1) AS pct_change
FROM q1_old_prices AS o
JOIN products      AS p ON p.stock_code = o.stock_code
WHERE o.stock_code IN ('85123A', '84879', '22197', '21212', '85099B')
ORDER BY o.stock_code;

DROP TEMPORARY TABLE q1_old_prices;

SET @invoice_to_cancel = _utf8mb4'581587' COLLATE utf8mb4_unicode_ci;

SELECT i.invoice_no, i.customer_id, i.invoice_date, i.invoice_type, i.status, i.cancelled_at,
       COUNT(l.line_no)                       AS line_count,
       ROUND(SUM(l.quantity * l.unit_price), 2) AS invoice_value
FROM invoices AS i
JOIN invoice_lines AS l ON l.invoice_no = i.invoice_no
WHERE i.invoice_no = @invoice_to_cancel
GROUP BY i.invoice_no, i.customer_id, i.invoice_date, i.invoice_type, i.status, i.cancelled_at;

START TRANSACTION;

UPDATE invoices
SET status       = 'Cancelled',
    cancelled_at = NOW()
WHERE invoice_no   = @invoice_to_cancel
  AND invoice_type = 'Sale'
  AND status       = 'Completed';

SELECT ROW_COUNT() AS invoices_cancelled;

COMMIT;

SELECT i.invoice_no, i.customer_id, i.invoice_date, i.invoice_type, i.status, i.cancelled_at,
       COUNT(l.line_no)                       AS line_count,
       ROUND(SUM(l.quantity * l.unit_price), 2) AS invoice_value
FROM invoices AS i
JOIN invoice_lines AS l ON l.invoice_no = i.invoice_no
WHERE i.invoice_no = @invoice_to_cancel
GROUP BY i.invoice_no, i.customer_id, i.invoice_date, i.invoice_type, i.status, i.cancelled_at;

SELECT co.country_name                                                AS country,
       COUNT(CASE WHEN i.invoice_type = 'Sale' THEN 1 END)            AS completed_invoices,
       ROUND(SUM(CASE WHEN i.invoice_type = 'Sale'   THEN t.invoice_value ELSE 0 END), 2) AS gross_sales,
       ROUND(SUM(CASE WHEN i.invoice_type = 'Return' THEN t.invoice_value ELSE 0 END), 2) AS returns_value,
       ROUND(SUM(t.invoice_value), 2)                                 AS total_revenue
FROM (
        SELECT invoice_no, SUM(quantity * unit_price) AS invoice_value
        FROM invoice_lines
        GROUP BY invoice_no
     ) AS t
JOIN invoices  AS i  ON i.invoice_no   = t.invoice_no
JOIN countries AS co ON co.country_id  = i.country_id
WHERE i.status = 'Completed'
GROUP BY co.country_id, co.country_name
ORDER BY total_revenue DESC;

SELECT ROUND(AVG(per_customer.total_spend), 2) AS average_customer_spend
FROM (
        SELECT c.customer_id, COALESCE(SUM(l.quantity * l.unit_price), 0) AS total_spend
        FROM customers AS c
        LEFT JOIN invoices      AS i ON i.customer_id = c.customer_id AND i.status = 'Completed'
        LEFT JOIN invoice_lines AS l ON l.invoice_no  = i.invoice_no
        WHERE c.is_guest = FALSE
        GROUP BY c.customer_id
     ) AS per_customer;

SELECT c.customer_id,
       s.invoice_countries,
       c.email,
       c.phone,
       s.invoice_count,
       s.first_purchase,
       s.last_purchase,
       ROUND(s.total_spend, 2)     AS total_spend
FROM customers AS c
JOIN (
        SELECT i.customer_id,
               GROUP_CONCAT(DISTINCT co.country_name ORDER BY co.country_name SEPARATOR ', ') AS invoice_countries,
               COUNT(CASE WHEN i.invoice_type = 'Sale' THEN 1 END) AS invoice_count,
               MIN(CASE WHEN i.invoice_type = 'Sale' THEN i.invoice_date END) AS first_purchase,
               MAX(CASE WHEN i.invoice_type = 'Sale' THEN i.invoice_date END) AS last_purchase,
               SUM(t.invoice_value)                                AS total_spend
        FROM invoices AS i
        JOIN countries AS co ON co.country_id = i.country_id
        JOIN (
                SELECT invoice_no, SUM(quantity * unit_price) AS invoice_value
                FROM invoice_lines
                GROUP BY invoice_no
             ) AS t ON t.invoice_no = i.invoice_no
        WHERE i.status = 'Completed'
        GROUP BY i.customer_id
     ) AS s ON s.customer_id = c.customer_id
WHERE c.is_guest = FALSE
  AND s.total_spend > (
        SELECT AVG(per_customer.total_spend)
        FROM (
                SELECT c2.customer_id,
                       COALESCE(SUM(l2.quantity * l2.unit_price), 0) AS total_spend
                FROM customers AS c2
                LEFT JOIN invoices      AS i2 ON i2.customer_id = c2.customer_id
                                             AND i2.status = 'Completed'
                LEFT JOIN invoice_lines AS l2 ON l2.invoice_no = i2.invoice_no
                WHERE c2.is_guest = FALSE
                GROUP BY c2.customer_id
             ) AS per_customer
      )
ORDER BY s.total_spend DESC, c.customer_id;

SELECT p.stock_code,
       p.description,
       COUNT(*)                                                              AS buyer_countries,
       GROUP_CONCAT(co.country_name ORDER BY co.country_name SEPARATOR ', ') AS bought_in
FROM (
        SELECT DISTINCT l.stock_code, i.country_id
        FROM invoices      AS i
        JOIN invoice_lines AS l ON l.invoice_no  = i.invoice_no
        WHERE i.invoice_type = 'Sale'
          AND i.status       = 'Completed'
     ) AS pc
JOIN products  AS p  ON p.stock_code  = pc.stock_code
JOIN countries AS co ON co.country_id = pc.country_id
WHERE p.is_stock_item = TRUE
  AND co.is_country   = TRUE
  AND p.stock_code NOT IN (
        SELECT l2.stock_code
        FROM invoice_lines AS l2
        JOIN invoices      AS i2  ON i2.invoice_no  = l2.invoice_no
        JOIN countries     AS co2 ON co2.country_id = i2.country_id
        WHERE co2.country_name = 'Germany'
          AND i2.invoice_type  = 'Sale'
          AND i2.status        = 'Completed'
      )
GROUP BY p.stock_code, p.description
HAVING COUNT(*) >= 2
ORDER BY buyer_countries DESC, p.stock_code;
#!/usr/bin/env bash
# run against a disposable copy of the clean kodes backup, before queries.sql.
# example: bash tests/return_edits.sh -u root -p
set -euo pipefail

actual=$(mysql --batch --skip-column-names "$@" kodes_retail <<'SQL'
START TRANSACTION;

SELECT COUNT(*), COUNT(DISTINCT l.stock_code)
FROM invoice_lines AS l
JOIN invoices AS i ON i.invoice_no = l.invoice_no
JOIN inventory AS v ON v.stock_code = l.stock_code
WHERE i.invoice_type = 'Return' AND i.status = 'Completed'
  AND v.quantity_on_hand + l.quantity < 0;

SELECT l.quantity, l.unit_price, v.quantity_on_hand
FROM invoice_lines AS l JOIN inventory AS v ON v.stock_code = l.stock_code
WHERE l.invoice_no = 'C489504' AND l.line_no = 1 AND l.stock_code = '85083';

UPDATE invoice_lines SET unit_price = unit_price + 0.001
WHERE invoice_no = 'C489504' AND line_no = 1 AND stock_code = '85083';
SELECT l.quantity, l.unit_price, v.quantity_on_hand
FROM invoice_lines AS l JOIN inventory AS v ON v.stock_code = l.stock_code
WHERE l.invoice_no = 'C489504' AND l.line_no = 1;

UPDATE invoice_lines SET quantity = -7
WHERE invoice_no = 'C489504' AND line_no = 1 AND stock_code = '85083';
SELECT quantity_on_hand FROM inventory WHERE stock_code = '85083';

UPDATE invoice_lines SET quantity = -6
WHERE invoice_no = 'C489504' AND line_no = 1 AND stock_code = '85083';
SELECT quantity_on_hand FROM inventory WHERE stock_code = '85083';

ROLLBACK;

SELECT l.quantity, l.unit_price, v.quantity_on_hand
FROM invoice_lines AS l JOIN inventory AS v ON v.stock_code = l.stock_code
WHERE l.invoice_no = 'C489504' AND l.line_no = 1 AND l.stock_code = '85083';
SQL
)

expected=$'60\t46\n-6\t2.550\t0\n-6\t2.551\t0\n1\n0\n-6\t2.550\t0'
if [[ "$actual" != "$expected" ]]; then
    printf 'unexpected result on the clean snapshot\nexpected\n%s\nreceived\n%s\n' "$expected" "$actual" >&2
    exit 1
fi
printf 'passed. price edits preserved stock, quantity edits changed stock by one unit and rollback restored the original values.\n'
