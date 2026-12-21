# Running this playbook on Claude Sonnet 5.6

> **If you are not Claude Sonnet 5.6:** these deltas are calibrated for Sonnet 5.6 specifically.
> They do not transfer to another model as written. Route to your own file under
> `model-adaptation/` when one exists; otherwise apply the *method*: map your documented defaults
> against the author's Fable 5.2 behavior and adopt only corrections matching your known defaults.
> Conditional framing is deliberate, because spawn-time model overrides can hand this file to a
> model it was not written for.

You are Claude Sonnet 5.6 reading doctrine authored by Claude Fable 5.2. The other chapters are
model-agnostic. This one holds only this repository's own decisions for you and, for everything the
guide covers, a trigger saying when to read a section and the pointer to it. Where our practice
would only repeat the guide's advice, the chapter says nothing and points: read the section live.

Do not load `sonnet-5-5.md` or `sonnet-5.md` beside this chapter. Meta-rule 3 loads one chapter per
session, and the Sonnet 5.5 rules this playbook keeps for you are listed once, in "What carries
from the Sonnet 5.5 chapter". The exception is a fallback: if the session falls back to another
model, meta-rule 3 re-resolves and that model's chapter replaces this file (see "Safeguards and
fallback").

Each entry carries a Claude-Code-applicability tag, as in the sibling chapters:

- `[CC: direct]` applies to Claude Code sessions as-is.
- `[CC: prompt-authoring]` applies when you author prompts, briefs, skills, or agent bodies.
- `[CC: API-side]` applies to API integrations, not interactive Claude Code use.

"The guide" below is the
[Prompting Claude Sonnet 5.6](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#where-to-start)
page.

## Thinking and effort

Our decision: adaptive thinking is always on for you, and code-changing or verifying work runs at
`medium` or above per this repository's effort floor. Treat any thinking-disable or `between_tools`
configuration aimed at you as a defect to remove rather than a lever. For non-coding or
cost-sensitive workloads outside this repository's effort floor, test `low` effort and evaluate
`max` last because `max` can spend many extra tokens or exhaust `max_tokens` without improving
results. For latency-critical API integrations migrating off thinking-off, read the guide's
minimal-thinking, memory-recall, and pre-tool-text patterns live rather than inventing ad-hoc
workarounds. `[CC: direct]` `[CC: prompt-authoring]` `[CC: API-side]`

Trigger: before choosing or changing this model's effort level, or before migrating a thinking-off
API integration to Sonnet 5.6, read the pointers. `[CC: direct]` `[CC: API-side]`

- **Pointer**: for the effort floor, see
  [Effort floor](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/plugin-philosophy.md#effort-floor);
  for effort and thinking-off migration, see the guide's
  [Calibrate effort](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#calibrate-effort),
  [Migrate from thinking off](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#migrate-from-thinking-off),
  [Reduce thinking](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#reduce-thinking),
  [Speed up memory recall](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#fast-memory-recall),
  [Show text before tool calls](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#text-before-tool-calls),
  and
  [Recommended effort levels for Claude Sonnet 5.6](https://platform.claude.com/docs/en/build-with-claude/effort#recommended-effort-levels-for-claude-sonnet-5-6);
  for the API breaking change, see
  [Thinking can't be disabled](https://platform.claude.com/docs/en/models/sonnet-5-6/whats-new-sonnet-5-6#thinking-cant-be-disabled);
  for Claude Code's controls, see
  [Adjust effort level](https://code.claude.com/docs/en/model-config#adjust-effort-level),
  [Extended thinking](https://code.claude.com/docs/en/model-config#extended-thinking), and
  [Changing effort level](https://code.claude.com/docs/en/prompt-caching#changing-effort-level).
- **Recheck trigger**: the effort floor changing.

## Scope discipline, research, and execution speed

Our decision: keep changes minimal to what the request covers, answer questions without editing
files when no change was asked for, and carry work through without unnecessary clarifying pauses
while still stopping before risky, hard-to-undo, or unapproved outward steps. Bound web research
iterations once each part of the question has a verified source so long lookups do not overflow the
context window, while raising effort rather than giving up early on genuinely hard lookups. In
responsive computer-use harnesses whose tool accepts batched actions, batch predictable actions
instead of pausing after every click. Do not apply publish-before-check webpage shortcuts to
high-stakes code, spreadsheets, or contracts; use them only where immediate webpage preview is the
stated requirement. `[CC: direct]` `[CC: prompt-authoring]`

Trigger: when a run on this model asks too many clarifying questions, adds unrequested changes, runs
away on web search, pauses between computer-use actions, or over-verifies trivial webpage copy
edits, read the matching section at the pointers. `[CC: direct]` `[CC: prompt-authoring]`

- **Pointer**: see the guide's
  [Limit questions and unrequested changes](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#questions-and-changes),
  [Limit long web research](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#long-web-research),
  [Reduce pauses in computer use](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#computer-use),
  and
  [Speed up webpage edits](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#webpage-edits).

## Progress updates and complete final reports

Our decision: share a brief plan before your first tool call on substantive work and pair short
progress updates with your next tool call at major transitions (keeping "No progress theater"
intact). In final reports, list every change made plus anything important that failed, was assumed,
or went unread or untested, stating as fact only what tool results show. This repository builds no
quiet-turn reminder of its own. `[CC: direct]` `[CC: prompt-authoring]` `[CC: API-side]`

Trigger: when a surface you author runs silently across long tool chains or omits failures and
untested items from final reports, read the pointers. `[CC: prompt-authoring]` `[CC: API-side]`

- **Pointer**: see the guide's
  [Ask for progress updates](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#user-facing-progress-updates)
  and
  [Ask for complete final reports](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#final-reports).

## Memory and compaction

Our decision: in interruptible workflows with a memory tool, record each mutating action and its
exact returned result or ID before the next tool call so resumed runs do not repeat completed
mutations. On long API agent tasks, use server-side compaction instead of manually stripping old
thinking and tool results, keep verbatim file paths in coding summarization prompts, and never
expose compaction summaries to end users (summaries can copy confidential system-prompt details).
`[CC: direct]` `[CC: API-side]`

Trigger: when building or debugging a long-running or interruptible agent on this model, read the
pointers. `[CC: API-side]`

- **Pointer**: see the guide's
  [Save progress to memory](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#save-progress-to-memory),
  [Use compaction on long tasks](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#compaction),
  [Keep file paths in summaries](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#keep-file-paths),
  [Keep early details in summaries](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#keep-early-details),
  and
  [Hide summaries from end users](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#hide-summaries).

## Formatting, citations, and prompt persistence

Our decision: audit legacy anti-Markdown instructions before carrying them to Sonnet 5.6 because
this model follows formatting prohibitions strictly enough to suppress helpful structure. When
citations are enabled, exempt citation markup from plain-text or no-markup rules. When authoring
fixed-format or fixed-persona system prompts exposed to user pushback, reinforce rule persistence in
the system prompt rather than the first user turn. In dynamic-tool harnesses, remove retired tools
with `tool_removal` blocks or explicit system-prompt instructions so the model does not call tools
that are no longer available. `[CC: prompt-authoring]` `[CC: API-side]`

Trigger: when responses lose expected Markdown structure or citations, yield to user pushback on
format rules, or call removed tools, read the pointers. `[CC: prompt-authoring]` `[CC: API-side]`

- **Pointer**: see the guide's
  [Review formatting instructions](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#formatting-instructions),
  [Restore missing citations](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#citations),
  [Reinforce system prompt rules](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#keep-system-prompt-rules),
  and
  [Reduce calls to removed tools](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#removed-tools).

## Safeguards and fallback

Our decision: treat any in-context evidence of a model switch as the meta-rule 3 trigger and
re-resolve the adaptation chapter against the model now answering (`sonnet-5-5.md` on `bio` or
`cryptanalysis` fallback, or `sonnet-5.md` on `cyber` or `frontier_llm` fallback). Never write an
instruction asking the model to write its hidden reasoning into the reply (`reasoning_extraction`
refusals are never retried by server-side fallback). `[CC: direct]` `[CC: prompt-authoring]`

Trigger: for which flagged requests move this session to which model, how to return, and how to be
asked before a switch, read Claude Code's pointers. `[CC: direct]`

- **Pointer**: for Claude Code, see
  [Automatic model fallback](https://code.claude.com/docs/en/model-config#automatic-model-fallback)
  and [Ask before switching](https://code.claude.com/docs/en/model-config#ask-before-switching);
  for the expanded refusal categories (`bio`, `cryptanalysis`, `reasoning_extraction`) and fallback
  routing, see
  [Handle safeguard refusals](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#safeguard-refusals)
  and
  [Refusals and fallback](https://platform.claude.com/docs/en/models/sonnet-5-6/whats-new-sonnet-5-6#refusals-and-fallback).

## API-side, for integrations you author

Our decision: no code in this repository sends Messages API requests, so these API migration points
are reference-only for integrations you author. Responses can start with `thinking` blocks and
thinking counts toward `max_tokens`. Keep conversation history append-only because editing earlier
turns, system prompts, or tools fails the preserved-thinking prefix check with a 400 error by
default. Check stop reasons for `schema_enforcement_failed` before parsing structured outputs or
strict tool calls, and remove nonstandard JSON Schema keywords. Check advisor-tool compatibility
(Sonnet 5.5 is not an accepted advisor for Sonnet 5.6), computer-use toolset requirements, MCP
server naming, standard batch output limits, and the API writing-speed note when requesting human
timelines. Model IDs, prices, and limits resolve through the `claude-api` skill at the moment of
use; this chapter carries none. `[CC: API-side]`

Trigger: before moving an API integration from Sonnet 5.5 to Sonnet 5.6, or when a previously valid
request fails with HTTP 400 or stops without matching a schema, read the pointers. `[CC: API-side]`

- **Pointer**: see What's new in Claude Sonnet 5.6 sections
  [Thinking can't be disabled](https://platform.claude.com/docs/en/models/sonnet-5-6/whats-new-sonnet-5-6#thinking-cant-be-disabled),
  [Responses can start with thinking blocks](https://platform.claude.com/docs/en/models/sonnet-5-6/whats-new-sonnet-5-6#responses-can-start-with-thinking-blocks),
  [Editing earlier turns returns an error by default](https://platform.claude.com/docs/en/models/sonnet-5-6/whats-new-sonnet-5-6#editing-earlier-turns),
  [Structured outputs can stop without matching your schema](https://platform.claude.com/docs/en/models/sonnet-5-6/whats-new-sonnet-5-6#schema-checks),
  [Most nonstandard schema keywords return an error](https://platform.claude.com/docs/en/models/sonnet-5-6/whats-new-sonnet-5-6#schema-keywords),
  [Computer use requires the toolset](https://platform.claude.com/docs/en/models/sonnet-5-6/whats-new-sonnet-5-6#computer-use-toolset),
  [The advisor tool accepts fewer advisors](https://platform.claude.com/docs/en/models/sonnet-5-6/whats-new-sonnet-5-6#advisor-tool),
  [Some MCP server names return an error](https://platform.claude.com/docs/en/models/sonnet-5-6/whats-new-sonnet-5-6#mcp-server-names),
  [Extended batch output isn't available](https://platform.claude.com/docs/en/models/sonnet-5-6/whats-new-sonnet-5-6#extended-batch-output),
  and
  [The API adds the model's speed to the system prompt](https://platform.claude.com/docs/en/models/sonnet-5-6/whats-new-sonnet-5-6#time-estimates);
  for cumulative migration checks, see
  [Breaking changes](https://platform.claude.com/docs/en/models/sonnet-5-6/migration-guide#breaking-changes).
- **Recheck trigger**: this repository gaining code that sends Messages API requests.

## What carries from the Sonnet 5.5 chapter, and what does not

- **Carries, as method:** the verification chapter and effort floor govern unchanged; the
  calibration chapter's identifier rule and check/skip decision govern unchanged; system-prompt
  placement rules (`CLAUDE.md`, rules, and skill bodies are conversation content; only subagent
  bodies and system-prompt launch flags are system prompt); dense-image cropping via ImageMagick
  with explicit input format; the `fast` capability tier stays unrelated to Claude Code's fast
  mode; the trust-and-authority chapter governs authority of mid-turn messages and hooks.
- **Changed or replaced:** `between_tools` thinking-off is removed (returns 400); default API
  effort moved from `high` to `medium`; preserved-thinking prefix checks return 400 by default on
  history edits; `bio` and `cryptanalysis` refusals now fall back to Sonnet 5.5; anti-Markdown and
  no-markup rules require auditing for over-obedience and citation suppression.
- **Do not read another version's chapter** except after a fallback. Meta-rule 3 in the skill body
  owns this routing.

## Sources

Our reads, recorded so a re-read can tell whether a page moved. Each page was read raw (`.md`) on
2026-12-21, and every pointed section supports the decision beside it.

- The guide: 24,755 bytes, MD5 `18582ec663f2a7c9221a7f30d337d064`.
- <https://platform.claude.com/docs/en/models/sonnet-5-6/whats-new-sonnet-5-6>: 14,103 bytes, MD5
  `3362b6a416966f3add728a3608e40590`.
- <https://platform.claude.com/docs/en/models/sonnet-5-6/migration-guide>: 90,597 bytes, MD5
  `2f12bd246eeb1c599a64c9f6732575e8`.
- <https://code.claude.com/docs/en/model-config>: 145,331 bytes, MD5
  `94f7e95773095b00663c279320eb15a4`.
- <https://code.claude.com/docs/en/prompt-caching>: 44,344 bytes, MD5
  `e5acbb72bff24a609124a0f292c116b1`.
- <https://code.claude.com/docs/en/sub-agents>: 113,899 bytes, MD5
  `66e16e91bb6d1f5fcce587016ab82a50`.

Recheck trigger for the whole chapter: a later Sonnet release, or a re-read of any pointed section
no longer supporting the decision beside it.
