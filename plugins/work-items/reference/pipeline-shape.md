# Mini-SDLC pipeline shape: the work lane's per-issue execution shape

The single source of truth for the **shape** of the per-item pipeline the `/work-items:work` lane is
being built to run: the goal every item meets, the lanes available toward it, and the one independent
completion check that closes it. `work` Step 5 points the implementer at this document for that shape
instead of carrying its own workflow prose; which lanes an item uses, and at what depth, is authored in
the item's plan, not here.

This document owns the durable **policy**. It is not a claim about what the runtime does today: the
staged work that wires each lane's full realization is tracked under `#513` (the mini-SDLC umbrella).
This shape is the target those stages build to.

## Status: reference-doc STOPGAP

Form, location, and name are **not locked** (mini-SDLC umbrella `#513`, OPERATOR DECISION 1). This ships
as a reference doc so the policy has one home now, reversibly: it is promotable to a `work-items`
orchestration skill later without moving the policy. Recheck trigger: the operator ratifies the final
form. **If promoted to a skill, flag the naming collision** with `session-flow:orchestrate` and
`implementation:implement-dispatch` before choosing a skill name.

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
risk, prefer a cross-vendor advisor **when one is enabled and set up**, e.g. `/external-agents:codex` (if enabled), when its documented surface can take this artifact, invoked per its own docs. The fresh-context same-vendor verifier is the
stated fallback, never a route to a command that may not resolve
(per `docs/plugin-philosophy.md` "Fresh-eyes checkpoints" in the marketplace repository).

The **discipline slot** (`discipline:*`) is reserved: the discipline set is a periodic anchor across lane
execution rather than a human-invoked extra. Its placement in the sequence is left for a later `#513`
stage; this document reserves the slot and does not yet define its cadence.

## Independent completion check

The agent that writes a change never judges it done: one fresh-context agent that did not write the
change runs the completion check on the finished change. Beyond that, the implementer decides how to split
the work and its context across agents; no lane requires its own pre-defined agent role. A separate
reviewer earlier in the item is worthwhile when the diff has a high blast radius (skill frontmatter or
triggers, cross-plugin contracts, hooks) or touches a security surface.

## Depth tiers

Depth tiers name **depth levels, not lane subsets**: a deeper tier runs the lanes an item uses more
thoroughly, a shallower tier runs them more cheaply. The tier **names** are placeholders
here (mini-SDLC umbrella `#513`, OPERATOR DECISION 2), left for the operator to ratify:

| Tier (placeholder) | Depth intent |
|---|---|
| `<tier-shallow>` | Each lane used runs at minimum depth: inline lightweight checks, single-round. |
| `<tier-standard>` | Each lane used runs dispatched, single-pass. |
| `<tier-deep>` | Each lane used runs dispatched with fresh-context subagents and multiple rounds where the lane supports them. |

The tier for an item is **plan-driven with orchestrator override**, carried as a field in the item's
plan (not a label), matching the sizing heuristic settled in the `#513` ACCEPTED decision brief. The
dispatcher that reads the tier and sizes the worker chain is a later `#513` stage; this document defines
the tiers it reads.

## Contracts this shape composes

- **Return-payload contract**, `#496`: subagents in the chain return only identifiers, verdict, and
  parked-payload pointers upward; chatty coordination stays low in the chain. The dispatcher tier is to
  follow this contract when summarizing to the orchestrator.
- **Convention-gap protocol**, `#554`: when a lane hits a decision with no governing convention, the
  answer is never invent-and-proceed. Surface it, discuss, create the convention, human signs off
  (interim-unblock + tracked-convention-decision template).
