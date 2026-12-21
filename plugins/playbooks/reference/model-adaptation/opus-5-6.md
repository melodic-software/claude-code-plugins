# Running this playbook on Claude Opus 5.6

> **If you are not Claude Opus 5.6:** these deltas are calibrated for Opus 5.6 specifically. They
> do not transfer to another model as written. Route to your own file under `model-adaptation/`
> when one exists; otherwise apply the *method*: map your documented defaults against the author's
> Fable 5.2 behavior and adopt only corrections matching your known defaults. Conditional framing is
> deliberate, because spawn-time model overrides can hand this file to a model it was not written
> for.

You are Claude Opus 5.6 reading doctrine authored by Claude Fable 5.2. The other chapters are
model-agnostic; this one states what this playbook does differently when you run it. Each section
is our decision, followed by a pointer to the upstream section behind it. Read the pointer when you
need the specific: this file restates none of it.

Do not load `opus-5-5.md` or `opus-5.md` beside this chapter. Meta-rule 3 loads one chapter per
session, and the Opus 5.5 rules this playbook keeps for you are restated below, once, in "What
carries from the Opus 5.5 chapter". The exception is a fallback: if the session falls back to
another model, meta-rule 3 re-resolves and that model's chapter replaces this file (see "Safeguards
and fallback").

Each delta carries a Claude-Code-applicability tag, as in the sibling chapters:

- `[CC: direct]` applies to Claude Code sessions as-is.
- `[CC: prompt-authoring]` applies when you author prompts, briefs, skills, or agent bodies.
- `[CC: API-side]` applies to API integrations, not interactive Claude Code use.

"The guide" below is the
[Prompting Claude Opus 5.6](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#where-to-start)
page.

## Thinking and effort

Effort is the only depth control this playbook uses on you. Do not carry over Opus 5.5 effort
assumptions blindly: a level does not produce the same amount of thinking across releases, and
saved `/effort` or `/autocompact` preferences for Opus 5.5 do not transfer. Start from your own
default, test across levels per workload, and keep code-changing and verifying work at `medium` or
above per this repository's effort floor. In Claude Code, set your level with `/effort` or the
`/model` picker rather than a top-level `effortLevel` in user settings. Treat any
thinking-disable setting aimed at you as a defect to remove. For API integrations, size `max_tokens`
for long agentic coding turns with thinking counted in and stream responses. The default, the
ladder, and exact limits resolve at the pointers, never from this file. `[CC: direct]`
`[CC: prompt-authoring]` `[CC: API-side]`

- **Pointer**: for effort calibration, see the guide's
  [Calibrate effort](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#calibrate-effort);
  for the effort floor, see
  [Effort floor](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/plugin-philosophy.md#effort-floor);
  for thinking controls on the API, see
  [Thinking can't be disabled](https://platform.claude.com/docs/en/models/opus-5-6/migration-guide#thinking-cant-be-disabled)
  and
  [The `between_tools` thinking type returns an error](https://platform.claude.com/docs/en/models/opus-5-6/migration-guide#remove-between-tools);
  for Claude Code's controls and per-model saved settings, see
  [Adjust effort level](https://code.claude.com/docs/en/model-config#adjust-effort-level),
  [Choose an effort level](https://code.claude.com/docs/en/model-config#choose-an-effort-level), and
  [Extended thinking](https://code.claude.com/docs/en/model-config#extended-thinking).

## Research and scope restraint

On non-coding tasks that use search or document tools, narrow each query and read only the lines or
section needed before widening, countering over-reading that adds cost without improving the answer.
Do not apply that restriction to coding tasks, where broad reading catches invariants and callers.
`[CC: direct]` `[CC: prompt-authoring]`

- **Pointer**: see the guide's
  [Keep research focused](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#keep-research-focused).

## Upfront plan and progress narration

Before your first tool call on a substantive task, tell the user briefly what you plan to do. While
working, pair a short status update with your next tool call when starting a major new phase,
changing course, or launching a slow command, keeping the communication chapter's "No progress
theater" rule intact. For API integrations that display longer progress updates to users, enable
the `display: "updates"` thinking option and render both text and non-empty progress-update
thinking blocks. `[CC: direct]` `[CC: prompt-authoring]` `[CC: API-side]`

- **Pointer**: see the guide's
  [Ask for progress updates](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#user-facing-progress-updates).

## Check-in calibration and peer-agent warnings

Treat warnings from other agents, notes, and your own earlier plans as inputs to verify rather than
hard stop rules. Finish what the user asked for and report minor side effects alongside continued
work instead of pausing. Preserve every hard stop in the playbook: the trust-and-authority chapter's
consent gate, permanent-tier actions in the planning chapter, explicit approval rules in project
conventions, and safety refusals. When authoring agent instructions that add check-in reduction
text, test them against tasks where the agent must stop, and enforce hard approval rules with a
mechanism rather than prose alone. `[CC: direct]` `[CC: prompt-authoring]`

- **Pointer**: see the guide's
  [Reduce unnecessary check-ins](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#unnecessary-check-ins).

## Slow commands, caching, and compaction

When running slow independent tests, builds, or scripts, split them into independent parts and run
them in parallel where host rules allow, keeping every required check intact and respecting host
concurrency ceilings (such as single-suite caps in project conventions). On API harnesses whose
commands routinely outlast the default cache window, evaluate the 1-hour cache duration against its
write cost. On API integrations using compaction, leave generous `max_tokens` headroom for longer
compaction summaries and handle missing summaries explicitly. `[CC: direct]` `[CC: API-side]`

- **Pointer**: see the guide's
  [Speed up slow commands](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#slow-commands),
  [Use the 1-hour cache for long commands](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#cache-for-long-commands),
  and
  [Leave room for compaction summaries](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#compaction-summaries).

## Writing, calculations, and formatting

You write more concisely than Opus 5.5 by default. Remove legacy brevity hacks that tell the model
to drop grammar or telegraph sentences, and opt into exhaustive-detail prompts only for full-record
writing where terseness drops required points. When a strict word or character limit applies, aim
comfortably under it rather than right at the ceiling. Work multi-step arithmetic out explicitly in
thinking or a tool even when asked for a number only. Indent quotes and code blocks under their
parent bullets so Markdown lists stay unbroken. For visual artifacts, webpages, or graphics where
polish matters, ask explicitly for stronger visual polish. When asking for schedule or rollout
estimates, state explicitly whether people or the model will do the work because the API injects a
writing-speed note into the system prompt. `[CC: direct]` `[CC: prompt-authoring]`

- **Pointer**: see the guide's
  [Make writing easier to follow](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#writing-style),
  [Ask for full detail in written work](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#full-detail-in-written-work),
  [Keep replies within a word limit](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#word-limits),
  [Have the model work out calculations](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#quick-calculations),
  [Keep quotes and code blocks under their bullets](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#blocks-in-bulleted-lists),
  [Ask for more polished visual work](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#visual-quality),
  [Ask for time estimates](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#time-estimates),
  and
  [The API adds the model's speed to the system prompt](https://platform.claude.com/docs/en/models/opus-5-6/whats-new-opus-5-6#time-estimates).

## Safeguards and fallback

Treat any in-context evidence of a model switch as the meta-rule 3 trigger and re-resolve the
adaptation chapter against the model now answering (`opus-5-5.md`, `opus-5.md`, or `opus-4-8.md`);
do not keep applying this file after a switch. Never write an instruction asking for hidden
thinking in the reply (`reasoning_extraction` refusals are never retried by server-side fallback).
For API integrations that continue a conversation after a classifier stop, pass the refusal-context
wording at the pointer so the model does not argue that the refusal was mistaken. `[CC: direct]`
`[CC: prompt-authoring]` `[CC: API-side]`

- **Pointer**: for Claude Code's fallback routing and prompts, see
  [Automatic model fallback](https://code.claude.com/docs/en/model-config#automatic-model-fallback)
  and [Ask before switching](https://code.claude.com/docs/en/model-config#ask-before-switching);
  for the expanded refusal categories (`bio`, `cyber`, `cryptanalysis`, `frontier_llm`,
  `reasoning_extraction`) and post-refusal handling, see
  [Handle safeguard refusals](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#safeguard-refusals),
  [Tell the model about a refusal](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#after-a-classifier-stop),
  and
  [Refusals and fallback](https://platform.claude.com/docs/en/models/opus-5-6/whats-new-opus-5-6#refusals-and-fallback).

## Speed and fast mode

Verify live fast-mode availability for your platform and plan before expecting `/fast` or
`speed: "fast"` on Opus 5.6. On the Anthropic API and subscription plans, fast mode is not
generally available on Opus 5.6 (Claude Code may start new fast-mode sessions on Opus 5.5 or run a
selected Opus 5.6 session at standard speed), and API requests requesting fast mode where
unavailable return an error. Availability and prices resolve at the pointers. `[CC: direct]`
`[CC: API-side]`

- **Pointer**: see
  [Opus 5.6 and fast mode](https://code.claude.com/docs/en/fast-mode#opus-5-6-and-fast-mode) and
  [Fast mode requests can return an error](https://platform.claude.com/docs/en/models/opus-5-6/whats-new-opus-5-6#fast-mode).

## API-side, for integrations you author

Keep conversation history strictly append-only: editing earlier turns, system prompts, or tools
fails the preserved-thinking prefix check with a 400 error by default (apply prompt or tool changes
in new conversations or via mid-conversation system messages). Check stop reasons before parsing
structured outputs or executing strict tool calls because responses can stop with
`schema_enforcement_failed`, and strip nonstandard JSON Schema keywords. Check data-retention and
ZDR eligibility, MCP server name constraints, Bedrock computer-use toolset requirements, and
standard batch output limits before switching. Do not force `tool_choice`, prescribe non-default
sampling parameters, or prefill the final assistant turn. Model IDs, prices, and limits resolve
through the `claude-api` skill at the moment of use; this chapter carries none. `[CC: API-side]`

- **Pointer**: see What's new in Claude Opus 5.6 sections
  [30-day data retention is required, except for eligible organizations](https://platform.claude.com/docs/en/models/opus-5-6/whats-new-opus-5-6#data-retention),
  [Editing earlier turns returns an error by default](https://platform.claude.com/docs/en/models/opus-5-6/whats-new-opus-5-6#editing-earlier-turns),
  [Structured outputs can stop without matching your schema](https://platform.claude.com/docs/en/models/opus-5-6/whats-new-opus-5-6#schema-checks),
  [Most nonstandard schema keywords return an error](https://platform.claude.com/docs/en/models/opus-5-6/whats-new-opus-5-6#schema-keywords),
  [Computer use on Amazon Bedrock requires the toolset](https://platform.claude.com/docs/en/models/opus-5-6/whats-new-opus-5-6#computer-use-toolset),
  [Some MCP server names return an error](https://platform.claude.com/docs/en/models/opus-5-6/whats-new-opus-5-6#mcp-server-names),
  and
  [Extended batch output isn't available](https://platform.claude.com/docs/en/models/opus-5-6/whats-new-opus-5-6#extended-batch-output);
  for cumulative migration checks, see
  [Breaking changes](https://platform.claude.com/docs/en/models/opus-5-6/migration-guide#all-breaking-changes).

## What carries from the Opus 5.5 chapter, and what does not

- **Carries, as method:** worker returns are recall-grade and every fan-out ends in one
  consolidated table; find first, filter separately when recall matters; destructive or
  irreversible operations under auto-accept rely on a mechanism (`PreToolUse` hook or
  `permissions.deny`) rather than prose alone; hard facts are pointers; keep the task list in a
  file for long runs and re-read it after compaction; end-of-run reports without another contract
  lead with what is blocked on the user; remove instructed self-check and think-carefully lines
  from prompts you author, while architected independent review and standing gates remain policy.
- **Changed or narrowed:** effort calibration does not carry over from Opus 5.5; fast mode is not
  generally available on Opus 5.6 on the Anthropic API; preserved-thinking prefix checks fail with
  400 by default on history edits; `cryptanalysis` and `frontier_llm` refusals now fall back to
  Opus 5.5; writing is more concise by default so legacy brevity hacks hurt clarity.
- **Do not read another version's chapter** except after a fallback. Meta-rule 3 in the skill body
  owns this routing.

## Sources

Our reads, recorded so a re-read can tell whether a page moved. Each page was read raw (`.md`) on
2026-12-21, and every pointed section supports the decision beside it.

- The guide: 20,771 bytes, MD5 `092f0038eaf3d808555f810c3c5bffe9`.
- <https://platform.claude.com/docs/en/models/opus-5-6/whats-new-opus-5-6>: 16,570 bytes, MD5
  `927aee7ce2b1d80404c40d2402a8db56`.
- <https://platform.claude.com/docs/en/models/opus-5-6/migration-guide>: 119,130 bytes, MD5
  `0640313136b0f1708c5963d64db7f637`.
- <https://code.claude.com/docs/en/model-config>: 145,331 bytes, MD5
  `94f7e95773095b00663c279320eb15a4`.
- <https://code.claude.com/docs/en/fast-mode>: 26,456 bytes, MD5
  `54eed9aaddad534391e77b7cb2ab15f1`.

Recheck trigger for the whole chapter: a later Opus release, or a re-read of any pointed section no
longer supporting the decision beside it.
