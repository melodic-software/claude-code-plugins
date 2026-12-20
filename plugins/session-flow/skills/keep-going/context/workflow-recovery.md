# Workflow run recovery

Read this when step 1 finds a workflow run with any agent failed, stopped or unfinished. A run
with failed agents is never "nothing needs a restart", even while one of its branches is alive.
What a resume replays and what it runs again is upstream behavior: read
[Resume a run](https://code.claude.com/docs/en/workflows#resume-after-a-pause) and
[Which agents run again](https://code.claude.com/docs/en/workflows#which-agents-run-again) live
before deciding; where the run's script lives and how to edit it is
[How a workflow runs](https://code.claude.com/docs/en/workflows#how-a-workflow-runs).

## 1. Read the run's state

From `/workflows` or the run's task output, record the run's state as that view shows it (for
example failed at 1/4) and, per agent: its state, its branch, the result it returned or the error
it failed with (quoted), and whether any other agent consumes its result.

## 2. Name each failed agent's cause

- **Account or credential error** (an auth, token or organization error, after the active account
  changed or with `compare-account.py` reporting `changed`): the agent is interrupted, not broken.
  Confirm the active account is signed in and has headroom with the live re-check in SKILL.md
  "After a usage limit lifts. Go, don't summarize", then resume the run. Never spawn a
  replacement subagent for it.
- **Usage limit**: SKILL.md step 4's rate-limited path, then resume the run.
- **Anything else**: fit the change to the cause per step 4 "Dead but safe to redo"; for a
  workflow agent that change goes into the run's script and the run is resumed, never redone as a
  standalone spawn.

## 3. Wait, or stop and resume now

Whether a resume can start while agents run, and what a stop costs a live agent, are in the
upstream sections above; read them before choosing. Our rule:

- **Wait** while a live agent shows progress (active verification; ambiguous reads as alive) and
  no live agent consumes a failed agent's result. Leave the run alive, report it as waiting to
  resume with its state and failed agents, and resume when its completion notice arrives. Do not
  poll or arm a scheduler; continue the main thread meanwhile.
- **Otherwise, stop and resume now**: for example when no agent is live (a run that already ended
  needs no stop), or a live agent consumes a failed agent's result, so its work is built on a
  missing input. Stopping a
  live agent is a kill: gate it per the autonomy policy, citing that dependency.
- To resume: stop the prior run with `TaskStop` on its task id if any agent is live, confirm every
  agent exited, reconcile per section 4 (including its side-effect gate), then relaunch the same run with the `Workflow` tool from
  that run's id (the edited script, if section 4 changed it).

A replacement subagent already spawned for a failed agent is outside work: while it runs, wait for
it the same way; once it ends, section 4 treats what it pushed as work finished outside the run.

## 4. Reconcile work finished outside the run

Before relaunching, list every call the resume will run again (the failed and unfinished ones,
and the later ones the upstream rules name). For each call with an external side effect (push,
pull request, comment, deploy), read the real state of what it would produce: the remote branch
and its commits, the pull request, the comment.

- **Landed in full**: edit the run's script so that call returns the recorded result (branch, head
  SHA, pull request URL, as literals) instead of calling `agent()`, leaving every other call in
  place. Load the `/workflow-authoring` skill before editing the script.
- **Partly landed**: rewrite that call's prompt to continue from the landed point (name the branch
  and last commit). Relaunching it re-fires a side effect, so gate the relaunch per the autonomy
  policy.
- **Not landed**: leave the call; it runs again. When the read cannot prove the side effect is
  absent, treat the call as partly landed and gate the relaunch.

A relaunch counts toward step 4's 2 retries for each call it runs again.

An edit can change which completed calls replay from cache; recheck the list against
[Which agents run again](https://code.claude.com/docs/en/workflows#which-agents-run-again) after
editing, and reconcile any call the edit added.

## 5. Report

For each run: its state in the words and count `/workflows` showed (for example failed at 1/4),
before and after recovery, never replaced by a plan word such as waiting; each failed agent
with its cause; the decision (waiting, or stopped and resumed) and the reason; and each call that
now returns a recorded result instead of running.
