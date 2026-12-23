# Auto-detect, Auto-guard, and Unattended path (Step 1.5)

Read for `auto` after Step 1, before synthesizing or starting Step 2 (SKILL.md "Step 1.5. Auto-detect (default action only)").

## Intent classification

For `auto`, classify intent: clear when the request or conversation states a goal with scope, a constraint or a criterion, or the user asks to update a Brief or says "lock", "I'm clear"; fuzzy when the goal is a solution, criteria are absent or vague, the user says "interview me", or two or more assumptions (scale, users, frequency, untouchable areas) are unstated. Three outcomes:

- **Synthesize directly** (clear) → skip Step 2; proceed to Step 3 (confirmation gate), then Step 4 (Persist)
- **Q&A loop** (fuzzy) → continue to Step 2
- **Mixed** → ask the residue (one round of the few open questions), then synthesize; proceed to Step 3, then Step 4

Every action restates the problem first: under `lock` in one registered confirmation question ([`problem-framing.md`](../../../context/problem-framing.md) "Restate and confirm").

## Auto-guard

**Auto-guard. Never decide an interactive choice for the user.** Synthesize-directly (and the Mixed path's "synthesize the rest") applies only to decisions with a verifiable answer (codebase-resolvable) or an unambiguous conventional default. A remaining decision that is genuinely the user's, a design choice with real tradeoffs and no codebase answer, stays out of the Brief, because the user owns decisions: stop and either ask it inline (a residue round) or offer to switch: *"This is a real design decision, not mine to pick. Answer it, or want me to switch to the full interview and drive every open branch to a decision?"* Silently capturing such a choice as an assumption is the failure mode this guard prevents. Under `ask_when: stop-list`, a choice off the stop list is not the user's to answer here: it is decided and shown as the first Gate says, never captured silently.

## Unattended path

**Unattended path: the guard holds, the run does not idle.** `/planning:interview` can be reached with no human to answer (a loop, a spawned worker, another skill's chain). The condition is **declared by the caller, never sniffed**: the caller knows whether a person is there to answer, and the skill would only be guessing. Unattended, codebase-resolvable and unambiguous-conventional decisions resolve as usual and are recorded `auto-resolved (unattended)`; a decision genuinely the user's is recorded `blocked` in the register, written to the Brief's `### Deferred questions` with **arbiter: USER-RESERVED**, and named as a blocker in the output. That extends the auto-guard rather than excepting it. The guard forbids the choice *disappearing*, and a named blocker is the choice made maximally visible. Stop on blockers; never wait indefinitely, and never read absence of objection as confirmation. Full ladder: [`loop-closeout.md`](loop-closeout.md) "Unattended path".

**Unattended summary.** With acceptance criteria known, the summary carries `Unwanted-behavior and state-driven coverage went unexamined.` verbatim on its own line beside the `Blocked:` lines ([`coverage-prompt.md`](coverage-prompt.md)).
