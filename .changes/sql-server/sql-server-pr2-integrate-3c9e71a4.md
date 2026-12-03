---
bump: minor
---

### Added

- Config hot reload: a valid change applies on the next call only when nothing in it widens access; otherwise the whole change waits for the next server start, and every result and `describe_environments` name the held keys. An invalid file keeps the last valid config for reads and refuses writes and scripts. The new `apply_config` tool writes a config change only when the file's fingerprint still matches, always with the approval flag, even under `--no-approval`.
- Write tier: `write.maxRows`, a `confirmAbove` preview token bound to the statement and expected row count, a server-added row bound, typed write outcomes in which a failure after the statement is sent reports `unknown`, `acceptedClients` (a heuristic), and `--no-approval` only when every write-enabled environment declares `local: true`. An owner-only JSONL audit sink records a pending line before each send and its outcome after, and an optional stats sink records counts, never statement text.
- Script tier: `script_dry_run` runs a deployment script in a transaction that always rolls back and returns a per-batch effect signature with a single-use token; `script_commit` reruns it only with that token and commits only when the signature matches. Both carry the approval flag and need `scripts.mode: approve`.
- Setup actions in one script: `init`, `add-environment`, `edit-environment`, `remove-environment`, `check` (with `--connect` for sign-in, grants and reachable databases, and `--strict`), `status`, `diff`, `apply`, `rollback` and `resolve-pending`. A config a registration names changes only through `apply_config`; `init` installs the server copy with one retained previous copy for `rollback`, and prints, never runs, a registration that reaches further than the stored one.

### Changed

- The setup registration is one `sql-server` registration over every environment, with `--data-dir`, the write principal's variables and `--write` when an environment takes writes or scripts; the server and setup share one project-directory rule (`CLAUDE_PROJECT_DIR`, else the working directory).
- `check` reads registrations from the Claude Code config file and renames nothing; it reports pending widening, unresolved audit records, whether Edit deny rules cover each file that controls a registration's reach, and fails a registration whose node or server path is missing.
- Writes go through a strict re-lex that may refuse text the read-path lexer accepts, and the audit digest hashes the statement with every literal replaced.

### Removed

- `skills/setup/scripts/install-server.mjs`; `check-setup.mjs init` installs the server copy.

### Fixed

- Scripts refuse a write or DDL on a table named with a database part (`cross-database-write`): DML and `INTO` targets, `CREATE`, `ALTER`, `DROP` and `TRUNCATE TABLE`, the table after `ON` in an `INDEX` (each item of a `DROP INDEX` list, and `FULLTEXT INDEX`), `STATISTICS` or `TRIGGER` statement, `UPDATE STATISTICS`, an `UPDATE` or `DELETE` target bound through an alias (a table-valued function's included), common table expression or exposed name in the same statement, and a synonym, view (inside `CREATE SCHEMA` too) or inline table-valued function the script creates over one.
- A `script_commit` refused for its client or for a missing audit sink leaves its token unspent.
- A `write` refused before send, for its audit sink, leaves its preview token unspent; a token refused after the pending record opens closes that record as `failed-before-send`.
- Setup treats a registration as naming the config when any `--config` value matches or is relative, so the change goes through `apply_config`.
