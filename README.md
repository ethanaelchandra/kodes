KoDes Retail · Relational database overhaul

Database Technology (COMP6799001) · Assurance of Learning project · Group 2, LB02

Database course project. The single CSV export of KoDes Retail (1,067,371 transaction lines, December 2009 to December 2011) is profiled, cleaned, normalized to 3NF and rebuilt as a MySQL 8 database with constraints, five business queries, inventory triggers and a stored procedure.

Full documentation (case, anomalies and functional dependencies, UNF to 3NF step by step, ERD, data cleaning process, query results): https://app.notion.com/p/40687299610c8124acdafc7bbd130ab2

Deliverables

- `sql/schema.sql`: phase 2, every CREATE TABLE statement with primary and foreign keys, ON DELETE and ON UPDATE actions, NOT NULL, UNIQUE, CHECK and DEFAULT constraints, then the import of the cleaned CSV files (the full dataset, not a sample)
- `sql/queries.sql`: phase 3, the five business scenarios (price update, order cancellation, sales per country, VIP customers, Germany cross-selling), after refreshing the table statistics with `ANALYZE TABLE`
- `sql/advanced.sql`: phase 4, the inventory triggers and the stored procedure `GetCustomerInvoiceHistory`, with a self-cleaning test section
- `backup/kodes_retail_backup.sql`: full database backup exported to a .sql file (schema, all data, triggers, procedure), the clean state before `queries.sql`
- `backup/kodes_retail_backup.sql.gz`: the same backup gzipped, for upload limits such as phpMyAdmin's
- `docs/erd.svg`, `docs/erd.png`: crow's foot ERD

Supporting files

- `scripts/profile_data.py`: finds the anomalies and tests the functional dependencies in the raw CSV
- `scripts/clean_data.py`: step 1, the cleaning rules; turns the raw CSV into the clean CSV
- `scripts/build_tables.py`: step 2, checks the clean CSV (columns, blanks, keys, functional dependencies, quantity signs, prices) and splits it into the 3NF tables
- `scripts/normalization_samples.py`: the UNF, 1NF, 2NF and 3NF example tables used in the documentation
- `scripts/draw_erd.py`: draws the ERD
- `data/raw/online_retail_data.csv.gz`: the raw CSV as provided, gzipped
- `data/clean/online_retail_clean.csv.gz`: the clean CSV, gzipped: the raw CSV's 8 columns plus `LineNo` and `IsGuest`, 1,026,947 rows, every correction applied
- `data/clean/*.csv`: one cleaned CSV per table, ready for import
- `data/clean/rejected_rows.csv.gz`: every removed row with the rule that removed it
- `data/clean/cleaning_report.json`, `data/clean/tables_report.json`, `data/profile/profile_report.json`: the counts behind every number in the documentation
- `docs/results/*.txt`: the output of each script from the last full run
- `docs/screenshots/*.png`: terminal screenshots of every step running on MySQL 8.0.46 (see Proof of execution below)
- `run_all.sh`: rebuilds everything from the raw CSV in phase order

Final database. Legend: Rows = rows after import, PK = primary key

| Table | Rows | PK |
|---|---|---|
| countries | 43 | country_id |
| customers | 5,938 | customer_id |
| products | 4,753 | stock_code |
| inventory | 4,737 | stock_code |
| invoices | 48,235 | invoice_no |
| invoice_lines | 1,026,947 | invoice_no, line_no |

- 1,026,947 raw rows imported and 40,424 rejected with a recorded reason (= 1,067,371).
- customers holds 5,923 registered customers and 15 guest accounts (one per country) for sales without a customer ID.

How to run

Option A, restore the backup (fastest):

```
mysql -u root -p < backup/kodes_retail_backup.sql
```

Or from the gzipped copy: `gunzip -c backup/kodes_retail_backup.sql.gz | mysql -u root -p`. In phpMyAdmin: open Import and choose the `.sql` file, or the `.sql.gz` file if the `.sql` is over the upload limit.

Option B, rebuild everything from the raw CSV (Python 3 with pandas, MySQL 8.0.16 or newer):

```
pip install pandas
./run_all.sh                        # mysql user root, no password
MYSQL_PWD=yourpassword ./run_all.sh # with a password
```

Option C, step by step from the repository root (phase 4 before phase 3, so the cancellation in query 2 also returns its goods to stock):

```
python3 scripts/clean_data.py data/raw/online_retail_data.csv.gz
python3 scripts/build_tables.py data/clean/online_retail_clean.csv.gz
mysql -u root -p -e "SET GLOBAL local_infile = 1;"
mysql --local-infile=1 -u root -p < sql/schema.sql
mysql --default-character-set=utf8mb4 -u root -p kodes_retail < sql/advanced.sql
mysql --default-character-set=utf8mb4 -u root -p kodes_retail < sql/queries.sql
```

About the backup and the queries

- The backup is the clean database: taken after the import and `advanced.sql`, just before `queries.sql`. Restoring it and then running `queries.sql` gives the results in `docs/results/queries_output.txt` (only the `cancelled_at` timestamp of query 2 differs, because it records the moment of the run).
- `queries.sql` changes data on purpose (query 1 raises prices, query 2 cancels invoice 581587), so restore the backup again before a second run.
- `queries.sql` starts with `ANALYZE TABLE`. Right after a restore, MySQL's table statistics still count the tables as empty, and query 5 would pick a slow plan; with fresh statistics the whole script takes a few seconds.
- `schema.sql` reads the table files in `data/clean/` by relative path, so run it from the repository root with `--local-infile=1`.
- The test section of `advanced.sql` rolls itself back, so it can be run any number of times.

Proof of execution

On 21 December 2026 every step was run again from a fresh copy of this repository on MySQL 8.0.46, in phase order, and captured in the terminal. The screenshots are in `docs/screenshots/`:

- `01_clean_data_run.png`: `scripts/clean_data.py` on the raw CSV: 1,067,371 rows read, 1,026,947 kept and 40,424 rejected by rules R1 to R4, with rows and revenue reconciled
- `02_build_tables_run.png`: `scripts/build_tables.py`: every check passes and the table files hold the same revenue as the clean CSV
- `03_schema_import_run.png`: `source sql/schema.sql` in the mysql client: every LOAD DATA finishes with Skipped: 0 and Warnings: 0, and the row counts and revenue match
- `04_constraints_check.png`: the 27 constraints MySQL created (6 primary keys, 5 foreign keys, 2 unique and 14 check constraints) and the update and delete rule of each foreign key
- `05_query1_price_update.png` to `09_query5_cross_selling.png`: the five queries of `sql/queries.sql`, each with its row count and run time
- `10_triggers_and_procedure.png`: the four triggers and the procedure as installed, and `CALL GetCustomerInvoiceHistory(12346)`
- `11_trigger_stock_test.png`: the stock test of `sql/advanced.sql`: a sale, a return, a correction and a cancellation, then the rollback
- `12_rules_reject_bad_data.png`: the guard rails rejecting an oversell, a wrong quantity sign, a zero quantity, a negative correction, the delete of an invoice that has lines and an unknown customer
- `13_backup_restore.png`: `backup/kodes_retail_backup.sql` restored into an empty server, with the same row counts, revenue, triggers and procedure

Tested on MySQL 8.0.46 and MariaDB 10.11: every script runs on both with the same results, and the backup restores on both. `run_all.sh` removes the definer and the two MySQL-only parts that mysqldump writes (`regexp_like` and the encryption option), which is what makes the backup restore on MariaDB. Every feature used exists from MariaDB 10.2, so XAMPP's MariaDB 10.4 should run it as well.
