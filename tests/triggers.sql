SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci;

DROP PROCEDURE IF EXISTS test_run;
DROP PROCEDURE IF EXISTS test_check;
DROP FUNCTION  IF EXISTS test_stock;

DELIMITER $$

CREATE PROCEDURE test_run(IN p_sql TEXT)
BEGIN
    DECLARE CONTINUE HANDLER FOR SQLEXCEPTION
        GET DIAGNOSTICS CONDITION 1 @error = MESSAGE_TEXT;

    SET @error = '';
    SET @statement = p_sql;
    PREPARE test_statement FROM @statement;
    EXECUTE test_statement;
    DEALLOCATE PREPARE test_statement;
END $$

CREATE PROCEDURE test_check(IN p_test VARCHAR(120), IN p_passed BOOLEAN)
BEGIN
    SELECT IF(p_passed, 'ok', 'FAILED') AS result, p_test AS test;
END $$

CREATE FUNCTION test_stock(p_stock_code VARCHAR(20)) RETURNS INT
READS SQL DATA
BEGIN
    RETURN (SELECT quantity_on_hand FROM inventory WHERE stock_code = p_stock_code);
END $$

DELIMITER ;

CALL test_check('every stock item has one inventory row, service codes have none',
    (SELECT COUNT(*) FROM products  AS p LEFT JOIN inventory AS v ON v.stock_code = p.stock_code
     WHERE p.is_stock_item <> (v.stock_code IS NOT NULL)) = 0);
CALL test_check('every imported line has the sign of its invoice type',
    (SELECT COUNT(*) FROM invoices AS i JOIN invoice_lines AS l ON l.invoice_no = i.invoice_no
     WHERE (i.invoice_type = 'Sale' AND l.quantity < 0) OR (i.invoice_type = 'Return' AND l.quantity > 0)) = 0);

START TRANSACTION;

SET @uk    = (SELECT country_id FROM countries WHERE country_name = 'United Kingdom');
SET @total = (SELECT SUM(quantity_on_hand) FROM inventory);
SET @a     = test_stock('85123A');
SET @b     = test_stock('84879');

INSERT INTO invoices (invoice_no, customer_id, country_id, invoice_type) VALUES
    ('900001', 12346, @uk, 'Sale'), ('C900002', 12346, @uk, 'Return'), ('900003', 12346, @uk, 'Sale');

INSERT INTO invoice_lines VALUES ('900001', 1, '85123A', 10, 3.19), ('900001', 2, '85123A', 5, 2.99), ('900001', 3, 'POST', 1, 18.00);
CALL test_check('a sale lowers stock, also with the same product on two lines', test_stock('85123A') = @a - 15);
CALL test_check('a service code gets no inventory row', test_stock('POST') IS NULL);

INSERT INTO invoice_lines VALUES ('C900002', 1, '85123A', -2, 3.19);
CALL test_check('a return raises stock', test_stock('85123A') = @a - 13);

UPDATE invoice_lines SET quantity = 4 WHERE invoice_no = '900001' AND line_no = 1;
CALL test_check('a corrected quantity moves only the difference', test_stock('85123A') = @a - 7);

UPDATE invoice_lines SET unit_price = 3.09 WHERE invoice_no = '900001' AND line_no = 1;
CALL test_check('a corrected price leaves stock alone', test_stock('85123A') = @a - 7);

UPDATE invoice_lines SET stock_code = '84879' WHERE invoice_no = '900001' AND line_no = 2;
CALL test_check('a line moved to another product moves both stocks', test_stock('85123A') = @a - 2 AND test_stock('84879') = @b - 5);

DELETE FROM invoice_lines WHERE invoice_no = '900001' AND line_no = 2;
CALL test_check('a deleted line gives its units back', test_stock('84879') = @b);

UPDATE invoices SET status = 'Cancelled', cancelled_at = NOW() WHERE invoice_no = '900001';
CALL test_check('a cancelled sale returns its units', test_stock('85123A') = @a + 2);

INSERT INTO invoice_lines VALUES ('900001', 4, '85123A', 6, 3.19);
CALL test_check('a line on a cancelled invoice moves nothing', test_stock('85123A') = @a + 2);

UPDATE invoices SET status = 'Completed', cancelled_at = NULL WHERE invoice_no = '900001';
CALL test_check('a reactivated sale takes its units out again', test_stock('85123A') = @a - 8);

CALL test_run("INSERT INTO invoice_lines VALUES ('900003', 1, '85123A', 999999, 3.19)");
CALL test_check('overselling is rejected', @error LIKE 'not enough stock for 85123A:%');

CALL test_run("UPDATE invoice_lines SET quantity = 999999 WHERE invoice_no = '900001' AND line_no = 1");
CALL test_check('an edit that oversells is rejected', @error LIKE '%chk_inventory_qty%');

CALL test_run("INSERT INTO invoice_lines VALUES ('900003', 1, '85123A', -1, 3.19)");
CALL test_check('a negative line on a sale is rejected', @error LIKE '%does not match sale invoice 900003');

CALL test_run("INSERT INTO invoice_lines VALUES ('C900002', 2, '85123A', 1, 3.19)");
CALL test_check('a positive line on a return is rejected', @error LIKE '%does not match return invoice C900002');

CALL test_run("UPDATE invoices SET invoice_type = 'Return' WHERE invoice_no = '900001'");
CALL test_check('an invoice with lines keeps its type', @error LIKE '%its type cannot change');

CALL test_run("UPDATE invoices SET invoice_type = 'Return' WHERE invoice_no = '900003'");
CALL test_check('an empty invoice can still change type', @error = '');
UPDATE invoices SET invoice_type = 'Sale' WHERE invoice_no = '900003';

INSERT INTO products (stock_code, description, unit_price) VALUES ('TEST-A', 'TEST PRODUCT A', 4.00), ('TEST-B', 'TEST PRODUCT B', 4.00);
CALL test_run("INSERT INTO invoice_lines VALUES ('900003', 1, 'TEST-A', 2, 4.00)");
CALL test_check('a new product cannot be sold before it has stock', @error LIKE 'not enough stock for TEST-A: 0 on hand%');

INSERT INTO invoice_lines VALUES ('C900002', 3, 'TEST-A', -3, 4.00);
CALL test_check('the first line of a new product opens its stock row', test_stock('TEST-A') = 3);

INSERT INTO inventory (stock_code, quantity_on_hand) VALUES ('TEST-B', 50);
INSERT INTO invoice_lines VALUES ('900003', 1, 'TEST-B', 20, 4.00);
CALL test_check('a new product with counted stock sells normally', test_stock('TEST-B') = 30);

CALL test_run("UPDATE invoices SET status = 'Cancelled' WHERE invoice_no = '900003'");
CALL test_check('a cancellation needs its timestamp', @error LIKE '%chk_invoices_cancelled_at%');

CALL test_run("DELETE FROM invoices WHERE invoice_no = '900003'");
CALL test_check('an invoice with lines cannot be deleted', @error LIKE '%fk_lines_invoice%');

CALL test_run("UPDATE invoice_lines SET unit_price = unit_price + 0.001 WHERE invoice_no = 'C489504' AND line_no = 1");
CALL test_check('an imported return can be edited while stock is 0', @error = '' AND test_stock('85083') = 0);

CALL test_run("CALL GetCustomerInvoiceHistory(99999)");
CALL test_check('the history of an unknown customer is an error', @error = 'customer 99999 does not exist');

ROLLBACK;

CALL test_check('rollback restores every stock level',
    (SELECT SUM(quantity_on_hand) FROM inventory) = @total AND test_stock('85123A') = @a
    AND (SELECT COUNT(*) FROM products WHERE stock_code LIKE 'TEST-%') = 0);

DROP PROCEDURE test_run;
DROP PROCEDURE test_check;
DROP FUNCTION  test_stock;
