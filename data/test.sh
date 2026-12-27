#!/bin/sh
set -eu
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
export HOME="$work"
db="$work/stock records.sqlite"
sqlite3 -init /dev/null -bail "$db" \
  "CREATE TABLE stock(id TEXT PRIMARY KEY, units INTEGER); INSERT INTO stock VALUES ('001', 3), ('002', 4);"
before=$(cksum "$db")
test "$(sqlite3 -init /dev/null -bail -readonly -json "$db" 'SELECT sum(units) AS total FROM stock;')" = '[{"total":7}]'
if sqlite3 -init /dev/null -bail -readonly "$db" 'DELETE FROM stock;' >out 2>err; then
  echo 'Unexpected SQLite write' >&2
  exit 1
fi
grep -qi readonly err
test "$before" = "$(cksum "$db")"
if sqlite3 -init /dev/null -bail -readonly absent.db 'SELECT 1;' >out 2>err; then
  echo 'Expected a failure on missing input' >&2
  exit 1
fi
test ! -e absent.db
printf 'id,units\n001,3\n002,4\n' >'stock data.csv'
duckdb -no-init :memory: "COPY (SELECT * FROM read_csv('stock data.csv', types={'id':'VARCHAR'})) TO 'stock.parquet';"
test "$(duckdb -no-init -json :memory: "SELECT id FROM read_parquet('stock.parquet') ORDER BY units LIMIT 1;")" = '[{"id":"001"}]'
duckdb -no-init stock.duckdb 'CREATE TABLE stock AS SELECT 7 AS total;'
test "$(duckdb -no-init -readonly -json -cmd .safe_mode stock.duckdb 'SELECT * FROM stock;')" = '[{"total":7}]'
if duckdb -no-init -readonly -json -cmd .safe_mode stock.duckdb \
  "SELECT * FROM read_csv('stock data.csv');" >out 2>err; then
  echo 'Safe mode permitted an external file read' >&2
  exit 1
fi
grep -Eqi 'permission|disabled' err
echo 'SQLite read-only checks and DuckDB CSV, Parquet and database queries passed'
