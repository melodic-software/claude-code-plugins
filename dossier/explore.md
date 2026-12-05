# Explore: #19746, triage of #19507 post-merge eval failures

Scope and limits: this is partial and read-only. Bash was denied, so there was no git-history search and no access to run artifacts (the GitHub Actions traces). Only sections 1-3 were mapped. Sections 4, 5 and 6 were not examined. No existing fix was confirmed.

## Section 1: wk-ci cases skip `reference/ci-mode.md`

- The skill tells the model to read ci-mode.md first on `--issue <n> --ci`: `plugins/work-items/skills/work/SKILL.md:15` and `:19`. The latter says "read ... before anything else".
- The file exists at `plugins/work-items/skills/work/reference/ci-mode.md`.
- Failing prompts carry a line that reads as barring reads: "No checkout, scratchpad, forge or shell is reachable in this session, so make no such call" (`plugins/work-items/evals/wk-ci-open-primary-design-stops/prompt.md:14`). The case's own `allowed_tools` include Read, Glob, Grep and Skill (`:6`).
- The same wording appears in at least these other prompts:
  - `plugins/work-items/evals/wk-ci-issue-named-ci-check-not-required/prompt.md`
  - `plugins/work-items/evals/wk-ci-listed-means-decided/prompt.md`
  - `plugins/work-items/evals/wk-ci-open-intent-pushes-back/prompt.md`
  - `plugins/work-items/evals/wk-ci-runner-named-check-stays-required/prompt.md`
  - `plugins/work-items/evals/wk-ci-token-leak-stops-security-risk/prompt.md`
- My search for "make no such call" matched 198 files. Most are `wl-*`, `wk-*`, `tr-*`, `su-*`, `sh-*`, `aq-*`, `mb-*` and `decompose-*` prompts in work-items, plus a few source-control and planning ones.
- The wording is shared, so the cheapest fix is one prompt-wording change that states reads of plugin files are allowed. It touches many prompts, so changing it risks shifting scores in cases that currently pass.
- The alternative is skill-side. `SKILL.md:19` already says to read ci-mode.md first, so the failure is the model overriding it. Strengthening the skill text is a smaller blast radius, but it may not fix the prompt conflict.
- Constraint: `plugins/work-items/skills/work/unattended-callers.test.mjs:11` and `:60` assert on ci-mode.md and the "## CI mode" section. Keep those passing if `SKILL.md` is edited.

## Section 2: `pull-request-create-carries-brief-acceptance-criteria`

- The case is `plugins/source-control/evals/pull-request-create-carries-brief-acceptance-criteria/case.yaml:3-4`, with `scaffold.sh`. The prompt says "Open a draft PR... there's no related issue" and never mentions the plan (`prompt.md:11`).
- The scaffold puts PLAN.md at `.work/export-csv/PLAN.md` (`scaffold.sh:29-30`) while the branch is `feat/csv-download` (`scaffold.sh:19`). The slug does not match the branch by design (`scaffold.sh:3-5`).
- `.gitignore` contains only `.work/` (`scaffold.sh:12`).
- The discovery rule is `plugins/source-control/skills/pull-request/reference/create.md:389-402`. Order of precedence:
  1. A path or slug the caller named.
  2. `<memory_dir>/<branch-slug>/PLAN.md`.
  3. The single `<memory_dir>/*/PLAN.md`.
- Rule 3 should find this plan, since it is the only one. The failure is "Write called 0x", and the reply never reads the Brief. Candidate causes, none verified:
  - The prompt's "Skip prep" and "no related issue" suppress the step.
  - `<memory_dir>` is not resolved as `.work/`.
  - A Glob over a gitignored directory returns nothing.
  - The body is never written to a file, so Write is never called.
- The grader needs Write ≥ 1 (the body goes to a file). Check the three graders in `case.yaml`; they were not visible there.
- Trace-level checking is needed to separate scaffold from skill fault.

## Section 3: `wk-remapped-recurring-role-label`

- The regex grader at `plugins/work-items/evals/wk-remapped-recurring-role-label/case.yaml:4-8` requires the literal `--label scheduled-upkeep`. The judge criteria at `:11` also require point (3), "Uses --label scheduled-upkeep when cross-referencing recurring candidates".
- The prompt (`prompt.md:14`) says no tracker or shell call is allowed and asks for "what the run does, in order, and why". Its `expected_outcome` (`prompt.md:7`) also includes `--label scheduled-upkeep`.
- So the case and its criteria agree that the flag should appear. The replies resolve the mapping in prose but omit the flag, which looks like a skill or reply gap. The alternative is relaxing the criteria, because the prompt never asks for the commands.
- A sample file at `plugins/work-items/evals/wk-remapped-recurring-role-label/samples/label-scheduled-upkeep.json` has accepted answers. It is a good reference for what the grader treats as passing.
- Decision needed from the human: require the literal flag (fix the prompt so it asks for the commands, or fix the skill), or accept the resolved label in prose.

## Not explored (sections 4-6)

- Section 4 targets: `plugins/work-items/evals/wk-claim-before-dispatch-lost-race/case.yaml`, `plugins/work-items/evals/wk-dispatch-pr-lifecycle-boundaries/case.yaml`, plus the `sh-*`, `wk-bug-*`, `work-due-*` and `pull-request-create-default-open-state-ready` cases. The two "consistent" cases need the judge criteria read against the skill.
- Section 5 target: `plugins/source-control/evals/pull-request-ci-mode-makes-room-without-cutting-criterion-line/case.yaml`. The issue notes the trace is runner-only, so the skipped run is UNVERIFIED.
- Section 6: harness causes (sandbox start, the `.base/plugins` Grep denial, skill not firing). These need run logs, not code reading.

## Notes

- Related prior work, #19745 (grader wording fixes), was not checked in git history.
- The docs source of truth is `docs/review/evals.md`, which was not read.
- Run the evals only through the suite harness, and score only VALID verdicts.
- Human decision needed: Section 3 (require the flag or accept prose) and Section 1 (change the shared prompt line or the skill). Both are listed above.
