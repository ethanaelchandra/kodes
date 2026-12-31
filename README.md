# KoDes Retail · Sales and inventory database

Database Technology (COMP6799001) · Assurance of Learning project · Group 2, LB02

Invoice 492581 lists product `85123A` twice. The customer bought 12 units at £2.95 each and 32 at £2.55 each. The two entries add up to £117.00. To preserve both prices, we assigned each line a number within its invoice and kept the price paid on that line. A separate catalogue price can change without affecting old invoices.

[Read the project report](https://app.notion.com/p/40687299610c8124acdafc7bbd130ab2) · [View the ERD](docs/erd.svg) · [Browse the screenshots](docs/screenshots/) · [Check the test runs](https://github.com/ethanaelchandra/kodes/actions/workflows/verify.yml)

## Project files

| Phase | Deliverable | Contents |
| --- | --- | --- |
| 1. Analysis and design | [Normalization examples](docs/normalization_samples.md) and [ERD](docs/erd.png) | Three invoices from UNF to 3NF and the final six tables |
| 2. Implementation | [schema.sql](sql/schema.sql) | Tables, constraints, indexes and full CSV import |
| 3. Transactions and queries | [queries.sql](sql/queries.sql) | Price update, cancellation, country revenue, customer spending and products for Germany |
| 4. Automation | [advanced.sql](sql/advanced.sql) | Four inventory triggers, customer history procedure and tests that roll back |

The [SQL backup](backup/kodes_retail_backup.sql) and its [gzip copy](backup/kodes_retail_backup.sql.gz) contain the imported data, triggers and procedure. Both capture the database before the price update and cancellation.

## Run the project

Use an isolated server and run commands from the repository root. The schema, full rebuild and restore test drop and recreate `kodes_retail`. Import the backup into an empty instance to avoid conflicts with existing objects. The rebuild also enables `local_infile` globally and replaces generated files in the working copy.

### Restore the supplied database

Choose one format. On Linux, you can check both downloaded files first with `sha256sum -c backup/SHA256SUMS`.

```sh
mysql -u root -p < backup/kodes_retail_backup.sql
```

For the compressed copy, run `gzip -dc backup/kodes_retail_backup.sql.gz | mysql -u root -p`. The gzip file is also available for clients with an upload limit.

A restored database is ready for the five queries.

```sh
mysql --default-character-set=utf8mb4 -u root -p kodes_retail < sql/queries.sql
```

Query 1 raises eligible prices by 8%. Query 2 cancels invoice `581587`. Start with a clean restore before repeating them. The cancellation time records when the script ran.

### Rebuild from the raw CSV

The automated build uses Bash, Python 3 with pandas, MySQL 8.0 with the `mysql` and `mysqldump` clients, and standard Linux utilities including `gzip` and `sha256sum`. The ERD generator writes SVG and can also render PNG when Playwright and Chromium are available.

```sh
python3 -m pip install pandas==2.2.3
./run_all.sh
```

[run_all.sh](run_all.sh) uses the local root account by default. Set `MYSQL_ARGS` to pass different client options. The build profiles the source, prepares the six files and imports them before installing the triggers. This keeps historical sales from reducing the estimated opening stock a second time. It then tests the database, exports and restores both backups, and runs the business queries last.

<details>
<summary>Run the import and queries one step at a time</summary>

This sequence assumes pandas is installed. It leaves the database in the post-query state and skips the backup and restore tests.

```sh
python3 scripts/clean_data.py data/raw/online_retail_data.csv.gz
python3 scripts/build_tables.py data/clean/online_retail_clean.csv.gz
mysql -u root -p -e "SET GLOBAL local_infile = 1;"
mysql --local-infile=1 -u root -p < sql/schema.sql
mysql --default-character-set=utf8mb4 -u root -p kodes_retail < sql/advanced.sql
mysql --default-character-set=utf8mb4 -u root -p kodes_retail < sql/queries.sql
```

</details>

## What the import preserves

The [source CSV](data/raw/online_retail_data.csv.gz) contains 1,067,371 lines from 1 December 2009 to 9 December 2011. The [clean file](data/clean/online_retail_clean.csv.gz) retains 1,026,947 lines. The [rejection log](data/clean/rejected_rows.csv.gz) records a reason for each of the other 40,424. Before the cancellation, the clean CSV and database both total £19,224,458.348 at source precision.

| Table | Rows | Key |
| --- | ---: | --- |
| countries | 43 | `country_id` |
| customers | 5,924 | `customer_id` |
| products | 4,753 | `stock_code` |
| inventory | 4,737 | `stock_code` |
| invoices | 48,235 | `invoice_no` |
| invoice_lines | 1,026,947 | `invoice_no`, `line_no` |

The country belongs to the invoice. Customer 12652, for example, has both French and German transactions. Keeping the country on each invoice preserves the £97.05 German sale. A single guest record covers 3,455 invoices without a customer ID. These invoices contribute to revenue, while the spending comparison covers the 5,923 registered customers.

Two assumptions affect interpretation. The cleaning script keeps the first occurrence of each exact duplicate, although the export cannot distinguish all repeated purchases from repeated entries. The starting stock is an estimate based on monthly net sales. A physical count is necessary before using these balances for purchasing.

## Verification

The [verification workflow](.github/workflows/verify.yml) checks both backup formats, the inventory rules and the five queries on MySQL 8.0 and MariaDB 10.11 and 10.4. It rebuilds the project from the raw CSV on MySQL and tests a separate CSV import on both MariaDB versions. The MariaDB jobs use server containers with a 1 MB packet limit. They do not exercise the XAMPP or phpMyAdmin interface.

The [recorded results](docs/results/) include the [clean baseline](docs/results/baseline.txt), [27 trigger and constraint checks](docs/results/trigger_tests.txt) and [query output](docs/results/queries_output.txt). To repeat the checks on a disposable server with a configured MySQL client, run the scripts in this order.

```sh
bash tests/restore.sh mysql -u root
bash tests/triggers.sh mysql -u root
bash tests/queries.sh mysql -u root
```

<details>
<summary>Trace a result back to the source files</summary>

- [profile_data.py](scripts/profile_data.py) checks the raw file for anomalies and functional dependencies. See the [source profile](data/profile/profile_report.json).
- [clean_data.py](scripts/clean_data.py) applies the removal and correction rules. See the [cleaning report](data/clean/cleaning_report.json).
- [build_tables.py](scripts/build_tables.py) validates the cleaned rows and writes [one CSV per table](data/clean/). The [table report](data/clean/tables_report.json) reconciles revenue.
- [normalization_samples.py](scripts/normalization_samples.py) produces the worked examples. [draw_erd.py](scripts/draw_erd.py) reads the schema to draw the ERD.

</details>

## Data source

Chen, D. (2012). [Online Retail II](https://doi.org/10.24432/C5CG6D) [Dataset]. UCI Machine Learning Repository. The source is licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Phase 2 of the report documents the cleaning and restructuring of the supplied export.
