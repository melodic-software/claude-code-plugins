# Mini-SDLC pipeline shape: the work lane's per-issue execution shape

The single source of truth for the **shape** of the per-item pipeline the `/work-items:work` lane
runs: the goal every item meets, the lanes available toward it, and the one independent
completion check that closes it. `work` Step 5 points the implementer at this document for that shape
instead of carrying its own workflow prose; which lanes an item uses, and at what depth, is authored in
the item's plan, not here.

## Goal and completion criteria

Every item ends in a **tested change** that passes one **completion check** against the item's
done-when (its acceptance criteria) before the PR opens. That is the whole requirement; the lane
catalog below is the menu of stages available toward it. The implementer chooses which of Explore,
Research, Plan and Devil's advocate a given item needs, and how deep each lane it uses runs (a
dispatched fresh-context subagent, an inline lightweight check, or the consumer's own workflow step
for that stage when no lane skill is enabled; N rounds or one). A trivial item can go straight to
Implement; a sprawling one can use every lane.

Ordering is fixed only where it matters: the claim comes before any work, and Implement and Test come
before the completion check.

## The lane catalog

Lanes are listed in the order an item runs the ones it uses. A lane is *composed from* the enabled skill catalog.
The skills named are its reference realization (published as sibling plugins in this marketplace), not
a re-specification of their contracts. `work-items` installs standalone and hard-depends on none of
them: where a lane's skill is not enabled, the lane is to degrade to the consumer's own workflow for
that stage (the Step 5 anchor) rather than dead-end.

| Lane | Composed from | What the lane owns |
|---|---|---|
| Explore | `discovery:explore` | Read the code and context the item touches before any change. |
| Research | `discovery:research` | Ground decisions in current authoritative sources, not recall. |
| Plan | `planning:plan` | Produce the approach, test strategy, and which lanes the item uses at what depth. |
| Devil's advocate | `planning:devils-advocate` | Stress-test the plan's assumptions before implementation begins. |
| Implement | `implementation:implement` / `implementation:implement-dispatch` | Make the change; the implementer never judges its own output done. |
| Test | `testing:*`, `tdd:principles`, `toolchain:*` | Prove the change against a spec the implementer may not weaken. |
| Completion check | `review:quality-gate` / `verification:*` | Review the finished diff and confirm the result against the item's done-when with evidence, once, via a **fresh-context checker** distinct from the implementer, before the PR opens. |

The completion check is the one review before the PR. After the PR goes green, `work`'s post-green
review pass reviews the PR itself; no other intermediate review lane runs.

For the completion check, where the result is high-stakes and correlated blind spots are the
risk, prefer a cross-vendor advisor **when one is enabled and set up**, e.g. the OpenAI Codex plugin, when its documented surface can take this artifact, invoked per its own docs. The fresh-context same-vendor verifier is the
stated fallback, never a route to a command that may not resolve
(per `docs/plugin-philosophy.md` "Fresh-eyes checkpoints" in the marketplace repository).

## Independent completion check

The agent that writes a change never judges it done: one fresh-context agent that did not write the
change runs the completion check on the finished change. Beyond that, the implementer decides how to split
the work and its context across agents; no lane requires its own pre-defined agent role. A separate
reviewer earlier in the item is worthwhile when the diff has a high blast radius (skill frontmatter or
triggers, cross-plugin contracts, hooks) or touches a security surface.

## Contracts this shape composes

- **Return payload:** subagents in the chain return only identifiers, verdict, and pointers to parked
  payloads upward; chatty coordination stays low in the chain.
- **Convention gap:** when no convention covers a decision, raise it instead of inventing one.
