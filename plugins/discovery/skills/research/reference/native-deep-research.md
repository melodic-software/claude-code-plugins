# The bundled `deep-research` workflow: verification record

Detail behind the `## Boundary` section in [SKILL.md](../SKILL.md). Each row records the
claim, the basis it rests on, the date a probe was run, left empty for a pointer row,
and the event that makes it worth checking again. Nothing here asserts the workflow is present in any session.

| Claim | Basis | As of | Recheck when |
|---|---|---|---|
| `deep-research` is a bundled workflow, not a skill. The probe read its registered description as "Deep research harness: fan-out web searches, fetch sources, adversarially verify claims, synthesize a cited report", with phases Scope, Search, Fetch, Verify, Synthesize | Probe: the `/harness-ops:inventory` extraction of the installed 2.1.333 binary, 2026-12-01 (`bundled_workflows` lane) | 2026-12-01 | A release renames or removes the workflow, or changes its phases |
| Its registration lets both the person and the model start it; the model starts it only through the Workflow tool under that tool's opt-in rules. The 2.1.284 registration had disabled model invocation | Probe: the same extraction (`model_invocable: true`, `user_invocable: true`). Pointer: when deciding whether this run may launch it, read the Workflow tool's opt-in rules in this session and [workflows: ask for a workflow in your prompt](https://code.claude.com/docs/en/workflows#ask-for-a-workflow-in-your-prompt) | 2026-12-01 | A release disables its model invocation again, or that section changes what counts as opt-in |
| What it does and which tool it requires are read from the docs, not from this file, before the offer names it | Pointer: when describing the workflow or its requirement to the person, fetch [workflows: bundled workflows](https://code.claude.com/docs/en/workflows#bundled-workflows) live |  | That section changes the workflow's description or its requirement |
| Before invoking, an underspecified question gets 2-3 clarifying questions, and the refined question is passed as arguments | The workflow's `when_to_use` text in the same extraction | 2026-09-29 | A release changes the workflow's `when_to_use` |
| It researches one question per run; nothing in its description splits a multi-topic ask, applies source tiers, or writes a coverage ledger | The rows above | 2026-09-29 | A release gives the workflow multi-topic splitting or a source-tier contract |

## Why the verdict is complementary

Both produce a cited report from fanned-out web research. The workflow is the vendor's harness for
one question, with adversarial claim voting. This skill splits a multi-topic ask into one
researcher per topic, holds each to the `/discovery:research` discipline (source tiers, recency
gate, falsification, coverage ledger), and grades each run with a fresh verifier into a
`RESEARCH.md` a later stage can read. So the deep tier hands the workflow one question whose reader
is the person, and keeps every ask whose artifact feeds a later stage.

## Presence

Bundled surfaces vary by settings, plan, platform, and host (whether `disableBundledSkills` also
hides bundled workflows is not established), and this workflow has its own tool requirement (the
third row). Where the gate is not met, the report names the command for the person to try; a run
the caller passes `--unattended` records that line in its output. Recheck when a release or docs change adds,
removes, or renames a gating axis.
