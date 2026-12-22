# Persisting findings: this skill's read of the detector-findings contract

**Read the producer contract before the first write**:
[`reference/detector-findings.md`](../../../reference/detector-findings.md) in this plugin's root, two directories above this skill's base directory.
It owns the shape's authority, where the file goes, the producer-computed fields, the coexistence
obligations, the self-ignore guard, and what a minimal producer may omit. This file adds only what
an `audit-noise` run decides for itself. Where the two disagree, the contract wins and this file is
the defect.

**If the contract cannot be read, do not write.** Report that the destination and the guard
could not be resolved from their owner, and stop. An invented destination reports success while
the consumer never scans that path.

Read those parts by section, not the whole file, which is too long for one read: list the headings
with `grep -n '^## '`, then read "Where the file goes", "The four producer-owned fields",
"Coexisting with other producers", "Emitting more than once" and "What a minimally conforming
producer may omit".
Read a severity crosswalk row only for a rule whose row you compose by hand; the script owns the rest.

## This does not loosen the read-only contract

The skill body's read-only hard rule holds: **target mutation is forbidden unconditionally;
artifact emission is not target mutation.** No audited file becomes writable. The findings file is
a **proposal artifact**, a new file in the gitignored memory tier that reaches `review:fanout`'s
`fix` action, itself human-gated. Persisting is opt-in behind `--persist-findings`; a bare
invocation reports and stops. Never describe the findings file to an operator as a change that has
been made.

## Where the file goes

Resolve the destination and the self-ignore guard per the contract's "Where the file goes" section,
then prove the destination is outside tracked space before writing: a destination that cannot be
proven is reported and not written to.

File name: `${TS}-audit-noise.md`, `TS="$(date -u +%Y%m%dT%H%M%SZ)"` (colon-free, Windows-safe).
Never overwrite: when the path exists, take `-2`, `-3`, the smallest free integer.
`emit-findings.sh` does this itself.

## The body-scope fence is not optional and not the caller's alone

`plugins/skill-quality/scripts/check-skill.sh` warns when a `'trigger phrase'` present at the base
ref is missing from the working tree. A remediation that edits a `description`, a `when_to_use`, or
a quoted trigger phrase is an auto-invocation regression: the description stops routing that
phrase's intent. Two consequences bind every run:

- `detect.sh` never leaves YAML frontmatter, so no scanner row can point into one.
- Do **not** rely on that alone. `emit-findings.sh` recomputes the frontmatter fence over its input
  and also declines any body row quoting a trigger phrase from the file's own `description` or
  `when_to_use`. A fence that lives only in the caller is one caller away from being bypassed.

A prohibition inside a `description` is a real observation and still belongs in the **human
report**, never the relay.

## Compose by script, not by hand

Once the destination is resolved and the contract read succeeded, run
`${CLAUDE_SKILL_DIR}/scripts/emit-findings.sh --from <detect output file> --out <resolved path>`.
The script owns the mechanical half: the fence recomputation, cell assembly and escaping, tier
lookup (a mirror of the crosswalk, whose row stays authoritative), rank ordering, the
non-overwrite suffix, and the `## Surfaces` counts. The model owns everything before the script
(destination resolution, the read-and-refuse gate, the self-ignore guard) and after it (reading
the written file's head to confirm shape, and, when the consuming project defines its own severity
vocabulary, mapping to it by editing the written file's `Tier` cells per the contract's
consumer-precedence rule).

## Which findings enter the file

**Only `negation`.** The other eight scanner shapes (`citation`, `ghost-ref`, `preamble`,
`enum-list`, `scope-meta`, `plan-reference`, `conversational-antecedent`, `ticket-pr-residue`) have
no severity-crosswalk row, and the contract admits no row whose tier cannot be looked up from one.
They stay in the human report and are counted in `## Surfaces` as
`reason=no-severity-crosswalk-row`: declined, never silently dropped. The count is the one
`audit_noise_detect_shapes_into` in `scripts/lib/noise-shapes.sh` actually appends, plus
`negation`; re-derive it there rather than trusting this sentence.

| Scanner shape | Rule id | Tier |
|---|---|---|
| `negation` | `docs-hygiene/audit-noise/rule-negation-without-positive` | IMPORTANT |

The scanner's carve-outs (paired positive, hard guardrail, worked example) already ran at
classification time, so a carved-out candidate reaches neither this file **nor the human report**.
One candidate gets one disposition on every surface, as the contract's "fall-through takes effect
before the producer's FIRST output" requires of a producer with more than one output surface.

The judgment lane's dismissal grounds still apply **before** persistence: a document *about* the
pattern, and a shape-definition or output-schema example matching its own pattern (SKILL.md
"Dismissal grounds"), are not findings. Drop those candidates from the scan output handed to
`--from` rather than emitting and retracting.

**Count what you drop.** Rows removed before the writer sees them would be invisible in
`## Surfaces`, the silent decline the contract forbids. Pass the number through:
`--declined-carveout <n>`, which records it as its own counted line. Zero dropped → omit the flag.

**Targets outside the repository never reach the relay.** `Location` is contractually
repo-relative and the fix action fences each remediation to it, so `emit-findings.sh` declines any
row whose path is not under the repo root and counts it as `reason=outside-repo-root`. Those
findings still belong in the **human report**.

## What each cell says

- **`branch:`** is `git branch --show-current` verbatim. In a pass over another repository
  (SKILL.md "Several repositories") it is the branch the pass read, passed as `--branch`, since
  a detached scratch worktree has no current branch. With no branch resolvable the script
  refuses and writes nothing: the consumer admits a candidate only on an exact branch match, so a
  branch-less file could never match.
- **`Location`** is `<repo-relative path>:<line>`; never the file alone.
- **`Surface(s)`** is `docs-hygiene:audit-noise`.
- **`Finding`** leads with the qualified rule id and the fired prohibition in the run's own values
  (`prohibition="do not"`), then the excerpt. No rubric reasoning.
- **`Action`** states the **rewrite to the positive target**. The remediation is never a deletion:
  the constraint survives and only its framing changes, so no `Action` cell may instruct removal of
  the instruction itself.
- **`Tier`** is looked up from the rule's crosswalk row (IMPORTANT), then mapped to the consuming
  project's severity vocabulary when it defines one. **`Confidence`** is `high` on every emitted
  row: a deterministic detector fired, and confidence is confidence-of-realness. That the repair
  needs authorial judgment is said in the crosswalk's `Auto-applicable` cell and the `Action`
  wording, never by downgrading `Confidence`.

## Surfaces, and when the file is written at all

`## Surfaces` names `docs-hygiene:audit-noise` once, states what was scanned, and carries the
declined counts per shape and reason. Omit `tier:`, `## By dimension`, and `## Unparsed`.

- Findings to emit → write.
- Files scanned, zero emittable findings → write anyway with the empty `## Findings` header:
  coverage is the payload.
- Nothing scanned (empty target set, everything excluded) → write nothing; say so in the report.

## Re-running

A re-run writes what it currently finds and never replays: never re-emit a previous file, never
copy rows forward. After the relay's `fix` disposes of a row, re-run the scan and emit a fresh file
so no stale findings file survives its own remediation.
