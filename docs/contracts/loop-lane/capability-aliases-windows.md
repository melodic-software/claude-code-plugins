# Alias binding: independence and runtime resolution

**Independence, where a dispatch stands in for human ratification.** The one dispatch that resolves
a blocker in place of a human decision, the explicit-`autopilot` merge-authority exception ([topology-autonomy-ladder-exceptions.md](topology-autonomy-ladder-exceptions.md)),
additionally requires the frontier-tier subagent to be a **fresh context sharing no conversation
history with whatever produced or previously reviewed the PR**: not a continuation of the PR-authoring
session, and not the same subagent instance that already replied on the thread being resolved. A
same-context or self-continuation dispatch does not satisfy this requirement even at the frontier
tier. The point of the tier is capability, while the point of this rule is that the resolution is an
independent second opinion, not the original author or reviewer re-affirming itself.

**Where independence stops is a decision, not an omission.** The fresh-context requirement above is
the *only* one this contract imposes, and there is deliberately **no** routine per-cycle independent
review of ordinary loop output. The rationale: independence is the substitute for a *human
decision*, and the ordinary path takes none. Its correctness rests on deterministic gates, the
merge gate, CI, and, for the Worker lane, the admission gate, which are unbiased by construction,
so a reviewer spending a frontier-tier dispatch every cycle would re-check machine-checkable facts
and buy no independence that is not already there. The one path that does carry the requirement is
precisely the one where no gate can decide and an agent's judgment stands in for a person's. A lane's conflict
path is not a second instance: it dispatches a fresh conflict *worker* to resolve, which is a
resolution role rather than a second opinion ratifying a decision a human would otherwise make. This
is the boundary's stated justification, so the boundary is revisited when that premise changes: a
path whose outcome stops being gate-decidable acquires the independence requirement, recorded as a
versioned entry in [`CHANGELOG.md`](CHANGELOG.md) rather than silently.

**Runtime resolution is by model alias only.** A lane names an alias (`best` / `fable` / `opus` /
`sonnet` / `haiku`), never a dated model name, because we treat the alias as the handle that
follows the provider's recommendation while a model ID is a pinned snapshot. We treat aliases as
the only handle that works under subscription OAuth, so they are the runtime path; the Models API
list endpoint is the **build/audit-time** verification path, since it may require an API key a loop
session lacks. No lane hard-codes a model ID (Pointer: for alias semantics, see
[Model aliases](https://code.claude.com/docs/en/model-config#model-aliases)).

The binding is built from a live official-docs read at authoring time, never from recall. Any new
model on Claude Code's model page re-reads the reasons under "Alias binding"; a binding that
changes is recorded in this convention's [`CHANGELOG.md`](CHANGELOG.md).
