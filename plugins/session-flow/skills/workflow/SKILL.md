---
description: "Staged workflow navigator (interview through retro): names the next stage and routes end-of-phase continuation (continue, clear, compact, handoff, background). Use when: 'what comes next', 'what step am I on', 'clear or compact'. Full skill menu: /session-flow:recommend-skills."
argument-hint: "[steps|pre-pr|wrap-up|philosophy|spec-first|continue [auto]]"
user-invocable: true
disable-model-invocation: false
metadata:
  workflow-stage: anytime
  summary: Navigate the staged dev workflow and suggest the next stage
---

# Workflow

**Arguments.** `[steps|pre-pr|wrap-up|philosophy|spec-first|continue [auto]]`. e.g., /workflow, /workflow steps, /workflow pre-pr, /workflow wrap-up, /workflow philosophy, /workflow spec-first, /workflow continue, /workflow continue auto

## Purpose

The reference and navigator for a staged development workflow. Individual stages are executed by
whatever means the consuming repo provides (its own stage skills, or inline work); this skill is the
map. It defines the stages, detects the current position, and suggests what comes next.

**Three roles:**

1. **Reference**, stage definitions and how stages compose (`context/steps.md`)
2. **Navigator**, session-aware guidance on which stage comes next based on what's been done
3. **Checklist**. Pre-PR sequence and end-of-session wrap-up as structured checklists

## Consumer conventions

This skill adapts to the consuming repo rather than imposing structure:

- **Stage execution.** When the consuming repo defines a skill for a stage (its skill listing or
  `CLAUDE.md` names one, e.g. an explore, research, plan, or implement skill), suggest
  invoking that skill. Otherwise execute the stage inline following its definition in
  `context/steps.md`. Never invent skill names. Check what actually exists.
- **Artifact location.** When persisting stage outputs or checklists, honor the consuming repo's
  documented convention for work/planning artifacts (check `CLAUDE.md` /
  `.claude/rules/`). When no convention exists, the checklist is a per-topic stage ledger at
  `<memory_dir>/<slug>/workflow-checklist.md`. Default `.work/<slug>/workflow-checklist.md`, the
  topic's memory-tier slice:
  never committed; on the session's first memory-tier write, verify-or-create the resolved memory
  root's `.gitignore` containing `*` (announced). The sibling `handoff` skill's
  `<memory_dir>/handoffs/` holds only handoff save-points (handoff files, plus the per-hop archive
  files in its `archive/` subdirectory), a fixed-filename checklist there would clobber across two
  in-flight topics.
- **Quality gates.** The consuming repo's own build/test/lint commands, review criteria and commit conventions govern;
  this skill names where gates belong in the sequence, not what they contain.
- **Override boundary.** The stage set itself is fixed. Plugin identity, not consumer config; there
  is no seam to swap in a different taxonomy, and this skill never reads a consumer-supplied one.
  What adapts flows through the conventions above (execution routes to your skills; gate commands
  and review criteria come from your repo), never by editing the plugin.

## Argument parsing

Read `$ARGUMENTS` whole: its first word is the mode and, when the mode is `continue`, its second word is the continuation modifier. Treat a missing mode as the default row. Treat a missing modifier, or any modifier other than `auto`, as suggest-only continuation. `auto` is the only modifier.

| Argument | Mode | Action |
|----------|------|--------|
| *(none)* | **Default** | Show compact stage overview + detect current position + suggest next stage |
| `steps` | **Steps** | Load `context/steps.md`, full stage definitions |
| `pre-pr` | **Pre-PR** | Load `context/pre-pr.md`, pre-PR sequence checklist; the verification level below applies |
| `wrap-up` | **Wrap-up** | Load `context/wrap-up.md`, end-of-session checklist |
| `philosophy` | **Philosophy** | Load `context/philosophy.md`, depth expectations and verification rigor |
| `spec-first` | **Spec-first** | Load `context/spec-first.md`, stage-by-stage execution from a written spec |
| `continue` | **Continuation** | Load `context/continuation.md`, end-of-phase continuation-mechanism router; recommend one mechanism, do not execute it |
| `continue auto` | **Continuation (autonomous)** | The `continue` mode plus its one modifier. Consume the second token before dispatching, or this row is unreachable and `auto` silently degrades to suggest-only. Same router, plus the per-invocation license to execute the mechanism it routes to. Authorizes this invocation only, never a standing mode, and never a substitute for a routed skill's own hard gate |

**The verification level, on every route into `context/pre-pr.md`** (this `pre-pr` row, `wrap-up`'s pre-PR step, or a sibling plugin that routes here): before its step 2, run `bash "${CLAUDE_PLUGIN_ROOT}/lib/read-verification.sh" --plugin session-flow --skill workflow --file docs/conventions/session-flow.yaml` once in the session and report its line; steps 2 and 7 read that level.

**The retro offer, on the `wrap-up` route**: `retro_offer` is `${user_config.retro_offer}`. A surviving literal placeholder, or any value other than `off`, means `offer`. `off`: `context/wrap-up.md` offers no retro.

## Default mode (no arguments)

### 1. Show the workflow at a glance

Read `reference/stages.yaml`, the stage map, and render it as one line per `group`: each stage
numbered in map order with its name and `flag`, the `note` of a detour stage, and the `ship`
entry after the stage it `runs-after`. Name a stage's `entry` skill only when it is enabled in
this session.

Each kind of task starts at the first stage of its row in the Task kinds table
(`context/steps.md`); on the full path that is stage 1, the interview. Explore,
research and a PRD are detours it calls only when a question needs them, then the interview
resumes; none runs before it. Conditional stages run only on their trigger (`context/steps.md`):
Explore when a question turns on what the code does now, Research when it rests on an external
claim (what a live system holds now is no stage: the asking stage reads it through the system's
CLI or MCP tool), PRD when product intent is unsettled on a user-facing, business-driven change, and Decompose
when the plan holds more than one independently shippable ticket. Design runs for
design-significant work and records a one-line early exit otherwise, so a bug fix passes through
it in one step. The interview decides behavior (the Brief), design decides interfaces and
contracts, and plan decides files and symbols.

For unfamiliar territory, stages 1-7 sit inside a longer pre-implementation order (blindspot →
brainstorm/prototype → interview, escalating to wayfind when it outgrows one session, and calling
a PRD when product intent is unsettled → reference port → design → plan → decompose);
`context/pre-implementation-order.md` states it with rationale and is its one home: other skills
and docs point there for route choice. Load it when the work enters unfamiliar territory or
another skill asks which planning pass comes next.

### 2. Detect current position

Check conversation context for evidence of completed stages:

- Is the Brief (goal, constraints, acceptance criteria) crisp, stated by the user or in a plan
  artifact on disk? → Stage 1 satisfied
- Has the code each open question turns on been read, or does none turn on it? → Stage 2
  satisfied
- Have external sources been consulted for each load-bearing technical claim, or does the work
  rest on none? → Stage 3 satisfied
- Is product intent (problem, users, success metrics) written down, or is the work not
  user-facing and business-driven? → Stage 4 satisfied
- Does the plan artifact carry its design section, or a recorded early exit? → Stage 5 done
- Has a plan been written and approved? → Stage 6 done
- Is the plan one ticket, or have its tickets been published? → Stage 7 satisfied
- Has code been written via Write/Edit? → Stage 8 in progress or done
- Have tests been run? → Stage 9 done
- Has the self-review of the diff run (plus a returned fresh-context reviewer under `strict`; the skip token under `light`/`off`)? → Stage 10 done
- Has one fresh-context completion check returned a verdict on the final diff's defects and the outcome against intent, with evidence (the author's own check alone under `light`/`off`, with the skip token; none for a prose or comment edit that changes no behavior, except under `strict`)? → Stage 11 done
- Is there a PR? → PR lifecycle in progress

Verify a stage from its artifact or output, a plan file, cited sources, green test output, not
from conversation vibes.

A session that began at an entry skill (explore, research, blindspot, brainstorm, debug, triage,
an interview) is placed on the ladder by the same evidence: credit the stages its output
satisfies, then continue from there.

### 3. Suggest next stage

When the skill that just ran has a `## Next` bullet matching its result, that bullet wins; this
ladder is the fallback when none matches. Otherwise, based on what's been done, recommend the
next stage with rationale. First name the kind of task
and read its row in the Task kinds table at the end of `context/steps.md`: that row is the stage
list, in order, and the stages it skips, each skip with the row's reason. Never state a kind's
stages from memory. With nothing done, suggest the row's first stage; on the full path that is
stage 1, the interview, and explore, research and a PRD then run as detours the interview calls.
A change that passes both quick-change tests takes the quick-change on-ramp below. If the
consuming repo has a skill for that stage, name it; otherwise describe the inline work. Add that
stage's effort advice per "Effort per stage" in `context/steps.md`.

**Where published items go after decompose.** `implementation_route` says whether the items
decompose published take their remaining stages, implement through ship, in a local session
(`local`, the default) or in the repository's unattended automation lanes, such as CI workflows that
pick up agent-ready items (`automation`). Resolve it once, when the position reaches decompose, lowest
layer first: the default `local`; the user's option `${user_config.implementation_route}`, where a
literal, unexpanded placeholder means unset; then the repository's
`docs/conventions/session-flow.yaml`, which wins when it sets the key (schema:
[`${CLAUDE_PLUGIN_ROOT}/schemas/session-flow.schema.json`](${CLAUDE_PLUGIN_ROOT}/schemas/session-flow.schema.json)).
Read the repository value with
`bash "${CLAUDE_PLUGIN_ROOT}/skills/retro/scripts/parse-concern-value.sh" --strict "<git root>/docs/conventions/session-flow.yaml" implementation_route`,
and only when the working directory's git root is neither `$HOME` nor an ancestor of it; otherwise
skip that layer and say so. Empty output means unset only when the key is absent: if
`grep -qE '^implementation_route[[:space:]]*:' "<file>"` matches, the key is present but empty or
not a scalar, which is invalid. Exit 3 means the parser rejected the file: name the file and drop
the layer. A value other than `local` or `automation` is named with its file or option, the key and
the value (note when the value is `factory` that `factory` was renamed to `automation`), and that layer is dropped: the repository's valid value still wins over an invalid user
value, and an invalid repository value or file resolves `local`, never the user's value; the run
never stops on it. Report one line, for example
`implementation_route: automation (docs/conventions/session-flow.yaml)`. Settings page:
[`${CLAUDE_PLUGIN_ROOT}/reference/config.md`](${CLAUDE_PLUGIN_ROOT}/reference/config.md).

- `local`: the kind's row continues into implement as above.
- `automation`: once decompose has published its items, recommend no local implement stage. Name
  each published agent-ready item as handed to the automation lanes, which own its implement, test,
  review, verify and ship. An item that needs a local dependency stays local and is named as
  such, with the dependency: one the tracker marks as owned by a local session (the work-items
  session-owned role label, if enabled), or one whose body names something only a local machine
  reaches, such as the owner's own hosts, devices or credentials. That item continues from
  implement in a local session. The lanes read labels, not body text, so an item kept local only
  for what its body names gets the session-owned label through the tracker before anything else,
  and the recommendation names that as its first step; until then the automation lanes can still pick it up. An item published as needing a human keeps that gate. The
  session's own next step is then the retrospective, or the next task's first stage. A plan that
  skipped decompose has published nothing, so its route is unchanged.

To look a kind's sequence up together with the skills that run each stage and their arguments,
point the user at the "By kind of task" table of the skill cheat sheet,
[`docs/skill-cheat-sheet.md`](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/skill-cheat-sheet.md#by-kind-of-task)
in the marketplace repository, generated from that same Task kinds table.

### 4. Route the continuation mechanism at a phase boundary

When the just-finished work closed out a stage (its artifact exists), or the user is asking how
to carry on, the *mechanism* question is separate from the *next stage* question: continue here,
`/clear`, handoff, background, clean-stop, or compact, with a cloud session offered as advice. Load `context/continuation.md` and walk
its ordered router; recommend exactly one mechanism with its rationale, zone-informed when
context-usage's zone report (its `mcp__context-usage__status` tool, or its snapshot) has data and
conservative when it does not. Mid-stage with a healthy window,
skip this, the default is simply to continue. Mid-stage with a bloated window, walk the router
too. Within one task with no natural break it lets automatic compaction run; at a phase
boundary inside one task past a light zone, `/compact <focus>`; at a milestone of multi-session work, next in
sequence, a handoff then `/clear` (`context/continuation.md`).
For an active `/goal` or `/loop`, follow the [continuation router's handoff rule](context/continuation.md#the-router-ask-in-order-first-yes-wins).

The router **suggests; it does not act**. The recommendation goes to the human with the evidence
that drove it, and executing the routed mechanism takes an explicit per-invocation license
(`continue auto`, or the user's own words), which expires with the invocation. Its inputs beyond
the gather above are presence-gated pointers to the siblings that own them; the rules live there.

| Key | Value | Unset behavior |
| --- | --- | --- |
| `cloud_route` | `${user_config.cloud_route}` | A surviving literal placeholder, or any value other than `off`, means `offer`. `off`: the router never mentions the cloud option. |

### 5. Track progress (tasks ≥3 stages)

For work expected to span 3+ stages, when this session has the task tools (`TaskCreate` is in its
tool list; branch on that, never on the model), create a task per stage in the kind's Task kinds row via TaskCreate,
mark completed stages `completed` and the current one `in_progress`. With `TodoWrite` instead,
keep the same stage list in `TodoWrite`. A stage that will not run stays listed as
`skip: <reason>`, never deleted. With neither, the checklist
file below (or the plan artifact that replaces it) is the only progress tracker. For durable
cross-`/clear` tracking, a handoff carries the open tasks
([tasks across `/clear`](../handoff/SKILL.md#tasks-across-clear)), and
also copy `templates/checklist.md` into the artifact location (see "Consumer conventions") as
`workflow-checklist.md` and tick boxes as stages produce their outputs. Skip the file when the
consuming repo already tracks the same stages in its own plan artifact, never mirror progress in
two files.

- **Pointer**: when deciding whether this session has the task tools, fetch
  [Task tool availability](https://code.claude.com/docs/en/tools-reference#task-tool-availability)
  live.

## On-ramps: work that merges into the flow partway

The stage sequence is the main line, not the only entrance. Work also arrives from the side and
merges in at a later stage. Recognize the class of arrival and merge at the right point instead of
forcing every session through stage 1. Common classes:

- **A quick change**, one whose diff will be quick to review and cheap to retry. Those two tests
  decide, not size; a diff that adds types, public contracts, or module boundaries is not cheap
  to retry and takes the full path. Its stages are the Small fix row of the Task kinds table in
  `context/steps.md`; the diff is reviewed and aligned on once it exists, with test and verify at
  full rigor. When the diff is tiny, a wrong build costs almost nothing, so aligning on the diff after
  it exists beats aligning before it. If the diff turns out not to be quick to review, stop and route to the interview. Basis for adopting this rule:
  the "Session-start flow and main flow" section of `docs/upstream/mattpocock-skills.md` (under Map)
  in the marketplace repository.
- **Incoming bug or issue intake**, a report or request that arrived raw from outside. A bug takes
  the Bug row of the Task kinds table in `context/steps.md`. An already-diagnosed, agent-ready
  item carries its Brief and root cause, so position detection credits the stages before
  implement; observed-but-undiagnosed breakage is diagnosed through a diagnosis capability (if the
  consuming setup installs one, e.g. from a diagnose or debugging plugin) before that row reaches
  implement.
- **A foggy, too-big-to-plan effort**, the destination is clear but the route is not, and no
  single plan can hold it yet. Start at the interview anyway; when that interview
  outgrows one session, escalate to a wayfinding or route-charting capability (if enabled, e.g.
  from a planning plugin), which converts the remaining unknowns into decisions before the plan
  stage. Never start there: work that fails either quick-change test is interview-first, and an
  effort too big and too foggy for one session is reached from the interview (the planning
  plugin's wayfind sends a cold start back to the interview). Without a wayfinding capability, run explore/research
  cycles until a plan becomes writable.
- **Codebase-upkeep findings**. Audits, tidy sweeps, and architecture surveys surface candidate
  improvements rather than mid-flight work. Each finding the user picks up is a new idea entering a
  fresh cycle at the interview; it never merges into an in-progress cycle's later stages.

These are classes, not an inventory. Match the arriving situation to its class, then check which
skills for that class are enabled in the session, the same rule as stage execution: never invent
skill names, and degrade to inline work when nothing is enabled.

## When two capabilities both fit

Adjacent capabilities overlap at their edges. Intake vs diagnosis, wayfinding vs planning, upkeep
vs review. Route to exactly one owner and state why; never present both and leave the user to
disambiguate. Precedence:

1. **Exclusion language wins.** A capability whose own description disclaims the situation ("skip
   when", "not for") is out, however well its trigger words match.
2. **The more specific claim owns it.** Observed broken behavior belongs to diagnosis, not a
   generic implement pass; a route-finding problem belongs to wayfinding, not an oversized plan.
3. **Still tied → the earlier stage wins**, every downstream stage remains reachable from it, but
   a skipped upstream stage is gone.

**This rule governs stage routing, not option surfacing.** "Never present both" is about refusing to
hand the user two candidate owners for one stage decision and letting them sort it out. It is not a
prohibition on ever showing a set: deliberately laying out the whole option set, ranked and
annotated, for a human to choose from is a different job, and `/session-flow:recommend-skills` owns it.
Reach for this skill when the user wants the next stage decided; reach for that one when they want
the menu. When a request could be either, "what comes next" is a stage question and belongs here.

## Key principles (always apply, regardless of mode)

- **Verification scales to what the change can break**, not its size; research stays mandatory
  for a claim the work depends on (`context/philosophy.md`)
- **This skill navigates; stages execute elsewhere**. Route to the stage work once position is
  known, don't re-run it here
- **Verify stage completion from artifacts**. A stage is done when its output exists, not when it
  was mentioned

## Next

- The work has no locked contract and its diff will not be quick to review: /planning:interview.
- A contract is locked and the work needs a plan: /planning:plan.
- The change is built and verified: /source-control:pull-request create.
- The session is ending: /session-flow:retro.

## Related

- Full ranked menu of installed skills: /session-flow:recommend-skills.
- Read-only current-state briefing: /session-flow:orient.
- Save-point before /clear at a multi-session milestone: /session-flow:handoff.
- Background continuation at phase boundary: /session-flow:continue-in-background.

## Gotchas

- **Marking a stage done from conversation vibes**. Verify the artifact or output exists before
  suggesting the next stage.
- **Skipping the interview on behavior-changing work that takes the full path**. Fuzzy
  intent becomes silent plan assumptions; lock the goal and acceptance criteria first. Only a
  Task kinds row that skips the interview skips it, and the small fix only while its diff stays
  quick to review.
- **Skipping design because the task is small**. Size does not decide it: on the full path, new
  types, contracts, or module boundaries go through the design stage, or the implementer gets no
  design guardrails.
- **Opening a PR before the verify stage**, the pre-PR sequence (`context/pre-pr.md`) is ordered
  for a reason; verification evidence comes before the PR, not after.
- **Routing from a stale map**, a navigator that has drifted from the actual capability inventory
  is worse than none: it confidently routes to things that were renamed or removed. Whenever
  capabilities are added, renamed, or retired, in the consuming setup or in this marketplace,
  re-check that the flows described here still match what exists before trusting a route.
