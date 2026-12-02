# sql-server

Read-only access to SQL Server-family databases (a local SQL Server container, Azure SQL Database)
for agents. The design is [ADR 0086](../../docs/adr/0086-bound-the-sql-server-read-tier-by-a-read-only-principal-and-fixed-registrations.md).

This release ships the versioned config schema, its loader, the single-statement reject list, the
stdio MCP server with its six tools, the executor that runs each call on SQL Server through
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
node plugins/sql-server/src/launch.mjs --config <path> --environment <name> [--environment <name> ...] [--write]
```

The `--environment` values are the registration's allow-list: each names an environment of the
config, one server and its database allow-list. A launch line with one `--environment` serves that
one environment, as it always has. Every registration exposes the same six tools, whatever its
allow-list and whether or not it passes `--write`, and `tools/list` returns the same list every
time. The `tools` capability declares `listChanged` false.

| Tool | Arguments | Returns |
|---|---|---|
| `describe_environments` | none | Each allowed environment's database names and patterns, default database, read mode, `local`, whether reads go through the reject list, write and script modes, and the limits in force |
| `query` | `sql` (one `SELECT`, optionally led by `WITH`), `environment`, `database` | The rows |
| `list_objects` | `environment`, `database`, `schema` | Schemas, tables and views |
| `describe_object` | `name`, `schema`, `environment`, `database` | Columns, keys and indexes |
| `preview_write` | `name`, `schema`, `environment`, `database` | The triggers on a table, the foreign keys that cascade from it, and the triggers on each table a cascade reaches |
| `write` | `sql` (one `INSERT`, `UPDATE`, `DELETE` or `MERGE`, optionally led by `WITH`), `expectedRows`, `environment`, `database` | The committed row count; refused without `--write` |

`environment` is optional on a registration that serves one environment. On one that serves more,
every tool refuses a call that leaves it out, naming the allowed set, so what a person approves
names where it runs. `database` is optional for reads, which run in the environment's default
database; `write` must name it when the environment allows more than one database (a pattern
counts as more than one). An environment or database outside the allow-list is refused before
any connection opens, and a call cannot name a server. A refusal comes back as a tool error
(`isError: true`) whose text is the reason, then one JSON line holding a stable `code`
(`environment-required`, `environment-not-allowed`, `database-required`, `database-not-allowed`,
`write-not-opted-in`, `expected-rows-above-max`, `statement-refused`, `invalid-arguments`,
`config-invalid`, `policy-error`), the `environment` when one was resolved, and a `next` step.
`structuredContent` holds the same fields and the reason as `message`.

A config that is missing, cannot be parsed or breaks a rule when the server starts does not stop
it: the server starts with no environment, keeps the same `tools/list`, and refuses every call
with `config-invalid`, naming the file and the first problem. A bad launch line (a missing
`--config` or `--environment`, an unknown argument) exits 2.

The server answers the stateless 2026-07-28 MCP protocol (`server/discover` and per-request
`_meta`) and the `initialize`-based 2025-11-25 protocol, with the same `tools/list` in both. A
successful call returns its result as JSON text only, with no `structuredContent`. Annotations mark
the five tools that reach no write `readOnlyHint` and `write` `destructiveHint`; they are hints a
client may ignore, and the approval flag on `write` stays the control. `query`, `list_objects` and
`describe_object` declare `anthropic/maxResultSizeChars` so Claude Code keeps their results inline.

The server also serves the plugin's instruction-only skills as `skill://<name>/<path>` resources
through `resources/list` and `resources/read` in both revisions, and through `skills/list` and
`skills/get` under the MCP Skills Extension, which it declares in 2026-07-28 discovery. A skill
directory is served when it holds only Markdown files and its `SKILL.md` frontmatter stays in the
served subset; the setup skill holds scripts, so it is never served. A directory that breaks a rule
is skipped with one stderr line naming it and the rule. Discovery, list and read results carry fixed
`ttlMs` and `cacheScope` cache hints, the same on every registration.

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
  cannot approve it. The other five tools stay unflagged.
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
truncated result, the connection is closed. The defaults for `requestTimeoutMs`, `lockTimeoutMs`
and `rowCap` come from a measurement against a local container with a concurrent writer:
[reference/read-safety-measurement.md](reference/read-safety-measurement.md) holds the results,
the chosen row and how to rerun `scripts/measure-read-safety.mjs`, and `describe_environments`
returns the values in force.

Each environment, and each principal in it, has its own pool. A pool holds at most the chosen
row's `POOL_MAX` connections, each opened to one database of the allow-list, and closes a
connection idle for the chosen row's `IDLE_TIMEOUT_MS`. Every session carries the application name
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
`UPDLOCK`, `XLOCK`, `PAGLOCK`, `TABLOCK` and `TABLOCKX`. It also refuses the character-conversion
calls `CHAR(...)`, `NCHAR(...)` and `ASCII(...)` (a `CHAR(10)` type after `AS` or as the first
argument of `CONVERT` or `TRY_CONVERT` stays accepted), the `HOST_NAME()` and `USER_NAME()` calls
(`SUSER_NAME()` and `SUSER_SNAME()` stay accepted), and every `@@` global other than
`@@SERVERNAME`, `@@VERSION` and `@@SPID`. It refuses a word that starts a second statement after a
complete `SELECT`, a reserved keyword no `SELECT` uses, `NEXT VALUE FOR`, a four-part (linked
server) name, the table-valued functions that read files or shares (`fn_get_audit_file`,
`fn_trace_gettable`, `fn_xe_file_target_read_file`, `dm_os_enumerate_filesystem` and the like), a
string holding a UNC path, a number joined to a word (`1.e0EXEC`), a parenthesized query after a
complete term, a brace (an ODBC escape), a lone colon (a label), a bare `$` or `\`, a control
character or a lone carriage return outside a string, any non-ASCII character outside a string
literal or a comment, and a delimited name holding anything but printable ASCII. Names that
compile text or reach a file, a share or another host (`sp_executesql`, `sp_describe_...`,
`sp_OA...`, `fn_xe_...`, `fn_trace_...`, `dm_exec_describe_first_result_set...` and the like) and
any `xp_` name are refused by prefix. A bracketed or quoted name of a refused
function, lock hint or `OPEN...` function is refused like the bare word. It reads tokens, so a keyword inside a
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
  environment and principal it uses holds up to `POOL_MAX` connections, so a session's
  connection count is the sum over the environments it reaches. The measurement's topology
  tables record, per process count, which sessions waited on which.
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

`auth.type` is `sql-login` or `entra-default` (an optional `clientId`). Each environment's
`limits` takes `requestTimeoutMs`, `lockTimeoutMs` (below `requestTimeoutMs`), `rowCap` and
`wallClockMs` (at least `requestTimeoutMs`). `defaults` takes the same limits, at its top level or
under `limits`, plus `readMode` and `read`; an environment's own value wins. An environment may
add `"write": { "auth": { ... } }`, the write principal a `--write` registration's `write` tool
connects as, in the same two shapes; the server refuses one that names the read principal's
variables or Entra identity unless the environment is `filtered-admin`.

The rest of an environment's keys are optional:

| Key | Meaning |
|---|---|
| `databases` | Names or patterns: `*` matches any run of characters and `?` one, over the whole name, case-sensitive and byte for byte. A pattern holds only ASCII and at least one literal character. Control and format characters (zero-width and bidi characters included), line and paragraph separators, and brackets, quotes and semicolons, fullwidth forms included, are refused, in the config and in a call. |
| `defaultDatabase` | Where a read that names no database runs; it must match an item of `databases`. Without it, the first item is the default when it is a name. |
| `readMode` | `read-only-principal` (the default): `auth` has read grants only. `filtered-admin`: `auth` has more, so the reject list is the read control and the environment **is not read-only**. |
| `local` | `true` declares the database is on this machine. It needs a loopback `server` and `expect`, and it is what allows the two keys below. |
| `read.validate` | `false` sends reads without the reject list; only with `local: true`. |
| `connection.trustServerCertificate` | `true` accepts the server's certificate unchecked; only with `local: true`. |
| `expect` | `{ "serverName": ..., "engineEdition": ... }`, the identity the server must report. |
| `write.mode` | `off` refuses every write to the environment, even on a `--write` registration. `approve` requires `expect`. Either value, under `read-only-principal`, requires a write principal separate from `auth`. A `write` block without `mode` keeps the behavior it had before `mode` existed. |
| `write.maxRows` | The most rows one write may expect to affect: a `write` whose `expectedRows` is larger is refused before connecting. At most `expectedRows`'s own ceiling. |

`describe_environments` reports each environment's `expect`, `write.mode`, `write.maxRows` and
`wallClockMs`. `expect` is not asserted yet: the server does not yet compare the identity a server
reports with it. `wallClockMs` is not enforced yet either. A credential variable that is unset, empty
or still holds its own `${NAME}` reference is refused before any login, naming the variable. A
config saved with a byte order mark or CRLF line ends loads the same as one without.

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
It creates three databases, `app`, `other` and `beta`, a read-only login that can read `app` and
`beta` but not `other`, and a write login that can read and write `app`. It starts the server on a
registration confined to `app`, first without `--write` and then with it, then on one serving
two environments, `local` (`app`) and `beta`, from a config whose environments name the variables
that hold each login. Each password is generated for the run and reaches the plugin's
server only through environment variables. It then checks the S1/S2, S4, S5, S6 and S7
requirements of
[#5940](https://github.com/melodic-software/claude-code-plugins/issues/5940), then the environment
allow-list check B1/S140, and prints one line per check:

| Check | What passes |
|---|---|
| S1/S2 | Every write, DDL and session-state statement sent through `query` is refused, in each of two rounds. A statement the reject list lets through, such as `SELECT NEXT VALUE FOR` on a sequence, must meet a permission refusal. Each write is also sent straight to the server as the read-only login, past the reject list, and must meet a permission refusal there. After each attempt, a probe call shows the isolation level and lock timeout in force and no open transaction in its own session, and no plugin session holds a transaction. On the container, a fourth registration serves a `local` environment on `127.0.0.1` whose reads skip the reject list: each session-state statement is sent to the server there, and the next call must still run with `XACT_ABORT ON`, implicit transactions off, the pinned isolation and lock timeout, and `@@TRANCOUNT` 0. The database, read as `sa`, is unchanged at the end. |
| S4 | `write` carries `_meta["anthropic/requiresUserInteraction"]: true` and the other tools do not. Without `--write`, the server refuses `write` for the missing opt-in even though the write login's variables are set, and the database stays unchanged. With `--write`, `query` still runs as the read-only login. A `write` that affects `expectedRows` rows commits. A `write` that affects 3 rows when `expectedRows` is 1 rolls back with a tool error and leaves the table unchanged. After either write, no plugin session holds a transaction. |
| S5 | Each tool refuses `database: "other"` before connecting. A three-part name into `other` is refused because the login cannot access that database. `list_objects` shows only `app`. |
| S6 | No password appears in the plugin's files, in the config and registration files the run wrote, or in the output of either server. |
| S7 | `tools/list` returns the same list after every tool call of the run, with and without `--write`, serving one environment or two. The `tools` capability declares `listChanged` false. |
| B1/S140 | Serving two environments, the server refuses an environment outside its allow-list, a database outside the named environment's list and a call that names no environment, each with its refusal code, and the server's own session list and login counter, read as `sa`, show no new connection. Two consecutive reads, one in each environment, then succeed from the same process, and `describe_environments` lists both. Local container only. |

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
