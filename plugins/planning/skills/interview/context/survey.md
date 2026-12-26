# Survey and settings (Step 1)

Read at Step 1 before routing or asking any question (SKILL.md "Step 1. Survey before you ask").
`<plugin-root>` is the placeholder SKILL.md "Spoke paths" defines.

## Step 1. Survey before you ask

1. Read the rows of both `## Pre-computed context` indexes whose `Applies when` matches the task, naming each file read (`exit 3`, `4` or `5`: index absent; say so). No output there: run `bash "<plugin-root>/scripts/org-standards.sh" index` and `... guidance` separately and Read each printed path.
2. **Entry gate.** A change whose diff is quick to review and cheap to retry skips the interview: say so in one line and recommend building it and aligning on the diff, citing the matching index rows. Asked for anyway (a request for a round counts), the interview runs in full: every step, read and lane rule below. Behavior change alone does not force it. An effort plainly over its budget first gets the scope cut ([`composition.md`](composition.md) "Scope cut before wayfind").
   Invoking or naming this skill alone is not asking for an interview anyway; only an explicit request to interview or run a round overrides the quick-change skip.
3. Read `CLAUDE.md` / `AGENTS.md` if not in context, Glob/Grep the keywords, scan `git log --oneline -20`, list the relevant project rules, and check `<memory_dir>/<topic-slug>/` for prior PLAN.md, PRD, design, exploration or research artifacts. Each `## Probe topics` entry of `<home>/planning.md` ([`config.md`](../../../reference/config.md) "Probe topics") the task touches gets a question unless the survey answers it. Output one paragraph: "Here is what I see in the repo."
4. **Classify the domain**: *engineering* (a build or behavior change, or a technical subject yielding a build artifact) or *general* (no build surface). The task decides, never the working directory alone; an undecidable task in a code repo leans engineering. Honor a user override.
5. **Engineering:** read [`loop.md`](loop.md) "Engineering defaults" now. A prior PLAN.md Brief: ask **resume**, **revise** or **start fresh**. On resume, follow its "Resume" line. **General:** read [`session-config.md`](session-config.md) now.

## Settings resolution

Resolve `question_pacing`, `questions_per_round`, `citation_links`, `question_detail`, and `ask_when` after the survey per [`config.md`](../../../reference/config.md) "Convention-home keys" (starting from the user layers and defaults in SKILL.md "Variables"). Print one line per value off its default, with its layer (`Pacing: single (user)`). Pacing `auto` settles to `single` for a broad topic with little settled upstream, else `round`, said in one line with how to switch. A round holds at most `questions_per_round` questions (the shared lane at most `8`). A session request ("one at a time", "show me the full detail") overrides a value. Put these values in place of their tokens in every spoke.

## Ledger setup

Before the first round goes out, or the first register row is written, claim the topic's ledger (one per topic under `<memory_dir>`, default `.work/`, never Claude's auto-memory folder; look for an earlier one only there) using the `round.sh init` command in SKILL.md "Emit checklist". A non-zero exit: [`loop.md`](loop.md) "Ledger claim". Add other sections at their first entry, shaped as [`templates/checklist.md`](../templates/checklist.md) lists; tick each step as it completes; a re-interview appends `## Resolved (<round>, <date>)`. A run that asks nothing writes no ledger; the acceptance-criteria coverage prompt alone is not asking.
