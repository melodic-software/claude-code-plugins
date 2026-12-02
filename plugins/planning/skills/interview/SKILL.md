---
description: "First step for build request/idea naming no problem, users or scope ('add search to the product'): asks before code is written. Numbered questions lock PLAN.md Brief (goal, constraints, criteria, done) or questionnaire someone else fills in. Use: 'interview me', 'lock the brief', 'spec this task', 'grill me', 'this is underspecified', 'ask me questions first', 'help me think this through'; skip quick diffs."
argument-hint: "[lock|scope|restate|share|document|product|lightning] [topic]"
user-invocable: true
disable-model-invocation: false
allowed-tools: ['Bash(bash "${CLAUDE_PLUGIN_ROOT}/scripts/org-standards.sh" index --cached)', 'Bash(bash "${CLAUDE_PLUGIN_ROOT}/scripts/org-standards.sh" guidance --cached)', 'Bash(bash "${CLAUDE_PLUGIN_ROOT}/scripts/org-standards.sh" index)', 'Bash(bash "${CLAUDE_PLUGIN_ROOT}/scripts/org-standards.sh" guidance)']
metadata:
  workflow-stage: interview
  summary: Interview in rounds of ready questions until the task contract is locked
---

# Interview

**Arguments.** `[lock|scope|restate|share|document|product|lightning] [topic]` (`lightning` can also precede another action). e.g., /planning:interview, /planning:interview lightning `<topic>`, /planning:interview lock, /planning:interview scope, /planning:interview restate, /planning:interview share `<topic>`, /planning:interview document `<topic>` (a document another person fills in), /planning:interview product `<idea>`, /planning:interview `<topic>`

## Repository context. Gather first

<!-- BEGIN GENERATED: gather-block. Edit docs/conventions/gather-block/block.md, then run scripts/sync-gather-block.py -->
Run each command below as its own Bash call, all sent together in one message ([worktree isolation](https://code.claude.com/docs/en/worktrees#how-claude-code-enforces-isolation)).
Keep any bound in the command's own pipe ([output limits](https://code.claude.com/docs/en/tools-reference#output-limits)).
Unless this section says otherwise, treat a failure (not a repository, git unavailable) as an unknown value and carry on. Keep these as body calls, never `## Pre-computed context` lines ([gather-block convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/conventions/gather-block/README.md#the-pre-compute-block-runs-as-one-shell-invocation)).
<!-- END GENERATED: gather-block -->

- Current branch, `git branch --show-current`
- Recent commits, `git log --oneline -5`
- Working tree status (empty = clean), `git status --porcelain | head -10`

## Pre-computed context

- Organization standards index: !`bash "${CLAUDE_PLUGIN_ROOT}/scripts/org-standards.sh" index --cached || bash "${CLAUDE_PLUGIN_ROOT}/scripts/org-standards.sh" index || echo "not read (exit $?)"`
- Organization guidance index: !`bash "${CLAUDE_PLUGIN_ROOT}/scripts/org-standards.sh" guidance --cached || bash "${CLAUDE_PLUGIN_ROOT}/scripts/org-standards.sh" guidance || echo "not read (exit $?)"`

## Variables

Arguments: `$ARGUMENTS`. `time_units` user layer for [`problem-framing.md`](../../context/problem-framing.md) "Time units": `${user_config.time_units}` (unexpanded means unset). `medium` option for the view resolver ([`${CLAUDE_PLUGIN_ROOT}/reference/rendered-view.md`](${CLAUDE_PLUGIN_ROOT}/reference/rendered-view.md) "Other optional views"): `${user_config.medium}`, or `""` when that reads empty or unsubstituted; never put a `${user_config.*}` string in a shell command.

Shared-session tunnel for [`context/lane-shared.md`](context/lane-shared.md): `tunnel_hostname`: `${user_config.tunnel_hostname}`; `tunnel_token_file`: `${user_config.tunnel_token_file}`; `tunnel_api_token_file`: `${user_config.tunnel_api_token_file}` (an empty hostname means no named tunnel: a quick tunnel).

**Settings.** User layers (a token shown unexpanded, or empty, is unset): `question_pacing` `${user_config.question_pacing}`, `questions_per_round` `${user_config.questions_per_round}`, `citation_links` `${user_config.citation_links}`, `question_detail` `${user_config.question_detail}`, `ask_when` `${user_config.ask_when}` (defaults `round`, `4`, `plain`, `standard`, `decision`, resolved after the survey per [`${CLAUDE_PLUGIN_ROOT}/reference/config.md`](../../reference/config.md) "Convention-home keys"); `use_emoji_question_markers` `${user_config.use_emoji_question_markers}`, `use_ask_user_question` `${user_config.use_ask_user_question}`, `shared_session_open_browser` `${user_config.shared_session_open_browser}` (defaults `true`, `false`, `true`). Print one line per value off its default, with its layer (`Pacing: single (user)`). Pacing `auto` settles to `single` for a broad, open-ended topic with little settled upstream, else `round`, said in one line with how to switch; `single` asks one question per message. A round holds at most `questions_per_round` questions (the shared lane at most `8`). A session request ("one at a time", "show me the full detail") overrides a value. Put these values in place of their tokens in every spoke.

## Purpose

Drive every unknown an underspecified task depends on to a decision or a named assumption, before exploration, planning or execution. **Supportive, not adversarial**, except the `product` action. **Domain-routed**: an engineering task locks a PLAN.md Brief; a general decision ends in a shared-understanding summary, and the engineering machinery (codebase grounding, Brief, ADR and glossary writes, handoff) stays off. **Two modes, one schema**: fuzzy intent runs the Q&A loop, clear intent is synthesized directly (Step 1.5).

**Level this skill decides: behavior**, what the work does and how to tell it is done; interfaces and contracts are `/planning:design`'s, and files and symbols are `/planning:plan`'s.

## Emit checklist

Before the first round goes out, or the first register row is written, claim the topic's ledger (one per topic, in the memory slice, default `.work/`):

```bash
bash "${CLAUDE_PLUGIN_ROOT}/surface/round.sh" init --ledger <memory_dir>/<topic-slug>/interview-checklist.md --session ${CLAUDE_SESSION_ID}
```

Exit 1 means another session owns it; stdout is `owner=<host>|<session>|<started> same-host=<yes|no> age-min=<n>`. Owner live in ListAgents: defer to it. Not listed and `same-host=yes`: rerun with `--takeover`. Not listed, `same-host=no`, `age-min` under 120: defer, in one line naming the host and session and saying "take it over" runs `--takeover`. Not listed, `age-min` 120 or more: `--takeover`. Without ListAgents, the `same-host` and age rules alone. Add other sections at their first entry, shaped as [`templates/checklist.md`](templates/checklist.md) lists; tick each step as it completes; a re-interview appends `## Resolved (<round>, <date>)`. A run that asks nothing writes no ledger; the acceptance-criteria coverage prompt alone is not asking.

## Gates

Five gates halt this skill. Each line is the rule; a step names its gate instead of restating it.

- **The user's decisions are never synthesized.** Synthesize-directly and the Mixed path's synthesized rest resolve only codebase-resolvable facts and unambiguous conventional defaults. A decision that is genuinely the user's is asked, never folded into the Brief or captured as an assumption. Under `ask_when: stop-list`, the setting is the user's standing delegation, and a decision is the user's only when it is on the stop list: an intent or foundational-design change; a requirement that cannot be met as written; a secret, permission or trust-boundary change; a concrete secret, account or charge exposure; an owner-reserved literal ([`context/question-shape.md`](context/question-shape.md) "Contact addresses and identities are owner-reserved facts"); the quality bar when the user has not stated it. Every other decision with a live alternative is decided from evidence: registered `answered` in the row shape of [`context/loop.md`](context/loop.md) "Unattended path" item 2, its resolution `<answer> (<fact>, <source>); decided-by: agent; topic:: <topic>`, and shown after the round's asked questions under a `Decided (say Q<N> to reopen):` line as `- Q<N>, <topic>: <answer> (<fact>, <source>)`. The round keeps its closing probe, and a reply naming a decided `Q<N>` reopens its row, asked in full in the next round. When nothing is left to ask, the Decided block and the probe go out in the message that carries the Step 3 confirmation, above it. Unattended, and only when the caller declares it, that decision is recorded `blocked` with arbiter `USER-RESERVED` and named as a blocker.
- **A gap during `lock` synthesis halts the run.** Stop and surface the gap to the user; never fudge it with a guess. `lock` confirms the problem with one question and takes its invocation as confirmation of the rest; neither exempts it from this halt. Unattended, a stop at the instance question or the Finish line exits as [`context/loop.md`](context/loop.md) "Unattended path" says, not by this halt.
- **The register gate runs before the contract locks.** Before persisting the contract or handing off, run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/check-open-questions.sh" --ledger <memory_dir>/<topic-slug>/interview-checklist.md`; exit 1 and exit 2 both halt. Only a run that asked no question skips it; the acceptance-criteria coverage prompt is not a question for this purpose, and any other question is ([`context/coverage-prompt.md`](context/coverage-prompt.md)). Full rule: [`context/confirm.md`](context/confirm.md) "Register gate".
- **The confirmation gate holds the contract until the user confirms.** In `auto`, the interview ends only on the user's explicit confirmation: before persisting the contract or handing off, restate the shared understanding, opening with the one-line problem, and wait for that confirmation. `lock` confirms the problem with one registered question and its invocation confirms the rest; its STOP-on-gap rule still applies. Read [`context/confirm.md`](context/confirm.md) "Confirmation gate" now, before any restatement.
- **The Brief is cross-checked once it exists.** Immediately after writing the Brief, run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/check-open-questions.sh" --ledger <memory_dir>/<topic-slug>/interview-checklist.md --procedure --brief <memory_dir>/<topic-slug>/PLAN.md`, plus any flag the resolved lane's spoke adds to it (re-read that spoke if it is no longer in context); a non-zero exit halts. Fix a missing deferred question or heading in the Brief, never by retiring a row; exit 1 with `brief=unconfirmed` clears only after the user confirms a fresh `restate` and the Brief is exported again. A run that writes no Brief (a general session, `scope`) skips it, and so does an unattended run that exits without the lock, as [`context/loop.md`](context/loop.md) "Unattended path" says. Full rule: [`context/confirm.md`](context/confirm.md) "Cross-check the Brief once it exists".

## Action Router

Parse `$ARGUMENTS` to determine the action. Empty argument routes to `auto` (the intelligent default), and `auto` never picks `product`.

| Argument | Action | When to use |
|----------|--------|-------------|
| *(empty)* | **`auto` (default, relentless)** | Survey context, detect gaps; run the relentless Q&A loop unless intent is already crystal-clear or the user said "just lock it" |
| `lock` | **Force synthesis, one problem question** | "Stop asking, just write it", "I'm clear, lock the brief". Skip auto-detect, confirm the one-line problem with one question, synthesize directly. If a real gap surfaces during synthesis, STOP and surface it (do not fudge) |
| `scope` / `scope <topic>` | **Ad hoc scope round** | Short scope Q&A before another skill: ledger + register gate; **no** `PLAN.md` Brief; return `Scope decisions:` for the caller |
| `restate` | **Restate the understanding** | "Say back what you think we're doing". Run [`actions/restate.md`](actions/restate.md) |
| `share [<topic>]` | **Shared session** | "Let the designer and the PO answer together". Same loop and gates; resolve the surface with `share` as its argument ("Question lanes") |
| `<surface word> [<topic>]` | **On-request surface** | The id or alias of an `onRequest` surface (`node "${CLAUDE_PLUGIN_ROOT}/surfaces/registry.mjs" list`), or one asked for in words ("make a questionnaire for the DBA"). Resolve the surface with that word or id ("Question lanes"), then run `auto` |
| `lightning [<action>] [<topic>]` | **Condensed style** | `lightning` first, "go lightning" mid-interview, or `question_detail: lightning`. Read [`context/lightning.md`](context/lightning.md), then route the rest as usual |
| `product <idea>` | **Product stress-test** | "Should I build this", "grill me" about a product idea (about a task it is `auto`). Run [`context/product.md`](context/product.md): its verdict replaces a Brief |
| `<topic>` | **`auto` on narrow topic** | "Interview the caching approach" |

Unknown actions route to `auto`; surface the unrecognized request as a one-line side note.

**The default interview is relentless.** It drives every consequential decision to a decision, each question led by your recommendation, until you and the user understand the task the same way; only the user ends it ("wrap up"). Look facts up yourself; ask decisions and wait.

**Question lanes.** The surface registry picks the lane; this skill names none. After the settings resolve, run `node "${CLAUDE_PLUGIN_ROOT}/surfaces/registry.mjs" resolve --surface '${user_config.surface}' --pacing '<resolved pacing>' --ledger '<memory_dir>/<topic-slug>/interview-checklist.md' --data-dir "${CLAUDE_PLUGIN_DATA}"`, adding `--argument '<word>'` when the user asks for or names a surface (`share` passes `share`) and `--unattended` when the caller declared the run unattended. It prints one JSON line (`surface`, `decidedBy`, `available`, `alternatives`, `read`, `handle`, `line`, `planners`, `offers`, `notices`).

**Print `line` exactly as given.** When `line` is not null, its text, character for character, each line on its own line, opens the message asking round 1, once; never wait for a surface choice; print each notice in one line. On a yes to an offer, run its `offers[].install` command, then tell the user to run `/reload-plugins`; nothing it names is required. Read every `read` path under `${CLAUDE_PLUGIN_ROOT}` now, nothing of another lane, and follow `handle.rules`; another surface asked for later reruns the resolver. No node or Bash: say so in one line and read the inline lane's files ("Spoke paths").

## Stance: supportive, depth-first, opinionated

1. **Rounds of ready questions.** A question is **ready** once every decision it rests on has an answer. Send the ready questions together, new ones by blast radius (the answer reshaping the most later work first), up to the cap; the replies decide what is ready next.
2. **Survey, then go deep**: climb to the nearest `CLAUDE.md`, `AGENTS.md`, vocabulary file or README; never ask what they say.
3. **The project's terms from the start.** Past the quick-change skip, invoke `/domain-driven-design:ubiquitous-language lookup` (if enabled) via the Skill tool, saying why in one line; otherwise read the glossary file the survey found, and offer that plugin's install once. Route decisions, gotchas and conventions to their homes (ADR, rules, side note) at once.

Propose answers grounded in evidence; on hesitation, offer two or three concrete shapes. The surface follows the resolution in "Question lanes" above: rounds go where its handle sends them, and `AskUserQuestion` only where `handle.rules` allows cards.

## The interview loop

Step 1 runs every action; Step 1.5 on `auto` only; Step 2 on `auto` routed to Q&A and on `scope`.

### Step 1. Survey before you ask

1. Read the rows of both `## Pre-computed context` indexes whose `Applies when` matches the task, naming each file read (`exit 3`, `4` or `5`: index absent; say so). No output there ([inject dynamic context](https://code.claude.com/docs/en/skills#inject-dynamic-context)): run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/org-standards.sh" index` and `... guidance` separately and Read each printed path.
2. **Entry gate.** A change whose diff is quick to review and cheap to retry skips the interview: say so in one line and recommend building it and aligning on the diff, citing the matching index rows. Asked for anyway (a request for a round counts), the interview runs in full: every step, read and lane rule below. Behavior change alone does not force it. An effort plainly over its budget first gets the scope cut ([`context/composition.md`](context/composition.md) "Scope cut before wayfind").
3. Read `CLAUDE.md` / `AGENTS.md` if not in context, Glob/Grep the keywords, scan `git log --oneline -20`, list the relevant project rules, and check `<memory_dir>/<topic-slug>/` for prior PLAN.md, PRD, design, exploration or research artifacts. Each `## Probe topics` entry of `<home>/planning.md` ([`${CLAUDE_PLUGIN_ROOT}/reference/config.md`](../../reference/config.md) "Probe topics") the task touches gets a question unless the survey answers it. Output one paragraph: "Here is what I see in the repo."
4. **Classify the domain**: *engineering* (a build or behavior change, or a technical subject yielding a build artifact) or *general* (no build surface). The task decides, never the working directory alone; an undecidable task in a code repo leans engineering. Honor a user override.
5. **Engineering:** read [`context/loop.md`](context/loop.md) "Engineering defaults" now. A prior PLAN.md Brief: ask **resume**, **revise** or **start fresh** (a dated scope-change note atop the Brief, its only history). On resume, resolve the surface again through `${CLAUDE_PLUGIN_ROOT}` and run `round.sh --dir '<memory_dir>/<topic-slug>/interview-surface' doctor --ledger <ledger>`. **General:** read [`context/session-config.md`](context/session-config.md) now.

Then route per action.

### Step 1.5. Auto-detect (default action only)

For `auto`, classify intent: clear when the request or conversation states a goal with scope, a constraint or a criterion, or the user asks to update a Brief or says "lock", "I'm clear"; fuzzy when the goal is a solution, criteria are absent or vague, the user says "interview me", or two or more assumptions (scale, users, frequency, untouchable areas) are unstated. Three outcomes:

- **Synthesize directly** (clear) → skip Step 2; proceed to Step 3 (confirmation gate), then Step 4 (Persist)
- **Q&A loop** (fuzzy) → continue to Step 2
- **Mixed** → ask the residue (one round. The few open questions together), then synthesize; proceed to Step 3, then Step 4

Every action restates the problem first: under `lock` in one registered confirmation question ([`problem-framing.md`](../../context/problem-framing.md) "Restate and confirm").

**Auto-guard. Never decide an interactive choice for the user.** Synthesize-directly (and the Mixed path's "synthesize the rest") applies ONLY to decisions with a verifiable answer (codebase-resolvable) or an unambiguous conventional default. When a remaining decision is genuinely the user's, a design choice with real tradeoffs and no codebase answer, do NOT fold it into the Brief. STOP and either ask it inline (a residue round) or offer to switch: *"This is a real design decision, not mine to pick. Answer it, or want me to switch to the full interview and drive every open branch to a decision?"* Silently capturing such a choice as an assumption is the failure mode this guard prevents. Under `ask_when: stop-list`, a choice off the stop list is not the user's to answer here: it is decided and shown as the first Gate says, never captured silently.

**Unattended path: the guard holds, the run does not idle.** `/planning:interview` can be reached with no human to answer (a loop, a spawned worker, another skill's chain). The condition is **declared by the caller, never sniffed**: the caller knows whether a person is there to answer, and the skill would only be guessing. Unattended, codebase-resolvable and unambiguous-conventional decisions resolve as usual and are recorded `auto-resolved (unattended)`; a decision genuinely the user's is recorded `blocked` in the register, written to the Brief's `### Deferred questions` with **arbiter: USER-RESERVED**, and named as a blocker in the output. That extends the auto-guard rather than excepting it. The guard forbids the choice *disappearing*, and a named blocker is the choice made maximally visible. Stop on blockers; never wait indefinitely, and never read absence of objection as confirmation. Full ladder: [`context/loop.md`](context/loop.md) "Unattended path".

For `scope` / `scope <topic>`: skip Step 1.5 except the problem restatement; with no topic, scope the current task. Run Steps 2 and 3, then [`context/confirm.md`](context/confirm.md) "`scope` action" instead of the Brief; no `/planning:plan` handoff.
For `lock`: skip Step 1.5 AND Step 2, synthesize directly. If a gap surfaces mid-synthesis, STOP and surface; do not fudge.

### Step 2. Drive the rounds of ready questions

Before any round's first question, round 1 or later, resolve the lane ("Question lanes") once and read its files and [`context/question-shape.md`](context/question-shape.md). Pick the ready questions up to the cap, write and ask the round, capture the answers, recompute what is ready; persist each answer as it locks. Read each file at its point, not before:

1. Read [`context/domain.md`](context/domain.md) now, before the first question that relies on a domain term.
2. Read [`context/lookups.md`](context/lookups.md) now, when the first lookup starts.
3. Read [`context/replies.md`](context/replies.md) now, before recording the first reply or resuming a ledger.
4. **Acceptance-criteria capture.** Read [`context/coverage-prompt.md`](context/coverage-prompt.md) and [`context/ears.md`](context/ears.md) now, once the first acceptance criterion is known; `<project-root>` there is `${CLAUDE_PROJECT_DIR}` (unexpanded or empty: unset).
5. Read [`context/prototype-questions.md`](context/prototype-questions.md) once the bar is a throwaway prototype or the next step builds one, and [`context/term-clash.md`](context/term-clash.md) when a term clashes with one the code or glossary names.

A spoke that shows the confirmation elsewhere says where; the gates are unchanged. Loop until no consequential question is open.

### Step 3. Recognize the stop condition

Read [`context/confirm.md`](context/confirm.md) now, once no ready question remains, before the assumption sweep: the sweep, the stop condition, the register and confirmation gates' detail, and Step 4.

### Step 4. Persist the Brief

Per [`context/confirm.md`](context/confirm.md), only after the confirmation gate passes; then the fifth Gate.

### Step 5. Hand off

Read [`context/handoff.md`](context/handoff.md) now, before recommending a next step; never auto-invoke or auto-clear.

## What this skill does NOT do

- **Does not deep-dive the codebase**: deeper reads are lookups ([`context/lookups.md`](context/lookups.md))
- **Does not plan implementation**: the Brief says *what*; `/planning:plan` says *how*
- **Does not write code or run tests**, beyond a read-only run that settles a fact; an engineering session writes only agreed glossary terms and ADRs
- **Does not adversarially attack the idea**, outside `product` (`/planning:devils-advocate` does); push back on the goal once, then continue
- **Does not fudge gaps in `lock` mode**. If a true unknown surfaces during synthesis, STOP and surface it. Fall back to `auto` instead of guessing
- **Does not export Gherkin**: EARS tags are a prefix on a plain bullet, not a step grammar

## Next

- The interview renamed a term and the code still uses the old name: /docs-hygiene:rename-references `<old>` to `<new>`, before the spec.
- Shared understanding confirmed, product intent (users, success measures) still unsettled: /planning:prd.
- Shared understanding confirmed on an engineering task: the design stage (/planning:design), which records a one-line early exit when no design question is open.
- Quickly accepted answers want a fresh-context check: /planning:audit-answers.
- The interview outgrew one session and the effort is still foggy: /planning:wayfind chart.

## Related

- Problem still too rough to frame approaches: /planning:brainstorm.
- Unfamiliar area needs blindspot pass first: /discovery:blindspot.

## Spoke paths

Spokes write the plugin root as `<plugin-root>`: substitute `${CLAUDE_PLUGIN_ROOT}` before running a command or writing a brief ([where variables resolve](https://code.claude.com/docs/en/plugins/manifest-reference#where-each-variable-resolves)). Inline lane: [`context/lane-terminal.md`](context/lane-terminal.md). Wayfind handoff, ship-it, bulk work: [`context/routing.md`](context/routing.md). Register, Brief template, unattended ladder: [`context/loop.md`](context/loop.md). Failure patterns: [`context/gotchas.md`](context/gotchas.md). Skills this one hands to: [`context/composition.md`](context/composition.md).
