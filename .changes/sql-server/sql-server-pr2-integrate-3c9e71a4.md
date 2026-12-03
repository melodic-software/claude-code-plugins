---
bump: minor
---

### Added

- Config hot reload: a valid change applies on the next call only when nothing in it widens access; otherwise the whole change waits for the next server start, and every result and `describe_environments` name the held keys. An invalid file keeps the last valid config for reads and refuses writes and scripts. The new `apply_config` tool writes a config change only when the file's fingerprint still matches, always with the approval flag, even under `--no-approval`.
- Write tier: `write.maxRows`, a `confirmAbove` preview token bound to the statement and expected row count, a server-added row bound, typed write outcomes in which a failure after the statement is sent reports `unknown`, `acceptedClients` (a heuristic), and `--no-approval` only when every write-enabled environment declares `local: true`. An owner-only JSONL audit sink records a pending line before each send and its outcome after, and an optional stats sink records counts, never statement text.
- Script tier: `script_dry_run` runs a deployment script in a transaction that always rolls back and returns a per-batch effect signature with a single-use token; `script_commit` reruns it only with that token and commits only when the signature matches. Both carry the approval flag and need `scripts.mode: approve`.
- Project fence: optional `allowedProjectRoots` at the top level and per environment. Roots resolve through links once per config load or applied reload; a root that does not resolve is kept as its path text, so it matches once that directory exists and the other roots keep working, and setup's `check` and `status` name it. Every call resolves the session's project directory and refuses with `project-not-allowed` before connecting unless the project lies inside one root. A fenced environment is left out of `describe_environments`, and `apply_config` refuses while any environment of the config in force, or with none in force of the new config, fences the project. Adding the key or dropping a root applies on the next reload; adding a root waits for restart. The fence guards against the wrong project, not against an agent that can rewrite the path's links.
- Setup actions in one script: `init`, `add-environment`, `edit-environment`, `remove-environment`, `check` (with `--connect` for sign-in, grants and reachable databases, and `--strict`), `status`, `diff`, `apply`, `rollback` and `resolve-pending`. A config a registration names changes only through `apply_config`; `init` installs the server copy with one retained previous copy for `rollback`, and prints, never runs, a registration that reaches further than the stored one.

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
