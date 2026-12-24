# Criteria history: why a check does not cover a model

For whoever edits [criteria.md](criteria.md). An audit does not read this file: each check's Model
scope line there already says which models it fires on. Read an entry before adding a model to that
check, and re-derive it when its recheck trigger fires. "Above" in an entry means that check's text in
criteria.md.

## I8-a: instructed self-check removal

- **Re-justified 2026-12-19 against the current models:** the `opus-5` token stays (see "Tokens of
  models that are no longer current"), and `opus-5-5` and `fable-5-2` join it on the ground above.
  The decision did not consider `fable-5` or `fable-5-1`, so they stay out; our probe of the
  Fable 5.1 guide on 2026-10-01 (read whole as raw markdown; no artifact stored) found no
  statement of the detection claim. We do not widen to `sonnet-5-5`: its guide speaks to
  verification instructions, and on our reading the section below backs the lines this row would
  remove. Pointer: [Sonnet 5.5 guide, verification on coding
  tasks](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5#verification-on-coding-tasks);
  the probe covered the whole of Prompting Claude Fable
  5.1 (`https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-1`),
  so it names no section. Recheck trigger: a current model's guide stating that
  verification instructions cause over-verification.
- **Considered for `haiku-5-5` on 2026-10-10 and declined**, on the same ground as `sonnet-5-5`:
  on our reading the section below backs the verification lines this row would remove, so the row
  stays inert on a `haiku-5-5` target. Pointer: [Haiku 5.5 guide, tell coding
  agents to verify their
  changes](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-haiku-5-5#tell-coding-agents-to-verify-their-changes).
  Recheck trigger: the Haiku 5.5 guide stating that verification instructions
  cause over-verification.

## I8-c: don't-think / don't-reason directive

- **Considered for `sonnet-5-5` on 2026-10-01 and declined.** We read the Sonnet 5.5 guide as
  covering this directive only under the `between_tools` thinking setting (pointer below), and no
  Claude Code surface exposes that setting, so a session reading a Claude Code surface never runs
  under it. On a `sonnet-5-5` target the row stays inert. Ownership of `between_tools` text is
  split once, the same way in this row and in I17's third arm: a prompt in application source that
  sends `between_tools` is the bundled `claude-api` skill's (SKILL.md, "Boundary"); instruction
  text that prescribes a `between_tools` request is in this catalog only through I17's third arm,
  which flags the refused pairings and not this directive.
  Pointer: [Sonnet 5.5 guide, running without up-front
  thinking](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5#running-without-up-front-thinking).
  For the Claude Code negative, our probe read model
  configuration (`https://code.claude.com/docs/en/model-config`),
  settings (`https://code.claude.com/docs/en/settings`), settings
  reference (`https://code.claude.com/docs/en/settings-reference`) and [environment
  variables](https://code.claude.com/docs/en/env-vars#variables) whole as raw markdown and found
  no control for that setting (no artifact stored). Recheck trigger: Claude
  Code gains a `between_tools` control, or the Sonnet 5.5 guide states the claim outside
  `between_tools`.
- **Considered for `sonnet-5-6` on 2026-12-21 and declined.** Although thinking cannot be disabled
  on Sonnet 5.6 (`between_tools` is removed), the Sonnet 5.6 guide explicitly provides a
  minimal-thinking prompt to reduce thinking on latency-critical migrations off thinking-off (and
  the model-agnostic best-practices page contrasts Sonnet 5.6 with Fable 5.2 on this exact point).
  Do not fold `sonnet-5-6` into this row: firing here would flag the vendor-recommended
  `#reduce-thinking` pattern. Pointer: [Sonnet 5.6 guide, reduce
  thinking](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#reduce-thinking),
  [Sonnet 5.6 guide, migrate from thinking
  off](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#migrate-from-thinking-off),
  and [What's new in Claude Sonnet 5.6, thinking can't be
  disabled](https://platform.claude.com/docs/en/models/sonnet-5-6/whats-new-sonnet-5-6#thinking-cant-be-disabled).
  As of: 2026-12-21. Recheck trigger: the Sonnet 5.6 guide withdraws its minimal-thinking prompt
  or prescribes removing think-less lines.
- **Considered for `haiku-5-5` on 2026-10-10 and declined.** Our read of the Haiku 5.5 guide that
  day found neither this row's leakage premise nor its removal of a don't-think directive, so the
  row stays inert on a `haiku-5-5` target. Pointer, the section nearest the topic: [Haiku 5.5
  guide, use effort to control
  thinking](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-haiku-5-5#use-effort-to-control-thinking).
  Recheck trigger: that guide states the leakage claim, or prescribes removing a
  don't-think directive.
- **Re-justified 2026-10-01 against the current models:** `opus-5` stays (see "Tokens of models
  that are no longer current"), and both sections the trigger above watches still name Claude Opus
  5 alone. Pointer: [Opus 5 guide, running with thinking
  disabled](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5#running-with-thinking-disabled)
  and [turn off thinking troubleshooting: tool calls or XML tags show in the
  text](https://platform.claude.com/docs/en/build-with-claude/thinking/turn-off/troubleshooting#tool-calls-or-xml-tags-show-in-the-text). Recheck trigger: the
  same as this row's trigger above.
- **Rechecked 2026-12-23, scope unchanged.** The trigger fired: that troubleshooting section now
  names a second model, for `between_tools` only. The first entry here already declined that model,
  and its ground holds: our probe that day found no `between_tools` in the four Claude Code pages
  it lists.

## I8-d: short-turn assumptions

- **Re-justified 2026-11-09 against the current models:** `fable-5` and `fable-5-1` stay while
  Claude Code can still put a session on either model (see "Tokens of models that are no longer
  current"). Our probe of the Opus 5.5 and Sonnet 5.5 guides on 2026-10-01 (each
  read whole as raw markdown; no artifact stored) found no statement of the short-turn claim, so
  the row does not widen to them. Pointer: Prompting Claude Opus
  5.5 (`https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-5`)
  and Prompting Claude Sonnet
  5.5 (`https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5`),
  whole pages, since the probe is a negative over every section. Recheck trigger: either guide
  gains a section on turn length.
- **Considered for `haiku-5-5` on 2026-10-10 and declined.** Our read of the Haiku 5.5 guide that
  day (whole page, raw markdown; no artifact stored) found no statement of the short-turn claim.
  Pointer: Prompting Claude Haiku
  5.5 (`https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-haiku-5-5`),
  the whole page, since the probe is a negative over every section. Recheck trigger: that guide
  gains a section on turn length.
- **Considered for `fable-5-2` on 2026-11-09 and declined.** Our read of both Fable 5.2 pages that
  day (whole pages) found no advice to remove short-turn assumptions and no statement that Fable 5
  or Fable 5.1 guidance carries over, which is the ground the `fable-5-1` widening rested on. The
  guide's effort section notes that turns take longer at the higher levels but prescribes nothing
  about short-turn instructions, and its progress-update section asks for brief updates every few
  tool calls where a person watches the work, which is I8-e's subject, not this row's. Pointer:
  [Fable 5.2 guide, calibrate
  effort](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-2#calibrate-effort),
  [keep users informed during long
  turns](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-2#keep-users-informed-during-long-turns)
  and [What's new in Claude Fable 5.2, behavior
  differences](https://platform.claude.com/docs/en/models/fable-5-2/whats-new-fable-5-2#behavior-differences).
  Recheck trigger: either page advises removing short-turn assumptions, or says that earlier Fable
  guidance carries over.

## I8-f: think-carefully steer

- **Considered for `haiku-5-5` on 2026-10-10 and declined.** Our read of the Haiku 5.5 guide that
  day found no position on a standing think-carefully line, so the row stays inert on a
  `haiku-5-5` target. Pointer, the section nearest the topic: [Haiku 5.5 guide, use effort to control
  thinking](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-haiku-5-5#use-effort-to-control-thinking).
  Recheck trigger: that section takes a position on think-carefully
  instructions.

## I10: Reasoning-echo directives

- **Re-justified 2026-11-09 against the current models:** `fable-5` and `fable-5-1` stay while
  Claude Code can still put a session on either model (see "Tokens of models that are no longer
  current").

## I17: Thinking disabled where the model forbids it

- **Re-justified 2026-10-01 against the current models:** `sonnet-5` stays (see "Tokens of models
  that are no longer current"). The row does not widen to `sonnet-5-5`: that model is in I17-a's
  no-effect set, so half (a) of Detect cannot hold there, and our probe of its guide that day (read
  whole as raw markdown; no artifact stored) found no thinking-off coupling. Tool-discouraging text
  on that target is I36's. Pointer: [model configuration: extended
  thinking](https://code.claude.com/docs/en/model-config#extended-thinking) for the no-effect set;
  Prompting Claude Sonnet
  5.5 (`https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5`),
  the whole page, for the negative. Recheck trigger: Sonnet 5.5 leaves the
  no-effect set, or its guide states a thinking-off tool-reach coupling.
- **Considered for `haiku-5-5` on 2026-10-10 and declined.** On our reading the section below is
  narrower than half (b) of Detect, so widening would flag tool-reliant surfaces it does not speak
  to, and it does not state this row's claim, so the promotion gate stays unmet. Pointer: [Haiku
  5.5 guide, use adaptive thinking with JSON output and
  your own
  tools](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-haiku-5-5#json-output-with-your-own-tools).
  Recheck trigger: that guide states a thinking-off tool-reach coupling with no
  output-format condition.

## I23: Context-budget directive to stop, summarize, or hand off

- **Re-justified 2026-11-09 against the current models:** `fable-5` and `fable-5-1` stay while
  Claude Code can still put a session on either model (see "Tokens of models that are no longer
  current"). The row does not widen to
  `sonnet-5-5`: a countdown after tool
  results on that target is I37's subject, and our probe of the Opus 5.5 and Sonnet 5.5 guides on
  2026-10-01 (each read whole as raw markdown; no artifact stored) found no statement of this row's
  claim.
  Pointer: Prompting Claude Opus
  5.5 (`https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-5`)
  and Prompting Claude Sonnet
  5.5 (`https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5`),
  whole pages, since the probe is a negative over every section. Recheck trigger: either guide
  states this row's claim, which meets the promotion gate.
- **Considered for `haiku-5-5` on 2026-10-10 and declined.** Our read of the Haiku 5.5 guide that
  day (whole page, raw markdown; no artifact stored) found no statement of this row's claim.
  Pointer: Prompting Claude Haiku
  5.5 (`https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-haiku-5-5`),
  the whole page, since the probe is a negative over every section. Recheck trigger: that guide
  states this row's claim, which meets the promotion gate.
- **Considered for `fable-5-2` on 2026-11-09 and declined.** The Fable 5.2 guide's nearest item is
  a token budget a harness writes into the prompt: it reports that the budget's size changes how
  much the model spends and asks for a test without it. It does not say the model stops,
  summarizes or hands off on a remaining-context count, which is this row's claim, so the row
  stays inert on a `fable-5-2` target. Pointer: [Fable 5.2 guide, review instructions written for
  earlier
  models](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-2#review-instructions-written-for-earlier-models).
  Recheck trigger: that guide states that a remaining-context count leads the
  model to stop, summarize or hand off.

## I27: Effort lowered to shorten the response

- **Re-justified 2026-10-01 against the current models:** `opus-5` stays (see "Tokens of models
  that are no longer current"). We do not widen it. A model joins this row's scope only when its
  guide states that effort does not reliably shorten the response. On 2026-10-01 neither the Opus
  5.5 nor the Sonnet 5.5 effort section stated that. We read both as tying higher effort to longer
  output, which runs against this row's premise rather than with it, so widening to either model
  would flag a line its guide supports. Pointer: [Opus
  5.5 guide, calibrate
  effort](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-5#calibrate-effort)
  and [Sonnet 5.5 guide, calibrate
  effort](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5#calibrate-effort).
  Recheck trigger: either section starts stating that effort does not reliably
  shorten the response, or stops tying higher effort to longer output.
- **Considered for `haiku-5-5` on 2026-10-10 and declined**, on the same ground: on our reading
  the section below supports the line this row would flag. Pointer: [Haiku 5.5 guide, use effort to control
  thinking](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-haiku-5-5#use-effort-to-control-thinking).
  Recheck trigger: that section starts stating that effort does not reliably
  shorten the response, or stops tying higher effort to longer output.

## I35: Settled-answers instruction where later steps revise earlier ones

- **Considered for `opus-5-6` and `sonnet-5-6` on 2026-12-21 and declined.** Neither 5.6 prompting
  guide states a settled-answers section or new self-correction cost, so the row stays scoped to
  `opus-5-5` (fallback-retained) and `fable-5-2`. Pointer: [Opus 5.6 guide, where to
  start](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#where-to-start)
  and [Sonnet 5.6 guide, where to
  start](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#where-to-start).
  As of: 2026-12-21. Recheck trigger: either 5.6 guide adds settled-answers guidance.

## I36: Tool-discouraging language

- **Considered for `haiku-5-5` on 2026-10-10 and declined.** On our reading the section below
  does not state this row's claim, so it neither widens nor unscopes the row. Pointer: [Haiku 5.5
  guide, accurate search
  results](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-haiku-5-5#accurate-search-results).
  Recheck trigger: that section asks for tool-discouraging language to be
  removed.
- **Considered for `opus-5-6` and `sonnet-5-6` on 2026-12-21 and declined.** Neither 5.6 prompting
  guide states I36's tool-discouraging-language claim (their search sections instead address
  over-reading and runaway web searches in specific research tasks), so `sonnet-5-5` stays as a
  fallback-retained scope and the row does not widen. Pointer: [Opus 5.6 guide, keep research
  focused](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#keep-research-focused)
  and [Sonnet 5.6 guide, limit long web
  research](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#long-web-research).
  As of: 2026-12-21. Recheck trigger: either 5.6 guide asks for tool-discouraging language to be
  removed.

## I37: Harness text after every tool result

- **Considered for `haiku-5-5` on 2026-10-10 and declined.** The trigger above fired on the
  same-titled section below; on re-read it does not cover this row's topic, text added after every
  tool result, so the gate stays unmet and the row neither widens nor unscopes. Pointer: [Haiku 5.5 guide, mid-turn user
  messages](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-haiku-5-5#mid-turn-user-messages).
  Recheck trigger: that section covers per-step text added after tool results.
- **Considered for `fable-5-2` on 2026-11-09 and declined.** The Fable 5.2 guide asks a harness to
  append a reminder only after several tool-calling steps in a row gave the user nothing to read.
  That is text gated on a condition, which this row's Must NOT flag already admits, and the guide
  says nothing against text added after every tool result, so the gate stays unmet and the row
  neither widens nor unscopes. Pointer: [Fable 5.2 guide, keep users informed during long
  turns](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-2#keep-users-informed-during-long-turns).
  Recheck trigger: that section covers text added after every tool result.
- **Considered for `opus-5-6` and `sonnet-5-6` on 2026-12-21 and declined.** Neither 5.6 prompting
  guide warns against unconditional text after every tool result: the Opus 5.6 slow-command
  reminder is conditional on a slow command (which this row's Must NOT flag already admits), and
  the Sonnet 5.6 guide is silent on per-step tool-result text, so `sonnet-5-5` stays as a
  fallback-retained scope. Pointer: [Opus 5.6 guide, speed up slow
  commands](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#slow-commands)
  and [Sonnet 5.6 guide, where to
  start](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#where-to-start).
  As of: 2026-12-21. Recheck trigger: either 5.6 guide covers unconditional text added after every
  tool result.
