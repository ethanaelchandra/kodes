#!/usr/bin/env bash
# Checks the triggers and constraints on a clean build or a restored backup, before queries.sql.
# Everything runs in transactions that are rolled back. Pass the client command, for example:
#   MYSQL_PWD=secret bash tests/triggers.sh mysql -u root
set -euo pipefail
cd "$(dirname "$0")/.."

result=$("$@" -BN kodes_retail < tests/triggers.sql)

# MariaDB cannot catch this error inside a procedure, so it runs as a plain statement
undo="START TRANSACTION;
      UPDATE invoices SET status = 'Cancelled', cancelled_at = NOW() WHERE invoice_no = 'C541433';
      ROLLBACK;"
error=$("$@" kodes_retail -e "$undo" 2>&1 || true)
if [[ $error == *chk_inventory_qty* ]]; then state=ok; else state=FAILED; fi
result+=$'\n'"$state"$'\t'"a return cannot be undone when the goods are gone"

echo "$result"
if grep -q FAILED <<< "$result"; then exit 1; fi
echo "$(grep -c '^ok' <<< "$result") checks passed"
