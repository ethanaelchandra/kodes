KoDes Retail · Relational database overhaul

Database Technology (COMP6799001) · Assurance of Learning project · Group 2, LB02

KoDes Retail keeps every transaction in one CSV export: 1,067,371 lines from December 2009 to December 2011. This repository profiles and cleans that file, normalizes it to 3NF and rebuilds it as a MySQL 8 database with constraints, five business queries, inventory triggers and a stored procedure.

Full documentation (case, anomalies and functional dependencies, UNF to 3NF step by step, ERD, data cleaning, query results): https://app.notion.com/p/40687299610c8124acdafc7bbd130ab2

Deliverables

- `sql/schema.sql`: phase 2, every CREATE TABLE statement with its keys, ON DELETE and ON UPDATE actions, NOT NULL, UNIQUE, CHECK and DEFAULT constraints, then the import of the full cleaned dataset
- `sql/queries.sql`: phase 3, the five business scenarios in order (price update, order cancellation, sales per country, VIP customers, products for Germany)
- `sql/advanced.sql`: phase 4, the inventory triggers and the stored procedure `GetCustomerInvoiceHistory`, followed by a demonstration that rolls itself back
- `backup/kodes_retail_backup.sql`: the full database exported to a .sql file (schema, all data, triggers, procedure), taken before `queries.sql` changes anything
- `backup/kodes_retail_backup.sql.gz`: the same backup gzipped, for upload limits such as phpMyAdmin's
- `docs/erd.png`, `docs/erd.svg`: the crow's foot ERD, drawn from `schema.sql`

The database

| Table | Rows | Primary key |
|---|---|---|
| countries | 43 | country_id |
| customers | 5,924 | customer_id |
| products | 4,753 | stock_code |
| inventory | 4,737 | stock_code |
| invoices | 48,235 | invoice_no |
| invoice_lines | 1,026,947 | invoice_no, line_no |

- 1,026,947 raw rows are imported and 40,424 are rejected with a recorded reason, which adds up to the 1,067,371 rows of the CSV.
- customers holds 5,923 registered customers and one guest account for the 3,455 invoices without a customer ID.
- Country belongs to the invoice, because 13 customers appear under two countries.

How to run

Use a disposable MySQL server: the schema and the backup both replace the `kodes_retail` database.

Option A, restore the backup (fastest):

```
mysql -u root -p < backup/kodes_retail_backup.sql
```

In phpMyAdmin (XAMPP), import `backup/kodes_retail_backup.sql.gz` from the Import tab of the server's home page.

Option B, rebuild everything from the raw CSV (Python 3 with pandas, MySQL 8.0 with mysql and mysqldump, about two minutes):

```
python3 -m pip install pandas==2.2.3
./run_all.sh                        # mysql user root, no password
MYSQL_PWD=yourpassword ./run_all.sh # with a password
```

Option C, step by step from the repository root:

```
python3 scripts/clean_data.py data/raw/online_retail_data.csv.gz
python3 scripts/build_tables.py data/clean/online_retail_clean.csv.gz
mysql -u root -p -e "SET GLOBAL local_infile = 1;"
mysql --local-infile=1 -u root -p < sql/schema.sql
mysql --default-character-set=utf8mb4 -u root -p kodes_retail < sql/advanced.sql
mysql --default-character-set=utf8mb4 -u root -p kodes_retail < sql/queries.sql
```

- `advanced.sql` runs before `queries.sql`, so the cancellation in query 2 also returns its goods to stock.
- `queries.sql` changes data on purpose (query 1 raises prices, query 2 cancels invoice 581587). Restore the backup before running it again.
- `schema.sql` reads the files in `data/clean/` by relative path, so run it from the repository root.

Tests

Every push to main rebuilds the database from the raw CSV on MySQL 8.0 and restores both backup files on MySQL 8.0, MariaDB 10.11 (current XAMPP) and MariaDB 10.4 (XAMPP 8.2.12). The three scripts in `tests/` also run by hand:

```
export MYSQL_PWD=yourpassword
bash tests/restore.sh mysql -u root    # restores both files and compares them with the build
bash tests/triggers.sh mysql -u root   # 27 checks on the triggers and constraints, rolled back
bash tests/queries.sh mysql -u root    # compares the five queries with docs/results/
```

Other files

- `scripts/profile_data.py`: counts the anomalies and tests the functional dependencies in the raw CSV
- `scripts/clean_data.py`: step 1, applies the cleaning rules and writes the clean CSV
- `scripts/build_tables.py`: step 2, checks the clean CSV and splits it into the six table files
- `scripts/normalization_samples.py`: builds the UNF, 1NF, 2NF and 3NF example tables of the documentation
- `scripts/draw_erd.py`: draws the ERD
- `data/raw/online_retail_data.csv.gz`: the CSV as provided, gzipped
- `data/clean/online_retail_clean.csv.gz`: the clean CSV, gzipped: the 8 raw columns plus `LineNo` and `IsGuest`
- `data/clean/*.csv`: one file per table, ready for import
- `data/clean/rejected_rows.csv.gz`: every removed row with the rule that removed it
- `data/clean/*.json`, `data/profile/profile_report.json`: the counts behind the documentation
- `docs/results/`: the output of every script and test
- `docs/screenshots/`: terminal screenshots of every step
- `run_all.sh`: rebuilds, tests and exports everything in order

Data source

The CSV is the public Online Retail II dataset: Chen, D. (2012). Online Retail II [Dataset]. UCI Machine Learning Repository. https://doi.org/10.24432/C5CG6D. It is licensed under CC BY 4.0. Our cleaned copies change the data as described in the documentation. Prices are in pounds sterling.
