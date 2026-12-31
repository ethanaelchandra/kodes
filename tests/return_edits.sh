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
