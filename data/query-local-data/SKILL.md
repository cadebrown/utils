---
name: query-local-data
description: Select a database CLI and inspect SQLite, DuckDB, PostgreSQL, SurrealDB, CSV, JSONL or Parquet data. Use for schema checks, bounded queries, joins and exports. Leave database deployment and migrations to the project workflow.
---

# Query a specific source

Identify the intended file or service, schema, permitted scope and desired output. Check the chosen executable and version. If missing, name the dependency and stop that route. Do not start a server, auto-install a component or infer a target from shell defaults. Review SQL from external sources before running it. Read-only database flags do not sandbox the CLI.

- **SQLite** for an existing application file. Set `db` to its absolute path. Use `sqlite3 -init /dev/null -bail -readonly -json "$db" "SELECT name, type FROM sqlite_schema WHERE type IN ('table','view') ORDER BY name LIMIT 50;"`. Use a consistent online backup when a snapshot is needed. Copying a live main file can miss WAL contents.
- **DuckDB** for columnar scans, joins and summaries. For an existing database use `duckdb -no-init -readonly -json -cmd .safe_mode "$db" 'SHOW TABLES;'`. For local files use an in-memory database with external access only for the intended reads. Check inferred types, leading zeroes, dates and nulls before aggregating. Use an explicit file list when a glob might mix revisions.
- **PostgreSQL** for an existing relational service. Confirm the service mapping and use a read-only role. With a previously configured service name, run the query below. For large tables inspect the plan before scanning. `EXPLAIN ANALYZE` executes the query.
- **SurrealDB** for SurrealQL records and graph relations. Verify the namespace, database and endpoint. For scratch work use the embedded memory example below. A launcher may be present without its database component. Check the actual binary before relying on the example.
- **Miller** (`mlr`) or **xan** for streaming filters and projections. Use VisiData for interactive exploration and `valkey-cli` only for an explicitly selected compatible service. Avoid dumping keys or values by default.

```sh
duckdb -no-init -json :memory: "SELECT count(*) AS rows_seen FROM read_parquet('events.parquet');"

psql -X -w -v ON_ERROR_STOP=1 "service=$service" <<'SQL'
BEGIN READ ONLY;
SET LOCAL statement_timeout = '10s';
SELECT current_database(), current_schema(), current_user;
ROLLBACK;
SQL

# Standalone SurrealDB 3.x. For the component-based launcher use surreal db sql.
printf '%s\n' 'RETURN 6 * 7;' | surreal sql --endpoint memory --namespace demo --database scratch --json
```

Use credentials from the approved client mechanism. Keep them out of command arguments and reports. Return the query, engine version, filters and row count. Check duplicates, unmatched join keys and nulls against the intended grain. Write exports to a new path and re-read the result. For a pure inspection request leave no export.
