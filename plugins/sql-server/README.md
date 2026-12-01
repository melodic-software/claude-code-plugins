# sql-server

Read-only access to SQL Server-family databases (a local SQL Server container, Azure SQL Database)
for agents. The design is [ADR 0086](../../docs/adr/0086-bound-the-sql-server-read-tier-by-a-read-only-principal-and-fixed-registrations.md).

This release ships the versioned config schema, its loader, the single-statement reject list, the
stdio MCP server with its five tools, the executor that runs each call on SQL Server through
`tedious`, and the `setup` skill that checks a config and registers its environments. A
registration is read-only unless it opts in to [writes](#writes), which a person approves on
every call. The plugin is off by default.

## Install

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install sql-server@melodic-software
```

## Setup

1. Create a read-only principal on the server (for Azure SQL Database, see
   [reference/azure-sql-database.md](reference/azure-sql-database.md), which also covers a free
   database for a trial).
2. Write a config file outside your project directory (see [Config](#config)).
3. Run `/sql-server:setup check --config <path>`, then `/sql-server:setup apply --config <path>`.
   `apply` installs the server into the plugin's data directory, which keeps its path across
   plugin updates, and prints one `claude mcp add` command per environment, which it runs once you
   confirm. The command names each credential by reference, `--env 'NAME=${NAME}'`, never by
   value, and `apply` reads each registration back to confirm it. Project scope is refused, because
   the agent can edit the repository.

The check is a script you can run on its own. From a checkout of this repository:

```bash
node plugins/sql-server/skills/setup/scripts/check-setup.mjs --config <path> [--environment <name>] [--data-dir <dir>]
```

It prints one PASS, FAIL or INFO row for Node.js, the config, each environment, each credential
variable (set or not, never its value) and, with `--data-dir`, the installed server copy, then each
environment's `claude mcp add` command. It exits 1 when a row fails, as it does for a config with a
literal password, and writes nothing.

## The server

One process serves one registration over stdio:

```bash
node plugins/sql-server/src/launch.mjs --config <path> --environment <name> [--write]
```

`--environment` picks one environment from the config: one server and its database allow-list.
Every registration exposes the same five tools, whether or not it passes `--write`, and
`tools/list` returns the same list every time. The `tools` capability declares `listChanged`
false.

| Tool | Arguments | Returns |
|---|---|---|
| `query` | `sql` (one `SELECT`, optionally led by `WITH`), `database` | The rows |
| `list_objects` | `database`, `schema` | Schemas, tables and views |
| `describe_object` | `name`, `schema`, `database` | Columns, keys and indexes |
| `preview_write` | `name`, `schema`, `database` | The triggers on a table, the foreign keys that cascade from it, and the triggers on each table a cascade reaches |
| `write` | `sql` (one `INSERT`, `UPDATE`, `DELETE` or `MERGE`, optionally led by `WITH`), `expectedRows`, `database` | The committed row count; refused without `--write` |

`database` is optional and defaults to the first database in the allow-list. A name outside the
list is refused before any connection opens. No argument names a server or an environment, so
reaching another environment takes another registration. A refusal, whether it comes from the
allow-list, an unknown argument or the reject list, comes back as a tool error (`isError: true`)
with the reason.

The server answers the stateless 2026-07-28 MCP protocol (`server/discover` and per-request
`_meta`) and the `initialize`-based 2025-11-25 protocol.

## Writes

The write tier is off by default. A registration opts in with `--write`, and its environment must
hold a `write` block naming a write principal: a second login or Entra identity, separate from
the read principal in `auth` (see [Config](#config)). The read tools keep connecting as the read
principal. Without `--write`, `write` refuses every call before it connects. The setup skill's
registration commands leave `--write` out, so add it yourself to a registration you want to write
through. They also forward only the read principal's credential variables. For a `sql-login`
write principal, add one `--env 'NAME=${NAME}'` entry for each variable its `write.auth` names,
such as `--env 'SQL_WRITER_USER=${SQL_WRITER_USER}' --env 'SQL_WRITER_PASSWORD=${SQL_WRITER_PASSWORD}'`,
or the first approved `write` fails because the variable is not set. An `entra-default` write
identity needs no extra `--env` entry: its `clientId` comes from the config.

- **Approval on every call.** `write` carries `_meta["anthropic/requiresUserInteraction"]: true`,
  so Claude Code shows its permission prompt on every call in every permission mode, and no allow
  rule skips it. In `dontAsk` mode Claude Code denies the call, and a `--permission-prompt-tool`
  cannot approve it. The other four tools stay unflagged.
- **One guarded batch.** The server runs `BEGIN TRANSACTION`, the statement, a comparison of
  `@@ROWCOUNT` with `expectedRows`, and `COMMIT` or `ROLLBACK` as one batch, after the same
  per-call guards as a read and before the same `@@TRANCOUNT` check. A different count rolls back
  and returns a tool error naming both counts. No transaction stays open while the prompt waits.
- **The write reject list.** It accepts one `INSERT`, `UPDATE`, `DELETE` or `MERGE`, optionally
  led by `WITH`, and refuses every other statement kind, a second statement (a `SELECT` after
  `INSERT ... VALUES` included), transaction control, `SELECT ... INTO`, `OUTPUT`, `OPENROWSET`,
  `OPENQUERY` and `OPENDATASOURCE`. Like the read list it is a heuristic; the write principal's
  grants bound what a write can change. `expectedRows` is at most 2147483647, the largest
  `@@ROWCOUNT`.
- **An outcome the server cannot know.** When the request timeout cancels a write, or a trigger
  returns more rows than `rowCap`, the tool error says whether the write committed is not known.
  Read the table before trying again.
- **Preview first.** The row-count check reads `@@ROWCOUNT`, which per #5940's Evidence counts
  only the target table's rows, not the rows a trigger or a cascading foreign key changes. Call
  `preview_write` on the target table before `write`. It runs
  as the read principal and lists only what that principal can see, so a trigger or foreign key on
  a table it cannot see is missing from the preview.

## What keeps a registration read-only

The read-only database principal you create is the guarantee. A registration on a login that can
write is not read-only, whatever the reject list does. A **guarantee** holds whatever SQL the agent
sends; a **heuristic** holds only until the agent's SQL undoes or evades it.

| Control | Label | In this release |
|---|---|---|
| Read-only principal (a login or Entra identity with read grants only) | guarantee | You create it |
| Request timeout | guarantee | `src/kernel/session/session.mjs` |
| Streaming row cap with prompt cancel | guarantee | `src/kernel/session/session.mjs` |
| Transaction check after each call (`@@TRANCOUNT` above 0 discards the connection) | guarantee | `src/kernel/session/session.mjs` |
| Rollback guard before each call (`IF @@TRANCOUNT > 0 ROLLBACK`) | guarantee | `src/kernel/session/session.mjs` |
| Discard the connection after a timeout, cancel or error | guarantee | `src/kernel/session/session.mjs` |
| `SET XACT_ABORT ON` per call | heuristic | `src/kernel/session/session.mjs` |
| Pinned isolation (`READ COMMITTED`) per call | heuristic | `src/kernel/session/session.mjs` |
| `SET LOCK_TIMEOUT` per call | heuristic | `src/kernel/session/session.mjs` |
| Single-statement reject list | heuristic | `src/features/read/statement.mjs` |

### The executor

Each call takes a connection from the plugin's own pool and runs, in order:

1. One batch: `IF @@TRANCOUNT > 0 ROLLBACK`, `SET IMPLICIT_TRANSACTIONS OFF`, `SET XACT_ABORT ON`,
   `SET TRANSACTION ISOLATION LEVEL READ COMMITTED` and `SET LOCK_TIMEOUT <lockTimeoutMs>`. It runs
   as a plain batch, because SQL Server restores a `SET` made inside `sp_executesql` when that
   batch returns.
2. The statement, in autocommit: no transaction is opened around it.
3. `SELECT @@TRANCOUNT`. Above 0, the connection is closed, never reused.

A timer of `requestTimeoutMs` starts once the call has a connection, covers the batch, the
statement and the check, and cancels the running request when it fires.
The row cap counts rows as they stream: the first row past `rowCap` cancels the request, and the
call returns the rows it kept with `truncated: true`. After a timeout, a cancel, an error or a
truncated result, the connection is closed. The defaults, `requestTimeoutMs` 30000,
`lockTimeoutMs` 5000 and `rowCap` 1000, come from a measurement against a local container with a
concurrent writer: [reference/read-safety-measurement.md](reference/read-safety-measurement.md)
holds the results, the chosen row and how to rerun `scripts/measure-read-safety.mjs`.

The pool holds at most two connections, each opened to one database of the allow-list, and closes
a connection idle for 30 seconds. Every session carries the application name
`sql-server-plugin (agent session)`, so a server's session list shows which sessions an agent
opened. `sql-login` reads the user and password from the environment variables the config names
when a connection opens. `entra-default` passes one `DefaultAzureCredential` (with `clientId` as
its managed identity client id, when given) to `tedious`'s `token-credential` authentication.

The executor loads `tedious` and `@azure/identity`, the dependencies in `package.json`, on the
first call, so the server starts without them and a call made before they are installed fails
with a tool error saying so. `package-lock.json` pins their whole tree. Claude Code installs that
tree when it copies the plugin into its cache, and `/sql-server:setup apply` installs it with
`npm ci` into the server copy in the plugin's data directory, the copy a registration runs.

### The reject list

`checkStatement(sql)` accepts one `SELECT`, optionally led by `WITH`, and refuses every other
statement kind. Inside the query it refuses `INTO`, a user `OPTION (...)`, `OPENROWSET`,
`OPENQUERY`, `OPENDATASOURCE` and the lock hints `HOLDLOCK`, `SERIALIZABLE`, `REPEATABLEREAD`,
`UPDLOCK`, `XLOCK`, `PAGLOCK`, `TABLOCK` and `TABLOCKX`. It reads tokens, so a keyword inside a
comment, a string literal or a bracketed or quoted identifier does not count. A column named like
a refused word must be bracketed, as in `[TABLOCK]`.

What the list lets through, because it is a heuristic:

- **Linked servers.** A four-part name such as `SELECT * FROM linkedsrv.db.dbo.t` reaches outside
  the registered server just as `OPENQUERY` does, and the list does not refuse it: on tokens it
  cannot be told apart from a `db.schema.table.column` reference. The remote read runs under the
  linked server's login mapping, which can be more privileged than your read-only principal, so
  that principal bounds it only when no linked server maps it to a remote login.
- **Unreserved statement starters.** The list stops a second statement only at a reserved keyword.
  A statement led by an unreserved word, such as `RECEIVE` (a Service Broker dequeue, a destructive
  read) or `ENABLE TRIGGER`, passes when it follows a complete `SELECT` with no semicolon, as in
  `SELECT 1 AS a RECEIVE TOP(1) * FROM q`. The read-only principal, which holds no `RECEIVE` or
  `ALTER` permission, is what refuses it.

### Limits of the guarantees

- **Other databases on the server.** The allow-list refuses a `database` argument outside it, but
  a three-part name such as `other.dbo.t` is stopped only by what `other` lets the principal do.
  Check the principal's access in every database on the server, system databases included.
- **Lock hold before the row cap fires.** The server process reads the rows itself and cancels the
  request at the row past `rowCap`; the client receives one finished result and cannot pause the
  stream. The request timeout ends a read that runs longer.
- **Load per registration.** Each registration runs one process per client session, and each
  process holds at most two connections, so a session with three registrations can hold six. The
  measurement's topology tables record, per process count, which sessions waited on which.
- **Locking reads on SQL Server.** `READ_COMMITTED_SNAPSHOT` is off by default on SQL Server, so a
  `READ COMMITTED` read takes shared locks, releasing each row lock before it reads the next row.
  The guarantee is bounded blocking, not none: the lock timeout ends the read's own lock waits,
  and the request timeout, plus the time the server takes to act on the cancel, ends the read and
  any wait it causes another session. It rests on the executor running each read in autocommit
  with `XACT_ABORT ON` and implicit transactions off, since a cancel does not end an explicit
  transaction; the measurement's forced timeouts and its `XACT_ABORT` rows show a cancelled read
  leaving no transaction open. A read can still escalate to a table lock: escalation starts at 5,000 locks taken
  by one statement on one table reference, and a read-committed bookmark lookup that uses
  `PREFETCH` can run part of a query at repeatable read
  ([locking guide](https://learn.microsoft.com/en-us/sql/relational-databases/sql-server-transaction-locking-and-row-versioning-guide),
  [lock escalation](https://learn.microsoft.com/en-us/troubleshoot/sql/database-engine/performance/resolve-blocking-problems-caused-lock-escalation)).
  Azure SQL Database turns `READ_COMMITTED_SNAPSHOT` on by default and reads row versions instead,
  so reads take no row or page locks. A team that wants that on SQL Server turns the option on for
  the database itself: the row versions live in `tempdb` (or the database, under accelerated
  database recovery), each row can grow by up to 14 bytes, and the `ALTER DATABASE` needs no other
  open connection in the database.
- **Entra tokens.** Whether a connection that stays busy past its token's expiry keeps working is
  not verified.
- **Not covered.** Windows integrated and Kerberos authentication. Azure SQL Managed Instance and
  other SQL Server hosts reachable over TCP are expected to work with the same two auth types, but
  are not tested.

## Config

One JSON file, validated by [`schemas/config.v1.schema.json`](schemas/config.v1.schema.json)
(JSON Schema draft 2020-12). A registration names it with `--config <path>`; the loader refuses a
path inside the project directory, a `schemaVersion` other than `1`, an unknown property, a
`password` holding a value instead of a reference, a connection string property, and any value
that looks like a password key-value pair or a connection string. Credentials are named by
environment variable:

```json
{
  "schemaVersion": 1,
  "environments": {
    "local": {
      "server": "localhost",
      "port": 1433,
      "databases": ["app"],
      "auth": { "type": "sql-login", "user": { "env": "SQL_READER_USER" }, "password": { "env": "SQL_READER_PASSWORD" } }
    }
  }
}
```

`auth.type` is `sql-login` or `entra-default` (an optional `clientId`). `defaults` and each
environment's `limits` take `requestTimeoutMs`, `lockTimeoutMs` and `rowCap`. An environment may
add `"write": { "auth": { ... } }`, the write principal a `--write` registration's `write` tool
connects as, in the same two shapes; the server refuses one that names the read principal's
variables or Entra identity.

## Tests

The server, its setup scripts and its tests need Node.js 22.20 or later (`engines` in
`package.json`); CI runs the tests on the version the repository's `.node-version` pins, on Linux
and Windows. The unit tests need no database or installed dependencies: the executor's tests drive
it through a fake `tedious` connection.

```bash
npm test --prefix plugins/sql-server
```

The source keeps one layout, which `scripts/check-boundaries.mjs` checks as part of the tests:
`src/main.mjs` is the only module that picks adapters (`src/adapters/<port>/<kind>.mjs`) and
combines the feature slices (`src/features/read`, `write`, `discovery`, each owning its tools, SQL
and statement rules); a slice imports only itself and `src/kernel` (config, policy, session and
the port definitions); the kernel imports no slice; and the config, policy and statement modules
reach no Node.js built-in, package or adapter.

### Integration test

`integration/read-path.mjs` runs the server against a real SQL Server. It needs Docker, `openssl`
and the plugin's installed dependencies:

```bash
npm ci --prefix plugins/sql-server
node plugins/sql-server/integration/read-path.mjs
```

The script starts a `mcr.microsoft.com/mssql/server:2022-latest` container (Developer edition)
on a random local port, with a self-signed certificate for `localhost` that only this run trusts.
It creates two databases, `app` and `other`, a read-only login that can read `app` but not
`other`, and a write login that can read and write `app`. It starts the server on a
registration confined to `app`, first without `--write` and then with it, from a config whose
environment names the variables that hold each login. Each password is generated for the run and reaches the plugin's
server only through environment variables. It then checks the S1/S2, S4, S5, S6 and S7
requirements of
[#5940](https://github.com/melodic-software/claude-code-plugins/issues/5940) and prints one line
per check:

| Check | What passes |
|---|---|
| S1/S2 | Every write, DDL and session-state statement sent through `query` is refused, in each of two rounds. A statement the reject list lets through, such as `SELECT NEXT VALUE FOR` on a sequence, must meet a permission refusal. Each write is also sent straight to the server as the read-only login, past the reject list, and must meet a permission refusal there. After each attempt, a probe call shows the per-call settings in force and no plugin session holds a transaction. The database, read as `sa`, is unchanged at the end. |
| S4 | `write` carries `_meta["anthropic/requiresUserInteraction"]: true` and the other tools do not. Without `--write`, the server refuses `write` for the missing opt-in even though the write login's variables are set, and the database stays unchanged. With `--write`, `query` still runs as the read-only login. A `write` that affects `expectedRows` rows commits. A `write` that affects 3 rows when `expectedRows` is 1 rolls back with a tool error and leaves the table unchanged. After either write, no plugin session holds a transaction. |
| S5 | Each tool refuses `database: "other"` before connecting. A three-part name into `other` is refused because the login cannot access that database. `list_objects` shows only `app`. |
| S6 | No password appears in the plugin's files, in the config and registration files the run wrote, or in the output of either server. |
| S7 | `tools/list` returns the same list after every tool call of the run, with and without `--write`. The `tools` capability declares `listChanged` false. |

It exits 0 when every check passes and 1 when a check or the setup fails. Without a reachable
Docker daemon it prints `SKIP: docker not available` and exits 0. It removes the container and
its temporary files when it ends.

To run the same checks against Azure SQL Database, create an empty database named `app` on a
logical server with SQL authentication enabled, make the account `az login` signed in as the
server's Microsoft Entra admin, allow your IP through the server's firewall, and pass the server:

```bash
node plugins/sql-server/integration/read-path.mjs --azure-server <server>.database.windows.net
```

The script then needs no Docker and no password of yours: it connects to `app` with an Azure CLI
token and creates the read-only and write users there as contained users, each with a password
generated for the run. Azure SQL Database refuses every cross-database name, so S5's three-part
names are refused by the platform rather than by the login, and no second database is needed.
The users and tables stay in `app`; run it once per new database and delete the database after.
