# Query data without running a service

`import ./data { inherit pkgs; }` selects binaries and the [query-local-data skill](query-local-data/SKILL.md). No cluster, database, startup task, connection profile or credentials are configured. The PostgreSQL and Valkey packages include server executables. They stay idle until explicitly used.

Start with the format and the job. SQLite suits local indexed lookups, DuckDB suits analytical scans over Parquet or CSV, and PostgreSQL suits an existing shared service. Use `sqlite-utils` for local transformations, `litecli` or `pgcli` for interactive work, `pg_format` for PostgreSQL formatting and `usql` for mixed backends. Use Miller or xan for stream processing and VisiData for a terminal grid. A client command may retain interactive history. Keep sensitive values out of queries and shell arguments.

For SurrealDB, select `withSurrealDB = true;` and explicitly permit `surrealdb` under the consumer's Nixpkgs unfree policy after reviewing its Business Source License. The standalone 3.x executable uses `surreal sql`. The newer [launcher and database component](https://surrealdb.com/docs/reference/cli/db/commands/sql) use `surreal db sql`. A launcher version alone cannot confirm the database component is present. The embedded `memory` endpoint in the skill lasts one process, requires no listener and has no durable state. A separate database or storage migration requires its own backup and recovery plan.

## Check the workflow without Nix

Run `sh data/test.sh` from the checkout root with SQLite and DuckDB on PATH. With only SQLite installed, `uv run --with 'duckdb-cli==1.5.5' sh data/test.sh` can fetch the DuckDB CLI into an isolated environment. The test uses a temporary home and synthetic input. It verifies SQLite rejects writes and missing inputs, preserves a leading-zero identifier through CSV and Parquet, and requires DuckDB safe mode to deny an external file read.

Use [the SQLite shell](https://www.sqlite.org/cli.html) for an application database. For [DuckDB](https://duckdb.org/docs/stable/clients/cli/overview), the skill enables [safe mode](https://duckdb.org/docs/current/clients/cli/safe_mode) with `-cmd .safe_mode` after startup. This also works with the 1.5.5 CLI where `-safe` can lock configuration before extension directories are set. For [psql](https://www.postgresql.org/docs/current/app-psql.html) the example verifies the identity of an already selected service in a bounded read-only transaction. The local test never connects to that service.
