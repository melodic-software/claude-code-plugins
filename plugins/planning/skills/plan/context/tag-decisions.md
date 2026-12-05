# Tag unilateral decisions (Step 4.6)

Full taxonomy for `/planning:plan` Step 4.6. Before Step 5 approval, walk the PLAN body + Execution shape + Handoff sections and classify every decision not explicit in the brief. Five categories:

| Category | Definition | Tag |
|---|---|---|
| **Briefed** | The Brief / interview locked this decision (acceptance criteria, constraints, out-of-scope items) | (no tag, assumed approved) |
| **Deferred question** | A Brief `### Deferred questions` entry with `arbiter: /planning:plan` that the plan resolves, under the confidence gate below | No tag: a row in the "Decisions made (gate-passed)" table with Source `deferred Q<N>`, its first column carrying no id |
| **Execution-shape** | /planning:plan's discretion within briefed scope: orchestration shape (parallel/sequential), sub-topic promotion, technique selection, per-phase ordering, sanity-check criteria | **Tag: `[EXEC-SHAPE]`** in the PLAN body |
| **Fallback-for-edge-case** | A /planning:plan-invented contingency for scenarios the brief did not anticipate: follow-up work items, alignment-check protocols between parallel agents, retry mechanisms, mid-flight pivot defaults | **Tag: `[FALLBACK]`** in the PLAN body, for the user to confirm or override |
| **Adopted mitigation** | A `/planning:devils-advocate` mitigation, reviewer fix, or research update the plan took on after the Brief | `[EXEC-SHAPE]` or `[FALLBACK]` by its nature, except when it (a) displaces a user answer or (b) adds a remote write, irreversible action, or externally visible artifact: then it never passes the confidence gate and goes to Step 5's "Displaced answers and new external effects" block, with kind (a) setting its register row to `superseded-by-plan` |

Walk each phase's steps too, including ones the user asked to collapse: a timing, ordering or frequency the Brief does not state (when an event fires relative to a retry, per attempt or once) is a decision, and an open one fails the one-sentence test in SKILL.md.

## Confidence gate (decide vs interview)

A tag does not license deciding. Each `[EXEC-SHAPE]` / `[FALLBACK]` candidate passes the confidence gate first:

- **DECIDE (and surface)** only when the basis is evidence captured this session, whether a codebase pattern read, a research finding, or a directly-on-point project convention, and no reasonable alternative survives that evidence.
- **INTERVIEW** everything below that bar: queue it and run an interview round, with every queued question whose prerequisites are settled asked as one numbered set, each with recommendation + basis, before the plan body locks. Render the round via `AskUserQuestion` only when the plugin's `use_ask_user_question` user config (`${user_config.use_ask_user_question}`; unexpanded or empty means off) is on and the round is independent questions that fit one `AskUserQuestion` call (the per-call question limit: <https://code.claude.com/docs/en/agent-sdk/user-input#limitations>); inline prose otherwise. Judgment calls, sizing guesses, taste-based placement, and "either would work" choices are below the bar by definition.

**Reversibility ceiling on discretion:** a decision that is risky or hard to reverse later (new public contract, irreversible deletion, architecture-shaping placement, dependency adoption) does not qualify for deciding regardless of confidence. Escalate by invoking `/planning:interview` via the Skill tool early, before dependent plan work is authored, leading with the best-practice long-term default (never a hack or workaround). Tags cover only decisions cheap to change after the fact.

**Complex/contested clusters** (3+ interacting decisions, or any the user pushed back on before) route to `/planning:devils-advocate`, invoked via the Skill tool, before presenting.

## Presentation contract (Step 5)

Surface every decided tag at Step 5 in a "Decisions made (gate-passed)" subsection as a table, not a bulleted label list:

| Decision | What it changes in the plan | Basis (evidence) | Source |
|---|---|---|---|
| D1 `<one line>` | <phase + concrete delta: what the reader would diff> | `<source read this session>` | <`plan`, `reviewer fix`, `research update`, `stress-test finding`, or `deferred Q<N>`> |

**Decision ids.** Give each decision an id (`D1`, `D2`, ...) and write it in the tag, `[EXEC-SHAPE D1]` or `[FALLBACK D2]`, and at the start of the row's first column, as above. Do not add a leading column: the gate finds the table by its `| Decision | What it changes` header. A tag carries one id. Several tags may cite one row when one decision applies in several phases. `check-plan-outcome.sh` fails a tag id with no row and a row id no tag cites, and prints `mapped=<n>`. A bare `[EXEC-SHAPE]` / `[FALLBACK]` with no id still passes, with a `warning=bare-tag` line; ids are optional, but a bare tag leaves the tag-to-row check to a reviewer.

`Source` says what originated the decision, so a cold reader never mistakes "plan says" for "user said". The what-it-changes column is mandatory: a label without its plan impact is unreviewable. Write for a cold reader dropping in mid-session: no session-internal shorthand; the row must make sense without scrollback. Interviewed decisions do not appear here; they were resolved by the user and are briefed by the time of presentation.

Anti-pattern: bundling unilateral decisions deep in the Handoff section so they read as part of an approved plan. The reviewer must distinguish "user approved this" from "/planning:plan added this" without reading every line.
