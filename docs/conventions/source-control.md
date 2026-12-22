# Source Control Convention

How work on an open pull request in this repository is handled after the PR exists. The source-control
plugin's settings live in [`source-control.yaml`](source-control.yaml); this file holds prose rules that any
session working a PR reads, including a cloud session that does not load the plugin.

## Post-PR triage

These rules apply to every session that responds to CI results or review comments on a pull request
here: `/source-control:pull-request` `monitor`, `/source-control:babysit-prs`, and a cloud session
started with the built-in `/autofix-pr` command. The full procedure, with its per-finding
verification steps, is
[`plugins/source-control/reference/review-discipline.md`](../../plugins/source-control/reference/review-discipline.md).

- **Doubt bot findings until the code confirms them.** A review bot's comment is a claim about the
  code. Read the referenced lines on the PR head and check the claim before changing anything. A
  finding the code does not bear out gets a reply with the evidence, not a fix.
- **Change only what a confirmed finding needs.** Do not rework code a finding did not touch, restyle
  passing code, or reopen a decision a person already settled on the thread. Each extra push restarts
  CI and the review bots and can raise new findings about the extra change.
- **Hand unclear cases to a person.** When the evidence does not settle a finding, or the fix would
  change scope, a public interface, or a security property, say so on the thread, leave it
  unresolved, and report it. Do not guess.
- **A failing check gets one rerun per head, except in an `/autofix-pr` session, which reruns
  none.** If it fails again on the same commit, treat the failure as real: fix it or report it.
- **`/autofix-pr` sessions do not merge.** They fix and push only: never merge, arm auto-merge, or
  add the PR to a merge queue. Merging is decided outside that session, under the merge rules in
  [`docs/conventions/pr-pipeline/README.md`](pr-pipeline/README.md).

## Review-bot triage rubric

| Pattern | Reviewer | Disposition | Confidence |
|---|---|---|---|
| `[error]` | any | fix | medium |
| `[warning]` | any | fix | medium |
| `round-2+ [info] on passing head` | any | dismiss | low |

Severity triage policy for automated review comments (`automation-review-pull-request:v1`, Codex,
and similar bot reviews), aligned with [`pr-pipeline.yaml`](pr-pipeline.yaml) (`loop.review-rounds: 3`,
`loop.findings-after-first-review: blocking-only`) and incremental review:

- **`[error]` / `CRITICAL` / `P0` / `P1` / security:** always `VALID (fix now)` after D3 verification
  (or `INCORRECT` with verified counter-evidence). Never dismissed by a rubric row.
- **`[warning]` (non-security):** fix in the single batched round per head (`D6`). If the finding is
  PR-body-only (for example, a missing changed file mention), edit the PR body in place without pushing
  a new commit.
- **`[info]` / `SUGGESTION` / `Nit`:** fix valid round-1 cosmetic nits cleanly in the round-1 batch so
  code stays tidy. On round 2+ when `outcome=pass` (`code=pass`, `security=pass`) and CI is green,
  converge cleanly rather than pushing standalone cosmetic-only commits: fold valid `[info]` items into
  a push only when a `[warning]`/`[error]`/CI failure already requires one; otherwise classify as
  `INTENTIONAL` citing this rubric (or record substantive pre-existing advisories under `## Follow-ups`
  per [`pr-ready-and-follow-ups.md`](pr-ready-and-follow-ups.md)).

## PR-body changed-files list

Every pull request body must list all changed files (paths) in the PR diff so automated review does
not flag omitted files as `[warning]`. This overrides the generic omit-file-list default in
`create-body-and-gate.md`.

## Corpus-trigger bundling

Keep whole-corpus CI triggers (`.github/workflows/pr-require-checks.yml`,
`.github/actions/pr-require-checks/*/action.yml`, `.github/capabilities/pr-checks/*`, and
Python/Node dependency pins in `scripts/plan-test-lanes.sh`) in minimal standalone PRs rather than
bundling them with multi-file refactors, so review rounds do not repeatedly pay full-corpus CI.
Check before opening a PR with `bash scripts/plan-test-lanes.sh --base origin/main` or
`prep-warnings.sh --base origin/main`.

## Low-token PR watching

Watch open PRs with `scripts/watch-pr.sh <pr>` (wrapping `monitor-poll.sh --until-settled`) or
`/source-control:pull-request monitor`. Do not run unredirected `gh run watch` (ANSI redraw bloat)
or `gh pr checks --watch`. On `EVENTS-LIMIT` / `HTTP 422`, prune terminal (merged/closed)
subscriptions via `plugins/source-control/skills/pull-request/scripts/terminal-pr-subscriptions.sh`.

## Pre-PR local parity checklist

Before pushing or opening a PR:

1. Run `bash scripts/pre-pr-check.sh` and `bash scripts/check-affected.sh --no-fetch` (plus touched
   unit test suites).
2. Run `bash scripts/plan-test-lanes.sh --base origin/main` (or `prep-warnings.sh --base origin/main`)
   before bundling whole-corpus triggers with unrelated changes.
3. Verify the PR body contract (`scripts/check-pr-contract-local.sh` when present, or
   `plugins/source-control/skills/pull-request/scripts/check-body-sections.sh --contract`): linkage
   line, required sections (`Summary`, `Fix`, `Verification`, `Related`), `Basis:`, and full
   changed-files list.
4. Add `.changes/<plugin>/<name>.md` fragments for every touched fragment-mode plugin and verify
   `bash scripts/check-changelog-fragments.sh --check-required origin/main`.
5. Never place linter configs (`biome.json`, `biome.jsonc`, etc.) inside `.work/`.
