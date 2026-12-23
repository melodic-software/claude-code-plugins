# sql-server

Read-only access to SQL Server-family databases (a local SQL Server container, Azure SQL Database)
for agents. The design is [ADR 0086](../../docs/adr/0086-bound-the-sql-server-read-tier-by-a-read-only-principal-and-fixed-registrations.md).

This release ships the versioned config schema, its loader, the single-statement reject list, the
stdio MCP server with its ten tools, the executor that runs each call on SQL Server through
`tedious`, the `setup` skill that checks a config and registers its environments, and four
usage skills (`choose-environment`, `query-safely`, `write-rows` and `run-scripts`), which the
server also serves over MCP as `skill://` resources. A registration is read-only unless it opts in
to [writes](#writes), which a person approves on every call. The plugin is off by default.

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
3. Run `/sql-server:setup check --config <path>`, then `/sql-server:setup init --config <path>`.
   `init` installs the server into the plugin's data directory, which keeps its path across
   plugin updates and keeps one previous copy for `rollback`, then prints one `claude mcp add`
   command, per shell, for one registration (`sql-server` unless you pass `--name`) with one
   `--environment` per environment and `--data-dir`. You run that command: setup never runs a
   registration that reaches further than the one stored. The command names each credential by
   reference, `--env 'NAME=${NAME}'`, never by value (the variables of every read and write
   principal; for a `command` reference, the names its `allowedEnv` lists), adds `--write` when an
   environment takes writes or scripts, and adds `--no-approval` only when you ask for it and every
   write-enabled environment declares `local: true`. Project scope is refused, because the agent
   can edit the repository; for local scope, change `--scope user` in the printed command.

The setup actions are one script you can run on its own. From a checkout of this repository:

```bash
node plugins/sql-server/skills/setup/scripts/check-setup.mjs --help
node plugins/sql-server/skills/setup/scripts/check-setup.mjs check --config <path> [--environment <name>] [--data-dir <dir>] [--connect] [--effective] [--strict]
```

`check` prints one PASS, FAIL, WARN or INFO row for the registration and the node it runs, the
config, the server copy, any widening a running server holds, each environment, each credential
(by variable or helper command, never its value), each unresolved pending audit record, and
whether an Edit deny rule covers each file that controls the registration's reach. It exits 1 when
a row fails, as it does for a config with a literal password, and changes nothing; `--strict` also
fails on a WARN. `--connect` signs in to each environment as each principal with read statements
only, and fails a read principal that can change data or any principal that can open a database
outside the allow-list.

`--effective` adds, after the rows, one line per environment, `EFFECTIVE  <env>: <json>`, holding
its settings after `defaults` are merged: server and port, databases and default database, `local`,
read mode and validation, `expect`, write mode and ceilings, script mode and limits, accepted
clients, audit text flags, every limit and the connection settings. A secret reference is never
printed and `caFile` shows only as set or not. Each line is one JSON object, so two configs diff
with `grep '^EFFECTIVE'` over each output.

A change to the config of a registered server goes through the `apply_config` tool: `diff` shows
it, `apply`, `add-environment`, `edit-environment` and `remove-environment` print the tool's
arguments, and nothing is written until the approved call. `apply_config` applies only narrowing
changes; a widening change (a new environment, server, port, TLS setting or secret reference) is a
hand edit of the config file and a restart, and setup prints that instead. With no registration naming the
config, those actions write it directly once rerun with `--yes`, keeping the replaced text as
`<config>.previous` for `rollback --target config`. A plain `claude plugin uninstall` removes the
plugin's data directory and with it the server copy every registration names; uninstall with
`--keep-data` to keep it. `check` fails a registration whose server is missing.

A plugin update does not refresh the server copy; `init --yes` does, on each OS that runs the
registration. At start, a server running the data directory's copy reads the installed plugin
version from `installed_plugins.json` (the user-scope record, else a lone record). When the two
differ it writes one stderr line, `event=server-copy-<state>`, and `describe_environments` adds
`serverCopy`: `state` (`older`, `newer`, `other-version`, `no-version`, or `rolled-back` when
`server.previous` holds the plugin version), `running`, `plugin`, and `next`, the command that
refreshes the copy (for a rollback, how to return to the plugin version). Matching versions add
nothing.

Optional per-environment gate: every data tool takes an `environment` argument, so a consumer
[PreToolUse hook](https://code.claude.com/docs/en/hooks#pretooluse) with the matcher
`mcp__sql-server__.*` can read `tool_input.environment` and answer `ask` or `deny` for the
environments it names (for example, ask before any call to a production environment). The plugin
ships no such hook; it is yours to write in your own settings.

## The server

One process serves one registration over stdio:

```bash
node plugins/sql-server/src/launch.mjs --config <path> --environment <name> [--environment <name> ...] [--write] [--no-approval] [--data-dir <absolute path>]
```

The `--environment` values are the registration's allow-list: each names an environment of the
config, one server and its database allow-list. A launch line with one `--environment` serves that
one environment, as it always has. `--data-dir` names the directory that holds the
[last-known-good cache](#the-last-known-good-cache) and the [reload state](#config-reload); a
relative path is a usage error. `--no-approval` removes the approval flag from `write`,
`script_dry_run` and `script_commit` only when the registration passes `--write` and every allowed
environment that takes writes declares `local: true` in the config in force at start; otherwise the
flag stays, and one stderr line names each reason. It never removes the flag from `apply_config`.
Every registration exposes the same ten tools, whatever its allow-list and whether or not it passes
`--write`, `--no-approval` or `--data-dir`, and `tools/list` returns the same list every time, a
config reload included; only a valid `--no-approval` changes the `_meta` of `write`,
`script_dry_run` and `script_commit`. The `tools` capability declares `listChanged` false.

| Tool | Arguments | Returns |
| --- | --- | --- |
| `describe_environments` | none | Each allowed environment's database names and patterns, default database, read mode, `local`, whether reads go through the reject list, write and script modes, and the limits in force, with the write limits under `write.limits` when the environment takes writes; the `fingerprint` of the config in force; and `serverCopy` when the server copy it runs differs from the installed plugin |
| `query` | `sql` (one `SELECT`, optionally led by `WITH`), `environment`, `database` | The rows |
| `list_databases` | `environment` | `databases`: the names on the environment's server its allow-list admits, sorted; `complete`, false with a `reason` when the server may hold more: the row cap stopped the list; off Azure SQL Database, the login holds none of `ALTER ANY DATABASE`, `VIEW ANY DATABASE` or `CREATE DATABASE` in `master`; on Azure SQL Database, where it reads `master`, the login cannot sign in to `master`. A list read from `master` on Azure SQL Database counts as complete: there `sys.databases` holds every database on the server ([Remarks](https://learn.microsoft.com/en-us/sql/relational-databases/system-catalog-views/sys-databases-transact-sql#remarks)), and the `public` role's default `VIEW ANY DATABASE` shows them to every login ([Permissions](https://learn.microsoft.com/en-us/sql/relational-databases/system-catalog-views/sys-databases-transact-sql#permissions)). The plugin does not check that permission there, so a login without it, or an offline database a low-privileged login cannot see, still reads as complete. It runs in the default database, so an environment without one refuses it |
| `list_objects` | `environment`, `database`, `schema`, `schemas` (1 to 50 names, plus `schema` when given; duplicates dropped) | Schemas, tables and views, in the named schemas when either is given |
| `describe_object` | `name`, `schema`, `environment`, `database` | Columns, keys and indexes |
| `preview_write` | `name`, `schema`, `environment`, `database`, and `sql` with `expectedRows` | The triggers on a table, the foreign keys that cascade from it, and the triggers on each table a cascade reaches; given `sql` and `expectedRows`, a `previewToken` when `write.confirmAbove` asks for one |
| `write` | `sql` (one `INSERT`, `UPDATE`, `DELETE` or `MERGE`, optionally led by `WITH`), `expectedRows`, `environment`, `database`, `previewToken` | `outcome` `committed` and the row count; refused without `--write` |
| `apply_config` | `configText`, `expectedFingerprint` | Writes `configText` over the config file when the file's fingerprint is still `expectedFingerprint`; refuses a change that widens the config in force (`config-widening`); returns by pointer the narrowing keys that apply on the next call, any environment the change closes until the next server start, and the new fingerprint |

`environment` is optional on a registration that serves one environment. On one that serves more,
every tool refuses a call that leaves it out, naming the allowed set, so what a person approves
names where it runs. `database` is optional for reads, which run in the environment's default
database; `write` must name it when the environment allows more than one database (a pattern
counts as more than one). An environment or database outside the allow-list is refused before
any connection opens, and a call cannot name a server. The one connection to a database the
allow-list need not name is `list_databases` on Azure SQL Database, which reads `sys.databases` in
`master` with fixed SQL that takes no caller input. Under `impersonated-reader` that read runs as
`read.reader` too, so the call fails when that user does not exist in `master`. A refusal or a failed call comes back as a
tool error (`isError: true`) whose text is the reason, then one JSON line holding a stable `code`
from the table below, the `environment` when one was resolved, the `phase` for `busy`,
`database-unavailable`, `timeout` and `unreachable`, and a `next` step. `structuredContent` holds the same fields and the reason as
`message`. A `write` that does not commit carries its outcome as the code (see [Writes](#writes)),
and `auditFailed: true` when the audit sink could not record that outcome.

### Outcome and refusal codes

| Code | Next step |
| --- | --- |
| `audit-unavailable` | set audit.dir to an existing directory outside the project that this user can write, or fix the cause the message names; nothing was sent |
| `auth-failed` | check that the login the config names exists, is enabled and that its secret reference yields its current password; for entra-default, sign in again with the credential source it uses |
| `busy` | every connection the environment allows was in use for the whole time budget; retry, or raise connection.poolMax or limits.wallClockMs |
| `client-not-accepted` | the environment's acceptedClients does not list this client's name; use a listed client, or change acceptedClients |
| `committed` | nothing to do: the write committed |
| `config-fingerprint-mismatch` | the config file changed since its fingerprint was read; take the current fingerprint from a result's configHeld or configInvalid note when it carries one, else from describe_environments, rebuild the change on the current file, and apply it again |
| `config-invalid` | fix the config file the message names; the fix's narrowing keys apply on the next call and its widening keys wait for the next server start, and a first valid config after an invalid start waits whole |
| `config-widening` | apply_config writes only changes that narrow the config in force; a person makes a widening change in the config file by hand and restarts the server (an /mcp reconnect), and when the widening named is a hand edit already in the file and waiting for that restart, restarting first lets the narrowing change apply |
| `database-not-allowed` | use a database the environment allows; describe_environments lists its names and patterns |
| `database-required` | name the database in the database argument; describe_environments lists what the environment allows |
| `database-unavailable` | the database does not exist, is unavailable, or cannot be opened by this login; check list_databases, or wait and retry if the database is temporarily unavailable |
| `environment-closed` | a config change closed this environment, so it refuses every call until the next server start; an /mcp reconnect serves it from the config file again, and other environments are unaffected |
| `environment-not-allowed` | use an environment from the allow-list; reaching another takes a registration a person makes |
| `environment-required` | name one of the allowed environments in the environment argument; describe_environments lists them |
| `expected-rows-above-max` | split the write so each call expects no more rows than the environment's write.maxRows |
| `failed-before-send` | nothing reached the database; fix the cause the message names and retry |
| `identity-drift` | the connection runs as a login other than the one it signed in with, so it was discarded and nothing was sent; retry, and if it repeats, report the message and the server log |
| `internal` | the server hit an unexpected error; retry once, then report the message and the server log |
| `invalid-arguments` | match the tool's input schema |
| `lock-timeout` | another session held a lock past limits.lockTimeoutMs; retry later or read less |
| `policy-error` | the policy check failed, so the call was refused; report the message |
| `preview-token-expired` | the preview token is past its lifetime; run preview_write again |
| `preview-token-mismatch` | a preview token is good once, for the environment, database, sql and expectedRows it was issued for; run preview_write again for this write |
| `preview-token-required` | run preview_write with the same environment, database, sql and expectedRows, and pass the previewToken it returns; the environment's write.confirmAbove asks for one above it |
| `project-not-allowed` | start the session from a project directory inside one of the environment's allowedProjectRoots; changing that list is a config change a person makes |
| `refused` | the call was refused before its statement ran and changed nothing; read the message for the rule |
| `refused-identity` | the server is not the one the environment's expect block names; check the config's server and expect |
| `result-too-wide` | select fewer or shorter-named columns, or raise limits.maxResultChars |
| `rolled-back` | the write rolled back and changed nothing; read the message, then retry |
| `rolled-back-count-mismatch` | the write affected a different row count than expected and rolled back; check the WHERE clause |
| `rolled-back-signature-mismatch` | the script changed something its approval did not cover and rolled back; preview it again |
| `script-refused` | rewrite the script so the rule the message names accepts it; nothing was sent |
| `script-token-expired` | the script token is past its lifetime; run script_dry_run again |
| `script-token-mismatch` | a script token is good only for the script, environment, database, server, login and config of its dry run; run script_dry_run again |
| `script-token-reused` | a script token is good once; run script_dry_run again |
| `script-token-unknown` | run script_dry_run for this script and pass the token it returns |
| `scripts-not-opted-in` | run scripts on an environment that sets scripts.mode approve, from a registration started with --write |
| `server-error` | the server answered with an error; read the message, fix the statement or the name it gives, and retry |
| `statement-refused` | rewrite the statement so the reject list accepts it |
| `statement-too-long` | shorten the statement to the environment's limits.maxStatementChars or less; describe_environments gives the cap in force |
| `timeout` | the call ran past its time budget in the phase it names; retry, or raise the limit for that phase |
| `tls` | the TLS handshake failed; check connection.encrypt, connection.caFile, connection.hostNameInCertificate and the server certificate |
| `unknown` | whether the write committed is not known; read the table before trying again |
| `unreachable` | the server could not be reached; check that it is up and the server and port in the config, or wait for the breaker to retry |
| `write-not-opted-in` | run the write from a registration started with --write on an environment whose write block names a write login |

`phase` names where a call stopped: `queue` (waiting for a connection), `secret` (resolving the
credentials), `connect`, `execute`, or `breaker` (the environment's breaker held the call off). A
`command` secret helper that runs past its timeout ends the call with `timeout` in the `secret`
phase; any other helper failure is `auth-failed` there, and its message names the reference's
config pointer and the provider's error code (see [Secret references](#secret-references)).
No call returns `rolled-back` as an error: a dry run's normal result is `rolled-back`, and a write whose batch the server answers with an error
reports `unknown`, since a trigger can commit before the error.

### Cancellation

A client cancels a `tools/call` with `notifications/cancelled` naming the request's `id`; no `_meta`
is needed, and a cancel for an unknown or finished request is ignored. A cancelled call's response
is never written. A queued call leaves the queue; a running read or catalog read has its request
cancelled at once and its connection closed. A `write` whose batch was already sent is not
interrupted: it runs to its own end, and one stderr line records the cancel. When stdin closes, the
calls still in flight get a short grace to answer and are then cancelled, so the process exits
promptly. The server never sends `notifications/cancelled` itself.

A config that is missing, cannot be parsed or breaks a rule when the server starts does not stop
it: the server starts with no environment, keeps the same `tools/list`, and refuses every call
with `config-invalid`, naming the file and the first problem in a `configInvalid` note that also
carries the file's fingerprint when it could be read. A bad launch line (a missing
`--config` or `--environment`, an unknown argument) exits 2.

### Config reload

The server notices a change to its config file on the next call, with no reconnect: each call
compares the file's modification time, change time and size with the last read (a read close to
the file's modification time is repeated, so two writes in one clock tick are both seen), and a
directory watch with a poll fallback marks the file changed between calls. Only bytes with a new
fingerprint are parsed and checked again, with the same real-path, outside-the-project,
literal-secret, schema and cross-key checks as at start. Each call runs on the config in force when
it starts and finishes on it.

A valid change is compared with the config in force, key by key. Narrowing keys apply on the next
call; widening keys, including any key the server does not classify as narrowing, wait for the next
server start (an `/mcp` reconnect or a new session), each named. So an edit that revokes writes to
one environment and adds a database to another revokes the writes at once and holds the database.
The config put in force is the config in force with each narrowing key taken from the file, checked
against the config in force before it applies, and it is never wider than the config in force. For
databases and limits it is never wider than the file either:

- A `databases` edit that drops names applies on the next call, even when it moves the default
  database or leaves one name where there were several; one that also adds names applies the
  removal and holds the addition. Adding a name or a pattern waits, and so does a reorder alone that
  moves the default.
- A removal that would leave nothing to serve closes its environment: a `databases` list that keeps
  no name of the one in force (a renamed single database, say, or `["app"]` replaced by `["app*"]`,
  since the server never infers that a pattern covers a name), or an edit that keeps no environment
  in force (every environment replaced). From the next call until the next start, every tool call
  to a closed environment, reads included, refuses with `environment-closed`, naming the reason and
  that a restart resolves it; other environments are unaffected, and the added names or
  environments wait like any addition. A later edit never reopens a closed environment, even one
  that restores its old list; only the next start does.
- Where a call that names no database runs never moves before the next start. When the edit removes
  the default database in force, a call in that environment that names no database refuses with
  `database-required`, naming the reason, until the next start; a call that names an allowed
  database runs. When the environment allowed more than one database at start, a write still names
  its database.
- A limit is judged on each environment the key feeds, so lowering it in one environment applies
  while raising it in another in the same edit waits. A limit key that raises some environment
  against the file still applies when, with the held keys kept, it raises none: a lowered default
  whose only raise comes from another environment's removed override, which waits.
- The write and script settings `defaults` can carry are judged the same way, on what each
  environment that takes them gets after the merge: a raised `maxRows`, `confirmAbove`,
  `scripts.maxBytes` or script limit, an added client in `acceptedClients` or a removed list, and
  `keepText` turned on each widen; the opposite narrows. A default change reaches only the
  environments with that tier's block that do not set the key themselves, and a default lowered
  in the same edit that removes an environment's own lower value applies while that removal waits.
  When an applied change turns an environment's `audit.keepText` or `audit.scripts.keepText` off,
  the audit directory gets one `text-dropped` line naming the environment, the flag and the
  fingerprint of the config now in force, never statement text; with no audit directory, or one
  that cannot record, a stderr line (`event=audit-text-dropped-not-recorded`) says so.
- Leaving a local-only relaxation narrows: `local: true` removed, `read.validate: false` turned
  back on, and `connection.encrypt: optional` replaced, each judged on what the environment gets
  after the defaults merge. Entering one widens, and so does any other `encrypt` change.

Two cases stay wider than the file until the next start. A `wallClockMs` an environment derives
from `requestTimeoutMs` plus `connectTimeoutMs` stays above the file's while a key it derives from
waits: a lowered `connectTimeoutMs`, whose direction is not classified, or a removed defaults
`wallClockMs` that raises another environment. And when the narrowing keys alone would not make a
valid config, the whole change waits. A narrowing key that would widen access without a widening
key held beside it waits with it. A first valid config after a start on an invalid one waits whole.
While a key is held, every tool result carries `pendingWidening`, the pointer of each widening key,
and a `configHeld` note naming them and, under `narrowingHeld` with a `reason`, any narrowing key
held with them. While an environment is closed, `configHeld` also names it under `closed` with its
reason, `describe_environments` lists it under `closed` instead of among the environments it
serves, the `apply_config` result names it under `closed`, and the closing pointer applies with the
rule `environment-closed`. A reload never adds an environment the launch line does not name.

A config file that turns invalid after a valid start keeps the config in force for reads: every
result carries a `configInvalid` note with the file, its first problem, the generation in force and
the fingerprint of the file on disk, and `write` refuses with `config-invalid` until the file is fixed. Each reload attempt writes one
stderr line naming the generation, the outcome (`applied`, `partial` when narrowing keys applied
and others are held, `held`, `invalid` or `unchanged`), the keys or the reason, and under `closed`
each environment closed until the next start, never a value.
`describe_environments` reports the fingerprint of the config in force: the file's while the file
is in force, and, while only part of a change applied, `configFingerprint` of that config, which no
file holds. When a change removes an environment, its calls refuse at
once; when it changes an environment's server, port, databases, principal or TLS settings, that
environment's open connections take no new call and close when their calls end, and its remembered
secrets are dropped.

With a data directory (`--data-dir`, else `CLAUDE_PLUGIN_DATA`), the held keys and closed
environments are also written to `reload-state.json` there (the fingerprint in force, the widening
pointers as `pending`, empty when only an environment is closed, any held narrowing pointers as
`narrowingHeld`, each closed environment's name under `closed`, and since when), owner-only on POSIX
(on Windows it takes the data directory's permissions), so another process can report it. Each
reload attempt rewrites the file, keeping it while any environment is closed even with nothing
pending, and removes it when nothing is held or closed; a start does not touch it, so after a
restart it still describes the previous process until the first reload attempt.

Known issue: because a start leaves the file alone, it can outlive the restart that applied what it
lists, and setup's check then reports a widening as still held, or an environment as still closed,
when it is already in force or open again. The file is for reporting only: the server never reads
it, so it changes nothing the server allows. Registrations that share a data directory also share
the file. Keying it per registration is a follow-up.

`apply_config` is setup's path for writing the config. It takes the whole new file as
`configText` and the fingerprint of the file the change was made from: the `configHeld` or
`configInvalid` note's fingerprint while a result carries one (the file on disk then differs from the
config in force), otherwise the one `describe_environments` reports; `fileFingerprint` in
`src/kernel/session/config-fingerprint.mjs` computes it from the file's bytes. It writes nothing
unless the text parses and passes every check, no key of it widens the config in force
(`config-widening`; with no config in force every config widens), and the file's fingerprint
still matches; then it
writes a temporary file beside the config and renames it over, and the next call reloads it under
the rules above. The rename keeps the file's POSIX mode; on Windows the new file takes its
directory's inherited permissions, so a permission set on the file alone is lost. It reaches no database, runs while the
file on disk is invalid so a bad file can be fixed through it while a config is in force, and carries the approval flag on every
registration, `--no-approval` included.

### Protocol revisions, annotations and skills

The server answers the stateless 2026-07-28 MCP protocol (`server/discover` and per-request
`_meta`) and the `initialize`-based 2025-11-25 protocol, with the same `tools/list` in both. A
successful call returns its result as JSON text only, with no `structuredContent`. Annotations mark
the six tools that reach no write `readOnlyHint` and `write`, `script_dry_run`, `script_commit`
and `apply_config` `destructiveHint`; they are hints a client may ignore, and the approval flag on
those four stays the control. `query`, `list_objects` and
`describe_object` declare `anthropic/maxResultSizeChars` at the default `limits.maxResultChars`
(50000), which exempts them from `MAX_MCP_OUTPUT_TOKENS`, so a `query` result within that default
bound stays inline; `list_objects` and `describe_object` have no character bound of their own.

The server also serves the plugin's instruction-only skills as `skill://<name>/<path>` resources
through `resources/list` and `resources/read` in both revisions, and through `skills/list` and
`skills/get` under the MCP Skills Extension, which it declares in 2026-07-28 discovery. A skill
directory is served when it holds only Markdown files and its `SKILL.md` frontmatter stays in the
served subset. The setup skill is excluded by name, because it runs scripts on the person's
machine, so it is never served or reported. Any other directory that breaks a rule is skipped with
one stderr line naming it and the rule. Over MCP a served skill is named
`<registration>:<skill>`, and each registration serves its own copy beside the plugin skill, so the
skills name each other by bare skill name. On 2026-07-28, `server/discover`, `tools/list`,
`resources/list`, `resources/templates/list`, `resources/read`, `skills/list` and `skills/get`
results carry fixed `ttlMs` and `cacheScope` cache hints, the same on every registration;
2025-11-25 results carry none.

## Writes

The write tier is off by default. A registration opts in with `--write`, and its environment must
hold a `write` block naming a write principal: a second login or Entra identity, separate from
the read principal in `auth` (see [Config](#config)). The read tools keep connecting as the read
principal. Without `--write`, `write` refuses every call before it connects. The setup skill's
registration command adds `--write` when an environment's `write` or `scripts` mode is not off,
and forwards the write principal's variables along with the read principal's. An `entra-default`
write identity needs no `--env` entry: its `clientId` comes from the config.

- **Approval on every call.** `write` carries `_meta["anthropic/requiresUserInteraction"]: true`, so
  Claude Code shows its permission prompt on every call in every permission mode, and no allow rule skips
  it. In `dontAsk` mode Claude Code denies the call, and a `--permission-prompt-tool` cannot approve it.
  `script_dry_run`, `script_commit` and `apply_config` carry the same flag; the six tools that reach no
  write stay unflagged. The one exception is a valid `--no-approval` (see [The server](#the-server)):
  every allowed environment that takes writes declares `local: true`, so the flag is dropped from `write`,
  `script_dry_run` and `script_commit` (never from `apply_config`), and a write to an environment whose
  config in force no longer declares `local: true` is refused (`write-not-opted-in`). Removing `local:
  true` from an environment narrows, so it applies on the next call: from then on the environment takes no
  write without approval, its reads go through the reject list, and its login is sent with TLS, since the
  file can hold none of those without `local`. Setting `local: true` widens and waits for the next start.
  A write without approval is also refused (outcome `refused`) while the server has any linked server,
  since a four-part name, a synonym or a remote query could carry it off the local server; the check reads
  `sys.servers` as the write login, which sees every linked server unless its public login mapping was
  removed. The flag only asks the client to prompt: a client may ignore it, leaving only `--write` and the
  write principal's grants, and an SDK or IDE handler that approves every request also approves writes,
  scripts and config changes. Take remote writes only where a person answers the prompt.
- **The server bounds the rows.** The server adds `TOP (expectedRows + 1)` right after the
  statement's `INSERT`, `UPDATE`, `DELETE` or `MERGE`, so a statement whose predicate matches more
  rows touches at most one more than `expectedRows` before it rolls back. A `TOP` the statement
  carries itself is refused, since it could change that bound; a `TOP` inside a subquery or the
  source `SELECT` of an `INSERT` stays. This applies to every `write` block, with or without
  `write.mode`. A `MERGE` counts the rows of all its actions together. Rows a trigger or a cascading
  foreign key changes are neither bounded nor counted.
- **COMMIT on its own round trip.** The write batch runs the statement in a transaction, reads
  `ROWCOUNT_BIG()`, rolls back when it differs from `expectedRows`, and returns the count; `COMMIT`
  follows as a separate round trip that sends nothing when the batch rolled back. Both follow the
  same per-call guards as a read and precede the same `@@TRANCOUNT` check. No transaction stays
  open while the prompt waits. The batch first refuses (outcome `refused`) while the database holds
  any enabled `INSTEAD OF` trigger for the statement's action (any action for `MERGE`): such a
  trigger runs in place of the statement, so neither the bound nor the count would describe what
  changed.
- **Outcomes.** A `write` that commits returns `outcome: committed` and `rowCount`. Every other
  outcome is the error's code: `refused-identity`, `busy` or `failed-before-send` when the write
  batch was never sent; `refused` when one of the batch's checks stopped it before the statement
  ran; `rolled-back-count-mismatch` naming both counts; and `unknown` for anything else after the
  batch was sent (a server error in the batch, since a trigger can commit before the error ends it,
  a killed session, a timeout, a lost connection, a verdict cut by `rowCap`, any failure in the
  `COMMIT` round trip). After `unknown`, read the table before trying again. A write is never sent twice.
- **The write reject list.** It accepts one `INSERT`, `UPDATE`, `DELETE` or `MERGE`, optionally
  led by `WITH`, and refuses every other statement kind, a second statement (a `SELECT` after
  `INSERT ... VALUES` included), transaction control, `SELECT ... INTO`, `OUTPUT`, `OPENROWSET`,
  `OPENQUERY` and `OPENDATASOURCE`. It lexes the statement once more in strict mode before adding
  the bound, which refuses text the first pass accepted only loosely. Like the read list it is a
  heuristic; the write principal's grants bound what a write can change. `expectedRows` is at most
  2147483647.
- **Audit.** With a top-level `audit.dir`, each write appends a pending line, synced to disk before
  the write is sent, and an outcome line after, to an owner-only JSON-lines file in the `sql-server`
  folder the server makes in that directory (one file per process and day). The folder is made
  owner-only before any file is opened in it: mode 0700, refused on POSIX when another user owns it
  or it is open to others, and on Windows open to the user and SYSTEM only, as the last-known-good
  cache is; each file is mode 0600 and, on Windows, owner-only too. The configured directory itself
  is never changed. A line holds the
  environment, database, tool, statement kind, expected and actual rows, the expect identity, the
  outcome and the SHA-256 digest of the statement's shape with every literal replaced by a
  placeholder. The digest identifies the statement's shape, not its values, and it is not
  anonymization: names and structure stay. The statement text is kept only where the environment
  sets `audit.keepText: true`, and it can hold row values. A write to an environment without
  `local: true` is refused (`audit-unavailable`) while no audit directory is set, while the
  directory is missing or inside the project, or when the pending line cannot be written and
  synced; nothing is sent then. When only the outcome line fails, the result carries the true
  outcome and `auditFailed: true`, and the pending line stays. At start, the server writes one
  stderr line (`event=audit-unresolved`, the environment, id and time) for each pending line no
  outcome closes, from any process writing to the directory. For every `UPDATE`, `DELETE` and
  `MERGE` when an audit directory is configured (`INSERT` modifies no pre-existing rows), the server
  captures the affected target rows before the write via a server-added `OUTPUT ... INTO` into a
  typed batch-scoped table variable (describing the target columns beforehand so enabled `AFTER`
  triggers, `IDENTITY`, computed and `rowversion` columns all succeed; caller-written `OUTPUT` stays
  refused). Before sending `COMMIT`, the server redacts the captured rows (non-null cells in
  password-named columns become `[redacted]`, and every other string cell runs through the full
  registered-value and password-pattern redactor) and writes and syncs one owner-only JSON file
  under `<audit.dir>/sql-server/before-images/before-<UTC date>-<pendingId>.json`, linked from the
  write's `outcome` audit line via `beforeImage` and `beforeImageRows`. Because before-images hold
  full pre-write row values (which may include sensitive business data or PII outside password
  columns and credential patterns), files are kept owner-only and bounded by retention. Persistence is
  commit-coupled: if the before-image cannot be written and synced, the server rolls the transaction
  back instead of committing and fails with `audit-unavailable` (or `unknown` if the rollback itself
  fails); a write that rolls back on row-count mismatch writes no before-image. Before-image files
  older than `audit.beforeImageRetentionDays` (default `BEFORE_IMAGE_RETENTION_DAYS`, 30 days) are
  pruned at server start and at most once per UTC day after a write commits; audit JSONL files
  themselves are not pruned.
- **Stats.** With a top-level `stats.dir`, each tool call appends one line, best effort and never
  waited on, to an owner-only JSON-lines file in a `sql-server` folder there, made as the audit
  folder is: the tool, environment, client name, outcome,
  duration, row count and truncation, never SQL text. A failed line is dropped with one stderr line.
- **Larger writes.** `write.maxRows` refuses a `write` expecting more rows before it connects.
  Above `write.confirmAbove`, a `write` needs the `previewToken` that `preview_write` returns when
  given the same `sql` and `expectedRows`: the token is held in memory, good once, for that
  environment, database, statement and count, until `write.previewTokenLifetimeMs`.
  `preview_write` is a read-class tool by design: it runs as the read principal and carries no
  approval flag, so its token approves nothing. The token only binds what a later `write` must
  match, and that `write` carries the approval. A write refused before it is sent, for a missing
  audit directory or an audit line that cannot be written, leaves the token unspent.
- **Accepted clients.** `acceptedClients` refuses a `write` from a client whose self-reported
  name (`clientInfo.name`, sent per request on 2026-07-28 and at `initialize` on 2025-11-25) it
  does not list, or that reports none. Any client can report any name, so this is a heuristic,
  never a control.
- **Preview first.** The row-count check counts only the target table's rows, not the rows a
  trigger or a cascading foreign key changes. Call `preview_write` on the target table before
  `write`. It runs as the read principal and lists only what that principal can see, so a trigger
  or foreign key on a table it cannot see is missing from the preview.

## Scripts

`script_dry_run { scriptText, environment?, database? }` runs a T-SQL deployment script and rolls
it back; `script_commit { scriptText, token, environment?, database? }` runs it again and commits only
when it did the same thing. Both are write-class tools: they need `--write`, a write block whose mode
is not `off`, `scripts.mode: "approve"` and `expect` on the environment, and they run as the write
login. Both carry the approval flag and `destructiveHint`; a valid `--no-approval` drops the flag on
both, as on `write`, and a script that runs without approval is refused while the server has a
linked server.

**A dry run is not free.** It runs every statement for real inside a transaction it always rolls
back: it takes and holds locks while it runs, fires triggers, and consumes identity and sequence
values, which stay consumed. It cannot undo anything outside the transaction.

**How a run goes.** The server splits the script on `GO` lines and checks every batch before it
connects (the static rules below). It then reads the definitions of every trigger in the database
and every server-level trigger (with its subscribed events from `sys.server_trigger_events`),
disabled ones included, of every procedure the script calls by
name, and of every procedure those call, at any depth. It refuses the script if any holds its own
`COMMIT`, `ROLLBACK`, `BEGIN TRAN` or `SAVE TRAN`, dynamic SQL (`EXEC (...)` or `EXEC @name`), or a
call to a procedure named with a database part, and when a name it reaches is a synonym, a CLR or
extended procedure, or no module in the database at all (a missing, system or temporary name)
unless the script creates that procedure. For a server-level trigger whose definition cannot be read
(such as an encrypted platform trigger on AWS RDS SQL Server), the check fails closed unless every
subscribed event is an atomic event (no `event_group_type` and no broad group such as `DDL_EVENTS`,
`DDL_DATABASE_LEVEL_EVENTS` or `LOGON`) in the closed set of modeled server, security, audit and
extended-event DDL events and no submitted batch or reachable module body can fire any of them. A call the script itself makes to a procedure named with
a database part is refused before connecting, since the check reads the target database only. It opens two
transaction levels plus one for each `COMMIT` word in the script, so no `COMMIT` the script runs,
whichever `BEGIN TRAN` an `IF`, an error or a `RETURN` skipped, can commit the runner's outermost
transaction, and sends each batch as its own request. Before the
first batch and after each one, a probe request sets `XACT_ABORT ON`, `IMPLICIT_TRANSACTIONS OFF`
and the script lock timeout again, and reads `@@TRANCOUNT` and this session's log record count per
database from `sys.dm_tran_session_transactions` and `sys.dm_tran_database_transactions`. A batch
that leaves `@@TRANCOUNT` below the runner's levels ends the run. The connection is discarded when
the call ends, so no transaction stays open while a person decides whether to commit.

**What the module check does not read.** It never reads a user-defined function the script calls.
A function can call an extended procedure, whose effect no rollback undoes, and after the script's
own `ROLLBACK` a statement allowed there (`ROLLBACK; PRINT dbo.f()`) runs such a function outside
any transaction. That needs a function that already calls an extended procedure and `EXECUTE` on
that procedure, which already lets the login do the same through any `write` or `script_commit`.
It also never reads objects that already exist in the target database and reach another one: a view
or synonym over another database's table, or a trigger or procedure that writes one. A write through
them can fire triggers in that other database, which the check does not read either. The static
rule covers the script's own text only.

**Outcomes.** A refusal before the first batch is sent changes nothing (`script-refused`,
`scripts-not-opted-in`, a token code, or `refused` for the module check and the linked-server
guard). Once any batch is sent, every failure is `unknown`, a dry run's included: read the database
before running the script again. A dry run that finishes returns `rolled-back` and a token; a commit
returns `committed`, or `rolled-back-signature-mismatch` with both signatures. On Azure SQL
Database, the first dry run of a schema change has logged more records than the commit after it, so
the commit rolled back with `rolled-back-signature-mismatch`; run a fresh `script_dry_run` right
before `script_commit`.

**The token.** It binds SHA-256 of the exact script, the environment, the database, the server
`expect` names, the write login and the environment's config in force. It is good once, consumed
when presented whatever the result, held in memory only (a restart voids it), and expires after a
fixed lifetime. A reload that changes only another environment leaves it good.

**The signature.** Per batch: the log records each database gained (tempdb left out), whether the
batch finished without an error, and the column names and row count of each result set. A commit
matches only when every record count and shape equals the dry run's; log bytes are reported as
advisory and never decide. A dry run returns these counts and shapes, never rows. The signature
cannot see a change of values that writes the same number of log records, nor anything outside the
transaction log. The container suite checks a dry run and its commit match for a trigger, a cascade,
a minimally logged `SELECT ... INTO` and a result set beside a write. One exclusion: an update that
writes a large `nvarchar(max)` value can log a different number of records each time, so its
commit rolls back with `rolled-back-signature-mismatch`; run such a change with `write` instead.

**Permission.** Reading the transaction views needs `VIEW SERVER PERFORMANCE STATE` (SQL Server 2022
and later) or `VIEW SERVER STATE` (SQL Server 2019) for the write login. Without it the probe fails
before the first batch, so the run ends `failed-before-send`. Either is a server-level grant: it also
lets the write login read every session's requests and SQL text on the server
(`sys.dm_exec_requests`, `sys.dm_exec_sql_text`), and a script can carry what it reads out in an
error message or in the row counts and log records a dry run returns. Grant it only where the write
login may see the other applications' queries on that server. The module check needs `VIEW
DEFINITION` on the database and, except on Azure SQL Database, which has no server-level triggers,
`VIEW ANY DEFINITION` on the server, which lets the write login read the definitions of modules in
every database: without them, when a database trigger or called procedure is encrypted so its
definition cannot be read, or when an unreadable server-level trigger has unmodeled events or could
fire on the script or a reachable module, the script is refused before it runs.

**Static rules.** Refused before anything is sent: a byte order mark or text with no UTF-8 form, a
Unicode bidirectional control character anywhere (it can make the text an approver reads differ
from the text that runs), a script over `scripts.maxBytes`, `GO` with a count, sqlcmd commands and `$(variables)`, text the
strict lexer cannot read, four-part names, `OPENROWSET`, `OPENQUERY` and `OPENDATASOURCE`, the
external REST procedure, `EXECUTE` of a system or extended procedure or of a name in a variable, a
synonym for one, a call to a procedure named with a database part (`db.dbo.p` or `db..p`, the
target database's own name included), a write or DDL on an object named with a database part (the
object `INSERT`, `UPDATE`, `DELETE`, `MERGE`, any `INTO`, `TRUNCATE TABLE`, `BULK INSERT`, `CREATE`,
`ALTER` or `DROP` of a `TABLE`, `EXTERNAL TABLE`, `SEQUENCE` or `QUEUE`, `UPDATE STATISTICS`,
`RECEIVE ... FROM` or `DBCC CHECKIDENT` names, or an `INDEX`, `STATISTICS` or `TRIGGER` statement
names after `ON`, in each item of a `DROP INDEX` list and in `FULLTEXT INDEX` too), a sequence value
drawn from one (`NEXT VALUE FOR`, which no rollback returns), a write through a stand-in for one (a
common table expression over one or over another such expression, and for `UPDATE` or `DELETE` the
alias of one, of such an expression or of a derived table over either, or the exposed name of one
written with no alias, in the target's own query scope; a subquery, derived table or common table
expression body is its own scope, and a statement ends at a semicolon, a top-level `INSERT`,
`UPDATE`, `DELETE` or `MERGE` that starts one, or a top-level `SELECT`, `DECLARE`, `PRINT`, `IF`,
`EXEC`, `RETURN` or `RAISERROR` after an `UPDATE` or `DELETE`), a synonym, view or inline
table-valued function over one (a view inside `CREATE SCHEMA` included; any table source of three
or more parts counts, the target database's own name and a method called on a column in a `FROM`
or `APPLY` entry included),
statements that cannot run in a transaction (`BACKUP`, `RESTORE`, `RECONFIGURE`,
database DDL), `USE`, dynamic SQL, `WHILE` and `GOTO`, `BEGIN DISTRIBUTED TRANSACTION`, a `COMMIT`
beyond the script's `BEGIN TRAN` count, transaction control in a module body, `SET
IMPLICIT_TRANSACTIONS ON` and `SET ANSI_DEFAULTS ON`, `EXECUTE AS LOGIN` or `USER` and `SETUSER`
outside a module body, `SHUTDOWN`, `KILL`, `BULK INSERT`, external data sources, tables and file
formats, and DBCC commands outside a read-and-check list, with the `CLEAR` or `REPAIR_` options, or
`CHECKIDENT` of a variable.

In a batch, after its first `COMMIT` or `ROLLBACK` outside a module body, a statement may only be
`RAISERROR`, `THROW`, `PRINT`, `COMMIT` or `ROLLBACK` until the batch ends. Around those the server
reads `BEGIN` and `END` (bare, or with `TRY` or `CATCH`), `ELSE`, and `IF` with a condition that
holds no statement, so `BEGIN TRY ... COMMIT END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK; THROW
END CATCH` passes. `END CONVERSATION`, `BEGIN DIALOG`, `BEGIN TRAN` and any other statement there are
refused, and no expression there may draw `NEXT VALUE FOR`. A later batch takes any statement the
other rules allow: no `COMMIT` can end the runner's outermost level, so a later batch runs inside
the runner's transaction, and a batch that leaves `@@TRANCOUNT` below the runner's levels, as a
`ROLLBACK` does, ends the run before the next batch is sent.

**Config.** Per environment: `scripts { mode, maxBytes, limits { batchTimeoutMs, totalMs,
lockTimeoutMs } }` and `audit.scripts.keepText`, which keeps each script's whole text in its audit
line, credential literals such as a `CREATE LOGIN ... PASSWORD` included. A remote script environment needs `audit.dir`:
each run writes a pending line before the first batch and an outcome after, and a commit's line
names its dry run's. `describe_environments` reports each environment's script mode, and, when it
is on, the size cap and limits in force.

## What keeps a registration read-only

The read-only database principal you create is the guarantee. A registration on a login that can
write is not read-only, whatever the reject list does. A **guarantee** holds whatever SQL the agent
sends; a **heuristic** holds only until the agent's SQL undoes or evades it.

| Control | Label | In this release |
| --- | --- | --- |
| Read-only principal (a login or Entra identity with read grants only) | guarantee | You create it |
| Request timeout | guarantee | `src/kernel/session/session.mjs` |
| Per-call time budget over queue, credentials, connect and the request | guarantee | `src/kernel/session/pool-registry.mjs`, `src/kernel/session/session.mjs` |
| Streaming row cap and result-size bound with prompt cancel | guarantee | `src/kernel/session/session.mjs` |
| Server identity check (`expect`) in the first batch | guarantee | `src/kernel/session/session.mjs` |
| Transaction check after each call (`@@TRANCOUNT` above 0 discards the connection) | guarantee | `src/kernel/session/session.mjs` |
| Rollback guard before each call (`IF @@TRANCOUNT > 0 ROLLBACK`) | guarantee | `src/kernel/session/session.mjs` |
| Discard the connection after a timeout, cancel or error | guarantee | `src/kernel/session/session.mjs` |
| `SET XACT_ABORT ON` per call | heuristic | `src/kernel/session/session.mjs` |
| Pinned isolation (`READ COMMITTED`) per call | heuristic | `src/kernel/session/session.mjs` |
| `SET LOCK_TIMEOUT` and `SET DEADLOCK_PRIORITY` per call | heuristic | `src/kernel/session/session.mjs` |
| `OPTION (MAXDOP, MAX_GRANT_PERCENT)` appended to each query when configured | heuristic | `src/features/read/tools.mjs` |
| Single-statement reject list | heuristic | `src/features/read/statement.mjs` |

### The executor

Each call takes a connection from the process's pools and runs, in order:

1. One batch: `IF @@TRANCOUNT > 0 ROLLBACK`, `SET IMPLICIT_TRANSACTIONS OFF`, `SET XACT_ABORT ON`,
   `SET TRANSACTION ISOLATION LEVEL READ COMMITTED`, `SET LOCK_TIMEOUT <lockTimeoutMs>` and
   `SET DEADLOCK_PRIORITY <deadlockPriority>`, a check that the session is signed in as its own
   login that refuses one that is not with `identity-drift`, and, when the environment sets
   `expect`, a check of `@@SERVERNAME` and `SERVERPROPERTY('EngineEdition')` that refuses a
   different server with `refused-identity` before the statement is sent. It runs as a plain
   batch, because SQL Server restores a `SET` made inside `sp_executesql` when that batch returns.
2. The statement, in autocommit: no transaction is opened around it. On `query`, when the
   environment sets `limits.maxDop` or `limits.maxGrantPercent`, the server appends
   `OPTION (MAXDOP n, MAX_GRANT_PERCENT = p)` on a line of its own, after any trailing semicolon
   or comment, once the reject list has accepted the statement.
3. `SELECT @@TRANCOUNT`. Above 0, the connection is closed, never reused.

Each call has one time budget, `limits.wallClockMs` (left out, `requestTimeoutMs` plus
`connection.connectTimeoutMs`), that starts when the call arrives and covers the wait for a
connection, resolving its credentials, the connect and the request. The request's own timer is the
smaller of `requestTimeoutMs` and the budget left, and cancels the running request when it fires.
A call that outruns its budget fails with `busy` (still waiting for a connection) or `timeout`,
naming the phase. A `write` takes `requestTimeoutMs`, `lockTimeoutMs` and `wallClockMs` from
`write.limits` where it sets them.
The row cap counts rows as they stream: the first row past `rowCap` cancels the request, and the
call returns the rows it kept with `truncated: true` and `truncatedBy: "rows"`. A `query` result
is also bounded in size: the row that would take its JSON text past `limits.maxResultChars`
cancels the request, and the call returns the rows before it with `truncatedBy: "chars"`. The
default bound is `MAX_RESULT_CHARS`, the size above which Claude Code saves a tool result to a
file; raise it for a consumer that wants wider results whole. After a timeout, a cancel, an
error or a truncated result, the connection is closed. The defaults for `requestTimeoutMs`,
`lockTimeoutMs` and `rowCap` come from a measurement against a local container with a concurrent
writer: [reference/read-safety-measurement.md](reference/read-safety-measurement.md) holds the
results, the chosen row of every default and how to rerun `scripts/measure-read-safety.mjs`, and
`describe_environments` returns the values in force.

One process holds one pool for each environment and principal it serves, created on first use.
A pool holds at most `connection.poolMax` connections (default `POOL_MAX`), each opened to one
database of the allow-list; when every connection is in use, calls wait in arrival order, each
until its own budget ends, and `limits.maxQueue` caps how many may wait. A connection closes
after `connection.idleTimeoutMs` idle (default `IDLE_TIMEOUT_MS`), and one older than
`connection.maxLifetimeMs` (default `MAX_LIFETIME_MS`) closes when it is next checked out or
returned; no timer ever opens one. A connection returns to its pool only after a clean call. The
config's top-level `limits` adds two optional caps across environments, off when unset:
`limits.maxPools`, the most pools holding connections at once, and `limits.maxInFlightPerHost`,
the most calls in flight to one server and port. An environment's own `limits.maxInFlight`
replaces `limits.maxInFlightPerHost` for that environment's calls, higher or lower, so a
constrained server (one reached through a tunnel, say) keeps a lower cap than the rest; a call
past it waits like any queued call while other environments still run. A read whose connect fails with a transient
error retries once on a new connection after `retry.baseDelayMs` (with up to 20% added), inside
its budget; a write never retries. After `breaker.failureThreshold` connect failures in a row an
environment's breaker fails its calls at once with `unreachable` for `breaker.breakMs`, then lets
one call try, doubling the break up to `breaker.maxBreakMs` while that call fails. A sign-in one
database refuses (4060 cannot open database, 40613 database unavailable) reports
`database-unavailable` and leaves the breaker alone,
so a dropped database does not hold off reads of the others. `breaker.enabled: false` turns an
environment's breaker off, so every call tries its connect however many failed before. Every session
carries the application name `sql-server-plugin (agent session)`, or `connection.appName`, so a
server's session list shows which sessions an agent opened. `sql-login` resolves the user and
password through their [secret references](#secret-references) when a connection opens.
`entra-default` passes a `DefaultAzureCredential` (with `clientId` as its managed identity client
id and `tenantId` as its tenant, when given) to `tedious`'s `token-credential` authentication: one
credential per identity for the process, shared by every environment with that identity and built
again after a failed build. Pools are keyed by environment and principal, so two roles signing in
as one login share a pool. When the server refuses a sign-in (error 18456), a principal with a
`command` reference drops its remembered values and fetches them again, at most once per
environment and role in each login-failure window; a read then retries its connect once with them, inside its budget
and its one retry. A write never retries, but the next call uses the values fetched again.

stderr gets one line per event: a connection discarded and why, a retry, a breaker opening, a
cancel, a timeout and an unexpected error. A line about a statement names it by a 16-hex-digit
hash, never by its text; no line holds row values, a credential or a message from the driver or
the server. A fault no handler expects is logged once by class and stack frames, and the process
exits non-zero.

The executor loads `tedious` and `@azure/identity`, the dependencies in `package.json`, on the
first call, so the server starts without them and a call made before they are installed fails
with a tool error saying so. `package-lock.json` pins their whole tree. Claude Code installs that
tree when it copies the plugin into its cache, and `/sql-server:setup init` installs it with
`npm ci` into the server copy in the plugin's data directory, the copy a registration runs. A
server started before an install loads those dependencies from the new copy on its first call,
so reconnect running registrations (`/mcp`) after an install.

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
- **Load per registration.** Each registration runs one process per client session. Each
  environment and principal it uses holds up to its `connection.poolMax` connections (default
  `POOL_MAX`), so a session's connection count is at most the sum over the environments it
  reaches, and an environment it never calls opens none. Idle connections close after
  `connection.idleTimeoutMs` and old ones after `connection.maxLifetimeMs`. The optional
  top-level `limits.maxPools` and `limits.maxInFlightPerHost` cap the total across environments,
  and an environment's `limits.maxInFlight` caps its own calls in place of the per-host cap.
  The measurement's topology tables record, per process count and per environment count in one
  process, which sessions waited on which.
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
reference, an environment variable or a helper command (see [Secret references](#secret-references)):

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

`auth.type` is `sql-login` or `entra-default` (an optional `clientId` and `tenantId`). Each environment's
`limits` takes `requestTimeoutMs`, `lockTimeoutMs` (when set, below `requestTimeoutMs`; unset, it
is 5000 or half of `requestTimeoutMs`, whichever is smaller), `rowCap`,
`wallClockMs` (at least `requestTimeoutMs`), `deadlockPriority`, `maxDop`, `maxGrantPercent`,
`maxQueue`, `maxInFlight`, `maxResultChars` and `maxStatementChars`. `defaults` takes the same limits, at its top level or under
`limits`, plus `readMode`, `read`, `connection`, `retry` and `breaker`; an environment's own value
wins. `defaults` also takes the write and script settings an environment would otherwise repeat:
`write.maxRows`, `write.confirmAbove`, `write.limits`, `acceptedClients` and `audit.keepText` reach each
environment that has its own `write` block, and `scripts.maxBytes`, `scripts.limits` and
`audit.scripts.keepText` each one that has its own `scripts` block. No default turns a tier on:
`defaults` refuses `write.mode`, `write.auth`, `write.previewTokenLifetimeMs` and `scripts.mode`,
and an environment without the block takes none of them. Values neither sets take the chosen row of
[reference/read-safety-measurement.md](reference/read-safety-measurement.md#chosen-defaults). An
environment may
add `"write": { "auth": { ... } }`, the write principal a `--write` registration's `write` tool
connects as, in the same two shapes; under `read-only-principal` the server refuses one that names
the read principal, while `filtered-admin` and `impersonated-reader` may share one. A `sql-login` principal is its `user` reference (the
variable an env reference names, or a command reference's exact argv), so a write block whose user
reference equals the read one's is refused whatever its password reference names; an
`entra-default` principal is its `clientId` and `tenantId`, compared case-blind, so two blocks
with neither are one principal. For this rule two `entra-default` blocks are one login unless both
name a `clientId` and they differ, or both name a tenant and they differ: an unset tenant can
resolve to either, and a `clientId` selects only a managed or workload identity, so elsewhere
`DefaultAzureCredential` falls through to the same developer credential whatever `clientId` says.
Distinct `clientId`s count as distinct logins only where a managed or workload identity serves
them; on a developer machine two such blocks pass the rule and still sign in as one login. The
rule compares references, not the logins they yield: two references that resolve to one login
(two variables holding one user name, two helpers printing it) are not detected.

The rest of an environment's keys are optional:

| Key | Meaning |
| --- | --- |
| `databases` | Names or patterns: `*` matches any run of characters and `?` one, over the whole name, case-sensitive and byte for byte. A pattern holds only ASCII and at least one literal character. Control and format characters (zero-width and bidi characters included), line and paragraph separators, and brackets, quotes and semicolons, fullwidth forms included, are refused, in the config and in a call. |
| `defaultDatabase` | Where a read that names no database runs; it must match an item of `databases`. Without it, the first item is the default when it is a name. |
| `readMode` | `read-only-principal` (the default): `auth` has read grants only. `filtered-admin`: `auth` has more, so the reject list is the read control and the environment **is not read-only**. `impersonated-reader`: `auth` has more, and each read runs as the database user `read.reader` (`EXECUTE AS USER`, reverted with a cookie only the server process holds, then the session reset), so the server holds the read to that user's grants. |
| `read.reader` | Under `impersonated-reader`, the database user reads run as; required there, never `dbo`. |
| `local` | `true` declares the database is on this machine: `localhost`, an address in `127.0.0.0/8` or `::1`, read as written with no lookup. It needs `expect`, and it is what allows `read.validate: false`, `connection.encrypt: optional` and writes from a `--no-approval` registration. |
| `read.validate` | `false` sends reads without the reject list; only with `local: true`. |
| `connection.encrypt` | `mandatory` (the default) encrypts after the prelogin; `strict` uses TDS 8.0 (SQL Server 2022 and later, Azure SQL), and an older server fails the connect with `tls`; `optional` sends the login without TLS, only with `local: true`. |
| `connection.trustServerCertificate` | `true` accepts the server's certificate unchecked; only when `server` is a loopback host (`localhost`, `127.0.0.0/8` or `::1`, such as the local end of a tunnel), with or without `local: true`, and not with `encrypt: strict`. |
| `connection.caFile` | An absolute path to a PEM file whose certificates replace the default trusted CAs for this environment, read at each connect; the route for a private CA on a remote host. An unreadable file fails the call naming the key, not the path. |
| `connection.hostNameInCertificate` | The name the server certificate must carry when it differs from `server`; it changes the TLS name check, not where the connection goes. |
| `connection.connectTimeoutMs` | Each connect attempt's limit (default `CONNECT_TIMEOUT_MS`). |
| `connection.appName` | The application name sessions report to the server. |
| `connection.poolMax`, `connection.idleTimeoutMs`, `connection.maxLifetimeMs` | The pool's size, idle close and lifetime (see [The executor](#the-executor)). |
| `limits.deadlockPriority` | `LOW` (the default), `NORMAL`, `HIGH` or -10 to 10, set on each call. |
| `limits.maxDop`, `limits.maxGrantPercent` | Appended to each `query` as `OPTION (MAXDOP n, MAX_GRANT_PERCENT = p)`; unset by default. `maxDop` is 1 or more, `maxGrantPercent` above 0 and at most 100. A shared or production server should set both. |
| `limits.maxQueue` | The most calls that may wait for one pool's connection; unset, waits are bounded only by the budget. |
| `limits.maxInFlight` | The most calls in flight at once to this environment, across its principals; when set it replaces the top-level `limits.maxInFlightPerHost` for this environment's calls. A call past it waits, then fails `busy` when its budget ends. Unset by default. |
| `limits.maxResultChars` | The size bound of a `query` result's JSON text (default `MAX_RESULT_CHARS`). |
| `limits.maxStatementChars` | The most characters one `query` statement may hold; a longer one is refused with `statement-too-long` before any connection. Unset by default, so statements are not capped. |
| `retry` | `{ "maxRetries": 0 or 1, "baseDelayMs", "maxDelayMs" }`: the read connect retry. |
| `breaker` | `{ "enabled", "failureThreshold", "breakMs", "maxBreakMs" }`: the environment's breaker; `enabled: false` turns it off. |
| `expect` | `{ "serverName": ..., "engineEdition": ... }`, the identity the server must report, checked in each call's first batch: `serverName` (`@@SERVERNAME`), `engineEdition` (`SERVERPROPERTY('EngineEdition')`), or both, at least one; each one given is checked, and every rule that requires `expect` accepts either, except that a `local: true` environment that takes writes or scripts needs `serverName`. |
| `write.mode` | `off` refuses every write to the environment, even on a `--write` registration. `approve` requires `expect`. Either value, under `read-only-principal`, requires a write principal separate from `auth`. A `write` block without `mode` keeps the behavior it had before `mode` existed. |
| `write.maxRows` | The most rows one write may expect to affect: a `write` whose `expectedRows` is larger is refused before connecting. At most `expectedRows`'s own ceiling. |
| `write.confirmAbove` | A `write` expecting more rows than this needs a `previewToken` from `preview_write`. |
| `write.previewTokenLifetimeMs` | How long a preview token stays good (default `PREVIEW_TOKEN_LIFETIME_MS`). |
| `write.limits` | `requestTimeoutMs`, `lockTimeoutMs` and `wallClockMs` for each `write`, which runs as the write principal; `preview_write` is a read and keeps the read limits. Each left out takes the environment's read limit, and the same rules hold across them as under `limits`. A script run also connects as the write principal, so its wait for a connection is bounded by the write `wallClockMs` and its session starts under the write `lockTimeoutMs`; its batches then run under `scripts.limits`. |
| `acceptedClients` | The client names a `write` is taken from, as each client reports its own name: a heuristic, never a control. |
| `audit.keepText` | `true` keeps each write's statement text in its audit line beside the digest; the text can hold row values. Off by default. |
| `allowedProjectRoots` | This environment's project fence; it replaces the top-level list for this environment (see [Project fence](#project-fence)). |

The config's top level may hold `limits` with `maxPools` and `maxInFlightPerHost`, the caps across
environments (an environment's `limits.maxInFlight` replaces the latter for its calls) described under [The executor](#the-executor); `audit` with `dir`, the absolute path of
an existing directory outside the project where writes and their before-images are recorded, required for a write to an
environment without `local: true`, and optional `beforeImageRetentionDays` (default `BEFORE_IMAGE_RETENTION_DAYS`, 30 days), how many days before-image files stay before pruning; `stats` with `dir`, where one line per tool call goes (see
[Writes](#writes)); and `allowedProjectRoots`, the project fence below.

### Project fence

`allowedProjectRoots` lists absolute directories, at the top level and per environment (an
environment's list replaces the top-level one; with neither, no fence). Roots resolve through links,
junctions and short names once per config load or applied reload; one that does not resolve is kept
as its text (setup's `check` and `status` name it) and matches once created. Before connecting, each
call resolves the project directory (`CLAUDE_PROJECT_DIR`, else the working one) and refuses with
`project-not-allowed` unless it lies inside a root, naming the project and root counts, never a root.
`describe_environments` omits a fenced environment. `apply_config` is refused while any environment
of the config in force fences the project, served or not, or, with none in force, any of the new
config's would. On reload, adding the key or dropping a root applies on the next call; adding a root
or removing the key waits for the next start, as does a list that both adds and drops. The fence
guards against running from the wrong project; it is not a security boundary against an agent that
can rewrite the project's parent directory or links on the path.

`describe_environments` reports each environment's `expect`, `write.mode`, `write.maxRows`, every
limit in force and its connection settings (`caFile` only as set or not). A credential variable that is unset, empty
or still holds its own `${NAME}` reference is refused before any login, naming the variable. A
config saved with a byte order mark or CRLF line ends loads the same as one without.

### Secret references

A `sql-login` `user` or `password` is a reference, never a value:

- `{ "env": "NAME" }` reads the server's environment variable `NAME`.
- `{ "command": ["/abs/path/helper", "arg", ...] }` runs a helper program and reads the value from
  its stdout. Optional keys: `timeoutMs` (default `SECRET_COMMAND_TIMEOUT_MS`), `maxStdoutBytes`
  (default `SECRET_COMMAND_MAX_STDOUT_BYTES`), `allowedEnv`, server environment variables the
  helper receives, and `cacheLastKnownGood` with an optional `maxAgeMs` (see
  [The last-known-good cache](#the-last-known-good-cache)).

Credentials resolve lazily, on the first connection that needs them, and a resolved value is kept
in memory for the process. One helper per reference runs at a time, and concurrent calls share
it; a call whose own budget runs out stops waiting without ending the shared fetch.

The helper runs with no shell. The loader refuses a first element that is not an absolute path,
an argv element that looks like a password pair or a connection string, and a password-named flag
carrying a value, whether after `=` or `:` or as the next element: arguments name where the value
lives, never the value. A password-named flag starts with `-`, `--` or `/` and its name ends in
`password`, `passwd`, `pwd` or `passphrase` after any prefix (`--db-password`, `--dbPassword`,
`/TargetPassword`, `-SqlPassword`), or in `pass` alone or after a `-` or `_` (`--sa-pass`), so
`--bypass` and `--compass` pass. The next element counts as its value only when one follows and
does not start with `-` (nor, after a `/` flag, with `/`), so `--no-password --host h` passes and
a value starting with `-` is not caught. A short `-p` or `-P` with `=` or `:` attached (`-p=x`) is
refused for any helper. A bare short flag counts only for a client known to take the password
there, named by argv[0]'s base name in any case with `.exe`, `.cmd`, `.sh` or `.bat` removed:
`sqlcmd`, `bcp` and `osql` take `-P` with the value attached or as the next element; the MySQL and
MariaDB clients (`mysql`, `mysqldump`, `mysqladmin`, `mysqlsh`, `mysqlimport`, `mysqlcheck`,
`mariadb`, `mariadb-dump`, `mariadb-admin`) take `-p` with the value attached only (`-pX`), since a
bare `-p` prompts, as does their bare `--password`, so the next element after either is not its
value. So `-p 1433` passes for any other helper. A value shaped `env:NAME` or `file:PATH` names a
location and passes. The check reads flag names in the configured argv only: a wrapper command
(`sh -c '...'`, `cmd /c ...`, `env ...`) is not scanned, and a value passed another way is not
caught. argv is visible to other local users (in a process list), so keep secrets out of it: name
an `env:` or `file:` location, or use a helper that reads its own store. On Windows a `.bat` or
`.cmd` target, or any target holding a `:` past its drive or share root (an NTFS stream such as
`x.cmd::$DATA`), is refused before anything runs: point the reference at an executable, or at a
script run by an absolute `node` or `pwsh` path. The helper's stdin is closed, so it must never
prompt; it runs in a new directory only the server's user can reach (mode 0700 on POSIX), made
under the system temporary directory on first use and removed when the server stops, outside the
project. Before each helper starts the server checks the directory again (a directory, not a link,
and on POSIX owned by the server's user with mode 0700) and, when it is gone or fails a check,
makes a fresh one; its environment holds only the path, profile and system-root variables plus the
names `allowedEnv` lists, never the server's other credential variables.

#### Secret command exit-code contract

| Helper does | Server result |
| --- | --- |
| exit 0, the value on stdout | the value, with one trailing `\n` or `\r\n` removed; empty output, a further line break or output over `maxStdoutBytes` is a hard failure |
| exit 75 (`EX_TEMPFAIL` in sysexits) | a soft failure: a temporary one, after which the cache may serve |
| any other exit code, or death by a signal | a hard failure: the cache is never read |
| runs past `timeoutMs` | the helper's whole process tree is ended, and the call fails softly; when the kill cannot reach the tree, the failure is hard, as it is on Windows when the helper has exited and a descendant still holds its output open (its process id may already name another process, so no kill is sent) |

stderr is discarded by the operating system and never shown, logged or stored, so a helper may
write diagnostics there. A failure names the reference's config pointer, an error code (for
example `secret-command-exit`, `secret-command-timeout` or `secret-command-batch`), the exit code
or signal and whether it timed out; it never holds an argv element or any helper output.

Every resolved password is registered with one redactor that every output passes through before
it is written: each tool result, error and JSON-RPC message on stdout, and each stderr line. It
removes the value in its raw, JSON-escaped, URL, base64 and other encoded forms everywhere. The
unregistered backstop described below, which also removes the value of any password in
connection-string, JSON, command-line or URL text, applies to everything except query results: a
tool's success result (query rows and columns, `list_objects`, `describe_object` and every other
success result) loses only registered values, so a cell holding `password: open the link`,
`pwd: /tmp` or `Server=x;Password=y` comes back unchanged. Refusals, errors (driver error text
included), stderr lines and other protocol messages take the backstop too. A value under four characters
is removed only where a whole message or a whole JSON string equals it, since as a substring it
would rewrite ordinary text everywhere; at its first sign-in the server writes one stderr warning per principal
naming the password's config pointer, saying it is shorter than 4 characters and masked only where
it appears on its own (never the value). Use a longer password. The unregistered backstop errs
toward redaction, since over-matching costs only readability while a miss leaks a password. A
password key is `password`, `passwd`, `pwd` or `passphrase` in any case, not followed by a letter
or digit, and preceded by the start, any character that is not a letter or digit (`--password`,
`--db-password`, `_password`, `SA_PASSWORD`), a camelCase boundary (`dbPassword`, `AdminPwd`,
`DBPassword`) or, written all in capitals, a capital letter (`PGPASSWORD`, `ADMINPWD`);
`passwordHint`, `mypwd` and `compassword` are not keys (`COMPASSWORD` and `MYPWD` are), and a key
with no separator ("reset your password today") is left alone. A `key=value` pair is rewritten
anywhere, and a JSON member whose key ends in a password key (`{"dbPassword":"x"}`) has its string
value rewritten. A key followed by a quote and a colon (`"password": x`, `'password': 'x'`, an
escaped `{\"password\":\"x\"}`) loses its quoted value or its bare scalar (a number becomes the
quoted marker); an object or array value stays. A `key: value` pair loses its whole value up to
`;` or the line end where the key ends the line's first word; anywhere else it loses a quoted value
(`"a b c"`, `'a b c'` or an escaped `\"a b c\"`, quotes kept) or the next run of characters other
than whitespace, `;`, `"` and `\`, whatever follows. A dash flag ending in a password key followed
by blanks (`--password x`, `--db-password x`, `-pwd x`) loses a value that does not start with
`-`. Later on the same line as `sqlcmd`, `bcp` or `osql`, `-P x` and `-Px` lose `x`; later on the
same line as a MySQL or MariaDB client's name, `-pX` loses `X`. URL userinfo loses everything up to the
last `@` before the host, so a raw `@` in the password is covered. So prose in an error or a
stderr line is over-matched: "your password: open the link" becomes "your password: [redacted]
the link", and a shell's `pwd: /tmp` loses `/tmp`. A login name is never registered, so a `SUSER_SNAME()` result stays readable. The
backstop is a heuristic: XML elements (`<password>x</password>`) and YAML block scalars are not
caught, and nor is any other shape not listed here. A registered value is always removed,
whatever its shape.

Residual risks: a descendant that leaves the helper's process tree (on POSIX one that calls
`setsid` or `setpgid`; on Windows one that breaks away from the job or is orphaned before the kill
walks the tree) escapes the timeout kill. The helper runs as the server's user, with everything
that user can reach, and anyone who can edit the config chooses what runs.

#### The last-known-good cache

Off by default. A `command` reference with `"cacheLastKnownGood": true` keeps each value it
fetches in a file in `last-known-good` under the data directory (the `--data-dir` launch
argument, else `CLAUDE_PLUGIN_DATA`), and after a soft failure (exit 75 or the helper's timeout) serves that value instead of failing. A
hard failure never reads the cache, and neither does a timeout whose kill could not reach the
helper's tree. With `maxAgeMs` set, a value written longer ago than that is not served; unset, any
age serves. A value served from the cache is not kept in memory, so the next connection runs the
helper again. When the server refuses a sign-in, the server process never serves that entry again
until a fresh value replaces it, even a read already under way, and the entry is deleted, so a
later soft failure cannot serve the refused value; when the delete fails, stderr carries one
`last-known-good-not-deleted` event naming the entry's file name (a hash) only. With no `--data-dir` and
no absolute `CLAUDE_PLUGIN_DATA` in the server's environment, the cache is off and stderr says so
once.

Each file is named by a hash of the environment's server (case-blind) and port, the principal, the
reference's argv, the field (`user` or `password`), the reference's `allowedEnv` names and a
SHA-256 of the values the helper receives for them, so a config edit that points the reference
at another server, port, login or helper, or a change to a listed variable's value, misses the old
file. No listed value is written to disk. Each file holds the value as plain
text, so only its owner may reach it. On POSIX the directory is mode 0700 and each file 0600; an
existing directory the user owns that is wider than 0700 is narrowed to it, and one another user
owns is refused. On Windows the directory is protected once per server process with its inherited
and explicit entries removed and an access list granting only the current user and SYSTEM, and
each file gets the same list of its own; any directory or file another principal owns (an
elevated server's new files belong to Administrators) is given to the current user and checked
again. Every write goes to a temporary file in that directory and is then renamed over the old
one, so two writers leave one whole file. Every read checks the file's protection again (on
Windows: protected, no inherited entry, only allow entries for the current user and SYSTEM, owned
by the current user). The directory is checked on every read on POSIX and once per server process
on Windows. A file that fails the check, is torn or cannot be read counts as a miss, never as an
error that shows its content.

Residual risks: another process running as the same user, and an administrator, can read the
cache.

## Tests

The server, its setup scripts and its tests need Node.js 22.20 or later (`engines` in
`package.json`); CI runs the tests on the version the repository's `.node-version` pins, on Linux.
The unit tests need no database or installed dependencies: the executor's tests drive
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
It creates four databases, `app`, `other`, `beta` and `bounds`, a read-only login that can read `app` and
`beta` but not `other`, and a write login that can read and write `app`. It starts the server on a
registration confined to `app`, first without `--write` and then with it, then on one serving
two environments, `local` (`app`) and `beta`, from a config whose environments name the variables
that hold each login. Each password is generated for the run and reaches the plugin's
server only through environment variables; `beta`'s password reaches it through a `command`
secret reference whose helper reads that variable, echoes it to its own stderr and prints it. It then checks the S1/S2, S4, S5, S6 and S7
requirements of
[#5940](https://github.com/melodic-software/claude-code-plugins/issues/5940), then the environment
allow-list check B1/S140, and prints one line per check:

| Check | What passes |
| --- | --- |
| S1/S2 | Every write, DDL and session-state statement sent through `query` is refused, in each of two rounds. A statement the reject list lets through, such as `SELECT NEXT VALUE FOR` on a sequence, must meet a permission refusal. Each write is also sent straight to the server as the read-only login, past the reject list, and must meet a permission refusal there. After each attempt, a probe call shows the isolation level and lock timeout in force and no open transaction in its own session, and no plugin session holds a transaction. On the container, a fourth registration serves a `local` environment on `127.0.0.1` whose reads skip the reject list: each session-state statement is sent to the server there, and the next call must still run with `XACT_ABORT ON`, implicit transactions off, the pinned isolation and lock timeout, and `@@TRANCOUNT` 0. The database, read as `sa`, is unchanged at the end. |
| S4 | `write`, `script_dry_run`, `script_commit` and `apply_config` carry `_meta["anthropic/requiresUserInteraction"]: true` and the other tools do not. Without `--write`, the server refuses `write` for the missing opt-in even though the write login's variables are set, and the database stays unchanged. With `--write`, `query` still runs as the read-only login. A `write` that affects `expectedRows` rows commits. A `write` whose predicate matches 3 rows when `expectedRows` is 1 stops at the server's bound of 2, rolls back with `rolled-back-count-mismatch` and leaves the table unchanged. After either write, no plugin session holds a transaction. |
| S98 | The run's config names an audit directory. Each of the two writes sent left one pending line closed by its outcome line (`committed`, `rolled-back-count-mismatch`); every line parses, and each pending line holds a SHA-256 digest and no statement text. |
| S88/S99 | In a fourth database, through its own `--write` registration: an `UPDATE` on a table whose AFTER trigger writes two rows per row, a `DELETE` whose foreign key cascades, and a `MERGE` that updates one row and inserts one each commit with a count equal to the rows their target changed, read as `sa`; the same shapes with a wrong `expectedRows` roll back and leave the tables unchanged; an `INSERT ... VALUES` commits with the bound placed after `INSERT`; an `INSERT` while an `INSTEAD OF INSERT` trigger is enabled is refused with nothing inserted; and a write whose session `sa` kills while its trigger waits returns `unknown`, records `unknown` in the audit, and leaves the row unchanged; a write from the same environment's `--write --no-approval` registration while the linked server `lnk` exists is refused and changes nothing. Local container only. |
| S5 | Each tool refuses `database: "other"` before connecting. A three-part name into `other` is refused because the login cannot access that database. `list_objects` shows only `app`. |
| S6 | No password appears in the plugin's files, in the config, registration and audit files the run wrote, or in the output of either server. |
| S7 | `tools/list` returns the same list after every tool call of the run, with and without `--write`, serving one environment or two. The `tools` capability declares `listChanged` false. |
| B1/S140 | Serving two environments, the server refuses an environment outside its allow-list, a database outside the named environment's list and a call that names no environment, each with its refusal code, and the server's own session list and login counter, read as `sa`, show no new connection. Two consecutive reads, one in each environment, then succeed from the same process, and `describe_environments` lists both. Local container only. |
| S82 | A server process started without `NODE_EXTRA_CA_CERTS` reads through an environment whose `connection.caFile` names the run's generated certificate, and its call to an environment with neither `caFile` nor `trustServerCertificate` fails with `tls`. Local container only. |
| S91 | Concurrent calls alternating two environments on two logins and two databases each see the called environment's login and database. Local container only. |
| S92 | During concurrent calls the server's session list holds at most `poolMax` plugin sessions per environment, and none once `idleTimeoutMs` has passed. Local container only. |
| S96 | A long read cancelled with `notifications/cancelled` leaves the server, no plugin session holds a transaction, and no response is written for it. Local container only. |
| D29 | On a local `impersonated-reader` environment whose login is sysadmin, each write-class input sent without the reject list (a numeric-literal `EXEC`, `INSERT`, `DISABLE TRIGGER`, `NEXT VALUE FOR`, `OPENROWSET(BULK ...)` and a linked-server read) meets a permission refusal and nothing persists. Local container only. |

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
