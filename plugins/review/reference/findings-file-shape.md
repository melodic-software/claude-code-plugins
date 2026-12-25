# Findings-file contract

The shape a findings file must have, and the rules binding whoever writes one.

This file sits at plugin level, outside every skill directory, because it is a
spec that components outside this plugin must read to conform. The repo-level
detector-findings convention cites it, and a convention cannot reach into a
skill's private `context/` tree. `review:fanout` reads it as its own writer
contract; a third-party detector reads it to produce a file the fix action will
consume.

## Findings-writer contract

Persist the ranked report (post-normalization) to the findings location defined in [`change-set.md`](change-set.md) "Findings location" (SKILL.md "Shared inputs"):

```bash
TS="$(date -u +%Y%m%dT%H%M%SZ)"   # colon-free, Windows-safe
# write to <findings-location>/${TS}-<topic>.md   (<topic> sanitized to [a-z0-9._-])
```

**Relativize machine paths before writing**: strip the repo root, replace the home directory with `~`. Findings cite `file:line` repo-relative only.

**Never overwrite an existing path.** The timestamp has second resolution and the topic is producer-chosen, so `${TS}-<topic>.md` can already exist when another producer wrote in the same second under the same topic. Write `${TS}-<topic>-2.md` instead (the smallest integer `>= 2` whose path is free); the timestamp prefix keeps the directory's name sort chronological either way. Overwriting destroys that producer's findings before the fix action ever sees them, and no consumer can recover them. This is producer hygiene, not an identity: the fix action identifies a consumed file by its content digest ([`fix-pass-mode.md`](../skills/fanout/context/fix-pass-mode.md) "Step 1: Build the merge set"), never by the shape of its name, so a producer that ignores this rule loses only its own findings and can never corrupt the merge.

### Findings-file shape (stable contract, the fix action consumes it)

```markdown
---
type: review-findings
date: <ISO-8601 UTC>
branch: <branch>
tier: <small|medium|large>
---

## Findings

| Rank | Tier | Confidence | Location | Surface(s) | Finding | Action |
|------|------|------------|----------|------------|---------|--------|
| 1 | CRITICAL | high | path:line | code-reviewer, pr-review-toolkit | ... | ... |

## By dimension

<the same findings regrouped under one `### <dimension>` heading per Stage-0 category present, rows in merged-rank order with their rank numbers unchanged>

## By axis

### Spec

| Rank | Tier | Confidence | Location | Surface(s) | Finding | Action | Act on |
|------|------|------------|----------|------------|---------|--------|--------|
<every finding whose axis is spec, rows in merged-rank order with their rank numbers and the Surface(s) column unchanged, then `yes` for the first <fanout_act_on_cap> rows and `no` for the rest; `none` in place of the table when there is no such finding>

### Standards

<every other finding, in the same table with its header row, its Act on count starting again at 1; `none` in place of the table when there is no such finding>

## Unparsed

<raw text of any finding Stage 0 could not parse, never dropped>

## Surfaces

Ran: [...]. Returned no result: [...] (with cause when known).
```

**`date:` must be the instant the file is written**, not the date of the commit under review, not a scan date, not a template constant. `review:fanout` writes the same UTC instant its file name carries. The consumer leans on this: with no digest to compare (a pre-0.20.0 record), `date:` is the only evidence that a same-named file is a newer file rather than the one already consumed ([`fix-pass-mode.md`](../skills/fanout/context/fix-pass-mode.md) "Step 1"). A producer that declares a constant `date:` makes its files indistinguishable by age, which is why that comparison subtracts only on a strictly older candidate and keeps everything else. The file name must also end in `.md`, which is what makes it visible to the consumer's scan at all.

`date`, `tier`, the `## By dimension` breakdown, the `## By axis` breakdown, the `## Unparsed` appendix, and the `## Surfaces` reconciliation line are required **of `review:fanout`'s own writer**, where they keep the report honest about coverage and never silently drop a finding. They are not the admission test: a third-party producer that omits them is still consumed, on the terms in [`fix-pass-mode.md`](../skills/fanout/context/fix-pass-mode.md) "Step 1: Build the merge set". Emit them anyway. A detector that does contributes its coverage to the merged report instead of a blank. The dimension breakdown exists because a merged rank can mask one dimension failing badly while the others pass; the fix action parses `## Findings`, `## Unparsed`, `## Dismissed`, `## Surfaces`, and `tier:`, unioning the last two across producers, but not the breakdown, so the breakdown alone is presentation-additive.

**`## By axis`** lists every finding in `## Findings` exactly once, under `### Spec` or `### Standards`, by the axis rule in [`findings-normalization.md`](findings-normalization.md) "Axis assignment". `### Spec` comes first so a gap against the change's stated purpose is not buried under many standards findings. Rows keep their merged-rank order, their rank numbers and their `Surface(s)` cell, so the agreement between surfaces shows under both headings. A heading with no finding reads `none`. Each row ends with an `Act on` cell: `yes` for the first `fanout_act_on_cap` rows under its heading, counted under each heading on its own, and `no` for every later row and for a row listed under `## Dismissed`, which is not counted; every row stays in the report (the key: [`config.md`](config.md)). The fix action does not parse `## By axis`, as it does not parse `## By dimension`.

**`## Evidence`** follows `## Surfaces` only when `reproduce_findings` is not `off`: one row per finding in `## Findings`, `| Rank | Location | Label | Basis |`, then the `Checks proposed:` line, as [`findings-normalization.md`](findings-normalization.md) "Stage 5: Proof" writes them. Under `require` in an unattended run, the line that stage names comes first in the body, before `## Findings`. With `reproduce_findings: off` neither appears and the file is unchanged. The fix action does not parse `## Evidence`. Under `label` and `require` alike, a `refuted` row is demoted to `low` confidence with a `## Dismissed` line, and `require` demotes every other unreproduced row at or above the floor the same way. The fix action parses `## Dismissed` and surfaces, never applies, every row a consumed file lists there or that carries `low` confidence, whatever its class, and a row dismissed in any consumed file stays dismissed after its merge ([`fix-pass-mode.md`](../skills/fanout/context/fix-pass-mode.md) "Step 2: Merge, then classify by finding class"). That parse needs each `## Dismissed` line to lead with the row's rank and `Location` in this file: `- <rank>, <Location>: <reason>`.

**Cell-escaping rule (required, the fix action parses this table):** inside `Finding` and `Action` cells, escape a literal `|` by adding a `\` only when an even number of backslashes precedes it (so an unescaped `|` becomes `\|` and an even run such as `\\|` becomes `\\\|`, matching the reader's backslash-parity split) and replace newlines with spaces. Reviewer text routinely contains pipes (TypeScript unions, shell pipelines); unescaped, a row splits into phantom columns and the fix action misreads it.

**Multiple producers, one directory.** Nothing authenticates the writer: this shape is the whole integration contract, so any component that writes a conforming file reaches the fix action without a fanout edit. The fix action therefore consumes the merged set of unconsumed conforming files for the exact current branch and marks what it consumed by content digest, not by file name. See [`fix-pass-mode.md`](../skills/fanout/context/fix-pass-mode.md) "Step 1: Build the merge set".

The detector-findings convention owns the rules binding a non-fanout producer, covering where it writes, which fields it computes for itself, its coexistence obligations, and what it may omit:
<https://raw.githubusercontent.com/melodic-software/claude-code-plugins/main/lib/references/detector-findings.md>.
The contract owns every general producer rule; this section records fanout's own writer contract.
