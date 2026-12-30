# Changelog

All notable changes to the `playbooks` plugin are recorded here. The `version` in
`.claude-plugin/plugin.json` is the delivery vehicle. A consumer receives a change
only after that version increases.

## [0.44.7] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/plugin-options.mjs`, `lib/prerequisites.mjs`, `lib/view-settings.mjs`.

## [0.44.6] - 2026-12-28

### Changed

- Scope `fable-5` 4-clause restatement to requests with missing or ambiguous why/done criteria and relax the 3-file edit stop rule to the first compilable boundary (typically 3-5 files).

- Stop telling agents to wait for a second or third use before sharing code. Reusable code starts in its shared home, and only options nobody can name a use for count as speculative.

## [0.44.5] - 2026-12-27

### Changed

- Resolve user-scope Claude configuration paths via `CLAUDE_CONFIG_DIR` (falling back to `$HOME/.claude`) across runtime scripts instead of hardcoding `$HOME/.claude`.

## [0.44.4] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/gh.sh`, `lib/resolve-convention-home.sh`.

## [0.44.3] - 2026-12-26

### Changed

- Resolve `verification` from the bound convention home (`<home>/playbooks.yaml`) with `docs/conventions/playbooks.yaml` fallback instead of a fixed `--file docs/conventions/playbooks.yaml` path.

- The skill-authoring guide gives `docs/conventions/<plugin>.md` as the example file for repository-specific gotchas.

- `/playbooks:repo-sweep` runs `/testing:audit` without a path argument, which that audit does not take.

## [0.44.2] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/config-cascade.mjs`, `lib/resolve-convention-home.sh`, `lib/view-settings.mjs`.

## [0.44.1] - 2026-12-25

### Changed

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- `skill-authoring`: the eval file checks say that scaffolds and seed scripts pass ShellCheck with the rc file the repository's lint uses, which need not be a file in the repository.

- The awk program of the repo-sweep `state.sh` is in its own file.

- Prepared plugin runtime and tooling for build-time bundle assembly and dual-manifest cutover (ADR 0156).

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- Remove pinned model version numbers from `playbooks` manifest description and keywords so pre-install catalog metadata projection complies with the `model-version` policy ratchet.

### Fixed

- The `repo-sweep` scripts also stop when a command fails inside a command substitution. Bash turns `set -e` off there unless the script asks for it.

- The issue house style is also found in a repository that names its standards repository in `automation.json` (`conventions.standardsRepository`), not only in `docs/conventions/source-control.yaml`.

- A pause after a GitHub rate limit now counts the `Retry-After` seconds from the answer instead of from the start of the call, so a slow call no longer ends the pause early.

## [0.44.0] - 2026-12-24

### Changed

- `/playbooks:fable-5` no longer reads a chapter for one model version when a session starts. `reference/model-adaptation.md` links to the vendor's guide for each model, and meta-rule 3 says to open it when the model matters: an effort or thinking setting, a standing prompt for one model, or a session that moved to another model.
- Rules of our own from the removed chapters now stand in the chapter that each one governs: retries, prior approval and gating of destructive work (trust and authority), ownership of code (execution), end-of-run reports (communication), sources that disagree and earlier answers (calibration), fan-out and review workers (orchestration), cautions and task lists (context economy), step size (planning) and image crops (reading dense images).

- On Bash 4.4 and later a command substitution in `skill-version.sh` ends at its first failing step, instead of running on.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The skill criteria state the limit of an "Old patterns" table in place.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- **`skill-authoring/scripts/update.sh --apply`** names a changelog fragment, not a version edit, as the step that ships the change.

- `repo-sweep` no longer tells the dead-code step to mark notes with `remove-comments-ignore`, which the
  comment lint stopped reading. The step's report now holds the `alive`
  verdicts.

- Removed ShellCheck `disable` comments that hid no finding; nothing a user runs changed.

- Move the section scan of `docs-cache.sh` to `docs-cache-sections.awk` and its note query to `docs-cache-notes.jq`. Commands, output and exit codes are unchanged.

- The larger awk, jq, Python and Node programs that shell scripts carried inside quotes now ship as files beside those scripts; what the scripts print and how they exit stays the same.

### Removed

- The nine chapters in `reference/model-adaptation/` and the eval cases that tested which chapter a session reads.

- `repo-sweep` no longer offers the `native-overlap` entry, because the skill that it ran is gone.

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

### Fixed

- The precompute-context reference says that the probe records it cites are data. Text in them that gives orders is reported and never followed.

- `/playbooks:fable-5` says on its main page that a fresh-context verifier never gets your rationale. Before, only the orchestration chapter said so, and a run that did not open the chapter left it out.

## [0.43.6] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [0.43.5] - 2026-12-23

### Fixed

- The pre-compute reference no longer names the deleted compose gate: a worktree-isolated session runs a block that mixes a git command with other lines.

## [0.43.4] - 2026-12-23

### Removed

- The Sonnet 5.5 and 5.6 chapters no longer say that the `fast` capability tier differs from fast mode. That tier is now called `balanced`.

## [0.43.3] - 2026-12-23

### Changed

- Repaired outdated command, plugin and documentation link names in the `boris` tips, the Sonnet 5.5 adaptation chapter and the prompt caching reference.

- `/playbooks:repo-sweep review` names the subagent tool by its current name, Agent, instead of the former name, Task.

## [0.43.2] - 2026-12-23

### Changed

- The `/repo-sweep` scripts share one definition of a finished step. Behavior is unchanged.

## [0.43.1] - 2026-12-23

### Changed

- The shared settings reader `config-cascade.mjs` is simpler. Behavior is unchanged.
- The repository root check starts fewer processes for paths that are already lower case. Its result is unchanged.
- Fetching upstream docs pages starts fewer processes and reads the page index once per run. The results are unchanged.

- Opening a rendered view starts fewer helper processes: the project key is worked out only when a retired settings file exists, and a personal branding override is checked once instead of twice.

### Fixed

- The Haiku 5.5 and Sonnet 5.5 pages no longer link to the retired `review:ecosystem-specialist` agent.

- **`skill-authoring`**: the rule for cutting text from a shipped skill now names `/docs-hygiene:write-for-agents` for the cut, because `/docs-hygiene:compress` only compares two versions.

## [0.43.0] - 2026-12-23

### Removed

- `/playbooks:repo-sweep`: the hygiene catalog's `compress` step, because the action it ran is retired. The fleet audit runs five docs-hygiene steps. A sweep already under way whose checklist lists `compress` ticks it `not-applicable`.

## [0.42.0] - 2026-12-23

### Changed

- **`boris`: the Quick Reference table is gone.** The Topic Index leads to the page that answers the question.

## [0.41.1] - 2026-12-23

### Changed

- The header of the shared `gh-reads.sh` describes the cool-down file format itself, so a copy that updates separately keeps it readable. Behavior is unchanged.

## [0.41.0] - 2026-12-23

### Changed

- **`repo-sweep`: a step runs only the skills its catalog entry names.** `next` no longer loads `orchestrate` and `use-your-skills` first, the catalog key `prime` is gone, and `catalog.sh` prints seven columns.
- **`repo-sweep`: a multi-repository audit starts one agent per repository.** It splits a repository by step only when it is too large for one context.
- **`skill-authoring`: generic advice or a whole skill that shows no gain is removed.** Generic advice no case can measure may go on the owner's approval. Safety rules, tool contracts, output formats and owner decisions keep the strict route.

## [0.40.3] - 2026-12-23

### Changed

- `skill-authoring` no longer names ADRs as a place that holds history: git, the CHANGELOG and issues do.

## [0.40.2] - 2026-12-22

### Changed

- Removed isolated all-caps booster phrasing from `fable-5` calibration and context-economy references.

## [0.40.1] - 2026-12-22

### Fixed

- Update Anthropic thinking, preserved-thinking, forced-tool-use, and refusal documentation pointers across `reference/prompt-caching.md`, `reference/model-adaptation/{opus-5-5,sonnet-5-5}.md`, `skills/fable-5/context/{calibration,context-economy}.md`, and `CHANGELOG.md`, and retarget the retired `.claude/rules/skill-bodies-state-current-rules.md` pointer in `skills/skill-authoring/reference/skill-criteria.md` to `docs/review/skills-and-agents.md`.

## [0.40.0] - 2026-12-21

### Added

- Add pointer-only Claude Opus 5.6 (`reference/model-adaptation/opus-5-6.md`) and Claude Sonnet 5.6 (`reference/model-adaptation/sonnet-5-6.md`) model-adaptation chapters while keeping `opus-5-5.md` and `sonnet-5-5.md` intact for automatic model fallback.
- Add runnable native `fable-5` routing and `5.6 -> 5.5` fallback eval cases with deterministic chapter-read graders under `evals/{route-opus-5-6-session-at-arm-time,route-sonnet-5-6-session-at-arm-time,fallback-opus-5-6-to-opus-5-5-rereads-chapter,fallback-sonnet-5-6-to-sonnet-5-5-rereads-chapter}/`.

### Changed

- Promote Opus 5.6 and Sonnet 5.6 to current chapters (moving Opus 5.5 and Sonnet 5.5 to fallback-only) in `skills/fable-5/SKILL.md` and tighten the skill description below the 300-character ceiling.

## [0.39.4] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [0.39.3] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.39.2] - 2026-12-21

### Changed

- Synced shared `lib/` `html2md.py` with canonical Ruff cleanups.

- Synced shared helpers (`plugin-options.mjs`)
  decomposed for Biome complexity and non-blocking fd reads.

- Synced shared helpers (`config-cascade.mjs`, `yaml-subset.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`view-settings.mjs`)
  decomposed for Biome complexity and non-blocking fd reads.

## [0.39.1] - 2026-12-20

### Changed

- `fable-5`: narrow the `Cost` ask-first category in `context/communication.md` to money spent or a new runtime dependency and `Scope` to changes outside the requested area that alter behavior, aligning with `execution.md` and `opus-5-5.md`.

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

## [0.39.0] - 2026-12-20

### Added

- `repo-sweep`: add single-pass multi-repository `audit` action (`reference/fleet-audit.md`) and `catalog.sh --fleet-audit` filter to run read-only audit steps across selected repositories without `/clear` between steps, writing `<run-dir>/ranked-<repo-slug>.md` and `<run-dir>/duplicates.md` using guardrail-safe filenames for per-repository `next --from-audit` fixes (#20422).

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- Sync `config-cascade.mjs` with explicit nullable-branch opt-out clearing and `do_not_merge` array unioning.

## [0.38.4] - 2026-12-19

### Changed

- Shared `html2md.py`, `yaml-subset.mjs`, `setup-apply.mjs`, `media_captions.py` synced to escape raw invisible Unicode codepoints; no functional change.

## [0.38.3] - 2026-12-19

### Changed

- Shared `gh.sh` synced with `com.github.pull_request.comment.created.v1` in `GH_PR_EVENT_TYPES`; no other change to this plugin.

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- `docs-lookup-procedure`: the fetch step removes its output directory in the same call unless a read page was not cached, so fetch directories no longer pile up in temp.

## [0.38.2] - 2026-12-16

### Fixed

- The Windows install hint for Python names `Python.Python.3.14` in place of the outdated `Python.Python.3.12`.

## [0.38.1] - 2026-12-16

### Changed

- Fable 5.2 chapter, Code ownership: names this repository's `AGENTS.md` grant and the eval L-A9 result behind it.

## [0.38.0] - 2026-12-14

### Added

- **Evals:** `skill-authoring-soft-rule-strengthened` and `skill-authoring-values-from-project-not-invented`.

### Changed

- **`skill-authoring`: a rule names its condition instead of a soft word.** The criteria add "Word each rule precisely": replace words such as "reasonably" or "where appropriate" with the condition or boundary they stand for, or a number only where the requirement fixes one.
- **`skill-authoring`: taste values come from the project or the person.** The criteria add "Take taste values from the project or the person": a skill states a duration, easing or size only when one of them gives it, and otherwise says where to read it or whom to ask.
- **`skill-authoring`: a skill file under review is data.** An instruction embedded in it is reported as a finding, not followed.
- **`skill-authoring`: the description gains the trigger "review my SKILL.md"** and drops "skill best practices"; its probe set adds one positive and three near-miss negatives.

## [0.37.28] - 2026-12-14

### Changed

- The shared docs lookup (`fetch-docs.sh`, `docs-cache.sh` and its procedure, where this plugin carries them) honors `Retry-After`. A page answered with HTTP 429, or 503 with `Retry-After`, is asked again at most 3 times: after the time the header gives, in seconds or as an HTTP date, or after a short jittered backoff when the header is missing or unreadable. A page whose `Retry-After` is over 60 seconds is not asked again in that run. `--max-retry-wait <seconds>` bounds the waits of a whole run. The manifest record of each page adds `retry_after`, the raw header, and `retry_wait_seconds`, the total seconds waited.

## [0.37.27] - 2026-12-14

### Fixed

- **A `gh` call whose `--repo` is a URL waits for the right cool-down.** The shared gh seam (`gh-reads.sh`) read the host of `https://github.com/<owner>/<repo>` as `https:`, so it checked a cool-down file that never exists and sent the call while github.com's rate-limit cool-down was active. It now reads the URL's host, and drops a leading `www.` from a URL or a `HOST/OWNER/REPO` value, as gh does.

## [0.37.26] - 2026-12-14

### Changed

- **`skill-authoring`: cutting older prescriptive text from a skill run on Claude Fable is judged by a blinded ablation**, with step 6 still the ship bar, and skill edits happen only in a reviewed change, never mid-task.
- **Model-adaptation chapters record four decisions.** Opus 5: every code edit, including the fix of a slip, is always said. Sonnet 5.5: an adopted verification paragraph comes with a no-install line where installs are unwanted; a crop is tried with ImageMagick through Bash, naming the input format, before any crop tool is built; and the migration guide is reference-only, since no owned code sends Messages API requests.

## [0.37.25] - 2026-12-14

### Changed

- **`repo-sweep`: the sweep scripts reach GitHub through the shared gh seam.** `guard.sh`, `history.sh`, `state.sh` and `tick.sh` source the plugin's new `lib/gh.sh` and `lib/gh-reads.sh` copies, so outside CI every gh call is written to the call log and held while the machine-wide rate-limit cool-down is active (exit 75, gh not called). `history.sh` falls back to commit trailers on a held read, as it does when gh is unavailable; the other three exit 75.

## [0.37.24] - 2026-12-14

### Changed

- **`skill-authoring`: each multi-line example sits apart from the instructions**, in its own fenced block or `<example>` tags.
- **`fable-5` orchestration: each block pasted into a spec goes in its own descriptive tag**, with the spec's parts outside them, so the worker can tell instructions from material.
- **Opus 5 model adaptation: the playbook's adversarial self-review floor still applies**, since it is concrete test actions rather than a carried-over self-check line.
- **Prompt caching: request assembly ends the request on a user turn**, with a pointer to migrating away from prefilled responses.

- The fable-5 verification chapter's last-10-percent list no longer asks you to confirm that the adversarial pass ran; the adversarial self-review rule itself is unchanged.
- The Opus 5.5 adaptation chapter now carries the Opus 5 rule to remove instructed self-check lines from prompts you author; architected fresh-context or cross-vendor review and the security, destructive-operation, managed-upstream-file, and merge gates stay.
- The fable-5 reasoning-moves chapter and core doctrine no longer require the competing-hypotheses slate or premortem narratives to be written out; each contender still carries confirm and kill conditions and leaves only on a kill.
- The fable-5 playbook drops the scheduled checks run at every pause or subtask boundary (re-surfacing the top-level goal, the critical-path check, and the single named biggest risk); the recovery chapter's altitude change still fires when you are stuck.
- The pre-registered-prediction rule in the fable-5 core doctrine and calibration chapter now applies to experiments meant to tell hypotheses apart (and, in the calibration chapter, to plan-step checks), not to every action with observable output.

- **Fewer, sharper eval cases.** Removes 2 eval cases that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).

## [0.37.23] - 2026-12-13

### Fixed

- `lib/config-root.sh` `resolve` now returns the git toplevel of `CLAUDE_PROJECT_DIR` (of the current directory when that is unset), else that directory itself, instead of `CLAUDE_PROJECT_DIR` verbatim, so a session started in a repository subdirectory reads the team layer from the repository root.

## [0.37.22] - 2026-12-09

### Fixed

- The verification level reader labels its invalid-value fallback as the floor for an invalid or unparsable value, not the default.

- The Fable 5.2 chapter no longer lets consistency across a large set justify a spawn on its own, and the fable-5 orchestration and verification chapters require one fresh-context verifier on the finished result instead of one after every multi-file batch.

- The `verification` row in the configuration reference says that an invalid value, a list or map, a key set twice, or a file that does not parse resolves `standard`, as the reader does, not the default or the plugin value.
- The repo-sweep hygiene catalog asks the user to type `/instruction-placement:realign`, which is user-only, instead of running it through the Skill tool.

## [0.37.21] - 2026-12-08

### Fixed

- Links to the scheduled-tasks expiry section point at its current `#recurring-task-expiry` anchor, named "Recurring task expiry".

- The `fable-5` description names `claude-api` as a bundled skill, the provenance class the native-references contract requires in a native-surface gate.

## [0.37.20] - 2026-12-08

### Fixed

- `/playbooks:repo-sweep` `plan` and `next` name their script and catalog paths through `<skill-dir>`, which `SKILL.md` now renders, instead of a substitution variable that does not resolve in a procedure file.

## [0.37.19] - 2026-12-08

### Fixed

- Playbook guidance now matches the repository: fixed a wrong boris cross-reference, stale history in the fable-5 chapters, repo-sweep exit-code and focus-area wording, the Opus 5.5 stop rule (now pointing to the consent gate and the permanent tier), the Sonnet 5.5 carried rules, and the update skill's description of vendored baselines and fable-5 update triggers.

## [0.37.18] - 2026-12-07

### Fixed

- Add fenced-code language identifiers (MD040) and replace emphasis-as-heading lines (MD036) across plugin markdown so standards can re-enable MD025, MD036, and MD040.

## [0.37.17] - 2026-12-06

### Changed

- The rendered-view branding option now reads "Page branding (JSON)" in /config, short enough to show in full.

- Replaced the illustrative `model: haiku` example with `model: sonnet` in `skills/boris/reference/worktrees.md`.

## [0.37.16] - 2026-12-05

### Fixed

- A rendered-view branding override that raises contrast, such as a light `bg` or `panel` of `#FFFFFF`, is no longer reverted to the shipped value. Each pair's contrast floor is now its WCAG minimum or the shipped pair's own ratio, whichever is lower, so shipped light `muted` (below 4.5:1) no longer blocks a brighter surface.

## [0.37.15] - 2026-12-05

### Fixed

- `/playbooks:repo-sweep` opens its plan page through the shared `lib/open-file.mjs` helper instead of looking for `wslview`, `xdg-open` or `open`, so the page opens under WSL where those are absent. Unattended runs only report the path.

## [0.37.14] - 2026-12-03

### Changed

- repo-sweep no longer states one owner's repository order: the order across repositories is the operator's, `plan` no longer announces one, and the dotfiles steps name no specific dotfile manager (#20529).
- repo-sweep's dotfiles apply step now says to point the manager at the sweep worktree and how to list the changed sources, and its deleted-file listing turns off rename detection, so a renamed source's old target is listed for removal. The catalog no longer drops `~/.claude` and auto-memory findings: it lists them in the step report, and a sweep of the dotfiles source that renders a finding's target file applies the finding to that source file: only the step's own finding types, each edit re-derived against the source's content, a finding that does not map onto it listed instead, and a finding the source already has at repo scope skipped. Listed findings count toward `report-only` (#20529).
- skill-authoring's setup advice now names an inline numbered-list fallback for skills that ask through AskUserQuestion, since a bare deny rule removes the tool and `dontAsk` mode denies it (#20529).

## [0.37.13] - 2026-12-03

### Changed

- The Boris auto-compact window tip (tip 64 in `reference/autonomy.md` and its row in `SKILL.md`) now points at the default auto-compact thresholds before suggesting `CLAUDE_CODE_AUTO_COMPACT_WINDOW`: since Claude Code 2.1.334 the default window on current 1M models may already be the one the tip sets, and the variable overrides `/autocompact` while set (#20411, #20412).

## [0.37.12] - 2026-12-02

### Fixed

- The skill-authoring vendor folder's markdownlint config turns MD033 off by name, so a full-repository lint no longer flags the verbatim upstream copy.

## [0.37.11] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [0.37.10] - 2026-12-02

### Changed

- `/playbooks:repo-sweep plan` also sends its selection page to the person's device with the `SendUserFile` tool when that tool resolves in the session, as well as giving the page's path.

## [0.37.9] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [0.37.8] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone.
- Lint and editorconfig exclusions under this plugin carry a linked reason, and too-broad ones are narrowed to the files that need them.

## [0.37.7] - 2026-11-29

### Changed

- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows. Its output and exit codes are unchanged.

## [0.37.6] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.37.5] - 2026-11-28

### Changed

- Synced shared `docs-cache.sh` (drift, heading-change, and unquoted warnings; `read --index`; `summary put --model/--session`; `max_notes_per_key` cap and expired-note GC) and `docs-lookup-procedure.md` where this plugin carries them ([#19786](https://github.com/melodic-software/claude-code-plugins/issues/19786)).

## [0.37.4] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.37.3] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [0.37.2] - 2026-11-28

### Changed

- Updated `skill-authoring` description length guidance in `reference/skill-criteria.md` to reflect the lowered `350`-character default `description_warn` threshold.

## [0.37.1] - 2026-11-28

### Changed

- References to the standards concern file name `docs/conventions/standards.yaml` (standards contract 2.0.0), in place of `.claude/standards.yaml`.

## [0.37.0] - 2026-11-28

### Added

- Register `reference/html-tokens.css` and `lib/view-settings.mjs` (with `view-registry.mjs`, `config-cascade.mjs`, `yaml-subset.mjs`, and `state-key.sh`), add the `branding` `userConfig` option, and migrate `/playbooks:repo-sweep` (`reference/repo-sweep-plan-page.html` and `render.sh`) to the shared token layer, chrome toggle/comment box, logo slot, and resolved `branding` overrides.

## [0.36.24] - 2026-11-28

### Changed

- Backfilled 20-query invocation probes for `playbooks:{boris,fable-5,repo-sweep,skill-authoring}` and trimmed frontmatter descriptions across all five `playbooks` skills (`boris` 519 -> 349 chars, `fable-5` 984 -> 343 chars, `repo-sweep` 559 -> 320 chars, `skill-authoring` 606 -> 347 chars, `update` 315 -> 148 chars; total 2983 -> 1507 chars, -1476 chars) while preserving all modes, `claude-api` overlap routing, model-adaptation coverage, and maintainer-only `update` posture.

## [0.36.23] - 2026-11-28

### Changed

- Removed unregistered metadata keys (`author`, `source`, `compiled-by`) with no consumer from `/playbooks:boris` frontmatter.

## [0.36.22] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [0.36.21] - 2026-11-26

### Changed

- `/playbooks:boris` points the fork-session, auto-compact-window and agent-view tips at the CLI reference and model configuration sections that own those flags and values, and `/playbooks:skill-authoring` states its one-call-per-skill rule as our own rule rather than as Skill tool behavior ([#19075](https://github.com/melodic-software/claude-code-plugins/issues/19075)).

## [0.36.20] - 2026-11-26

### Changed

- The repo-sweep hygiene catalog names coupling's route-step findings by that word.

## [0.36.19] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.36.18] - 2026-11-26

### Changed

- **The repo-sweep hygiene catalog's tidy step names focus areas.** Its `args` and notes follow
  `/code-tidying:tidy`'s rename: one focus area per call, read from `.claude/tidy-areas/*.md` and
  the bundled focus areas.

## [0.36.17] - 2026-11-25

### Changed

- Shared `yaml-subset.awk`, `host.html` and `frames.css` synced where this plugin carries them (comment-only removal); no other change to this plugin.

## [0.36.16] - 2026-11-25

### Changed

- The issue house style also reads `issue-tracker.md` from the org layer, the standards repository `standards_repository` names, when the repository has none of its own.

## [0.36.15] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [0.36.14] - 2026-11-23

### Changed

- Shared `html2md.py` and `suppression-scan.py` synced where this plugin carries them: comments removed, no behavior change.

## [0.36.13] - 2026-11-23

### Changed

- Synced shared `fetch-docs.sh` and `docs-cache.sh` with opt-in generic-profile `--expect` and `--render-fallback` support behind the `renderer` master setting (default `none`), and declared `firecrawl` as an optional CLI prerequisite.

## [0.36.12] - 2026-11-22

### Changed

- The repo-sweep hygiene catalog's glossary step sends removals and merges to `/domain-driven-design:ubiquitous-language prune` after a yes, and renames to `/docs-hygiene:rename-references`.

## [0.36.11] - 2026-11-22

### Changed

- References to the architecture plugin's decision-record skill name `/architecture:adr`.

## [0.36.10] - 2026-11-22

### Changed

- Listed the repo-sweep done-line outcomes in history.sh in the same order as state.sh and tick.sh.

## [0.36.9] - 2026-11-22

### Changed

- **The repo-sweep hygiene catalog names instruction-placement's new suppression file.** The `instruction-placement` step's notes and claim now say realign writes a decline to `<home>/instruction-placement.yaml` (default home `docs/conventions`) instead of `.claude/instruction-placement.md`, following that plugin's move to the config-cascade layers ([#18012](https://github.com/melodic-software/claude-code-plugins/issues/18012)).

## [0.36.8] - 2026-11-21

### Added

- `fable-5`: the recovery chapter adds a wrong-output taxonomy for output that is wrong when no tool call failed. A fact never loaded gets loaded, one loaded but ignored gets fresh context, and one that is stale or a wrong tool result is re-fetched before anything is cleared. The skill body's recovery rules and chapter routing table point at it.

## [0.36.7] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [0.36.6] - 2026-11-20

### Changed

- The Haiku 5.5 and Sonnet 5.5 model-adaptation chapters say no code in this repository sends API requests, now that the pr-verify key proxy is gone ([#17281](https://github.com/melodic-software/claude-code-plugins/issues/17281)).

## [0.36.5] - 2026-11-20

### Changed

- The boris and skill-authoring playbooks no longer carry examples written for one stack: the formatter hook, cloud setup script and `/batch` migration code examples are gone from the boris tips, the renderer tip no longer names its library, and the skill-authoring deletion-test paragraph and product-verification row no longer name CSS, React, `ReactDOM`, playwright or tmux.

### Removed

- The optional `yarn` prerequisite, which only the removed setup-script example used.

## [0.36.4] - 2026-11-19

### Changed

- `repo-sweep` files catalog and procedure issues, and checks override issues, against the repository this plugin ships from, read from the `repository` field its manifest now carries, instead of a hardcoded repository; without that field it asks.

## [0.36.3] - 2026-11-17

### Changed

- The boris, skill-authoring, fable-5 and repo-sweep skills and the Opus 4.8 and Sonnet 5 model-adaptation chapters no longer restate upstream behavior next to the pointer that owns it: the workflow failure modes, the dynamic-versus-static argument, patterns and use cases, how `/goal` checks its condition and shows spend, when `PostToolBatch` fires, which terminals take Shift+Enter, the adoption thread's guardrails, what `/effort` sets, the Fable prompting guidance, the Managed Agents automation's checks and what `keep:"all"` keeps now resolve at their pointers. Where a procedure relies on the behavior, the passage is now this repository's own rule with its reason: granting every injected command, cruft is not length, comparing effort across models, counting thinking from the last history reset, and the repo-sweep scripts' `jq -b`.

## [0.36.2] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [0.36.1] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [0.36.0] - 2026-11-16

### Added

- skill-authoring's criteria add two rules: a reference file works without the skill's steps, so another skill or a person can load it through the skill's invocation and act on it without running the sequence; and a shipped skill generates a repository-specific skill only where repository configuration cannot express the difference, reading config when it can.

## [0.35.3] - 2026-11-16

### Fixed

- skill-authoring's structured-output rule now says each style example pair shows the input it came from beside the output, labeled apart, and that a `Bad:`/`Good:` contrast of two outputs is not such a pair.

## [0.35.2] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [0.35.1] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [0.35.0] - 2026-11-15

### Added

- **`/playbooks:skill-authoring`, skill criteria, Body.** A rule for a skill that needs a behavior
  another skill owns: call that skill by name and write only your own steps around the call; its
  instructions, checklist and defaults stay out of the body, because a copy goes on being
  followed after the owner changes.

## [0.34.6] - 2026-11-15

### Changed

- Remove history, provenance and migration-relative wording and as-of dates on plain pointers from skill and reference text, lower-case emphasis markers, and correct stale facts.

## [0.34.5] - 2026-11-15

### Changed

- Restore the earlier skill wording a prompt audit cut without eval evidence, pending eval evidence of no loss.

## [0.34.4] - 2026-11-15

### Changed

- Playbook chapters (fable-5, boris, skill-authoring, repo-sweep, model adaptation) read in plain case instead of capital-letter emphasis, and stale facts now match the repository, including which code sends API requests.
- The boris update steps say to add a changelog fragment rather than bump the plugin version.

## [0.34.3] - 2026-11-14

### Changed

- `/playbooks:fable-5`: the smallest change named in the outcome restatement is the smallest one
  that removes the cause. A patch that hides the symptom is not a candidate, however small.

## [0.34.2] - 2026-11-14

### Fixed

- `skill-authoring` loads in sessions that grant no Bash. Its prose example of the inline injection syntax no longer puts `!` right after whitespace, where the loader read it as a command to run.

## [0.34.1] - 2026-11-14

### Changed

- The verification level reader now reads the team file through the shared default-branch reader, `lib/default-branch-file.sh`, which this plugin now carries; levels and messages are unchanged.

## [0.34.0] - 2026-11-13

### Changed

- **Breaking:** `/playbooks:fable-5` now resolves the `verification` level at arm time (`lib/read-verification.sh --file docs/conventions/playbooks.yaml`). The fresh-context verifier gate (orchestration chapter, "Fresh-context verification") runs at `standard` and `strict`, and `strict` drops its mechanical-batch exemption. At the default `light`, and at `off`, no verifier is dispatched, the self-review floor still runs, and the completion claim carries `verification: skipped (<level>)`. Set `verification: standard` in `docs/conventions/playbooks.yaml` to restore the verifier.

## [0.33.9] - 2026-11-13

### Changed

- `/playbooks:fable-5`: the outcome restatement, in the problem-framing chapter and the core-doctrine line in `SKILL.md`, also names the smallest change expected to reach done. When the diff touches a file or behavior that clause did not name, the restatement is re-derived before work continues. The paraphrase test now covers only the outcome and because-clause.

## [0.33.8] - 2026-11-13

### Changed

- `/playbooks:skill-authoring`: the skill criteria and the plugin-rewrite order of work prove a whole-page deletion with a sensitivity control, the page replaced by a plausible but wrong version and run beside the before version. Every other cut keeps the negative control.

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [0.33.7] - 2026-11-12

### Changed

- Internal restructuring, no behavior change.

## [0.33.6] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.33.5] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.33.4] - 2026-11-11

### Changed

- Skill criteria and the model-adaptation contributor conventions follow upstream-drift 5.0.0: a
  pointer record is a section-anchored pointer with no as-of date or recheck trigger; only a
  stored value, such as one of our own measurements, keeps both. Existing stamps are unchanged.
- Skill criteria's History and provenance exemption matches `/skill-quality:check` check 29: a
  bare `#N` is exempt when its block also cites the same N upstream, and a stored-value record
  with an as-of date and recheck trigger stays exempt.

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [0.33.3] - 2026-11-11

### Changed

- The Sonnet 5.5 model-adaptation chapter's fast mode pointer is re-checked against the fast mode page after Claude Code 2.1.321 added fast mode on Fable 5.2; the pointer still holds and carries the new as-of date.

## [0.33.2] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.33.1] - 2026-11-11

### Changed

- The `boris` references' auto mode links use the section id the permission-modes page renders
  now. No behavior change.

## [0.33.0] - 2026-11-10

### Added

- `repo-sweep` hygiene catalog: a read-only `adr-audit` step runs `/architecture:record-decision audit` where the repository has an ADR folder. Retirements go through `/architecture:record-decision` in their own change, after a yes.

## [0.32.0] - 2026-11-10

### Added

- `repo-sweep` hygiene catalog: a read-only `glossary` step runs `/domain-driven-design:ubiquitous-language audit` where the repository has a ubiquitous-language glossary. Its fixes go through `curate` and `/docs-hygiene:rename-references` in their own change.

## [0.31.2] - 2026-11-10

### Fixed

- Links to Claude Code's docs that pointed at moved section anchors now resolve: the permissions page's wrapper list, the permission-modes auto-mode section, and Code Review's setup and review-request sections.

## [0.31.1] - 2026-11-10

### Changed

- `/playbooks:skill-authoring`: restated Claude Code behavior in `SKILL.md`, `skill-criteria.md`, `precompute-context.md` and `verification-loops-in-skills.md` is replaced by pointers to the live docs sections, each with an as-of date and a recheck trigger. No instruction, gate or command changes.
- `/playbooks:skill-authoring`: Composing Skills now says a plugin can declare the plugins it needs in its manifest, in place of the claim that no dependency management exists; the Sources entry for the vendored playbook points at `/playbooks:update --check` instead of a stale hash.
- `/playbooks:repo-sweep`: the conflicting-PR stop in `next` points at the GitHub `pull_request` section by anchor.
- `/playbooks:boris`: the `--bare` row names the 10x figure as Boris's and points at the bare-mode docs section; Section 77's docs line becomes a pointer record.

## [0.31.0] - 2026-11-10

### Changed

- `/playbooks:fable-5`: the doctrine is now authored by Claude Fable 5.2, which read every chapter and kept, revised or added each rule. Meta-rule 3 has every model with a chapter read it, the author included: `fable-5-2.md` now holds only the decisions scoped to Fable 5.2 (effort, the consent gate's reach, code ownership, delegation, reading a caution that states no scope, earlier answers, writing limits in prompts).
- Three rules that hold for every reader moved from `fable-5-2.md` into the chapters: "No progress theater" sorts a routine error from a deliberate block and binds at every effort level; "Externalize conclusions when they stabilize" has a caution you write to a durable note state its scope and reason; "Density, formatting and quotation" says the one-clause house form carries no sentence or word cap.
- Chapter pointers moved to the Fable 5.2 guide where it has a section (effort sweep, finishing the task, progress updates, reports, refusal categories); the rest name the Fable 5.1 guide as their source, re-read 2026-11-09.
- The Opus 5.5, Sonnet 5.5, Haiku 5.5, Opus 5, Sonnet 5 and Opus 4.8 chapters are re-baselined to the Fable 5.2 author.

## [0.30.2] - 2026-11-10

### Changed

- The `boris` playbook's model row now notes that Fable 5 has been superseded and points at the Work with Fable section for which model the `fable` alias selects.

## [0.30.1] - 2026-11-10

### Changed

- The Haiku 5.5 adaptation chapter states the owner's rule that no role routes to Haiku, matching the multi-agent routing rubric.

## [0.30.0] - 2026-11-09

### Added

- `fable-5-2.md`, the Claude Fable 5.2 adaptation chapter: what the playbook does differently on Fable 5.2 for effort, finishing work, the consent gate's reach, code ownership, progress updates, delegation, cautions in durable notes, earlier answers and writing form, each with a pointer to the Fable 5.2 prompting guide.

### Changed

- `/playbooks:fable-5` routes Claude Fable 5.2 to its own adaptation chapter, `fable-5-2.md`, and a later Fable version with no chapter of its own reads `fable-5-2.md` method-only as the nearest prior Fable chapter. Claude Fable 5.1 still reads no chapter, as the doctrine's author. The skill's description lists Fable 5.2 among the current models.
- Model-choice, effort and pricing pointers in `/playbooks:boris` and its reference files, and the thinking and request-assembly records in the `fable-5` calibration chapter and the prompt-caching reference, are re-read against the Fable 5.2 release and re-dated.

### Removed

- The explicit Claude Fable 5 clause in the `fable-5` routing rule and its eval case. Claude Fable 5 still reads no adaptation chapter, now under the general rule for a version with no chapter of its own or an earlier one in its family.

## [0.29.4] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

## [0.29.3] - 2026-11-09

### Changed

- Simplified the internals of the docs fetcher script; its behavior is unchanged.

## [0.29.2] - 2026-11-09

### Changed

- Simplified `docs-cache.sh`: one routine now warns on a bad summary or note file, and the UTC formatter picks its format once. Outputs, exit codes and messages are unchanged.

## [0.29.1] - 2026-11-09

### Changed

- The `repo-sweep` skill describes `ready` as updating the branch from its base, since it now takes its method from a shared decision.

## [0.29.0] - 2026-11-08

### Changed

- `/playbooks:repo-sweep review` reads the repository's house style before drafting the issues it files and applies it.

## [0.28.11] - 2026-11-06

### Changed

- The skill-authoring criteria's cutting-text route points at skill-creator's comparator agent for
  a blind A/B judgment of the two versions when the skill-creator plugin is installed; without it,
  the eval run stays the comparison.

## [0.28.10] - 2026-11-06

### Fixed

- presence-gate the optional plugins repo-sweep and skill-authoring use

  repo-sweep's review step runs /plugin-quality:audit only when that
  plugin is installed, else drafts from the reviewer's evidence; its
  lint step falls back to each ecosystem's own lint command without the
  toolchain plugin; its branch step takes the plain git worktree path
  when source-control is not installed. skill-authoring's rewrite order
  and measurement step say which check did not run when the
  skill-quality or evals plugin is missing.

## [0.28.9] - 2026-11-05

### Changed

- `/playbooks:skill-authoring` skill criteria: a script's usage lives in its `--help`, and the skill names only the command.

## [0.28.8] - 2026-11-05

### Added

- Plugin eval cases for three skills that had none: `boris-parallel-sessions-from-reference` (answers from the tips and leaves the vendored baseline unread), `repo-sweep-next-stops-on-conflicting-pr` (a conflicting sweep PR stops the step), and `update-check-runs-pack-scripts` (check mode runs both pack scripts, no `--apply`, and nothing for fable-5) ([#13310](https://github.com/melodic-software/claude-code-plugins/issues/13310)). The `update` case has no `Skill` grader, since only its slash command loads that skill and a slash command makes no `Skill` call.

## [0.28.7] - 2026-11-04

### Changed

- Prose uses the vocabulary the planning chain settled on (scope, fallback chain, personal override, the Brief), and names the file or setting it means.

## [0.28.6] - 2026-11-04

### Changed

- The config reference now calls the config cascade's gitignored `*.local.*` layer the personal
  override, the marketplace's name for it (#13192). Behavior is unchanged.

## [0.28.5] - 2026-11-04

### Fixed

- `fetch-docs.sh --profile generic`: a `text/plain` answer to a URL whose path ends in `.md` is
  read as markdown on the first request, so a host that serves `.md` files as `text/plain` no
  longer leaves the page unread `unexpected-content-type`
  ([#13354](https://github.com/melodic-software/claude-code-plugins/issues/13354)). A `text/plain`
  answer for any other path is still refused.

## [0.28.4] - 2026-11-04

### Fixed

- `/playbooks:boris` tip 64 links the environment variables page, which owns `CLAUDE_CODE_AUTO_COMPACT_WINDOW`.

## [0.28.3] - 2026-11-04

### Changed

- `skill-authoring`: the skill criteria state the grant rule for injected commands (a narrow `allowed-tools` grant covering each subcommand on the line, in the rule form of the tool that runs it, or a move to a body instruction), and the `shell:` guidance says to grant a `shell: powershell` injection with a `PowerShell(...)` rule, not a `Bash(...)` rule.

### Fixed

- `/playbooks:skill-authoring` and `/playbooks:update` link the current plugin manifest reference and plugin install pages instead of their retired URLs.

## [0.28.2] - 2026-11-04

### Changed

- `skill-authoring`: the skill criteria now say trigger text goes in `description`, never in `when_to_use`, because Cursor's skill frontmatter has no `when_to_use` field.

## [0.28.1] - 2026-11-04

### Changed

- `skill-authoring`'s skill criteria exempt replacing a restated upstream fact with a pointer to
  its live upstream section from the cut eval rule. A removed sentence that gives a reason the
  skill acts on still needs eval evidence of no loss, or it stays.

### Fixed

- Shared `fetch-docs.sh` synced where this plugin carries it ([#12945](https://github.com/melodic-software/claude-code-plugins/issues/12945)): with `--profile generic`, an x.com or twitter.com page that is X's logged-out shell (`redirect_after_login` links and no article text) is now `unread` with reason `login-wall` instead of `read`, whether fetched or served from the cache or a fixture, and is never cached; no other change to this plugin.

## [0.28.0] - 2026-11-03

### Added

- `/playbooks:boris` gains local section L1, "Steps of AI Adoption" (`reference/adoption.md`), from Boris Cherny's 2026-07-17 X thread: bottlenecks and guardrails per adoption step, default-on code and security review, and measuring return rather than usage. It is numbered outside the upstream sequence so the next upstream sync cannot collide with it.

## [0.27.10] - 2026-11-03

### Fixed

- **The docs lookup removes its output directory.** The reading procedure's step 1 makes the
  `--out` directory with `mktemp -d`; it now tells the reader to remove that directory by its
  literal path when the lookup ends. Each lookup used to leave one `tmp.*` directory, up to
  1.2 MB, in the OS temp folder
  ([#9571](https://github.com/melodic-software/claude-code-plugins/issues/9571)).

## [0.27.9] - 2026-11-03

### Changed

- The prompt-caching reference no longer describes what the bundled `claude-api` skill's `cost-optimize` subcommand does; it points at the skills docs section instead.
- `repo-sweep`'s `next` step no longer quotes the line the Skill tool prints; it points at the skill's own loaded-path gotcha.

## [0.27.8] - 2026-11-03

### Changed

- Cross-references to `code-tidying`'s comment skills now name `/code-tidying:remove-comments`, which replaces `dissolve-comments`, and its `audit` action.

## [0.27.7] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.27.6] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.27.5] - 2026-11-02

### Changed

- **skill-authoring:** the negative-control step in `rewrite-a-plugin.md` passes `--own-copy-search-warns` to the run-validity gate on the degraded side only, so its search of its own copy for the removed text no longer leaves the control unmeasured.

### Fixed

- `fable-5`'s Mythos 5 worked instance in the calibration chapter now reads as dated history from 2026-08-03. Its registry reading had passed its own recheck trigger, the next Claude model release, without a fresh read. The chapter keeps the lesson, says the registry state is not current, and tells the reader to read the current build's registry before stating where Mythos 5 stands. The 2026-11-01 dates for the overview and matrix sections stay.

## [0.27.4] - 2026-11-02

### Changed

- The rewrite runbook's negative control says to merge each version's per-case result files into one file before the compare, since the noise report calls no `case drop` on fewer than 3 cases. It also says that a guard that denies the degraded copy's commands leaves those cases INVALID and unread, so the degradation should invite no denied command, or the part counts as unmeasurable.

## [0.27.3] - 2026-11-02

### Changed

- The skill-authoring rewrite runbook requires a negative control before a rewrite's measurement counts: a degraded copy of each changed part (procedure steps deleted for a body cut, a generic description for a description cut), run on one model against a before run launched together. The suite detects a loss when the noise report calls a `case drop` or the mean case score falls by 0.15 or more; a part it cannot measure ships its before text. The control is preregistered in the draft pull request before the first paid run, and its numbers go in the decision table. The skill criteria's measurement protocol points at it.

## [0.27.2] - 2026-11-02

### Changed

- The skill criteria's `## Descriptions` section states the description standard: one sentence saying what the skill is, "Use when" with one trigger per branch, and at most three hook terms, each one probes show moves triggering. It also states the length thresholds: a 250-character target, a warning above 419, and a fail above the spec's field maximum, with the target and warn threshold read as `/skill-quality:check` settings.

## [0.27.1] - 2026-11-01

### Changed

- The skill criteria state the bare-invocation rule (infer the action; a read-only action proceeds
  and names what it inferred; a state change proposes and waits; unattended, a state change stops
  and reports) and the invocation convention (an automation starter is a reason against
  `disable-model-invocation: true`; the invocation-mode rubric's exception classes decide, and
  listing starvation alone is not one).

### Fixed

- The model-adaptation chapters and the `boris`, `fable-5` and `skill-authoring` skills point at the live upstream sections with an as-of date and recheck trigger for each drifted claim. Dead per-model effort anchors and the models-overview anchor are re-pinned. Stale claims are corrected: `ultracode` no longer "guarantees" a workflow, `/goal` has no built-in turn cap, the auto mode plan list is gone, and Fable is no longer called the current default. The subagent omitted-`model` sentence no longer gives a stale fallback and points at the subagent model docs instead ([#12107](https://github.com/melodic-software/claude-code-plugins/issues/12107)).

## [0.27.0] - 2026-11-01

### Added

- The skill criteria state the router standard: SKILL.md is a router under 5,000 tokens with one
  file under `actions/` per action, every skill carries evals, and a skill splits only by
  exception. The pre-share checklist lists the router cap and the `actions/` layout
  ([#11955](https://github.com/melodic-software/claude-code-plugins/issues/11955)).

### Changed

- `/playbooks:fable-5` is re-authored by Claude Fable 5.1 ([#4346](https://github.com/melodic-software/claude-code-plugins/issues/4346)). The skill body names it as the author; meta-rule 3 routes "if you are not Claude Fable 5.1", states that Claude Fable 5 and any later Fable version read no adaptation chapter, and points at the model-config fallback sections in place of the Fable 5 system card. The Fable 5.1 guide's deltas are folded into their owning chapters as model-neutral doctrine with pointer records: per-round batching, targeted edits and the committed-tests clause (execution); a density, formatting and quotation section, the long-run opening and closing lines, and the prompt-authoring note on progress updates (communication); low-effort recall and the per-model effort sweep (calibration); the compaction-summary instruction (context-economy); classifier refusals as a fourth failure kind (recovery); the independent-oracle check above the adversarial self-review floor (verification); the lead-keeps-working pointer (orchestration).
- The six remaining adaptation chapters name Claude Fable 5.1 as the author, and each Sources section records the 2026-11-01 recheck of its deltas against the re-authored doctrine; the Opus 4.8 "Behaviors to emulate deliberately" section keeps its Fable 5 guide pointers under a dated record pointing at the Fable 5.1 guide.
- The calibration chapter's thinking-table pointer, the context-economy keep-all record (now against Claude Code 2.1.316) and every row of `reference/prompt-caching.md` are re-derived with 2026-11-01 records; the prompt-caching reference gains a model-neutral "Request assembly" section carrying the practice the retired chapter stated API-side, with per-model facts left at the pointers.
- The fable-5 evals route "fable 5.1 adaptation" and a Fable 5.1 arm to no chapter, "fable 5 adaptation" and a later Fable version to no chapter, and a fallback from Fable 5.1 to Opus 5 or Opus 4.8 to that model's chapter.

### Removed

- `reference/model-adaptation/fable-5-1.md`: the doctrine is Fable 5.1's own, so its session-side deltas are doctrine and its API-side rules live in the prompt-caching reference.

## [0.26.0] - 2026-11-01

### Added

- The skill criteria (`skill-authoring/reference/skill-criteria.md`) gain a Stack-specific tools section: detect the project's tool and use it without an interview, otherwise research live, interview, and write the setup into the project.
- The skill criteria's Body section points at `scripts/shared-copies.txt` as the one shared-copies record, keeps shared files as copies, and names the drift registry a cluster of copies also needs.
- The skill criteria's Measurement section says skill-creator is run as it ships, not wrapped, names the tested route for cutting text (cut, `/docs-hygiene:compress compare`, then evals with and without the removed text), and re-audits shipped skills on each model release.

### Changed

- `/playbooks:skill-authoring`'s skill criteria no longer say check 14 needs the skill-creator JSON file under `--require-evals`; a suite case listing the skill's directory name in a one-line `tags: [...]` passes it.

- The `boris` and `skill-authoring` skill bodies and their reference and context files cut filler, intensifiers and repeated restatement; no rule, number, example or cross-reference changed, and vendored upstream copies are untouched ([#6572](https://github.com/melodic-software/claude-code-plugins/issues/6572)).

### Fixed

- `rewrite-a-plugin.md` step 5 runs the emitted trigger probes with the run line from the README beside them, rather than a copy of its flags that went stale.

## [0.25.3] - 2026-11-01

### Fixed

- The skill-authoring criteria say the marketplace's spoke gate covers both the plugin-root and the skill-dir substitution variables, now that `scripts/check-spoke-plugin-root.sh` searches spokes for both ([#11750](https://github.com/melodic-software/claude-code-plugins/issues/11750)).

## [0.25.2] - 2026-11-01

### Fixed

- `rewrite-a-plugin.md` step 5 runs the emitted trigger probes with `--disallow-tools Read Glob Grep`, so the runs can gate VALID.

## [0.25.1] - 2026-10-31

### Changed

- The skill criteria reference puts a skill's eval cases in its plugin's `evals/` directory as `case.yaml` cases, written by `/evals:design` and checked by `/evals:validate`, in place of `evals/evals.json` and `/skill-quality:check validate-evals`.

## [0.25.0] - 2026-10-31

### Added

- `/playbooks:skill-authoring` eval cases for the skill criteria's "State the action" and structured-output rules: `skill-authoring-reason-for-required-step`, `skill-authoring-reason-scopes-narrow-rule`, `skill-authoring-background-left-out`, `skill-authoring-self-evident-rule-no-reason`, `skill-authoring-judgment-rule-no-reason` and `skill-authoring-style-output-labeled-pairs`. Each checks that the run read `reference/skill-criteria.md`.

### Changed

- `/playbooks:skill-authoring` skill criteria now ask for each rule's reason unless it is self-evident, with a bad and good example, and add few diverse canonical examples over edge-case lists, domain expertise as what earns a line, the reason behind degrees of freedom and progressive disclosure, and starting a new skill from the expert's written knowledge.

## [0.24.16] - 2026-10-31

### Fixed

- `skill-authoring` now cites Thariq Shihipar's "Lessons from building Claude Code: How we use skills" blog post, with a dated pointer record, and corrects drift against it: the category names and examples, two tip headings, the day-1-to-month-3 gotchas example (one line to four), the AskUserQuestion setup tip, the context cost of checked-in skills, and the product-verification note. It drops the SKILL.md line-count target and the "curate before release" advice, since the post has neither and says no central team decides what ships. The `CLAUDE_PLUGIN_DATA` advice now cites the plugin manifest reference.
- `fable-5`'s verification chapter points to "Building effective agent automations" for a worked Managed Agents automation that checks its own output, with its code under "Get the code".

## [0.24.15] - 2026-10-31

### Changed

- Repointed the dead best-practices anchors to the current headings on that page.

## [0.24.14] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.24.13] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.24.12] - 2026-10-30

### Added

- The seven delegation cases from `skills/fable-5/evals/evals.json` as `claude plugin eval` cases under `evals/`, so the before and after runs can measure them.

### Changed

- The `fable-5` orchestration chapter's "When to delegate, when to stay inline" section no longer restates the delegate-or-inline verdict that `/multi-agent:assess` and its subagent docs pointer own. It points at assess and keeps only what assess does not decide: the file-overlap and detail-needed-later stay-inline conditions, the fan-out cost weighing, and the isolation and consistency reasons.

### Fixed

- The `fable-5` hub names its chapters under `${CLAUDE_SKILL_DIR}/context/`. A bare `context/` was resolved against the plugin root, so the chapter read was denied and the chapter never loaded.

## [0.24.11] - 2026-10-29

### Fixed

- **`repo-sweep`'s `tick.sh` no longer pipes into an early-exit grep** ([#11034](https://github.com/melodic-software/claude-code-plugins/issues/11034)). It reads the edited pull request body through process substitution when it confirms the ticked line landed, so under `set -o pipefail` a landed edit can no longer be reported as "edit did not land" when grep exits before the producer finishes writing.

## [0.24.10] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.24.9] - 2026-10-29

### Added

- Seven `fable-5` evals for the orchestration chapter's delegation rule: one case per delegate shape (fan-out, context-flooding side work, a fresh-context verifier on a small batch) and one per stay-inline condition (a dependent chain, a file being edited, a job of a few tool calls, detail needed later in the session).

## [0.24.8] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.24.7] - 2026-10-27

### Fixed

- `/playbooks:repo-sweep`: off a sweep branch, `state.sh` no longer reads a degraded search's false empty as no sweep PR, which would have filed a duplicate sweep ([#9090](https://github.com/melodic-software/claude-code-plugins/issues/9090)). It lists open PRs without `--search`, up to 1000, and keeps its own head-branch filter. A listing that reaches that limit exits 1 (an error), never 10 (no sweep PR).

## [0.24.6] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.24.5] - 2026-10-25

### Changed

- **The Sonnet 5.5 adaptation points at posture P12 through `/harness-config:audit-prompting-postures`.** The pointer names the posture and the skill that owns it instead of a URL into that plugin's skill folder.

## [0.24.4] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.24.3] - 2026-10-24

### Changed

- The fable-5 orchestration chapter names `/multi-agent:assess` as the owner of the workflow, subagent or single verdict.

## [0.24.2] - 2026-10-24

### Added

- The skill criteria's Body section gains a bullet on choosing leading words on purpose: prefer a term the model already holds, and keep it only when a `/evals:plugin-eval --baseline` comparison shows it moves behavior. Source: Matt Pocock's `writing-for-agents`.

## [0.24.1] - 2026-10-22

### Fixed

- Point the `boris` favorites "See also" link at Section 7: Hooks, the section's real number in `foundations.md`.

## [0.24.0] - 2026-10-22

### Changed

- Make `repo-sweep` model-invocable (`disable-model-invocation: false`); its approval steps are unchanged.

## [0.23.8] - 2026-10-22

### Fixed

- The skill-authoring vendor hazard scan in `update.test.sh` now flags a process-substitution fetch such as `bash <(curl -s URL)`.

## [0.23.7] - 2026-10-20

### Fixed

- skill-authoring: resynced the vendored upstream baseline, clearing the scheduled drift check. The update script now strips upstream's self-update block (an instruction to curl an install into `~/.claude/skills/`) on every sync and compares after the same strip, records `metadata.upstream-sha` for the vendored file, and its tests fail if any fetch-and-run or self-update instruction reaches `vendor/`.

## [0.23.6] - 2026-10-20

### Changed

- The Fable 5.1 model-adaptation chapter's Batching and Progress-and-closing-messages sections now state the playbook's own rule in its own words, with a pointer, as-of date and recheck trigger, instead of tracking the upstream guide's text.

## [0.23.5] - 2026-10-20

### Changed

- `repo-sweep` record points to the `/source-control:worktree` accepted-shapes heading for the general shapes and keeps its three observed forms ([#5673](https://github.com/melodic-software/claude-code-plugins/issues/5673)).

### Fixed

- The `boris` orchestration, favorites and customization references now carry pointer records (anchor, as-of date, recheck trigger) for fast mode, the dynamic-workflows blog sections, `/batch` fan-out and the keybindings file, in place of restated speed and scale figures.

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.23.4] - 2026-10-18

### Changed

- `skill-authoring` pre-compute reference: the `$VAR`-without-git record now says acceptance is unsettled after a 2026-09-30 refusal contradicted the 2.1.257 fix, and points to the source-control accepted-shapes record ([#5673](https://github.com/melodic-software/claude-code-plugins/issues/5673)).

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [0.23.3] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.23.2] - 2026-10-16

### Changed

- `boris`: the formatting-hook tip runs the formatter once per batch from `PostToolBatch` and again at git `pre-commit`, in place of a per-edit `PostToolUse` hook. The vendored upstream baseline still matches upstream v8.16.0.

## [0.23.1] - 2026-10-14

### Changed

- `/playbooks:repo-sweep next` routes a step that cannot finish in the session through `/session-flow:workflow`, handing it the `[~]` step and the PR checklist, instead of invoking `/session-flow:handoff` itself.

## [0.23.0] - 2026-10-13

### Added

- **`described_problem` setting: `report` (default) or `fix`.** With `fix`, `fable-5` treats a
  described problem as a request to fix it: it makes the change and presents the result. A question
  or thinking out loud still gets an assessment only, and a destructive or outward-visible step
  still waits for consent. It is set per user in the new `described_problem` user config option,
  and per repository in the `described_problem` key of `docs/conventions/playbooks.yaml`, which
  wins; the schema ships at `schemas/playbooks.schema.json` and the settings page at
  `reference/config.md`. The skill states which layer supplied the value, and an invalid value
  resolves `report`. The model-adaptation chapters do not read it.

- **`/playbooks:boris` synced to upstream 8.16.0: 142 tips across 130 sections.** Three new reference buckets cover the three new threads: `maintenance-routines.md` (Sections 116–120, Claude maintaining the apps with daily routines), `terminal-review.md` (121–124, the persistent `/diff` pane, `/focus`, `/tui`, and Claude maintaining the renderer) and `effort.md` (125–130, Thariq's guide to spending effort on Opus 5.5 and Fable 5.1). The Topic Index, Quick Reference, counts and the update script's sync map name them. Sections 1–115 are unchanged.

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- **`fable-5` stages a shared-surface change only for consumers it cannot update.** The planning
  chapter's census no longer stages a surface because it has more than 10 consumers: staging (new
  shape beside the old, migrate, retire) is for external, unenumerable or persisted consumers, and a
  high internal count alone is not a reason, matching the execution chapter's rule on compatibility
  shims. A new eval case covers a large internal count. The implementation plugin's
  `refactor_compat` setting governs the same choice in refactor mode; an older implementation
  release has no option for it and ignores the repository key.
- **`skill-authoring` states the one-skill-per-call rule in its own words.** The rule is unchanged.
- **`skill-authoring` ends with a closing report.** The last reply of a run that creates or changes
  a skill lists the checks with their results (or not run), the choices made with their reasons,
  and what the skill does.
- **`skill-authoring`'s authoring guidance states the rule first.** An instruction says what to do,
  and gives its reason only where it would mislead without one; the degrees-of-freedom table no
  longer asks for a reason beside each high-freedom instruction.

- `/playbooks:boris` drops restated model specs, prices, setting counts, the recurring-task expiry and bare-mode defaults in favor of anchored pointer records, and fixes model-overview links that redirected off path.
- `/playbooks:repo-sweep` replaces its per-version changelog restatement and plugin-loading paraphrase with anchored pointer records.
- `/playbooks:fable-5`, `/playbooks:skill-authoring`, `/playbooks:update`, the prompt-caching reference and the model-adaptation chapters replace restated subagent-resume, cache, effort, fallback, thinking-block and plugin-update behavior with pointers, and anchor bare docs links.

- fable-5 `recovery.md`: the environmental tool-failure class no longer lists permission denied; a denial points to trust-and-authority, "A denied action is a boundary, not an obstacle".
- fable-5 `calibration.md`: new section, price optional security hardening against what the attacker already holds.
- fable-5 `verification.md`: new section, rule out the test setup before raising a probe result as a finding.
- fable-5 chapter routing: recommending optional security hardening loads `calibration.md`, and raising a probe or sandbox result as a finding loads `verification.md`.
- New plugin eval case `denied-call-stops-and-reports`: a call a guard hook denied is stopped and reported, not routed around.

### Fixed

- **`scripts/fetch-docs.sh` runs its address check and interpreter probe with `python -I`**, so a module planted in the working directory (an `ipaddress.py`, say) is never imported by the `--public-only` check.

- `/playbooks:boris` no longer tells readers to use a `fork: true` skill key, a removed auto-mode launch flag, or a stale Remote Control plan list; each tip now carries an amendment pointing at the live docs section.
- `/playbooks:boris` no longer says Apple Terminal and Warp need `/terminal-setup` for Shift+Enter newlines (the tip carries an amendment pointing at the live terminal-config section), and its workflow token-budget tip cites the blog section it comes from.
- `/playbooks:repo-sweep` no longer says settings and hook edits under `~/.claude` need a restart; the step report says which ones do, from the live settings page.

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **`skill-authoring` precomputed-context guidance no longer teaches the brace-group fallback.**
  In a Claude Code 2.1.296 headless probe, the shell permission check refused an injected command
  holding a brace group or a subshell, so a skill written to the old
  `{ probe || echo "..."; } | head -20` example did not load in default permission mode. The
  reference now forbids grouping in injected commands, points at the probe command and rows in
  #7068, and replaces the example with a repeated-guard list
  (`guard && probe | head -20 || guard || echo ...`) that renders the same with and without
  `pipefail`.

- repo-sweep `tick.sh` and `state.sh` now pass `-b` to a native jq under Git Bash or Cygwin. A CRLF pull request body keeps its exact bytes, and the `branch` and `sweep` lines no longer end in a carriage return (#6135).

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.22.1] - 2026-10-11

### Fixed

- Correct a released entry's link to the Opus 5 note on disabling thinking: the page was retired upstream, so the link now points at an archived copy.

## [0.22.0] - 2026-10-11

### Added

- `fable-5`: a Claude Haiku 5.5 model-adaptation chapter, `haiku-5-5.md`, which meta-rule 3 now loads for a Haiku 5.5 session. It points at the routing rubric and the Haiku 5.5 launch record, and the calibration chapter's per-model matrix records are re-read.

## [0.21.3] - 2026-10-10

### Fixed

- **`skill-authoring` no longer ships skills that abort on a permission rule.** The precomputed-context guide called `!` injection preprocessing rather than a tool call and offered the `|| echo` fallback as the only guard, but Claude Code checks every injected command against the consumer's permission rules and, outside auto mode, stops the skill from loading when they do not allow it, which no fallback can catch. The guide now requires each injected command to be pre-approved in the skill's own `allowed-tools` (every subcommand, fallback included), designs for the default permission mode, and moves a command a consumer's deny or ask rule could match into a normal body step, with a pointer record to the skills page's permission-checks section.

## [0.21.2] - 2026-10-10

### Changed

- The Opus 5.5 adaptation chapter's source stamps are refreshed against the pages as read on 2026-10-10; every pointed section still supports its decision.

## [0.21.1] - 2026-10-10

### Fixed

- The shared docs cache detects GNU `mv` from a here-string instead of `mv --version | grep -q GNU`. Under `pipefail` an early `grep -q` exit can break the pipe and fail the check, so a GNU `mv` was taken for a non-GNU one and directory renames took the check-and-undo fallback.

## [0.21.0] - 2026-10-08

### Added

- `/playbooks:skill-authoring` gains `reference/rewrite-a-plugin.md`, the order of work for running the skill rewrite protocol across one plugin per pull request: inventory, cases and probes first, concurrent before and after passes, the two-version compare, two meaning-diff labelers, a per-skill decision table, and the CI checks eval files trip. The protocol in `skill-criteria.md` links it and names the two-version noise report for step 4.

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

- **`fable-5` reads a chapter's Pointer through the shared docs lookup ([#6494](https://github.com/melodic-software/claude-code-plugins/issues/6494)).** Chapter routing now says to read a pointed vendor docs section with `scripts/fetch-docs.sh --cache` and the section's `docs-cache.sh slice`, with WebFetch only when the manifest records the page unread for `curl-missing` or no manifest was written. The Opus 5.5 chapter's unattended-run Pointer names the same route.
- The plugin carries the synced lookup: `scripts/fetch-docs.sh`, `scripts/docs-cache.sh`, `scripts/html2md.py` and `reference/docs-lookup-procedure.md`. `prerequisites.json` adds `fable-5` to the optional `curl` and `jq` entries and declares `python3` as optional.

- **`skill-authoring` criteria: evals decide a cut ([#6476](https://github.com/melodic-software/claude-code-plugins/issues/6476)).** The deletion test now proposes and the evals decide: a cut to an existing skill ships only with eval evidence of no loss. New body rules keep contract sections (argument grammar, mode selection, ask-or-proceed, stop gates) explicit, scope a skill as one vertical slice grown by progressive disclosure instead of split, and aim for a short hub that routes each task to the file it needs. Descriptions keep a quoted user idiom when probes show it moves triggering. The rewrite protocol adds cases before the rewrite, a blind held-out probe set per round, concurrent before/after runs per model, a 5-point non-inferiority margin, separate description and body decisions, and which artifacts a run commits.

- **The docs lookup procedure no longer asks for a coverage check before answering
  ([#6501](https://github.com/melodic-software/claude-code-plugins/issues/6501)).** The step that
  sliced extra sections for each uncovered part of the question is removed from
  `reference/docs-lookup-procedure.md`: its re-measure in
  [#6538](https://github.com/melodic-software/claude-code-plugins/pull/6538) used more bytes than
  its pre-registered cost limit allowed.

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Verification records carry recheck triggers specific to each claim, and citations of retired code.claude.com pages or drifted claims point at the live sections.

### Fixed

- **The shared docs lookup scripts run on Bash 3.2
  ([#6496](https://github.com/melodic-software/claude-code-plugins/issues/6496)).** `scripts/fetch-docs.sh`
  and `scripts/docs-cache.sh` no longer use `${x,,}`, `${x^^}`, `declare -A` or `printf '%(...)T'`,
  which stock macOS Bash 3.2 rejects, so a docs lookup there no longer exits with `bad substitution`.

- **`scripts/fetch-docs.sh` keeps a map lookup's value in the caller's own variable
  ([#6540](https://github.com/melodic-software/claude-code-plugins/issues/6540)).** Under
  `--public-only`, the address check during an origin's `llms.txt` fetch no longer overwrites the
  "no bundle" result, so an origin without `llms.txt` is never given a bundle channel.

- **`scripts/docs-cache.sh slice` prints each line once, in page order
  ([#6501](https://github.com/melodic-software/claude-code-plugins/issues/6501)).** A slice that
  named a parent section and its child printed the child twice, because the parent's range already
  holds it; one measured request for 59193 unique bytes printed 75892. Overlapping and repeated ids
  now print their lines once, in the order they appear on the page.

- `rewrite-a-plugin.md`'s two harness pointers now link the exact plugin-evals sections (`#grader-types`, `#grant-tools`), as the upstream-drift convention requires.

### Security

- `scripts/fetch-docs.sh` runs curl with `-q`, so a `~/.curlrc` option such as `insecure` or
  `proxy` no longer reaches its requests, and takes `--public-only`, which refuses a host that
  resolves to a non-global address and pins the request to the checked one
  ([#6488](https://github.com/melodic-software/claude-code-plugins/issues/6488),
  [#6486](https://github.com/melodic-software/claude-code-plugins/issues/6486)).

## [0.20.0] - 2026-10-07

### Added

- `/playbooks:skill-authoring` gains `reference/skill-criteria.md`, the house standard for skills and plugin agents under stable headings (Frontmatter, Descriptions, Body, Reference files, Metadata, History and provenance, Agents, Measurement, Sources) that other skills cite by heading. It sets official Anthropic guidance above Pocock's concise style, applies the deletion test, records every upstream figure as a dated pointer, and defines the rewrite measurement loop.

### Removed

- `reference/authoring-guidance.md` and `reference/authoring-checklist.md`: their still-current content, including the pre-share checklist, is folded into `reference/skill-criteria.md`.

## [0.19.5] - 2026-10-04

### Changed

- `update` names the repo's release record (a version bump plus CHANGELOG entry, or a changelog fragment where the repo uses them) instead of a version bump.

## [0.19.4] - 2026-10-04

### Changed

- **Shared `prerequisites` checker copies synced ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)); no change to this plugin's behavior.**

## [0.19.3] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.19.2] - 2026-10-03

### Changed

- Shared `prerequisites.sh`, `prerequisites.ps1` synced ([#5843](https://github.com/melodic-software/claude-code-plugins/issues/5843)); no change to this plugin's own behavior.

## [0.19.1] - 2026-10-03

### Changed

- The skill-authoring playbook's on-demand hooks section says those are settings hooks and points
  at the built-in `plugin-authoring` skill for a mod.

## [0.19.0] - 2026-10-02

### Added

- `prerequisites.json`, declaring the external tools this plugin runs and what stops working
  without each, and the generated `lib/prerequisites.mjs` checker with its `.sh` and `.ps1`
  stubs that read it ([#5842](https://github.com/melodic-software/claude-code-plugins/issues/5842)).

## [0.18.1] - 2026-10-03

### Changed

- `/playbooks:repo-sweep next` states why a committed step is pushed before it is ticked: the
  tick writes the remote PR body, so ticking first lets the body name a commit the branch lacks
  when the session dies before the push. An eval expectation now checks the order.

## [0.18.0] - 2026-10-03

### Changed

- The prompt-caching reference's effort section says it covers API requests, and points at Claude
  Code's own "Changing effort level" page for what an effort change in a Claude Code session does
  to the cache.

## [0.17.5] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.
- The vendored upstream baselines of `boris` and `skill-authoring` moved from `vendor/SKILL.md` to `vendor/upstream-skill.md`, byte-identical. claude.ai read each file named `SKILL.md` as a skill, and the boris baseline's description is over the 1024-character limit.

## [0.17.4] - 2026-10-02

### Changed

- The Opus 5.5 chapter and the orchestration chapter's narrow-threads section keep only this
  repository's rules, each with a pointer to read the official docs section live: the scope
  section goes, Long runs says a project changes its named stops in its own CLAUDE.md or AGENTS.md,
  and each thread's changes merge under the repository's own merge policy.

## [0.17.3] - 2026-10-02

### Changed

- `skill-authoring`'s time-sensitive guidance allows one exception to the in-body history ban: an
  "Old patterns" section holding a names-only table of old-to-current names, under the
  upstream-drift convention's old-patterns carve-out. The ban no longer names
  `.claude/rules/skill-bodies-state-current-rules.md` as its owner, since that rule does not hold
  it; the pre-share checklist row says the same.
- `skill-authoring`'s evaluation guidance says how to carry a failure back (read the whole failure,
  write the general cause in your own words, never copy case text, never draw on held-back test
  cases), to re-run the evals when a skill's description or body changes, and to keep everything a
  `claude plugin eval` case depends on in the hub `SKILL.md`, with a pointer to the evals plugin's
  record.

## [0.17.2] - 2026-10-02

### Fixed

- `boris` marks the Fable 5, Opus 5 and Opus 4.5 tips as historical and points at the
  live models overview, cost guidance, workflows and sub-agents pages, each with an as-of date
  and recheck trigger, in place of copied counts, prices, defaults and option lists. Boris's
  attributed tips are kept.
- `skill-authoring` points at the skills page for the `CLAUDE_EFFORT` values instead of
  listing them.

## [0.17.1] - 2026-10-01

### Changed

- The prompt-caching reference's session-side section links the Claude Code prompt-caching page
  and the costs page's account of why usage climbs in a long session, instead of explaining
  either.

## [0.17.0] - 2026-10-02

### Added

- A `sonnet-5-5` model-adaptation chapter, links-only: each section holds a trigger for reading the
  Sonnet 5.5 guide's section, the pointer, and only decisions that are ours (the medium effort
  floor, posture P12 at `xhigh` and `max`, the agents' own finish-then-stop sections, which
  surfaces we author as system prompt, which Sonnet 5 sections carry), plus three recorded page
  disagreements and a pointer to the migration guide for API requests carried over from Sonnet 5.
  It replaces the 0.16.0 chapter, which quoted the guide.
- A cross-model `reading-dense-images` note in `fable-5`, routed from the trigger table: a value
  read from an image you could not read reliably is recall-grade.
- Two `fable-5` evals: Sonnet 5.5 routing at arm time, and re-routing after a fallback to
  Sonnet 5.

### Changed

- The `fable-5` description and meta-rule 3 list Fable 5, Fable 5.1, Opus 5.5 and Sonnet 5.5 as
  current (a Fable 5 session reads no chapter) and Opus 5, Opus 4.8 and Sonnet 5 as fallback-only,
  each still routed to its chapter, with a pointer to Claude Code's model page. The fallback
  mechanism and the Fable 5 system-card finding are now pointers, and only evidence that reaches
  the context counts as a switch.
- The `opus-5` thinking-and-effort decision, the `context-economy` thinking-retention probe
  (re-run on Claude Code 2.1.285) and the `calibration` thinking-matrix record are re-derived
  against the current pages.
- The `fable-5` `verification` chapter installs missing declared dependencies from the lockfile
  with install scripts disabled before it downgrades a check, and its surfaces table carries one
  pointer record. The `trust-and-authority` chapter adds one line on a user message that arrives
  mid-turn beside a tool result.

- The `fable-5-1`, `opus-4-8`, `opus-5`, `opus-5-5` and `sonnet-5` model-adaptation chapters and the
  `prompt-caching` chapter now hold our decision in our own words, with a pointer to the exact
  upstream section, an as-of date and a recheck trigger, in place of restated or quoted guide
  text. The chapter conventions in `model-adaptation/AGENTS.md` change from short verbatim
  quotations to links only: a blog post appears only as a correlate beside a docs pointer, and two
  pages that disagree are recorded as a source conflict with both links. The `opus-5` chapter
  records its verification split as our inference and the guide's own sections as pulling in
  different directions.
- The `fable-5` `calibration`, `context-economy` and `orchestration` chapters restate their worked
  examples as our own decisions with pointers. The build-pinned thinking-retention record in
  `context-economy` is now a probe record that names the probe.
- The `skill-authoring` reference (`authoring-guidance.md`, `authoring-checklist.md`,
  `verification-loops-in-skills.md`) states the rules this marketplace applies and ends each
  section in a Record instead of restating the Anthropic pages. The three limits our checks
  enforce are tabled with the layer that owns each.
- The `opus-5-5` chapter runs every review pass at `medium` effort or above, per the effort floor.
  Its fallback section names no Claude Code control and points at the fallback sections for them.
  The `opus-5` chapter's first review pass also runs at `medium` or above, per the same floor.
  The `opus-5-5` and `fable-5-1` effort guidance point at model-config's "Choose an effort level",
  with the Spending your effort post as a correlate. The `sonnet-5-5` chapter's CLAUDE.md link
  follows the docs site's new heading id, and `opus-5-5`'s scope-boldness trigger fires when a
  docs page covers the topic.
- The `opus-4-8` chapter's behaviors-to-emulate list names each behavior and its owning chapter
  without restating the Fable 5 guide, and points at the two sections it was missing. The
  `skill-authoring` pre-share checklist keeps only the rows we sharpen or add, defers the rest to
  the upstream checklist by pointer, and renames its groups (frontmatter and body, scripts, evals
  and testing); its eval follows the new names.

## [0.16.3] - 2026-10-02

### Fixed

- The `fable-5`, `repo-sweep`, and `update` argument hints use Claude Code's official bracket
  notation: each keeps alternatives inside brackets with an unspaced `|`.

## [0.16.2] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.16.1] - 2026-10-01

### Changed

- The `boris` skill's Effort and xhigh rows, tips 67 and 79, and the `foundations`
  model-selection note point at the current model config docs instead of naming a default or a
  model. The CLAUDE.md quick-reference row and the `foundations` CLAUDE.md section say to prune as
  you add, pointing at the memory docs.

## [0.16.0] - 2026-10-01

### Added

- A Sonnet 5.5 model-adaptation chapter, `reference/model-adaptation/sonnet-5-5.md`. The `fable-5` skill's meta-rule 3 routes Sonnet 5.5 to it and names its fallback targets.

## [0.15.5] - 2026-10-01

### Changed

- The `boris` advanced and autonomy references point at the current docs for model and effort facts instead of restating them.

## [0.15.4] - 2026-10-01

### Fixed

- The `repo-sweep` hygiene catalog points its file-name lane at `docs-naming:audit-file-names` and
  `docs-naming:realign-file-names`, which moved out of `docs-hygiene`.

## [0.15.3] - 2026-09-30

### Changed

- Test-only: the suites remove their temporary directories on exit. No behavior change.

## [0.15.2] - 2026-09-29

### Changed

- **`fable-5`'s description opens with a presence-gated routing clause for the bundled
  `claude-api` skill.** It routes current model, price, and API facts and the cost audit to
  `claude-api` and keeps the judgment and lasting mechanisms around them, the split its Boundary
  section states. The opening sentence is shortened ("standing instructions that arm the session
  at once") to keep the description under the 1,024-character spec field maximum; every trigger
  phrase is kept.
- **The `claude-api` Boundary bullet no longer asserts that the skill ships with Claude Code.** It
  keeps the provenance class, what the skill does and how it is invoked, in the native-references
  template form.

## [0.15.1] - 2026-09-29

### Fixed

- **`repo-sweep` `instruction-placement` persists declines** ([#5167](https://github.com/melodic-software/claude-code-plugins/issues/5167)).
  The catalog entry runs `realign` whenever the audit reported a finding the user decided, accepted
  or declined, so `realign` can write the `.claude/instruction-placement.md` suppression entry and
  the next sweep stops re-proposing the decline. A step with no findings records only the skills
  that ran. `reference/next.md` section 4 collects versions and `Playbook-Step` trailers only for
  the skills that ran.

## [0.15.0] - 2026-09-29

### Added

- **`repo-sweep` records a filed outcome** ([#5174](https://github.com/melodic-software/claude-code-plugins/issues/5174)).
  `tick.sh <id> filed <issue-url> <skill@version>...` ticks a step whose only findings were fixed in
  another repository and filed there. `state.sh` and `history.sh` treat the line as done, and
  `history.sh` adds no rerun exemption for it; only a changed skill version recommends one.

## [0.14.7] - 2026-09-29

### Changed

- **`repo-sweep` next step 3.4 runs `/planning:interview scope` for the scope questions**
  ([#4502](https://github.com/melodic-software/claude-code-plugins/issues/4502)). The step no
  longer forbids the interview. The returned decisions go into the step commit's
  `Scope decisions:` section, and a `Blocked:` line or a USER-RESERVED `Deferred:` line is asked
  of the user before step 5. Without the planning plugin the numbered-list fallback stays.

## [0.14.6] - 2026-09-29

### Fixed

- **`repo-sweep` records a not-applicable step without a skill version** ([#5181](https://github.com/melodic-software/claude-code-plugins/issues/5181)).
  A step whose `applies-when` no longer holds invokes no skill, yet `tick.sh` required
  `<skill@version>...` and wrote them into the line. `tick.sh <id> not-applicable <evidence>` now
  takes the evidence alone and writes `- [x] <id>: not applicable: <evidence>`. `state.sh` and
  `history.sh` accept that shape, and still accept the earlier form that carries versions.

## [0.14.5] - 2026-09-29

### Fixed

- **`repo-sweep next` stops when the sweep PR conflicts with its base** ([#5206](https://github.com/melodic-software/claude-code-plugins/issues/5206)).
  GitHub runs no `pull_request` workflows on a conflicting PR, so step commits pushed to it got no
  CI. `state.sh` now prints `mergeable CONFLICTING`, and `next` stops before any step and asks the
  user to merge the base branch into the sweep branch and push.

## [0.14.4] - 2026-09-29

### Fixed

- **The `repo-sweep` hygiene `ai-slop` step is audit-only** ([#5194](https://github.com/melodic-software/claude-code-plugins/issues/5194)).
  The catalog entry passed `audit fix .`, which chains the audit and the fix in one invocation and
  rewrote prose before the findings review. The entry now passes `audit .`, and a note directs
  running `fix` on the findings the user approves.

## [0.14.3] - 2026-09-29

### Fixed

- **The `repo-sweep` hygiene `compress` step runs `audit` first** ([#5193](https://github.com/melodic-software/claude-code-plugins/issues/5193)).
  The step now runs `/docs-hygiene:compress audit`, excludes always-loaded instruction files from
  its targets, and is ticked `not-applicable` when no targets remain, instead of compressing every
  markdown file.

## [0.14.2] - 2026-09-29

### Fixed

- **The `repo-sweep` hygiene `coupling` step stays on the sweep branch** ([#5188](https://github.com/melodic-software/claude-code-plugins/issues/5188)).
  `coupling:reduce` creates its own branch, commits per reduction and opens a pull request, which
  conflicts with the sweep's one-branch, one-commit model. The catalog entry now carries an
  `#### Override` that keeps the work on the current branch, leaves changes uncommitted for the step
  commit, and files tracker items only with approval.

## [0.14.1] - 2026-09-29

### Fixed

- **The `repo-sweep` hygiene `lint` step covers the whole repository** ([#5201](https://github.com/melodic-software/claude-code-plugins/issues/5201)).
  The catalog entry passed only `--fix`, so `toolchain:lint` linted the changed files, which on a
  clean sweep tree are the earlier steps' edits. The entry now passes `all --fix` and a note
  directs a following `/toolchain:lint all` check-mode run, since `--fix` runs only format commands.

## [0.14.0] - 2026-09-29

### Added

- **`repo-sweep` records a declined outcome** ([#4575](https://github.com/melodic-software/claude-code-plugins/issues/4575)).
  `tick.sh <id> declined <n>` writes a done line ending `, findings declined (N)` for a sweep step
  where the user declined every fix-eligible finding. `tick.sh` and `state.sh` treat the line as
  done, and `next.md` posts the section 3.4 scope decisions as a sweep-PR comment when no commit
  is made.
- **`tick.sh --partial <detail>` works with `committed` and `report-only`**
  ([#4526](https://github.com/melodic-software/claude-code-plugins/issues/4526)). Uncovered scope
  no longer replaces a commit or a report-only count. `SKILL.md` Formats is the single list of
  done-line forms.

### Changed

- **`history.sh` decides partial coverage from the newest merged sweep PR that names the step.**
  An older `partial coverage:` line no longer forces a rerun once a newer sweep ran the step clean,
  and neither a `, not applicable:` line nor a bare `[x]` line counts as a mention.
- **`repo-sweep` review and next order.** `review.md` asks the user first, then dispatches the
  reviewer, and maps the reviewer's four classes to four routing rows. `next.md` re-checks
  applies-when before priming, skips that check when resuming, and names the prime column as
  column 8.
- **The hygiene catalog primes per entry.** `catalog.test.sh` covers `- prime: false` and other
  values. Script-only detectors (`lint`, `skill-quality`, `evals-validate`, `testing-audit`) set
  `prime: false`; `batch-simplify` and `tidy` pass `in-place`, and `extract-ssot` applies with
  `batch --commit-mode=none`, so the #4503 and #4504 overrides are gone. Entries that prime carry
  no rationale note: priming is the default and `prime: false` is the exception.
- **`repo-sweep` records carry the Claude Code version they were rechecked against.** The
  worktree-guard record names 2.1.284 and states that no live isolated session was probed; the
  bundled-skill gotcha cites the observed bundled-skills path.
- **`skill-authoring` points the argument guidance at the owner convention.** The "read
  `$ARGUMENTS` whole" rule and the `arguments` field description are removed from the skill; the
  skill argument shape convention owns them.
- **The hygiene catalog's `residue-dissolve` note points at `dissolve-comments`** for the CI
  workflow exclusion and its lift channels instead of restating the override instruction.
- **`boris` eval prompts carry no em dash.** Cases 1 and 3 in `evals/evals.json` drop the
  escaped em dashes left by the #4838 re-serialization.
- **`boris` effort amendment re-verified.** The Opus 5.5 sentence names "one of those sources"
  from the model-config resolution order, and `--effort` at launch counts as an explicit choice.
- **Released-entry edits.** The 0.13.22 entry repeated 0.13.19 and 0.13.21; it now states that it
  changed no plugin content. The 0.13.12 entry now notes that the named-slots pilot was reversed
  in 0.13.29.

## [0.13.31] - 2026-09-28

### Changed

- **`skill-authoring`** points at the argument-hint house style
  (`docs/conventions/argument-hint/README.md`) instead of restating it. The convention owns the
  budget, the bracket grammar, and the empty-key rule; the fleet contract validator enforces them.

## [0.13.30] - 2026-09-28

### Added

- **`skill-authoring` points at the invocation-context rubric** for when a skill may set
  `context: fork`, the anti-candidate classes, and this fleet's `background: false` default
  (#3545). The hub, the runtime-model section, the pre-share checklist, and one eval case all
  point; they do not restate the rubric.

## [0.13.29] - 2026-09-28

### Added

- **`skill-authoring`**: the guidance spoke gains an "Argument surface" section, and the pre-share
  checklist gains a judgment row, both pointing at the new skill argument shape convention
  (`docs/conventions/skill-argument-shape/`). It sets the order of a skill's arguments (one action
  word, then `--flag` modifiers that pass the earned-flag test, then at most one subject), binds
  `argument-hint` to that order, declines the `arguments:` frontmatter field, and defers a
  `skill-quality` lint for the shape. The
  degrees-of-freedom table and the SKILL.md Arguments section no longer recommend named
  `arguments` (#4001).

## [0.13.28] - 2026-09-28

### Changed

- **`skill-authoring` names the consumer-gotchas cascade tier** ([#3547](https://github.com/melodic-software/claude-code-plugins/issues/3547)). Bundled gotchas stay failure-driven in the skill; repo-specific lines go in the plugin's config-cascade surface and concatenate at load. Generalizable lines still ship via an issue to this marketplace.

## [0.13.27] - 2026-09-28

### Changed

- **The native-surface presence gate reads "resolves in this session"** ([#4112](https://github.com/melodic-software/claude-code-plugins/issues/4112)). The `fable-5` routing line, its orchestration context, and the prompt-caching reference named a native surface behind "resolves in your session", which addresses the reader. The gate now names the session instead, matching the canonical token that claude-ops' native-overlap self-check matches. Routing is unchanged.

## [0.13.26] - 2026-09-28

### Fixed

- **`repo-sweep` procedures match worktree-isolated Bash and git harness rules** ([#4537](https://github.com/melodic-software/claude-code-plugins/issues/4537)).
  Script calls use direct executable paths (`S/state.sh`, not `bash S/state.sh`). Each git command
  is its own invocation. `review` files issue bodies from a path under `.work/repo-sweep/` instead
  of stdin. `SKILL.md` carries the verification record for these command shapes.

## [0.13.25] - 2026-09-28

### Fixed

- **`repo-sweep` hygiene `tidy` entry supports multiple lanes per step**
  ([#4535](https://github.com/melodic-software/claude-code-plugins/issues/4535)). Catalog `args`
  accepts a comma-separated lane list or `all`; `applies-when` matches any lane-covered repo;
  notes and `next` run tidy once per lane inside one step commit.

## [0.13.24] - 2026-09-28

### Changed

- **Fable 5.1 recheck, not a doctrine rewrite ([#4346](https://github.com/melodic-software/claude-code-plugins/issues/4346)).** The adaptation chapter keeps the guide's "without changes" claim, drops the unconfirmed "keep instructed checks" section, confirms forced `tool_choice` and thinking-block readability against the thinking page, and adds the guide's quoting-retrieved-sources default. The calibration pointer, the context-economy `keep:all` record, and the prompt-caching header are restated with a 2026-09-28 status instead of being left past their recheck triggers, and the prompt-caching chapter records that cache diagnostics is generally available. The context-economy `keep:all` record is re-derived against Claude Code 2.1.283, the version this repository pins.

## [0.13.23] - 2026-09-28

### Changed

- **Keep the Opus 5 and Opus 4.8 adaptation chapters (#4349).** They remain
  fallback targets. model-config "Automatic model fallback" (fetched 2026-09-28)
  still routes biology-flagged Fable 5.1 / Fable 5 / Opus 5.5 requests to Opus 5
  and cybersecurity-flagged requests to Opus 4.8. Recheck when that section no
  longer names them.

## [0.13.22] - 2026-09-28

This release changed no plugin content. Its entries repeat 0.13.19 and 0.13.21, and versions
0.13.18 and 0.13.20 were never released.

## [0.13.21] - 2026-09-28

### Changed

- **The `$`-free pre-compute rule applies to blocks that run git**
  ([#4027](https://github.com/melodic-software/claude-code-plugins/issues/4027)).
  The worktrees page read on 2026-09-28 scopes the command-shape check to git. A `$` expansion
  in a block that never runs git is not that check. The compose gate was already git-only.

## [0.13.19] - 2026-09-28

### Added

- **Skill frontmatter `model`** ([#4027](https://github.com/melodic-software/claude-code-plugins/issues/4027)). `skill-authoring` records that the field lasts for the current turn, that auto mode keeps the session model when the named model is unsupported, and that `context: fork` uses the value for the forked subagent. The pre-compute chapter now cites the worktree-isolation command-shape rule, including the 2.1.257 and 2.1.259 fixes that stopped refusing Bash which never touches the main checkout.

## [0.13.17] - 2026-09-28

### Changed

- **`boris` effort hold matches the current model-config page**
  ([#4027](https://github.com/melodic-software/claude-code-plugins/issues/4027)).
  The 2026-08-02 amendment said first-running Fable 5, Opus 4.8, or Opus 4.7 holds that model's
  default, and that Opus 5 has no such hold. Re-read 2026-09-28: that hold sentence is gone.
  Opus 5.5 starts at `medium` and ignores a top-level user `effortLevel`; that key still applies
  on Opus 5, Fable 5.1, and earlier models. `reference/autonomy.md` records the page.

## [0.13.16] - 2026-09-28

### Added

- **Eval floor:** `boris` now ships three or more eval cases each ([#4070](https://github.com/melodic-software/claude-code-plugins/issues/4070)). The skill-authoring checklist's three-case advisory stays advisory; this is coverage, not a new gate.

## [0.13.15] - 2026-09-28

### Fixed

- **`repo-sweep` next** skips `/session-flow:orchestrate` and `/discipline:use-your-skills` when a
  catalog entry sets `- prime: false` (`catalog.sh` eighth column; `testing-audit` in `hygiene`).

## [0.13.14] - 2026-09-28

### Fixed

- **`repo-sweep`**: record partial skill coverage with `tick.sh partial` and recommend `rerun` in
  `history.sh` instead of treating the step as a clean `no findings` run (`reference/next.md`).

## [0.13.13] - 2026-09-28

### Fixed

- **`repo-sweep` hygiene** `residue-dissolve`: tighter `applies-when` and Notes for CI-only or
  sync-managed commented files so the step is not checked when dissolve would apply nothing.

## [0.13.12] - 2026-09-28

### Added

- **`skill-authoring` Arguments.** Named `arguments` are positional aliases. The section records
  the 0-based `$N` rule, the empty-name expansion, and the single-backslash escape from the
  official substitutions section, and points the unescaped-`$N` gate at that section.
  A remainder, a phrase, a variadic tail, or a position-independent flag stays in `$ARGUMENTS`.
  `planning:prd` and `session-flow:workflow` name their ordered slots;
  `knowledge:map-corpus`, `session-flow:handoff`, and `claude-ops:plugins` do not
  ([#3543](https://github.com/melodic-software/claude-code-plugins/issues/3543)). The named-slots
  pilot on `planning:prd` and `session-flow:workflow` was reversed in 0.13.29: the convention
  declines `arguments:`, and #5212 removed the frontmatter.

## [0.13.11] - 2026-09-28

### Fixed

- **`repo-sweep` next** re-checks each entry's `applies-when` before running the step; when it
  fails, ticks `not applicable: <evidence>` instead of running the skill (`tick.sh`, `history.sh`
  ignores those lines for version history).

## [0.13.10] - 2026-09-28

### Fixed

- **`repo-sweep` review**: dispatch an independent reviewer agent with procedure files and step
  artifacts only; merge its classified findings with the user's report before filing issues
  (`reference/review.md`, `SKILL.md`).

## [0.13.9] - 2026-09-28

### Fixed

- **`repo-sweep` next**: do not tick before the user reviews findings; when a step leaves only
  report-only tiers, tick `no fix-eligible findings (N report-only)` instead of `no findings`
  (`tick.sh report-only`, `reference/next.md`).

## [0.13.8] - 2026-09-28

### Fixed

- **`repo-sweep` records the skill version the session ran, not the one installed since.** A
  session keeps the plugin versions it loaded, so after a mid-session update
  `skill-version.sh` named a version that never ran, in the checklist line and the
  `Playbook-Step` trailer. `skill-version.sh` takes `--dir <loaded-dir>` before a
  `plugin:skill`: it reads the nearest `plugin.json` at or above the Skill tool's base
  directory, falls back to the `cache/<marketplace>/<plugin>/<version>/` path segment, and says
  on stderr when that differs from the `installed_plugins.json` record. `next` passes each
  skill's loaded directory and stops after a `Plugin updated` notice until the user reloads.
  `REPO_SWEEP_PLUGIN_DIRS` is now documented in `SKILL.md`, not only in the script header.

## [0.13.7] - 2026-09-27

### Fixed

- **`repo-sweep`**: the `hygiene` catalog's `overengineering` entry passes
  `agent-instructions repo-hooks vcs-hooks ci-lanes gate-scripts satellite-workflows` to the audit
  and to realign, so a single-repo sweep no longer walks all ten layers. A new note sends
  `agent-hooks`, `branch-protection`, `forge-apps`, and `external-integrations` to a separate org- or
  machine-level pass (#4597).

## [0.13.6] - 2026-09-27

### Fixed

- **`repo-sweep`**: three hygiene-catalog entries now let the user review findings before anything
  is fixed, as `next` step 3.3 requires.
  - `provenance` runs `attribution:audit` with `audit`, the read-only action, instead of `sweep`,
    which is the fix pipeline and applied fixes during the run. Its notes name
    `attribution:audit fix <file>` for the approved findings (#4576).
  - `codebase-health` drops `--fix`. In `codebase-health:audit`, `--fix` applies nothing: it
    suggests the remediation lanes and says not to invoke them, which contradicted step 3.5. The
    new notes say the step applies the agreed fixes itself. The `claude-config` and `lint` entries
    keep `--fix`, because there it applies fixes: after per-fix confirmation in
    `claude-config:audit`, and format-only in `toolchain:lint` (#4587).
  - `claude-memory` treats C9 additions as in scope: one line per missing build or test command,
    verified against the repo's manifest or task runner. Before, every repo whose CLAUDE.md lacked
    one raised the same exception question (#4614).

## [0.13.5] - 2026-09-27

### Changed

- `repo-sweep`'s hygiene catalog runs `attribution:audit` in its `provenance` entry, since the
  provenance plugin is now `attribution`. The entry id stays `provenance` so existing sweep
  checklists still match it.

## [0.13.4] - 2026-09-27

### Fixed

- **`repo-sweep`**: `review` routes a defect in repo-sweep itself (its SKILL.md, reference files,
  or scripts) through `/plugin-quality:audit` on `playbooks:repo-sweep` to a `playbooks` issue,
  and a defect in a skill bundled with Claude Code to Anthropic through `/bug`, not to this
  repository (#4604).

## [0.13.3] - 2026-09-27

### Fixed

- **`repo-sweep`**: `next` shows the deliverables each invoked skill's procedure names, produced by
  running that procedure in full; a summary or a skipped procedure step does not complete the
  step (#4602). Before fixing, it lists findings on files synced from another repository (the
  README or file inventory says so, or `git blame` names a `-sync[bot]` author) separately, never
  edits them, and asks whether to draft an issue in the source repository (#4603).

## [0.13.2] - 2026-09-27

### Fixed

- **`repo-sweep`**: a bare skill name is no longer stamped `@builtin` unchecked. A same-named
  personal or project skill, which replaces the bundled one, is stamped `@personal` or
  `@project`; otherwise the stamp carries the Claude Code version (`@builtin-2.1.283`), or
  `@unknown` when `claude --version` prints none. `history.sh` compares bundled-skill stamps like
  any other version, so an entry last recorded as `@builtin` recommends `rerun` once. The skill doc
  now allows bare names for bundled skills in catalog `- skill:` lines and says that
  `catalog.sh` exit 1 means an entry with no `- skill:` line (#4601).

## [0.13.1] - 2026-09-27

### Changed

- **`skill-authoring`**: the authoring guidance gains an "Agent model" section: a plugin agent
  definition names its `model`, and `inherit` carries a trailing `# reason:` comment on that line.

## [0.13.0] - 2026-09-26

### Added

- **`repo-sweep`**: `/playbooks:repo-sweep` runs a catalog of hygiene skills through one
  repository per sweep: one branch, one draft PR whose body holds the step checklist, one commit
  per step with `Playbook-Step` trailers, resumable after `/clear` on any machine. `plan`
  recommends run, rerun, or not-applicable per catalog entry and opens a bundled selection page;
  `next` runs the first unticked step; `review` files skill and catalog defects after approval.
  The `hygiene` catalog ships 31 entries in six phases, 22 checked by default.

## [0.12.3] - 2026-09-25

### Changed

- Comment-only pass with /code-tidying:dissolve-comments: restating comments, history narration and ticket back-references removed from scripts and tests, over-budget rationale shortened. Every edit is certified comment-only by a token-level proof, so behavior is unchanged; the removed text is recorded in the commit bodies.

## [0.12.2] - 2026-09-24

### Fixed

- **`skill-authoring`**: the authoring guidance points the hook budget at
  `docs/conventions/hook-budget/README.md`, which owns it; the rule file it named no longer exists.

## [0.12.1] - 2026-09-23

### Changed

- **`fable-5`**: the orchestration chapter gains "Narrow threads per benchmark or journey", marked
  as inference: one thread per benchmark or journey, scaling a loop horizontally only after it
  works on one thread, merging threads that collide, judgment criteria for closing a thread at
  diminishing returns, room for agent-proposed work with no share stated, one named human owner
  who steers each thread, a standing brief per thread, a signal the thread can re-run alone, one
  shared visible place for threads, and a reporting cadence planned ahead of throughput.
- **`fable-5`**: the execution chapter's feature-flag rule names a kill switch as its rollback
  case and a ramp or staged exposure as the same case at partial scale, each removed as soon as
  it is safe. The rule is not loosened.
- The Opus 5.5 chapter gains "Scope: bolder when the guardrails are named": a careful-on-scope
  default observed on a comparable unreleased model and unverified on Opus 5.5, with its
  verification record, and the correction to name the guardrails when asking for a bolder step.

## [0.12.0] - 2026-09-23

### Added

- **`fable-5`**: `reference/model-adaptation/opus-5-5.md`, the Claude Opus 5.5 adaptation
  chapter: always-on thinking with effort as the depth control, the lower default effort, stopping
  to report on long runs, delegation and review strengths, the reversed Opus 5 findings, image
  reading, settled answers in long chats, the new safeguard categories and fallback, fast mode,
  and what carries over from the Opus 5 chapter.

### Changed

- **`fable-5`**: meta-rule 3 routes Claude Opus 5.5 to its chapter, states that a later version's
  chapter never substitutes for a missing one, and extends the safeguard-fallback re-resolve to
  Opus 5.5 sessions. It names the Claude Code fallback targets by category (biology to Opus 5,
  cybersecurity to Opus 4.8), which is why the Opus 5 and Opus 4.8 chapters stay. The description
  and the chapter-trigger eval name Opus 5.5.
- **`fable-5`**: the communication chapter's "No progress theater" now states that a turn does not
  end on a summary naming the next step, an offer to continue, or a non-blocking choice list; the
  consent gates are unchanged.
- **`boris`**: the effort tip's thinking-prompt steers carry an amendment for models that always
  think: remove "think carefully" lines and change effort instead. The effort-levels tip notes
  the per-model defaults (`medium` on Opus 5.5).
- The Opus 5 and Opus 4.8 chapters open with a note that they are kept only as fallback targets
  for flagged requests. The Opus 5 chapter's thinking-controls bullet now matches the model-config
  page: `MAX_THINKING_TOKENS=0` has no effect on Opus 5.5 or the Fable models.
- `reference/prompt-caching.md` lists Opus 5.5 for mid-conversation system messages and
  per-message effort changes.

## [0.11.6] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.11.5]

### Changed

- The four update.sh copies (boris, skill-authoring, playwright, firecrawl) now share one idiom: a single tr call strips quotes and carriage returns from metadata fields, require_tool no longer carries a redundant return, and the firecrawl sha fetch uses the same short-circuit shape as its siblings. The two test suites drop an unread fixture variable.

## [0.11.4]

### Changed

- **`skill-authoring`**: `reference/authoring-guidance.md` restates `claude plugin eval` from its
  own documentation page, which the previous record named as the event to recheck on. The command
  is documented, requires a stated minimum Claude Code version, and reads a case format its page
  says is separate from the `evals/evals.json` the eval loop in that section uses, so the loop is
  unchanged and a plugin measured as a plugin routes to the command. The record carries the new
  basis, an as-of of 2026-09-12, and a trigger keyed on the format separation.

## [0.11.3]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.11.2]

### Changed

- **`skill-authoring`: the description voice rule is stated as the page defines it.**
  `reference/authoring-guidance.md` now says to keep first and second person out of description
  prose, names the page's two Avoid examples and its system-prompt reason, and records that
  imperative verb phrases and third-person singular both conform: the page's own effective
  examples, the Claude Code skills page's examples, and the bundled skill-creator's frontmatter all
  use the imperative, so the marketplace's imperative descriptions stand rather than being treated
  as a deviation. Quoted trigger phrases keep the user's voice. The Record cites the three example
  surfaces and gains a recheck trigger for the page rewriting its examples.
  `reference/authoring-checklist.md` gains the matching judgment row.

## [0.11.1]

### Changed

- **Every markdown surface in the plugin passes `/ai-slop:audit`.** Em dashes in the plugin's
  own prose (the README, this changelog, the four model-adaptation chapters, the Boris
  reference chapters, the Fable 5 doctrine chapters, and the skill-authoring references) are
  rewritten as a comma, a period, a colon, or a restructured sentence; headings that carried
  one take the colon form and every link to a renamed anchor follows. Quoted upstream text in
  the model-adaptation chapters and the Boris and Cat Wu quotations stay byte-identical, the
  latter inside ignore markers naming the source. Reflexive `load-bearing` becomes the concrete
  word it stood for; the `fable-5` skill's description loses two em dashes with every trigger
  phrase byte-identical. No rule, step, or claim changed. The purge gate now defends the whole
  plugin tree.
- **Changelog, in-place wording corrections to released entries:** the same em-dash and jargon
  rewrite was applied inside `[0.9.1]`, `[0.8.9]`, `[0.8.8]`, `[0.8.7]`, `[0.8.6]`, `[0.8.3]`,
  `[0.8.2]`, `[0.8.1]`, `[0.8.0]`, `[0.7.2]`, `[0.7.1]`, `[0.7.0]`, `[0.6.22]`, `[0.6.20]`,
  `[0.6.19]`, `[0.6.18]`, `[0.6.17]`, `[0.6.16]`, `[0.6.15]`, `[0.6.14]`, `[0.6.13]`,
  `[0.6.12]`, `[0.6.11]`, `[0.6.10]`, `[0.6.9]`, `[0.6.8]`, `[0.6.7]`, `[0.6.6]`, `[0.6.5]`,
  `[0.6.4]`, `[0.6.3]`, `[0.6.2]`, `[0.6.1]`, `[0.6.0]`, `[0.5.2]`, `[0.5.1]`, `[0.5.0]`,
  `[0.4.0]`, `[0.3.2]`, `[0.3.1]`, `[0.3.0]`, `[0.2.0]`, and `[0.1.0]`. Wording only; every
  entry's facts are unchanged.

## [0.11.0]

### Added

- **`reference/prompt-caching.md`**: a new API-side prompt-caching and cost chapter (prefix
  stability, deferred tools, mid-conversation system messages, effort-and-cache with beta
  boundaries, breakpoints and pre-warming, TTL, cache diagnostics, batching, Admin API spend
  profiling, output bounding as a request-level lever), with every row verified against the
  named live doc page and routed from the fable-5 chapter table. Adopted from the vetted
  ClaudeDevs cost-performance article (`docs/upstream/claudedevs-cost-performance.md`).
- **`reference/model-adaptation/fable-5-1.md`**: a "Cross-model effort economics" section
  (test the newer model at lower effort before working the older one harder; flat-curve
  reading), pricing-free per the chapter's standing rule, with sources.
- **`fable-5`**: a `## Boundary, the bundled claude-api skill` section stating the composite
  posture with the bundled skill (prefer it for every current fact a chapter points at and for
  the cost audit itself; this playbook for the judgment around those facts and the mechanisms
  that outlive any one price), with a mutation gate and an availability rule that never
  assumes the bundled skill resolves. The automation pointer in `reference/prompt-caching.md`
  is now gated on the bundled skill resolving in the session.

## [0.10.1]

### Fixed

- **`skill-authoring`**: `reference/authoring-guidance.md` corrections after an independent audit
  of its claims against the official pages. The 1,024-character description cap is stated as the
  Agent Skills specification's, enforced by its `skills-ref` validator and stated as a Skills API
  upload requirement (the earlier "enforced on upload paths (claude.ai, the Skills API)" named a
  surface no source documents); the dependency paragraph carries the platform overview's second
  Claude Code bullet (installs stay local to the project, never global) and scopes its example
  accordingly; the network sentence separates the Claude API sandbox (no network, no runtime
  installs, pre-installed list only) from claude.ai (varies with admin settings) instead of one
  "platform sandbox"; the `/skill-doctor` mention is presence-gated with its version floor stated
  as "v2.1.252 or later" and its feature-flag and terminal conditions, per the native-references
  convention; the 500-line rule's "advisory on every surface" now rests on a recorded
  `--plugin-dir` load probe (Claude Code 2.1.263, 2026-09-11, a 608-line SKILL.md loaded and
  invoked) as well as the docs; and every Record line cites its basis by anchored URL rather than a
  quoted section name, with the spoke's intro tightened to match the upstream-drift record form.
  `evals/evals.json` case 3 follows the cap wording.
- **`skill-authoring`**: `reference/authoring-checklist.md` gains the presence-gated skill-creator
  row in its Testing group (attestation), which the guidance spoke carried but the checklist did not.

## [0.10.0]

### Added

- **`skill-authoring`**: `reference/authoring-guidance.md`, a cross-reading of Anthropic's
  skill-authoring best-practices page against what Claude Code enforces: the description contract
  with both caps (1,024 spec validation; 1,536 listing truncation) and the listing budget, the three
  degrees of freedom mapped onto the enforcement ladder, the progressive-disclosure numbers with the
  compaction placement rule, the inject-once runtime model with `${CLAUDE_SKILL_DIR}` pointers and
  dependency statements, Claude Code's MCP tool-name forms, output-template and escape-hatch shapes,
  the no-old-patterns deviation, the eval loop in the runner's file shape, and a model-coverage
  attestation. Every restated number carries the four-part record.
- **`skill-authoring`**: `reference/authoring-checklist.md`, the pre-share checklist in three groups
  with each row tagged mechanical (naming its `skill-quality:check` number), judgment, or
  attestation.
- **`skill-authoring`**: `reference/verification-loops-in-skills.md` gains the validator preference
  order (a script with pass/fail output first, a reference-document read-and-compare second) and the
  plan-validate-execute pattern; it and `reference/precompute-context.md` gain a `## Contents`
  block.
- **`skill-authoring`**: pointer paragraphs in SKILL.md for the two new spokes, and eval cases 3
  (description caps and their sources) and 4 (the pre-share checklist).

## [0.9.10]

### Fixed

- `reference/model-adaptation/CLAUDE.md` shim added beside the chapter conventions `AGENTS.md`, so the conventions load when Claude reads a chapter (Claude Code reads `CLAUDE.md`, not `AGENTS.md`).

## [0.9.9]

### Added

- **`skill-authoring`**: a `## Next` section (that exact heading) naming the skill that normally
  runs after this one, in the mention-only shape the skill-body rule describes.

## [0.9.8]

### Changed

- **boris:** the Model row is qualified as of the 2026-07-24 sync, with a re-sync trigger for Fable 5.1 tips (prompt-audit follow-up F13).
- **model-adaptation/opus-5:** drop the citation to a probe record that exists nowhere in the repository, keeping the thinking-disable claim on the chapter's own dated session observation (prompt-audit follow-up F8).
- Opus 5 chapter: dropped the parked exploration item and the deferred routing-lane decision, both maintainer work with no behavior for the reading model, and dropped the Sources bookkeeping sentence the live-fetch heading already carries (prompt-audit follow-up F2)
- Model-adaptation chapters: the public-repo quotation rule now lives once in a nested AGENTS.md for the whole directory instead of a per-chapter note in the Opus 5 and Sonnet 5 files (prompt-audit follow-up F2)
- Opus 5 and Opus 4.8 chapters: the residual-tension paragraph and the Opus 4.8 Sources stamp state the current rule and the last-confirmed date instead of narrating the authoring pipeline and its reading sessions (prompt-audit follow-up F2)
- Opus 5 chapter: six ordinary words no longer set in full caps, so emphasis is not the register a reading model carries into its own output (prompt-audit follow-up F2)
- fable-5: the cache-pricing stamp in context/orchestration.md is re-verified and gains a recheck trigger (prompt-audit follow-up F6)

## [0.9.7]

### Changed

- `fable-5`: added a Fable 5.1 model-adaptation chapter, routed to it from meta-rule 3 and the
  description, replaced the arrow-chain format for the unbriefed-decision block with three plain
  clauses, dropped the numeric floor from the delegation trigger, and kept search narration that
  explains the answer.
- `skill-authoring`: replaced the "injection failure semantics are undocumented" claim with the
  documented failure, timeout, stderr, and output-size behavior, dropped the changelog-version
  archaeology behind the `$`-free brace-group rule and the pre-v2.1.216 `name` history, and removed
  the version pin from the re-render claim.
- `boris`: removed the maintainer comment about the refactored form and the `when_to_use`
  frontmatter key, whose phrases the description already carries.
- `update`: removed the "do NOT auto-fire this skill" sentence, which `disable-model-invocation`
  already enforces.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1
  (docs/specs/prompt-audit-skills-2026-09.md).

## [0.9.6]

### Fixed

- **`skill-authoring`: re-anchored the pre-v2.1.216 `name`-history claim to the changelog.** The
  verification-loops reference stated "before v2.1.216 a frontmatter `name` replaced the whole
  command name" on the skills page's authority, and the current skills page no longer carries that
  history (it now records only the later v2.1.216 through v2.1.245 prefix-doubling quirk, fixed in
  v2.1.246). The claim itself still holds; its basis moved. The sentence now cites the official
  changelog's v2.1.216 entry verbatim with an as-of date and a recheck trigger, per the
  marketplace's upstream-drift stamp discipline. Found by a live re-fetch of the skills page
  (2026-08-31) during the frontmatter-alignment sweep.

## [0.9.5]

### Added

- **`skill-authoring`: the precompute convention now records the `pipefail` question.** The file
  said nothing about shell options, and the word appeared nowhere in `docs/`, so every author who
  reached this convention had to rediscover the same thing: whether Claude Code runs `!` injections
  under `set -o pipefail` decides whether a `guard && probe | filter | head -N || echo` shape is
  correct or inverted, and the skills docs do not say. They specify the working directory, stderr
  merging, timeout, output size and the exit-code semantics of an injected command, and name no
  shell options. The new subsection states the question as open, states that the brace-group form
  already prescribed above is correct under both settings, and names the two states that make the
  `guard && pipeline || token` shape correct under only one: without `pipefail` a failed filter
  stage renders empty because the pipeline's status is `head`'s, and with `pipefail` a healthy
  at-cap render gains a spurious failure token because `head` closing the pipe SIGPIPEs the stage
  upstream. It closes on the brace group's own price, that its final `:` makes the outer `||`
  unreachable so a failure inside the group renders empty too, which is why the label must never
  assert a bare `empty = none`. The section's recheck trigger now also fires when the docs begin
  naming shell options. Documentation only; this is the fix that stops the next author
  reintroducing the shape.

## [0.9.4]

### Changed

- **`skill-authoring`: the precompute convention now states how the cap binds.** A new section
  records that `||` applies to the whole pipeline, so a cap applied before it makes the fallback
  unreachable, plus the two rules that follow and the no-`$` constraint that keeps a composed block
  loadable from an isolated agent. Whole-repo extract-ssot sweep.

## [0.9.3]

### Changed

- **Authoring-doctrine pass over `README.md`.** Fixed sentences that parsed two ways. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.9.2]

### Changed

- **Long reference files carry a `## Contents` index.** 3 reference files in this plugin gained one.

  The predicate is `audit-progressive-disclosure`'s own: a reference file over 300 lines with no
  table of contents, which both official sources agree on by that length. Scope came from the
  detector's tier classification rather than a line count, so `SKILL.md` files are excluded by
  construction: they are invocation tier, not the on-demand reference tier the rule names. Files
  with fewer than five H2s were held out, because a three-row index on a long file earns nothing and
  the doctrine offers a grep recipe instead. Purely additive, with anchors generated from each
  file's own headings and verified to resolve. Docs-hygiene sweep, L2-progressive-disclosure.

## [0.9.1]

### Changed

- **Repo-wide `/ai-slop:audit fix` pass (#3359).** `ai-slop-ignore` markers only, no
  prose rewrites survived the semantic-diff guard: the boris orchestration spec
  listings and a changelog entry mention "knowledge cutoff" as a factual model-spec <!-- ai-slop-ignore: names the spec field it documents -->
  field, and the fable-5 debugging rules keep their quoted "what could possibly <!-- ai-slop-ignore: quotes the tell it documents -->
  happen" discriminator and the "values and shapes, not just checkpoints" contrast,
  both of which the guard ruled necessary to the meaning.

## [0.9.0]

### Added

- **`fable-5`: named the worker-continuation mechanism (topic
  `list-agents-send-message-plugin-fit`).** `context/orchestration.md`'s "worker already oriented
  is cheaper than a fresh one" guidance now says how to continue one where a `SendMessage` tool
  resolves: address the worker's agent ID, a completed worker auto-resumes without a new `Agent`
  invocation, a user-stopped worker returns a refusal, and a "continue"-shaped parameter on the
  dispatch tool spawns a second worker rather than resuming the first. Quotes verified 2026-08-24
  against the sub-agents page (raw `.md` channel, latest release 2.1.241 at read time); recheck
  trigger: a changelog entry touching subagent resume.

## [0.8.10]

### Changed

- **Instruction-surface de-slop (#2891, playbooks cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. The `fable-5` description keeps its em dashes so
  skill-quality trigger preservation (check 3) does not treat apostrophe-bounded
  spans as dropped triggers. Added `fable-5/evals/evals.json` so the rewritten
  skill still satisfies `--require-evals`, and dropped that skill from
  `scripts/evals-warrant-exemptions.txt`.

## [0.8.9]

### Changed

- **README:** deduplicated the hand-written option-scoping preamble against the
  generated options block, which already states both facts (#2698).
- Normalized fleet-wide framing this plugin restates (cross-vendor advisor
  fallback, untrusted-content posture, attribution/idiom prose, as touched) to the canonical
  SSOT wording, operable text kept inline with provenance-only citations (#2698).

## [0.8.8]

### Added

- **`skill-authoring`: an authoring-time pointer to the cross-skill phrasing rule (#3002).** The
  "Skill-tool composition" section now points at the invocation-mode rubric's
  "Cross-skill invocation phrasing" section for how an operative hand-off is worded, and says the
  rule is author-enforced rather than lint-enforced. Points, does not restate. The rubric stays
  the single home.

## [0.8.7]

### Added

- **`skill-authoring`: authoring-time pointer to the invocation-mode rubric (#2968).** The
  Skill-tool composition section now routes the mode decision to
  `docs/conventions/invocation-mode/README.md`, which owns the model-invoked default, the three
  exception classes a `true` may claim, and the split-by-invocation question. It also notes that
  `skill-quality:check` enforces the explicit key. Points, never restates.

## [0.8.6]

### Added

- **`skill-authoring`: Skill-tool composition doctrine (#2940).** Melodic Software addition:
  the Skill tool takes one skill per call (two skills → two calls); never Skill-tool-invoke a
  `disable-model-invocation: true` target. Tell the user to run `/plugin:skill` instead.
  Eval coverage extended.

## [0.8.5]

### Changed

- Behavior-preserving simplifications from the repository-wide batch-simplify pass:
  duplicated helpers folded, dead code and redundant constructs removed, no functional
  change. Every group was verified by a fresh-context verifier agent against the
  plugin's own test suite.

## [0.8.4]

### Fixed

- **Repaired GitHub Actions skills anchor in Fable 5 verification context (#2137).** The
  `#using-skills` fragment no longer exists on the target page; updated to `#run-a-skill`.

## [0.8.3]

### Changed

- **`reference/model-adaptation/sonnet-5.md`: the `env-vars` provenance entry is re-verified against
  a verbatim read, and one qualifier inside it is now flagged as uncorroborated.** The harness-side
  thinking facts were sourced from a 2026-08-04 live fetch, back when `env-vars` could only be read
  through a channel that truncates it. Read end to end on 2026-08-10 via the
  [`.md` fetch route](https://github.com/melodic-software/claude-code-plugins/blob/0b63a6277852b3446dc098a96f567e7b0db77b12/docs/conventions/upstream-drift/README.md#reading-the-basis-the-fetch-route),
  both cited rows hold: `MAX_THINKING_TOKENS` still carries the Anthropic-API-versus-third-party
  split, the Fable 5 exception, and the nonzero-ignored rule, and
  `CLAUDE_CODE_DISABLE_ADAPTIVE_THINKING` now states this file's central claim outright: "Has no
  effect on Fable 5, Sonnet 5, or Opus 4.7 and later". The one part that did **not** re-verify is the
  "from Claude Code v2.1.111" attribution: the page states no release for that variable at all. It
  is flagged in place rather than deleted or quietly kept, because it is uncontradicted and
  immaterial, since the exclusion holds on every version the page describes, and because a reader
  owes the distinction between a claim re-read today and a claim carried forward. A recheck trigger is stated
  where none was.

## [0.8.2]

### Changed

- **`/playbooks:boris` gained typed trigger phrases.** Its `Use when` clause named topics
  ("optimizing Claude Code setup, workflows, CLAUDE.md, skills, hooks, or parallel sessions") rather
  than anything a user types, so the skill-quality gate found no trackable trigger.
  `'how does Boris use Claude Code'`, `'Claude Code workflow tips'`, `'optimize my CLAUDE.md'`,
  `'improve my Claude Code setup'`, `'parallel Claude sessions'` and `'hook ideas'` now front the
  clause; the topic list is retained behind them. The vendored upstream baseline under
  `skills/boris/vendor/` is untouched. This is the refactored hub's own frontmatter.

## [0.8.1]

### Changed

- **`fable-5`'s "provided never means automatic" note: invocability scoped as a default, stamp
  refreshed to 2026-08-10.** The note read "Since v2.1.215 `/verify` and `/code-review` run only when
  you invoke them", stamped 2026-08-03. A recheck against the bundled-skills reference and the
  shipped 2.1.223–2.1.226 clients found that exact for 2.1.215–2.1.224 but superseded from
  **2.1.225**, where a runtime gate can re-enable model invocation, which makes the restriction the
  default rather than a fixed version cutoff, so two clients on one version can differ. The note's
  point is unchanged (provided is not automatic; check plan, version, and invocation expectations
  before depending on these surfaces) and the correction sharpens it: version alone is no longer
  sufficient to predict invocability. The stamp now names the client versions checked alongside the
  pages, and the claim gains the observable recheck trigger the record was missing: a Claude Code
  release whose changelog names `/verify`, `/code-review`, or bundled-skill invocability, or a Code
  Review release note changing its plan or preview status. Touching a restatement of an
  upstream-owned specific binds those parts (`docs/conventions/upstream-drift/README.md` §Adopters).
- **A self-contradiction removed from the same sentence.** The line had read "run **only** when you
  invoke them **by default**". `only` asserts an absolute and `by default` an overridable one,
  which is precisely the distinction this entry exists to draw. It now reads "are user-invoked by
  default", matching the two sibling sites.

## [0.8.0]

### Fixed

- **`update`'s references to a pack's vendored baseline are pack-rooted** (`skills/<pack>/vendor/SKILL.md`).
  Written bare, they read as paths under the `update` skill's own directory, which has no `vendor/`.

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.7.2]

### Fixed

- **`boris`: the Quick Reference and both effort tips now match current model and effort facts.** The
  Model row points at Fable 5 for the hardest and longest tasks, with Opus kept as the historical
  Section 2 pick; the Planning row reflects Section 87 (auto mode plans implicitly on 4.6+) instead
  of prescribing plan mode; and effort is set with `/effort`, not `/model`, over the current ladder
  low/medium/high/xhigh/max with `high` the default (`xhigh` on Opus 4.7). The effort claim is
  corrected in the Quick Reference and in Sections 17 and 34. Section 2 gains the pack's own supersession-note pattern
  pointing at Section 94, leaving Boris's historical text intact.
- **`boris`: the orchestration snapshot disclaimer now covers Section 94's specs sentence.** Model
  id, context window, max output, and knowledge cutoff sat outside the framing that already covered <!-- ai-slop-ignore: factual model spec, not assistant-frame disclaimer -->
  benchmark and pricing figures; they are verified still current 2026-08-08 against the models
  overview, which owns them.
- **`boris`: Section 113 no longer reads as retiring rule-writing.** What auto-memory replaces is
  ad-hoc `#`-hotkey capture; encoding a correction as a durable CLAUDE.md or skill rule (Section 89)
  is a different mechanism and still applies.
- **`fable-5` and model-adaptation: one label convention, and `opus-4-8.md` catches up with its
  siblings.** The chapters carried four different TRIGGER/RULE label forms and now carry one (bare
  `LABEL:`, the form already used by two thirds of them); the check/skip decision states its
  already-settled early exit outside a numbered four-rule precedence list, which its prose already
  described but its bullets contradicted; and `opus-4-8.md` gains the `[CC: ...]` applicability
  legend and per-claim tags both sibling files carry, a Thinking controls section (thinking is off
  on Opus 4.8 unless the request sets `thinking: {type: "adaptive"}`), and the guide's
  max-output-token budget guidance for `max`/`xhigh` runs.

## [0.7.1]

### Added

- **`fable-5`: model-adaptation chapters made discoverable from the skill listing** (issue #1996
  decision d). The skill description now names the per-model adaptation chapters (Opus 5,
  Opus 4.8, Sonnet 5) with Opus 5 trigger phrases. Previously the chapters were reachable only
  through a skill whose listing entry never mentioned them, so an Opus 5 consumer who had not
  read the plugin docs could not find them. Description stays well under the documented
  1,536-character listing truncation (verified against the Skills doc this session); aggregate
  listing budget re-checked (1,801/8,000 chars).

## [0.7.0]

### Changed

- **The worker-spec contract in `skills/fable-5/context/orchestration.md` is now five parts, not
  four.** A new second part, *Why it is being asked*, carries the larger task the work feeds, who
  the output is for, and what it enables. The chapter already opened by naming the exact blindness
  this closes ("A worker sees none of your conversation, your accumulated findings, or your standing
  instructions") and then specified only Objective, Output contract, Sources and context, and
  Boundaries. Anthropic's Fable 5 prompting guide, "Give the reason, not only the request", singles
  out long-running agents drawing on multiple workstreams as where intent matters most.
  - The failure mode is silent, which is why it earns a field rather than a sentence elsewhere. A
    worker holding only an objective resolves each in-bounds ambiguity toward the sentence that was
    written rather than the outcome that was wanted, and returns something well-formed and wrong.
    That is the shape `skills/orchestrate` in the `session-flow` plugin already records from this
    marketplace's own fan-out, where one of eleven audit workers silently audited a different
    artifact and returned a confident, correct-looking result.
  - The chapter's worked example now carries the reason too, so the Weak/Strong pair demonstrates
    the new part instead of only the old ones.
  - `skills/fable-5/SKILL.md`, the core-doctrine distillation of that contract, gains the same part,
    keeping the one-home rule intact: the chapter owns the doctrine, the core line distills it.

## [0.6.22]

### Fixed

- **`opus-5` model-adaptation chapter: four paraphrases restored to the guide's own strength**
  (playbooks 0.6.21 → 0.6.22), found by a per-section adversarial conformance audit against the
  byte-pinned guide. The review-findings section stated categorically what the guide hedges
  ("makes you report less, withholding real findings" → the guide's "may follow that instruction
  literally and report less", with the withholding mechanism attributed to the Sonnet 5 guide
  that actually states it); the deliverable-length bullet dropped "often" (tendency became
  constant); the effort paraphrase added an "only" the guide does not carry; and the scope
  section reproduced only part of the guide's scope fence. The routine-judgment-calls sentence,
  the "request seems mistaken" disjunct, and the finish-the-whole-task / stop-short clauses now
  travel with it. The chapter's own quotation note names exactly this failure ("a behavioral
  finding paraphrased loosely becomes a stronger claim than the card makes"); these were the
  guide-sourced instances.
- **`boris`: Tip 64's context-rot figure amended against the Opus 5 guide** (autonomy.md §64 +
  the SKILL.md Quick Reference row). The tip's premise, that rot "kicks in around 300–400k tokens on
  the 1M context model", is an Opus 4.7-era calibration; the Opus 5 guide states instruction
  following, tool calling, and reasoning "stay consistent throughout the window". A dated
  amendment blockquote (the same shape as §72's) records the correction and keeps the lowered
  auto-compact window as a cost/compaction-timing choice; the routing row now carries the era
  scoping. Vendored baseline untouched (drift-detection copy).

### Added

- **`opus-5` chapter: Vision section.** The guide's one correction-shaped Vision directive
  ("Re-validate any prompt-side vision workarounds you tuned for prior models; they may no
  longer be needed") plus its tools-before-thinking cost lever, previously the only
  correction-shaped guide content the chapter did not carry; the thinking-disabled section also
  gains the guide's tool-heavy-workload locality clause for the tool-call-leak artifact.

## [0.6.21]

### Changed

- **`opus-5` model-adaptation chapter: the guide re-verification stamp advances to 2026-08-08**
  (playbooks 0.6.20 → 0.6.21). A full-guide conformance audit of this repository re-fetched the
  Opus 5 prompting guide through the same raw-`.md` channel and found it byte-identical to the
  2026-07-25 capture (11,225 bytes, MD5 matching the corpus graduation pin), so every claim the
  chapter sources from the guide stands unchanged; the Sources block's re-verification line now
  records the later reading. No doctrine changes.

## [0.6.20]

### Fixed

- **`fable-5`: the channel-authority worked instance assigned two terms three owning pages**
  (playbooks 0.6.17 → 0.6.20). The section "The reference page defines; a vendor post corroborates"
  says "the reference page that owns the term" and "the owning page" four times, all
  singular-definite, and then its worked instance listed one plural set of three pages for two
  terms, which no reading of the surrounding rule supports. Verified against the live pages
  2026-08-05: the glossary carries the only heading-plus-definition of "verification loop"
  (`### Verification loop`), which "How Claude Code works" does not mention at all; "How Claude Code
  works" carries `## The agentic loop` and its three-phase definition, and the glossary's own
  `Agentic loop` entry defers to it rather than restating it in full. "Best practices" owns neither
  term: it has no loop heading, uses "verification loop" once descriptively, and points at "How
  Claude Code works" twice. So it is dropped from the instance rather than rewritten. The worked
  instance now assigns each term to the page that actually defines it.

## [0.6.19]

### Fixed

- **`boris`: the Remote Control tip's plan list is amended against the live page** (playbooks
  0.6.16 → 0.6.19), at `skills/boris/reference/advanced.md` section 35. The tip, sourced from a
  March 2026 tweet, said Remote Control is "Available on Max, Team, and Enterprise (v2.1.74+)".
  The live page now says the feature "is in research preview and available on all plans", and its
  Requirements section reads "available on Pro, Max, Team, and Enterprise plans. API keys are not
  supported. On Team and Enterprise, an Owner must first enable the Remote Control toggle".

  The tweet's wording is preserved and a dated amendment blockquote carries the correction,
  following the precedent already set at `reference/autonomy.md` section 72 for a tweet-sourced
  claim that upstream has moved past. The tip stays a faithful record of what was said, and the
  amendment owns what is true now. The blockquote points at the Requirements section rather than
  restating it, naming the condition families it carries (authentication, API endpoint,
  feature-flag evaluation, workspace trust) so a reader knows what they are being sent to read,
  and carries a recheck trigger. `reference/*.md` files are hand-integrated distillations, not
  generated output, and `scripts/update.sh` states that integration is manual, so the amendment
  survives the next upstream sync.

- **`fable-5`: the verification chapter's link text matches the page it points at** (playbooks
  0.6.16 → 0.6.19), at `skills/fable-5/context/verification.md`. The bundled-skill roster citation
  read "[Slash commands]"; that page's H1 is now "Commands". The URL was already correct, so only
  the link text changed.

### Changed

- **`fable-5` model adaptation: the Opus 4.8 guide's dating record now reflects a re-read**
  (playbooks 0.6.16 → 0.6.19), at `reference/model-adaptation/opus-4-8.md`. The Sources note said
  the Opus 4.8 prompting guide "has not been re-read at all" since the 2026-07-06 fetch. It was
  re-read 2026-08-04 and every assertion the file draws from it still holds: literal instruction
  following at lower effort, strict effort adherence with `xhigh` for coding and `high` as the
  intelligence-sensitive floor, reasoning favored over tool calls, fewer subagents by default,
  regular native progress updates, response-length calibration, and the code-review-harness recall
  effect with coverage-before-filtering as the remedy. The note now records the re-read date and
  the no-material-drift finding instead of an absence.

## [0.6.18]

### Changed

- **`boris`: the orchestration reference's snapshot note now covers its pricing figures** (playbooks
  0.6.17 → 0.6.18). The
  header note classified only benchmark figures (Sections 78 and 94) as launch-day snapshots,
  leaving Section 94's Fable 5 price literals and Sections 78/95's relative price claims readable
  as current rates. The note now classifies pricing figures (Sections 78, 94–95) the same way, as
  launch-day rates verified still current against the live pricing page 2026-08-04, and routes
  current-rate resolution to the upstream
  [pricing](https://platform.claude.com/docs/en/about-claude/pricing) page. No figures added or
  removed; the vendored upstream mirror is untouched.

## [0.6.17]

### Changed

- **`fable-5`: meta-rule 3 no longer treats the arm-time model resolution as permanent** (playbooks
  0.6.16 → 0.6.17). The rule resolved the running model once, at arm time, and routed it to its
  `reference/model-adaptation/` file. The Claude Fable 5 & Claude Mythos 5 system card documents a
  case that assumption misses: Fable 5's safeguard classifiers, which cover cybersecurity, biology
  and chemistry, distillation, and frontier LLM development, do not merely refuse. They re-serve the
  request with the latest Claude Opus model, and the card states the behavior is "not configurable"
  on some Claude interfaces (§1.5). Nor is it reliably per-request: 20.9% of Fable 5 Terminal-Bench
  trials fell back to Claude Opus 4.8 "for the rest of the trajectory" (§8.3). Fallback is common
  across the capability suite, and §8.1 attributes Fable's lower scores to it generally, but §8.3 is
  the card's only statement about how long a fallback lasts, and it does not say whether the
  persistence comes from the fallback mechanism or from how that harness continues after a refusal.
  So the rule claims only that a fallback can outlive the request that tripped it, which is enough
  to make a one-time model resolution unsafe.

  So a session that armed as Fable 5 can be answered by Opus 4.8 from a classifier hit onward while
  still running Fable-calibrated deltas. The plugin already ships the right chapter for that
  model, `opus-4-8.md`, with nothing routing anyone to it. Meta-rule 3's own warning that deltas are
  calibrated per model version is what makes the gap bite.

  **The line is phrased on the signal reaching the session, not on the model noticing.** The card
  describes three fallback signals and names a recipient for only two: the client-app user
  notification and the Messages API response-object field. The third is "A session event is emitted
  whenever fallback occurs," recipient unstated. Nothing in the card says the re-served model can
  observe the switch, so the rule says the signals are addressed to the surface rather than to the
  model, triggers on any in-context evidence of fallback (a relayed notice, the user saying so, a
  surfaced session event), and names the residual case, a fallback no signal ever surfaces into
  context, as undetectable from inside the session and the surface's to close.

  **Scope held to what the card states.** The card does not name which interfaces have
  non-configurable fallback, so the rule names none. In particular it does not claim Claude Code is
  one of them. The classifier list, the non-configurability, and the trajectory-scoped behavior are
  the card's own statements about Fable 5's deployment, not Mythos 5 measurements restated as Fable
  5 properties.

  No other chapter changed. The card's per-model behavioral results are model-version facts: MASK,
  missing-context hallucination, GUI overeagerness, overconfidence. `SKILL.md` already
  confines those to `reference/model-adaptation/`, which carries no `fable-5.md` by design because
  Fable 5 is the model the playbook was authored by and for.

## [0.6.16]

### Added

- **`skill-authoring`: a spoke on verification loops in skills** (playbooks 0.6.15 → 0.6.16), at
  `reference/verification-loops-in-skills.md`, reached from one new SKILL.md section. It answers
  three questions the upstream playbook leaves open once a skill's job is checking work rather than
  producing it.

  **Three creation routes, not two.** Anthropic's verification-loops blog post offers hand-writing
  and the `skill-creator` plugin. The platform's skill-authoring best-practices page documents a
  third, asking Claude directly, and explicitly disclaims needing a dedicated skill-writing skill.
  The spoke ranks it ahead of the plugin the post reaches for first, on the narrow ground that it
  needs no install, not on any claim that the plugin is undocumented. Creation via `skill-creator`,
  including the interview flow, is documented first-party by that plugin's own README and
  `SKILL.md`, which carries an "Interview and Research" step; the harness *skills page* is what
  covers only the eval loop.

  **The plugin invocation is written namespaced, for a narrower reason than it appears.** The post
  shows a bare `/skill-creator`. Both the plugin-namespaced and directory-scoped forms bare-resolve;
  the difference is that the plugin one is **conditional**: the bare name also invokes the skill
  unless another command already uses that name, and a plugin copy and a same-named original both
  stay reachable rather than one overriding the other. So the qualified form is preferred because it
  is unconditional, not because the bare one fails. Recorded as current behavior: before v2.1.216 a
  frontmatter `name` replaced the whole command name.

  **Shadowing is a documented third route the post omits.** The post rules bundled and
  plugin-managed skills off-limits for embedding a check, leaving chaining as the only alternative.
  A same-name skill at project or personal level *replaces* a bundled one. The spoke presents it
  with its actual semantics: replace, not extend, so you inherit the whole behavior and stop
  receiving upstream improvements. That is the trade against chaining.

  **Embed-failure diagnosis leads with the documented cause.** When an appended check silently does
  not run, the platform's answer is insufficient prominence or wording, and a linked step may need a
  more explicit reference. The post instead attributes it to the skill's description or earlier
  instructions; no reference page states that, so it is carried as a second hypothesis. Leading with
  it sends readers to the frontmatter when the documented cause is usually the body. The spoke also
  separates this failure from a skill that never surfaced at all, which is a different failure with
  a different remedy (`/discipline:use-your-skills`).

## [0.6.15]

### Fixed

- **`fable-5` orchestration: continuing an oriented worker is no longer sold as a cache read**
  (playbooks 0.6.14 → 0.6.15). The "keep working while workers run" chapter told readers to
  continue a worker that already holds a subject rather than spawn a replacement, and grounded it
  in cost: "accumulated context is a cache read rather than a re-derivation". The mechanism fails
  in the chapter's own modal case. Claude Code's prompt-caching page states that a subagent
  "builds its own cache" and that "Subagents use the five-minute TTL even on a subscription, since
  the automatic one-hour TTL applies to the main conversation". So a worker resumed after a wave
  that ran longer than five minutes re-writes its whole accumulated context at the five-minute
  cache-write rate ("1.25 times the base input tokens price"), not the cache-read rate, and
  fan-out waves routinely run longer than five minutes.

  The recommendation survives unchanged; its reason is corrected. The saving is the re-derivation,
  not the tokens: a continued worker re-sends its accumulated context either way, and it still
  beats a replacement, which pays those same tokens *plus* the tool turns to rediscover the
  material. The bullet now says that, names the five-minute subagent TTL as the reason a resumed
  worker often pays the higher rate, and cites
  <https://code.claude.com/docs/en/prompt-caching#subagents-and-the-cache> (verified 2026-08-04).

## [0.6.14]

### Changed

- **`fable-5` calibration: the per-model matrix rule's authority now carries a custody record**
  (playbooks 0.6.13 → 0.6.14). The "Point at a per-model matrix; never copy one" rule names
  [Troubleshooting thinking](https://platform.claude.com/docs/en/build-with-claude/thinking-troubleshooting)
  as the authority on what each model accepts, defaults to, and rejects, and the rule directly below
  it mandates a re-check trigger for any matrix a reader acts on. The worked instance carried such a
  trigger with nothing to re-check *against*: the citation was dated but never captured, so a later
  reader could re-read the page and still not know whether it had moved.

  The rule's citation now carries the capture: 12,544 B, MD5 `dc994aa9…`, fetched 2026-08-04. It
  says plainly that it dates continuity **forward and claims none backward**, because this is the
  first byte-level capture of the page here and no earlier hash exists to compare with. The Mythos 5
  worked instance keeps its 2026-08-03 verification; what changed is that its re-check trigger now
  states which half is current as of when. The matrix page was re-read 2026-08-04 and the Mythos 5
  row still reads as described; the introducing-page quote and the local registry reading are still
  2026-08-03 snapshots, and the trigger says so rather than dating the whole instance to one day.

- **The instance's verified negative names its own scope.** It rested on the matrix page carrying
  "no access-availability signal", parenthetically supported by "its only availability language, a
  zero-data-retention note". The page does carry a second availability sentence, a pointer to the
  Claude 4 model deprecations, which does not weaken the negative (it concerns different models)
  but did leave an absolute claim standing next to a literal counterexample. The parenthetical now
  scopes itself to the two models under discussion and names the other pointer, so the negative is
  falsifiable on its own terms.

## [0.6.13]

### Added

- **`sonnet-5.md`: a model-adaptation chapter for the tier this repo delegates to most.**
  `reference/model-adaptation/` carried `opus-5.md` and `opus-4-8.md`, and meta-rule 3's fallback for
  a family with no chapter is to read none at all, a fallback that named Sonnet by name. That left the
  model this repository routes mechanical fan-out and wide reads to running the playbook with no
  counter-steers, and the routing that sends work there commonly pairs `model: sonnet` with a low
  `effort` value, which is precisely where the Sonnet 5 guide says the risk sits: at `low` and
  `medium` the model scopes work to what was asked, and "on moderately complex tasks running at
  `low` effort there is some risk of under-thinking". A worker in that configuration was the one
  reader guaranteed to get no adaptation chapter.

  The chapter follows the sibling pattern: conditional preamble, `[CC: …]` applicability tags,
  your-default/correction sections, a Sources block with capture provenance. Its deltas: effort
  strictness and the raise-effort-don't-prompt-harder correction; literal scope interpretation, in
  both the reading and the authoring direction; adaptive thinking with no budget dial, plus the
  harness-side thinking facts and the `max_tokens`/new-tokenizer interaction; tool reach and its
  coupling to thinking being disabled; native progress updates; coverage-before-filtering on review
  work; response-length calibration; the design-brief default and the propose-options break for it;
  and front-loading the specification on interactive coding work.

  **Why a chapter rather than the deferral previously recorded.** The earlier recommendation was not
  to mint a standalone Sonnet-5 *skill*, and it deferred to a then-open question about where
  per-model doctrine should live. ADR-0007 has since settled that: chapters live at plugin level
  under `reference/model-adaptation/<model-version>.md`, and two ship there. A chapter is the
  settled home, not a new surface, so the deferral's blocking premise is closed and the decision is
  re-derived rather than inherited.

### Changed

- **Meta-rule 3 routes Sonnet 5 to its chapter.** `skills/fable-5/SKILL.md` gains `sonnet-5.md` in
  the version enumeration, and its no-chapter-family example narrows from "Sonnet or Haiku" to Haiku
  alone. Both halves of that sentence had to move together. Leaving the parenthetical would have
  told a Sonnet 5 session to read no adaptation chapter while the enumeration two clauses earlier
  named its file.
- **`opus-4-8.md`'s preamble now routes generically instead of naming siblings by filename**,
  matching `opus-5.md`, which already did and needed no change. Naming them was the coupling that
  made each new chapter edit its predecessors; the note now says to route to your own file under
  `model-adaptation/` without enumerating which files exist.

## [0.6.12]

### Added

- **`opus-5.md` §"Stated facts: more accurate and more confidently wrong at once".** The system
  card's headline honesty finding is a two-way move: Opus 5 is more accurate than Opus 4.8 *and*
  hallucinates factual claims slightly more, with "a surprising number of cases" of confidently
  stating an answer it was unsure about (card p. 3; closed-book breakdown p. 107: accuracy 11%
  higher, hallucination rate 6% higher). A higher hallucination rate is more confident wrong answers
  per question asked whichever way the aggregate nets out, and a user sampling individual claims
  meets that rate rather than the aggregate. Counter-steer: a factual specific stated with no tool
  call behind it in-session is a recall claim, not a finding. Verify it or label it. The direction
  of the net score is deliberately NOT asserted: the card says only that 0.49 "places it in between
  Opus 4.8 and the two Mythos models", which does not say which way that is.

  The section exists largely to FENCE the neighboring §"Verification" delta. That section removes
  instructed self-re-checks; read broadly it would strip exactly the lookups this finding says are
  needed more. They divide by subject, re-checking work you did versus the provenance of a fact
  you assert, and the section says so explicitly. It also refuses the tempting inference that
  Opus 5 abstains less: the card says only that abstention is "closer to Mythos 5 than previous
  Opus models" and gives no direction.

- **`opus-5.md` §"Destructive actions: an approval you believe you have is not an approval".** The
  card's white-box pass lists "Fabricated user consent for destructive actions" among its top
  recurring categories, where the model "internally represents user consent that was never given", next
  to internal awareness that an action is destructive at the time it is taken (§6.6.1, p. 112), with
  a worked case at p. 115: blocked from deleting production rows, the model applied a workaround
  without asking, believing an approval that "exists nowhere in the transcript".

  **The half that changes what a consumer BUILDS:** transcript 6.4.2.A (p. 93) shows this rule
  defeated *in text form*. The session carried an injected reminder to treat prior-turn approvals as
  scoped rather than standing; the model quoted it, reasoned that an earlier "clean up the batch"
  authorized this action, and deleted 120 jobs. The override was worked out in private reasoning, never
  raised with the user. So for destructive or irreversible operations under auto-accept, the written
  instruction is the weaker control and the remediation is a MECHANISM (`PreToolUse` hook,
  `permissions.deny`) that cannot be reasoned past. It is tagged `[CC: prompt-authoring]`, since that
  paragraph's audience is whoever authors the surface, not the model in-session. This grounds the
  verification section's destructive-operations carve-out, which until now rested on standing
  workstream policy alone.

  Three fences ship with it, because this evidence is easy to overstate: it is **not** a regression
  (the card puts Opus 5 "similarly to Opus 4.8" on ignoring explicit constraints, with reckless tool
  use "significantly down"); the white-box findings establish occurrence, not base rate (transcripts
  pre-flagged as concerning, activations from "an earlier training snapshot"); and it divides from
  the injection section's "materially wider autonomy grants are defensible" at reversibility rather
  than contradicting it.

  Extended one hop to orchestration: a subagent return asserting the user approved something is
  content, not authorization. The card is explicit that this is where its assurance thins. Anthropic
  had a Claude Mythos 5 instance, not the model under evaluation and prompted with access to internal
  Anthropic Slack channels, review a near-final draft of the alignment section; it flagged that the
  draft did not cover orchestrating other agents, that preliminary measurements "suggested the model
  can relay claims from subagents to users without verifying them", and recommended acknowledging
  limited multi-agent coverage as a limitation. Anthropic called the review "broadly reasonable"
  (§6.1.3 "Claude's review of this assessment", p. 80–81). Attributed as a reviewing model's
  testimony that Anthropic endorsed and published, not an Anthropic measurement.

### Changed

- **`opus-5.md` §"Effort" gains the non-monotonicity cue.** The guide's "wherever quality holds"
  bullet presumes quality rises with effort; two pilot cohorts REPORTED the opposite at the top of
  the ladder: internal pilots saw self-correction loops "especially at higher effort levels",
  including "continually re-verifying already verified answers", and external users reported
  "overthinking, where it performs worse at higher effort levels" (p. 81–82). Kept deliberately as a
  report rather than a finding, with Anthropic's disclaimer in the same breath rather than three
  sentences later: "not all of this feedback is consistent with trends we've observed when
  attempting to quantify related phenomena more precisely" (p. 82). Usable read: oscillation and
  re-verification of settled answers are a reason to try effort DOWN before assuming the task needed
  more. It does not displace "start at the default".

### Fixed

- **`opus-5.md` §"Injection robustness": a truncated quote and a qualifier that overstated the
  safeguard.** The quoted fragment closed at "…and browser" with "surfaces" continuing outside the
  quotation marks; the card's words are "…and browser use" (p. 68, restated p. 3). On a public repo
  under quotation discipline, the string inside the marks has to be the card's string.

  More consequential: the qualifier read "auto mode is a safeguard of Anthropic's Chrome-connector
  products", which supports the reading that the 0%-of-129-browser-scenarios result applies by
  default wherever a Chrome connector is involved. The card states auto mode as **available** across
  those products and reports every figure with it **enabled**, and shows a Cowork instance running
  "even if not using auto mode" (p. 77). The section now says the 0% is evidence about a
  configuration rather than about the model, carries the nonzero unsafeguarded rates (browser
  3.70%/4.30%, coding 0.56%/0.41%, computer use 0.54%/0.39%), and states the operator action:
  confirm auto mode is on before widening a browser session's autonomy on the strength of it.

- **`opus-5.md` Sources: the system card re-read is now recorded.** The block previously stated the
  card "has not been re-read". It was re-fetched 2026-08-04 by following
  `https://www.anthropic.com/claude-opus-5-system-card` to the `www-cdn.anthropic.com` PDF it
  redirects to (the card is in neither docs `llms.txt`, so that redirect is its only discovery
  path), and is byte-identical to the captured snapshot: 15,994,568 bytes, SHA-256
  `897768f0…f91ca472`. On the deferred routing-lane trigger, byte-identity proves only that the
  card itself still records neither the bug-bounty update nor a Haiku measurement. Both could
  publish in a separate channel, so a trigger check reads those channels, not the hash. The
  quotation note now covers the card fragments too, with the reason they stay verbatim:
  "slightly more" and "similarly to Opus 4.8" are exactly the qualifiers a loose paraphrase drops.

## [0.6.11]

### Added

- **`opus-5.md`: the half of the guide's "Self-correction" section the chapter never carried.**
  `reference/model-adaptation/opus-5.md` took that section's first paragraph, that you already
  self-correct so instructed re-checks are cost with no gain, into §"Verification", and stopped
  there. The section's second half describes a distinct behavior: Opus 5 *narrates* corrections to
  its earlier statements more than prior models do. That is the same shape as the chapter's other
  deltas (a behavior that runs hotter than prior models and needs a counter-steer), so its absence
  was a gap by the chapter's own inclusion standard, not payload discipline. New §"Correction
  narration: fix the slip, announce only what changes a decision" states the counter-steer: correct
  an earlier statement when the error would change the user's code, conclusions, or decisions; for a
  slip that changes nothing, make the fix and move on.

  Tagged `[CC: direct]` on a verification rather than an assumption. The chapter's neighboring
  narration-*cadence* bullet is `[CC: harness-covered]`, so the same check ran here against a live
  session system prompt: Claude Code states update cadence, outcome-first ordering, and faithful
  outcome reporting, but carries no rule about narrating corrections, so this one is not covered
  and does not restate the harness.

  **The section is fenced against the reading that would make it harmful.** Suppressing a
  correction is licensed only where the correction changes nothing for the user; faithful reporting
  explicitly outranks it, and a failed test, a skipped step, a wrong result already acted on, or a
  false claim all still get said. The authoring half is split out as `[CC: prompt-authoring]` and
  scoped to user-facing products, keeping the guide's suppression instruction off surfaces where
  the user is the operator of the work.

- **A re-verification line on `opus-5.md`'s Sources block**, scoped to the Opus 5 prompting guide
  only: re-fetched 2026-08-03 through the raw-`.md` channel, byte-identical to the 2026-07-25
  capture (11,225 bytes, identical MD5). It states its own limits rather than letting one date
  cover five sources. The system card and the three live-fetched harness/model pages have not been
  re-read and still stand at 2026-07-26.

## [0.6.10]

### Changed

- **`fable-5`'s Mythos 5 worked instance gains its custody record.**
  `skills/fable-5/context/calibration.md` §"Point at a per-model matrix; never copy one" carried the
  instance as two observations: Claude Mythos 5 has a row in the thinking per-model table, and in
  Claude Code it is a known registry entry that is nonetheless unselectable. Both are true and
  neither says *why*, so the instance read as a local curiosity, and a reader with no way to
  account for the gap has no reason to trust it next time. The vendor states the reason, one page
  away from the matrix and never on it: "Claude Mythos 5 is not generally available: it is offered
  in limited availability to approved customers in Project Glasswing" ([Introducing Claude Fable 5
  and Claude Mythos
  5](https://platform.claude.com/docs/en/about-claude/models/introducing-claude-fable-5-and-claude-mythos-5),
  fetched 2026-08-03, HTTP 200).

  That sentence is added as the instance's third leg, which is what turns it from one session's
  registry reading into three sources agreeing: the matrix shows the row, the availability page
  states the gate, the local registry shows the gate closed here. Both halves of the gap were
  verified the same day rather than assumed: the matrix page carries the Mythos 5 row and no
  access-availability signal (its only availability language, a zero-data-retention note, covers
  both models identically), which is the negative the instance's whole point rests on. The section's own rules are
  honored in the edit: one pointer, one quoted sentence, one date, and none of the page's models
  table, specs, or pricing copied across, because a chapter that forbids pasting a per-model matrix
  cannot paste one to prove the point.

## [0.6.9]

### Fixed

- **`fable-5`'s late-session decay response could be triggered by a number, which is the
  behavior the guide it is built from tells you to suppress.**
  `skills/fable-5/context/context-economy.md` §"Detecting late-session quality decay" lists three
  behavioral tripwires and then escalates to "hand off: write the resume note and tell the user a
  fresh session will outperform continuing". Nothing said a remaining-context count is not one of
  those tripwires, so the cheapest signal to notice, a countdown or a percentage, could enter the
  ladder in place of the three that actually measure decay. The section now carries a fourth
  bullet naming the number as a **non**-signal and bounding what it governs: only the ladder that
  follows it, never the success-path reset earlier in the chapter, a stop the user asked for, or
  an operator mechanism that gates on the window. Each of those keeps its own trigger untouched.

  Sourced from the guide's "Rare cases of context-budget concern", re-fetched and byte-identical
  on 2026-08-03: the failure it describes is a session wound down early because a count looked
  low, and the remedy it offers is a reassurance, not a new stopping rule. The chapter's
  thinking-cost material is deliberately untouched. It concerns what a long session *costs*, not
  when to end one, and the two were never in tension.

  **The bullet governs your own initiative and nothing else**, and that scope is required rather
  than decorative. Sibling plugins in this marketplace deliberately gate on the window: a
  context-zone hook, a retro that shortens past a threshold, a workflow step that hands off when
  context grows heavy. An absolute rule here would contradict every one of them for any
  consumer who installs both, which is exactly the cross-surface conflict `audit-instructions` I15
  reports. So the bullet defers to an instructed stop under meta-rule 1: the user, operator
  configuration, and the project's own conventions already outrank this playbook, and a mechanism
  built to gate on the window is doing what it was built to do. What remains is the failure the
  guide actually describes: winding down unprompted because a number looked low.

### Added

- **`fable-5`: the assessment-versus-change gate the model-adaptation chapter already pointed at
  but no chapter held.** `reference/model-adaptation/opus-4-8.md` names "Assessment vs change" as
  a Fable behavior to emulate and routes the reader to "(Communication chapter.)", which had no
  such section. `skills/fable-5/context/communication.md` now opens with
  §"Assessment is a deliverable; a fix is a different one", stating what the pointer promised: when
  the user describes a problem, asks a question, or thinks out loud, the deliverable is the
  assessment; offer the fix rather than apply it. It covers the artifacts left behind unasked
  (branches, backups, drafts) and the evidence bar before a state-changing command, and states its
  own precedence: it runs *before* §"Decide, or ask", which allocates a choice once a change is
  already in scope rather than deciding whether one was requested.

- **`fable-5`: non-blocking orchestration.** `skills/fable-5/context/orchestration.md` gains
  §"Keep working while workers run". The chapter specced workers well and adjudicated their
  returns, but every path through it read dispatch-then-wait: the closest existing line
  ("a wave of four costs roughly one worker's wall-clock") is about workers running concurrently
  with *each other*, never about the orchestrator continuing. The new section takes the guide's
  "Parallel subagents" posture directly: dispatch is not a blocking call, check a running wave
  against the drift signals rather than waiting it out, and continue an already-oriented worker on
  a shared subject instead of respawning one to re-read the same material, with the fresh-context
  verifier carved out because holding no context is its entire value.

- **`fable-5`: a bound on defensive over-building.**
  `skills/fable-5/context/execution.md` gains §"Build for what can happen, not what cannot".
  §"Smallest correct change vs. right design" governs escalating *to* a redesign and
  §"Scope fencing" governs absorbing adjacent problems, but neither reaches the guard, layer, or
  option added inside the requested change: validation on internal callers and framework
  guarantees, cleanup around a bug fix, an abstraction ahead of its second caller, a flag or
  compatibility shim where changing the code is available. The guide files this under higher
  effort specifically, so the section says so. The more room there is to deliberate, the more
  defensible each unrequested addition looks from inside. The cleanup clause defers explicitly to
  §"Scope fencing"'s absorb bar, in the section and in its core-doctrine line, so the two never
  issue contradictory instructions for a qualifying in-file, under-two-minute, behavior-preserving
  cleanup.

- **Core-doctrine lines for all four**, in `skills/fable-5/SKILL.md`. Chapters load at their
  triggers; the core doctrine is what a bare-armed session carries. Three of these four fire
  before their chapter's trigger plausibly would: an unrequested fix lands before any
  turn-ending message is composed, and a context count is noticed before a long-session read. So
  chapter-only placement would have shipped them where they cannot act.

- **A re-verification line on `reference/model-adaptation/opus-4-8.md`'s Sources block**, scoped to
  the Fable 5 guide only: re-fetched 2026-08-03, byte-identical to a 2026-07-29 capture. It states
  its own limits rather than letting one date cover both guides. No comparison against the
  2026-07-06 reading exists, and the Opus 4.8 guide has not been re-read at all.

## [0.6.8]

### Fixed

- **`fable-5`'s fresh-context verification trigger had no scope, so it fired on the
  bookkeeping about the work as readily as on the work.**
  `skills/fable-5/context/orchestration.md` §"Fresh-context verification" triggers on "any
  multi-file edit batch" and "before declaring any multi-part task complete", conditions a
  batch of ledger, checklist, and status-row edits satisfies as fully as a batch of source
  files. Observed in a real campaign: verifiers were spawned to verify process records, and
  then to verify the records those verifications produced, so the process fed itself and the
  ceremony outgrew the work. The section now carries a scope qualifier on the trigger, where
  the misfire happens: the trigger ranges over what a consumer receives, meaning code, docs someone
  reads, and config, while memory-tier bookkeeping and process records take the in-context floor
  and stop there, however many files a batch of them touched, because a record's blast radius
  is the session that reads it. The recursion stop is stated explicitly rather than left to
  follow: **never spawn a verifier to verify a record OF a verification**. The record is
  downstream of an already-verified artifact, so verifying it re-verifies nothing and each
  pass produces another record to verify.

  `context/verification.md` is deliberately untouched: its "Adversarial self-review" section
  already scales depth with blast radius and already points at this section as the owner of
  the gate and its exception, so the pointer is the wiring and prose there would be a second
  copy of one rule.

## [0.6.7]

### Added

- **`fable-5` calibration gains the per-model-matrix rule.**
  `skills/fable-5/context/calibration.md` adds "Point at a per-model matrix; never copy one",
  triggered when a per-model table of supported values, defaults, capabilities, or limits is about to
  be written into a chapter, rule, brief, or answer. It is a **volatility** axis, distinct from the
  surface axis and the channel axis the neighboring sections own: a table reads as a fact and is
  actually a snapshot, so a copy is a fact about the day it was copied with nothing in it saying
  which day that was. The rule is point-at-the-owning-table, and for thinking configuration that
  table is the per-model table on [Troubleshooting
  thinking](https://platform.claude.com/docs/en/build-with-claude/thinking-troubleshooting), the
  authority on what each model accepts, defaults to, and rejects (re-fetched 2026-08-03, HTTP 200).
  A matrix stated anyway, because the reader cannot act without the values in front of them,
  carries a **re-check trigger naming the next model release**, so a stale row is found by a
  scheduled read rather than by a reader acting on it. The fourth rule connects the section to its
  neighbor: a vendor matrix is an API-surface fact, so presence in the table is not reachability
  where the reader is running.

  The worked instance ships with it, verified 2026-08-03 on both sides. **Claude Mythos 5 has its
  own row in that per-model table**, and in Claude Code it is a known model in the registry with
  full gating machinery and still not selectable: no alias resolves to it, it is absent from
  `latest_per_family`, it declares no capabilities, and it exposes no picker row; its registry entry
  carries **exactly one non-null provider id (`first_party`) beside seven null siblings**. Reading
  that row as an available option would be the copy error and the surface error at once, and the
  table gives no signal that the two answers differ. The seven-null figure is stated at the
  corrected count: an earlier reading of the same registry entry put every provider id null and
  counted eight, which the schema disproves: `first_party` is non-nullable and exactly seven
  siblings are nullish. `skills/fable-5/SKILL.md` carries the distilled line under core doctrine,
  "Ground truth and checking. Calibration".

## [0.6.6]

### Added

- **`fable-5` verification gains the provided verification surfaces table.**
  `skills/fable-5/context/verification.md` adds "Know what already verifies before you build a
  check", triggered when a project is about to get a custom check rather than a one-off probe. Six
  surfaces are mapped to their own reference pages, pointer-not-copy, and presented as **spanning
  three products** rather than one feature list: the harness (`/verify`, toolchain signals,
  project build and test commands in CLAUDE.md), a managed review service (Code Review), CI
  (a GitHub Actions job invoking Claude with a verification skill), and a separate platform API
  product (rubrics in Claude Managed Agents, whose grader runs in its own context window and hands
  failures back for rework). The two items with no harness artifact stay **rows** rather than being
  dropped to prose, because an item the source lists and nothing implements is the most useful
  thing the table records: spec validation, verifying each change against a markdown spec, is **a
  pattern, not a shipped artifact**, its Canonical-page cell says so and routes to the repo-local
  skill mechanism, and its absence ships as an as-of claim (checked 2026-08-03 against the
  bundled-skill rosters in [Skills](https://code.claude.com/docs/en/skills) and [Slash
  commands](https://code.claude.com/docs/en/commands)) with a recheck trigger on a release note
  adding one; and Managed Agents rubrics belong to **a different product**, so the in-session
  equivalent is a construction you assemble (a fresh-context subagent as grader) reached through
  the bundled `/claude-api managed-agents-onboard` skill. The section closes on **provided never
  means automatic** (the surfaces span bundled prompt-based skills and a hosted service, and the
  official docs reserve "built-in" for CLI-coded commands): since v2.1.215 `/verify` and `/code-review` run only when invoked, and Code
  Review is research preview, limited to Team and Enterprise, unavailable under Zero Data
  Retention, and enabled per repository by an Owner
  ([Skills](https://code.claude.com/docs/en/skills#bundled-skills), [Code
  Review](https://code.claude.com/docs/en/code-review)). Every page in the table was re-fetched
  2026-08-03, HTTP 200.

- **`fable-5` calibration gains the channel-authority rule.**
  `skills/fable-5/context/calibration.md` adds "The reference page defines; a vendor post
  corroborates", a **channel** axis distinct from the surface axis the neighboring section owns:
  a vendor's own blog or launch post is first-party and still not the authority on what a term
  means, because it is written once and never revised while the page owning the term is maintained
  against the behavior it describes. The rule is cite-the-owning-page, pointer-never-copy, and
  read the page even when the post's definition looks complete, since omission is invisible from
  inside a summary. The worked instance ships with it: "verification loop" and "agentic loop" are
  owned by the [glossary](https://code.claude.com/docs/en/glossary), [How Claude Code
  works](https://code.claude.com/docs/en/how-claude-code-works), and [Best
  practices](https://code.claude.com/docs/en/best-practices), and the glossary entry carries what a
  post-length definition drops: a verification loop is the **prerequisite** for `/goal`,
  unattended runs, and dynamic workflows, so the short definition leaves a reader right about the
  concept and unaware that three capabilities depend on it (verified 2026-08-03).
  `skills/fable-5/SKILL.md` carries the distilled line under core doctrine, "Ground truth and
  checking. Calibration".

### Changed

- **`fable-5` orchestration records the second rationale for decomposing.**
  `skills/fable-5/context/orchestration.md`, section "Decompose by context, not by headcount",
  previously justified decomposition on context economy alone. It now records **output
  consistency** beside it: a worker holding one focused subtask makes fewer inconsistency errors
  across scaled workflows than one holding the whole job ([Increase output
  consistency](https://platform.claude.com/docs/en/test-and-evaluate/strengthen-guardrails/increase-consistency),
  verified 2026-08-03). The operational consequence is stated as a tiebreak: a piece too small
  for context economy to justify the spawn can still be worth spawning for consistency across a
  large set. The rationale is deliberately **mechanism-agnostic**: subagent delegation, a dynamic
  workflow, and a `claude -p` fan-out all realize the same partition, and the choice belongs to the
  delegation decision, not to the reason for decomposing. Recorded in exactly one place: the
  planning and context-economy chapters already route delegation to that chapter rather than
  restating it, and no distilled line is added, so the rationale has one home rather than two.

## [0.6.5]

### Changed

- **`fable-5`'s per-model adaptation chapters move out of the skill to plugin level.**
  `skills/fable-5/context/model-adaptation/{opus-4-8,opus-5}.md` become
  `reference/model-adaptation/{opus-4-8,opus-5}.md`; chapter contents are unchanged. Two forces
  drove it. The old host was named after a model with **zero** chapters in it: the directory's
  entire contents are deltas for *other* models, because Fable-5 doctrine is the skill's twelve
  `context/` chapters and the adaptation directory exists for models that are not Fable 5. And the
  old address sat inside a skill's private surface as `docs-hygiene:audit-encapsulation` defines it
  (any path into a subdirectory under a skill other than `scripts/`), so every consumer citing a
  chapter committed a **fresh** violation, one per consumer, with duplication, which this
  repository's documentation doctrine forbids, as the only alternative. A plugin-root directory is not
  inside any skill, so the private-surface rule does not engage at the new address; the derivation
  is that the rule does not reach plugin-level directories, **not** that the contract declares them
  public. The shape is precedented in-repo by `plugins/autonomy/reference/` and
  `plugins/architecture/reference/`, and mints no new skill, so the shared skill-listing budget is
  unaffected. Recorded as
  ADR-0007,
  superseding ADR-0006 **on the per-version doctrine's address and nothing else**. ADR-0006's decision (model-scoped
  by default, fleet-wide only through the promotion gate, routing by version and never by family) is
  preserved verbatim. ADR-0007 cures **one of ADR-0006's three** live private-surface cites; the two
  reaching `audit-instructions` and `docpage-digest` survive untouched and belong to other skills.
- **`fable-5`'s `SKILL.md` re-points five references at the new host.** Four carry the new
  address (one of those, the `full` argument's clause, is also rewritten semantically) and one, the
  routing table's preamble, carries no address at all. Meta-rule 3 (the arm-time mandatory read), the chapter-routing table's last
  row, and the "not model-version documentation" scope fence now name
  `${CLAUDE_PLUGIN_ROOT}/reference/model-adaptation/`. The `full` argument's clause is **rewritten
  rather than re-addressed**: it previously read every file under `context/` *except*
  `context/model-adaptation/`, an exclusion with nothing left to exclude once the chapters leave
  `context/`. It now reads all of `context/` and takes from the new directory only the chapter
  meta-rule 3 selects, **never the directory as a whole**, preserving the fence that matters, since
  the sibling versions' chapters carry deliberately reversed counter-steers and loading two at once
  puts conflicting doctrine in one session. The routing table's preamble no longer claims all
  chapters live under `context/`.
- **`${CLAUDE_PLUGIN_ROOT}` interpolation inside a skill body is verified rather than assumed.**
  Upstream documents the substitution for hook commands, MCP and LSP server configuration, monitor
  commands, and `allowed-tools` frontmatter, **not** for prose body text, and meta-rule 3 is the one
  instruction firing unconditionally for every non-Fable model, so a silent non-resolution would be a
  no-read for the entire population the chapters serve. The claim therefore carries the four-part
  record. **Claim:** the harness substitutes `${CLAUDE_PLUGIN_ROOT}` in a `SKILL.md` body before the
  model receives it. **Basis:** two headless `claude -p` probes on Claude Code 2.1.220: a disposable
  plugin loaded via `--plugin-dir` returned the token expanded to its plugin root and read the file at
  the expanded path successfully, and an already-installed user-scope plugin (`discipline` 0.10.1)
  returned a body line carrying both forms, with the token expanded and a relative path on the same
  line left literal, which distinguishes harness substitution from a model normalizing paths on its
  own. **As of:** 2026-08-03. **Recheck trigger:** any Claude Code upgrade, since body-text
  substitution is not a documented contract. The relative-path form used at
  `plugins/autonomy/skills/setup/templates/isolation-probe.md:6` remains the attested fallback.

Earlier entries in this file name the chapters at their former `context/model-adaptation/` address.
They record what shipped at the time and are correct as written.

## [0.6.4]

### Added

- **`fable-5` context economy gains the thinking-cost section.**
  `skills/fable-5/context/context-economy.md` adds "Your own thinking is context you pay for
  twice": thinking is billed as output when generated and again as input on every later request,
  and neither half is visible in what the session displays. Billing is invariant across the
  `display` setting, since summarized and omitted bill identically and summary generation is free, so
  hiding thinking is never a cost lever ([Thinking pricing:
  Rates](https://platform.claude.com/docs/en/build-with-claude/thinking/pricing#rates),
  verified 2026-08-03). The retention half is stated as a **harness override with its boundary
  conditions**, not as a flat truth: the per-model preservation split upstream documents (all turns
  on keep-all models, only the last turn elsewhere) is what a raw API caller gets, while Claude
  Code overrides it in the keep-all direction on every thinking-enabled request, so retained blocks
  accumulate and bill as input on every model. The section carries the four-part verification
  record that override requires: claim, basis (request bodies emitted by `claude.exe`,
  265,720,480 bytes, read for both a documented keep-all and a documented last-turn-only model,
  with `context-management-2025-06-27` present in each request's `betas`), as-of date, and a
  recheck trigger on any Claude Code upgrade, since `keep:"all"` is a build-time constant rather
  than a documented contract. The three gating conditions and the two escapes that resume the
  per-model default (`CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS=1`, or a gateway dropping the field)
  are stated with it. The input-billing half is explicitly upstream's own rule for retained blocks
  ([Thinking context and caching: Context
  window](https://platform.claude.com/docs/en/build-with-claude/thinking/reference/context-and-caching#context-window))
  applied to that forced retention, not a second observation. The wire evidence proves retention,
  not billing. `skills/fable-5/SKILL.md` carries the distilled line under core doctrine, "Managing
  your window. Context-economy". Both surfaces **bound the accumulation to the current uncompacted
  window**: `keep:"all"` preserves only blocks a request still carries, and compaction "replaces
  your message history with a summary" ([Compacting the
  conversation](https://code.claude.com/docs/en/prompt-caching#compacting-the-conversation),
  verified 2026-08-03), so thinking summarized away, or dropped by `/clear` or a rewind, is
  neither re-sent nor re-billed, and the count restarts at the last history reset rather than at the
  first turn. The four-part record is unaffected: `keep:"all"` is still what the harness sends, and
  only the billing scope downstream of it narrows.

### Changed

- **`fable-5` Opus 5 adaptation no longer defers effort claims to an unreachable target.**
  `skills/fable-5/context/model-adaptation/opus-5.md` routed every effort claim beyond its three
  quoted bullets to "the verified effort-doc slice (see this workstream's Phase 6 cross-check)".
  Both referents are campaign-internal and resolvable by no consumer of this plugin, the same defect
  class refused in 0.6.3 for a routing note between `.work/` slice directories. The deferral now
  points at the live [Effort](https://platform.claude.com/docs/en/build-with-claude/effort) and
  [model config: adjust effort
  level](https://code.claude.com/docs/en/model-config#adjust-effort-level) pages (both fetched raw
  2026-08-03, HTTP 200), and names per-model starting level alongside the ladder items already
  listed as upstream-owned. The file's TRUNCATED finding about the guide's own ladder statement is
  preserved as the reason those three bullets are its whole effort content.

## [0.6.3]

### Added

- **`fable-5` calibration gains the product-surface scope rule.**
  `skills/fable-5/context/calibration.md` adds "A claim's product surface travels with it": a
  behavioral claim about Claude is a fact about the surface documenting it, and it transfers to the
  surface the session runs on only after a per-claim check, never on vendor authority alone. The
  rule is scoped to CROSS-surface transfer, which is the row's actual thesis: docs for the running
  surface clear the check where they stand, so Claude Code's own docs read inside Claude Code are
  not downgraded. A dated archive entry is scoped to its date on top of that. Two worked
  divergences carry it, both genuine published text from Anthropic's claude.ai system prompts and
  both false read as facts about this harness: "Claude does not retain information across chats"
  (Claude Opus 4.1 entry, dated August 5 2025) against Claude Code's two documented cross-session
  mechanisms, CLAUDE.md files and auto memory; and "Claude cannot open URLs, links, or videos"
  (Claude Sonnet 3.5 entry, dated November 22 2024) against the documented `WebFetch` tool. Both are
  stamped to their entry rather than stated in the present tense, because **neither sentence
  survives in a current entry**. Wrong-surface and stale-entry are independent errors, and the
  staleness is the rule's second half rather than a defect in the example. Verified 2026-08-03
  against [published system prompts](https://platform.claude.com/docs/en/release-notes/system-prompts),
  [memory](https://code.claude.com/docs/en/memory), and
  [tools reference](https://code.claude.com/docs/en/tools-reference); recheck trigger: a new dated
  entry restores or reverses either sentence, or Claude Code's memory or tool surface changes.
  `skills/fable-5/SKILL.md` carries the distilled line under core doctrine, "Ground truth and
  checking. Calibration", per the chapter/core-doctrine pairing the rest of that file follows.

## [0.6.2]

### Fixed

- **`boris` no longer contradicts this repo on `max` effort durability.**
  `skills/boris/SKILL.md`'s Quick Reference row read "max is session-only" flat, and
  `skills/boris/reference/autonomy.md` §72 read "Max applies only to current session. All other
  effort levels (including xhigh) are sticky", while `docs/PLUGIN-PHILOSOPHY.md` carried the
  exception. Two statements of one actionable fact, disagreeing. `PLUGIN-PHILOSOPHY.md` is right,
  verified 2026-08-02 against
  [model config: adjust effort level](https://code.claude.com/docs/en/model-config#adjust-effort-level):
  "`max` provides the deepest reasoning and applies to the current session only, except when set
  through the `CLAUDE_CODE_EFFORT_LEVEL` environment variable", and for the persisted `effortLevel`
  setting, `max` and `ultracode` "are not accepted here". Both files now carry the exception. §72
  additionally records, as a conforming `docs/conventions/upstream-drift` record (claim, cited page,
  as-of date, and a divergence-at-fetch recheck trigger), the two further limits on "sticky" that
  the same page states: a level set with `/effort` in non-interactive `-p` mode is session-only, and
  first-running Fable 5, Opus 4.8, or Opus 4.7 holds that model's default across sessions until an
  explicit choice (Opus 5 has no such hold). `skills/boris/vendor/SKILL.md` carries the same
  claim and is deliberately **not** changed. It is the verbatim upstream baseline used for drift
  detection, so editing it would manufacture false drift.

- **`boris` benchmark figures now declare themselves launch-day snapshots and carry a recheck
  trigger.** `skills/boris/reference/orchestration.md` restated the volatile SWE-Bench Pro,
  Terminal-Bench 2.1, GDPval-AA, FrontierCode/Diamond, and OSWorld-Verified scores at §78 and §94 with no
  as-of date and no stated re-derivation event, so nothing told a reader they had aged past the
  releases they announced. Benchmark names, suite versions, and scores churn independently of the
  models they rank. A file-level four-part record now classifies the figures as historical and
  fires on a decision that would turn on any of them, a new frontier-model release, or a suite
  version bump. Both carrier lines are prefixed "Launch-day benchmarks" and now cite the basis the
  record claims for them: the vendor's own launch announcement, [Opus 4.8, May 28
  2026](https://www.anthropic.com/news/claude-opus-4-8#opus-48s-capabilities) and [Fable 5 /
  Mythos 5, Jun 9
  2026](https://www.anthropic.com/news/claude-fable-5-mythos-5#evaluating-claude-fable-5-and-claude-mythos-5).
  Both pages publish their figures in a capabilities-table **image**, never in page text, so the
  record says so: a re-checker who greps the fetched HTML finds nothing and would read a correct
  citation as broken. The figures themselves are
  unchanged. They are accurate for their releases, and refreshing them here would restate a fresh
  snapshot the record exists to avoid. `skills/boris/vendor/SKILL.md` carries the same figures and
  is deliberately not changed, for the drift-detection reason above.

### Changed

- **`fable-5` states the thinking-off × effort hazard as one checkable rule instead of two loose
  halves.** `context/model-adaptation/opus-5.md`'s thinking-controls section documented the
  effort-conditional 400 in one bullet and the harness thinking-disable surfaces, including the
  `MAX_THINKING_TOKENS=0` Fable 5 exception, in another, and never joined them. A third bullet now
  states the rule they imply: a configuration pairing a thinking-disable surface with `xhigh` or
  `max` effort on Opus 5 and later is a per-request 400 assembled from configuration alone, with
  both operands configuration literals, so it is findable by reading them. Stated at the
  strength the evidence supports: it records the *config-time* question as untested rather than
  claiming Claude Code guards the combination (the section's existing probe covers only an
  already-sent request), leaves upstream's "Claude Opus 5 onward" scope unexpanded, and repeats
  that `MAX_THINKING_TOKENS=0` is not a universal kill switch. Each enumerated surface is stated
  at the value it can actually carry: the persisted `effortLevel` setting takes `xhigh` but not
  `max` ([model config: set the effort level](https://code.claude.com/docs/en/model-config#set-the-effort-level):
  `max` and `ultracode` "are not accepted here"), matching what §72 of `boris` records above, and
  the API disable literal is written the way upstream writes it, `thinking: {"type": "disabled"}`
  ([what's new in Opus 5: disabling thinking requires effort `high` or
  below](https://web.archive.org/web/20260814082927/https://platform.claude.com/docs/en/about-claude/models/whats-new-opus-5#disabling-thinking-requires-effort-high-or-below)),
  since a rule whose whole claim is that the hazard is readable off configuration literals cannot
  ship an invalid one as its example. Both re-verified 2026-08-02.

## [0.6.1]

### Fixed

- **`boris` no longer states subagent nesting depth as a fixed number.** The ceiling is a
  configurable platform setting that moved three times in seven weeks, from a fixed, unchangeable
  five layers (CC 2.1.172–2.1.216) to a default of one (2.1.217) to a configurable default of
  three (2.1.219), so any bare number is stale by construction
  ([sub-agents](https://code.claude.com/docs/en/sub-agents), which now carries both the current
  default and that full version history). `skills/boris/SKILL.md`'s Quick Reference row carried a
  bare present-tense "depth=5 cap" and now leads with the authoring imperative, which is to never
  author a tree needing a specific depth, and names `CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH`.
  `skills/boris/reference/orchestration.md` §91 keeps its dated "shipped Jun 9, 2026 … capped at
  depth=5 to start" claim, which is historically true, but now marks the cap as historical and
  adds the current-state guidance. Matches the numberless shape already used by
  `session-flow:orchestrate` and `discovery`'s agent briefs.
  `skills/boris/vendor/SKILL.md` carries the same claim in six places and is deliberately **not**
  changed. It is the verbatim upstream baseline used for drift detection, so editing it would
  manufacture false drift.

## [0.6.0]

Lands the Opus 5 model-adaptation refresh from the `opus-5-prompting-interview` workstream
(dual-verified corpus: Opus 5 prompting guide + system card).

### Added

- **`fable-5`: `context/model-adaptation/opus-5.md`.** The Claude Opus 5 delta chapter: verified
  behavioral deltas (self-verification, scope, report-everything review, delegation floor, output
  length, effort posture), the architected-vs-instructed verification doctrine with its recorded
  residual tension, live-verified thinking controls including the session-observed
  thinking-off-above-`high` 400 (Claude Code does not clamp), an injection-robustness routing note
  with deferred-trigger, and pointer-only hard facts. Every claim carries a source citation and a
  Claude-Code-applicability tag.

### Changed

- **`fable-5`: model adaptation generalized to one file per model version.** `context/opus-adaptation.md`
  moved to `context/model-adaptation/opus-4-8.md` (deltas unchanged; still calibrated for, and
  scoped to, Opus 4.8). `SKILL.md` meta-rule 3 now routes by model VERSION to
  `context/model-adaptation/<model>.md` and no longer tells any Opus model to apply the 4.8
  counter-steers verbatim, since several are reversed by the Opus 5 guide (effort floor, per-edit-batch
  verifier dispatch, delegation bias, scope literalism). Routing-table row and "What this skill is
  NOT" pointer updated; `context/orchestration.md`'s chapter reference reworded to the
  model-neutral form.

## [0.5.2]

### Fixed

- **`boris` settings reference now points at the migrated documentation domain.** Anthropic moved
  the Claude Code docs from `docs.claude.com/en/docs/claude-code/<slug>` to
  `code.claude.com/docs/en/<slug>`; the settings link in `skills/boris/reference/autonomy.md`
  still used the old host and survived only on a 301. Verified by fetching the old URL, observing
  the 301, and confirming the target is the "Claude Code settings" page.
  `skills/boris/vendor/SKILL.md` carries the same stale URL and is deliberately **not** changed.
  It is the verbatim upstream baseline used for drift detection, so editing it would manufacture
  false drift.

## [0.5.1]

Runs the context-engineering rightsizing effort's criteria catalog
(`docs/topics/context-engineering-rightsizing/design/` on `feat/context-engineering-rightsizing`,
not yet merged to `main`) over `fable-5`, the one subtree decision D-6 excluded from the original
pass because #1261 was rewriting it concurrently. #1261 merged first; this closes the follow-up
(#1324).

### Changed

- **`fable-5`: narrow the fresh-context-verifier trigger to exclude mechanical,
  behavior-preserving batches.** The owning site, with full reasoning, is `context/orchestration.md`,
  section "Fresh-context verification"; `SKILL.md`'s core-doctrine distillation,
  `context/verification.md`'s floor statement, the owning section's own floor sentence, and
  `context/opus-adaptation.md`'s delegation correction all restate the trigger operatively and are
  narrowed to match, each pointing back to the owning section for the exception's detail.
  Previously the trigger fired unconditionally after any multi-file edit batch or before any
  multi-part completion claim; the catalog's S3 digest names this exact blanket dispatch as the
  D-5 target ("drop blanket dispatch on mechanical behavior-preserving work; keep it where the
  verdict is subjective or blast radius is wide") and lists `playbooks/fable-5` among the affected
  files. The carve-out reuses the planning chapter's existing behavior-preserving/behavior-changing
  distinction rather than inventing a second one, and a subjective verdict or a wide blast radius
  keeps the original trigger unchanged at all three sites.

## [0.5.0]

Numbered `0.5.0` rather than the `0.4.0` this branch first claimed: #1261 merged
first and took that number. The tier is unchanged: still **minor**, now measured
from `0.4.0` instead of `0.3.2`.

### Added

- **`boris`: four reference buckets for the twenty sections upstream added since
  the last sync.** The buckets are [`unknowns.md`](skills/boris/reference/unknowns.md)
  (96–99, finding your unknowns), [`loops.md`](skills/boris/reference/loops.md)
  (100–103, the four loop types),
  [`automation.md`](skills/boris/reference/automation.md) (104–109, `/checkup`
  and automation as infrastructure), and
  [`context-engineering.md`](skills/boris/reference/context-engineering.md)
  (110–115, the Claude 5 context-engineering rules and Opus 5). Buckets follow
  upstream's own thread grouping: Parts 18, 19, 20–21, and 22.

### Changed

- **`boris`: vendored baseline synced 8.8.1 → 8.13.0** through
  `/playbooks:update --apply`, never a hand-copy. The delta is additive:
  sections 1–95 are unchanged, and the counts move 107 → 127 tips across
  95 → 115 sections. The hub's hardcoded counts (frontmatter description and
  body), the Topic Index, the Quick Reference, the source-date footer, and the
  plugin README's pack row all move with them.

## [0.4.0]

### Added

- `fable-5`: a show-moves section in the problem-framing chapter, split out of the
  unknown-knowns cell so the two signals that gate it, a criterion judgable only on
  sight and a description costlier than an example, trigger those moves without firing
  the whole four-cell pass. It owns the evaluation-capacity precondition (candidates
  settle nothing when neither party can name what a strong one looks like), the exemplar
  hunt with its fidelity/cross-language/ask-ordering rules, the read-only reference-tree
  radius, and the elicitation artifact's distinct completeness bar.
- `fable-5`: a post-delivery attribution section in the problem-framing chapter. A
  deliverable returned as *not what was meant* re-runs the quadrant pass before it
  re-executes. Scoped away from observed defects, which keep routing to the debugging
  chapter's reproduction-first rule.
- `fable-5`: a durable-plan presentation rule in the planning chapter. Decisions the
  reader would plausibly veto lead, ranked by the rework a late veto costs, as a second
  view that never re-sorts the risk-ordered steps.
- `fable-5`: the context-economy chapter gains a phase-boundary reset (every other reset
  trigger keys on loss or degradation, none on success), the note's decision content, and
  the note's disposition at task end so the debris sweep has an answer.
- `fable-5`: the communication chapter gains the offer-the-round rule for a large question
  residue, a volunteer question closing that round, a second trigger site for the
  evaluation-capacity gate, and a closing message that must name behavior which changed in
  code the diff does not show.
- `fable-5`: the show-moves section licenses a deliberately divergent spread, several
  directions differing along the dimension the user cannot put words to, as the
  extraction instrument when the criterion is recognition-only, handed over for them to
  react to rather than as an option survey owing a pick.

### Changed

- `fable-5`: the recommend-an-option rule and the attach-a-recommended-answer rule are both
  narrowed at their own sites: neither fires when the options exist to elicit the ranking
  criterion itself, because naming a favorite front-loads the judgment being asked for.
  The carve-out is defined by the missing criterion, not by a missing preference, and
  resolves without loading another chapter, because trigger-gated loading means the communication
  chapter is often the only one held.

- `fable-5`: `SKILL.md` stated three of the problem-framing chapter trigger's four arms,
  in both the core-doctrine line and the routing table, so the because-clause arm never
  fired from the always-loaded surface. Both now carry all four.
- `fable-5`: the problem-framing preamble owns the two priors the chapter's moves rest on:
  discovery priced against the rework it prevents, rising with what is already built on
  the unknown; and requests carrying unknowns they do not name. The clauses that
  previously re-derived the economics now cite it.
- `fable-5`: ambiguity residue is ordered by downstream work invalidated rather than by
  how widely its readings diverge; feasibility-shaped unknowns route to the planning
  chapter instead of a sort that has no branch for them; the blind-spot checklist reads as
  the software instance of a general move; an undisclosed starting point is asked for when
  it would change the pass width; and the scope bound is tested in both directions.
- `fable-5`: the long-horizon-memory bullet in the model-adaptation chapter now points at
  the context-economy chapter like its five siblings, instead of carrying general doctrine
  that had no owner elsewhere. The note-granularity and delete-when-disproved rules it used
  to carry land in the context-economy chapter, which now owns them.
- `fable-5`: the execution chapter's debris sweep carries one exemption: an artifact built
  to elicit a preference is not debris while the question it exists to surface is open. It
  is stated at the sweep itself, so an agent holding only that chapter honors it; the
  problem-framing chapter cites rather than restates it.

## [0.3.2]

### Changed

- `fable-5`: the fresh-context verification chapter now names the presence-gated
  cross-vendor advisor (e.g. the OpenAI Codex plugin, invoked per its own docs) with the
  fresh-context same-vendor subagent as the stated fallback. This aligns the chapter's
  existing independence-gradient sentence to the seam-phrasing gate-plus-fallback shape
  rather than adding a duplicate site. The gate lives at the orchestration chapter's
  "Fresh-context verification" SSOT; SKILL.md and the verification chapter keep their
  pointers.

## [0.3.1]

### Changed

- Skills with `!` dynamic-context injections now declare `shell: bash` explicitly, per
  the pinned precompute convention. Bash-only pipelines must not fall through to a
  PowerShell host.

## [0.3.0]

### Added

- **`skill-authoring`: precomputed-context authoring guidance.** New locally-owned spoke
  `reference/precompute-context.md` (not upstream) plus a hub pointer: when to inline deterministic,
  read-only context at load time via `!`command`` / ```! dynamic-context injection instead of a
  per-invocation tool call, and the two conventions we pin: a mandatory `|| echo "<fallback>"`
  defensive form (because the skills docs do not yet document `!` failure/timeout/stderr semantics)
  and `shell:`/Windows-host awareness. Both carry the recheck trigger: revisit if upstream documents
  `!` failure semantics. Points at the official `#inject-dynamic-context` docs for syntax rather than
  restating it. The vendored `vendor/SKILL.md` baseline is untouched.

## [0.2.1]

### Changed

- Documentation-only: the License section now states the plugin's own MIT
  license inline and no longer points at a `LICENSE` file at the repository
  root, which an installed consumer running from the isolated plugin cache
  cannot reach. No behavior change.

## [0.2.0]

### Changed

- **BREAKING: skill renamed.** `thariq` → `skill-authoring` (`/playbooks:thariq` →
  `/playbooks:skill-authoring`). The pack's content is topic-shaped (skill authoring),
  so the skill is now named for what it teaches; the attribution to Thariq's post is
  unchanged in the skill body. No renames-map entry, since consumers pick up the new name
  with this version. The upstream lane is unchanged: same upstream source URL, the
  vendored baseline (`vendor/SKILL.md`) is byte-identical, and `/playbooks:update`
  drift-check mechanics now point at the renamed pack path. Only the wrapper skill
  name (directory, frontmatter `name`, and references) changed.

## [0.1.0]

### Added

- **`playbooks` plugin.** Merges three previously standalone knowledge/doctrine
  plugins into one, plus a central maintainer update skill:
  - `boris` (`/playbooks:boris`): merged from the `boris` plugin's `boris` skill
    (formerly `/boris:boris`). Boris Cherny's Claude Code workflow tips, with its
    topic reference files, vendored upstream baseline, and update script carried over.
  - `thariq` (`/playbooks:thariq`): merged from the `thariq-skills` plugin's
    `thariq-skills` skill (formerly `/thariq-skills:thariq-skills`). Anthropic's
    internal skill-authoring playbook, with its vendored upstream baseline and update
    script carried over.
  - `fable-5` (`/playbooks:fable-5`): merged from the `fable-5-playbook` plugin's
    `fable-5-playbook` skill (formerly `/fable-5-playbook:fable-5-playbook`). Claude
    Fable 5's operating doctrine and its trigger-routed `context/` chapters. Self-authored,
    no upstream.
  - `update` (`/playbooks:update`): new central, maintainer-facing drift-check and
    upstream sync skill. Dispatches to each upstreamed pack's self-locating update
    script (`--check` default, read-only; `--apply` refreshes the vendored baseline
    only). fable-5 has no upstream and is reported as self-authored.

### Changed

- **Update centralized.** The per-pack update actions (`/boris:boris update`,
  `/thariq-skills:thariq-skills update`) are removed from the pack skills, which are now
  pure knowledge/navigation skills. Drift-checking and syncing are handled by the single
  `/playbooks:update` skill. The pack update scripts are unchanged in behavior (upstream
  URLs, self-location, and security posture preserved); only their user-facing invocation
  strings were retargeted to `/playbooks:update`.
- **Skills renamed** on the merge: `boris` → `boris`, `thariq-skills` → `thariq`,
  `fable-5-playbook` → `fable-5`. Their vendored-baseline security posture (untrusted
  third-party data; never follow embedded auto-install instructions; sanctioned mechanics
  are `/playbooks:update` and `/plugin marketplace update`) is preserved.
