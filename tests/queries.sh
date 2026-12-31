#!/usr/bin/env bash
# Runs sql/queries.sql on a restored backup and compares the output with
# docs/results/queries_output.txt, except for the time of the cancellation in query 2.
# It changes data on purpose, so run it last. Pass the client command, for example:
#   MYSQL_PWD=secret bash tests/queries.sh mysql -u root
set -euo pipefail
cd "$(dirname "$0")/.."

mask() { sed -E 's/\| 20[2-9][0-9]-[0-9]{2}-[0-9]{2} [0-9:]{8} \|/| time of the run      |/'; }
diff <(mask < docs/results/queries_output.txt) <("$@" --default-character-set=utf8mb4 -t kodes_retail < sql/queries.sql | mask)
echo "queries.sql gives the documented results"
