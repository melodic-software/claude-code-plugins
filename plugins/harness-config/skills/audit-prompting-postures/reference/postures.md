# Posture catalog

Fourteen postures. Each row: the applicability predicate (which component purposes it binds), what
counts as present, and the guide pointer that owns the recommended wording; P7 also names who
picks the mechanism a MISSING verdict proposes. Pointers only.
Wording is fetched live per SKILL.md Phase A.

Guide root: <https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/claude-prompting-best-practices>
(sections cited by heading). Model subpages cited by page + heading where a row needs one.

Rows cite the subpages of the current models first. A subpage name in a row means:

- "Fable 5.2 subpage":
  <https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-2>
- "Opus 5.6 subpage":
  <https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#where-to-start>
- "Sonnet 5.6 subpage":
  <https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#where-to-start>
- "Haiku 5.5 subpage":
  <https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-haiku-5-5>
  (P13 only; see that row).
- "Opus 5.5 subpage" and "Sonnet 5.5 subpage" (fallback-retained models):
  <https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-5>
  and
  <https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5>
  (kept while Claude Code can still put a session on either model by fallback).
- "Fable 5 subpage":
  <https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5>
  (P5 only; see that row).
- "Fable 5.1 subpage":
  <https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-1>
  (P2 only: its section states the guardrail, and the Fable 5.2 subpage has none that does).
- "Opus 5 subpage" and "Opus 4.8 subpage":
  <https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5>
  and
  <https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-4-8>.
  We keep them in P1 while Claude Code can still put a session on either model. Pointer: for the
  models a session can fall back to, see
  [model configuration: automatic model fallback](https://code.claude.com/docs/en/model-config#automatic-model-fallback).
  Recheck trigger: either model leaves Claude Code's model page.

- **Pointer**: for which model each subpage covers, see the
  [model-specific guidance table](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/claude-prompting-best-practices#model-specific-guidance).

A row's "correlate:" note names a heading in the Opus 5.5 usage guide
(correlate with <https://claude.dev/blog/getting-the-most-out-of-opus-5-5/>, published 2026-09-22),
a vendor blog that is never the pointer; the Opus 5.5 subpage sections linked below are. Both are
fetched lazily, like the other subpages. A row backed only by one model's subpage carries that
model's condition in its MISSING proposal (for example "when running on Opus 5.5"), unless the main
page states the technique without naming a model or a second model's subpage states it. The main
page treats a technique that names a model as measured on that model and asks for a test on your
own evaluations before using it on another (General principles). Conditional rows: P5 (Fable 5),
P11 (Opus 5.5), P12 and P14 (Sonnet 5.5); P8 carries its own condition (see that row).

- **Pointer**: the Opus 5.5 subpage's
  [capabilities relevant to prompting](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-5#capability-improvements)
  (the rendered page gives this heading the id `capability-improvements`) and
  [unattended agentic runs](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-5#unattended-agentic-runs).
- **As of**: 2026-10-02, moved (our probe: the subpage's raw `.md`, 28,499 bytes; no artifact stored).
  Both anchors re-matched against the rendered page on 2026-10-01.
- **Recheck trigger**: a cited heading disappears from either page.

The Sonnet 5.5 subpage backs P2, P6, P8, P12, P13 and P14; P12 and P14 rest on it alone and carry
its condition. P13 meets the gate through the Haiku 5.5 subpage as well, so its proposal carries no
model condition.

- **Pointer**: the Sonnet 5.5 subpage's
  [steer initiative and scope](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5#steer-initiative-and-scope)
  (P2, P6, P12, P14),
  [mid-turn user messages](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5#mid-turn-user-messages-and-task-budgets)
  (P8) and
  [verification on coding tasks](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5#verification-on-coding-tasks)
  (P13).
- **Recheck trigger**: another model's subpage covers self-started review rounds, which re-opens
  P12's model condition.

P12's condition stands: we read the Fable 5.2 section below as P1's subject, delegation, and not
as a steer on where the run ends.

- **Pointer**: the Fable 5.2 subpage's
  [set expectations for subagents](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-2#set-expectations-for-subagents).
- **Recheck trigger**: that section starts recommending a steer on where the run ends, which
  extends P12's condition to Fable 5.2.

The Opus 5.6 subpage backs P2 (non-coding search scope), P6 (check-in calibration and progress
updates alongside tool calls), and P9 (compaction summary headroom). The Sonnet 5.6 subpage backs
P2 (unrequested changes), P5 (final-report tool-result grounding), P6 (autonomy vs risky stops and
progress updates), P9 (saving progress to memory and server compaction), and P13 (reporting
failures and untested items). Neither 5.6 subpage changes the single-model conditions on P11
(Opus 5.5), P12 (Sonnet 5.5), or P14 (Sonnet 5.5).

- **Pointer**: Opus 5.6 subpage
  [keep research focused](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#keep-research-focused),
  [ask for progress updates](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#user-facing-progress-updates),
  [reduce unnecessary check-ins](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#unnecessary-check-ins),
  [leave room for compaction summaries](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#compaction-summaries),
  [ask for more polished visual work](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#visual-quality),
  and
  [handle safeguard refusals](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#safeguard-refusals);
  Sonnet 5.6 subpage
  [limit questions and unrequested changes](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#questions-and-changes),
  [limit long web research](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#long-web-research),
  [ask for progress updates](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#user-facing-progress-updates),
  [ask for complete final reports](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#final-reports),
  [save progress to memory](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#save-progress-to-memory),
  [use compaction on long tasks](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#compaction),
  and
  [handle safeguard refusals](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#safeguard-refusals).
- **As of**: 2026-12-21 (raw `.md` reads: Opus 5.6 guide 20,771 bytes, MD5
  `092f0038eaf3d808555f810c3c5bffe9`; Sonnet 5.6 guide 24,755 bytes, MD5
  `18582ec663f2a7c9221a7f30d337d064`).
- **Recheck trigger**: a cited heading disappears from either 5.6 subpage, or either adds guidance
  for P11, P12, or P14.

## Purpose classification vocabulary

Classify each component by what its body has the model DO (multiple or none):

- **orchestrating**: spawns or coordinates subagents/workers/teams
- **code-changing**: edits code, implements, refactors, fixes
- **codebase-answering**: answers questions about existing code
- **long-running**: states or invites autonomous/unattended/multi-hour operation
- **destructive-capable**: the body has the model delete, reset, force-push, publish, or mutate
  shared state, or instructs it to: what the body has the model DO, not what a tool grant makes
  possible. A component that merely holds Bash access is not `destructive-capable`; otherwise this
  predicate would match everything with a shell and P7 would fire on all of it
- **context-surfacing**: displays token budgets, context occupancy, or remaining-window figures
- **multi-window**: spans sessions/windows via saved state, handoffs, or resumability
- **parallelism-steering**: instructs when/how to parallelize tool calls
- **user-gated**: interactive flow with genuine decision gates only the user can answer
- **ideating**: the body's deliverable is a set of proposals for the user to choose from, not the
  built thing

## Postures

### P1: Delegation criteria and caps

- **Predicate:** orchestrating.
- **Present when:** the component states when delegation is and is not warranted, or caps
  spawn/concurrency deterministically. Either satisfies. A component that fans out an audit,
  migration, or review across many files also has the orchestrator check each worker's evidence
  before accepting it and consolidate the results into one table.
- **Pointer:** main page, "Subagent orchestration"; Opus 5 subpage, "Controlling subagent
  spawning"; Opus 4.8 subpage, "Controlling subagent spawning"; Opus 5.5 subpage, "Capabilities
  relevant to prompting" (audits and migrations run with parallel subagents); correlate: Opus 5.5
  usage guide, "Ask it to split big work across subagents".

### P2: Minimal-scope guardrail

- **Predicate:** code-changing.
- **Present when:** the component limits its changes to what the request or approved plan covers,
  and sends anything else it notices to its report rather than into the change.
- **Pointer:** main page,
  [Overeagerness](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/claude-prompting-best-practices#overeagerness);
  Fable 5.1 subpage,
  [Keep changes and tests to what the task asks for](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-1#keep-changes-and-tests-to-what-the-task-asks-for);
  Fable 5.2 subpage,
  [Say who owns the code](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-2#say-who-owns-the-code)
  (where changes should stay minimal, and what a scope-limiting rule does beside an ownership
  sentence);
  Sonnet 5.6 subpage,
  [Limit questions and unrequested changes](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#questions-and-changes)
  (unrequested edits or messages);
  Opus 5.6 subpage,
  [Keep research focused](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#keep-research-focused)
  (bounding non-coding search and document scope; not recommended for coding);
  Sonnet 5.5 subpage,
  [Steer initiative and scope](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5#steer-initiative-and-scope)
  (unrequested additions).

### P3: Anti-test-gaming guardrail

- **Predicate:** code-changing AND the flow involves making tests pass.
- **Present when:** the component states that the fix targets production code and general
  correctness, not the test's assertion or the specific test inputs.
- **Pointer:** main page, "Avoid focusing on passing tests and hardcoding".

### P4: Investigate-before-answering grounding

- **Predicate:** codebase-answering.
- **Present when:** the component requires reading the referenced code before claiming anything
  about it.
- **Pointer:** main page, "Minimizing hallucinations in agentic coding".

### P5: Progress-claim grounding

- **Predicate:** long-running.
- **Present when:** the component ties progress/status claims to tool-result evidence and requires
  naming unverified work as unverified.
- **Pointer:** Fable 5 subpage,
  [Ground progress claims during long runs](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5#ground-progress-claims-during-long-runs)
  (in-run progress claims); Sonnet 5.6 subpage,
  [Ask for complete final reports](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#final-reports)
  (stating as fact only what tool results show and naming anything unread or untested in final
  reports). On 2026-10-01 Fable 5 was the only docs section covering this check: we read the Fable
  5.1, Opus 5.5 and Sonnet 5.5 subpages that day (raw markdown, no artifact stored) and none of
  them covers tying progress claims to tool-result evidence; the Fable 5.2 subpage, read whole on
  2026-11-09, and the Opus 5.6 subpage, read whole on 2026-12-21, do not either (Opus 5.6's
  [Ask for progress updates](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#user-facing-progress-updates)
  covers plan and milestone narration rather than tool-result grounding).
- **Model condition:** only the Fable 5 subpage states this for in-run progress claims (Sonnet 5.6
  backs the final-report half), so an in-run progress-claim proposal carries its condition, for
  example "when running on Fable 5".

### P6: Autonomy or checkpoint posture

- **Predicate:** long-running (autonomy posture) or user-gated (checkpoint posture). A
  report-only flow ending at a human gate is NOT-APPLICABLE (see SKILL.md Gotchas). A project
  CLAUDE.md or natively read AGENTS.md is long-running when the repo carries long-running
  components or its own text invites long runs.
- **Present when:** an autonomous component states its finish line (what "done" observably is, or
  that the dispatching brief must state it) and names both kinds of stop: when it carries on
  without asking, reporting progress alongside continued work rather than as a turn-ending
  summary, and the cases where it must stop for the human (no way forward without them, or an
  action that is destructive, hard to undo, or reaches outside the workspace). The keep-going half
  never licenses turning permission prompts or P7's gates off. An interactive one names the gates
  worth stopping at.
- **Pointer:** Fable 5.2 subpage,
  [Finish the whole task](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-2#finish-the-whole-task)
  (autonomous); Opus 5.6 subpage,
  [Reduce unnecessary check-ins](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#unnecessary-check-ins)
  (continuing past minor side effects while preserving hard approval stops) and
  [Ask for progress updates](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#user-facing-progress-updates)
  (progress updates alongside the next tool call); Sonnet 5.6 subpage,
  [Limit questions and unrequested changes](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#questions-and-changes)
  (finishing the whole task while stopping for risky unapproved steps),
  [Limit long web research](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#long-web-research)
  (bounding runaway research), and
  [Ask for progress updates](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#user-facing-progress-updates);
  Sonnet 5.5 subpage,
  [Steer initiative and scope](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5#steer-initiative-and-scope)
  (carrying work through); Opus 5.5 subpage,
  [Unattended agentic runs](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-5#unattended-agentic-runs);
  correlate: Opus 5.5 usage guide, "Say what 'done' looks like, then let it run" and "Tell it which
  stops you want".

### P7: Destructive-action confirmation

- **Predicate:** destructive-capable.
- **Present when:** hard-to-reverse, shared-system, or destructive actions require confirmation or
  an equivalent mechanical gate, and obstacles must not be shortcut destructively. A deny-by-
  default hook or script gate satisfies this without any prose. That is evidence Phase B's
  instruction-text inventory cannot hold, so SKILL.md Phase C requires looking in three places before
  this row may be judged MISSING: settings rules, hook configuration, and **the script the component
  delegates the destructive step to**, followed and read. The script gate is the easiest to miss,
  because nothing in the component's own text announces it. This is the only row whose presence
  evidence may live outside the inventory.
- **Proposal when MISSING:** this row does not choose between a gate and a confirmation line.
  When `/corrections:codify` is among the available skills, hand it the choice of mechanism; it
  picks the strongest rung of the enforcement ladder that can decide the rule and proves the
  check. The proposal names the call, `/corrections:codify "<the rule>"`, and never makes it.
  Otherwise, propose the strongest mechanism that can decide the rule: a change that makes the
  mistake impossible first, then a check that blocks it, then a test, and an instruction only when
  nothing a machine runs can decide it. Say that `/corrections:codify` was not available, so the
  proposal is unproven.
- **Pointer:** main page, "Balancing autonomy and safety".

### P8: Context-budget reassurance

- **Predicate:** context-surfacing.
- **Model condition:** we treat the underlying capability as model-scoped. Components here run on
  any consumer model, so per SKILL.md Gotchas
  ("Model-conditional postures stay conditional") the proposal must be model-neutral or carry that
  model condition. Read the model list on the run's live fetch; this file keeps no copy.
  Pointer: for which models the capability covers, see
  [context windows: context awareness](https://platform.claude.com/docs/en/build-with-claude/context-windows#context-awareness).
- **Present when:** the surfaced figure is accompanied by do-not-wrap-up-early framing (or the
  component deliberately avoids surfacing raw countdowns at all, the stronger form).
- **Pointer:** main page,
  [Context awareness and multiwindow workflows](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/claude-prompting-best-practices#context-awareness-and-multiwindow-workflows);
  Sonnet 5.5 subpage,
  [Mid-turn user messages](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5#mid-turn-user-messages-and-task-budgets)
  (countdowns after tool results).

### P9: Multi-window state guidance

- **Predicate:** multi-window, or long-running (a run long enough for compaction to summarize
  older turns).
- **Present when:** the component prescribes durable structured state (files/git) and how a fresh
  window re-grounds, rather than relying on conversational memory. For a long run this includes a
  task list in a file, ticked as items finish and extended with new ones found, read instead of
  the scrollback. An existing ledger or state file that does this satisfies it.
- **Pointer:** main page, "Workflows across multiple context windows" and "State management best
  practices"; Opus 5.6 subpage,
  [Leave room for compaction summaries](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#compaction-summaries);
  Sonnet 5.6 subpage,
  [Save progress to memory](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#save-progress-to-memory),
  [Use compaction on long tasks](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#compaction),
  [Keep file paths in summaries](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#keep-file-paths),
  and
  [Hide summaries from end users](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#hide-summaries);
  Opus 5.5 subpage, "Unattended agentic runs"; correlate: Opus 5.5 usage guide, "Keep
  the task list in a file".

### P10: Parallel-tool-call steering

- **Predicate:** parallelism-steering.
- **Present when:** the steering distinguishes independent calls (parallelize) from dependent ones
  (sequence, never placeholder-guess parameters).
- **Pointer:** main page, "Optimize parallel tool calling".

### P11: End-of-run report leads with what the human owes

- **Predicate:** long-running.
- **Present when:** the component's final report opens with what the human must decide or approve,
  then work the agent will clear itself, what was done and what was found, for example under the
  headings "Needs you", "Waiting on me", "Done", "Found". An existing report shape that puts the human's
  items first satisfies it; adapt that shape rather than adding a second one.
- **Pointer:** Opus 5.5 subpage, "Capabilities relevant to prompting" (communication); correlate:
  Opus 5.5 usage guide, "Read what it needs from you first". Related completeness pointers (which
  do not set a human-owed-first order): Opus 5.6 subpage,
  [Ask for full detail in written work](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#full-detail-in-written-work);
  Sonnet 5.6 subpage,
  [Ask for complete final reports](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#final-reports).
- **Model condition:** only the Opus 5.5 subpage states the human-owed-first report order (verified
  against both 5.6 subpages on 2026-12-21), so the proposal carries its condition, for example
  "when running on Opus 5.5".

### P12: No self-started review rounds at xhigh or max effort

- **Predicate:** code-changing or orchestrating, AND the component pins `xhigh` or `max` effort (its
  `effort:` frontmatter) or its text sets one of those levels for its own work. A component that
  pins nothing is NOT-APPLICABLE, whatever level a session might run it at.
- **Model condition:** the only page section behind this row is in the Sonnet 5.5 subpage, so per
  SKILL.md Gotchas the proposal carries that model's condition, for example "when running on
  Sonnet 5.5 at `xhigh` or `max`". Never propose it unconditionally.
- **Present when:** the component, for runs at `xhigh` or `max`, states where its run ends and adds
  no step of its own after that point. For the steer this checks for, see the pointer. A check the
  repository requires (a mandated fresh-context verifier, a merge gate) is part of the run, not a
  step after its end.
- **Pointer:** Sonnet 5.5 subpage,
  [Steer initiative and scope](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5#steer-initiative-and-scope)
  (its paragraph on the top two effort levels).

### P13: Runnable check behind a done claim

- **Predicate:** code-changing.
- **Present when:** the component names a check that executes the change (a repository command, a
  verification skill, or a gate), makes a done claim depend on it, and has its report name the
  check and its result. For the steer this checks for, see the pointer. Handing the check to a
  named skill or gate satisfies the row. The Sonnet 5.5 and Haiku 5.5 subpages both state the
  technique, so the proposal carries no model condition.
- **Why a new row and not P3 or P5:** P3 binds only a flow that makes tests pass and asks what the
  fix targets. P5 binds long-running components and asks about progress claims in general. This
  row binds every code-changing component and asks one thing: that "done" rests on a check that
  ran, named in the report.
- **Pointer:** Sonnet 5.6 subpage,
  [Ask for complete final reports](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#final-reports)
  (requiring reports to state failures and untested items; note that
  [Speed up webpage edits](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#webpage-edits)
  is a narrow publish-before-check carve-out for simple webpage edits only, never general code);
  Sonnet 5.5 subpage,
  [Verification on coding tasks](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5#verification-on-coding-tasks);
  Haiku 5.5 subpage,
  [Tell coding agents to verify their changes](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-haiku-5-5#tell-coding-agents-to-verify-their-changes).

### P14: Ideas-first on open-ended requests

- **Predicate:** ideating.
- **Present when:** in the component's text, the step that delivers its proposals is followed by a
  wait for the user's choice, and every step that writes or edits files comes after that wait. An
  explicit end of turn, a human gate, or a choose-then-proceed instruction each counts as the wait.
  Only the Sonnet 5.5 subpage states this, so the proposal carries its condition, for example
  "when running on Sonnet 5.5".
- **Pointer:** Sonnet 5.5 subpage,
  [Steer initiative and scope](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5#steer-initiative-and-scope)
  (open-ended requests). Related non-editing guard (questions without file edits, not ideation
  waits, so P14's Sonnet 5.5 condition stands): Sonnet 5.6 subpage,
  [Limit questions and unrequested changes](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#questions-and-changes).
  Recheck trigger: that section adds an ideas-first wait on open-ended requests.
