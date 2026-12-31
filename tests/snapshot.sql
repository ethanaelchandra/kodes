SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci;

SELECT 'countries' AS item, CAST(COUNT(*) AS CHAR) AS value FROM countries
UNION ALL SELECT 'customers',                 CAST(COUNT(*) AS CHAR) FROM customers
UNION ALL SELECT 'products',                  CAST(COUNT(*) AS CHAR) FROM products
UNION ALL SELECT 'inventory',                 CAST(COUNT(*) AS CHAR) FROM inventory
UNION ALL SELECT 'invoices',                  CAST(COUNT(*) AS CHAR) FROM invoices
UNION ALL SELECT 'invoice_lines',             CAST(COUNT(*) AS CHAR) FROM invoice_lines
UNION ALL SELECT 'net revenue',               CAST(SUM(quantity * unit_price) AS CHAR) FROM invoice_lines
UNION ALL SELECT 'units in stock',            CAST(SUM(quantity_on_hand) AS CHAR) FROM inventory
UNION ALL SELECT 'country of invoice 524978', co.country_name
          FROM invoices AS i JOIN countries AS co ON co.country_id = i.country_id WHERE i.invoice_no = '524978'
UNION ALL SELECT 'triggers',                  CAST(COUNT(*) AS CHAR)
          FROM information_schema.triggers WHERE trigger_schema = DATABASE();

CALL GetCustomerInvoiceHistory(12346);
