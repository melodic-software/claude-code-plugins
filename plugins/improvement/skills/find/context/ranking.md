# ranking: WSJF-style scoring, confidence mapping, instrument-first, dedupe order

How candidates from every dimension compete in one ranked list. The output contract (row shape,
highest value-to-effort first) lives in SKILL.md; this leaf is the scoring mechanics.

## Value-to-effort: cost of delay against job size

Rank each candidate on its **cost of delay against its job size** (the WSJF shape: cost of delay
= value + time criticality + risk reduction/opportunity enablement):

| Component | Question |
|---|---|
| Value | What does fixing this win, for users, operators, or the team? |
| Urgency (time criticality) | Does the cost grow while it waits? Is a window closing? |
| Risk reduction | Does it retire a failure mode, flakiness, or a class of toil? |
| Job size | S / M / L, the same band the row publishes |

Weigh the three cost-of-delay components together against the size band and order the list by
that judgment. A large candidate leads only when its cost of delay is correspondingly larger.

Rules that keep the ranking honest:

- Compare candidates against each other in this run, not against an absolute bar, and re-rank
  every run (a recurring sweep re-ranks; rankings are not sticky).
- The size band (S/M/L) is also the row's published size; when a size-band narrowing
  (`--small` / `--medium` / `--large`) is in effect, filter before ranking, with one
  exemption: the instrument-first candidate (below) is never filtered out by the band. When the
  target is unmeasured, that candidate is surfaced and top-ranked regardless of the requested
  band, marked `outside requested band` when it is. The hard rule wins over the filter, never
  silently the other way around.
- The value-to-effort *rationale* in the row is the one-line justification naming which
  components drive the placement.
- Ties break toward the stronger evidence rung.

In the reply, keep every field of the row shape as its own column, with one size (never a range)
and the rung number in each row. After the list, name each scan dimension that gave no candidate
and why. In an interactive run whose prompt did not already pick a row, end by asking which row to
take. An unattended run asks nothing.

## Spread: copy count ranks duplication

A duplication candidate from `/code-metrics:audit-duplication` ranks by spread, its copy count (the
class's number of instances), before its length: every copy is one more place a fix has to land
and one more example an author imitates, so risk reduction grows with the count. Between classes
with the same copy count, the longer class (`values.lines`) ranks higher. A class that is growing
(unattended.md "Growing clone classes") gains urgency, because each run it waits adds copies.
The document is mechanical and reproducible, so the citation is rung 2, for example
`audit-duplication: 6 copies, 34 lines, clone classes 41 -> 44 (rung 2)`. A sanctioned class
(in the document's `excluded[]`) is never a candidate.

Apply the **wrong-abstraction / Rule-of-Three counterweight** when ranking duplication:

- Rank candidates with `>= 3` copies, temporal co-change (copies modified together in recent
  commits), or a growing clone-class trend ahead of 2-copy static matches.
- Never pressure consolidation of accidental similarity across unrelated domains: two copies that
  merely share surface shape without co-change or a shared domain concept stay separate.
- Allow flagging parameter-bloated or branch-heavy shared abstractions (accumulating boolean flags,
  mode switches, or caller-specific special cases on a hot helper) for splitting or inlining back
  into callers when the abstraction costs more to maintain than duplication would.

## Anti-slop guardrails

Four guardrails keep recurring and unattended rankings focused on real leverage rather than
mechanical churn:

1. **Hotspot-first unattended gating.** Structural, tidying, and code-health candidates require
   non-zero recent churn inside `churn_window` (per `hotspots.md`), or an active security or CI
   failure, to qualify for unattended filing. Cold-code findings (zero commits in `churn_window`
   and no active security or CI failure) remain report-only at rung 4 / low priority unless
   explicitly requested interactively (for example, a targeted ask naming that surface). When churn
   history itself is unavailable (a recorded shallow-clone or short-history `gap:` line), report
   the gap rather than treating files as cold.
2. **Per-signal dismissal-rate circuit breaker.** Each `(producer, dimension)` signal tracks
   dismissals in `dismissed.jsonl` (shape, backward compatibility, and breaker threshold:
   `unattended.md` "Dismissed-candidate memory and circuit breaker"). When a signal reaches at
   least 10 decisions and its dismissal rate exceeds `find_dismissal_breaker_percent` (default
   `15`), demote that signal from unattended filing to report-only and emit an explicit `breaker:`
   notice naming the rate and sample size until reset or tuned.
3. **Wrong-abstraction / Rule-of-Three counterweight.** Duplication ranking prefers `>= 3` copies,
   temporal co-change, or a growing clone-class trend over 2-copy static matches, leaves
   accidental cross-domain similarity separate, and allows splitting or inlining parameter-bloated
   shared abstractions ("Spread: copy count ranks duplication" above).
4. **Counter-metric pairing.** Every speed or throughput candidate (such as PR open-to-merged cycle
   time, CI duration, or build/test runtime) cites its paired stability counter-metric (deployment
   rework rate, revert rate, or CI retry rate) in its evidence or rationale so speed optimization
   never trades away correctness. When no stability counter-metric is available from Tier 0/1/2
   sources, record an explicit `gap:` line naming the missing counter-metric rather than omitting
   it.

## Evidence strength → confidence (aligned to SKILL.md's ladder rungs)

Confidence is a function of the evidence rung, stated plainly in the row. It tempers the
cost-of-delay estimate, never inflates it:

| Rung | Evidence class | Confidence label |
|---|---|---|
| 1 | Measured telemetry (Tier 1/2 sources) | high |
| 2 | Repo and CI history (hotspots.md, ci-health.md, dependency staleness) | medium-high |
| 3 | Structural presence signals (coverage presence, TODO density, missing automation, built-but-unwired capabilities per disconnected.md) | medium-low |
| 4 | Model judgment (this session's read of the target) | low, always labeled "judgment" |

A candidate cites the *best* rung it actually has; mixing rungs in one citation is fine
(`churn rung 2 + judgment rung 4`) but the confidence label follows the weakest piece the
citation rests on. Evidence gaps never lower a candidate's rung retroactively. They are recorded
as gap lines so the reader knows what the ranking could not see.

## The instrument-first rule

When the target has **no measurement above rung 4** anywhere (no telemetry, no usable repo or
CI history), the top-ranked candidate becomes the instrumentation itself: a concrete proposal
naming *what to measure*, *where the signal lands*, and *which rung it unlocks for future
runs*. Examples: add a baseline CI workflow (unlocks rung 2 CI health per ci-health.md),
unshallow the clone (unlocks rung 2 churn per hotspots.md), configure a Tier 2 telemetry
source (unlocks rung 1).

A single dimension missing its measurement is not this rule. That is an ordinary evidence gap:
record the `gap:` line, rank the dimension's candidates on the rung they do have, and propose
instrumentation for it as a normal candidate competing on value-to-effort like any other.

With no measurement at all, creating the measurement is the highest-value move, because it
unlocks every future ranking. The instrumentation candidate is handed to the pipeline like any
other improvement: it is not a disclaimer, it is the recommendation.

Ranking it: value and risk-reduction inherit from what the missing measurement would rank
(usually high); size is typically S or M. That is why it genuinely rises to the top rather
than being pinned there artificially.

## Dedupe and dismissed-candidate memory: consultation order

Two memories are consulted, in this order, and they answer different questions:

1. **Dismissed-candidate memory first, during candidate assembly** (both modes). Read the
   dismissed memory keyed alongside the reports (home, shape, and per-signal circuit breaker:
   unattended.md) and suppress matching candidates before ranking is presented or any filing
   happens. In unattended mode, also evaluate the per-signal dismissal-rate circuit breaker over
   entries carrying `producer` and `dimension` (entries lacking those fields still suppress
   matching candidates and are ignored by breaker counts). Suppression is a soft default: the
   invocation prompt can override it ("include previously dismissed candidates"), and the report
   notes how many were suppressed and any active `breaker:` notices.
2. **Open-work-item dedupe at filing time, per candidate.** Before filing (unattended) or
   offering to file (interactive), run the tracker's search-before-create pre-flight.
   `work-items:track`'s add action carries it (adapter "Search items", `--state all`). Run the
   search *before* spending a cap slot, so a duplicate never counts against the adaptive
   filing cap. A match means skip-and-note in the report (filing duplicates is a bug, not a
   tuning knob), not silently drop. The search only skips an obvious repeat; whether an item
   that was filed duplicates another is intake triage's decision, never this skill's.

The order matters: memory prunes the candidate set; tracker dedupe guards each individual
filing. Reversing it wastes tracker queries on candidates the operator already said no to.
