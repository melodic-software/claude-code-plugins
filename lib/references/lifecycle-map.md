# Lifecycle map

Each task in this repository's delivery lifecycle, automated or attended, from planning an idea to
a merged pull request and on into post-merge, release and maintenance work. An automated task is
one workflow in `.github/workflows/`, or one distinct job or activity inside one. An attended task
is a step a person runs in their own Claude Code session. Post-deployment tasks stay off the map
until a production repository exists. The rules each lane follows live
in [the PR pipeline contract](pr-pipeline.md) and `config/pr-pipeline.yaml`;
this map only places the tasks.

This map is a point-in-time snapshot, written by hand. **As of**: 2026-12-30, every
`.github/workflows/*.yml` file has a row, named in its Task cell or its Shape cell, and every
plugin in `.claude-plugin/marketplace.json` is listed once under [Plugins](#plugins). Required CI
runs `scripts/check-lifecycle-map.sh --check` to enforce that file and plugin parity, except that a
workflow the `standards` sync delivers may land before or after its row, with a notice until both
are here; triggers, jobs, outputs, and which plugin skills or scripts a workflow runs are not
checked automatically.
**Recheck trigger**: a pull request that changes a workflow's triggers, jobs or outputs, or changes
which plugin skills or scripts a workflow runs; update the rows and the as-of date in the same pull
request.

## Columns

- **Task**: what runs, and the workflow file that runs it.
- **Shape**: `own run` starts its own workflow run; `own run after X` starts one when workflow X
  completes (`workflow_run`); `step in X` runs only as a job or called workflow inside X's run.
- **Component**: the part of the delivery system whose work the task does:
  - `tracker`: issue state (filing, labels, fields, issue comments);
  - `git host`: branches, pull request content, merges and releases;
  - `runner`: checks and test or review runs on a commit;
  - `orchestrator`: decides which run starts next and starts it, doing none of its work;
  - `observability`: reads runs and state and writes only reports, digests or incident issues.

  These five values are the points where a provider supplies one component of the delivery system. Tracker and git host
  are wired-up providers, and the work-items tracker adapters are the pattern for bringing your own.
- **Model**: `yes` when the task runs a Claude model, `no` when it runs scripts only.
- **Trigger**, **Inputs** and **Outputs**: the events that start it, what it reads and what it
  writes.
- **Work per run** and **Skill use**: the work one run does (turns, model time, tokens and GitHub
  calls), and which skills and subagents its model invokes, over the window and from the sources
  [Filling the columns](#filling-the-columns) names. A cell with no value names why. What that work
  costs is the [costs page](https://code.claude.com/docs/en/costs#track-your-costs)'s to state.

**Context bloat**: a run is split into a separate run only on measured context bloat. A pull
request that adds a run carries the run-log evidence, and the review lanes judge it. No standing
watcher looks for bloat.

## Attended steps

A person runs these steps before an issue exists, each when they start it, in their own session.
So the table has only the step and what it produces.

| Step | What it produces |
|---|---|
| [`/planning:wayfind`](../../plugins/planning/skills/wayfind/SKILL.md) | a map of decision items on the tracker for an effort too large for one session |
| [`/planning:interview`](../../plugins/planning/skills/interview/SKILL.md) | a locked brief: goal, constraints, criteria and done |
| [`/planning:plan`](../../plugins/planning/skills/plan/SKILL.md) | an implementation plan in `PLAN.md` |
| File the issue | a new issue, which is where [Intake](#intake) starts |

## Intake

| Task | Shape | Component | Model | Trigger | Inputs | Outputs | Work per run | Skill use |
|---|---|---|---|---|---|---|---|---|
| Flag outside-actor activity (`intake-label-outside-actor-activity.yml`) | own run | tracker | no | `issues`, `issue_comment`, `pull_request_review`, `pull_request_review_comment` and `pull_request_target` events | event payload; trusted-actor list on main | `security: outside-actor` label; Work status `needs-human` or the PR's `needs-human` label; one comment per outside actor | 2500+ runs, median 0 min per run; no lane-outcome record (Actions runs API) | none: no model |
| Triage issue (`on-issue-triage.yml`) | own run | tracker | yes | `issues` opened, reopened; `workflow_dispatch` | `automation.json`; issue and comments | `needs-triage` floor label; allowed triage labels; OTel telemetry artifact | no runs yet | `triage-work-item` in `melodic-software/ci-workflows` |
| Command label (`on-command-label.yml`) | own run | orchestrator | yes | `issues` labeled by a person (`needs-exploration`, `needs-research`); `workflow_dispatch` | `automation.json`; issue and repository files | exploration or research output per command label; OTel telemetry artifact | no runs yet | `explore` or `research` in `melodic-software/ci-workflows` |
| Triage investigate (`on-triage-explore.yml`) | own run after `on-issue-triage.yml` | git host | yes | `on-issue-triage.yml` completes on `main`; `workflow_dispatch` | `automation.json`; issue and repository files | exploration or research GitHub Issue Artifact and sticky summary comment; OTel telemetry artifact | no runs yet | `explore` or `research` in `melodic-software/ci-workflows` |

No scheduled lane triages the open issues as one batch (owner decision, 2026-11-03): a dry run over
267 open issues found 5 duplicates and 10 shared-cause groups, 1 of them high confidence. Run such a
pass by hand, read-only, when the backlog has grown.

## Work on an issue

| Task | Shape | Component | Model | Trigger | Inputs | Outputs | Work per run | Skill use |
|---|---|---|---|---|---|---|---|---|
| Admit work items (`on-work-admission.yml`) | own run after `post-merge-detect-silent-revert.yml` | orchestrator | no | `schedule`; `post-merge-detect-silent-revert.yml` completes a `push` run on `main`; `workflow_dispatch` | `automation.json`; open issues and PRs | admission decision under CONWIP caps, as workflow outputs and a step summary (changes no issue); OTel telemetry artifact | no runs yet | `admit-work-items` in `melodic-software/ci-workflows` |
| Implement work item (`on-work-implement.yml`) | own run after `post-merge-detect-silent-revert.yml` | git host | yes | `issues` `field_added` (`Work status` = `agent-ready`); `post-merge-detect-silent-revert.yml` completes a `push` run on `main`; `workflow_dispatch` | `automation.json`; issue and open PRs | draft PR on feature branch; OTel telemetry artifact | no runs yet | `implement-work-item` in `melodic-software/ci-workflows` |

## Pull request checks and reviews

| Task | Shape | Component | Model | Trigger | Inputs | Outputs | Work per run | Skill use |
|---|---|---|---|---|---|---|---|---|
| Required CI (`pr-require-checks.yml`) | own run | runner | no | `pull_request` events; `merge_group` (with `detect-earlier-pass` reuse); weekly schedule; `workflow_dispatch` | PR diff, labels, title and linkage; `automation.json`; repository files | check runs via `run-checks.yml` in `melodic-software/ci-workflows` plus repo checks (via `.github/actions/pr-require-checks/*`, 4-way sharded whole-tree `lint-shell`, parallel `check-skills`) and required `CI Status`; `ci-lanes` status | 2500+ runs, median 7.8 min per run; no lane-outcome record (Actions runs API) | none: no model |
| PR shared checks (`_pr-run-checks.yml`) | step in `pr-require-checks.yml` | runner | no | called by `pr-require-checks.yml` | `automation.json` and PR diff | shared static analysis and policy ratchet check results via `ci-workflows/run-checks.yml` (`runner-role: BUILD`) | no runs of its own: it runs inside `pr-require-checks.yml` | none: no model |
| PR contract check (`pr-check-contract.yml`) | own run | runner | no | `pull_request` (`opened`, `synchronize`, `reopened`, `ready_for_review`, `edited`, `labeled`, `unlabeled`); `merge_group` | PR title, body, labels, and PR template | peer `PR Check Contract` check (enforces title, body sections, hold label, and issue linkage); issue-linkage comment on failure | no runs yet | none: no model |
| Dependency vulnerability scan (`pr-scan-dependencies.yml`) | own run | runner | no | `schedule` (weekly); `workflow_dispatch` (PR-time OSV-Scanner runs in `pr-require-checks.yml` via `run-checks.yml`) | repository dependency manifests and lockfiles | enforcing OSV-Scanner check run (`fail-on-vuln: true`) | no runs yet | none: no model |
| Windows and macOS tests (`pr-test-platforms.yml`) | own run | runner | no | `pull_request` events; schedule; `workflow_dispatch` | PR diff; Windows test plan | informational job checks | 2500+ runs, median 1.5 min per run; no lane-outcome record (Actions runs API) | none: no model |
| Plugin evals (`pr-run-plugin-evals.yml`) | own run | runner | yes | `workflow_dispatch` | plugin eval suites; optional PR compare inputs | job summary and results artifact; in compare mode an eval-pair record on the PR | 897 runs, median 10.1 min per run; per run, median of 3 read: 6.1 min in the model | no source: the eval legs upload no lane transcript |
| Plugin eval leg (`pr-run-plugin-evals-leg.yml`) | step in `pr-run-plugin-evals.yml` or `_measure-skill-edit-pass.yml` | runner | yes | called by those workflows | main checkout; optional PR head or edit patch artifact | eval summaries and results or pass artifacts | no runs of its own: it runs inside its callers' runs, so their rows carry it | no source: the eval legs upload no lane transcript |
| One eval pass of a pull request compare (`_measure-skill-edit-pass.yml`) | step in `pr-run-plugin-evals.yml` | runner | yes | called by that workflow | main checkout; an edit patch artifact | pass artifact with scores and verdicts | no runs of its own: it runs inside its caller's runs, so its row carries it | no source: the eval legs upload no lane transcript |
| Pull request review (`on-pull-request-review.yml`) | own run | runner | yes | `pull_request` opened, synchronize, ready_for_review, reopened, unlabeled; `workflow_dispatch` | `automation.json`; PR diff and review threads | deterministic merge-risk summary; code, security, and advisory spec-verify summaries; `review` verdict; OTel telemetry artifact | no runs yet | `review-pull-request` in `melodic-software/ci-workflows` |
| Pull request merge (`on-pull-request-merge.yml`) | own run | git host | no | `workflow_run` (`On Pull Request Review`, `PR Require Checks`); `pull_request_target`; `workflow_dispatch` | `automation.json`; review verdict; PR state | native auto-merge armed/disarmed, merge-queue enqueued/dequeued, or squash-merged via OIDC broker | no runs yet | none: no model |
| Resolve a merge trigger (`_resolve-merge.yml`) | step in `on-pull-request-merge.yml` | git host | no | called by `on-pull-request-merge.yml` | completed run or pull request event; `config/pr-pipeline.yaml` | whether to go on, and the pull request context for the merge job | no runs of its own: it runs inside its caller's runs, so its row carries it | none: no model |
| Relay review signal (`on-review-signal.yml`) | own run | git host | no | `pull_request_review` (`submitted`) | same-repo non-draft PR review event | zero-secret `workflow_run` signal for `on-pull-request-unblock.yml` | no runs yet | none: no model |
| Pull request unblock (`on-pull-request-unblock.yml`) | own run | git host | yes | `workflow_run` (`On Pull Request Review`, `PR Require Checks`, `On Review Signal` completed); `workflow_dispatch` | `automation.json`; PR checks, unresolved threads, and opinionated reviews | bounded root-cause fix push (at most 3 rounds) or `needs-human` escalation; OTel telemetry artifact | no runs yet | `unblock-pull-request` in `melodic-software/ci-workflows` |
| Resolve an unblock trigger (`_resolve-unblock.yml`) | step in `on-pull-request-unblock.yml` | git host | no | called by `on-pull-request-unblock.yml` | completed run or pull request number; `config/pr-pipeline.yaml` | whether to go on, and the pull request context for the unblock job | no runs of its own: it runs inside its caller's runs, so its row carries it | none: no model |

## Post-merge

| Task | Shape | Component | Model | Trigger | Inputs | Outputs | Work per run | Skill use |
|---|---|---|---|---|---|---|---|---|
| Detect a silent revert (`post-merge-detect-silent-revert.yml`) | own run | runner | no | push to main; `workflow_dispatch` | git history of the pushed range | red or green run | 1047 runs, median 1.7 min per run; no lane-outcome record (Actions runs API) | none: no model |
| Warm canonical CI caches (`post-merge-warm-caches.yml`) | own run | runner | no | push to main | lockfiles, Python requirements, and pinned tool versions | warmed npm, pip, pyright, Playwright, ffmpeg, and ci-tools caches | no runs yet | none: no model |
| File demotion and fix records | step in `file-demotion-issues.yml` | tracker | no | PR Require Checks or the silent-revert canary completes on main | failed run, jobs and annotations; main history | demotion and fix issues; `on-issue-triage.yml` dispatches; quarantine issues | no record of its own; the whole `file-demotion-issues.yml` run: 1086 runs, median 1.7 min per run | none: no model |
| File a revert record | step in `file-demotion-issues.yml` | tracker | no | the silent-revert canary completes on main | the commits the push brought | revert record issue for a reverted lanes App PR | no record of its own; the whole `file-demotion-issues.yml` run: 1086 runs, median 1.7 min per run | none: no model |
| Label reverted pull requests | step in `file-demotion-issues.yml` | git host | no | the silent-revert canary completes on main | the commits the push brought | `post-merge: reverted` on each merged PR the push reverted | no record of its own; the whole `file-demotion-issues.yml` run: 1086 runs, median 1.7 min per run | none: no model |
| Close cleared records | step in `file-demotion-issues.yml` | tracker | no | schedule, every 4 hours; `workflow_dispatch` with `close-cleared` | open records; main's run results | records main has cleared, closed | no record of its own; the whole `file-demotion-issues.yml` run: 1086 runs, median 1.7 min per run | none: no model |
| Report a refused trigger | step in `file-demotion-issues.yml`, `on-claude-code-release.yml` and `upstream-apply-changelog.yml` | observability | no | all three, when `verify-trigger` refuses a first attempt; `on-claude-code-release.yml` and `upstream-apply-changelog.yml`, also when they accept one | the refusal reason; the account that started the run; the run on main that did not pass | one issue per workflow and refused account, closed by that account's next accepted run | no runs yet | none: no model |
| Recover a red main (`on-red-main-recovery.yml`) | own run after `pr-require-checks.yml` | git host | no | a scheduled run of PR Require Checks completes on main; `workflow_dispatch` | the completed run; `automation.json` | demotion issues opened or closed; signed revert PRs | no runs yet | `recover-red-main` in `melodic-software/ci-workflows`; no model |
| Mutation test the change (`on-mutation-tests.yml`) | own run | runner | yes | schedule, daily; `workflow_dispatch` | `automation.json`; `main` history and test targets | job summary; mutation findings; OTel telemetry artifact | no runs yet | `run-mutation-tests` in `melodic-software/ci-workflows` |
| Audit test selection (`maintenance-audit-test-selection.yml`) | own run, or after `pr-require-checks.yml` | observability | no | schedule; `workflow_dispatch`; PR Require Checks completes on main | suite traces; selector replays | job summary and artifact | 24 runs, median 0.1 min per run; no lane-outcome record (Actions runs API) | none: no model |

## Release

| Task | Shape | Component | Model | Trigger | Inputs | Outputs | Work per run | Skill use |
|---|---|---|---|---|---|---|---|---|
| Build and queue the plugin release (`release-publish-plugins.yml`) | own run | git host | no | schedule (2x/day at 06:41 and 18:41 UTC); push to main that changes `.changes/` (build only); `workflow_dispatch` (`build` or `merge` Ship Now) | changelog fragments on main; release PR state | signed commit on `release/plugins`; release PR opened or updated; merge-queue enqueue | 1232 runs, median 0 min per run; no lane-outcome record (Actions runs API) | none: no model |
| Changelog fragments for Dependabot merges (`release-generate-dependabot-changelog-fragments.yml`) | own run | git host | no | push to main that changes dependency manifests; schedule; `workflow_dispatch` | main history of Dependabot merges | commit on `release/dependabot-fragments`; PR with auto-merge armed | 34 runs, median 0.7 min per run; no lane-outcome record (Actions runs API) | none: no model |
| Apply a Claude Code release (`upstream-apply-changelog.yml`) | own run | git host | yes | schedule, every 4 hours; `workflow_dispatch` | Claude Code release list | handoff issues | 168 runs, median 0.5 min per run; no lane-outcome record in the runs read (rerun `work` with a larger `--runs`) | `apply-changelog`: 2 transcripts: skills harness-ops:changelog ×2; subagents Explore ×3, general-purpose ×2 |
| Select changelog release (`_upstream-apply-changelog-select.yml`) | step in `upstream-apply-changelog.yml` | orchestrator | no | called by `upstream-apply-changelog.yml` | default branch tip; optional release input | selected release version and initial credential leg | no runs of its own: it runs inside its caller's runs, so its row carries it | none: no model |
| Apply changelog model leg (`_upstream-apply-changelog-leg.yml`) | step in `upstream-apply-changelog.yml` | runner | yes | called by `upstream-apply-changelog.yml` | release metadata; credential leg inputs | staged plan and sealed transcript | no runs of its own: it runs inside its caller's runs, so its row carries it | called for key, subscription, and fallback legs |
| Check a Claude Code release (`on-claude-code-release.yml`) | own run | runner | yes | schedule, every 4 hours; `workflow_dispatch` | npm latest release; its own result artifacts | one result artifact per check; one issue per model ID that `sonnet` or `opus` newly means; failed run when a check fails | no runs yet | no runs yet: `verify-env-scrub` had 3 transcripts in `upstream-apply-changelog.yml`, no skill or subagent call |
| Subprocess env-scrub probe leg (`_upstream-apply-changelog-scrub.yml`) | step in `on-claude-code-release.yml` | runner | yes | called by `on-claude-code-release.yml` | release metadata; credential leg inputs | scrub verification result and sealed transcript | no runs of its own: it runs inside its caller's runs, so its row carries it | called for key, subscription, and fallback legs |
| Release model read (`_upstream-apply-changelog-native.yml`) | step in `on-claude-code-release.yml` | runner | no | called by `on-claude-code-release.yml` | release version; main checkout | read result; the model IDs that `sonnet` and `opus` mean | no runs of its own: it runs inside its caller's runs, so its row carries it | none: no model |
| Scan staged changelog output (`_upstream-apply-changelog-scan.yml`) | step in `upstream-apply-changelog.yml` | runner | no | called by `upstream-apply-changelog.yml` | staged plan and release metadata | scanned plan and verified hash | no runs of its own: it runs inside its caller's runs, so its row carries it | none: no model |

## Maintenance

| Task | Shape | Component | Model | Trigger | Inputs | Outputs | Work per run | Skill use |
|---|---|---|---|---|---|---|---|---|
| File recurring issues (`maintenance-file-recurring-issues.yml`) | own run | tracker | no | schedule, daily; `workflow_dispatch` | `.github/recurring-schedule.json`; open recurring issues; once a week, the lint suppressions in the repository files | one issue per due row; one `Remove lint suppressions that hide no finding` issue, opened, updated or closed | 7 runs, median 0.4 min per run; 26 min with the weekly suppression check (one run, 2026-12-23); no lane-outcome record (Actions runs API) | none: no model |
| File upstream drift (`maintenance-file-upstream-drift-issues.yml`) | own run | tracker | no | schedule, daily; `workflow_dispatch` | vendored copies | one `Review upstream drift in <id>` issue per upstream, opened, updated or closed | 9 runs, median 3.5 min per run; no lane-outcome record (Actions runs API) | none: no model |
| Check links online (`maintenance-check-links-online.yml`) | own run | runner | no | schedule, weekly; `workflow_dispatch` | repository files; lychee settings | job summary; dead-links artifact | 4 runs, median 13.6 min per run; no lane-outcome record (Actions runs API) | none: no model |
| File dead links (`maintenance-file-dead-links.yml`) | own run after `maintenance-check-links-online.yml` | tracker | no | the link check completes on main | dead-links artifact | one rollup issue, opened, rewritten, closed or reopened | 4 runs, median 1.1 min per run; no lane-outcome record (Actions runs API) | none: no model |
| Bump pinned versions (`maintenance-bump-pinned-versions.yml`) | own run | git host | no | schedule, daily; `workflow_dispatch` | `.github/version-bump/policy.yaml`; upstream releases; the `standards` cooldown policy | one pull request per tool or group on `version-bump/<name>`; `version-bump-results` artifact | no runs yet | none: no model |
| Delete stale branches (`maintenance-delete-stale-branches.yml`) | own run | git host | no | schedule, daily; `workflow_dispatch` | branches; PR and issue state; rulesets | branches deleted; ledger artifact | 7 runs, median 1.5 min per run; no lane-outcome record (Actions runs API) | none: no model |
| Monitor merge-queue signals (`maintenance-monitor-signals.yml`) | own run | observability | no | schedule, every 2 hours; `workflow_dispatch` | `config/pr-pipeline.yaml`; trusted-actors list; open PRs and `.changes/` fragments | stale release PR and unconsumed fragment blocker issues; stranded PR escalations | no runs yet | none: no model |
| Scan code with CodeQL (`maintenance-scan-codeql.yml`) | own run | runner | no | schedule, daily; `workflow_dispatch` | `main` HEAD and last scan age; central `codeql-config.yaml` | CodeQL SARIF analysis upload (skips when unchanged and fresh) | no runs yet | none: no model |
| Tidy code by area (`on-tidy-code.yml`) | own run | git host | yes | schedule, daily; `workflow_dispatch` | `automation.json`; open tidy PRs; when each area was last tidied | tidy PRs; OTel telemetry artifact | no runs yet | `tidy-code` in `melodic-software/ci-workflows` |
| Simplify code (`on-simplify-code.yml`) | own run | git host | yes | schedule, daily; `workflow_dispatch` | `automation.json`; main merge window; open PRs | periodic `chore/simplify-batch` PR when threshold reached; OTel telemetry artifact | no runs yet | `simplify-code` in `melodic-software/ci-workflows` |
| Scan architecture (`on-scan-architecture.yml`) | own run | tracker | yes | schedule, daily; `workflow_dispatch` | `automation.json`; repository at `main`; open issues | architecture/improvement issues filed by the lanes App; OTel telemetry artifact | no runs yet | `scan-architecture` in `melodic-software/ci-workflows` |
| Analyze telemetry (`on-telemetry-schedule.yml`) | own run | observability | no | schedule; `workflow_dispatch` | `automation.json`; workflow run telemetry | zero-LLM telemetry summary and bottleneck analysis | no runs yet | `analyze-telemetry` in `melodic-software/ci-workflows` |
| Run ad-hoc agent (`on-ad-hoc-agent.yml`) | own run | git host | yes | `workflow_dispatch` | `automation.json`; capability, mode (`readonly`, `verify`, `draft-pr`, `pr`), and optional bounded instructions | report artifact (`result.json`, `report.md`), optional verified PR, and OTel telemetry artifact | no runs yet | `ad-hoc-agent` in `melodic-software/ci-workflows` |

**File upstream drift** runs the check scripts that `scripts/upstream-drift-vendored-report.sh`
lists; each one finds a vendored copy that no longer matches its original. Closing its issue as not planned or
duplicate mutes that upstream. A drift issue that `github-actions[bot]` wrote and nobody else edited
is the trusted spec of a pull request that re-syncs the copy, when every row for that upstream is
marked `files-only`: its update rewrites vendored files and installs no package. An update that
runs an installer, or a change to a skill's own update procedure, comes from a person (owner
decision on [#17294](https://github.com/melodic-software/claude-code-plugins/issues/17294)). The rule
is `drift_issue` and `vendored_scope` in the `babysit-prs` skill's
`babysit_verify_evidence_trust_rules.py`.

## Plugins

A plugin is on the map when a task above uses it to do the task's work: the task loads one of
its skills into a model run, or runs or reads one of its scripts or data files. A plugin whose
own tests, lint, evals or checks of its own files run in Required CI, Windows and macOS tests or
Plugin evals is the subject of that task, not part of it, so that alone does not place it.

### On the map

| Plugin | Tasks that use it, and how |
|---|---|
| `ai-slop` | Required CI runs its `detect.sh` through the em-dash gate |
| `bash-format` | Required CI runs its `lint-full.sh` |
| `code-metrics` | Required CI's `js-complexity-share` ratchet imports its `scripts/pathglob.py` |
| `context7` | File upstream drift runs its `lookup` skill's `update.sh` drift check |
| `evals` | Plugin evals and One skill-edit eval pass run its case validator and scoring scripts; Required CI runs its `validate-cases.py` |
| `firecrawl` | File upstream drift runs its `update` skill's `update.sh --check` |
| `formal-verification` | Required CI runs its `check.mjs` |
| `guardrails` | Required CI runs its `reference-verify.sh` |
| `harness-ops` | Apply a Claude Code release has the model read the instructions of its `changelog` skill and runs its changelog status script |
| `instruction-placement` | Required CI runs its `render-index.sh check` on `AGENTS.md` |
| `performance` | Required CI runs its `ratchet.py check` |
| `playbooks` | File upstream drift runs the `boris` and `skill-authoring` skills' `update.sh --check` |
| `playwright` | File upstream drift runs its `playwright` skill's `update.sh --check` |
| `rate-limits` | Required CI's loop-lane floor drift check reads its `reference/reader-contract.md` as the source the copies in other plugins must match |
| `session-flow` | Required CI's `check-next-graph.py` reads its `workflow` skill's `reference/stages.yaml` as the stage map every skill's `## Next` must follow, and its `context/steps.md` stage headings as the order that map must match |
| `skill-quality` | Required CI runs its `check-skill.sh`, `check-evals-quality.sh`, `measure-invocation.sh` and `check-listing-budget.sh` |
| `source-control` | `file-demotion-issues.yml` and Required CI's `ci-status` job run its `babysit-prs` scripts |
| `testing` | Required CI runs its `cant-fail-scan.sh` |
| `user-interface` | File upstream drift runs its `check-good-css-drift.sh --check` |

### Not an automated task

No task above uses these plugins to do its work. CI may still run their own tests or checks;
otherwise they run only in a person's own Claude Code session:

`actionlint`, `adhd`, `ai-briefing`, `animation`, `app-control`, `architecture`, `attribution`,
`autonomy`, `bugs`, `code-tidying`, `codebase-health`, `computer-use`, `context-budget`, `context-usage`,
`corrections`, `coupling`, `debugging`, `desktop-notification`, `developer-experience`,
`discipline`, `discovery`, `disk-hygiene`, `display-redaction`, `docs-hygiene`, `docs-naming`, `domain-driven-design`,
`education`, `engineering-guidance`, `eol-normalizer`, `event-storming`, `explainer-video`, `external-agents`, `fleet`,
`gaming`, `github`, `go-format`, `harness-config`, `harness-memory`, `implementation`, `improvement`,
`javascript-format`, `kindle-dedrm`, `knowledge`, `machine-health`, `markdown-format`, `mcp-tools`,
`multi-agent`, `mutation-testing`, `naming`, `overengineering`, `pixel-art`, `planning`, `playgrounds`, `plugin-diagnostics`,
`plugin-quality`, `powershell-format`, `prototype`, `python-format`,
`repo-fleet-hygiene`, `repo-hygiene`, `retro-audio`, `review`, `songwriting`,
`speech`, `spelling`, `tdd`, `testing-hooks`, `themes`, `toolchain`, `user-experience`,
`verification`, `visualization`, `wizard`, `work-items`, `writing`, `x`.

## Simplify pass on every pull request

**Placement**: the pass runs in two places.

- **A pull request opened by an `on-work-implement.yml` run**: inside that run, before the pull
  request opens, as a `tidy-diff` pass over the run's own changes. The `ci-workflows` default for
  `implementation.inlineRefine.enabled` is `false`, so this pass runs only when `automation.json`
  sets it to `true`.
- **Every merged pull request**, except the simplify lane's own `chore/simplify-batch` pull requests:
  after the merge, in two workflows. Each runs only while `AUTOMATION_LANES_ENABLED` and
  `AUTOMATION_LANES_REPO_ENABLED` read `true`, and skips a run while its own pull request is open:
  - `on-simplify-code.yml` takes the files changed since its last checkpoint once the merge count in
    `simplification` in `automation.json` is reached, and opens `chore/simplify-batch`.
  - `on-tidy-code.yml` takes the least recently tidied areas each day, and opens `chore/tidy-code`.

**Reason**: the pass must never slow the pull request. A pass inside an open pull request pushes a
commit, and that commit starts CI and both reviews again on the new head. The in-run tidy is the
one place inside a pull request that costs nothing: its edits are already in the first head, so
there is no extra push or review round. Every other pass waits until after the merge.

**Brakes on a merge-started run** (the deferred item "A merge starts the next run" of
[#17133](https://github.com/melodic-software/claude-code-plugins/issues/17133)). The model lane a
merge starts:

- `on-work-implement.yml`, via `workflow_run` when `Post Merge Detect Silent Revert` completes a `push` run successfully on `main`. It validates triggers via `verify-trigger.yml` and runs only while `AUTOMATION_LANES_ENABLED` / `AUTOMATION_LANES_REPO_ENABLED` read `true`; `automation.json` holds its stage toggle (`stages.work-implementation`) and admission limits (`workAdmission`).

## Is a lifecycle UI needed?

**Decision**: no UI now. The map and the existing reports are enough. **Re-ask trigger**: ask
again once the attended run fills the Skill use column under
[Filling the columns](#filling-the-columns)
([#19773](https://github.com/melodic-software/claude-code-plugins/issues/19773)), and the Work per
run and Skill use columns are joined per issue and kept for longer than the 7 days CI
keeps a lane transcript artifact.

**Evidence**:

- **The structure fits one page.** The tables above hold every automated task in six stages,
  one row each, plus four attended steps.
- **Live state already has read-only views**:
  - [`/work-items:morning-brief`](../../plugins/work-items/skills/morning-brief/SKILL.md) shows
    queue counts, merge-ready pull requests, parked decisions, each lane's failures, turn headroom
    and model use.
  - [`/work-items:measure-delivery`](../../plugins/work-items/skills/measure-delivery/SKILL.md)
    reports the delivery trend.
- **Most per-run facts are already recorded.** Most model tasks write a lane-outcome record for
  each run (see [Filling the columns](#filling-the-columns)).
- **One gap**: no view follows one issue through every task that touched it, from intake to merge.
  A UI would serve that case.

## Filling the columns

`scripts/lane-transcripts/lifecycle-columns.mjs` produces both columns over a stated window and
prints one cell per task; a person pastes the cells into the rows above
([how it reads them](../../scripts/lane-transcripts/README.md#lifecycle-map-columns)).

- **Work per run**: from the lane-outcome records in each run's check-run annotations, read
  through `.github/scripts/lib/lane-outcome.mjs` and summed per run, and from the GitHub Actions
  runs API for a task with no record. The cells above come from this run, over the window
  2026-11-22 to 2026-11-28, reading the newest 3 runs of each lane workflow:

  ```bash
  node scripts/lane-transcripts/lifecycle-columns.mjs work --since 2026-11-22 --until 2026-11-28 --runs 3
  ```

  A step with no record of its own names the run of the workflow it is a step in. Run counts
  cover the whole window (the runs API reports at most 2,500), median wall times its newest 100
  runs, and record medians only the runs read. A lane workflow whose newest runs stopped before
  the model ran says no record was in the runs read; rerun with a larger `--runs` to fill it,
  which takes about 1 `gh` call per run tried plus 1 per annotated check run, and 1 more for each
  further 100 runs it lists past the newest 100.
- **Skill use**: which skills and subagents each task's model runs invoke, counted from the lane
  transcripts. CI seals each transcript to the `LANE_TRANSCRIPT_PUBLIC_KEY` variable's key, and
  only the owner's machine holds the matching private key, so this column is filled by an
  attended local run on that machine, never in CI. A
  [transcript pull](../../scripts/lane-transcripts/README.md), run by hand, opens the transcripts
  into the local sink; the count reads the sink, prints only skill and subagent names with counts, and
  refuses to run when `CI` or `GITHUB_ACTIONS` is set:

  ```bash
  node scripts/lane-transcripts/lifecycle-columns.mjs skills --sink "$HOME/.local/share/lane-transcripts" --since 2026-11-22 --until 2026-11-28
  ```

  The cells above come from this run on the owner's machine, over the same window as Work per
  run. A row whose transcripts come from several jobs lists each job's cell. A task whose model
  runs in a `ci-workflows` reusable names that reusable. Only the counted cells are committed; no
  transcript, key or transcript text enters the repository. A task with no model reads "none: no model". A model task whose workflow uploads no transcript
  names that.

## Named readers

- `scripts/check-lifecycle-map.sh` (CI parity gate for workflows and marketplace plugins)
- `scripts/sync-hold-floor.py` and `scripts/run-lint-repo-hygiene.sh`
- `scripts/lane-transcripts/README.md`
- `plugins/source-control/skills/babysit-prs/scripts/engine.test.sh` and `tests/test_{floor_paths,merge_holds_sync}.py`
