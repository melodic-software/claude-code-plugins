# `batch` action: multi-candidate orchestration

## Contents

- [When to invoke](#when-to-invoke)
- [Inputs](#inputs)
- [Steps](#steps)
- [Step 1: Verify filter (hard gate for batches ≥5)](#step-1-verify-filter-hard-gate-for-batches-5)
- [Step 2: Filter](#step-2-filter)
- [Step 3: File-overlap matrix](#step-3-file-overlap-matrix)
- [Step 4: Wave grouping (graph coloring)](#step-4-wave-grouping-graph-coloring)
- [Step 5: Dispatch policy](#step-5-dispatch-policy)
- [Step 6: Per-dispatch capture](#step-6-per-dispatch-capture)
- [Step 7: Batch audit log](#step-7-batch-audit-log)
- [Side observations](#side-observations)
- [Recheck triggers](#recheck-triggers)
- [Cross-references](#cross-references)

Multi-candidate orchestration. Computes a file-overlap matrix across candidates, dispatches refuse-fast `verify` to filter, then runs `plan`/`execute` in non-overlapping parallel waves or strict sequential order (concurrent-write risk → sequential by default).

Loaded by `/docs-hygiene:extract-ssot batch <cluster-list>`. Private surface. Invoke via `/docs-hygiene:extract-ssot batch`, never cite this file directly (contract: `/docs-hygiene:audit-encapsulation`).

## When to invoke

| Use case | Invoke |
|----------|--------|
| `/docs-hygiene:extract-ssot identify` produced 5+ candidates and you want efficient orchestration | YES |
| Manual list of candidates to migrate in one pass | YES |
| Single candidate | NO. Use `/docs-hygiene:extract-ssot plan <name>` directly |
| < 3 candidates | NO. Manual sequential dispatch is simpler |

This is not the bundled Claude Code `/batch` skill, which is codebase-wide parallel change orchestration. This `batch` action is local SSOT-cluster orchestration instead.

- **Pointer**: for what bundled `/batch` does, read its entry at [All commands](https://code.claude.com/docs/en/commands#all-commands) live.

## Inputs

```text
/docs-hygiene:extract-ssot batch <candidate-1> [<candidate-2> ... <candidate-N>]
  [--min-instances=<N>] [--buckets=<list>] [--fix] [--dry-run] [--yes] [--parallel-waves]
  [--commit-mode=<per-wave|single|none>]
```

Or resume from working notes if a `batch` phase is mid-flight.

Candidate names match `/docs-hygiene:extract-ssot identify` output's cluster names.

`--min-instances`, `--buckets`, `--fix`, `--dry-run`, and `--yes` pass through to the batch surface
with the semantics defined in `actions/identify.md` "Flags": `--min-instances` / `--buckets` filter
which buckets enter the dispatch list, and `--fix` / `--dry-run` / `--yes` govern the
non-abstracting remedy sweep. `--fix` never creates an artifact in any wave. `--commit-mode` sets
how many commits the batch lands (`context/orchestrated-mode.md` "Cadence and commits").

## Steps

```text
1. For each candidate: invoke `verify <candidate>` (Tier 0 grep, citation state, etc.)
2. Filter: drop REFUSE-* candidates; keep PROCEED + WARN
3. Compute file-overlap matrix across surviving candidates
4. Group into non-overlapping waves (graph coloring on overlap matrix)
5. Dispatch wave-by-wave; sequential within wave when shared files exist
6. Per dispatch: capture verdict
7. Write a batch audit log entry to the working notes
```

## Step 1: Verify filter (hard gate for batches ≥5)

For each candidate, invoke `verify` (a private action, see `actions/verify.md`). Capture per-candidate output.

**Hard-gate rule:** when `<cluster-list>` size ≥ 5, `verify` is mandatory before any `plan`/`execute` dispatch. Refuse fast at this step rather than spawning subagents on false-positive candidates. Subagent identify passes routinely produce ~95% FP rates without per-cluster Tier 0 verification; gating here prevents wasted dispatches. Smaller batches (1-4 candidates) may skip `verify` per user discretion (the action is still optional there).

If the batch fails the verify-gate (≥80% candidates REFUSE), abort the batch and surface the diagnostic to the user. It likely signals the identify pass needs hardening per the Discrimination rules in `actions/identify.md`. Don't dispatch `plan`/`execute` on the surviving 20%; the user picks scope manually.

Each verdict carries the bucket `verify` Gate 1 assigned. A sub-three bucket is not a refusal. An
N=1 or N=2 candidate PROCEEDs with its non-abstracting remedies and stays in the dispatch list.
A semantic candidate (`identify` forms c2/i) is counted by `verify` Gate 1's reading-derived roster,
not by phrase grep, so this filter must not drop it as `REFUSE-not-found` on a one-file grep hit.

```yaml
candidate: <name>
verify-status: PROCEED | REFUSE-{reason} | WARN
bucket: N=1 | N=2 | N>=3
permitted-remedies: [...]
verify-evidence: [...]
```

Output forms the batch summary's first two columns.

## Step 2: Filter

Drop candidates with `REFUSE-*` status from the dispatch list. Keep `PROCEED` + `WARN` at every
bucket. N=1 and N=2 candidates survive the filter and dispatch with the non-abstracting remedies
their bucket permits, never an artifact-creating one. Apply `--min-instances` / `--buckets` here as
a second, caller-chosen filter; record what they excluded so a suppressed bucket does not read as an
empty one. Surface the dropped candidates with reasons in the batch audit log so the user sees the
refuse-fast savings.

The ≥80%-refusal abort check counts only `REFUSE-*` verdicts. Bucket distribution is a reporting
fact, not a refusal. A roster that is mostly N=1 is a healthy finding, not a failed identify pass.

## Step 3: File-overlap matrix

For each surviving candidate, identify the file set the candidate would touch:

- ALLOWED list from the candidate spec (output target file + sweep call sites)
- FORBIDDEN list (other candidates' territory; previous-batch territory)

Compute overlap:

```text
        | C1   | C2   | C3   | C4   |
   C1   |  -   |  ∅   |  X   |  ∅   |
   C2   |  ∅   |  -   |  ∅   |  X   |
   C3   |  X   |  ∅   |  -   |  ∅   |
   C4   |  ∅   |  X   |  ∅   |  -   |
```

`X` = at least one shared file (write conflict); `∅` = disjoint.

Implementation: for each pair (Ci, Cj), grep both candidate specs for ALLOWED files, intersect sets. If the intersection is non-empty, mark `X`. Capture the full intersection list in the audit log.

## Step 4: Wave grouping (graph coloring)

Build an undirected graph: nodes = candidates, edges = `X` overlaps. Color with greedy graph-coloring; nodes of the same color = one wave.

Naive heuristic when N < 10:

- Sort candidates by overlap-degree (highest first)
- Wave 1 = highest-degree candidate; add candidates with no edge to wave-1 members
- Wave 2 = next highest-degree candidate not yet assigned; same rule
- Repeat

Output: wave-grouped candidate list:

```yaml
waves:
  - wave: 1
    candidates: [C1, C2]
  - wave: 2
    candidates: [C3, C4]
```

## Step 5: Dispatch policy

**Sequential within wave when any of:**

- Wave has > 1 candidate and any pair has shared files
- Wave touches files that another wave already touched in this batch (chronological dependency)
- Candidate has `verify-status: WARN` (an extra adversarial-review step is warranted)

**Parallel within wave allowed when all of:**

- All candidates in the wave are pairwise disjoint per the overlap matrix
- No candidate touches files already edited in earlier waves
- All candidates have `verify-status: PROCEED` (HIGH confidence)

Default: sequential. Parallel is opt-in via the batch-action argument `--parallel-waves`. The default conservatism is intentional.

**Worker concurrency and rate limits.** Whatever the wave grouping allows, concurrent worker
dispatches stay under the `context/orchestrated-mode.md` ceiling (default 2, static) and honor its
between-dispatch rate-limits check when the consuming machine exposes the guard's snapshot.
Wave grouping decides *what may* run together; the ceiling decides *how much* actually does.

**Dependent clusters.** A worker on a cluster that shares files with an earlier one re-runs `verify`
Gates 0 and 1 before editing. The first verdict is a snapshot: the earlier cluster's deletions can
leave nothing to migrate, and then the right result is a refusal.

**What a worker reads.** Its prompt names `actions/verify.md`, `context/execution-checklist.md` and the
candidate's own spec. Workers never edit this plugin's files.

## Step 6: Per-dispatch capture

Each subagent return value contains:

```yaml
candidate: <name>
verdict: EXTRACTED | REMEDIED-{remedy} | REFUSED-{reason} | DEFERRED
files-modified: [...]
sanity-check-evidence: [...]
```

`REMEDIED-{remedy}` is the verdict for a completed non-abstracting remedy, `{remedy}` one of
`trim-to-citation` / `normalize-wording` / `name-an-owner` / `edit-existing-rule`. It is the outcome
a sub-three bucket produces, since none of those creates an artifact. `EXTRACTED` remains the N≥3
artifact-creation outcome.

## Step 7: Batch audit log

Append to the working notes:

```markdown
---
type: batch
date: <ISO-8601 UTC, e.g. 2026-06-04T14:30:00Z>
batch-size: <N>
---

## Batch summary

| # | Candidate | Bucket | Verify | Verdict | Wave | Files modified |
|---|-----------|--------|--------|---------|------|----------------|
| 1 | C1 | N≥3 | PROCEED | EXTRACTED | 1 | path1, path2 |
| 2 | C2 | N≥3 | PROCEED | REFUSED-low-roi | 1 | (none) |
| 3 | C3 | N=1 | REFUSE-already-cites-canonical | (skipped) | (n/a) | (none) |
| 4 | C4 | N=2 | PROCEED | REMEDIED-name-an-owner | 2 | path3, path4 |
| ... | | | | | | |

## File-overlap matrix
<full matrix from Step 3>

## Wave plan
<wave grouping from Step 4>

## Dispatch policy
- Sequential / parallel + rationale

## New patterns
- <a survey or gate failure no `verify` gate covers, with its evidence> (if any)

## Refuse-fast savings
<n> candidates refused at verify; <n> subagent dispatches saved
```

The log doubles as the batch retrospective and as source material for the PR description. When it
records a new pattern, offer to file it as an issue on the marketplace repository: an edit to this
plugin's installed files is lost at the next update.
That repository is public. Describe the pattern in general terms, without paths, names or quoted text
from the user's repository, and show the user the exact title and body before you file it.

## Side observations

Keep side notes to the ones a reader must act on now:

- If multiple candidates surface the same refuse-pattern (e.g. 3 candidates REFUSE-already-cites-canonical for the same canonical file), surface one side observation suggesting the canonical file document a stable heading for its audience; batch the rest into the log
- If all candidates in a wave PROCEED but the wave's parallel-vs-sequential choice was nontrivial, surface the rationale (so the user can adjust `--parallel-waves` next time)

## Recheck triggers

| Condition | Action |
|-----------|--------|
| Claude Code ships file-level locking for concurrent sessions | Re-evaluate parallel-by-default; relax the sequential-within-wave constraint |
| The `verify` action ships a new gate (Gate 7+) | Update the Step 1 verify filter to capture new reason codes |
| Anthropic ships a canonical batch/multi-target action convention for skills | Re-align the Step 5 dispatch policy; expose `--parallel-waves` differently if upstream prescribes |
| `/docs-hygiene:extract-ssot batch` consistently produces > 50% refuse-fast filtering | Diagnostic signal that the `/docs-hygiene:extract-ssot identify` survey heuristic needs tuning; say so in the batch log |

## Cross-references

- `actions/verify.md`: Step 1 sub-routine; refuse-fast gate per candidate
- `context/anti-patterns.md` #13: the deletion-only sweep behind a `REFUSE-already-cites-canonical` verdict
- SKILL.md "Evidence discipline": subagent return values are synthesis by default; verify them before acting
- `/docs-hygiene:extract-ssot identify`: produces the ranked candidate list this batch action consumes
- Bundled Claude Code `/batch` skill: a distinct concern (worktree-parallelized polyglot refactor); the record for what it does sits above the Inputs section of this file, and SKILL.md "What this skill does NOT do" carries the same boundary
