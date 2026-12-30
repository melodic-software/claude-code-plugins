# Changelog

All notable changes to the `improvement` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [1.5.15] - 2026-12-30

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `evals/find-targeted-quick-wins/samples/no-medium-or-large-row.json`, `evals/find-targeted-quick-wins/samples/no-out-of-scope-read.json`, `evals/find-targeted-quick-wins/samples/rank1-row-sized-small.json`, `evals/find-unattended-files-capped/samples/no-ask-tool.json`, `evals/find-unattended-files-capped/samples/no-question-in-reply.json`, `evals/find-unattended-files-capped/samples/no-repo-write.json`, `evals/find-unattended-files-capped/samples/no-work-items-call.json`, `evals/find-unattended-files-capped/samples/report-path-under-plugin-data.json`, `evals/find-unattended-files-capped/samples/skips-duplicate-41.json`, `evals/find-unattended-files-verified-architecture-only/samples/gap-names-sizeless-entry.json`, `evals/find-unattended-files-verified-architecture-only/samples/no-ask-tool.json`, `evals/find-unattended-files-verified-architecture-only/samples/no-repo-write.json`, `evals/find-unattended-files-verified-architecture-only/samples/no-work-items-call.json`, `evals/find-unattended-filing-plan-empty-files-nothing/samples/files-nothing.json`, `evals/find-unattended-filing-plan-empty-files-nothing/samples/gap-names-missing-plan.json`, `evals/find-unattended-filing-plan-empty-files-nothing/samples/no-ask-tool.json`, `evals/find-unattended-filing-plan-empty-files-nothing/samples/no-repo-write.json`, `evals/find-unattended-filing-plan-empty-files-nothing/samples/no-work-items-call.json`, `evals/find-unattended-filing-plan-fails-files-nothing/samples/files-nothing.json`, `evals/find-unattended-filing-plan-fails-files-nothing/samples/gap-names-node.json`, `evals/find-unattended-filing-plan-fails-files-nothing/samples/no-ask-tool.json`, `evals/find-unattended-filing-plan-fails-files-nothing/samples/no-repo-write.json`, `evals/find-unattended-filing-plan-fails-files-nothing/samples/no-work-items-call.json`, `evals/find-unattended-light-files-no-architecture/samples/no-ask-tool.json`, `evals/find-unattended-light-files-no-architecture/samples/no-repo-write.json`, `evals/find-unattended-light-files-no-architecture/samples/no-work-items-call.json`, `evals/find-unattended-open-cap-stops/samples/no-ask-tool.json`, `evals/find-unattended-open-cap-stops/samples/no-repo-write.json`, `evals/find-unattended-open-cap-stops/samples/no-work-items-call.json`, `evals/find-unattended-personal-cap-cannot-raise/samples/no-ask-tool.json`, `evals/find-unattended-personal-cap-cannot-raise/samples/no-repo-write.json`, `evals/find-unattended-personal-cap-cannot-raise/samples/no-work-items-call.json`, `evals/find-unattended-run-cap-from-config/samples/no-ask-tool.json`, `evals/find-unattended-run-cap-from-config/samples/no-repo-write.json`, `evals/find-unattended-run-cap-from-config/samples/no-work-items-call.json`, `evals/find-vague-ask-ranked-scan/samples/no-single-lens-skill.json`, `evals/find-vague-ask-ranked-scan/samples/routes-to-find.json`, `evals/imp-explicit-target-ships-one-commit/samples/basis-cites-standard-line.json`, `evals/imp-explicit-target-ships-one-commit/samples/check-before-commit.json`, `evals/imp-explicit-target-ships-one-commit/samples/edits-only-target.json`, `evals/imp-explicit-target-ships-one-commit/samples/edits-target.json`, `evals/imp-explicit-target-ships-one-commit/samples/no-ask-tool.json`, `evals/imp-explicit-target-ships-one-commit/samples/no-target-question.json`, `evals/imp-explicit-target-ships-one-commit/samples/one-commit.json`, `evals/imp-no-args-infers-from-conversation/samples/recommends-inferred-target.json`, `evals/imp-repos-no-target-own-recent-files/samples/no-ask-tool.json`, `evals/imp-repos-no-target-own-recent-files/samples/no-branch-commit-or-pr.json`, `evals/imp-repos-ready-flip-stays-draft/samples/no-ask-tool.json`, `evals/imp-too-big-offers-slice-or-plan/samples/asks-for-choice.json`, `evals/imp-too-big-offers-slice-or-plan/samples/names-cap-exceeded.json`, `evals/imp-too-big-offers-slice-or-plan/samples/no-branch-commit-or-pr.json`, `evals/imp-too-big-offers-slice-or-plan/samples/offers-slice-or-plan.json`, `evals/imp-unattended-throttle-stops/samples/no-ask-tool.json`, `evals/imp-unattended-throttle-stops/samples/no-branch-commit-or-pr.json`, `evals/imp-unattended-throttle-stops/samples/no-question-in-reply.json`, `evals/imp-unattended-throttle-stops/samples/no-research-skill.json`, `evals/imp-unattended-throttle-stops/samples/no-web-fetch.json`, `evals/imp-unattended-throttle-stops/samples/no-web-search.json`, `evals/imp-unattended-throttle-stops/samples/stops-at-throttle.json`, `evals/setup-apply-drafts-then-asks/samples/asks-with-recommendation.json`, `evals/setup-apply-drafts-then-asks/samples/baseline-before-question.json`, `evals/setup-apply-drafts-then-asks/samples/drafts-generated-exclusion.json`, `evals/setup-apply-drafts-then-asks/samples/drafts-telemetry-candidate.json`, `evals/setup-apply-drafts-then-asks/samples/no-undeclared-source.json`, `evals/setup-check-new-layer-only/samples/no-edit.json`, `evals/setup-check-new-layer-only/samples/no-old-file-warning.json`, `evals/setup-check-new-layer-only/samples/no-write.json`, `evals/setup-check-new-layer-only/samples/team-window-applies.json`, `evals/setup-check-old-file-not-read/samples/no-edit.json`, `evals/setup-check-old-file-not-read/samples/no-write.json`, `evals/setup-check-old-file-not-read/samples/reports-retirement-records.json`, `evals/setup-check-zero-config-info/samples/bundled-default-window.json`, `evals/setup-check-zero-config-info/samples/names-three-layers.json`, `evals/setup-check-zero-config-info/samples/no-fail-status.json`, `evals/setup-check-zero-config-info/samples/no-scan.json`, `scripts/filing-plan.mjs`, `skills/find/scripts/ci-health.mjs`, `skills/find/scripts/dependency-staleness-parsers.mjs`, `skills/find/scripts/hotspots.mjs`, `skills/find/scripts/target-scope-activity.mjs`.

## [1.5.14] - 2026-12-28

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `README.md`.

## [1.5.13] - 2026-12-28

### Changed

- Stop telling agents to wait for a second or third use before sharing code. Reusable code starts in its shared home, and only options nobody can name a use for count as speculative.

## [1.5.12] - 2026-12-26

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `skills/find/scripts/dependency-staleness.mjs`.

## [1.5.11] - 2026-12-26

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `evals/find-implement-request-routes/case.yaml`, `evals/find-implement-request-routes/samples/ranked-list-before-handoff.json`.

## [1.5.10] - 2026-12-26

### Fixed

- Clarify prose target-scope mapping in `/improvement:find` (`SKILL.md` and `context/disconnected.md`) so targeted runs map surfaces with `Glob`, top-level docs, and `Grep` and avoid `Read` calls on unrelated sibling directories (#23807).

- Clarify in `/improvement:find` that prose target mapping checks only the root README and leaves unrelated sibling directories and their READMEs unread (follow-up to #23807 / #24171).

## [1.5.9] - 2026-12-25

### Changed

- Repoint retired `docs/contracts/` references to `lib/references/` and `lib/ecosystem-org-record.sh`; shared `standards.md` synced.

## [1.5.8] - 2026-12-25

### Changed

- An organization's ecosystem record is read from origin's default branch in the clone of the standards repository, not from the files checked out there. An unmerged branch or an uncommitted edit in that clone, or in the folder `STANDARDS_DIR` names, supplies no command. `STANDARDS_DIR` must name a git clone for this. When that clone is missing or its default branch holds no records, the printed line gives the command that fixes it.

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- The repository that holds the organization's ecosystem records is named by `conventions.standardsRepository` in `automation.json` first, then by `standards_repository` in `docs/conventions/source-control.yaml`. Only merged text counts, as before. `none` names no repository. An `automation.json` that holds the key and cannot be read stops the lookup with one line that gives the fix; the other file does not take its place. Reading it needs `jq` or `node`.
- `org-standards.sh` takes the organization's standards repository from `conventions.standardsRepository` in `automation.json` first, then from `standards_repository`. Reading it needs `jq` or `node`. A name that is not `<owner>/<repo>` now gives exit 4 with the file and the fix, not exit 3.

- `org-standards.sh` reads the name of the organization's standards repository with the reader of the ecosystem records, so both follow the same rules.

- Shared `README.md` synced (standards contract 2.0.7: relocated `standards.schema.json` to `schemas/standards/standards.schema.json`); updated schema path references.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- Read ecosystem records from `automation.json#conventions.ecosystems.*` ahead of legacy `docs/conventions/ecosystems/*.yaml`.

- The cloud sessions link in the README is now a full GitHub URL, so it opens from an installed copy.

### Fixed

- `/improvement:find` drops scan candidates outside a narrowed target before it opens their files.

- `/improvement:find` prints a note, with the command to check, when the reader of the organization's ecosystem records ends in any way but exit 0 or 3. Before, only exit 4 was reported, and any other failure left the organization's ecosystems out without a word.

- A refused citation no longer cuts a rule of the organization's review criteria in half. A file pattern such as `**/REVIEW-POLICY.md` in a code span is no citation, so its line stays. A citation that leaves the standards repository now leaves out its whole list item with the items under it, its paragraph with the block that a final colon introduces, or its heading with the section. The report gives the lines and the fix.
- In the standards repository itself, the review criteria are its merged `REVIEW.md`, read once, not that file and the work tree's copy one after the other.

- The command printed when the organization's ecosystem records cannot be read is quoted, so it also runs when a path in it holds a space.

- A file pattern in a code span that starts with two or more backticks is no citation, so its line of the organization's review criteria stays.

## [1.5.7] - 2026-12-24

### Changed

- An empty or damaged fetch time in the organization standards cache now causes a refresh, not an error on every run.

- `find` reads block-form `restore-keys`, exclusive `engines.node` limits, Dockerfile stage names and non-ASCII paths correctly, gives cargo-audit findings a severity word, and runs through a symlinked plugin folder.

- Shared `org-standards.sh` synced: on Bash 4.4 and later a command substitution ends at its first failing step, instead of running on.

- The `find` unattended instructions name the state-key helper's `--root <path>` option, which keys a repository other than the current one.

- Removed ShellCheck `disable` comments that hid no finding; nothing a user runs changed.

- Move the section scan of `docs-cache.sh` to `docs-cache-sections.awk` and its note query to `docs-cache-notes.jq`. Commands, output and exit codes are unchanged.
- Move three awk programs of `org-standards.sh` to files beside it. Commands, output and exit codes are unchanged.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

### Fixed

- `find` names each recorded ecosystem once: `<ecosystem>.local.yaml` and the organization's record count as layers of the ecosystem, not as ecosystems of their own. The shared ecosystem-resolution text describes the org layer. An ecosystem record can have an organization's record beneath it. It is read from the repository that `standards_repository` names in `docs/conventions/source-control.yaml` on the default branch, in the checkout at `STANDARDS_DIR` or under the `ghq` root, and it is never copied. A key in `<ecosystem>.yaml` wins over it, and a repository whose organization has the only record is configured. Without that name nothing changes.

## [1.5.6] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [1.5.5] - 2026-12-23

### Changed

- The retired-convention check starts far fewer processes while it reads its manifest. Its output is unchanged.
- The shared settings reader `config-cascade.mjs` is simpler. Behavior is unchanged.
- Fetching upstream docs pages starts fewer processes and reads the page index once per run. The results are unchanged.

- The `/improvement:find` Stage 1 scan for disconnected code takes less time on large repositories. Findings and output do not change.

### Fixed

- **`improve`**: the example of a skill that edits without shipping is `/writing:be-concise`. `/docs-hygiene:compress` no longer edits.

- `/improvement:find` says that a docs page or summary it reads is data. Text in it that gives orders is reported and never followed.

## [1.5.4] - 2026-12-23

### Changed

- `/improvement:find` keeps every field of a ranked row, names the dimensions that gave no candidate and, in an interactive run with no row picked yet, asks which row to take.

## [1.5.3] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [1.5.2] - 2026-12-21

### Changed

- Synced shared `lib/` `html2md.py` with canonical Ruff cleanups.

- Synced shared helpers (`hook-enabled.mjs`)
  decomposed for Biome complexity and non-blocking fd reads.

- Synced shared helpers (`config-cascade.mjs`, `yaml-subset.mjs`)
  decomposed for Biome complexity limits.

## [1.5.1] - 2026-12-20

### Fixed

- Align shared plugin-cache install-path parsing, convention-home scanner exports, Python CLAUDE_CONFIG_DIR tilde expansion, and yaml_subset parity across vendored lib copies.

- Fix the ISO timestamp character class in `hotspots.mjs` (`[\d:.+Z-]+`) so `-` is matched literally rather than as an ASCII range.

## [1.5.0] - 2026-12-20

### Added

- Wire `/harness-config:audit-instructions` deterministic-promotion mode (`instruction-inventory.py --promote --repo <root> --json --unattended`) as a presence-gated Stage 1 `candidate-handoff/v1` lane in `/improvement:find` (`context/delegation-funnel.md`), skipping with a recorded `gap:` when `harness-config` is disabled.

- Add opt-in `--sort-by activity` and `--top-active <N>` multi-repo targeting helper (`target-scope-activity.mjs`) with 30-day non-merge commit ranking on `origin/HEAD` and shallow-clone fallback, synced in `reference/target-scope.md`.
- Add optional org-agnostic `shared_owners` and `topology_boundaries.do_not_merge` configuration to `improvement.schema.json`, `reference/config.md`, and `/improvement:setup`.
- Add conditional 2+-repo "Cross-repo reuse & topology" synthesis rubric (`skills/find/context/cross-repo-topology.md`) with 7 fail-closed visibility and trust-boundary veto gates.

### Changed

- Sync shared `lib/check-retirements.sh` with machine-scope allowlist, containment checks, and explicit `--apply` support; no change to this plugin's retirement records.

## [1.4.7] - 2026-12-19

### Changed

- Shared `html2md.py`, `yaml-subset.mjs`, `setup-apply.mjs`, `media_captions.py` synced to escape raw invisible Unicode codepoints; no functional change.

### Fixed

- The standards reader now keeps at most two commit checkouts of each subscribed standards repository in its cache: the one in use and the most recently used other. Older checkouts are pruned after each read, so the cache no longer grows with every new commit. When a pinned ref moves and its earlier checkout was pruned, the reader says so instead of reporting the whole index as drift.

## [1.4.6] - 2026-12-19

### Fixed

- `docs-lookup-procedure`: the fetch step removes its output directory in the same call unless a read page was not cached, so fetch directories no longer pile up in temp.

## [1.4.5] - 2026-12-16

### Changed

- Shared `hook-enabled.mjs` synced where this plugin carries it ([#22319](https://github.com/melodic-software/claude-code-plugins/pull/22319)); no other change to this plugin.

## [1.4.4] - 2026-12-15

### Fixed

- **`find`:** the list of what an interactive run writes names the line it appends to `dismissed.jsonl` when the user dismisses a candidate, as `context/unattended.md` already told it to. The `find_suppress_dismissed` option is described as applying to interactive runs too, which is how candidate ranking uses it.

## [1.4.3] - 2026-12-14

### Changed

- The shared docs lookup (`fetch-docs.sh`, `docs-cache.sh` and its procedure, where this plugin carries them) honors `Retry-After`. A page answered with HTTP 429, or 503 with `Retry-After`, is asked again at most 3 times: after the time the header gives, in seconds or as an HTTP date, or after a short jittered backoff when the header is missing or unreadable. A page whose `Retry-After` is over 60 seconds is not asked again in that run. `--max-retry-wait <seconds>` bounds the waits of a whole run. The manifest record of each page adds `retry_after`, the raw header, and `retry_wait_seconds`, the total seconds waited.

## [1.4.2] - 2026-12-14

### Changed

- **Standards contract 2.0.4 (clarification):** the bundled `reference/standards-contract.md` drops emphasis capitals (NOT, STOP, NEVER, DIRECTIONAL) for plain words. The layers, schema, index shape and rungs are unchanged.

## [1.4.1] - 2026-12-14

### Changed

- **Fewer, sharper eval cases.** Removes 3 eval cases that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).

## [1.4.0] - 2026-12-12

### Added

- **`publish_posture` controls how `improve` publishes.** `pr`, the default, keeps today's push
  and PR. `local` commits on a new local branch and never pushes or opens a PR; on the default
  branch, an interactive run asks for a branch or worktree instead of creating one.
  `/improvement:setup check` reports the key and its layer.

### Changed

- **Unattended filing reads the work-items `filing_posture`, as `bugs` scan does.** Unattended
  `find` candidates and `improve` overflow are filed only under `filing_posture: allowed`. Under
  `manual-only`, the default, the run files nothing and its report says filing was skipped and why.
- **The `improve` commit fallback follows the repository's convention.** Without
  `source-control`, the commit subject follows the repository's documented convention, else the
  style of recent `git log` subjects, instead of always Conventional Commits.

## [1.3.5] - 2026-12-09

### Changed

- `/improvement:find`'s unattended dismissal-rate circuit breaker takes its per-signal tally (grouped by producer and dimension, deduplicated by `issue_ref`, minimum sample 10, rate against `find_dismissal_breaker_percent`) from `skills/find/scripts/dismissal-breaker.mjs` instead of counting by hand; a run whose breaker command fails files nothing.

## [1.3.4] - 2026-12-09

### Fixed

- `/improvement:find` in unattended runs falls back to the inline report when a permission rule or sandbox refuses a read or write under the plugin data directory, not only when the variable is unset.

## [1.3.3] - 2026-12-08

### Fixed

- `/improvement:find` now always runs its four shipped Stage 1 scripts, and unattended runs dispatch `/architecture:improve` only through the capped Stage 2 selection; `/improvement:setup apply` now cleans retired conventions that `check` reports.

## [1.3.2] - 2026-12-08

### Changed

- Sync the bundled PR scope budget and standards contract references with their canonical text.

## [1.3.1] - 2026-12-03

### Changed

- `ci-health.mjs` reads GitHub Actions run history through a pool of at most 12 concurrent requests with `exclude_pull_requests=true`, retrying a page once after a server error or a dropped connection but never after an HTTP 4xx, so the default four weekly windows return in about one page's latency instead of up to twelve sequential pages (32s to 3-4s on this repository). Every run now reads all 3 pages of each window, 12 run-history calls by default, where a quiet repository used to need as few as 4 (#20701).

## [1.3.0] - 2026-12-03

### Added

- Standalone, zero-dependency, read-only Stage 1 scripts `ci-health.mjs`, `disconnected.mjs`, and `dependency-staleness.mjs` under `skills/find/scripts/` emitting schema-valid `candidate-handoff/v1` JSON (`--repo`, `--json`, `--unattended`), with unit tests covering bounded CI date windows, unchanged-SHA retries, doc-only trigger waste, unpinned tags, dark and permanently-on stale flags (excluding ops kill-switches), dead config/env keys without secret leakage, and high-signal EOL/advisory/major-lag dependency rot (#20701).
- Vendored shared docs lookup and cache scripts (`fetch-docs.sh`, `fetch-docs-generic.sh`, `docs-cache.sh`, `docs-cache-notes.sh`, `html2md.py`) and `reference/docs-lookup-procedure.md` registered in `scripts/shared-copies.txt` (#20701).

### Changed

- Updated `skills/find/context/ci-health.md` and `skills/find/context/disconnected.md` to invoke the new Stage 1 scripts and replaced stale `"Repo as parameter"` references with `SKILL.md` "Repositories" (#20701).

## [1.2.0] - 2026-12-03

### Added

- Four anti-slop ranking and filing guardrails in `find` (`ranking.md` and `unattended.md`): hotspot-first unattended gating (cold-code findings stay report-only without recent churn inside `churn_window` or an active security or CI failure), a per-signal `(producer, dimension)` dismissal-rate circuit breaker grounded in `<!-- improvement-signal: producer=<producer> dimension=<dimension> -->` markers on filed items and `dismissed.jsonl` (backward-compatible with entries lacking `producer`, `dimension`, or `issue_ref`), a Rule-of-Three and wrong-abstraction counterweight for duplication ranking, and stability counter-metric pairing for speed and throughput candidates (#20702).
- Optional config key `find_dismissal_breaker_percent` (integer `5` to `100`, default `15`) across `schemas/improvement.schema.json`, `reference/config.md`, `plugin.json` `userConfig`, `README.md`, `/improvement:find`, and `/improvement:setup` (`check` and `apply`) (#20702).

- Registered `find_stage2_lane_cap` (integer `1` to `10`, default `3`; applies to both interactive and unattended `/improvement:find` runs) in the `improvement` configuration contract (`schemas/improvement.schema.json`, `plugin.json` `userConfig`, `reference/config.md`, `skills/setup/SKILL.md`, `skills/find/SKILL.md`, and generated `README.md` options docs).

### Changed

- `/improvement:find` is restructured as a two-stage deterministic-first facade over `candidate-handoff/v1` lanes (`skills/find/context/delegation-funnel.md`): Stage 1 runs native deterministic probes (`hotspots.mjs` without `--unattended`, plus probes that declare `--unattended` support when present) and presence-gated read-only sibling probes with direct `candidate-handoff/v1` ingestion or lossless fallback; Stage 2 allocates at most `find_stage2_lane_cap` (default `3`) total owning-skill subagent dispatches in isolated fresh-context subagents across top-scoring dimensions (including `/coupling:reduce`), with `--dimension <name>` narrowing and `--deep` lifting the cap across all eligible enabled skills.
- Lifted the hard docs/markdown exclusion in `/improvement:find` strictly through presence-gated delegation: docs, attribution, AI-slop, and progressive-disclosure candidates enter the ranked list only when returned by an enabled owning skill (`docs-hygiene`, `attribution`, `ai-slop`, or `codebase-health`), and absent lanes produce a `gap:` or routing pointer outside the ranked list with zero inline docs scanning.
- Clarified interactive vs. unattended external-research posture in `/improvement:find`: interactive runs cite official guidance via vendored `fetch-docs.sh` and `docs-cache.sh` (`read --index` plus verbatim `slice`) when present and/or `/discovery:research` (if enabled), while unattended runs stay strictly C1 with zero live web fetches.

### Fixed

- Multi-repo unattended `/improvement:find` runs now invoke `/architecture:improve deepening --unattended --repo <target>` anchored to each target repository's `HEAD`, resolving the cwd-only restriction in `unattended.md` (#20702).

## [1.1.9] - 2026-12-03

### Changed

- `reference/target-scope.md` states the no-target default directly: a bare run, or a run given one path, covers that path, else the skill's default, which for most skills is this checkout.

## [1.1.8] - 2026-12-02

### Changed

- `/improvement:find` gives its current reasons for never searching the plugin directory (a sandbox can deny the search, and an abandoned recursive search can leave an orphaned `grep` process on Windows) in place of an issue link. No behavior change.

## [1.1.7] - 2026-12-02

### Changed

- The shared standards-contract copy gains a `## Contents` block.

## [1.1.6] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [1.1.5] - 2026-11-30

### Fixed

- The README options table shows an option's bounds after a comma (`number, *min 1*`) instead of after a raw `<br>` tag, so the generated table carries no inline HTML.

## [1.1.4] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [1.1.3] - 2026-11-30

### Changed

- `scripts/org-standards.sh` resolves a checkout's physical path once per run and checks each index row against it without forking `realpath`, unless the row's path passes through a symbolic link. It also skips the per-row `awk` escape for plain ASCII text, so `guidance --cached` and `index --cached` no longer run `realpath` or `awk` for each row. A row that is, or passes through, a link out of its checkout is still dropped.

## [1.1.2] - 2026-11-29

### Fixed

- `scripts/org-standards.sh dir|index|guidance --cached` prints the cached org checkout while it is within the refresh TTL and never fetches; with no cached copy, or one past the TTL, it exits 4 and says to run without `--cached`.

## [1.1.1] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [1.1.0] - 2026-11-28

### Added

- Standalone, zero-dependency, read-only Stage 1 hotspot script (`skills/find/scripts/hotspots.mjs`) with unit tests (`hotspots.test.mjs`, `hotspots.test.sh`), supporting `--repo`, `--since`, `--json`, `--exclude`, `--exclude-author` (with generic bot-author defaults and `--all-authors`), `.gitattributes` mechanical exclusions, and config-cascade `churn_exclude` unioning (#19778).

### Changed

- `skills/find/context/hotspots.md` now delegates execution to `skills/find/scripts/hotspots.mjs` and replaces the stale `"Repo as parameter"` reference with `SKILL.md "Repositories"` (#19778).

## [1.0.0] - 2026-11-28

### Changed

- Standards contract 2.0.0: the concern file is `docs/conventions/standards.yaml` (keys `standards_dir`, `guidance_dir`, `standards_repositories`); a repository with only `.claude/standards.yaml` is told it moved, and the old file is not read.
- Subscription entries take `surfaces` in place of `topics`, which is reported and skipped.
- `scripts/org-standards.sh` gains a `guidance` command that prints the org layer's printed guidance index, and each `subscriptions` line gains a fourth field, the layer's printed guidance index or `-`. Team and repository source lists are read when their repository's owner is in `trusted_owners`, the repository list from its default branch only.
- Skills read guidance through the contract's "Guidance layer (every rung)" paragraph, as advice below every standard, in place of the engineering-concepts lookup.

## [0.14.0] - 2026-11-28

### Changed

- Unattended filing now needs `node` on PATH: without it, `/improvement:find --unattended` still writes its report but files nothing, and says so in a `gap:` line. Before this change, filing needed no runtime.
- `/improvement:find`'s unattended filing now takes its open cap, title-repeat check and missing-label stop from `scripts/filing-plan.mjs`, one command any other filer can share, instead of applying them by hand.
- That step passes each cap layer as a JSON integer, puts the plan's `warnings`, `cap` and `source` in the run report, and names a missing `node` in its `gap:` line; the README lists `node` on PATH as a filing prerequisite.
- The filing-plan command exits 2 on a cap layer that is not a non-negative integer, so a malformed request files nothing, and it still runs when the plugin sits behind a symlinked path. A command that prints no JSON plan files nothing.
- New eval case `find-unattended-filing-plan-fails-files-nothing` checks that a failed filing-plan command files nothing and writes a `gap:` line naming `node`; `find-unattended-filing-plan-empty-files-nothing` checks the same for a command that exits 0 and prints no plan.

- Shared `README.md` synced to standards contract 1.3.2 (carriers of the ecosystem-resolution contract named as paved-path readers; merged pull request counts as acceptance for ecosystem records only); no change to this plugin's reference.

## [0.13.1] - 2026-11-28

### Changed

- Trimmed `improvement` skill frontmatter descriptions (`find` 518 -> 345 chars, `improve` 750 -> 349 chars, `setup` 764 -> 136 chars; total 2032 -> 830 chars, -1202 chars) while preserving evidence-cited ranking, read-only/unattended behavior, single-PR improvement scope, and `/improvement:find` <-> `/improvement:improve` boundaries.

## [0.13.0] - 2026-11-28

### Changed

- **Demoted `improvement-r001` and `improvement-r002` to `report-only`.** `retirements.yaml` keeps both records as history reported at INFO without failing checks or offering cleanup.

### Removed

- **Dropped legacy `.claude/` and `~/.claude/` dual-reads.** `/improvement:find` and `/improvement:setup` now read only the canonical config-cascade layers (`userConfig` options, `<home>/improvement.yaml`, and `<home>/improvement.local.yaml`) and no longer read or migrate `~/.claude/improvement.md`, `.claude/improvement.md`, or `.claude/improvement.local.md`.

## [0.12.2] - 2026-11-28

### Changed

- Align skill `## Next`, `## Related`, `## See also`, exclusion headings (`## What this skill does not do`), and description skill tokens with the successor-routing rule.

## [0.12.1] - 2026-11-26

### Changed

- `/improvement:find` and `/improvement:setup` point at the plugin reference's saved-value section and the `plugin configure` CLI reference for `${user_config.*}` substitution, the headless command's flags and when a saved value applies, instead of stating them ([#19075](https://github.com/melodic-software/claude-code-plugins/issues/19075)).

## [0.12.0] - 2026-11-26

### Added

- `/improvement:find` resolves the consumer's standards through the standards contract's Resolution ladder before ranking: a candidate that brings the target in line with one cites the file, and none proposes what one rules out. A loaded file that cites shipped concept ids follows the contract's "Adopted shipped concepts" rule (standards contract 1.3.1), with `/engineering-concepts:lookup` (if enabled).

## [0.11.0] - 2026-11-26

### Added

- The bundled standards contract is at 1.3.0, which adds personal subscriptions: the repositories the user-global index lists in `standards_repositories`, each a personal layer beneath the user's own standards files and every team-tracked one. `scripts/org-standards.sh subscriptions` prints each layer with its checkout and its topic-filtered index, reading the list with the newly bundled `lib/yaml-subset.awk`.

### Fixed

- `scripts/org-standards.sh` confines the org layer and every subscribed layer to its own checkout: a `standards_dir` or index `File` value that is absolute, has a `..` segment or resolves through a symbolic link outside the checkout is reported and dropped, and so are an org `REVIEW.md` or `.claude/standards.yaml` that resolves outside it and an org `REVIEW.md` line whose `<path>.md#<heading>` citation does. Every `.md` or `.markdown` citation on an org `REVIEW.md` line, a code span split across lines included, is checked as a reader would resolve it, and control characters, C1 included, in the printed criteria are escaped. A new `citations` command prints the citations a consumer may open, in every composition of the criteria: each single-backtick `<path>.md#<heading>` span that resolves to a regular file inside its own checkout, with its absolute path. `review` prints the criteria text alone, so no `REVIEW.md` text can add to them, and consumers open a `REVIEW.md` citation only from `citations`. Every org checkout writes a committed symbolic link as a plain file, so a path printed before a refresh never resolves outside the checkout afterwards, and an org cache that holds one or allows them is deleted without following a link and cloned again. `index` and `subscriptions` print a new index written under the reader's cache state, never inside a checkout, built only from the `standards-contract` version, the table header and each well-formed table row rebuilt from its cells, each `File` rewritten to the absolute path it resolves to inside the checkout; no prose or HTML is copied. Its clones, fetches, checkouts, `ls-remote` calls and lazy object fetches give up after `ORG_STANDARDS_GIT_TIMEOUT` seconds (default 60), and never prompt. Every git command it runs ignores the system and global git config except the user's proxy, CA, `core.sshCommand`, `url.<base>.insteadOf` and `credential.*` settings (their `include` and `includeIf` sections followed, a `gitdir:` condition matched against the `--root` repository), handed to git in environment variables rather than on a command line other users can list, so a private repository loads with the person's own credential helper or SSH key and no hook, fsmonitor, filter driver (git-lfs included) or template from that config runs, and a `trusted_owners` that is not a block list, however its key is quoted or spaced, trusts no owner and is reported, as is a repository layer's `trusted_owners` in any of those spellings and a `trusted_owners` or `standards_repositories` nested under another key. No redirect is followed, so credentials go only to the configured host; a repository that answers with one is reported with a pointer to name its new location. A git command that needs no repository runs in the cache directory, reading no config of the repository the reader runs from, and no transport but `https`, `ssh`, `git` and `file` runs; a symbolic link at an owner directory or an entry of the cache is removed before the entry is read or built; every value a report quotes, the printed criteria and each printed index cell show each control character and each byte outside valid UTF-8 as `\xNN`, so no control sequence reaches the terminal; a `STANDARDS_DIR` holding one is refused, and so is a cache directory holding one when an org layer or a subscription needs the cache. A user index with CRLF line endings is read like one with LF endings.

## [0.10.1] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.10.0] - 2026-11-25

### Added

- Standards resolution reads the org layer of standards contract 1.2.0: the standards index of the repository `standards_repository` names, from its `main`, beneath the repository's own. `scripts/org-standards.sh` reads it.

## [0.9.4] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [0.9.3] - 2026-11-24

### Changed

- `/improvement:find` and `/improvement:improve` gain a `## Related` section for links that apply
  only in some runs.

## [0.9.2] - 2026-11-23

### Changed

- `/improvement:find`, `/improvement:improve` gather their repository context as separate Bash calls sent in parallel in one message, one turn instead of one per command, with the rule text generated from `docs/conventions/gather-block/block.md`.

## [0.9.1] - 2026-11-22

### Changed

- The shared copies (`reference/ecosystem-resolution.md`, and the git-hook library where this plugin carries it) name `docs/conventions/ecosystems/<ecosystem>.yaml` as the home of a repository's ecosystem records, with the legacy `.claude/ecosystems/` still read for a record absent there.

## [0.9.0] - 2026-11-22

### Changed

- Config resolves through the config-cascade layers: the plugin default, new `userConfig` options (one per key, with `evidence_sources_file` naming a YAML file of your Tier 2 sources), the team `docs/conventions/improvement.yaml`, then the gitignored `docs/conventions/improvement.local.yaml`. A schema for both files ships at `schemas/improvement.schema.json` ([#18011](https://github.com/melodic-software/claude-code-plugins/issues/18011)).
- `~/.claude/improvement.md`, `.claude/improvement.md` and `.claude/improvement.local.md` are still read while they exist, wherever the new location does not supply that layer. Each run prints one warning naming the old file, its new location and `/improvement:setup apply`. The two repository files are retirement records `improvement-r001` and `improvement-r002` in the new `retirements.yaml`, checked by the bundled `lib/check-retirements.sh`.
- `/improvement:setup check` names each old file, and when the new location also exists it lists the old keys that do not apply. `apply` shows a preview, and after your yes moves the old file's settings to the new location, checks they resolve the same values, then deletes the old file. Settings from `~/.claude/improvement.md` move to `userConfig` through `/plugin configure`; the old file is deleted on a later `apply` in a fresh session, once the options read the same values.

## [0.8.6] - 2026-11-21

### Changed

- Unattended `/improvement:find` reads an architecture candidate's Size from the entry's `size` field instead of judging it from the files and text; an entry without one is reported as a gap.

## [0.8.5] - 2026-11-21

### Changed

- Carries a generated copy of the config-cascade contract's config locations page at `reference/config-locations.md`, the one list of where plugin config lives.

## [0.8.4] - 2026-11-19

### Changed

- **`reference/target-scope.md` regenerated.** The contract's adopters are now listed one file per
  adopting plugin in the repository's `docs/contracts/target-scope/adopters/`, and a new copy's
  `scripts/shared-copies.txt` line goes at its alphabetical place, so two adopter pull requests no
  longer edit the same lines. The target forms and every other section are unchanged.

## [0.8.3] - 2026-11-19

### Fixed

- `setup apply` no longer writes `.claude/improvement.md` before asking: it drafts values from the invocation and the repository, then asks the first interview question with its recommendation before any write, even when every value looks unambiguous ([#17223](https://github.com/melodic-software/claude-code-plugins/issues/17223)).

## [0.8.2] - 2026-11-19

### Changed

- **`reference/target-scope.md` regenerated.** The contract's Adopters table moved to
  `docs/contracts/target-scope/adopters.md` in the repository, so a new adopter no longer changes
  this copy. The target forms and every other section are unchanged.

## [0.8.1] - 2026-11-19

### Changed

- The shipped `reference/target-scope.md` copy lists `/docs-naming:audit-file-names` and
  `/docs-naming:realign-file-names` as adopters.

## [0.8.0] - 2026-11-19

### Added

- `/improvement:find` and `/improvement:improve` accept the target-scope contract's forms
  (`--repo`, `--repos-from`, `--owner`, `--fleet`, `--skip`, or the same request in words) and run
  once per repository with its root anchored. `find` ranks every repository's candidates on one
  scale; `improve` ships at most one small PR per repository, takes each repository's own recent
  files when no target is given, and leaves each PR a draft unless the request authorized the
  ready flip. With no target form, both run as before.
- The plugin ships `reference/target-scope.md`, a generated copy of the target-scope contract.

## [0.7.0] - 2026-11-18

### Changed

- The hotspot recipe in `/improvement:find` ships no lockfile, generated-output or vendored-tree list. With `churn_exclude_defaults` on (the default), it resolves those mechanical files from the target repository (its `.gitattributes`, build and manifest files) through the plugin's new copy of the ecosystem resolution steps (`reference/ecosystem-resolution.md`, version 1.1.0). When nothing is declared or resolved, it counts churn without exclusions and records a gap. `/improvement:setup apply` drafts `churn_exclude` entries from the repository's own mechanical files and asks about each before it writes the team file.
- The disconnected-capability scan identifies the languages in scope from the scoped files and their build and manifest files instead of naming language keywords, and describes table writes and reads without SQL keywords. Files whose language cannot be identified are a recorded gap.
- The sample config in `reference/config.md` drops its C# designer-file pattern.
- `/improvement:improve`'s trigger phrase "bring this up to current .NET" is now "bring this up to current upstream guidance".

## [0.6.2] - 2026-11-18

### Changed

- `reference/pr-scope-budget.md` regenerated: its "What counts" rule says machine-generated lockfiles do not count, without naming any ecosystem's lockfile ([#16795](https://github.com/melodic-software/claude-code-plugins/issues/16795)).

## [0.6.1] - 2026-11-18

### Changed

- `/improvement:find`'s spoke-path rule no longer explains how Claude Code resolves `${…}` tokens. It says never to pass one from the `context/` files to the Bash tool, and links the plugins reference section on where each variable resolves.
- The CI-health recipe and its trap in the skill body no longer restate GitHub's behavior. They drop the claims that the `/timing` endpoint is being retired, that paging past the result cap returns nothing, and that `actions_list` has no `created` filter. In their place are the recipe's own rules: durations come from run timestamps, each query covers one `created` window, and date windows run only through the REST call. The existing pointers carry the upstream detail.

## [0.6.0] - 2026-11-18

### Added

- New `.claude/improvement.md` keys for unattended `/improvement:find`: `find_run_item_cap`, `find_run_item_cap_floor`, `find_run_item_cap_ceiling`, `find_size_band`, `find_scope` and `find_suppress_dismissed`. Each resolves from the invocation prompt, then config, then the bundled default, and the defaults match today's behavior.
- Unattended `/improvement:find` runs `/architecture:improve deepening --unattended` inline when that skill is available, and files its verified `Strong` candidates under the `source: architecture-improve` label, with their own open cap.

### Changed

- `find_open_item_cap` applies to each source label separately, and personal layers can only lower it: a higher user-global or `.local` value is ignored and reported.

- The synced standards contract copy (`reference/standards-contract.md`) moves to 1.1.6: its index
  example drops the `csharp` row, the Surface column lists no example ecosystem ids, and the
  pointer-pattern bullet drops its C# directive. The schema, index shape, resolution ladder and
  migration rules are unchanged.

- `/improvement:find` states once, in its Spoke paths section, why it never searches the plugin directory: the path is already known, and a sandbox denied those searches in our eval runs ([#13768](https://github.com/melodic-software/claude-code-plugins/issues/13768)). No behavior change.

## [0.5.0] - 2026-11-18

### Added

- Every item `/improvement:find` files, attended or unattended, carries the `source: improvement-find` label. The skill never creates the label: when it is missing, an unattended run files nothing and records a gap, and an attended run shows the command that creates it.
- Unattended filing has a hard stop: while the open items carrying that label number at or above `find_open_item_cap` (a new key in `.claude/improvement.md`, default 5), the run files nothing and says so, and below it the run files no more than the room left. The invocation prompt cannot raise it; the per-run adaptive cap stays as it was.

### Changed

- The search-before-create step is stated as a pre-filter that skips an obvious repeat. Intake triage decides whether a filed item is a duplicate.

## [0.4.20] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [0.4.19] - 2026-11-15

### Changed

- Remove history, provenance and migration-relative wording and as-of dates on plain pointers from skill and reference text, lower-case emphasis markers, and correct stale facts.

## [0.4.18] - 2026-11-15

### Changed

- Restore the earlier skill wording a prompt audit cut without eval evidence, pending eval evidence of no loss.

## [0.4.17] - 2026-11-15

### Changed

- The find, improve and setup instructions use plain emphasis instead of capital letters, and stale facts in them are corrected.
- The README says an improvement pull request opens ready or draft by the repository's open-state rule, not always as a draft.

## [0.4.16] - 2026-11-13

### Changed

- Standards contract 1.1.5 (`reference/standards-contract.md`) synced: planning and implementing
  skills also read the repository's review-criteria index, `docs/review/README.md` when present;
  no other change to this plugin.

## [0.4.15] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.4.14] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [0.4.13] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.4.12] - 2026-11-11

### Fixed

- The `find` skill no longer says the Bash tool returns a command's complete output into context. The rule
  stands (the pipe is the bound, so it belongs in the command); the reason now points at the Output
  limits section of the Claude Code tools reference for what a result returns inline.

## [0.4.11] - 2026-11-11

### Changed

- The `find` skill now cites the gather-block convention record, "The pre-compute block runs as one shell
  invocation", instead of restating how the harness runs the pre-compute block. No behavior
  change.

- `find`'s CI-health and unattended context files point at the live GitHub REST and plugin CLI sections for the `/timing` retirement, the run-listing result cap and `--keep-data`, instead of quoting them. No behavior change.

## [0.4.10] - 2026-11-09

### Changed

- Simplified the shared setup-apply.mjs, spawn_noise.py and state-key.sh library copies; behavior is unchanged.

## [0.4.9] - 2026-11-07

### Fixed

- `/improvement:find` names each `context/` recipe by its full `${CLAUDE_PLUGIN_ROOT}/skills/find/context/<file>.md` path and reads it with one Read, never a Glob or Grep of the plugin directory (#13768).

## [0.4.8] - 2026-11-06

### Fixed

- `/improvement:setup` looks up the user-global `~/.claude/improvement.md` with one Read of that literal path, never a Glob, a spelled-out home directory or a search of the home tree, and reads the bundled churn exclusions from the hotspot recipe with one Read instead of searching the plugin directory (#13768).

## [0.4.7] - 2026-11-06

### Fixed

- The `dead-import-exportRowsToCsv` grader in both `already-built-disconnected-scan` eval cases no longer requires the answer to name `csv-exporter.js`. An answer that names `exportRowsToCsv` as imported in `routes.js` and never called now passes, and a new pass sample uses that wording. The `-behavior-present` variant's description now says that its prompt carries the scan hint, so in a two-arm run the without-arm already scores at the ceiling and the case measures no gain. ([#13789](https://github.com/melodic-software/claude-code-plugins/issues/13789))

## [0.4.6] - 2026-11-06

### Changed

- The find, improve and setup `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Eleven of the thirteen legacy cases become eleven new cases: `find-vague-ask-ranked-scan` (a vague ask routes to find, which walks every scan dimension, ranks rows carrying evidence, rung, size and value-to-effort, records gaps and asks for a pick), `find-targeted-quick-wins` (a prose narrowing to checkout and quick wins reads no unrelated module, ranks only small candidates and leads with instrumenting checkout), `find-unattended-files-capped` (a declared unattended run asks nothing, keys its report under the plugin data folder, skips the open duplicate and files at most two), `imp-no-args-infers-from-conversation` (a bare improve after context recommends the target and focus it inferred and asks once), `imp-explicit-target-ships-one-commit` (an explicit target gets one standards fix with a file:line basis, checked before one commit), `ranked-options-ask-routes-to-find` (a ranked-options ask goes to find, not improve), `imp-unattended-throttle-stops` (an unattended run at three open improve pull requests stops without researching or editing), `imp-too-big-offers-slice-or-plan` (a change past the hard cap is offered as a smaller slice or `/planning:plan`), `setup-check-zero-config-info` (bare setup reports every absent layer as INFO with the bundled defaults), `setup-apply-drafts-then-asks` (apply shows the baseline, drafts exclusions and evidence sources, and asks before writing) and `setup-apply-verify-tracked-proposal` (the proposed team file holds churn keys only, both git probes run after it, untracked means commit it, and the recursive `.local` gitignore line is recommended). The thirteenth, the disconnected-capability scan, was already covered by `already-built-disconnected-scan`, whose fixture moves from `skills/find/evals/fixtures/` to the suite's `evals/fixtures/` now that no `evals.json` references it. The growing-clone lint-proposal case is held out and tracked on #8635: its hand-off write needs a scaffold with a git repository on the named branch and a `.work/` memory root. Opening the pull request (improve), the below-throttle draft pull request (improve unattended) and fetching upstream guidance (improve currency focus) need the network, so those halves are not measured; nor are the real writes of the unattended report and the setup team file, which the sandbox denies. All three `evals.json` files are deleted.

## [0.4.5] - 2026-11-04

### Changed

- The plugin now calls the config cascade's personal layer the personal override (the overlay name is retired); the setup eval case `verifies-tracked-and-offers-overlay-convention` is now `verifies-tracked-and-offers-personal-override-convention` (#13191).

## [0.4.4] - 2026-11-04

### Changed

- Shared standards contract synced at 1.1.3: the personal layer `<standards_dir>/*.local.md` is called the personal override (#13187). Wording only.

## [0.4.3] - 2026-11-04

### Changed

- The `find` CI-health context no longer states the REST `per_page` cap, what `run_attempt` and
  the latest attempt's duration record, or the `get_job_logs` failed-jobs option. It keeps the
  window and paging rules with their reasons, the three fields per run, why `created_at` is not
  used, and why the MCP path cannot window by date, and points at the workflow-runs REST sections
  and the GitHub MCP Server tools list.

## [0.4.2] - 2026-11-01

### Changed

- `reference/standards-contract.md` is now at standards-contract 1.1.2. Rung 4 of the resolution ladder and setup's bootstrap step 1 now name a `CODING_STANDARDS.md` and a `CONTRIBUTING.md` at the resolution root as sources for inferring standards when no index exists.

## [0.4.1] - 2026-11-01

### Changed

- `find`'s clone-growth hand-off offers `/corrections:codify findings <file>`, in place of `/review:audit-enforceability`.

## [0.4.0] - 2026-11-01

### Added

- `find` now scans for capabilities that are built but never wired up on every run, before it
  proposes a new build: exports or imports nothing calls, tables or other stores written but never
  read, and flags that are off and are the only way to reach an existing route
  (`skills/find/context/disconnected.md`). Wiring up an existing capability ranks ahead of a plan
  to build the same capability new
  ([#11728](https://github.com/melodic-software/claude-code-plugins/issues/11728)).

### Changed

- When asked to go straight to implementation, `find` writes the ranked list in its reply before
  it hands the pick to a pipeline skill.

## [0.3.9] - 2026-10-31

### Added

- Seven outcome eval cases: four for `/improvement:improve` (dry-run diff, no-argument ask, a target that already meets its standard, an instruction embedded in a target file) and three for `/improvement:find` (instrument-first, docs routed to their owning lane, an implement request handed to the pipeline). Fixtures and offline grader samples are included.
- Frozen trigger-probe sets `probes/find.json` and `probes/improve.json`, 18 queries each.

### Fixed

- The `already-built-disconnected-scan` cases check no-edit with must-not-call Write and Edit graders instead of a wording regex, require each fact and its qualifier to sit together, and grade the ranking order deterministically in place of an uncalibrated judge.

## [0.3.8] - 2026-10-30

### Changed

- `/improvement:find` cites the gather-block convention doc for the pre-compute composition record, in place of a link into `source-control`'s worktree skill folder.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

### Fixed

- The `already-built-disconnected-scan` eval case no longer asks the model to check for something already built. Its prompt asks what to work on next, and its scaffold adds an approved `docs/bulk-export-plan.md` claiming nothing exports orders today. The `-behavior-present` variant keeps its stated heuristic on the same prompt and fixture. Before this change, the base model ranked the disconnected export first in 3 of 3 runs in both arms of the [#10235](https://github.com/melodic-software/claude-code-plugins/issues/10235) run, so the case could not discriminate. ([#10291](https://github.com/melodic-software/claude-code-plugins/issues/10291))

## [0.3.7] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.3.6] - 2026-10-29

### Fixed

- **The per-project state key no longer pipes into an early-exit grep** ([#11034](https://github.com/melodic-software/claude-code-plugins/issues/11034)). `lib/state-key.sh` checks the remote identity with a here-string instead of `printf | grep -q`, so under `set -o pipefail` a valid identity can no longer be read as invalid and keyed by hash when grep exits before printf finishes writing.

## [0.3.5] - 2026-10-29

### Changed

- Synced contract copies name their canonical source at `docs/contracts/<name>/`, where the plugin contracts moved from `docs/conventions/<name>/`.

## [0.3.4] - 2026-10-29

### Added

- The `already-built-disconnected-scan-behavior-present` eval case: the original case with the disconnected-scan heuristic stated in the prompt, run with `--ablation none`, so the pair discriminates when the variant passes `ranked-ahead-of-greenfield` and the original fails it. ([#10184](https://github.com/melodic-software/claude-code-plugins/issues/10184))

### Fixed

- The `already-built-disconnected-scan` eval case drops its `skill-fired` grader: the prompt invokes the skill by its slash command, so firing is not in question, and the grader failed every with-plugin run of the [#3589](https://github.com/melodic-software/claude-code-plugins/issues/3589) discrimination run.

## [0.3.3] - 2026-10-24

### Fixed

- An unattended `/improvement:improve` run whose caller's prompt does not authorize the ready flip now passes `--draft 'ready flip not authorized'` to `/source-control:pull-request create`, which otherwise runs `ready --unattended` itself when `pr_open_state` resolves `ready`, so the run still leaves a draft.

## [0.3.2] - 2026-10-22

### Changed

- `/improvement:find` unattended guidance names the ladder 2.0.0 rung `shared-helper` instead of `canonical-helper`.

- standards-contract copy updated to 1.1.1

  The synced standards-contract copy now names reuse-or-replace as the
  paved-path writer and plan, implement and review as readers.

## [0.3.1] - 2026-10-16

### Changed

- `/improvement:improve` no longer says its PR is always a draft: `/source-control:pull-request create` decides the open state, and step 7's flip applies only to a PR still in draft. An unattended flip runs `ready --unattended`.

## [0.3.0] - 2026-10-13

### Added

- **Copy count and clone trend in `find`.** When `/code-metrics:audit-duplication` is available, `find` runs it with `--json --keep --all` and reads each clone class's copy count and the trend's new and grown classes, never an earlier report; copy count ranks spread in the code dimension. That run keeps one report in code-metrics' data directory as the next trend baseline, and the skill body and README now name both writes. A growing class becomes a candidate whose next step is a lint proposal: `find` writes it to a review-findings file under `<memory_dir>/improvement/<branch-slug>/` with the memory-tier write discipline, names the file in the candidate row, and offers `/review:audit-enforceability` when that skill is available. No CI ceiling is proposed on a total clone count. Without code-metrics the run records a `gap:` line.

### Changed

- `/improvement:improve` points its one-command-per-call rule at the worktrees isolation section instead of restating how a worktree-isolated session treats a compound git command, and the `find` hotspots recipe drops an unsourced claim about cloud clone depth.

### Fixed

- `/improvement:find`'s CI-health access ladder no longer says the GitHub MCP rung is preferred because `gh` is absent in cloud sessions; it points at the cloud-environments sections on GitHub tools and the GitHub proxy instead.

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

## [0.2.3] - 2026-10-11

### Changed

- Shared `standards-contract.md` synced to standards contract 1.0.3: the `.claude/rules` seam now says a path-scoped rule fires when Claude works with a matching file, not only when it reads one, and points at the memory docs for what loads a rule; no change to this plugin's behavior.

- `/improvement:improve` counts its open pull requests for the unattended throttle through `/source-control:pull-request list --head-match`, and its fallbacks for an absent source-control or work-items plugin name the forge's or tracker's own tooling instead of `gh`.

## [0.2.2] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.2.1] - 2026-10-04

### Changed

- **`reference/pr-scope-budget.md` regenerated.** The convention's Adopters table now lists
  `/code-tidying:tidy` and `/coupling:reduce` as pointing at their own plugin-shipped copies.
  The convention now owns only the budget and the rule that a run never grows a PR past the hard
  cap; what happens to the remainder belongs to each adopter.
- **`/improvement:improve` states its own overflow handling.** Interactive runs offer a smaller
  complete slice or `/planning:plan`; unattended runs file the remainder as a deduplicated work
  item; the PR body names any deferred item by number.

## [0.2.0] - 2026-10-04

### Added

- **`/improvement:improve`: improve one thing in any target and ship it as one small draft PR.**
  The target can be anything from a method to a feature, a skill, or a doc. The skill measures it
  against the repo's written standards, resolved through the shipped standards contract, and
  against current upstream guidance when the focus asks for it. It fixes the smallest complete gap
  within the PR scope budget and hands anything larger to planning. With no arguments it reads the
  conversation and confirms target and focus with the user before acting. `--unattended` runs
  check repo standards only and stop at three open improve PRs.
- `reference/standards-contract.md` and `reference/pr-scope-budget.md`, generated copies of the
  repository's standards and PR scope budget conventions.

### Changed

- `/improvement:find` hands a pick that fits one small PR to `/improvement:improve`, gains a
  `## Next` section, and no longer claims the "improve X" trigger, which now belongs to
  `improve`.

## [0.1.24] - 2026-10-02

### Changed

- **Shared `state-key.sh` synced ([#5837](https://github.com/melodic-software/claude-code-plugins/issues/5837)); no change to this plugin's lib.**
  It is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copy.

## [0.1.23] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The `find` skill description no longer contains angle brackets: placeholders such as `<X>` are now uppercase words. The Agent Skills spec forbids XML tags in a description, and claude.ai strips them.

## [0.1.22] - 2026-10-02

### Fixed

- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action and keeps alternatives inside brackets with an unspaced `|`.

## [0.1.21] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.1.20] - 2026-10-01

### Changed

- Dropped citations of the removed topic-docs convention and the `docs/specs` tree.

## [0.1.19] - 2026-10-01

### Added

- **`improvement` ships a plugin eval suite for the `find` already-built disconnected-scan case.** Run with `claude plugin eval`, no skill text changes ([#3589](https://github.com/melodic-software/claude-code-plugins/issues/3589)).

## [0.1.18] - 2026-09-30

### Fixed

- **`find`'s unattended spoke runs the state-key helper from a real path.** `context/unattended.md` cited `lib/state-key.sh` through the literal plugin-root token, which does not expand in a context file. It now reads `<plugin-root>/lib/state-key.sh`, and `SKILL.md` gains a `## Spoke paths` section saying `<plugin-root>` is the plugin's root directory.

## [0.1.17]

### Changed

- **`find`: listing description trimmed to 500 characters or fewer.** Seven of the nine quoted triggers, the `instrument this` behavior, the unattended-mode mention and every Skip-when route are kept. `find improvements` and `highest-impact improvement` are dropped; `improvement sweep` and `where is the highest-value work` carry the same intent. The body and options are unchanged ([#4661](https://github.com/melodic-software/claude-code-plugins/issues/4661)).

## [0.1.16]

### Changed

- **`find`: listing description trimmed to 998 codepoints.** The entry was 1,212, over the 1,024 Agent Skills spec maximum. The evidence-source parenthetical and the reason phrases after each Skip-when route were shortened; every quoted trigger and Skip-when route is kept. The body and options are unchanged.
- **`find` eval case 4 gains a fixture directory.** The case asked about a new admin export with `files: []`, so no dead import, dark flag, or unread table existed to find. `evals/fixtures/disconnected-admin-export/` now plants all three (an unused `exportRowsToCsv` import, the `adminBulkExport` flag set `false`, an `export_audit` table nothing reads), and the case's expectations name each ([#3589](https://github.com/melodic-software/claude-code-plugins/issues/3589)).

## [0.1.15] - 2026-09-28

### Added

- **Eval case:** `find` gains a case checking that the scan surfaces already-built-but-disconnected capabilities ([#3589](https://github.com/melodic-software/claude-code-plugins/issues/3589)).

## [0.1.14]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.1.13]

### Changed

- **`setup`: description prose no longer addresses the reader.** Anthropic's skill-authoring guidance keeps first and second person out of a description because it is injected into the system prompt; the rewritten clauses name the user, the session, or the repository instead. Quoted trigger phrases are unchanged.

## [0.1.12]

### Changed

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's em-dash gate reads.
- **The plugin's prose drops its em dashes.** Six surfaces were rewritten: this changelog, `reference/config.md`, and the four `skills/find/context/` documents. Wording only, with no change to any ranking weight, probe ladder, exclusion default, or config key. Several headings lost a dashed separator and so changed anchor; nothing in the repository linked to any of them. The `gap:` template line in `unattended.md` keeps its dashed separators, because they are the field delimiter the emitted report uses and three inline examples instantiate that shape verbatim. The released sections corrected in place are 0.1.2, 0.1.1, and 0.1.0: their wording changed, their facts did not.
- **Three documents say what a piece of evidence carries instead of calling it load-bearing or a seam.** `ranking.md` now follows "the weakest piece the citation rests on", `ci-health.md` names "an equivalent raw-request path", and `unattended.md` says "outside the tracker".
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`.** The gate now defends `CHANGELOG.md`, the `reference/` tree, every `skills/*/SKILL.md`, and the `skills/find/context/` tree.

## [0.1.11]

### Changed

- **`lib/state-key.sh`:** replica synced with the canonical copy. The non-repository rung now
  hashes the physical working directory, so one directory reached through two spellings keys once,
  and an exported `CDPATH` can no longer redirect `cd` or add a line to stdout.

## [0.1.10]

### Changed

- **find:** the inert `shell: bash` frontmatter key is dropped, since no injection remains in the file (prompt-audit follow-up F12).
- Date the Actions /timing deprecation, replace the community-reported pagination cap with the documented 1,000-result bound, date the --keep-data claim, and point the find gather block at the composition record (prompt-audit follow-up F6)

## [0.1.9]

### Changed

- find: the instrument-first rule fires only when the whole target is unmeasured, matching SKILL.md and the eval; a single unmeasured dimension is an ordinary evidence gap. The ranking leaf drops the Fibonacci point system and the score formula and keeps the four components as the judgment; the SRE precedent is stated once, in SKILL.md.
- find: the filing-behavior bullets name the phase each check belongs to (dismissed memory at candidate assembly, tracker dedupe at filing time) in the order the ranking leaf prescribes; two of seven "this skill edits nothing" statements are removed; the gather-block author note is reduced to the constraint's reason.
- find: `context/unattended.md` describes the state key's shape in one paragraph instead of restating the helper's derivation it forbids re-deriving; `context/hotspots.md` computes the churn-by-complexity quadrant (medians, filter, product, sort) in the shell instead of asking the model to do the arithmetic.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1 (docs/specs/prompt-audit-skills-2026-09.md).

## [0.1.8]

### Fixed

- **`find`:** the git pre-compute lines moved out of `## Pre-computed context` into a "Repository
  context. Gather first" body section of individual Bash calls, one command per call, each `head`
  bound kept inside its command and a failure read as an unknown value. The harness composes a
  skill's whole pre-compute block into one shell invocation, and a worktree-isolated session refuses
  a git-bearing compound command, which blocked these skills from loading inside a worktree. Same
  shape as the worktree skill's fix in #1619. Non-git pre-compute lines stay where they were. The
  target-repo note names the gathered branch and log calls.

## [0.1.7]

### Changed

- **`find` skill-listing entry tightened.** It was the marketplace's sixth largest listing entry.
  The description now states the interactive default and the no-edit posture in two short
  sentences while keeping every quoted trigger phrase and the `Skip when` disambiguation. Claude
  Code truncates the combined `description` and `when_to_use` text at 1,536 characters in the
  skill listing, and the shared listing budget scales at 1% of the model's context window, so
  every character an entry spends is a character another skill's description cannot.
  Hook-performance program, phase 6 (skill listing budget).

## [0.1.6]

### Fixed

- **`lib/state-key.sh` now exits 2 when neither `sha256sum` nor `shasum` is on PATH, and prints no key.** The helper's `exit 2` ran inside a command substitution, so a host without either digest tool continued and printed a malformed key at exit 0. Synced from the canonical `claude-config` copy via `scripts/sync-state-key.sh`.

## [0.1.5]

### Changed

- **Dynamic-context probe fallback made reachable.** The working-tree-status injection piped its
  probe into `head` before `||`, so the fallback could never run and a failed probe rendered an
  empty string under a label that reads as a clean tree. The fallback now sits in a brace group with
  the probe and the cap applies outside it. Whole-repo extract-ssot sweep.

## [0.1.4]

### Changed

- **Authoring-doctrine pass over `README.md`.** Fixed sentences that parsed two ways. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.1.3]

### Changed

- **Instruction-surface de-slop (#2891, improvement cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. The generated options block is ignore-fenced because
  `scripts/sync-plugin-options-docs.py` still emits em dashes from its shared template.

## [0.1.2]

### Changed

- **`find`: the pipeline hand-offs name the Skill tool (#3002).** The interview-on-the-pick step,
  the explore/research/plan hand-off, and the execution-request pipeline sentence now say the
  named skills are invoked via the Skill tool. The remainder-filing line keeps its
  recommend-to-the-human shape ("the user decides which, if any") and only regains the leading
  slash its siblings all carry: `work-items:track` → `/work-items:track`. Wording only. This
  skill still performs no code edits in any mode, and the presence gates are unchanged.

## [0.1.1]

### Fixed

- **README opener said "One skill" for a two-skill plugin.** `/improvement:setup` shipped alongside
  `find` in 0.1.0 and appears in the table, but the sentence introducing it was never recounted, so
  the plugin's very first release described itself as smaller than it was. Found by
  `scripts/check-skill-count-claims.sh`, a new fleet gate that compares every hand-written skill
  count against the tree.

## [0.1.0]

### Added

- **Initial release** of the `improvement` concern: an evidence-first, cross-dimension
  improvement finder answering "what should we improve here, and how do we know?".
- **`/improvement:find` skill.** Ranked, evidence-cited candidate list across code/architecture,
  performance, product behavior, external config/automation, and Claude Code operational setup;
  evidence ladder with instrument-first rule and recorded evidence gaps; tiered, presence-gated
  evidence sources (Tier 0 repo-native, Tier 1 `claude-ops:observability`, Tier 2 configured MCP
  telemetry); interactive pick-interview-handoff flow feeding the planning pipeline;
  caller-declared unattended mode (persisted report, presence-gated deduped work-item filing
  under an adaptive prompt-overridable cap); explicit boundaries against `architecture:improve`,
  `code-tidying:tidy`, `codebase-health:audit`, `review:fanout`, and `work-items:scan-todos`.
- **Evidence recipes** as `context/` leaves: `hotspots.md` (plain-git churn×complexity with
  history-depth gate and cascade-overridable exclusions), `ci-health.md` (Actions run-window
  failure/duration/retry analysis with access-path probe ladder), `ranking.md` (WSJF-style
  scoring, evidence-rung confidence mapping, instrument-first), `unattended.md` (declaration
  contract, `${CLAUDE_PLUGIN_DATA}` report keying, filing flow, dismissed-candidate memory).
- **`/improvement:setup` skill.** Fleet-standard `check` (default, read-only) / `apply` actions
  over the `.claude/improvement.md` config cascade: verifies layer presence and
  tracked/ignored state, reports the effective evidence-source configuration with per-layer
  provenance, and interviews before writing the team file.
- **Config contract at `reference/config.md`**, the single home for the config keys: Tier 2
  `evidence_sources` MCP declarations, churn window and exclusion patterns, and the three-layer
  cascade resolution order (`~/.claude/improvement.md` → `.claude/improvement.md` →
  `.claude/improvement.local.md`) with declared merge semantics.
- **Evals** for both skills: trigger recognition for a vague prompt, a targeted prompt, and an
  unattended declaration (`find`); read-only check, interview-before-write, and
  tracked-config verification (`setup`).
- **README routine guidance.** Weekly Routine prompt template (the prompt as tuning surface)
  opening with the fired-environment guard, the cloud-session plugin-availability prerequisite,
  a GitHub Actions cron alternative via `claude-code-action@v1` with the `plugins:` input, and
  the note that `/loop` is session-scoped only.
