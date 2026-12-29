# Step 5: Persist the PRD

Read this before drafting, writing, or locking `PRD.md`. `<plugin-root>`, `<plugin-data>`, and `medium` are resolved in `../SKILL.md` "Variables". Also read [`acceptance-criteria.md`](acceptance-criteria.md) whenever acceptance criteria are recorded or the run is `synthesize` / unattended, so the unexamined-coverage line lands in **Open questions** and `acceptance_criteria_format` resolves before bullets are written.

## Placement and overwrite rules

Derive `<topic-slug>` from the task description or current branch name (`git branch --show-current`; the task description alone when that fails), kebab-case, ≤40 chars: the slug `/planning:interview`, `/planning:design` and `/planning:plan` share for this topic. Write to `<memory_dir>/<topic-slug>/PRD.md` (default `.work/`), never committed; placement per the lifecycle artifact protocol [`<plugin-root>/reference/artifact-protocol.md`](../../../reference/artifact-protocol.md). Once it locks, paste the PRD into the pull request body or the linked issue. PRD.md sits beside the topic's `PLAN.md` and design artifacts.

When the task description carries a `Source map: #<n>` line (a `/planning:wayfind` map closed to this PRD), copy it verbatim on the line after the frontmatter: `/planning:plan` and `/work-items:decompose` (if enabled) read it from there.

When a PRD.md already exists for the topic, never silently overwrite it: offer resume, revise, or start fresh as `../SKILL.md` "Step 2. Survey before you write" defines them.

## Frontmatter

```yaml
---
status: draft         # draft | locked | superseded
tier: one-pager       # one-pager | consumer-feature | b2b-internal
created: <ISO-8601 UTC, e.g. 2026-06-04T14:30:00Z>
updated: <ISO-8601 UTC, e.g. 2026-06-04T14:30:00Z>
---
```

## Required sections

Required sections (every tier; verbosity varies):

1. **Problem**. What is broken, missed, or unmet for users today
2. **Goals**. Outcome-level, not implementation-level, plus one `Vision:` line on where the user wants this to head (`none stated` when they gave none)
3. **Non-goals**. Explicit out-of-scope items, including any setting, control or option with no stated reason. Asking for a reason never cuts an option the consuming project keeps configurable on purpose: there the option stays and its reason is recorded
4. **Users**. Primary persona(s) + 1-2 user stories in `as a <role>, I want <action>, so that <outcome>` form
5. **Success metrics**. Named metric + threshold + measurement window, tied to the repeated task users come back for; when the metric does not measure that task, say so; plus one `Stop condition:` line, the result that would end or kill the feature
6. **Quality requirements**. Non-functional requirements (NFRs): how well the product must do what it does, one line each in the `Quality requirement:` format of [`<plugin-root>/skills/interview/context/nfr-prompts.md`](../../interview/context/nfr-prompts.md), which owns the prompts and when a target is owed
7. **Dependencies / risks**. Outside-team dependencies + top 1-3 risks with mitigations
8. **Assumptions**. What the PRD takes as true without proof, each with what would show it false; `/planning:interview` carries them into the Brief's Captured assumptions
9. **Open questions**. Anything genuinely undecided that `/planning:plan` needs answered

Tier-3 (B2B) adds: **Stakeholders**, **Rollout**, **Compliance / integration**.

Each tier's template in [`templates.md`](templates.md) sets which quality prompts it covers: one-pager, only where the feature moves the current bar; consumer-feature, every prompt it touches; B2B-internal, all. Under `synthesize` or an unattended run, an unstated target goes under **Assumptions** in the `target assumed` form, never the requirement line.

## Writing rules and graduation edges

**Durability over precision.** Describe the product through its interfaces, types, and behavior contracts, not file paths or line numbers, so the PRD stays accurate after a refactor.

**Written for a product owner who scans.** Each section opens with its point and carries no more words than the meaning needs: invoke `/writing:be-concise` (if enabled) via the Skill tool, else apply it inline. The nine required sections, the tier's depth, and every metric, threshold and open question stay.

**Non-goals graduation edge.** Strictly opt-in: only when the consuming repo already keeps a rejected-concept ledger (`docs/out-of-scope/`, one file per concept; never create the directory), record there each non-goal the user confirms as permanently rejected (not a deferral), once the PRD locks: create `docs/out-of-scope/<concept>.md` on its first rejection, or re-read the existing concept file and append a line to its "Prior requests" log when it resurfaces, never rewriting the file, so the ledger answers later proposals instead of relitigating them. With no ledger, the plain Non-goals list suffices.

Test seams (where, and at how few, the feature is tested) are not a PRD concern: `/planning:design` sketches them and `/planning:plan`'s Test strategy sets them.

Optionally offer a self-contained HTML pitch view of the finalized PRD for stakeholders: static and generated, never an editor with real data; PRD.md stays the record. Write it under `<plugin-data>/views/` (keep newest 10; `<plugin-data>` per `../SKILL.md` "Variables"), never beside `PRD.md`, per the artifact protocol. Resolve `medium` (from `../SKILL.md` "Variables"; `""` if unsubstituted, never in shell) first per [`<plugin-root>/reference/rendered-view.md`](../../../reference/rendered-view.md) "Other optional views": `terminal` skips the offer.
