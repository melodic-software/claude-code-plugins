---
description: "Write Product Requirements Document (product requirements doc) locking product intent (problem, users, success metrics, acceptance criteria) before engineering plans, 3 tiers + review. Use when: 'write a PRD', 'spec out a feature', 'define the requirements', product brief, what we are building. Not for internal: /planning:interview, /planning:plan."
argument-hint: "[tier] [task description|#<map>]"
user-invocable: true
disable-model-invocation: false
metadata:
  workflow-stage: prd
  summary: Lock product intent. Problem, users, success metrics. Before planning
---

# PRD

**Arguments.** `[tier] [task description|#<map>]`. e.g., /planning:prd, /planning:prd one-pager add gig calendar, /planning:prd review

## Variables

Arguments: `$ARGUMENTS`. Values for spokes (the Read tool expands no variables; put these resolved values in place of their names in every spoke): `<plugin-root>` is `${CLAUDE_PLUGIN_ROOT}`; `<project-root>` is `${CLAUDE_PROJECT_DIR}` (unexpanded or empty means unset); `<plugin-data>` is `${CLAUDE_PLUGIN_DATA}`; `use_ask_user_question` is `${user_config.use_ask_user_question}` (unexpanded or empty means off); `medium` is `${user_config.medium}` (unexpanded or empty means `""`; never put `${user_config.*}` in a shell command).

## Purpose

`/planning:prd` produces the lockable product-intent contract: what we are building, for which users, against what measurable success, before any engineering plan, exploration, or research. It runs **upstream of exploration and `/planning:plan`**, before or alongside `/planning:interview`:

- `/planning:prd` answers *what should we build, for whom, and why*. Required for new user-facing features, business-driven changes, cross-team initiatives
- `/planning:interview` answers *what is the engineering contract for this task*. Required whenever intent is fuzzy or underspecified, regardless of source
- A product feature usually wants both: `/planning:interview` runs first and calls `/planning:prd` when a question shows product intent is unsettled, then resumes (with exploration and research as further detours) → `/planning:design` → `/planning:plan`. Engineering-internal work skips `/planning:prd`

The PRD is **never an implementation plan**: problem, users, success, yes; architecture, files, tests, code shapes, no. If the user pulls toward implementation mid-PRD, anchor back to *what for whom* and leave it to `/planning:plan`.

**Cost framing**: locking product intent up front is the cheapest version of the conversation: a later session run against a written PRD costs less than one inferring goals from a half-formed thought.

## Trigger conditions. When to invoke `/planning:prd`

Invoke `/planning:prd` when all of these are true:

- The work has a **user-facing surface**: new feature, screen, flow, public API, or external behavior
- The change is **business- or product-driven**: solves a user problem, opens a market, hits a metric. Not engineering-internal cleanup
- **Alignment matters**: multiple stakeholders, cross-team work, or a written reference for future agents

## Skip conditions. When to not invoke `/planning:prd`

If any of these hold, do not write a PRD. Tell the user explicitly: *"This is engineering-internal. No PRD. Recommend `/planning:interview` (if intent is fuzzy) or `/planning:plan` (if it's clear)."*

- **Refactors** (no behavior change)
- **Infrastructure** (build, CI, hooks, config, dependency bumps, lockfiles)
- **Conventions** (rules files, doc updates, lint rules, analyzers)
- **Bug fixes** (a bug already implies the desired behavior)
- **Single-team engineering work** with no user-visible surface
- **Tooling**, scripts, internal automation
- **Documentation-only** changes

If ambiguous, surface the question once and let the user pick. Never silently write a PRD for an engineering-internal task.

## Action Router

Read `$ARGUMENTS` whole. If its first word is one of the tier words in the table (`one-pager`, `consumer`, `consumer-feature`, `b2b`, `b2b-internal`, `synthesize`, `review`), that row wins and the rest of `$ARGUMENTS` is the task. Any other first word starts the task description, not a tier. When `$ARGUMENTS` is empty, ask for the tier (surface rules below).

| Argument | Action | Use case |
|----------|--------|----------|
| *(empty)* | **Smart default** | If a prior PRD exists for the topic, offer resume/revise/start-fresh. Otherwise prompt for tier + task. |
| `<task description>` (no tier word) | **Full PRD, prompt for tier** | Run skip-condition check, then ask which template tier (one-pager / consumer-feature / B2B-internal). |
| `[tier] #<map>` | **PRD from a map issue** | Step 2 reads its decisions |
| `one-pager <task>` | **Tier 1. Thin one-pager** | Small feature, single team, fast lock. ~½ page. |
| `consumer <task>` or `consumer-feature <task>` | **Tier 2. Consumer feature** | User-facing app feature with metrics, user stories, risk surface. ~1 page. |
| `b2b <task>` or `b2b-internal <task>` | **Tier 3. B2B / internal** | Stakeholders, compliance, integration, rollout, change-management. ~2 pages. |
| `synthesize <task>` | **Synthesis-only PRD** | Skip Q&A. Produce PRD from existing conversation context when it already holds rich product context. Still runs skip-condition check (Step 1) and survey (Step 2). |
| `review` | **PRD review** | Critique an existing PRD.md against template + skip-conditions. |

Tier choice rationale: [`context/templates.md`](context/templates.md). When the tier is unclear from the task description, present the three tiers with one-line descriptions: via `AskUserQuestion` when the plugin's `use_ask_user_question` user config (`${user_config.use_ask_user_question}`; unexpanded or empty means off) is on, numbered inline prose otherwise.

## The PRD process

### Step 1. Skip-condition check

Before any other work, check the request against the trigger conditions. If it matches a skip condition, stop and tell the user:

> *"This looks engineering-internal (`<reason>`). PRDs add cost without value here. Recommend:
> `/planning:interview` for fuzzy intent or `/planning:plan` directly if scope is clear."*

Do not proceed unless the user explicitly overrides ("write the PRD anyway") or clarifies the user-facing/business framing.

### Step 2. Survey before you write

Spend the first turn grounding yourself, in parallel:

- Take product direction and current modules from the project's always-loaded instructions (root `CLAUDE.md` / `AGENTS.md`), already in context; read a nested `AGENTS.md` under the area the topic touches, since those load only when a file they cover is read
- When the topic touches a known module, read the domain glossary: `/domain-driven-design:ubiquitous-language lookup` (if enabled) via the Skill tool when available, else Glob `**/*{glossary,Glossary,GLOSSARY,ubiquitous,UBIQUITOUS}*.md` and Read the match covering the area
- An item ref (`#<map>`): read it per [map-source](../../context/map-source.md)
- `Glob` and `Grep` for keywords from `$ARGUMENTS` to spot existing surfaces
- `git log --oneline -20` for recent product direction
- List the project's own rules files that govern the area (architecture, modules, conventions)
- Note what `<memory_dir>/<topic-slug>/` (default `.work/`) already contains: prior PRD, PLAN, design, exploration and research artifacts
- When `<memory_dir>/<topic-slug>/brainstorm.md` exists, read its `## Handoff` block as seeds the rounds confirm: `Problem` and `Intent (why, in the user's words)` seed the Problem, `Vision (where this heads)` the Goals `Vision:` line (`not stated` becomes `none stated`), and `Chosen direction` with `Rejected options` stay context for the rounds, not requirements, since the PRD records the problem and its success, not the solution

If a prior `PRD.md` exists for this topic, ask: **resume** (continue from open questions), **revise** (in-place edits, bump `updated:`), or **start fresh** (append a dated restart note saying why below the frontmatter, then rewrite; PRD.md is never committed, so that note, carried by the copy pasted into the pull request body or linked issue, is its only history).

Summarize the survey in one paragraph in your reply, then move to frontier-rounds Q&A.

### Step 3. Pick the template tier

If not specified in `$ARGUMENTS`, surface the tier choice (card only under the `use_ask_user_question` opt-in; numbered prose otherwise):

| Tier | When |
|------|------|
| **1. One-pager** | Small feature, single team owns it, low ambiguity. ~½ page. Sections collapsed; one-line each. |
| **2. Consumer-feature** | User-facing app feature with metrics, 1-2 user stories, risk surface. ~1 page. Full sections. |
| **3. B2B-internal** | Internal/B2B feature with stakeholders, compliance, integration, rollout, change-management. ~2 pages. Full sections + stakeholders, rollout, dependencies/integrations. |

Tier governs section depth, not section presence: every tier covers Step 5's nine required sections.

Full templates: [`context/templates.md`](context/templates.md). Read on demand.

### Step 3.5. Synthesis-only path (`synthesize`)

With `synthesize`, skip Step 4 Q&A and produce the PRD from existing conversation context: prior discussion, explored files, research findings, user statements already captured. Steps 1 and 2 still run.

`synthesize` also skips the always-on coverage prompt and reports it unexamined; read [`context/acceptance-criteria.md`](context/acceptance-criteria.md) before writing `PRD.md` (it also defines how to resolve `acceptance_criteria_format` and emit EARS tags when selected).

If after the survey a required section has no answerable content in the conversation, record it as an open question rather than forcing Q&A; `/planning:interview` or `/planning:plan` picks it up downstream.

### Step 4. Drive frontier-rounds Q&A

**Skipped when `synthesize` was invoked**. Go directly to Step 5.

Before asking round 1, read [`context/qa-rounds.md`](context/qa-rounds.md) for frontier-rounds delivery (`AskUserQuestion` vs. prose), recommendation `Basis:` grounding ([`${CLAUDE_PLUGIN_ROOT}/context/recommendation-basis.md`](../../context/recommendation-basis.md)), the self-answer gate ([`${CLAUDE_PLUGIN_ROOT}/context/self-answer.md`](../../context/self-answer.md)), the section-by-section priority question table, and the stop condition.

### Step 5. Persist the PRD

Derive `<topic-slug>` from the task description or `git branch --show-current` (kebab-case, ≤40 chars) and write to `<memory_dir>/<topic-slug>/PRD.md` (default `.work/`), never committed ([`${CLAUDE_PLUGIN_ROOT}/reference/artifact-protocol.md`](${CLAUDE_PLUGIN_ROOT}/reference/artifact-protocol.md)). When a PRD.md already exists for the topic, never silently overwrite it: offer resume, revise, or start fresh as Step 2 defines them.

Before drafting, writing, or locking `PRD.md`, read [`context/persist.md`](context/persist.md) for exact frontmatter, the nine required sections + Tier-3 additions, `Source map: #<n>` passthrough, quality-prompt depth and `target assumed` rules, durability and conciseness rules, the `docs/out-of-scope/` rejected-concept ledger graduation edge (strictly opt-in only when the repo already keeps one; never create the directory), and the optional HTML pitch view.

### Step 6. Hand off

After writing the PRD, recommend the next step by remaining ambiguity:

- **Engineering scope still fuzzy** (constraints, untouchable areas, perf budget unclear) → `/planning:interview` in this session (it reads the topic's `PRD.md` as scope)
- **Engineering scope is clear, codebase grounding needed** → `/discovery:explore` (if enabled), otherwise the environment's codebase-exploration capability
- **Need external research (libs, APIs, comparables)** → `/discovery:research` (if enabled), otherwise the strongest research capability available
- **Engineering scope clear and externals understood** → `/planning:design`, which records a one-line early exit when no design question is open and hands off to `/planning:plan`
- **The locked PRD is one unit of work that a later session, an AFK lane or another person picks up** → `/work-items:track add --agent-ready` (if enabled), one tracker item carrying the PRD's acceptance criteria
- **An open question waits on a stakeholder** → also `/planning:interview document <topic>`, the interview's document surface, which turns it into a document that person fills in; it runs beside the next step, not in place of it

Do not auto-clear or auto-invoke. Recommend; let the user pull the trigger.

## Acceptance-criteria capture

Applies to every PRD's verifiable statements (success metrics, user stories, and any acceptance criterion), in both interactive and `synthesize`/unattended runs. While capturing them, ask one question covering unwanted-behavior and state-driven cases (skipped under `synthesize` and unattended runs, which report it unexamined in the summary and **Open questions**). Before capturing criteria or writing `PRD.md`, read [`context/acceptance-criteria.md`](context/acceptance-criteria.md) for the exact coverage prompt, non-interactive rules, and `acceptance_criteria_format` resolution via [`${CLAUDE_PLUGIN_ROOT}/context/authoring-formats.md`](../../context/authoring-formats.md) (including exact EARS pattern tags when selected).

## PRD review mode (`review`)

When invoked with `review`, read [`context/review.md`](context/review.md) and evaluate the topic's `PRD.md` against the nine required sections, skip-conditions, outcome-vs-implementation goals, metrics, and quality requirements. Review checks structure and convention; `/planning:devils-advocate` checks failure modes on `/planning:plan`'s output.

## What this skill does not do

- **Does not plan implementation**. Architecture, files, tests, code is `/planning:plan`'s job. If you find yourself writing "we'll add `XHandler` to module Y", move that to open questions as an architecture decision for later
- **Does not run exploration or research**. Step 2's survey is a fast grounding pass. If product framing requires deep external research (competitive analysis, market data), pause the PRD and recommend the research capability first
- **Does not gate other skills**. Engineering-internal tasks skip `/planning:prd`; product features can skip it if intent is already locked elsewhere (roadmap doc, recent ADR, prior PRD)
- **Does not adversarially attack the user's product idea**. Surface obvious product risk once in the *risks* section and continue. Pushback belongs in product review, not PRD authoring
- **Does not write code, run tests, or modify anything outside the topic's memory slice**, apart from pasting the locked PRD into the pull request body or linked issue, creating or appending a `docs/out-of-scope/<concept>.md` file only when the consuming repo already keeps a rejected-concept ledger (Non-goals graduation edge; never create the directory), and Step 5's plugin-data pitch view. Every link written to the tracker (that paste, a comment) is the item's title linked to its absolute URL, never a bare `#<n>`, so it resolves from any page that quotes it
- **Does not export Gherkin**. Nothing here emits `.feature` files or `Given`/`When`/`Then` scenarios; the EARS tags are a bracketed prefix vocabulary on a plain bullet, not a step grammar. A Gherkin export is a separate slice against a separate contract

## Composition with other skills

| When | Skill | How it composes |
|---|---|---|
| Pre-PRD: a product idea not yet tested (should it be built at all) | `/planning:interview product` | Stress-tests the idea one question at a time and ends in a verdict; a holding idea comes here for its PRD |
| Pre-PRD: problem still rough, no candidate approach chosen | `/planning:brainstorm` | Diverges cheapest→most-ambitious candidates; the resonating direction feeds this PRD |
| Pre-task: product feature, fuzzy intent | **`/planning:prd`** (this) | Produces the topic's `PRD.md` |
| Pre-task: any fuzzy task. Including post-PRD constraint discovery | `/planning:interview` | Produces the Brief in `PLAN.md` (reads PRD if present) |
| Need codebase grounding | `/discovery:explore` (if enabled) | Reads PRD + PLAN as scope |
| Need external evidence | `/discovery:research` (if enabled) | Reads PRD + PLAN as scope |
| Need design exploration (types, contracts, topology) | `/planning:design` | Reads PRD + PLAN; produces design artifacts that `/planning:plan` consumes |
| Plan the implementation | `/planning:plan` | Reads PRD + PLAN + explore + research findings |
| Stress-test the plan | `/planning:devils-advocate` | Adversarial pass on `/planning:plan` output (not the PRD) |

## Next

- PRD locked: /planning:interview for the engineering contract.
- The product idea itself is not yet tested (who has the problem, why they would switch): /planning:interview product.
- PRD locked and the Brief already exists: /planning:design.
- PRD locked and it is one unit of work for a later session, an AFK lane or another person: /work-items:track add --agent-ready.

## Related

- Need codebase grounding on the product area: /discovery:explore.
- Need external market or API research: /discovery:research.

## Gotchas

- **Goals as outcomes, never implementations.** "Add a search box" is not a goal; "users can find a song from any of its lyrics in <2 seconds" is. Goals that pre-decide the architecture are the most common PRD failure
- **Success metrics need a window.** "Increase engagement" is not a metric; "DAU/MAU rises from X to Y over 30 days post-launch" is
- **Tier governs verbosity, not which sections exist.** Tier-1 is one line per section; tier-3 is a full paragraph. Don't drop sections; drop words
- **The PRD is never an architecture document.** When discussion drifts to implementation, anchor back to *what for whom* and capture architecture questions under **open questions** for `/planning:plan`
