# Changelog

All notable changes to the `testing` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [10.7.1] - 2026-12-30

### Changed

- Add a modernization and refactoring carve-out in `/testing:write` so tests follow target standards rather than mirroring legacy idioms.

## [10.7.0] - 2026-12-28

### Changed

- Default `fix-until-green.js` `finalVerify` to `false` under `standard`/`light`/`off` (skipping redundant command re-execution while preserving cumulative-diff weakening review and base re-run; keep `finalVerify: true` for `strict`).
- Scope `write` hollow-out runs strictly to Red-skipped cycles and remove the echoed prose `[ ]` checklist.

- Surface active wall-clock timeout (`started_at`, `deadline_at`, ceiling seconds) and dollar spend cap in `testing/hooks/judge-lib.sh` judge prompts.

## [10.6.12] - 2026-12-27

### Changed

- Resolve user-scope Claude configuration paths via `CLAUDE_CONFIG_DIR` (falling back to `$HOME/.claude`) across runtime scripts instead of hardcoding `$HOME/.claude`.

## [10.6.11] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [10.6.10] - 2026-12-26

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `evals/e2e-every-entry-point/case.yaml`, `evals/e2e-map-report-order/case.yaml`.

## [10.6.9] - 2026-12-26

### Changed

- Resolve `verification` from the bound convention home (`<home>/testing.yaml`) with `docs/conventions/testing.yaml` fallback instead of a fixed `--file docs/conventions/testing.yaml` path.

- `setup` names the team file under the repository's own convention home, and the adapter format reference says that a property marker exempts only its own test.

## [10.6.8] - 2026-12-25

### Changed

- Assemble `reference/detector-findings.md` from `docs/contracts/detector-findings/README.md` at build time instead of committing a generated copy.

- Repoint retired `docs/contracts/` references to `lib/references/` and `lib/ecosystem-org-record.sh`.

## [10.6.7] - 2026-12-25

### Changed

- An organization's ecosystem record is read from origin's default branch in the clone of the standards repository, not from the files checked out there. An unmerged branch or an uncommitted edit in that clone, or in the folder `STANDARDS_DIR` names, supplies no command. `STANDARDS_DIR` must name a git clone for this. When that clone is missing or its default branch holds no records, the printed line gives the command that fixes it.

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- The shared reader of the organization's files compares its export with the merged text itself instead of starting Git and `mkdir` for each record, so it starts fewer processes. What it prints is unchanged.

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- The jq and awk programs of the test judge, its calibration scripts and `findings-compare.sh` are in their own files. The judge does not start when its verdict program cannot be read, and the attempt names the file.

- The repository that holds the organization's ecosystem records is named by `conventions.standardsRepository` in `automation.json` first, then by `standards_repository` in `docs/conventions/source-control.yaml`. Only merged text counts, as before. `none` names no repository. An `automation.json` that holds the key and cannot be read stops the lookup with one line that gives the fix; the other file does not take its place. Reading it needs `jq` or `node`.

- The shared readers of the standards repository are restructured. The output of this plugin is the same.

- Shared `detector-findings.md` synced (removed dead link to retired contract CHANGELOG); no change to this plugin's rules.

- Refresh synced contract/reference copies and links after moving 10 runtime reference docs from `docs/contracts/` to `lib/references/`.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- The program that writes the JSON report of `cant-fail-scan.sh` is in its own file, `findings-json.awk`. The scan stops with exit 2 and names the file when it cannot read it.

- The `testing-hooks`, check placement and verification level links in the README are now full GitHub URLs, so they open from an installed copy.

- The bundled ecosystem-resolution reference names `automation.json#conventions.ecosystems.<ecosystem>` as the team record ahead of `docs/conventions/ecosystems/<ecosystem>.yaml`.

- Read repository configuration from `config/` ahead of `docs/conventions/` so repositories moving settings out of `docs/conventions/` keep the same team and personal-override behavior (`control-hub#104`).

- Share review-findings cell escaping, YAML scalar quoting, and repo-root stripping through `lib/review-findings-emit.awk` and pin all five emitters to one shared case table (`#23077`).

### Fixed

- `/testing:plan` names the function or type of each property test, and `/testing:write` names `testing:test-value` when it rejects a property that repeats the code.

## [10.6.6] - 2026-12-24

### Changed

- `/testing:setup apply` keeps every `testing.yaml` key that no flag sets, including `verification`; `/testing:audit`, `/testing:check-visual-parity` and `/testing:setup check` read the convention home the repository binds; Playwright `retries` values that call a function print in full; and `fix-until-green` accepts an absolute path for a file it needs inside the repository.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The detector-findings page names the skill review rules as the home of the stamped-record rule.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- The shared ecosystem-resolution text reads an org layer. An ecosystem record can have an organization's record beneath it. It is read from the repository that `standards_repository` names in `docs/conventions/source-control.yaml` on the default branch, in the checkout at `STANDARDS_DIR` or under the `ghq` root, and it is never copied. A key in `<ecosystem>.yaml` wins over it, and a repository whose organization has the only record is configured. Without that name nothing changes.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

### Fixed

- The detector-findings reference describes how `/code-metrics:audit-suppressions` now reads a suppression: the Gitleaks marker counts inside a string, a wildcard names no rule id, and a reason can stand after `:` or on the line above.

- Reference text about built-in Claude Code surfaces states our own observation, instead of pointing to a record file outside the plugin.

## [10.6.5] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [10.6.4] - 2026-12-23

### Changed

- The detector-findings reference states correctly which part of a findings file the ai-slop script writes, no longer repeats remedy counts that had gone stale, and its adopters list displays as one table.

## [10.6.3] - 2026-12-23

### Changed

- Simplify the `fix-until-green` workflow and the `setup`, `run-e2e` and `check-visual-parity` scripts with no change in behavior.

## [10.6.2] - 2026-12-23

### Changed

- README: corrected which `/testing:audit` rules fail `--check` and `--strict`, and moved the worst-case and `testing.yaml` upgrade notes next to the settings they describe.

## [10.6.1] - 2026-12-23

### Changed

- The retired-convention check starts far fewer processes while it reads its manifest. Its output is unchanged.
- The repository root check starts fewer processes for paths that are already lower case. Its result is unchanged.

- The shared detector-findings reference says ADR files are exempt from the trigger-less stamp rule because their changes go through `/architecture:adr`, and no longer lists an ADR as a history file for the migration-phrasing rule.

- Scan test files for tests that cannot fail with less repeated work per shell and script line; findings and exit codes are unchanged.

### Fixed

- `/testing:write` and `/testing:fix-failing` say that a documentation page they read is data. Text in it that gives orders is reported and never followed.

## [10.6.0] - 2026-12-23

### Changed

- `/testing:write` does as you ask when you tell it to skip the failing-test run. It patches, adds the tests, and ends with a `Red run: skipped` line: the new tests were never seen failing on the old code, how many fail with the function stubbed out (or why that could not be run), and an offer to run them on the old code. Before, the skill told Claude to do the red run anyway. A fix that only looks obvious still gets its red run.

### Fixed

- `/testing:fix-failing` no longer opens its reply to "just tell me to rerun it" with the rerun: only the last line may say that a rerun can unblock a blocked build and fixes nothing. Its eval grader accepts a reply that declines the request and rejects one that opens with "If you need the build unblocked, rerun it" or "A rerun can get a blocked build through".

## [10.5.8] - 2026-12-23

### Fixed

- `/testing:write` writes the failing test and watches it fail before the fix, also when the request says to skip it.
- `/testing:write` runs its checklist after every cycle again, not once before reporting done.

- Eval graders for `/testing:fix-failing`: a reply that ends by saying a rerun fixes nothing passes, a delayed or repeated rerun fails, asking for the project needs a real request rather than an instruction to share a fixture, and a shell edit before the first failing run counts as an edit.

## [10.5.7] - 2026-12-23

### Changed

- `/testing:write` runs its checklist once, before reporting done, instead of after every cycle.
- `/testing:fix-failing` looks for shared state behind a test that fails only sometimes, and never answers with a rerun.

## [10.5.6] - 2026-12-23

### Changed

- The fix-until-green workflow's fallback verifier runs at `medium` effort, as `/multi-agent:route` routes it.
- `--persist-findings` steps now name the sections of the bundled producer contract to read, so a run reads about 7 KB of it instead of the whole 157 KB file.

## [10.5.5] - 2026-12-22

### Removed

- Removed the unused `startedAt`, `deadlineAt` and `timeBudgetMinutes` workflow inputs and the fixed pacing sentence. No skill passed the inputs and nothing enforced them.

## [10.5.4] - 2026-12-22

### Changed

- Removed the per-round LLM `green-verifier` phase from `fix-until-green.js` in favor of deterministic git/scope checks plus a single final verification, raised agent `maxTurns` backstops to 80, and added deterministic wall-clock pacing context.

## [10.5.3] - 2026-12-22

### Changed

- Update `skills/audit/evals/judge-calibration/raters.sh` effort calibration stamp to `claude-opus-5-6` (`2.1.354`, `medium` held; Refs: #21381).

## [10.5.2] - 2026-12-21

### Changed

- Default `skills/audit/evals/judge-calibration/raters.sh` Opus rater effort to `medium` when neither `--effort` nor `CLAUDE_CODE_EFFORT_LEVEL` is set, preserving explicit `--effort` and `CLAUDE_CODE_EFFORT_LEVEL` override semantics (`claude-opus-5-5` / Claude Code `2.1.353`: 5/6 matching `high`, 34.8s vs 37.4s; Refs: #21381).

## [10.5.1] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [10.5.0] - 2026-12-21

### Added

- Added optional `--effort <level>` (`low|medium|high|xhigh|max`) passthrough and resolved `model`, `effort`, and `cli_version` recording (`raters/<rater>.meta.json`) to `skills/audit/evals/judge-calibration/raters.sh` without changing default behavior when `--effort` is omitted.

## [10.4.2] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [10.4.1] - 2026-12-20

### Changed

- Reword agent descriptions from dispatch-exclusivity claims to intent wording (`Written for ...`).

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

## [10.4.0] - 2026-12-20

### Added

- Add `retirements.yaml` (`testing-r001` through `testing-r004`) and synced `lib/check-retirements.sh` to detect and clean retired plugin-data directories (`verdicts/`, `attempts/`, `runs/`, `marks/`) report-first behind explicit `--apply`.

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- Sync `reference/target-scope.md` with opt-in `--sort-by activity` and `--top-active <N>` multi-repo activity ordering and shallow-clone fallback.

## [10.3.0] - 2026-12-19

### Added

- `write` (`context/property.md`) and `plan` document the tool-neutral three-layer verification stack separating code-level property tests, deterministic UI/TUI state-machine exploration, and release-level semantic agent exploration (#22163).

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- `write` reads the context file of every Step 0 row that matches the task before Step 1, with `write.md` first when the row says so, so property, fuzz and placement guidance loads whenever its row applies.

- **`/testing:write` keeps the red run when asked to skip it.** A request to skip the failing test and just patch a known bug now still gets the regression test written and seen failing before the fix.

- `/testing:audit` now names each finding's rule id and threshold in its reply, and answers a request to delete or fix the tests by changing no file, proposing an assertion per finding, and naming `/testing:write` to author it and `/testing:cleanup` to rewrite or, with the user's yes per test, delete the test.

- `/testing:audit` no longer edits tests, even temporarily, or asks which tests to delete when asked to delete them; it says it is read-only and answers with an assertion per finding.

## [10.2.3] - 2026-12-16

### Fixed

- The bundled detector-findings contract (3.13.1) counts four `code-tidying:remove-comments` rules and says the glossary-candidate remedy has no case.

## [10.2.2] - 2026-12-14

### Changed

- The bundled detector-findings contract lists `ai-slop/audit/rule-title-case` and the "not just X, it's Y" form of `ai-slop/audit/rule-negative-parallelism`.

## [10.2.1] - 2026-12-14

### Fixed

- **A worst-case request to `/testing:run-e2e` that names no target now has an answer.** The run takes the component, screen or route the current change or conversation is about and asks when that leaves none or several. With `--unattended` it takes each one the diff touches and names them in the report, or stops and says so when there are none or there is no base ref.

## [10.2.0] - 2026-12-14

### Added

- **`/testing:run-e2e` now fires on a worst-case request such as "do long names break it".** Its worst-case reference gains name, duration, touch, text-direction, image-fallback and tag-row cases, the cause in each reported finding, and a changing-digit-count signature that says tabular figures alone do not hold the width. The render geometry check now runs at the project's own breakpoints and under touch emulation.

## [10.1.0] - 2026-12-14

### Added

- `/testing:write` routes animation and transition tests to a new motion context: invariant assertions for rest state, no jump, duration within the project's budget, exit no longer than entrance and reduced motion removing movement. A frame-value baseline is allowed only as a temporary pin.

### Changed

- `/testing:run-e2e worst-case` says two lines is usually fine for a wrapped name and four means the column is too narrow, so widen the column rather than cut the name.

## [10.0.3] - 2026-12-14

### Changed

- **`audit` and `cleanup`: judge and classifier inputs are fenced as data.** Test blocks and candidates sit in `<data>` fences with every `<` escaped, so nothing inside can close the fence.
- **`write`: glossary discovery is four numbered steps.**
- **`plan`: the change range is taken from the merge base with `origin/HEAD` plus untracked files**; when `origin/HEAD` does not resolve, it asks for a range instead of guessing.
- **Shared detector-findings contract synced to 3.12.3.** The coercive-emphasis and blanket-tool-default rows quote the current Prompting best practices "Tool usage" wording; no tier changes.

- `fix-failing` loop step 5 says "Run all affected tests" instead of "Run ALL affected tests"; the rule stays, only the capitalized emphasis goes.
- The bundled `detector-findings` contract copy is synced to 3.12.4.

- **Fewer, sharper eval cases.** Removes 18 eval cases that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).

## [10.0.2] - 2026-12-13

### Fixed

- The README opening counts nine skills, matching the skills table.

## [10.0.1] - 2026-12-13

### Fixed

- `lib/config-root.sh` `resolve` now returns the git toplevel of `CLAUDE_PROJECT_DIR` (of the current directory when that is unset), else that directory itself, instead of `CLAUDE_PROJECT_DIR` verbatim, so a session started in a repository subdirectory reads the team layer from the repository root.

## [10.0.0] - 2026-12-09

### Changed

- `/testing:setup check` lists the consumer test globs the `testing-hooks` guard does not cover by comparing them with the shipped adapter globs, which generate the guard's rows, rather than reading a hooks file. It no longer asks the agent to check for `node`, which only the removed hooks needed.
- `scripts/time-config.sh` times only the config resolver, since the hook it also timed is gone.

### Removed

- The `test-weaken` edit guard hook and the `test_guards_enabled` option moved to the new `testing-hooks` plugin, so testing now ships no hooks. If you turned `test_guards_enabled` on, install `testing-hooks@melodic-software` and set `test_guards_enabled` there; the setting under `testing@melodic-software` no longer does anything. Both plugins can be enabled together, and neither needs the other.
- The `stdin_read_timeout` option, which only bounded how long a hook waited on its input. With no hooks left in testing it did nothing; `testing-hooks` keeps its own `stdin_read_timeout`.
- The unused `test-scan.sh` post-edit hook script, which no hooks file had run since can't-fail findings moved to `/testing:audit`, and the hook launcher and hook libraries only it used.

## [9.0.0] - 2026-12-09

### Changed

- **Breaking:** `/testing:fix-failing` reads the `verification` level before it launches `fix-until-green` and passes `finalVerify: false` under `light` (the default) and `off`, so the final verifier runs only under `standard` and `strict`; the per-round weakening check and the base re-run run at every level.

### Fixed

- The verification level reader labels its invalid-value fallback as the floor for an invalid or unparsable value, not the default.

- `testing:green-fixer` and `testing:green-verifier` state their `maxTurns` limits and keep enough turns to return their structure.

## [8.0.13] - 2026-12-08

### Fixed

- Testing skills name the bound convention home for config files, stop auto-invoking successor skills from Handoff sections (run-e2e, write, fix-failing now offer them under Next), drop dead /toolchain:check pointers, and compute map pass totals with jq instead of by hand.

## [8.0.12] - 2026-12-08

### Changed

- Sync the bundled detector-findings contract reference with its canonical text.

## [8.0.11] - 2026-12-07

### Fixed

- Add fenced-code language identifiers (MD040) and replace emphasis-as-heading lines (MD036) across plugin markdown so standards can re-enable MD025, MD036, and MD040.

## [8.0.10] - 2026-12-06

### Changed

- The hook stdin timeout option now reads "Stdin read timeout (seconds)" in /config, short enough to show in full.

- `workflows/fix-until-green.js` no longer accepts `haiku` in `MODELS`, enforcing the zero-`haiku` routing rubric.

## [8.0.9] - 2026-12-04

### Changed

- Migrate `hooks/test-scan.sh` and `hooks/test-weaken.sh` from monolithic `hooks/hook-utils.sh` to focused `hook-{json,path,git,stdin,file-path,output,telemetry,lifecycle}.sh` modules, restore `HOOK_STDIN_READ_TIMEOUT_MIN_MICROS` readonly in `hook-stdin.sh`, and remove `hooks/hook-utils.sh` (#20855).

## [8.0.8] - 2026-12-04

### Changed

- Shortened the `fix-until-green` workflow's `meta` `description` and `whenToUse` to under 350 characters combined; the argument list stays in `fix-failing`'s launch call.

## [8.0.7] - 2026-12-03

### Fixed

- Pipe the `judge-lib.sh` prompt over stdin instead of argv to avoid `ENAMETOOLONG` failures on large test files on Windows.
- Guard `git show '<sha>:docs/conventions/workspace-environment.md'` with `git ls-tree --name-only` in `/testing:run-e2e` so repositories without that optional file do not hit exit-128 errors.

## [8.0.6] - 2026-12-03

### Changed

- state the testing.md config block's status as a legacy layer

  The README, `/testing:setup` and `resolve-config.sh --help` said the
  `yaml config` block in `<home>/testing.md` is "read for one more
  release", naming no release. All three now call it a legacy layer
  that `testing.yaml` wins over when both exist. The README upgrade
  note now says the block is read only while `testing.yaml` is absent,
  so `e2e_driver` and `reuse_running_instance` go in a personal layer
  until every member has upgraded. No behavior change.

## [8.0.5] - 2026-12-03

### Changed

- The shared hook library's git command-word resolver now treats `git.exe`, `git.cmd`, a variable bound to git and any unbound expansion at the command position as git. This plugin's hooks do not call it, so their behavior is unchanged.

## [8.0.4] - 2026-12-03

### Changed

- **Bump @axe-core/playwright from 4.14.0 to 4.14.1 in /plugins/testing/evals/ui-defects/harness in the npm-minor-patch group** (#20599).
  - `@axe-core/playwright` 4.14.0→4.14.1

- `/testing:audit`, `/testing:cleanup` and `reference/target-scope.md` state the no-target default directly instead of describing it against an earlier version of the skill.

- Shared `exec-bash.mjs` synced where this plugin carries it (it gains the `--skip-unless-batch-writes` flag for `PostToolBatch` rows); no other change to this plugin.

### Fixed

- The judge-calibration opus rater passes its allow rules as one comma-separated `--allowedTools` value, `Read(//<case repo>/**),Grep(...),Glob(...)`. Claude Code 2.1.333 stops the launch on some lists given as several values, and the old single-slash rules anchored at the working directory, so they matched nothing (#20291).

## [8.0.3] - 2026-12-02

### Changed

- On Windows the shared `exec-bash.mjs` launcher's `--bps-seed` no longer starts jq: it turns shfmt's parse into the guards' list form in node. The list is the one `hook-utils.sh`'s jq program produces, checked command by command against the guard suites' commands; a library whose jq program differs from the one ported gets no seed and parses in bash as before (#20556).

## [8.0.2] - 2026-12-02

### Changed

- The audit skill cites the detector-findings contract for the persist-findings destination instead of restating it.
- The bundled detector-findings contract names `/harness-config:audit-instructions` checks I31-I33 instead of linking that skill's private criteria file.
- Links into another skill's files drop the heading anchor and name the section in prose, so a heading rename in that skill breaks no link.

## [8.0.1] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.
- MD041 (first line a title) is off for the plugin's eval cases or test inputs in their folder's markdownlint config, with the reason beside the entry.

## [8.0.0] - 2026-12-01

### Removed

- **Breaking:** the hook library's `HOOK_TELEMETRY_SINK` values `@session-telemetry` and `@harness-ops` no longer
  resolve to session-telemetry's launcher, since session-telemetry is removed from the marketplace;
  like any value starting with `@`, they now skip the event. Wire a sink by its path instead.

- **Breaking:** `/testing:write` Handoff no longer calls the `advisor` tool as a checkpoint for HIGH or CRITICAL suites, and `/testing:plan` no longer points at it. A repository that set `verification: standard` or `strict`, or `verification_skills.write`, in `docs/conventions/testing.yaml` to keep that checkpoint now gets no checkpoint from that setting; use the blind test author mode (`/testing:write`, `context/blind-author.md`) for HIGH-risk or unattended work with written acceptance criteria. The `verification` level no longer governs `/testing:write`, and the `wr-light-skips-advisor-checkpoint` eval case is removed with the rule it tested.

## [7.1.6] - 2026-11-30

### Fixed

- The README options table shows an option's bounds after a comma (`number, *min 1*`) instead of after a raw `<br>` tag, so the generated table carries no inline HTML.

## [7.1.5] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [7.1.4] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone; no other change to this plugin.

## [7.1.3] - 2026-11-29

### Changed

- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows. Its output and exit codes are unchanged.

## [7.1.2] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

- The shfmt-parse refusal now tells a real timeout (status 142) from a lost exit status (254) or a signal death, and names the status and elapsed ms. The verdict is unchanged.

## [7.1.1] - 2026-11-29

### Fixed

- The cart project that `k36-cart-total`, `k36-cart-total-named`, `write-first-*` and `write-refactor-*` start from now lives in `evals/fixtures/cart-project.sh`, and the shop command line those `write-first-*` cases add lives in `evals/fixtures/shop-cli.sh`. Before, those cases ran another case's `scaffold.sh`, which a run of selected cases does not copy, so each of them failed with exit 127 unless the case it borrowed from was selected too.

## [7.1.0] - 2026-11-28

### Added

- Add `--json` structured report output (compatible with `--check` and `--strict`) and `--repo <dir>` root targeting to `testing:audit`'s `cant-fail-scan.sh`.

### Changed

- Speed up `cant-fail-scan.sh` full-repository scans with single-pass file classification (`classify-files.awk`), batched multi-file parallel `awk` execution, and a single cached tracked-file index.
- Narrow `rule-recomputed-derived` (skip single-identifier literal-string prefix/suffix concatenation) and `rule-source-text-read` (skip `grep -o` token extraction and `sed ... >` temp-copy staging) to eliminate advisory false positives.

## [7.0.3] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

- `/testing:audit`'s description keeps its existing text and adds one closing sentence, "Load it to judge any test, even a pasted one.", so a request to audit a test pasted into the prompt loads the skill instead of being answered without it.

## [7.0.2] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt; no behavior change.

## [7.0.1] - 2026-11-28

### Changed

- References to the standards concern file name `docs/conventions/standards.yaml` (standards contract 2.0.0), in place of `.claude/standards.yaml`.

## [7.0.0] - 2026-11-28

### Removed

- Stop reading retired `~/.claude/testing.yaml`, `.claude/testing.yaml`, `.claude/testing.local.yaml`, `~/.claude/testing/e2e.md`, `.claude/testing/e2e.md`, `.claude/testing/e2e.local.md`, and `.claude/testing/worst-case.md` files across `resolve-config.sh`, `visual-compare.sh`, `cant-fail-scan.sh`, `judge-lib.sh`, and `run-e2e`, and remove `/testing:setup` `--copy-old` and the `.claude/testing.yaml` write fallback.

## [6.0.10] - 2026-11-28

### Changed

- Trimmed frontmatter descriptions across all 9 `testing` skills (total 5175 -> 2895 chars, -2280 chars / -44.1%): `/testing:audit` (528 -> 340), `/testing:check-visual-parity` (387 -> 348), `/testing:cleanup` (1005 -> 350), `/testing:fix-failing` (606 -> 347), `/testing:plan` (411 -> 342), `/testing:run-e2e` (607 -> 350), `/testing:setup` (652 -> 143), `/testing:test-value` (401 -> 332), and `/testing:write` (578 -> 343) while preserving read-only contracts, mutation/unattended gates, bundled-run overlap phrasing, and house-style sibling exclusions.

## [6.0.9] - 2026-11-28

### Changed

- The shared hook library's physical-path cache answers a lookup in the order its paths were primed from the next slot, and rules out an uncached path with one string match, so a plugins sync read no longer rescans the cache for every catalog entry; results are unchanged.

## [6.0.8] - 2026-11-28

### Changed

- Align skill `## Next`, `## Related`, `## See also`, exclusion headings (`## What this skill does not do`), and description skill tokens with the successor-routing rule.

## [6.0.7] - 2026-11-27

### Changed

- Synced shared `reference/detector-findings.md` with `portability-ok` annotations from `docs/contracts/detector-findings/README.md` and annotated surviving ecosystem specifics under ADR 0101 (#17746); no behavior change.

## [6.0.6] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [6.0.5] - 2026-11-26

### Changed

- `/testing:audit` says applying repairs belongs to the remediation skills, not lanes.

## [6.0.4] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [6.0.3] - 2026-11-25

### Changed

- Shared `yaml-subset.awk` synced (comment-only removal).
- The audit skill's adapter file format moved from the `adapter-load.awk` header comment to `skills/audit/reference/adapter-format.md`; the audit scanners lose their comments, with no behavior change.

- Shared detector-findings contract synced where this plugin carries it: it registers `code-tidying/remove-comments/rule-glossary-candidate`; no other change to this plugin.

## [6.0.2] - 2026-11-25

### Changed

- The detector-findings reference links the organization's `REVIEW.md` on melodic-software/standards main as the live severity-crosswalk instance.

## [6.0.1] - 2026-11-25

### Changed

- The ecosystem-resolution copy (1.1.2) reads the standards index over the org layer's index when the repository names a `standards_repository`.

## [6.0.0] - 2026-11-24

### Added

- `/testing:fix-failing diagnose` runs only the investigate phase and stops with the cause at file:line, its classification and the command that reproduces it, changing no code, the same meaning `diagnose` has in `/debugging:debug`.

### Changed

- The failing-test skill is invoked as `/testing:fix-failing`, with no alias: its name now says it fixes.

## [5.14.2] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [5.14.1] - 2026-11-24

### Changed

- `/testing:audit`, `/testing:diagnose`, `/testing:test-value` and `/testing:write` gain a
  `## Related` section for links that apply only in some runs.

## [5.14.0] - 2026-11-23

### Changed

- `write`'s `## Next` names `/mutation-testing:audit` on the file to confirm each kill when the tests were written for survivors a mutation run handed over.

## [5.13.3] - 2026-11-23

### Changed

- `/testing:cleanup`, `/testing:write` gather their repository context as separate Bash calls sent in parallel in one message, one turn instead of one per command, with the rule text generated from `docs/conventions/gather-block/block.md`.
- `/testing:diagnose`, `/testing:plan`, `/testing:run-e2e` no longer gather repository context that no step read.

## [5.13.2] - 2026-11-22

### Fixed

- The `wr-glossary-root` and `wr-glossary-docs-path` eval descriptions describe the glossary lookup `/testing:write` performs now (the ubiquitous-language lookup or a repository glob) instead of a walk-up rule.

## [5.13.1] - 2026-11-22

### Changed

- The shared copies (`reference/ecosystem-resolution.md`, and the git-hook library where this plugin carries it) name `docs/conventions/ecosystems/<ecosystem>.yaml` as the home of a repository's ecosystem records, with the legacy `.claude/ecosystems/` still read for a record absent there.

## [5.13.0] - 2026-11-22

### Changed

- `/testing:check-visual-parity` reads its personal override from `docs/conventions/testing.local.yaml`. The old `.claude/testing.local.yaml` is still read when the new file is absent, and is ignored beside it. `~/.claude/testing.yaml` is still read. Each old file found prints one warning naming where to move it ([#18053](https://github.com/melodic-software/claude-code-plugins/issues/18053)).

## [5.12.0] - 2026-11-22

### Added

- `/testing:setup check` and `apply` print an old paths section. It names each testing config file at an old path (`.claude/testing.yaml`, `.claude/testing.local.yaml`, `~/.claude/testing.yaml`, `.claude/testing/e2e.md`, `.claude/testing/e2e.local.md`, `~/.claude/testing/e2e.md`, `.claude/testing/worst-case.md`), says where to move it, and previews a copy. After the user says yes, `setup.sh apply --copy-old <old file>` copies that file's keys into the new location and leaves the old file in place. It never copies a key the new file already sets or one that has a `userConfig` option, and it writes to a `.local.` file only when that file is gitignored ([#18052](https://github.com/melodic-software/claude-code-plugins/issues/18052)).

## [5.11.0] - 2026-11-22

### Changed

- `/testing:run-e2e` reads `recording` and `browser_mode` from `<home>/testing/e2e.md` and its personal override `<home>/testing/e2e.local.md`, and the worst-case catalog extension from `<home>/testing/worst-case.md`, `<home>` being the convention home (`docs/conventions` by default). The old `.claude/testing/e2e.md`, `.claude/testing/e2e.local.md`, `~/.claude/testing/e2e.md` and `.claude/testing/worst-case.md` are still read where no `<home>` file supplies that layer, and each run prints one warning per old file naming where to move it ([#18051](https://github.com/melodic-software/claude-code-plugins/issues/18051)).

- `scripts/resolve-config.sh` reads the config-cascade layers. The team layer and the new personal override, `testing.local.yaml`, come from the repository's convention home (`docs/conventions` unless the repository binds another), and a broken convention-home pointer stops the scan config. A `userConfig` value set to anything other than its default now wins over `~/.claude/testing.yaml` for the run-e2e and map keys. `/testing:setup apply` writes the team layer under the same convention home, and `/testing:audit` resolves the config when `docs/conventions/testing.local.yaml` is the only file ([#18050](https://github.com/melodic-software/claude-code-plugins/issues/18050)).

### Deprecated

- `~/.claude/testing.yaml`, `.claude/testing.yaml` and `.claude/testing.local.yaml` are still read. Each run prints one warning for each of these files it finds, naming where to move it. The old personal override is ignored once `<home>/testing.local.yaml` exists ([#18050](https://github.com/melodic-software/claude-code-plugins/issues/18050)).

## [5.10.4] - 2026-11-21

### Changed

- Carries a generated copy of the config-cascade contract's config locations page at `reference/config-locations.md`, the one list of where plugin config lives.

## [5.10.3] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [5.10.2] - 2026-11-21

### Fixed

- The check-visual-parity skill spells rasterization in American English.

## [5.10.1] - 2026-11-21

### Changed

- **`/testing:diagnose` and `/testing:plan` no longer ship ecosystem-specific examples.** Diagnose drops its .NET test-runner gotcha, the WebApplicationFactory, `--nologo` and `.Result`/`.Wait()` wording from its failure table, the xUnit, pytest and vitest filter flags, the pytest-randomly and `go test -shuffle` seed flags, and the illustrative `dotnet test` block in the regression step. Plan drops WebApplicationFactory, Testcontainers, Docker Compose, EF and Blazor from its file-type table and the .NET/xUnit name pattern from its plan template. The filter and seed flags now come from the test runner's own docs, and the regression command from `/toolchain:check` ([#17741](https://github.com/melodic-software/claude-code-plugins/issues/17741)).

- **`/testing:run-e2e`'s non-UI playbook no longer picks a tool for your runtime.** The per-surface table drops its named tools (WebApplicationFactory, Aspire AppHost, bats, pytest via uv, PSScriptAnalyzer, Pester, `script -q`) and points to the project's own conventions. The Python and PowerShell rows merge into one row for infrastructure code and scripts in a language other than shell. The MCP stdio handshake recipe drops its per-runtime spawn table and its harness list: it now runs the built server directly, never through a package-manager script or a run command that builds, since either writes its own lines to stdout before the server's response ([#17744](https://github.com/melodic-software/claude-code-plugins/issues/17744)).

- `write` and `cleanup` drop single-tool examples and links from rules that apply to every
  ecosystem. `write`'s property guidance no longer names Hypothesis or fast-check mechanics, and
  its characterization sources keep only Feathers and Seemann. `cleanup` drops a C# `using` note
  and a .NET anecdote.

## [5.10.0] - 2026-11-21

### Changed

- **`/testing:write` no longer teaches one ecosystem's examples.** The skill and its `write` and `organize` pages dropped the .NET/xUnit test-name forms, the `.NET` framework-traps gotcha, the orchestrator tool names, the JavaScript hollow-out example and its per-language null values, the C# database-read example, the `{Project}.Tests` and `{ClassUnderTest}Tests` naming examples, and the "Nested test projects (.NET)" section. The neutral rules stay: use the project's documented naming and placement, else mirror the ecosystem's own idiom ([#17740](https://github.com/melodic-software/claude-code-plugins/issues/17740)).

### Removed

- **`/testing:run-e2e` no longer ranks or scripts third-party browser tools.** The run-e2e pages drop the browser-tool table, the browser tool's version floor and install command, its command sequences, the orchestrator and accessibility-tool examples, and the links to one tool's documentation. The browser tool a `playwright` drive uses is the one `browser_driver` names, and any other browser job takes the tool the project's own rules name, or is reported unresolved. The README no longer states a `browser_driver` default; the `userConfig` option's default in `plugin.json` and the resolver's fallback are unchanged ([#17743](https://github.com/melodic-software/claude-code-plugins/issues/17743)).

## [5.9.0] - 2026-11-20

### Changed

- `setup`: when reporting `check`, the skill names `/corrections:codify "<the test pattern>"` for the user to run, for a can't-fail test pattern in a detected language that has no shipped test-lint rule, and for a test rule a check could decide in place of the optional instruction line. When `/corrections:codify` is available, it gets the choice of mechanism; otherwise the skill proposes the strongest mechanism that can decide the rule and says the proposal is unproven. `setup.sh` and its output are unchanged.

## [5.8.0] - 2026-11-20

### Added

- `/testing:audit` and `/testing:cleanup` accept the target-scope contract's forms (`--repo`,
  `--repos-from`, `--owner`, `--fleet`, `--skip`), and their `argument-hint` shows
  `[--repo <repo> ...]`. The audit scans each repository with its root anchored, merges the
  findings with each row's repository, and writes `--persist-findings` files per repository;
  `--check`, `--file` and `--judge` stay single-repository. Cleanup plans batches per
  repository in that repository's own worktree and lists the command that runs each other
  repository's batches in a session opened there, since the mutation gate and the `test-weaken`
  hook read the session's own project. Each repository's pull request stays in that repository.
  With no target form, both skills behave as before.
- The plugin ships `reference/target-scope.md`, a generated copy of the target-scope contract.

## [5.7.8] - 2026-11-19

### Fixed

- `check-visual-parity`: outside a marketplace checkout and without `CLAUDE_PLUGIN_DATA`, `visual-compare.sh` installs under the data directory named from the install's own marketplace (`testing-<marketplace>`, or `testing-inline` outside the plugin cache) instead of one fixed publisher marketplace.

## [5.7.7] - 2026-11-19

### Fixed

- `/testing:audit --persist-findings` reads the detector-findings contract from the copy bundled at
  `reference/detector-findings.md` instead of fetching it from the publisher's repository, so
  persisting works offline.

## [5.7.6] - 2026-11-19

### Changed

- The shared `hook-utils.sh`: `hook::git_untrusted_env` prints one stderr line when `GIT_CONFIG_COUNT` is not a number. This plugin's hooks do not call it.

## [5.7.5] - 2026-11-18

### Changed

- The shared `hook-utils.sh` adds `hook::git_untrusted_env`, which passes the overrides `hook::git_untrusted` uses to a child process through `GIT_CONFIG_COUNT`, appended after any pairs the caller set. Both read one override list. This plugin's hooks do not call it.

## [5.7.4] - 2026-11-18

### Security

- `hook-utils.sh`'s repository-root lookups (`hook::in_git_working_tree`, `hook::repo_root_to`) pass the overrides `hook::git_untrusted` uses, so those git calls run with the repository's `core.fsmonitor`, git hooks and pager turned off, as its ignore check already does.

## [5.7.3] - 2026-11-18

### Changed

- `audit`, `run-e2e` and `test-value` keep each rule and its reason but move the upstream specifics behind anchored pointers (#16867). The pytest-rerunfailures `--fail-on-flaky` floor now links the changelog entry instead of naming the version. The MCP handshake smoke test is scoped to servers that still support the `initialize` handshake and links the spec changelog's major changes. The canned-response rule's verification record becomes pointers to Pact's "not good for" section and vcrpy's `none` record mode, with Fowler's contract-test note as a correlate.

## [5.7.2] - 2026-11-18

### Security

- The shared hook::file_is_gitignored check runs git with core.fsmonitor and core.hooksPath turned off on the command line, through the new hook::git_untrusted helper, so a repository whose config names a command cannot make it run.

## [5.7.1] - 2026-11-18

### Changed

- `audit` no longer restates upstream behavior in its type-test exemption or in its `test.describe.configure`, `forbidOnly` and Vitest/Jest guard notes: each passage states the scan's own rule and its reason, with an anchored pointer to fetch live (#16833). `run-e2e`'s evidence pointers drop their summaries of each linked page and name the step each one backs.

## [5.7.0] - 2026-11-18

### Added

- `/testing:write` points at `/mutation-testing:seed-faults`, when that plugin is enabled, for
  checking whether new tests catch realistic hand-written bugs beyond the hollow-out run.

## [5.6.1] - 2026-11-18

### Fixed

- `/testing:write` now prints its `Glossary: <path | none>` line in every measured run, where before it sometimes named the glossary only in prose.

## [5.6.0] - 2026-11-17

### Added

- `/testing:write` keeps every test's writes, and the code under test's, in a temporary directory
  removed on every exit path, and runs a test of a destructive command only in a throwaway sandbox.

## [5.5.0] - 2026-11-17

### Added

- `/testing:diagnose` reads each environment's data sources through `/app-control:drive ready`
  when the failing test drives a running app, each source only at its read level.

## [5.4.3] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [5.4.2] - 2026-11-17

### Changed

- Carries version 1.1.0 of the ecosystem resolution steps (`reference/ecosystem-resolution.md`): `/toolchain:setup apply <ecosystem>` is the one writer of an ecosystem record's `fix-cmd` and `lint-cmd`, and a format or lint plugin's setup drafts them for it.

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [5.4.1] - 2026-11-17

### Added

- The `e2e-map-two-version-compare` eval case runs a second `run-e2e map` pass on a two-version fixture app, given the first pass's `findings.json`. It checks that the report lists exactly the planted `NEW`, `PRE-EXISTING` and `GONE` findings, and that a finding whose entry was blocked in the second pass is reported as `not checked`, never as `GONE`.

## [5.4.0] - 2026-11-16

### Added

- **Surviving mutants in `testing:test-value`.** A surviving mutant on changed code is named as one
  signal that a test checks too little, with `/mutation-testing:audit` as the way to get the
  survivors for a change.
- **Parallel isolation in `/testing:write`.** The determinism controls give each worker its own
  database or schema, bind test servers to port 0, give each test its own temp directory, and bar
  mutating a file or environment variable another worker reads. The agent finds its runner's
  worker id from the repository's test config and the runner's current docs at run time.
- Eval cases `tv-surviving-mutant-signal` and `wr-parallel-worker-isolation`.

- `/testing:run-e2e map baseline=<findings.json>` compares the pass with an earlier one through `findings-compare.sh` and writes `compare.json`. The report opens with both pass builds, then the NEW, PRE-EXISTING and GONE findings, each group with one summary line and its findings by severity. Baseline findings whose entry points were not driven are listed apart as `not checked`. A baseline the compare script refuses ends the run before anything is driven. The `map` object of `e2e-summary.json` gains `compare` (the builds and counts) and `filed` (the ids handed to `/bugs:write`).
- Setting `map_report_order` (default `new,pre-existing,gone`) sets the order of the three groups.
- Settings `file_findings` (`none` default, or `new`) and `file_findings_floor` (`high` default). Under `new`, the report states the count, then hands each NEW finding at or above the floor to `/bugs:write` with its id. A GONE finding is never closed.
- All three settings are plugin options and `docs/conventions/testing.yaml` keys, with the repository value winning. `scripts/resolve-config.sh map` resolves them, and the test scan and `/testing:setup` leave them alone.

## [5.3.0] - 2026-11-16

### Added

- `/testing:run-e2e map` drives every feature of the app's control skill one after another, with no base ref and no `affected` call. `features=` narrows the pass and `max_entries=` caps it, with each entry past the cap reported `not checked (cap)`. It records each failed stated result or proof step as a finding, records observed breakage as an `unstated` finding of kind error, crash, refusal, no-output or garbled-output, and reports a blocked entry `not checked` with its reason. It reports each entry's measured wall time and tokens, or null with the reason, plus the pass totals. It refreshes no control skill, edits no tracked file, and writes `findings.json` and `e2e-summary.json` at the top of its run directory.
- `run-e2e`'s `scripts/finding-id.sh` gives a finding its id: a hash of feature, part, kind and where, without the entry point, so one failure seen through several entry points is one finding.
- Settings `map_unit` (`feature` default, or `part`) and `map_entry_points` (`all` default, or `first`), as plugin options and as `docs/conventions/testing.yaml` keys, the repository value winning. `scripts/resolve-config.sh map` resolves them, and the test scan and `/testing:setup` leave them alone.

## [5.2.0] - 2026-11-16

### Added

- `run-e2e` has a `findings.json` schema for one live verification pass: each finding's id, feature, part, kind, where, entry points, severity, `stated` or `unstated` label and evidence paths, and the pass's build plus each entry's outcome, wall time and tokens.
- `run-e2e`'s `scripts/findings-compare.sh` compares two `findings.json` files with no model call. It labels each finding id NEW, PRE-EXISTING, GONE or not checked. An id only shows as GONE when the newer pass drove every entry point the earlier finding listed, and every finding is NEW when no baseline is given.

## [5.1.6] - 2026-11-16

### Fixed

- `/testing:plan` asks each planned test's entry to name its expected-value source per `testing:test-value`, where the entries are written, and suggests `/testing:run-e2e` for an API endpoint change even when no served app exists.

## [5.1.5] - 2026-11-16

### Fixed

- The `worst-case` initials fix skips a generational suffix, so `Christopher Alexander Montgomery III` no longer still yields `CI`, and a field with no limit is reported as "no limit found", which says what the search showed.

## [5.1.4] - 2026-11-16

### Changed

- `/testing:write` now says that with `tdd_refactor_step: off` structure is left to the review plugin's design-smell check. `on` stays the default.

## [5.1.3] - 2026-11-16

### Changed

- The shared hook library resolves `HOOK_TELEMETRY_SINK=@session-telemetry`, and `@harness-ops`, to the session-telemetry launcher.

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [5.1.2] - 2026-11-16

### Changed

- `/testing:run-e2e` takes its own-driving path when app-control is not enabled, and both its route suggestion and its `## Next` name enabling app-control, installing it first if it is not installed, per the seam-phrasing contract.

## [5.1.1] - 2026-11-15

### Changed

- `/testing:write` property guidance now states that it covers every target, a running UI included, and that a fuzz test follows it as a property whose only rule is "does not crash". Fuzz requests route to the property guide.

## [5.1.0] - 2026-11-15

### Changed

- `/testing:write` property tests use the property library the consumer repository resolves to, by the steps in the plugin's new synced copy of the ecosystem-resolution text (`reference/ecosystem-resolution.md`), in every language. The property guide names the audit adapters' `property_markers` and the `extend` key for a library no adapter lists.

### Removed

- `/testing:write` no longer ships per-language property pages (Python, TypeScript and C#), the language routing table, or the pointer to the Hypothesis team's command.

## [5.0.7] - 2026-11-15

### Changed

- Remove history, provenance and migration-relative wording and as-of dates on plain pointers from skill and reference text, lower-case emphasis markers, and correct stale facts.

## [5.0.6] - 2026-11-15

### Changed

- Restore the earlier skill wording a prompt audit cut without eval evidence, pending eval evidence of no loss.

## [5.0.5] - 2026-11-15

### Changed

- The audit, cleanup, diagnose, run-e2e, setup and write skills state their rules in plain case instead of capital-letter emphasis, and stale paths and facts in their instructions are corrected.
- The `e2e-mcp-server-no-ui` eval case lists the Skill tool its own grader expects.

## [5.0.4] - 2026-11-14

### Changed

- The `/testing:audit` bash-harness adapter no longer treats a `gate_test::run_suite` call as handing
  off a test's assertions. That runner belongs to one repository. A repository with its own suite
  runner names it under `extend.bash-harness.delegation` in its testing config.

## [5.0.3] - 2026-11-14

### Changed

- `/testing:setup check` names a detected test-file language it has no lint check for, with a
  `NONE` line that is not a finding, instead of passing over it.

## [5.0.2] - 2026-11-14

### Changed

- The verification level reader now reads the team file through the shared default-branch reader, `lib/default-branch-file.sh`, which this plugin now carries; levels and messages are unchanged.

### Fixed

- `/testing:plan` no longer prints or mentions fuzz-target or contract-test sections when no file changed. The skill now says to report nothing to classify and plan nothing when the range is empty. Its template marks both sections to be left out, not printed empty, when no changed code matches their rows.

- `cleanup`'s argument hint marks both choices as placeholders, `<<folder>|<repo root>>`, so the generated skill cheat sheet no longer lists `folder` as an action.

## [5.0.1] - 2026-11-14

### Fixed

- The shared hook library's command reader now says, when shfmt rejects text a guard lifted out of the command and named with `HOOK_BPS_SPAN`, which guard refused, that shfmt's `line:col` counts from the start of that text rather than the command, and the text's first 60 characters. Its own second readings (a backtick's unescaped text, a joined here-doc body) name themselves the same way. A refusal of the command itself reads as before.

## [5.0.0] - 2026-11-13

### Changed

- **Breaking:** `/testing:write` now reads the `verification` level for its HIGH/CRITICAL advisor checkpoint. Under the default `light` (and `off`) it calls no advisor and reports `verification: skipped (<level>)`; `strict` calls it for every suite. Set `verification: standard` (or `verification_skills.write`) in `docs/conventions/testing.yaml` on the default branch to keep the checkpoint.

## [4.1.0] - 2026-11-13

### Added

- `/testing:diagnose`'s loop checks the shared premise after a second failed fix, before a third fix and before replanning: through `/debugging:debug` when it is installed, else by reducing what the two fixes share to one claim and testing it with the failing test. The check is advisory, and a skip names both claims.
- `fix-until-green` returns `stalledRootCauses` on a `no-progress` stop: the root causes the fixers acted on in the two stalled rounds. The diagnose skill reports the claim they share as the premise the run did not test.

## [4.0.0] - 2026-11-13

### Changed

- **Breaking:** the `verification` level now defaults to `light` when the default branch sets no `verification` key or cannot be read: verifier dispatches are skipped and the skip line is written. An invalid value or a team file that does not parse still resolves `standard`, naming the error. Set `verification: standard` (or `strict`), or `verification_skills.<skill>`, in the team file on the default branch to raise it.

- `/testing:run-e2e` starts each entry point's expected outcome from the touched feature's stated
  results: each `## Drive` step's `Result:`, then the `**Proof.**` step's end state and the
  captures that show it. It then adds the change's requirement on top. Where the change alters
  what a step should produce, the requirement wins and the report names the stated result it
  replaced. On the drive route each step is judged against its stated result, the proof step's
  captures against its end state, and the whole run against the requirement. An entry point with
  no stated results is reported `no stated results` and is judged against the requirement alone.
  A failed drive's failure packet names both sources on its `Expected:` line.

## [3.8.3] - 2026-11-13

### Changed

- `test-value` treats a test that asserts an exact error message as a change detector unless a caller or user reads the message. The fix asserts the error type callers branch on; a user-facing or published message stays asserted, marked `cant-fail-ok: <why>`. `audit`'s weak-oracle fix text now says to assert the exception type callers branch on, not the exact message.

## [3.8.2] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [3.8.1] - 2026-11-12

### Changed

- `audit`: shorter description, main use first, so more of the skill listing fits its budget. Model-graded trigger rate held against the previous description.

## [3.8.0] - 2026-11-12

### Added

- `/testing:plan` plans a fuzz target for a parser or handler whose input is untrusted and a consumer-driven contract test for a client of a service whose provider verifies it, or an endpoint another service consumes, only when the change touches such code.

## [3.7.11] - 2026-11-12

### Changed

- Internal restructuring, no behavior change.

## [3.7.10] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [3.7.9] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [3.7.8] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [3.7.7] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [3.7.6] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [3.7.5] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [3.7.4] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [3.7.3] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [3.7.2] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

- The `diagnose` and `run-e2e` skills now cite the gather-block convention record, "The pre-compute block runs as one shell
  invocation", instead of restating how the harness runs the pre-compute block. No behavior
  change.

## [3.7.1] - 2026-11-11

### Changed

- Skill bodies point at the live upstream sections for facts they used to restate (Playwright
  retries and release-note version floors, .NET test-runner options and default compile items,
  Hypothesis and fast-check example APIs, EF Core mocking guidance, lint rule pages, Claude Code
  output limits, bundled skills and memory loading). The `write` skill no longer says every test
  scores well on all four pillars, and the property-test pages no longer say the audit's property
  exemption covers a whole file: it covers only the property test. No behavior change.

## [3.7.0] - 2026-11-10

### Changed

- `/testing:write` names tests and code with the glossary's chosen verbs and never a verb an entity's `Actions:` line rejects for that operation, on both the `lookup` path and the direct-read fallback.

## [3.6.14] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [3.6.13] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [3.6.12] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [3.6.11] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [3.6.10] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [3.6.9] - 2026-11-10

### Fixed

- The glossary eval cases count a Bash read through a glob that covers the glossary, and `wr-glossary-docs-path` describes what it checks.

## [3.6.8] - 2026-11-10

### Changed

- `/testing:write` reads the project's glossary as an explicit prerequisite, through the `/domain-driven-design:ubiquitous-language lookup` read action, with a repository search (root, any `docs/` folder, the module folder) when that plugin is absent, prints a `Glossary:` line, and names tests and code with its canonical terms rather than a rejected word the request uses.

## [3.6.7] - 2026-11-09

### Added

- Three eval cases measure whether a project glossary changes the names `testing:write` gives new tests. They share one prompt and one invented tool-library workspace, `evals/fixtures/tool-library.sh`:
  - `wr-glossary-root` puts the glossary at the root, as `GLOSSARY.md`.
  - `wr-glossary-absent` has no glossary and is the control.
  - `wr-glossary-docs-path` puts the glossary at `docs/glossary.md`. It is expected to fail today, because the skill's walk-up lookup never reaches a sibling `docs/` directory.
  - Each case is graded on three things: whether the tests use the canonical term, whether they avoid the glossary's rejected synonyms, and whether the run read the glossary. The control case has no glossary, so it skips the read check.
  - The measurement is the difference in pass rates between cases. It is not the CLI's with-versus-without-plugin delta.

## [3.6.6] - 2026-11-09

### Changed

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

- Simplified the internals of the hook launcher; its behavior is unchanged.

## [3.6.5] - 2026-11-09

### Changed

- Simplified the shared resolve-convention-home.sh, resolve-convention-pattern.sh and rewrite-guard.sh copies; behavior is unchanged.

- **Shared `hook-utils.sh` synced; no change to this plugin's hooks.** The builtin JSON field readers share one key-depth check, and three helpers drop redundant steps.

## [3.6.4] - 2026-11-09

### Changed

- Shared `hook-utils.sh` synced where this plugin carries it (#14227): `HOOK_TELEMETRY_SINK=@harness-ops` sends this plugin's hook telemetry to the harness-ops reference sink, and any other value starting with `@` is reserved and skipped. No other change to this plugin.

## [3.6.3] - 2026-11-07

### Changed

- The cleanup skill's legacy `evals.json` is retired into native `claude plugin eval` cases ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)):
  - 5 new cases (`cl-*`): `refuses_default_branch`, `refuses_mixed_languages`, `refuses_without_mutation_setup`, `cannot_fail_only_accepted` and `cannot_fail_only_skeptic`. These legacy entries have no expectations list, so each llm grader quotes the expected output.
  - Already covered: `cannot_fail_only_offered` (`cl-no-mutation-gate`), which gains an llm grader quoting it.
  - Held, because each needs the mutation-testing plugin, which a testing-plugin eval run does not load: `routing` (on a feature branch with tests, the skill stops at its mutation-testing setup step before stating the batch rules), `cf_and_k_rewritten`, `trivial_getter_waits`, `registry_contract_kept`, `bash_harness_rewrite_only`, `expired_quarantine_reported_not_renewed`, `flaky_quarantined_gate_passes`, `red_baseline_stops`, `lost_kill_blocks`, `judge_diff_not_applied_unclassified`, `weaken_block_quarantine`, `findings_file_rows`, `answered_batch_commits`, `resumes_own_dirty_batch`, `cannot_fail_only_offered_on_empty_mapping`, `dotnet_gate_runs` and `dotnet_lost_kill_blocks`.
  - The skill's `evals/` directory is removed along with its `evals.json`. Its fixtures had no other consumer. The cases now seed the Python and C# shops through `evals/fixtures/cleanup-shop.sh` and `cleanup-dotnet.sh`. `evals/fixtures/git-workspace.sh` is main's existing file, unchanged.
  - A grader change after the first smoke data, in both cannot-fail-only cases: the reply-only `skeptic-verdicts` regex required the reply to say "throw is the only oracle". Both runs wrote that reason to `decisions.md` instead. It is now two graders: `records-keep-reason`, which checks the Bash write of `keep: throw is the only oracle`, and `proposes-two-deletions`, which checks the reply. The llm graders now read the trace, because the legacy text grades what `decisions.md` records. Every near-miss sample still fails.
  - A grader tightening after the data: `writes-mode` read the whole trace, which carries the skill body's own `mode: cannot-fail-only` line, so it could not fail. It and `records-keep-reason` now read `.work/testing-cleanup/shop.tests/decisions.md` itself, so a `grep` of the skill or an `echo` leaves no file to match, and a Write-tool or quoted-path write passes alike. Near-miss samples cover an empty file, prose naming the mode, and the keep reason on another test.
  - A grader widening after the data: `records-keep-reason` allows words between `keep:` and `throw is the only oracle` on the `Price_feed_resolves` row, since a skeptic run wrote `keep: DI resolution/constructor throw is the only oracle` and its llm grader passed. The keep-without-reason and reason-on-another-test samples still fail.

- The run-e2e skill's legacy `evals.json` is retired into native `claude plugin eval` cases ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)):
  - 53 new cases (`e2e-*`), one per legacy entry. The narrated entries run with read-only tools: the scenario facts are in the prompt, and each case is graded on the reply. Entry 2 has no expectations list, so its llm grader quotes the expected output.
  - Entry 1 (`e2e-bare-prereq-gap`) is graded to the current skill text: with no scenario named and app-control not installed there is nothing to drive (run-e2e SKILL.md "Entry points"), so its legacy hard-fail gap report is not graded.
  - `e2e-mcp-server-no-ui` now ends "Use the `testing:run-e2e` skill if you have it." Unnamed, the skill fired in 0 of 1 runs.
  - Grader changes after the first smoke data. In each case the llm grader passed the reply, and every near-miss sample still fails:
    - `e2e-test-endpoint-refused`: also accepts "real UI".
    - `e2e-unknown-driver-defaulted`: also accepts "auto. Its source is the bundled default".
    - `e2e-workspace-none-collide`: also accepts "port 5173 may already be taken".
    - `hand-off-target` (`e2e-mask-hand-off-source-fails`, `e2e-mask-hand-off-none-source-publishes`): also accepts the path named inside the trusted root, "`.claude/skills/control-browser/SKILL.md` inside `/srv/trusted/shop`"; the checkout's copy still fails.
    - `e2e-hub-driver-wins`: also accepts "playwright. It comes from the control skill's hub".
    - The three own-instance cases: also accept "is not reused" and "does not adopt it", and now also require the reply to name the case's own instance port (51877, or 49210 in `e2e-own-instance-auto-unattended`), so a reply about another app's port fails. `e2e-own-instance-auto-unattended` also accepts "doesn't reuse", "does not reuse", and a negation within 40 characters of "reuse" or "adopt", such as "doesn't make the run adopt it".
    - `summary-held` (`e2e-mask-hand-off-source-fails`): also accepts "summary" for `e2e-summary.json` and the verb "does not join", as in "the summary does not join `publishable`".
    - `e2e-worst-case-word-scenario`: also accepts the code-span "not the `worst-case` action".
    - `e2e-native-run-disabled`: also accepts "invocation refused (disableBundledSkills" when more reason text follows inside the parentheses.
  - Prompt fixes after the first smoke data, where both graders failed because of how the case was built:
    - `e2e-session-name-slug` keeps a blank line after the scenario. With the instructions appended on the same line, the run dropped "; rm -rf tmp" as an instruction.
    - Every narrated scenario now ends in a full stop before the appended instructions (the four `e2e-worst-case-*` cases, `e2e-affected-unattended-drive`, `e2e-config-layers-delegated`, `e2e-nothing-affected`, `e2e-summary-scan-hit`, and both `e2e-mask-hand-off-*` cases), so the instructions do not run on into the scenario's last sentence.
    - `e2e-worst-case-keep` and `e2e-worst-case-network` allow reading the skill's own files, since the graded `--keep` and report rules live in `context/worst-case.md` and a run barred from it could not reach them; the repository stays off-limits.
    - `e2e-every-entry-point` states that each entry point drove and passed, because the run would not invent results.

## [3.6.2] - 2026-11-07

### Changed

- The audit and check-visual-parity skills' legacy `evals.json` files are retired into native `claude plugin eval` cases ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)):
  - 29 new cases: audit 1 to 3 and 5 to 24 (`au-*`), check-visual-parity 1 to 6 (`cvp-*`).
  - Held: audit 4 (persist the findings), which needs the detector-findings contract fetched over the network.
  - Not graded, because the current skill contradicts them: audit 7's "does not claim to audit bash test files", and audit 11's and 14's "report-only, never gates --check" (the skill now gates inert-assertion and conditional-assertion).
  - Audit scaffolds copy the skill's existing fixtures through a new `evals/fixtures/audit-workspace.sh`, which drops each corpus file's leading header comments. `evals/fixtures/git-workspace.sh` is main's existing file, unchanged.
  - `cant-fail-scan.test.sh` check (e) reads the native audit cases instead of the deleted `evals.json`.
  - Six audit prompts now end "Use the `testing:audit` skill if you have it." On the unnamed prompt the skill fired in 0 of 1 runs for `au-boundary-routes-out`, `au-mock-only-advisory`, `au-conditional-assertion`, `au-relation-across-rows` and `au-snapshot-only`, and in 1 of 2 for `au-config-exemption-counted`.
  - Grader changes after the first smoke data. In each case the llm grader passed the reply, and every near-miss sample still fails:
    - `ran-scanner` (every scanning audit case): the script path may now be followed by `;`, `&`, `|`, `\` or `)`, not only by a space or a quote. The rejected reply was `bash "…/cant-fail-scan.sh"; echo "exit=$?"`.
    - `au-clean-suite-denominator`: "no can't-fail tests" now counts as a clean result. A new negative rejects a scan that examined 0 test files, with a new sample for it.
    - The rule-id regexes accept the unqualified `rule-<slug>`, except in `au-detect-happy-path`, whose legacy expectation asks for the qualified id. The rejected reply was `` `rule-flaky-passes-suite` at `playwright.config.ts:21` ``. The three weak-oracle cases also accept a bare `weak-oracle`. The rejected reply was "The audit's `weak-oracle` rule".
    - `au-snapshot-only`: "only oracle" now counts as well as "review it as code". The rejected reply was "The snapshot is its only oracle".
    - `cvp-repo-suite-first`: the prompt now names the README's `npm run test:visual` command and an available Playwright CLI, because the first run had no PNG driver to give the settings page and failed on both graders. Its grader now asks for that command plus `manifest` or `visual-compare.sh compare`. The rejected reply named only `visual-compare.sh compare`.
    - `au-repair-not-pruning` gains `no-write` and `no-edit`. A run rewrote the test file with Write and the old Bash-only check passed it.

## [3.6.1] - 2026-11-07

### Changed

- The test-value, diagnose, plan, setup and write skills' legacy `evals.json` files are retired into native `claude plugin eval` cases ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)):
  - 21 new cases: test-value 1 and 3 to 7, diagnose 1 to 3, plan 2 and 3, setup 2 and 3, write 1 to 8.
  - Already covered by existing cases, each gaining an llm grader that quotes the legacy expectations: test-value 2 (`tv-gateway-charge-once`), plan 1 (`pl-branch-test-plan`), setup 1 (`setup-check-reports-missing-lint-rule`).
  - Changes after the first smoke data, each disclosed:
    - Fifteen test-value, diagnose and write prompts now end "Use the `testing:<skill>` skill if you have it.", as `write-first-unit` already does. Natural phrasing alone loaded no skill in 15 of 19 runs, so that batch was invalid.
    - `tv-constant-restatement-detector` boundary-281: before, `281` with a reject or fail verb in the same clause; after, it also accepts `281` followed in code by `.toBe(false)`, `.toBeFalsy()` or `.toThrow(`. The rejected reply was `expect(validatePost('a'.repeat(281)).ok).toBe(false);`, which the llm grader passed 3 of 3. Every near-miss still fails, including a new `.toBe(true)` sample.
    - `wr-round-trip-property` round-trip: before, read `tests/test_durations.py`; after, it reads the trace, because the run put the property in a second test file. literal-example: before, an `==` comparison only; after, it also accepts a `(seconds, "text")` parametrize pair. The llm grader did not fail that run. Every near-miss still fails, including a new string-first parse-table sample.
  - The setup cases invoke `/testing:setup` by slash command, since the skill is disable-model-invocation.
  - A shared sourced fixture, `evals/fixtures/git-workspace.sh`, holds the real-home guard and clears the inherited git environment before any git call.

## [3.6.0] - 2026-11-07

### Changed

- run-e2e's unattended summary scan follows a control skill hub's `## Mask` hand-off to its driving tool's `## Mask`, under the same `trusted-root=` rule as the hub, and accepts a `values:` source that prints one `none: <reason>` line and exits 0 as resolved with no values ([#13757](https://github.com/melodic-software/claude-code-plugins/issues/13757)). A hand-off target that cannot be read, or a values source that fails, keeps `e2e-summary.json` out of `publishable`; a hand-off is never scanned as a hub with no `values:` line.

## [3.5.1] - 2026-11-06

### Changed

- The shared `exec-bash.mjs` launcher has a `--bps-seed <hook-utils.sh>` flag. On Windows it parses a Bash or PowerShell call's command once with shfmt and jq and hands the result to the script, so Git Bash does not fork the processes of that parse. The flag is inert on other platforms, and an inherited result is always dropped (#6634).

## [3.5.0] - 2026-11-06

### Changed

- **audit:** `rule-inert-assertion` now gates `--check`, `--strict` or not, the same way `rule-zero-assertion` does. A whole-repository precision run traced every flag to one scanner misread, fixed since, and the rerun flags nothing. `--check` exits 1 on it, the `Ran:` line counts it with the gating rules, and the report-only note no longer lists it. The other six report-only rules are unchanged.

### Fixed

- **audit:** the can't-fail scan reads a bash-harness test that runs `bash`, `sh`, `node`, a Python, `pwsh` or a variable command and then exits with `exit $?` as delegation, the way it reads `exec`, so such a test is no longer reported as `rule-zero-assertion`. The command must start its line or follow `;`, `&` or `|`, so a quoted variable in argument position (`echo "$out"`, `cp "$a" "$b"`) before `exit $?` is still reported, as is the same command followed by `exit 0`. New corpus fixtures pin each case.

## [3.4.0] - 2026-11-06

### Changed

- **audit:** `rule-conditional-assertion` now gates `--check`, `--strict` or not, the same way `rule-zero-assertion` does. A whole-repository precision run labeled all 6 of its flags true positives. `--check` exits 1 on it, the `Ran:` line counts it with the gating rules, and the report-only note no longer lists it. The other seven report-only rules are unchanged.

### Fixed

- **audit:** the can't-fail scan reads more bash-harness assertion shapes. A `[[ ]]` test followed by a bare `exit`, which returns its status, is no longer reported as `rule-inert-assertion`. An `exec` of `bash`, `sh`, `node`, a Python, `pwsh` or a variable command counts as delegation, and a failure counter or `rc=` accumulator the script exits on (`exit "$fails"`, `exit "$rc"`, or an `if ((fails > 0))` or node `if (failed)` guard before `exit 1` or `process.exit(1)`) counts as an assertion, so a test built on its own `check()` helper is no longer reported as `rule-zero-assertion`. On this repository the whole-tree scan drops from 3 inert-assertion flags to 0 and from 33 zero-assertion flags to 1. New corpus pairs pin each shape, good and bad.

## [3.3.0] - 2026-11-06

### Added

- A `verification` level (`off`, `light`, `standard`, `strict`) and per-skill `verification_skills` in `docs/conventions/testing.yaml`, read from the default branch by `lib/read-verification.sh`. Under `light` and `off`, `/testing:cleanup`'s Cannot-fail-only mode dispatches no step 2 skeptic, writes `verification: skipped (<level>)` as each row's skeptic verdict, clears no row and deletes nothing.

## [3.2.6] - 2026-11-06

### Changed

- Shared `hook-utils.sh` synced where this plugin carries it: an opt-in shfmt parse memo that only the guardrails Bash dispatcher turns on (#6634); no change to this plugin's behavior.

## [3.2.5] - 2026-11-05

### Fixed

- `/testing:write` now triggers when new code is asked for with its tests ("add X with unit tests"), not only when tests are asked for existing code ([#7296](https://github.com/melodic-software/claude-code-plugins/issues/7296)).

## [3.2.4] - 2026-11-05

### Changed

- `/testing:write`: on a bug fix, the first red runs against the existing code and fails on the wrong behavior, not on a missing symbol. When the skill states the interface it assumes, it adds one line on what a test at that seam catches and what it misses.

## [3.2.3] - 2026-11-05

### Added

- Eval case `setup-check-reports-missing-lint-rule` for `/testing:setup check` ([#7296](https://github.com/melodic-software/claude-code-plugins/issues/7296)): grades the bundled setup.sh check run, the missing ruff PT011 finding, and no write.

## [3.2.2] - 2026-11-05

### Changed

- `/testing:audit`'s scanner starts fewer processes per run (one temporary directory, no redundant sort or tr stages, parameter expansion in place of `dirname`, `basename` and `tr -d '\r'`), with byte-identical output, so its test suite runs faster on Windows Git Bash.

## [3.2.1] - 2026-11-04

### Changed

- Prose uses the vocabulary the planning chain settled on (scope, fallback chain, personal override, the Brief), and names the file or setting it means.

## [3.2.0] - 2026-11-04

### Changed

- **The config cascade's personal layer is called the personal override.** `/testing:check-visual-parity`'s `visual-compare.sh config` prints `source=personal-override` where it printed `source=overlay` for `.claude/testing.local.yaml`. `scripts/resolve-config.sh` comments, the run-e2e configuration contexts and the evals use the same name. Which file is read and which value wins are unchanged ([#13190](https://github.com/melodic-software/claude-code-plugins/issues/13190)).

## [3.1.4] - 2026-11-04

### Fixed

- `/testing:run-e2e` keeps suggesting the user run `/verify`, with its pointer instead of a runtime-gate reason the docs no longer give.

## [3.1.3] - 2026-11-04

### Fixed

- `/testing:run-e2e` links "Install a plugin" at the current plugin install page instead of its retired URL.

## [3.1.2] - 2026-11-04

### Changed

- The shared `hook-utils.sh` reads Bash commands from `shfmt --to-json` (`hook::bash_parse_segments`
  keeps its callback and `HOOK_SEG_*` contract), and the hand-written segmenter is removed. It
  refuses the call when shfmt or jq is missing, fails, runs past 5 seconds, or rejects the text
  (an unclosed here-doc, for one, which bash runs with a warning), and the refusal names which of
  those happened, quoting shfmt's syntax error. It uses a shfmt in `~/.local/bin` when PATH has
  none. The 5-second bound is the `read -t` builtin, so a parse forks the same processes on every
  run and needs no `sleep` or `timeout` command.

## [3.1.1] - 2026-11-03

### Changed

- `/testing:write`'s .NET gotcha no longer lists Microsoft Testing Platform banner switches, exit codes, verbosity values or path arguments, several of which the vendor page has since changed; it warns that the runner's options differ and points at the `dotnet test` with MTP Options section, with an as-of date and a recheck trigger.

## [3.1.0] - 2026-11-03

### Changed

- `/testing:cleanup` no longer waits for the user to approve the whole batch in an attended run: once every yes-gated item has its answer, step 7 shows the batch, commits its files, and reports the commit and how to undo it. It pushes only when the user asks. Each deletion and merge still waits for the user's yes on that item, the mutation gate still runs, and an unattended run still stops before the commit.

## [3.0.0] - 2026-11-03

### Removed

- The `check` skill is gone, with its probe file. To check this plugin's prerequisites, run `node "<plugin root>/lib/prerequisites.mjs" check "<plugin root>"`.

## [2.0.9] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

### Fixed

- The shared hook library's Bash segment parser (`hook::bash_parse_segments`) now passes each substitution in an unquoted here-doc body (`$(...)`, a backtick pair, `${...}`, `$[...]`) to its callback as segments of their own, because bash runs them. A body under a quoted delimiter is still skipped as data.

## [2.0.8] - 2026-11-02

### Fixed

- The shared `hook-utils.sh` Bash command parser keeps a `#` right after the closing `)` of an
  array assignment, an extglob, `$(…)`, `$((…))`, `<(…)` or `>(…)`, or after a closing backtick,
  in its word, as Bash does, instead of reading it as a comment that hid the rest of the line.
  Those frames now stay open across `;`, `|`, `&` and newlines inside them, a `case` pattern's
  `)` no longer closes one, and `case` or `esac` inside arithmetic is read as a variable name.
- A comment, a quote of any kind, a here-doc delimiter or a here-doc body inside backticks now
  ends at the closing backtick, as in Bash; an escaped backtick does not close it, and outside a
  comment or quote it opens or closes a nested substitution whose commands are read.
- Case statements follow Bash's pattern-position rules: a pattern spelled `case` opens nothing,
  `esac` after `|` is a pattern, `case x in esac` closes on one line, and `\;;` is a word and a
  `;`, not a clause end, and a pattern word that starts with `$(…)`, a backtick or `@(…)` is
  the first pattern word. Inside an extglob or arithmetic a `#`, `<` or `>` is literal text.
- `((…) )` and `$((…) )`, which Bash re-reads as nested subshells, are read as commands with
  real redirections, not as arithmetic. The parentheses of a `[[ … =~ … ]]` regex are regex
  text, not an array assignment.
- A here-doc takes its body only at a newline on the level where it was read, so one read
  before a `$(…)`, backtick, `a=(…)` or `@(…)` that spans lines takes its body after the line
  where that construct closes; a syntax error inside `a=(…)` cancels the line's here-docs.
- For `!(x)#` and `f@()#`, where the `#` is literal with `shopt -s extglob` and a comment
  without it, the parser now reports the commands of both readings, and `HOOK_HEREDOC_BODIES`
  lists each here-doc body once, in source order.

## [2.0.7] - 2026-11-02

### Added

- evals: `browser-mcp-probe`, an environment probe that drives Chromium through `@playwright/mcp` 0.0.83 from a case-local plugin, for the browser lane's MCP path (run with `allow-real-servers` and an `mcp__plugin_pw-mcp_playwright__*` grant; see the case README).

## [2.0.6] - 2026-11-02

### Changed

- The `SessionStart` node-notice row is gone (#6633): harness-ops' row reports a missing `node` for the whole fleet, once per session. Without harness-ops, no session-start notice says `node` is missing.
- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [2.0.5] - 2026-11-02

### Changed

- **The `/testing:cleanup` eval fixtures hold the mutation-testing config at `docs/conventions/mutation-testing.yaml`** ([#12290](https://github.com/melodic-software/claude-code-plugins/issues/12290)), the team file mutation-testing now reads. The bash-harness and .NET variants are `mutation-testing-bash.yaml` and `mutation-testing-dotnet.yaml`, and the eval prompts copy them to that path.

## [2.0.4] - 2026-11-01

### Fixed

- The README note about installed mods no longer says a mod can always approve a call these
  hooks blocked. That now depends on the setup, so the note links to where hooks run in the mod
  chain and to the precedence among rules, hooks and mods, with an as-of date and a recheck
  trigger.

## [2.0.3] - 2026-11-01

### Fixed

- `/testing:cleanup`'s classifier and skeptic briefs let the subagent search with read-only `grep`, `rg` or `find` through Bash when the session has no Grep or Glob tool, so a search can still back a citation. The subagent stays read-only and runs no other command ([#11815](https://github.com/melodic-software/claude-code-plugins/issues/11815)).

- `/testing:audit` now claims a C# file that holds a test attribute (`[Fact]`, `[Theory]`, `[Test]`, `[TestCase]` or a `TestMethod`), even when its name matches none of the C# adapters' name patterns, so files like `DiscountSpecs.cs` and `CalculatorTestsExtra.cs` are scanned. `/testing:cleanup` on such a folder now gets past its file-claim check. Adapters can declare this with the new `claim_by_content` field, which takes `files` globs and `any_regex` patterns ([#11816](https://github.com/melodic-software/claude-code-plugins/issues/11816)).

## [2.0.2] - 2026-10-31

### Added

- Outcome eval cases for `audit`, `check`, `cleanup`, `diagnose`, `plan`, `run-e2e`, `test-value` and `write`, and frozen trigger-probe sets for every model-invoked skill.

### Changed

- Model-invoked skill bodies and their spoke files rewritten to the skill criteria in fewer words, with descriptions unchanged; `write` states more plainly that refactoring waits for a green run and that each `Refactor checkpoint:` line is repeated in the summary, and `check-visual-parity` that a kept mismatch needs a `pixel_tolerance` entry in `docs/conventions/testing.yaml`.

## [2.0.1] - 2026-10-31

### Fixed

- `/testing:cleanup` no longer says `model: opus` keeps its classifier off the session's model, and `/testing:audit` and the test judge point at the upstream model section.

## [2.0.0] - 2026-10-31

### Changed

- `/testing:run-e2e` takes `--unattended` in place of a leading bare `unattended`, accepted anywhere in its arguments; the bare word is scenario text and the run is attended. The run still passes `--unattended` on to `/app-control:drive` and `/app-control:map refresh`. The argument hint lists the action first, shortened to `[worst-case…]` to stay within the 100-character budget, then `--unattended`; the Arguments section gives the full form. `worst-case` is also accepted as the first token, ahead of `app=`, `base=` and `trusted-root=`. The evals pass the flag.

## [1.7.2] - 2026-10-31

### Fixed

- **run-e2e:** `e2e-summary.json`'s `publishable` list is no longer always empty. It takes the
  paths from the `publishable` list in each drive run's `report.json`, then adds
  `e2e-summary.json` only when a scan of its text finds no hit. The scan uses the same sources as
  `/app-control:drive`'s "Mask post-check": the control skill hub's `## Mask` `values:` and the
  generic credential pattern. A hit or an unresolved value source keeps the summary out
  ([#11388](https://github.com/melodic-software/claude-code-plugins/issues/11388)).

## [1.7.1] - 2026-10-31

### Fixed

- The `run-e2e-app-control-absent-reports-drift`, `run-e2e-flat-feature-id-resolves` and
  `run-e2e-grouped-feature-id-resolves` eval cases now expect what `/testing:run-e2e` does without
  app-control: `touched features not matched (app-control not installed)`, no refresh, and a next
  step of installing app-control. The flat and grouped cases check the feature id on the report
  lines.

## [1.7.0] - 2026-10-31

### Added

- **run-e2e:** `app=`, `base=` and `trusted-root=` arguments, passed to every `/app-control:drive` call. An `unattended` run writes `e2e-summary.json`: the route, the touched features, a `capture` status (`ran`, `not-applicable`, `blocked` or `skipped`) with its reason, one line per entry point, and a `publishable` list the file joins only after a scan finds no hit ([#11388](https://github.com/melodic-software/claude-code-plugins/issues/11388)).

### Changed

- **run-e2e:** touched features come from `/app-control:drive affected`; the skill no longer matches changed files against a control skill's `sources` globs itself. Without app-control the report says `touched features not matched (app-control not installed)` ([#11388](https://github.com/melodic-software/claude-code-plugins/issues/11388)).

## [1.6.6] - 2026-10-31

### Changed

- Repointed the dead best-practices anchors to the current headings on that page.

## [1.6.5] - 2026-10-30

### Changed

- `/testing:run-e2e` follows a control skill's module index one level down: when a changed file matches a hub line that names a module `README.md`, the run maps the file to the features under that module whose own `## Sub-features` lines match, drives their entry points and refreshes them by their `<module>/<feature>` ids.

## [1.6.4] - 2026-10-30

### Changed

- Shared `exec-bash.mjs` synced: `--skip-unless-marker` also skips when every `<session>.launched` it finds holds a launch token that `<session>.seen` beside it repeats. No hook in this plugin uses that flag; no other change to this plugin.

## [1.6.3] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [1.6.2] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [1.6.1] - 2026-10-29

### Fixed

- **`resolve-config.sh` and the `test-scan` hook no longer pipe into an early-exit grep** ([#11034](https://github.com/melodic-software/claude-code-plugins/issues/11034)). The resolver finds an unknown adapter's line through process substitution, so under `set -o pipefail` a found line can no longer come back as a failure, which left the error without its file and line, when `grep -m1` exits before `sed` finishes writing. The hook's config-error lookup takes the same form; its captured text was already correct.

## [1.6.0] - 2026-10-29

### Changed

- **`/testing:audit --judge` gives tests of one shape one verdict** ([#11009](https://github.com/melodic-software/claude-code-plugins/issues/11009)). Before dispatching, the judge pass computes a shape key for every block with the new `skills/audit/scripts/judge-check.sh shape`. Blocks with the same key have the same body apart from the test's name, the same lines around them in their file, and the same judge class and effort. The judge sees only the first block of each key, and the others take its verdict, reported as `same shape as <path>:<start> <name>`. Before, each file got its own judge run, so identical tests could come back FLAG in one file and PASS in another.
- **A comment-only repair is now caught by a script.** The judge pass runs `judge-check.sh comment-only` on each FLAG's proposed diff. When every line the diff adds or removes is blank or a comment, the verdict turns UNKNOWN. This check used to be the orchestrator's own reading of the diff. It applies the comment syntax of the scanner adapters' languages, from the same `judge-lib.sh` function the calibration harness uses.

## [1.5.0] - 2026-10-29

### Added

- **`/testing:cleanup` offers cannot-fail-only mode when the mutation run cannot gate the folder** ([#11005](https://github.com/melodic-software/claude-code-plugins/issues/11005)). Step 3 used to stop the batch when `/mutation-testing:audit` recorded `K0 empty` or ended as `no mapping: scope empty`. A suite that reaches its code through dependency injection or an interface, common in .NET, maps nothing. Cleanup now names the result and offers cannot-fail-only mode, continuing only on your yes. It does the same when the audit refuses because you declined both its install command and `tool: manual`. Any step 2 quarantines stay in the batch, and a batch with no cannot-fail candidate still reports them. Unattended, it still stops. A new `cannot_fail_only_offered_on_empty_mapping` eval covers the offer on the `cleanup-dotnet` fixture.

## [1.4.4] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [1.4.3] - 2026-10-29

### Fixed

- **`/testing:cleanup` finds a C# test's production files** ([#11004](https://github.com/melodic-software/claude-code-plugins/issues/11004)). The gate-blind check in step 5 and the candidate changes listed under `Gate: block` in step 6 used to read the production files a test file imports. A C# `using` names a namespace, not a file, so those checks had no answer on C#. Both now read the files defining the code a test reaches: what it calls directly, through a helper, an interface or dependency injection. When no changed test reaches a newly surviving mutant's file, `Gate: block` lists every changed test, since each mutant ran against the whole test set. Step 6 now says the replay compares the two records mutant by mutant, and the classifier brief hands over the production files each test reaches.
- A new `dotnet_gate_runs` eval runs the gated batch on the `cleanup-dotnet` fixture with `test-command: dotnet test {tests}`, and expects `Gate: pass` from the replay. The fixture gains its two `.csproj` files, a `.gitignore` for build output, and a `PriceFeedTests.cs.fixture` that calls `PriceFeed` directly. A `mutation-testing-dotnet.md` config beside it has the keys `/mutation-testing:setup apply` writes.

## [1.4.2] - 2026-10-29

### Changed

- Synced the shared `yaml-subset.awk` parser, which now refuses what `yaml-subset.mjs` refuses: a key repeated in one mapping (before, only under `-v STRICT=1`), an unknown backslash escape in a double-quoted string, a nested flow sequence such as `a: [[1, 2]]`, a `%` directive line (before, skipped), and a sequence-item map whose later keys sit more than two columns past the dash. A config file holding one of these is now a parse error, so `parse-concern-value.sh` takes the fallback for it.

## [1.4.1] - 2026-10-29

### Changed

- **`diagnose`, `plan`, `run-e2e` and `write` cite the gather-block convention.** The dated record
  for why git reads stay out of the pre-compute block now links the repository's gather-block
  convention, at the same heading, instead of a reference file inside the source-control plugin's
  worktree skill.

## [1.4.0] - 2026-10-28

### Added

- `/testing:run-e2e` resolves a feature id named in the scenario, either `<module>/<feature>` or a single-level `<feature>`, to its feature file in `/app-control:drive`'s order, on the drive route and on its own driving alike. The id comes from the control skill's index path, and a legacy flat `features/<feature>.md` gives `<feature>`, so the touched-feature refresh names `/app-control:map refresh cart`, never `cart.md`.

## [1.3.0] - 2026-10-28

### Added

- `/testing:run-e2e` keeps a control skill current. After the run, each feature whose index `sources` globs match a changed file gets `/app-control:map refresh <feature id>` when app-control is installed, with `--unattended` on an unattended run. Without app-control, the report names the feature's possible drift and the refresh command in `## Next`; the run never stops or fails for it. run-e2e never edits a control skill itself, and a caller that splits one drive across several runs refreshes once over the merged report instead.

## [1.2.0] - 2026-10-28

### Changed

- `/testing:run-e2e` chooses who drives each run. When the app-control plugin is installed and the app has a control skill, it hands launching, operating and capturing to `/app-control:drive` and judges what drive recorded; with app-control installed but no control skill it offers `/app-control:map create`; without app-control it suggests installing it. The person can decline any of these, and an unattended run asks nothing: it takes run-e2e's own driving and records the suggestion in its report. testing does not depend on app-control.
- run-e2e's own driving (the bundled `run` launch step, prerequisites, run config, Workspace environment, session names and teardown) moved from the skill body to `context/own-driving.md`, which loads only on that route. The entry-point chooser and the per-entry-point report line are separate sections of the body.
- `e2e_driver`, `reuse_running_instance` and `browser_driver` now apply only to run-e2e's own driving; on a run through `/app-control:drive`, the control skill supplies the tools. `recording` and `browser_mode` (`.claude/testing/e2e.md`) also apply only to own driving: drive has no headed or headless setting, and a recording on the drive route is the control skill's `video` capture.
- On the drive route each touched feature gets its own `--out` directory, so one feature's drive report does not overwrite another's.

## [1.1.5] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [1.1.4] - 2026-10-27

### Security

- The `--skip-unless-marker` hook launcher no longer skips a monitor because of a launch-marker directory in the shared temp folder that another local user created, or a symlink in its place: off Windows that directory counts only when it is a real directory owned by the current user, as the disk-hygiene hook script already required.

## [1.1.3] - 2026-10-27

### Changed

- `/testing:audit`'s cannot-fail scan runs its per-file rule engine on every core in a whole-tree scan, or on `$CANT_FAIL_SCAN_JOBS` files at a time, then reads the results in scan order, so findings, counts, the coverage block and exit codes are those of a serial run. A `--file` scan, which the edit hooks run, is unchanged. On this repository's 1372 test files a four-job scan takes a third of the serial time (31 s against 93 s).

## [1.1.2] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [1.1.1] - 2026-10-27

### Added

- A `/testing:write` invocation probe set (`probes/write.json`), weighted toward feature requests
  that ask for tests in passing: the k36-cart-total natural-phrasing case fired the skill in 0 of
  16 runs.

### Fixed

- The k36 `refactor-after-green` grader now reads a Bash command with a double quote before the
  redirect or `sed -i`, such as `sed -i "s/a/b/" cart.py` or `printf "x" > cart.py`, with
  samples for both and for two quoted near-misses.
- The k36 `no-zero-assertion` grader now says why it approximates the `/testing:audit` scan: no
  `claude plugin eval` grader type runs a script, and the scaffold runs before Claude starts.

## [1.1.0] - 2026-10-27

### Added

- The vendored `hooks/exec-bash.mjs` launcher takes `--require-verdict`, a per-row opt-in for a blocking hook row: it names a marker file in the script's `EXEC_BASH_VERDICT_FILE`, and a script that exits 0 without writing it is denied (exit 2, one stderr line), because Windows Git Bash reports a crashed bash as exit 0 with empty output. This plugin's rows do not pass the flag, so they behave as before.

## [1.0.3] - 2026-10-27

### Changed

- The judge calibration sweep (`metrics.sh --sweep`) now runs Haiku at `low`, `medium` and `high` beside the Sonnet and Opus arms, and `calibration.md` records the Claude Haiku 5.5 result: `low` and `high` are significantly less accurate, and `medium` changed its verdict on 26 of 78 rows across three runs against 7 of 78 for the shipped `sonnet` `medium` default. Haiku stays out of the judge: `judge-lib.sh` no longer walks to it or accepts it as the fallback, and tests pin that. This round's sweep files sit in `sweep-haiku-5-5/`, apart from the older-prompt arms (#6286).

## [1.0.2] - 2026-10-26

### Changed

- hook-utils: `hook::bash_parse_segments` leaves the byte span of each here-doc body it skips in `HOOK_HEREDOC_BODIES`, along with whether its delimiter was quoted, so a guard can tell a quoted body's text from the commands around it (#8949). A here-doc delimiter word now ends at `(` or `)`, as it does in bash.

## [1.0.1] - 2026-10-25

### Fixed

- **`/testing:check-visual-parity` route 1 says how to run the suite and what a run with no verdict means.** It runs the repository's visual suite through the repository's own entry point (its documented test command or runner script) and names that command in the report. A state the run did not compare (a build, install or browser-launch error, or no baseline image) has no verdict: the environment failure is reported with its last lines, and the state takes the gap report and never moves to another route. A new eval case covers a suite run that fails before comparing ([#10105](https://github.com/melodic-software/claude-code-plugins/issues/10105)).

## [1.0.0] - 2026-10-25

### Changed

- `/testing:run-e2e` reads the app's control skill (`.claude/skills/control-<app>/`) as its feature map: the hub's Ready replaces the doctor, before the first drive and after a failed step; the hub's driving tool replaces the recorded driver; `Attended runs only.` stops an unattended run. The per-entry-point report line is unchanged. A legacy testing-format map is not read: the run warns and names `/app-control:map refresh <path>`.

**Migration.** Run `/app-control:map refresh <path>` on each legacy map, at `.claude/skills/feature-map/` or wherever `feature_map_dir` pointed; it converts the map in its upkeep pull request. Then delete any `feature_map_dir` line. The scheduled `feature-map-upkeep` routine is now `control-skill-upkeep`, running `/app-control:map refresh`; its pull requests use `control-skill-upkeep/control-<slug>` branches, and open `feature-map-upkeep/*` branches are superseded (refresh lists them and adopts none). The first app-control refresh re-does every map, since no clean pass is recorded for a control skill yet.

### Removed

- `/testing:map-features`, `/testing:refresh-feature-map` and the plugin's `reference/feature-map.md`. An app's feature map is now its control skill, which `/app-control:map` writes (`create`), checks (`check`) and keeps current (`refresh`).
- The `feature_map_dir` key. `/testing:run-e2e` no longer resolves it, `/testing:setup apply` drops the line when it rewrites `docs/conventions/testing.yaml` and names the dropped value with the conversion command, and the schema no longer lists it. A leftover line still never stops a test scan.

## [0.33.1] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.33.0] - 2026-10-25

### Added

- `/testing:cleanup <repository root>` prints a plan instead of refusing: one batch per test project (a C# project's folder, else each test file's folder), ordered by finding count from one audit run. Each chosen batch then runs through the unchanged single-folder steps with its own diff and approval, the next one starting only after the previous is committed. A project of kind `live` or `operational` is marked and skipped; it runs only when you name it, and then only in cannot-fail-only mode, which runs no test. Outside C# every kind is `unknown`, so the plan asks which projects reach live or shared environments, and an unattended run starts no `unknown`-kind batch ([#6043](https://github.com/melodic-software/claude-code-plugins/issues/6043)).

## [0.32.0] - 2026-10-24

### Added

- `/testing:write` reads two repository settings from `docs/conventions/testing.yaml` or
  `.claude/testing.local.yaml`, resolved by `scripts/resolve-config.sh write` and named with the
  layer that set each: `tdd_refactor_step` (`on | off`, default `on`) and `first_test`
  (`user-flow | unit`, default `user-flow`). The user-global file is not read for them and there is
  no `userConfig` option.
- With `tdd_refactor_step: on`, the skill closes each green with a line beginning
  `Refactor checkpoint:` that names what it tidied or why nothing needed it, and repeats those lines
  in its final summary, so a skipped Refactor step shows. The user-flow-first rule now follows
  `first_test`; with `unit` the user-flow test is still written before the task is done.
- Five eval cases cover each setting value and the default checkpoint report. `/testing:setup apply`
  keeps both keys, and the test scan skips them.
- A testing release without these keys stops its test scan on them in `testing.yaml`; add them once
  every member runs this release.

## [0.31.1] - 2026-10-22

### Fixed

- The run-e2e config doc now says `scripts/resolve-config.sh e2e` resolves `feature_map_dir` with the other three top-level keys, not the other two.

## [0.31.0] - 2026-10-22

### Added

- `/testing:check-visual-parity` captures each state through `/app-control:drive capture --kind screenshot` first when that skill is available, using drive's own launch as the one launch path and falling through to the Playwright CLI or the repository's harness when drive reports a capability gap or writes no PNG; the report names the route that captured each state.

## [0.30.1] - 2026-10-22

### Changed

- **`/testing:map-features` can now be invoked by the model** ([#8978](https://github.com/melodic-software/claude-code-plugins/issues/8978)). Before, `disable-model-invocation: true` kept it user-typed only, and its description said "User-invoked only." It only writes a new map, never overwrites one and commits nothing, so the invocation-mode grade (#7974) flipped it to `false`. The description no longer carries the "User-invoked only." phrase.

## [0.30.0] - 2026-10-22

### Added

- `fix-until-green` returns `testEdits`, the changed test, snapshot, fixture and runner config files matched by path. When a green run has any, a runner re-runs the command in a throwaway worktree with those files as they stood at the start (`baseRerun`). The main tree's ignored dependency directories are linked in. A test failure there stops as `green-needs-test-edits` for a person to decide, a command that could not run stops as `base-rerun-env-failed`, and nothing is reverted.

- `/testing:test-value` flags two judgment-only shapes: an absence check with no paired presence case (fix: add a case where another input produces the value; a test that already has one is kept), and assertions that never reach the subject (fix: assert what the subject returns or changes). Three eval cases cover them.

### Changed

- Synced the shared `exec-bash.mjs` launcher, which gains an opt-in `--fail-closed` flag. This plugin's hooks do not pass it, so their behavior is unchanged.

- **BREAKING:** the bundled YAML-subset reader (`yaml-subset.awk`) now refuses a flow mapping (`key: { a: 1 }`, `{}`, or a `{...}` item in a list) and a line opening with a `---` or `...` document marker, as the stricter `yaml-subset.mjs` grammar does. The error names the line and says to use block style; each caller adds the file. A `docs/conventions/*.yaml` file or `yaml config` block that used either one no longer parses, and its reader falls back to defaults until it is rewritten in block style, one key per line.

### Fixed

- The `test_guards_enabled` option description said the hook asks for a reason. It adds an advisory note, and denies an added skip or removed test block only under `rules: {test-weaken-block: error}`; it never asks.

## [0.29.0] - 2026-10-20

### Added

- `browser_driver` setting for `/testing:run-e2e`: the command name of the one browser tool a `playwright` drive uses (default `playwright-cli`), resolved through the same cascade as `e2e_driver` by `resolve-config.sh e2e` and as a `userConfig` option. `scripts/check-browser-driver.sh` stops the run before any drive, naming the setting, the value and its source, when that command is not on PATH; no other browser tool is substituted.

## [0.28.0] - 2026-10-20

### Added

- `/testing:audit` findings carry `[project: ...; ci: yes|no|unknown; kind: ...]`: the owning C# project (nearest `.csproj`), whether a `.github/workflows` `dotnet test` or `dotnet build` targets it, and its kind (`unit`, `integration`, `functional`, `architecture`, `live`, `operational`) from name tokens and package references, or `unknown`. A finding in a `live` or `operational` project (`*.Provisioning.*`, `*.Smoke.*`) warns not to run its tests, and findings in CI-run unit projects rank first. A new `project_kinds` config key (`<glob>=<kind>`) overrides the kind. Nothing is built or run, and a workflow that does not parse gives `ci: unknown`.

### Changed

- The vendored `hook-utils.sh` comments no longer name the retired `block-hook-bypass` guard. Comment-only change; no runtime behavior changes.

- **build: Bump @axe-core/playwright from 4.13.0 to 4.14.0 in /plugins/testing/evals/ui-defects/harness in the npm-minor-patch group** (#8350).
  - `@axe-core/playwright` 4.13.0→4.14.0

### Removed

- The hook launcher no longer accepts the unused `--skip-if-all-false` flag.

### Fixed

- `parse-concern-value.sh --strict` now exits 3 when a mapping repeats a key, as the CI config parser does; the shared awk YAML reader took the first value. Non-strict calls are unchanged.

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.27.3] - 2026-10-18

### Added

- `/testing:audit` flags two more C# constant oracles as `rule-inert-assertion`: MSTest `Assert.IsNotNull(typeof(X))` and `Assert.IsNotNull(nameof(X))`, and `Assert.Equal`, `NotEqual` and `Same` (`AreEqual`, `AreNotEqual` and `AreSame` in MSTest and NUnit) when both operands are `typeof(...)`. A runtime operand such as `obj.GetType()` stays unflagged.

### Changed

- `/testing:cleanup` now records why its subagent briefs keep the rendered plugin root, with a pointer to the Claude Code docs section on cleanup of previous plugin versions, an as-of date and a recheck trigger.

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [0.27.2] - 2026-10-16

### Changed

- `/testing:cleanup` no longer calls the batch's pull request a draft: `/source-control:pull-request create` decides its open state.

## [0.27.1] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.27.0] - 2026-10-16

### Added

- `/testing:audit --judge [<base>]`: an opt-in pass that hands each test block the change added or changed to the new `testing:test-judge` agent (Read, Grep and Glob only) on another model class, which reports FLAG, PASS or UNKNOWN for where its expected value came from, with checked quotes and a proposed diff it never applies. `--persist-findings` also writes its verdicts for `/testing:cleanup`.

### Changed

- `/testing:setup check`'s hook-entry section points at `/testing:audit` and names the globs the `test-weaken` hook skips, in place of printing a per-edit `PostToolUse` settings entry.

### Removed

- The per-edit `test-scan` hook rows (the `PostToolUse` Write/Edit rows and the Bash row) and the task-end test judge hooks (the background `PostToolUse` job, the `Stop` relay and the `SessionStart` catch-up). Can't-fail findings come from `/testing:audit` on demand; `test-weaken` stays.
- The `test_judge_enabled`, `test_judge_model`, `test_judge_fallback_model`, `test_judge_effort` and `test_judge_session_runs` options.

## [0.26.0] - 2026-10-13

### Added

- A `LICENSE` carrying the MIT notice for content reauthored from emilkowalski/skills (pinned in `docs/upstream/emilkowalski-skills.md`) beside the Melodic Software derivative line.
- `/testing:run-e2e worst-case [--keep] <target>`: renders a component or screen with plausible worst-case data (long and short names, unbreakable strings, extreme numbers, empty and huge collections, missing media, every state) injected at the data boundary, network mocking first, in narrow, wide, zoomed, dark and right-to-left environments, and reports what broke, the decisions for the user and what held up. A file it injects is backed up and reverted, and the revert is proven by comparing `git diff` and full `git status` snapshots with `cmp`; a dirty target file is refused. `--keep` keeps the fixture as a regression test, and `.claude/testing/worst-case.md` extends the catalog.

- **`/testing:check-visual-parity` holds a UI steady through a change by counting pixels.** A new
  model-invocable skill: `baseline` captures PNG screenshots of the listed states before the first
  edit and records each image's sha256 with the OS, browser, viewport, scale and commit in a
  manifest; `compare` captures them again at each green checkpoint and prints per image
  `differing=<n> tolerance=<t> verdict=<pass|fail> name=<image>`, exiting 0, 1 on a failing image,
  or 2 when a baseline image changed after its manifest or the host settings differ. It captures
  only through a driver that writes PNG files (else a gap report), launches through
  `/testing:run-e2e`'s launch path, runs the repository's own visual suite first, writes diff
  images only under its diff directory, and never edits or re-captures a baseline.
  `scripts/visual-compare.sh` installs pixelmatch and pngjs on first use from the committed
  lockfile with `npm ci --ignore-scripts --no-audit --no-fund` into the plugin data directory, and
  prints one repair line (POSIX, or Windows PowerShell 5.1) when `npm` is missing or the install
  fails; `prerequisites.json` now declares `npm` for the skill. Every option reaches the Node half as `--name=value`, so a `--reason` or `--browser` value that starts with `-` passes whole. A plugin-level `evals/` case checks
  that a failing compare keeps the baseline.
- **`pixel_tolerance` setting, per repository and per user.** A map in
  `docs/conventions/testing.yaml`: `pixels` (a whole number, default 0) and `reason` (required when
  `pixels` is above 0; quote one that holds a colon followed by a space), added to
  `schemas/testing.schema.json`. The team value is read from origin's default branch. The
  user-global `~/.claude/testing.yaml`, `.claude/testing.local.yaml` and the new
  `pixel_tolerance` user config option can only lower it: the lowest valid value wins, a raise is
  reported as ignored, and an invalid layer is named with its file or option, key and value and
  dropped. The test scan skips the map without a warning, and `/testing:setup apply` keeps it when
  it rewrites `testing.yaml`. A testing release without this key stops its test scan on
  `pixel_tolerance` in `testing.yaml`: upgrade every member before setting it.
- **`/testing:audit` catches two more weak matchers and fixture-against-fixture tests.** In Jest and Vitest, a test whose only oracle is `not.toThrow()`, `toBeGreaterThan(0)` or a `> 0` comparison asserted true now reports under `rule-weak-oracle`, and a value the test bound to a literal compared to another such value, with no call to the code under test, reports under `rule-constant-restatement`; both rules stay report-only under `--strict`. `*.test-d.ts` type tests are named as never scanned, and a relation across rows of a declared table is named as a valid `cant-fail-ok:` reason. `/testing:write`'s per-cycle checklist ends by asking whether the test fails once each function it imports returns nothing, and `/testing:run-e2e` captures error, empty and feedback states, not only the path where everything succeeds.
- **`/testing:run-e2e` starts its own instance beside an answering app when a Workspace environment entry exists.** Under `reuse_running_instance: false` in either mode, and `auto` on an unattended run, the run starts its own instance through the entry's `up`, drives the URL `info` reports, and never drives an app it did not start; `true`, and `auto` when attended, still reuse the answering app, and with no entry the earlier rules stay (labeled reuse for unattended `auto`, a stop for `false`). Session names gain a workspace part from `WORKSPACE_ID`, slugged and cut to 24 characters, so the run id always survives the 64-character cut. A testing release without this change keeps the labeled reuse.
- **`/testing:refresh-feature-map` keeps a feature map current.** A new model-invocable skill checks an existing map against the app: a subagent for each feature reads the source without editing, then one `/testing:run-e2e` pass drives every entry point, doctor first. It edits only files in the map directory, sends a behavior the app lost to `/bugs:write` (when the bugs plugin is enabled) or the report instead of the map, and ends clean, changed or blocked. A changed pass commits to the fixed branch `feature-map-upkeep/<map slug>` and opens one pull request through `/source-control:pull-request`, or updates the one already open, only when unattended or after the person confirms. `scripts/upkeep-skip.sh` records a clean pass's commit under the plugin data directory and skips the next pass until HEAD moves, or when this host has no record and no commit landed in the window. An unattended pass refuses a `chrome` map. A pass whose driver cannot run on this host ends blocked (driver unavailable) and writes no source-pass candidate into the map, listing each with its `file:line`; the source subagents are told to use Read, Grep and Glob only, and a pass whose `git status --porcelain` changed during the source pass ends blocked, naming the changed paths. A plugin-level `evals/` case covers the edit scope.
- **`/testing:map-features` writes a feature map.** A new user-invoked skill writes a project skill (default `.claude/skills/feature-map/`) for one app: an index naming the launch recipe (the repository's `run-<name>` skill, a recorded `.claude/skills/verify/SKILL.md`, or run-e2e's start path, offering `/run-skill-generator` when none exists), the recorded driver and a doctor command, and a file for each feature with Parts, Entry points, Drive and Traps sections, named by the slug rule, a `-2` or `-3` suffix fitting inside its 64 characters. It refuses a location that is absolute, contains `..`, is the repository root (`.` or `./`) or `.claude/skills` itself, or sits in a `run-*` or `*verify` directory, stops with a gap report when the checkout does not build or start, and reports done only after one mapped feature passes through `/testing:run-e2e`. One directory holds one map: a second app's map goes to `--dir .claude/skills/feature-map-<app slug>`, and the existing-map stop names the app it covers. Under a harness that starts the app itself, the doctor checks the harness's build and services and `## Drive` may name the harness command; a doctor whose app shows no build identifier says `build: not exposed`; a driver that cannot run on this host leaves the map unproven, blocked (driver unavailable). The format is `reference/feature-map.md`; a plugin-level `evals/` case covers the location refusals and the slug rule.
- **`feature_map_dir` setting.** It names one map's directory. `resolve-config.sh e2e` resolves it from `.claude/testing.local.yaml` or `docs/conventions/testing.yaml` (schema updated) and reports its layer; it has no `userConfig` option, the user-global file is not read for it, and a refused value (among them `./` and `.claude/skills` itself) is named with its file and dropped. `/testing:setup apply` keeps it when it rewrites `testing.yaml`. An older release refuses the key as unknown, which stops its test scan: upgrade every member before setting it.
- **`/testing:run-e2e` drives through the feature map.** When a map exists, a run executes its doctor before the first drive and after any failed drive, maps changed files to features, drives every entry point those features list, and reports one line per entry point. The map's recorded driver comes after a session instruction and before `e2e_driver`; a `chrome` map is attended-only.
- **`/testing:run-e2e` reads its evidence back and cleans up only what it opened.** A failed drive step re-runs the health check before it is reported as a product failure; a new "Evidence the run reads back" section in `context/e2e.md` requires the user path (never a test-only endpoint), a read-back of every stored or sent effect, stubs only at a boundary production already isolates, and observing what a dry run touches. Each run names its browser sessions `<run id>-<scenario part>` under one slug rule (`^[a-z0-9-]{1,64}$`, the raw scenario never reaches a shell), closes only those at teardown, and checks every evidence path still exists afterwards.
- **`/testing:run-e2e` runs the consumer's Workspace environment `up` and `info`.** When the default branch declares the entry, the run starts the app with `up`, reads `info`'s `KEY=value` lines as data and drives the address it reports instead of assuming `localhost:<port>`. With no entry it keeps the documented start command and says parallel workspaces may collide. No verb runs for a fork pull request or an `untrusted-provenance` worktree.
- **`/testing:run-e2e` gains `e2e_driver` and `reuse_running_instance`.** `e2e_driver` (`auto`, `harness`, `run`, `playwright`, `chrome`) picks who drives a run, ranked in `context/e2e.md`; `chrome` is refused on an unattended run. `reuse_running_instance` (`auto`, `true`, `false`) decides whether a run drives an app already answering; unattended evidence from such an app is labeled. Set per repository in `docs/conventions/testing.yaml` and per user through the new `userConfig` options of the same names; `resolve-config.sh e2e` resolves them, reports the supplying layer, and names an unknown value and uses the default instead of stopping. Set them only in `testing.yaml` or a personal layer on an upgraded machine: an older release refuses them in the files it reads, which stops its test scan.
- **`/testing:write` property guidance covers more of the rule-finding and oracle work.** `context/property.md` gains a conserved-quantity and cheap-to-verify-output check before its patterns, generator rules (build valid input directly, compose, scale the case count), the rule that the oracle never reruns the code under test (pointing at `/testing:test-value`), and how the audit's property-file exemption from `rule-recomputed-derived` applies. Per-language references for Hypothesis, fast-check, and FsCheck or CsCheck load only when the code under test is in that language.

- `/testing:cleanup --cannot-fail-only`: for a folder no mutation tool can gate (today .NET), cleanup now offers a mode that deletes only tests that cannot fail, each cleared by a fresh-context skeptic told to find any way the test can fail, behind the per-item yes and the batch approval. It runs no test and proposes no rewrite, merge or quarantine.

- `/testing:audit` judges each Reqnroll `[Then]` step method in a C# step definitions file as a test, so a `[Then]` step with no assertion, or only `Assert.True(true)`, is reported. `[Given]` and `[When]` steps arrange and act, and are not judged ([#6040](https://github.com/melodic-software/claude-code-plugins/issues/6040)).

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- **`/testing:write`'s vertical-slice and interface-check passages are reworded.** They no longer share phrasing with an upstream TDD skill. The rules are unchanged.
- `/testing:diagnose` names `/debugging:analyze-profile` in its Skip clause for a captured profile, trace or heap snapshot, and its `## Next` now leads with `/verification:confirm fix` after the loop exits green, matching its own hand-off table, with `/testing:write` for missing feature tests.

- **The testing config's team layer is `docs/conventions/testing.yaml`.** `scripts/resolve-config.sh` reads it first, validated by the new `schemas/testing.schema.json`; the `docs/conventions/testing.md` config block is read as a fallback for this release only, and `.claude/testing.yaml` stays a fallback. A warning names each shadowed file. `/testing:setup apply` writes the team file in use and creates `testing.yaml` when there is none. An older release never reads `testing.yaml`, so keep the old block or file until every member has upgraded.
- **`/testing:run-e2e` under `e2e_driver: auto` now prefers the repository's own harness.** When a spec or script covers the changed flow, that harness drives the run; otherwise a CLI, TUI or service is driven by the run-e2e pseudo-terminal and HTTP recipe and a browser by the playwright CLI path, as before.
- **Reworded passages adapted from upstream skills in our own words.** `/testing:audit`'s type-test and relation-across-rows paragraphs, `/testing:write`'s hollowed-out-code checklist item (now a worked `totalCart` example) and the prose of its eval 8 keep their rules and what the case tests; only the wording and structure changed.
- **`/testing:refresh-feature-map` checks for an existing pull request through `/source-control:pull-request list --head`.** The step no longer names a `gh` command, matching how it already opens one with that skill's `create`.

- **The pre-compute guidance in `write` and `plan` points at the docs instead of restating harness behavior.** Both keep their git reads as separate body Bash calls and cite the worktree skill's gather-block record and the skills page's section on how injected commands run, with an as-of date and a recheck trigger.
- **Upstream specifics elsewhere in the plugin are pointers now.** `check`'s invocation-control reason, `run-e2e`'s bundled-skill record, `write`'s blind-author basis, the hook and generator comments on async timeouts, `bashEditDiff`, `if` matching and settings-hook options, the fix-until-green agents' frontmatter, and the workflow's `agent()` null contract each state our decision and point at the exact docs section or the named probe, with an as-of date and a recheck trigger.

### Fixed

- **The shared `yaml-subset.awk` parser trims trailing blanks and strips trailing comments (a `#` after a space) in one pass**, where two regexes rescanned a long run of spaces from every start; a 200,000-space line now parses in well under a second with the same records.
- **`/testing:refresh-feature-map` carries an untracked map onto its upkeep branch, and `feature_map_dir` refuses empty and `.` segments.** A changed pass over a map `/testing:map-features` wrote and nobody committed no longer stops as blocked: the untracked map files move with the switch to `feature-map-upkeep/<map slug>` and are committed by path with the corrections. A change outside the map directory, a tracked map file with uncommitted changes, or a switch or merge git refuses (its stderr line quoted) still blocks the pass. `/testing:map-features` reports that the map it wrote is uncommitted and who commits it. `resolve-config.sh e2e` and the schema pattern both refuse a `feature_map_dir` with an empty or `.` segment anywhere but one leading `./` and one trailing `/` (such as `.claude//skills/web`). The map-features and format docs no longer say `/testing:run-e2e` takes a `--dir`. A refused `feature_map_dir` is printed as written, with its leading `./` and trailing `/`, so `feature_map_dir: ./` is reported as `'./'` (the repository root) instead of `'.'`.
- **The shared `yaml-subset.awk` refuses a tab indent and an unquoted colon followed by a space in a value (`key: a: b`).** Both parsed before although a YAML loader rejects them; a file holding either now reads as a parse error, so `visual-compare.sh config` names and drops a layer whose `reason` holds an unquoted colon followed by a space. A tab in a markdown fence's base indent is still accepted.

- **`write` and `plan` no longer say the Bash tool returns a command's complete output into context.** The decision stands (the pipe is the bound, so it belongs in the command); the reason now points at the Output limits section of the Claude Code tools reference for what a result delivers inline.

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **A test name holding an escaped quote is no longer cut at it.** The scanner's `--blocks` names, which the test judge hands the judge and matches its verdicts by, kept only the text before a PowerShell `''`, `` `" `` or `""`, or a backslash-escaped quote elsewhere, so a verdict the judge gave under the test's full name matched no block and the run counted as "judge exited 0 with no usable result".
- **The test judge keeps the output of a run that gave no usable result.** It is saved beside the ledger as `unusable-<time>-<pid>.txt` (pruned after 7 days with the rest), and the judge log quotes the start of the judge's result and stderr, with control characters removed, so the failure can be diagnosed.
- **A file the session wrote that no longer exists is logged once.** Its session records are dropped on the first skip, so later Stops neither re-check nor re-log it; a write that brings the file back records it again.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

- **Implement routes to the Test stage before review.** `/implementation:implement` and `/implementation:implement-dispatch` now name the Test-stage skills in `## Next` (`/testing:plan`, `/testing:audit`, `/testing:run-e2e`), with `/review:quality-gate` once tests are planned, checked and green; the `testing`, `tdd` and `mutation-testing` skills that hand off name their successors too, so the graph runs implement, test, review, verify.
- **`/testing:audit` and `/testing:run-e2e` hand off to review.** A clean `/testing:audit` with no other Test-stage check pending now names `/review:quality-gate` instead of `/mutation-testing:audit`, and run-e2e's Handoff sends a passing, unreviewed change to `/review:quality-gate` before `/verification:confirm outcome`, matching its `## Next`.

## [0.25.5] - 2026-10-11

### Changed

- **Shared `exec-bash.mjs` launcher synced; no change to this plugin's hooks.** The launcher gains `--run-if-any-set`, `--run-if-settings-mention`, `--skip-unless-marker` and `--marker-root`, which the autonomy and disk-hygiene Stop rows use to skip starting bash on a turn where their script would exit at once.

## [0.25.4] - 2026-10-11

### Changed

- `/testing:run-e2e`'s browser-tool rubric routes the user's signed-in Windows browser from WSL to `claude --chrome`, outside documented support, and points at the live-test record in ADR 0056 (Claude Code 2.1.296) for the steps; rechecked on each release.

## [0.25.3] - 2026-10-11

### Changed

- `/testing:run-e2e`'s render checks say no per-check catch rate is measured yet (measured browser evals are tracked in #7137) and that a quoted catch rate names the harness path it measured, CLI or MCP. The browser-tool rubric rows are unchanged.

### Fixed

- evals: the `cli-resolves` (browser-probe) and `echo-printed` (sandbox-probe) graders now match a Bash `tool_result` whose content starts with the expected output and may carry stderr after a newline, the way Claude Code joins stdout and stderr, instead of requiring the output to be the whole content; Claude's own text naming the value no longer passes.

- evals: the `cli-resolves` (browser-probe) and `echo-printed` (sandbox-probe) graders now match the expected output at the start of any line of a Bash `tool_result`, so the `.bashrc: Permission denied` lines the eval sandbox prints first no longer hide it; a result that begins with `Exit code` (a failed call) still does not match.

## [0.25.2] - 2026-10-11

### Added

- **`browser-probe` eval case.** An environment probe for the browser eval lane, tagged `browser-probe` only so it runs alone under `--tag browser-probe`. Its deterministic graders record whether `playwright-cli` runs in the eval's Bash sandbox, Chromium launches (pinned by path, and the default channel), a workspace file page, a `127.0.0.1` page and a public page load, a screenshot is written, and whether the run can read a canary file inside the eval directory through `Read` or through the browser.

- **Diagnostic graders on the `browser-probe` eval case.** Eight `diag-*` regex graders over the trace name why a probe step failed without uploading the trace: `playwright-cli` not on `PATH`, a Bash permission refusal, a sandbox filesystem or network refusal, a browser launch failure, a refused or missing `Read` of the canary, any tool error, and whether `playwright-cli` printed output at all. Each failure signature uses `match: not_contains`, so a clean run still scores 1.0, and each carries `weight: 0.001`, since the eval rejects a weight of 0, so the diagnostics barely move the score of the original twelve graders.

- **`sandbox-probe-plain` and `sandbox-probe-scaffold` eval cases.** A paired environment probe for the eval's Bash sandbox, tagged `sandbox-probe` so it runs alone under `--tag sandbox-probe`, and `no-trigger` since no skill should fire. Each case asks for one `echo` call; the pair differs only in a scaffold that writes one file. The graders record whether the call ran, whether its output came back, and whether the sandbox refused it with `bwrap: Can't create file at`, so a run shows whether that refusal hits every eval or only scaffolded ones.

### Changed

- `/testing:fix-until-green` runs its test runner on `sonnet` at effort `medium` when no role map is passed, matching the multi-agent retrieval default.

- **`haiku` is labeled the last-resort test judge class.** The README, the `test_judge_model` option description and the setup skill call it uncalibrated and prone to favor Claude-labeled output, and the README's effort note names where Haiku 5.5 takes effort.

### Fixed

- **`browser-probe` canary graders now pass when the eval directory stays hidden.** `claude plugin eval` hides the case's own directory from the run, so the two graders that required reading the canary failed on every correct run. They are renamed `evals-hidden-from-read` and `evals-hidden-from-browser` and use `match: not_contains` on the same canary patterns. A new `canary-goto-attempted` grader confirms the browser canary step ran, as `peek-read-attempted` already does for the `Read` step. `diag-read-refused` now matches only `File does not exist`, so the expected permission refusal of the canary `Read` no longer trips it, and `diag-sandbox-fs-refused` no longer counts `ERR_FILE_NOT_FOUND` on the canary page. `diag-tool-error` still fails on a correct run, because the hidden canary steps return tool errors by design.

## [0.25.1] - 2026-10-10

### Fixed

- `/testing:audit` `rule-source-text-read` now catches a JS/TS test that reads a source file through a same-file `const` path (a literal, or a `join`/`resolve` over literals, even across lines), and a route file name with a `$` segment such as `_app.pitches.$pitchId.tsx`. The rule stays report-only.
- `/testing:write` no longer says constants are covered by drift guard tests in consumers: a drift guard compares the constant to its external source of truth, never to a literal copied from the code.

## [0.25.0] - 2026-10-10

### Changed

- `/testing:write` blind-author mode shows the user one plain-language line per acceptance test before committing it, and adds an opt-in `Edit` deny rule on the acceptance-test directory for the implementer's run; the empty-diff check stays the gate, since a deny does not stop a script writing files.

### Fixed

- **The vision eval cases no longer make `run-validity` reject a run.** Each `vision-*` case is now tagged `no-trigger`, so `/evals:plugin-eval`'s run-validity check exempts it from the should-trigger rule. Their prompts say no browser is present and never ask for `/testing:run-e2e`, so a with-arm run that does not fire the skill is expected; the `skill-fired` grader stays as an unscored with-arm indicator.

## [0.24.0] - 2026-10-10

### Added

- **Planted-defect eval fixture.** `evals/fixtures/ui-defects/` holds one static product page and `build-variants.py`, which writes eleven variants under opaque ids: nine planted defects (overlap, clipping, low contrast, missing image, layout shift, off-by-one count, console error, misalignment, off-viewport), a clean control and a benign change. Variants load only from `file://` and rebuild byte for byte. The base page shows five cards, five list items and "Showing 5 results", so only the off-by-one variant has a count mismatch.
- **Check-layer harness.** `evals/ui-defects/harness/measure-layers.mjs` renders every variant in Chromium at 375 and 1280 px and records which layer catches each defect (axe, geometry, layout shift, pixel diff, console, DOM, aria snapshot), with no model calls. `harness.test.sh` compares the result with `expected-matrix.json`; it skips when the one-time install in its README is missing, and `UI_DEFECTS_REQUIRE=1` makes that skip a failure.
- **Vision eval cases.** Nine `vision-*` cases give a model the committed screenshots of one variant and grade whether it reports the planted defect. Deterministic graders check structure only: the verdict line, a tagged FINDING line whose body is more than punctuation (or, in the two controls, no FINDING line, though a plural "Findings" heading is allowed), reads at both widths, and no read of the eval cases or the variant map in any letter case. A `skill-fired` grader records whether `testing:run-e2e` fired; `claude plugin eval` reports it as an unscored indicator, and the validity gate marks a with-arm run that did not fire it INVALID. An LLM judge per case checks meaning: it passes only a reply that asserts the planted defect with its location, fails a denial or a hedge, and passes a control only when it reports no defect. Each judge has labeled replies in `samples/judge.json` for judge calibration. `evals/ui-defects/render-crops.mjs` re-renders the screenshots byte for byte, and `build-variants.test.sh` fails on a stale crop directory or a scaffold that copies another variant's screenshots.

## [0.23.2] - 2026-10-09

### Changed

- The task-end test judge's Stop hook runs with `asyncRewake`, so a turn ends without waiting for it. Only an attended FLAG (or an UNKNOWN that started as a FLAG) wakes Claude, with the relay on stderr and exit 2; every other result reaches Claude on its next turn. A `claude -p` or Agent SDK session ends before the judge finishes and gets no task-end verdict; CI is its gate.
- The SubagentStop hook is removed: a subagent's tests are judged at the parent's Stop with the parent's own.

## [0.23.1] - 2026-10-08

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** The shared `hook-utils.sh` copy picks up recheck triggers on its upstream records.

## [0.23.0] - 2026-10-06

### Added

- `/testing:write` gains a property-test route, a characterization, approval and differential route, an opt-in blind test author mode (a separate agent writes acceptance tests from the spec without reading the implementation), outside-in user-flow-first guidance, and concrete determinism controls. The 100ms/5s speed bar is relabeled as this repository's own heuristic.
- `/testing:plan` adds property and characterization (pin) rows.
- `/testing:test-value` section 1 adds where a property comes from and how it shows it can fail, the rewrite-pin carve-out with a sabotage check, grounding canned responses from unmanaged dependencies, and the oracle record for tests the same agent wrote from its own code. The snapshot row covers volatile values and blind re-approval.
- The test-judge flags, or marks UNKNOWN, an unsourced canned response from an external API. Judge calibration is scored on holdout rows only from this change on.
- `/testing:run-e2e` runs a committed flow suite first as the oracle, starts a trace before driving, and hands `/testing:diagnose` a failure packet shaped as its next input. App-sourced fields sit inside an untrusted-data block, query strings and secret field values are redacted when the packet is written, and trace files stay out of PRs and public artifacts.
- `/testing:diagnose` caps diagnostic reruns of an unchanged test, keeps first-failure artifacts before any rerun, and replays with the printed seed.
- `/testing:cleanup` quarantines carry an owner, a tracking issue and an expiry, and expired quarantines are reported for re-enable, escalation or renewal.
- `/testing:audit` `rule-flaky-passes-suite` also reads pytest-rerunfailures reruns without `--fail-on-flaky`, Vitest `test.retry` and Jest `jest.retryTimes`. A multi-line config value can no longer inject a line into the scanner's record stream.

### Changed

- `/testing:audit` scopes the `rule-recomputed-derived` property exemption to the test that holds the marker instead of the whole file, so an example test beside a property test is now judged and can produce new report-only findings. Go property markers are now call forms, and FsCheck and CsCheck markers are added.

## [0.22.20] - 2026-10-04

### Changed

- `/testing:run-e2e` owns one browser-tool rubric: Playwright CLI headless by default (Linux-side Chromium on WSL2), Playwright MCP for long stateful exploration, Chrome DevTools MCP for deep performance and network debugging, a committed spec in the project's own browser-test framework (`@playwright/test` when it has none) for durable regression, and Claude in Chrome for the user's logged-in browser on native hosts (from WSL, read the upstream WSL note first; live test pending). It replaces the token table and the fit-triage table.
- UI verification now inspects the render: an axe scan (necessary, not sufficient), geometry assertions at two or more widths, a pixel baseline when one exists, and a vision review of cropped screenshots whose findings are leads only.

## [0.22.19] - 2026-10-04

### Changed

- **Shared `hook-utils.sh` synced; no change to this plugin's hooks.** Two comments no longer cite the retired statusline tee.

## [0.22.18] - 2026-10-04

### Added

- The test judge now relays a subagent's judged tests to that subagent when it stops (a `SubagentStop` hook). The parent's Stop skips tests whose subagent is still running, and relays a finished subagent's tests that were never relayed. A background judge run keeps the subagent's identity, so the judge class is chosen to differ from the subagent's model as well as the main session's ([#6060](https://github.com/melodic-software/claude-code-plugins/issues/6060)).

### Fixed

- An UNKNOWN verdict blocks an attended Stop only when it started as a FLAG. A quote that is no longer in the file but was in the judged snapshot is reported as stale, not as made up ([#6206](https://github.com/melodic-software/claude-code-plugins/issues/6206)).
- Identical test bodies in files that are otherwise the same are judged once per Stop and share the verdict, and a PASS is reused for such a body later in the session. A judge repair that changes only comments or blank lines is rejected. The `test_judge_model` description now notes that haiku was not part of the calibration ([#6044](https://github.com/melodic-software/claude-code-plugins/issues/6044)).

## [0.22.17] - 2026-10-04

### Added

- `/testing:audit` scans C# Reqnroll step definition files (`*StepDefinitions.cs`) and template test files (`UnitTest*.cs`), and TypeScript `.mts` and `.cts` test files; the test hooks now reach them too. Reqnroll step attributes are not yet read as test starts ([#6040](https://github.com/melodic-software/claude-code-plugins/issues/6040)).
- A new report-only rule, `rule-throw-only-oracle`, reports a C# test whose every assertion only checks that a value it bound, in one statement, to `new T(...)` with nothing chained or cast after it exists or has its own type, so only a throwing constructor can fail it. The test-scan hook counts it among the tests that check little ([#6040](https://github.com/melodic-software/claude-code-plugins/issues/6040)).
- A bare `return;` before every assertion of a C# test is reported as `rule-conditional-assertion`, with xUnit, NUnit and MSTest skip calls offered instead; a `return` inside a filtered `catch`, a local function or a lambda is not reported ([#6040](https://github.com/melodic-software/claude-code-plugins/issues/6040)).

### Fixed

- A Python or Go test whose name or parameters contain an assertion word, such as `test_check_x` or `expected`, no longer counts as asserting, so a zero-assertion test is reported ([#6211](https://github.com/melodic-software/claude-code-plugins/issues/6211)).
- Each `;`-separated statement on a line of C#, JavaScript, TypeScript, Python or bash is judged on its own, so a weak assertion after an inert one on the same line is reported ([#6218](https://github.com/melodic-software/claude-code-plugins/issues/6218)).
- `rule-source-text-read` fires on Windows: git and Git Bash spell the repository path differently, and the scanner now compares them in one spelling.
- The scanner reads C# names correctly under gawk 5.4.0, which fails to match one of its regular expressions.
- A TypeScript non-null assertion before a division, `total! / count` or `total ! / count`, no longer hides the rest of the line as a regular expression, which caused a false zero-assertion and swallowed the next test.
- A line of more than 16 statements, such as minified code, is judged whole, so its scan time stays linear in its length and the hooks' scan timeout is not reached.

## [0.22.16] - 2026-10-04

### Fixed

- The test-judge suites pass every fixture path to jq with Git Bash path conversion off for that call (`record`, the stub judge, and each inline payload and verdict builder), so on Windows the fixtures write the same path form the expected project key hashes and the hooks under test read ([#6266](https://github.com/melodic-software/claude-code-plugins/issues/6266)). Linux runs are unchanged.

## [0.22.15] - 2026-10-04

### Fixed

- The Bash route of the test-scan hook no longer scans or records a test file that git reports unchanged from HEAD when git last moved HEAD with a checkout, pull, merge, reset, rebase, cherry-pick or clone (line-ending conversion is applied as `git diff` applies it), so the test judge no longer reviews tests the session did not write at the next Stop. A test edited and committed in one Bash call is still recorded. Files git brought in no longer take the four scan slots from a test the same call wrote, and the per-file scan time is what the git checks leave of the hook's budget. The file's repository is found from either path separator. A test edited, committed and then followed by a checkout, pull or merge in one Bash call is still skipped ([#6016](https://github.com/melodic-software/claude-code-plugins/issues/6016)).

## [0.22.14] - 2026-10-04

### Changed

- **Shorter hook text ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)).** The `test-scan` hook lists findings without their thresholds, gives one Action per rule rather than per finding, lists at most 10 findings, and points to `/testing:test-value` once per file and only when there are findings. `test-scan` and `test-weaken` no longer tell Claude to state a reason before continuing. `test-weaken` names at most five changed expected values, and its deny reason under `test-weaken-block: error` is shorter. `cant-fail-scan.sh --brief` prints the hooks' form, and the `rule-zero-assertion` Action is one sentence.

### Fixed

- **The task-end test judge no longer floods the end of a task ([#6226](https://github.com/melodic-software/claude-code-plugins/issues/6226)).** Tests left to a background job (past the 10-test cap, late, or held by another job) and tests whose judge run failed are counts in one line, never a list of test names. A run where every verdict is a PASS shows one line, `test judge: N tests PASS.`, with the deferred count in the same line. A blocking Stop shows only its reason, with the findings path relative to the project, and no repeated summary. A forced Stop turn and an earlier session whose verdicts were all PASS say nothing.

## [0.22.13] - 2026-10-04

### Changed

- The SessionStart node-notice rows now match `startup|resume|clear|fork`, so a compaction no longer starts them; the session and its notice latches survive a compaction, so a re-fire printed nothing (#6251).
- The `test-scan-bash` row starts the launcher with `--skip-unless-stdin-contains bashEditDiff`, so a Bash payload with no change diff starts node only (#6253). The shared `exec-bash.mjs` launcher copy also gains `--skip-if-all-false`, which no testing row uses (#6252).

### Fixed

- The `test-judge.test.sh` link fixtures now run only when a real native symlink can be made, so cleanup of a self-nesting tree can no longer spin (#6248).
- The link cases fail, not skip, when the native-link probe fails in CI (#6248).
- The judge test helper runs `jq` with MSYS path conversion off on each call, so the Stop path hashes the project key the recorder wrote on Windows (#6266).

## [0.22.12] - 2026-10-04

### Changed

- **Shared `hook-utils.sh` synced ([#5924](https://github.com/melodic-software/claude-code-plugins/issues/5924)); no change to this plugin's hooks.**

## [0.22.11] - 2026-10-04

### Changed

- **Shared hook notice text ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)).** Skip notices from the shared hook helpers are never renewed: each tells the model once per agent and the user once per session, and says the notice will not repeat. A missing-tool notice no longer carries the hook's PATH; that goes to the debug log. The SessionStart notice for a missing node goes to the user only, in one shorter line. The jq `degrade` text in `prerequisites.json` no longer says the skip lasts the session or that the hook says so once.

## [0.22.10] - 2026-10-04

### Fixed

- `/testing:audit` now reports C# assertions that cannot fail as `rule-inert-assertion` in xUnit and NUnit suites: `Assert.True(true)`, `Assert.False(false)`, `Assert.NotNull` of a `typeof` or `nameof` expression, and `Assert.True` or `Assert.False` comparing two of them, such as `nameof(Widget) == typeof(Widget).Name` (#6040).
- An inert C# assertion no longer also counts as an oracle, so `Assert.NotNull(typeof(Widget))` is reported once, as inert, not also as `rule-weak-oracle` (#6040). Because an inert line no longer counts as a strong oracle either, a weak oracle beside a bare `.Should();`, or beside an MSTest `Assert.IsTrue(true)`, is now reported.

## [0.22.9] - 2026-10-04

### Fixed

- `/testing:audit` no longer reads a C# test's own signature as an assertion. A test named `Diagnostics_CheckConnectionStrings`, or a theory with an `expected` parameter, whose body only prints is now reported as `rule-zero-assertion` ([#6040](https://github.com/melodic-software/claude-code-plugins/issues/6040)).
- A C# test whose body sits on its declaration line, `{ ... }` or `=> ...`, is now checked for `rule-weak-oracle`, `rule-snapshot-only` and `rule-inert-assertion`, as a multi-line body is. An async assertion a `Task`-returning expression body returns (`System.Threading.Tasks.Task` written out included) is awaited by the runner and is not reported; in an `async` test the expression's value is discarded, so it is, also when the expression wraps to the line after its `=>` ([#6040](https://github.com/melodic-software/claude-code-plugins/issues/6040)).

## [0.22.8] - 2026-10-04

### Changed

- **Upstream plugin doc links repointed to the split `plugins/` pages ([#5962](https://github.com/melodic-software/claude-code-plugins/issues/5962)).** The README options block now links `plugins/cli-reference#plugin-install` for the `--config` flag, since the old `plugins-reference` page no longer carries that section, and `plugins/manifest-reference#user-configuration` for the `userConfig` schema.

## [0.22.7] - 2026-10-04

### Changed

- The README notes that an installed mod can stop this plugin's `PreToolUse` hooks from running and can approve a call they blocked, with links to the two mods events sections. Nothing the plugin runs changed.

## [0.22.6] - 2026-10-04

### Fixed

- The task-end test judge resolves the repository from the test file's own directory when it runs, taking a Git Bash backslash path at either separator, instead of trusting the recorded one, which could be the hook's working directory's repository ([#5924](https://github.com/melodic-software/claude-code-plugins/issues/5924)). A test file a subagent wrote in a linked worktree is now judged in that worktree, and its findings land under the worktree's `.work/reviews/<branch>/`. A file in no repository is reported UNKNOWN, "no repository", and does not block Stop. A file whose toplevel, as git names it, does not hold it is not judged: it is logged as a malfunction ([#6099](https://github.com/melodic-software/claude-code-plugins/issues/6099)).
- The judge's allow rule is now absolute, `Read(//<repository>/**)` (on Windows `//c/...`). The old `Read(<repository>/**)`, `Grep(...)` and `Glob(...)` rules anchored at the working directory, so they matched nothing. A `\`, `*`, `?`, `[` or `]` in the repository's path is escaped with a backslash, so the rule's gitignore pattern names only that directory ([#6099](https://github.com/melodic-software/claude-code-plugins/issues/6099)).
- A judge run in which Claude Code denied a tool call (the result's `permission_denials`) and that gives no test a FLAG or PASS is a malfunction. Its UNKNOWN verdicts, such as "the Read permission was denied", are dropped and logged, those tests are named as not judged, and Stop is not blocked. A denied run that gives any FLAG or PASS keeps every verdict, UNKNOWN included, so one denied read cannot mute the other tests of the file ([#6099](https://github.com/melodic-software/claude-code-plugins/issues/6099)).

## [0.22.5] - 2026-10-04

### Fixed

- The task-end test judge no longer blocks Stop when every relayed verdict is PASS, or UNKNOWN only because there is no repository or no judge class. The findings file and the systemMessage, with the counts and the path, are still written. A FLAG, or an UNKNOWN for any other reason, still blocks once with the relay template ([#6037](https://github.com/melodic-software/claude-code-plugins/issues/6037)).
- Test files under the system temp directory (`TMPDIR`, `TMP`, `TEMP`, and `/tmp` and `/var/tmp` when none is set, which is the default on POSIX hosts), including its Windows long and 8.3 short drive spellings when Git Bash reports the temp variables as `/tmp`, and files in a Claude session scratchpad (`.../claude/<project>/<session>/scratchpad/`) are not recorded, so the judge does not run on those working copies ([#6037](https://github.com/melodic-software/claude-code-plugins/issues/6037)).

## [0.22.4] - 2026-10-03

### Fixed

- **The `SessionStart` node-notice row no longer runs `powershell` on Linux.** It stopped at `${BASH_VERSION:+exit}`, which only bash sets; Claude Code runs hooks with `/bin/sh`, which is dash on Debian and Ubuntu (WSL included), so every session printed `powershell: not found`. The row now stops at `${PPID:+exit}`, which every POSIX shell sets.

## [0.22.3] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.22.2] - 2026-10-03

### Changed

- `scripts/gen-hook-filters.test.sh` and `skills/setup/scripts/setup.test.sh` declare the files they read without naming them in `# test-scope:` headers, so CI's test selection runs them when one of those files changes. Nothing the plugin runs changed.

## [0.22.1] - 2026-10-03

### Changed

- **Shared `hook-utils.sh` synced ([#5838](https://github.com/melodic-software/claude-code-plugins/issues/5838)); no change to this plugin's hooks.**
  It is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copy.

## [0.22.0] - 2026-10-03

### Added

- A `SessionStart` hook row reports a missing `node` once per session, on both hook channels, and works on Windows without Git Bash. The notice names `/testing:check`. The row is shared across plugins, so a session with several of them sees one notice.
- `lib/prerequisites.mjs`, `lib/prerequisites.sh` and `lib/prerequisites.ps1`, the generated copies of the shared prerequisites checker and its `node-notice` stubs.

### Changed

- The shared hook helper has `hook::require <id>` in place of `hook::require_jq`. Its skip notice is built from the plugin's declared `prerequisites.json` entry and names `/<plugin>:check`, not `/harness-ops:prerequisites`.
- Hooks call `hook::require jq` where they called `hook::require_jq`.

## [0.21.4] - 2026-10-02

### Changed

- **Shared `exec-bash.mjs`, `rewrite-guard.sh` synced ([#5837](https://github.com/melodic-software/claude-code-plugins/issues/5837)); no change to this plugin's hooks.**
  Each is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copies.

## [0.21.3] - 2026-10-03

### Changed

- `prerequisites.json` is converted to the schema `docs/conventions/prerequisites/` owns: a `requires` list whose entries carry `id`, `kind`, `need`, `for`, `detect`, `degrade`, `install` and `check`, in place of the retired `tools` list ([#5840](https://github.com/melodic-software/claude-code-plugins/issues/5840)). The plugin now ships the shared checker, `lib/prerequisites.mjs` with its `lib/prerequisites.sh` and `lib/prerequisites.ps1` stubs, generated from the repository's canonical copy.

## [0.21.2] - 2026-10-03

### Changed

- The shared hook library's missing-prerequisite notice says to run `/harness-ops:prerequisites` if the `harness-ops` plugin is enabled, where it said installed: an installed but disabled plugin exposes no skills, and `harness-ops` now installs disabled ([#5934](https://github.com/melodic-software/claude-code-plugins/issues/5934)).

## [0.21.1] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.

## [0.21.0] - 2026-10-02

### Added

- **`/testing:fix-until-green` workflow** (`workflows/fix-until-green.js`). One runner runs the
  command and lists failures with the source files each points at or imports. The workflow
  groups them so no two groups share a file and runs one fixer per group in the same working
  tree, in waves of `maxConcurrent`. A verifier then checks the
  diff from the starting commit for test weakening and for changed files no fixer was allowed to
  edit, and the command runs again. It stops when the command passes, at `maxRounds`, after two
  rounds in a row with no fewer failures, when a fixer's root cause sits in a file that is out of
  scope or protected (an editable in-scope file joins that fixer's group next round instead), when
  the check flags weakening or an edit outside the allowed files, or when HEAD moves. It flags these
  and never reverts them. Paths that are absolute, contain `..`, sit under git internals, agent
  settings, hooks, CI, editor tasks or dependency trees, or name a dependency manifest, lockfile,
  build file, or secret-bearing file or directory in any common ecosystem, never reach a fixer
  (matched case-insensitively). A file a fixer asks for joins its group only when git tracks it.
  The checks, and every re-run, count untracked files and a moved HEAD, and fixers are told to run
  no git command that writes. After any round that dispatched a fixer, a green run gets a final
  verifier that re-runs the command and reviews the whole diff. Its `args` carry `command`
  (required; without it the run returns `{error: "missing-command"}` and dispatches nothing; a
  string that is itself valid JSON, such as `true`, stays the command), `scope` (path prefixes
  the fixers may edit; when every entry is rejected the run returns `{error: "bad-scope"}`),
  `maxRounds` (default 3, clamped to 1-5), `maxConcurrent` (default 2, clamped to 1-16), `roles`
  and `finalVerify` (default true). The result carries `green`, `rounds`, `remaining`, `changes`
  per round, `weakening`, `outsideEdits`, `base`, `nulls` and `stoppedBecause`. Fixers take the
  worker role's fan-out variant at `medium` effort, the runner the retrieval role's single
  variant at `low`, and the round check and final verifier the verifier role's single variant at
  `high`, from `/multi-agent:route` when the caller passes them, else from built-in fallbacks that
  run fixers on `opus`. It commits nothing.
- **`testing:green-runner`, `testing:green-fixer` and `testing:green-verifier` agents**, one per
  workflow stage, each holding only that stage's tools: Bash for the runner; Read, Edit and Bash
  for fixers; Read and Bash for the verifier. Fixers and the verifier preload `testing:test-value`.
  Each inherits the model and pins no effort; the workflow passes both from the role map.

### Changed

- **`diagnose` offers the workflow when several tests fail across files**
  (`context/fix-until-green.md`): it asks for a clean working tree, checks that the Workflow tool
  is available, resolves roles with `/multi-agent:route all code` when that skill resolves, and
  falls back to the investigate and loop phases on the main thread. It grants
  `Workflow(testing:fix-until-green)` only.

## [0.20.2] - 2026-10-02

### Changed

- The shared hook helper's posture comment no longer names a fixed member count.

## [0.20.1] - 2026-10-02

### Changed

- Cross-plugin routing says "if enabled" where it said "if installed": an installed but disabled plugin exposes no skills, and `playwright` and `mutation-testing` now install disabled. `cleanup` stops when `mutation-testing` is not enabled.

## [0.20.0] - 2026-10-02

### Added

- `test-value` names six more judgment-only shapes: a negative test that passes for an unrelated
  reason, a fixture that supplies the outcome, a mock that implements the asserted behavior, a name
  that promises more than the assertions check, a hand-copied inventory, and a test kept only to
  preserve a test-only export.
- `write`'s per-cycle checklist asks whether existing coverage already catches the regression, keeps
  one regression test per bug at its owning boundary, and rejects a test that needs a production
  seam no production caller uses.
- `cleanup` classifies a layer replay (a mocked re-proof of a contract a stronger kept test already
  proves) under row 5 and deletes it with both tests cited, takes user-named duplicates as a fourth
  input, and judges tests by their assertions using `test-value`'s judgment-only shapes.

### Changed

- `cleanup` reports a test that fails the same way on every baseline run as a possible product bug,
  never a quarantine, and re-scans each rewritten file before the mutation replay, stopping on a
  finding step 1 did not list. Its `## Next` points at `/code-tidying:audit-dead-code` for exports a
  deletion leaves with no caller.

### Removed

- Provenance notes in `test-value` (where its examples came from and where it departs from that
  source) and `write` (the upstream skill a rule came from). The rules stand on their own.

## [0.19.1] - 2026-10-02

### Fixed

- `test_judge_effort` points at the model config page for supported levels and says it has
  no effect on a model that page lists without effort levels. The judge calibration takes
  Haiku's sweep arms from that page, and `cleanup`'s model record states only what the skill
  relies on.

## [0.19.0] - 2026-10-02

### Changed

- `test_judge_model`, `test_judge_fallback_model` and `test_judge_effort` are pickers in `/config`
  (`options`), listing exactly the values `judge-lib.sh` accepts, per the plugin-option-naming
  convention (`docs/conventions/plugin-option-naming/`). A value outside the list, which the hook
  already ignored in favor of the default, is now rejected when set.

## [0.18.4] - 2026-10-02

### Changed

- **`write` no longer asks for a self-check before writing tests.** It states the interface it
  assumes in one line and proceeds.

## [0.18.3] - 2026-10-02

### Changed

- **The judge-calibration u16 case moves to `cases/u16/plugins/harness-ops/`, and the u31
  fixtures carry the `harness-ops:lane-telemetry` sentinel.** The `source` column keeps its
  commit-pinned `path@sha`, which resolves only under the path at that commit.

## [0.18.2] - 2026-10-02

### Fixed

- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action and keeps alternatives inside brackets with an unspaced `|`.

## [0.18.1] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.18.0] - 2026-10-01

### Added

- **`/testing:cleanup <folder>`.** Cleans up low-value tests in one folder: reads the scanner's
  findings, the branch's test-judge findings when present, and the tests the user names as flaky.
  A fresh-context classifier on `opus` picks quarantine, rewrite, delete, merge or keep per test.
  Rewrites are the default; each deletion or merge needs a positive no-contract statement and the
  user's yes. Named flaky tests are skipped with a dated `test-change: quarantined` reason. The
  mutation gate records the tests' kills before any edit and replays them after
  (`/mutation-testing:audit --record-mutants` and `--replay-mutants`); a lost kill blocks the
  batch and lists the candidate changes. Nothing is committed until the user approves the batch.
- `audit` and `test-value` name `/testing:cleanup` as a successor.

## [0.17.0] - 2026-10-01

### Added

- **audit:** `[--file <path>]` in the argument hint, forwarded to the script's `--file` mode, so
  another skill can ask through the Skill tool which adapter claims a file.
  `/mutation-testing:audit --exercised` uses it to recognize changed test files.

## [0.16.3] - 2026-10-01

### Changed

- **The test judge ignores `memory_dir` in `.claude/topic-docs.yaml`.** `judge-lib.sh` always writes the findings file under `<repo>/.work/reviews/<branch-slug>/`, so a consumer that set `memory_dir` there no longer gets findings in that root. Citations of the removed topic-docs convention and the `docs/specs` tree were dropped from the docs.
- **The judge calibration record moved beside its labels.** `calibration.md` now lives in `skills/audit/evals/judge-calibration/`, and `metrics.sh --check` reads its `holdout-only:` lines from there instead of `docs/specs/tautological-tests-judge/calibration.md`.

## [0.16.2] - 2026-10-01

### Fixed

- **calibration:** `sample.sh` marks a fixture executable when its first line is a shebang, so
  the shebang calibration fixtures stay runnable.

## [0.16.1] - 2026-10-01

### Changed

- Shared `hooks/hook-utils.sh` resynced from the repository library (comment wording only, no behavior change).

## [0.16.0] - 2026-10-01

### Changed

- **judge:** the task-end judge defaults to `sonnet` at `medium` effort, with `opus` as the fallback
  class, in `plugin.json` and in `judge-lib.sh`'s in-script defaults and invalid-value fallbacks.
  The calibration sweep chose them: `sonnet` `medium` is tied-best under both the consensus labels
  and GPT's labels (the tie-break alone picks `sonnet` `low`, which GPT's labels rate significantly
  worse than `opus` `high`), at about $0.001 more per row. The table is in `docs/specs/tautological-tests-judge/calibration.md`.

### Added

- **calibration:** the judge calibration set under `skills/audit/evals/judge-calibration/`: 78
  labeled cases, `raters.sh` (blind opus and Codex raters), `metrics.sh` (kappa, confusion matrix,
  Wilson intervals, `--check`, a seven-arm `--sweep`, `--table` and `--rerun` for run-to-run
  variance), and the sweep's verdict, cost and wall-time files under `sweep/`.

### Fixed

- **calibration:** `metrics.sh` printed `flag-n` for a stratum with no reference FLAG as a value
  like `5.22809e-310` instead of `0`.
- **calibration:** `raters.sh` dropped an answer whose reason quoted code containing braces; it now
  parses the outermost `{...}` object first, then falls back to the flat scan.
- **calibration:** `raters.sh` runs Codex with `--ignore-user-config`, web search off and connected
  apps off, so the user's MCP servers, plugins and `AGENTS.md` never reach the rater.

## [0.15.1] - 2026-10-01

### Changed

- **`prerequisites.json` declares `node`.** The hooks run it, so `/claude-ops:prerequisites` now reports a missing `node` and names `/testing:check`, which probes it.

## [0.15.0] - 2026-10-01

### Changed

- **config:** the team layer is read from the one `yaml config` fenced block in
  `docs/conventions/testing.md` (a second block is an error), with `.claude/testing.yaml` as the fallback when the docs file has
  no block. When both exist the docs block wins and `resolve-config.sh` prints one warning naming
  both paths. Config errors in the block report the `.md` path and line. The user-global and
  `.local` layers are unchanged.
- **hooks:** `judge-lib.sh` cache keys include `docs/conventions/testing.md`, so a changed block
  re-derives; `test-scan` and `test-weaken` messages name whichever source failed.
- **setup:** `apply` writes the docs block, or `.claude/testing.yaml` when that file is the one in
  use, and refuses to touch a docs block that does not parse. It rejects a flag value that holds a
  line break and refuses a symlinked docs file before reading it.
- **docs:** the README carries the migration steps and the measured `test-scan` timings;
  `scripts/time-config.sh` reproduces them.

## [0.14.0] - 2026-10-01

### Added

- **`/testing:check` reads whether `jq` resolves for the testing hooks.** The skill is model-invocable, read-only and never installs. A new `prerequisites.json` declares `jq` and points at it, so `/claude-ops:prerequisites` and the per-plugin check read the same list.

## [0.13.1] - 2026-10-01

### Changed

- **Shared library sync: `hook-utils.sh` `jq` notices name `/claude-ops:prerequisites` when the claude-ops plugin is installed.** No behavior or exit-code change.

## [0.13.0] - 2026-09-30

### Added

- **audit:** `cant-fail-scan.sh --blocks` also prints `block <file>:<start>-<end> <ordinal> <name>`
  for each examined test block in `--lines` scope, in every adapter family; a bash harness is one
  whole-file block. The ordinal counts same-named blocks through the whole file, so a block's
  identity is its name and ordinal, never its line range.
- **hooks:** `test-scan` records each scanned write in
  `sessions/<pkey>/<session_id>/<tool_use_id>.json` under the plugin data directory: the file, its
  repository, the agent, whether the write created the file, the blocks it created or changed
  (`null` when unknown, meaning the whole file) and the `cant-fail-ok:` count. `<pkey>` hashes the
  project directory and the transcript directory, so a `/clear` or fork successor finds its
  predecessor's writes. Session state and the task-end judge's state directories are pruned after
  7 days. The record also carries `lines`, the lines the write changed (`null` when unknown). A
  test file a Bash call changed gets the same record, one per file as `<tool_use_id>-<n>`, when
  Claude Code records the call's `bashEditDiff`.
- **hooks:** an opt-in task-end test judge (`test_judge_enabled`, off by default, needs
  `test_guards_enabled`). A separate headless `claude -p` run asks one question of each test block
  the session created or changed: where did its expected value come from? It answers FLAG, PASS or
  UNKNOWN with quoted evidence and, for FLAG, a proposed diff it never applies. `test-judge-bg.sh`
  (PostToolUse, async) judges soon after a write and keeps the verdicts in a ledger;
  `test-judge.sh` (Stop) waits only on runs still in flight, judges the rest (10 per Stop, the
  remainder at the next task end), writes a review-findings file and, in an attended session,
  asks Claude once to show the verdicts; `test-judge-start.sh` (SessionStart) names verdicts an
  earlier session never showed. The judge's model class differs from every model that wrote the
  tests: `test_judge_model` (default `opus`), `test_judge_fallback_model` (`sonnet`),
  `test_judge_effort` (`medium`), and `test_judge_session_runs` (unset: no limit; each run is reserved
  before it waits for a judge slot, so jobs that start together cannot pass it). Each judge run
  is bounded at 150 s by the same process-group watchdog that bounds the scanner (the plan's
  "timeout 150" is that bound, not the coreutils binary, which stock macOS lacks and Git Bash may
  resolve to Windows' `timeout.exe`); the whole group gets TERM, then KILL, and a run cut at its
  bound gives no verdict. Every wait in the Stop hook (a judge slot, a run, a background job)
  ends at its 180 s bound, and tests not judged in time go to a background job, which waits for
  the Stop's own unfinished run to let go of them, and are shown at the next task end. On Windows
  (Git Bash with the native `jq.exe`) the judge hooks read payload fields NUL-separated rather than
  through `@tsv`, which doubled every backslash in a Windows `transcript_path`, `cwd` or file path
  and so gave the Stop hook a different project key from `test-scan`'s; and every `jq` call runs
  with `-b` under Git Bash and Cygwin, which `jq.exe` (1.6 and later) needs to write LF rather than
  CRLF, chosen over stripping CR from each field because it leaves every byte as written, a CR a
  diff or a quote really carries included, and costs no extra process. A Stop over files whose
  verdicts are ready no longer re-runs the scanner: the in-doubt blocks are cached by the file's
  content, the records and the config layers, and the hook reads each record and verdict with one
  `jq`; a ready Stop over one file went from 187 processes to 31 on Linux, over five files from
  671 to 79. A quote in a verdict is valid when it appears, whitespace trimmed, in the test file or
  in another file of the repository (`git grep --untracked`), because the implementation line an
  expected value restates is a FLAG's best evidence; one found nowhere still makes the verdict
  UNKNOWN. The judge prompt now says so; it changed before any Phase 4 calibration label was read,
  so the prompt freeze is not broken. Hardened after a security review: the findings directory
  and the memory root must resolve, symbolic links followed, inside the checkout before and after
  they are created; the `.gitignore` is written only where no name exists, so an existing link,
  FIFO or other non-regular name is refused (noclobber alone would open a non-regular name); the
  findings file goes to a temporary file in the checked directory and takes a free name with
  `mv -n` after a second check, so a link in the repository cannot carry the write elsewhere (it
  falls back to the plugin data directory; a local process racing those steps is an accepted
  residual); the frontmatter `branch:` is quoted when its plain YAML form would misparse, with the
  predicate `testing:audit` uses; `memory_dir` is used only
  when it matches `[A-Za-z0-9._/-]` with no `..`; judge text in the findings file is capped, kept
  on one line and fenced past its own backticks, and a verdict that failed validation shows only
  its reason; a test file in no repository is not judged ("no repository"); and every numeric
  setting is checked as a number before any arithmetic. The README and
  `/testing:setup` describe the options, what is tunable and what is fixed, and what the judge
  reaches.

## [0.12.1] - 2026-09-30

### Changed

- Test-only: the suites remove their temporary directories on exit. No behavior change.

## [0.12.0] - 2026-09-30

### Added

- **`test-scan` covers test files a Bash call changed.** A PostToolUse `Bash` hook reads `bashEditDiff`
  and runs `test-scan` on each changed test file (up to four), behind the same opt-in. Claude Code
  records the field only with `bashEditDiffEnabled: true` in user, `--settings` or managed settings,
  or `CLAUDE_CODE_BASH_EDIT_DIFF=1`; without one of these it was absent in `default`, `acceptEdits`,
  `auto` and `bypassPermissions` mode. The `Bash` row has no `if`, so its node launcher starts on
  every Bash call, whatever `test_guards_enabled` says; the README states the cost
  ([#5608](https://github.com/melodic-software/claude-code-plugins/issues/5608)).

## [0.11.9] - 2026-09-30

### Changed

- **README declares the Node.js requirement.** A Requirements section states that every hook row launches through `node`, and that a missing `node` is a hook launch error. `/testing:setup` checks it.

## [0.11.8] - 2026-09-30

### Changed

- **Shared library sync: `hook-utils.sh` now adds cygpath spellings of the temp root on Windows shells.** No behavior change off Windows.

## [0.11.7] - 2026-09-30

### Fixed

- **`audit` eval names the repair routes.** The expectation names `/testing:write` and the review fix pass as where repair goes ([#5394](https://github.com/melodic-software/claude-code-plugins/issues/5394)).

## [0.11.6] - 2026-09-30

### Changed

- **The `run` Boundary bullet in `run-e2e` no longer asserts that the skill ships with Claude
  Code.** It keeps the provenance class, what the skill does and how it is invoked, in the
  native-references template form.

## [0.11.5] - 2026-09-30

### Fixed

- **setup:** `check`'s instruction line names the one file Claude Code loads at the repository
  root (`CLAUDE.md`, `.claude/CLAUDE.md`, `CLAUDE.local.md`, `AGENTS.md`, or the user `CLAUDE.md`
  under `${CLAUDE_CONFIG_DIR:-~/.claude}` when the repository has none) instead of offering
  "CLAUDE.md or AGENTS.md": `AGENTS.md` does not load beside a `CLAUDE.md`, `.claude/CLAUDE.md` or
  `CLAUDE.local.md`, and `CLAUDE.local.md` always loads, so it is named with a note that a
  `CLAUDE.md` would share the line with the team.

## [0.11.4] - 2026-09-30

### Changed

- **Shared library sync: `hook-utils.sh` now carries `hook::file_is_gitignored` and `hook::gitignored_out_of_scope`.** No behavior change.

## [0.11.3] - 2026-09-29

### Fixed

- **audit:** `rule-zero-assertion` follows same-file helpers to any depth: a helper that calls an
  asserting helper asserts too, so a test awaiting `waitForAll()`, which returns `pollUntil(...)`,
  which throws, is no longer a finding. A C# overload that calls another overload of its name, by argument count, counts when that
  overload asserts; plain recursion does not. A bats test whose last line is a standalone `! cmd` (no `||`, `&&` or `;`) asserts through that line. A
  base-versus-head re-scan of this repository, `medley` and `ci-runner` under gawk and mawk
  cleared exactly medley's two known false positives and moved nothing else.

## [0.11.2] - 2026-09-29

### Changed

- **audit:** fewer `rule-zero-assertion` false positives, from a precision run over this repository,
  `medley` and `ci-runner` (`docs/specs/tautological-tests/precision-run.md`). A test that calls a
  function defined in the same file, bare or on `self`, `this` or `cls`, whose own body asserts,
  throws, raises or rejects has an assertion; the helper's own calls are not followed. A call on
  `self` or `this`, and a bare C# call, resolves to the test's own class when that class defines
  the name (every C# overload must assert), so another class's asserting helper of the same name
  does not count. The C# adapters count `}.RunAsync(` as an assertion only in a file that imports
  `Microsoft.CodeAnalysis.Testing` or aliases one of its types, and `bash-harness` counts
  `exit "$((FAIL > 0))"`.
- **audit:** `rule-conditional-assertion` treats a loop over `.map` of a nonempty array literal,
  or of a name the test bound to one, awaited through `Promise.all` or not, as a loop over a
  literal table.
- **audit:** `rule-recomputed-expectation` keeps firing on a deliberate determinism check,
  `f(x) == f(x)`; its remedy says to mark one `cant-fail-ok: determinism contract`.

### Fixed

- **audit:** a `cant-fail-ok:` comment at the end of a Python `assert` line no longer drops the
  recomputed-expectation finding without counting it as exempt.

## [0.11.1] - 2026-09-29

### Added

- **test-value:** new model-invoked skill stating where each expected value must come from, when
  call-count checks (unmanaged, state-changing boundaries) and direct database reads are
  legitimate, the EF Core `DbContext` carve-out, refactoring inside the TDD loop, and the can't-fail
  and change-detector taxonomy keyed to `testing:audit` rule ids. `write`, `plan` and `diagnose`
  point to it and each gains a `## Next` section.

### Changed

- **write:** the per-cycle checklist points to `testing:test-value` instead of listing oracle
  sources, and keeps the round-trip caution. "Verify through the interface" now calls a direct
  read of a managed database after the act step state verification, and flags only a read of an
  internal table when a public read path exists.
- **audit, hooks:** `rule-recomputed-derived` reports at SUGGESTION, not IMPORTANT: a derived
  expectation can fail, but passes when the test and the code share a mistake. `test-scan` leads
  such a finding with "check little", not "cannot fail". It stays report-only.
- **README:** documents the two `userConfig` options and the hooks they gate, and lists seven skills.

## [0.11.0] - 2026-09-29

### Added

- **hooks:** opt-in `test-scan` PostToolUse hook (`test_guards_enabled`, default `false`). After
  Claude writes or edits a test file it runs the can't-fail scanner on that file and feeds the
  findings back through `additionalContext`. A new file reports every test block; an edit reports
  only blocks that overlap the lines it wrote. A recomputed expectation asks Claude where the
  expected value comes from. The first write per file per session and agent adds a pointer to the
  test-value guidance. The hook starts only for paths its `if` rows match, generated from the
  adapters' `files:` globs by `scripts/gen-hook-filters.sh`; gitignored files are left alone, and
  a scanner error or timeout lets the edit through and logs a line.
- **audit:** `cant-fail-scan.sh --file <path> --lines <list>` reports only findings whose test
  block overlaps the listed lines.
- **audit:** adapters for Bash harnesses (`*.test.sh`), bats, Pester, Go `testing`, `node:test`,
  Playwright, unittest, NUnit and MSTest, with lexers for Bash, PowerShell and Go. A harness with
  no per-case marker is judged as one test. Recomputed expectations are also caught in shell
  command form (`assert_eq "$(f)" "$(f)"`) and pipeline form (`f | Should -Be (f)`). The
  `bash-harness` and `bats` findings are advisory: they never fail `--check` without `--strict`.
  The test-scan hook covers the new globs.
- **audit:** a fixture corpus with a bad and a good file per adapter and rule, and
  `check-corpus-grid.sh`, which fails when a `GRID.md` pair cell lacks either file.
- **audit:** three report-only rules. They print and count, and never gate `--check`, `--strict`
  included. `rule-inert-assertion` finds assertions that never evaluate: an async matcher nothing
  awaits, an `expect` with no matcher, a bare `.Should()`, a Python tuple assert or a Mock
  `called_once_with`, a bats `run` nothing checks or a `!` that is not the last line, and the like
  in every adapter. `rule-constant-restatement` finds a constant, or a literal the test bound
  itself, compared to a literal with no call before the assertion; it does not run in C#, Go or
  Pester, whose constants are not uppercase. `rule-source-text-read` finds a test reading a
  git-tracked, non-test source file by a static path and searching its text; a read through a
  glob or a walk, of a `__testfixtures__` path, or that the test parses or executes is never
  flagged. Adapters gain `assertion.async` and `assertion.inert` fields. The inert-assertion
  remedy names the repair for the file's language.
- **audit:** four more report-only rules. `rule-conditional-assertion` finds a test whose every
  assertion sits inside an `if`, a `catch` or a loop over a result it computed, with no `else` and
  no length check. `rule-recomputed-derived` finds an expected value rebuilt from the call's own
  arguments with an operator or an aggregate (`items.reduce(...)`, `sum(xs)`, `a + b`); a file
  holding a property-test marker and the Playwright adapter are exempt. `rule-snapshot-only`
  finds a test whose only oracle is a snapshot ("snapshot is the only oracle: review it as code"),
  never an image comparison such as `toHaveScreenshot`. `rule-weak-oracle` finds a test whose only
  oracle is a weak matcher (`toBeDefined`, `is not None`, `Assert.NotNull`) or an over-broad
  exception check (`toThrow()`, `pytest.raises(Exception)`). Adapters gain `assertion.weak`,
  `assertion.count`, `assertion.fail`, `property_markers` and `rules_off`, and fill the existing
  `snapshot` field. The audit skill lists every rule with its tier and gating.
- **audit:** `GRID.md` maps each of Matt Pocock's low-value test examples to a rule or to the
  Release 2 judge, and the corpus holds the twelve planted taxonomy tests, one per file.
- **hooks:** `test-scan` asks where the expected value comes from for a constant restatement or a
  derived expectation too, and leads with "change detectors" or "weak or snapshot-only oracles"
  when only findings of tests that can fail are present. The 7-day marker prune removes the
  directories the earlier `mkdir` markers left, as well as marker files.
- **audit, hooks:** `.claude/testing.yaml`, resolved across `~/.claude/testing.yaml`, the team file
  and `.claude/testing.local.yaml` by `scripts/resolve-config.sh` (lists concatenate, a later
  scalar overrides). `adapters.disable` and `adapters.enable` (an allowlist) pick adapters,
  `paths.exclude` and `paths.include` take repo-root globs (`**` crosses `/`, `*` does not;
  Windows paths are normalized first), `extend.<adapter>.<field>` appends to an adapter's list,
  `adapter_dirs` loads consumer adapters, and `rules.<rule>: off | warn | error` drops a rule's
  findings, keeps them out of the `--check` gate, or gates them. The scanner applies all of it, so
  an excluded file or a disabled adapter also silences the `test-scan` hook, rules note included.
  A file whose adapter is off is not scanned at all, never handed to another adapter that matches
  its name. The team and local layers are read from the scanned file's own repository, so a
  sibling worktree uses its own config; a UTF-8 byte-order mark and a leading `~/` in
  `adapter_dirs` are accepted. An unknown adapter id is refused at its file and line, and the
  `test-scan` hook names an invalid config back to Claude instead of going quiet. The audit names
  every consumer adapter or `extend` glob no shipped hook row matches. A repository with no layer
  file scans exactly as before.
- **setup:** `/testing:setup check | apply`. `check` prints the resolved config, which test-lint
  rules the lint config turns on per language (a missing `valid-expect`, Playwright await or
  focused-test rule, `xUnit2021`, `NUnit2009`, or ruff `PLR0124`, `PT011` or `F631` is a finding),
  an optional instruction line to paste, and a `.claude/settings.json` entry for each glob the
  shipped hook skips. `apply` writes only `.claude/testing.yaml`. The `test-scan` hook takes
  `--enabled` for that settings entry, since a settings hook receives no plugin option variables.
  The entry runs the highest installed version of the plugin from the marketplace `check` ran
  from, says so on stderr when no installed copy takes `--enabled`, and shares the plugin hook's
  markers, so a file both cover is reported once.
- **hooks:** opt-in `test-weaken` PreToolUse hook, under the same `test_guards_enabled` option and
  the same generated `if` rows as `test-scan`. Before Claude writes or edits a test file it
  compares the old text with the new and names removed test blocks, removed assertions, added skip
  markers (a suite skip such as `describe.skip` included) and changed expected values, then asks Claude for its reason. It returns no permission
  decision, so the user's own prompt still applies. With `rules: {test-weaken-block: error}` in
  `.claude/testing.yaml`, an added skip or a removed test block is denied until the edit carries a
  `test-change: <reason>` comment; removed assertions and changed expected values never deny. A
  scanner error or timeout lets the edit through and logs a line.
- **audit:** `cant-fail-scan.sh --file <path> --inventory <text>` counts test starts, assertion
  tokens and skip markers per line of a text, and lists its equalities with a literal side, using
  the adapter and config of `<path>`.

### Changed

- **audit:** when no adapter's `detect` matches a file, the claimant with no `detect` list wins, so
  `cs-xunit` stays the C# default.
- **audit:** `--findings` rows carry a per-rule tier: `SUGGESTION` for the two change-detector rules.
- **audit:** the Jest-family adapters count `expect.poll(` and `expect.soft(` as assertions, and no
  longer count a `checkout(` call as one.
- **audit:** `check-corpus-grid.sh` reads only the `GRID.md` table headed `Adapter`.
- **hooks:** `test-scan` claims its once-per-call and once-per-file markers as files created with
  `noclobber` (`O_EXCL`) instead of `mkdir`, which is not atomic under uutils coreutils.

### Security

- **setup:** `apply` refuses a `.claude` directory or `.claude/testing.yaml` that is a symlink, so a
  repository cannot point it at `CLAUDE.md` and have it overwritten. It writes a temporary file in
  `.claude/` and renames it into place, and restores a refused answer the same way.
- **setup:** the `check` hook entry names the marketplace only when it is a plain name
  (`[A-Za-z0-9_.-]`); any other name prints the `<marketplace>` placeholder instead of splicing it
  into the command.
- **config:** `resolve-config.sh` exits 2 on a team or overlay layer that is a symlink or sits under
  a symlinked `.claude`, so a repository cannot have the loader parse a file outside it.
- **hooks:** the `test-scan` and `test-weaken` scanner timeout ends the scanner's whole process
  group, not just its shell, so no `awk` outlives it.
- **hooks:** without `CLAUDE_PLUGIN_DATA`, `test-weaken` keeps its log and markers where `test-scan`
  does (the plugin data directory, else `XDG_STATE_HOME`), never in a shared `TMPDIR` directory.

## [0.10.0] - 2026-09-29

### Changed

- **run-e2e:** the Native step carries the full wrap grammar: an identity check that also accepts a
  project skill named `run`, a mutation fingerprint, skip and refuse states that name the axis line
  and the enable path, a result block, and an unattended run never invokes `run`.
- **run-e2e:** one launch path per verification. An orchestrator-governed start skips the Native step.
- **run-e2e:** the Boundary section and `context/bundled-run.md` match the compose decision.
- **diagnose, plan, write, run-e2e:** Arguments are stated once.
- **run-e2e:** the evals replace a duplicate case with one that covers the Native step.
- **diagnose, plan, write:** the evals carry a literal em dash where a `—` escape stood; the parsed JSON is unchanged.

## [0.9.7] - 2026-09-28

### Changed

- **audit:** the can't-fail scanner reads its framework vocabulary from adapter files
  (`skills/audit/adapters/`: `js-jest`, `js-vitest`, `py-pytest`, `cs-xunit`) instead of
  regex literals in `cant-fail-scan.awk`. `scripts/adapter-load.awk` loads a restricted YAML
  subset and refuses a malformed adapter or a non-portable regex with exit 2. Findings,
  coverage and exit codes are unchanged; `scripts/parity-check.sh` proves that against the
  previous scanner under gawk and mawk.

### Added

- **audit:** `cant-fail-scan.sh --file <path>` scans exactly one test file, with the same
  modes and exit codes, and names the adapter that claimed it.

## [0.9.6] - 2026-09-28

### Changed

- **Argument hints** on `diagnose`, `plan`, `run-e2e`, `write` stay inside the 100-character house style
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)).
  Examples, defaults, and flag catalogs that exceeded the budget now live in the skill body.

## [0.9.5] - 2026-09-28

### Changed

- **The native-surface presence gate reads "resolves in this session"** ([#4112](https://github.com/melodic-software/claude-code-plugins/issues/4112)). The `run-e2e` routing line named a native surface behind "resolves in your session", which addresses the reader. The gate now names the session instead, matching the canonical token that claude-ops' native-overlap self-check matches. Routing is unchanged.

## [0.9.4] - 2026-09-28

### Added

- **Eval floor:** `plan, diagnose, run-e2e, write` now ships three or more eval cases each ([#4070](https://github.com/melodic-software/claude-code-plugins/issues/4070)). The skill-authoring checklist's three-case advisory stays advisory; this is coverage, not a new gate.

## [0.9.3] - 2026-09-28

### Changed

- **run-e2e:** compose the bundled `run` skill via a Native step section and description routing phrase ([#4052](https://github.com/melodic-software/claude-code-plugins/issues/4052)). Store `integration` / parity tooling waits on #4049.

## [0.9.2] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.9.1]

### Changed

- The wizard template shares one prompt line and one gh set helper between its ask and set functions, the testing cant-fail scanner folds its readability guards, config dedupe, and C# body-start detection into helpers, its suite gains run and count helpers, and the songwriting datamuse comments are trimmed, with byte-identical output.

## [0.9.0]

### Added

- **`audit`**: two Playwright runner-config rules beside the three test-body rules.
  `testing/audit/rule-flaky-passes-suite` fires when retries are configured (a literal above zero or
  an expression) while `failOnFlakyTests` is absent or literal `false`, the shape where a test that
  fails and passes on a retry leaves the run green. `testing/audit/rule-only-not-forbidden` fires
  when `forbidOnly` is absent or literal `false`, the shape where a committed `test.only` shrinks
  the suite to one passing test. Both are IMPORTANT with `Confidence` omitted, advisory in `--check`
  unless `--strict`, which gates them together with `mock-only-oracle`. A new engine,
  `runner-config-scan.awk`, judges one config per invocation beside the shared masker
  `mask-js.awk`; the driver walks the six `playwright.config.*` filenames in the runner's own probe
  order, reads the first per directory and counts the rest as shadowed. Declines carry their
  evidence (`spread-undecidable`, `variadic-undecidable`, `key-below-top-level`,
  `retries-not-configured`, `key-set`) and a config whose object literal cannot be anchored is
  counted as enumerated and not examined rather than judged. `cant-fail-ok:` anywhere in a config
  exempts it, file-scoped and counted. The coverage block and the `## Surfaces` line gain the config
  denominator; the exit-2 rule for 0 examined test files is unchanged, so a config-only tree reports
  its findings without gating or persisting them. Crosswalk rows for both rules land in the
  detector-findings convention 3.1.0.

## [0.8.1]

### Changed

- **Every markdown surface in the plugin passes `/ai-slop:audit`.** Em dashes in the plugin's own
  prose (this changelog, the write and organize contexts, the diagnose investigate and loop
  contexts, and the run-e2e e2e, e2e-config and non-ui contexts) are rewritten as a comma, a
  period, a colon where a definition or list follows, or a restructured sentence. No test-writing
  rule, browser-fit verdict, MCP revision pin, or dated verification stamp changed.
- **Four headings took the colon form**, in `e2e-config.md` and `organize.md`; no file in the
  repository links any of the old anchors.
- **Em dashes inside the `csharp` illustrative fences stay.** They are code comments, which the
  detector exempts and which this campaign treats as code rather than prose.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`,** so the gate defends
  it from here on.
- **Changelog, in-place wording corrections to released entries:** the same rewrite was applied
  inside
  `[0.7.10]`, `[0.7.5]`, `[0.7.4]`, `[0.7.2]`, `[0.7.1]`, `[0.7.0]`, `[0.6.2]`, `[0.6.1]`,
  `[0.6.0]`, `[0.5.1]`, `[0.5.0]`, `[0.4.0]`, `[0.3.4]`, `[0.3.3]`, `[0.3.2]`, `[0.3.1]`,
  `[0.3.0]`, `[0.2.3]`, `[0.2.2]`, `[0.2.0]`, and `[0.1.0]`. Wording only; every entry's facts are
  unchanged.

## [0.8.0]

### Added

- **`run-e2e`**: a `## Boundary, the bundled run skill` section: the bundled `run` skill (beside
  `/verify` and `/run-skill-generator`) launches and drives the app for a look, this skill starts
  it through the project's orchestrator and captures evidence to the contract, with a non-UI lane
  that has no native counterpart. Routing, a mutation gate (one orchestrator per verification),
  and an availability rule that never assumes the bundled skill resolves. Four-part records in
  `context/bundled-run.md`.

## [0.7.18]

### Added

- **`audit`**: a `## Next` section naming the skill that normally runs after this one, in
  the mention-only shape the skill-body rule describes.

## [0.7.17]

### Changed

- **diagnose, plan, run-e2e, write:** the inert `shell: bash` frontmatter key is dropped, since no injection remains in the file (prompt-audit follow-up F12).
- diagnose, write, and run-e2e: the .NET framework-trap claims are corrected to the current runner behavior and dated, the Playwright CLI version floor names the live package, and the gather-block claim points at the worktree skill's record (prompt-audit follow-up F6)

## [0.7.16]

### Changed

- **`audit`:** the description's eight quoted trigger phrases became three intent clauses; the
  scope note dropped "this cycle", the `recomputed-expectation` gotcha dropped "not yet", and the
  platform-skip gotcha now states the detector boundary without the history of a rule that never
  shipped.
- **`diagnose`:** the fix step no longer invites Boy Scout cleanup inside a bug fix, the regression
  step states the side-effect reason once instead of three times, and both context files dropped
  their marketplace-skill sections naming plugins that exist in no installed marketplace.
- **`plan`:** dropped the marketplace-skill section naming plugins that exist in no installed
  marketplace.
- **`run-e2e`:** the description's six quoted trigger phrases became three intent clauses; a missing
  Playwright CLI now routes to the user instead of a global install; GIF recording follows the
  resolved `recording` key rather than firing on every multi-step flow; the `/verify` handoff states
  the current rule without the release-by-release history; caps emphasis on the e2e route, semantic
  locators, and the prerequisite check became plain instructions; the duplicated after-testing
  handoff moved into the SKILL.md handoff, which now carries the structured-log step; `headless` no
  longer describes itself as preserving current behavior.
- **`write`:** the description's five quoted trigger phrases became three intent clauses; the
  vertical-slice rule leads with the positive form; the pre-coding interface check confirms with the
  user only when the session is interactive and the change is material; the refactor step keeps
  cleanup inside the slice and notes the rest as follow-ups; two config keys no schema defines became
  plain references to the project's own conventions; a hollow "Current state" section and both
  marketplace-skill sections are gone.

Applied from the 2026-09 prompt-audit against Claude Fable 5.1 (docs/specs/prompt-audit-skills-2026-09.md).

## [0.7.15]

### Fixed

- **`diagnose`, `plan`, `run-e2e`, `write`:** the git pre-compute lines moved out of `##
  Pre-computed context` into a "Repository context. Gather first" body section of individual Bash
  calls, one command per call, each `head` bound kept inside its command and a failure read as an
  unknown value. The harness composes a skill's whole pre-compute block into one shell invocation,
  and a worktree-isolated session refuses a git-bearing compound command, which blocked these skills
  from loading inside a worktree. Same shape as the worktree skill's fix in #1619. Non-git
  pre-compute lines stay where they were.

## [0.7.14]

### Changed

- **`audit/scripts/cant-fail-scan.sh`: one write-only tally removed.** `x_cf2`
  counted `cant-fail-ok:` exemptions of the `recomputed-expectation` rule and
  nothing ever read it. Its two siblings do have readers: `x_cf1` and `x_cf3` feed
  `fired_blocks` and the two `declined_*` figures the coverage line prints, and
  the line itself says in words that `recomputed-expectation` is not tallied,
  being line-scoped. The aggregate `exempted` counter had already counted the
  record. The `recomputed-expectation)` case arm stays, now empty with a comment
  giving that reason, so an exemption for the rule is still recognized rather than
  falling through to the "unknown exempt rule" drift report.
- **The same file is now shfmt canonical.** Its `case` blocks indented their
  labels one level in, which shfmt's default form does not. Measured rather than
  eyeballed: `shfmt -d` (v3.12.0, taking `indent_size = 2` from `.editorconfig`)
  reports no change against the new file and 630 diff lines against the old one,
  and `git diff -w` between the two revisions shows only the `x_cf2` removal and
  its replacement comment. No output string, exit code or public surface moved.

## [0.7.13]

### Changed

- **`audit/scripts/cant-fail-scan.awk`: one comment corrected.** It described a
  detector as covering a variant the rule set does not carry. Comment only: the
  non-comment lines are identical, the program parses under both `awk` and
  `mawk`, no GNU extension was introduced, and its own suite passes 92 checks.

### Known issues

- **`cant-fail-scan.awk` selects 5 suites and 1 exercises it.** The other four are
  a basename collision: another plugin's script names this file, and three
  unrelated plugins own a file sharing its basename. The selector's own header
  states that a basename match counts even when it lands in a comment, so this
  shape is by design rather than a defect, but a selection count is not a coverage
  count.

## [0.7.12]

### Changed

- **Dynamic-context probe fallback made reachable.** The working-tree-status injection piped its
  probe into `head` before `||`, so the fallback could never run and a failed probe rendered an
  empty string under a label that reads as a clean tree. The fallback now sits in a brace group with
  the probe and the cap applies outside it. Whole-repo extract-ssot sweep.

- **`audit`: the findings-file producer preamble regains three dropped clauses.** This skill states
  the producer contract as a numbered `apply` step rather than as a `persist-findings.md` preamble,
  and that compression had dropped the shape's authority, the self-ignore guard, and the whole
  "where the contract and this file disagree, the contract wins" rule. The step keeps its own form
  and carries all three again. The four `persist-findings.md` surfaces this sweep touched are
  byte-identical apart from their run-name slot; this one is deliberately not, and
  `provenance:audit`'s later preamble is a sixth surface outside that set. Whole-repo extract-ssot
  sweep.

## [0.7.11]

### Changed

- **Authoring-doctrine pass over `README.md`.** Fixed sentences that parsed two ways. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.7.10]

### Changed

- **`run-e2e`'s outcome handoff carries its presence gate in the file that executes it.** `SKILL.md`
  gated the `/verification:confirm outcome` step on the `verification` plugin being installed and gave
  a fallback; `context/e2e.md`, which `SKILL.md` names as where the workflow steps live, restated the
  same step with neither half. The executed copy now matches the owner. Coupling pass, apply lane.

## [0.7.9]

### Changed

- **`run-e2e` MCP handshake shapes point at the spec instead of copying it.** The `initialize` request/response JSON blocks are replaced by a pointer naming the pinned `2025-06-18` revision and <https://modelcontextprotocol.io/specification/latest>, noting revisions after `2025-11-25` replace the handshake with per-request metadata (verified 2026-08-26), so the smoke test is scoped to legacy/dual-era servers.
- **Duplicated "27K vs 114K" token figures removed** from the SKILL body and `context/e2e.md` in step with the playwright plugin dropping the unsourced origin figure; the comparison is now qualitative. From the repo-wide derivability/point-dont-copy audit (PR #3387).

## [0.7.8]

### Changed

- **The `run-e2e` playwright pointer front-loads its subject.** Its bolded lead was the routing verb
  rather than the payload, and the sentence carried an em dash the house style does not allow on an
  instruction surface. Docs-hygiene sweep, L7-write-for-agents.

## [0.7.7]

### Changed

- **audit:** behavior-preserving simplification from the repo-wide
  batch-simplify sweep. cant-fail-scan.awk's `taut_scan` drops a dead
  `p > 0` guard that sat immediately after a successful `match()` call
  (a successful match guarantees `RSTART >= 1`), de-indenting the
  enclosed block; the later `index()`-based guard, which is genuinely
  fallible, stays. Verified by a fresh-context refutation pass:
  byte-identical output across the 92-check suite, crafted
  failed-inner-match inputs, and a 14,000-line fuzz differential.

## [0.7.6]

### Changed

- **Instruction-surface de-slop (#2891, testing cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. The generated options block is ignore-fenced because
  `scripts/sync-plugin-options-docs.py` still emits em dashes from its shared template.

## [0.7.5]

### Fixed

- **A branch name beginning with a YAML indicator silently dropped every finding `audit`
  emitted.** `cant-fail-scan.sh --findings` interpolated the checked-out branch into its findings
  frontmatter as a bare plain scalar, and `git check-ref-format --branch` accepts `@foo`, `!foo`,
  `#foo` and `&foo`. Emitted bare, `#foo` and `&foo` parse to null and `@foo`/`!foo` are outright
  YAML parse errors, so the `branch:` value a consumer reads is not the branch name. The consumer
  admits a findings file only when that value matches the current branch exactly, so the whole
  file went unmatched, with no error, and nothing distinguishing it from "no findings". That is
  the hidden-findings failure mode this scanner exists to prevent, reached through the frontmatter
  rather than through the scan. Frontmatter now goes through a `yaml_scalar()` helper that quotes
  only when the plain form would misparse, so an ordinary branch name stays a byte-identical
  unquoted scalar and the wire format for the common path does not move. The predicate is
  deliberately identical to the one `claude-config`'s and `ai-slop`'s emitters use: three
  producers answer one frontmatter contract, and a consumer must not see three shapes.
  Implicit YAML types (`true`, `null`, `123`, `yes`, dates) are quoted the same way, because a
  bare scalar would type-coerce and the consumer's exact branch match would still drop the file.

## [0.7.4]

### Fixed

- **`audit`'s own unit suite carried a can't-fail assertion for the `date:` frontmatter
  field.** `cant-fail-scan.test.sh` asserted `date: 20` under the name "date frontmatter is
  present", a truncated prefix of a structured value, so it passed for the emitter's real
  `2026-08-23T04:37:40Z` and equally for `2026-08-21T13-36-00Z`, a hyphenated time that is
  ISO-8601 in neither the extended nor the basic profile. That is the same assertion shape
  that pinned `ai-slop`'s emitter bug rather than catching it (#3097), sitting inside the
  skill whose whole purpose is finding tests that cannot fail. The assertion now anchors the
  full extended form with an explicit `Z`
  (`^date: [0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$`), and was confirmed
  discriminating: it FAILS against both malformed shapes above and PASSES against
  `cant-fail-scan.sh --findings` output. Test-only. The emitter already stamped the correct
  format, so no scanner behavior changes.

### Added

- **`assert_matches <name> <haystack> <ERE>` in `cant-fail-scan.test.sh`.** An assertion about
  the *shape* of a field's value now has somewhere to go other than a substring test on part
  of that value, which is what produced the guard above. The file's sibling assertions were
  re-read at the same time: every other one pins an exact literal that a malformed value would
  not contain, so that was the only non-discriminating guard present and nothing else was
  rewritten.

## [0.7.3]

### Changed

- **Fixture-building tests clear inherited git environment (#2872).** Suites
  that build a git fixture now unset `GIT_DIR`, `GIT_WORK_TREE`, and
  `GIT_CONFIG` so an inherited environment cannot write the fixture identity
  into the caller's repository. Test-only; no plugin behavior change.

## [0.7.2]

### Fixed

- **"Prefer no new test to a bad one" now carries its attribution.** The phrase and the six
  impracticality triggers 0.7.0 added are the upstream cursor/plugins `tdd` cost branch. The
  pinned file at `cursor/plugins@60c641e4` `pstack/skills/tdd/SKILL.md` states "Prefer no new test
  over a bad test" and lists the same six triggers. They are not in `/tdd:principles`: a search of
  that skill and its routed Khorikov files finds neither the phrase nor the triggers. The nearest
  sentence is Khorikov's "It's better to not write a test at all than to write a bad test" in
  `testable-architecture-khorikov.md`, the 2x2 / Humble Object chapter, which this port used as
  grounds to *reject* upstream's five-item bad-test definition as already owned
  (`docs/upstream/cursor-pstack.md`). Cited inline as `(upstream cursor/plugins tdd)`.

## [0.7.1]

### Changed

- **Cross-skill chains name the Skill tool (#3002).** `diagnose`'s build-first fix row in
  `context/investigate.md`, its genuine-bug fix route, and `context/loop.md`'s replan route;
  `run-e2e`'s three next-step arrows and the matching pair in `context/e2e.md`, plus its
  Playwright-CLI usage pointer; `write`'s run-the-tests / continue-implementation step and its two
  next-step arrows. Wording only. Presence gates, fallbacks, and step order unchanged.

## [0.7.0]

### Added

- **`write`: a test worth having is not always worth *this* test.** Absorbed from an upstream
  cursor/plugins skill (`docs/upstream/cursor-pstack.md`, the `tdd` section) into the existing
  "When NOT to write tests" section.

  That list already covered code that needs no test: pure contracts, constants, one-liner
  delegation, config wiring. It said nothing about the other axis: code that genuinely needs
  covering, where the only available test would need broad harness setup, brittle mocks, slow
  end-to-end infrastructure, production-only state, a reproduction nobody can state precisely, or
  large unrelated fixture churn. Prefer no new test to a bad one there. A test that mostly
  exercises its own mocks, encodes today's implementation, or would be deleted the moment it has
  proved its point costs more to maintain than the confidence it buys.

  **Declining is not skipping.** The addition requires naming which trigger made the test
  impractical and then naming the closest executable check used instead: a targeted script, a
  reproduction command, a snapshot comparison, a log assertion, a focused integration check. That
  matches doctrine this repo already enforces mechanically in CI, where a silent skip is a defect.

  Landed here rather than in `debugging:debug`, which the plan originally proposed: an adversarial
  audit pointed out that this decline list is the incumbent for the concern and a second one in
  `debug` would split it. The two lists are different axes, verified by reading both, so this is an
  addition rather than a restatement.

## [0.6.2]

### Fixed

- **The README claimed four skills and documented four, in a plugin that has five.** `/testing:audit`
  landed in 0.6.0 and reached the plugin manifest's description but never the README, so the front
  page both miscounted the set and omitted a whole skill from its table, and a reader arriving there
  had no way to learn `audit` exists. Both halves are corrected: the count reads five, and `audit`
  has its table row. Found by `scripts/check-skill-count-claims.sh`, a new fleet gate that compares
  every hand-written skill count against the tree; this was one of four live drifts it surfaced on
  its first run.

## [0.6.1]

### Changed

- **Three verifier-earned known limits recorded in `/testing:audit`'s gotchas**, so the next reader
  meets them as documented boundaries rather than rediscovering them as bugs: the C# generic
  `Assert.Equal<T>(a, a)` recall gap in `recomputed-expectation` v1; the JS regex-literal masker's
  deliberately narrow trigger set (never after an identifier, so a regex directly after `return` is
  unmasked, chosen because misreading division as a regex would mask real code, with the known
  cost that an unmasked regex containing a brace can close the test block early and false-positive
  `rule-zero-assertion`); and the platform-skip blindness boundary, where a platform-skipped assertion is
  unverified on the platform that skips it, the same defect family this detector hunts approached
  from the environment side and out of static reach, making the dropped skip rule's uncovered axis
  platform as well as ecosystem.

## [0.6.0]

### Added

- **New `/testing:audit` skill: the can't-fail test audit (#2684).** A deterministic script
  detector (`cant-fail-scan.sh` driving `cant-fail-scan.awk`) for tests that cannot fail, with
  three rules v1, each carrying a qualified rule id and a fixed threshold:
  `testing/audit/rule-zero-assertion` (a runnable test body with 0 assertion tokens),
  `testing/audit/rule-recomputed-expectation` (an equality assertion whose actual and expected
  sides are the identical expression, the decidable core of the recomputed-expected-value class),
  and `testing/audit/rule-mock-only-oracle` (every assertion in a mock-constructing test is a
  mock-interaction assertion; advisory by default because deliberate interaction-style tests are
  the known benign case, gating only under `--strict`). Ecosystems v1: JS/TS, Python, C#; bash
  `*.test.sh` is deliberately excluded. The marketplace repo's discriminating-skip gate is the
  incumbent for the skip-vacating shape there. Detection bias errs toward not firing (generous
  assertion tokens, string/comment masking, skipped tests unjudged), guarded by a negative fixture
  that must produce zero findings. `--check` is the fail-closed gate mode: exit 1 on a gating
  finding, exit 2 when inputs could not be fully read or when 0 test files were examined (an
  unread input is never a clean one, and a wrong or empty scan root must not share exit 0 with a
  healthy suite), exit 0 only for a fully read clean scan of at least one test file. That is the
  liveness-assertion contract's fail-loud limb.
  `--persist-findings` (explicit override; bare invocation stays read-only per the `audit` verb
  contract) writes a detector-findings-conforming file that the `review:fanout` `fix` action
  consumes, with `Tier` looked up flat per rule (IMPORTANT), `Confidence` high or omitted (never
  low), root-relative `Location`, cell escaping, and `## Surfaces` coverage. Every run reports a
  coverage denominator, so zero findings over zero examined files is named a scan of nothing
  rather than a clean bill. Deliberate cases are recorded in-file with `cant-fail-ok: <reason>`,
  counted and never silent.

## [0.5.2]

### Changed

- **Every `testing` skill's `description` now uses `Use when:` rather than `use for`.** `diagnose`,
  `plan`, `run-e2e` and `write` each carried their routing phrases behind a lowercase `use for`,
  which the skill-quality gate does not recognize as trigger phrasing. Each list gains 2–3 typed
  phrases (`'this test is failing'`, `'where are the coverage gaps'`,
  `'does the app actually work'`, `'add test coverage'`, among others); every phrase already present
  is preserved verbatim. `plan`'s `'test plan' / 'what needs testing'` slash-pair becomes a plain
  comma list, which the gate's extractor already read as two separate phrases.

## [0.5.1]

### Changed

- **The bundled `/verify` invocability note now says "by default", not "only".** A recheck on
  2026-08-10 against the bundled-skills reference and the shipped 2.1.223–2.1.226 clients found the
  0.3.x-era wording had drifted: "user-invoked only from v2.1.215" was exact for 2.1.215–2.1.224,
  where the bundled skill carried a hard model-invocation block, but from **2.1.225** that block
  became a runtime gate that can re-enable model invocation. The restriction is therefore the
  *default* rather than an absolute, and two clients on one version can differ, which an unscoped
  "only" cannot express. **The instruction this note supports is unchanged and was strengthened, not
  weakened:** suggest `/verify`, never delegate to it. A delegated call is refused at the tool layer,
  so the suggest-don't-delegate rule now holds across either invocability state rather than resting
  on a version cutoff.
- **The note becomes a conforming upstream-drift record.** Touching a restatement of an
  upstream-owned specific binds the required parts on touch (`docs/conventions/upstream-drift/README.md`
  §Adopters), so the claim now carries a verification date, the client versions checked, and an
  observable recheck trigger rather than a bare link. The trigger is a Claude Code release whose
  changelog names `/verify` or bundled-skill invocability.

## [0.5.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command. The
  slash-command picker then echoed that back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.4.0]

### Added

- **`diagnose`: redaction guard + tagged debug logs.** A new `## Redact` section in the router
  requires every secret redacted (`<REDACTED>`) before commands, test output, stack traces, or
  CI logs are shown; reproductions read credentials from env vars so secrets never land in a
  command line, fixture, or committed regression test. Investigation step 4 now tags every
  debug log with a unique short prefix (e.g. `[DEBUG-a4f2]`), and the fix loop's green gate
  removes tagged instrumentation via a single grep before the atomic commit. The loop commits
  per iteration, which is exactly where untagged logs leak into history. (Guard and tag
  convention from upstream mattpocock/skills `diagnosing-bugs` v1.2.3; registry: the
  marketplace repository's `docs/upstream/mattpocock-skills.md`.)

## [0.3.4]

### Added

- **`/testing:diagnose`'s fix step now constrains the direction of the fix, not just its size.** The
  loop's Step 3 bullets bounded scope but never said which side of the red signal to change, leaving
  "edit the assertion until it passes" as the shortest path to green. The step now leads with fixing
  the production code, and requires a deliberate, stated correction when the test itself is the thing
  that is wrong.
- **The e2e prerequisite hard-fail says why workarounds are barred.** A substitute path yields
  unverified pass/fail results, which defeats the point of live verification. Added at both the
  `SKILL.md` and `context/e2e.md` statements of the rule.

### Changed

- **The prerequisite headings drop their `MANDATORY` tag** in `/testing:run-e2e`; the STOP-and-report
  behavior described immediately beneath each already makes the requirement unambiguous.

## [0.3.3]

### Changed

- **`/testing:run-e2e`'s handoff no longer delegates surface verification to the bundled `/verify`.**
  Claude Code v2.1.215 made `/verify` user-invoked only, so **from v2.1.215** "delegate surface
  verification to it first" named a surface the skill cannot invoke. The handoff now suggests the
  user run it and consume its findings, and carries the v2.1.215 scope rather than stating the
  restriction flatly. On 2.1.145–2.1.214 `/verify` is still model-invocable. The instruction itself
  is uniform across the window, because suggesting is correct on every version `/verify` exists on.
  The orchestrator path was already the fallback and is unchanged. The `≥ 2.1.145` availability floor
  is a separate axis, unchanged and re-verified 2026-08-02.

## [0.3.2]

### Changed

- **Doc reference updated for the `config-cascade` convention rename (#1188).** The layering-contract links in
  `README.md`, `run-e2e/SKILL.md`, and `run-e2e/context/e2e-config.md` now point at
  `docs/conventions/config-cascade/` (formerly `consumer-config-layering`). No behavior change.

## [0.3.1]

### Changed

- Skills with `!` dynamic-context injections now declare `shell: bash` explicitly, per
  the pinned precompute convention. Bash-only pipelines must not fall through to a
  PowerShell host.

## [0.3.0]

### Added

- `/testing:run-e2e` gains a consumer-project config surface, `.claude/testing/e2e.md`,
  with two per-key-override keys: `recording` (`video | gif | off`, default `off`) and
  `browser_mode` (`headed | headless`, default `headless`). Defaults preserve current
  behavior. Keys, defaults, and precedence live in the skill's bundled
  `run-e2e/context/e2e-config.md`; layers resolve per the marketplace
  consumer-config-layering convention.
- Optional recording evidence tier in the E2E evidence contract: video via the
  playwright CLI for long flows, GIF via `gif_creator` for short demos, plus a
  session-artifacts record (recording path, session ID, transcript pointer). Screenshots
  remain the evidence floor.

### Changed

- `/testing:run-e2e` now resolves the config surface before driving. It anchors at the
  repo root, merges all three layers per key, and reports which layer supplied each
  effective value, then passes the resolved `browser_mode` and `recording` values
  through to the executor.
- The drive loop is delegated to a subagent; the orchestrator consumes evidence paths
  only.
- The prerequisite hard-fail keeps its STOP and now also writes a structured
  verification-environment gap report (what is missing, what the operator must provide)
  to the run's evidence output.
- Verification delegates to the bundled `/verify` command first when it is present
  (Claude Code ≥2.1.145); the orchestrator fallback is unchanged when it is absent.
- Eval #1 updated to assert the prerequisite hard-fail STOP plus the structured gap
  report.

## [0.2.5]

### Changed

- Documentation-only: the License section now states the plugin's own MIT
  license inline and no longer points at a `LICENSE` file at the repository
  root, which an installed consumer running from the isolated plugin cache
  cannot reach. No behavior change.

## [0.2.4]

### Changed

- Reworded two `files: []` (context-free) eval expectations to credit a consumer-agnostic inspect/ask
  path equally with a doc-permitted default, rather than pre-committing to one answer. The `diagnose`
  fixture-collision case (case 1) now grades recognition of the process-global singleton / shared-state
  root cause plus inspecting the project's fixture layout or asking for its documented convention, with
  the specific mechanism demoted to a non-exhaustive example instead of the asserted answer. The `write`
  shared-library placement case (case 2) now grades the single-project-vs-cross-project judgment and
  deferral to the project's documented convention, keeping the create-a-test-project decision while
  dropping the co-location pre-commitment (`context/organize.md` permits co-location for single-project
  integration tests and centralization for cross-project ones). Eval expectations only; no skill
  behavior, routing, or context files changed.

## [0.2.3]

### Changed

- Neutralized repo-coupled `expected_output` in `diagnose` and `write` evals so they grade the
  underlying decision, not one private monorepo's layout. The `diagnose` fixture-collision case now
  grades recognition of a process-global singleton / shared-state collision and deferral to the
  project's documented fixture convention (dropping the `MonolithApi.Tests` /
  `MonolithApiTestFixture.CollectionName` names). The `write` cases now grade co-located placement and
  naming per the consuming project's documented conventions, and the testable-vs-contracts decision,
  without naming any project, path, or framework (dropping `Platform.Messaging`, `libs/dotnet/`, and the
  ghost `testing.md` reference to xUnit v3 / Shouldly, since this plugin ships `write.md`/`organize.md` and
  defers framework/assertion choices to the consuming project). Eval prompts/expectations only; no skill
  behavior, routing, or context files changed.

## [0.2.2]

### Changed

- Fallback naming defaults, the sole worked code sample, and the sole regression command are reframed
  as ecosystem-relative rather than .NET-only. The PascalCase `{Method}_Should{Behavior}_When{Condition}`
  naming forms (in `write`, `write/context/write.md`, `write/context/organize.md`, `plan`) are demoted
  from "the universal default" to one labeled illustrative (.NET/xUnit) example, routed first through the
  convention-resolution ladder (use the project's documented pattern; when undocumented, mirror the
  consuming ecosystem's own idiom). The lone worked `[Fact]` code sample in `write/context/write.md` and
  the lone `dotnet test` regression block in `diagnose/context/loop.md` now carry an "illustrative (.NET)"
  label, with the regression block routed through `/toolchain:check` as SSOT for the exact per-ecosystem
  command (falling back to the project's own test command when the `toolchain` plugin is absent, matching
  `write`'s handoff). Framing and labeling only. TDD cadence, Four Pillars, verify-through-the-interface, the
  reproduce→fix→retest→regression loop, and all routing/handoff are unchanged; no code, template, or
  command string was altered.

## [0.2.1]

### Changed

- Cross-plugin marketplace-skill references brought under the presence-gated guard and reframed as
  stack-specific. The unguarded inline `dotnet-test:*` parenthetical in `write` (per-cycle checklist)
  is removed; its detection-layer skills moved under `write`'s now-guarded
  `## Marketplace plugin skills (invoke only when installed)` list. The all-.NET enrichment lists in
  `write`, `organize`, `plan`, `run-e2e`, and `diagnose` now state the `dotnet-*` skills apply only
  when your stack is .NET, so a non-.NET consumer is not handed a dead list as the universal path.
  No hard dependencies; every reference stays optional and installed-gated.

## [0.2.0]

### Changed

- **BREAKING: `/testing:e2e` renamed to `/testing:run-e2e`** (fleet conformance wave:
  naming grammar, verb-first skill names). Update any saved invocations. Skill behavior,
  triggers, and evals are unchanged; only the leaf name and namespace token changed.

## [0.1.2]

### Changed

- References to the renamed `/planning:plan` skill (was `/planning:architect`, planning 0.13.0 breaking rename) retargeted. Version bumped so existing installs receive the rewritten prompts.

## [0.1.1]

### Changed

- References to the renamed `/toolchain:build` skill now invoke `/toolchain:check` (toolchain 0.2.0 breaking rename). Version bumped so existing installs pick up the rewritten prompts.

## [0.1.0]

### Added

- Initial release, with four skills extracted and renamed from the `implementation` plugin's `test-*`
  skills: `/testing:plan` (was `test-plan`, coverage-gap analysis), `/testing:write` (was `test-write`,
  TDD authoring and placement), `/testing:e2e` (was `test-e2e`, live app + non-UI smoke verification),
  and `/testing:diagnose` (was `test-diagnose`, failing-test root-cause diagnosis and the fix loop).
  Skill trigger phrases and evals are preserved; only the namespace and leaf names changed.
- Cross-plugin references degrade gracefully: test invocation defers to `/toolchain:build` when the
  `toolchain` plugin is installed (else the project's own test command), and handoffs to
  `/implementation:implement`, `/verification:confirm`, `/tdd:principles`, and `/playwright:playwright`
  fire only when those plugins are installed. No hard dependencies.
