# Candidate handoff: read-only candidates on stdout for a ranking consumer

## Contents

- [Boundary](#boundary)
- [Read-only flags](#read-only-flags)
- [The envelope](#the-envelope)
- [Stage 1 purity and the read-only guarantee](#stage-1-purity-and-the-read-only-guarantee)
- [Decoupling and adoption](#decoupling-and-adoption)
- [Adopters](#adopters)
- [Examples and their test](#examples-and-their-test)
- [Versioning](#versioning)

Owner doc for **how a read-only audit or finder hands its candidates to a consumer that ranks
across dimensions**: the flags an unattended run takes, the `candidate-handoff/v1` JSON envelope it
prints to stdout, what a deterministic Stage 1 script may and may not do, and how a plugin adopts
the envelope without breaking its current callers. One home per the
[convention registry](../../docs/plugin-philosophy.md#convention-registry); an adopter cites
this doc and states only what differs for it. Links here are written from the repository root's
depth (`../../../`), so they resolve from this file and from a plugin-shipped copy alike.

The envelope's shape is
[`candidate-handoff.schema.json`](../../schemas/candidate-handoff/candidate-handoff.schema.json).
Where this prose and the schema disagree on a field, the schema wins and the prose is the bug.

## Boundary

This doc owns the read-only flags, the stdout envelope, the Stage 1 purity rule and the adoption
rule. It does not own:

- **Findings a fix relay applies.** The
  [detector-findings contract](detector-findings.md) owns the branch-scoped review-findings
  Markdown files a producer writes into the current branch's findings directory for an apply relay to
  remediate. A candidate-handoff envelope is printed to stdout, is scoped to one read of one
  repository rather than to a branch, and is read by a consumer that ranks it, never applies it. A
  producer may emit both; they are separate outputs, and neither is derived from a file the other
  wrote.
- **Which repositories a run covers.** The
  [target-scope contract](target-scope.md) owns target forms, repository resolution, fan-out and merging findings across repositories. One
  envelope describes one read root. A multi-repository run invokes the producer once per repository
  with `--repo`, and merges the envelopes by that contract's rules, using each envelope's `repo` as
  the repository identity.
- **What a producer hunts and how its consumer ranks.** Each adopter owns its dimensions, rules and
  thresholds; each consumer owns its ranking. This doc fixes only the shape between them.

## Read-only flags

A Stage 1 script, and an audit skill that can run unattended, accept these flags with these
meanings. A producer may take more flags; it never gives one of these a different meaning.

| Flag | Meaning |
|---|---|
| `--repo <path>` | The read root. Every read is anchored to it and every output path is relative to it. The producer never reads the process's working directory in its place. An unattended caller always passes it; with the flag absent, the producer uses the default its own docs name and names the repository it read in `repo`. |
| `--json` | Print one envelope to stdout and nothing else there. Diagnostics go to stderr. |
| `--unattended` | Strictly read-only, with no prompt of any kind. A missing prerequisite (a tool, a file, history, access) becomes a `gaps[]` entry, never a prompt, a skipped check with no entry, or a write that would supply it. |

Exit status: a run that printed an envelope exits `0`, whatever its `status`, so a consumer reads
`status` rather than the exit code. A usage error (an unknown flag, an unreadable `--repo`) prints
no envelope, writes the reason to stderr and exits non-zero.

## The envelope

`schema_version` is the constant `candidate-handoff/v1`. Every object below rejects a property it
does not list, except `metrics`, which is open.

| Field | Holds |
|---|---|
| `schema_version` | `candidate-handoff/v1`. |
| `producer` | `plugin` and `skill`, each a lowercase kebab-case name, and an optional `script`: the Stage 1 script's path relative to the plugin root. |
| `repo` | The repository read: its origin identity when one resolves, else the absolute path of the read root. |
| `status` | `ok`, `partial` or `gap`, as below. |
| `elapsed_ms` | The run's wall-clock time in whole milliseconds. |
| `candidates[]` | The candidates, in the producer's own order. |
| `gaps[]` | What the run could not see. |

`repo` is derived from `git -C <read-root> remote get-url origin` after stripping a trailing `/`
and `.git`, in this order (shared across shell producers via `lib/candidate-handoff.sh`):

1. **Any URL with a scheme and a non-empty path** (`<scheme>://<authority>/<path>`, covering
   `http`, `https`, `ssh`, `git://`, `ftp://`, and any other RFC 3986 scheme): use `<path>` after
   the authority's `/`, dropping the scheme, any userinfo/credentials, and the host.
2. **SCP-style remote** (`<user>@<host>:<path>` with a non-empty `<path>`): use `<path>`.
3. **Local-path remote** (a non-empty remote containing neither `://` nor `@`, such as
   `/path/to/repo.git` or `../upstream.git`): use the trimmed remote path.
4. **Missing, empty, or unrecognized remote** (including a URL with no path or any `@`-bearing
   string that is not SCP-style, so credentials never reach `repo`): fall back to the canonical
   absolute path (`pwd -P`) of the read root.

`status` agrees with the arrays, and the schema enforces it:

| `status` | Means | `candidates[]` | `gaps[]` |
|---|---|---|---|
| `ok` | Every check ran. | any | empty |
| `partial` | Some checks ran; at least one could not. | any | at least one |
| `gap` | No check could run. | empty | at least one |

Each candidate carries:

| Field | Holds |
|---|---|
| `id` | A stable id: the same finding on unchanged input keeps the same id across runs, so a consumer can track and deduplicate it. Build it from the dimension and what locates the finding, never from a counter or a time. |
| `dimension` | The producer's name for what it measures, lowercase kebab-case. |
| `summary` | One line naming the problem. |
| `locations[]` | At least one `{path, line?}`. `path` is relative to the read root with `/` separators: never absolute, never a drive letter or a backslash, and never through `..`; `.` names the whole repository. `line` is 1-based. |
| `evidence` | The measurement or observation the candidate rests on, in words a reader can check. |
| `rung` | The evidence rung, `1` to `4`, from the ladder below. |
| `confidence` | `high`, `medium-high`, `medium-low` or `low`. |
| `metrics` | Optional. The raw measurements behind the candidate, under any keys. |
| `size_hint` | Optional. `S`, `M` or `L`: the producer's estimate of the change that would address it. |
| `human_gated` | `true` when acting on the candidate needs a decision a person owns; a consumer never routes such a candidate to unattended work. |

The evidence ladder:

| Rung | Evidence | Highest confidence |
|---|---|---|
| 1 | Measured runtime telemetry | `high` |
| 2 | Repository and CI history (churn, failures, staleness) | `medium-high` |
| 3 | Structural presence in the current tree (size, duplication, missing automation) | `medium-low` |
| 4 | Model judgment | `low` |

A candidate cites the best rung it has. Its `confidence` never exceeds that rung's highest, which
the schema enforces, and may sit lower, when part of the evidence rests on a weaker rung.

Each gap carries a `code` (lowercase kebab-case, such as `tool-missing`, `history-shallow` or
`not-a-repository`), the `surface` it hides (the tool, file or signal), and a `detail` line saying
what the run could not read and why.

## Stage 1 purity and the read-only guarantee

A Stage 1 script is the deterministic part of a producer: the script a skill runs before any model
reads the result. A Stage 1 script that conforms to this contract:

- **makes no judgment.** It calls no model, and its candidates come from rules it states. On the
  same input it prints the same candidates, gaps and order; only `elapsed_ms` varies. Rung 4 is
  therefore never in a Stage 1 envelope; a skill that adds model judgment adds it in a later stage,
  and labels those candidates rung 4.
- **writes nothing it does not own.** It never changes a tracked file, anything under `.git/` (a
  git call that writes the index, refs, config or objects counts), or the user's own state outside
  the repository, such as their configuration, bookmarks or another tool's cache. It may write
  scratch files in a temporary directory it creates, and removes them before it exits.
- **fails open into gaps.** A check it cannot run is a gap entry with the reason, and the run still
  prints its envelope.

## Decoupling and adoption

Adopting this contract adds no dependency between plugins:

- An adopting plugin stays useful on its own, with or without any consumer installed.
- A producer and a consumer meet only through this envelope and a presence-gated invocation
  phrased per the [seam-phrasing contract](seam-phrasing.md). A consumer never reads a
  producer's internal files, private reference docs or non-contract output.
- A producer adopts in one of two ways, and never changes what an existing flag prints to its
  existing callers:
  1. **Direct emission.** Its `--json` prints a `candidate-handoff/v1` envelope. This form suits a
     producer whose `--json` prints no other versioned document yet.
  2. **Lossless mapping.** Its `--json` keeps printing an existing versioned document (for
     example `code-metrics/v3`), and the plugin documents a mapping from that document to the
     envelope under its own `reference/` directory (or an active adopter note): the source `schema_version`, one row per envelope field naming the source field or
     the constant it takes, and who applies the mapping. Lossless means every envelope field is
     computed from the source document by that table alone, with no judgment, and a source field a
     candidate needs is never dropped.

An installed plugin cannot read this repository's `docs/`. An adopting plugin that cites this
contract at run time carries byte-identical copies of this file and the schema under its
`reference/` directory, generated by `scripts/sync-shared-copies.sh` and registered in
`scripts/shared-copies.txt`, as other shared contracts do. Edit this file, never a copy.

## Adopters

Adopters are discoverable by searching `plugins/` for `candidate-handoff/v1`. A plugin carries a synced copy of this contract and schema under `reference/` only when it cites the contract at run time.

## Examples and their test

`schemas/candidate-handoff/examples/` holds one envelope per `status`: `ok.json`,
`partial.json` and `gap.json`. `schemas/candidate-handoff/examples.test.sh` validates each against the
schema with `check-jsonschema`, plus generated envelopes for each `status`. It checks that the
schema rejects an unknown property on each closed object, a missing required field, a wrong
`schema_version`, out-of-range numbers (`rung`, `line`, `elapsed_ms`), unknown enum values, a
`confidence` above its rung's highest, absolute, drive-letter, backslash and `..` paths, and a
`status` that disagrees with its arrays. With `check-jsonschema` not on `PATH` it prints a skip
line and exits `0`.

## Versioning

Git history records each change. Every object but `metrics` is closed, so a v1
reader rejects any field it does not know: adding, removing or renaming a field or an enum value is
a new major version with a new `schema_version` (`candidate-handoff/v2`), and producers keep
printing v1 until their consumers read v2. A change to prose that leaves the schema alone is a
minor or patch bump of this doc, recorded in the changelog.

## Named readers

- `lib/candidate-handoff.sh`
- `schemas/candidate-handoff/candidate-handoff.schema.json`
- `plugins/ai-slop/skills/audit/scripts/detect.sh`, `plugins/attribution/skills/audit/scripts/check-stamps.sh`, `plugins/instruction-placement/scripts/detect.sh`
