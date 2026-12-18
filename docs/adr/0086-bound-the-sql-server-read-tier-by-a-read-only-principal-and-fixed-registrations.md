# Bound the SQL Server read tier by a read-only principal and fixed registrations

- Status: accepted
- Date: 2026-10-28
- Related: [#5940](https://github.com/melodic-software/claude-code-plugins/issues/5940) (the
  plugin request, its S1 to S7 and F1 to F10 requirements and its Evidence section) and
  [#9805](https://github.com/melodic-software/claude-code-plugins/issues/9805) (this record, slice
  1 of 7). Slice 2 builds the server, slice 4 measures the read controls and the process
  topology, slice 5 adds the setup skill, and the last slice is the write tier.

## Context

Developers want an agent to query SQL Server-family databases, local containers and shared remote
databases such as Azure SQL Database, without letting it change data or harm a shared server. No
plugin in this repository ships a database MCP server. #5940 sets the requirements and leaves five
design questions open. On 2026-10-24 the owner decided (Q96 on #5940) that the first release is
the read-only tier only, tested against a local SQL Server container and Azure SQL Database, and
that the recommendations be followed. The write tier (S4) is the last slice and is out of scope
here.

Three facts shape every answer below:

- Claude Code permission rules match MCP tools by server and tool name. A settings-file `mcp__`
  rule that has parentheses is skipped, so a rule cannot allow one SQL statement and ask for
  another through the same tool.
- The MCP specification tells a client to treat tool annotations as untrusted unless they come
  from a trusted server, so the read-only guarantee cannot rest on an annotation.
- On SQL Server, `READ_COMMITTED_SNAPSHOT` is off by default and plain reads take shared locks; it
  is on by default in Azure SQL Database. A read can block writers on one platform and not the
  other.

The Evidence section of #5940 reviews the existing servers: several rely on a regex or prefix check,
and one names a read-only database login as its real boundary. Deterministic SQL validation
misses some statements and rejects some valid ones (F8), so this record states which control is
the guarantee and labels the rest.

The plugin directory is `plugins/sql-server`. That follows the fleet's plain lower-kebab plugin
names (`miro`, `playwright`), with no `-mcp` suffix.

## Decision

### 1. The read guarantee and the server-side controls (S1, S2, S3, F8)

The boundary is a least-privilege read-only database principal the consumer creates: a login or
Entra identity whose database user holds read permissions only (no write, DDL or `EXECUTE`
grants) and exists only in the databases the registration may read. The database engine enforces
it whatever SQL text the agent sends. The plugin does not create the principal. The setup skill
reports the grants it can see, which is a check, not the boundary.

The table below labels each control. The first row is the consumer's principal; the plugin builds
every other row. A **guarantee** holds whatever SQL the agent sends, because the plugin's own code
or the engine enforces it. A **heuristic** holds only until the agent's SQL undoes or evades it.

| Control | What it addresses | Label | Why |
| --- | --- | --- | --- |
| Read-only principal | Data or schema change | guarantee | The engine refuses the statement; it is only as strong as the grants the consumer gives |
| Request timeout | A runaway query | guarantee | The plugin cancels the request on the client side |
| Streaming row cap with prompt cancel | A huge result; a paused partial read holding locks | guarantee | The plugin counts rows as they stream and cancels at the cap |
| Transaction check after each call: when `@@TRANCOUNT` is above 0, discard the connection | A transaction left open, with its locks, after a call returns | guarantee | The plugin runs the check after the agent's statement, on its own round trip |
| Rollback guard: each call starts with `IF @@TRANCOUNT > 0 ROLLBACK` | A transaction left open by an earlier call | guarantee | The plugin issues it before the agent's statement |
| Discard the connection after a timeout, cancel or error | Session state or a transaction carried to the next call | guarantee | A connection that ended abnormally is never reused |
| `SET XACT_ABORT ON` per call | A run-time error leaving a transaction open | heuristic | The agent's statement could turn it off unless the reject list catches it |
| Pinned isolation (`READ COMMITTED`) per call | Lock-heavy isolation levels | heuristic | A `SET` or a table hint in the statement overrides it |
| `SET LOCK_TIMEOUT` per call | Waiting forever on a lock (the default is `-1`) | heuristic | The agent's statement could reset it unless the reject list catches it |
| Single-statement reject list | Every statement other than one read, refused before it reaches the server | heuristic | It reads T-SQL text; the bypass list in #5940 is inferred, not tested |

The reject list accepts exactly one statement, and only a `SELECT`, optionally led by a `WITH`
common table expression. Every other statement kind is refused, `SET`, `USE`, `EXECUTE`,
`DBCC`, `WAITFOR` and explicit transactions included, with no list of them to keep current.
Inside the `SELECT` it refuses `INTO`, a user `OPTION (...)` clause, `OPENROWSET`, `OPENQUERY`
and `OPENDATASOURCE`, and lock-holding table hints (`HOLDLOCK`, `SERIALIZABLE`, `REPEATABLEREAD`,
`UPDLOCK`, `XLOCK`, `PAGLOCK`, `TABLOCK`, `TABLOCKX`). It runs on a tokenizer that skips
comments, string literals and bracketed identifiers, not on a regex over raw text. Its refusals
are clear errors; its misses fall through to the principal and the transaction check.

The server opens no wrapper transaction around a read; the statement runs in autocommit. Under
locking `READ COMMITTED`, the SQL Server default, the statement still holds its own shared locks
until it ends, so the row cap and the request timeout bound how long a read can block a writer.
A wrapper would add round trips and, per #5940's Evidence, hold back version-store cleanup, while
the principal already makes a rollback unnecessary for a read.

Slice 4 measures each heuristic and each timeout and cap against a local container with a
concurrent writer and sets the shipped defaults from the result. Until then the defaults are
provisional.

### 2. A fixed tool set per registration (S5, S7, F2)

Every registration exposes the same three tools: `query` (one read statement), `list_objects`
(schemas, tables and views) and `describe_object` (columns, keys and indexes). The server declares
the `tools` capability with `listChanged` false and returns the same list on every `tools/list`.
The MCP specification (revision 2026-07-28) says the list must not vary per connection or as a
side effect of other requests. No tool switches a profile, connects to another server, or adds or
removes tools.

A registration binds one environment, fixed by its launch arguments: one server and an allow-list
of databases on it. Each tool takes an optional `database` argument, which defaults to the first
database in the allow-list. A name outside the allow-list is refused before any connection
opens, and no argument names a server or an environment. One server-chosen exception (amendment
K): `list_databases` on Azure SQL Database also reads `master`, by a fixed name with fixed SQL and
no caller input. An agent therefore cannot widen its
scope at runtime: reaching another environment takes another registration, made by a person. A
three-part name in a statement that points at another database on the same server is stopped
only by what that database lets the principal do, so the consumer must check the principal's
access in every database on the server, system databases included. The setup skill reports the
access it can see.

### 3. User-scope registrations from a setup skill (F7, F2, F5)

The plugin ships no server in its own `.mcp.json`. A plugin-shipped server gets the fixed name
`mcp__plugin_sql-server_<server>__<tool>`, and the plugin cannot ship one per consumer
environment without shipping organization-specific names (F4).

Slice 5's setup skill instead prints a `claude mcp add` command for each environment, under a
name the consumer chooses, and runs it after the consumer confirms. The scope is `user` (the
default) or `local`, both stored in `~/.claude.json`. Project scope is refused, because it puts
the registration in the repository's `.mcp.json`, a file the confined agent can write. The
command never carries a secret value: credentials reach the server from the consumer's own
environment. The server name, and so every permission rule and agent tool list written against
it, stays stable across plugin upgrades. Another MCP client (F5) registers the same stdio command
line.

`${CLAUDE_PLUGIN_ROOT}` changes with each plugin version, and neither it nor
`${CLAUDE_PLUGIN_DATA}` is substituted in a user-scope registration. So the setup skill installs
the server into the plugin's data directory (`~/.claude/plugins/data/<id>/`), which survives
updates, and writes that resolved absolute path into each registration. The setup skill's
`check` action reports an installed copy older than the plugin.

### 4. Language, driver, auth and process topology (F1, F10)

- **Language and runtime:** JavaScript (ES modules) on `node`, the runtime the fleet's hooks
  already require. A consumer who runs this fleet's hooks needs no new runtime.
- **Driver:** `tedious` used directly, with the plugin's own small pool, not `node-mssql`.
  The Evidence of #5940 records that `node-mssql` never resets session state when it reuses a
  pooled connection. Owning the pool keeps the rollback guard and the discard rule in one place.
- **Auth for the first release:** SQL login for the local container, and Entra through `tedious`'s
  `token-credential` type with a `DefaultAzureCredential` for Azure SQL Database. `tedious` asks
  the credential for a new token on each connect, and the pool closes idle connections, which
  keeps each connection short-lived. Whether a connection that stays busy past its token's expiry
  keeps working is unverified (#5940 lists Entra token refresh for long-lived pools as a gap).
- **Not covered in the first release:** Windows integrated and Kerberos auth. The `tedious`
  connection page names NTLM as its only Windows option, with no integrated or Kerberos mode.
  Azure SQL Managed Instance and other SQL Server hosts reachable over TCP are expected to work
  with the same two auth types, but the first release does not test them.
- **Process topology:** one stdio server process per registration per client session (each
  registration's normal launch), with a pool of at most two connections that closes idle ones,
  and an application name that marks agent sessions. A session with three registrations can
  therefore hold up to six connections. This is the default until slice 4 measures several concurrent processes
  against one database. A shared process is the only way to cap total load across sessions
  (F10). It would need an HTTP transport, client authentication and its own lifecycle, so it waits
  for a measured need.

### 5. A published, versioned config schema with connections by reference (F9, S6)

The config is one JSON file validated by a JSON Schema (draft 2020-12) published in the plugin at
`schemas/config.v1.schema.json`.

- A required integer `schemaVersion`, `1` for this release. An additive change keeps the
  version; a breaking change bumps it, and the server refuses a version it does not know.
- `defaults` for limits (request timeout, lock timeout, row cap), and `environments`, a map from a
  consumer-chosen name to one server, its port, its database allow-list, an `auth` block and
  optional limit overrides.
- `auth.type` is `sql-login` or `entra-default`. A `sql-login` names the environment variables that
  hold the user and the password. An `entra-default` takes an optional client id. No property
  holds a password or a connection string, the schema allows no unknown properties, and the
  server refuses a config that carries a literal password or connection string.
- A registration names its file and environment by launch argument (`--config <path>
  --environment <name>`). The server reads no other file, searches no project or repository
  directory, and refuses a `--config` path inside the project directory it was started in.

The tool surface uses MCP-standard terms only. Client-specific gating, such as Claude Code
permission rules or a hook on `mcp__<server>__query`, is documented as an optional adapter and is
never what the guarantee rests on.

## Alternatives considered

- **A parser or a rollback wrapper as the guarantee.** Rejected: both read SQL text or depend on
  it, and #5940's Evidence records read-only bypasses fixed in 2026 in a server that relied on
  such checks. They stay as labeled heuristics.
- **A profile-switching tool, or one tool set that varies by profile.** Rejected: switching a
  profile changes what a registration can reach at runtime (S5), and changing the tool list as a
  side effect of a call breaks the MCP specification and S7.
- **Plugin-shipped servers, alone or beside setup registrations.** Rejected: the names are fixed
  by the plugin, not chosen by the consumer (F7), and one shipped entry per environment would
  carry organization-specific names (F4).
- **.NET with `Microsoft.Data.SqlClient` and the ScriptDom parser.** Not chosen for the first
  release: it would add a .NET runtime beside the `node` the fleet's hooks already need, and a
  real parser still only strengthens a heuristic. It is the first candidate if integrated or
  Kerberos auth becomes a requirement.
- **Layered config discovery (user, project and repository files with precedence, as F3 asks).**
  Deferred: a repository file is writable by the agent the registration confines, so discovering
  it would let the agent widen its own scope. A later layer must not be able to add an
  environment or a database.
- **A shared server process.** Deferred to slice 4's measurement, as above.

## Consequences

- The README and the setup skill must say plainly that the read-only principal is the guarantee
  and that a registration on an over-granted login is not read-only, whatever the reject list
  does.
- Slice 2 builds the server, the three tools, the reject list and the schema. Slice 4 sets the
  timeout, lock timeout, row cap, isolation and pool defaults from measurement, and may change the
  topology. Slice 5 builds the setup skill and the Azure SQL Database docs.
- The first release does not cover integrated or Kerberos auth, layered config files, or a shared
  process. Each needs its own record or an amendment here.
- The write tier gets its own decision and must keep this record's read path intact: a separate
  write principal and a separate registration, per #5940's Evidence.
- Recheck when the MCP specification changes what `tools/list` may vary by, when Claude Code
  lets allow rules or settings-file rules match MCP tool arguments, or when `tedious` adds an integrated
  auth mode.

Sources read on 2026-10-28:
[MCP tools, revision 2026-07-28](https://modelcontextprotocol.io/specification/2026-07-28/server/tools),
[Claude Code permissions](https://code.claude.com/docs/en/permissions),
[Claude Code MCP](https://code.claude.com/docs/en/mcp),
[plugin components](https://code.claude.com/docs/en/plugins/components),
[SET TRANSACTION ISOLATION LEVEL](https://learn.microsoft.com/en-us/sql/t-sql/statements/set-transaction-isolation-level-transact-sql),
[SET LOCK_TIMEOUT](https://learn.microsoft.com/en-us/sql/t-sql/statements/set-lock-timeout-transact-sql),
[SET XACT_ABORT](https://learn.microsoft.com/en-us/sql/t-sql/statements/set-xact-abort-transact-sql)
and the [tedious Connection API](https://tediousjs.github.io/tedious/api-connection.html).

## Amendment (2026-11-01): the write tier (S4)

[#9909](https://github.com/melodic-software/claude-code-plugins/issues/9909) (slice 7) adds the
write tier of #5940 S4: a write, where enabled, is approved by a person on every call, and Claude
Code enforces that in every permission mode. Sections 1 to 5 still hold for every read.

- **A separate write principal.** An environment may hold a `write` block whose `auth` names a
  second login or Entra identity, the only one with write grants. The read tools keep connecting
  as the read principal, so the read path still rests on section 1's read-only principal on every
  registration. The write principal gets its own pool. The server refuses a `write` block that
  names the read principal's variables or Entra identity; it cannot detect two variables that
  hold the same login.
- **Opt-in per registration.** A registration opts in with the `--write` launch argument, which
  needs the environment's `write` block. Without it, the write tool refuses every call before it
  connects. A person makes that registration, as section 2 requires of every registration.
- **Five fixed tools.** Section 2's list grows to `query`, `list_objects`, `describe_object`,
  `preview_write` and `write` on every registration, whether or not it opted in, so `tools/list`
  stays the same across calls and does not depend on the opt-in. A registration that did not opt
  in refuses `write` instead of hiding it; #5940's Evidence found hidden tools still callable by
  name.
- **Per-call approval through the tool flag.** `write` carries
  `_meta["anthropic/requiresUserInteraction"]: true`. Claude Code then shows its permission prompt
  on every call, in `acceptEdits`, `auto` and `bypassPermissions` modes too, offers no "don't ask
  again" option, lets no allow rule skip it, and denies the call in `dontAsk` mode. The other four
  tools stay unflagged, so a `dontAsk` or headless session keeps its reads. A client that ignores
  the flag gets no prompt; the opt-in and the write principal's grants still bound it.
- **One guarded batch with a row-count check.** `write` takes one `INSERT`, `UPDATE`, `DELETE` or
  `MERGE` and the number of rows it must affect. The server runs `BEGIN TRANSACTION`, the
  statement, a comparison of `@@ROWCOUNT` with that number, and `COMMIT` or `ROLLBACK` as one
  batch, between the same per-call guards and `@@TRANCOUNT` check as a read. A mismatch rolls back
  and returns a tool error. A write reject list, a heuristic like section 1's, refuses every other
  statement kind, a second statement, transaction control, `OUTPUT` and the `OPENROWSET` family,
  because each could get around the check.
- **No transaction held open across approval.** The person approves before the call reaches the
  server, and the batch opens and ends its transaction within that one call, so no lock is held
  while the prompt waits.
- **A preview of triggers and cascading foreign keys.** #5940's Evidence records that
  `@@ROWCOUNT` sees only the target table, not the rows a trigger or a cascade changes; this
  record has not tested it. `preview_write` lists the triggers on the target, the foreign keys whose
  `ON DELETE` or `ON UPDATE` action cascades from it, and the triggers on each table a cascade
  reaches. It runs as the read principal and lists only what that principal can see.

S4's no-prompt mode, an explicit opt-in for an environment the user deems safe, is not built. It
needs its own amendment.

Sources read on 2026-11-01: [Claude Code MCP, "Require approval for a specific
tool"](https://code.claude.com/docs/en/mcp#require-approval-for-a-specific-tool) and
[@@ROWCOUNT](https://learn.microsoft.com/en-us/sql/t-sql/functions/rowcount-transact-sql) (an
`int`; `BEGIN TRANSACTION` and `COMMIT TRANSACTION` reset it to 0, so the batch reads it straight
after the statement).

## Amendment A (2026-12-01): one registration serves an allow-list of environments

Supersedes section 2's one-environment-per-registration rule and the matching Alternatives and
Consequences lines. The owner chose capability parity with the server this plugin replaces, which
switches environments within one session.

- **The launch arguments are the allow-list.** A registration names its config file and one or
  more `--environment` values. One value binds one environment, as before.
- **An optional `environment` argument on every tool.** It is checked against the allow-list before
  any connection opens, the same way `database` is checked against its patterns. A registration with
  one environment needs no argument.
- **A reload never adds an environment.** A config reload can change an allowed environment's
  values. Reaching a new environment still takes a registration a person makes, so #5940 S5's intent
  holds: the agent cannot widen what it may reach at runtime.
- **Nine fixed tools.** Replacing the 2026-11-01 amendment's five-tool list, the list becomes `describe_environments`, `query`, `list_objects`,
  `describe_object`, `preview_write`, `write`, `script_dry_run`, `script_commit` and
  `apply_config` on every registration. `describe_environments` returns the allow-list with each
  environment's database patterns, read mode, write and script modes and effective limits.
  `tools/list` stays the same across calls and across reloads.
- **Client-side gating per environment is optional.** A PreToolUse hook receives `tool_input` for
  MCP tools, so a consumer may gate calls on `tool_input.environment`, and a `--disallowedTools`
  deny can match an MCP tool's top-level parameter by exact value. Either is a consumer choice,
  never the server's control.

Sources read on 2026-12-01: [Claude Code MCP](https://code.claude.com/docs/en/mcp),
[Permissions](https://code.claude.com/docs/en/permissions),
[Hooks](https://code.claude.com/docs/en/hooks).

## Amendment B (2026-12-01): read mode per environment

Amends section 1, and for `filtered-admin` and `impersonated-reader` environments the 2026-11-01 amendment's refusal of a
`write` block that names the read principal. The owner chose to reproduce today's access exactly before tightening it, and
today's environments use logins with more than read grants.

- **`readMode` per environment.** `read-only-principal`, section 1's guarantee, is the default.
  `filtered-admin` names a login with more than read grants, where the read reject list is the read
  control. That list is a heuristic, so a `filtered-admin` environment is not read-only, and the
  README says so.
- **The assertion follows the mode.** Under `read-only-principal` the read-principal assertion is on
  by default and the 2026-11-01 amendment's separate write principal stands. Under `filtered-admin`
  the assertion is off and a `write` block may name the read login. Under `impersonated-reader` a
  `write` block may name the read login too: that mode's login holds more than read grants, and the
  read bound comes from the impersonated database user, not from the login.
- **`local: true` gates every relaxation.** An environment may declare the database is on this
  machine. The server refuses that unless the host is loopback and an `expect` identity is set, so a
  loopback tunnel to a remote server cannot claim it. `read.validate: false` (reads sent without the
  reject list) and `trustServerCertificate` are allowed only with `local: true`.

Sources read on 2026-12-01:
[Database-level roles](https://learn.microsoft.com/en-us/sql/relational-databases/security/authentication-access/database-level-roles?view=sql-server-ver17).

## Amendment C (2026-12-01): process topology for many environments

Amends section 4, which assumed one environment per process.

- **One pool per environment and principal**, created on first use. Connections are reset before
  reuse, validated at checkout, discarded after an error, closed when idle (the idle bound stays
  below 30 minutes) and optionally after a
  maximum lifetime.
- **Bounded load.** A session's connection count is the sum of each used environment's pool cap,
  with optional per-host and total caps. Waiting callers are served first in, first out, each with a
  deadline inside the call's time budget. A shared process across sessions stays deferred.
- **Retries only where they are safe.** Connect and login failures on the driver's transient list
  retry with backoff and jitter inside the call's time budget. Writes and scripts never retry. Each
  environment has one circuit breaker.
- **Target differences live in one table** keyed by `SERVERPROPERTY('EngineEdition')` and checked
  against `expect.engineEdition`. SQL Server and Azure SQL Database are in scope.

Sources read on 2026-12-01:
[SQL Server connection pooling](https://learn.microsoft.com/en-us/sql/connect/ado-net/sql-server-connection-pooling),
[Configurable retry logic](https://learn.microsoft.com/en-us/sql/connect/ado-net/configurable-retry-logic),
[tedious Connection API](https://tediousjs.github.io/tedious/api-connection.html).

## Amendment D (2026-12-01): config, secrets, reload and TLS

Amends section 5. The schema stays version 1; every new key is optional and keeps an old config's
meaning.

- **Secret references by provider kind.** A secret is `{ env }` or `{ command: [...] }`. A command
  runs as an argument array with no shell, and `.bat` and `.cmd` targets are refused. Provider kinds
  are declarative; the server never loads code a config names.
- **An optional last-known-good cache**, off by default, used only after a fetch fails softly. On
  Windows its directory and file carry a protected DACL granting only the current user's SID and
  SYSTEM. The file is verified on every read and the directory once per server process, and the
  cache is refused if either is broader. On POSIX the file is mode 0600, and the directory is
  checked on every read.
- **Setup applies config through `apply_config`.** It carries the approval flag on every
  registration, so each change waits on the client's permission prompt and is refused in `dontAsk`
  mode. A host whose prompt handler approves every request approves config changes too; amendment
  E's limit on such hosts applies to `apply_config` as well. A permission rule on a shell command is
  not relied on, because it matches command text and is not a security boundary. Edit-deny rules on
  the config path and the config bound are heuristics. `apply_config` writes only a change that
  narrows the config in force and refuses any widening key (`config-widening`), writing nothing, so
  a new server, port or secret reference never meets an existing credential at the next start. A
  widening change, and any change with no config in force, is a hand edit of the file followed by
  a restart.
- **Hot reload narrows, never widens.** Narrowing keys apply on the next call; widening keys wait
  for the next start, each named. A widening key includes any key not classified as narrowing. The
  config in force after a reload is never wider than the one before it, and never wider than the
  new file for databases and limits. Removing database names applies on the next call even when it
  moves the default or leaves one name where there were several, and a list that adds and removes
  applies the removal and holds the addition; until the next start, a call that names no database
  runs where it ran, or refuses when its default was removed, and a write names its database where
  the start's list required it. A limit is judged on each environment it feeds, and a limit key
  that would raise one applies when, with the held keys kept, it raises none. A removal that would
  leave nothing to serve (a `databases` list that keeps no name of the one in force, or an edit
  that keeps no environment in force) applies by closing the environment: every call to it, reads
  included, refuses with `environment-closed`, naming the reason and that a restart resolves it,
  until the next start, and no later reload reopens it; the added names wait like any addition.
  Two cases stay wider than the file until the next start: a `wallClockMs` derived from a held
  key, and a change held whole because the narrowing keys alone would not make a valid config.
  Every config built from a
  change is checked against the config in force before it applies, so a part that would widen
  waits; a narrowing key that would widen without a held widening key waits with it. While the
  file is invalid, reads continue under the last valid config and report why; writes and scripts
  refuse.
- **TLS per environment.** `encrypt` (strict, mandatory or optional), `hostNameInCertificate`,
  `caFile`, and `trustServerCertificate` only with `local: true`.

Sources read on 2026-12-01:
[Permissions: Bash rule limits](https://code.claude.com/docs/en/permissions#bash-rule-limits),
[Node.js child_process](https://raw.githubusercontent.com/nodejs/node/v26.x/doc/api/child_process.md),
[icacls](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/icacls),
[TDS 8.0](https://learn.microsoft.com/en-us/sql/relational-databases/security/networking/tds-8).

## Amendment E (2026-12-01): write tier additions and where the approval flag holds

Amends the 2026-11-01 amendment.

- **`--write` stays the ceiling.** Per-environment config only adds checks: `write.mode`,
  `write.maxRows` (refused before connecting), `write.confirmAbove` (a preview token required above
  it), and an `expect` identity assertion, required on every environment that sets `write.mode`.
  These checks apply when `write.mode` is set. A `write` block
  without `write.mode` keeps the 2026-11-01 behavior, so existing configs keep working.
- **The server bounds the rows a write touches** by adding `TOP (expectedRows+1)`. User-written
  `OUTPUT` stays refused, and user-written `TOP` is refused so it cannot change the server's bound. Optional before-images use a server-added `OUTPUT deleted.* INTO`.
- **Optional read hints.** `limits.maxDop` and `limits.maxGrantPercent` append
  `OPTION (MAXDOP n, MAX_GRANT_PERCENT = p)` to reads after the classifier has refused any
  user-written `OPTION`. They are unset by default.
- **`acceptedClients` is a heuristic**, never a control.
- **A no-prompt opt-out only for local writes.** A registration may launch with `--no-approval`
  only when every write-enabled environment in its allow-list declares `local: true`; otherwise the
  flag stays fixed on `write`, `script_dry_run` and `script_commit`. The opt-out never removes the
  flag from `apply_config`, whose flag is fixed on every registration.
- **Where the flag holds, as probed.** On Claude Code 2.1.333, a tool carrying
  `_meta["anthropic/requiresUserInteraction"]: true`, beside an unflagged control tool:
  - Through the SDK prompt channel (`claude -p --input-format stream-json --permission-prompt-tool
    stdio`, the channel the docs' SDK `canUseTool` callback answers), with an allow rule naming both tools, the flagged tool raised a permission request in
    `default`, `auto` and `bypassPermissions` modes and ran after the request was answered allow
    (no run answered deny); the control raised no request and ran. The terminal interface itself was not driven.
  - Under `claude -p` with no prompt handler and an allow rule naming both tools, the flagged tool
    was refused in `default`, `auto` and `dontAsk` modes, from a subagent, and with a
    `PermissionRequest` hook that answered allow; the control ran.
  - With `--permission-prompt-tool` naming an MCP tool that approves every request, and no allow
    rule, the flagged tool was refused as "not supported via --permission-prompt-tool"; the
    control ran after that tool approved it.
- **Hosts that answer the prompt automatically are unsupported for remote writes.** An SDK or IDE
  host receives the request through its own prompt handler, and a handler that approves every
  request approves writes. Remote write environments are supported only where a person answers the
  prompt.

Recheck trigger: a Claude Code changelog entry touching `requiresUserInteraction`,
`PermissionRequest` or `--permission-prompt-tool`.

Sources read on 2026-12-01: [Claude Code MCP, "Require approval for a specific
tool"](https://code.claude.com/docs/en/mcp#require-approval-for-a-specific-tool),
[Permission modes](https://code.claude.com/docs/en/permission-modes),
[Hooks](https://code.claude.com/docs/en/hooks),
[TOP](https://learn.microsoft.com/en-us/sql/t-sql/queries/top-transact-sql?view=sql-server-ver17),
[OUTPUT clause](https://learn.microsoft.com/en-us/sql/t-sql/queries/output-clause-transact-sql?view=sql-server-ver17).

## Amendment H (2026-12-01): protocol revision 2026-07-28 and the Skills Extension

Amends section 2's capability sentence and the Consequences recheck trigger. The recheck trigger
fired: the MCP revision changed.

- **Section 2, capabilities.** Besides `tools` with `listChanged` false, the server declares
  `resources` and, in 2026-07-28 `server/discover` only, the Skills Extension
  (`io.modelcontextprotocol/skills`). The `initialize` result declares `tools` and `resources`; the
  2025-11-25 capability shape has no `extensions` field. Each capability object is fixed and never
  depends on config.
- **Both revisions.** A stateless request carrying 2026-07-28 `_meta` is served at that revision,
  and `initialize` selects 2025-11-25 for that process. `server/discover` and the unsupported-version
  error list only 2026-07-28, since 2025-11-25 is reached through `initialize`, not `_meta`. Both
  lists (`supportedVersions` and the -32022 error's `data.supported`) name the versions a client
  may send in `_meta`, and a 2025-11-25 `_meta` request is refused, so listing 2025-11-25 there
  would point a client at a request that fails. Every revision gets the same `tools/list`.
- **Skills served as resources.** The plugin's instruction-only skills (a skill directory that holds
  only Markdown files and whose `SKILL.md` frontmatter stays in a subset a YAML 1.2 parser reads the
  same way) are served as `skill://<name>/<path>` resources through `resources/list` and
  `resources/read`, and through `skills/list` and `skills/get` on 2026-07-28 requests. The files are
  read once at start; a lookup matches a served URI exactly and never builds a path from request
  text. The setup skill is excluded by name, because it runs scripts on the person's machine, so it
  is never served or reported.
- **Annotations are hints.** The six tools that reach no write (with `list_databases`, amendment K)
  declare `readOnlyHint`, and `write` declares `destructiveHint`; every write-class tool must declare `destructiveHint` true and set
  `_meta["anthropic/requiresUserInteraction"]` true, no write-class tool may declare `readOnlyHint`
  or `idempotentHint`, and the tool registry refuses an entry that breaks this at load, except
  that a valid `--no-approval` (amendment E) lets `write`, `script_dry_run` and `script_commit` load
  without the flag; `apply_config` never. The script tools are write-class: each declares
  `destructiveHint` and the flag, since a dry run runs DML, fires triggers and consumes identity
  values (amendment G). Clients
  treat annotations as untrusted, so the approval flag on write-class tools stays the control.
  `apply_config` is config-class: it declares `destructiveHint` and keeps the approval flag on every
  registration, and the registry holds a config-class tool to the same rule with no opt-out.
- **Error result text, a deliberate deviation.** The Tools page says a tool returning
  `structuredContent` SHOULD also return it serialized as JSON in a text block. An error result's
  text is instead `<message>\n<JSON fields>`: the message, then its code, environment, phase and
  next step as one JSON line, with `structuredContent` holding the same fields and the message.
  Claude Code shows the model an error result's text, so the message leads it, and the fields stay
  machine-readable on their own line and in `structuredContent`.
- **Cache hints.** On 2026-07-28 only, `server/discover`, `tools/list`, `resources/list`,
  `resources/templates/list`, `resources/read`, `skills/list` and `skills/get` results carry one
  fixed `ttlMs` and `cacheScope: public`, the same on every registration, so every caller may share
  a cached answer; 2025-11-25 results carry none. The `ttlMs` value bounds how long a client may
  keep a cached list after an upgrade.
- **Consequences, recheck trigger.** Add: recheck when ext-skills moves its spec out of
  `specification/beta` or Claude Code drops its public-beta note for MCP skills, or when the
  2026-07-28 caching rules change.

Sources read on 2026-12-01:
[MCP 2026-07-28 changelog](https://modelcontextprotocol.io/specification/2026-07-28/changelog),
[Versioning and Compatibility](https://modelcontextprotocol.io/specification/2026-07-28/basic/versioning),
[Base protocol overview](https://modelcontextprotocol.io/specification/2026-07-28/basic/index),
[Tools](https://modelcontextprotocol.io/specification/2026-07-28/server/tools),
[Resources](https://modelcontextprotocol.io/specification/2026-07-28/server/resources),
[Caching](https://modelcontextprotocol.io/specification/2026-07-28/server/utilities/caching),
[Skills Extension beta specification](https://github.com/modelcontextprotocol/ext-skills/blob/c040fe23ec084fbb540390f994a50c8c75e72f7b/specification/beta/skills.mdx),
[SEP-2640](https://modelcontextprotocol.io/seps/2640-skills-extension),
[Claude Code MCP, "Use skills from MCP servers"](https://code.claude.com/docs/en/mcp#use-skills-from-mcp-servers).

## Amendment I (2026-12-02): fail-closed rules the code keeps

Amends sections 1 and 5 and amendment D. Each rule picks the strict direction on purpose; loosening
one is a change to this record, not a cleanup.

- **Read statements: an allow-list, not a deny-list** (`features/read/statement.mjs`). After a
  complete term inside one SELECT, only a word in `OPERAND_KEYWORDS` continues it; any other word is
  an alias, at most one per term, and past that, or a reserved word, it is refused as a second
  statement. An omission from the list refuses a valid read, which is visible and fixable; a
  deny-list omission would run a second statement.
- **Outside-reaching names refused by family** (`features/read/statement.mjs`). Names that compile
  text, read a file or share, or reach another host are matched as prefixes, so a new member of a
  family is refused without a list change.
- **The redaction backstop errs toward redaction** (`kernel/policy/redactor.mjs`). The password-key
  pattern counts any prefix, a camelCase boundary or an all-capitals run before the password word.
  Over-matching ordinary text costs readability; missing a key leaks a password.
- **Two redaction tiers by sink** (`kernel/policy/redactor.mjs`, `mcp/server.mjs`). Error text,
  stderr and every other outgoing string take registered-value removal plus the pattern backstop.
  Query results take registered-value removal only, so a result cell is never rewritten for its
  shape; a success text that does not parse as JSON falls back to the full backstop.
- **A literal password in a helper command is refused broadly** (`kernel/config/model.mjs`). Any
  flag whose name ends in a password word counts, whatever prefix it carries; only a value shaped
  `env:` or `file:` passes, since it names where the secret lives.
- **Only a soft secret failure may serve the cache** (`adapters/secret/command.mjs`). A timeout
  whose kill did not reach every descendant is hard, because a surviving process may still hold the
  value, and a hard failure never reads the last-known-good entry. A sign-in refused while the cache
  read was pending rejects that entry, and it is not served.
- **An existing cache directory is checked, not trusted** (`adapters/secret/cache.mjs`). Creating
  the directory leaves an existing one's mode unchanged, so on POSIX the server refuses a directory
  another user owns and tightens a group- or world-accessible one before writing.
- **An unclassified config key counts as widening** (`kernel/policy/config-diff.mjs`). A reload
  applies a narrowing key on the next call and holds a widening key until the next start; a key
  with no row in `CONFIG_KEY_CLASSES` is held. A missing row delays a change until restart, which is
  visible; a key wrongly read as narrowing would widen access with no restart.

## Amendment F (2026-12-02): audit and stats sinks

Amends the 2026-11-01 amendment and amendment E.

- **Optional `audit.dir`.** Each row write appends a pending line, synced to disk before the write
  batch is sent, and an outcome line after, to JSON-lines files created owner-only, one per process
  and day, in a `sql-server` subdirectory the server makes owner-only before opening any file
  there; the configured directory itself is never changed. A line holds a digest, not the statement: the SHA-256 of the statement's token shape
  with every literal replaced by a placeholder, so it names no literal value; the digest is not
  anonymization, since names and structure stay. A per-environment `audit.keepText` keeps the text.
  Nothing is pruned, and no retention key exists until pruning does.
- **Row writes on remote environments refuse while no audit sink is configured.** Every
  environment without `local: true` needs one, a `write` block without `write.mode` included. A
  write is also refused, before connecting, while the directory is missing or inside the project,
  or when the pending line cannot be written and synced. When only the outcome line fails, the
  result carries the true outcome and `auditFailed`, and the pending line stays; at start, one
  stderr line names each pending line no outcome closes.
- **COMMIT is its own round trip, and the outcome is typed.** The write batch rolls back on a
  count other than `expectedRows`; `COMMIT` follows as a separate request. A failure after the
  write batch is sent is `unknown`, a server error in that batch included, since a trigger can
  commit before the error ends the batch; only a refusal one of the batch's guards raises before
  `BEGIN TRANSACTION`, matched by number and text, is `refused`. The tool result and the audit
  carry the same outcome.
- **`INSTEAD OF` triggers refuse the write.** The batch refuses while the database holds any
  enabled `INSTEAD OF` trigger for the statement's action, since such a trigger runs in place of
  the statement and neither the row bound nor the count would describe what changed.
- **A write without approval refuses while the server has a linked server.** Under a valid
  `--no-approval` the batch refuses while `sys.servers` holds any server but the local one, since a
  four-part name, a synonym or a remote query could carry the write off the local server.
- **Optional `stats.dir`.** One line per tool call, best effort and never waited on, never SQL text.

Sources read on 2026-12-02:
[sys.trigger_events](https://learn.microsoft.com/en-us/sql/relational-databases/system-catalog-views/sys-trigger-events-transact-sql).

## Amendment G (2026-12-02): the script tier

Amends amendment E and the 2026-11-01 amendment.

- **Two write-class tools.** `script_dry_run { scriptText }` and `script_commit { scriptText, token }`
  run on an environment only when it sets `scripts.mode: "approve"`, `expect` and a write block, on a
  registration started with `--write`, as the write login: `--write` is the ceiling for scripts as
  for writes. A remote script environment needs an audit sink; each run writes a pending line before
  its first batch and an outcome after, and a commit's line names its dry run's.
- **One connection, nested levels, one request per batch.** The server splits the script on `GO`
  lines, opens two transaction levels plus one per `COMMIT` word in the script, so no `COMMIT` it
  runs can end the outermost level whichever `BEGIN TRAN` it skipped, and sends each batch as its
  own request. A probe before the first batch and after each one sets `XACT_ABORT ON`,
  `IMPLICIT_TRANSACTIONS OFF` and the script lock timeout again and reads `@@TRANCOUNT`; a batch
  that leaves it below the runner's levels ends the run before the next batch is sent, which keeps
  a batch after a script's `ROLLBACK` from running outside the transaction. Before any transaction
  opens, the server reads every trigger in the database and every server-level trigger (disabled
  ones included), every procedure the script calls by name and every procedure those call, at any
  depth, and refuses the script when any holds its own transaction control, dynamic SQL or a call
  named with a database part, when a name it reaches is a synonym, a CLR or extended procedure or
  no module in the database (unless the script creates it), and when the write login lacks `VIEW
  DEFINITION` on the database, `VIEW ANY DEFINITION` on a server with server-level triggers (every
  engine but Azure SQL Database; it lets the login read module definitions in every database), or
  a definition cannot be read (an encrypted or CLR module). Each batch has
  a timeout and the run a total bound; nothing is retried, and the connection is discarded at the end.
- **Outcomes.** A refusal before the first script batch changes nothing. Once a batch is sent,
  every failure is `unknown`, a dry run's included, matching amendment F. A dry run that finishes
  returns `rolled-back` and a token.
- **The token.** It binds SHA-256 of the exact script, the environment, the database, the server
  `expect` names, the write login and the environment's config; single use, memory only, and
  expiring on a monotonic clock.
- **The signature.** Per batch: the log records each user database gained, from
  `sys.dm_tran_database_transactions` joined to this session's transactions (tempdb left out),
  error-free completion, and each result set's column names and row count. A commit sends `COMMIT`
  as its own round trip only when every count and shape equals the dry run's; otherwise it rolls
  back with `rolled-back-signature-mismatch` and both signatures. Log bytes are advisory. The match
  cannot see a change of values that writes the same number of records. Reading the view needs
  `VIEW SERVER PERFORMANCE STATE` on SQL Server 2022 and later, `VIEW SERVER STATE` before, a
  server-level grant that widens the write login: it can read every session's SQL text, and a
  script can carry what it reads out through an error message or the counts a dry run returns.
  Measured exclusion: an update writing a large
  `nvarchar(max)` value logged a different record count on commit, so such a commit rolls back;
  triggers, cascades, a minimally logged `SELECT ... INTO` and result sets beside writes matched.
- **Static refusals.** Before connecting: Unicode bidirectional control characters, four-part names, the `OPENROWSET` family, external REST,
  `EXECUTE` of system or extended procedures or of a name in a variable, synonyms for them, a call
  to a procedure named with a database part (the module check reads the target database only), `USE`,
  dynamic SQL, `WHILE` and `GOTO`, statements that cannot run in a transaction, distributed
  transactions, a `COMMIT` beyond the script's `BEGIN TRAN` count, transaction control in a module
  body, implicit transactions turned on, login and user impersonation outside a module body,
  server operations, and DBCC outside a read-and-check list or with `CLEAR` or `REPAIR_` options. In
  a batch, after its first `COMMIT` or `ROLLBACK` outside a module body, only `RAISERROR`, `THROW`,
  `PRINT`, `COMMIT` and `ROLLBACK` may follow until the batch ends, an allow-list. It is widened only
  by structure read around those statements: `BEGIN` and `END` bare or with `TRY` or `CATCH`,
  `ELSE`, and `IF` whose condition holds no statement and no `NEXT VALUE FOR`. Later batches rest on
  the runner instead: the extra level per `COMMIT` word keeps them inside its transaction, and the
  per-batch `@@TRANCOUNT` probe ends the run before the next batch when one falls below its levels.

Sources read on 2026-12-02:
[sys.dm_tran_database_transactions](https://learn.microsoft.com/en-us/sql/relational-databases/system-dynamic-management-objects/sys-dm-tran-database-transactions-transact-sql),
[GRANT Server Permissions](https://learn.microsoft.com/en-us/sql/t-sql/statements/grant-server-permissions-transact-sql),
[sys.dm_exec_sql_text](https://learn.microsoft.com/en-us/sql/relational-databases/system-dynamic-management-objects/sys-dm-exec-sql-text-transact-sql),
[ROLLBACK TRANSACTION](https://learn.microsoft.com/en-us/sql/t-sql/language-elements/rollback-transaction-transact-sql),
[DBCC SQLPERF](https://learn.microsoft.com/en-us/sql/t-sql/database-console-commands/dbcc-sqlperf-transact-sql),
[sys.server_triggers](https://learn.microsoft.com/en-us/sql/relational-databases/system-catalog-views/sys-server-triggers-transact-sql),
[Metadata visibility configuration](https://learn.microsoft.com/en-us/sql/relational-databases/security/metadata-visibility-configuration).

## Amendment J (2026-12-03): parity with the server this plugin replaces

Amends amendments B and D. By owner direction, a config must be able to reproduce today's server
exactly, so these rules follow it.

- **Certificate trust follows the host, not `local`.** `trustServerCertificate: true` is allowed
  when the environment's server is a loopback host (amendment B's test), with or without
  `local: true`, so a loopback tunnel keeps today's setting; a non-loopback host and `encrypt:
  strict` still refuse it. `local: true` alone still allows `read.validate: false`, `encrypt:
  optional` and `--no-approval` writes.
- **`expect` names a server name, an engine edition, or both.** Today's server takes writes when
  either is configured, so `expect` needs at least one of the two and every rule that requires
  `expect` accepts either; the first batch checks each one given, and a missing `@@SERVERNAME` never
  matches a configured name. A `local: true` environment that takes writes or scripts needs
  `serverName`: an edition alone does not tell one local server from another, and that environment
  can take `--no-approval` writes.
- **A project fence, `allowedProjectRoots`.** Today's server refuses a session whose project lies
  outside listed roots, so the config may list roots at the top level and per environment (the
  environment's list replaces the top-level one). The roots resolve through links once per config
  load or applied reload; a root that does not resolve is kept as its path text, as today's server
  compares every root, so it matches once that directory exists and the other roots keep working.
  Every call resolves the project directory and refuses with `project-not-allowed` before connecting
  unless the project lies inside one root. A fenced environment is not listed by `describe_environments`, and
  `apply_config` refuses while any environment of the config in force fences the project, served or
  not, or, with none in force, any environment of the new config would. Adding the key or dropping a
  root narrows and applies on the next call; adding a root or removing the key widens and waits for
  the next start (amendment D). The fence guards against running from the wrong project; it is not a
  security boundary against an agent that can rewrite the project's parent directory or links on the
  path.
- **Leaving `local` narrows.** By owner decision, a reload that turns `local` from true to false
  applies on the next call, like any removal under amendment D, so the environment loses every
  local-only relaxation at once: a `--no-approval` registration's unapproved writes and scripts to
  it are refused, and `read.validate: false` and `encrypt: optional` no longer apply. For that to
  apply alone, turning `read.validate` back on and leaving `encrypt: optional` narrow too, judged on
  each environment's merged value. Turning `local` on still widens and waits for the next start.

## Amendment K (2026-12-04): write and script defaults, keepText on reload, and master for list_databases

Amends section 2 and amendments D and F.

- **`defaults` carries write and script settings, never a switch.** `write.maxRows`,
  `write.confirmAbove`, `acceptedClients` and `audit.keepText` reach each environment with its own
  `write` block; `scripts.maxBytes`, `scripts.limits` and `audit.scripts.keepText` each one with its
  own `scripts` block. An environment's own value wins. `defaults` refuses `write.mode`,
  `write.auth`, `write.previewTokenLifetimeMs` and `scripts.mode`, so no default turns a tier on or
  names a principal. A reload judges each of these keys on every environment's merged value
  (amendment D), so a raised default widens every environment that takes it and waits for the next
  start, and a lowered one applies on the next call.
- **Turning `keepText` off narrows.** Reload classified any `audit.keepText` or
  `audit.scripts.keepText` change as widening. Turning either off now applies on the next call, and
  turning it on still waits. The tradeoff: audit lines keep less plaintext statement and script
  text sooner, which improves confidentiality, at a cost to tamper evidence, since whoever can write
  the config can cut the text later audit lines keep without a restart. That needs write access to
  the config file, which can already change what the server serves. To keep the cut itself on
  record, an applied change that turns a flag off writes one `text-dropped` audit line naming the
  environment, the flag and the fingerprint of the config in force, never statement text.
- **`list_databases` reads `master` on Azure SQL Database.** There a user database's
  `sys.databases` shows only itself and `master`, so the tool runs a second, fixed query against
  `master`, a name the server supplies, never the caller. The allow-list check on the `database`
  argument is unchanged; `master` does not join the allow-list, and no other tool reaches it. When
  the read login cannot read `master`, the result lists what the default database shows and says it
  is incomplete.

## Amendment L (2026-12-16): write before-images and retention

Amends amendments E and F (resolving [#21235](https://github.com/melodic-software/claude-code-plugins/issues/21235)).

- **Capture mechanism: typed batch-scoped table variable with server-added `OUTPUT ... INTO`.**
  For every `UPDATE`, `DELETE` and `MERGE` when an audit sink is configured (`INSERT` modifies no
  pre-existing rows), the server first describes the target's columns through
  `sys.dm_exec_describe_first_result_set` (`SELECT * FROM <target>`, preserving any leading `WITH`
  CTE and resolving `UPDATE`/`DELETE` `FROM` aliases) before opening a transaction. It declares a
  batch-scoped table variable (`@__sql_server_before`) with every column nullable, `timestamp` /
  `rowversion` mapped to `varbinary(8)`, `sysname` mapped to `nvarchar(128)`, CLR system types
  schema-qualified, and `IDENTITY` and computed-column definitions dropped; targets carrying
  deprecated `text`, `ntext` or `image` columns (forbidden by SQL Server in `OUTPUT deleted.*`) are
  refused before `BEGIN TRANSACTION`. The server splices `OUTPUT deleted.* INTO @__sql_server_before`
  (or `OUTPUT $action, deleted.* INTO @__sql_server_before` for `MERGE`, filtering to `UPDATE` and
  `DELETE` rows so `INSERT` actions emit no null before-image) into the prepared statement, re-verifying
  the token stream strictly; caller-written `OUTPUT` remains refused. Measured on a local SQL Server
  2022 Developer container (`mcr.microsoft.com/mssql/server:2022-latest`, running as a `db_datareader`
  and `db_datawriter` login): plain `OUTPUT deleted.*` failed with error 334 on enabled triggers,
  `SELECT TOP (0) * INTO` failed with error 8101 on `IDENTITY` (and fails on `rowversion`), and a
  separate pre-write `SELECT` cannot mirror free-form `UPDATE ... FROM`, `WITH ...`, `MERGE`, or
  unordered `TOP (expectedRows + 1)` row selection. Typed `@__sql_server_before` passed enabled `AFTER`
  triggers, `IDENTITY`, persisted and non-persisted computed columns, `rowversion`, cascading foreign
  keys, user-defined alias types, `hierarchyid`, views, synonyms, CTEs and mixed `MERGE`, adding
  3.07 ms mean overhead per write (4.13 ms vs 1.06 ms plain over 20 runs) with database collation and
  no temp-table cleanup on pooled connections. Both the capture `SELECT` and the verdict `SELECT`
  carry collision-avoided marker columns so preceding result sets emitted by `AFTER` triggers are
  discarded without affecting the captured rows or row budget, and the column-description probe uses
  its own column cap rather than the write data `rowCap`.
- **Storage, redaction and retention.** Before-images live in an owner-only `before-images` folder
  under `<audit.dir>/sql-server/` (mode 0700 on POSIX, owner+SYSTEM ACL on Windows, refused if
  symlinked or reachable by another user), one mode-0600 JSON file per write named
  `before-<UTC YYYY-MM-DD>-<pendingId>.json`, linked from the write's `outcome` audit line via
  `beforeImage` and `beforeImageRows`. Before serialization, non-null cells in columns whose name
  matches the redactor's password-key rule become `[redacted]`, and every other string cell passes
  through `redactor.redact` (registered password values plus the password-pattern backstop). Default
  retention is 30 days (`BEFORE_IMAGE_RETENTION_DAYS`), configurable via top-level
  `audit.beforeImageRetentionDays` (`BY_DEFAULT`; applies on config reload without opening a new
  audit log file). Expired before-image files matching `before-YYYY-MM-DD-<id>.json` are pruned at
  server startup and at most once per UTC day after `COMMIT` (never while write row locks are held),
  skipping symlinks and unrelated files.
- **Commit coupling: fail-closed (no durable before-image, no commit).** Between the write batch
  (which leaves the transaction open when `@affected = expectedRows`) and `COMMIT`, the server writes
  and `fsync`s the redacted before-image file. If persisting or syncing the file fails, the server
  sends `ROLLBACK TRANSACTION` instead of `COMMIT`, returning `audit-unavailable` once rollback is
  confirmed (or `unknown` if the rollback round trip fails). Writes whose row count mismatches
  (`rolled-back-count-mismatch`) roll back inside the write batch and write no before-image file.

Sources read on 2026-12-16:
[sys.dm_exec_describe_first_result_set](https://learn.microsoft.com/en-us/sql/relational-databases/system-dynamic-management-views/sys-dm-exec-describe-first-result-set-transact-sql),
[OUTPUT clause](https://learn.microsoft.com/en-us/sql/t-sql/queries/output-clause-transact-sql).

## Amendment M (2026-12-18): event-matched fail-closed check for unreadable server-level triggers

Amends amendment G's module check for server-level triggers (`sys.server_triggers`).

- **Query `sys.server_trigger_events` alongside `sys.server_triggers`.** The first module-check
  request emits server-level triggers as kind `S` joined to `sys.server_sql_modules` and
  `sys.server_trigger_events` (`t.name, t.type, m.definition, e.type_desc, e.event_group_type`),
  and groups event rows per server trigger. Any server trigger with a readable SQL definition
  continues through `moduleTransactionControl` and transitive callee inspection unchanged.
- **Closed-set, fail-closed matching for unreadable definitions.** AWS RDS SQL Server installs
  encrypted platform server triggers whose `sys.server_sql_modules.definition` is `NULL` even for
  logins holding `VIEW ANY DEFINITION`, subscribing strictly to atomic server, login, server role,
  credential, audit, extended-event, and database security/audit events. Instead of skipping by
  trigger name prefix or adding a check-weakening flag, a server trigger whose definition cannot be
  read is allowed only when all of its `sys.server_trigger_events` rows satisfy every condition:
  - at least one event row, every row holding a non-empty `type_desc` and `NULL`
    `event_group_type` (refusing event-group subscriptions, broad groups such as
    `DDL_DATABASE_LEVEL_EVENTS` or `DDL_EVENTS`, `LOGON`, and any event outside the explicit
    30-event closed set); and
  - no submitted script batch and no reachable module body (database triggers, readable server
    triggers, and transitively called procedures) tokenizes with a refusal or contains any
    statement or system procedure call (`GRANT`, `REVOKE`, `DENY`, `ALTER ROLE ... ADD MEMBER`,
    `ALTER SERVER ROLE`, `CREATE`/`ALTER`/`DROP` on `DATABASE`, `LOGIN`, `CREDENTIAL`, `SERVER ROLE`,
    `SERVER AUDIT`, `SERVER AUDIT SPECIFICATION`, `DATABASE AUDIT SPECIFICATION`, `EVENT SESSION`,
    `sp_addrolemember`, `sp_addsrvrolemember`, `sp_dropsrvrolemember`, and legacy login procedures)
    that could fire any subscribed event of that trigger.
- **Object diagnostics.** Module-check refusals name the offending object kind (`server trigger`,
  `trigger`, or `procedure`) and object name.

Sources read on 2026-12-18:
[sys.server_trigger_events](https://learn.microsoft.com/en-us/sql/relational-databases/system-catalog-views/sys-server-trigger-events-transact-sql),
[DDL Events](https://learn.microsoft.com/en-us/sql/relational-databases/triggers/ddl-events).
