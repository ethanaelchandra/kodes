#!/usr/bin/env bash
# Rebuild the whole KoDes project from the raw CSV:
#   profile -> clean (clean CSV) -> build tables -> schema and import (phase 2)
#   -> triggers + procedure (phase 4) -> backup, restored and compared -> queries (phase 3)
#
# Phase 4 is installed before the phase 3 queries run, so the cancellation in query 2 also puts
# its goods back in stock. The backup is taken just before the queries, so a restored copy is the
# clean database and queries.sql gives the results in docs/results/queries_output.txt on it.
#
# Drops and recreates kodes_retail, so use a disposable server. Run from anywhere; needs python3
# with pandas, and the mysql + mysqldump clients.
#   ./run_all.sh                                    # mysql user root, no password
#   MYSQL_ARGS="-u root -h 127.0.0.1" ./run_all.sh  # other connection options
#   MYSQL_PWD=secret ./run_all.sh                   # password via environment
set -euo pipefail
cd "$(dirname "$0")"

RAW=data/raw/online_retail_data.csv.gz
ARGS=${MYSQL_ARGS:-"-u root"}
MYSQL="mysql --default-character-set=utf8mb4 $ARGS"
RESULTS=docs/results
BACKUP=backup/kodes_retail_backup.sql
mkdir -p "$RESULTS" backup

echo "1/7 profiling the raw CSV"
python3 scripts/profile_data.py "$RAW" > /dev/null

echo "2/7 cleaning it (clean CSV) and splitting the clean CSV into the 3NF tables"
python3 scripts/clean_data.py "$RAW" > "$RESULTS/cleaning_output.txt"
python3 scripts/build_tables.py data/clean/online_retail_clean.csv.gz > "$RESULTS/build_tables_output.txt"
python3 scripts/normalization_samples.py "$RAW" > /dev/null
python3 scripts/draw_erd.py > /dev/null   # docs/erd.svg (+ erd.png if Playwright is installed)

echo "3/7 creating the schema and importing the full dataset (schema.sql)"
$MYSQL -e "SET GLOBAL local_infile = 1;"
$MYSQL --local-infile=1 -t < sql/schema.sql > "$RESULTS/schema_output.txt"

echo "4/7 installing and testing the triggers and the stored procedure (advanced.sql)"
$MYSQL -t kodes_retail < sql/advanced.sql > "$RESULTS/advanced_output.txt"
bash tests/triggers.sh $MYSQL > "$RESULTS/trigger_tests.txt"
$MYSQL -BN kodes_retail < tests/snapshot.sql > "$RESULTS/baseline.txt"
$MYSQL -BN kodes_retail -e "CHECKSUM TABLE countries, customers, products, inventory, invoices, invoice_lines" > "$RESULTS/checksums.txt"

echo "5/7 writing the backup ($BACKUP and .gz)"
# mysqldump output is made portable:
# - Definer clauses are removed, so it restores under any MySQL account
# - The MySQL-8-only 'default encryption' clause is removed, and
# - MySQL 8 writes the phone check as regexp_like(), which MariaDB (XAMPP) lacks,
#   so it is turned back into the REGEXP operator that both understand
mysqldump $ARGS --default-character-set=utf8mb4 --single-transaction \
          --no-tablespaces --routines --triggers --databases kodes_retail \
  | sed -E -e 's/DEFINER=`[^`]+`@`[^`]+`//g' \
           -e "s#/\\*!80016 DEFAULT ENCRYPTION='N' \\*/##" \
           -e "s/regexp_like\\(\`phone\`,(_utf8mb4'[^']*')\\)/(\`phone\` regexp \\1)/" \
  > "$BACKUP"
gzip -9 -n -c "$BACKUP" > "$BACKUP.gz"
sha256sum "$BACKUP" "$BACKUP.gz" > backup/SHA256SUMS

echo "6/7 restoring both backup files and comparing them with the build"
bash tests/restore.sh $MYSQL > "$RESULTS/restore_tests.txt"

echo "7/7 running the phase 3 queries (queries.sql)"
$MYSQL -t kodes_retail < sql/queries.sql > "$RESULTS/queries_output.txt"

echo "done. outputs are in $RESULTS/ and backup/"
