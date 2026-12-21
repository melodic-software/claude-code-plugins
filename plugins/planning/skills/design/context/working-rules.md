# Design working rules

Read by `/planning:design` for round execution, grounding, codify fallback, and optional topology
views. `<plugin-root>` and the user config values (`use_ask_user_question`, `medium`) are bound in
`SKILL.md` "Variables".

## Frontier rounds

Every open thread whose prerequisites are settled surfaces in the same
numbered round, each with a recommendation; a thread that depends on an unresolved thread waits
for the round after it resolves. Render a round via `AskUserQuestion` only when the plugin's
`use_ask_user_question` user config (bound in `SKILL.md` "Variables"; unexpanded or empty means off) is on and the round
is independent questions that fit one `AskUserQuestion` call (the per-call question limit:
<https://code.claude.com/docs/en/agent-sdk/user-input#limitations>). Inline prose otherwise.

## Grounding steps

Ground a consequential recommendation in the affected code plus its
consumers and in external research that reads official docs first, routed to
`/discovery:explore` (if enabled) and `/discovery:research` (if enabled). A recommendation that changes is
restated as old → new → why. Contract:
[`<plugin-root>/context/recommendation-basis.md`](../../../context/recommendation-basis.md).

## Self-answer before asking

Each candidate question first passes
[`<plugin-root>/context/self-answer.md`](../../../context/self-answer.md): a fact it settles
is stated with its basis and source tag, not asked.

## Codify rules when discovered

For each project-wide principle discussion surfaces, when `/corrections:codify` (if enabled) is among the
available skills, hand it the choice of mechanism; it picks the strongest rung of the
enforcement ladder that can decide the rule and proves the check. Call it as
`/corrections:codify "<the principle>"` (if enabled). When the `corrections` plugin is not
enabled, propose the strongest mechanism that can
decide the rule: a change that makes the mistake impossible first, then a check that blocks it,
then a test, and an instruction only when nothing a machine runs can decide it. Say that
the `corrections` plugin is not enabled, so the proposal is unproven. When codify stops with no
proposal, as it does below its recurrence threshold, propose the same way and say that it
stopped.

## Tracking, incremental writes, and session flow

- **Track resolution status.** Every question and thread is resolved / directional / deferred.
  Deferred items carry a research tag naming the external investigation needed.
- **Incremental artifacts.** Build artifacts as discussion progresses and update them as decisions
  evolve. Re-read multi-turn shared artifacts (`design-threads.md` and peers) from disk before
  every write, since another turn or agent may have changed them, and prefer appending or refining
  over wholesale rewrites.
- **Dependency order awareness.** Surface which decisions block others so `/planning:plan` can
  sequence phases.
- **Resume from prior state.** When design artifacts exist in the topic's design directory, read
  them, summarize current state, and identify remaining gaps.
- **Suggest adjacent skills.** When a domain-event workshop fits better for domain modeling,
  suggest it if available. Suggest `/discovery:research` (if enabled) for a deferred item needing
  external research, and the `terminology` then `handoff` actions at the session tail.

## Optional topology view

When the dependency graph reads more clearly visually, optionally also emit a self-contained HTML
topology view to `${CLAUDE_PLUGIN_DATA}/views/` (keep 10), never beside `library-topology.md`.
Rules:
[`<plugin-root>/reference/artifact-protocol.md`](../../../reference/artifact-protocol.md).
Resolve `medium` first per
[`<plugin-root>/reference/rendered-view.md`](../../../reference/rendered-view.md)
"Other optional views", with this plugin's `medium` option (bound in `SKILL.md` "Variables", or `""` when that
reads empty or unsubstituted; never put a `${user_config.*}` string in a shell command), and follow
its result, which names the report line to print.
