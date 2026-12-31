SELECT COUNT(*) FROM countries;
SELECT COUNT(*) FROM customers;
SELECT COUNT(*) FROM products;
SELECT COUNT(*) FROM inventory;
SELECT COUNT(*) FROM invoices;
SELECT COUNT(*), SUM(quantity * unit_price) FROM invoice_lines;
SELECT COUNT(*) FROM information_schema.triggers WHERE trigger_schema=DATABASE();
SELECT country_name FROM invoices JOIN countries USING(country_id) WHERE invoice_no='524978';
CALL GetCustomerInvoiceHistory(12346);
