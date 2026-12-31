SET NAMES utf8mb4;

DROP DATABASE IF EXISTS kodes_retail;
CREATE DATABASE kodes_retail
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_unicode_ci;
USE kodes_retail;

CREATE TABLE countries (
    country_id    SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
    country_name  VARCHAR(60)       NOT NULL,
    is_country    BOOLEAN           NOT NULL DEFAULT TRUE,

    CONSTRAINT pk_countries       PRIMARY KEY (country_id),
    CONSTRAINT uq_countries_name  UNIQUE (country_name),
    CONSTRAINT chk_countries_name CHECK (CHAR_LENGTH(TRIM(country_name)) > 0)
) ENGINE = InnoDB;

CREATE TABLE customers (
    customer_id  INT UNSIGNED NOT NULL AUTO_INCREMENT,
    is_guest     BOOLEAN      NOT NULL DEFAULT FALSE,
    email        VARCHAR(255) NULL,
    phone        VARCHAR(20)  NULL,

    CONSTRAINT pk_customers       PRIMARY KEY (customer_id),
    CONSTRAINT uq_customers_email UNIQUE (email),
    CONSTRAINT chk_customers_email
        CHECK (email IS NULL OR email LIKE '%_@_%._%'),
    CONSTRAINT chk_customers_phone
        CHECK (phone IS NULL OR phone REGEXP '^[+]?[0-9 ()-]{6,20}$')
) ENGINE = InnoDB;

CREATE TABLE products (
    stock_code     VARCHAR(20)   NOT NULL,
    description    VARCHAR(255)  NOT NULL,
    unit_price     DECIMAL(10,2) NOT NULL DEFAULT 0.00,
    is_stock_item  BOOLEAN       NOT NULL DEFAULT TRUE,

    CONSTRAINT pk_products        PRIMARY KEY (stock_code),
    CONSTRAINT chk_products_price CHECK (unit_price >= 0),
    CONSTRAINT chk_products_description
        CHECK (CHAR_LENGTH(TRIM(description)) > 0)
) ENGINE = InnoDB;

CREATE TABLE inventory (
    stock_code        VARCHAR(20) NOT NULL,
    quantity_on_hand  INT         NOT NULL DEFAULT 0,
    reorder_level     INT         NOT NULL DEFAULT 0,
    last_updated      DATETIME    NOT NULL DEFAULT CURRENT_TIMESTAMP
                                  ON UPDATE CURRENT_TIMESTAMP,

    CONSTRAINT pk_inventory PRIMARY KEY (stock_code),
    CONSTRAINT fk_inventory_product FOREIGN KEY (stock_code)
        REFERENCES products (stock_code)
        ON UPDATE CASCADE
        ON DELETE CASCADE,
    CONSTRAINT chk_inventory_qty     CHECK (quantity_on_hand >= 0),
    CONSTRAINT chk_inventory_reorder CHECK (reorder_level >= 0)
) ENGINE = InnoDB;

CREATE TABLE invoices (
    invoice_no    VARCHAR(10)       NOT NULL,
    customer_id   INT UNSIGNED      NOT NULL,
    country_id    SMALLINT UNSIGNED NOT NULL,
    invoice_date  DATETIME          NOT NULL DEFAULT CURRENT_TIMESTAMP,
    invoice_type  VARCHAR(10) COLLATE utf8mb4_bin NOT NULL DEFAULT 'Sale',
    status        VARCHAR(10) COLLATE utf8mb4_bin NOT NULL DEFAULT 'Completed',
    cancelled_at  DATETIME          NULL,

    CONSTRAINT pk_invoices PRIMARY KEY (invoice_no),
    CONSTRAINT fk_invoices_customer FOREIGN KEY (customer_id)
        REFERENCES customers (customer_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,
    CONSTRAINT fk_invoices_country FOREIGN KEY (country_id)
        REFERENCES countries (country_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,
    CONSTRAINT chk_invoices_type   CHECK (invoice_type IN ('Sale', 'Return')),
    CONSTRAINT chk_invoices_status CHECK (status IN ('Completed', 'Cancelled')),
    CONSTRAINT chk_invoices_cancelled_at
        CHECK ((status = 'Cancelled') = (cancelled_at IS NOT NULL)),
    CONSTRAINT chk_invoices_cancel_order
        CHECK (cancelled_at IS NULL OR cancelled_at >= invoice_date)
) ENGINE = InnoDB;

CREATE INDEX idx_invoices_date ON invoices (invoice_date);

CREATE TABLE invoice_lines (
    invoice_no  VARCHAR(10)       NOT NULL,
    line_no     SMALLINT UNSIGNED NOT NULL,
    stock_code  VARCHAR(20)       NOT NULL,
    quantity    INT               NOT NULL,
    unit_price  DECIMAL(10,3)     NOT NULL,

    CONSTRAINT pk_invoice_lines PRIMARY KEY (invoice_no, line_no),
    CONSTRAINT fk_lines_invoice FOREIGN KEY (invoice_no)
        REFERENCES invoices (invoice_no)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,
    CONSTRAINT fk_lines_product FOREIGN KEY (stock_code)
        REFERENCES products (stock_code)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,
    CONSTRAINT chk_lines_line_no  CHECK (line_no >= 1),
    CONSTRAINT chk_lines_quantity CHECK (quantity <> 0),
    CONSTRAINT chk_lines_price    CHECK (unit_price >= 0)
) ENGINE = InnoDB;

LOAD DATA LOCAL INFILE 'data/clean/countries.csv'
INTO TABLE countries
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(country_id, country_name, is_country);

LOAD DATA LOCAL INFILE 'data/clean/customers.csv'
INTO TABLE customers
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(customer_id, is_guest, email, phone);

LOAD DATA LOCAL INFILE 'data/clean/products.csv'
INTO TABLE products
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(stock_code, description, unit_price, is_stock_item);

LOAD DATA LOCAL INFILE 'data/clean/inventory.csv'
INTO TABLE inventory
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(stock_code, quantity_on_hand, reorder_level, last_updated);

LOAD DATA LOCAL INFILE 'data/clean/invoices.csv'
INTO TABLE invoices
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(invoice_no, customer_id, country_id, invoice_date,
 invoice_type, status, cancelled_at);

LOAD DATA LOCAL INFILE 'data/clean/invoice_lines.csv'
INTO TABLE invoice_lines
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(invoice_no, line_no, stock_code, quantity, unit_price);

ANALYZE TABLE countries, customers, products, inventory, invoices, invoice_lines;

SELECT 'countries' AS table_name, COUNT(*) AS row_count FROM countries
UNION ALL SELECT 'customers',     COUNT(*) FROM customers
UNION ALL SELECT 'products',      COUNT(*) FROM products
UNION ALL SELECT 'inventory',     COUNT(*) FROM inventory
UNION ALL SELECT 'invoices',      COUNT(*) FROM invoices
UNION ALL SELECT 'invoice_lines', COUNT(*) FROM invoice_lines;

SELECT SUM(quantity * unit_price) AS imported_net_revenue FROM invoice_lines;
