# Upstream source: "Unhobbling agent harnesses"

## Contents

- [Status](#status)
- [Source and verification](#source-and-verification)
- [Row schema](#row-schema)
- [Decisions](#decisions)
- [Recorded gaps](#recorded-gaps)
- [Not decided here](#not-decided-here)
- [Correlating later posts](#correlating-later-posts)

This is the provenance record for acting on the claude.dev post about removing harness structure
that newer models no longer need. It follows the record shape of
[claude-dev-spending-your-effort-blog.md](claude-dev-spending-your-effort-blog.md) and the
[upstream-drift](../contracts/upstream-drift/README.md#required-parts) convention. Each row is our
decision in our own words; no row restates the post or a docs page. This record lists no figure from
the post and no version number for any command.

## Status

The decisions were made in one owner interview on 2026-12-13, in two rounds, and every
recommendation was accepted; U12 records what the owner-approved rollout applied afterward. The
owner revised U1 on 2026-12-19.
The interview decisions land with this record: the instruction-audit catalog's rows
[I8-a, I8-h](../../plugins/harness-config/skills/audit-instructions/reference/criteria.md#i8-model-era-re-audit)
and [I28](../../plugins/harness-config/skills/audit-instructions/reference/criteria.md#i28-over-aggressive-trigger-emphasis-and-blanket-tool-defaults),
and the keep-list paragraph of the
[instruction exception register](../contracts/instruction-exception-register/README.md#non-exhaustive-and-tighten-only).
The guidance steers instruction text in every repository the audit runs on, so it is held to the
production bar: every pointer below was read live on 2026-12-13 as raw markdown through the docs
lookup, and each anchor was checked against the rendered page.

## Source and verification

- Correlate with `https://claude.dev/blog/unhobbling-agent-harnesses/` (published 2026-12-08,
  digested and dual-verified 2026-12-13). It is never the pointer where a docs section covers the
  topic.
- An audit row applies only to the models and conditions the docs name. Where the post states a
  wider claim, the row keeps the docs' scope and cites the post as a correlate. U1 is the one
  exception, by the owner decision its row records.
- A row whose topic no docs page covers carries `vendor-claimed (blog, 2026-12-13 fetch)`: only
  the post states it. Such a row is doctrine for authors and reviewers, never cited by an audit
  row, and it is read beside the post's own hedge in
  [Applying this guidance](https://claude.dev/blog/unhobbling-agent-harnesses/#applying-this-guidance),
  which asks for evals before and after any change it prompts.

## Row schema

**Topic** names the item with an ID other files cite; **Ours** is what this repository now does or
decided, and where; **Pointer** is the docs section a reader checks live, followed by the post
section as correlate note. A row with no docs section says so and links the post section.

## Decisions

| Topic | Ours | Pointer |
|---|---|---|
| U1 Verification rituals | I8-a is scoped to `opus-5`, `opus-5-5` and `fable-5-2`. Owner decision, 2026-12-19: the Opus 5 guide's removal carries forward to a more capable later model unless that model's guide speaks to verification instructions. The Sonnet 5.5 and Haiku 5.5 guides do, so the row stays inert there; the row's own bullets carry the recheck triggers. [criteria.md I8](../../plugins/harness-config/skills/audit-instructions/reference/criteria.md#i8-model-era-re-audit) | When deciding whether a verification line is a ritual on a given model, fetch [Opus 5 guide, task scope and over-verification](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5#task-scope-and-over-verification), the opening of [Prompting Claude Opus 5.5](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-5), [Fable 5.2 guide, set expectations for subagents](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-2#set-expectations-for-subagents) and [prompting best practices, leverage thinking and interleaved thinking capabilities](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/claude-prompting-best-practices#leverage-thinking-and-interleaved-thinking-capabilities) live; correlate [Verification rituals](https://claude.dev/blog/unhobbling-agent-harnesses/#verification-rituals) |
| U2 Completion check and in-run review | The post's dynamic-workflows clause is read as `api-only`, since its link names the Managed Agents feature. A review phase inside a workflow run is not the end-of-work completion check, and no file here cites one as such; whether the audit flags it is I8-a's independence rule, not this tag. Recheck trigger: a Claude Code docs page for workflows or `/goal` states use for a final completion check. [criteria.md I8](../../plugins/harness-config/skills/audit-instructions/reference/criteria.md#i8-model-era-re-audit) | When choosing an end-of-work check in Claude Code, fetch [/goal, how evaluation works](https://code.claude.com/docs/en/goal#how-evaluation-works) live; for a Managed Agents run, fetch [workflow runs, know when the work is done](https://platform.claude.com/docs/en/managed-agents/workflow-runs#know-when-the-work-is-done) live; correlate [Redundant review steps](https://claude.dev/blog/unhobbling-agent-harnesses/#redundant-review-steps) |
| U3 Keep-list | What a removal pass keeps: prescribed steps whose order or completeness matters, required approvals, hard limits kept as backstops, boundaries, security controls, and owner policy. There is no separate list: the register maps each item onto its existing classes, and the order-or-completeness case stays a fence on I8's base row. [register](../contracts/instruction-exception-register/README.md#non-exhaustive-and-tighten-only), [criteria.md I8](../../plugins/harness-config/skills/audit-instructions/reference/criteria.md#i8-model-era-re-audit) | When judging whether a prescribed step list earns its place, fetch [prompting best practices, be clear and direct](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/claude-prompting-best-practices#be-clear-and-direct) live; correlate [Overall guidance](https://claude.dev/blog/unhobbling-agent-harnesses/#overall-guidance) |
| U4 Delegation mandates | New row I8-h. Its first arm fires on every model, limited to a required handoff meant to improve the answer; its second fires on `fable-5-2` only, as a review item whose removal waits on testing. The post's wider scope on this topic is not adopted as an audit rule. In one place it is: on 2026-12-22 the owner approved letting the `/work-items:work` session watch and fix its own pull request instead of always handing both to new agents. [criteria.md I8](../../plugins/harness-config/skills/audit-instructions/reference/criteria.md#i8-model-era-re-audit) | When judging a standing delegation line, fetch [best practices, what you can stop doing](https://code.claude.com/docs/en/best-practices#what-you-can-stop-doing) and [Fable 5.2 guide, review prompts and harnesses designed for earlier models](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-2#review-instructions-written-for-earlier-models) live; correlate [Miscalibrated sub-agents](https://claude.dev/blog/unhobbling-agent-harnesses/#mis-calibrated-sub-agents) |
| U5 Boosters | I28 keeps the Claude Code docs' framing: emphasis words are an adherence matter (arm 1), and a new arm 3 flags thoroughness wording used in place of an effort level, at `info`, recommending the effort level and leaving the line as a nudge. The post's own framing of these words is not adopted; it stays behind the correlate link, `vendor-claimed (blog, 2026-12-13 fetch)`. [criteria.md I28](../../plugins/harness-config/skills/audit-instructions/reference/criteria.md#i28-over-aggressive-trigger-emphasis-and-blanket-tool-defaults) | When judging emphasis or thoroughness wording, fetch [best practices, what you can stop doing](https://code.claude.com/docs/en/best-practices#what-you-can-stop-doing) and [write a specific prompt](https://code.claude.com/docs/en/best-practices#write-a-specific-prompt) live; correlate [Boosters](https://claude.dev/blog/unhobbling-agent-harnesses/#boosters) |
| U6 Thinking default | The post's line on when thinking was off by default is API context. A file read by Claude Code sessions states Claude Code's own default from the harness pages, not from the post. | When stating Claude Code's thinking default, fetch [settings reference, `alwaysThinkingEnabled`](https://code.claude.com/docs/en/settings-reference#alwaysthinkingenabled), [costs, adjust extended thinking](https://code.claude.com/docs/en/costs#adjust-extended-thinking) and [model configuration, where you can't turn thinking off](https://code.claude.com/docs/en/model-config#where-you-cant-turn-thinking-off) live; for the API default, fetch the [Opus 5.5 migration guide](https://platform.claude.com/docs/en/models/opus-5-5/migration-guide) live; correlate [Undersized token budgets](https://claude.dev/blog/unhobbling-agent-harnesses/#undersized-token-budgets) |
| U7 Audit commands | No version floor is copied. Our routing to the vendor audits already reads scope, write posture and floor at the pointer: [bundled-claude-api.md](../../plugins/harness-config/skills/audit-instructions/reference/bundled-claude-api.md), [native-doctor.md](../../plugins/harness-config/skills/audit-instructions/reference/native-doctor.md) | When checking an audit command's scope or minimum version, fetch [memory, audit your instruction files](https://code.claude.com/docs/en/memory#audit-your-instruction-files) and [skills, work on Claude API projects](https://code.claude.com/docs/en/skills#work-on-claude-api-projects) live; correlate [Applying this guidance](https://claude.dev/blog/unhobbling-agent-harnesses/#applying-this-guidance) |
| U8 Benchmark figures | `vendor-claimed (blog, 2026-12-13 fetch)`: no figure from the post enters a file in this repository, and none becomes a threshold. A reader who needs an effect's size reads the post, beside its own hedge. | Pointer: when weighing an effect's size, read [Applying this guidance](https://claude.dev/blog/unhobbling-agent-harnesses/#applying-this-guidance) live; no docs page covers these measurements |
| U9 Tool breadth | Doctrine only, `vendor-claimed (blog, 2026-12-13 fetch)`: tool breadth is a topic for harness and agent authors to read at the post. No audit row cites it. | Pointer: when designing an agent's tools, read [Narrow tools](https://claude.dev/blog/unhobbling-agent-harnesses/#narrow-tools) live; no docs page covers tool breadth |
| U10 How work is divided among subagents | Doctrine only, `vendor-claimed (blog, 2026-12-13 fetch)`: how work is split among subagents, and whether their roles are fixed, is a topic for authors to read at the post. No audit row cites it. | Pointer: when designing subagent roles, read [Miscalibrated sub-agents](https://claude.dev/blog/unhobbling-agent-harnesses/#mis-calibrated-sub-agents) and [Overall guidance](https://claude.dev/blog/unhobbling-agent-harnesses/#overall-guidance) live; no docs page covers dividing work by context or fixed roles |
| U11 Framing | Doctrine only, `vendor-claimed (blog, 2026-12-13 fetch)`: the post's overall framing of harness structure, read at the post. No audit row cites it; the catalog's model-scoped rows carry the same idea per model from the docs. | Pointer: when explaining why a rule is removed, read [the post's introduction](https://claude.dev/blog/unhobbling-agent-harnesses/) live; no docs page covers the framing |
| U12 Problem-report channel for unattended runs | Adopted per harness, `vendor-claimed (blog, 2026-12-13 fetch)`: each unattended harness that the owner-approved rollout audited gives its run a way to report a task or environment problem (missing file, failing tool, bad credential), and the harness routes that report to the owner instead of treating it as a result. Adopted in [dotfiles#2305](https://github.com/melodic-software/dotfiles/pull/2305), [agent-prompts#19](https://github.com/melodic-software/agent-prompts/pull/19), [ci-workflows#1456](https://github.com/melodic-software/ci-workflows/pull/1456), [github-iac#1090](https://github.com/melodic-software/github-iac/pull/1090), and this repository's unattended CI lanes (`_upstream-apply-changelog-leg.yml`, `measure-skill-edit`) and loop lanes (`work-loop`, `babysit-loop`, `prompts/loops/*`, `docs/contracts/loop-lane/harness-problems.md`), aligned with `ci-workflows` `run-result.v1.json` `harnessProblems`. No audit row in this repository cites it; read it beside the post's hedge, which asks for evals before and after. | Pointer: when giving an unattended run a problem-report channel, read [Applying this guidance](https://claude.dev/blog/unhobbling-agent-harnesses/#applying-this-guidance) live; no docs page covers it |

## Recorded gaps

| Topic | Ours | Pointer |
|---|---|---|
| G1 Time signal | Prompt/workflow pacing built; platform-level mid-turn clock still absent. Unattended CI lanes (`_upstream-apply-changelog-leg.yml`, `_measure-skill-edit-propose.yml`), loop lanes (`work-loop`, `babysit-loop`, `prompts/loops/*`, `unattended-appended-prompt.md`), `go-faster-sweeper` (60-minute lock clock), and all 7 `plugins/*/workflows/*.js` workflows surface explicit `started_at`/`deadline_at`/budget and pacing guidance (`date -u` between stages). Native Claude Code CLI still does not inject elapsed time automatically into model context. Recheck trigger: a Claude Code docs page describes a built-in time signal injected into context. | When building a time signal, fetch [Opus 5.5 guide, time signals for multiagent harnesses](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-5#time-signals-for-multi-agent-harnesses) live; correlate [No sense of time](https://claude.dev/blog/unhobbling-agent-harnesses/#no-sense-of-time) |
| G2 Limits shown to the model | No audit row is added. Any file built from the post's line on showing real limits carries each guide line on budgets a harness shows the model as a pointer under its own model, plus the pointer saying API task budgets are not a Claude Code control. I23's existing arms stand. | When writing or auditing a budget a harness shows the model, fetch [Fable 5.2 guide, review prompts and harnesses designed for earlier models](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-2#review-instructions-written-for-earlier-models), [Fable 5 guide, rare cases of context-budget concern](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5#rare-cases-of-context-budget-concern), [Sonnet 5.5 guide, mid-turn user messages and task budgets](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5#mid-turn-user-messages-and-task-budgets) and [Opus 5.5 guide, time signals for multiagent harnesses](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-5#time-signals-for-multi-agent-harnesses) live; for where API task budgets apply, [task budgets, feature support](https://platform.claude.com/docs/en/build-with-claude/task-budgets#feature-support); for the Agent SDK's budget option, [TypeScript SDK, options](https://code.claude.com/docs/en/agent-sdk/typescript#options); correlate [Overall guidance](https://claude.dev/blog/unhobbling-agent-harnesses/#overall-guidance) |

## Not decided here

The digest's data questions, its open verifier findings and the relied-on links it proposed for
the docs queue are tracked in
[control-hub#53](https://github.com/melodic-software/control-hub/issues/53). No file here acts on
them until that issue records each outcome.

## Correlating later posts

A later claude.dev post on harness structure is correlated here: add it as a correlate note beside
the row it touches, and move a row's pointer only to a docs section, never to a post.
