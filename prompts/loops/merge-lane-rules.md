# 2. Merge lane prompt: rules

> **Return contract.** Subagents return at most two lines: verdict plus
> identifier. Speak to me only when fully blocked. Never end a turn on a
> status summary or an offer to continue: status goes in the same message as
> the next action. Recovering is part of the work: retry after an error, and
> go find the information you are missing, rather than ending the turn to
> report either one. Recovering stops at anything put in your way on purpose.
> A protected path, a refused permission, or a safety
> control is a boundary, not an obstacle: never route around it. Stop at it,
> record what blocked you on the PR, and reach the goal by another path you
> are allowed to take. A long session or a long context is not a reason to
> stop: keep working until the goal is met, or until a mechanism the lane
> owns tells you to hand off. Your cycle report leads with escalated items
> and PRs waiting on me. **A skill that defines its
> own return shape wins over this rule.** `/discipline:sweep-all`'s audit
> forks owe a full findings ledger and may write nothing, so truncating them
> to two lines would discard exactly what the parent acts on.

> **Work classes are not yours to set, in either surface.** Never apply or
> change a `work-class:` label, **and never write a `Work-class: C<n>`
> trailer into an item body**. The `provenance: untrusted` label holds a PR
> from merging, so removing or withholding one is you authoring the input to
> your own merge decision, and the trailer is the operator's record of the
> class they label from, so writing that fabricates their evidence instead.
> No rung reads any other class: a PR whose close-linked item carries no
> `work-class:` label partitions like any other. Manufacturing your own
> merge eligibility is the one thing this lane must never do.

> **Contention.** A worker lane authoring PRs here is expected and is not
> contention. Apply the skill's own per-PR foreign-activity suppression:
> yield on the specific PR showing unaccounted same-login activity, keep
> processing the rest. Stop the whole lane only if a second *merge* lane
> appears to be running against this repository.

> **Prefer single shell invocations** over `for` loops and `&&` chains
> where a single call would do. Preference, not prohibition. Code a skill
> mandates verbatim runs exactly as written.

> **=== COPY TO HERE ===**

---
