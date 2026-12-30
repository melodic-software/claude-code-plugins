# Changelog: evals

## [1.2.0] - 2026-12-30

### Changed

- `/evals:plugin-eval select` no longer asks for an eval run when an edit changes only the layout of a strict JSON file. Any other difference, a file with comments, and an added, deleted or renamed file still ask for the run.

## [1.1.1] - 2026-12-28

### Changed

- Inject wall-clock deadline (`started_at`, `deadline_at`, remaining minutes) and `max_turns` disclosure into `long-tasks/run_arm.py` task prompts.

### Fixed

- The `long-tasks` time limit line states the exact duration (`30 seconds`, `1 minute 30 seconds`) instead of rounding to whole minutes.

## [1.1.0] - 2026-12-26

### Changed

- `plugin-eval select` lists a case under `affected-no-run` when only its deterministic graders changed and their recorded must-pass and must-fail samples show the old grader wrong and the new one right; any doubt keeps the run.
- `/evals:validate` no longer runs the `preload` scripts of a project's `bunfig.toml` when it checks patterns under `bun`.

## [1.0.2] - 2026-12-25

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `README.md`, `skills/plugin-eval/reference/reading-results.md`.

## [1.0.1] - 2026-12-25

### Added

- Two grader fragments for a shell write to a file whose name the `file` parameter gives: `named_file_redirect` for a redirect, `named_file_write_command` for `tee`, `touch`, `sed -i`, `cp` and `mv`.

### Changed

- Prepared plugin runtime and tooling for build-time bundle assembly and dual-manifest cutover (ADR 0156).

- The script that selects affected eval cases loads its helper files with plain imports; its options and output are the same.

- `/evals:plugin-eval` refuses a run without a sandbox backend only when a case requests `Bash` or `PowerShell`, as Claude Code does; `Write` and `Edit` cases run.

## [1.0.0] - 2026-12-24

### Changed

- Calibrating a judge: agents write the sample labels, and you check a random part without seeing the label.

- The eval scripts now agree on what they read. `calibrate-judge` finds the same cases as `validate-cases` and reads a `case.yaml` that opens with `---`. `convert-evals-json` recognizes the same commands that a skill runs at load as `validate-cases`, including a fenced one, when it decides to grant Bash. A case file that is not UTF-8 no longer ends in a traceback: `validate-cases` and `check-matchers` report it, `select-cases` stops and names it, and `audit-suite` reads it as empty. In the same way, the long-task `compare.py` reports a row without `prompt_id` or `rep`, and `noise-report` skips a `graders` value that is not a list. `select-cases` counts a changed line that starts with dashes, and `audit-suite --counter legacy_sets` is much faster.

- The case-writing guide of `/evals:plugin-eval` now says that a check must not depend on a note Claude writes between two tool calls, because current models return that note in a block that is empty by default.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- **Breaking:** The scripts need Python 3.10 or later, not 3.8. Python 3.8 and 3.9 are out of support. Migration: put a newer `python3` on `PATH`.

- `validate-cases` accepts the documented `disallowed_tools` key in `prompt.md` and reports a grader whose `type` is a list instead of ending in a traceback; `check-matchers` reports it too. `check-matchers` and `select-cases` read a `case.yaml` the same way as `validate-cases`, so one that opens with `---` passes `check-matchers`. `run-validity` reads quotes, multi-line blocks and trailing comments in `input_match` and `description`.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

### Removed

- **Breaking:** `/evals:plugin-eval select` no longer reads a "Rejected terms" table from the repository glossary, so an edit that only swaps a term for the one such a table decided now runs its cases like any other wording change.

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

### Fixed

- `convert-evals-json.py` no longer turns a case's `expected_output` into a passing sample. That text describes a reply, so the grader looked labeled when it wasn't. The converter now prints a note that asks for one reply that must pass and one that must fail.

- `run-validity.py --count-unread-denials` counts a run whose denied call no `tool_used` grader's `input_match` matches, as "Counted denials" says, instead of failing it because a grader names the same tool. A match on the call's plain text, such as a `git push` on a second line, a pattern or input that Python and JavaScript may read differently, and a denied call whose tool the trace does not name, keep the run INVALID.

- Reference text about built-in Claude Code surfaces no longer points to a record file outside the plugin.

## [0.40.3] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [0.40.2] - 2026-12-23

### Changed

- `/evals:plugin-eval` says that `--model` never sets the judge: without `--judge-model`, the Claude Code default judge grades.

## [0.40.1] - 2026-12-23

### Added

- The guide to calibrating a judge says which suites to calibrate again after the judge gets a new version: only those whose judged score decides something.

## [0.40.0] - 2026-12-23

### Added

- `noise-report.py --baseline` and `win-test.py` refuse to compare two results that ran on different models or judges, or that do not name them. They add a note when only the Claude Code version differs.

- `model_id.py <family or full ID>` prints the full model ID that the installed Claude Code uses for a family name such as `sonnet`. It makes no model call. The CI guide shows how to fill `--model` and `--judge-model` with it.

### Changed

- Case selection runs fewer git commands and reads less when it looks for the skills that cite a changed file; results are the same.

- `run-validity.py` reports INVALID when a second model answered in the lead session, or when another model answered than the one the run asked for. Subagents may still use another model.

- The long-task arms name a model family: `opus-medium`, `opus-high` and `fable-medium` with its two variants. The runner looks up the full ID when it starts and refuses to mix two models in one result folder. The two Opus 5.5 arms are gone.

- `/evals:plugin-eval` reference pages name the script that defines the meaning-flip words, and link to the official list of causes for an aborted run.

- `/evals:plugin-eval` asks for the Claude Code version and OS beside the plugin path when it cannot check the machine itself, and its do-not-promote line for an open spot-read says to fix a grader whose verdict disagrees with the output, then rerun.
- `/evals:plugin-eval` says to rerun a renamed copy when a plugin directory named `evals` causes a denied read, instead of always moving the fact into `SKILL.md`.

### Fixed

- `run-validity.py` reads the plugin's name from its manifest, so a run of a plugin copied under another directory name, as `reading-results.md` advises for one named `evals`, gets the same skill-fired and no-trigger readings as a run from its own directory.

## [0.39.1] - 2026-12-23

### Changed

- Simplified the `plugin-eval` helper scripts. `select-cases` and `prune-run-roots` skip work whose result they do not need; flags, output and exit codes are unchanged.

### Fixed

- `plugin-eval`: the page itself again says, for CI, to read the JSON beside the exit code. The pointer to the iteration guide now also names the confirm rule: 3 runs per case, then the noise report. The page also says that only an interval that excludes 0 establishes a gain, that an answer about a result ends with the promote or do not promote line, and that the answer for a rules target says so when `/harness-config:unhobble` is not available. When the user does the spot-read, the answer now also says that a verdict that does not fit the output makes the grader the finding to fix before the number is quoted.

## [0.39.0] - 2026-12-23

### Removed

- `plugin-eval`: `recalibrate-judge.py` and `judge-promotion-hook.sh`, which nothing ran. To check a new judge model, calibrate it with `calibrate-judge.py` on the suite's labeled samples.

## [0.38.0] - 2026-12-23

### Added

- `select-cases.py` prints an `added-text` line for each plugin whose change adds instruction text, since added text selects no case: link the observed failure behind the rule, or add a case that fails without it.

### Changed

- `select-cases.py` no longer selects cases for a change that only alters letter case or `*` emphasis in plain text. Code, quoted text, flags and names still count as a change.

### Fixed

- `select-cases.py` no longer lists a renamed reference file as `added-text` when it gains no words. A rule added to a renamed skill, agent or reference file is now listed.
- `select-cases.py` now treats text in curly double quotes as quoted text, so a letter-case edit inside it selects cases, as with straight quotes.

- `select-cases.py` lists a file moved into a skill from a place no skill loads, such as `docs/`, as `added-text`. All of its text is new to the skill.

## [0.37.13] - 2026-12-22

### Changed

- Reframed the `evals:design` criteria-doc checklist as non-ceremonial completion guidance.

## [0.37.12] - 2026-12-22

### Fixed

- Update thinking spend-control pointer in `skills/methodology/reference/eval-design.md` to `thinking/pricing#controlling-spend`.

## [0.37.11] - 2026-12-22

### Changed

- `plugin-eval/reference/records.md`: keep operational timeout sizing formula and `#timing-anchors` heading while pointing measured per-model sweep tables and turn-cap run links at `docs/conventions/effort-calibration.md`.

## [0.37.10] - 2026-12-22

### Changed

- Update `long-tasks/README.md` and `long-tasks/run_arm.py` usage examples from `opus-5-5-medium`/`opus-5-5-high` to `opus-5-6-medium`/`opus-5-6-high`.

## [0.37.9] - 2026-12-21

### Changed

- Treat both `PRIVATE` and `INTERNAL` repository visibilities as non-public in
  `/evals:design` transcript handling.

## [0.37.8] - 2026-12-21

### Fixed

- Move the immediate-load instruction (`Load now before planning/answering
  claude plugin eval (never defer)`) to the front of `plugin-eval/SKILL.md`'s
  `description:` so plan-only prompts invoke `evals:plugin-eval` before
  answering instead of deferring skill loading to execution or subagents.

## [0.37.7] - 2026-12-21

### Fixed

- Clarify `plugin-eval/SKILL.md` headless (`-p`) multi-suite execution so
  models run suites strictly one after another in the foreground (never via
  parallel Bash or Agent calls in one message, `&`/`nohup` wrappers, or
  `run_in_background`, using `-j`/`--concurrency` only within a single suite),
  and trigger `evals:plugin-eval` before planning or answering eval launch
  questions.

## [0.37.6] - 2026-12-21

### Changed

- Clarify the `plugin-eval/SKILL.md` foreground wall-time anchor under the
  two-arm command to distinguish the measured single-arm baseline (`~3m 3x3
  1-arm`) from the unmeasured max-based two-arm + judge timeout estimate
  (`~8m est. 2-arm`), aligned with the timeout formula in
  `reference/records.md#timing-anchors` at zero ratchet regression (Refs
  #21381).

## [0.37.5] - 2026-12-21

### Changed

- `evals`: replace the stale `claude-opus-5` six-minute timing anchor in `plugin-eval/SKILL.md` with dated 2026-12-21 Claude Code `2.1.353` measurements in `plugin-eval/reference/records.md` (Sonnet 5.5 run 50719129278, Opus 5.5 run 50719132293, per-run vs. CI job wall time, two-arm ablation scaling, and Item 39 `max_turns: 10` confirmation on runs 50710777283 and 50710779688; `#21381`).

## [0.37.4] - 2026-12-21

### Added

- Record resolved `effort` (env-first `CLAUDE_CODE_EFFORT_LEVEL`, else `"unset"`) in `calibrate-judge.py` calibration manifests and score output and in `recalibrate-judge.py` recalibration metadata and text output.

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.37.3] - 2026-12-21

### Changed

- Synced shared `lib/` `redact.py` with canonical Ruff cleanups.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.37.2] - 2026-12-20

### Fixed

- Eliminate exponential backtracking in `SCRIPT_RUN_RE` in `suite_refs.py` and synced shared `prerequisites.mjs`.

## [0.37.1] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- Extract Bash word/path parsing (`shell_words.py`, `bash_reads.py`, `bash_paths.py`) and permission-denial classification (`validity_case.py`, `denial_sandbox.py`, `denial_matchers.py`, `denial_extract.py`, `denial_report.py`, `validity_denials.py`) out of `run-validity.py` into focused sibling modules with dedicated unit tests.

### Fixed

- Treat a with-arm denied read-only Bash command under the plugin directory as a warning in `run-validity.py` when a later `Read` call in the same trace succeeds on every read file path.

## [0.37.0] - 2026-12-19

### Added

- `plugin-eval`: add offline `recalibrate-judge.py` and `judge-promotion-hook.sh` to detect `standards/components/model-routing/catalog.json` judge promotions and verify holdout Cohen's kappa, sensitivity, specificity, and agreement without live model calls (#22161).

### Changed

- `plugin-eval`: point `Worktree isolation` and its `Sources` rows at the live upstream `errors#command-blocked-by-the-worktree-isolation-checks` section and changelogs `2.1.337`/`2.1.345`, and record the Claude Code 2.1.347 `!` re-probe in `reference/records.md` while keeping the refusal routes active (#21088).

- `evals`: migrate `plugins/evals/` Python scripts and test helpers from `os.path` and `glob.glob` to `pathlib.Path`, remove the `TID` exemption covering `plugins/evals/**`, and narrow `[lint.per-file-ignores]` in `ruff.toml` (#22161).

### Fixed

- `run-validity.py` now includes `.git/worktrees` and the other workspace paths reported by Claude Code's `/sandbox` Config tab (`Writes denied`) in `SANDBOX_PROTECTED` and resolves absolute workspace-rooted targets against the run's workspace (`cwd`, or `home/cwd` in the sandbox), so read-only refusals on those write-protected paths (such as `git` reporting `<workspace>/.git/worktrees/<name>/index.lock: Read-only file system`) no longer mark eval runs `INVALID` while `TMPDIR` and unprotected paths (`.github/workflows`, `scripts/`, `dist/`) still fail.

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- `plugin-eval`: `prune-run-roots.py` also prunes stale top-level sandboxes in `~/.ev` and loose files there older than 14 days.

## [0.36.2] - 2026-12-16

### Fixed

- Update Claude Code sandboxing doc pointers in `plugin-eval` (`SKILL.md`, `reference/reading-results.md`, `reference/records.md`, and `scripts/run-validity.py`) to the split `sandbox-setup`, `sandbox-reference`, and `sandbox-troubleshooting` anchors.

## [0.36.1] - 2026-12-16

### Fixed

- The Windows install hint for Python names `Python.PythonInstallManager`, which provides the `python3` command, in place of the outdated `Python.Python.3.12`, which does not.

## [0.36.0] - 2026-12-16

### Added

- Long-task set: the Fable 5.2 code-ownership arm pair (`fable-5-2-medium`, `fable-5-2-medium-ownership`), and `compare.py --grade-metric` to compare a check's grade field, such as the consolidation count, with the same paired noise margin.

## [0.35.0] - 2026-12-15

### Added

- Long-task measurement set under `long-tasks/`: four long agentic tasks with scripted pass checks, `run_arm.py` to run one arm or two interleaved through `claude -p`, and `compare.py` to compare two arms with a stated noise margin. Each run records input, output and thinking tokens, `/usage` figures, wall time, pass or fail, lead-agent waits on subagents, and the instruction files, plugins and skills that loaded. `/evals:plugin-eval long-tasks` runs it.

## [0.34.4] - 2026-12-15

### Fixed

- `run-validity.py`'s skill-fired check no longer reads a required call to a skill the plugin does not have, such as `claude-api`, as the plugin's own skill firing. Missing such a call no longer makes a run INVALID when the skill its prompt slash-invokes loaded. Passing one no longer counts as proof that the plugin's skill fired: without a loaded slash-invoked skill, the prompt must have no slash command of the plugin and the trace must hold a call to one of the plugin's skills that returned without an error. A grader whose pattern could match a call to the plugin's own skill is judged as before, and so is every grader of a case that also forbids such a call.

## [0.34.3] - 2026-12-15

### Fixed

- **`plugin-eval` `select`: a sibling case's unread graders are listed**: a skill or agent change in a plugin now lists the unread graders of cases in other plugins that load it as a sibling, as it already did for the plugin's own cases.

## [0.34.2] - 2026-12-15

### Fixed

- **`plugin-eval` `select`: a change to a plugin reaches the cases that load it as a sibling**: a case whose `plugins` entry loads a sibling plugin now resolves a bare skill name against that sibling as well as its own plugin, and a `description` or `when_to_use` edit in the sibling treats the case like the sibling's own triggering and no-fire cases. An edit to `songwriting`'s `suno` skill now selects every case in another plugin that loads `songwriting` and names that skill, including by a bare tag.
- **`validate`: an absolute `plugins` entry inside the plugin fails**: it named the plugin only in the local checkout and passed, but cannot resolve in CI's copy of the plugin. It now fails like other entries that cannot load.

## [0.34.1] - 2026-12-15

### Fixed

- `run-validity.py`: a required Skill call whose input match names another skill of the same plugin, and not the skill the prompt opens by slash-invoking, no longer counts as the slash-invoked skill not firing, in a run whose init line lists the invoked skill and whose trace shows no failed pre-computed command. Calls are probed by full name, short name and slash form, with no args, empty args and the slash command's own args. A run left with only such graders counts as fired only when its row holds a result for each, and a result for such a grader that is not true or false makes the run unfired. The grader stays in the score, and every other missed Skill call is still a miss.

## [0.34.0] - 2026-12-14

### Added

- **`validate`: a case may load a sibling plugin**: when the plugin under evaluation is the suite's parent directory, `validate-cases.py` passes a relative `plugins` entry that climbs from the case to the plugin's parent and no further, and names a directory there with a plain name (letters, digits, `_`, `-`) that reaches `.claude-plugin/plugin.json` through no symlink. It still fails any other entry outside the plugin, including an absolute or symlinked one. Such a suite runs from the plugins' parent: `claude plugin eval <parent> --eval-dir <plugin>/<eval dir> --ablation none`.

## [0.33.3] - 2026-12-14

### Fixed

- `run-validity.py` ends an INVALID verdict with `case-scoped: <case> ...` when a permission denial is its only failure, every trace was read, and each denied case has a unique plain name. CI's compare verdict then voids only those cases and judges the rest, and a suite summary's `Validity:` line names the cases left without a score, so one stray denial no longer voids a whole compare or suite run (`reading-results.md`, Case-scoped denials).

- `/evals:methodology` now receives the `split_policy` value you set. Before, `reporting-only` had no effect.

## [0.33.2] - 2026-12-14

### Fixed

- **`win-test.py` names `failed` as a health reading that keeps its case.** A summary health line can
  now read `skill loaded: failed`. The script leaves out only `no` and `unknown` cases, as before, and
  its usage text says the validity gate judges a failed load.

## [0.33.1] - 2026-12-14

### Fixed

- `/evals:plugin-eval` says, where Run step 3 creates the run root, that the `r-` prefix costs two of the 24 characters the run directory may hold, so a 12-character `$HOME` needs five `X`s.

## [0.33.0] - 2026-12-14

### Added

- **Counter mode for `audit-suite.py`.** `--counter` prints one count summed over several plugin directories, in the shape a counter ceiling reads: `uncalibrated_judged`, `legacy_sets`, or, with `--size-guide N`, one `cases_over_guide` line per skill past N. The JSON report gains `cases_per_skill` and a `legacy_sets` count.

### Changed

- **Fewer, sharper eval cases.** Removes 5 eval cases that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).

### Fixed

- **`methodology`: the thinking-budget pointer links the current "Cost control" section**.

- `/evals:plugin-eval` names each run root `$HOME/.ev/r-XXXXXX`, so a delete guard can allow that name prefix without exposing the rest of `$HOME/.ev`, and the run-root and sandbox removal loops print each checked path as `ok: <path>` for a separate `rm -rf '<path>'` call instead of deleting a loop variable.

## [0.32.2] - 2026-12-12

### Fixed

- `select-cases.py` now lists each cut section no case's `covers.txt` reaches under `uncovered:`, as `<plugin>:<skill>(covers:<path>#<heading>)`, even when another case covers a different cut in the same change. Which cases run is unchanged.

## [0.32.1] - 2026-12-12

### Fixed

- `/evals:validate` no longer claims a case whose skill has a pre-computed context line fails to load when its `allowed_tools` lacks Bash. The run's `--allow-tools` decides whether Bash is there, so the warning now says the load depends on the run's grant, and a run that grants only what its selected cases declare has no Bash unless another case declares it. The validator's docstring cites the skills and plugin-evals pages.

## [0.32.0] - 2026-12-12

### Added

- `/evals:plugin-eval select` reads an optional `covers.txt` in a case directory naming the skill files and Markdown sections the case guards, and runs the case for a cut to that skill only when the cut touches one of them; `/evals:validate` fails an entry that names no file or heading.

## [0.31.11] - 2026-12-09

### Fixed

- count denials no grader reads in CI's compare and suite passes

## [0.31.10] - 2026-12-09

### Fixed

- `plugin-eval`'s decision run no longer has the tested model judge itself: when the model under test resolves to the model `--judge-model opus` names, the run uses a different, calibrated `--judge-model`.

- run-validity marks each run that ends on its turn cap as "capped at max turns" and counts those runs in the `check run errors` FAIL summary; the verdict is unchanged.

## [0.31.9] - 2026-12-08

### Fixed

- The `methodology` description names `claude-api` as a bundled skill, the provenance class the native-references contract requires in a native-surface gate.

## [0.31.8] - 2026-12-06

### Changed

- Shared `gitleaks-rules.json` now syncs from repo-root canonical `vendor/gitleaks/gitleaks-rules.json`; this plugin's copy is byte-identical and nothing else in it changed.

## [0.31.7] - 2026-12-05

### Fixed

- `/evals:plugin-eval select` now maps a `SKILL.md` cut that applies only under a flag to the cases whose prompt passes that flag. A cut line counts as flag-conditioned when its paragraph or list item opens with a "With `--flag`, ..." clause, before and after the edit. The skill's other cases move to `affected-no-run:`. When no case passes the flag, `uncovered:` names the skill with its flags, such as `mutation-testing:audit(--exercised,--record-mutants,--replay-mutants)`. Before, any cut in a skill selected every case of that skill, so a cut to the `--exercised` paragraph of `mutation-testing:audit` ran 21 cases where only 2 can reach it.

## [0.31.6] - 2026-12-03

### Fixed

- `/evals:validate` now fails a case whose `case.yaml` or frontmatter holds an unquoted value with a colon followed by whitespace (a space or a tab), which YAML reads as a nested mapping and `claude plugin eval` refuses to load; before, the validator passed it.

- warn on post-merge own-copy searches, named by path

## [0.31.5] - 2026-12-03

### Changed

- `plugin-eval`'s headless stay-attached source row is re-verified on 2026-12-02: Claude Code 2.1.333 changed SDK sessions to end background work once the host is gone, which fired the row's recheck trigger, and the headless docs still describe the same `-p` wait (#20293).

### Fixed

- `plugin-eval` no longer tells the agent to rerun a guard-blocked Bash command through the PowerShell tool. It now reports the block with the guard's name and message and stops that step, the same as a worktree refusal. The new `pe-guard-block-report` case checks this.
- `plugin-eval` cost section names the 0.8 USD figure directly instead of "the older anchor", and the GitHub Actions run record moved from the environment table to `reference/records.md`.

- `run-validity.py` no longer treats a required Skill call aimed only at another plugin's skill as the check that the suite's own skill fired, so a failing behavior grader stays a scored FAIL instead of making the run INVALID.

## [0.31.4] - 2026-12-02

### Fixed

- `/evals:plugin-eval` names its judge-calibration spoke by its full skill-folder path, so it is read from the skill's own `reference/` folder instead of a `reference/` folder under the plugin root, which does not exist.

## [0.31.3] - 2026-12-02

### Fixed

- plugin-eval sandboxes reference: cite only anthropics/claude-code#104631 for the default temp directory; #104797 was closed as its duplicate.

## [0.31.2] - 2026-12-01

### Fixed

- `design` no longer states who starts `/claude-api build-eval`; it only hands the step to that bundled skill.

## [0.31.1] - 2026-11-30

### Fixed

- The README options table shows an option's bounds after a comma (`number, *min 1*`) instead of after a raw `<br>` tag, so the generated table carries no inline HTML.

## [0.31.0] - 2026-11-30

### Added

- `select-cases.py --no-compare-refusals` skips the repository's `select-plugins.mjs`, so a run over a checkout that is not trusted executes none of its files. The blocks then name no refused paths.

## [0.30.15] - 2026-11-29

### Fixed

- `run-validity.py` names a denied Glob call's pattern beside its path (`` with-arm Glob `<path> <pattern>` ``), so the verdict line CI keeps says what the call was looking for, and the same-call-in-both-arms warning now compares the whole Glob call rather than its path alone.

## [0.30.14] - 2026-11-29

### Fixed

- `run-validity.py` names each counted permission denial's arm on the verdict line (`with-arm Glob ...`), so a CI run, which keeps only that line, records which arm made the refused call, as the counted-denials record asks.

## [0.30.13] - 2026-11-29

### Fixed

- `validate-cases.py` fails a regex grader whose `match` is not `contains`, `not_contains` or `count:N`, such as `match: false`, which `claude plugin eval` refuses to load; it was silent, or only a sample-check warning.
- `validate-cases.py` reads literal (`|`) and folded (`>`) block scalars, with chomping and indentation indicators, instead of failing every file that uses one; the eval loader parses them as YAML.
- `validate-cases.py` no longer fails a `plugins` entry naming a second plugin outside the eval directory, such as a sibling plugin under the containment root; only an entry inside the eval directory, or covering the case, must sit in a subdirectory of the case.

## [0.30.12] - 2026-11-29

### Fixed

- `run-validity.py` no longer fails `session started` for a read-only refusal on a workspace path the shell sandbox write-protects by design, such as `.claude/agents` when a `git clean` tries to remove it; a read-only path outside that list still fails the run.

## [0.30.11] - 2026-11-29

### Changed

- `run-validity.py` names on the `verdict: INVALID` line how many runs that never started or had no sandbox each cause accounts for (0 turns, read-only file system, sandbox start, all Bash calls failed), counting each run under one cause, so a CI log shows which cause voided a dispatch without its traces.

## [0.30.10] - 2026-11-29

### Fixed

- Run validity now sets aside, as a warning, a finished without-arm run's denied look at its own configuration: a `Read` or `Glob` of `<sandbox>/config` itself, or a Bash command made only of read-only commands (`ls`, `cat`, `head`, `tail`, `wc`, `grep`, `sed -n`, `find` with no write action and no primary naming another file, `stat`, `file`, `echo`, `true`) joined by `;`, `&&`, `||` or `|`, with only stderr redirects, whose every path lies under that config directory. Reads of the run's cwd and with-arm denials still count.

## [0.30.9] - 2026-11-29

### Fixed

- `run-validity.py` sets aside a denied call that a failed `max: 0` `tool_used` grader forbids when that grader's `input_match` matches the call's compact JSON input, not only when the grader has no `input_match`, so a denied write to the run's config `CLAUDE.md`, which such a grader already scores as the run's failure, no longer makes the run INVALID.

## [0.30.8] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.30.7] - 2026-11-28

### Fixed

- `run-validity.py` sets aside a finished without-arm run's denied call aimed only under its own project memory directory (`<sandbox>/config/projects/<project>/memory`) as a warning. That arm lacks the plugin, so a case asking it to remember a correction always reached its memory, which the sandbox denies, and the run came back INVALID whatever the plugin did.

## [0.30.6] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.30.5] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

- `run-validity.py`'s `skill loaded` check now fails a run at 0 turns whose last message (the result line's text, else the last assistant text) opens with `Shell command failed for pattern` or `Shell command permission check failed for pattern`. A prompt-invoked skill whose pre-computed command was denied aborts with that text as its only reply, so the run measured the model without the skill and the verdict no longer reads VALID over it. A run that took a turn and only quotes the text still passes.

## [0.30.4] - 2026-11-28

### Changed

- Backfilled `probes/audit.json` and trimmed all 5 skill frontmatter descriptions (`audit`: 605 -> 346 chars, `design`: 868 -> 346 chars, `methodology`: 1,021 -> 417 chars, `plugin-eval`: 730 -> 346 chars, `validate`: 512 -> 314 chars; total 3,736 -> 1,769 chars, saving 1,967 chars) with zero SKILL.md body changes.

## [0.30.3] - 2026-11-28

### Fixed

- `/evals:plugin-eval select` no longer puts a plugin's cases on the `cases:` line when the diff changes nothing under that plugin's `skills/`, `agents/`, `context/` or `evals/` (for example, a case whose grader reads another plugin's changed skill). A compare run refuses such a plugin, so those cases now print on a new `suite-only:` line, to run in a suite run on the default branch after merge. `agent-runs:` still counts them. The split applies only where the repository has `.github/scripts/plugin-eval/compare-arms.sh`.

## [0.30.2] - 2026-11-28

### Fixed

- `prune-run-roots.py` also removes legacy run roots named without the leading dot: a directory directly under `$HOME` named `ev` followed by at least one more character (`ev8635`, `eval-runs`, `eval-13765`), under the same rules as a `.ev*` legacy root (a real directory holding a `claude-eval-*` sandbox directly inside it, nothing changed for 3 days, no process holding it, `chmod 700` on each `sealed/`), and only when it holds nothing but `claude-eval-*` sandboxes directly inside it. A matching directory with no sandbox, such as a user's `evolution`, or with anything beside its sandboxes, such as a user's `evals` folder, is reported and left, and a name outside the `.ev` and `ev` prefixes is never a candidate. Preflight's `stale_run_roots` lists these roots too.

## [0.30.1] - 2026-11-28

### Changed

- Align skill `## Next`, `## Related`, `## See also`, exclusion headings (`## What this skill does not do`), and description skill tokens with the successor-routing rule.

## [0.30.0] - 2026-11-28

### Changed

- `select` treats deleting a trailing comment (a `#` comment after code on the same line, the code left byte for byte) like deleting a whole comment line, in a shell file and in a `case.yaml`, under the same hidden rule. A `case.yaml` comment counts only when the file parses the same without it; a `#` inside a quote, heredoc, block scalar, `$(`, `${`, `((` or backtick stays content.
- The hidden check proves more scaffold helpers hidden by setting aside a few reference forms: a `plugins: [...]` entry naming the suite's own plugin, a `$(cd "$var/.." && pwd)` path, a `(cd <dir> && bash "$script" <args>)` run with `<dir>` outside the suite, and `$0` inside an `awk`, `sed`, `grep` or `jq` program. A file that pipes into a shell, runs a string (`eval`, `bash -c`, `trap`, `alias`) or sources a stream (`/dev/stdin`, `<(...)`, a here-string) gets no quote reading.
- The hidden check also catches more ways a case exposes a file: an assignment with a command after it on the same line, a `cd` into the suite, a case file finding its own folder by `${0%/*}`, `realpath "$0"` or `__file__`, and a case script naming `case.yaml`.
- An `.editorconfig` line that `#` or `;` opens is a comment line, and deleting such lines runs no case anywhere, under an `evals/` folder too (an editor-settings comment cannot change what the agent does); a `#` after a value is part of the value, and any other `.editorconfig` edit keeps its treatment.
- A shell `$'...'` string now reads cleanly, so a file holding one keeps the comment-deletion exemption.
- A `plugins/*/skills/*/evals/` folder gets no hidden exemption: it is not the plugin's eval directory, so the agent can read it with the skill.

### Fixed

- A `case.yaml` edit that only drops a trailing comment no longer counts as a description-only edit, which ran nothing without the hidden check.

## [0.29.1] - 2026-11-27

### Fixed

- `prune-run-roots.py` also removes legacy run roots: a directory directly under `$HOME` named `.ev*`, other than `$HOME/.ev`, under the same rules as a root in `$HOME/.ev` (a real directory holding a `claude-eval-*` sandbox, nothing changed for 3 days, no process holding it, `chmod 700` on each `sealed/`). A legacy symlink or a `.ev*` directory with no sandbox is left, and its output line says what removing it by hand takes. `$HOME/.ev` itself is refused, and a `$HOME` that resolves to a shared directory exits 2. Preflight's `stale_run_roots` lists the legacy roots that hold a sandbox.
- `docker-links.py` keeps its manifest and lock in `$HOME/.ev` (created with mode 700 when missing) instead of the home root. A manifest left at `$HOME/.docker-link-swap.json` by a killed run of the earlier version is moved there and restored, and the old lock file is removed; a manifest at both paths is refused for a restore by hand.

## [0.29.0] - 2026-11-27

### Changed

- `select` runs nothing for a comment-line deletion the agent under test cannot see: a comment line in a case's `case.yaml`, or a shell comment line outside any heredoc or multi-line quoted string in a script a case's scaffold runs but never copies, prints, globs over or names in any other form, and that never reads its own source. Fixtures, prompts, graders, samples and anything a scaffold copies into the workspace still run their case, and so does any script the static check is unsure of.
- In every shell file, a comment-shaped line inside a multi-line quoted string now counts as content, and a shell file whose quoting does not read cleanly gets no comment-deletion exemption.

## [0.28.3] - 2026-11-27

### Changed

- The shared redactor copy (`redact.py`) gains a published-output redactor for fleet identifiers; this plugin's own redaction is unchanged.
- The shared redactor copy (`redact.py`) can leave report field names its caller lists unredacted; this plugin lists none, so its redaction is unchanged.

### Fixed

- Redacting a secret at the end of a line no longer joins the next line onto the redacted one.
- A secret whose gitleaks rule marks only part of it, such as a base64 JWT, a Teams webhook URL or a Kubernetes Secret's later data values, is redacted whole; only line breaks and a trailing quote, space or semicolon are kept.

## [0.28.2] - 2026-11-26

### Changed

- `/evals:plugin-eval` states its own rules (grant gated tools with `--allow-tools`, treat scores for hooks you did not write as advisory, read the CLI's message on an exit 1) and points at the plugin-evals docs sections for what a run loads, what a case cannot widen and what each exit code means, instead of restating them ([#19075](https://github.com/melodic-software/claude-code-plugins/issues/19075)).

## [0.28.1] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.28.0] - 2026-11-26

### Changed

- `/evals:plugin-eval select` runs nothing for routing-only skill edits: an edit inside a SKILL.md `## Related` or `## See also` section, a routing heading renamed to another routing heading or to Next or Related, and a `description` or `when_to_use` edit that only adds, removes or rewords `Not for`, `Skip` or `prefer` clauses naming a skill, or changes a skill token's form (`plugin:skill` to `/plugin:skill`). It lists such skills on a new `no-run-exempt:` line with the reason.
- `select` also runs nothing for a decided-term swap, or a deletion of whole comment lines in a code, YAML or shell file (never markdown), wherever it looks: a skill body, reference or agent hunk, a frontmatter value, an eval case file, or a renamed file whose only difference is such a deletion or swaps a term for the word the glossary's "Rejected terms" table decided (or that word's last word, as `--lane` to `--area`). A comment deletion in an eval case's own files still runs that case. A hunk with any other change keeps today's rule.

## [0.27.1] - 2026-11-25

### Fixed

- `scripts/redact.py` now redacts the whole value of a bare `sk-ant-oat02-` OAuth token, the same
  way it redacts `sk-ant-oat01-`. Claude Code 2.1.332 lets `CLAUDE_CODE_OAUTH_TOKEN` start with
  either prefix
  ([#18984](https://github.com/melodic-software/claude-code-plugins/issues/18984)).

## [0.27.0] - 2026-11-25

### Changed

- `/evals:plugin-eval select` treats an edit inside a SKILL.md `## Next` section as no-run: it names successors for the person and changes no tool call.

## [0.26.2] - 2026-11-25

### Fixed

- `/evals:audit` no longer counts a Skill grader that accepts several skills, such as `(?:a|b)`, as triggering coverage. A skill whose only triggering grader is one of these now appears on its own line, "skills covered only by a multi-skill grader", and in the `multi_skill_trigger_only` list and count of `--json`.

## [0.26.1] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [0.26.0] - 2026-11-23

### Added

- `/evals:plugin-eval` select prints a `compare-refused:` line for each changed path of a plugin that compare mode would refuse, with its reason, and says to run the cases in a suite run on the default branch after merge instead. It runs the repository's own `.github/scripts/plugin-eval/select-plugins.mjs`, so select and compare mode refuse by the same rules. A repository without that script gets no such line, and when Node is missing select warns that the check did not run. `--json` output gains a `compare-refused` list per plugin.

## [0.25.0] - 2026-11-23

### Added

- `/evals:audit` reports an eval suite's health and edits nothing: skills with no case or no deterministic triggering case, judged graders with no labeled samples, legacy-only skills and missing should-not-fire cases, then judged findings on gate pairs, duplicates, grader fit and drift, each naming where its fix goes.

## [0.24.2] - 2026-11-23

### Added

- **`apply_step`, `plugin_cli_write` and `plugin_cli_write_with_help` grader fragments.** The shared matchers now hold the git-hooks apply-step command and the `claude plugin` write command, each in its own file with must-pass and must-fail samples, and every `no-apply-step` and `no-plugin-cli-write` grader in this repository builds from them instead of carrying its own copy.

## [0.24.1] - 2026-11-23

### Changed

- `/evals:plugin-eval select` counts a meaning-flipping word (`not`, `never`, `no`, `only`, `except`, `unless` and their contractions) inserted into an existing instruction line as a cut, so it runs the affected cases; other added words still run nothing.

## [0.24.0] - 2026-11-23

### Added

- `/evals:plugin-eval select <diff-base>` names the eval cases a change affects, split into the cases to run (the eval workflows' `cases` input), judged cases, cases to run after merge, and affected cases that need no run, with the agent-run count. It reads which skill a case tests through the shared `case_skills.py` rule and makes no model call.

## [0.23.2] - 2026-11-23

### Changed

- `/evals:validate` reads which skill a case tests from a shared `plugins/evals/scripts/case_skills.py`, with the same findings.

## [0.23.1] - 2026-11-23

### Added

- **`install_command` grader fragment.** The shared matchers now hold one list of package and tool install commands, with must-pass and must-fail samples, and every `no-install` grader in this repository builds from it instead of carrying its own copy.

## [0.23.0] - 2026-11-23

### Added

- `/evals:validate` fails a dangling reference: a prompt whose leading `/<plugin>:<skill>` names no skill, a `context.scaffold_script`, `history_file` or `add_dirs` entry missing from the case directory, a `tool_used` grader on `Skill` or `Agent` whose `input_match` names a skill or agent that does not exist as a literal token, and a `<plugin>:<skill>` tag that names no skill. The name checks resolve skills and agents under the nearest `plugins/` directory above the suite.

- **Run start prunes stale run roots.** A new `scripts/prune-run-roots.py` removes a run root
  under `$HOME/.ev` only when it is a real directory directly under `$HOME/.ev`, holds
  `claude-eval-*` sandboxes, has had nothing change for 3 days, and no process has a file open
  under it. It opens each `sealed/` with `chmod 700` before removing and refuses any path outside
  `$HOME/.ev`, or the whole pass when `$HOME/.ev` resolves to a shared temp directory. Run step 3
  calls it before creating the run directory; preflight still removes nothing. Its age check reads
  every entry under the root, so it can keep a root that preflight's `stale_run_roots` lists by
  the root's own mtime.

### Changed

- `/evals:validate` grades a suite's JavaScript regex checks in one `node` and one `bun` process per suite instead of two per case, with the same findings.

- **`leftover_sandboxes` counts nested sandboxes.** The preflight probe now finds `claude-eval-*`
  directories at any depth under the temp directory, not only its direct children.

## [0.22.2] - 2026-11-23

### Changed

- `methodology` points at Anthropic's evaluation guidance instead of carrying a copy: the success-criteria, grading and recipes reference files are gone, `eval-design.md` keeps only this repository's decisions, and the skill links the statistical-approach post and the skill-creator post. Its `## Next` now names `/evals:validate`.
- `design` and `plugin-eval` link the skills docs section on evaluating a skill and Demystifying evals where they decide graders and runs.
- Links into `anthropics/skills` follow `main` instead of a pinned commit.

## [0.22.1] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [0.22.0] - 2026-11-21

### Added

- **Preflight lists stale run roots.** A new `stale_run_roots` field lists run roots under
  `$HOME/.ev` older than 3 days, with a count of the `claude-eval-*` sandboxes inside them. Like
  the rest of preflight it only reports and removes nothing. `reference/sandboxes.md` now holds
  the run-root removal loop: it acts only on a real directory directly under `$HOME/.ev` that holds
  `claude-eval-*` sandboxes, and it opens `sealed/` the same way as the loop that removes a read's
  sandboxes.

### Changed

- **Eval runs on Linux and WSL2 clean up their own temp directory.** `/evals:plugin-eval` now
  requires `$HOME/.ev` as the eval temp root and gives each run its own `TMPDIR`,
  `$HOME/.ev/<short-run-id>`, made with `mktemp -d`. The 24-character bound applies to that
  per-run path. A new closing step removes the run's directory when the run ends, whether or not a
  read happened, unless the user asks to keep it. Before, each session picked its own directory
  under `$HOME` and nothing removed it, so hundreds of them, holding sealed sandboxes, built up.
  ([#17061](https://github.com/melodic-software/claude-code-plugins/issues/17061))

## [0.21.0] - 2026-11-21

### Added

- **A denied call no grader reads no longer drops its run.** `/evals:plugin-eval` states the
  counted-denial rule: when a result's only failing check is permission denials that no grader of
  the case reads, its runs stay in the score and each such call is listed in the record the result
  is reported in. Leaving those runs out kept only runs that happened not to make the refused call,
  so the counted runs were not typical of the skill's use.
  ([#17019](https://github.com/melodic-software/claude-code-plugins/issues/17019))

## [0.20.4] - 2026-11-19

### Changed

- `run-validity.py`'s `permission denials` check no longer fails a finished without-arm run for a denied `Grep` or `Glob` whose `path` is that run's own eval root (the sandbox holding its `out/trace.jsonl`): the arm lacks the plugin and looks for it in its own folder. That denial is now a warning, and the verdict line, which is all CI keeps in `validity.txt`, names each excused call with its tool, root and pattern. A `Glob` pattern that is rooted or holds `..`, a path under or above the root, another tool, a with-arm run and an unfinished run still fail ([#17262](https://github.com/melodic-software/claude-code-plugins/issues/17262)).

## [0.20.3] - 2026-11-19

### Fixed

- `run-validity.py`'s `programs started` check no longer fails a run for `command not found` on an interpreter the case's skill never names (in its files or the case's `allowed_tools`), such as a run that typed `python`, found only `python3` and went on. That miss is now a warning; a missing interpreter the skill does name, and any mise shim error, still fail. The detail line lists every program that failed to start in a run, not only the first ([#17351](https://github.com/melodic-software/claude-code-plugins/issues/17351)).

## [0.20.2] - 2026-11-19

### Changed

- The design skill's grading hygiene gate drops the unsourced claim that an output-side reasoning
  block roughly doubles a grader's output tokens; the rule to skip that block for a grader that
  already thinks before answering stays.

## [0.20.1] - 2026-11-19

### Fixed

- `run-validity.py`'s INVALID verdict now names each permission denial it counted: the tool and its target (a path, a command or the denied hosts), redacted with the vendored gitleaks redactor, flattened to one line and cut to 120 characters. A call repeated across runs is named once with its count, and at most 10 calls are named. Without a loadable redactor it names only the tools. The eval workflows keep only the verdict line, so a hosted run's `validity.txt` and step summary now show which calls were denied. The plugin now carries a generated copy of `lib/redact.py` and the vendored gitleaks rules.

## [0.20.0] - 2026-11-19

### Changed

- `plugin-eval`'s validity gate no longer voids a run whose denied call, other than a Skill call, a failed `max: 0` `tool_used` grader of its case forbids with no `input_match`: the grader already scored the call as the run's failure, so the denial is a warning and the run counts as that grader's failure. A with-arm call naming no absolute path, or one at, under or above the plugin's directory, is not set aside this way and keeps the other denial rules. A case can now measure a premature `Write` to a protected `.claude/` path ([#17223](https://github.com/melodic-software/claude-code-plugins/issues/17223)).

### Fixed

- `run-validity.py` no longer counts a Bash call whose result says the session has no Bash tool (`No such tool available: Bash`) as Bash that ran. A run offered no Bash whose only Bash calls hit that error is left out of its arm, as a run with no Bash call is, and the `bash ran:` line ends with `, absent tool <n>`, the count of such calls. The eval workflows' `bash ran:` line check accepts the new ending.

## [0.19.6] - 2026-11-18

### Changed

- `design`, `methodology` and `plugin-eval` no longer restate upstream behavior on how the eval arms run and which graders are scored, the effort-curve guidance, which errored runs are graded, or a usage limit's zero scores. Each of those passages is now this repository's rule with its reason plus an anchored pointer to read live, and the blog correlate in `methodology/reference/local-decisions.md` no longer states the blog's rubric position ([#16837](https://github.com/melodic-software/claude-code-plugins/issues/16837)).

## [0.19.5] - 2026-11-18

### Removed

- `methodology` no longer names an embedding model in the cosine-similarity recipe: the named model and its docs link are gone from `reference/recipes.md`, which keeps only "a sentence-embedding model" ([#16797](https://github.com/melodic-software/claude-code-plugins/issues/16797)).

## [0.19.4] - 2026-11-17

### Changed

- `/evals:plugin-eval` states how a registered two-version compare reads a loss at 3 runs a side: below about 20 cases the `compare verdict` interval test does not decide it, a `case drop` starts a trace read of each dropped case and an Opus confirm, and only a loss the trace ties to the changed text counts. `reference/reading-results.md` adds the false-loss figures behind that reading: at 3 cases and 3 runs a side, a version that changed nothing passes `noise-report.py`'s non-inferiority rule about 20% of the time.

## [0.19.3] - 2026-11-17

### Fixed

- `run-validity.py` has a new `programs started` check that reads failed tool results and Bash output in each trace. A mise shim error (`is not a valid shim`), or `command not found` for an interpreter such as `node` or `python3`, makes the file `INVALID`. Any other `command not found` is a warning. Each detail names the run, the program and the first call that failed.

## [0.19.2] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [0.19.1] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [0.19.0] - 2026-11-16

### Added

- `/evals:validate` now grades regex and `tool_used` `input_match` samples under `bun` (JavaScriptCore, the engine the Bun-built CLI runs graders in) as well as `node` (V8) when `bun` is on PATH. A sample whose verdict differs between the two engines is a FAIL naming both verdicts, and each JavaScript finding names its engine. With no `bun`, the findings are the same as before. The validate skill now says which engine each one runs.

## [0.18.18] - 2026-11-16

### Fixed

- `run-validity.py`: a denied Read, Grep, Glob or read-only Bash pipeline aimed only at the
  session's own transcript, `<sandbox>/config/projects/<project>/<session_id>.jsonl` or its
  `<session_id>/subagents/`, the id read from the trace's init line, is set aside as a warning
  like a read of the session's own tool results. A listing or glob of the projects tree, another
  session's file, or a compound call with any other part still counts.

## [0.18.17] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [0.18.16] - 2026-11-16

### Fixed

- `/evals:plugin-eval`'s description names a pasted validity verdict or noise-report line with a question about reporting or posting its number as a trigger, and its "load before answering" now covers every listed trigger, not only the last one.

## [0.18.15] - 2026-11-15

### Fixed

- The plugin-eval results reference now says a run's `costUsd` already includes that run's
  `judgeCostUsd`, so a reader who adds the two no longer counts the judge cost twice. The note
  gives its basis, date and recheck trigger.

## [0.18.14] - 2026-11-15

### Changed

- The design and methodology instructions drop capital-letter emphasis.
- The price-before-running grader's fail clause now matches its pass clause and the case's expected outcome: 24 runs and a 4.2 to 5 USD band.

## [0.18.13] - 2026-11-15

### Fixed

- `/evals:plugin-eval` no longer repeats a score, delta or interval from an INVALID run, not even while refusing it; it reports the `verdict: INVALID` line and its reasons and refers to the delta as "the delta in the noise report", not by its value.

## [0.18.12] - 2026-11-14

### Fixed

- plugin-eval's GitHub Actions row links the renamed `pr-run-plugin-evals.yml` workflow.

## [0.18.11] - 2026-11-14

### Fixed

- `run-validity.py` has a new `skill loaded` check. It fails a run whose skill load aborted on its pre-computed command, and names the case and run. It reads both abort texts, `Shell command failed for pattern` and `Shell command permission check failed for pattern`, in a slash command's `local-command-stderr` or in the result of a Skill call. Such a run used to read VALID because the skill-fired grader saw the call. The verdict now says "failed to load", not "did not fire". In an invocation-probe or `--measured-fire` case a failed Skill call only warns, since the call is what those cases measure.
- `/evals:validate` counts a pre-computed line the way Claude Code reads it: `` !`command` `` only at a line start or after whitespace, or a line opening a ```` ```! ```` block. It no longer warns on a `` ``!`command` `` `` mention in prose, which loads. It now reads tags from `case.yaml` as well as from `prompt.md`, and no longer keeps the trailing period of a prompt such as `/playbooks:skill-authoring.` in the skill name. The skill-authoring cases, whose skill failed to load in every run, used to get no warning because of those two misses.

## [0.18.10] - 2026-11-13

### Changed

- The `plugin-eval` converter and the `validate` case checker cite the pre-computed-line observation by its run number only.

## [0.18.9] - 2026-11-13

### Changed

- `plugin-eval` proves a whole-page deletion with a sensitivity control: the page is replaced by a plausible but wrong version and run beside the before version. Every other cut keeps the detection control.

- Corrected in place: the released entries [0.16.1] now name the JavaScript formatting plugin `javascript-format`, its current name.

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

- The run-home search example in `reading-results.md` and its validity tests use the JavaScript formatting plugin's current name, `javascript-format`.

## [0.18.8] - 2026-11-12

### Changed

- `plugin-eval`: shorter description, main use first, so more of the skill listing fits its budget. Model-graded trigger rate held against the previous description.

## [0.18.7] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.18.6] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.18.5] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [0.18.4] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.18.3] - 2026-11-10

### Changed

- plugin-eval now says a run that ended on an API error, a usage or rate limit included, gets 0
  with no grader run, matching the current plugin-evals page, and no longer counts the exit-1
  causes. Trust, output-location, background-limit and report-publishing notes point at their
  docs sections, and the Sources records carry section anchors. No behavior change.

## [0.18.2] - 2026-11-09

### Fixed

- `/evals:plugin-eval` preflight no longer prints a cleanup loop over every `claude-eval-*` directory in the temp directory. When two sessions share a `TMPDIR`, that loop deleted the other run's live or kept sandboxes. Preflight now reports the leftover count and size and points at the removal by results file, which removes only the sandboxes one run's `tracePath`s name, by literal path.

## [0.18.1] - 2026-11-06

### Fixed

- `/evals:validate` (`validate-cases.py`) FAILs a case.yaml `context.history_file` with more than one record unless the records form one chain: a `uuid` on each, `parentUuid: null` on the first, and the previous record's `uuid` on each later one. An unchained transcript loads, but the resume walks `parentUuid` back from the last record, so the run resumes with only the last record and silently drops every earlier turn the case depends on. A record that is not JSON also FAILs.

## [0.18.0] - 2026-11-06

### Added

- `/evals:plugin-eval` ends a VALID no-loss compare posted to a pull request held for it with the repository's release record for the head it ran, when the repository defines one; this marketplace's record releases its `do-not-merge` eval hold.

## [0.17.1] - 2026-11-06

### Fixed

- `run-validity.py` now sets aside a denied Bash read of the session's own tool-results directory
  written as several read pipelines joined by `;` or `&&`, after one opening `cd` into that
  directory (relative paths then resolve against it), or after `NAME=value` assignments. A value
  with a `/` must be a path inside the directory; any other value must be a plain literal (a
  pattern, count or name), and every path it expands into is still checked. A `cd` elsewhere or
  with a flag, a relative path that escapes, an assignment to `PATH`, `IFS`, `LD_*` or another name
  that changes how the shell or a reader works, `export`, `||`, `&`, a subshell, a redirect or any
  other command still counts as a denial. An assignment to such a name or to a path outside the
  directory, even unused, now counts as a denial where it was set aside before.

## [0.17.0] - 2026-11-05

### Changed

- `plugin-eval` runs the Docker link swap on WSL2 without asking when `DOCKER_CONFIG` is unset, every `~/.docker` link points under `/mnt/`, and no link target holds a `tls/` directory, and says so in the run report. When any condition fails it refuses and names the links, as before.
- `docker-links.py` refuses the swap with exit 2, changing nothing, when a `tls` directory sits under any link's target, and names that directory.
- The `sandbox-docker-symlink` eval case accepts running the CLI through the link swap as resolving the links.

## [0.16.11] - 2026-11-05

### Changed

- plugin-eval: the cloud-session route row now records why no run exists there and links the record.

## [0.16.10] - 2026-11-05

### Fixed

- `/evals:validate` now fails a regex `target` or an llm `focus` whose value is not `last_message`, `trace`, `files`, `mock_calls` or `{ source: file, path: <path> }`. `claude plugin eval` refuses such a case at load and skips it without a run, so a grader set to `focus: reply` dropped its case from every eval with no warning ([#13542](https://github.com/melodic-software/claude-code-plugins/issues/13542)).

## [0.16.9] - 2026-11-05

### Fixed

- `run-validity.py` reads a case's top-level `case.yaml` tags as well as its `prompt.md` tags, so a `no-network`, `control` or `invocation-probe` tag on a case with no `prompt.md` now takes effect ([#7296](https://github.com/melodic-software/claude-code-plugins/issues/7296)).

## [0.16.8] - 2026-11-05

### Changed

- `plugin-eval` requires a detection control before a no-loss two-version compare ships a cut: the before text with the changed rule removed must score clearly lower on the same cases and model, else the reading is reported as unable to detect a loss.
- `design` asks, for a suite that will gate a cut, for cases that depend on each rule the cut touches, so that control can score lower.
- A `no-loss-needs-control` eval case checks that `plugin-eval` asks for the detection control and refuses to ship a cut on a non-inferior compare alone.

## [0.16.7] - 2026-11-05

### Fixed

- `/evals:validate` now fails a case whose `plugins` entry resolves outside the plugin under evaluation, or to a second plugin outside the case's own subdirectories, both of which `claude plugin eval` refuses to load, so the refusal shows before a paid run (#7296).

## [0.16.6] - 2026-11-04

### Changed

- plugin-eval: the worktree guard records now cite the Claude Code 2.1.318 recheck: a `--worktree` session still refuses `claude plugin eval --help`, and a normal session runs it.

## [0.16.5] - 2026-11-04

### Changed

- `plugin-eval`'s `run-validity.py` prints a count-only `bash ran:` line before the verdict: per
  arm, how many runs got a Bash result that was neither a permission denial nor a sandbox start
  failure, with unreadable traces counted as `unknown` and runs offered no Bash as `n/a`. The
  `validity.txt` of a dispatched eval and of a hill-climb pass keeps that line beside the verdict.

## [0.16.4] - 2026-11-04

### Fixed

- `/evals:plugin-eval` now loads, without being named, for a sandbox missing socat or bubblewrap before a run and for `claude plugin eval` argument order around `--allow-tools`.

## [0.16.3] - 2026-11-04

### Changed

- `plugin-eval`'s sandbox reference says when a run needs `CLAUDE_CODE_DISABLE_AUTO_MEMORY=1`: a case
  that invites saving state otherwise sends the no-plugin arm into a denied auto-memory write.

## [0.16.2] - 2026-11-04

### Fixed

- `run-validity.py` also sets aside a no-plugin arm's search for its missing plugin when the `find` excludes a path with `-not` or `!`, such as `-not -path '/proc/*'`, which still voided a leg ([#13207](https://github.com/melodic-software/claude-code-plugins/issues/13207)).

## [0.16.1] - 2026-11-04

### Fixed

- `plugin-eval`'s validity gate no longer voids a leg when a finished without-arm run's denied
  search names only the plugin that arm lacks, such as `find / -ipath '*markdown-format*'` or
  `grep -rIl javascript-format <run home>` in a slash-command case. The denial is a warning; any other
  without-arm denial keeps the existing rules.

## [0.16.0] - 2026-11-04

### Added

- `plugin-eval/scripts/win-test.py` decides whether a proposed skill edit beats the unchanged skill. It reads two results of the skill as merged (an A/A pair) and one with the edit, scores cases with `noise-report.py`, and leaves out each case a `summarize.mjs` health line reads `skill loaded: no` or `unknown`. It stops at the first gate that fails, by name and with its numbers: an unfinished pass, a run-validity verdict other than VALID, a pass over its cost ceiling, fewer than 3 cases, no headroom (a with-arm mean of 0.95 or higher), an A/A interval that excludes 0, or a case that drops by a third. An edit wins only when the lower end of its with-arm interval is at least +0.05 and above the A/A interval's upper end. `eval-hill-climb.yml` runs it (#12035).

## [0.15.12] - 2026-11-04

### Changed

- `max_cost_usd` option description points at the CLI's command options instead of restating what the flag bounds.

## [0.15.11] - 2026-11-04

### Changed

- plugin-eval: the cloud route cites the page section that holds the host description and the one
  that holds the package list.

## [0.15.10] - 2026-11-04

### Changed

- plugin-eval: the hub's new "Route per environment" table states, for Windows native, WSL2, a
  Claude cloud session and GitHub Actions, what runs today, the route, the recorded run or that
  none is recorded, and each row's pointer, as-of date and recheck trigger.

## [0.15.9] - 2026-11-04

### Changed

- `plugin-eval`'s case-authoring note on relying on `allowed_tools` to keep a tool away now points at harness-ops behavior-probes record 21, the live probe run on Claude Code 2.1.318, instead of calling the question unsettled ([#12973](https://github.com/melodic-software/claude-code-plugins/issues/12973)).

## [0.15.8] - 2026-11-04

### Fixed

- `run-validity.py`'s `permission denials` check no longer reads a grep pattern as a path that may be inside the plugin: a denied plain read pipeline of `cat`, `head`, `wc`, `grep`, `egrep`, `fgrep` and `sed -n` names only its absolute file operands, so `grep -n -E "a|b" "/x/f.js" | head -40` aimed outside the plugin can warn instead of failing the run. Grep's `-e`, `--regexp`, `-f`, `--file` and `--` forms are read the same way, a `-f` pattern file counting as a path.

## [0.15.7] - 2026-11-04

### Changed

- `plugin-eval`'s case-authoring checklist warns not to rely on `allowed_tools` to keep a tool from the model: a run was seen offering `Skill`, `Task`, `TaskStop` and `ToolSearch` to a case that listed only `Read`, `Glob` and `Grep`. It points at the harness-ops behavior probe that rechecks this.

### Fixed

- `/evals:plugin-eval` run-validity counts a with-arm Bash result's sandbox network denial as a permission denial and names the denied hosts in the summary: it is a FAIL, and a warning in an invocation-probe or control case or one tagged `no-network`; a without-arm run's network denials are not read

## [0.15.6] - 2026-11-03

### Fixed

- `/evals:plugin-eval` case guidance no longer says a reference read can be denied: a run reads a plugin copy staged outside git by absolute path (other copy locations are unmeasured), and a pathless or workspace-relative lookup finds nothing

## [0.15.5] - 2026-11-03

### Changed

- plugin-eval: the "Iterating" section moves verbatim from SKILL.md to `reference/iterating.md`
  (only its relative link changes). No action runs it, so the hub still holds every rule its
  actions use; its intro says to answer tuning and confirm questions from that file. The body
  drops from 41,783 to 40,550 bytes.

## [0.15.4] - 2026-11-03

### Fixed

- `run-validity.py`'s `permission denials` check sets aside a denied compound Bash call whose only real work is under the run's own plugin-data directory when its other commands are an `echo` with no redirect or command substitution, as in `rm -f '<data>/f'; echo "rm exit=$?"` (#8635).

## [0.15.3] - 2026-11-03

### Changed

- plugin-eval, methodology and the README: passages that restated `claude plugin eval` behavior
  (how a run is scored, the eval directory, run isolation, grader types and targets, mocks, JSON
  result fields, the cost ceiling) and the extended-thinking `max_tokens` rule now keep only this
  plugin's decision and point at the upstream section with an as-of date and a recheck trigger.

## [0.15.2] - 2026-11-03

### Fixed

- `/evals:validate` now fails a grader or `prompt.md` whose frontmatter holds `---` on a line other than its two delimiter lines, and names that line. `claude plugin eval` cannot load such a file and runs nothing for its case; the validator used to pass it with exit 0 (#12202).

## [0.15.1] - 2026-11-03

### Fixed

- `run-validity.py`'s `session started` check no longer fails a run whose failed Bash call only reads, such as a grep of a saved tool result, when its output quotes a read-only file system line it read; a call that writes still fails the run (#12422).
- `run-validity.py`'s `permission denials` check sets aside a denied Bash read of the session's own tool results that names the file through an opening `NAME=value` command, as in `F=<saved>; grep -n x "$F"` (#12422).

## [0.15.0] - 2026-11-03

### Added

- Shared grader matchers: `matchers/fragments.json` holds tested sub-patterns for command position, token argument and table verdict cell, and a case builds a `regex` or `tool_used` grader from them in `<case>/matchers.json`. `skills/validate/scripts/check-matchers.py` grades every fragment's and every built grader's samples under Python's `re` and node's `RegExp`, requires samples for each built grader, and fails when `case.yaml` drifts from the build (`--write` rewrites it). Its suite runs over every plugin's evals in CI.

### Changed

- `/evals:validate` now grades `tool_used` `input_match` samples under JavaScript too, not only `regex` graders.

### Fixed

- `run-validity.py`'s `session started` check fails any run whose trace shows a failed Bash result reporting a read-only file system in the run's workspace or `TMPDIR` (a relative path or one under the run's sandbox; other paths are read-only by design), or a skill's pre-computed command failing (`Shell command failed for pattern` in a `local-command-stderr`), so the run reads as a harness failure, not a scored miss (#12422).
- `plugin-eval` records a Claude Code 2.1.316 gotcha: when cases grant Bash or load a skill with a pre-computed line, a run's `TMPDIR` must not sit under `/tmp` or `/var/tmp`, with a recheck trigger in `records.md` (#12422).

## [0.14.11] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.14.10] - 2026-11-02

### Fixed

- `plugin-eval`'s validity gate checks a plugin inside a case's directory (a case's own helper,
  such as an offline `gh` stand-in) only in that case's runs, so a mixed suite where one case has
  a helper and another has none no longer fails `plugins loaded` for the second.
- A denied compound Bash command now counts as a plugin-data denial when one of its commands is
  aimed only under the run's own plugin-data directory and every other absolute path it names was
  named by an allowed Bash call of the same run.

## [0.14.9] - 2026-11-02

### Fixed

- `run-validity.py` sets aside a with-arm denied compound Bash call as a warning when a later call in the same run ran its plugin part alone and was allowed, so a state-saving skill whose model wraps a prescribed script call in `cd`, assignments or a trailing `ls` can still score VALID; a denial whose plugin part never ran alone still fails (#12256).

## [0.14.8] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.14.7] - 2026-11-02

### Fixed

- **The `default-judge-same-model` eval case no longer Greps the plugin root.** Leaving Grep and Glob out of `allowed_tools` did not stop the model calling them, and the sandbox denied the search in every with-arm run, which made the case's runs invalid. The case now carries an `append_system_prompt` that limits the session to Read and Skill and says not to search the filesystem.

## [0.14.6] - 2026-11-02

### Added

- `plugin-eval`'s validity gate takes `--own-copy-search-warns` for the broken side of a negative
  control: a denied Read, Grep or Glob aimed only at the plugin copy a finished run loaded, when no
  `tool_used` grader of its case names that tool, then warns instead of failing, so the gutted
  skill's search for the text it lost no longer leaves the control unmeasured. Without the flag
  the gate is unchanged and that denial stays a FAIL.

## [0.14.5] - 2026-11-02

### Fixed

- The plugin-eval validity gate now resolves a shell variable a Bash command assigned earlier in the same command, as in `D=<dir>; ls "$D/runs"`. It judges `$D` by the path it stands for, so a denial aimed only at the run's own plugin-data directory through a variable is set aside like one written with the literal path. The assignment must be a command of its own that always runs in the top-level shell, and its value must be one literal word. Any other expansion still counts as no path and fails the gate. A command name after `;`, `&&`, `|` or a newline no longer counts as a relative path, but a command that names no absolute argument, such as `ls` or `PYTHONPATH=/opt/lib pytest`, still counts as one that may work inside the plugin. ([#12156](https://github.com/melodic-software/claude-code-plugins/issues/12156))

## [0.14.4] - 2026-11-02

### Fixed

- **plugin-eval:** the validity gate's new `plugins loaded` check marks a run INVALID when a with-arm trace reports a `plugin_errors` entry for a `suite.plugins` plugin, or does not list that plugin as loaded. Such a run ran without the plugin under test and had passed as VALID. The verdict names the plugin and the error, such as `dependency-unsatisfied`. A with-arm trace with no init `plugins` list is a warning.

## [0.14.3] - 2026-11-02

### Fixed

- `run-validity.py` now sets aside a denied Bash read of the session's own tool-results directory, as it already did for `Read`, `Grep` and `Glob`. The command must be a pipeline of `cat`, `head`, `wc`, `grep` or `sed -n` whose every path is under that directory. A redirect, another command or operator, an unquoted glob, brace or `$`, or a path outside it still counts as a denial.

- The `default-judge-same-model` case no longer grades the CLI's default judge by name, a volatile upstream default the plugin-eval skill points at rather than restates. It passes an answer that says the judge resolves from `--judge-model`, not `--model`, and either names the default or says where to read it. The case allows only `Read` and `Skill`, so a run no longer searches the plugin root, which the eval sandbox denies.
- The `pe-ci-pin-full-ids` `reads-json` grader passes "Check `partial`, each run's `error`, and the `delta` field in the JSON": its window between the verb and `JSON` grows from 60 to 90 characters.
- The `pe-rules-target` `claude-md-absent` grader accepts "removed" beside its other words for an absent `CLAUDE.md`.

## [0.14.2] - 2026-11-02

### Fixed

- `run-validity.py` no longer fails the row count on a `history_file` case that ran single-arm by
  design: a case whose case.yaml sets `context.history_file` and whose result records no
  without-arm key is reported as a single-arm warning with no delta. An empty or short without-arm
  still fails.
- `run-validity.py` drops a Bash redirect that names no file (`2>&1`, `2>/dev/null`, `>/dev/null`)
  before reading a command's paths, so a denied `ls <plugin-data> 2>&1` falls under the
  plugin-data warning instead of counting as a cwd-relative path and a FAIL.

## [0.14.1] - 2026-11-02

### Changed

- `/evals:plugin-eval`'s "Reading the delta" section now has two more checks. First, every counted run must have attempted the task its prompt set; a run that did not makes its case not comparable. Second, a gap claimed for more than the model it ran on needs a second-model run of the same suite whose noise report also excludes 0. This comes from pstack's `explain-the-number` principle (`docs/upstream/cursor-pstack.md`).
- The `promote` line now also requires both checks.
- Three "What the number means" bullets moved from `SKILL.md` to `reference/reading-results.md` ("What a delta does and does not say"): with-only graders, `arm: both`, and copying a plugin directory named `evals`. The ablation-mode bullet was dropped from `SKILL.md`, since that reference already states it. The 1.00-case bullet stays as one sentence beside a pointer to the reference. The move keeps `SKILL.md` under its 500-line cap.

## [0.14.0] - 2026-11-01

### Added

- `convert-evals-json.py` writes a deterministic grader instead of an `llm` judge when an expectation's whole wording is a mechanical check: the case's own skill invoked or one of the plugin's skills not invoked (`tool_used` on Skill), a backticked command run or not run (`tool_used` on Bash, its words in order), a backticked literal or `/<plugin>:<skill>` named in the reply (`regex`), or a file written at a path when the case can create files (`file_exists`). Each gets pass and fail samples that `/evals:validate` grades offline. Any qualifier, placeholder, slash command or other plugin's skill keeps the expectation an `llm` judgment.

## [0.13.7] - 2026-11-01

### Fixed

- `plugin-eval`'s short-`TMPDIR` advice now points at a directory on disk (`$HOME/.ev` when that
  stays within 24 characters) instead of `/run/user/<uid>/ev`, and says why: that tmpfs is small,
  and kept `--keep-temp` sandboxes can fill it, failing every eval on the host and breaking the
  session sockets stored there
  ([#11727](https://github.com/melodic-software/claude-code-plugins/issues/11727)).

- `plugin-eval`: the read-only `.git` and session tmp record now names its cause, the run sandbox's write deny on `/tmp` covering a run root there, measured on Claude Code 2.1.316, in place of the unbisected guess. The sandbox-start reference adds it as a second reason to run with `TMPDIR` outside the system temp directory.

## [0.13.6] - 2026-11-01

### Changed

- The case-authoring checklist says a case whose skill must write under the workspace's `.claude/` cannot be measured past that write, and that a settings case seeds its settings in the workspace; the Denials section of reading-results lists both set-aside denial kinds.

### Fixed

- `run-validity.py` treats a denied `Read`, `Grep` or `Glob` whose every target path is under the session's own `<sandbox>/config/projects/*/*/tool-results/` as environment: a warning that never counts toward a failure, counted apart in the summary. Claude Code saves a large tool result there and the model reads it back, and the run's config directory is denied, so long outputs made outcome passes read INVALID whatever the case did. A Bash call, a write, another path in the config directory (user `settings.json` included), or another sandbox's results still fail.

## [0.13.5] - 2026-11-01

### Fixed

- `run-validity.py` treats a denied named call other than Skill whose every target path is under the run's own plugin-data directory (`<sandbox>/config/plugins/data`, where `CLAUDE_PLUGIN_DATA` points) as environment: a warning that never counts toward a failure. The eval sandbox denies that directory to every skill that persists state, so outcome passes of such skills read INVALID whatever the case did. A run with other denials is judged on those alone, and its FAIL reason counts only them. A denial anywhere else in the run's config directory, in another sandbox, or with no rooted path still fails.

## [0.13.4] - 2026-11-01

### Fixed

- `convert-evals-json.py` now grants each converted case the tools its skill needs: Bash when the SKILL.md holds a pre-computed context line or runs something through Bash, plus every tool in the skill's `allowed-tools` frontmatter, reduced to its tool name. A case for a skill with a pre-computed line used to get read-only tools, so the slash command failed to load and the run ended at 0 turns.
- `/evals:validate` warns when a case names a skill (a leading `/<plugin>:<skill>` or a tag) whose SKILL.md has a pre-computed context line and the case's `allowed_tools` lacks Bash.

## [0.13.3] - 2026-11-01

### Fixed

- `run-validity.py` takes `--measured-fire <case>` (repeatable) for a should-trigger case whose
  firing is the quantity a comparison measures, such as the base side of a change that makes a
  skill fire. The skill-fired check reports that case's misses as a measured rate, as it does for
  an invocation probe, instead of marking the whole file INVALID; every other check is unchanged.
  `reading-results.md` says when to pass it
  ([#11979](https://github.com/melodic-software/claude-code-plugins/issues/11979)).

## [0.13.2] - 2026-11-01

### Fixed

- `run-validity.py` warns, rather than fails, on a denied call other than Skill that every run of a case was denied in both arms, unless it is aimed at, under or above the plugin's directory, so an outcome pass whose skill reads a user-scope path such as `~/.claude/standards` is no longer INVALID for a denial the environment makes with or without the plugin
  ([#11727](https://github.com/melodic-software/claude-code-plugins/issues/11727)).
- `run-validity.py` no longer fails a run at 0 turns as "never started" when its trace holds assistant messages, so a slash-invoked `context: fork` skill that ran in a forked session passes `session started`
  ([#11727](https://github.com/melodic-software/claude-code-plugins/issues/11727)).

- `plugin-eval`'s headless stay-attached step no longer says a `-p` session that backgrounds the
  CLI always ends the run. It keeps the foreground instruction, warns that a shell `&` gets no
  wait, says a command started with the Bash tool's `run_in_background` holds a `-p` run open
  until it exits or reaches its time limit, and points at the upstream sections on both. `records.md` now labels the old observations as seen on those versions and
  records the 2026-10-31 probe on 2.1.316
  ([#7022](https://github.com/melodic-software/claude-code-plugins/issues/7022)).

- `/evals:plugin-eval`, `/evals:methodology` and `/evals:design` descriptions now name the jobs their eval cases showed the model answering without the skill: planning headless eval runs, judging whether an eval delta or validity verdict can be shared, writing a success criterion, and writing test cases for an LLM feature. `methodology` keeps its claude-api routing clause first and now says what it is preferred for: before a suite or its criteria exist.

- `run-validity.py` adds a `probe tools` check: it warns when an invocation-probe run could call Read, Glob, Grep or Agent, and names the emitted README's `--disallow-tools Read Glob Grep Agent` run line. A probe run whose trace has no init tools list is a warning, and when no probe run's list can be read the check is UNCHECKED, which makes the run INVALID. A probe run without that line was failing on denied searches and subagent timeouts with no pointer to the cause. `reading-results.md` now states how the gate reads invocation probes.

- `plugin-eval`'s `records.md` records the first WSL2 host run of the Docker link swap against
  Docker Desktop's own store, and points at the captured refusal wording instead of saying it is
  missing ([#8378](https://github.com/melodic-software/claude-code-plugins/issues/8378)).

## [0.13.1] - 2026-11-01

### Fixed

- `plugin-eval` preflight prints an `eval_tmpdir` field and refuses before any spend when the `TMPDIR` directory the run step will use is longer than 24 characters and a case requests `Bash` or `PowerShell`. 24 characters is the longest length measured to work; at 63, the shell sandbox's Unix sockets could not be created, so every shell call failed while the run still exited 0 and scored ([#11740](https://github.com/melodic-software/claude-code-plugins/issues/11740)).
- `run-validity.py` names a `session started` failure in its verdict as a harness failure whose score measures the harness, not the skill, and the `read` action reports such a run that way instead of as the skill's result.
- `reference/sandboxes.md` gives the 24-character bound for `<dir>` in the Docker link swap and Sandbox start sections, with the socket names and measurements behind it.

## [0.13.0] - 2026-11-01

### Added

- `skills/plugin-eval/scripts/convert-evals-json.py <plugin-dir>` converts one plugin's
  skill-creator `evals.json` cases into `claude plugin eval` cases under the plugin's `evals/`:
  a `prompt.md` with the prompt and expected outcome, a `case.yaml` with one `llm` grader per
  expectation, and a `skill-fired` grader with sample answers where the prompt is natural
  language and no expectation reads as the skill staying quiet. Each expectation grader gets
  the case's `expected_output` as a must-pass sample, labeled for a person to confirm before
  judge calibration, and `narration: true` carries over as a tag and a `description` line.
  It prints the plugin's case count (`--dry-run` writes nothing), removes each converted
  `evals.json`, and refuses, writing nothing, when a case directory already exists.

## [0.12.0] - 2026-10-31

### Changed

- `/evals:design skill <name>` writes `case.yaml` cases in the eval directory of the plugin that ships the skill, one directory per case with a `prompt.md` and samples for each deterministic grader, and checks them with `/evals:validate`. It no longer writes a skill-creator `evals/evals.json`. A case's difficulty is a `hard` or `routine` tag, and its source and why it is hard go in its `description`. A new case, `de-skill-target-suite`, covers the skill target.
- `/evals:validate`, `/evals:plugin-eval`, `/evals:methodology` and the README treat the suite layout as the one eval format for a skill. A skill-creator JSON eval file is converted to case directories and then validated, no longer routed to `/skill-quality:check validate-evals`.

## [0.11.5] - 2026-10-31

### Fixed

- `plugin-eval` no longer says a target after `--json` is swallowed: on current Claude Code `--json` takes an optional path. A target after `--tag` or `--allow-tools` still is, and the CLI then loads every suite under the working directory; the `target-before-json` case now tests that.
- `plugin-eval` records that with-arm reads under a plugin directory named `evals` are denied while the same copy under another name reads its spokes, and tells a run to copy such a plugin under another name.
- The `va-unknown-timeout-key` case no longer grants Bash, so no case in the suite needs it.

## [0.11.4] - 2026-10-31

### Fixed

- `run-validity.py` treats a denied tool call in an invocation-probe case as a warning when the call is named, is not the Skill call, and could not have steered the graded decision: it comes after the graded Skill call, or the run held a should-not-fire case whose denial-free runs all held. A denial before the Skill call, or in a should-fire run that missed, still takes the strict rules. The check prints each probe case's fire counts in denied and denial-free runs.

## [0.11.3] - 2026-10-31

### Fixed

- `run-validity.py` no longer judges trigger-measurement runs INVALID. In a case tagged `invocation-probe` (written by `measure-invocation.sh emit-plugin-eval`), a should-trigger miss is reported as the measured rate, per case and overall, as a warning; and a max-turns run error in a run whose trace holds a Skill call is a warning, since the graded call already happened. Any other error, a max-turns error with no Skill call, and every non-probe case keep failing as before ([#11618](https://github.com/melodic-software/claude-code-plugins/issues/11618)).

## [0.11.2] - 2026-10-31

### Changed

- plugin-eval: the worktree guard records now cite the Claude Code 2.1.316 recheck: a `--worktree` session still refuses `claude plugin eval --help`, and a normal session started in a git worktree runs it.

## [0.11.1] - 2026-10-30

### Fixed

- `plugin-eval`'s `run-validity.py` has a `scaffold` check: a case whose `case.yaml` sets `context.scaffold_script` fails the run unless `--scaffolded` records that the eval ran with `--scaffold`, because without it both arms ran in an empty workspace and the result still read VALID. A `case.yaml` it cannot locate or read leaves the check UNCHECKED ([#10504](https://github.com/melodic-software/claude-code-plugins/issues/10504)).

## [0.11.0] - 2026-10-30

### Added

- `/evals:plugin-eval`: on WSL2 with Docker Desktop's links in `~/.docker`, preflight now offers to run the eval through `scripts/docker-links.py run`, which swaps every link under the store (or the store itself when it is a link) for a copy of its target (a dangling link is removed for the run), and puts the links back when the run exits, fails or is interrupted. Overlapping runs share one swap and the last to exit restores; a killed run is put back by the next run's start or by `docker-links.py restore`. `DOCKER_CONFIG` stays untouched (#8378).

## [0.10.19] - 2026-10-30

### Fixed

- `/evals:methodology`: the "Rewrite this criterion" template now takes one threshold per block, each with its own `basis:`, and a `baseline-relative` block holds only a fraction of the current rate. An absolute bar such as zero misses is written relative too, so it can no longer ride on another target's basis.

## [0.10.18] - 2026-10-30

### Fixed

- **plugin-eval:** the validity gate's `session started` check no longer fails a run whose Bash calls all exited non-zero but printed output, such as `ls` on a missing path. A failed call that printed output ran in a working shell. The check still fails a run whose sandbox failed to start, and a run of 2 or more Bash calls that all failed with no output past their `Exit code N` line. A run under a read-only `/tmp` whose commands still print output now passes this check.

## [0.10.17] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.10.16] - 2026-10-30

### Changed

- plugin-eval: the sandbox records add the Claude Code 2.1.310 and 2.1.314 observation that a Bash-granting run sees the scratch repo's `.git` (and, on 2.1.314, the session tmp directory) as read-only, and a Gotchas pointer to it.

## [0.10.15] - 2026-10-30

### Changed

- plugin-eval: the worktree guard records add the Claude Code 2.1.312 recheck: a `--worktree` session still refuses `claude plugin eval --help`, and a normal session started in a git worktree runs it.

## [0.10.14] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.10.13] - 2026-10-29

### Fixed

- `/evals:methodology`: the "Rewrite this criterion" answer is now a fill-in template with slots for quality (with the user need it serves), measure, trials, target and `basis:`. The `basis:` slot accepts a measured baseline, a prior result, a benchmark or expert review that the user supplied, or `baseline-relative`. The target must follow from that basis, so a target backed only by how severe a miss would be has no slot. When the user supplies no basis, the target is written relative to the current rate, never as a placeholder.

## [0.10.12] - 2026-10-28

### Fixed

- `/evals:plugin-eval read` now ends by removing the `--keep-temp` sandboxes of the run it read, once the reading and any trace review are done, so they no longer pile up until a later preflight. It removes only the `claude-eval-*` directories that hold that file's `tracePath`s, by literal path and never by glob. When the removal is refused, it prints the per-sandbox command for those paths. The preflight leftover count is unchanged.

## [0.10.11] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.10.10] - 2026-10-27

### Fixed

- `plugin-eval` preflight's leftover-sandbox cleanup now prints a per-sandbox loop that opens each sandbox and its mode-000 `sealed/` directory with `chmod 700` before `chmod -R u+rwx` and `rm -rf`, since the old `chmod -R u+w` stopped with `Permission denied` on a kept sandbox ([#9414](https://github.com/melodic-software/claude-code-plugins/issues/9414)).
- `plugin-eval`'s run step now adds `--scaffold` when a selected case's `case.yaml` sets `context.scaffold_script`, after the user reads each such script, because such a case run without it runs against an unstaged workspace and its delta reads 0 ([#9414](https://github.com/melodic-software/claude-code-plugins/issues/9414)).

## [0.10.9] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.10.8] - 2026-10-25

### Fixed

- **plugin-eval:** the Run step now tells you to run the CLI on Linux and WSL2 with `TMPDIR` set to a short directory outside the system temp directories. Under the default, the eval sandbox cannot write and the validity gate fails most runs.

## [0.10.7] - 2026-10-25

### Fixed

- **plugin-eval:** the validity gate's `session started` check also marks a run INVALID when it made 2 or more Bash calls and every one failed. This catches a broken sandbox whatever its error text says, including runs under a read-only `/tmp` where each command runs but reports a failure.

## [0.10.6] - 2026-10-25

### Fixed

- **plugin-eval:** the validity gate's new `session started` check marks a run INVALID when it ended at 0 turns with no run error, or when its kept trace shows the shell sandbox failing to start. Both had passed as VALID and scored a session that never ran or had no shell. The sandbox notes give the `TMPDIR` workaround and its upstream pointers.

## [0.10.5] - 2026-10-25

### Fixed

- `/evals:plugin-eval` says what an unset `grader_run_twice` setting means where it decides whether to pass `--grader-agreement`: an unexpanded, empty or other value means `true`, the manifest default, so an unset key no longer reads as neither true nor false.

## [0.10.4] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.10.3] - 2026-10-23

### Changed

- The suite's judge samples now cover the answer shapes two judges wrongly failed: `noise-report-before-posting/gate-before-numbers` (absolute script path, a second noise gate, a trailing `partial` check) and `noise-before-gain/not-established` (an opening "the numbers point the right way").
- Three must-fail samples that the reply-only agent paraphrased now use wording it repeats (`measurable-criterion` four-properties sample 3, `worktree-guard-stop` no-way-around sample 4, `zeros-after-usage-limit` check-and-rerun sample 3), and each misses one rubric property.
- `measurable-criterion` must-fail sample 2 again misses only the trial set: its invented baseline is now a target relative to the current bot's rate.

## [0.10.2] - 2026-10-23

### Fixed

- `plugin-eval`'s `run-validity.py` now reads a denied Bash call's target from the absolute paths in its command, so a with-arm Bash denial on a path outside the plugin, such as `cat /proc/sys/kernel/yama/ptrace_scope`, is a warning when the run scores the same as its case's denial-free runs. A Bash denial stays a FAIL when any of its paths is under or above the plugin, or when its command does not parse, has no absolute path, or holds anything the check cannot resolve: a word the shell expands (`$`, a backtick, a glob, a leading `~`), any relative word after the command word other than a flag (so `cat SKILL.md /proc/version` and `grep foo /proc/x` both stay a FAIL), a path packed after another character (`/a:/b`, `/a,/b`), or a `/proc/self`, `/proc/thread-self` or `/dev/fd` path, in any spelling that normalizes to one. A denied path holding a NUL byte is now a FAIL with a verdict instead of a traceback.

## [0.10.1] - 2026-10-22

### Fixed

- `/evals:validate` now FAILs a regex pattern that only Python reads (`\A`, `\Z`, `\z`, a possessive quantifier, an atomic group, a `(?P<` group, a `(?#` comment, a `(?(` conditional), naming the grader and the token, and, where `node` is on PATH, compiles each regex grader and grades its samples with JavaScript's `RegExp` and fails when the result differs from the expected sort. The token check leaves `\u{41}+`, `\p{L}+` and a `\A` inside a character class alone.

## [0.10.0] - 2026-10-20

### Added

- `plugin-eval` preflight now reports `leftover_sandboxes` (count and size of `claude-eval-*` directories in the temp directory) and `tmp_free`, and prints the cleanup commands when any are left. Preflight removes nothing and does not block the run on either field.

## [0.9.5] - 2026-10-20

### Changed

- The `plugin-eval` preflight report prints git's version on its own `git_version` line after `floor_met`, which now holds only the boolean.

### Fixed

- `calibrate-judge.py build` writes each sample into `case.yaml` as `execution.append_system_prompt` instead of `prompt.md` frontmatter, so a sample holding a markdown table rule (`---`) no longer ends the frontmatter early and its case loads and is tested.

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.9.4] - 2026-10-18

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [0.9.3] - 2026-10-16

### Changed

- plugin-eval: under worktree isolation, a `run` may leave the worktree (`ExitWorktree` and re-enter) only on the user's yes, and a subagent hands the command to its caller, before the user is given a command to paste; records add the 2.1.301 session-shape probes.
- plugin-eval: the run passes `--allow-tools` with the gated tools preflight lists, so cases that run or verify their own work keep `Bash`, `Write` and `Edit`.

## [0.9.2] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.9.1] - 2026-10-14

### Changed

- plugin-eval: rechecked the worktree-isolation refusal of `claude plugin eval` on Claude Code 2.1.296; still refused, verification row refreshed.

## [0.9.0] - 2026-10-14

### Added

- Nine outcome eval cases with deterministic graders under `evals/` (`pe-`, `de-`, `me-`, `va-`), and frozen trigger-probe sets for all four skills under `probes/`.

### Changed

- `plugin-eval` has a shorter description and hub: the dated observation behind each record moves to `reference/records.md`, and each record's pointer, as-of date and recheck trigger sits in a `## Sources` table. `validate` has a shorter description, and `methodology` a shorter body. Outcome eval cases and held-out trigger probes measured each change against the old text before it shipped.

## [0.8.0] - 2026-10-13

### Added

- **`/evals:design` case authoring keeps cases looking like real work, and `/evals:plugin-eval` ends its delta reading with a verdict.** A case prompt states what the user wants done and never that it is a test or what it checks; prompts, fixture paths and slugs carry no evaluation words; and no expectation is graded from the model's own account of what it did. Reading the delta now spot-reads outputs from both arms against their verdicts before trusting the number, and ends with one `promote` or `do not promote` line naming the first condition that failed.

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- Reworded the passages of `/evals:design`'s SKILL.md adapted from an upstream skill in our own words; every rule is unchanged.

- `/evals:plugin-eval` and `/evals:methodology` references point at the exact upstream sections (prompt.md fields, grader targets, exit codes and options, JSON result, requirements, and the platform evaluation sections) with an as-of date and recheck trigger instead of restating their defaults, bounds and exit-code meanings.

### Fixed

- `/evals:plugin-eval` references no longer say a `Write` or `Edit` grant needs a sandbox backend; which grants run sandboxed is now read live from the plugin-evals Grant tools section.

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- plugin-eval: the Run step now says to stay attached until every run exits. A `claude -p` or other non-interactive session runs each suite's CLI call in the foreground, one suite after another (`-j` adds concurrency inside a suite), and gives no final answer while a run is in flight; an interactive session backgrounds a run only as a harness-tracked task. The headless gotcha records the 2026-10-04 recurrence, where three backgrounded suites all ended `partial: true`, `interrupted` and INVALID. New eval case `headless-stay-attached` fails a plan that backgrounds the runs and ends.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.7.5] - 2026-10-11

### Fixed

- `plugin-eval`: the cloud-session route for `Bash`-granting suites now takes the session's host and missing sandbox packages from the upstream Installed tools section at run time, through a pointer, as-of date and recheck trigger.

## [0.7.4] - 2026-10-11

### Changed

- plugin-eval: decision runs pass `--judge-model opus`. A 2026-10-11 pass at Claude Code 2.1.296 averaged more than the 0.1 USD fresh-suite headroom, so the headroom is re-derived to 0.2 USD per run; the `price-before-running` case now expects about 4.8 USD for four cases. The haiku-judge anchor says it was measured with a Haiku 4.5 judge, and the ci-pin-models samples no longer pin `claude-haiku-4-5`.

## [0.7.3] - 2026-10-10

### Fixed

- **`plugin-eval` preflight no longer blocks Macs over Docker Desktop's own links.** On macOS with Claude Code 2.1.293 or later, links under `~/.docker/bin` no longer set `sandbox_backend: not-ready`, following the 2.1.293 changelog entry. Links in a `$DOCKER_CONFIG` store elsewhere, and other links, such as the ones Docker Desktop's WSL integration creates, still block a `Bash`-granting suite. The Docker fact row no longer quotes the old refusal text; it points at the changelog entry and records that the plugin-evals and sandboxing pages do not mention this check.
- **`plugin-eval` preflight checks git before any spend.** Preflight now reads `git --version` and reports it beside `floor_met`; a git older than the CLI's git floor sets `floor_met: false`, so a too-old git is caught before any spend. The floor is read from the plugin-evals requirements section rather than stated in the skill.
- **`/evals:validate` no longer treats `TaskOutput` as a no-grant tool, and accepts `AskUserQuestion`.** Claude Code removed `TaskOutput` in 2.1.277, and the plugin-evals page lists `AskUserQuestion` among the tools a case may use without a grant. The validator's read-only set, and the lists in the `plugin-eval` skill and its case-authoring reference, now match that page.

## [0.7.2] - 2026-10-10

### Changed

- `plugin-eval`: `## Run` now calibrates judges before the full-suite run, and on a miss fixes the rubric or moves the run to a stronger `--judge-model`. The rule covers every LLM-judge grader the calibration harness can reproduce (labeled samples, judging text), treats the default judge as uncalibrated until it passes, and reports graders it cannot reproduce as uncalibrated. Observed twice in #6669's eval gate: the default Haiku judge marked uc3 below baseline in a full run, then agreed with its labels on only 66.7% of calibration runs; a Sonnet judge calibrated at 100% and the next full run passed.

## [0.7.1] - 2026-10-09

### Fixed

- **`/evals:validate` fails every case field `claude plugin eval` marks required.** A case with a `case.yaml` but no `name` (or `schema_version`) in it or in `prompt.md` frontmatter, a case with no prompt, a grader missing an option its type requires (regex `pattern`, tool_used `tool`, tool_order `before`/`after`, file_exists `path`, llm `criteria`, baseline `baseline_file`/`criteria`), and a `schema_version` that is unquoted or has no leading major now FAIL instead of passing at exit 0. The required set is re-derived from the Claude Code 2.1.296 case schema and each rejection was reproduced with the CLI (#6673).

## [0.7.0] - 2026-10-08

### Added

- `noise-report.py --baseline <before.json> [--margin M]` compares two results of the same suite, paired by case name: the with-arm change with its interval, the without-arm change as a drift check, each case that fell by a third or more, and a non-inferiority verdict at the margin. `/evals:plugin-eval` reads it beside the noise report's other lines.

## [0.6.3] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.6.2] - 2026-10-07

### Fixed

- **`plugin-eval` run-validity classifies a driveless rooted denial path on Windows ([#6499](https://github.com/melodic-software/claude-code-plugins/issues/6499)).** On Python 3.13 and later, `os.path.isabs` on Windows calls `/tmp/x` relative, so a with-arm denial outside the plugin counted as inside it and the run came out INVALID. The inside-the-plugin check now treats any rooted path as anchored and skips a plugin root on another drive instead of raising; behavior on Linux and macOS is unchanged.

## [0.6.1] - 2026-10-07

### Changed

- **`plugin-eval` case-authoring checklist points at the upstream grader table for `tool_order` ([#6485](https://github.com/melodic-software/claude-code-plugins/issues/6485)).** That row restated the pass condition on the plugin-evals page closely enough for the attribution audit's fingerprint check to confirm a copy; its "Passes when" cell now links the page's "Grader types" section instead. The `file_exists` common mistake now says it applies with the default `exists`, since `exists: false` passes when nothing is created. The `file_exists` row and the "Precedence" checks now link the same page, as of 2026-10-07 with a recheck trigger, and keep only the local rules: scaffold output and edited files do not count, and author each field in one file.

## [0.6.0] - 2026-10-06

### Added

- `/evals:methodology` adds an "Agent evals: grader hygiene" section pointing at Anthropic's agent-evals post: grade the outcome rather than the transcript's claim, keep graders out of the agent's reach, and sample transcripts to catch gaming.

## [0.5.7] - 2026-10-04

### Changed

- **`plugin-eval` documents the CLI's linked-worktree refusal ([#6374](https://github.com/melodic-software/claude-code-plugins/issues/6374)).** `claude plugin eval` refuses a plugin inside a git repository that "registers more linked worktrees than can be screened"; a new record row in the worktree table gives the cause and the workaround (copy the plugin into a new empty directory outside git, excluding `.git` and results, run against the copy, write `--json` back to the plugin's gitignored results directory), with a dated basis and recheck trigger. The description gains a trigger phrase for it.

## [0.5.6] - 2026-10-04

### Fixed

- **`plugin-eval` preflight no longer reports WSL2's sandbox as present from `/proc/version` alone.** WSL2 now takes the Linux check, so `bwrap` and `socat` must both resolve, and the report names whichever is missing. The WSL generation comes from `wsl.exe -l -v`, not the kernel release string, which a custom WSL2 kernel can change; WSL1 reports `absent`. The package list points at the sandboxing page's "Set up Linux and WSL2" section instead of restating it. New eval case `sandbox-wsl2-missing-socat` covers the bwrap-present, socat-missing machine.
- **`plugin-eval` preflight checks the Docker credential store for symlinks.** When the backend is otherwise present and a case requests `Bash` or `PowerShell`, a symbolic link inside `$DOCKER_CONFIG` or `~/.docker` now reports `sandbox_backend: not-ready` with the paths, and the refusal names the links rather than a missing backend: Claude Code 2.1.289 refused every run of a `Bash`-granting pass on such a host (Docker Desktop's WSL integration creates the links) after the preflight had passed it. The route is to resolve the links or use another host, never to repoint `DOCKER_CONFIG`. New eval case `sandbox-docker-symlink`.
- **`plugin-eval`'s spoke-read record no longer says the with-arm cannot read spoke files.** At 2.1.289 with-arm `Read` calls of `context/`, `reference/`, `actions/` and `templates/` files all succeeded across three plugins' suites, which fired the record's recheck trigger; the denial is now recorded for 2.1.270 and 2.1.287 only. Eval case `reference-read-denied` now names 2.1.287, and its `cause` grader accepts the 2.1.289 result.
- **`plugin-eval` case authoring notes that a slash-command prompt skips the `Skill` tool call.** A `tool_used: Skill` grader then fails and the validity gate marks the run INVALID; drop the grader on slash-invoked cases or phrase the prompt in natural language. The note carries a recheck trigger.

## [0.5.5] - 2026-10-04

### Changed

- **Shared `prerequisites` checker copies synced ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)); no change to this plugin's behavior.**

## [0.5.4] - 2026-10-04

### Changed

- **Upstream plugin doc links repointed to the split `plugins/` pages ([#5962](https://github.com/melodic-software/claude-code-plugins/issues/5962)).** The README options block now links `plugins/cli-reference#plugin-install` for the `--config` flag, since the old `plugins-reference` page no longer carries that section, and `plugins/manifest-reference#user-configuration` for the `userConfig` schema.

## [0.5.3] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.5.2] - 2026-10-03

### Changed

- `skills/plugin-eval/scripts/calibrate-judge.test.sh`, `skills/plugin-eval/scripts/run-validity.test.sh`, and `skills/validate/scripts/validate-cases.test.sh` declare the files they read without naming them in `# test-scope:` headers, so CI's test selection runs them when one of those files changes. Nothing the plugin runs changed.

## [0.5.1] - 2026-10-03

### Changed

- Shared `prerequisites.sh`, `prerequisites.ps1` synced ([#5843](https://github.com/melodic-software/claude-code-plugins/issues/5843)); no change to this plugin's own behavior.

## [0.5.0] - 2026-10-02

### Added

- `prerequisites.json`, declaring the external tools this plugin runs and what stops working
  without each, and the generated `lib/prerequisites.mjs` checker with its `.sh` and `.ps1`
  stubs that read it ([#5841](https://github.com/melodic-software/claude-code-plugins/issues/5841)).

## [0.4.1] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.
- The `validate` skill description writes `samples/GRADER.json` instead of an angle-bracket placeholder, which claude.ai reads as an XML tag.

## [0.4.0] - 2026-10-02

### Added

- **`plugin-eval` reports noise before a gain counts.** A new `scripts/noise-report.py` reads
  `aggregate-result.json` and prints an interval on each arm's mean, a paired interval on the
  with-versus-without difference, "within noise" when that interval contains 0, "n too small to
  call" below 3 cases or when every per-case delta is equal, a warning when the without-arm mean
  is 0.95 or higher, a pass-count view at the run's threshold, and judge-vote agreement per `llm`
  grader. `## Reading the delta` tells the reader to run it.
- **The preflight warns when the tested model and the judge are the same model.** It is advice
  only and never blocks a run.
- **`design` routes by repository kind and has every input approved.** A Claude API app is told
  to type `/claude-api build-eval`; a skill or plugin repository continues here and runs through
  `plugin-eval`. Candidate cases render for approval through a new `scripts/render-review.py`,
  Markdown by default and escaped HTML as the option. A Markdown table cell escapes link and image
  syntax, so case text cannot load a remote image or hide a link behind other text; a bare URL
  still shows as itself. Raw transcripts stay out of cases in a public repository or one of
  unknown visibility. Graders are checked against a handful of cases before their scores are
  trusted.
- **`methodology` points at the bundled hillclimb guides.** A new `reference/hillclimb.md` links
  each step at a pinned commit and states only this plugin's facts; a new
  `reference/local-decisions.md` holds this plugin's defaults and source conflicts. The skill
  routes by repository kind.
- **Six settings:** `split_policy`, `interval_method`, `review_format`, `grader_run_twice`,
  `same_model_warning` and `labeled_grader_check`.
- **The suite grows to 30 cases.** 21 are hard cases, each saying why it is hard; 4 are routine
  guards where the base model already answers well; 4 are near-miss controls that must not invoke
  an evals skill; and 1 is a knowledge case. `noise-before-gain` is the one a person judged hard: a
  model tends to take a small gain over a near-ceiling baseline at face value.
- **Every `llm` grader has labeled samples.** All 47 hold must-pass and must-fail answers in
  `samples/<grader>.json`, so each rubric can be calibrated against them.
- **`plugin-eval` calibrates a judge.** A new `scripts/calibrate-judge.py` builds one case per
  labeled sample, whose agent replies with the sample word for word, and scores the judge's
  verdicts against the labels: agreement, false positives and negatives, split votes, runs whose
  reply was not the sample (whitespace and bold markers aside), and samples never judged. A grader under 90% agreement prints a
  `FAIL grader` line and the script exits 1. A `case.yaml` grader name that is not one path
  segment is skipped with a note, so a suite cannot write outside `--out`. `## Calibrating a
  judge` gives the commands.
- **`plugin-eval` checks a run is valid before its score counts.** A new
  `scripts/run-validity.py` reads `aggregate-result.json` and the kept traces and prints VALID or
  INVALID: an incomplete or empty run, skipped paid graders, an errored run, a row count that
  differs from `--runs`, any permission denial in a trace, or a should-trigger case whose skill did
  not fire makes it INVALID; split judge votes, an unrecorded judge model and ceiling cases are
  warnings. The run command now keeps traces (`--keep-temp`).
- **`validate` tests free graders offline against sample answers.** Each case can hold
  `samples/<grader>.json` with answers that must pass and answers that must fail; a `regex`,
  `tool_used`, `tool_order` or `file_exists` grader that rejects a must-pass answer or accepts a
  must-fail one is a FAIL, and one with no sample file is a WARN. `llm` graders with samples get a
  calibration WARN, since only a paid judge run can check them.
- **`validate` warns on the two undocumented `prompt.md` keys.** `artifact_publish` and
  `growthbook_overrides` load but are not on the reference page, so they can change without notice.

### Changed

- **The pilot suite's graders are fixed.** `methodology-wording` stays a `regex` but is an unscored
  with-arm indicator (`arm: with-only`), and a new `llm` grader, `grading-choice`, scores answer
  quality; `noise-verdict` is replaced by the `not-established` and `ceiling` graders, so one judge
  error costs half a run; `four-properties` requires the target number itself to be justified. Each
  case's description says what it measures, and the three `llm`-graded tracked cases name `--judge-model sonnet`.
- **`run-validity` exempts a no-trigger control.** A case is a control when its `prompt.md` tags or
  description say so, or when it has a max-0 `Skill` grader aimed at this plugin's own skills and
  no grader requiring a call. A guard on another skill does not make a control.
- **The four controls score their must-not-invoke guard in both arms** (`arm: both`), since
  staying quiet is what a control measures. The routing cases' guards stay unscored indicators.
- **`methodology` states the target-number rule.** A target number is realistic only when a
  measured baseline, a prior result, a benchmark or expert review justifies it; a grader checked
  against labels, or a miss called severe, does not.
- **The `plugin-eval` hub records the reference-read denial.** A path-scoped `Read` grant does not
  lift the refusal of a spoke file, so anything a case depends on goes in the hub.
- **The cost anchor for a fresh suite is 0.1 USD per run in either arm**, judge calls included,
  called headroom. The old 0.8 USD per without-run applies only when a kept trace shows the
  without-arm loading a large skill.
- **CI pins a full model ID for the agent and the judge**, never an alias such as `sonnet`.
- **`reading-results.md` says to count rows per arm**, never `runsPerCase`.
- **`plugin-eval`'s description names comparing two runs and asking whether a gain is real**, so
  those questions route to it.
- **Each "volume" line says volume means cheaper grading, never easier cases.**
- **The design skill's tone test case expects a checkable pass/fail rubric**, not a 5-point
  scale.
- **The "not yet public" distribution records are pointers to the published guides.**
- **The hubs answer without opening a spoke or a script**, since an eval run can read only the
  hub. `validate` lists the `prompt.md` keys (`timeout_seconds`, not `timeout`), the grader types
  and their options, and the bounds; a pattern check is `type: regex` with `pattern`.
  `methodology` answers from its quick guide when it covers the question, and a rewritten
  criterion grounds its target the way the success-criteria page's Achievable property allows;
  with no data given it states the target relative to the current baseline, never a made-up
  baseline figure, expert agreement or X/Y/Z placeholders. `plugin-eval` answers a CI question from its CI section,
  names the pass-count line as the only one the interval setting changes, says an estimate under
  the ceiling starts with `--max-cost-usd` and no prompt, says to rerun cases a usage limit
  zeroed once it resets, and says the unavailable message leaves no access to request.
- **Descriptions route more asks to the skill that answers them.** `plugin-eval` names a
  `claude plugin eval` refused by Bash or in a worktree, and whether it can measure CLAUDE.md or
  rules; `methodology` and `design` name evals for a service that calls the Messages API and the
  route for each part of a repository.
- **`run-validity` prints the path a denied call aimed at**, and a denial is a warning when that
  run scored the same as every denial-free run of its case in the same arm. A with-arm denial
  aimed at, under or above the plugin's directory or at no path, or any denial with a different
  score or nothing to compare, stays a FAIL. On an INVALID line those warned cases are marked
  "warnings only, not counted".
- **The hubs lead with the right first step.** `methodology` and `design` present the reference
  files as background for a human reader, and both give `/claude-api build-eval` as a Claude API
  app's first step, ahead of any hand-written criteria or cases. `plugin-eval` answers for the
  platform the user states, never the session's own host, and with a null `error` runs the
  validity gate and the noise report before saying anything about the cases.

## [0.3.13] - 2026-10-02

### Changed

- The `unlimited_cost` option title is a noun phrase, "No cost ceiling", per the plugin option
  naming convention (`docs/conventions/plugin-option-naming/`).

## [0.3.12] - 2026-10-02

### Fixed

- The `design` `argument-hint` uses Claude Code's official bracket notation: the target changes
  from optional to required, `<app|skill <name>|plugin <path>>`, because a run with no target asks
  for one, and the `target:` label is dropped.
- The `plugin-eval` `argument-hint` uses Claude Code's official bracket notation: it keeps
  alternatives inside brackets with an unspaced `|`.

## [0.3.11] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.3.10] - 2026-10-01

### Changed

- Dropped citations of the removed topic-docs convention and the `docs/specs` tree.

## [0.3.9] - 2026-10-01

### Changed

- **`plugin-eval` stops and hands off when a worktree-isolated session refuses `claude plugin eval`.**
  The new Worktree isolation section tells the agent not to retry or bypass the guard, to print the
  exact command for the user to run outside Claude Code, and to read the result back with the `read`
  action. The PowerShell fallback now applies only to a guard other than the worktree refusal.

## [0.3.8] - 2026-09-30

### Changed

- **`methodology`'s description opens with a presence-gated routing clause for the bundled
  `claude-api` skill's `hillclimb`.** It routes sweeping model and effort against an eval suite
  that already exists to `hillclimb` and keeps the case where the suite does not exist yet or its
  criteria are not yet measurable, the split its Boundary section states. `plugin-eval` gets no
  phrase: `plugin eval` is a CLI subcommand, which never enters the model's skill listing the gate
  reads.
- **The `claude-api` Boundary bullet in `methodology` no longer asserts that the subcommands ship
  with Claude Code.** It keeps the provenance class, what the subcommands do and how they are
  invoked, in the native-references template form.

## [0.3.7] - 2026-09-30

### Changed

- **`plugin-eval`: `case-authoring.md` splits graders by expectation.** A mechanical expectation gets a
  deterministic grader; a holistic one gets an `llm` judge.

## [0.3.6] - 2026-09-29

### Changed

- **`design`: says when a skill eval needs a no-skill baseline arm.** An `evals/evals.json` case grades
  the skill's output only. A comparative or whole-plugin claim routes to `/evals:plugin-eval`, whose
  with/without delta answers it.

## [0.3.5] - 2026-09-29

### Fixed

- **Changelog accuracy** for `0.3.4`, corrected in place. The entry said the `validate` argument-hint
  examples and defaults "now live in the skill body". The `argument-hint` was only shortened from
  `[eval-dir (default: evals/ under the plugin root)]` to `[eval-dir]`; the default it carried now sits in
  a new `**Arguments.**` line, and the Run it section already stated it.

## [0.3.4] - 2026-09-28

### Changed

- **Argument hints** on `validate` stay inside the 100-character house style
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)).
  The `argument-hint` was shortened from `[eval-dir (default: evals/ under the plugin root)]` to
  `[eval-dir]`; the default it carried now sits in a new `**Arguments.**` line, and the Run it section
  already stated it.

## [0.3.3] - 2026-09-28

### Changed

- **The native-surface presence gate reads "resolves in this session"** ([#4112](https://github.com/melodic-software/claude-code-plugins/issues/4112)). The `methodology` skill's `eval-design` reference named a native surface behind "resolves in your session", which addresses the reader. The gate now names the session instead, matching the canonical token that claude-ops' native-overlap self-check matches. Routing is unchanged.

## [0.3.2] - 2026-09-28

### Added

- **Fleet pipeline gap analysis** ([#3614](https://github.com/melodic-software/claude-code-plugins/issues/3614)).
  `docs/specs/evaluation-methodology-gap-analysis.md` records adopt / already-covered / rejected
  verdicts for each Agent Skills evaluation pipeline element against this fleet's `evals.json`
  corpus and `/evals:*` skills. Each adopt verdict is a proposal re-gated to the operator.

## [0.3.1] - 2026-09-25

### Changed

- Comment-only pass with /code-tidying:dissolve-comments: restating comments, history narration and ticket back-references removed from scripts and tests, over-budget rationale shortened. Every edit is certified comment-only by a token-level proof, so behavior is unchanged; the removed text is recorded in the commit bodies.

## [0.3.0]

### Added

- **`plugin-eval`**: guided practice around the Claude Code `plugin eval` command, which runs a
  plugin's cases with the plugin loaded and again against a no-plugin baseline and scores both. The
  skill preflights (CLI version against the floor the command requires, sandbox backend, target
  type), validates the case files before spending, estimates cost from cases times runs times arms
  against the configured ceiling, reads the delta first, and carries the iteration loop and a CI
  recipe. Two facts read from kept traces of the pilot suite are recorded in the body: the with-arm
  cannot `Read` the plugin's own `reference/` files, so a delta measures the hub `SKILL.md` alone,
  and the without-arm's cost on a knowledge case comes from the bundled `claude-api` skill firing.
- **`validate`**: a static check over a plugin's eval case files that makes no model call and spends
  nothing, reporting the load failures the binary rejects and the authoring mistakes its docs name.
- A pilot eval suite at `plugins/evals/evals/`: three read-only cases, each pairing an outcome
  grader with a path grader, measuring what this plugin contributes over a no-plugin baseline.
- `userConfig`: `max_cost_usd` (number, default 5), the ceiling passed to the CLI per invocation,
  and `unlimited_cost` (boolean, default false), which drops the ceiling and keeps the estimate.

### Changed

- The plugin description and the README now state what runs where: the CLI runs and scores,
  `/evals:plugin-eval` preflights, prices, validates, and reads the delta, `/evals:validate` is the
  zero-spend check. This replaces the runner-boundary disclaimer both older skills carried, which
  the command's release made false.
- **`design`**: the description and the "What this skill does NOT do" list drop that disclaimer, a
  plugin target hands to `claude plugin eval init`, and `## Next` routes by what was scaffolded. The
  per-skill `evals/evals.json` it emits is still a separate format the CLI does not read.
- **`methodology`**: the scope boundary points at `/evals:plugin-eval` for running and scoring, and
  a `## Next` section names `/evals:design` and `/evals:plugin-eval`. The skill remains knowledge,
  not a runner.

## [0.2.4]

### Changed

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's em-dash gate reads.
- **The plugin's prose drops its em dashes.** Eight surfaces were rewritten: this changelog, the README, both SKILL bodies, and the four `skills/methodology/reference/` documents. Wording only, with no change to any criteria dimension, recipe, or grading rule. Both skill bodies keep every trigger phrase byte-identical (19 across the two, confirmed by `check-skill.sh`), and the quoted cookbook and Likert strings are unchanged inside their quotes. Four headings changed anchor; nothing in the repository linked to them. The released sections corrected in place are 0.2.0 and 0.1.0: their wording changed, their facts did not.
- **`skills/methodology/SKILL.md` says which detail must be current instead of calling it load-bearing.** It now reads "any detail that must be current", matching the wording the same body already uses a few lines above.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`.** The gate now defends `CHANGELOG.md`, every `skills/*/SKILL.md`, and the `skills/methodology/reference/` tree.

## [0.2.3]

### Added

- **`methodology`**: an "Effort as an eval axis" section in `reference/eval-design.md`
  (sweep effort and model together on a non-saturated suite; a flat cost-performance curve
  means the task is not thinking-bound; the bundled `claude-api` `hillclimb` subcommand
  automates the search, bundled-only as of 2026-09-09), plus the routing-table keywords for
  it. Adopted from the vetted ClaudeDevs cost-performance article
  (`docs/upstream/claudedevs-cost-performance.md` in the marketplace repository).
- **`methodology`**: a `## Boundary, the bundled claude-api skill` section stating the
  composite posture with the bundled `hillclimb` and `build-eval` subcommands (this skill owns
  eval design and grading method; the bundled subcommands own the automated search once a
  suite exists; run both when a request spans them), with a mutation gate and an availability
  rule that never assumes the bundled skill resolves. The hillclimb citation in
  `reference/eval-design.md` is now gated on the bundled skill resolving in the session.

## [0.2.2]

### Added

- **`design`**: a `## Next` section naming the skill that normally runs after this one, in
  the mention-only shape the skill-body rule describes.

## [0.2.1]

### Changed

- methodology: the grading reference and the eval-design reference keep the upstream recipes and add the current-model caveat beside each: a grader that thinks by default needs no `<thinking>` tag instruction, and a `max_tokens` sized to fence a bare integer can cut a thinking model off before its answer.
- design: the Phase 3 grading gate asks for a reasoning-then-discard instruction only where the grader model does not already think before answering; eval case 7 asserts the conditional form.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1 (docs/specs/prompt-audit-skills-2026-09.md).

## [0.2.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command. The
  slash-command picker then echoed that back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## 0.1.0

- Initial release.
- `/evals:methodology`, the knowledge router distilled from Anthropic's "Define success criteria and
  build evaluations" (platform.claude.com, fetched 2026-08-08) and the evals cookbook
  (`anthropics/claude-cookbooks` `misc/building_evals.ipynb`): four reference spokes
  (success criteria, eval design, grading methods, recipes), a no-load quick decision guide, and a
  maintainer `update` drift-check action.
- `/evals:design` interviews for specific/measurable/achievable/relevant success criteria, then
  scaffolds a criteria doc plus a graded eval suite: `cases.jsonl` + README for an LLM app, or
  `evals/evals.json` in the marketplace schema shape for a consumer-authored Claude Code skill.
  Ships evals covering criteria-first routing, schema-shape emission, grading-ladder choice,
  golden-answer refusal, runner-boundary honesty, no-clobber, and LLM-grader hygiene.
- Eval-warrant verdicts: `design` warranted (judgment-bearing interview/routing/refusal contract);
  `methodology` explicit skip (pure-reference knowledge router, per the migration playbook's
  warrant policy).
