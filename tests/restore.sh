#!/usr/bin/env bash
# Restores both backup files and compares each result with the build: row counts, net revenue,
# stock, triggers and one procedure call (docs/results/baseline.txt), and on MySQL also the six
# table checksums (docs/results/checksums.txt).
# It drops kodes_retail first, so use a disposable server. Pass the client command, for example:
#   MYSQL_PWD=secret bash tests/restore.sh mysql -u root
set -euo pipefail
cd "$(dirname "$0")/.."

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
version=$("$@" -BN -e 'SELECT VERSION()')

for file in backup/kodes_retail_backup.sql backup/kodes_retail_backup.sql.gz; do
    "$@" -e 'DROP DATABASE IF EXISTS kodes_retail'
    if [[ $file == *.gz ]]; then gzip -dc "$file"; else cat "$file"; fi | "$@"

    "$@" -BN kodes_retail < tests/snapshot.sql > "$tmp/snapshot"
    diff -u docs/results/baseline.txt "$tmp/snapshot"
    if [[ $version != *MariaDB* ]]; then
        "$@" -BN kodes_retail -e 'CHECKSUM TABLE countries, customers, products, inventory, invoices, invoice_lines' > "$tmp/checksums"
        diff -u docs/results/checksums.txt "$tmp/checksums"
    fi
    echo "$version: $file restored, matches the build"
done
