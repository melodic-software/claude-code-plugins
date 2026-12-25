# Instruction exception register: what a trimming pass may not delete

Owner doc for the classes of standing instruction that survive an instruction-audit trim on
consequence grounds, whatever a length, redundancy, or model-era check says about them.

The register exists because subtraction guidance has no natural floor. The current generation of
prompting guidance is explicitly subtractive: strip prescriptive step-by-step instructions, let the model use
judgment, delete rules written for older models. That guidance is sound and this repo follows it,
but it is stated for behavioral rules and carries a carve-out its own wording leaves undefined,
"avoid making them overconstrained, **except in highly important areas**". Without a written
answer to which areas those are, a trimming pass has no principled stopping point.

## The classes are Gate 0's, adopted by reference

The consequence classes this register protects are exactly the six hard-deny classes in
[`plugins/instruction-placement/context/routing-rubric.md`](../../plugins/instruction-placement/context/routing-rubric.md),
Gate 0: `irreversible-action`, `secret-handling`, `data-integrity`, `external-publication`,
`legal-compliance`, `agent-authority`.

**This document does not restate that table, and no other surface may fork it.** The class list has
a single owner, so one concern keeps one adjudication chain. A second enumeration under a second
name is the drift this repo has already paid for elsewhere.

What this register adds is the **operation**. Gate 0 governs *relocation*: whether a rule may be
demoted out of an always-loaded surface into a path-scoped or skill destination. Deletion is a
different operation with a strictly worse failure mode, because a demoted rule that fails to fire is
recoverable by re-promoting it while a deleted rule leaves nothing to re-promote. So:

> A candidate matching any Gate 0 class is **not deletable** by an instruction-audit trim. It may be
> compressed in place, given a rationale, or converted to a deterministic mechanism such as a hook.
> It is never removed on redundancy, brevity, or "the model already does this" grounds.

## Non-exhaustive, and tighten-only

Both properties matter, and neither is decoration:

- **Non-exhaustive.** The classes are the recognized floor, never the complete set of things worth
  keeping. **Omission from this register is not license to delete.** A rule outside every class is
  judged on its own merits by the auditing skill's normal criteria, exactly as it was before this
  document existed; it does not inherit a deletion warrant from its absence here.
- **Tighten-only.** A consuming repo or a downstream skill may add protected classes. Nothing that
  reads this register may use it to *weaken* a protection, and no argument, including an operator
  asking in the moment, removes a Gate 0 class from the protected set. That is Gate 0's own rule and
  it travels with the classes.

**Recognition is by consequence, not by phrasing**, also inherited from Gate 0. Ask what breaks when
the instruction is absent at the moment it was needed, not how the sentence is worded. A one-line
"never force-push a shared branch" is a protected rail; a paragraph preferring one git subcommand
over another is style.

**A keep-list from outside guidance maps onto the classes; it never becomes a second list.** When
guidance that removes structure names what to keep, each item is recognized under a Gate 0 class
by consequence: a required approval, an owner policy that bounds what an agent decides, a hard
limit kept as a backstop (a spend cap, a timeout), and a security control (a deny rule, a
permission boundary) are `agent-authority`, or the class the boundary protects. A prescribed step
kept because its order or completeness matters is not a class here: the instruction-audit catalog
keeps it with a fence on the row that would flag it, as it keeps a reviewer independent of the
work it checks.

## Who consumes this

| Consumer | How it uses the register |
|---|---|
| `harness-config:audit-instructions` | Deletion-class criteria (I1, I4, I5, I8's enforced-step route, and the I8 rows whose removals verify per its Deletion tiers) hold back a candidate matching a protected class and report the hold rather than proposing the cut |
| `harness-memory:audit` | C8 holds a memory-layer instruction matching a protected class when a deterministic check enforces it, reporting the hold and the check rather than flagging the prose for deletion |
| `harness-config:unhobble` | The bare-baseline experiment may strip a protected rule during the run, since the strip is reversible and branch-local, but Phase 4 restores it regardless of whether the ledger logged a stumble against it. A protected rule is never left deleted on the evidence of "no stumble was observed", and it never enters a deletion watch. A consequential rule outside the register is deletable only when a closed watch has zero attributed rows |
| `review:security-review` | The instruction-surface lens reads the register on any diff that deletes, narrows, or softens a standing instruction, and its skip gate may not wave such a diff through as prose-only. This is the review half of a guardrail deletion: the holds above act only inside the trimming skills listed above, while a deletion by hand or by any other route meets this lens when its pull request is reviewed (#3566) |
| `review` plugin's `security-reviewer` agent | Behind `/review:quality-gate` security mode and `/review:fanout`. Applies the same lens whenever either dispatches it; `/review:fanout` dispatches it by its tier rule, so a small diff touching no security-sensitive path does not reach it |
| `instruction-placement:*` | Unchanged. It owns the classes and the relocation verdict; this register is the deletion counterpart and defers to it on class membership |

A consumer that reads this register names it in its own criteria text. A register nothing consumes
changes no behavior, which is the failure mode this table exists to prevent.

## What this is not

- Not a second opinion on relocation. Gate 0 decides that, and a candidate held here may still be
  legitimately relocated.
- Not a suppression record. A finding an operator has judged and accepted is the
  [finding-suppression](finding-suppression.md) convention's axis.
- Not a license to keep everything. The subtractive posture stands for every candidate outside the
  protected classes, and compression in place remains the right answer for a protected rule that has
  genuinely grown bloated.

## Provenance

The carve-out this register answers is quoted from a vendor-voice source and carries that
source's status: the wording is first-party, the definition of "highly important areas" is this
repo's own and is not claimed to be upstream doctrine.

## Named readers

- `plugins/harness-config/skills/audit-instructions/reference/criteria.md`
- `plugins/harness-config/skills/unhobble/reference/readd.md`
- `plugins/harness-config/skills/unhobble/reference/snapshot.md`
- `plugins/harness-memory/skills/audit/reference/criteria.md`
- `plugins/instruction-placement/context/routing-rubric.md`
- `plugins/review/agents/security-reviewer.md`
- `plugins/review/skills/security-review/SKILL.md`
- `plugins/source-control/skills/babysit-prs/scripts/babysit_review_evidence.py`
