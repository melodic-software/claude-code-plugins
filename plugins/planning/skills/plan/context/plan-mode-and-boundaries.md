# Plan Mode Integration and Native Boundaries

Read from SKILL.md "Boundary, built-in `/plan` command and `Plan` agent".

## Plan Mode Integration

We use built-in plan mode to keep planning from editing (what it permits: [Analyze before you edit with plan mode](https://code.claude.com/docs/en/permission-modes#analyze-before-you-edit-with-plan-mode)):

- **During formulation (Steps 1-2):** if already in plan mode when this skill triggers, stay in it
- **During stress-test (Step 4):** plan mode is appropriate
- **After approval (Step 5):** exit plan mode to begin execution. The user's approval is the gate

The skill does not enter plan mode itself; the user controls permission modes. Plan mode is for a Medium or Large change. Step 2 writes the suggestion right after its `Scale:` line ([context/create.md](create.md) Step 2), for full planning or a plan from a map; never `review` or `close-out`. How the person switches modes: [Switch permission modes](https://code.claude.com/docs/en/permission-modes#switch-permission-modes).

Entering plan mode licenses a **scoping confirm**: a short round of questions that settle what this plan covers, no more than one `AskUserQuestion` call holds (the per-call question limit: <https://code.claude.com/docs/en/agent-sdk/user-input#limitations>), as one numbered round before proposing it. The round renders via `AskUserQuestion` only when the plugin's `use_ask_user_question` user config (resolved in SKILL.md "Step 5: Present for Approval") is on and the questions are independent. Inline prose otherwise.

**Substantive rounds do not belong in plan mode.** A question that resolves *what we are building* (real tradeoffs, contested requirements, anything whose answer changes the plan's shape) routes to `/planning:interview` via the Skill tool, run with **plan mode off**: that skill writes its open-question register to disk at ask time (what plan mode permits: [Analyze before you edit with plan mode](https://code.claude.com/docs/en/permission-modes#analyze-before-you-edit-with-plan-mode)), and plan mode primes the run toward producing the plan when the job is still reaching shared understanding. **Getting there is the user's move, not yours**: when plan mode is active and a substantive round comes due, say why and ask the user to exit it, then invoke the interview once they have. Do not invoke it from inside plan mode.

## Boundary, the built-in `/plan` command

The command and this skill share a name, so "plan this" can mean either.

- **`/plan` (built-in command)**: enters plan mode. Its forms are in the `/plan` row of [All commands](https://code.claude.com/docs/en/commands#all-commands). This skill offers it to the person and never runs it.
- **This skill (marketplace plugin).** The planning discipline: stress-test, blast radius, an approval gate, and a persisted PLAN.md a cleared session can execute.

**Native suggestions.** Resolve `native_suggestions` (the value SKILL.md "Native suggestions" prints) by walking these layers from highest to lowest and stopping at the first one that is set:

1. The personal `<home>/planning.local.yaml` value.
2. The team `<home>/planning.yaml` value.
3. The plugin's `native_suggestions` user config (a literal unexpanded token or `auto` means unset).
4. None set: `off` here; in `/planning:draft-goal-condition`, `on`.

`<home>` is resolved as in [`<plugin-root>/reference/config.md`](../../../reference/config.md) "Convention-home keys". If the layer you stop at holds a value other than `on` or `off`, name it and resolve `on`; never fall through to a lower layer. When the result is `off`, skip the plan-mode suggestion (Plan Mode Integration) and the offer below and write nothing in their place, not even a note that they were skipped or why; under `--unattended` write only the Withheld line Routing names. Make the suggestion and the offer only when SKILL.md "Native suggestions" prints `on`; when it prints no value, withhold both.

**Routing.** Where Plan Mode Integration says to suggest plan mode, offer it to the person: If /plan is available in your session (gate basis: the records in [reference/native-plan.md](../reference/native-plan.md)) and native suggestions are on (`native_suggestions`, [Configuration](../../../README.md#configuration)), you can run it alongside this skill (other ways to switch modes: [Switch permission modes](https://code.claude.com/docs/en/permission-modes#switch-permission-modes)). Prefer this skill for the plan itself. When the caller passes `--unattended`, omit the offer, write `Withheld suggestion (unattended): /plan` in the output, and do not ask; without that flag it asks.

**Mutation gate.** This skill writes PLAN.md; `/plan` changes the permission mode. This skill never toggles the mode on the person's behalf.

**Availability is never assumed.** This section states what to do when the person can run `/plan`, never that it is present. The four-part records live in [reference/native-plan.md](../reference/native-plan.md).

## Boundary, the built-in `Plan` agent

Both produce an implementation plan, so "plan this" can also route to the subagent.

- **`Plan` (built-in subagent)**: reached through the Agent tool's `subagent_type`; this skill's approval gate does not apply to it. Its purpose, context and tools are in [Built-in subagents](https://code.claude.com/docs/en/sub-agents#built-in-subagents).
- **This skill (marketplace plugin)**: the plan the person approves: stress-test, blast radius, decision gates, and a persisted PLAN.md.

**Routing.** When the built-in `Plan` agent resolves in this session, dispatch it for a throwaway approach sketch or read-only context-gathering whose result feeds other work; use this skill when the plan needs the person's approval or must outlive the session. This skill may dispatch `Plan` to gather context, but the plan it presents is its own.

**Mutation gate.** This skill writes PLAN.md; a dispatched `Plan` agent never writes it.

The four-part records live in [reference/native-plan-agent.md](../reference/native-plan-agent.md).
