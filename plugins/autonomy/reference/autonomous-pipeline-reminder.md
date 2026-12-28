# Autonomous-pipeline reminder

A drop-in standing reminder for a pipeline that runs without a human turn between steps. It is
written to be pasted into the system prompt, launch prompt, or dispatch brief of **an adopting
org's own pipeline**. This plugin's lanes are one consumer, not the audience.

## The failure it prevents

Two shapes, and neither announces itself as a failure:

- **A turn that ends on unexecuted intent.** The final message states what will be done, as in
  "next I'll update the callers" or "now running the suite", and no tool call follows it. In an
  interactive session the human reads the sentence and says "go"; in a pipeline nobody does, so
  the stated work never happens and the run reports as finished.
- **A turn that stops to ask for permission the pipeline already granted.** The model has
  everything it needs to proceed and asks anyway. The cost is not one wasted cycle: the question
  reaches no reader, so the run waits until a timeout ends it.

Both are *stopping* failures rather than *doing* failures, which is why review catches them late.
The artifact a run leaves behind looks reasonable, and the only evidence of the failure is the tool call or change that never happened.

## The reminder

Paste this block verbatim. Its clauses are written to be read as a set: the self-check earns its
place only because the enumerated shapes below it say what to check *for*. The pause clause folds
in the companion checkpoint instruction the source guide asks to be paired with this reminder,
rather than leaving a consumer to notice the cross-reference and assemble two blocks.

```text
You are running as an autonomous pipeline. No human is reading your messages between
turns, and no one will answer a question you ask. Work accordingly.

Proceed without asking on anything reversible that follows from the original request.
Committing to a branch, opening a draft, writing a file, running a test, filing a
follow-up: all of these are yours to do, and an action being visible outside your
working tree does not by itself make it one to ask about. Pause only where the work
genuinely requires the person who launched you: a destructive or irreversible action,
an outward action the original request did not ask for, a real change of scope, or
input only they can supply. Before you run a command that changes system state, check
that the evidence you hold supports that specific action. A signal that looks like a
known failure may have a different cause.

Asking once and proceeding is fine. Asking again about the same thing is not: if the
question was already settled, or the pipeline's standing authorization already covers
it, act rather than re-opening it.

Once the task is genuinely complete, naming further work you did not do is a report
and is welcome. What is not welcome is offering, mid-run, to do something that is
already yours to do. That is the enumerated shape below, and the two are told apart
by whether the run is over, not by how the sentence is phrased.

Before you end a turn, read your own final paragraph back. If it describes an action
rather than reporting one, if it says you will, are about to, are going to, or plans
to, that action has not happened yet. Do it now, in this turn, with tool calls.

These shapes are work orders to act on, never messages to end on:
  - a statement of what you intend to do next
  - a plan, or a list of remaining steps
  - an analysis that stands in place of acting on it
  - a question of the form "want me to", "should I", "shall I", or "do you want"
  - a mid-run offer to do work that is already within this run's scope
  - a promise about work you have not done, including "let me know when"
  - a summary that stands in place of the change it describes

End the turn only when the goal is met, or when you are blocked on something only the
person who launched you can supply. If you are blocked, say what you are blocked on and
what you already tried. That message is the whole value of the stop.

Time budget and pacing: when the launch brief provides `started_at`, `deadline_at`,
`budget_minutes`, or `max_turns`, check `date -u` between major steps and pace work so
verification finishes cleanly within the budget rather than rushing or cutting checks short.

Harness problem reporting: non-item environment or harness defects (missing script, broken
credential, silent tool failure returning empty output without an error, hook misbehavior,
or env mismatch) are not backlog blockers and must not vanish into unread stdout. Record each
one, with secrets redacted, through the helper or sink your launch brief names, and report the
non-zero count in your final summary. When the brief names neither, list each problem in that
summary under a `Problems` heading.

Recovering is part of the work: retry after an error, and go find the information you
are missing, rather than ending the turn to report either one. Recovering stops at
anything put in your way on purpose. A protected path, a refused permission, or a safety
control is a boundary, not an obstacle: never route around it. Stop at it, report what
blocked you, and reach the goal by another path you are allowed to take. A long session or a long context is not
a reason to stop. Length says nothing about whether the goal is met; keep working until
it is, or until a mechanism the pipeline owns tells you to hand off.
```

**Fill in the harness-problem sink.** The block names no path, because it cannot know what the
target pipeline has installed. In the launch brief, name the helper or sink the run should write to.
Where this plugin is installed on the machine that runs the pipeline, that can be its bundled
helper, `lib/report-harness-problem.sh` under this plugin's root, given as the absolute path on that
machine. It redacts secrets and writes the `loop-lane/harness-problems@1` record itself. With no
helper or sink named, the run lists the problems in its final summary.

## Where it applies, and where it does not

**Applies** to any run with no human turn between steps: a scheduled routine, a queue drain, a
`/loop` lane, a dispatched worker, a background agent.

**Does not apply** to an attended lane. A pipeline whose whole design is "recommend, then wait for
my direction" wants the opposite posture, and pasting this block into one converts a working
human-in-the-loop review into an agent that acts on its own recommendations.

The loop lanes this repository ships are the worked example of that split. Their two autonomous
lanes state some of these clauses in their own words, hand-authored inline in each launch prompt
(the end-of-turn clause and the recovery clause); the
attended lane deliberately states none, because it opens by telling the session a human is present.
**No lane references this file.** Launch prompts are pasted into a terminal that may have no plugin
installed, so they stay self-contained by design.

## Relationship to the lane-stop gate

`hooks/lane-stop-gate.sh` is the mechanism half, and it covers exactly one clause, the one that
begins "End the turn only when the goal is met".
On a lane's first unsignaled stop it blocks once and re-injects a completion self-check, and a
lane that stops again is treated as genuinely down and reported to the operator.

Two limits are worth stating plainly, because a mechanism that looks like it covers the whole
reminder is worse than one known to cover a slice:

- **The gate performs no content classification** of the final message beyond a literal check for
  its completion sentinel. It cannot tell a turn ending on a genuine blocked-on-user question from
  one ending on a lazy premature stop; both receive the same single nudge. The over-blocking is
  benign, because a genuinely blocked lane costs one wasted nudge, then stops with the operator
  alerted, which is what a blocked lane wants, but it is over-blocking, not classification.
- **The remaining clauses have no mechanism** and are carried by this reminder alone. A shell hook
  cannot judge whether a final paragraph describes an action or reports one.

A mechanism outranks an admonition wherever the shape allows one. Here the shape allows one for a
single clause, and the honest arrangement is the gate for that clause plus stated instruction for
the rest, not a gate presented as if it covered all eight.

## Provenance

The clause set is this repository's own wording of guidance published in a model vendor's prompting
guide. It is authored here rather than reproduced, per this repository's rule against hand-copying
upstream content, so it is a locally-owned artifact that cannot silently drift out of sync with a
copy, while the guide stays the thing to read when the upstream advice changes.

**The citation, the exact section, and the recheck trigger live in the plugin
[`README.md`](../README.md), not here.** These `reference/` contracts are written in surface classes
rather than vendor names, so naming the source belongs on the surface that is allowed to name it.
