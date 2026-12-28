# Findings buffer contract

A findings buffer is an append-only pool of observations that unattended scanners write and nobody
fixes on sight. A person reads the grouped view of the pool later, through the reader
`scripts/group-findings.mjs` or `/corrections:codify group`. The buffer stores rows and returns
them; it does not interpret them.

This contract follows the shape of the tracker seam
(`plugins/work-items/tools/work-item-tracker/CONTRACT.md`): two verbs per adapter, a
`capabilities.json` handshake, and the same exit codes.

## Contents

- [Rows](#rows)
- [Verbs](#verbs)
- [Exit codes](#exit-codes)
- [Capabilities manifest](#capabilities-manifest)
- [Privacy](#privacy)
- [Adapters](#adapters)
- [Core](#core)
- [Conformance](#conformance)

## Rows

A row is one JSON object on one line (JSONL). Every row carries:

| Field | Meaning |
|---|---|
| `obs_id` | Stable identifier of the observation. The reader dedupes by it. |
| `ts` | UTC ISO-8601 timestamp of the observation, e.g. `2026-10-21T09:30:00Z`. |

Everything else in a row is the scanner's. The core, `buffer.sh` (see [Core](#core)), does redaction,
`obs_id` assignment, caps and dedupe before a row reaches an adapter. Adapters only store and return rows.

## Verbs

Each adapter directory holds one script per verb.

### `append.sh < rows.jsonl`

Reads rows from stdin, one per line, and stores each.

- Exits `0` only when every row is durable. On any other exit, assume none, some or all of the rows
  were stored.
- Safe under concurrent calls: rows from different calls never interleave within a line and no row
  is lost.
- A retry may duplicate a row. The reader dedupes by `obs_id`; an adapter does not have to.
- Takes no arguments; any argument is a usage error (exit `2`). A line that is not a single JSON
  object with string `obs_id` and `ts` is a usage error and nothing from that call is stored. Blank
  lines are skipped.

### `read.sh [--since <UTC ISO-8601>]`

Writes stored rows to stdout as JSONL.

- Without `--since`, writes every stored row.
- With `--since`, writes at least every row whose top-level `ts` is `>= since`. It may write older rows too;
  the caller filters by `ts` when it needs an exact cut.
- Never truncates silently. A reader that cannot return every matching row exits non-zero.
- `--since` takes a UTC ISO-8601 value (`YYYY-MM-DDTHH:MM:SS` with optional fraction, then `Z`).
  Anything else, and any other argument, is a usage error (exit `2`).
- Rows come back as stored, so a row appended twice comes back twice.

## Exit codes

| Code | Meaning |
|---|---|
| `0` | ok |
| `1` | internal or storage failure |
| `2` | usage (bad arguments, malformed row) |
| `3` | configuration or credential missing |

## Capabilities manifest

Each adapter directory holds `capabilities.json`:

```json
{"schema_version":"1.0","adapter":"<name>"}
```

`schema_version` is `MAJOR.MINOR`, handshaken as the tracker seam does: a consumer refuses an
adapter whose MAJOR differs from its own, and tolerates a higher MINOR. A missing or unparsable
`schema_version` is refused with exit `3`.

## Privacy

Rows derived from session transcripts never leave the machine. An adapter that stores rows off the
machine (a hosted sink) must not receive them; only the `local-file` adapter may hold such rows.
It keeps one file per clone, shared by the clone's worktrees and never committed or pushed.
`buffer.sh` does not route rows by origin yet: it hands every row to the bound adapter, so bind
only an adapter that keeps rows on the machine until routing to a hosted sink exists.

## Adapters

| Adapter | Storage |
|---|---|
| `local-file` | `findings-buffer/findings.jsonl` under the git common directory (`git rev-parse --path-format=absolute --git-common-dir`), created on first append. Every worktree of one clone shares that directory, and git tracks nothing in it, so rows never reach a commit. `read.sh` also returns the rows of `.work/buffer/findings.jsonl` under the current worktree's root, where appends stored them before; `buffer.sh read` drops a repeat `obs_id`. Both verbs refuse (exit `2`, nothing stored) when `findings-buffer`, the lock or `findings.jsonl` is a symlink; `read.sh` skips the old file, with a note on stderr, when `.work`, `.work/buffer` or the old `findings.jsonl` is; `append.sh` also refuses when the buffer resolves outside the git common directory. Appends take an exclusive lock, held across worktrees, so concurrent calls never interleave or lose a row: `flock` on `findings-buffer/.lock`; where `flock` is absent (macOS), perl's `flock` on the same file when perl calls flock(2) itself (`$Config{d_flock}`); where neither is available, a `findings-buffer/.lockdir` directory holding the holder's pid. A flock(2) lock ends when every process holding it has exited, so an appender killed with SIGKILL holds up no later append. The holder removes the `.lockdir` directory on exit, and on HUP, INT or TERM, while its pid file still holds the holder's pid. That directory has no automatic takeover: on a host with neither, an appender killed with SIGKILL (or a power loss) leaves it behind, and every later append exits `1` naming it (at once when its pid is no longer running) until an operator removes it. Needs `jq`. Exits `3` outside a git repository or without `jq`. |

### Direct writer

`lib/report-harness-problem.sh --bridge-findings-buffer` appends to the `local-file` storage without
`buffer.sh`, because the plugins that bundle it do not ship this one. It takes the same lock in the
same order, refuses the same symlinks, redacts with its own patterns, and holds a row to the 2048-byte
cap, setting `"truncated": true` when it trims. Those patterns are a hand-kept subset of the gitleaks
rules `buffer.sh` runs (common token prefixes, Slack webhooks, `Authorization` headers, credential
assignments and credential flags such as `--token <value>`), so a credential shape outside them is
stored as written. Its rows carry `kind: "harness-problem"` and hold the
record under `problem`. Its `obs_id` is 16 hex characters that identify one report, not its text, and
the record repeats it: two runs that report the same problem keep two rows, and the reporter's `read`
matches a row to its lane file by it. A repository bound to another adapter still reads them, since `buffer.sh read`
includes the `local-file` rows.

## Core

Other callers use `buffer.sh`, not an adapter:

- `buffer.sh append < rows.jsonl` redacts each row's string values with the vendored gitleaks rules
  (`lib/redact.py`), caps the row at 2048 bytes (the longest strings are trimmed, then large arrays
  and objects become a size note, and `"truncated": true` is set; a row is never rejected), sets
  `obs_id` (the first 16 hex characters of the sha256 of the RFC 8785 canonical row without `obs_id`
  and `ts`; a caller id of 16 hex characters is kept) and sets `ts` when it is not a UTC ISO-8601
  string, in that order. A row that cannot be redacted stops the call with nothing appended. It then
  calls the bound adapter's `append.sh`; when that exits non-zero, it appends to `local-file` instead
  and exits `0` only when that is durable.
- `buffer.sh read [--since <UTC ISO-8601>]` reads the bound adapter and, when that is not
  `local-file`, the `local-file` rows too, and prints the first row per `obs_id`. Either read failing
  fails the call.

The binding is `<home>/findings-buffer.yaml`, personal override `<home>/findings-buffer.local.yaml`,
read through the config cascade (`<home>` from the convention-home pointer line, default
`docs/conventions`). Its one key, `adapter`, is `local-file` (the default) or the bare name of an
adapter the plugin ships under `tools/findings-buffer/adapters/`. That directory must resolve
physically inside `adapters/`, hold `append.sh` and `read.sh` as executable regular files, and carry
a `capabilities.json` whose `schema_version` MAJOR is `1`. The binding is a file the repository
writes, so it never names repository code: a path, or a name the plugin does not ship, is refused.

Repository code runs only from the user-scope binding, the plugin's two `userConfig` options, read
from the user `settings.json` (located from the plugin's own install path) and managed settings
only, never from the environment, a project settings file or a session's `--settings` file.
`findings_buffer_adapter_repository` is the absolute git common directory of the one repository
it applies to; `findings_buffer_adapter_path` is the adapter directory relative to the checkout
root. It applies when the current checkout's git common directory is that directory, so in the main
checkout and every worktree of that repository and in no other repository, and then it wins over
the repository's binding file. The checkout root must be one `git worktree list` reports for that
directory, so a directory whose `.git` file merely names it is refused. The adapter directory must resolve physically inside the current
checkout, it and the real location of each verb must not lie inside a git repository nested in it
(a submodule or a clone under the tree), and it passes the same verb and `capabilities.json` checks. Git runs without the caller's `GIT_*`
variables for these checks. A binding with one option set, a relative repository, an absolute
path, or an adapter that fails a check is refused on stderr, and the repository's binding file
applies instead.

A missing or refused binding uses `local-file` and says so on stderr. Exits as in [Exit codes](#exit-codes); `3`
also means `node` or `python3` is missing.

## Conformance

`conformance.sh <adapter-dir>` runs an adapter in a temporary git repository and exits `0` when it
passes, `1` when a check fails, `2` on a usage error, `3` when `jq` is missing. It checks:

- `capabilities.json` parses as JSON (with `jq`), with `schema_version` `1.0` and an adapter name.
- 8 concurrent `append.sh` calls with distinct rows are all durable, and `read.sh` returns every row
  once per append.
- `read.sh --since` returns every row with `ts >= since`.
- A malformed argument to either verb exits `2`.

`conformance.test.sh` runs the script against `local-file` and against deliberately broken
adapters.
