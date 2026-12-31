verify() {
  local dump=backup/kodes_retail_backup.sql
  local version
  version=$("$@" -BN -e 'SELECT VERSION()')
  echo "$version"
  gzip -dc "$dump.gz" | cmp "$dump" -
  for file in "$dump" "$dump.gz"; do
    "$@" -e 'DROP DATABASE IF EXISTS kodes_retail'
    if [[ $file == *.gz ]]; then gzip -dc "$file"; else cat "$file"; fi | "$@"
    "$@" -BN kodes_retail < tests/snapshot.sql > /tmp/recovered
    diff -u docs/results/baseline.txt /tmp/recovered
    if [[ $version != *MariaDB* ]]; then
      "$@" -BN kodes_retail -e "CHECKSUM TABLE countries,customers,products,inventory,invoices,invoice_lines" > /tmp/checksums
      diff -u docs/results/checksums.txt /tmp/checksums
    fi
    echo "$version $file matches baseline" | tee -a docs/results/recovery.txt
  done
}
