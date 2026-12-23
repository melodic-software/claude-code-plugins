# Changelog

All notable changes to the `sql-server` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [0.17.8] - 2026-12-23

### Changed

- Simplified the internals of the setup scripts and the maintainer measurement and integration scripts; their behavior is unchanged.

## [0.17.7] - 2026-12-23

### Changed

- Checking a write or script for cross-database targets takes less time on long batches with nested parentheses or several view definitions. Results are unchanged.

## [0.17.6] - 2026-12-23

### Changed

- Remove duplicated code in the server, and redact the text of each tool result once instead of twice.

## [0.17.5] - 2026-12-23

### Changed

- A comment in the script checker names both lists that decide what may follow a COMMIT or ROLLBACK.

- Lex each write statement and each trigger or procedure definition fewer times during checks, and share the write, audit and catalog-row code that was kept in several copies. What the tools accept, send and return is unchanged.

### Fixed

- `reference/reject-list-gaps.md` and the `/sql-server:setup check --connect` linked-server warning say what can reach a linked server from a read: a synonym or a view that points at one. The read checks refuse a four-part name.

## [0.17.4] - 2026-12-23

### Changed

- The README says what the approval prompt depends on: a client that ignores the flag shows no prompt, and a host that approves every prompt also approves writes.
- The read-safety measurement page states its own purpose instead of citing sections of a decision record.

## [0.17.3] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.17.2] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.17.1] - 2026-12-20

### Fixed

- Replace single-character `*` string replacement in `setup/scripts/install.mjs` with index slicing and synced shared `prerequisites.mjs`.

### Security

- Bump `tedious` from `20.4.4` to `20.6.0` to address `GHSA-wwm4-gmj2-446j`
  (infinite loop in row parsing on malformed `sql_variant`).

## [0.17.0] - 2026-12-20

### Added

- Report SQL Server connect refusals for missing or unopenable databases (`4060`, `40613`) with a dedicated `database-unavailable` outcome code directing callers to `list_databases`, while preserving existing read-retry and circuit-breaker behavior.

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

## [0.16.1] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- **`script_dry_run` and `script_commit` allow scripts when unreadable server triggers cannot fire on the script.** The module check now queries `sys.server_trigger_events` alongside `sys.server_triggers` (such as AWS RDS SQL Server's encrypted platform triggers) and allows a server-level trigger whose SQL definition cannot be read only when all of its subscribed events have `event_group_type` `NULL`, belong to the closed set of modeled atomic server, login, server role, credential, audit, extended-event and database security/audit events, and cannot be fired by any submitted script batch or reachable module body. Unmodeled events, event groups, missing event metadata and readable triggers with transaction control still fail closed, and module-check refusals now name the offending object kind and name.

## [0.16.0] - 2026-12-16

### Added

- `write` now captures a redacted before-image of affected target rows for every `UPDATE`, `DELETE` and `MERGE` when `audit.dir` is configured, stored in owner-only files under `<audit.dir>/sql-server/before-images/` linked from the write's `outcome` audit line, fail-closed before `COMMIT`, with configurable retention via `audit.beforeImageRetentionDays` (default 30 days) ([#21235](https://github.com/melodic-software/claude-code-plugins/issues/21235)).

## [0.15.4] - 2026-12-16

### Changed

- **bump semver from 7.8.5 to 7.8.6 in /plugins/sql-server** (#22287).

## [0.15.3] - 2026-12-14

### Changed

- **Fewer, sharper eval cases.** Removes 1 eval case that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).

### Fixed

- **`list_databases` says what it returns.** Its description now names the environment whose allow-list filters the list, says the names are sorted, and explains `complete` and `reason`. Four other tool descriptions were tightened so the tools list stays within its byte budget.

## [0.15.2] - 2026-12-13

### Fixed

- **`setup check` reports an environment the server closed.** When the reload-state file listed a closed environment and nothing pending, the `pending widening` row printed `PASS none held` while the server refused that environment. The row now warns and names each closed environment, and the `status` JSON line carries a `closed` list beside `keys`.
- **The README names the right tool counts.** Six tools declare `readOnlyHint`, not five, and `script_dry_run`, `script_commit` and `apply_config` carry the approval flag along with `write`; the "Approval on every call" section and scenario S4 said only `write` did.

## [0.15.1] - 2026-12-13

### Fixed

- Setup's `init` compares the stored registration's node, launch, config and data-dir paths as paths, so on Windows a stored `C:/...` path no longer counts as changing to the same `C:\...` path (letter case is ignored on Windows only), and an unchanged registration is no longer reported as reaching further ([#21233](https://github.com/melodic-software/claude-code-plugins/issues/21233)).

## [0.15.0] - 2026-12-13

### Added

- `limits.maxStatementChars`, off by default, caps how many characters one `query` statement may hold: a longer one is refused with the new `statement-too-long` code before any connection. Environments and `defaults` take it, `describe_environments` reports it, and a config reload treats a raised or removed cap as widening ([#21051](https://github.com/melodic-software/claude-code-plugins/issues/21051)).

## [0.14.0] - 2026-12-12

### Added

- An environment's optional `write.limits` sets `requestTimeoutMs`, `lockTimeoutMs` and `wallClockMs` for its writes, so a write can wait longer or shorter than a read; each left out takes the read limit. `defaults.write.limits` reaches each environment with its own `write` block, `describe_environments` reports the write limits in force under `write.limits`, and a config reload judges a raised write limit as widening and a lowered one as narrowing, including a read limit change that raises the write limit it feeds. A script run connects as the write principal, so `write.limits.wallClockMs` bounds its connection wait and `write.limits.lockTimeoutMs` is the lock timeout its session starts under.

### Security

- `write` and `preview_write` now refuse a statement that writes to an object named with a database part (a three-part name such as `otherdb.dbo.t`, or an alias or common table expression over one) with `statement-refused`, naming the `cross-database-write` rule, before any connection. The check is the one the script tier already applies, so on SQL Server a write can no longer reach a database outside the allow-list.

## [0.13.0] - 2026-12-12

### Added

- An environment's `limits.maxInFlight` caps the calls in flight to that environment, replacing the process-wide `limits.maxInFlightPerHost` for its calls, higher or lower, so a constrained server keeps a lower cap than the rest. A call past it waits, then fails `busy` when its budget ends, while other environments still run.

### Changed

- A config schema error for a misplaced key now names where the key belongs (a per-environment limit under the top-level `limits` block names `defaults`, `defaults.limits` or `environments.<name>.limits`), a misspelled key names the closest property of its block, and an invalid enum value names the closest allowed value. `setup check` prints the same hints.

## [0.12.1] - 2026-12-10

### Fixed

- Setup's `init` without `--yes` now reports the server copy's real state (the same verdict `check` gives and the same state `status` reads) instead of always saying "Not installed". It asks for `--yes` only when there is no copy, the copy is another version, or its dependencies are missing. It still installs and registers nothing.

## [0.12.0] - 2026-12-09

### Added

- A server running a copy older (or otherwise different) than the installed plugin now says so at start: one stderr line, and a `serverCopy` field in `describe_environments` naming both versions and the `init --yes` command that refreshes the copy. A rolled-back copy is reported as a rollback. Matching versions add nothing.

## [0.11.3] - 2026-12-09

### Changed

- **bump tedious from 20.4.3 to 20.4.4 in /plugins/sql-server in the npm-minor-patch group** (#21458).
  - `tedious` 20.4.3→20.4.4

## [0.11.2] - 2026-12-08

### Fixed

- The setup skill now points at the README's "Config reload" section, and the write-rows skill no longer claims every write is approved by a person when `--no-approval` took effect on the registration.

## [0.11.1] - 2026-12-06

### Fixed

- The server no longer uses a full CPU core while idle after its config file's directory is deleted. On Windows the directory watcher then fired events without stopping; it now closes, and the 2-second file check keeps reporting the config as missing or changed.

## [0.11.0] - 2026-12-05

### Added

- `breaker.enabled`, in an environment or in `defaults`, turns the connect circuit breaker off when `false`: every call tries its connect, however many failed before. An environment's own value wins over the default, and a reload judges the key like the breaker's other settings.

## [0.10.1] - 2026-12-05

### Fixed

- `list_databases` on Azure SQL Database calls a list read from `master` complete unless the row cap stopped it, and no longer runs a permission check there. On Azure SQL Database `master` holds every database and the `public` role's default `VIEW ANY DATABASE` shows them to every login; the removed check could not see that permission, so it marked whole lists incomplete for every login that held none of the grants it checked.

## [0.10.0] - 2026-12-05

### Added

- `list_objects` takes `schemas`, a list of 1 to 50 schema names (plus `schema` when given), so one call lists several schemas.

### Fixed

- `list_databases` on Azure SQL Database also counts a login whose SID is the SID `dbo` maps to in `master` as seeing every database, and its incomplete reason ends with each `master` check and its value.

## [0.9.2] - 2026-12-05

### Fixed

- A sign-in that one database refuses (4060 cannot open database, 40613 database unavailable) no longer counts toward the environment's breaker, nor resets or closes it; throttling and other transient sign-in errors still count. Before, reads of a few dropped databases opened the breaker and refused reads of every other database in that environment until the break ended.

## [0.9.1] - 2026-12-04

### Fixed

- `list_databases` on Azure SQL Database reports a complete list for the server admin and the Microsoft Entra admin, who are `dbo` in `master`, and for a login that is a direct member of `##MS_DatabaseManager##` or `##MS_DefinitionReader##`; it called their lists incomplete because only `CREATE DATABASE` in `master` counted.
- The README's Scripts section says that on Azure SQL Database the first dry run of a schema change has logged more records than the commit after it, so the commit rolled back with `rolled-back-signature-mismatch`, and to run a fresh `script_dry_run` right before `script_commit`.

## [0.9.0] - 2026-12-04

### Added

- `defaults` takes `write.maxRows`, `write.confirmAbove`, `acceptedClients` and `audit.keepText`, which reach each environment with its own `write` block, and `scripts.maxBytes`, `scripts.limits` and `audit.scripts.keepText`, which reach each one with its own `scripts` block, so a config with many write environments sets them once. An environment's own value wins, and no default turns writes or scripts on. `describe_environments` reports the merged values, and a config reload judges a default change on every environment that takes it: a raised ceiling, an added client or `keepText` turned on waits for the next start, and the opposite applies on the next call.

- `list_databases` lists the databases on an environment's server that its allow-list admits, sorted, so an agent can find which database to switch to. On Azure SQL Database it reads `master`, since a user database shows only itself and `master`; `complete` is false, with a reason, when the list reached the row cap or the login may not see every database: off Azure SQL Database it holds none of `ALTER ANY DATABASE`, `VIEW ANY DATABASE` or `CREATE DATABASE` in `master`; on Azure SQL Database it cannot sign in to `master` or lacks `CREATE DATABASE` there.

- `/sql-server:setup check --effective` prints one `EFFECTIVE  <env>: <json>` line per environment with its settings after `defaults` are merged, so a config can be checked or diffed without merging by hand.

### Changed

- Turning an environment's `audit.keepText` or `audit.scripts.keepText` off now applies on the next call instead of waiting for the next start, and writes one `text-dropped` audit line naming the environment, the flag and the config fingerprint in force; turning it on still waits.

- `describe_object` without a schema looks in the login's default schema, then in the one schema holding the name; a name held by several schemas is an error naming them, so an agent can describe a table by its name alone as before.

## [0.8.1] - 2026-12-04

### Fixed

- Setup's `check` no longer crashes with `createCommandSecretProvider needs clock` on a config whose credential is a `command` reference; it describes the reference by program and argument count without building a provider.
- Setup's `check` reports a `cacheLastKnownGood` command reference as `last-known-good cache requested (on only when the server has a data dir)` instead of `cache on`, since the server turns the cache off when it has no data dir.

## [0.8.0] - 2026-12-04

### Added

- Config hot reload: a valid change applies its narrowing keys on the next call and holds its widening keys until the next server start, and every result and `describe_environments` name the held keys. An invalid file keeps the last valid config for reads and refuses writes and scripts. The new `apply_config` tool writes a config change only when the file's fingerprint still matches, always with the approval flag, even under `--no-approval`, and only a change that narrows the config in force: any widening key, or any config with none in force, is refused with `config-widening` and nothing is written, so a widening change is a hand edit of the file and a restart.
- Write tier: `write.maxRows`, a `confirmAbove` preview token bound to the statement and expected row count, a server-added row bound, typed write outcomes in which a failure after the statement is sent reports `unknown`, `acceptedClients` (a heuristic), and `--no-approval` only when every write-enabled environment declares `local: true`. An owner-only JSONL audit sink records a pending line before each send and its outcome after, and an optional stats sink records counts, never statement text.
- Script tier: `script_dry_run` runs a deployment script in a transaction that always rolls back and returns a per-batch effect signature with a single-use token; `script_commit` reruns it only with that token and commits only when the signature matches. Both carry the approval flag, dropped only under a valid `--no-approval`, and need `scripts.mode: approve`.
- Project fence: optional `allowedProjectRoots` at the top level and per environment. Roots resolve through links once per config load or applied reload; a root that does not resolve is kept as its path text, so it matches once that directory exists and the other roots keep working, and setup's `check` and `status` name it. Every call resolves the session's project directory and refuses with `project-not-allowed` before connecting unless the project lies inside one root. A fenced environment is left out of `describe_environments`, and `apply_config` refuses while any environment of the config in force, or with none in force of the new config, fences the project. Adding the key or dropping a root applies on the next reload; adding a root waits for restart. The fence guards against the wrong project, not against an agent that can rewrite the path's links.
- Setup actions in one script: `init`, `add-environment`, `edit-environment`, `remove-environment`, `check` (with `--connect` for sign-in, grants and reachable databases, and `--strict`), `status`, `diff`, `apply`, `rollback` and `resolve-pending`. A config a registration names changes only through `apply_config` when the change narrows, and setup names the hand edit and restart for a widening one; `init` installs the server copy with one retained previous copy for `rollback`, and prints, never runs, a registration that reaches further than the stored one.

### Changed

- The setup registration is one `sql-server` registration over every environment, with `--data-dir`, the write principal's variables and `--write` when an environment takes writes or scripts; the server and setup share one project-directory rule (`CLAUDE_PROJECT_DIR`, else the working directory).
- `check` reads registrations from the Claude Code config file and renames nothing; it reports pending widening, unresolved audit records, whether Edit deny rules cover each file that controls a registration's reach, and fails a registration whose node or server path is missing.
- `connection.trustServerCertificate: true` is allowed whenever the environment's server is a loopback host, `local: true` or not, so a loopback tunnel keeps today's setting; a non-loopback host and `encrypt: strict` still refuse it.
- `expect` takes `serverName`, `engineEdition`, or both (at least one), and every rule that requires `expect` accepts either; the first batch checks each field given, and a server whose `@@SERVERNAME` is NULL no longer passes a `serverName` check.
- A reload that turns `local` from true to false now applies on the next call instead of waiting for restart, so a `--no-approval` registration stops writing to that environment without approval at once; turning `read.validate` back on and leaving `encrypt: optional` apply on the next call too.
- Writes go through a strict re-lex that may refuse text the read-path lexer accepts, and the audit digest hashes the statement with every literal replaced.

### Removed

- `skills/setup/scripts/install-server.mjs`; `check-setup.mjs init` installs the server copy.

### Fixed

- Scripts refuse a write or DDL on an object named with a database part (`cross-database-write`): DML and `INTO` targets, `CREATE`, `ALTER`, `DROP` and `TRUNCATE` of a `TABLE`, `EXTERNAL TABLE`, `SEQUENCE` or `QUEUE`, the table after `ON` in an `INDEX` (each item of a `DROP INDEX` list, and `FULLTEXT INDEX`), `STATISTICS` or `TRIGGER` statement, `UPDATE STATISTICS`, `RECEIVE`, `DBCC CHECKIDENT` (a string argument included), `NEXT VALUE FOR`, a write through a common table expression over one (chained ones included), an `UPDATE` or `DELETE` target bound through an alias (of a table-valued function, a common table expression or a derived table included) or exposed name in its own query scope, and a synonym, view (inside `CREATE SCHEMA` too) or inline table-valued function the script creates over one. Names compare without trailing spaces, and a `TOP` subquery that reads a column named `next` no longer hides the target.
- The `cross-database-write` scope is one statement and one query scope: a subquery, derived table or common table expression body that reads another database no longer makes a local `UPDATE` or `DELETE` target count, an aliased remote table no longer lends its exposed name, a reserved word is never read as an alias or a target, and a statement after an `UPDATE` or `DELETE` that starts with `SELECT`, `DECLARE`, `PRINT`, `IF`, `EXEC`, `RETURN` or `RAISERROR`, or follows a `SET ... ON` line, is its own statement.
- A `script_commit` refused for its client or for a missing audit sink leaves its token unspent.
- A `write` refused before send, for its audit sink, leaves its preview token unspent; a token refused after the pending record opens closes that record as `failed-before-send`.
- Setup treats a registration as naming the config when any `--config` value matches or is relative, so the change goes through `apply_config`.

## [0.7.0] - 2026-12-04

### Added

- One registration serves an allow-list of environments given as repeated `--environment` launch arguments; every tool takes an optional `environment` argument, and `describe_environments` lists what the registration serves.
- Connections run through one pool registry per environment and principal, with a guard batch, an `expect` identity check, result and wall-clock bounds, and three read modes (`filtered-admin`, `impersonated-reader`, `read-only-principal`).
- Credentials resolve through `env` or `command` secret references (no shell, exit code 75 marks a soft failure), with an optional owner-only last-known-good cache under `--data-dir` or the plugin data directory.
- Four instruction-only usage skills (choose-environment, query-safely, write-rows, run-scripts), also served over MCP as `skill://` resources under protocol revision 2026-07-28, with tool annotations and cache hints. The script tools are not shipped yet, so run-scripts tells the agent to stop until they are.

### Changed

- The plugin now needs Node.js 22.20 or later (it was 22.0); the setup check fails on 22.0 through 22.19.

### Fixed

- refuse a result whose column names alone exceed the result bound

  When the column metadata alone took more than limits.maxResultChars, a
  query returned an oversized result marked untruncated. Such a result now
  ends with result-too-wide before any row is read.

## [0.6.24] - 2026-12-03

### Changed

- **Bump tedious from 20.4.1 to 20.4.3 in /plugins/sql-server in the npm-minor-patch group** (#20602).
  - `tedious` 20.4.1→20.4.3

## [0.6.23] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [0.6.22] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.6.21] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [0.6.20] - 2026-11-28

### Changed

- Trimmed `/sql-server:setup` user-invoked frontmatter description (387 -> 140 chars) to a one-line summary without trigger phrasing.

## [0.6.19] - 2026-11-28

### Changed

- Align skill `## Next`, `## Related`, `## See also`, exclusion headings (`## What this skill does not do`), and description skill tokens with the successor-routing rule.

## [0.6.18] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.6.17] - 2026-11-24

### Changed

- **Bump tedious from 20.4.0 to 20.4.1 in /plugins/sql-server in the npm-minor-patch group** (#18838).
  - `tedious` 20.4.0→20.4.1

## [0.6.16] - 2026-11-24

### Changed

- **Bump tedious from 20.3.9 to 20.4.0 in /plugins/sql-server in the npm-minor-patch group across 1 directory** (#18631).
  - `tedious` 20.3.9→20.4.0

## [0.6.15] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [0.6.14] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [0.6.13] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [0.6.12] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [0.6.11] - 2026-11-15

### Changed

- The `query`, `list_objects`, `describe_object` and `write` tool descriptions now state what each returns, the default row cap and request timeout, and the errors a call can end in.

## [0.6.10] - 2026-11-14

### Changed

- **Bump tedious from 20.3.8 to 20.3.9 in /plugins/sql-server in the npm-minor-patch group** (#16118).
  - `tedious` 20.3.8→20.3.9

## [0.6.9] - 2026-11-13

### Changed

- `scripts/measure-read-safety.mjs` writes its results into `reference/read-safety-measurement.md` between `<!-- BEGIN GENERATED: measure-read-safety-results. ... -->` and `<!-- END GENERATED: measure-read-safety-results -->`, the markers the ai-slop audit skips, so its fix pass no longer edits the measured results. The committed doc carries the new markers. A doc that still carries the older `<!-- measure-read-safety:results:start -->` markers is refused before any container starts, with a message naming them and the two lines to put in their place.

## [0.6.8] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [0.6.7] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.6.6] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [0.6.5] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.6.4] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.6.3] - 2026-11-11

### Changed

- The setup skill points at its upstream record for why the server copy lives in the plugin data
  directory, and that record is restamped. No behavior change.

## [0.6.2] - 2026-11-06

### Changed

- The read-safety measurement's closing line is now a topology check that states what it proves: no agent lock wait reached the lock timeout, every call returned within the request timeout, and no transaction was left open. Its two timeout clauses could not fail, since a call whose lock wait hits the lock timeout, or that runs past the request timeout, ends the run before results are written. The doc points at the waiting-tasks table and the worst-case line for how long anyone waited, and says no writer-wait limit is set (#5940).

## [0.6.1] - 2026-11-06

### Changed

- The read-safety measurement (`scripts/measure-read-safety.mjs`) attributes every waiting task in its topology runs to a waiter and a blocker (agent, writer, same session, or an unidentified owner), records whether the blocker was itself waiting and the wait class, counts table-level locks agent sessions hold, takes `--runs <n>` (default 3), runs on SQL Server 2025 CU10, and ends with the worst case and a bounded-blocking check. The README states the read path's guarantee as bounded blocking with its preconditions, names `READ_COMMITTED_SNAPSHOT` and its costs as the consumer-side option, and drops the unmeasured paused-consumer caveat, since the server reads rows itself (#5940).

## [0.6.0] - 2026-11-04

### Added

- The integration test (`integration/read-path.mjs`) takes `--azure-server <server>.database.windows.net` to run its S1/S2, S4, S5, S6 and S7 checks against an empty Azure SQL Database named `app`. It signs in with the Azure CLI account as the server's Entra admin and creates contained read-only and write users with passwords generated for the run (#9905).

## [0.5.3] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.5.2] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.5.1] - 2026-11-02

### Added

- The integration test (`integration/read-path.mjs`) checks the write tier against #5940's S4 requirement
  ([#11229](https://github.com/melodic-software/claude-code-plugins/issues/11229)). It creates a
  separate write login and runs the server twice, without `--write` and then with it. It checks
  that `write` carries `_meta["anthropic/requiresUserInteraction"]: true` and the other tools do
  not, and that `write` is refused without `--write`. With `--write`, it checks that a write
  that affects `expectedRows` rows commits and that one that affects more rows rolls back with a
  tool error.
  It also checks that `tools/list` is the same on both registrations.

## [0.5.0] - 2026-11-01

### Added

- The write tier, off by default ([#11228](https://github.com/melodic-software/claude-code-plugins/issues/11228)). A `write` tool runs one `INSERT`, `UPDATE`, `DELETE` or `MERGE` in one batch that commits only when `@@ROWCOUNT` equals the `expectedRows` argument and rolls back otherwise, so no transaction stays open between calls. It carries `_meta["anthropic/requiresUserInteraction"]: true`, so Claude Code asks a person on every call in every permission mode. It refuses every call unless the registration is started with `--write` and its environment has a `write` block naming a write principal separate from the read one; the server refuses a `write` block that reuses the read principal's variables or Entra identity.
- A `preview_write` tool, which lists the triggers on a table, the foreign keys whose `ON DELETE` or `ON UPDATE` action cascades from it, and the triggers on each table a cascade reaches, since the row-count check covers only the target table. It runs as the read principal.
- A write reject list (`checkWriteStatement` in `src/statement.mjs`), a heuristic that refuses every other statement kind, a second statement (a `SELECT` after `INSERT ... VALUES` included), transaction control, `SELECT ... INTO`, `OUTPUT` and the `OPENROWSET` family.
- An amendment to ADR 0086 recording the write-tier decisions.

### Changed

- Every registration now lists five tools instead of three, the same list whether or not it opted in to writes. The `query`, `list_objects`, `describe_object` and `preview_write` tools stay unflagged.

## [0.4.0] - 2026-11-01

### Added

- The `setup` skill (`/sql-server:setup check|apply --config <path>`). `check` runs `skills/setup/scripts/check-setup.mjs`, which prints a PASS, FAIL or INFO row for Node.js, the config against `config.v1.schema.json`, each environment, each credential variable (set or not, never its value) and the server copy in the plugin data directory, then a `claude mcp add` command per environment that names each credential as `--env 'NAME=${NAME}'`. It exits 1 on a FAIL row, such as a config with a literal password. With an environment already registered, `check` also lists the principal's database permissions through its `query` tool. `apply` copies the server into the plugin data directory and runs `npm ci` there, then runs each registration command at user scope once the user confirms; project scope is refused ([#9898](https://github.com/melodic-software/claude-code-plugins/issues/9898)).
- `reference/azure-sql-database.md`: a free Azure SQL Database for a trial (`--use-free-limit true --free-limit-exhaustion-behavior AutoPause`), a read-only Entra contained user in `db_datareader`, the config entry, and what differs from a local SQL Server, `READ_COMMITTED_SNAPSHOT` being on by default there.
- The README's Setup section and a list of the limits of each guarantee, from ADR 0086 and the read-safety measurement.

## [0.3.2] - 2026-10-31

### Added

- `scripts/measure-read-safety.mjs`, which starts a local SQL Server Linux container, measures each read control (lock timeout, request timeout, row cap, pinned isolation, the `@@TRANCOUNT` check) against a concurrent writer and the per-session process topology with 1 to 8 server processes, writes the dated results with the image tag into `reference/read-safety-measurement.md`, and removes the container.
- `reference/read-safety-measurement.md`: the results of the 2026-10-31 run against `mssql/server:2025-CU8-ubuntu-24.04` and the defaults chosen from them, with a unit test that holds each shipped default to that row.

### Changed

- The defaults (30000 ms request timeout, 5000 ms lock timeout, 1000-row cap, `READ COMMITTED`, a pool of 2 closing idle connections after 30 seconds, one process per registration) are no longer provisional: the measurement backs each value.

## [0.3.1] - 2026-10-31

### Added

- An integration test of the read path, `node plugins/sql-server/integration/read-path.mjs`. It starts a local SQL Server 2022 container (Developer edition) with a read-only login and a second database, runs the stdio server on a registration confined to one database, and prints one PASS or FAIL line for each of #5940's S1/S2, S5, S6 and S7. S1/S2 passes when every write, DDL and session-state attempt is refused on each round and the data is unchanged. A write the reject list lets through, or one sent straight to the server, must meet the login's permission refusal. S5 passes when the second database cannot be reached, S6 when no password appears in the plugin, config or registration files, and S7 when `tools/list` never changes. Without Docker it prints `SKIP: docker not available` and exits 0.

## [0.3.0] - 2026-10-31

### Added

- The database executor (`src/executor.mjs`): every `query`, `list_objects` and `describe_object` call now runs on SQL Server through `tedious` 20.3.8, which `package.json` declares with `@azure/identity` 4.14.1. Each call opens with one batch of `IF @@TRANCOUNT > 0 ROLLBACK`, `SET IMPLICIT_TRANSACTIONS OFF`, `SET XACT_ABORT ON`, `READ COMMITTED` and `SET LOCK_TIMEOUT`, runs its statement in autocommit, then checks `@@TRANCOUNT` and closes the connection when it is above 0.
- A client-side request timeout and a streaming row cap, each of which cancels the request. A capped result returns the rows it kept with `truncated: true`. The connection is closed after a timeout, a cancel, an error or a capped result. The defaults (30000 ms, 5000 ms lock timeout, 1000 rows) stay provisional until measured.
- The plugin's own pool: at most two connections, idle ones closed after 30 seconds and one the server has ended never reused, each session named `sql-server-plugin (agent session)`. A `server` of the form `host\INSTANCE` connects to that named instance. `sql-login` reads its user and password from the named environment variables; `entra-default` uses a `DefaultAzureCredential` through `tedious`'s `token-credential` type.
- `package-lock.json`, which pins every package under `tedious` and `@azure/identity` with its integrity hash, and a Dependabot `npm` entry for the plugin. A plugin root with a lockfile also gets Claude Code's automatic dependency install each time the plugin is cached.
- Unit tests that drive the executor through a fake `tedious` connection, with no database and no installed dependencies.

### Changed

- A tool call that passes its checks no longer returns the "no database executor" tool error.

## [0.2.0] - 2026-10-31

### Added

- The stdio MCP server (`node src/launch.mjs --config <path> --environment <name>`), bound to one environment and its database allow-list. It exposes exactly three tools, `query`, `list_objects` and `describe_object`, declares `tools` with `listChanged` false and returns the same list on every `tools/list`. A `database` outside the allow-list is refused before the executor runs, an omitted `database` takes the first allowed one, and a statement the reject list refuses comes back as a tool error. The server answers both the stateless 2026-07-28 protocol (`server/discover`, per-request `_meta`) and the `initialize`-based 2025-11-25 protocol.
- This release has no database executor yet: every tool call that passes its checks returns a tool error saying so. Unit tests drive the server through a fake executor.

## [0.1.0] - 2026-10-31

### Added

- The `sql-server` plugin, off by default: the versioned config schema `schemas/config.v1.schema.json` (JSON Schema draft 2020-12) and its loader, which refuses a `--config` path inside the project directory, an unknown `schemaVersion`, an unknown property and a literal password or connection string, with credentials named by environment variable.
- The single-statement reject list (`src/statement.mjs`), a heuristic control per ADR 0086: it accepts one `SELECT`, optionally led by `WITH`, refuses every other statement kind plus `INTO`, a user `OPTION (...)`, `OPENROWSET`, `OPENQUERY`, `OPENDATASOURCE` and the lock-holding table hints, and reads tokens, so keywords in comments, string literals and bracketed identifiers do not count.
- Unit tests for both, run with `npm test` in the plugin directory and by CI's test-node lane. The README's control table marks the read-only principal as the guarantee.
