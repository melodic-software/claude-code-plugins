# Hook input rewriting: deny or ask, never a silent rewrite

Owner doc for what a `PreToolUse` hook may do to a tool call it disagrees with. The
[plugin philosophy](../../plugin-philosophy.md) owns the posture rule: an advisory hook is a nudge,
a guard must not block legitimate work. [Hook precision](../hook-precision/README.md) owns
what a hook matches. This doc owns the one question those two leave open: when a hook can see both
that a call is wrong and what the right call would be, is it allowed to substitute the right one?

It is not. The rule is one line, and the rest of this doc is why.

## The rule

**A `PreToolUse` hook denies or asks. It never pairs `allow` with `updatedInput`.**

A `PreToolUse` hook's decision-control fields, and the outcomes `permissionDecision` takes, are
listed in [hooks § PreToolUse decision control](https://code.claude.com/docs/en/hooks#pretooluse-decision-control).
The others are uncontroversial. `updatedInput` is the one that lets a hook rewrite the call, and its only
sanctioned pairing here is with `"ask"`.

The concrete case this rule was written against: a commit guard that can tell a non-canonical
`git commit -m "…"` from the canonical form, and could simply substitute the canonical one. It
would work. It is still refused.

## Why

**Principle of least astonishment.** A silent rewrite means the command that ran is not the command
anyone wrote. The agent's transcript records one call, the shell ran another, and nothing in
between says so. The next debugging session starts from a false premise, and the person debugging
it has no reason to suspect the hook. A rewritten call looks exactly like a call that was never
inspected. A denial is legible: the call did not run, and the reason says why.

**`updatedInput` replaces the entire input object, not the field you meant.** A hook returning it
hands back a whole tool input, and a field the hook did not think to carry forward is a field the
tool no longer receives. This is the failure mode that gets worse as the tool's schema grows,
because the hook was written against the schema of the day it shipped.

**Permission rules are re-evaluated against the hook's version, not the user's.** The rewritten
input is what the permission layer then judges. A rewrite that widens a call, even accidentally,
even while narrowing the part the hook cared about, is a rewrite that can clear rules the original
call would have tripped. A hook that can carry a call past the permission rules defeats those rules.

## The sanctioned escape hatch

`updatedInput` paired with `"ask"`. The modified input is surfaced for confirmation before it runs,
which restores everything the silent form removes: the person sees the substitution, the transcript
records that a substitution was offered, and the permission re-evaluation happens against something
a human has actually looked at.

Use it when the hook genuinely knows the right call and the correction is worth the interruption. A
hook that would rather not interrupt should deny and say what to do instead, so the agent can
reissue the call itself. That is what makes "deny with instructions" a complete answer rather than
a dead end, and it is why no hook here needs to rewrite a call to get the right one run.

- **Pointer**: when checking what Claude sees of a denial, by the JSON `deny` or by `exit 2`, fetch
  [hooks § PreToolUse decision control](https://code.claude.com/docs/en/hooks#pretooluse-decision-control)
  live.
- **As of**: 2026-11-03
- **Recheck trigger**: that section changes who sees a `deny` reason, or how `exit 2` compares with
  a JSON `deny`.

This repository does not count on the escape hatch under auto mode: its unattended lanes run with
`--permission-mode auto` and have no person to answer the `ask`, so a hook that can fire in a lane
denies with instructions and never returns `updatedInput` with `ask`. The
[owner-approved exception](#owner-approved-exception-a-narrow-correction-with-no-decision) returns no
decision at all.

- **Pointer**: when checking how auto mode treats a tool call whose input a hook changed, and which
  hooks that covers, fetch
  [hooks: PreToolUse `updatedInput` in auto mode](https://code.claude.com/docs/en/hooks#pretooluse-updatedinput-in-auto-mode)
  and
  <https://code.claude.com/docs/en/plugins/mods/troubleshoot#a-hook-changed-this-calls-input-after-the-model-wrote-it>
  live.

## Owner-approved exception: a narrow correction with no decision

Two guardrails guards return `updatedInput` with **no** `permissionDecision` on a PreToolUse Bash
call, by owner decision (2026-12-13, approving the automode-audit brief's Q15 and Q44):

- `block-foreground-wait` sets `run_in_background` to true on a foreground `until` or `--watch` wait.
- `block-pr-poller` replaces a `gh event listen` call's one partial `--event` list with the full set
  it already demands.

Each keeps the reasons above in check:

- **Least astonishment:** each returns `additionalContext` saying what changed.
- **Whole-object replacement:** each copies the whole `tool_input` and changes one field or one value.
- **Rule re-evaluation:** neither returns `allow`. The permission rules and auto mode judge the
  rewritten call.

`run-guards.sh` carries the rewrite only when it is the one rewrite on the row, the run exits 0, and
no guard returned `deny` or `ask`. In every other case it refuses with the guard's own reason.
On the Monitor event neither guard rewrites: block-foreground-wait passes a Monitor call and
block-pr-poller refuses a partial listen. A Monitor command also reaches the `Bash|PowerShell` row
as a Bash call, where block-pr-poller may return the full `--event` set; a `Bash` matcher's
`updatedInput` has no effect on a Monitor command
([hooks: Match Monitor commands](https://code.claude.com/docs/en/hooks#match-monitor-commands)), and
block-pr-poller on the `Monitor` row still refuses the call. Each guard refuses on
`PreSkillShellCommand` and on any shape it cannot change with certainty.

`run-guards.sh` settles only the guards on one hooks.json row, and every row judges the call as
sent. Two guards in this marketplace read `run_in_background` on another row, and
block-foreground-wait refuses, rather than moves, a wait that either would refuse once moved:

- a command that runs `gh`, because block-pr-poller, on the `Bash|PowerShell` row, lets a
  foreground sleep loop that polls a pull request through and refuses the same loop in the
  background;
- a command that names `monitor-poll.sh`, because source-control's
  `monitor-poll-background-gate` refuses that script in the background without `--once`.

`block-foreground-wait.test.sh` runs both guards on every moved call. No test covers any other
guard, in this marketplace or outside it, so a guard that refuses a background call it lets through
in the foreground can be passed by the move.

- **Pointer**: when checking how auto mode treats a changed call, fetch
  [hooks: PreToolUse `updatedInput` in auto mode](https://code.claude.com/docs/en/hooks#pretooluse-updatedinput-in-auto-mode)
  live.
- **As of**: 2026-12-13
- **Recheck trigger**: that section starts denying plugin command hooks' changes to Bash calls, or
  `updatedInput` with no decision starts approving a call.

## Boundary

- **Not about `PostToolUse`.** A `PostToolUse` hook that reformats a file it just observed being
  written is a deterministic transform on an artifact, not a rewrite of a call. That is the
  formatter plugins' whole job and it is unaffected.
- **Not about `additionalContext`.** Adding text for the model to read changes no call and is
  governed by [hook observability](../hook-observability/README.md).
- **Not a claim that `updatedInput` is broken.** It is a documented field with a real use; this doc
  narrows when this marketplace reaches for it, and pairs it with `ask` when it does.
- **Not a substitute for precision.** A hook that rewrites because its match is too broad has a
  precision defect, not a rewriting question. Fix the match.

## Conformance

Today every `PreToolUse` hook in this marketplace conforms. None pairs `updatedInput` with `allow`, and only
the two guards under [the owner-approved exception](#owner-approved-exception-a-narrow-correction-with-no-decision)
emit it at all. The other guards deny (`exit 2` or a JSON `deny`; the pointer under
[The sanctioned escape hatch](#the-sanctioned-escape-hatch) covers what Claude sees of each), and
none asks. `block-noncanonical-commit` is the conforming
instance of the motivating case: it can identify the canonical form and it denies with
instructions rather than substituting it.

Any other hook that adds `updatedInput` must pair it with `"ask"` and say in its own header comment why
the interruption is warranted.
