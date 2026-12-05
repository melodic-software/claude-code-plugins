# Agent review: the reviewer brief and the recorded verdict

On an agent-reviewed run (`SKILL.md` "Agent-reviewed acceptance") each finding gets two reviewers,
one per lens. This file is what each reviewer is told and what its verdict must hold before the
finding counts as accepted.

## Dispatch

One reviewer per lens per finding: two subagents for each finding, none shared with another finding.
Dispatch each as a read-only subagent, the built-in `Explore` type, so the reviewer cannot write
the file it is judging. Pointer: for what that type can and cannot do, fetch
[sub-agents § Built-in subagents](https://code.claude.com/docs/en/sub-agents#built-in-subagents)
live.

The brief carries exactly one finding: its repository and `IP-<n>`, the full record as the
artifact holds it, the run's quote-check result for each record its `Mechanics` field names (with
the "unverified as of `<date>`" label where one applies), and the lens below. It carries no other
finding, no summary of the run, and no verdict from the other lens, so neither review leans on the
other.

## The two lenses

- **Loading.** Will the destination still reach the agent where this content is needed? The
  reviewer checks that the proposed `paths:` glob covers the files the content actually governs,
  that a nested `AGENTS.md` destination is one the shim or native reading will load, and that the
  cost the record states (not inherited by a subagent, absent until its trigger fires, return after
  compaction) is acceptable for this content, citing the mechanics records named in the brief.
- **Truth.** Is the finding true of the repository as it stands? The reviewer reads the cited
  source range and checks that it holds the content the record describes, that the content is
  narrower (or, on the promote direction, wider) than its current surface in the way the record
  claims, and that it falls in none of the rubric's hard-deny classes.

A reviewer judges the finding as written. It does not propose another destination, a different
glob or a rewrite: a finding it cannot accept as written is a decline, and the fix is a re-audit.

## The verdict

The reviewer returns one verdict:

```text
<owner/name> IP-<n> <loading|truth> <accept|decline>
Evidence: <the files, line ranges, glob match counts and mechanics records it checked>
```

The verdict is void, and the finding stays `pending`, when it names a different finding or more
than one, names no lens or the wrong one, carries no evidence, or came from the session that
applies the move.

`realign` writes both verdicts into the finding's `Review` field verbatim
(`../../../context/findings-artifact.md` "Finding record"). It never writes a verdict of its own.

## The run

- **Accepted means both accept.** Write both verdicts into `Review` first. When both accept and
  neither is void, record `accepted` and apply the finding under `SKILL.md` "Execution".
- **A decline** keeps its verdicts in `Review`, leaves the finding `pending`, and is reported with
  its evidence. No `declined` status, no suppression entry.
- **Everything else holds.** The quote check, suppression sweep and staleness checks run before any
  reviewer is dispatched. A drifted `Mechanics` record still blocks the finding. A held-back item
  gets no reviewer, since no review can give it a destination. A finding whose source changed after
  its review returns to `pending` and needs two fresh reviews. A dirty tree is reported and stops
  the run before the first edit.
- **Proof of loading.** Run `verify-load.sh` (`SKILL.md` "Execution" step 5) on each repository's
  first applied finding and on any finding whose loading verdict asks for it. `VERDICT UNKNOWN`
  leaves the finding `blocked`.
- **Report back.** Return each finding's status and both verdicts to the dispatcher.
