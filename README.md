# db

Add `db` and the driver packages the app needs. The
[SQLite example](https://github.com/hilen/hilen/tree/main/examples/libraries/sqlite) shows the project layout.
When using both drivers, select each explicitly with `sqlite.open_database`
or `postgres.open_database`. See the [two-driver test](https://github.com/hilen/sqlite/blob/main/tests/persistence/both.hl).

## Connections and queries

`open_database` takes a SQLite path or a PostgreSQL connection string.
`open_pool` also takes a connection limit and a wait timeout in milliseconds.
Call `acquire` for a connection. Dropping it returns it to the pool.
Use the same connection for `begin`, all statements and `commit` or `rollback`.

Prefer `query_async` for applications. Await its result and propagate errors
with `?`. Use `query` for synchronous calls. Both take a literal statement
and a list of bound values. Write `$1`, `$2` and so on in the statement.
Use `db.bind` for each value. Null, empty text and empty bytes are distinct.

Read columns by name with `get` or use `mapped` and `mapped_async` to read rows
into structs. Use `first<T>` or `first_async<T>` to read the first row as
`T?`. An empty result gives `None`. Use `ORDER BY` when the choice of row
matters. Column names must match the fields. The compiler checks field names
and types in [builder queries](https://github.com/hilen/sqlite/blob/main/tests/database/builder.hl).
Raw queries check returned values when decoding rows.

A weak callback on a heap owner can return `Result<T?>` from `first<T>`.
While the owner is alive, an empty query gives `Ok(None)`. After the
owner expires, the callback skips the query and returns
`Err("the owner of the closure is gone")`. See [heap ownership](https://github.com/hilen/hilen/blob/main/docs/ownership.md#heaps).

## Migrations and tests

Use `db.transaction` for work that returns a value and `db.transaction_unit`
for work that returns `Result` without a value. Both commit successful work
and roll back on error.

Use `db.migrate` to apply a schema change. It takes a connection, an integer
version and a function.
It records the version and runs the function in one transaction.
It skips recorded versions and rolls back on error.

Use `db.migrate_folder` for SQL files on PostgreSQL or SQLite. Pass a
connection, files sorted by name and a history table name. For embedded
migrations, import `std.file` and pass `embed_folder("migrations")` as the
second argument. The function checks every embedded file for valid UTF-8
before applying any migrations. An encoding error names the file.

You can also pass a list of `db.MigrationFile` values with the filename and
exact file text. Use `db.MigrationFile.from_path` to read a file when its
turn comes. Give an empty list an explicit type, such as `[db.MigrationFile]`.
The function skips non-SQL files and `.down.sql` files. Each new file can contain several
statements. The file and its history entry run in one transaction. Leave
transaction control to the function. A changed file or a failed SQLx entry
returns an error.

Pass `_hl_migrations` for the history keyed by filename with a SHA-256 digest.
Other table names select SQLx history, which uses the numeric filename
prefix as the version and stores the SHA-384 checksum as bytes. For a database
managed by `hl db migrate`, pass the history table the command uses. An
optional fourth argument receives the filename after a new migration commits.
Pass `Some(true)` as the fifth argument for SQLx columns when the command
uses the explicit option `--history _hl_migrations`.

## Driver tests

The server tools are needed for tests against a local PostgreSQL instance.
Set `PG_PREFIX` to its installation prefix if it differs from `target/pg`.
`make test-database-packages` exercises the compiled packages, including
persistence across processes and both drivers in the same app.
