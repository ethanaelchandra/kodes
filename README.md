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
- `data/clean/cleaning_report.json`, `data/clean/tables_report.json`, `data/profile/profile_report.json`: profiling, cleaning and import totals
- `docs/results/*.txt`: the output of each script from the submission build
- `docs/history/dec21/`: historical screenshots from the customer-country design. Use the current logs for grading.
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

Country belongs to invoices. The cleaning stage checks each invoice for one country and preserves differences between invoices for the same customer. The six CSV files and all three SQL scripts use this model.

How to run

Use an isolated MySQL instance. The schema drops and recreates kodes_retail. Restore only into an empty instance. The build enables local_infile globally, regenerates the tracked outputs and runs the price update and cancellation after taking a clean backup.

Option A, restore the backup (fastest):

```
mysql -u root -p < backup/kodes_retail_backup.sql
```

Or from the gzipped copy: `gunzip -c backup/kodes_retail_backup.sql.gz | mysql -u root -p`. 

Option B, rebuild everything from the raw CSV (Python 3 with pandas, MySQL 8.0 with mysql and mysqldump):

```
python3 -m pip install pandas==2.2.3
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

- The backup is the clean database: taken after the import and `advanced.sql`, just before `queries.sql`. Restoring it and then running `queries.sql` gives the results in `docs/results/queries_output.txt` (query 2 records a new cancellation timestamp on each run).
- `queries.sql` changes data on purpose (query 1 raises prices, query 2 cancels invoice 581587), so restore the backup again before a second run.
- `queries.sql` refreshes table statistics before running the business queries.
- `schema.sql` reads the table files in `data/clean/` by relative path, so run it from the repository root with `--local-infile=1`.
- The demonstration in `advanced.sql` rolls back. Run `bash tests/return_edits.sh -u root` on the clean database before the business queries.

Execution evidence · 31 December 2026

The [full build](https://github.com/ethanaelchandra/kodes/actions/runs/52901545406) rebuilt the database from the raw CSV on MySQL 8.0.46. The [fresh checkout](https://github.com/ethanaelchandra/kodes/actions/runs/52901942866) tested the committed files without modifying the SQL or input data.

- Both backup files restored independently on MySQL 8.0.46 and MariaDB 10.11.20. The decompressed SQL matched the plain file byte for byte. From the repository root, run `sha256sum -c backup/SHA256SUMS` to check the files.
- The recovery test compares six row counts, revenue, trigger count, invoice 524978's country and the complete procedure result for customer 12346. MySQL also compares all six table checksums. See [baseline](docs/results/baseline.txt), [checksums](docs/results/checksums.txt) and [restore results](docs/results/recovery.txt).
- The MariaDB test also imported the CSVs through schema.sql, ran advanced.sql, checked return edits and ran queries.sql. Both engines reported 786 German sales and 411,904.37 net revenue. XAMPP and MariaDB 10.4 were not tested.
- The [visual excerpts](docs/evidence/) reproduce selected lines from the [execution logs](docs/results/). Long lines wrap. The Notion figures document the earlier 30 December run.
- To repeat the download checks, run the verify submission workflow manually in GitHub Actions. It uses disposable databases. Do not source the restore test against a live database, as it drops kodes_retail before each restore.
