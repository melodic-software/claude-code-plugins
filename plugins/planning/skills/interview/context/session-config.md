# Session-config recommendation: model and effort

Read when SKILL.md Step 1 (general sessions) or [`confirm.md`](confirm.md) "Session configuration" says.
Read on demand when forming the recommendation, at the stop/handoff boundary for an
engineering session, or at the early post-survey surface (and again at the stop
boundary) for a general/terminal session. The interview already reads task complexity
and ambiguity to drive its rounds; this turns that read into a recommendation for how
the session that carries the work forward should be configured: the **downstream
execution session** an engineering session hands off to, or, when the session is
terminal with no downstream consumer (a general decision, per SKILL.md Step 5), the
**current/next session**, applied now.

## Two orthogonal knobs

This skill treats model and effort as two separate levers. Recommend against the right one,
because they are not interchangeable:

- **Capability tier.** Raise the model when the assistant would be
  **confidently wrong despite full context**, where the failure is a reasoning ceiling,
  not missing information. Signals from the interview: the task turned on subtle
  correctness, dense cross-module invariants, or tradeoffs the user themselves found
  hard to adjudicate. Residual ambiguity is its own signal in this direction: ambiguity
  the rounds could not retire argues up, and a Brief precise enough to execute from
  argues down.
- **Effort level (thoroughness).** Raise effort when the assistant would
  **under-explore or under-verify**, reaching the right answer but tending to stop
  short. Signals: broad surface area, many files, a verification-heavy acceptance
  criteria list, or a task where the risk is a missed case rather than a wrong model.

A task can want both, one, or neither. State which knob each recommendation turns and
why, in the interview's own evidence terms.

**Neither knob is the first move.** The Brief this skill produces **is** the context fix, so it
recommends a knob only for a miss a sharper Brief would not have caught. To choose between the
two knobs it starts from the post's model-versus-effort heuristic (correlate link below) and
treats it as a default, not a rule.

- **Pointer**: for which model and effort level fit which work, see
  <https://code.claude.com/docs/en/model-config#choose-an-effort-level> and
  <https://platform.claude.com/docs/en/about-claude/models/choosing-a-model#choose-the-best-model-to-start-with>
  (correlate with [choosing a Claude model and effort level in Claude Code](https://claude.com/blog/claude-model-and-effort-level-in-claude-code),
  which the model-config page links for this guidance).

No docs page states the heuristic itself; the pages above only order the levers.

## Effort per phase: implement and verify

An engineering handoff recommends two effort levels, not one: one for the implement phase and a
separate one for the verify phase. For each, read model-config's effort table (pointer below) when
forming the recommendation, pick the level whose described use fits that phase's work, and name
both the level and the matched use. Implementing changes code and verifying checks it, so neither
is advised below medium; skip any row the table says is not an effort level. When the page cannot
be read, say so, cite the URL, and recommend no level for either phase.

- **Pointer**: for choosing an effort level, see
  [Choose an effort level](https://code.claude.com/docs/en/model-config#choose-an-effort-level).

## Read the live contract, never pin

Current model names, tiers and effort levels change
between Claude Code versions. Source them at recommendation time from the official
docs; do not bake them into this skill (the durable *distinction* above is stable, the
*names and tiers* are not). This mirrors `draft-goal-condition`'s never-pin,
live-doc discipline, though its fetch-**failure** handling differs (below): there the
fetched value is the deliverable so it halts, here the recommendation is auxiliary so
it degrades.

Primary sources, fetched once when you form the recommendation (not per round):

- `https://code.claude.com/docs/en/model-config#model-aliases` and `https://code.claude.com/docs/en/model-config#adjust-effort-level`: model aliases and the effort setting
- `https://claude.com/blog/claude-model-and-effort-level-in-claude-code`: correlate only, for which model and effort fit which work

**Fetch failure degrades, never halts.** The recommendation is an auxiliary output, so
a doc-fetch failure must not block the interview or the Brief. Fall back to the
durable distinction above and tell the user, in the same breath, that the current
model names could not be verified live (cite the URL) so they confirm
against `/model` themselves. This is a visible degrade, not a silent
one, and never a guessed-from-memory model name.

## Advisory framing: effort is readable

The skill knows its own main model, stated in the system prompt. It reads its effort level where
the pointer below says it is exposed, and treats an absent value as a model without effort support
rather than an unset level.

- **Pointer**: for the effort values, see
  <https://code.claude.com/docs/en/skills#available-string-substitutions> and
  <https://code.claude.com/docs/en/env-vars#variables>.

Where effort is readable, say what it is and recommend from there. Frame a model change as a delta
the user applies ("if you are not already on X, consider it"), with how to apply it: `/model` for
the model, the effort setting for effort.

## Both domains

Complexity and ambiguity apply to engineering and general sessions alike: a hard
general decision can warrant the top model just as a subtle refactor can. Surface the
recommendation for both; it is orthogonal to the engineering/general domain split and
to the `auto`/`lock` action. Framing differs by what the session hands off to
(SKILL.md Step 5): an engineering session's recommendation configures the
**downstream execution session** it hands off to. A general session is **terminal**,
with nothing downstream, so its recommendation configures the **current or next
session**, applied now (`/model` for the model, the effort setting for effort),
not a session that will never exist.

**Timing differs with the consumer.** The engineering recommendation configures a
session that has not started yet, so the stop/handoff boundary is early enough. A
general session's consumer is the session already running the interview, so a
recommendation first emitted at the stop boundary lands after the work it was derived
from is complete. Surface a first read early, right after the Step 1 survey
classifies the domain as general, whenever the survey's complexity/ambiguity signals
warrant a config change. Applied then, it improves the substantive rounds
themselves. Refresh it at the stop boundary as config for the current/next session.
When the config was raised only at the end, or the user declined a mid-session
change, offer to re-evaluate the reached understanding under the raised config
instead of leaving the recommendation purely prospective.

## Inverse direction: mid-task

The same two signals keep mattering mid-task, past the interview boundary, but the
interview terminates at handoff (SKILL.md Step 5) and nothing wires this context into
whatever session executes next. Hand it to the **user** as a watch-for at handoff,
not as an instruction to an executing actor: tell them that if execution starts
showing **confidently-wrong-despite-context** (a signal to raise the model) or
**under-exploration / under-verification** (a signal to raise effort), that is their
cue to raise the corresponding knob, by the same knob-picking logic as above, rather than
grinding on under a config the task has outgrown.
