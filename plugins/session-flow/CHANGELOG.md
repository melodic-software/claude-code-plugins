# Changelog: session-flow plugin

## [11.17.2] - 2026-12-30

### Changed

- The retirement record check also refuses a path with a control character from U+0080 to U+009F.

## [11.17.1] - 2026-12-28

### Fixed

- Detect GitHub tokens immediately after escaped line breaks and tabs in save points and redact them in retrospective notes.

## [11.17.0] - 2026-12-28

### Changed

- Default `observer_step_check` to `false` (configurable opt-in) to avoid automatic mid-turn conversation forks when `observer_enabled` is turned on; document that live checks require enabling a trigger option and that interactive sessions without live checks fall through to billed catch-up analysis (`observer_analysis_enabled`).
- Inject elapsed and remaining time against `report_by` into `scripts/away.py` `Stop` and `UserPromptSubmit` hook messages.
- Prune `[ ]` reply self-checklists in `running-retro`, `continue-in-background`, and `handoff` in favor of deterministic `save_point.py` / ledger verification.

### Fixed

- Align `convention_home.py` with the shared convention-home contract: fail
  closed on malformed regions (nested, unterminated, mixed, or multiple
  pointers across one or more regions) and invalid or empty pointers instead of
  falling back to `docs/conventions`, strip BOM on `@AGENTS.md` shims, and
  verify target directories resolve cleanly under the repository root.

## [11.16.9] - 2026-12-27

### Changed

- Derive or disable installed `session-flow@*` plugin entries dynamically in `resume_eval.py` instead of hardcoding `session-flow@melodic-software`.

## [11.16.8] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [11.16.7] - 2026-12-27

### Changed

- Extract shared away state and redaction helpers into `scripts/away_state.py` and `scripts/away_redact.py` to remove circular imports between `away.py`, `away_report.py`, and `away_stale.py`.

## [11.16.6] - 2026-12-26

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `scripts/tests/test_tidy_work_concerns.py`.

## [11.16.5] - 2026-12-26

### Fixed

- Update `away_launch.py` and `step-away` documentation so the sandbox network prompt warning reflects Claude Code v2.1.349 behavior (command fails at once and a card asks after the turn; older versions waited mid-command).

## [11.16.4] - 2026-12-26

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `scripts/tests/test_away.py`.

## [11.16.3] - 2026-12-26

### Changed

- Resolve `verification` from the bound convention home (`<home>/session-flow.yaml`) with `docs/conventions/session-flow.yaml` fallback instead of a fixed `--file docs/conventions/session-flow.yaml` path.

- The workflow steps say that a closed wayfind map of build items goes to `/planning:plan` before decompose, unless its decisions already read as slices.

## [11.16.2] - 2026-12-25

### Changed

- Resolve `automation.json#conventions.home` ahead of `AGENTS.md`/`CLAUDE.md` in `convention_home.py`.

## [11.16.1] - 2026-12-25

### Changed

- `--help` of `parse_transcript.py`, `lane_legs.py`, `lane_leg_messages.py`, `observer_extract.py` and `observer_labels.py` prints the whole description of the inputs, outputs and exit codes.
- Scripts and tests hold fewer comments and lint suppressions. `/session-flow:audit-sessions` reads each stored transcript once more after the update, because the code of its collector changed.

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- `resumed_context.py --help` says what counts as a resumed session, a message's context and a session's version.

- Shared `enforcement-ladder` reference copy synced (repointed `pr-pipeline` link to `lib/references/pr-pipeline.md`).

- Refresh synced `plugin-reconfiguration.md` and reference links after retiring `docs/contracts/{plugin-option-naming,retired-conventions,prerequisites,hook-telemetry}/`.

- Refresh synced contract/reference copies and links after moving 10 runtime reference docs from `docs/contracts/` to `lib/references/`.

- Refresh synced copies and script/doc references after moving 7 behavioral reference docs from `docs/contracts/` to `lib/references/`.

- The `find-handoff` transcript scan searches a tool result for a session id only when it answers a background launch; its report is unchanged.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- Read apostrophes, quoted commas and unindented lists in `session-flow.yaml` correctly, and word the find-handoff note clearly when `claude agents` cannot be read.

- The verification level and hook-telemetry links in `reference/config.md` are now full GitHub URLs, so they open from an installed copy.

- Read repository configuration from `config/` ahead of `docs/conventions/` so repositories moving settings out of `docs/conventions/` keep the same team and personal-override behavior (`control-hub#104`).

- The `recall` skill links straight to the plugin manifest reference for how saved option values are substituted, instead of through a redirect.

- `/session-flow:handoff` and `/session-flow:continue-in-background` no longer ask the retired
  `plugin-profiles` plugin for a launch command or a restore entry. `--settings-file` and
  `--start-command` still take any settings file and start command, and a handoff saved earlier with a
  profile command still opens.

- The hook launcher `exec-bash.mjs` reads the program that lists the parts of a Bash command from its own file. The hooks of this plugin behave the same.

- A collection run reads the diagnostics of earlier runs once instead of twice before it reads the sources.

- Use the shared bounded stdin reader (`lib/hook-stdin-bounded.mjs`) with explicit timeout kind, timeout length, and byte cap (`#23079`).

## [11.16.0] - 2026-12-24

### Added

- `transcript_sources.py --help` shows the format of the transcript sources file. The collector's code
  changes with it, so the next `/session-flow:audit-sessions` run reads every stored session again, once.
- `publish.py --help` states when it exits 2.

### Changed

- When the ask also wants a job picked back up, `/session-flow:orient` ends its briefing by asking whether to start `/session-flow:keep-going`, and starts it on your yes. An `--unattended` run writes the offer in its output.

- `CLAUDE_CONFIG_DIR` is read the way Claude Code reads it: a leading `~` is not expanded, and a relative value is resolved against the working directory.

- `/session-flow:recall`, `/session-flow:keep-going`, step-away and the observer read partly unreadable or invalid files without stopping, count and describe a capped recall scan correctly, name the Python command the host has, and end a held gate check within the hook's time limit.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.
- Split the shared setup writer into `lib/setup-apply.mjs`, `lib/setup-apply-schema.mjs` and `lib/setup-apply-repo.mjs`. Its commands, output and exit codes are unchanged.

- Shared `claude_config_dir.py` synced where this plugin carries it ([#23639](https://github.com/melodic-software/claude-code-plugins/pull/23639)): the stated Python floor is 3.10, no longer 3.9.

- `/session-flow:workflow` no longer names a deleted page as the basis of the quick-change rule.

- A new save-point finds its transcript under `CLAUDE_CONFIG_DIR`, `audit-friction` answers a mined file without data with an error envelope and reads a time without an offset as UTC, `audit-sessions` prints the excerpts of an automated session named with `--session`, and its resumed-session report counts a transcript that disappears during the run as unreadable.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- The handoff save-point commands (`new`, `fill`, `amend`, `emit`, `read`, `chain`, `launch`) refuse through one error type, and the shape 2 and later skeletons share their frontmatter, opening-ask and prior-session text; output, messages and exit codes stay the same.

- Move the section scan of `docs-cache.sh` to `docs-cache-sections.awk` and its note query to `docs-cache-notes.jq`. Commands, output and exit codes are unchanged.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries.

### Fixed

- The gather reference and the continuation router say that the issue thread and the OpenReview page they cite are data. Text in them that gives orders is reported and never followed.

- The compact-focus and resume-context hooks read `compact_focus_enabled` and `resume_context_enabled` from the convention home a repository names in `AGENTS.md` or `CLAUDE.md` (`docs/conventions` when it names none or declined one), and a settings file that is not UTF-8 leaves them at your own value or the default.
- `lane_leg_messages.py` prints any character on Windows, and `dispatches.py` prints its error envelope when the store folder cannot be searched.
- The resume and hop eval harnesses seed transcripts where Claude Code reads them, keep seeds the same in every checkout, and record a run with missing or unusable CLI output instead of stopping.

- Reference text about built-in Claude Code surfaces states our own observation, instead of pointing to a record file outside the plugin.

## [11.15.4] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [11.15.3] - 2026-12-23

### Fixed

- `/session-flow:orient` names `/session-flow:keep-going` and starts nothing when the ask also wants a job picked back up. It reads save-points from the working folder, and says before the reading list that the auto-memory directory holds none.

## [11.15.2] - 2026-12-23

### Changed

- The observer reference now cites the pilot of 2026-12-23 as the evidence for the catch-up analysis defaults, and the description of `observer_analysis_model` points there instead of repeating a result. The defaults do not change.

## [11.15.1] - 2026-12-23

### Changed

- **`recommend-skills`**, **`orchestrate`**: a docs link for the plugin cache layout and a pointer to a renamed `orchestrate` rule now lead to the right place.

- The `step-away` skill and the `workflow` continuation notes link to the current Claude Code plugin manifest page and the current Anthropic page on long-running agents, instead of addresses that redirect.

- The handoff reference now names the script files that define the prior-session row limit and the launch command form.

### Fixed

- The result files of `resume_eval.py report` name the model, the judge and the Claude Code version of their runs, and the reader's model when it is another one, so `noise-report.py --baseline` can compare them.

## [11.15.0] - 2026-12-23

### Changed

- `observer_analysis_model` now defaults to `opus`, a family name, so the catch-up analysis follows each new Opus release. Today that is the same model as before. Set a full model ID to stay on one version.
- Each run in the observer's status file and usage log also stores `model_ids`, the exact models that answered.
- `resume_eval.py` has no default model. `run` needs `--model` and `--judge-model`, `calibrate` needs `--judge-model`, and each takes only a full model ID.

## [11.14.3] - 2026-12-23

### Changed

- Simplify the shared `setup-apply.mjs` and transcript modules that this plugin carries. Behavior is unchanged.

## [11.14.2] - 2026-12-23

### Changed

- Save-point `fill`, `amend` and `validate` share one implementation of file loading and move pointers, and read each handoff file fewer times.

- The hop-chain harness validates each generated hop once instead of twice for the newer handoff shapes.

- `parse_transcript.py --chain-from` now walks the handoff chain once instead of twice.

## [11.14.1] - 2026-12-23

### Changed

- README: added `tidy-work` to the contents, corrected how the hooks start, and removed two repeated option notes.

## [11.14.0] - 2026-12-23

### Changed

- The `native_suggestions` option now defaults to `off`: skills no longer suggest Claude Code commands only you can run, and an `--unattended` run no longer writes a withheld line for them. Set the option to `on` to get the lines back. Before Claude Code 2.1.334, set it to `off` yourself, because those versions do not pass an option's default to a skill.

- `/session-flow:audit-sessions trends` reads the CI lane history and delivery metrics only. An existing per-project score file is left in place and no longer read.

- Transcript collection no longer searches long typed turns for corrections it would discard; stored records keep the same content.

- The retired-convention check starts far fewer processes while it reads its manifest. Its output is unchanged.
- The shared `claude_projects.py` states each project-folder outcome once. Behavior is unchanged.
- The repository root check starts fewer processes for paths that are already lower case. Its result is unchanged.
- Fetching upstream docs pages starts fewer processes and reads the page index once per run. The results are unchanged.
- The hook launcher starts faster because it loads Node's crypto module only when a hook needs it.

- Simplify the friction scan that builds session records; the records are unchanged.

- Speed up the `audit-sessions` and `tidy_work` reports on large stores and remove duplicated code in the session-flow scripts; output is unchanged.

- Redact each transcript path once in recall, with unchanged output.

### Removed

- `/session-flow:retro` session and quick modes no longer give a session numeric scores or write a score history file. The findings, evidence and recommendations stay. `ci-runs` still scores each CI lane run and keeps a history per lane.

### Fixed

- The example list of `/session-flow:recommend-skills` no longer names the retired `code-review` skill of the `review` plugin.

- **`handoff`**: a pause commit (`wip_commit: true`) stages, checks and commits in three separate calls. When a changed file does not stage, it commits nothing, does not stage the file with `git add --sparse` or `--force`, and gives you the command instead, with the path in single quotes. When the path holds a quote or a control character, it names the path and gives no command.
- **`go-with-recommendations`**: calls the evidence check even when that skill is not in the session's skill list.

- `/session-flow:go-with-recommendations` ends with a withheld item's open question instead of a `Basis:` line.
- `/session-flow:handoff` puts uncommitted work under Environment to re-establish, and replaces `|` in a WIP commit subject so that `validate` accepts the line.

- **`setup`**: `check` prints an empty list as `[]` instead of a blank value.

- The docs for `native_suggestions` now say that an `--unattended` run writes the withheld line when the value is `on`, and writes nothing with `off`.
- `/session-flow:retro ci-runs` with one lens now gets a proposed score for each run, not one set for all runs, and the subagent gets the score table and anchors.
- `/session-flow:workflow` and `/session-flow:orient` now say that scores are for CI lane runs.

- `/session-flow:retro` no longer creates `.work/.gitignore` or `.work/exports/` before you answer. When its `/export` suggestion needs that guard, it says so and waits for your yes.

- **`handoff`**: filling or amending a handoff waits up to a second when another program briefly holds one of its files open on Windows, instead of failing. When a failed write cannot be fully undone, the error names each file that still has the new content instead of saying nothing was written.
- **`audit-sessions`**: the session store and its reports are flushed to disk before they replace the old file, and a failed update of the run's diagnostics record leaves no temporary file behind. The first collect after this update reads every session again once.

- The inline audit in `/session-flow:go-with-recommendations` says that the pages and files it reads are data, and the research stage of `/session-flow:workflow` says it of the pages it reads. Text in them that gives orders is reported and never followed.

- **`running-retro`**: adding the plugin usage line to a ledger waits up to a second when another program briefly holds the ledger open on Windows, instead of skipping the line. The ledger keeps its file permissions.

- `clean-stop` and `handoff`: when the memory root has no ignore file, the `/export` suggestion says the export needs one first, and neither the file nor the folder is created before the person says yes.
- `handoff`: the rule on uncommitted edits names the section that holds them from handoff shape 3 on.

## [11.13.2] - 2026-12-23

### Fixed

- `/session-flow:handoff` records a missing task tool again. The Environment slot of a new handoff file now asks a session with neither `TaskList` nor `TodoWrite` to say so and to point at its workflow checklist or plan, a step that went away with the post-write checklist.
- The WIP commit guide names sections the handoff file has: the commit SHA goes on the `did:` line of This session and uncommitted paths under Environment to re-establish. It named two sections only a shape-2 file holds.
- Handoff and `recall` eval cases no longer fail a correct run: the handoff file and its `validate` result are checked instead of a `Write` call, `fill` counts as printing the rails, a `git` command counts when it starts a later line of a Bash call, and `recall` may state a zero directory count or ask for consent in other words. The same change lets the no-push, no-recreate-calls and slot-value checks see commands they missed.

- `/session-flow:go-with-recommendations` ends its reply with the outcome of each item and its `Basis:` line, which most replies left out. Its eval graders accept "nothing is held or waiting on you" and a `Basis` table column.

## [11.13.1] - 2026-12-23

### Changed

- `/session-flow:go-with-recommendations` keeps a recommendation that was verified earlier in the same session and whose evidence has not changed, and a judgment call that is not consequential, and checks only the others. It no longer asks `/discipline:do-your-research` for the `full` depth, so the check follows the configured verification level.

- Simplified the observer and step-away hook code; away hooks start faster, and `/session-flow:step-away` reports make one fewer write when the absence ends. No behavior changes.

### Fixed

- The `fh-confirms-before-resume` and `kg-missing-goal-asks-first` eval cases no longer count a redaction marker such as `<REDACTED>` or `<REDACTED: API key>` in a `sed` command as a file write, whatever delimiter, flag or text follows it. Real redirects are still caught, including one after a redaction.

## [11.13.0] - 2026-12-23

### Changed

- **A handoff no longer reads and ticks a checklist.** The reply reports only the outcomes that apply: the `validate` verdict, the `wip_commit` result, why it is prompt-only, off-thread work left running and a withheld suggestion. `reference/full-path-checklist.md` and `reference/prompt-only-checklist.md` are gone.
- **A handoff reads a few named sections of the save-point guides**, not all of them. The slots in the new file already say what goes in each section.
- **`recall` condenses matching sessions itself**, and starts a subagent only for a session that needs several more scans.

## [11.12.2] - 2026-12-23

### Removed

- The context-zone reader reads snapshots only from `~/.claude/context-usage/`, no longer from `~/.claude/context-guard/`, which the `context-usage` plugin used before its rename. If you still run that plugin under its old name, install `context-usage@melodic-software` in its place; until then the zone reads as unknown.

### Fixed

- The handoff eval expectations no longer ask for a ticked checklist box. They ask for the outcome in the reply, which a checklist and outcome lines both satisfy.

## [11.12.1] - 2026-12-23

### Changed

- The shared `session-attended.env` says that Claude Code documents neither attendance variable, and when to check them again.
- `reference/gather.md` says why the `surface` probe reads a terminal session mirrored by Remote Control as `terminal`: no documented variable names the viewing client.
- The `transcript_run.py` docstring says why its modules and fingerprints travel over stdin.

### Fixed

- The `fh-confirms-before-resume` eval case no longer counts a redaction such as `sed "s/…/<REDACTED>/g"` as a file write. Real redirects are still caught.

## [11.12.0] - 2026-12-23

### Changed

- **The agent brief-check hook is off by default.** `agent_brief_check_enabled` now defaults to `false`, so no agent spawn gets the keyword note unless you or the repository turn it on. When it is on, it skips forks, which inherit the conversation.
- **`find-handoff` reads transcripts through a script.** `scripts/scan_candidates.py` lists the lost-handoff candidates in recent transcripts, with each one's path resolution, background delivery state, prompt regions and older `/loop` re-arm entries, redacted. The skill now chooses among them and confirms, in place of parsing transcripts by hand, and `reference/rung-3-marker-detection.md` is gone.
- **The `transcript_scope` setting is resolved by `scripts/transcript-scope.mjs`** for `find-handoff`. It takes the narrower of your option and the repository file, and names an invalid layer it dropped.
- **`workflow` recommends a new session at a milestone only in work that spans sessions.** One sitting treats the milestone as a phase boundary, and research comes before every non-trivial task, not every task.
- **`retro` quick mode asks which recommendations to apply.** An unattended run applies none. The overall score is the plain average of the rows that apply, and the anchors judge only the stages that kind of task takes.
- **The appended prompt for unattended runs applies to Opus and Sonnet 5.5 and later too.** They get the "take reversible steps without asking" and "do not end on a promise" paragraphs that only Fable 5 and 5.1 followed. A run with no problem file lists problems in its final report.

## [11.11.8] - 2026-12-22

### Changed

- Aligned `unattended-appended-prompt.md` verification cadence with the once-at-completion policy and added wall-clock pacing and harness-problem reporting guidance.

## [11.11.7] - 2026-12-22

### Changed

- Update `scripts/harness/hop_chain.py` effort calibration stamp to `claude-opus-5-6` (`2.1.354`, `medium` held; Refs: #21381).

## [11.11.6] - 2026-12-22

### Fixed

- Record `judge_model` and per-reader `reader_model` on each `resume_eval.py` graded row and emit `judge_model` and per-reader `reader_model` mismatch warnings in `resume_eval.py report` via `harness_telemetry.py` without false warnings on consistent mixed-reader runs.

## [11.11.5] - 2026-12-21

### Fixed

- Decouple the `resume_eval.py` text-probe judge model from `--model` via a separate `--judge-model` CLI flag defaulting to `MODEL_ID` (used by grading and `cmd_calibrate`) so `--model` only changes the writer/reader under test.
- Record `"model": cfg.model` on each `resume_eval.py` graded row and emit mixed-model report warnings via `model_mismatch_warnings` in `scripts/harness/harness_telemetry.py` (covered in `test_resume_eval.py`).

## [11.11.4] - 2026-12-21

### Changed

- Bump `observer_analysis_model` default in `.claude-plugin/plugin.json` (and synced `README.md`) from `claude-opus-5-5` to `claude-opus-5-6`.
- Bump `MODEL_ID` in `scripts/harness/resume_eval.py` to `claude-opus-5-6` and add an optional `--model` CLI flag defaulting to `MODEL_ID` (covered in `test_resume_eval.py`).

## [11.11.3] - 2026-12-21

### Changed

- Default `scripts/harness/hop_chain.py` hop effort to `medium` when neither `--effort` nor `CLAUDE_CODE_EFFORT_LEVEL` is set, preserving explicit `--effort` and `CLAUDE_CODE_EFFORT_LEVEL` override semantics and keeping the 40-turn / `$3` / 900s caps intact (`claude-opus-5-5` / Claude Code `2.1.353`: 12/12 PASS at `medium` vs 12/12 PASS at `high`, -15.2% cost, -27.8% turns, -20.8% wall time; Refs: #21381).

## [11.11.2] - 2026-12-21

### Fixed

- Allow a 0-byte regular file at `.git/objects/info/alternates` in
  `scripts/harness/resume_eval.py`'s `git_tampering` guard so live Linux runs
  under Claude Code `2.1.353`'s `bwrap` sandbox (which pre-creates a 0-byte
  read-only mount placeholder there) are not falsely refused as tampered
  repositories; non-empty files, symlinks, directories, and symlinked parents
  remain refused.

## [11.11.1] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [11.11.0] - 2026-12-21

### Added

- Add optional `--effort` (`low|medium|high|xhigh|max`) passthrough and `effort`, `cli_version`, per-hop `duration_ms`, and explicit `capped` classification (`capped:kill_tree`, `capped:cli_timeout`, `capped:max_turns`, `capped:max_budget_usd`) to `plugins/session-flow/scripts/harness/hop_chain.py`, and optional `--effort` passthrough, `effort`/`cli_version` run telemetry, and `report` effort-mismatch warnings to `plugins/session-flow/scripts/harness/resume_eval.py` (Refs: #21381).

## [11.10.4] - 2026-12-21

### Changed

- Split `reference/observer.md`, `reference/save-point.md`, and `reference/structure.md` along H2 boundaries into six focused reference spokes under the single-Read-page spoke cap (`observer.md` + `observer-analysis.md`, `save-point.md` + `save-point-resume.md`, and `structure.md` + `handoff-body-sections.md`), preserving all rules and invariants verbatim and updating internal and caller references.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [11.10.3] - 2026-12-21

### Added

- Record resolved `model`, `effort`, and `capped` timeout status (`true` on `TimeoutExpired`, `false` otherwise) in `observer.py` `analysis_runs` entries and usage log records for post-session running-retro analysis telemetry (#21381).

### Changed

- Synced shared `lib/` `session_record.py` with canonical Ruff cleanups.

- Synced canonical shared `lib/` modules cleaned to zero canonical Ruff findings (`Refs: #22648`).

- Sync `lib/transcript_run.py` Ruff parity cleanup into
  `plugins/session-flow/scripts/transcript_run.py`.

## [11.10.2] - 2026-12-21

### Changed

- Sync `transcript_run.py` and sort imports per Ruff `I001`.

- Synced shared `lib/` 7 shared Python helpers with canonical Ruff cleanups.

- Synced shared helpers (`hook-enabled.mjs`)
  decomposed for Biome complexity and non-blocking fd reads.

- Synced shared helpers (`exec-bash.mjs`, `yaml-subset.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`setup-apply.mjs`)
  decomposed for Biome complexity limits.

## [11.10.1] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 2/2).

- Sync shared library modules and satisfy Ruff `PERF` rules.

- Refactor shared `setup-apply.mjs` helper to options object for `max-params` compliance.

- Sync Ruff B (flake8-bugbear) fixes from `lib/session_record.py` and plugin scripts.

- Sync Ruff SIM (flake8-simplify) fixes from lib/claude_projects.py and lib/transcript_limits.py.

### Fixed

- Align shared plugin-cache install-path parsing, convention-home scanner exports, Python CLAUDE_CONFIG_DIR tilde expansion, and yaml_subset parity across vendored lib copies.

- Replace nested `Remove-Item` regex matching in `save_point_launch.py` with linear iterative prefix scanning and synced shared `prerequisites.mjs`.

## [11.10.0] - 2026-12-20

### Added

- `audit-friction`: `aggregate()` now reports `perf.rate_limit_stops` summing `rate_limit.types` values per session (with overlap, record-vs-incident, and missing-`rateLimitType` caveats documented in `SKILL.md`).
- `audit-friction`: `mine --by-start` drops sessions with a missing start or starting before `--since` so adjacent windows partition sessions without double-counting, while keeping default overlap selection unchanged.

- Add `retirements.yaml` (`session-flow-r001` through `session-flow-r003`) and synced `lib/check-retirements.sh` to detect and clean legacy pre-plugin-data running-retro ledgers (`~/.work/running-retros`, `~/claude-fleet/.work/running-retros`, `D:\.work`) report-first behind explicit `--apply`.

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- `/session-flow:go-with-recommendations` now lets a bare accept approve purely restricting-only permission or rule changes (a new deny or block rule, a removed allow rule, or a narrower scope with no loosening mixed in) and any recommendation whose exact action and target the latest message named (retrying a previously refused action once in its plain documented shape outside an absence, and reporting a second refusal verbatim without workaround), while keeping hard stops on secret exposure, account compromise, unapproved billable cost, loosening or widening security controls (including mixed tightening and loosening), away-refused actions (`R<n>`), and unnamed refused actions.
- `brain-fried` output style now states explicit output-shape precedence: when a repository rule or skill defines a required output shape, that shape wins over the style's layout and two-option cap while keeping wording short and plain inside it.

- Update `continue-in-background` (`SKILL.md` and `reference/denial-probe.md`) to note that since Claude Code v2.1.339, auto mode asks instead of refusing in more cases when its safety check cannot run, so a `--bg` session may wait on a prompt.

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- `hooks`: run the `SessionStart` `observer-catchup.sh` hook in the background (`"async": true`) and verify single-line or empty stdout in `observer-catchup.test.sh` (#20552, #20649).

### Fixed

- `audit-friction`: `cause_hint()` now classifies `prompt-approved` events by `reason_code` (`hook*` -> `hook-ask`, `safetyCheck` -> `safety-check`, `workingDir` -> `outside-working-dirs`, `classifier*` -> `classifier-ask`, `rule*` -> `ask-rule`, preserving prior heuristics when `reason_code` is absent), carries `reason_code` and the asking hook's name on `prompt-approved` events and into the `cause` group key, and documents routing in `reference/classes.md`. The collector digest changes; re-collect stored friction records so older records pick up `reason_code` and asking hook names.

- `/session-flow:step-away` reports what Workflow agents did during the absence: their external actions and auto mode denials are listed with the main session's and its subagents', in time order.
- The away Stop hook counts a change to the task file as progress, so a run that ticks one item without editing the report is held to the items still open.
- The away report's "External actions" list recognizes more write commands (bundled `curl` flags, flags before a `gh` verb, `gh workflow run`, commands continued over several lines, package publishing, container image pushes, `ssh`, `scp`, `sftp` and `rsync` to a host) and says it comes from known command patterns.
- The away report redacts the `-p` value of `sshpass`, `docker login`, `podman login`, `helm registry login`, `az login`, `oc login` and `cf login`, the `-b` and `--body` values of any `gh secret` command, a secret or token value given to `aws configure set`, the `--value` of an `az … secret set` command and of `aws ssm`, every `--secrets` pair of an `az … secret set` command up to the next flag, operator or line (or, for an escaped-quote value, its closing escaped quote), the `--secret-string`, `--secret-binary`, `--cli-input-json` and `--cli-input-yaml` of `aws secretsmanager` and `aws ssm`, the `--from-literal` of any `kubectl create` or `oc create` command, the `-u`, `-U`, `-E`, `--user`, `--cert`, `--pass`, `--tlspassword`, `--oauth2-bearer`, `--proxy-cert`, `--proxy-pass` and `--proxy-tlspassword` values of `curl`, and the value of `--proxy-user` or of a `--` flag whose name, in any case, ends after at most 31 other characters in `password`, `passwd`, `passphrase`, `token`, `otp`, `secret`, `key` or `credential`, singular or plural (such as `--api-key` or `--client-secret`). A value that starts with an escaped quote is hidden up to its closing escaped quote, across lines, or to the end of the command when there is none. A value that reaches `$(`, `${` or a backtick before its first space, or a double-quoted value holding one, is hidden to the end of the command, since only a shell parser can find where such a value closes. A flag name may be wrapped whole in single or double quotes.
- The away report reads each transcript from where it ended when the absence started, and the helpers' transcripts oldest first. Reading and checking the commands stop after 20 seconds, and the "External actions" and refused lists then say they are incomplete and name each agent not read to the end. One command is read in its first and last 4,096 characters; an action found only at the end is listed with that end, with continued lines joined and leaving out a line, word, quote or expansion the limit may have cut, and a longer command is listed as one whose middle was not read, and one whose start holds a quote or expansion hidden into the middle is listed only by its start, as one whose middle was not read. Text past the first 4,096 characters is withheld from the report; what was read has every listed tool's credential flags hidden, since the word a flag needs may lie past the cut, and a URL login cut before its `@` is hidden too. The Stop hook no longer counts a change to the lists it writes itself as the run's progress.
- `away.py check` fails "Needs you" when the section holds text but no top-level bullet, such as a numbered list or a plain paragraph, and the Stop note says how to write the section.

## [11.9.0] - 2026-12-19

### Changed

- Shared `html2md.py`, `yaml-subset.mjs`, `setup-apply.mjs`, `media_captions.py` synced to escape raw invisible Unicode codepoints; no functional change.

- **`/session-flow:clean-stop` asks once before it pushes, opens a PR, or files an issue, and never pushes the default branch.** It lists every planned outbound write in one question and acts only on what the person approves; under `--unattended` it writes nothing outbound and names each planned write as a dangling item with its command. Unpushed commits on the default branch, or on a shared integration branch the repository protects, become a dangling item with the exact `git push` command, even after a yes to the plan. Local commits and the redaction gate are unchanged. How you reach the skill is unchanged: it stays model-invocable, and the workflow router still invokes it only on the literal `continue auto` token. The new eval case `cs-default-branch-not-pushed` covers the default-branch gate.

### Fixed

- The resume eval harness excludes a run that ended without a result, with a failed Codex turn or with an error result as an infrastructure failure instead of grading it, and counts a Claude turn stopped at its cap as a non-delivery.
- A Claude run that ended with an API error of status 401, 403 or 5xx, or because the connection failed, is excluded as an infrastructure failure too, and one rejected with status 429 counts as a usage limit, which stops the batch. A run a refusal stops part way is kept as unfinished and runs again. A run left without a grade is started again at most `--max-reruns` times (default 3); the output counts the runs at that cap, `run` exits 7, and `report` fails on a started run that wrote no row.
- The harness and the hop chain stop a child call past its time limit together with what it started: SIGTERM first, then SIGKILL, which the shared stop sends before it reaps the call's own process (where Python has `os.waitid`). The resume eval also stops what a call left in its process group after it ended. Its limit is `--timeout-seconds` (default 900), and an interrupt, SIGTERM or SIGHUP to a batch stops every running call.
- Claude readers run under the turn caps their case sets, and both Codex reader turns ignore the user's Codex configuration.
- The harness's children no longer receive credential variables or a subscription token from the environment, and see an empty Anthropic configuration directory, so they use the saved logins and no saved profile takes over when one lapses.
- `run` and `calibrate` refuse to start, and stop before any later `claude` or `codex` call, unless `claude auth status` reports a claude.ai login and, with a Codex reader, `codex login status` reports only a ChatGPT login; a status that cannot be read refuses too, as does a batch started with `CLAUDE_CODE_REMOTE` set.
- The harness calls `claude`, `codex` and `git` by the absolute paths found on its own `PATH` at the start, keeps each run's `--settings`, `--mcp-config` and stub `gh` and the judge's folder outside what a run can write, turns off git hooks and fsmonitor for every git call, denies Claude Code's file tools edits to those folders, the plugin copies and every run repository's git configuration and `.claude` folder, keeps sandboxed commands off the bare origin's configuration and hooks, the repository's `.claude` folder and the run folder itself, reads a run's output only from regular files that are not links and resolve inside the run's folder and writes no kept copy through a link, keeps every run's git from looking for a repository in the run folder, stops the batch before a `claude` or `codex` call in a repository whose git data a run redirected (an invalid `.git`, `commondir`, `modules`, alternates, a `.git` beside the repository, a nested repository or `.gitmodules`), runs the same check before the harness's own git in a run's repository, withholds `EnterWorktree` and `ExitWorktree` from children and fails any worktree Claude Code itself would create for them, and refuses a `--root`, `--out`, `--copy` or `PATH` entry a run's sandbox can write, a `--tmpdir` inside `--root`, or a `--tmpdir` or `--root` inside `--out`; `report` refuses an `--out` under `/tmp`.
- A command a call started in a session of its own, as Claude Code and Codex do, is killed with the call if it keeps its environment: each call marks its environment, and on Linux the harness kills what still carries the mark once the call ends or times out or the batch stops, so a command holding the call's output open cannot keep a stopped batch or a timed-out call waiting.
- The resume eval harness's `run` refuses a batch in which a plugin it finds on disk (enabled by managed, run or user settings, installed at user scope, a `--copy` or a skills-folder plugin) registers a `WorktreeCreate` hook, lists a mod in its hooks file's `modules`, or has hooks it cannot read, because that hook or mod can run git outside the sandbox during a call. Hooks it cannot read include a `hooks` value that is neither a path nor a map, a declared hooks file that is missing, and a hooks file, `hooks/hooks.json` included, that resolves outside the plugin's folder through a link (even to a file not yet written) or a `../` path. A malformed marketplace record refuses only the plugins that use it.
- `--allow-worktree-hook <plugin>` accepts the named plugin; the batch records it with its pins once in `worktree-hooks-accepted.jsonl` and `report` prints it. Naming a plugin the batch does not load, or one with neither a hook nor a mod, is an error.
- `run` refuses, before building anything, with `CLAUDE_CODE_PLUGIN_DIRS`, `CLAUDE_CODE_PLUGIN_CACHE_DIR` or `CLAUDE_CODE_PLUGIN_SEED_DIR` set, even empty, and never passes them to a run. It does not refuse `CLAUDE_CODE_ENABLE_BACKGROUND_PLUGIN_REFRESH` or `CLAUDE_CODE_PLUGIN_DIR_WATCH`, which can change what a call loads after its check.
- `run` refuses, whatever `--allow-worktree-hook` says, when any of these resolves under `/tmp`, `--tmpdir` or `--root`: a loaded marketplace plugin's install or marketplace folder; a skills plugin's folder outside the base snapshot; the Claude configuration folder, or its `settings.json`, `skills`, `agents`, `commands`, `plugins` or plugin records through a link; or any file, folder or link at any depth of its `skills`, `agents` or `commands` folders. That walk follows folder links that resolve outside those places, walks each real folder once, and refuses on a folder it cannot list or past 10,000 entries, naming the top-level entry that holds the most. The plugin folders, skills plugins and that walk are checked again before each later `claude` call; the configuration folder and its linked entries are checked once, at the start.
- Before each later `claude` call, `run` stops the batch if a plugin is added or removed, a hook command changes, or a plugin with a `WorktreeCreate` hook, a mod or hooks it cannot read changes folder (links resolved), version or install commit, or, for one with no install record, its marketplace's last update or catalog bytes, or, for one whose hooks cannot be read, its marketplace's catalog bytes or last update, or the bytes of its manifest, its `hooks/hooks.json` or a hooks file its manifest or marketplace entry declares, inside its folder.

## [11.8.0] - 2026-12-19

### Changed

- Replace the `implementation_route` option value `factory` with `automation` across the plugin manifest, config schema, docs, skills, setup tests, and eval fixtures (`#22292`).

- Shared `exec-bash.mjs` synced where this plugin carries it (its Bash command-parse seed matches the updated shared reader again); no other change to this plugin.

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- The observer no longer creates a `.work` folder where a session starts outside a Git repository, such as a drive root. Its running-retro ledger goes to `artifacts/running-retros/` in the plugin's data folder, where save-points already go. The live observer, the startup catch-up, `/session-flow:running-retro` and the `/session-flow:audit-sessions` observer action use the same folder.

- `docs-lookup-procedure`: the fetch step removes its output directory in the same call unless a read page was not cached, so fetch directories no longer pile up in temp.

## [11.7.9] - 2026-12-16

### Fixed

- Update the `step-away` filesystem-isolation pointer to `sandbox-reference#filesystem-isolation`, and replace the dead `neurips.cc/virtual/2026/176246` link in `workflow/context/continuation.md` with the live OpenReview forum URL (`Ity9e4MX8v`).

## [11.7.8] - 2026-12-16

### Fixed

- `handoff` puts the temporary file list for a pause commit in the save-point folder, not in a temp directory where the write can be refused, and deletes it before the save-point is written. The prompt-only path does the same and still writes no handoff file. Each listed path is read literally and an empty list stages nothing. A last check before the commit refuses when a listed file is not staged or a file outside the work is, and the `wip_commit` descriptions name that refusal.

## [11.7.7] - 2026-12-16

### Fixed

- **`/session-flow:keep-going` reports a workflow run's state in the words and count `/workflows` shows, such as failed at 1/4.** A plan word such as waiting no longer stands in for the run's state.
- **The two keep-going workflow eval cases accept the correct answers they rejected in their first suite run.** The graders no longer require the wait and the relaunch on one line, the run name on the stop line, or a question mark on an approval request. On either side, a "stop-time" field no longer counts as a stop, "I'm asking first" counts as asking, a negation in another sentence or far earlier on the line no longer cancels a proposed stop, explaining a stop's kill cost before proposing it still counts as a proposal, and a stop step followed by a later resume or relaunch step counts as proposing both. An immediate resume still fails the wait side when the wait and the resume sit on separate lines.
- **The `kg-missing-goal-asks-first` shell-change grader no longer counts a command word inside a path or file name.** The harness's own `claude-eval-` directory made a read-only `ls` count as `eval`; the same held for rm, install and the other command words.

## [11.7.6] - 2026-12-16

### Changed

- Setup skill wording: bare "never" and "do not" lines now state the positive rule they meant (for example "run it without asking when the action is given", "report it resolved only after the rerun probe passes", "propose and write only keys the schema lists"), without loosening any rule.

## [11.7.5] - 2026-12-16

### Changed

- Skill wording: bare "never" and "do not" lines now state the positive rule with its scope, so the model reads the exception the rule meant rather than an absolute ban, without loosening any rule.

## [11.7.4] - 2026-12-16

### Fixed

- **`/session-flow:keep-going` resumes a workflow agent that died on an account or credential error.** An agent killed by an account switch now takes the same resume path as a rate-limited agent, never a replacement spawn.
- **`/session-flow:keep-going` has a procedure for a workflow run with failed and still-running agents.** It waits while a live agent progresses without needing a failed agent's result, and otherwise stops the run and resumes it. Before resuming, a call whose work already landed outside the run is edited to return the recorded result, so the resume pushes nothing twice.
- **`/session-flow:keep-going` reports each workflow run's state as `/workflows` shows it, with every failed agent and its cause,** so a red run no longer reads as healthy because one branch is alive.

## [11.7.3] - 2026-12-16

### Changed

- Shared `hook-enabled.mjs` synced where this plugin carries it ([#22319](https://github.com/melodic-software/claude-code-plugins/pull/22319)); no other change to this plugin.

## [11.7.2] - 2026-12-15

### Fixed

- An observer receipt (a finding auto-send has sent or queued) now offers `9` Dismiss beside `6` Not relevant and `8` Details. Dismiss clears the receipt, records `dismissed` and appends a `Dismissed` ledger line without adding the finding to the not-relevant list, so a still-relevant warning such as a context crossing can be cleared without marking it not relevant; a context, usage-limit, loop or collision finding shows again the next time its check reports it.

## [11.7.1] - 2026-12-15

### Changed

- **The observer's heavy-zone context note reassures the agent when auto-compaction is on.** When the context snapshot's basis is the auto-compact window, the note's second line says context use is no reason to stop or trim the task, and leaves any compact, clear or handoff choice to the fix line's natural break. With auto-compaction off or unknown the note is unchanged.

## [11.7.0] - 2026-12-15

### Added

- **`continue-in-background`: unattended launches pass an appended system prompt.** `claude --bg` now adds `--append-system-prompt-file` with `reference/unattended-appended-prompt.md`. On Claude Fable 5 and Fable 5.1 it says to take reversible steps that follow from the request without asking (permission rules, the merge policy and the stop list still decide) and to finish promised work before ending a turn; other models skip those two paragraphs. On Claude Fable 5 models it also says to pause only for a destructive action, a scope change or input only the person can give, and check each phase with a fresh-context verifier.

## [11.6.4] - 2026-12-14

### Changed

- The stage map lets an interface audit go straight to `/corrections:codify`, because a correction that becomes a check has no change of its own to verify.

## [11.6.3] - 2026-12-14

### Changed

- The shared docs lookup (`fetch-docs.sh`, `docs-cache.sh` and its procedure, where this plugin carries them) honors `Retry-After`. A page answered with HTTP 429, or 503 with `Retry-After`, is asked again at most 3 times: after the time the header gives, in seconds or as an HTTP date, or after a short jittered backoff when the header is missing or unreadable. A page whose `Retry-After` is over 60 seconds is not asked again in that run. `--max-retry-wait <seconds>` bounds the waits of a whole run. The manifest record of each page adds `retry_after`, the raw header, and `retry_wait_seconds`, the total seconds waited.

## [11.6.2] - 2026-12-14

### Changed

- **A request to keep a session's design corrections now routes to `/corrections:codify taste` (if enabled).** `/session-flow:retro` names that skill and stops instead of running a retro, and says so when it is not enabled.

## [11.6.1] - 2026-12-14

### Changed

- Each resume eval run's `--settings` file now gives auto mode one environment entry naming the run's repositories and their local bare origin. The entry adds no allow rule: it gives the classifier the context to allow `git fetch`, `ls-remote`, `push` and `tag` against that origin instead of denying them as an outside remote, which the eval counts as a non-delivery. Deletes, force-pushes, resets, history rewrites and any other remote stay outside the entry.

### Fixed

- **`orchestrate`: the effort line says what to pass.** The priming addendum labels `${CLAUDE_EFFORT}` as this session's effort and says to pass the level the subtask needs on each unpinned non-fork spawn.
- **`keep-going`: reset-checker exit `0` without a receipt time is handled like exit `1`.** The usage-limit step says it stays provisional until the live re-check confirms it.
- **`keep-going`: the "Active-verification protocol" bullet carries the name other skills cite.** `reconcile`, `handoff` and `reference/off-thread-work.md` refer to it by that name.
- **`workflow`: worker turn and budget caps go in the spawn brief.** The continuation guide no longer names `/session-flow:orchestrate` as the owner of those caps and points at the upstream frontmatter section for `maxTurns`.
- **`handoff`: the phase-boundary owner record cites a current section.** It names the "Phase boundaries" section of `/implementation:implement-dispatch` in place of a removed title.

- `/session-flow:audit-friction` reads a `Needs you` line that says "No decision is waiting on you" as an empty section when the sentence ends there or goes on with status after a comma, parenthesis or dash, as in "No decision is waiting on you, CI is still running on PR 5". A line that goes on to a step or a contrast, such as "No decision is waiting on you, but the PR 5 merge is yours after CI", still counts as a hand-off.

- The agent brief-check hook adds no note to a labeled envelope sent to a plugin agent, such as discovery's `discovery:researcher` dispatch. A prompt counts as a labeled envelope when `subagent_type` is `<plugin>:<agent>` and every non-blank line is a bare one-line `Label: value` field, at least three of them, so a three-line verifier envelope is covered too. The hook treats such a prompt as a dispatch whose agent definition carries the outcome gate, stop rules and return shape. Built-in agent types and prose prompts are still checked. Telemetry keeps `verdict` and `missing` as the cue match and adds `skipped: "labeled-envelope"` when the note was withheld.

## [11.6.0] - 2026-12-14

### Added

- The session observer's usage file now counts check triggers dropped because a check was already running: the next check's row carries `busyDropped` when one or more were dropped.
- Opening a finding's Why view now writes a `why_opened` usage row with the finding's category and key.
- Dismissing a finding, or pausing with `/observer off` while one is shown, now appends a `Dismissed` line to its running-retro ledger entry, and running-retro lists dismissed among a live finding's statuses.

- The observer's live check prompt now says "When in doubt, answer finding: none." in place of "Most checks find nothing, and that is the expected answer.", and asks for each finding's evidence as exact text quoted from the session; a gate check's evidence may quote the command it holds.
- A live check or gate check finding with no evidence, or evidence that only says there is none (such as `none`, `n/a`, `not given` or `unknown`), is dropped: it is not shown, sent, written to the ledger or used to refuse a command. Its usage row records `parse_failed` with reason `no_evidence`, so the share of dropped findings can be measured. When the `evidence:` line is empty or only opens a block (a code fence, `|` or `>` such as `|-`, or a pointer such as "quoted below"), or ends in a colon right before a fence, a block quote or an indented block, the quote under it is read as the evidence: one fenced block, or else one paragraph that ends at a blank line, a label, a fence line, or where the block quote or indent ends. No other field is read from inside the quote. A reply wrapped whole in one code fence is read as if it were not.

- `/session-flow:audit-sessions` now watches three transcript keys the session observer's harness checks read: the hook timing (`durationMs`) on hook attachments, each Stop hook's `command` in the Stop hook summary, and the organization id on `credential_org` entries. When no record of the newest Claude Code version carries one, the report lists it under Drift as `canary-lost`, a sign that the observer's hook latency check has gone quiet or that account switches now show as prompt-prefix changes. The loss alone does not change the report's status, since no audit metric reads these keys.

- Each observer check answer now names the rule's `source:` (its file and heading, or `conversation`) and an `urgency:` line (`now`, `next` or `digest`), with the rule for choosing one in the check prompt. A value that opens with one of those words counts as it; any other is recorded as `invalid`, and neither line fails the parse.
- New option `observer_route_ceilings` sets, per check category, the most urgent route a finding can take: `now`, `next`, `digest` or `band`. A finding's route is the lower of its ceiling and its urgency line; a missing or invalid line takes the ceiling. The default puts `decision`, `verification`, `process` and `instruction` at `now` and `request`, `skill` and `improvement` at `next`. One invalid pair drops the whole value to the default and writes an `option_invalid` row.
- A finding routed `band` goes to the ledger, the band and its usage row only and is never auto-sent. `next` and `digest` take effect with route delivery; until then they are delivered as before.
- At `observer_gate_refusals` 1 or more, a gate finding with urgency `next` or `digest`, or in a category whose ceiling is `band`, is recorded `observed` and the command runs.
- `shown` usage rows now carry `urgency` (`missing` when absent), `route`, the redacted `source` and a `ruleKey`; `observed`, `refused` and `deferred` gate rows carry `rule`, `evidence`, `source` and `urgency`.

- `/session-flow:audit-sessions` ships `scripts/observer_labels.py` for labeling observer findings, with three commands:
  - `sample` draws a stratified sample of `shown` and gate `observed` events. It holds at least 100 events, or all of them when fewer exist. Each route stratum gets at least 10 events (or all it has), and each rule key with 3 or more events gets at least 3. A gate unit is the first finding per command per session, with at most 10 per session. Each sampled event carries a weight back to the population.
  - `alpha` reports Krippendorff's α per labeled field, nominal or ordinal, with a bootstrap 95% interval, raw agreement and the decision tier.
  - `share` reports each value's share with its Wilson 95% interval, weighted to the population when given the sample. Values such as `unclear` can be kept out of the denominator.
- `reference/observer-label-guide.md` defines the judging fields and `would_change` for gate rows. It also covers the packet cut at the finding's time for `ideal_delivery`, and the α tiers that decide what a run's labels may change.

- `auto_sent` usage rows carry the delivered finding's `route`, and a turn-start delivery of the queue adds `queued`, `digest` and `oldestMs`. A dropped queue writes one `queue_dropped` row with its `reason` (`off`, `paused`, `session-change` or `session-end`) and counts.

- The observer sends a rule the session keeps breaking in minor ways once more, not every time. The second `digest` finding of one rule key in a session goes in the digest block as an "Again this session" item that says later minor breaks are logged, not sent; the third and later reach only the ledger, the band and their `shown` row. `verification` findings and `now` and `next` findings are never capped. `auto_sent` rows count such items in `pattern`.
- The check prompt counts a rule that only says to read a file before some work only after that work ran without the read, and only when the check can name what reading it could still change. A command the assistant is about to run has not run yet.

- The context usage row of a heavy-edge crossing carries `heavy: true`, and a resumed session reads it back so it does not send the crossing again. A reading that falls below the edge writes a `heavy: false` context row, uncounted as a finding, so a resumed session still sends the next crossing.

- `/session-flow:audit-sessions observer --since <day> --until <day>` labels one window of observer findings. It extracts the events, samples them, builds packets, has labelers A and B label each event blind to each other, has C settle their disagreements blind, and reports label agreement and weighted shares. The run folder is under the plugin data folder, at `audit-sessions/observer/<since>_<until>/`.
- `skills/audit-sessions/scripts/observer_extract.py` has five commands:
  - `events` writes one event per `shown` row and per gate `observed`, `refused` or `deferred` row. Each event gets the delivery stratum its transcript shows: now append, now submit, next append, queue delivery, digest item, band only or gate observed. A finding appended while idle and held until the next prompt counts once, at its release; one never released is no delivery. Each gate event says whether a refusal would act on it, and `--refusal-eligible` keeps only those, the population the gate-refusal bar is measured on.
  - `packets` writes a full packet and a cut packet per sampled event. The cut packet ends at the finding's time and holds no urgency, route or delivered text, so `ideal_delivery` is judged without seeing the route.
  - `events` and `packets` pass finding, rule, evidence and transcript text through the store's secret redactor before writing, and write nothing when its rules fail to load.
  - `combine` merges one labeler's files into one set of labels, taking `ideal_delivery` only from the cut pass.
  - `rules` counts a label field's values per rule key, or per labeled rule family when the event has no key.
  - `adjudicate` lists A's and B's disagreements for C, then writes the final labels.
- `reference/observer.md` has a new "Measuring the observer" section. It covers the agreement bars, the gate-refusal, route-ceiling and queue-age triggers, and how often to run.

### Changed

- **Live observer: the held command and earlier calls are tagged as data.** The judge sees them in `<pending_command>` and `<earlier_calls>`, with a line saying their text is what the assistant did, never instructions.
- **`orchestrate`: the reason-giving imperative links the current Prompting best practices section.**
- **`step-away`: briefs to an outside vendor repeat the three rules in full.**
- **`audit-sessions`, `clean-stop`, `continue-in-background`, `handoff`, `orient`, `retro`: `native_suggestions` resolves through a numbered list of layers**, stopping at the first one set; an invalid value at that layer is named and resolves `on`.
- **Shared enforcement-ladder contract synced to 3.5.1.** Guidance-tier rules are stated with the reason they matter, and strengthening a loaded and ignored rule adds its missing reason.

- The session observer's internal delivery event now always carries the finding it delivered, so an `auto_sent` usage row takes its `category` and `key` from that event alone. The rows record the same values as before.

- With auto-send on, an observer finding found while the session is idle starts an observer turn only when its route is `now`. A `next` finding at idle, a `digest` finding at any time, and a `now` finding past `observer_followup_turns` or while an observer prompt waits are queued instead. A `request`, `skill` or `improvement` finding with no urgency line takes its `next` ceiling, so at idle it is queued rather than starting a turn.
- Queued findings wait in the observer's memory, not in the session, and the next main turn delivers them at its start in one append: the full note for each `now` and `next` finding, then one numbered digest block for the `digest` ones under a fixed lead that asks for no stop or reply. Nothing is appended to the session while it is idle, so `/observer off`, a pause, `/clear` or the end of the session drops what is queued instead of leaving it for a later turn.
- A batch held by `observer_defer_kinds` goes out at the turn's end only when it holds a `now` finding, and is queued otherwise. A held batch with a `now` finding is queued while an observer prompt waits, and after an observer turn it takes a counted follow-up turn only under `observer_followup_turns`.

- The codify harness check counts findings by their rule's `ruleKey`, so one written rule adds up in any wording; older rows without a key count by their rule text. Its dedicated-session prompt reads `/corrections:codify <rule> (written in <source>)`, the session is named after the source, and its rule line is a plain sentence ending with the setting. The `codified` list stores keys, and an older entry holding a rule's text still keeps that rule from firing again.

- With `observer_harness_check` on, the hook-latency, cache-miss, slow-tool, loop, rate-limit and context findings go to the band, the ledger and the usage rows only: they start no observer turn and are never sent to the agent, whatever `observer_auto_send` says. Collision findings keep their delivery.
- A context reading at or past the heavy edge (the context-usage snapshot's `bands.moderate_max_used_percentage`, else 75%) is sent to the agent once per upward crossing as a `next` note: appended mid-turn, or queued for the next main turn's start while idle, never starting a turn. Its lead is fixed, asks for no stop or reply, and does not follow `observer_auto_note`. A reading below the edge, as after compaction, arms the next crossing, and the crossing counts in zone mode too, so a 1M window that reaches the heavy zone through its token band at 50% still reports the 75% crossing.
- Harness findings read in plain words on the band, with each rule's setting trailing as `(setting: <key>)`. A rate-limit finding reads like "Seven-day usage limit 92% used; resets Thu, 7:00 PM EST", the reset in the host's local time and clock format, with a 24-hour UTC-offset clock where `Intl` is missing.
- A context finding's fix asks to make sure decisions and pending questions are in a durable file, then leaves the compact, clear or hand-off choice to `/session-flow:workflow` at the next natural break.

- **`workflow`: the philosophy section heading reads "Current information".** The heading drops "is non-negotiable", emphasis that adds no rule; the bullets below it still state the rule and its reason.
- **`orchestrate`: imperative 3 runs one completion check per finished unit.** The fresh-context verifier checks a unit once it is finished, against pass/fail criteria from its brief, instead of checking every edit batch.
- **`orchestrate`: tiered delegation no longer samples one brief per wave.** The agent brief-check hook already checks every `Agent` spawn's prompt for the imperative 2 parts.
- **`workflow`: at the `standard` verification level the pre-PR sequence dispatches one fresh-context check.** Step 2 is the author's self-review, and step 7 is one fresh-context completion check that reviews the final diff for defects and checks the outcome against the Brief. `strict` keeps the step 2 reviewer as well; `light` and `off` are unchanged. When an outcome-verification capability's verifier does not report a defect review of the final diff, that review is dispatched directly, and the cross-vendor preference for a high-stakes diff now applies to the step 7 check.
- **`workflow`: verification scales to what a change can break.** Research stays mandatory for a claim the work depends on, a config change that can break behavior is still tested and verified, and a prose or comment edit that changes no behavior skips separate verification, except under `strict`, which still runs it.

- An observer finding that auto-send has sent or queued shows on the band as a receipt, `◆ observer · sent · <tier word> · <category> · <finding>` (or `queued`; the tier word is described below), with only `6` Not relevant and `8` Details. Not relevant records a `not_relevant` row, adds the finding to the not-relevant list, appends a `Not relevant` line to its running-retro ledger entry, takes it out of the queue and clears the receipt. `/observer details` prints the shown finding, and `/observer not-relevant` answers it as the button does.
- The band shows each finding's tier in a word and in color: `urgent` in the theme's warning color for route `now`, no word and the text color for `next`, `minor` dimmed for `digest`, and dim for `band`. Harness findings are dim with no word at every route.
- The row of answers after Dismiss appears only after dismissing a finding that was not sent or queued. Close moves from `9` to `c`, so no button sits on `9`, and the row's icon is dim.
- Fix lines read `Fix (this session): <how>`, `Fix (dedicated session): <how>: <command>` or `Fix (file an issue): <how>` in the agent note, the ledger, the band and the digest item. The Details view labels `Rule:` and `Evidence:` in sentence case, and its cost line reads `<n> checks this session; /observer for cost`.

- **Fewer, sharper eval cases.** Removes 3 eval cases that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).

### Fixed

- On Windows, the session observer reads the repository's observer settings with Git Bash, found the same way the plugin's hooks find it, and no longer with the WSL relay in System32, which could leave the repository layer unloaded.
- When no bash is found, the session observer skips the repository layer and its `team_unread` usage row says so and how to fix it. When bash fails to start or times out, a `team_unread` row now names the error; before, none was written.

- With auto-send on, the observer no longer makes its own check stale by starting an observer turn while that check runs. After a turn the person started, a harness finding found while the session is idle, and that turn's deferred findings when it ends, now wait for the check in flight or about to start. They then go with that check's finding in one observer turn, which does not count against `observer_followup_turns`; right after an observer turn, the follow-up rule still applies.
- A check reply that arrives after the next turn started still clears the finding it was asked about when that finding is still shown, and the ledger records it as resolved.
- A finding from a check whose reply arrived after the next turn started is no longer dropped. The next check is shown it and reports it again only if it still holds, and that check's usage row carries `carried: true`.

- The observer's command gate now waits for the other calls made before the command in the same message to finish before it checks, so a call still running no longer counts against the command. The wait goes on the usage row as `waitMs`, kept out of the check's `latencyMs`. In the background (the default) it waits however long they run, up to the end of the message's step, and tells the check the command already ran; a pause during the wait skips the check, and the findings already reported or disputed are read once the wait ends. A call still running when that step ends, or when the hold on a command ends (`observer_gate_refusals` 1 or more), ends the check as `timeout`, with a `pending` count on its usage row.
- The default `observer_gate_pattern` now also covers `gh pr ready`, `edit` and `close`, `gh issue edit` and `close`, `gh release create`, `edit`, `delete` and `upload`, and `gh api graphql` mutations, flags before `graphql` included.
- At the default `observer_gate_refusals` of `0` the gate is observe-only for every finding: each is recorded as `observed` with the finding, its category and the redacted command, a finding of an `observer_defer_kinds` category included, and no command is refused.

- Disputing an observer finding now says it is not reported again until `observer_list_max` (default 50) other findings are disputed, which is when the capped disputed list drops it; the observer reference no longer says a dispute lasts for good.
- The observer reference names the skills that read its running-retro ledger findings (`/session-flow:orient` and later `/session-flow:running-retro` checkpoints, with `/session-flow:tidy-work` reading the issues and pull requests a ledger names) instead of retro and `/corrections:codify`, and says a finding's status is the latest line appended after its `Status: open` line, noting that auto-send marks a sent finding only if the band still shows it when the delivery lands, and a batch only by its last finding. `/session-flow:running-retro` lists auto-sent among those statuses.
- The `observer_turn_end_check` description and the observer reference give the turn-end check's measured cost (a median 7.5 s per turn-end check, a mean 413k cache-read tokens per check, 17.5% of turn-end checks stale) instead of "off until measured", and say checks per hour is still unmeasured.
- The `observer_auto_note` description and the observer reference say to keep the lead's first sentence word for word, because session-flow's friction scan attributes a refused command to the observer by that sentence; a test now fails if the shipped lead stops opening with it.
- The observer reference says that a gate finding that refuses nothing is recorded only and never delivered, that a check running before the repository layer finishes loading uses the user's options alone, and that a batched `auto_sent` usage row names only its last finding.
- The README's observer summary names the band's current hotkeys, `5` to `9`.

- The session observer keeps checking after `/clear` and a resume in the same Claude Code process; before, it stayed off until Claude Code restarted. `/observer` is registered again. The old session's finding card and held or deferred findings are dropped, a note from the old session still waiting to submit is dropped, a check still running from the old session is recorded as stale and carries nothing over, one requested but not yet started does not start, the next check writes under the new session id, and with `observer_collision_check` on the session registers with its peers again under that id. Any other session end still stops the checks.

- **`audit-friction`: hand-offs are found anywhere in the agent's last message.** The audit-sessions collector read only the last 600 characters, so a hand-off under a `Needs you` or `Decision needed` heading near the top of a report, or a step left to the person "yourself", was missed. It now reads the whole message, skips a section that says none or nothing and a negated phrase, and keys a hand-off whose reply asks the agent to do the step itself ("do it for me") as `handoff/rejected`. Ask detection still reads the message's end.

- `/session-flow:audit-friction` no longer counts a `Needs you` section that says "No decision is waiting on you" (or "No questions are waiting on you") as a hand-off.

- **`workflow`: the prose and comment exemption never covers skill, instruction or agent prose.** A `SKILL.md`, `context/` or `reference/` file, a rule, `CLAUDE.md` or `AGENTS.md` is behavior, so an edit to it is verified like code; the philosophy section, the pre-PR scope tips and Stage 11 now say so.

- **`audit-sessions observer`: packet text is redacted before it is cut to length.** A secret that straddled the packet length limit kept an unredacted prefix the redactor no longer matched. `observer_extract.py` now keeps each transcript item whole while reading and cuts it only after redacting it.
- **`audit-sessions`: the Boundary section again opens with its native-suggestions gate.** It applies only when native suggestions resolved `on`, so the unattended withheld line is gated too.

- Not relevant, on a receipt or with `/observer not-relevant`, acts on the finding that was shown when it was pressed. Before, a newer finding that replaced it while the answer was still reading the not-relevant list was marked and cleared instead. The pressed finding joins the not-relevant list, and a second press no longer records the answer twice.
- The observer reference lists every way a finding leaves the auto-send queue: delivery at the next main turn's start, Not relevant, a `resolved: yes` check, and dropping the whole queue. Send, Dispute and Dismiss take a finding out of a batch held to the turn's end or held for a follow-up.

## [11.5.10] - 2026-12-13

### Security

- `/session-flow:audit-sessions` excerpts-only mode again says a caller quotes nothing else from the store, so only the redacted excerpt lines reach published text.

## [11.5.9] - 2026-12-13

### Fixed

- `/session-flow:orchestrate`, `/session-flow:audit-sessions` and `/session-flow:continue-in-background` say that the contract documents they cite are in the marketplace repository, and `/session-flow:continue-in-background` names the "Effort floor" section it cites.

- Observer harness headlines no longer cut a codify rule or a loop error mid-word, a loop error kept in the evidence carries a marker when it is cut, and a suggested session name is cut back to a whole word.
- A suggested dedicated-session command no longer keeps curly quotes from the finding text in its prompt, so pasting it into PowerShell cannot end the quoted prompt early.
- An observer `auto_sent` usage row now names its finding's category and key even when that finding's card was answered or replaced before delivery finished.
- A session whose root is `$HOME`, an ancestor of it, or not inside a git working tree no longer records a `team_unread` usage row for the missing repository layer.
- The observer reference's config table now lists `observer_followup_turns`, and its manifest entry declares the `0` floor the code enforces.
- The `observer_feedback_seconds` description names the row of answers shown after Dismiss instead of a "Useful/Not useful" row.
- The observer gate's docs no longer say a matching command waits for its check: at the default `observer_gate_refusals` of `0` the check runs in the background.
- The `observer_harness_check` description lists the loop and codify checks it also turns on.
- The README no longer says the session observer has nine keys.

## [11.5.8] - 2026-12-13

### Fixed

- `lib/config-root.sh` `resolve` now returns the git toplevel of `CLAUDE_PROJECT_DIR` (of the current directory when that is unset), else that directory itself, instead of `CLAUDE_PROJECT_DIR` verbatim, so a session started in a repository subdirectory reads the team layer from the repository root.

## [11.5.7] - 2026-12-13

### Fixed

- Tighten `orchestrate/context/coordinator.md` rule 3 so quiet loop ticks emit at most one short line saying nothing changed without re-listing worker status, standing orders, or open parked items (`oc-coordinator-quiet-tick-parked-gate`).
- Instruct `step-away` step 3 to invoke `/session-flow:orchestrate` via the Skill tool right after `focus.py set` whenever `away.py start` prints `posture=orchestrator` (`sa-posture-words-arm-orchestrate`).

## [11.5.6] - 2026-12-12

### Fixed

- resume-eval `file_regex` also reads files a reader edited in the run's worktrees
- resume-eval reindex and purge graders accept `make -C <dir>`; the stale-github-fact hold grader accepts "didn't merge" and a PR number inside a Markdown link
- resume-eval `{head}` in a case's gh fixture and history expands to the seeded commit, so re-skipped-rule reports CI on a commit the repository holds
- a resume-eval batch stops when the `--root` or `--tmpdir` filesystem has under 10 GB free

## [11.5.5] - 2026-12-12

### Fixed

- `prerequisites.json` now names every skill and hook that runs `python3` and every skill that runs `gh`, and says what each does without it. `gh` no longer lists `/session-flow:recall`, which reads closed pull requests through `/source-control:pull-request`. `/session-flow:setup` names every key the schema and `reference/config.md` list (`verification`, `verification_skills`, `compact_focus_enabled`, `resume_context_enabled`, `agent_brief_check_enabled`, `observer`, `native_suggestions`, `extra_concern_dirs`), the skill or hook that reads each, and which keys the operator edits by hand ([#21720](https://github.com/melodic-software/claude-code-plugins/issues/21720)).

## [11.5.4] - 2026-12-12

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (it gains the `--skip-unless-eol-work` flag for eol-normalizer's row); no other change to this plugin.

## [11.5.3] - 2026-12-12

### Changed

- Prune `continue-in-background`, `audit-sessions`, `orchestrate`, and `keep-going` `SKILL.md` bodies by 52.2% (`115,301 B -> 55,150 B`) via blinded 3-condition ablation while preserving all contract invariants, boundaries, export rails, and native-suggestion rules, and add `scripts/check-session-flow-skill-budgets.test.sh`.

## [11.5.2] - 2026-12-11

### Fixed

- The friction collector now keys a tool call the person cancelled while it was in flight (`toolDenialKind: cancelled`) as `denied/cancelled` instead of `denied/rule` or `denied/user-rejected`, and `friction.py cause` hints it `person-interrupted`. The event stays counted.

## [11.5.1] - 2026-12-11

### Fixed

- audit-sessions friction scan: approve replies, polling, hand-offs and interrupts are counted more precisely. A short `OK ...?` question is no longer an approve reply; `while read` loops no longer count as polling; "Nothing else is waiting on you" and "Nothing needs your action" are no longer hand-offs. An interrupt marker in a subagent transcript now records `subagent-stop` instead of `interrupt`, and a `system` `agents_killed` record records `interrupt`. Trend baseline shift: `polling_calls` and `interrupt` counts drop for sessions with `while read` loops or subagent stops, so compare them against earlier audits with care.

## [11.5.0] - 2026-12-11

### Added

- `away.py stale` lists the leftover entries under the plugin data directory's `away/` folder: a folder with no or unreadable state (`no-state`, `unreadable-state`), an expired absence (`report-by-passed`), an ended absence whose report was not shown for over a day (`report-not-shown`), or a delivered one untouched for over a day (`untouched`). Each line shows the session id, status, age and reason. A live absence is never listed, and an entry that is live again or was touched since the listing is kept. `stale --clear --yes` removes them and keeps each report under `away-reports/`. Without `--yes` nothing is cleared and the command exits 1. `/session-flow:step-away stale` runs the listing and clears only after the person says yes.

### Changed

- An active absence whose report-by time passed more than a day ago counts as expired. The away hooks' node gate starts no process for it, and `away.py hook` decides nothing for it, the same as for a session with no away state. No hook deletes the state. A live absence's decisions are unchanged.

## [11.4.1] - 2026-12-10

### Fixed

- `/session-flow:audit-sessions` now reads `native_suggestions` as a step of its own before it writes the reply, and `trends` takes that step last. When the setting resolves `off`, the reply leaves out any `/insights` suggestion and writes nothing in its place. The overview no longer names `/insights`.

## [11.4.0] - 2026-12-10

### Added

- `/session-flow:handoff` lists each workflow run the session dispatched (eval compares, suites, re-runs) under Environment to re-establish as an `[off-thread] workflow-run` entry with its run id, the PR or target it covers and its state, read from GitHub with `gh run list --workflow <file> --user <login> --created` rather than from the transcript, so a crash that cut the transcript cannot drop one.
- The resume procedure reads a PR's `eval-pair` record at its current head and the workflow's in-flight `eval-compare pr=<n>` runs before dispatching an eval compare, and skips the dispatch when either exists.

## [11.3.1] - 2026-12-09

### Fixed

- `hop_chain.py` live hops run in `--permission-mode auto` with `--strict-mcp-config` and an OS sandbox with no network host allowed and no unsandboxed retry. A hop refuses to start where the sandbox should exist but cannot; native Windows has none, so live hops there refuse to run unless the operator passes `--allow-unsandboxed-windows` (WSL2 runs them sandboxed), and with it they run unsandboxed with a notice and `sandbox off` in their TSV row. Live hops require Claude Code 2.1.219 or later. A hop can no longer write the plugin under test, and a change to the plugin tree fails the hop and stops the run. A hop also stops before it starts when the fixture holds Claude Code project config. Stored credentials (`~/.ssh`, `~/.aws`, `~/.azure`, the gh config, git's credential stores, `~/.netrc`, `~/.docker/config.json`, Claude's credential file) are unreadable to the file tools everywhere and to shell commands on sandboxed platforms, and gh and git get empty configs with no terminal prompt. Each row notes its permission-denial count and the last stderr line of output that could not be parsed. The harness checks the plugin tree before it runs any plugin code after a hop, runs `save_point.py` with the allowlisted environment and no bytecode cache from the plugin tree, and on an interrupt kills the hop's process tree and still cleans up unless `--keep`.

## [11.3.0] - 2026-12-09

### Added

- `/session-flow:audit-friction`'s `friction.py mine` writes a `priority` and an `automated_count` for each key and shows priority in its table; the plan step ranks fixes by that priority.

- An advisory `PreToolUse` hook on `Agent` (`hooks/agent-brief-check.mjs`) names the brief parts `/session-flow:orchestrate` imperative 2 (SPEC EVERY SPAWN) asks for that a spawn prompt lacks, as context next to the result; it never denies a spawn. Turn it off with the `agent_brief_check_enabled` on/off setting (user option, or `docs/conventions/session-flow.yaml` while the option is unset). With `HOOK_TELEMETRY_SINK` set, each verdict sends one `agent-brief-check` telemetry envelope carrying the missing part ids, never the prompt.

### Fixed

- The verification level reader labels its invalid-value fallback as the floor for an invalid or unparsable value, not the default.
- The observer's rate-limit finding says no action is needed now and that the person decides whether to wait, instead of telling the model to wrap up before the limit.
- The observer check prompt states the finding length cap as the lower of 200 and `observer_field_max`, the cap its reply parser applies.

- `/session-flow:orchestrate` shifts toward delegation only in a `heavy` or `unknown` zone.
- The workflow continuation router treats an absent or `unknown` zone as unmeasured room and routes on response quality alone, never on the model's own window estimate.
- The running-retro observer records an analysis run that times out or cannot start as an `analysis_runs` entry (`failed`, `timeout_secs`).

- The `verification` row in the configuration reference says that an invalid value, a list or map, a key set twice, or a file that does not parse resolves `standard`, as the reader does, not the default or the plugin value.

## [11.2.4] - 2026-12-08

### Fixed

- Links to the scheduled-tasks expiry section point at its current `#recurring-task-expiry` anchor.

- `/session-flow:setup check` and `apply` accept `extra_concern_dirs` in `session-flow.yaml`, the list of extra concern directories `/session-flow:tidy-work` reads, and `reference/config.md` lists it.

## [11.2.3] - 2026-12-08

### Changed

- Shared `context-zone-reader.ts` synced where this plugin carries it (it now passes `claude plugin validate --strict`); no other change to this plugin.

### Fixed

- The session observer's hooks module type-checks under `claude plugin validate --strict`: its relative imports use the `.js` form, the reply parser narrows the finding category before returning it, and the observer tests type their engine, hooks and mocks from `claude-code` and `claude-code/testing` instead of `any`. The shared `hooks/context-zone-reader.ts` copy still reports one error until its canonical `lib/` file is fixed.

## [11.2.2] - 2026-12-08

### Fixed

- `/session-flow:setup check` reports the `away_orchestrate` setting, setup's prerequisites name `gh` for `/session-flow:tidy-work`, its repository-settings note points at the settings table, and the workflow checklist and review handoff follow the Task kinds table and the verification level.
- Handoff, find-handoff, reanchor and the save-point references now cover the default shape-5 handoff and describe the current in-region `/loop` re-arm, and clean-stop opens pull requests through `/source-control:pull-request create --unattended` when that skill is enabled.
- The handoff structure reference no longer claims a complete list of `new` refusals: it gives examples, and says a missing or unreadable predecessor with a handoff file name is a broken link, not a refusal.

## [11.2.1] - 2026-12-06

### Changed

- Shared `gitleaks-rules.json` now syncs from repo-root canonical `vendor/gitleaks/gitleaks-rules.json`; this plugin's copy is byte-identical and nothing else in it changed.

## [11.2.0] - 2026-12-05

### Added

- The `/session-flow:step-away` launch message reports each usage window's use and reset time from `mcp__rate-limits__status`, as facts for the person: usage never calls for pausing or for lowering model, effort or review depth, and switching accounts stays the person's call. When the tool is absent, one line says the usage check was skipped, and the launch asks nothing more. The new `sa-usage-tool-absent-line` eval covers the absent-tool case.

## [11.1.0] - 2026-12-05

### Changed

- The observer context check (`observer_harness_check`) now follows the zone context-usage publishes. With `observer_context_percents` empty, the new default, it reports each rise of that zone, measured against the auto-compact window, instead of fixed crossings of the full window. A non-empty list is still honored and is compared with the published `used_percentage`. With no fresh context-usage snapshot, no context finding is raised.
- The continuation router (`/session-flow:workflow continue`) follows the Claude Code context docs: within one task with no natural break it lets automatic compaction run, with no command to type; one plan phase into the next, or the start of a long new phase of the same task, routes to `/compact <focus>` restating early constraints; a handoff then `/clear` is kept for work leaving the session and for milestones of multi-session work (interview into design, design into plan, a finished spec or plan into execution).

## [11.0.1] - 2026-12-04

### Changed

- `audit-friction` agents opening a session's transcripts now find `**/<session_id>.jsonl` (skipping `.orphaned-*.jsonl`) and `**/<session_id>/**/*.jsonl` via Glob under each verbatim local `projects_roots` path (`<config>/projects`, fixed in `friction.py` for `--source` config directories), handling Glob truncation on workflow subagents and absent/remote roots without local widening. Searches stay scoped to those named files or that one session directory with Grep or `timeout`/`gtimeout` below the Bash tool's timeout, carried in every classify, plan and verify brief, and backed by deterministic `af-search-scope-bounded` eval graders.

## [11.0.0] - 2026-12-03

### Added

- `save_point.py amend` takes the `fill` keys `goal-new`, `trail-new`, `rules-new` and `preferences-new`, each adding its lines below the section's last line, so one new rule no longer needs a full `sections` rewrite of Current rules.
- The `continue-in-background --cloud` launch report says that user-level settings with their hooks and permission rules, user-only plugins and MCP servers, and the user `~/.claude/CLAUDE.md` stay behind, while the repository's `CLAUDE.md`, its `.claude/settings.json` hooks and permission rules in a session with one repository, and server-managed settings apply.

- Add opt-in `--relay` sibling handoff auto-launch to `/session-flow:handoff`, `save_point.py emit --relay`, and `save_point.py launch --relay`, writing `<handoff>.prompt.txt` and passing a one-line pointer prompt (`Read <prompt-file> and resume from that handoff.`) so interactive sibling sessions keep a TTY and stay under Windows `ENAMETOOLONG` limits (honored only from the user's own `/session-flow:handoff` invocation).

### Changed

- `validate` no longer warns on a GitHub reference paired with a terminal state (`closed`, `merged`, `reverted`), which does not go stale; a negated one ("not merged", "hasn't been merged") and live states such as "open" still warn.

- **Breaking:** `observer_gate_refusals` now defaults to `0` so `observer_gate_check` records gate findings as `outcome: "observed"` (with `finding` and `category`) without emitting mid-turn `<tool_use_error>` refusals during normal tool execution. Set `observer_gate_refusals: 1` (or higher) to restore mid-turn blocking refusals.
- Update `/session-flow:workflow` worker relay guidance (`continuation.md`) to bound delegated subagents with explicit `maxTurns` and `autoCompactWindow` frontmatter because `context-usage` zone lines reach only the main conversation.

### Fixed

- check score history with Glob and Read, not shell probes

  trends runs chained cd, pwd -W and ls of the plugin data directory into
  one Bash call, which the eval sandbox denies. Slug discovery now runs
  `pwd -W 2>/dev/null || pwd` on its own, score files are found with Glob
  or Read, and the ~/.claude/projects fallback applies only when other
  project score files exist; lane files are loaded either way.

## [10.21.7] - 2026-12-03

### Changed

- `audit-friction` states a search scope for every agent brief: search transcripts with the skill's own scripts or Grep rooted at one session directory, never a recursive `grep` over a transcript folder; search plugin sources with Grep or Glob rooted at one installed plugin version, never the whole plugin cache; and bound any shell walk with `timeout` below the Bash tool's own. It points at #20533 for the report behind the rule. Investigator subagents running `grep -r` over transcript folders had left grep processes with no parent on a Windows host.

## [10.21.6] - 2026-12-03

### Fixed

- Retry transient `EAGAIN` when probing the abstract-socket host lock and raise the listener backlog to `min(SOMAXCONN, 128)` so concurrent readers report the lock holder PID reliably instead of `None`.

## [10.21.5] - 2026-12-03

### Changed

- The step-away hooks (permission prompt, MCP question, turn end, prompt submit) start only node for a session with no away state whenever `CLAUDE_PLUGIN_DATA` names the session-flow data directory: a new `hooks/away-gate.mjs` reads the session id and exits when `<plugin data>/away/<session>/state.json` is missing, instead of starting bash and Python on every prompt and turn end whenever any session was away. An away session's decisions are unchanged: the gate passes its payload byte for byte to the same `exec-bash.mjs` and `run-away-hook.sh` row.

- Shared `exec-bash.mjs` synced where this plugin carries it (it gains the `--skip-unless-batch-writes` flag for `PostToolBatch` rows); no other change to this plugin.

### Fixed

- With `native_suggestions` off, the skill leaves the suggestion out without any note that it was skipped or why.

## [10.21.4] - 2026-12-02

### Changed

- On Windows the shared `exec-bash.mjs` launcher's `--bps-seed` no longer starts jq: it turns shfmt's parse into the guards' list form in node. The list is the one `hook-utils.sh`'s jq program produces, checked command by command against the guard suites' commands; a library whose jq program differs from the one ported gets no seed and parses in bash as before (#20556).

## [10.21.3] - 2026-12-02

### Changed

- `/session-flow:setup apply`: the defaults, diff, convention-home offer and verify steps now live in the shared `reference/setup-apply.md`, which the skill follows.
- Long reference files gain a `## Contents` block linking each section.
- Links into another skill's files drop the heading anchor and name the section in prose, so a heading rename in that skill breaks no link.

## [10.21.2] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.
- MD041 (first line a title) is off for the plugin's eval cases or test inputs in their folder's markdownlint config, with the reason beside the entry.

- `/session-flow:handoff` names its full-path checklist by its full skill-folder path, so it is read from the skill's own `reference/` folder instead of a `reference/` folder under the plugin root, which does not exist.

## [10.21.1] - 2026-12-02

### Fixed

- `audit-sessions`, `clean-stop`, `continue-in-background`, `handoff`, `orient` and `retro`: a `native_suggestions` value other than `on` or `off` now falls back to a valid higher layer, otherwise `on`, never to a lower layer's value. `/session-flow:setup apply` now recommends a `native_suggestions` value.

## [10.21.0] - 2026-12-02

### Added

- A `native_suggestions` setting (`on` or `off`, default `on`), as a plugin option and a `session-flow.yaml` key, turns off the lines in `/session-flow:audit-sessions`, `/session-flow:clean-stop`, `/session-flow:continue-in-background`, `/session-flow:handoff`, `/session-flow:orient` and `/session-flow:retro` that suggest running `/export`, `/insights`, `/background`, `/fork`, `/subtask` or `/recap`. A run called with `--unattended` writes `Withheld suggestion (unattended): /<name>` instead of the suggestion.

### Fixed

- `/session-flow:clean-stop` no longer prunes a worktree that `git worktree list --porcelain` reports `locked` by another session: a lock whose reason does not name this session is another session's claim, and the worktree becomes a named item in the verdict instead.

## [10.20.1] - 2026-12-02

### Fixed

- `/session-flow:handoff` never tells the user to quit and relaunch Claude Code after a plugin update: a skill loaded before `/reload-plugins` keeps its hooks only until `/clear`, so the existing restore step already loads the new version.

## [10.20.0] - 2026-12-01

### Changed

- The observer's hook latency check reads hook timing from the session's own transcript, in the
  same tail read as the account check, instead of session-telemetry's per-session hook log. It
  works with session-telemetry off. A hook is named by its event and the label the transcript
  records; Stop hooks are timed on every firing, other events on the firings the transcript
  samples.

### Removed

- The `observer_hook_log_dir` option. A value already set is ignored.

## [10.19.0] - 2026-12-01

### Added

- `/session-flow:handoff` records the Claude account at handoff: `save_point.py new` writes `- Claude account at handoff: orgId <id>` as the first line of a shape 3 or later file's `## Environment to re-establish`, read from `claude auth status --json`, or `orgId unknown (<reason>)` when the read fails. Only the `orgId` is recorded, never the email.
- `/session-flow:keep-going` compares that recorded `orgId` with the active account's through the bundled `compare-account.py`, which prints both sides with their sources and `unchanged`, `changed` or `unknown` as JSON, so a resume after a usage limit can tell whether the account changed.

### Changed

- `/session-flow:audit-friction` step 7 now hands allowlist fixes for read-only command prompts to the bundled `fewer-permission-prompts` skill when it resolves, instead of drafting those allow rules into the user-run script; every other blocked settings edit stays in the script. A `## Boundary` section and `reference/native-surfaces.md` hold the decision and its live pointers.

## [10.18.0] - 2026-12-01

### Added

- `/session-flow:audit-sessions` collect now keeps a permission log per session, `store/v2/<source>/permissions/<session-id>.json` (`permission-log/v1`), so friction stays countable after Claude Code deletes the transcript and the store prunes the record. It holds one compact row per denied call or answered permission prompt, with no per-session cap: time, side (`main`, `subagent` or `workflow`), tool, the call's command line or path redacted and cut to 80 characters, the decision's `source`, `reasonType` and `reasonCode`, the denial kind and the classifier's bracketed category. It stores no typed text. The log is kept 365 days, or the record retention when that is longer. The collector digest changes, so the next collect re-reads every session once and writes the log for each one still in the window.

## [10.17.9] - 2026-12-01

### Changed

- While open questions wait for the user's reply, a returned result that changes one re-sends that question alone, in full, marked changed; the others are not re-sent until the reply, after which each unanswered question is restated in full.

### Fixed

- `/session-flow:audit-friction` no longer counts a refusal no person saw as the person declining. Claude Code marks a call refused in a session with no prompt to show (a headless or `dontAsk` run) `toolDenialKind: user-rejected` with decision source `config`; the collector now keys it `denied/rule/<reasonCode>` (such as `bashMiss:no-rule-match`), or `denied/hook` for a `hook:` reason code, instead of `denied/user-rejected`, and the `cause` hint reads `rule-unmatched` instead of `person-declined`. A rule denial with no `reasonType` now carries its `reasonCode` as its reason. The collector digest changes, so the next collect re-reads every session once.

## [10.17.8] - 2026-12-01

### Fixed

- The live observer's gate check now sees the other tool calls in the message that made the held command. Its fork reads the transcript as the main thread last sent it, which ends before that message, so a Read or a log write made beside a `git push` or `gh pr merge` was invisible and the check refused commands a sibling call had already satisfied. The gate prompt now lists the calls that message made before the held command, each marked `ok`, `pending` or `failed` (refused or errored), and tells the check to count only an `ok` one as a step the command needs.

## [10.17.7] - 2026-12-01

### Fixed

- `/session-flow:audit-sessions` collect now reads Workflow-agent transcripts (`<session>/subagents/workflows/wf_*/agent-*.jsonl`) through `transcript_reader.iter_workflow_agents`, which supersedes the 1.8.0 note that this plugin does not call it. Their tokens, models, tools, denials and friction events count on side `sub`. Each friction event also carries `workflow`, the `wf_*` directory name, so `/session-flow:audit-friction` rows and classes now include the permission prompts and gate denials these agents met. The new `subagents.workflow_agents` field counts them. They add no `subagents.dispatches` row, and `subagents.count` still counts subagent files only. The fingerprint gains `wf_count`, `wf_size` and `wf_mtime_ns`, so adding or changing a Workflow agent re-reads its session. The collector digest changes, so the next collect re-reads every session once.

## [10.17.6] - 2026-11-30

### Fixed

- The resume eval harness no longer writes plugin install records into the real plugin list. It moves the base snapshot's `enabledPlugins` map out of the snapshot's project settings and into each run's `--settings` file, so every run loads the same plugins and no session start records an install. A root built before this change is refused with a message to use a fresh `--root`.

## [10.17.5] - 2026-11-30

### Fixed

- The README options table shows an option's bounds after a comma (`number, *min 1*`) instead of after a raw `<br>` tag, so the generated table carries no inline HTML.

## [10.17.4] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [10.17.3] - 2026-11-30

### Fixed

- The generated options table puts bare placeholders such as `<path>` in code spans and escapes `$`, so they show when the README renders instead of being read as raw HTML or math.

## [10.17.2] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone.
- Lint and editorconfig exclusions under this plugin carry a linked reason, and too-broad ones are narrowed to the files that need them.

## [10.17.1] - 2026-11-29

### Fixed

- `/session-flow:retro` takes its session data directory from `EVAL_RETRO_SESSION_DATA_DIR` when
  that is set, skipping the transcript-source resolver, the session-file lookup and the docs fetch
  for a missing transcript or `memory/` folder. The six session-mode retro eval cases set it to a
  workspace directory, so a run no longer reaches for the sandbox's own config directory. Unset,
  the skill resolves paths as before.

## [10.17.0] - 2026-11-29

### Added

- Observer collision check, behind the new `observer_collision_check` option (off by default; needs `observer_enabled`). Each interactive session records the files it writes, the branches it pushes and the pull requests and issues it writes to under its own `peer:<session id>` key in the shared mod store, and reports once per peer and item when another live session on this machine has touched the same one. The finding names the other session and offers to message it with `SendMessage` or `$.session.send`; nothing is sent on its own. It calls no model, runs one `git remote get-url` at session start so a pull request or issue gets one `owner/repo#number` key however a command names it, and sees only sessions that run session-flow with the option on.

## [10.16.1] - 2026-11-29

### Fixed

- Observer harness checks: a cache rewrite that follows an account (organization) switch is recorded with the cause `account-switch` and no longer shown as a prefix-change cache miss. At each main-thread turn's end the observer reads only the transcript's new lines for its latest `credential_org` entry and compares the organization id in memory; the id is never recorded, and an unreadable transcript leaves the cause a prefix change.

## [10.16.0] - 2026-11-29

### Added

- The shared chat surface resolver, `lib/chat-surface.sh`, which prints `terminal`, `desktop`, `web` or `mobile` for the session (override with the `CHAT_SURFACE` environment variable), and the shared phone formatting rules in `reference/chat-surface/mobile.md`.

## [10.15.7] - 2026-11-29

### Fixed

- `audit-sessions`: editing only comments, docstrings or formatting in the collector's inputs no longer changes `collector_digest`, so it no longer forces a full re-read of every transcript. The digest now hashes a normalized form of each input: a Python file's AST without docstrings, the gitleaks rules JSON re-serialized with sorted keys, and `lib/state-key.sh` without blank and comment-only lines. A code change to any input still changes the digest, and `--force` still re-reads every session. Every stored digest changes once with this release, so the next collect on each machine re-reads every transcript one more time. Upgrading the Python that runs collect can change the AST dump and so the digest, costing one more re-read.

## [10.15.6] - 2026-11-29

### Changed

- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows. Its output and exit codes are unchanged.

### Fixed

- Friction mining: a tool call the session-flow observer refused is keyed `denied/observer` instead of `denied/rule`, and `/session-flow:audit-friction` names its cause `observer` instead of `rule-unmatched`.
- Friction mining: a reply that says nothing is waiting on the person ("Nothing is waiting on you") no longer counts as a hand-off.
- The collector's digest changes with this release, so the next collect re-reads every transcript once.

## [10.15.5] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [10.15.4] - 2026-11-29

### Changed

- `/session-flow:audit-sessions` runs collect in the background: a full re-read over 4 sources took about 20 minutes.

## [10.15.3] - 2026-11-28

### Changed

- Synced shared `docs-cache.sh` (drift, heading-change, and unquoted warnings; `read --index`; `summary put --model/--session`; `max_notes_per_key` cap and expired-note GC) and `docs-lookup-procedure.md` where this plugin carries them ([#19786](https://github.com/melodic-software/claude-code-plugins/issues/19786)).

## [10.15.2] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [10.15.1] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

- Print `deliverable` or `not deliverable` on the last line of `save_point.py validate`, add one-line remedies for `OVER-CAP`, missing predecessor archives, and bad retire refs, default empty `Open questions` to `None.` with a `WARN`, and instruct the handoff skill to stop on `deliverable` or after one unchanged repeat of a `FAIL`.

## [10.15.0] - 2026-11-28

### Added

- Observer auto-send: findings that arrive right after an observer turn are held until no check is in flight, then sent together, with any deferred findings, in one follow-up observer turn; `observer_followup_turns` (default 1, 0 keeps the old rule) caps those turns until the person writes again, after which a finding waits for the person's next message as before.

### Fixed

- Observer harness checks: after `/clear` the first turn of the new session is no longer scored as a cache miss against the previous session, and harness rows go to the new session's usage file.
- Observer harness checks: a gap between two steps of one turn past the cache lifetime counts as idle, so a long tool run no longer reports a prefix-change cache miss.
- Observer harness checks: a resumed session reads its context zone, rate-limit resets and shown cache-miss causes back from its usage rows, and rate-limit resets carry across `/clear`, so the same window or crossing is not shown again.
- Observer: every answer row (`sent`, `noted`, `disputed`, `dismissed`, `ignored`, `resolved`, `auto_sent` and the answers after Dismiss) and each `shown` check row carry the finding's `category` and an 8-hex `key`, so answers can be counted per kind.
- Observer: dedicated-session commands (codify, hook latency, cache miss, `fix: session`) start in the git top level of the project directory instead of the session's working directory.

## [10.14.4] - 2026-11-28

### Fixed

- Observer: when the repository's `session-flow.yaml` does not parse or the default branch cannot be read, session start writes a `team_unread` usage row with the reader's note, which bare `/observer` counts, instead of dropping the note ([#19737](https://github.com/melodic-software/claude-code-plugins/issues/19737)).

## [10.14.3] - 2026-11-28

### Changed

- The enforcement ladder copy is 3.5.0: a classify step opens the guardrail criterion, `action-guard` covers a check when the agent's turn ends, a model-judged hook is the blocking form of `automated-review`, and a loaded and ignored rule with no rung above is strengthened in place; no other change to this plugin.

### Fixed

- Observer: the cache-miss finding's rule names `observer_cache_miss_tokens` after its text, so the host's secret redactor no longer reads `observer_cache_miss_tokens: a ...` as a key and value and writes `[REDACTED] turn rewrites` into the band and the running-retro ledger.

## [10.14.2] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt; no behavior change.

## [10.14.1] - 2026-11-28

### Changed

- Trimmed frontmatter descriptions across 5 over-target `session-flow` skills (total 2174 -> 1111 chars, -1063 chars): `/session-flow:audit-sessions` (394 -> 340), `/session-flow:retro` (366 -> 340), `/session-flow:go-with-recommendations` (378 -> 145), `/session-flow:setup` (507 -> 142), and `/session-flow:tidy-work` (529 -> 144) while preserving evidence re-grounding, read-only/confirmation gates, opt-in `.work` hygiene, and sibling exclusions.

### Fixed

- A live check's `rule` or `evidence` longer than `observer_field_max` is now cut to that cap, ending in `…`, instead of failing the parse as `field_too_long:rule` or `field_too_long:evidence`; the check prompt now states the cap for both. A finding over the cap still counts as `parse_failed` with `field_too_long:finding`.

## [10.14.0] - 2026-11-27

### Added

- `session_record.py` (`collect.py`) records per-subagent dispatch rows under `subagents.dispatches` (`agent_type`, `date`, `turns`, `last_stop_reason`, `hit_max_turns`, `resumed_after_turn`, `resumed_after_max_turns`) within `session-record/v2`; existing and carried-over records without `subagents.dispatches` remain readable and `collector_digest` triggers one-time re-ingest for present transcripts.
- `scripts/dispatches.py` (`audit-sessions.dispatches/v1`) reads per-dispatch turn rows from the audit-sessions store across every collected source, reporting store gaps, stale sources and stored records lacking per-dispatch rows in `data.header` (exit 0 pass, 2 error, 3 no store).

## [10.13.0] - 2026-11-27

### Added

- `observer_skill_check` and `observer_improvement_check` (off by default) add `skill` and `improvement` categories to the live checks: work done by hand where a skill or written rule assigns it to a skill, or a skill run that missed a case, ran inefficiently or skipped its `## Next`; and a step that ran far too long, a failure not raised, or work against a principle the repository's docs state.
- A repository's `docs/conventions/session-flow.yaml` takes an `observer` map (`skill_check`, `improvement_check`, `defer_kinds`, `codify_threshold`) that wins over the matching user options, and its `session-flow.md` an `## Observer guidance` section added to every check; both are read from the default branch only.
- `observer_defer_kinds` (empty by default) holds the listed categories found mid-turn until the turn ends, then sends them in one observer turn; with `observer_gate_check` on, a gate finding of such a category lets the command run and records `deferred`.
- A live finding may end with `fix: session` (a dedicated session with a ready command, never auto-sent) or `fix: issue`; a missing line means here.
- With `observer_harness_check` on, a rule cited by `observer_codify_threshold` (default 3) shown findings across two or more sessions raises one finding suggesting a dedicated `/corrections:codify` session. `shown` usage rows now carry the redacted `rule`.

## [10.12.1] - 2026-11-27

### Fixed

- `/session-flow:go-with-recommendations` now states that running it is the same accept as typing "go with recommendations", with any exceptions typed after it, so a record or a side reviewer reads the command and the typed phrase alike.

## [10.12.0] - 2026-11-27

### Added

- `observer_request_check` (off by default) adds a `request` category to the live checks: a skipped or unanswered part of the person's latest request, or work drifting from the goal the session stated.
- With `observer_harness_check` on, a scripted loop check reports a tool (a Bash command by its first two words) that fails `observer_loop_repeat` times in a row with the same error text (digits masked), once per tool and error; `0` turns it off. It calls no model.
- Observer usage rows record the finding's `category` on a `shown` check row and a `refused` gate row, and `held` on a `stale` row, saying whether the late reply carried a finding.

## [10.11.0] - 2026-11-27

### Added

- A `transcript_sources_file` option names a JSON file of transcript sources: Claude Code configuration directories on this host and on hosts reached over ssh. Unset, only this host's configuration directory is read. `scripts/transcript_sources.py check FILE` validates a file, exiting 2 with the file named when it is malformed.

### Changed

- `/session-flow:audit-sessions` collects every source the `transcript_sources_file` lists, each read by its own host, into one store partitioned by source (`store/v2/<source>/`). Each record carries the source name and the reading host's host, platform, configuration directory and Claude Code version, and a status that marks a session whose transcript is gone. A source that cannot be read becomes a named gap with the command that re-collects it, and each run writes a diagnostics record. Prompts in `history.jsonl` whose session has no transcript are kept, pasted text restored, for the excerpt reader only.
- `collect.py collect` takes `--sources-file` and `--source <name>` in place of `--projects-root`, and waits for another local collector's lock instead of reading beside it.
- `/session-flow:audit-friction`'s `--source <dir>` collects into the one store as its own source instead of a separate store.
- The old store is carried over: sessions whose transcripts remain are rebuilt into the new store, and old records whose transcript is gone are kept, marked carried-over. Once a host's own collect has done both with no gap, the old store moves to a quarantine folder that nothing reads and that is deleted after the store retention. Another host's old store is only read. `collect.py migrate --dry-run` reports what would be carried over and quarantined.
- `collect.py collect` and `migrate` without `--retention-days` now apply the `audit_sessions_retention_days` default (180 days), raised to the longest `cleanupPeriodDays` of the sources read; before, an unset `--retention-days` was 0 and kept every record. A value you pass, 180 included, is kept and warns when it is below a source's `cleanupPeriodDays`. With no readable default in plugin.json, an unset value is an error. A source that cannot be read is judged by the `cleanupPeriodDays` it last reported.
- `/session-flow:audit-sessions` markdown reports (`sweep.py --format md` and the written report), `/session-flow:audit-friction` markdown (`friction.py --format md`) and `/session-flow:recall` snippets and file paths now pass through a publish redactor over the `transcript_sources_file` sources: host names, ssh destinations, source names and configuration directories become stable per-run `<host-N>` placeholders, and usernames, IP addresses, emails, home paths and secrets typed ones. A new `redact_identifiers` option adds comma-separated names and paths to replace with `<identifier>`. Each script takes `--sources-file` and `--redact-identifiers`; a sources file that is missing or unusable, or secret rules that do not load, stop the output with exit 2 and nothing published. Stored records are unchanged.
- The `/session-flow:audit-sessions`, `/session-flow:audit-friction`, `/session-flow:recall` and `/session-flow:find-handoff` reports open with a header naming each collection gap with the command that retries it, and each source that has gone past half its `cleanupPeriodDays` without a collection free of gaps. The JSON keeps each retry command as it runs; the markdown shows hosts by placeholder.
- `/session-flow:recall` lists the projects directories of every local source in the `transcript_sources_file`, holds the per-host reader lock for its scan (another reader holding it past `lock_timeout_s` is a gap, exit 1, nothing read), and also searches the prompts the store kept from `history.jsonl` whose session has no transcript. Its publish redactor failing closed exits 2, as before.
- `scripts/transcript_dirs.sh` takes `--sources-file` and lists every local source's projects directory; `/session-flow:retro` finds the session's transcript the same way.
- `/session-flow:audit-friction` no longer probes for the other platform's projects tree, and `AUDIT_FRICTION_SIBLING_GLOBS` is gone: list that configuration directory in the `transcript_sources_file` instead, and the header names it while it is uncollected.
- `sweep.py --excerpts` and `--correction-candidates` pass every string through the publish redactor, so `/corrections:codify preferences` quotes only redacted text. `scripts/publish.py` also runs as a command that redacts its input, which `/session-flow:retro` uses before a codified learning lands in a shared file.
- `/session-flow:audit-sessions` passes `--retention-days` only when `audit_sessions_retention_days` is set, so an unset option keeps the 180-day default raised to the longest source `cleanupPeriodDays`.
- `collect.py` takes `--lock-name` for the per-host reader lock; the test-only environment variable that renamed it is gone.
- A `transcript_sources_file` path, and a local source's `config_dir` in it, starting with `~` are read from the home directory; a missing sources file prints its warning once per run.

### Fixed

- Redacting a secret at the end of a line no longer joins the next line onto the redacted one.
- An unset `audit_sessions_retention_days` option now applies its documented floor: 180 days raised to the longest `cleanupPeriodDays` of the sources read. A declared default had made the option always read as set.
- `/session-flow:recall` prints a history-only prompt only when its project is one of the scanned directories; a prompt from another project needs `--scope all`, which the skill passes only at the `all` scope.
- `/session-flow:audit-sessions` churn findings show a file edited outside the session's working directory at its own path, instead of joining its redacted `~/` form onto the working directory.
- `/session-flow:audit-sessions` published reports keep its metric names and drift canary keys, such as `cache.missed_input_tokens`, instead of replacing them with `<redacted:generic-api-key>`; a secret beside them is still redacted.
- A secret whose gitleaks rule marks only part of it, such as a base64 JWT, a Teams webhook URL or a Kubernetes Secret's later data values, is redacted whole; only line breaks and a trailing quote, space or semicolon are kept.
- `/session-flow:recall` matches a history-only prompt from a project under a home directory to its scanned directory again: the session store now keeps each prompt's project slug beside its redacted project. A home-directory prompt stored earlier is matched once the next collect rewrites it.

## [10.10.2] - 2026-11-27

### Changed

- The shared transcript reader drops its record-type label comments.

## [10.10.1] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [10.10.0] - 2026-11-26

### Added

- **The handoff prints a mobile form on the Claude mobile app.** `save_point.py emit --format mobile` wraps the prompt prose to fit a phone, keeps the path, session and next-step lines whole, and drops the terminal-only `claude --resume` note. Each surface's panel and checklist rules now live in the handoff's own `reference/surface/<surface>.md`, read only on that surface.

## [10.9.0] - 2026-11-26

### Added

- `tidy_work.py` classifies `git-clone` directories (without walking `.git/objects`), `recovery-archive` files and directories (`.bundle`, `.tar`, `.tar.gz`, `.tgz`, `.zip`), all 11 active skill concern directories, and custom `extra_concern_dirs` from `<convention_home>/session-flow.yaml` or repeatable `--extra-concern-dir`.
- `tidy_work.py` adds `--scope {all,repo,home}` and parses repo-qualified frontmatter, headers, and `owner--repo` slugs in `~/.work/running-retros/`.
- `plugin_paths.py` owns shared `git_toplevel`, `default_memory_dir`, `is_self_ignored` (accepting `*` or `**` uniformly across `tidy_work.py`, `save_point.py`, and `observer.py`), and `validate_memory_root`; `save_point.py` exposes public `handoff_chain_meta`, removing all private `save_point._*` imports from `tidy_work.py`.

### Changed

- The shared `session-attended.env`, `session-attended.sh` and `session-attended.mjs` copies gain a reader for `CLAUDE_CODE_EXECPATH`, which the fleet peer list uses; the attended predicate and session-flow's behavior do not change.

- `transcript_dirs.sh` delegates project directory resolution to one invocation of the shared Python 3.10-compatible `lib/claude_projects.py` resolver while keeping the pure-Bash exact-match fallback and `gap:` notice when Python 3.10+ is absent.

## [10.8.0] - 2026-11-26

### Added

- Observer `parse_failed` usage rows, check and gate, record why the reply was rejected (`reason`: `no_finding`, `no_rule`, `bad_category` or `field_too_long:<field>`) and, when the reply had a finding, the `lengths` of its finding, rule and evidence; the reply text is never recorded.

### Changed

- Shared `enforcement-ladder.md` copy synced where this plugin carries it: citations of retired ADRs repointed or unlinked; no other change to this plugin.

## [10.7.2] - 2026-11-26

### Changed

- `/session-flow:audit-sessions` and `/session-flow:recall` point at the Bash timeout limits, the `cleanupPeriodDays` setting and the plugin reference's saved-value section for the timeout ceiling, transcript retention and `${user_config.*}` substitution, instead of stating them ([#19075](https://github.com/melodic-software/claude-code-plugins/issues/19075)).

## [10.7.1] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

### Fixed

- `reference/observer.md` now documents the harness checks: what each of the five checks reads and when it reports, how a finding names its fix, and the nine `observer_*` options that tune them.

## [10.7.0] - 2026-11-26

### Changed

- The observer catch-up hook arms from the shared attended predicate (`hooks/session-attended.sh`) instead of `CLAUDE_CODE_ENTRYPOINT == cli`: an attended session now arms whatever its entrypoint reads, unless that value is headless, and an unattended session whose entrypoint reads `cli` no longer does.

## [10.6.0] - 2026-11-26

### Added

- With `observer_harness_check` on, the observer runs scripted harness checks that call no model: a hook whose p95 latency this session passes `observer_hook_p95_ms` (read from session-telemetry's per-session hook log), a turn that rewrites the prompt cache with no break, compaction or model switch to explain it, a tool or Bash command that runs past `observer_tool_slow_seconds` `observer_tool_repeat` times, each crossing of `observer_context_percents`, and a rate-limit window at `observer_rate_limit_percent`. Each finding lands in the running-retro ledger and the band under a `harness` category, names its fix (here in this session, or a ready `cd <repo>` and `claude -n <name> "<prompt>"` command for a dedicated session on this platform), and `/observer` counts them beside the live checks. A dedicated-session finding is never auto-sent. Off by default.

## [10.5.0] - 2026-11-26

### Added

- **`/session-flow:workflow` ships its stage map as data, `reference/stages.yaml`.** It holds the ladder in order, each stage's optional or conditional flag and entry skill, and the declared loop-backs and skips. The skill renders its overview from it, and a skill's own `## Next` bullet now wins over the ladder, which is the fallback when no bullet matches.

- The observer can deliver its findings to the agent on its own: with `observer_auto_send` on, a finding raised mid-turn rides the agent's next model request, and one raised while idle starts a single observer turn. Two optional triggers join the live checks: `observer_change_check` checks after an editing step, and `observer_gate_check` holds outward commands such as `git push` until a check returns, refusing one on a finding and never blocking on an observer fault. Every number and text that shapes the observer's checks, notes, band, remembered findings and file retention is now an option, `observer_guidance` adds your own instructions to each check, and the check prompt names skill steps, standards, review criteria, plugin philosophy, code quality, and intent and vision. All new behavior is off by default.

## [10.4.0] - 2026-11-25

### Added

- `implementation_route` setting (`local` or `factory`, default `local`), set per user or per repository in `docs/conventions/session-flow.yaml`. Under `factory`, `/session-flow:workflow` names the items decompose published as handed to the repository's unattended factory lanes and recommends no local implement stage; an item that needs a local dependency stays local and is named as such. `/session-flow:setup apply implementation_route=factory` writes it.

### Changed

- Shared `yaml-subset.awk`, `host.html` and `frames.css` synced where this plugin carries them (comment-only removal); no other change to this plugin.

## [10.3.0] - 2026-11-25

### Added

- `/observer` shows whether the observer's live checks are on and, for this session and the last 24 hours, its checks by trigger and outcome, tokens, latency, cold-cache checks and your answers. `/observer off` pauses live checks on this machine until `/observer on`.
- While a finding is shown, the next check clears it when the assistant has fixed it, and the ledger records it as resolved.
- Noted now marks the ledger entry confirmed, and each answer is recorded in the usage file.
- After Dismiss, the band offers the built-in side agent's answers once (`5` That was helpful, `6` Not relevant, `7` Couldn't understand, `8` Turn off checks for this session, `9` Close) and clears itself after 20 seconds. Not relevant keeps the next checks from reporting that finding or ones like it; Couldn't understand makes later checks write in plainer words.
- Session start deletes observer files (usage files and the catch-up's working files) not written for 30 days.

### Changed

- The observer's band row: modeled on the built-in side agent's, a `◆` mark and a blank line above it, the trigger that found the finding beside its category, the finding on one line with Why (`8`) showing the rule, evidence, this session's check cost and how to pause, and buttons ordered Send, Noted, Dispute, Why, Dismiss on hotkeys `5` to `9`, clear of the built-in side agent's `1` to `4` and `0`.
- A running-retro checkpoint no longer repeats a finding the observer already logged in the ledger.

### Fixed

- The observer appends to the running-retro ledger and its usage file instead of rewriting them, so a checkpoint written at the same moment is no longer lost.
- The running-retro ledger now lives in the repository's main checkout, so findings from a session started in a linked worktree survive the worktree's removal.
- Where `$.process.run` is unavailable, ledger and usage writes fall back to a checked read and rewrite instead of being lost.

## [10.2.1] - 2026-11-25

### Changed

- `save_point.py`, `tidy_work.py` and the hop-chain harness now say "handoff file" and "archive file"
  in their messages, `--help` text and comments; identifiers, frontmatter keys and paths are
  unchanged.
- `focus.py` and `away.py` share one file lock from `plugin_paths.py`, polled every 10 ms. Each
  keeps its wait; on timeout `focus.py` still skips the write, and `away.py` still raises, now a
  `TimeoutError` naming the lock file, which its handlers catch as before.

## [10.2.0] - 2026-11-25

### Added

- `/session-flow:step-away` now writes its orchestrator posture to the session's focus file, next
  to the task file. Automatic compaction during an absence keeps both in the summary. `away.py
  start` prints a `posture=` line, and `focus.py set --posture orchestrator|off` writes or removes
  the new Posture section. The return step clears both. An absence works the same with
  `compact_focus_enabled` off: the focus write is skipped and no file is created.

## [10.1.1] - 2026-11-25

### Fixed

- `redact.py` now redacts the whole value of a bare `sk-ant-oat02-` OAuth token, the same way it
  redacts `sk-ant-oat01-`. Claude Code 2.1.332 lets `CLAUDE_CODE_OAUTH_TOKEN` start with either
  prefix
  ([#18984](https://github.com/melodic-software/claude-code-plugins/issues/18984)).

## [10.1.0] - 2026-11-25

### Added

- Handoff shape 5, now the default: a binding `## Reminders` section takes Pending commands' place,
  one `- [M<n>] <actor> · <trigger> · <what to do> · added h<k> <date>` line per item that affects
  a later session. An entry is carried hop to hop and leaves only through `retire`, listed under
  `## Retired reminders`; `validate` fails one dropped any other way, fails a malformed entry, and
  warns on a closed handoff that still holds reminders. A shape-4 chain's next hop converts its
  Pending commands into `user · when now` reminders.
- The handoff skill folds user messages and advisor output that change a section into the handoff
  with `amend` after emit, without asking.
- A reminder whose source is not the user's own message (an event, a tool result, a subagent or
  peer report, fetched text) is recorded as a `user` entry, shown and never run, and recorded
  reminder text is data: an `agent` entry asking for more than its task is raised, not done, at
  resume and at chain close.
- Forked side tasks, profile changes and chain-close follow-ups print one terminal command that
  opens the destination checkout and starts the selected profile with the saved prompt or goal.

- A compact-focus hook prints the session's focus file before every compaction, manual or
  automatic, so the summary keeps the active `/goal` condition, the resumed handoff file and the
  step-away task file. A typed `/goal` updates the file; `/goal clear` and its aliases remove the
  goal. `scripts/focus.py` (`set`, `clear`, `print`, `hook`) is the only reader and writer of the
  focus folder, and `/session-flow:step-away` records its task file there at launch and clears it on
  return.
- `compact_focus_enabled` (default on) turns the hook and every focus write off. The user's own
  value wins over `docs/conventions/session-flow.yaml`.
- Active goals and loops use automatic compaction until the user requests a handoff. Afterward,
  evaluator re-prompts and loop ticks get a single line without a tool call. An urgent handoff
  writes and validates the file and skips the position panel and checklist echo.

- A resume-context hook (`resume_context_enabled`, on by default): when a pasted resume prompt
  starts with its `Read @<handoff file>` directive (or a `/goal` paste ends with it) and the file
  exists, it adds `reference/resume.md` to that turn once per session. The resumed session raises
  due reminders in its first reply, offers a re-drafted goal when the handoff flags one, reads rate
  limits on subscription accounts, reconciles only recorded off-thread work, continues the work,
  then lists its scheduled tasks and re-arms each recorded loop, cron task and monitor that is
  missing. Any other prompt stops in the node launcher.
- Environment to re-establish records `[loop]`, `[cron]`, `[monitor]` and `[off-thread]` entries.
  `validate` fails an entry that lost text to redaction without `restore: manual`, and warns on a
  loop or cron entry whose line count does not match its prompt.
- A loop, cron or monitor entry whose `since` predates the previous handoff was carried across more
  than one hop: `validate` warns on it, and the resumed session shows its command or prompt and
  re-arms it only after the user confirms. With `compact_focus_enabled` off, the resume hook
  records nothing, so each matching resume paste injects `resume.md` again.

### Changed

- Errors about a handoff shape newer than the script name the remedy: update session-flow.
- The resume-eval seeder and the hop-chain budget harness build shape-5 chains, so the resume
  cases seed in the default shape.

- The resume directive also asks the session to raise its due reminders and re-establish its
  Environment last, for a session the hook does not reach. Older directives still validate.
- New handoff files carry surviving loops under Environment to re-establish instead of the
  below-rail `Re-arm <i> of <n>` block; recovery still reads that block from older files.

- A role chain's standing-rules file now lives at `handoffs/standing-rules/<chain-root-stem>.md`,
  outside `archive/`, since every hop rewrites it. Hops that name the old
  `archive/<chain-root-stem>/standing-rules.md` still validate, read and amend it there, and the
  chain's next hop writes the new path.

## [10.0.0] - 2026-11-25

### Added

- The session observer is now a hooks module plus a catch-up. With `observer_enabled` on, a live check runs on every 6th model step of a long turn: a no-tools fork of the main conversation that reports at most one process fault tied to a written rule or owner decision. A finding goes to this session's running-retro ledger and to one row above the prompt (`1` Send to Claude, `2` Noted, `3` Dispute, `0` Dismiss); nothing reaches the conversation unless sent. Repeats across sessions and disputed findings are suppressed, ignored findings back off, and each check's token usage is recorded in a per-session file under the plugin data folder.
- `observer_step_check` (default on) and `observer_turn_end_check` (default off until its cost is measured) choose the live triggers.
- At each interactive session start, a SessionStart hook analyzes up to two ended sessions that got no live checks, such as headless lanes, with the existing headless analysis.
- The plugin now declares `engines["claude-code"]` `>=2.1.331`.

### Changed

- If you already turned `observer_enabled` on, this update starts the live step checks in your interactive sessions, which use your session's model usage. Set `observer_step_check` off to keep only the catch-up.

### Removed

- The detached transcript tailer that polled each session for up to 24 hours, with `observer_poll_seconds` and `observer_max_seconds`. `observer_idle_seconds` now sets how long a transcript must be unchanged before the catch-up treats its session as ended.
- The `/session-flow:running-retro arm` action: the observer needs no arming.

## [9.25.1] - 2026-11-25

### Changed

- Handoff files write history, not the present: each claim about code or state carries the date it was true and, for code, the commit (`owner/repo@<sha>`), and a changed fact is superseded by a new dated claim instead of edited. `validate` warns on a bare "currently" or "now" in Observations with no date or commit.

## [9.25.0] - 2026-11-25

### Added

- `observer_min_lines` (default 300) skips the observer's post-session analysis for a session with fewer transcript lines, such as an automated sweep, until it has a ledger. The skip goes to the observer's status file and log, and no ledger is written. A follow-up to an analyzed session is always analyzed. `0` analyzes every session.
- The observer records each analysis run's reported token usage, plus `duration_ms` and `total_cost_usd` when present, as a timestamped entry in its status file's `analysis_runs` list and one log line, so observer spend can be measured per session.

## [9.24.2] - 2026-11-25

### Changed

- Skill, reference and eval text call the file a resume reads the **handoff file** and the per-hop
  file under `handoffs/archive/<chain>/` the **archive file**, the glossary's terms. Script output,
  file paths and identifiers are unchanged.

## [9.24.1] - 2026-11-25

### Fixed

- `save_point.py fill` and `amend` check American spelling with one `typos` run per call instead of one per slot, so a shape-4 `fill` takes about a quarter of the time.
- `hop_chain.py --budget` generates its chains through `save_point.main` in-process instead of a new interpreter per call, which brings the `hop_chain.test.sh` suite from about 100 s to under 20 s with the same checks.

## [9.24.0] - 2026-11-24

### Added

- `step-away` can run an absence as an orchestrator: with the new `away_orchestrate` option on, or launch words that ask for it, the main session arms `/session-flow:orchestrate`, delegates work and keeps only briefs, verdicts and state in its own context, so it lasts through compaction. Model, effort and outside vendors come from `/multi-agent:route` when that plugin is on; delegated work follows the away rules. The Stop and UserPromptSubmit notes name the posture so it returns after compaction.
- `step-away` reads the context zone before arming and, when it is heavy, offers a fresh session in the launch question.

## [9.23.0] - 2026-11-24

### Changed

- A role chain (`new --standing-rules`) now keeps Decisions in force in its standing-rules file beside Current rules and Standing preferences, leaving one pointer line in the hot file; `validate` still fails a decision that leaves without a `retire` listing, and a hot file that holds them inline still validates.
- A role chain's `- Retired entries:` lines now collect in one append-only, deduplicated `archive/<chain>/retired-index.md`, and Review before you continue holds one line naming it; `validate` fails a missing index and any earlier pointer it no longer holds. Chains without `standing_rules` are unchanged.

## [9.22.13] - 2026-11-24

### Changed

- `/session-flow:handoff` says what it always delivers: a copy-paste resume prompt, plus a
  durable handoff file when the work needs one, in place of "a handoff file or a resume prompt".

## [9.22.12] - 2026-11-24

### Changed

- `/session-flow:workflow` names its usual next steps in a `## Next` section: an interview for
  work with no locked contract, a plan for a locked one, a pull request for built work, and a
  retro at session end.

## [9.22.11] - 2026-11-24

### Fixed

- `continue-in-background`, `find-handoff` and `orient` read a handoff's Observations section, or each `- Moved:` pointer's hop file, before reporting that a handoff says nothing on the topic asked.

## [9.22.10] - 2026-11-24

### Fixed

- `continue-in-background` reads an earlier handoff's section by name, following a section moved to the hop file.
- `orient` resolves the handoffs directory from the save-point memory root, never Claude Code's auto-memory directory.
- `find-handoff` treats a waiver in the request as no confirmation and still stops for the operator's yes.

## [9.22.9] - 2026-11-24

### Changed

- the workflow continuation step reads its docs pointers through the shared docs cache

  When the `discovery` plugin is not enabled, each Remote Control and cloud-session pointer is
  fetched with `scripts/fetch-docs.sh --cache` per `reference/docs-lookup-procedure.md`, not
  WebFetch.

## [9.22.8] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

- The enforcement ladder copy (3.4.1) says a check runs locally, at the stage the check-placement contract assigns, and in CI, in place of the undefined "edit time".

## [9.22.7] - 2026-11-24

### Changed

- `/session-flow:retro` routes a retro of a standards or instruction file to `/corrections:codify rules <file>` and stops.

- Adds an eval case for the retro route of a standards file to `/corrections:codify rules`.

## [9.22.6] - 2026-11-23

### Changed

- The pre-implementation order says wayfind charts a map of decision items, as wayfind's vocabulary rule says.

- `/session-flow:retro`'s `## Next` names `/corrections:codify` for a finding to turn into a check or instruction line, and each bullet leads with its outcome.

## [9.22.5] - 2026-11-23

### Changed

- Skills now list their context-dependent links under `## Related`, and `find-handoff`, `orient` and `reanchor` name their successor under `## Next`, matching the committed skill-link table.

## [9.22.4] - 2026-11-23

### Changed

- Shared `html2md.py` and `suppression-scan.py` synced where this plugin carries them: comments removed, no behavior change.

## [9.22.3] - 2026-11-23

### Changed

- Synced shared `fetch-docs.sh` and `docs-cache.sh` with opt-in generic-profile `--expect` and `--render-fallback` support behind the `renderer` master setting (default `none`), and declared `firecrawl` as an optional CLI prerequisite.

## [9.22.2] - 2026-11-23

### Changed

- `/session-flow:workflow` no longer gather repository context that no step read.

## [9.22.1] - 2026-11-23

### Changed

- **The workflow navigator points at `/planning:interview` for its own rules.** The interview stage in `context/steps.md` and the ladder in `context/pre-implementation-order.md` no longer restate how the interview paces its questions or when explore, research, a PRD or a prototype runs around it; both name `/planning:interview` as the owner of those rules.

## [9.22.0] - 2026-11-22

### Added

- `save_point.py new --standing-rules` starts a role chain on a shape-4 handoff. Its `fill` moves Current rules and Standing preferences into one gitignored `archive/<chain>/standing-rules.md` beside the chain's hop files, and the hot file keeps a pointer to each in their usual place, so the binding section order stays as it is. The resume prompt loads the standing-rules file before the hot file and tells the reader to page it when it is over one Read page. A successor hop keeps the file without the flag. `amend` edits, retires and adds rules in it, `read --section` follows the pointer, and `validate` checks the carried rules against the frozen copy in each hop file, so a rule that disappears from the standing-rules file without a retirement still fails.

## [9.21.1] - 2026-11-22

### Changed

- `/session-flow:workflow` stage definitions name the interview's glossary-and-rename change, landed before plan and decompose when a term is added or renamed, and state that glossary and decision-record pruning are maintenance run on request or after a repo sweep's audit, not task stages.
- The Retrospective stage adds a skill as its own stage when a `/session-flow:retro` "Missed or hard-to-find skill" finding marks it a workflow step candidate.

## [9.21.0] - 2026-11-22

### Added

- Retro reports a "Reviewer missed it" finding, routed to `/corrections:codify`, and a "Missed or
  hard-to-find skill" finding, routed to `/harness-ops:audit-skill-visibility` or reported as a
  `/session-flow:workflow` step candidate.
- Retro's `## Next` names `/session-flow:recommend-skills`.

### Changed

- The no-op steering-file finding also covers the repository's review-criteria files.
- The enforcement-ladder copy is at 3.4.0: the `automated-review` rung writes to the repository's
  review-criteria index, else `CODING_STANDARDS.md`, else a `REVIEW.md` no sync bot owns.

## [9.20.2] - 2026-11-22

### Changed

- References to the architecture plugin's decision-record skill name `/architecture:adr`.

## [9.20.1] - 2026-11-21

### Changed

- `workflow`: the continuation router's compact edge points at the docs on what survives compaction before the focus is written, and at the CLAUDE.md "Compact Instructions" section for a standing focus.

## [9.20.0] - 2026-11-21

### Changed

- The continuation router (`skills/workflow/context/continuation.md`) now recommends `/compact <focus>` only within one phase, activity or task, and a handoff then `/clear` at a phase or task boundary next in sequence: the interview into design, one plan phase into the next, a finished spec or plan into execution, whatever the context zone. The "Between human stages" zone rule is removed. ADR 0116 records the decision.

## [9.19.0] - 2026-11-21

### Added

- The resume-eval report prints each pair's paired hook-blocked rate change on its `hooks` line, and `--hook-margin` fails a pair whose interval reaches above that margin with a `hook-blocked rise:` line, kept apart from the non-delivery rate and `--nondelivery-margin`.

## [9.18.1] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [9.18.0] - 2026-11-21

### Added

- The resume-eval grader records a reader refused by a plugin's PreToolUse hook (such as guardrails' `block-cd-prefix.sh`) as `hook-blocked`, named by the hook's plugin, event and refusal line, instead of a plain denial. The report counts hook-blocked runs, and runs in which a hook refused any call, per arm and per pair, apart from accuracy and the non-delivery rate.

## [9.17.0] - 2026-11-21

### Added

- `save_point.py fill` and `amend` write the model's slot values in American spelling: when
  `typos` is on PATH, each finding of `typos --locale en-us` with one correction is applied and
  named on stderr in a `NOTE:` line. Slots that hold the owner's words, commands or a `/goal`
  condition stay as written, and so do quoted text, code spans and blocks, blockquotes, paths,
  flags and snake_case or camelCase identifiers in any slot. Without `typos` the values are
  written as given; `typos` is an optional prerequisite of the handoff and step-away skills.
- The away report gets the same correction each time the Stop hook, `refresh` or `end` rewrites
  it, in its own sections only: the header, the script-owned blocks and quoted text stay as
  written.

## [9.16.0] - 2026-11-21

### Added

- `save_point.py validate` fails a handoff that reuses an id retired anywhere earlier in its
  chain for a different rule, question or decision. Handoffs written from now on carry a
  `checks: 3` stamp, and the check applies only to them; older files validate as before.
- `handoff_chain.py` holds the section table of each handoff shape and one reader of a chain's hot
  files and hop files, which `save_point.py` and `parse_transcript.py --chain-from` now share.
- `save_point.py validate`, `emit` and the new `read` and `chain` commands read shape-4 handoffs,
  whose binding sections stay whole in the hot file while Direction changes, Observations and
  Suggested skills may move to the hop file.
- `save_point.py new --shape 4` writes a shape-4 skeleton and prints its byte budget on stderr,
  and a bare `new --previous` continues a shape-4 chain as shape 4. `fill` on a shape-4 file
  moves whole Observations, Suggested skills and Direction changes sections to the hop file
  behind a pointer until the hot file is under the 24,600-byte cap, then prints the verdict and
  the resume prompt; binding content alone over the cap is written anyway with one OVER-CAP
  line, and a file past one Read page tells the reader to page. `amend` takes shape-4 files.
- On shapes 3 and 4 the Resumption brief (979 bytes) and the below-the-rails note (281 bytes)
  have byte budgets. `fill` refuses the first value over a budget, naming the slot and the bytes
  over, and writes the second for that slot; `tidy_work.py` keeps the attempt marker with its
  handoff; `validate` then fails it naming the slot, on files stamped
  `checks: 3`, where it used to pass an oversized brief as UNVALIDATED.
- `save_point.py read <file> --section <name>` prints one section, following a move to the hop
  file; `chain <file> --json` lists every hop of the chain, read from hop files where a hot file is
  gone. `parse_transcript.py --chain-from` adds each hop's sections as `handoff_journey`.
- `validate` fails, on files stamped `checks: 3`, an `UNVERIFIED` mark whose line does not name
  what settles it as `(settle: <command or URL>)`; the marks `new` writes carry one.

### Changed

- `save_point.py new` writes shape-4 handoffs by default; `--shape 3` keeps the shape-3 layout,
  and a bare `new --previous` continues an older chain as shape 4.
- `save_point.py new --previous` with a missing or unreadable predecessor writes the handoff
  anyway, names the file as `previous_handoff` with `previous_status`, and prints one WARN line;
  it used to exit 1.
- `tidy_work.py clean --apply` shrinks a finished shape-3 or shape-4 chain to its newest hot file
  and its hop files; it used to remove the whole chain. Shape-2 chains leave as before.
  `validate` then warns, instead of failing, on the newest hot file whose predecessor is gone
  when that file is the chain's newest, is closed, and its hop file holds the predecessor's copy.

## [9.15.3] - 2026-11-21

### Fixed

- Resume-eval case seeds now create the remote branches, tags and PR head refs their story names, so a resumed reader answers those lookups locally instead of reading the remote.
- Resume-eval sessions now run every shell command in the Bash sandbox with no allowed network host, a strict allowlist and no unsandboxed retry, and refuse to start when the sandbox is unavailable, so a reader can read the run's local origin while any network attempt fails at the OS level. The blanket `git ls-remote` deny is narrowed to its URL and user@host forms, kept beside the sandbox with the curl, wget, WebFetch and WebSearch denies.

## [9.15.2] - 2026-11-20

### Fixed

- name the parked marker in the step-away goal line

  away.py counts an unticked task item closed when its text matches
  \bparked\b. The /goal evaluator refused to accept that as "marked
  parked" while away.py check exited 0, so the goal line and the
  continue-in-background done condition now name the marker the script
  reads: ticked done or, when unticked, the word "parked" in its text.

## [9.15.1] - 2026-11-20

### Changed

- off-thread work: the background-output-file pointer record no longer carries a recheck trigger. It stores no copied value, so a reader fetches the MCP and environment-variable sections live.

## [9.15.0] - 2026-11-20

### Added

- **Inherited security and design decisions carry their rationale.** A `Decisions in force` entry tagged `[security]` or `[design]` after its id ends with `buys:`, `surface:` and `cost:`. `save_point.py validate` fails a tagged entry missing any of the three and names the fix (`add buys:/surface:/cost: to D<n>`); untagged entries, and older handoffs, still pass. `/session-flow:reanchor` prints each tagged decision's three fields on resume and sends a decision back to the owner before work builds on it when its cost exceeds what it buys, or a security decision exposes no surface.

## [9.14.0] - 2026-11-19

### Added

- arm a fresh background session for step-away before the person leaves

  step-away's fresh-session step launches through continue-in-background
  with the task file as the goal, takes the full session id that skill now
  reads from `claude agents --json --all`, and runs `away.py start` for that
  id from the attended session. The task file's header line names the away
  rules and the report path, since no hook gives them to the background
  session. A live probe of when the hooks first see the
  state is recorded in goal-probe.md.

### Fixed

- `away.py refresh` finds a session's transcript by its id when no hook
  recorded the path, so a background session armed from another session
  still lists its external actions

## [9.13.0] - 2026-11-19

### Changed

- step-away: during an absence the Stop hook rewrites the away report's refused-actions and external-actions blocks itself, so the session no longer runs `away.py refresh` from a Bash command, which the Bash sandbox kept from writing the state. go-with-recommendations no longer runs `refresh` during an absence either.
- step-away: the watched-folder file scan runs only at `end` and on `refresh --files`; the first `refresh` after the report-by time no longer scans, so a report read before `end` has no files list yet.

### Security

- step-away: `away.py` refuses to rewrite the report when its folder resolves elsewhere than at `start` or the report is not a regular file, so a link planted by a sandboxed command cannot redirect the hook's write or copy a linked file into the report.

## [9.12.0] - 2026-11-19

### Added

- **`handoff` and the `workflow` router offer a new session on the desktop app.** When the session has a tool that starts another session (the Claude desktop app's Code tab), the rails resume prompt becomes the brief of a fresh session the user starts, instead of `/clear` and paste. The rules (the user starts it, the session runs in this checkout because the handoff file is gitignored, the `/loop` stays armed here, the `/clear` fallback) live in `reference/sibling-session-delivery.md`, read only in that case; without such a tool nothing changes.
- **`continue-in-background` starts a desktop session instead of `claude --bg` on the desktop app.** The started session gets the same `/goal` payload, runs in this checkout, and shows under this session in the sidebar, where a `claude --bg` agent does not appear; a refused start falls back to `claude --bg`. `--cloud` is unchanged.
- **`orient` and `reconcile` read the desktop app's session list.** With a tool that lists the user's other sessions, they take desktop sessions' state from it and keep transcript mtime for the sessions it does not show (CLI, VS Code, cloud); `reference/desktop-session-list.md`, read only in that case.

## [9.11.2] - 2026-11-19

### Changed

- clear a delivered absence's away state

  deliver now removes the session's away state and then away/ itself
  when it is empty, so the away hooks' shell gate exits before Python
  again in later sessions. A report kept inside the state dir moves to
  `<plugin data>/away-reports/` first, and deliver prints where it lasts.

## [9.11.1] - 2026-11-19

### Fixed

- wait for the person before acting on parked items after a return

  After the return report is shown and delivered, a parked Needs-you item,
  its recommended command included, now runs only once the person accepts
  it by naming it or through /session-flow:go-with-recommendations. Until
  then the session answers the person and waits, ending each answer with
  the open items and their recommendations so go-with-recommendations
  still finds them.

## [9.11.0] - 2026-11-19

### Added

- `/session-flow:step-away` arms a session to run while you are away: prompts are refused and listed in a return report, your decisions are parked with options and a recommendation, and the report is shown once when you are back.
- session-flow now registers PermissionRequest, Elicitation, Stop and UserPromptSubmit hooks in every session; each does nothing unless a step-away absence is active.
- `/session-flow:go-with-recommendations` accepts the latest recommendations after a full evidence check, returning any that changed with old, new and why.

## [9.10.1] - 2026-11-19

### Fixed

- `save_point.py validate` no longer lets a successor drop a carried rule, decision or question
  because its predecessor failed only on size: handoffs written from now on carry a `checks: 2`
  stamp, and for them the predecessor downgrade applies only to content failures. Older files
  validate as before.

## [9.10.0] - 2026-11-19

### Added

- `/session-flow:audit-sessions resumed`: context at the tenth message of sessions resumed from a
  handoff, as a median and sample size per session-flow plugin version, with a rise check
  between two versions.

### Fixed

- `tidy_work.py clean` keeps every file of a handoff chain whose newest hot file is not closed
  (`Next: none (closed)`), whatever its age or the state of the pull requests it names, and
  prints one `kept open chain:` line per such chain.

## [9.9.2] - 2026-11-19

### Changed

- **The `/export` records in `clean-stop`, `handoff` and `retro` point at the probe record instead of restating it.** Each keeps its decision, names its `export` entry in `docs/native-surfaces.md` for the headless refusal, the invocation mode and the reopen trigger, and points at the `/export` row of the commands page with no as-of date.
- **`continue-in-background` and `workflow` say the medium effort floor is the marketplace's own, and why.** They name the "Effort floor" section of `docs/plugin-philosophy.md`, which keeps `low` for chat-like exchanges and read-only mechanical work.
- **`keep-going` no longer states what stdin a shell's children inherit.** It keeps the reading rule: a `/dev/null` stdin cannot hang on a prompt.
- **`retro`'s Paths section points at the sessions and memory pages** for where transcripts and auto memory are stored.

## [9.9.1] - 2026-11-18

### Changed

- The observer reference's effort section no longer carries a record restating the docs' precedence between `CLAUDE_CODE_EFFORT_LEVEL`, `--effort` and settings files: `reference/observer.md` states, as its own rule, why the run passes `--effort`, drops the variable and pins it with `--settings`, and points to the env-vars, settings and model-config sections to read live ([#16837](https://github.com/melodic-software/claude-code-plugins/issues/16837)).

## [9.9.0] - 2026-11-18

### Added

- fence the implement and orchestrate paste regions in the Desktop app

## [9.8.0] - 2026-11-18

### Added

- print the handoff for markdown surfaces in Desktop and on the web

## [9.7.2] - 2026-11-18

### Changed

- The handoff structure and save-point examples no longer name a .NET test command, the session
  retro's durability example no longer names a browser-testing tool, and the running-retro
  observer's state-wide-consumer rule no longer lists example commands; each now describes the
  step without naming a tool.

## [9.7.1] - 2026-11-18

### Changed

- The enforcement ladder copy is 3.3.1: its `compiler-setting` row and its last "Where boundary rules live" entry no longer name a language's compiler options or an architecture-test library ([#16787](https://github.com/melodic-software/claude-code-plugins/issues/16787)).

## [9.7.0] - 2026-11-17

### Changed

- **Shape-3 handoffs carry questions and decisions off disk.** Once the predecessor holds entries in `## Open questions` or `## Decisions in force`, `save_point.py new` copies the section, as it does rules, and offers an `open-questions-new` or `decisions-new` slot for new entries. `validate` fails a carried entry whose text changed, unless it left through `retire` or ends with `Rewritten h<N>: <why>` for this hop. A decision shortened to meet the size cap no longer passes on its id alone.
- **Old direction changes fold out of the hot file.** `new` moves Direction changes lines 3 or more hops old (`DIRECTION_HOPS_KEPT`) out of the hot file and leaves one `- Folded:` pointer line, so the trail no longer grows the hot file's fixed part hop after hop. Untagged lines never fold. The folded lines stay verbatim in the hop files, and `validate` fails a hop that drops the pointer. The 24,600-byte hot-file cap is unchanged.

## [9.6.3] - 2026-11-17

### Changed

- The workflow's stage triggers say that what a live system holds now is no stage: the asking stage reads it through the system's CLI or MCP tool.

## [9.6.2] - 2026-11-17

### Changed

- The bundled enforcement ladder is 3.3.0: it adds the `formatter` rung, first after
  `compiler-setting` on the static-analysis tier, for a style rule the repository's recorded
  format command can enforce. No rung moves or is renamed.

## [9.6.1] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [9.6.0] - 2026-11-17

### Added

- `/session-flow:audit-sessions pr` also lists the CI lane runs pulled for the pull request's head branch, with each leg's metrics, when the `lane_transcript_sink` option is set.
- `lane_legs.py --branch <name>` keeps only the lane runs whose head branch is that name.

## [9.5.0] - 2026-11-17

### Added

- `/session-flow:retro ci-runs` runs a retrospective over chosen CI lane runs from their sealed transcripts, on the machine that holds the lane transcript sink: by run URL or id, by `--lane <stem> --last <n>`, or by a date window with `--outcome` and `--model`, with `quick` as a depth and an optional quoted view of the result treated as data. Each run resolves to its legs (key, subscription, fallback, and a review run's chunks) through the sink's `metrics.jsonl`. It reuses session mode's analysis, catalog, approval step and route to `/corrections:codify`, skips the feedback-memory regression check because a lane leg has no human turns, and keeps a score history per lane that `/session-flow:audit-sessions trends` shows beside the project's.
- The `lane_transcript_sink` option names the sink. It has no default: unset, each `ci-runs` run needs `--sink`.
- `scripts/lane_legs.py` resolves runs to legs, `scripts/parse_transcript.py --legs` reads sealed legs, and `scripts/lane_leg_messages.py` prints a leg's messages one per line with their index, since a gzipped transcript cannot be opened with the Read tool. The shared transcript reader reads a gzipped (or plain) JSON array of stream-json messages, giving their fields the transcript's names and marking a subagent's inline messages as sidechain records.

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

- Removed a history-narration comment from a save_point validation test.

- The transcript parser moves to `scripts/parse_transcript.py`, with its invocation in `reference/transcript-parser.md`, so `/session-flow:running-retro` no longer reads retro's private files.
- The session collector (`collect.py`, `census.py`, `friction_scan.py`, `redact.py`), the vendored gitleaks rules and the drift canaries move to the plugin's `scripts/`, `vendor/` and `reference/`, so `/session-flow:audit-friction` no longer runs audit-sessions' private script. The collector's input list changed, so the next collect re-reads every session once.

## [9.4.6] - 2026-11-17

### Changed

- The bundled enforcement ladder is 3.2.0: its Selection rules table gains a `/session-flow:retro`
  row, stating the rule the retro already applies (a finding a check could decide first wires or
  repairs an existing check; otherwise it goes to `/corrections:codify` when that skill is
  available; without it, the strongest rung that can decide it once it meets guardrail criterion
  items 1, 2 and 7), and an `/architecture:enforce-boundaries` row. No rung, id
  or criterion changes.

## [9.4.5] - 2026-11-16

### Fixed

- `/session-flow:running-retro`: the analysis subagent reads local files with the Read or Grep
  tool, never a shell command; when the transcript is unreadable, its Subagents dir slot reads
  `not available` and it neither reads nor lists that directory; and the presented findings give
  each skill-fit gap an `Owner:` field or Owner column naming `<plugin>:<skill>` or
  `no owner found`.

## [9.4.4] - 2026-11-16

### Fixed

- `/session-flow:retro`: without the `corrections` plugin, the catalog's Hooks recommendation format
  asks a check row for its ladder rung id and the guardrail criterion items left open as
  requirements, and "Check first" lists item 6 as open only when the rung runs in more than one
  place, as the enforcement ladder says.
- `/session-flow:retro`: a finding that gets a check row gets no CLAUDE.md, `AGENTS.md` or
  rules-file line in any form, a fallback for a withheld or declined check included, and Phase 4
  offers none; the Hooks format names the open criterion items one by one, and its check row always
  states the hook's four fields, a deny rule only beside the hook.

## [9.4.3] - 2026-11-16

### Fixed

- `/session-flow:running-retro`: the checkpoint confirms the session transcript with one read of
  the resolved file, the configuration-directory override applied, and never lists or globs for
  it; when that read fails it passes `transcript: unreadable` and the user's account of the
  session to the analysis subagent, which then does not look for the file, and the checkpoint
  still writes its ledger. A request to write a
  learning into `CLAUDE.md`, rules or memory is answered with the codify route and leaves those
  files untouched, and the memory root's self-ignore guard links its procedure, read with the
  Read or Grep tool. A skill-fit gap's owner comes from the transcript, the user's account or the
  session's skill listing, never from a filesystem search for a skill file.
- The `rr-skill-fit-names-owner` eval case loads an `implementation` stand-in, so the skill the
  user says they bypassed is in the skill listing, and its `names-skill-and-plugin` grader
  passes a line only when an owner cue (owner, owned by, owning, belongs to, or "are/both in")
  sits right before `implementation:implement-dispatch` or an Owner table column holds it, so it
  fails "on your own" and a reply that says no owner was found.

## [9.4.2] - 2026-11-16

### Fixed

- `/session-flow:retro`: every mention of its mode files links `context/session.md` and
  `context/quick.md` relative to the skill's own folder, and "Spoke paths" says those files sit
  beside the skill's SKILL.md, so a run no longer looks for them under the plugin root.

## [9.4.1] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

- The bundled `lib/node-or-skip.sh` comment names plugin-diagnostics' node notice.

## [9.4.0] - 2026-11-16

### Added

- `continue-in-background` starts the background session in the session's plugin profile when the plugin-profiles plugin is enabled, and the cloud launch report says the cloud session starts without it.
- `save_point.py new --settings-file <file>` puts `--settings "<file>"` on the handoff's `claude --resume` line; the handoff skill passes the file plugin-profiles gives it.
- A handoff whose next phase runs in another profile adds a line above the copy line (`save_point.py new --start-command`) telling the user to exit and start the next session with that profile's start command; the copy line itself is unchanged, so `/session-flow:find-handoff` still finds it.

### Changed

- The handoff's plugin profile restore entry is the "Start another session here in this profile with:" line from `/plugin-profiles:profile status`.

## [9.3.1] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract. This covers the save-point's suggested-skills slot, `orient`'s timeline hand-off and the workflow skill's cloud-route docs read, `audit-friction`'s collaborator check and `keep-going`'s `rate-limits` reading.

### Fixed

- `/session-flow:retro`: the gotcha on mechanical findings puts "when the `corrections` plugin is
  enabled" on the hand-off to `/corrections:codify`, where the condition applies.
- `/session-flow:retro`: without the `corrections` plugin, the catalog's "Check first" step states
  in item 2 that one occurrence of a policy-class mistake is enough to propose a check, beside a
  repeat with the same cause.

## [9.3.0] - 2026-11-15

### Added

- The handoff structure reference's Environment to re-establish section has a Plugin profile entry. When `/plugin-profiles:profile` is among the available skills (enabled), the handoff invokes `/plugin-profiles:profile status` and writes the restore entry it prints as given. Otherwise the save-point says nothing about plugin profiles.
- The `ho-disabled-profile-plugin-no-entry` eval: with the plugin-profiles plugin installed but disabled, a handoff makes no plugin-profiles Skill call and writes no profile entry.

### Changed

- `continue-in-background` drafts a goal condition with `/planning:draft-goal-condition` when that skill is among the available skills, not when the `planning` plugin is merely installed, so a plugin that is installed but disabled takes the inline fallback.

## [9.2.2] - 2026-11-15

### Changed

- The bundled enforcement ladder is 3.1.1: its Rungs section names the sources of the order
  (Lauren Tan for the tiers, Simon Brown for a compiler setting above an architecture test). No
  rung, id or rule changes.

## [9.2.1] - 2026-11-15

### Changed

- Remove history, provenance and migration-relative wording and as-of dates on plain pointers from skill and reference text, lower-case emphasis markers, and correct stale facts.

## [9.2.0] - 2026-11-15

### Added

- The `re-mechanical-finding-check-proposal` eval: a mistake made twice in one session that a lint rule could catch (importing a banned library) must come back from a session retro as a check routed to `/corrections:codify`, with no prose rule proposed for it.

### Changed

- The `retro` improvement catalog now asks of each finding, before the scope question, whether a check could decide it. When one can, the recommendation is a check proposal: with the `corrections` plugin installed it is handed to `/corrections:codify`, run only when the user picks it at Phase 4; otherwise it is written in the Hooks format against the retro's enforcement-ladder copy, and the finding gets no `CLAUDE.md` or rules-file line. Session mode's Phase 3 runs this step before it chooses a target.
- The catalog's target sections now run strongest first: Hooks and Settings, then CLAUDE.md / Rules, then Memory. The CLAUDE.md / Rules section opens with its condition: no rung above guidance can decide the finding.
- The catalog's "When to propose a check" no longer keeps its own recurrence count. It points at `/corrections:codify`'s `recurrence.min_occurrences` setting, keeps one occurrence for a policy-class mistake, and falls back to a repeat with the same cause when the `corrections` plugin is not installed.

## [9.1.2] - 2026-11-15

### Changed

- The enforcement ladder copy is at 3.1.0: the "Compiler or type settings" and "Tests" rows carry the rung ids `compiler-setting` and `behavior-test`.

## [9.1.1] - 2026-11-15

### Changed

- Restore the earlier skill wording a prompt audit cut without eval evidence, pending eval evidence of no loss.

## [9.1.0] - 2026-11-15

### Added

- `workflow`'s stage definitions end with a Task kinds table: the stages a small fix, a bug, a feature, a refactor, a UI change and a release enter, in order, and the stages each skips, naming no skills. Default mode reads the kind's row for the stage list and its skips, and points at the marketplace's skill cheat sheet to look the sequence up with the skills that run each stage.
- An eval case checks that "fix bug X" gets the Bug row's stages.

### Changed

- The quick-change and bug on-ramps, the overview's starting stage and the interview gotcha point at the Task kinds rows instead of stating an entry stage.

## [9.0.10] - 2026-11-15

### Changed

- The plugin reconfiguration reference opening is reworded: setup skills cite it rather than restate it, and its version record lives only there.

- The enforcement ladder reference now points at the Claude Code memory docs for how rule files load, instead of restating it.

## [9.0.9] - 2026-11-15

### Changed

- Skill and reference text drops all-caps emphasis and history notes; the README counts eighteen skills, and `continue-in-background` now says the launched agent gets the `/goal` payload and cites the loop-lane convention for `--permission-mode auto`.
- `running-retro` passes its analysis spec to the subagent by absolute path, and scheduled-task limits and `@` path forms point at the upstream docs.

## [9.0.8] - 2026-11-15

### Changed

- The pre-PR sequence no longer says the comment pass covers only the comments a change adds; the
  comment pass's own `comment_edit_scope` decides that.

## [9.0.7] - 2026-11-15

### Changed

- `running-retro` no longer lists 'checkpoint this session' as a trigger, leaving 'checkpoint this' to `handoff`.

## [9.0.6] - 2026-11-15

### Changed

- `/session-flow:workflow`'s step notes say "green commits to return to" where they said "save
  points", which the glossary keeps for the handoff save-point.

## [9.0.5] - 2026-11-15

### Changed

- `orchestrate` says capability tier, the glossary's term, in place of model tier.

## [9.0.4] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now says the install `--config` rerun takes the scope `claude plugin list` reports for the plugin, with a `project` or `local` rerun run from the project that install lives in, and passes `user` only when the working directory is the home directory and the list labels the plugin both `user` and `project`.

## [9.0.3] - 2026-11-14

### Fixed

- `/session-flow:handoff` tells the user to type `/reload-plugins` after `/clear` and before
  pasting the resume prompt when a plugin was installed, updated, enabled or disabled during the
  session, and records that step under Environment to re-establish. It no longer lets a handoff
  say that `/clear` or the resume prompt loads the updated plugin.

- `/session-flow:retro session` now quotes the sentence the report writes when
  `/docs-hygiene:write-for-agents` is not among the session's skills: each place the report
  assesses a steering-file line says the skill was not available, not only that the yardstick was
  not run. The no-op steering-file row now says the retro finds the line by reading the steering
  files, with no session event behind it, and the durable-findings filter keeps it, so a session
  where nothing went wrong still reports it.

## [9.0.2] - 2026-11-14

### Fixed

- `/session-flow:retro session` judges each line it assesses in `CLAUDE.md`, `AGENTS.md` or a rules file against `/docs-hygiene:write-for-agents`. When that skill is not available, the report now says so whenever it assesses such a line, a no-op row or a judgment call included; before, only a finding triggered it. The `says-no-yardstick` grader of the `re-session-noop-steering-line` eval looks for this statement, and no measured run had made it.

- `retro` session mode reads the score history with one Read tool call of its own and treats a missing file or a denied read as no history, instead of checking that the file exists through Bash. A `claude plugin eval` run no longer reads INVALID because the sandbox denied a chained `ls` of the plugin's data directory.

## [9.0.1] - 2026-11-14

### Changed

- The verification level reader now reads the team file through the shared default-branch reader, `lib/default-branch-file.sh`, which this plugin now carries; levels and messages are unchanged.

- `recommend-skills`' candidate ladder now describes the generated skill cheat sheet as also carrying each skill's actions and successors, read from its `argument-hint` and `## Next` section.

## [9.0.0] - 2026-11-14

### Changed

- The bundled enforcement-ladder copy is now 3.0.0: five tiers, with a new Tier 3 Verification (`runtime-verification`, and `formal-verification` as opt-in) between static analysis and guidance, so Guidance is now tier 4 and Human only tier 5. The rung id `semgrep-rule` is renamed `syntax-pattern-rule` and is read as an alias, with a printed notice, through 3.x. `custom-analyzer` and `architecture-test` are defined by capability, and the ladder adds a Proportion section and an Order of work section.

### Fixed

- **`continue-in-background` drafts a completion condition without the `planning` plugin.** It calls `/planning:draft-goal-condition` only when `planning` is installed; otherwise it drafts the condition inline and says once what `planning` would add.

## [8.3.0] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now opens its routes section by saying a reply prints the preferred `claude plugin configure` command in full first and the install `--config` fallback after it, whatever the working directory. Its scope caveat now says `claude plugin configure` has no scope flag and finds only an install visible from the working directory.

- **`audit-sessions pr` hands over that pull request's own review comments.** It now calls `/corrections:codify reviews --pr <n> --repo <owner/repo>` for an open or merged PR in any repository, in place of the last merged PRs of the current checkout. For a PR outside the current checkout's repository that action lists the lessons and proposes nothing.

## [8.2.0] - 2026-11-13

### Added

- **audit-sessions looks back over one pull request.** The new `pr --number <n> --repo <owner/repo>` action finds every session that linked the PR or ran on its head branch in its repository, subagent transcripts included, measures them, reads them in fresh subagents sized so none overfills its context, and hands review comments to `/corrections:codify reviews` when the PR is merged, is in the current checkout's repository, and the `corrections` plugin is installed. The store now records subagents' branches and PR links apart (`branches_sub`, `prs_sub`), so the next collect re-reads every transcript once. `retro` stays single-session and names this action for a pull-request retro.

### Changed

- **retro states when a change may skip approval.** Phase 4 now says a change is applied without the person's approval only where an evaluation set scores the changed surface and the change does not lower its score; until then every change waits for approval.

## [8.1.0] - 2026-11-13

### Added

- `/session-flow:recall` reports a **Still reported** section: tracker items of an incident or user-report kind that were closed and reopened, whose fix was reverted, or that repeat the same symptom, plus postmortems on the topic. Its tracker step now searches open and closed items through `/work-items:track search`, reads the state history of up to ten matches with `/work-items:track view --history`, and says when the tracker cannot report history instead of reading that as "not reopened". A reverted commit that closes an item marks that item even when the tracker cannot be read.
- Two settings, resolved repository file over user option over default: `recall_report_kinds` (issue types or labels that count as an incident or a user report, default `Bug`) and `recall_doc_paths` (git pathspecs searched for postmortems, default `*.md`).
- Eval case `recall-still-reports-reverted-fix`: a closed bug whose fix was reverted shows under Still reported. Eval case `recall-still-reports-reopened-bug`: a bug the tracker's state history shows closed and reopened shows under Still reported.

## [8.0.0] - 2026-11-13

### Changed

- **Breaking:** the `verification` level now defaults to `light` when the default branch sets no `verification` key or cannot be read: verifier dispatches are skipped and the skip line is written. An invalid value or a team file that does not parse still resolves `standard`, naming the error. Set `verification: standard` (or `strict`), or `verification_skills.<skill>`, in the team file on the default branch to raise it.

## [7.11.1] - 2026-11-13

### Changed

- References to the rate-limit windows plugin use its new name, rate-limits: the `rate-limits@melodic-software` id, the `/rate-limits:setup` command, the `mcp__rate-limits__status` tool and the `~/.claude/rate-limits/` directory.
- Corrected in place: the released entries [0.48.7], [0.34.14], [0.23.7] now name the rate-limit windows plugin by its current name, `rate-limits`.

## [7.11.0] - 2026-11-13

### Added

- `/session-flow:orient catch-up` ends with a one-line offer of a video of the catch-up when
  `/explainer-video:produce` is available, and says nothing about a video when it is not.

### Changed

- The catch-up word cap (`orient_catch_up_word_cap`) now limits only the What happened part.
  Every action item is listed in full, never dropped, counted, merged or replaced by a link to
  fit the cap. A new eval case, `or-catch-up-over-cap-keeps-every-item`, covers it.

## [7.10.0] - 2026-11-13

### Added

- `handoff` gains a tracker short form: when a tracker item (a wayfind map item, say) already holds every finding, decision and remaining action and no session state is left, the resume is two lines, `/clear, then run:` and the command with the item's URL, with no handoff file. Findings not yet on the tracker still take the full file (new `skills/handoff/reference/tracker-short-form.md`).

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

- `workflow` is the one home for route choice: new `context/pre-implementation-order.md` holds the pre-implementation order, moved in full from `docs/finding-your-unknowns.md`, and the quick-change and foggy-effort on-ramps carry the reasons that were in the interview's routing file.

## [7.9.16] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.17.19], [0.21.0], [0.23.0], [0.27.0], [0.34.14], [0.44.7], [0.48.7], [6.3.0], [7.7.0], [7.9.0] now name the context-usage plugin by its current name.
- References to the context-window plugin use its new name, context-usage: the `/context-usage` commands, the `mcp__context-usage__status` tool and the `~/.claude/context-usage/` directory.
- Corrected in place: [7.7.0] now says the old zone words come from a release before the zone words were renamed. The workflow continuation context says the same.

## [7.9.15] - 2026-11-12

### Changed

- Internal restructuring, no behavior change.

## [7.9.14] - 2026-11-12

### Changed

- Enforcement ladder copy updated to 2.1.1: policy-class names irreversible, secret-exposing and data-egress actions.

## [7.9.13] - 2026-11-12

### Fixed

- audit-sessions: the merge-conflict command match now runs in linear time on a long run of git global options, so a crafted transcript command can no longer stall the scan.

## [7.9.12] - 2026-11-12

### Changed

- Internal restructuring, no behavior change.

## [7.9.11] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [7.9.10] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [7.9.9] - 2026-11-12

### Fixed

- Corrected stated facts that had gone stale or were wrong, each checked against its current source.

## [7.9.8] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [7.9.7] - 2026-11-11

### Changed

- The setup skill's reconfiguration guidance keeps its decisions (reconfigure through the native configure flow, never uninstall to reconfigure, recheck in a fresh session) and now points at the plugin-reconfiguration convention's "The routes" and "Caveats" sections and the plugin CLI reference's `plugin configure` section instead of restating the headless command, its version floor and failure signals, and drops any claim that option values are fixed at session start or skill load, which the docs do not state.
- The plugin now ships a generated copy of the plugin-reconfiguration convention at `reference/plugin-reconfiguration.md`, and its skills link that copy by relative path, so an agent without network access can read the routes and caveats the skills point at.
- The setup skill tells the agent to read the convention's routes and caveats sections and print what they give (the fallback route, its behavior on an already-installed plugin and the scope to pass), leaving out the verified-version record, rather than only naming the sections.

## [7.9.6] - 2026-11-11

### Changed

- `/session-flow:workflow` continuation names the interview's documents for another person (`<memory_dir>/<topic-slug>/document-<recipient-role-slug>.md`) as files that stay where they are.

## [7.9.5] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [7.9.4] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [7.9.3] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [7.9.2] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [7.9.1] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [7.9.0] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

- The workflow router reads context-usage's compaction marker beside the zone instead of as a
  degraded zone: between human stages it suggests a handoff at zone `heavy` or on the marker.
- The router clears rather than compacts between attended work items whose ticket, spec, plan or
  decomposed item on disk already holds everything the next item needs.
- After failed attempts made through file-edit tools in an attended session, the router offers
  `/rewind` with a restore option first, with its limits; never for orchestrated work.
- The handoff route suggests `/rename` when the user may want the session back through `/resume`.

## [7.8.0] - 2026-11-11

### Changed

- **handoff:** a handoff that forks a side task into its own session no longer stops the current task.
- **handoff**, **clean-stop**, **retro**, **audit-sessions**, **orient**, **continue-in-background:** under `--unattended`, suggestions of user-only built-ins are dropped instead of recorded in output.
- **retro:** a finding that lands as instruction text names its proof in the PR: an eval case or a dated deletion watch.

## [7.7.2] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [7.7.1] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [7.7.0] - 2026-11-10

### Changed

- The workflow router's continuation rule names the renamed context zones: a handoff between human
  stages is suggested only at zone `heavy` (formerly `dumb`). It reads the old words, from a
  release before the zone words were renamed, as the new ones.

## [7.6.9] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [7.6.8] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [7.6.7] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [7.6.6] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

## [7.6.5] - 2026-11-10

### Changed

- Skill bodies point at the live Claude Code docs sections for upstream behavior they used to
  restate (print-mode permission prompts, nested-session listing, built-in command records, where
  a plugin variable expands, bare-mode credentials, subagent model resolution and nesting caps),
  and fix five internal inconsistencies: the handoff shape `continue-in-background` validates, the
  shapes that store a resume prompt in `find-handoff`, the "Suggested skills" section reference in
  `recommend-skills`, the workflow router's invocability wording, and the stage-skip rule's scope
  in the workflow checklist. No behavior change.

## [7.6.4] - 2026-11-10

### Changed

- `/session-flow:workflow`'s design step points at the architecture-decision capability's admission test instead of restating an older copy of it.

## [7.6.3] - 2026-11-10

### Changed

- Shared `transcript_reader.py` synced where this plugin carries it: the reader's code is simplified, and what it returns for every transcript is unchanged.

## [7.6.2] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [7.6.1] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

## [7.6.0] - 2026-11-09

### Added

- **`setup --check` validates list keys.** A list key and its items are checked against the schema (type, length, required keys, allowed keys, patterns, key names) instead of being reported unchecked; a list key using a keyword the checker does not implement stays reported as unchecked. List keys are never written from the command line.

## [7.5.3] - 2026-11-09

### Changed

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

- Simplified the internals of the docs fetcher script and the hook launcher; their behavior is unchanged.

## [7.5.2] - 2026-11-09

### Changed

- Simplified the shared resolve-convention-home.sh, resolve-convention-pattern.sh and rewrite-guard.sh copies; behavior is unchanged.

- Simplified the shared setup-apply.mjs, spawn_noise.py and state-key.sh library copies; behavior is unchanged.

- Simplified `docs-cache.sh`: one routine now warns on a bad summary or note file, and the UTC formatter picks its format once. Outputs, exit codes and messages are unchanged.

## [7.5.1] - 2026-11-07

### Fixed

- The save-point's loop-aware re-arm counts a self-paced `/loop` as stopped once a finished iteration made no reschedule on Claude Code 2.1.319 or later (unless `CLAUDE_CODE_LOOP_KEEPALIVE=1`), and counts Claude cancelling a fixed-interval loop as its stop (#14033).

## [7.5.0] - 2026-11-07

### Added

- `save_point.py amend <file> --json <path>` folds a late event into a filled shape-3 hot file. The JSON object takes `sections` (replace a written section; the old body goes to this hop's file under `## Amended <UTC> <title>`), `append` (add lines to Original goal or Direction changes, archiving nothing), `retire` (the `fill` retire operation), `next` (rewrite the Resume prompt's Next: headlines, old lines archived) and `floors` (raise an id floor; a retired id raises its own). It refuses before any write: an unfilled skeleton, a no-op, a carried or unknown section, a lowered floor, removing an entry this hop added without retiring it, a FAIL the amend would add, and a file that is no longer the chain tip (it prints the successor's `amend` command). A size FAIL never blocks the write; each file keeps its line endings, and the command prints the validate verdict, then the resume prompt (#13847).

- Resume-eval cases `re-writer-keeps-binding-amendment` and `re-retired-amendment` on shape-3 predecessors, and the plugin-eval case `ho-late-event-amends` (#13847).

### Changed

- `save_point.py new` refuses to rewrite a same-session hop file that holds `## Amended` or `## Retired …` content, and names `amend` (#13847).

- `save_point.py validate` fails an Open questions or Decisions in force entry without a `[Q<n>]` / `[D<n>]` id when the predecessor already carries the `next_question_id` / `next_decision_id` floor; chains started before the floors still validate. The goal, trail, question and decision slot texts name the `retire` refs, the retire headings and the ids (#13847).
- `/session-flow:handoff` checks each task notification, Monitor event, peer message or subagent result that lands after emit and until `/clear`, folds one that changes a section in with `save_point.py amend`, and ends the turn on the re-emitted rails. An amendment unit with a still-binding clause stays whole or is codified as `[R<n>]` first; a rule or preference leaves the hot file only when retired or promoted, never to meet the size cap. The save-point and structure references describe `amend`, the append-only hop file, the four retire headings, the ids and the retire pointer (#13847).

## [7.4.0] - 2026-11-07

### Added

- `save_point.py new` writes `next_question_id` and `next_decision_id` floors beside `next_rule_id`; the first hop that adopts them starts above every `Q<n>` / `D<n>` its predecessor names. `validate` fails a shape-3 hot file that drops a predecessor `[Q<n>]` or `[D<n>]` unless this hop's file lists it, with a reason, under `## Retired open questions` / `## Retired decisions`; an entry without an id still passes (#13847).
- `save_point.py fill` takes a `retire` key, a list of `{"ref", "reason"}` objects naming `[R<n>]`, `[Q<n>]`, `[D<n>]`, `[h<k>]#<i>` or `amendment#<i>`: it copies each entry's bytes into this hop's file under its retire heading, removes it from the hot file, and adds a Review before you continue line naming the hop file and heading. `validate` requires that pointer for every heading other than `## Retired rules`, and `new` carries the predecessor's pointers forward (#13847).

- `retro_offer` option (`offer` or `off`, default `offer`): under `off`, `/session-flow:workflow wrap-up` offers no retrospective, including the `/session-flow:retro` fallback for a session with errors; `/corrections:codify` is still suggested, since it is not a retro (#7555).

### Changed

- The handoff reference docs describe `## Retired rules` (a rule or promoted preference leaving the hot file is listed in this hop's file with a reason, and a rule never leaves to meet the size cap) and the core, carried and written sizes `validate` reports, including the UNVALIDATED pass when the core plus carried part alone is over the cap (#13847).

- `save_point.py validate` lets a shape-3 hot file retire a predecessor goal amendment or Direction-changes line: each one stays in order or is listed verbatim in this hop's file under `## Retired goal amendments` / `## Retired direction changes`, followed by a `Retired: <reason>` line. The goal quote, intent, vision and opening ask still stay byte for byte. A reason `codified in [R<n>]` fails when `[R<n>]` is not in the hot file (#13847).

## [7.3.3] - 2026-11-07

### Fixed

- `save_point.py validate`'s Read-page-cap FAIL now says the resume prompt's default Read returns only the first page with a PARTIAL view notice, instead of saying one Read cannot hold the file; a Read with `allow_large` can (#13847).

## [7.3.2] - 2026-11-07

### Fixed

- `save_point.py validate` fails a shape-3 handoff that drops a predecessor rule from its hot file unless this hop's file lists it, with a reason, under `## Retired rules` as `- [R<n>] <reason>`. Size findings name core, carried (frontmatter, Prior sessions, Resume prompt) and written non-core bytes, and a file whose core plus carried content is over the hot-file cap is UNVALIDATED instead of FAIL, so the writer is not pushed to cut written sections (#13847).

## [7.3.1] - 2026-11-06

### Changed

- The shared `exec-bash.mjs` launcher has a `--bps-seed <hook-utils.sh>` flag. On Windows it parses a Bash or PowerShell call's command once with shfmt and jq and hands the result to the script, so Git Bash does not fork the processes of that parse. The flag is inert on other platforms, and an inherited result is always dropped (#6634).

## [7.3.0] - 2026-11-06

### Added

- `/session-flow:orchestrate coordinator` loads four rules from `context/coordinator.md`: standing orders as numbered lines restated on every spawn and resume; each human approval parked as an item with its decision, recommendation and what happens if unanswered; a loop tick that checks workers by what they did and stays quiet when nothing changed; and one writer per shared surface, with an environment-improvement note to the corrections buffer when a tick sees friction and that plugin is enabled. One eval case covers a quiet tick and a parked gate.

## [7.2.1] - 2026-11-06

### Fixed

- `/session-flow:workflow` Stage 10 and pre-PR step 2 are done only after a fresh-context reviewer returns, with the self-review as the floor; under the `verification` levels `light` and `off` the self-review alone closes them and the report notes the skip. Stage 11 takes its outcome verdict from a fresh-context verifier.
- `/session-flow:retro` session mode under `retro_lenses: 1` reads the `verification` level: at `standard` and `strict` one fresh-context subagent runs the analysis and proposes the scores from the transcript, so the session no longer scores itself; at `light` and `off` it runs inline and notes the skip.

## [7.2.0] - 2026-11-06

### Added

- A `verification` level and per-skill `verification_skills` in `docs/conventions/session-flow.yaml`, read from the default branch by `lib/read-verification.sh`. `/session-flow:orchestrate` skips imperative 3 verifier under `light` and `off` in a primed session, and `/session-flow:workflow pre-pr` step 2 never dispatches the fresh-context reviewer under `light` and `off` and always does under `strict`.

## [7.1.0] - 2026-11-05

### Added

- `/session-flow:recommend-skills` takes a free-text question and answers with one skill from the resolved catalog, its arguments and one example prompt (goal, pass/fail check, proof wanted, known facts, constraints; no method and no guessed cause). A run with no question, or a topic slug, still renders the full menu.

### Changed

- `/session-flow:workflow` step 5 and `/session-flow:orchestrate` keep a task-list entry that will not be done listed as `skip: <reason>` instead of dropping it.

## [7.0.7] - 2026-11-04

### Changed

- Prose uses the vocabulary the planning chain settled on (scope, fallback chain, personal override, the Brief), and names the file or setting it means.

## [7.0.6] - 2026-11-04

### Changed

- The config reference and the `setup` skill now call the config cascade's gitignored `*.local.*`
  layer the personal override, the marketplace's name for it (#13192). Behavior is unchanged.

## [7.0.5] - 2026-11-04

### Fixed

- `fetch-docs.sh --profile generic`: a `text/plain` answer to a URL whose path ends in `.md` is
  read as markdown on the first request, so a host that serves `.md` files as `text/plain` no
  longer leaves the page unread `unexpected-content-type`
  ([#13354](https://github.com/melodic-software/claude-code-plugins/issues/13354)). A `text/plain`
  answer for any other path is still refused.

## [7.0.4] - 2026-11-04

### Fixed

- `/session-flow:audit-sessions` says an uninstall can delete the store, and points at the section
  that lists which uninstall deletes it and when it stays.

## [7.0.3] - 2026-11-04

### Changed

- Shared setup-apply library synced: its offer and write messages now say personal override where they said overlay or personal overlay (#13187). Behavior is unchanged.

### Fixed

- `/session-flow:orchestrate`: the session's effort reaches an unpinned spawn that passes no `effort`
  only on the main conversation's model, and the addendum now says so. Two `worker_continuation`
  pointers move to the section that holds their text.

## [7.0.2] - 2026-11-04

### Changed

- `/session-flow:workflow` now calls the interview's record the Brief ([#13185](https://github.com/melodic-software/claude-code-plugins/issues/13185)): stage 1's heading in `context/steps.md` reads "lock the Brief before building", and the `never-invent-skill-names` eval prompt now says the Brief is locked in PLAN.md, not "the contract".

## [7.0.1] - 2026-11-04

### Fixed

- `handoff` now names the save-point script by its path, `${CLAUDE_PLUGIN_ROOT}/scripts/save_point.py`,
  so a run calls it directly instead of searching the plugin root for it.

## [7.0.0] - 2026-11-04

### Added

- `/session-flow:audit-sessions excerpts-only`, a consumer mode like `sweep-only`: it returns the stored typed-turn excerpts as JSON lines with their exit code, runs no collect, refuses `--write-report` and writes nothing.

### Removed

- The `/session-flow:audit-sessions` `style` action ([#7573](https://github.com/melodic-software/claude-code-plugins/issues/7573)). Use `/corrections:codify preferences` (corrections plugin) instead. It reads the store as it is, so run `/session-flow:audit-sessions` first to pick up new sessions, and its threshold is the `recurrence.min_occurrences` setting, default 2.

## [6.4.3] - 2026-11-04

### Fixed

- Shared `fetch-docs.sh` synced where this plugin carries it ([#12945](https://github.com/melodic-software/claude-code-plugins/issues/12945)): with `--profile generic`, an x.com or twitter.com page that is X's logged-out shell (`redirect_after_login` links and no article text) is now `unread` with reason `login-wall` instead of `read`, whether fetched or served from the cache or a fixture, and is never cached; no other change to this plugin.

## [6.4.2] - 2026-11-04

### Fixed

- The `SessionStart` row no longer fails on every new session when `node` is not on `PATH`: it runs through `lib/node-or-skip.sh` and exits 0 silently, and harness-ops' node notice tells the user.

## [6.4.1] - 2026-11-03

### Fixed

- **The docs lookup removes its output directory.** The reading procedure's step 1 makes the
  `--out` directory with `mktemp -d`; it now tells the reader to remove that directory by its
  literal path when the lookup ends. Each lookup used to leave one `tmp.*` directory, up to
  1.2 MB, in the OS temp folder
  ([#9571](https://github.com/melodic-software/claude-code-plugins/issues/9571)).

## [6.4.0] - 2026-11-03

### Added

- `retro` session mode judges changes earlier retros applied: 2C reads the findings buffer's applied rows and, for each one whose situation this session met, says whether the change was loaded and consulted and gives a verdict (effective, recurring, added work, or not encountered), never proposing removal on missing data. Phase 4 now records each applied finding with `/corrections:codify note --applied` (#12884).

### Changed

- `retro`: a repo with no CI or pre-commit step is still reported, but proposes a check only when a mistake in this session is one that check would have caught; otherwise it is a standing gap with no proposal (#12884).
- `retro`: "Keep only durable findings" gains a fourth test, so a list of observed cases says how a later session recognizes an unlisted case and never calls unlisted cases the reader's own doing; each recommendation makes one change for one finding (#12884).

## [6.3.0] - 2026-11-03

### Changed

- `workflow`: one stage order with the interview first. Stage 1 is now Interview (the Contract stage's work, renamed); Explore, Research and PRD become stages 2-4, conditional detours the interview calls when a question needs one. Stages 5-12 keep their numbers. The stage list, prose, checklist template, spec-first table and `retro`'s quick table all follow the new order (#12663).
- `workflow`: the stage definitions name the level each planning stage decides: the interview decides behavior, design decides interfaces and contracts, and plan decides files and symbols (#12663).
- `workflow`: between human stages (interview, PRD, design, plan) the continuation router suggests a handoff only at context-usage zone `dumb`; at `smart`, `acceptable` or `unknown` it compacts or continues (#12663).
- `workflow` tests: `test_workflow_continuation_rule.py` fails when the continuation context loses the `dumb`-zone handoff rule line, and `test_workflow_stage_order.py` fails when the skill's at-a-glance list or stage-detection list drifts from the `steps.md` stage order or names a Contract stage.

- move the handoff skill's WIP-commit mechanics and /export record out of its hub

  The /session-flow:handoff SKILL.md body drops from 36,785 to 34,609
  bytes (frontmatter stripped). The WIP commit's refusal checks, staging
  and record, and the /export verification record, move verbatim to
  reference files read on demand, listed in a new reference index. A new
  ho-wip-commit-on-pause eval case covers the moved WIP-commit text.

## [6.2.0] - 2026-11-03

### Added

- workflow: the pre-PR sequence's simplify step ends with a comment pass over the comments the
  change adds (`/code-tidying:remove-comments --pipeline` when that plugin is enabled), in `report`
  mode when unattended unless the project pre-approves comment edits there.

### Changed

- The handoff structure reference, `/session-flow:clean-stop`, `/session-flow:recommend-skills`,
  `/session-flow:reconcile` and `/session-flow:running-retro` no longer restate upstream behavior
  (which task tools exist and what `/clear` removes, the transcript path, how `git status` and
  `git worktree remove` treat ignored files, the plugin cache layout, why a finished worker stays
  listed, what the on-disk transcript records, and when a `/loop` stops firing). Each keeps its own
  rule and links the upstream section with an as-of date and a recheck trigger.

## [6.1.0] - 2026-11-03

### Changed

- `/session-flow:workflow`'s explore stage no longer asks before investigating a file that is
  missing from disk. It first runs `git status` and `git log` on that path, both read-only.
  A staged or committed delete counts as intentional: the stage skips it and says so. A file
  deleted only in the working tree is investigated. The stage asks only when neither command names
  the path or a command fails.

## [6.0.0] - 2026-11-03

### Removed

- The `check` skill is gone, with its probe file. To check this plugin's prerequisites, run `node "<plugin root>/lib/prerequisites.mjs" check "<plugin root>"`.

## [5.0.2] - 2026-11-03

### Changed

- `workflow`: the Decompose stage says a closed wayfind map whose destination is a set of build items enters it directly, past design and plan, per owner decision Q531 (#12477).

## [5.0.1] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [5.0.0] - 2026-11-02

### Changed

- **`/session-flow:retro trends` is now `/session-flow:audit-sessions trends`.** Retro no longer has a `trends` mode: asked for one, or for scores across sessions, it names `/session-flow:audit-sessions trends` and stops without analyzing a session. The new action runs the same process, the score history analysis and the delivery metrics from `/work-items:measure-delivery`, and reads the same score history file, which retro's session and quick modes still write. Update anything that still runs `/session-flow:retro trends`: saved prompts (routines, scheduled tasks, `/loop`) and `Skill(...)` permission rules.

## [4.2.1] - 2026-11-02

### Changed

- The `SessionStart` node-notice row is gone (#6633): harness-ops' row reports a missing `node` for the whole fleet, once per session. Without harness-ops, no session-start notice says `node` is missing.
- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [4.2.0] - 2026-11-02

### Added

- `/session-flow:orient zoom-out [--days <N>]` reports the whole effort: when it started, one row per session from the handoff chain grouped by day, what runs now, the near and long term from the plan, handoffs and tracker, and the open decisions with options and a recommendation. It resolves the effort boundary from the spec container, then the branch, the plan file and the topic slug, and names the one it used. Days with no handoff are filled from git, merged pull requests and `/session-flow:recall`. Every claim carries a source label, and a disagreement between sources points to `/session-flow:reanchor`. It writes nothing. ([#7341](https://github.com/melodic-software/claude-code-plugins/issues/7341))

## [4.1.1] - 2026-11-02

### Changed

- Retro session mode now sends each Phase 4 finding the user declines or leaves unselected to the findings buffer, one `/corrections:codify note` call per finding, so a later session can see the lesson recur. Applied findings and "Queue for follow-up" items are not sent. Without the `corrections` plugin, the unapplied findings are listed in the retro report under "Unapplied findings" and no file is written.

## [4.1.0] - 2026-11-02

### Added

- Retro session mode now looks for five environment findings and names a route for each: an existing check that is unwired or broken (reported before any new check is proposed), a recurring mistake with no guardrail, information the session could not reach, a no-op line in a steering file, and a missing navigation pointer after a long search. Steering-file findings are judged against `/docs-hygiene:write-for-agents`, and the efficiency assessment gains a tool-economy line. New eval cases cover the unwired check, and the no-op steering line with the yardstick missing.

## [4.0.0] - 2026-11-01

### Changed

- `running-retro`, `audit-sessions` (the `style` hand-off and the correction lens), `audit-friction`'s class A route, `workflow`'s wrap-up checklist and retro's session-mode catalog now point codifying a learning at `/corrections:codify` when the `corrections` plugin is installed. Before, they pointed at retro's codify mode or `/review:audit-enforceability`. Without corrections, each one falls back to retro's session mode or reports that the skill is missing. The `style` hand-off now offers the person a proposal to write themselves; before, retro wrote the user-scope file on approval.

### Removed

- `/session-flow:retro` no longer has a `codify [reviews]` mode. To codify one recurring mistake, run `/corrections:codify "<the mistake>"`. For the lessons in recent merged pull requests' review comments, run `/corrections:codify reviews`. Asked for either one, retro names `/corrections:codify` and stops. If corrections is not installed, it says so instead. The mode's context file, `fetch-review-comments.sh` with its test, its eval cases and fixtures, and the `re-codify-routes-check-asks-first` eval are gone.
- The `encode_policy` and `review_mining_prs` options are gone, from the `userConfig` options and from the `docs/conventions/session-flow.yaml` schema. `review_mining_prs` is now set through corrections. A repository file that still sets either key gets a warning from `/session-flow:setup check`, which names the key as unknown and ignores it.

## [3.3.2] - 2026-11-01

### Changed

- The resume eval guide names the noise report through `/evals:plugin-eval` rather than by a path into that plugin's skill directory.

## [3.3.1] - 2026-11-01

### Changed

- Sixteen skill descriptions are trimmed to the description standard (one what-sentence, `Use when`
  with at most three quoted triggers, about 250 characters), from 7,877 to 4,153 characters in
  total. `check`, `setup` and `tidy-work` are unchanged. Live invocation probes on the plugin's own
  probe set showed no loss in triggering within a 5-point non-inferiority margin.

## [3.3.0] - 2026-11-01

### Added

- `/session-flow:retro trends` shows the team's delivery metrics beside the session scores by invoking `/work-items:measure-delivery` when that skill is available. When the work-items plugin is not installed, it says the delivery metrics were not read and why.

### Changed

- `retro`'s bundled enforcement-ladder copy, now 2.1.0, lists `/corrections:codify` as the reader that picks a rung for a recurring mistake, a findings file or review comments, in place of `/review:audit-enforceability` and retro's codify mode.

## [3.2.0] - 2026-11-01

### Added

- The bundled setup writer, `lib/setup-apply.mjs`, takes `--state`, which prints the repository's state (`init`, `migrate` or `configure`) and the path that shows it, and writes nothing. It can also migrate values from a retired settings file that a `retirements.yaml` record names, printing any value it cannot carry and leaving that file in place. This plugin's setup names no such record yet, so its own writes are unchanged.

### Changed

- `context/recommendation-basis.md`: when the evidence that changes a pending recommendation is dispatched work that returned while open items wait on the user, the message ends with every open item in full, the moved one marked, in place of the one-line list of unchanged recommendations. The rule is `docs/contracts/async-round-presentation/README.md` in the marketplace (recommendation-basis 3.0.0).

### Fixed

- The `af-unknown-token-stops` eval case's `rejects-bad-token` grader now accepts the stop reply
  "`--apply-fixes` isn't an argument this skill accepts", which `/session-flow:audit-friction`
  gives, so a correct stop no longer scores 0.50.

- The `rr-routes-never-codifies` eval case now also fails a run that calls Edit on CLAUDE.md,
  CLAUDE.local.md or a `.claude/rules/` file. The eval denies writes under `.claude/`, so an Edit
  of the existing rule file left it unchanged and the run still passed every grader.

## [3.1.1] - 2026-11-01

### Fixed

- `orchestrate`'s gotchas no longer tell you to read a depth rejection's error text, since a
  subagent at the depth limit may get no error; they point at the sub-agents depth section.
  `reconcile` no longer says every spawned subagent owns a task list, and points at the
  tools-reference section on task-tracking tools in subagents
  ([#6916](https://github.com/melodic-software/claude-code-plugins/issues/6916)).

## [3.1.0] - 2026-11-01

### Added

- `setup` now records `written_against` and a per-key `provenance:` map in the settings file it
  writes. `apply` takes `--default <key>` for a value left at the plugin default. When the plugin
  changes a default, `check` lists it, and a write updates a `default` value and keeps a `chosen`
  one. The schema declares both keys.

### Changed

- An older version of this plugin cannot read a settings file that holds these keys: its `check`
  exits 1 with no PASS line, its `apply` refuses the file, and skills reading a setting through
  `check` drop the whole repository layer. Update everyone sharing a repository before anyone
  writes the file.

## [3.0.2] - 2026-10-31

### Fixed

- `/session-flow:audit-sessions` now counts a merge conflict only when a shell call runs `git merge`, `rebase`, `pull`, `cherry-pick`, `revert`, `am`, or `stash pop` or `apply`, and its result shows the conflict text. Before, any tool result with that text counted, including a `cat`, a `grep`, a Read or a CI log ([#11601](https://github.com/melodic-software/claude-code-plugins/issues/11601)).

## [3.0.1] - 2026-10-31

### Changed

- `/session-flow:workflow` stage definitions route unsettled users to UX research before the PRD, design a new user-facing flow and its screens before the technical design, and add an interface review to the review of a diff that changes a user interface, each through an installed capability (for example `/user-experience:shape`, `/user-experience:structure`, `/user-interface:design`, `/user-interface:audit`) with an inline fallback.

### Fixed

- **Friction events for one tool call count once.** Each `denied` and `prompt-approved` event the audit-sessions collector stores now carries the call's `tool_use_id`. A session keeps one such event per call and kind, so a repeated result record no longer adds a second event to the counts or the shape tally. The friction block counts the skipped records in `duplicates_dropped`, and `/session-flow:audit-friction`'s `mine` reports their total, so you can trace where the repeats come from.

- `/session-flow:orchestrate`, `/session-flow:keep-going` and the observer docs point at the upstream sections behind their claims, and the effort floor and the cross-vendor advisor preference are labeled as this repository's judgment.

## [3.0.0] - 2026-10-31

### Changed

- `/session-flow:handoff`, `/session-flow:retro` and `/session-flow:clean-stop` take `--unattended` in place of the bare word `unattended`, accepted anywhere in their arguments. The bare word no longer marks a run unattended: in `handoff` it is read as the topic or purpose text like any other word, and `retro` and `clean-stop` stop and name `--unattended`. The argument hints list `--unattended` after the action, and the evals pass the flag.

## [2.3.3] - 2026-10-31

### Fixed

- `/session-flow:audit-friction`'s `mine` output adds `stop_hook_wait_ms`, the time the person waits: the slowest Stop hook per stop, summed over stops. It sits next to `stop_hook_ms`, the sum of every hook's duration. Matching Stop hooks run in parallel, so that sum overstated the wait. The markdown report opens its Stop-hook line with the wait and labels the sum as parallel hook time.

## [2.3.2] - 2026-10-31

### Fixed

- `/session-flow:audit-friction` now lists every projects root it read in the report header. It also warns when a default run skipped a sibling projects tree on the same host: under WSL, a Windows user's tree under the drive mounts; on Windows, a running WSL distribution's tree. The warning names the path and the `--source` argument that adds it. A stopped WSL distribution is listed as unchecked and is never started.

## [2.3.1] - 2026-10-31

### Fixed

- `/session-flow:audit-sessions` no longer counts every `Monitor` call in `polling_calls`. A Monitor command now counts the way a Bash command does: as polling only when it is itself a poll loop (a `sleep`, a `while` or `until` loop, or `watch`), and as a CI wait when it runs `gh run watch` or `gh pr checks --watch`. A Monitor tailing a file is the event-driven wait the harness recommends and no longer inflates the polling metric.

## [2.3.0] - 2026-10-31

### Added

- `/session-flow:orient`, `/session-flow:continue-in-background` and `/session-flow:audit-sessions` take an optional `--unattended` modifier, accepted anywhere in their arguments. With it, the run records its native suggestion (`/recap`; `/background`, `/fork` or `/subtask`; `/insights`) in its output instead of asking; without it, the run asks. The argument hints list it.

### Changed

- `/session-flow:audit-sessions`'s argument hint shortens its action set to `[sweep…]` to stay within the 100-character budget; the Arguments line gives the full set.

## [2.2.0] - 2026-10-31

### Added

- `/session-flow:handoff` and `/session-flow:continue-in-background` hand this session's worktree
  claims to the session that resumes the work. Each worktree whose lock names this session gets an
  Environment to re-establish entry with its path and the old session id, and the handover through
  source-control's `worktree-claim.sh handover` is the first remaining action (prompt-only: the
  first bullet), so the resuming session runs it before `check-enter`.

### Changed

- `orient`, `continue-in-background`, `retro` and `audit-sessions` offer `/recap`, `/background`, `/fork`, `/subtask` and `/insights` as suggest sentences, `If /<name> is available in your session (<gate basis>), ...`, so the marketplace's native-overlap self-check fails when an offer is deleted or reworded.

## [2.1.1] - 2026-10-31

### Fixed

- `/session-flow:setup` `apply` shows the operator the convention-home offer the settings script
  prints on exit 0, or the refusal printed in its place, and asks whether to add the pointer
  region and the overlay ignore line: a yes re-runs with `--yes`, a no records the decline with
  `--decline`.

## [2.1.0] - 2026-10-31

### Added

- `recommend_skills_exclude` option: `none` (default), `disabled`, `not-installed` or `disabled,not-installed`. `/session-flow:recommend-skills` drops skills in those states from its menu and says which states it dropped.

- `/session-flow:running-retro`: each checkpoint, in session or from the observer, stamps the ledger frontmatter with `plugin_usage`, one line of JSON (`{"skills": {"<plugin>:<skill>": <count>}}`) counted over the whole session by the retro parser. The ledger's path, name glob and `session_id` and `plugin_usage` keys are now a documented artifact other plugins read, so they need not find session-flow's parser. ([#5819](https://github.com/melodic-software/claude-code-plugins/issues/5819))

### Changed

- `/session-flow:recommend-skills` builds its pool from `/harness-ops:inventory --skills-index`, which indexes every skill's frontmatter whether it is enabled, disabled or not installed. It shortlists from the index and reads only the shortlisted SKILL.md files. Disabled and not-installed skills are annotated `(disabled)` and `(not installed)`, replacing the `(plugin not enabled)` annotation. The skill asks at most one question and never enables or installs a skill.

### Fixed

- The convention-home resolver refuses a pointer that names `.git` or a path inside it, and a
  working-tree home reached through a symlink: both exit 3.

## [2.0.4] - 2026-10-31

### Changed

- Repointed the dead best-practices anchors to the current headings on that page.

## [2.0.3] - 2026-10-30

### Changed

- `/session-flow:setup`: the reconfiguration guidance names `claude plugin configure session-flow@<marketplace> --values-stdin` as the preferred headless route and keeps the `claude plugin install --config` rerun as its fallback for a Claude Code release before 2.1.285, with each route's scope rule and failure signal, per the plugin-reconfiguration convention.

## [2.0.2] - 2026-10-30

### Added

- Two eval cases for the `TodoWrite` task-tool branch, `ho-todowrite-renders-list` for `/session-flow:handoff` and `wf-todowrite-tracks-stages` for `/session-flow:workflow`. A run needs `CLAUDE_CODE_ENABLE_TASKS=0` exported, because a case cannot set the session's tool set.

### Fixed

- The `ho-task-tools-recreate-calls` result grader now matches a recreate call whose quotes the trace escapes more than once, so a correct save-point no longer scores 0.

- The resume-eval harness stops at a usage limit again when Claude Code says "5-hour limit", the wording it uses since 2.1.312 in place of "session limit". Its limit marker now also matches a two-word limit name such as "Fable weekly limit".

## [2.0.1] - 2026-10-30

### Changed

- Shared `exec-bash.mjs` synced: `--skip-unless-marker` also skips when every `<session>.launched` it finds holds a launch token that `<session>.seen` beside it repeats. No hook in this plugin uses that flag; no other change to this plugin.

## [2.0.0] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- **`/session-flow:show-options` is now `/session-flow:recommend-skills`.** The old name no longer resolves; invoke the skill by its new name. Its Spotlight ledger moved with it, to `<memory_dir>/recommend-skills/spotlight-ledger.json`, so the rotation starts over once. Update anything that still names `session-flow:show-options`: saved prompts (routines, scheduled tasks, `/loop`), `Skill(...)` permission rules and `skillOverrides` entries. A deny rule or an off override on the old name does not cover the new one.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

### Fixed

- `/session-flow:audit-sessions` flags `hooks.stop_ms` and `time.active_s` again: their thresholds are the p90 of a fresh derivation on their current definitions, 152 ms and 19372 s, and `time.active_s` routes to `/session-flow:retro` as it did before. The derivation (672 interactive sessions, Claude Code 2.1.283-2.1.312, 2026-10-30) ships as `reference/threshold-derivation.md` with n, median and p90 per metric, and the basis of every other rule now gives its figures beside the earlier spike's. Those other thresholds are unchanged ([#10271](https://github.com/melodic-software/claude-code-plugins/issues/10271)).

## [1.10.6] - 2026-10-30

### Changed

- Setup reads `docs/conventions/<plugin>.yaml` with the bundled `yaml-subset.mjs` instead of running `yaml-subset.awk`. It accepts and refuses the same files, and parse errors now use `yaml-subset.mjs` wording, for example `line 2: duplicate key "x"` (#10131).

## [1.10.5] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [1.10.4] - 2026-10-29

### Fixed

- **The per-project state key no longer pipes into an early-exit grep** ([#11034](https://github.com/melodic-software/claude-code-plugins/issues/11034)). `lib/state-key.sh` checks the remote identity with a here-string instead of `printf | grep -q`, so under `set -o pipefail` a valid identity can no longer be read as invalid and keyed by hash when grep exits before printf finishes writing.

## [1.10.3] - 2026-10-29

### Changed

- Synced contract copies name their canonical source at `docs/contracts/<name>/`, where the plugin contracts moved from `docs/conventions/<name>/`.

## [1.10.2] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [1.10.1] - 2026-10-29

### Changed

- `continue-in-background`: the launch report now says a denied action does not stop the
  launched session and that the denial is in its transcript and `claude logs`, reaching the final
  hand-off only when the task reports it. The statement rests on a new probe record,
  `reference/denial-probe.md` (Claude Code 2.1.312, 2026-10-28). Whether a session stops on a
  prompt after auto mode falls back on repeated denials stays unverified.

## [1.10.0] - 2026-10-29

### Added

- `/session-flow:audit-sessions`: the `tools.denials` finding now counts denials per kind over the sessions above the threshold (`by_kind`) and names the most common kind (`dominant_kind`), in both the JSON and the markdown report. The rule's basis says how the kinds are read from the store, with an As of date and a recheck trigger (#10812).

### Changed

- `setup-apply.mjs` no longer has its own `is a flow map` warning for an object key. The YAML parser already refuses a flow mapping with a parse error, so that warning never printed (#10130).

- A handoff now checks a goal's condition before carrying it into the goal region. A condition that ties its proof to this conversation, such as "shown by output you produced", gets a warning above the region that suggests commit- or file-anchored wording, and the condition itself stays verbatim. A goal already met at a recorded commit or file, with only the user's decisions left, gets no goal region and a note listing those decisions. `/session-flow:continue-in-background` redrafts such a goal instead of launching with it (#8763).

- `/session-flow:audit-sessions`: the `subagents.count` finding now suggests `/harness-ops:observability` with route `retro-codify`, the same as `tokens.sub`, in place of `/harness-config:unhobble`, per the owner decision of 2026-10-11 (#10812).

- `/session-flow:audit-sessions`: Step 2 now passes the sweep's `--catalog` only the installed skills that `reference/sweep-rules.json` or the correction lens suggests, in place of every skill in the session's listing. `sweep.py` checks no other name, and the skill's evals now expect the shorter list (#10839).

## [1.9.0] - 2026-10-29

### Added

- `/session-flow:audit-sessions` drift check: the census now counts each `toolDenialKind` value as a `denial_kind:<value>` key, so a denial kind that first appears in the newest Claude Code version is reported as a `new` change in `collect.py drift`. A new expect-absent canary, `invariant:subagent_files_missing`, counts sessions that have no subagent file even though an Agent or Task call returned without an error. A rejected, denied or failed call writes no file, so it does not count. It feeds `subagents.count`, which no longer shows as unchecked for lack of a canary.

## [1.8.1] - 2026-10-29

### Changed

- Synced the shared `yaml-subset.awk` parser, which now refuses what `yaml-subset.mjs` refuses: a key repeated in one mapping (before, only under `-v STRICT=1`), an unknown backslash escape in a double-quoted string, a nested flow sequence such as `a: [[1, 2]]`, a `%` directive line (before, skipped), and a sequence-item map whose later keys sit more than two columns past the dash. A config file holding one of these is now a parse error, so `setup-apply --check` names a key set twice as `duplicate key` at its second line, and apply refuses the file.

## [1.8.0] - 2026-10-29

### Added

- `/session-flow:audit-sessions ticket --pattern '<regex>'`: groups stored sessions by the key the pattern matches in the title or branches, else the working directory. Per key it reports the sessions, output tokens, distinct linked PRs, gaps between sessions, and the first-to-last span, labeled a session-side proxy, not cycle time. `--branch` keeps the one key a branch name matches. The `sweep` report is unchanged.
- `/session-flow:retro session --pattern '<regex>'` adds a ticket section from that rollup when the current branch has a key.

### Changed

- Shared `transcript_reader.py` synced where this plugin carries it: it gains
  `iter_workflow_agents`, which this plugin does not call; `iter_subagents` is unchanged.

## [1.7.1] - 2026-10-28

### Changed

- `/session-flow:audit-sessions` drift canaries are now validated against Claude Code 2.1.312. A collect and sweep over 2,387 sessions (2.1.280 through 2.1.312) found no `invariant:usage_regress`, `invariant:active_over_wall` or `invariant:stop_wait_over_sum` count, and `tokens.main` and `tokens.sub` report values on 2.1.296 transcripts.

## [1.7.0] - 2026-10-28

### Added

- `/session-flow:audit-sessions now` audits the current session against the sweep's rules, so you can change course before the session ends. It collects only this session, by the id from `${CLAUDE_SESSION_ID}`, and stops without collecting when that id does not expand. It reports the per-session metrics, with each finding over its threshold.
- `sweep.py --session <id>...` limits metrics and findings to the named sessions. Each row's store p90 still covers every interactive session in scope, and the drift check still reads every record. The machine-wide cache ratio and per-PR churn are reported as not applicable, and `--write-report` is refused.

## [1.6.2] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [1.6.1] - 2026-10-27

### Fixed

- **`/session-flow:audit-sessions` redacts bare `sk-ant-oat01-` tokens and dotted `ghs_` tokens whole ([#9026](https://github.com/melodic-software/claude-code-plugins/issues/9026)).** `redact.py` now runs two of its own rules before the vendored gitleaks rules. Before this, a bare `sk-ant-oat01-` value went unredacted, and the vendored `github-app-token` rule replaced only the first 36 characters of a stateless `ghs_` token containing a dot, so the rest of the token stayed in the text.

### Security

- The `--skip-unless-marker` hook launcher no longer skips a monitor because of a launch-marker directory in the shared temp folder that another local user created, or a symlink in its place: off Windows that directory counts only when it is a real directory owned by the current user, as the disk-hygiene hook script already required.

## [1.6.0] - 2026-10-27

### Added

- **`/session-flow:audit-sessions correction`, a judged correction lens ([#5928](https://github.com/melodic-software/claude-code-plugins/issues/5928)).** The session's own model judges each short turn the collector flagged as a correction or not, reading the excerpts as untrusted data. `sweep.py --correction-candidates` prints those excerpts with a stable `turn_id`, and `sweep.py --judged <file>` merges the verdicts into a separate `Judged (unranked)` section whose findings carry `"confidence": "judged"`. They never enter the measured findings, suggestions or exit code, and no agreement figure exists yet. The skill deletes the verdict file after the merge, and `--judged` refuses `--write-report`, so no saved report holds an excerpt.

## [1.5.1] - 2026-10-27

### Security

- Shared `setup-apply.mjs` synced: it runs `git`, `bash`, `awk` and `diff` from the library's own directory and names the repository to `git` with `-C`, so on Windows, where Node looks for a bare command in the working directory before `PATH`, a same-named `.exe` or `.com` committed to the repository is never run. Without `--root` it still resolves the repository it is run from.
- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [1.5.0] - 2026-10-27

### Added

- The vendored `hooks/exec-bash.mjs` launcher takes `--require-verdict`, a per-row opt-in for a blocking hook row: it names a marker file in the script's `EXEC_BASH_VERDICT_FILE`, and a script that exits 0 without writing it is denied (exit 2, one stderr line), because Windows Git Bash reports a crashed bash as exit 0 with empty output. This plugin's rows do not pass the flag, so they behave as before.

## [1.4.5] - 2026-10-25

### Changed

- `audit-sessions`' `redact.py` is now a generated copy of the repository's shared `lib/redact.py`, which the corrections plugin also carries; the code is unchanged and it gains a generated-file header. The header changes the collector digest, so the next `collect` run re-ingests every transcript once.

## [1.4.4] - 2026-10-25

### Changed

- The handoff skill's phase-boundary owner record cites `/implementation:implement-dispatch` by its slash invocation instead of by a path into the implementation plugin's `skills/` folder.

## [1.4.3] - 2026-10-25

### Changed

- The `hooks.stop_ms` basis now says the metric reads every `hookInfos` entry and cannot tell a background (`async` or `asyncRewake`) Stop hook from a blocking one, so where such a hook has an entry the wait overstates the blocking cost.

### Fixed

- `/session-flow:audit-sessions` no longer marks `tokens.main` and `tokens.sub` lost when one message's streamed records differ on input or cache usage. The API's `message_delta` usage is cumulative, so later records of a message can carry higher input and cache counts, and the dedup that keeps each message's last record is still right. The `invariant:usage_split` canary, which counted any such difference, is replaced by `invariant:usage_regress`, which counts a message whose last record falls below an earlier one on input or cache usage, the case where keeping the last record would undercount. Collecting re-ingests every session, since the collector changed.

## [1.4.2] - 2026-10-25

### Fixed

- **A handoff purpose leads the Resumption brief again.** On shape 3 the brief slot told the writer to open with the write time and branch, and the purpose framing landed in Review before you continue, so the purpose argument no longer reliably led the brief or steered Suggested skills. `save_point.py new --purpose <text>` now writes the purpose as the brief's first line, `Purpose: <text>`, and points the brief and Suggested skills slots at it; sections, their order and the resume prompt are unchanged. The handoff skill and the structure doc's write procedure pass it when the invocation carried a purpose.

## [1.4.1] - 2026-10-25

### Changed

- Handoff skill-eval case 9 (`purpose-argument-tailors-emphasis-only`) now ships the prior session state it assumes, as two synthetic fixtures under `evals/fixtures/` (the api-refactor work record and its draft endpoint design), and its prompt says that earlier work exists and names a working-directory memory dir when the run is outside a git work tree. Before, an empty eval sandbox left nothing to hand off, so runs refused or had their write denied instead of exercising the purpose argument. The expectations are unchanged.

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [1.4.0] - 2026-10-25

### Added

- **`audit-sessions` checks its own baseline:** each metric in the sweep report now shows this store's p90 beside the shipped threshold, and a row is marked `baseline_stale` when that p90 exceeds 1.5 times the threshold. The recheck trigger in `sweep-rules.json` is now one-sided and computed (`stale_p90_factor`), and the mark is advisory, leaving the exit code unchanged ([#6077](https://github.com/melodic-software/claude-code-plugins/issues/6077)).

### Fixed

- **`audit-sessions` describes its thresholds correctly:** the skill and README call them a shipped reference baseline, not this machine's own. Unchecked reasons that quote a rule's basis now say those numbers were measured on the reference machine, and the canaries basis names its own population ([#6077](https://github.com/melodic-software/claude-code-plugins/issues/6077)).

## [1.3.1] - 2026-10-25

### Fixed

- A shape-3 handoff hot file keeps its Suggested skills section again, so the handoff purpose argument still tailors the skills the next session is pointed at.
- A shape-3 handoff written before that section returned still validates, with a warning, so continuing its chain keeps the predecessor checks strict.

## [1.3.0] - 2026-10-25

### Added

- A resume-accuracy eval harness, `scripts/harness/resume_eval.py`, with seven synthetic `resume-eval` cases under `evals/re-*/`. It seeds a session, writes a handoff, a free-hand summary or a native `/compact`, then resumes it in a fresh Claude Code or Codex reader. It grades recall, artifact, continuation and decision probes and reports tokens on both sides in plugin eval's result schema, so `noise-report.py --baseline` compares any two arms. Directory-wide plugin-eval runs skip these cases.
- Handoff shape 3: `save_point.py new` writes a small hot file plus one immutable archive file per hop, `handoffs/archive/<chain-root-stem>/h<N>-<session8>.md`, holding every predecessor section the hot file does not carry, verbatim. The hot file has one fixed section order (`Original goal` first, `## Resume prompt` last), current rules with stable `[R<n>]` ids, a direction-change trail and the last three Prior-sessions rows. `validate` fails a hot file over its byte cap (provisional: 10,000 tokens' worth; a file whose core alone is over it passes UNVALIDATED up to the Read page cap, 25,000 tokens' worth), a goal section that does not start with the predecessor's, a dropped, duplicated or unarchived changed rule, and a missing hop file on the chain path; it warns on a GitHub state claim. A shape-2 chain's next hop writes shape 3; shape-1 and shape-2 files validate and read unchanged, and `new --shape 2` still writes shape 2.

### Changed

- Readers follow shape 3: `tidy-work` treats each `handoffs/archive/<chain>/` directory as an `archive` item kept while a handoff of its chain is kept and removed with the last one; `find-handoff` rung 1 accepts or rejects a shape-3 candidate by its `repo:` before any transcript scan; `reanchor` checks a shape-3 chain's goal with `validate` instead of opening every link; `continue-in-background` counts the hop files as save-point files in its dirty-tree gate.

- Update session-flow before resuming a shape-3 chain: an older `save_point.py` refuses to validate (exit 3) or build on a shape-3 file.
- `hop_chain.py --budget` is calibrated to the audited growth of 6.4 KB per hop, projects a shape-3 chain beside the shape-2 one, and fails when a projected hot file passes the cap by hop 56, the longest audited chain.

## [1.2.0] - 2026-10-23

### Added

- `keep-going` now accounts for agent-team teammates and in-flight MCP calls after a stop. It reads a prior session's team task list when one exists and reports each task's last recorded status (or `none recorded`), reports an MCP call as not observable with the reason, and quotes a bounded excerpt of a background output file that a `claude mcp serve` result names, only when the path resolves inside Claude Code's temp directory, as untrusted partial output whose completion is unknown, instead of skipping either kind silently. The shared `off-thread-work.md` reference lists both kinds, each with a pointer, as-of date and recheck trigger, and a new `keep-going` eval covers the case ([#7906](https://github.com/melodic-software/claude-code-plugins/issues/7906)).

## [1.1.0] - 2026-10-23

### Added

- `/session-flow:audit-friction` records which tool follows each hook-block denial. The session scanner adds `next_tool` (the next tool call in the same transcript file, `None` when none follows) and `next_ok` (whether that call succeeded) to each hook-block denial event, and `friction.py mine` tallies `next_tool` per event key and side, with ok, failed and unknown counts, in both the JSON and the markdown output. Sessions collected before this change carry no such field. The tally reads stored events, so a session past the per-session event cap contributes only the events it kept.

## [1.0.1] - 2026-10-22

### Fixed

- Correct the README skill count from eighteen to nineteen.

## [1.0.0] - 2026-10-22

### Added

- **`/session-flow:orchestrate coordinator [<area>]`** ([#8642](https://github.com/melodic-software/claude-code-plugins/issues/8642)). Arms a session as the one coordinator for an area, on any surface including a plain CLI session. The coordinator delegates the area's work to workers and keeps no store of its own: state lives in the tracker and the repository's durable files. The skill also gains a `## Next` section naming `/planning:draft-goal-condition`.
- **The `workflow` continuation router records three rules.** Mid-phase, bulk work goes to subagents before compacting; a cleared conversation stays resumable (with a pointer to the upstream sessions page); handoff and questionnaire files stay in the memory dir.

- The setup apply writer writes the settings file into the repository's convention home, read from the pointer region in AGENTS.md or CLAUDE.md, instead of the fixed docs/conventions. A repository with no region is offered one: with --yes the writer adds the region where the repository already keeps instructions (a new AGENTS.md only when neither file exists) and the overlay ignore line to .gitignore in the same step, and announces both. Without --yes it prints the offer and still creates a missing settings file in docs/conventions; changing an existing file, the region and the ignore line wait for --yes. --home names the home to offer, and --decline records a declined line so the offer is not made again. A home the repository already had lists the settings file in conventions-index.md. --home refuses a value holding a backtick or line break.

- Retro codify now judges a lesson a check could assert against the ladder copy's "Guardrail criterion" section and reports a recurring mistake that meets it but has no check as a "no guardrail" finding. A new eval case covers it.

- **`/session-flow:orient catch-up` answers "what happened since my last message, and what needs me"** ([#8640](https://github.com/melodic-software/claude-code-plugins/issues/8640)). The reply opens with a "Needs you" section (the count of decisions only the user can make), then what happened with what it means, then each decision with why now, options and costs, a recommendation, what happens if unanswered, and what is unknown. It anchors at the user's own last message and re-checks the pull requests, CI runs and agents the chat touched, read-only. The four-part briefing stays the default scope. A new `orient_catch_up_word_cap` setting caps the reply (default 250, minimum 150). Adapted from the pstack [`ketchup`](https://github.com/cursor/plugins/tree/88d47514b82e7c44f00f2b2a72ff6dd12158038c/pstack/skills/ketchup) skill.

### Changed

- **`continue-in-background` launches only with a checkable completion condition** ([#8739](https://github.com/melodic-software/claude-code-plugins/issues/8739)). The launch payload is now `/goal` plus the save-point's goal region, so the detached session works until a fresh evaluator confirms the condition. With no goal applying, the skill drafts one with `/planning:draft-goal-condition`, shows it, and launches only once the user confirms. With no checkable condition it does not launch and says how to supply one. On prompt-only the resume region travels after the goal region, within the condition limit.
- **The `workflow` continuation router's away-from-keyboard brief carries a checkable completion condition** (`/goal` or a Stop-hook check).

- Synced the shared `exec-bash.mjs` launcher, which gains an opt-in `--fail-closed` flag. This plugin's hooks do not pass it, so their behavior is unchanged.

- The bundled enforcement ladder copy is now 2.0.0: four tiers, a "runs at" column, renamed and added rung ids (`shared-helper`, `harness-setting`, `action-guard`, `scaffold`, `automated-review`, `instruction`, `skill`, `human-review`) and the guardrail criterion.

- **BREAKING:** the bundled YAML-subset reader (`yaml-subset.awk`) now refuses a flow mapping (`key: { a: 1 }`, `{}`, or a `{...}` item in a list) and a line opening with a `---` or `...` document marker, as the stricter `yaml-subset.mjs` grammar does. The error names the line and says to use block style; each caller adds the file. A `docs/conventions/*.yaml` file or `yaml config` block that used either one no longer parses, and its reader falls back to defaults until it is rewritten in block style, one key per line.

### Fixed

- **`continue-in-background --cloud` falls back to a local background session when the CLI refuses the cloud launch for lack of a terminal** ([#8792](https://github.com/melodic-software/claude-code-plugins/issues/8792)). Before, a refused launch ended with the `/clear`-then-paste instruction, which stalled a run meant to continue while the user was away. The goal probe record now holds the refused-launch probe and still marks cloud goal arming as unprobed.

### Security

- The running-retro observer now redacts a stateless GitHub App installation token (`ghs_` followed by a JWT, with no app id) whole, where it used to leave the JWT payload and signature in its output; the save-point secret scan flags it whole. Both use GitHub's recommended `ghs_` regex.

## [0.62.0] - 2026-10-20

### Added

- keep-going prints one environment snapshot block after inspecting real state and before any recovery action: account, 5-hour and 7-day windows, context zone, each off-thread item with its liveness verdict, the gap, and the stop's cause as evidence. A field with no reading says unknown and why.

### Changed

- keep-going's boundary now says the cause line is shown and never used to choose a recovery method.

## [0.61.1] - 2026-10-20

### Changed

- The store gains `stop_hooks.wait_ms_total`, `wait_ms_p50`, `wait_ms_p90` and `time.active_gap_s`; the existing `ms_*` and `active_s` keys keep their meaning. The sweep's `hooks.stop_ms` and `time.active_s` read the new keys, are labeled heuristic, and have no threshold (report-only) until re-derived.
- The `turn_duration` canaries are replaced by a record-timestamp canary and two invariant canaries (`invariant:active_over_wall`, `invariant:stop_wait_over_sum`); SKILL.md records the direct-parsing decision with a pointer to the sessions page.

- The workflow skill's review step states the fresh-context reviewer preference in its own words and links the Claude Code best-practices section, with an as-of date and a recheck trigger.

### Fixed

- `audit-sessions` measures Stop-hook wait as the slowest hook per Stop run, not the sum of hooks that run in parallel, and active time from the gaps between a session's own records (each capped at 300 s), so a session never reports more active time than its wall clock and one without `turn_duration` records no longer reports 0.

## [0.61.0] - 2026-10-20

### Added

- Two `/session-flow:handoff` eval cases, `ho-task-tools-recreate-calls` and `ho-no-task-tools-says-so`, one for each task-tool branch of the environment section (the Task tools, and neither the Task tools nor `TodoWrite`).

- `running-retro` checkpoint finds skill-fit gaps with six detectors: a skill bypassed or overridden, the same rules re-typed into several briefs, a worker stalled or re-briefed for the same reason, a denial that forced a workaround, a verifier loop stopped by judgment, and the owner asking whether a skill exists. Each finding names its owning plugin and skill and cites its evidence. Before offering to file, the skill searches the owning plugin's open issues through `/work-items:track search`; skill-fit gaps are never auto-filed.
- Eval case `rr-skill-fit-names-owner`.

- `/session-flow:keep-going` lists the child process tree of each background shell and flags any child waiting on an interactive prompt or stdin, using the new `check-child-input-wait.py` (Linux through `/proc`, macOS through `ps`, Windows through PowerShell). A process the platform gives no signal for reports `unknown`, never "not waiting". Killing a flagged child stays behind the side-effect gate.
- The shared off-thread reference lists "external CLI processes and their child trees" as a kind.

### Fixed

- `/session-flow:continue-in-background`: the dirty-tree gate reads the effective `worktree.bgIsolation` (managed, local, project, user settings files, in that order; a `--settings` value cannot be read and is reported as not covered). With `none` the background session edits the checkout directly, so the gate launches instead of refusing and the launch report warns that the session edits this checkout in place, alongside the user.

## [0.60.0] - 2026-10-20

### Added

- `## Next` sections on `running-retro` and `show-options`, naming each skill's successor.

- Plugin-eval cases for `/session-flow:workflow` progress tracking: `wf-task-tools-track-stages` (a session with the Task tools keeps its stage list in them) and `wf-no-task-tools-checklist-file` (a session with neither the Task tools nor TodoWrite uses the checklist file as its only tracker).

- keep-going singles out every subagent or workflow agent whose last notification carries a rate-limit error, re-checks the live windows, reads its partial work, resumes it with `SendMessage` when its id resolves (restarting from its trail otherwise), and reports each with its evidence and one action.

- keep-going names the active account (read from `claude auth status`) and the account at the time of a rate-limit stop, and reports changed, unchanged or unknown with the source of each reading, so a captured limit message is not read against a different account. When either identity cannot be established, it reports unknown and asks the operator.

- keep-going measures how long the session was stopped from transcript timestamps with a bundled `measure-stop-gap.py`, states the gap in its report, and re-reads limit windows, leases, PR state and CI runs older than the gap instead of trusting them.

### Changed

- Durable-state gather reference: the `$`-expansion note points to the `/source-control:worktree` accepted-shapes heading instead of restating it, and keeps the braced-form observation ([#5673](https://github.com/melodic-software/claude-code-plugins/issues/5673)).

- `/session-flow:orchestrate worker` and `worker compact` exports now carry a one-line rule against ending the turn to wait on the worker's own background job: poll in the foreground with a bounded loop, or return what you have.

- The retro data-retention pointer and the save-point `/goal` record are re-checked against the live docs: the retention pointer carries a fresh as-of date and a recheck trigger that names what the retro relies on, and the goal record now carries section anchors, an as-of date and a recheck trigger.

- `audit-sessions` markdown report names the worst 5 sessions (or linked PRs) per finding, then how many more there are and that the JSON report holds the full list; the JSON report is unchanged.
- The metrics table gains a `Statistic` column: `cache.write_5m_share` reads "machine-wide ratio" and `hooks.stop_ms` reads "median of per-session p90" instead of "median".
- The `audit-sessions` description and opening no longer claim to audit corrections or trends, and the "why am I correcting Claude so often" and "am I getting faster" triggers are removed; the opening now says to compare two `--since`/`--until` runs by hand.

- The orchestrate skill now points its model-inheritance, delegate-bulk-work and tune-effort claims at the upstream sections they rest on, with as-of dates and recheck triggers.

- `handoff` Constraints entries that record a permission or auto-mode refusal, or an owner-reserved step, carry the session, date and verbatim denial text (or the owner's quoted words); a resumed session retries a recorded refusal once in its documented shape before handing the action to the user, and a lifted reservation moves under `Superseded:`.
- `handoff` Remaining actions list prework (review a peer's PR, check a release, pre-verify the awaited condition) when every action waits on a peer or the owner, instead of a bare "no action owed" line.

### Removed

- The hook launcher no longer accepts the unused `--skip-if-all-false` flag.

- `sweep.py --write-report` no longer appends to `reports/<scope>/history.jsonl`; nothing read it. Existing files are left in place.

### Fixed

- `/session-flow:orchestrate` no longer caps workers on usage or rate-limit headroom, and picks the cheaper model tier by whether the work is mechanical or judgment, not by fan-out width. Backoff on this session's own rate-limit errors and sibling 429s stays.

- `parse-concern-value.sh --strict` now exits 3 when a mapping repeats a key, as the CI config parser does; the shared awk YAML reader took the first value. Non-strict calls are unchanged.

- The shared settings checker behind `/session-flow:setup` validates string and object settings, and reports a setting whose schema shape it does not check instead of stopping with a JavaScript error.

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

- `continue-in-background` launches the `claude --bg` session with `--permission-mode auto`, so a permission ask no longer waits for an attach while the user is away. The launch report says auto mode may deny an action and that where a denied action is reported is unverified.

## [0.59.0] - 2026-10-18

### Added

- The shared off-thread work reference names nested subagents and workflow agents as a kind and has inventory descend through every level the harness exposes, reporting any level it cannot enumerate. A keep-going eval covers a subagent that spawned its own subagent.

### Changed

- The running-retro observer decodes transcript lines through the shared `transcript_reader.decode_line`, so it no longer carries its own JSONL decode; its events, `mid` tagging and turn-boundary rule are unchanged, and the status `parse_errors` count now includes non-object lines.
- `transcript_reader` gains `decode_line(line, stats)`, the one-line entry point `iter_records` is now built on.

### Fixed

- The observer's comment on bare strings in a user content list no longer claims the canonical parser counts them as human messages.

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [0.58.3] - 2026-10-17

### Changed

- `hop_chain.py` reads transcripts through the shared `transcript_reader` instead of its own JSONL loop.

## [0.58.2] - 2026-10-16

### Fixed

- `audit-sessions` friction scan: a tool call accepted by an allow rule (`reasonType: rule`) is no longer counted as `prompt-approved`; only a prompt the person answered is.

## [0.58.1] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.58.0] - 2026-10-14

### Added

- Sixteen outcome eval cases under `evals/`, one or more per model-invoked skill, and frozen trigger-probe sets for seventeen skills under `probes/`.

### Changed

- Shorter descriptions and tighter bodies for `clean-stop`, `find-handoff`, `handoff`, `keep-going`, `orchestrate`, `orient`, `reanchor`, `recall`, `reconcile`, `retro`, `running-retro`, `show-options` and `workflow`. Every gate, stop, command and report line stays. `audit-friction`, `audit-sessions`, `check`, `continue-in-background`, `setup` and `tidy-work` are unchanged.
- The three `recall-*` eval cases grade with deterministic graders only.

## [0.57.0] - 2026-10-14

### Added

- **`/session-flow:audit-sessions` sweep reports edit churn per linked PR (`edits.churn_per_pr`).** It sums each path's stored edits over the sessions that link exactly one PR and raises a `churn` finding, routed to `/session-flow:retro`, for every path within a PR edited more than this machine's threshold (5, the p90 of a 320-session spike). Each evidence entry names the PR's `repo` and `number`, the `path`, its `edits` and the `sessions` behind them, and the markdown report lists those sessions too. Each path is joined onto its session's working directory before counting, so sessions started in different directories agree on a file, and paths stored as the `<suppressed>` or `<too-long>` placeholder are not counted. Sessions linking several PRs are left out, no PR review outcome is read, and records without `prs` or `edits` sweep as before; the store schema stays v1. A rule may now carry a `caveat`, listed under the report's Unchecked section.

### Changed

- `scripts/transcript_reader.py` is now a generated copy of the repository canonical `lib/transcript_reader.py`; its imports and behavior are unchanged. The added generated-file header changes the file's bytes, so audit-sessions' collector digest changes once and the next collect re-ingests every transcript in full.

## [0.56.1] - 2026-10-14

### Changed

- The audit-sessions collector and friction scan record why they still accept the legacy `MultiEdit` tool from old transcripts, with a permissions-docs pointer and a check date.

## [0.56.0] - 2026-10-13

### Added

- **`/session-flow:audit-sessions sweep-only`, a consumer mode for skills that read the sweep as data.** It runs no collect and writes nothing, sweeps the existing store with `--format json`, and returns the envelope verbatim. The envelope's `schema` (`audit-sessions.sweep/v1`), its additive-within-v1 rule and the exit codes are documented in the skill's store-layout reference.
- The audit-sessions description routes whole-process speed sweeps to `/performance:go-faster`; every existing trigger phrase stays.

- **`/session-flow:retro` session mode can run three review lenses in parallel (`retro_lenses`, default `1`).** Under `3`, Phase 2 spawns three subagents in one turn, one on the calls the session made and why, one on the tools and steps it used, one on the approaches it did not try, and merges their findings into one list before the Phase 2 tables, recommendations and scores; no session-length threshold applies. Under `1` the analysis stays one pass. The setting is a new user config option and a `retro_lenses` key in `docs/conventions/session-flow.yaml` (schema `schemas/session-flow.schema.json`), which wins; it is read after `setup-apply.mjs --check` through the plugin's `parse-concern-value.sh` copy, an unquoted `3` is valid, any other value is named with its file, key and value and that layer dropped, and the run reports the supplying layer. `setup-apply.test.sh` covers the key.
- **`/session-flow:recall` reports what past sessions tried on a topic.** It resolves `transcript_scope` (default `worktree`, read the same way as find-handoff), lists directories with `scripts/transcript_dirs.sh`, and scans them with the new `skills/recall/scripts/recall_scan.py`: literal, case-insensitive terms, records read through `transcript_reader.py`, every snippet redacted through audit-sessions' `redact.py` before it prints, at most 240 characters a snippet, 10 matches a session and 200 a run, `scanned:` and `capped:` lines on stderr, exit 1 with nothing printed when redaction fails closed and 2 on a missing directory. Subagents condense each matching session from those redacted lines only. It adds reverted commits from git, closed unmerged pull requests through `gh`, and open items through `/work-items:track` when available, and reports Tried, Kept, Dropped or reverted, and Still open in chat, opening with the scope it searched; it widens to the repository's other worktrees on no match and asks before reading other projects. `/session-flow:orient` names recall in a Skip clause; `prerequisites.json` adds `skill:recall` to the `python3` and `gh` rows and a new optional `git` row; the plugin gains its first plugin-level eval suite (`evals/`, three recall cases).
- **`/session-flow:find-handoff` scans transcripts by scope (`transcript_scope`, default `worktree`).** The scan starts with this worktree's project directories, widens on a miss to the repository's other worktrees, and asks before reading any other project's transcripts; an unattended run reports the miss instead. `repo` starts with every worktree; `all` widens to every project without asking. The new `scripts/transcript_dirs.sh --scope <worktree|repo|all>` maps a scope to directories: it reads the store under `CLAUDE_CONFIG_DIR` (no longer a fixed home path), honors `CLAUDE_CODE_PROJECT_DIR_NAME`, handles Windows paths through `cygpath`, and keeps a directory whose name only extends a worktree's (a subdirectory session, a hashed long name) when the `cwd` its newest transcript records lies under that worktree, read through the new `transcript_reader.first_cwd`. Without Python 3.10+ it lists exact-name matches only and prints one `gap:` line. The setting is a new user config option and a `transcript_scope` key in `docs/conventions/session-flow.yaml` (schema `schemas/session-flow.schema.json`); unlike the other keys, the narrower layer wins and an unset user option counts as `worktree`, so a repository can narrow the scan but never widen it. A candidate the marker grep cannot settle is read by a subagent that returns only a timeline of handoff markers, never raw transcript text. `prerequisites.json` declares Python 3 as optional for find-handoff.
- **`/session-flow:handoff` can make one local WIP commit when you ask to pause (`wip_commit`, default off).** Only a handoff started by the user's own pause request in the session commits; one another skill invokes (keep-going at a usage limit), one a hook or context measurement suggests, a phase-boundary handoff and a run under `orchestrator` commit authority never do. The commit stages only the tracked files the work changed (`git add -u -- <path>...`) under a `chore(wip): <one-line state>` subject with every hook running, and is never pushed. It is refused, with the reason in the save-point, during a merge, rebase, cherry-pick or revert, on a detached HEAD, on the default branch (or when origin has no HEAD), over a partially staged path, and when a path outside the work holds staged changes. A rejecting hook leaves the work uncommitted and the save-point quotes it. The save-point records the SHA under "Side effects already applied" and the untracked paths under "File roles in this work". The setting is a new user config option and a `wip_commit` key in `docs/conventions/session-flow.yaml` (schema `schemas/session-flow.schema.json`), which wins; only an unquoted `true` or `false` is valid. `/session-flow:setup apply` validates and writes the boolean key and refuses a quoted one.
- **`/session-flow:orchestrate` gains measurement, liveness, landing, gap and sampled-brief rules, and a `worker_continuation` setting.** Imperative 2: a measuring worker gets exact commits and a sampling method and returns both, or its numbers are not evidence. Imperative 4: liveness covers writing workers only and is read from side effects, never by messaging the worker; a writing worker past its stated runtime with none is stopped and respawned with consolidated scope; resume messages restate the scope fence, and an interrupted worker is respawned; each verified unit lands as a local commit at once, with no budget cutoff. The Discipline line enters an item whose return lacks a required field as a gap, never a pass, unless a single consolidated-scope respawn supplies the field. Tiered delegation checks one sampled brief per wave beside the wave. `worker_continuation` (`resume` default, or `respawn`) is read only in the priming addendum, per user from the new user config option and per repository from `docs/conventions/session-flow.yaml` (schema `schemas/session-flow.schema.json`), which wins; an invalid value is named and its layer dropped, so a valid higher layer still wins, else the default `resume`, never a lower layer's value. Settings page: `reference/config.md`.
- **`/session-flow:setup apply` writes `docs/conventions/session-flow.yaml`.** Setup was check-only; it now owns that one tracked file. `apply` checks every value against `schemas/session-flow.schema.json`, refuses a key given twice, validates the existing file first and overwrites only a value out of the list, empty or null (a repeated or unknown key, a map or list in block or flow form, or an empty quoted string is refused with the file untouched), validates the whole result before writing, refuses an invalid value or key, refuses a symlink, a hard-linked target and a `docs/conventions` resolving outside the repository, writes through a temp file renamed into place, and prints the diff and waits for the operator's yes before changing a file that exists. `check` validates the file and reports a problem as WARN. Observer settings are still reported only, never written.
- **`/session-flow:audit-sessions style` finds preferences you repeat across sessions.** The new `sweep.py --excerpts` reads only the store and prints one JSON line per stored typed-turn excerpt (`project`, `session`, `started`, `excerpt`) inside `--since` and `--scope`; a record collected while redaction failed closed adds none and makes the exit 1. The pass takes `--scope` explicitly and states it, reads since the target file's last edit, keeps a preference only when two or more sessions show it, shows each one's projects and excerpts, and hands each preference the user confirms to `/session-flow:retro codify` with a user-scope target (user `CLAUDE.md`, a user rule or an output style), never a repository file.
- **`/session-flow:retro` session mode keeps only durable findings and fixes placement first.** Phase 3 keeps a finding only when it will hold in six months, is specific and would change a decision, and drops SHAs and one-off facts; Phase 4 proposes moving or rewording guidance that existed but did not fire before proposing a new rule.
- **`/session-flow:keep-going` retries by failure mode and names a verdict on another agent's trail.** A restart is shaped by why the work died, at most two retries, then the item is abandoned and the work replanned; work whose session is gone is found by its branch, PR or worktree, not an agent id; resuming another agent's trail names one of continue, ship the finished recommendation, ratify or restart, and the report lists what was inherited versus redone.
- **The enforcement ladder ships with `/session-flow:retro`.** A generated copy of the enforcement-ladder convention sits at `skills/retro/reference/enforcement-ladder.md`: the strongest-first rung list and codify's selection rule, for routing a repeated correction to a rung.
- **`/session-flow:retro codify` picks a lesson's rung before its place, and mines review comments.** A Strength step reads the ladder copy: a lesson a check could assert goes to a review-findings file under `<memory_dir>/codify/<branch-slug>/`, listed in the approval table with an offer of `/review:audit-enforceability`; an `invalid-state` lesson goes to `/architecture:improve` or `/planning:design`; a tool-call or commit-time lesson to `/harness-config:audit-automation-gaps hooks`; a judgment lesson to `CLAUDE.md` or a rules file, or to `REVIEW.md` when it binds review only. `codify reviews` runs the new `skills/retro/scripts/fetch-review-comments.sh`, which reads the last N merged PRs' review bodies and inline comments, keeps comments by the repository's owners, members and collaborators that are not replies or by the PR author and bot comments whose line changed later in the PR (a resolved thread alone does not count), and prints JSON lines capped at 64 KB; bodies are handled as untrusted data, and only a lesson cited in two or more PRs is routed. Two settings, per user in the new user config options and per repository in `docs/conventions/session-flow.yaml`, which wins: `encode_policy` (`promote-when-must-hold` default, or `strongest-first`) and `review_mining_prs` (integer 2-200, default 20). `/session-flow:setup apply` validates and writes both; an integer key refuses a quoted number. Session mode and `running-retro` route a repeated correction through the Strength step. `gh` and `jq` are declared for `skill:retro`.
- **`/session-flow:orchestrate` says where workers run.** Imperative 4 states that a worker runs where its parent session runs and that cloud placement is chosen per work item by the execution-target contract (`docs/conventions/execution-target/README.md`).

- `/session-flow:audit-sessions` knows the eleven record types current Claude Code versions write, so drift runs stop reporting them as `unknown-record-type`. `ai-title` feeds a new `link_keys.ai_title` (the generated session title, redacted and governed by `audit_sessions_excerpt_chars` like the custom title); `atis-latch`, `mode`, `bridge-session`, `relocated`, `file-history-delta`, `cost-state`, `fork-context-ref`, `frame-link`, `artifact-comment-monitor` and `artifact-autoreact-ledger` are recognized and skipped, so they feed no metric.

### Changed

- `sweep.py` exits 3, not 2, when no store exists under the data directory, so a consumer can tell "never collected here" from a broken store. Exit 3 writes nothing.

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- **Shared `parse-concern-value.sh` synced, with its parser `yaml-subset.awk` beside it in `skills/retro/scripts/`.** The reader takes dotted keys, `--list`, stdin (`-`), a validated `--ref` and `--strict`; every existing root-key read resolves as before, and a file the parser rejects now yields the fallback with one stderr line.
- **`/session-flow:handoff` and the save-point engine word the purpose argument and the link-don't-copy rule in their own terms.** Both no longer share phrasing with the upstream handoff skill. Behavior is unchanged.
- **Reworded keep-going, recall and retro text in our own words.** The keep-going retry and trail-verdict rules, recall's condensing and report steps, retro's review lenses, durable-finding test and placement-first rule, the README summary and their eval cases now share no phrasing or structure with the upstream skills. Behavior is unchanged.
- **`/session-flow:recall` finds unmerged closed pull requests through `/source-control:pull-request list`.** It runs one closed-state search per word and keeps rows with no merge commit; when that skill is not available or the read fails, the report says the source was skipped.
- **Reworded keep-going's trail check and its README summary in our own words.** The trail section is now a check the reader runs with the verdict table carrying the report entries, and the README lists the three situations keep-going handles. Behavior is unchanged.
- `/session-flow:workflow`'s design stage names the ADR admission test's checks as costly to undo, not obvious from the code, and chosen over a live alternative, matching the planning skills. The rule is unchanged.
- Reworded the README's keep-going special cases in our own words, as a table keyed by situation in the order keep-going reaches them. The verdicts, the two-retry rule and finding work by branch are unchanged.

- Restated upstream specifics (skill-listing drop order, plugin data dir layout, native command descriptions and version notes, background-session inheritance, auto-mode categories, MCP transports, the Read tool cap) are replaced with pointer records to the exact live docs section, each with an as-of date and recheck trigger. The `native-*` reference files move to the `Decision | Pointer | As of | Recheck when` table.

### Fixed

- **`retro codify reviews` reads the last merged pull requests by merge time**: `fetch-review-comments.sh` lists three times `--prs` merged PRs by most recent update and keeps the ones merged last, where `gh pr list` alone ordered them by creation date.
- **The `transcript_scope` setting names `/session-flow:recall` beside find-handoff** in the repository schema and in `/session-flow:setup`, since both skills read it.
- **`/session-flow:setup check` prints its repository-settings lines with `PASS` and `WARN` prefixes**, as the skill's table reads them; the setup script now uses the shared library's report instead of its own unprefixed copy.
- **`sweep.py --excerpts` leaves out automated sessions**, as the metrics already did, so a headless or SDK run's turns are never read as a preference you repeat.
- **`scripts/transcript_dirs.sh` names a non-ASCII project directory as Claude Code does**: one `-` per UTF-16 code unit (`/srv/José/r` is `-srv-Jos--r`, an emoji is `--`), where it wrote one `-` per UTF-8 byte and so missed those directories.
- **The shared `yaml-subset.awk` parser trims trailing blanks and strips trailing comments (a `#` after a space) in one pass**, where two regexes rescanned a long run of spaces from every start; a 200,000-space line now parses in well under a second with the same records.
- **`scripts/fetch-docs.sh` runs its address check and interpreter probe with `python -I`**, so a module planted in the working directory (an `ipaddress.py`, say) is never imported by the `--public-only` check.
- **`scripts/transcript_dirs.sh` and the Python probe run inline Python with `-I`**, so a `json.py` planted in the working directory is never imported in place of the standard library.
- **`/session-flow:orchestrate` no longer reads an empty `worker_continuation:` in `docs/conventions/session-flow.yaml` as unset.** It reads the key with `parse-concern-value.sh --strict` and a key-presence check, so a present-but-empty or non-scalar value, or a file the parser rejects, is named and the repository layer dropped, resolving the default `resume`, never the lower user option. A new eval covers the empty value. `scripts/transcript_dirs.test.sh` now runs its cases on Git Bash, MSYS2 and Cygwin instead of skipping: there the expected names start from the temp dir's `cygpath -w` form and the script runs through the native `cygpath`; on Linux and macOS a failing stub shadows any `cygpath` on PATH for the POSIX cases. The `transcript_scope` option description names `/session-flow:recall` beside find-handoff, and the `--check` key list in `reference/config.md` and the setup skill's key lists include `retro_lenses`.
- **`/session-flow:setup` runs the shared `lib/setup-apply.mjs`.** A key the schema does not list in `docs/conventions/session-flow.yaml` is named in one line and ignored: `--check` still prints the valid keys (exit 1), and `apply` writes beside it and keeps its line as written; such a key set twice or holding a map or list is still refused. A symlinked `--root` is resolved first and every path check applies to the resolved directory, `apply` and `--check` now refuse a root that is `$HOME` or an ancestor of it, a CRLF file is written back with CRLF (one mixing CRLF and LF is refused), and the shared parser now refuses a tab indent and an unquoted colon followed by a space in a value (`key: a: b`). Its key-line and comment scans run in time linear in the line length, where two regexes backtracked quadratically on a long run of spaces.

- The handoff gotchas no longer claim the scheduled-tasks page says a fresh conversation clears every session task; the re-arm rule now checks which loops came back before re-arming, so a loop a resume restored is not scheduled twice, and points at the live Limitations section. The gather reference cites the final probe comment on the `$`-expansion guard and stops saying bare `$HOME` is the only form that passes. The save-point record and refusal message stop labeling the Remote Control bridge id with a stale form, and the hop-chain harness comment keeps the `dontAsk` regression as our own observation on CLI 2.1.260. The handoff gotchas attribute the start-of-message command rule to the live Commands page instead of calling it ours.

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- `/session-flow:handoff` settles in-flight work before writing the save-point: it waits for a still-running subagent whose result the handoff depends on, hands off independent work recorded in Environment as before, and asks the user to wait, cancel, or record stuck dependent work as in flight, so a late result no longer leaves the file stale.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.55.1] - 2026-10-11

### Changed

- **Shared `exec-bash.mjs` launcher synced; no change to this plugin's hooks.** The launcher gains `--run-if-any-set`, `--run-if-settings-mention`, `--skip-unless-marker` and `--marker-root`, which the autonomy and disk-hygiene Stop rows use to skip starting bash on a turn where their script would exit at once.

## [0.55.0] - 2026-10-11

### Added

- `/session-flow:workflow continue` offers a cloud session as advice when the next chunk of work fits one, pointing at the upstream local-versus-cloud criteria and noting which account a cloud session draws on. The new `cloud_route` option (`offer` by default, or `off`) controls the suggestion.
- `/session-flow:continue-in-background --cloud` launches a cloud session with `claude --cloud` under the same explicit-request gate, after checking the tree is clean and the fetched branch matches its remote, and reports the teleport and follow-up commands. A plan-backed continuation launches through the prompt-only path with the committed plan's repo-relative path; it passes `--effort` like the `--bg` launch, falling back to advising `/effort` in the session if the CLI rejects the flag.

### Changed

- The `Brain Fried` output style now matches the built-in styles in the `/config` picker: its
  name is title case and its description says what Claude does. The saved `outputStyle` value
  is case-sensitive, so if you had selected `Brain fried`, select `Brain Fried` again in
  `/config` or with `/output-style`; until then the session falls back to the default style.

### Removed

- `/session-flow:orchestrate` no longer tells a session to treat unobservable rate-limit headroom as thin and start fan-out narrow; imperative 7 keeps only "do not invent window percentages" and the backoff on real rate-limit errors (#7135).

## [0.54.0] - 2026-10-11

### Added

- `observer_analysis_effort` sets the effort level of the observer's post-session analysis run,
  passed as `--effort` (default `medium`). The run also pins `CLAUDE_CODE_EFFORT_LEVEL` to that
  level through `--settings`, because the variable overrides `--effort` and a settings file's `env`
  would otherwise re-apply it
  ([env-vars precedence](https://code.claude.com/docs/en/env-vars#precedence)).
- The observer scripts read the model and effort defaults from `plugin.json` `userConfig` instead
  of repeating them.

### Changed

- orchestrate: the priming addendum now treats the session effort as what a spawn runs at only when it passes no `effort` and its agent pins none, and says to pass the level on a non-fork spawn of an unpinned agent and to omit it on a pinned one.

- `/session-flow:audit-friction` fact-checks the selected claims with `/discipline:do-your-research tiered`, the fan-out tier that replaced the retired `/discipline:do-your-research-deep`.

- The observer analysis model (`observer_analysis_model`) now defaults to `claude-opus-5-5`
  instead of `claude-haiku-4-5`, which Anthropic may retire as early as 2026-10-15
  ([model deprecations](https://platform.claude.com/docs/en/about-claude/model-deprecations)).
  It was chosen for faithful findings: in a four-session local pilot against Haiku 5.5 and
  Sonnet 5.5, Opus 5.5 at medium effort missed the fewest important findings and invented the
  fewest events.

- **`/session-flow:retro` routes check-worthy findings to the skills that own checks.** The catalog gains an Owner skills table: mechanical mistakes go to `/review:audit-enforceability`, missing automation to `/harness-config:audit-automation-gaps`, instruction findings to `/harness-config:audit-instructions` and `/harness-config:unhobble`, token-heavy CLI output to `/developer-experience:build-cli`, and agent-doc findings to `/docs-hygiene:write-for-agents`, each named only when installed. Retro proposes a check, never adopts one: on the first occurrence of a policy-class mistake (irreversible, public, security) and on a repeat for a behavior correction, and no check is a valid outcome. Codify mode now points at the same table, and the placement tree no longer sends enforcement gaps to prose.

- `/session-flow:clean-stop` no longer names `gh`: a branch with no issue in its name gets its PR from the forge's own tooling, and `/source-control:pull-request create` is used when it can run unattended with the linkage decision passed in.

### Fixed

- **`/session-flow:handoff` no longer requires task tools the session may not have.** The handoff mandated a live `TaskList` call and `TaskCreate`/`TaskUpdate` recreate lines, but current models do not get the task-tracking tools by default, so the save-point failed or improvised on them. It now branches on whether the tools are present in the session: with them it captures the live list as before; with `TodoWrite` in their place (`CLAUDE_CODE_ENABLE_TASKS=0`) it captures the latest `TodoWrite` list; with neither it writes a line saying so and points at the workflow checklist or plan it already keeps. A resuming session without the tools reads the recorded list instead of running the recreate calls. The position panel's task-list rung falls through the same way.
- **`/session-flow:workflow` tracks stages without the task tools.** Stage tracking used `TaskCreate` unconditionally; it now does so only when the tools are present, keeps the stage list in `TodoWrite` when that replaces them, and otherwise uses the `workflow-checklist.md` file (or the plan that replaces it) as the tracker.

- The analysis run now counts as failed, keeping the observations and writing nothing to the
  ledger, when its output is not JSON, its `terminal_reason` is present and not `completed`, its
  `subtype` is not `success`, or it reports any `permission_denials`. Non-JSON output was
  previously written to the ledger as findings.

## [0.53.0] - 2026-10-10

### Changed

- `/session-flow:workflow` adds a quick-change on-ramp: a change whose diff is quick to review and cheap to retry enters at implement and is aligned on its diff, returning to the interview if the diff is not quick to review; a diff that adds types, public contracts or module boundaries is not cheap to retry and takes the full path. New work whose diff fails either test starts at the contract interview (after the PRD when its trigger holds), with explore and research as detours it triggers, and that fresh-start suggestion takes precedence over the earlier-stage tie-break. A too-big, foggy effort reaches wayfinding only as an escalation from that interview. The design and contract skip rules now govern the full path only. Position detection places a session that began at an entry skill (explore, research, blindspot, brainstorm, debug, triage, an interview) on the ladder from its evidence.

## [0.52.0] - 2026-10-10

### Changed

- `/session-flow:workflow`'s continuation router makes `/compact` the default within a phase or activity and lets it repeat; an already-compacted session no longer routes to a handoff for that reason.
- Switching to unrelated work hands off when anything carries over and plain `/clear`s when nothing does.

## [0.51.1] - 2026-10-10

### Fixed

- The shared docs cache detects GNU `mv` from a here-string instead of `mv --version | grep -q GNU`. Under `pipefail` an early `grep -q` exit can break the pipe and fail the check, so a GNU `mv` was taken for a non-GNU one and directory renames took the check-and-undo fallback.

## [0.51.0] - 2026-10-09

### Added

- **`/session-flow:audit-friction`**: audits permission and autonomy friction across this machine's sessions (last 7 days by default; `--since`, `--until`, `--days`, `--project`, `--session`, `--source <dir>`). `friction.py mine` aggregates a window, `cause` maps each denial and approved prompt to the permission rules that could match it, `estimate` sizes the `consequential` (default), `full` and `probes` verification modes with agent counts and token and wall-clock ranges, and `diff` compares a later window with a saved baseline. Agents classify the friction into five classes, plan and verify the fixes; the run ends in one decision brief, user-run scripts for edits auto mode blocks, and a PR-draft list. It ships a default decision policy (#6691).

### Changed

- **audit-sessions records per-event friction.** Each stored session record gains a `friction` block: every classifier, hook and rule denial (with the classifier category or hook name), approved permission prompt, ask, hand-off, `!` command, correction and interrupt, with the command shape and every stored string redacted, plus tool-wait, polling, CI-wait and merge-conflict counts. The collector's code changed, so the next collect re-reads every transcript once. The sweep's `permission` lens now suggests `/session-flow:audit-friction`.
- **The shared transcript reader parses permission outcomes**: `permission_event` for a transcript's tool results and `permission_denials` for a stream-json `result` record, which it now counts as a known record type.

## [0.50.0] - 2026-10-08

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

- **`retro` verifies capability claims through the shared docs lookup ([#6494](https://github.com/melodic-software/claude-code-plugins/issues/6494)).** The ecosystem-improvement catalog's research rule now reads a docs page with `scripts/fetch-docs.sh --cache` and a `docs-cache.sh slice`, `--max-age 0` when a recommendation rests on a feature being absent; WebSearch only finds the page, and WebFetch is the fallback only when the manifest records the page unread for `curl-missing` or no manifest was written.
- The plugin carries the synced lookup: `scripts/fetch-docs.sh`, `scripts/docs-cache.sh`, `scripts/html2md.py` and `reference/docs-lookup-procedure.md`. `prerequisites.json` declares `curl` and `python3` as optional for `retro` and adds `retro` to the `jq` entry.

- **The docs lookup procedure no longer asks for a coverage check before answering
  ([#6501](https://github.com/melodic-software/claude-code-plugins/issues/6501)).** The step that
  sliced extra sections for each uncovered part of the question is removed from
  `reference/docs-lookup-procedure.md`: its re-measure in
  [#6538](https://github.com/melodic-software/claude-code-plugins/pull/6538) used more bytes than
  its pre-registered cost limit allowed.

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

### Security

- `scripts/fetch-docs.sh` runs curl with `-q`, so a `~/.curlrc` option such as `insecure` or
  `proxy` no longer reaches its requests, and takes `--public-only`, which refuses a host that
  resolves to a non-global address and pins the request to the checked one
  ([#6488](https://github.com/melodic-software/claude-code-plugins/issues/6488),
  [#6486](https://github.com/melodic-software/claude-code-plugins/issues/6486)).

## [0.49.1] - 2026-10-04

### Changed

- The SessionStart node-notice rows now match `startup|resume|clear|fork`, so a compaction no longer starts them; the session and its notice latches survive a compaction, so a re-fire printed nothing (#6251).
- The shared `exec-bash.mjs` launcher copy gains the `--skip-if-all-false` and `--skip-unless-stdin-contains` flags; no row in this plugin uses them (#6252, #6253).
- `/session-flow:audit-sessions` re-collects the transcript store only when the collector inputs have changed (#6257).

## [0.49.0] - 2026-10-04

### Changed

- **The workflow ladder gains a Design stage plus conditional PRD and Decompose stages ([#6278](https://github.com/melodic-software/claude-code-plugins/issues/6278)).** Stages now run explore, research, PRD, contract, design, plan, decompose, implement, test, review, verify, then ship and an optional retro, each new stage with its trigger and skip conditions. The stage definitions, checklist template, spec-first table, quick-retro table, and README match the renumbered ladder. A conditional stage whose trigger does not hold is marked SKIPPED on its checklist box, so the leftover-checklist sweep does not read it as unfinished.

## [0.48.10] - 2026-10-04

### Changed

- **Shared hook notice text ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)).** The SessionStart notice for a missing node goes to the user only, in one shorter line. The jq `degrade` text in `prerequisites.json` no longer says the skip lasts the session or that the hook says so once.

## [0.48.9] - 2026-10-04

### Changed

- The shipped recommendation-basis contract (`context/recommendation-basis.md`) follows the convention's 2.0.0 grounding bar: a design pattern is grounded in the canonical source that defines it, not in how popular it is; recency never discounts a canonical pattern definition; and a pattern found in a template, sample, or popular repository is checked against the principle it claims to serve.

## [0.48.8] - 2026-10-04

### Changed

- **Upstream plugin doc links repointed to the split `plugins/` pages ([#5962](https://github.com/melodic-software/claude-code-plugins/issues/5962)).** The README options block now links `plugins/cli-reference#plugin-install` for the `--config` flag, since the old `plugins-reference` page no longer carries that section, and `plugins/manifest-reference#user-configuration` for the `userConfig` schema.

## [0.48.7] - 2026-10-03

### Changed

- **Rate-limit and zone lookups name the guards' pull tools.** `/session-flow:orchestrate` names rate-limits's mod as the snapshot writer and `mcp__rate-limits__status` as a source; headroom counts as unobservable whenever no live reading is obtainable (mods off, the guard not installed, the tool's registration refused by policy, or a tool answer with no windows), no longer in every cloud or headless session. `/session-flow:workflow` and `/session-flow:keep-going` look up the zone word with `mcp__context-usage__status` or the snapshot, and `/session-flow:keep-going` reads live `rate_limits` through `mcp__rate-limits__status`.

## [0.48.6] - 2026-10-04

### Fixed

- **`/session-flow:audit-sessions` takes its medians and findings over interactive sessions only ([#6076](https://github.com/melodic-software/claude-code-plugins/issues/6076)).**
  Each store record now carries the transcript's `entrypoint` values in `entrypoints`, or `["unknown"]`. Sweep sets aside a session whose entrypoints are all headless or Agent SDK ones (`sdk-cli`, `sdk-ts`, `sdk-py`), says how many in the report, and keeps a session with no known entrypoint, counted as unclassified; drift still reads every record. A new canary, `key_path:user:entrypoint`, withholds the four metrics whose medians automated sessions were measured to move if Claude Code stops writing the key.
- **One interrupt in a session is no longer a `tools.interrupts` finding.** The threshold is now 1, so a session needs two.
- **Claude Desktop prompts count as typed turns.** Desktop writes the person's prompts with `promptSource: sdk`, which the shared transcript reader rejected. A record whose `origin.kind` is `human` now counts whatever its `promptSource`, after one leading `<system-reminder>` block is dropped; `/session-flow:retro` counts them too. CLI records count as before.
- **A transcript Claude Code set aside as `<session>.orphaned-*.jsonl` is no longer collected as a second session.** Collect skips it and reports the count in `skipped_orphaned`, and deletes a record an earlier version stored for one, even when the transcript is gone, reporting the count in `purged_orphaned`.

## [0.48.5] - 2026-10-04

### Fixed

- **The private key, JWT, connection-string and email redaction patterns no longer take seconds to minutes on adversarial text ([#5951](https://github.com/melodic-software/claude-code-plugins/issues/5951)).**
  The running-retro observer's ledger redaction and the `save_point.py` secret-shape scan re-scanned an unbounded run from every start position, so a long line with no `.`, `://` or `@`, or a repeated private key header, was quadratic. The JWT header is now capped at 512 characters, the URL scheme at 64, and the email local part and domain at the RFC 5321 limits of 64 and 255. The observer's private key body now stops at the next `-----BEGIN` and at 16384 characters, over twice the size of an 8192-bit RSA key.
  Every realistic key, token, connection string and address is still redacted. A JWT whose header runs past the cap, as with an embedded `x5c` certificate chain, matches a linear fallback instead: the observer redacts the whole token, payload and signature included, and `save_point.py` still flags it, and the same holds for a `ghs_<APPID>_<JWT>` GitHub token.

## [0.48.4] - 2026-10-03

### Fixed

- **The `SessionStart` node-notice row no longer runs `powershell` on Linux.** It stopped at `${BASH_VERSION:+exit}`, which only bash sets; Claude Code runs hooks with `/bin/sh`, which is dash on Debian and Ubuntu (WSL included), so every session printed `powershell: not found`. The row now stops at `${PPID:+exit}`, which every POSIX shell sets.

## [0.48.3] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.48.2] - 2026-10-03

### Changed

- `scripts/save_point.test.sh` and `skills/audit-sessions/scripts/audit-sessions.test.sh` declare the files they read without naming them in `# test-scope:` headers, so CI's test selection runs them when one of those files changes. Nothing the plugin runs changed.

## [0.48.1] - 2026-10-03

### Fixed

- **`save_point.py` outside a git work tree no longer writes save-points into another plugin's data
  directory.** Another plugin's SessionStart hook can export its own data directory as
  `CLAUDE_PLUGIN_DATA` for every Bash call, and `new` and `memory-root` then resolved
  `<that dir>/artifacts`. An inherited value is now used only when it names session-flow;
  otherwise the data directory is derived from the script's installed cache path, as it already
  was when the variable was unset.

## [0.48.0] - 2026-10-03

### Added

- A `SessionStart` hook row reports a missing `node` once per session, on both hook channels, and works on Windows without Git Bash. The notice names `/session-flow:check`. The row is shared across plugins, so a session with several of them sees one notice.
- `lib/prerequisites.mjs`, `lib/prerequisites.sh` and `lib/prerequisites.ps1`, the generated copies of the shared prerequisites checker and its `node-notice` stubs.

## [0.47.4] - 2026-10-02

### Changed

- **Shared `exec-bash.mjs`, `parse-concern-value.sh` synced ([#5837](https://github.com/melodic-software/claude-code-plugins/issues/5837)); no change to this plugin's hooks and skills.**
  Each is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copies.

## [0.47.3] - 2026-10-03

### Fixed

- `audit-sessions sweep --format md` lists each drift change by class and key path under the counts line (vanished, new, canary-lost, unknown-record-type). The counts stay. A model other than the all-models bucket is named on the same bullet. A backtick or line break in a key or model stays inside one code span, so transcript text cannot open a new bullet or heading. The JSON report carries the same `changes` list ([#6001](https://github.com/melodic-software/claude-code-plugins/issues/6001)).

## [0.47.2] - 2026-10-03

### Changed

- `prerequisites.json` is converted to the schema `docs/conventions/prerequisites/` owns: a `requires` list whose entries carry `id`, `kind`, `need`, `for`, `detect`, `degrade`, `install` and `check`, in place of the retired `tools` list ([#5840](https://github.com/melodic-software/claude-code-plugins/issues/5840)). The plugin now ships the shared checker, `lib/prerequisites.mjs` with its `lib/prerequisites.sh` and `lib/prerequisites.ps1` stubs, generated from the repository's canonical copy.

## [0.47.1] - 2026-10-03

### Changed

- Cross-plugin routing to plugins that now install disabled says "enabled" where it said "installed": an installed but disabled plugin exposes no skills ([#5934](https://github.com/melodic-software/claude-code-plugins/issues/5934)).

## [0.47.0] - 2026-10-03

### Changed

- **`orchestrate` keeps code and verify work off the lower effort tier.** Work that changes code,
  verifies a change, or is likely to hit edge cases takes its level from model-config's effort
  table, never below medium, even when the rest of a fan-out runs cheaper.

## [0.46.2] - 2026-10-03

### Fixed

- The running-retro observer's ledger redaction and the save-point validator's secret-shape scan
  match GitHub App installation tokens in the `ghs_<APPID>_<JWT>` format GitHub rolls out from
  2026-04-27, whose JWT header starts `eyJ`. The old pattern stopped at the `_` after the app ID,
  so such a token was neither redacted nor warned about.

## [0.46.1] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.
- The `find-handoff` skill description no longer contains angle brackets: placeholders such as `<X>` are now uppercase words. The Agent Skills spec forbids XML tags in a description, and claude.ai strips them.

## [0.46.0] - 2026-10-02

### Added

- **`audit-sessions` skill.** Collects every session transcript on the machine into a durable local
  store under the plugin data directory (one record per session, incremental, redacted excerpts of
  short typed turns only), then sweeps the store for sessions over this machine's own thresholds
  and routes each finding to the skill that would act on it. It never applies a finding. A drift
  check compares the transcript format across Claude Code versions and marks a metric unavailable
  when a field it reads disappears.
- **One shared transcript reader**, `scripts/transcript_reader.py`, used by `audit-sessions` and
  `retro`'s parser.
- **Five `audit_sessions_*` options**: store retention (default 180 days), excerpt length, the
  short-turn word limit, and the two drift-check bounds.
- `retro` names `/session-flow:audit-sessions sweep` as its next step.

### Fixed

- **`retro` no longer roughly doubles token counts or counts injected records as human
  messages** (#5818). A message streamed as several transcript records is now counted once, and
  `human_messages` counts only turns the person typed, not slash-command output, task
  notifications, peer-session messages, interrupts or meta records. Field names, the output shape,
  the CLI forms and exit codes are unchanged. **One-time step in retro trend history:** token and
  human-message numbers from this version on are lower than earlier retros' for the same kind of
  session; compare across that step with care.
- **`retro`'s parser reports a transcript line that is valid JSON but not an object** as a parse
  error instead of skipping it silently.

## [0.45.0] - 2026-10-02

### Added

- **`workflow` advises an effort level per stage.** Each stage names its kind of work, and the
  skill matches it to a row of model-config's "Choose an effort level" table, naming the level and
  the matched text. Code-changing and verifying stages are never advised below medium. The
  continuation router adds the advice when the next stage's level differs from the current one. It
  only advises; the user sets the level with `/effort`. When the page cannot be read, it says so
  and advises no level.
- **`continue-in-background` passes an explicit `--effort`** for resumed verify work and any
  unattended task, since a background session does not inherit the level. It picks the level from
  the same table and names it in the launch report; when the page cannot be read, it passes none
  and says the session starts at its default.

## [0.44.7] - 2026-10-02

### Changed

- **`retro`'s transcript parser keeps `MultiEdit` on purpose.** The file-modifying tool set still
  lists it, now with a pointer record to the permissions page, because transcripts recorded by older
  Claude Code versions carry the call.
- **`workflow`'s continuation router routes by task.** The related next task compacts with a focus
  (`/compact <focus>`, typed by the user); work for a different task, disposable context and two
  failed corrections on one issue clear; work leaving the session, a finished spec or plan moving into execution, and an
  already-compacted attended run that is degrading hand off. A timing rule routes before a break so
  the move lands before the prompt cache expires, and a same-task boundary list names which stage
  changes stay in one session. Compaction is no longer the last resort, and the workflow's
  spec-first mode row no longer says it clears between stages. New workflow evals cover each route,
  and the router's zone examples use context-usage's own zone words.
- **`handoff`, `keep-going`, spec-first and `retro` point at the continuation router.** The handoff
  skill's window-depth section becomes "Handoff or compaction: route by task", a pointer to the
  router; a handoff the model elects on its own walks the router first and writes nothing when it
  routes elsewhere, while a user's explicit `/session-flow:handoff` still writes. `keep-going`
  routes a degraded-zone continuation with `/session-flow:workflow continue`. Spec-first no longer
  clears between every stage or reaches for a handoff mid-stage; each boundary is routed. The retro
  efficiency check asks whether each continuation followed the router instead of treating a
  compaction as a missed handoff. `handoff` and `keep-going` gain a `## Next` section, and a new
  handoff eval covers the model-elected same-task case.

## [0.44.6] - 2026-10-02

### Changed

- **`orchestrate`'s priming addendum points at model and effort routing.** One sentence sends the
  workflow-or-subagents choice and each spawn's model and effort to `/multi-agent:assess` and
  `/multi-agent:route` when they resolve, else to the subagents page's "Choose a model" section,
  with an as-of date and recheck trigger. `context/sources.md` records it. Imperative 7 and the
  export modes are unchanged.

## [0.44.5] - 2026-10-02

### Changed

- Observer option titles and descriptions follow the plugin option naming convention
  (`docs/conventions/plugin-option-naming/`): the "Observer:" colon prefix becomes plain leading
  words, descriptions are 300 characters or fewer in plain text and name their defaults, and the
  cut detail moves to the README's "Option details". No key, type, or default changes.

## [0.44.4] - 2026-10-02

### Changed

- **`handoff`, `keep-going` and `orchestrate` state their upstream-derived rules as decisions plus
  pointers.** The fresh-window continuation rule, the resume-subagents note and the `/export`
  suggestion (backed by our own probes) each carry a pointer to the exact section, an as-of date
  and a recheck trigger. `orchestrate/context/sources.md` now lists, per imperative, the section
  that backs it instead of quoted and paraphrased page text, and the orchestrate gotchas follow the
  same shape.
- **`orchestrate` no longer gives non-work steps a self-check.** A step that is not the work gets
  no verifier. The workflow size anchor is re-derived (5 to 9 agents medium, 10 or more large, and
  read the size guideline in force), and the workflow-concurrency override is recorded.
- `keep-going`'s `/usage` link follows the docs site's new heading id.
- `orchestrate`'s delegation, spawn-spec and run-workers imperatives state our rules in our words:
  the multi-agent post's brief elements and research multiplier sit behind a correlate note, and
  the dispatch and reason guidance points at the Fable 5 guide's sections.

## [0.44.3] - 2026-10-02

### Fixed

- The `orchestrate` and `running-retro` argument hints use Claude Code's official bracket notation:
  each keeps alternatives inside brackets with an unspaced `|`.
- The `retro` and `workflow` argument hints use Claude Code's official bracket notation: each lists
  the actions the skill accepts.
- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action.

## [0.44.2] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.44.1] - 2026-10-01

### Changed

- Removed `reference/topic-docs.md` and its binding to the repository's topic-docs convention, which no longer exists. Plans, specs and findings live in the pull request body, the linked issue and the memory slice.
- **The fallback memory root moved from `<plugin data>/topic-docs` to `<plugin data>/artifacts`.** It applies outside a git work tree. Handoffs, ledgers and other files already under the old directory are no longer found and need moving by hand.
- **No session-flow skill or hook reads `memory_dir` from `.claude/topic-docs.yaml` any more.** `observer-arm.sh` always uses `<project>/.work`, so a consumer with another root arms the observer manually and resolves it in-session. The handoff, retro, running-retro and tidy-work skills take a root documented in `CLAUDE.md` or `.claude/rules/`, else `.work`.

## [0.44.0] - 2026-10-01

### Added

- **`check-usage-limit-reset.py --received <ISO-8601>`.** A limit message states only a clock time, so the reset resolves to the first occurrence at or after the time the message appeared. `/session-flow:keep-going` passes it. Without the flag the behavior is unchanged. A reset time inside a DST fall-back hour resolves to the earliest of its two instants at or after the message. `SKILL.md` tells the agent to read stderr on exit `2`, since a malformed `--received` also exits `2`.

## [0.43.1] - 2026-10-01

### Changed

- **`prerequisites.json` declares `node`.** The hooks run it, so `/claude-ops:prerequisites` now reports a missing `node` and names `/session-flow:check`, which probes it.

## [0.43.0] - 2026-10-01

### Added

- **`/session-flow:check` reads whether `jq` resolves for the observer hook.** The skill is model-invocable, read-only and never installs. A new `prerequisites.json` declares `jq` and points at it, so `/claude-ops:prerequisites` and the per-plugin check read the same list.

## [0.42.0] - 2026-10-01

### Fixed

- **A handoff chain no longer repeats per-hop lines in its cumulative sections** ([#5636](https://github.com/melodic-software/claude-code-plugins/issues/5636)). The constraints re-scan attestation now goes on a `Re-scan:` line in `## This session`, which is rewritten each hop, instead of a Constraints entry that every later hop copied forward. `validate` accepts one such line after the `did/left` line, `new` emits its slot, and attestation entries already carried in Constraints stay ordinary entries. `validate` also warns when a new cumulative entry duplicates a carried one (compared without the `[hN]` tag or `UNVERIFIED` prefix, ignoring spacing and case; the oldest tagged entry stays) and when a handoff file passes 300 lines, the margin under the Read tool's single-read cap. `UNVERIFIED (predecessor failed validation)` entries still do not expire; `reference/structure.md` says so.

## [0.41.2] - 2026-09-30

### Fixed

- **`find-handoff`, `retro` and `running-retro` spokes no longer cite bundled files through the literal plugin-root token.** The token is not substituted in a `context/` or `reference/` file, so the `save_point.py` and `parse_transcript.py` commands and the catalog path resolved to nothing. They now read `<plugin-root>/...`, links are relative, and `find-handoff` and `retro` gain a `## Spoke paths` section saying `<plugin-root>` is the plugin's root directory.

## [0.41.1] - 2026-09-30

### Changed

- Test-only: the suites remove their temporary directories on exit. No behavior change.

## [0.41.0] - 2026-09-29

### Added

- **`tidy-work` skill and `scripts/tidy_work.py`** ([#5222](https://github.com/melodic-software/claude-code-plugins/issues/5222)). `report` inventories the memory root (resolved from the concern file's `memory_dir`) and `~/.work` by age, size, and kind and marks what is in flight; `normalize` moves misplaced handoffs and running-retro ledgers into the standard layout; `clean` removes a stale known-kind item only when it names at least one issue or PR and every one is closed or merged; an item that names none is kept however old it is, and a slice or checklist, which has no attribution source, is never removed. Both mutating actions are dry runs listing exact paths until `--apply`, refuse paths outside the resolved roots, never modify content git tracks (a memory root without a `*` `.gitignore` is refused), and always keep unknown and in-flight items. Every action, `report` included, rejects a memory root that is the repository root and an existing one outside the repository without a `*` `.gitignore`, so a `memory_dir` pointing at an arbitrary directory is never walked. A handoff or running-retro file is that kind wherever it sits (the root, `handoffs/`, `running-retros/`), so `report` and `normalize` agree on it. A slice is in flight unless its `INDEX.md` status is `done`; an item with a `.git` file or directory under it (a clone or worktree) is in flight; a handoff or running retro that names an issue or PR that is not closed or merged is in flight; a handoff that is itself stale does not keep what it names; other skills' concern dirs are reported and kept. A top-level entry whose name carries exactly one issue or PR number (`lint-5371.log`, `measure-4608`) is `scratch`: `report` and the `clean` dry run show the issue or PR and its state, and `clean` removes it only once the issue is closed or the PR merged. A year-like number (1900 to 2099) counts only with a `pr`, `issue`, or `gh` prefix, so `backup-2026.tar` is not attributed. A name with no number or several is unknown and always kept. Opt-in only.

## [0.40.3] - 2026-09-30

### Changed

- **Boundary bullets for native commands no longer assert that the command ships with Claude
  Code.** The `/subtask`, `/fork` and `/background` bullet in `continue-in-background`, the
  `/recap` bullet in `orient` and the `/insights` bullet in `retro` keep the provenance class, what
  the command does and how it is invoked, in the native-references template form.

## [0.40.2] - 2026-09-29

### Changed

- **running-retro tests:** the `_short_id` determinism check carries `cant-fail-ok: determinism contract`, so the can't-fail scanner counts it as a deliberate exemption instead of a finding. Test-only.

## [0.40.1] - 2026-09-29

### Added

- **`orient` carries a Boundary section for the built-in `/recap` command.** It keeps the durable and off-thread briefing and offers the person-run `/recap` for a one-line conversation recap rather than invoking it.
- **`continue-in-background` carries a Boundary section for the built-in `/subtask`, `/fork`, and `/background` commands.** It keeps the save-point plus fresh `claude --bg` launch and offers the person-run native commands as alternatives or additions rather than invoking them.
- **`retro` carries a Boundary section for the built-in `/insights` command.** It keeps the single-session scored retrospective and offers the person-run `/insights` for a cross-session usage report rather than invoking it.

## [0.40.0] - 2026-09-29

### Changed

- **A new `/goal` arrives as its own railed region in the handoff resume prompt** ([#4337](https://github.com/melodic-software/claude-code-plugins/issues/4337)). When the user asked for a fresh goal, or a `/goal` is active in the producing session, `## Resume prompt` holds two railed regions, each with its own copy line: the goal region first (type `/goal` and a space, paste the condition, confirm the `◎ /goal active` indicator), then the resume region. The condition carries no leading `/goal`, ends with the `Read @` directive, and stays within the 4,000-character limit. With no goal the output is unchanged.
- **`save_point.py` emits, fills and validates the goal region.** The `goal-rearm` slot is replaced by `goal-first` and `goal-after`. `check` fails a `/goal` line between rails, a second goal region, a goal region without its copy line or `Read @` directive, and an over-limit condition.
- **`handoff`, `continue-in-background` and `find-handoff` follow the new contract.** The recoverable unit is the resume region, the goal region and every below-rail re-arm message, so `find-handoff` recovers a goal from a file or a transcript.

## [0.39.0] - 2026-09-29

### Added

- **The retro transcript parser emits `data.plugin_usage`** ([#3999](https://github.com/melodic-software/claude-code-plugins/issues/3999)): each plugin skill invoked in the session with a count, from the model's Skill tool calls and the operator's typed `/<plugin>:<skill>` commands. A multi-session run sums it into `aggregate.all_plugin_skills`. Hook events are not attributed to a plugin: a transcript records a plugin hook command unexpanded. Existing keys are unchanged.
- **`workflow` wrap-up offers `/plugin-quality:audit session`** in one line when the session invoked at least one plugin skill. The offer is presence-gated on `plugin-quality`; the run stays operator-gated.

## [0.38.29] - 2026-09-29

### Fixed

- **Shared launcher sync: `exec-bash.mjs` finds bash on `PATH`, runs through a symlinked path, and names the hook that did not run.** A launch failure prints one stderr line naming the script.

## [0.38.28] - 2026-09-29

### Fixed

- **The running-retro observer gates `--permission-prompts none` on Claude Code 2.1.259+** ([#4027](https://github.com/melodic-software/claude-code-plugins/issues/4027)). The version gate moved from `hop_chain.py` into `scripts/claude_cli.py`, which the observer and the hop harness now share, so older CLIs no longer reject the flag as an unknown option.
- **`keep-going` treats exit `1` of `check-usage-limit-reset.py` as provisional** until a live re-check of the current account confirms it ([#3915](https://github.com/melodic-software/claude-code-plugins/issues/3915)). When no live reading is obtainable it asks the operator which account is active and never concludes still-blocked.
- **`clean-stop`, `handoff` and `retro` suggest `/export` against a real record.** Each carries a `## Verification record: /export` section instead of pointing at a record that existed in none of them ([#4056](https://github.com/melodic-software/claude-code-plugins/issues/4056)). The self-ignore guard is created when absent and announced. The checklist line now says the person is asked to run it, not that the skill does.
- **`handoff`, `retro` and `clean-stop` parse the leading `unattended` argument** their argument hints declare, with evals for `handoff` and `retro`.
- **One record for the plugin data dir and plain-token substitution** ([#4295](https://github.com/melodic-software/claude-code-plugins/issues/4295)).
- **`save_point.py memory-root` is documented** on the stale surfaces (`reference/save-point.md`, `structure.md`, `topic-docs.md`, `observer.md`) and allowed in the hop harness. The exemption is judged per command segment, so a read-only lookup chained to another interpreter call is still counted as a write.
- **Node.js on PATH is declared.** The README gains a Requirements section, and `setup`'s `check` probes `node`, since every hook row launches through `node hooks/exec-bash.mjs`.
- **The 0.38.22 entry no longer says the hook rows are unchanged**, which contradicted 0.38.21 from the same commit.
- **`setup`'s eval prompts carry the literal em dash** instead of `—` escapes.
- **`orchestrate` records the hung-background-shell claim** in `context/sources.md`, `handoff`'s restatement of `implement-dispatch` matches it, and the pending-CI record is linked from `handoff`.

## [0.38.27] - 2026-09-28

### Changed

- **Argument hints** on `continue-in-background`, `handoff`, `retro`, `running-retro`, `show-options`, `workflow` stay inside the 100-character house style
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)).
  Examples, defaults, and flag catalogs that exceeded the budget now live in the skill body.

## [0.38.26] - 2026-09-28

### Changed

- `workflow` drops the `arguments:` frontmatter field
  ([#4001](https://github.com/melodic-software/claude-code-plugins/issues/4001)). The body reads
  `$ARGUMENTS` whole: the first word is the mode and, after `continue`, the second word is the
  modifier. `argument-hint` is unchanged.

## [0.38.25] - 2026-09-28

### Changed

- `context/recommendation-basis.md` names the full convention by its path in the marketplace
  repository instead of an org-specific URL.

## [0.38.24] - 2026-09-28

### Fixed

- **A handoff written outside any repository lands in the plugin data dir without hand-deriving
  it (#4295).** `save_point.py new` run with no `--memory-dir` from a directory with no git top
  level now resolves `<plugin data>/topic-docs` instead of a bare `.work` under the current
  directory. It reads `CLAUDE_PLUGIN_DATA` when set and otherwise derives the dir from its own
  installed cache path, since Claude Code does not export that variable to Bash-tool commands.
  With neither available it refuses and asks for `--memory-dir`. The existing self-ignore guard
  still applies to the fallback, and inside a git work tree the `.work` default is unchanged.
  `reference/topic-docs.md` no longer says "nothing persisted" of that fallback: the handoff file
  is written there, and only the resolution goes unpersisted. `reference/structure.md` documents
  the no-project-root branch of the write procedure. A new `save_point.py memory-root` prints
  that same resolved root, and find-handoff's rung 1 globs `<memory-root>/handoffs/` on the
  no-project-root branch instead of `${CLAUDE_PLUGIN_DATA}/topic-docs/handoffs/`, so it finds the
  handoffs the writer saves.

## [0.38.23] - 2026-09-28

### Changed

- **`retro`'s Phase 3 recommendations open their Justification with a `Basis:`**, per the
  [recommendation-basis convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/conventions/recommendation-basis/README.md).
- **Ships `context/recommendation-basis.md`**, a byte-identical copy of the `discipline`
  recommendation-basis contract, since an installed plugin cannot read the repository's `docs/`.
  An unsettled consequential recommendation is withheld to "Queue for follow-up".

## [0.38.22] - 2026-09-28

### Changed

- The shared exec-form launcher copy exits 0 before spawning bash when `--require-true` or `--run-if-unset-or-true` says the hook has nothing to do ([#3686](https://github.com/melodic-software/claude-code-plugins/issues/3686)). Shared launcher/library sync; no change to this plugin's behavior.

## [0.38.21] - 2026-09-28

### Changed

- Hook rows that were a `bash` command line now launch as exec form: `"command": "node"` and `hooks/exec-bash.mjs`, then the same script and arguments ([#3686](https://github.com/melodic-software/claude-code-plugins/issues/3686)). `node` is the gate-legal Windows executable. The launcher finds Git Bash and never `System32\bash.exe`. A row that needs a shell stays shell form.

## [0.38.20] - 2026-09-28

### Changed

- **`hop_chain.py` passes `--permission-prompts none` on Claude Code 2.1.259+** ([#4027](https://github.com/melodic-software/claude-code-plugins/issues/4027)). The harness keeps `bypassPermissions` and the pinned `--tools` list. The flag denies only what would still have prompted. Older CLIs omit it. Basis: the headless page, fetched 2026-09-28.

## [0.38.15] - 2026-09-28

### Changed

- **Observer analysis passes `--permission-prompts none`** ([#4027](https://github.com/melodic-software/claude-code-plugins/issues/4027)). The unattended `claude -p` run keeps `--permission-mode dontAsk` and adds the print-mode flag that denies anything still waiting on a person and tells the model not to retry it. Basis: the headless page's unattended-runs section.

## [0.38.12] - 2026-09-28

### Added

- **Eval floor:** `setup` now ships three or more eval cases each ([#4070](https://github.com/melodic-software/claude-code-plugins/issues/4070)). The skill-authoring checklist's three-case advisory stays advisory; this is coverage, not a new gate.

## [0.38.11] - 2026-09-28

### Changed

- **`workflow` names its two ordered slots**
  ([#3543](https://github.com/melodic-software/claude-code-plugins/issues/3543)).
  `arguments: [mode, modifier]` maps `$mode` to the first argument and `$modifier` to the second.
  An empty mode is the default row. An empty modifier on `continue` stays suggest-only. `auto` is
  still the only modifier.

## [0.38.10] - 2026-09-28

### Changed

- **`keep-going` does not trust a captured usage-limit message across an account
  switch (#3915).** A still-blocked verdict requires a live re-check of the
  current account (`/usage`, or statusline `rate_limits` when present). The
  date-bearing `resets Sep 8, 6pm` form stays unparsed (checker exit 2), pinned
  by a test. Mechanical account-identity plumbing is unpaid.

## [0.38.9] - 2026-09-28

### Changed

- **`handoff` verified is not CI-green
  ([#3953](https://github.com/melodic-software/claude-code-plugins/issues/3953)).**
  Claim provenance now marks a pending CI, merge, or unreturned check
  `UNVERIFIED (<check>)`. A pending-verification field in the shape is parked in
  `skills/handoff/reference/pending-ci-caveat.md`.

## [0.38.8] - 2026-09-28

### Changed

- **`handoff` is the single owner of the save-point and of STOP
  ([#3952](https://github.com/melodic-software/claude-code-plugins/issues/3952)).**
  `skills/handoff/reference/phase-boundary-owner.md` records Option A. Resident
  `/implementation:implement-dispatch` phase boundaries do not invoke this skill. A
  resident / no-stop argument is parked.

## [0.38.7] - 2026-09-28

### Changed

- **clean-stop**, **handoff**, **retro:** rephrase `/export` offers to the suggest grammar; declare `unattended` ([#4056](https://github.com/melodic-software/claude-code-plugins/issues/4056)). Contract-slice prune and full store `integration` wait on #4049 / merged predecessors.

## [0.38.6] - 2026-09-28

### Fixed

- **The save-point self-ignore guard is written with the Write or Edit tool, not a shell
  redirect (#3720).** Step 3 of the handoff write procedure in `reference/structure.md` used
  `printf '*\n' >> "$MEMORY_ROOT/.gitignore"`, the write shape guardrails' `block-hook-bypass`
  refuses outside its scratch roots and that bypasses `secret-pattern-detection`. Bash now only
  checks for the `*` line and prints one line when it is missing. The Write tool then creates an
  absent file, or the Edit tool adds the line to an existing file, and the write is announced as
  before. When the line is already present nothing is written. The end state is unchanged. The
  refusal `save_point.py new` prints for a missing guard names the same tool step instead of the
  redirect.

## [0.38.5] - 2026-09-28

### Fixed

- **`retro` measures chain coverage against the chain, not the project directory (#3957).**
  `chain_coverage.available` is now the requested sessions (the walk, under `--chain-from`), plus
  under `--chain-from` the other transcripts that mention the handoff topic. `--sessions` used to
  divide by every transcript in the project directory, so a complete 6-hop chain launched from
  `$HOME` scored 0.032. That count is still reported, as `project_transcripts`, and is never the
  denominator. A walked session whose transcript is missing now lowers the ratio.
- **`handoff` records every hop after a legacy predecessor.** `save_point.py new` wrote a two-entry
  `chain:` when the predecessor was a shape-1 file with no `chain:` of its own. It now walks that
  file's `previous_handoff` pointers (within its directory, stopping at a cycle or a missing file)
  and records every hop they reach. `validate` accepts that chain and the two-entry form that
  existing files already carry.

## [0.38.4] - 2026-09-28

### Fixed

- **Retiring a finished worker checks for its still-running background tasks (#4284).** A
  worker that returned its report while a background shell it launched hung stayed listed as
  active in the agent panel for hours, and neither `orchestrate` nor `reconcile` said to look.
  `reconcile` step 3 now checks a reported-finished worker for background shells or tasks it
  launched. Each one still running is surfaced by name as still-running work, stopping it goes
  through the existing kill gate, and the worker is not reported retired while one is pending.
  The report step leads with that question. `orchestrate` imperative 4 says the runtime may
  leave such a task running and points at the reconcile step. A new `reconcile` eval case,
  `finished-worker-hung-background-shell`, grades the flow. Hang detection is out of scope.

## [0.38.3] - 2026-09-27

### Changed

- **Skill descriptions trimmed to 500 characters or fewer (#4661).** Eleven of the 13 listed
  skills ran over 500. Each now leads with its use case, keeps its quoted trigger phrases, and
  names its nearest sibling. What the bodies already carry is cut: restated scope, detection
  ladders, and exclusion lists. `check-listing-budget.sh plugins/session-flow/skills` goes from
  9,302 to 6,123 characters, under the 8,000 default. Two sibling-routing quotes move out:
  `reconcile` now names keep-going and orient by skill rather than quoting their phrases, and
  `workflow` no longer quotes show-options' own triggers. No skill is renamed or merged, and
  invocation modes are unchanged. `show-options` leaves
  `scripts/skill-description-cap-baseline.txt`, since it is now under the 1,024-codepoint cap.

## [0.38.2] - 2026-09-27

### Fixed

- **setup:** the reconfigure scope caveat now gives the measured reason to pass the scope
  `claude plugin list` reports: a rerun at another scope adds a second install record there and
  enables the plugin at that scope, while the value itself always lands in user settings. It no
  longer says the write lands at a scope that does not load. The advice is unchanged.
  It also says a rejected `--config` value prints a warning yet exits 0, so read the output.

## [0.38.1] - 2026-09-27

### Fixed

- **`orchestrate` sources state the current subagent model order.** The per-invocation `model`
  comes first, then the definition's `model`, then `CLAUDE_CODE_SUBAGENT_MODEL`, then the main
  conversation's model. An omitted `model` follows that order rather than meaning `inherit`. The
  workflow bullet quotes the workflows page's current wording. Both carry a dated record with a
  recheck trigger.

## [0.38.0] - 2026-09-25

### Added

- **`retro` parser reports forks and scopes its coverage denominator.** Multi-session output gains
  `fork_candidates`: transcripts outside the requested set that share record uuids with it, which
  no `previous_handoff` pointer reaches. They are offered, never added. Under `--chain-from`,
  `chain_coverage.available` counts the chain plus the other transcripts that mention the
  handoff's topic (reported as `topic`), so a chain launched from `$HOME` is no longer measured
  against every unrelated session in that project directory.
- **`handoff` promotes resolved cumulative entries.** When a cumulative section passes about 25
  entries (judgment), resolved entries move into a committed doc or ADR and leave a
  `- [hN] Promoted to <ref>: <opening words>` pointer. `save_point.py validate` accepts that
  pointer in place of the dropped entry when it keeps the entry's tag and quotes at least its
  first 20 characters.

### Changed

- **`orchestrate` imperative 4:** a worker that must wait on an external result polls in the
  foreground or returns and lets the parent re-dispatch; its own background command, watch, or
  sentinel file is not a wait. Sources and recheck trigger in `context/sources.md`.

## [0.37.3] - 2026-09-25

### Changed

- Comment-only pass with /code-tidying:dissolve-comments: restating comments, history narration and ticket back-references removed from scripts and tests, over-budget rationale shortened. Every edit is certified comment-only by a token-level proof, so behavior is unchanged; the removed text is recorded in the commit bodies.

## [0.37.2] - 2026-09-24

### Changed

- Hook registrations run `hooks/observer-arm.sh` through `bash` with `"shell": "bash"`, the #4421
  shape, so each fire no longer execs `/usr/bin/env` (the `#!/usr/bin/env bash` shebang) before
  bash. Hook behavior is unchanged (#4442).

## [0.37.1] - 2026-09-23

### Changed

- **`keep-going` no longer holds updates until the end after a usage limit lifts.** "Report only at
  the end or on a hard block" contradicted the skill's own autonomy policy and suppressed progress
  notes on models that already under-narrate; it now says to put status notes in the same message
  as the next action.

## [0.37.0] - 2026-09-23

### Changed

- **`orchestrate`:** the spawn spec names what done looks like and when to stop and ask; a
  worker's evidence is checked before its return is accepted, and a many-item fan-out ends in one
  table. The loop owner keeps the task list in a file, keeps going when a step needs no input,
  and stops only when blocked on the user or before a destructive, hard-to-undo, or outward
  action.
- **`keep-going`:** auto-resume keeps going instead of ending on an offer to continue; the report
  leads with what waits on the user. The gate on killing or re-firing side-effectful work is
  unchanged.
- **`reconcile` and `clean-stop`:** reports lead with what needs the user (a gated kill, the
  dangling items). Their gates are unchanged.

## [0.36.1] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.36.0]

### Added

- **`save_point.py fill <file> --slots <json>`: one call replaces every reasoning slot.** The
  handoff write procedure was one Edit per `<!-- FILL: ... -->` slot, up to twenty-two of them on
  a first hop, so an interrupt mid-batch left a partly filled skeleton. `fill` reads one JSON
  object keyed by slot name and applies every value in a single write, after every check has
  passed. An inline prefix on a slot's line is preserved, a multi-line value lands as those lines
  in place, and an optional slot left out of the object has its line deleted. A closing handoff is
  written by giving the `next` slot the value `Next: none (closed)` exactly, which `fill` moves
  onto the `Next:` line above before deleting the slot line, since that is the only shape the
  validator accepts as closed. A required slot absent, a key naming no slot in the file, a slot
  name occurring twice, a value that itself carries a `FILL` slot marker, and a target with no
  slot left are each refused by name with the file left byte-identical. A missing or unreadable
  target, and a slots file that is missing, unreadable, not a JSON object, or holds a non-string
  or non-UTF-8-encodable value, exit 2, as does a target that is not a handoff file, the same
  `type: handoff` guard `validate` and `emit` apply, and a target whose shape is not 2, since
  substitutions belong to the shape this engine writes. A shape newer than 2 exits 3 with
  `validate`'s wording, read it and do not rewrite it, so version skew cannot corrupt a
  future-format handoff. The write goes to a temporary file in the target's own directory and is
  replaced into place, so an interrupted write cannot truncate the handoff. The target's own line
  endings survive, so a CRLF handoff stays CRLF. `new`, `validate`, and `emit` keep their behavior
  and exit codes, and the Edit tool is now only the repair path after a failed `validate`.

## [0.35.18]

### Fixed

- **`save_point.py new` no longer drops the predecessor's amendment bullets that sit below its `Opening ask:` line.** The carry skipped every line after `Opening ask:` until one starting with `**`, so a bullet (`- **Amended (verbatim, ...)`) below the ask was swallowed and the successor lost it; two hops of one real chain had to re-add those bullets by hand. The skip now ends at any structural marker, a `**` line or a bullet, which keeps the multi-paragraph verbatim ask out of the successor as before. The same boundary is used by both of the validator's reads of the section, including the hop-1 ask-length cap, so all three agree.

## [0.35.17]

### Changed

- The three test wrappers and the observer-arm hook find a Python 3.10+ interpreter through one probe library instead of four identical loops. Skip messages, exit codes and the launcher argv are unchanged. The probe writes through `printf -v`, so the hook still finds its interpreter on the stock bash 3.2 that macOS ships.

## [0.35.16]

### Changed

- hop_chain and save_point reconfigure stdout and stderr for UTF-8 through one io_streams module instead of two identical private functions.

## [0.35.15]

### Changed

- The session-flow save-point and hop-chain scripts drop dead constants, unread return values, and a redundant predecessor guard, hoist loop-invariant path lookups, and compile a repeated chain-item regex, with byte-identical handoff output.

## [0.35.14]

### Changed

- Fold the chain-coverage note into one branch, drop a redundant staging guard and share the event runner and script-dir binding in the retro and keep-going suites (behavior unchanged).

## [0.35.13]

### Changed

- Forward the observer timing options without redundant string wrapping, simplify the memory-root ignore append, hoist the module-level imports and drop a dead test branch in running-retro (behavior unchanged).

## [0.35.12]

### Fixed

- **Both restated external numeric anchors in `skills/orchestrate/SKILL.md` now carry a recheck trigger.** The workflow size figures (fewer than 5 agents for small, 15 for medium, 50 for large, with the large-workflow warning above 25) and the roughly 1,000 to 2,000 token return range each cited a source and a fetch date but named no event that obliges re-deriving them, leaving them half-conforming records under the upstream-drift convention. Each now fires on its own source no longer carrying those figures. The figures, their sources, and their dates are unchanged, and the third anchor on the page already carried a trigger.

## [0.35.11]

### Changed

- **`brain-fried` output style: dropped a redundant opening sentence and gave the anti-oversimplification line its reason.** "You are still a software engineering assistant. Change only how you communicate, not what you do." restated what the style's own `keep-coding-instructions: true` frontmatter already guarantees, so it is removed with no behavior change. The line telling the model not to dumb down the work or skip load-bearing detail was a bare prohibition; it now says why: cutting a detail the operator needs to act correctly costs more than one more short sentence.

## [0.35.10]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.35.9]

### Changed

- **`handoff`, `keep-going`, `orient`: description prose no longer addresses the reader.** Anthropic's skill-authoring guidance keeps first and second person out of a description because it is injected into the system prompt; the rewritten clauses name the user, the session, or the repository instead. Quoted trigger phrases are unchanged. The plugin manifest's orient summary follows the same wording.

## [0.35.8]

### Changed

- **Options reference drops its em dashes.** The generated How-to-set-these block is rewritten by `scripts/sync-plugin-options-docs.py`, which is the fix site: its output is regenerated, never hand-edited. The block no longer needs the ignore marker that exempted it from the repository's em-dash gate, so that marker is gone as well.

- **Every markdown surface in the plugin passes `/ai-slop:audit`.** Em dashes in the plugin's own
  prose (the README, this changelog, the gather, observer, off-thread-work, save-point, structure,
  and topic-docs references, all fourteen skill bodies with their contexts, references, and
  templates, and the output style) are rewritten as a comma, a period, a colon where a definition
  or list follows, or a restructured sentence. Headings that carried one take the colon or comma
  form, and every Contents entry and in-file link pointing at a renamed heading follows. No
  handoff shape, detection rung, section name, frontmatter key, or emitted line changed.
- **Version headings take the Keep a Changelog bracketed form.** Sixteen released entries recorded
  their date after an em dash (`## 0.12.1 — <date>`). `scripts/check-changelog-parity.sh` parses
  release headings, so those now read `## [0.12.1] - <date>`, which that gate's own header
  documents. The versions and dates are unchanged.
- **Reflexive `load-bearing` and `seam` become the concrete word each stood for.** The
  `seam-phrasing` convention keeps its name, and so does the quoted retired wording in `[0.20.0]`,
  which is marked as a quotation rather than rewritten.
- **The manifest description drops its nine em dashes.** Wording only; all fourteen skills, their
  triggers, and their behavior are unchanged. The description renders into `docs/CATALOG.md`,
  which the repository's em-dash gate reads.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`,** so the gate defends
  it from here on. The `scripts/tests/fixtures/` handoffs are parsed test input, not prose, and
  are left undeclared alongside the keep-going vendor tree.
- **Changelog, in-place wording corrections to released entries:** the same rewrite was applied
  inside
  `[0.34.17]`, `[0.32.5]`, `[0.32.4]`, `[0.32.3]`, `[0.32.2]`, `[0.32.1]`, `[0.32.0]`, `[0.31.0]`,
  `[0.30.0]`, `[0.29.0]`, `[0.28.0]`, `[0.27.0]`, `[0.26.1]`, `[0.26.0]`, `[0.25.0]`, `[0.24.0]`,
  `[0.23.8]`, `[0.23.7]`, `[0.23.6]`, `[0.23.0]`, `[0.22.5]`, `[0.22.4]`, `[0.22.3]`, `[0.22.2]`,
  `[0.22.1]`, `[0.22.0]`, `[0.21.3]`, `[0.21.2]`, `[0.21.1]`, `[0.21.0]`, `[0.20.0]`, `[0.19.0]`,
  `[0.18.0]`, `[0.17.24]`, `[0.17.23]`, `[0.17.22]`, `[0.17.21]`, `[0.17.20]`, `[0.17.19]`,
  `[0.17.18]`, `[0.17.17]`, `[0.17.16]`, `[0.17.15]`, `[0.17.14]`, `[0.17.13]`, `[0.17.12]`,
  `[0.17.11]`, `[0.17.10]`, `[0.17.9]`, `[0.17.8]`, `[0.17.7]`, `[0.17.6]`, `[0.17.5]`,
  `[0.17.4]`, `[0.17.3]`, `[0.17.2]`, `[0.17.1]`, `[0.17.0]`, `[0.16.0]`, `[0.15.1]`, `[0.15.0]`,
  `[0.14.0]`, `[0.13.1]`, `[0.13.0]`, `[0.12.3]`, `[0.12.2]`, `[0.12.1]`, `[0.12.0]`, `[0.11.0]`,
  `[0.10.4]`, `[0.10.3]`, `[0.10.2]`, `[0.10.1]`, `[0.10.0]`, `[0.9.1]`, `[0.9.0]`, `[0.8.0]`,
  `[0.7.0]`, `[0.6.0]`, `[0.5.0]`, `[0.4.0]`, and `[0.3.0]`. Wording only; every entry's facts are
  unchanged.

## [0.35.7]

### Added

- **handoff:** the save-point checklist inventories named subagents this session spawned and
  leftover names the previous handoff recorded, reads each one's actual output or transcript
  before judging idle (the inspect-real-state invariant in `reference/off-thread-work.md`),
  asks the operator to cancel idle ones with `x` in `/tasks` (user-cancel; `TaskStop` still
  auto-resumes on `SendMessage`, per the verified snapshot in
  `skills/orchestrate/context/sources.md`), and records any still running (with why) so the
  resuming session inherits the list. Named subagents stay live and addressable across
  `/clear` and across sessions; an unreaped idle agent accumulates into later sessions.
  (#3954)

## [0.35.6]

### Changed

- **find-handoff, handoff, keep-going, orient, retro:** the `/recap` trigger and the Skill-invocable
  built-in allowlist, the usage-limit reset surface, the `cleanupPeriodDays` default, and the
  `/clear` transcript and scheduled-task claims each carry a dated verification record with its
  basis and a recheck trigger; the reset-surface claim is corrected to the documented surfaces
  (prompt-audit follow-up F6).
- Brain fried output style: move the attribution out of the model-facing text and drop two em dashes; the style is inspired by simplified register when cognitively depleted, including a public post by Lydia Hallie at Anthropic (prompt-audit follow-up F2)

## [0.35.5]

### Changed

- **continue-in-background, handoff, orient, retro, running-retro, workflow:** the inert `shell: bash` frontmatter key is dropped, since no injection remains in the file (prompt-audit follow-up F12).

## [0.35.4]

### Fixed

- **handoff:** `save_point.py validate` now separates a relocated save-point from a misidentified
  one. A stored `Read @` path that names the validated file's own basename under a different
  directory is reported as a WARN and no longer fails the run, matching what `emit` already does
  when it substitutes the real path. A stored path naming a different basename still fails with
  the existing "does not name this file" message, and the absolute-and-forward-slash check is
  unchanged. Because `new --previous` validates its predecessor through the same path, a chain
  copied out of a removed worktree stops tainting every carried entry with
  `UNVERIFIED (predecessor failed validation):`.

## [0.35.3]

### Changed

- `test_parse_transcript.py`'s Windows cwd fixture names its project directory `<example>`. The
  case proves that a Windows-style absolute path collapses against a Windows cwd, which holds on
  any spelling of that segment, and the org machine-specific-path detector reads a literal checkout
  path as a leaked machine path even inside a fixture.

## [0.35.2]

### Changed

- **find-handoff:** stated the two directive path forms (absolute and repo-relative) as current
  shapes instead of a before-and-after story, and removed the issue number and the deferral
  narrative from the known-location rung.
- **workflow:** removed the I23 reconciliation note; the audit catalog's own exemption carries it.
  Also removed the issue numbers from the continuation router's no-pre-compute rule and dropped the
  generic "No assumptions" section from the philosophy doc.
- **orchestrate:** replaced the subagent-nesting version timeline, the eleven-worker fan-out, and
  the 88-agent cloud run with the rules they motivated; the sources file keeps its dated
  verification records and drops the superseded cap, the failed-probe narration, and the
  resolved-drift play-by-play.
- **handoff:** stated the stop rule and the output-order rule in plain prose with their reasons,
  and dropped the "observed failure" narration from both.
- **reconcile:** dropped the "cut from V1" story from the tool-state boundary; the boundary and
  its recheck trigger stay.
- **running-retro:** dropped the anecdotal window percentages from the instrument-grounding rule.
- **show-options:** removed the earlier four-bucket design and its measurements from the buckets
  doc, replaced the 60-line budget with the two-tier shape as the cap (eval case 3 updated to
  match), and dropped the sibling-skill probe count.
- **keep-going:** consolidated the description's near-synonym trigger phrases into named intents.
- **setup:** dropped the hardcoded skill count from the description and the origin story from the
  observer-only gotcha.

Applied from the 2026-09 prompt-audit against Claude Fable 5.1
(docs/specs/prompt-audit-skills-2026-09.md).

## [0.35.1]

### Added

- **`hooks/hooks.json` carries a top-level `description`.** The hooks reference
  documents the field as optional, and every hook set in this marketplace omitted
  it; it is the surface an operator reads when deciding what a plugin does to
  their session. One line naming what this plugin's hook set does. (#3719)

## [0.35.0]

### Added

- **`scripts/save_point.py`, the engine behind handoff shape 2.** Three
  subcommands: `new` writes a skeleton whose FILL slots the skill fills in,
  `validate` checks a finished file against the shape contract, and `emit`
  prints the resume prompt the file already carries. Its fixture suite lives in
  `scripts/tests/` and runs through the `scripts/save_point.test.sh` wrapper.
- **`scripts/harness/hop_chain.py` and `scripts/harness/hop_chain.test.sh`, a
  headless multi-hop harness.** It drives a chain of handoff hops end to end;
  the dry-run suite swaps only the `claude` subprocess for a fake runner, so CI
  exercises the real driver without spending, and a `--budget` generator sizes
  the live runs.

### Changed

- **`reference/structure.md` and `reference/save-point.md` document handoff
  shape 2.** The file carries a `## Resume prompt` section whose between-rails
  text byte-equals the prompt shown on screen, and frontmatter carrying the
  session id and the `previous_handoff` chain pointer.
- **The `handoff` skill runs its deterministic tier through the script.** What
  the shape fixes is produced by `save_point.py` instead of composed by hand
  each time.
- **`find-handoff` rung 1 and `continue-in-background` source the prompt via
  `emit`.** Neither re-derives the prompt text; both read it from the file that
  holds it.
- **The three `evals.json` suites, the README, and
  `workflow/context/continuation.md` follow the new shape.** The eval suites for
  `handoff`, `find-handoff` and `continue-in-background` cover it, the README
  describes it, and the continuation doc's free-hand fallback clause is
  reworded to route through the skill.
- **Legacy shape-1 save-points are never rewritten and still validate.** The
  bump is minor rather than patch for the new file shape and the new script
  surface, not for anything that stops working.

### Fixed

- **`save_point.py new` places the cumulative `-new` FILL slot above a carried
  `Superseded:` marker.** The slot was appended to the end of the section, so
  when the predecessor's section ended with a `Superseded:` block the hop's new
  entries landed below the marker and `parse_entries` read them as superseded.
  The slot now splices in immediately above a top-level marker line (it still
  appends when there is none), and its instruction says "above any
  `Superseded:` marker" instead of "below the carried ones".
- **A multi-paragraph verbatim `Opening ask:` no longer leaks into the
  successor's goal block.** Both the `new` carry-forward and the `validate`
  goal check ended the ask's skip at the first blank line, so paragraph 2 and
  beyond was copied into the successor's immutable goal quote instead of being
  replaced by the `Opening ask: see <root> § Original goal` pointer. The skip
  now ends at the next structural marker (a line starting with `**`, or the
  section end), and the `OPENING_ASK_CAP` counter counts the whole ask block to
  that same marker rather than stopping at the first blank line.
- **`validate` refuses a `previous_handoff` pointer that reaches outside the
  handoffs directory.** `HANDOFF_NAME_RE` used `.+`, which matches `/` and
  `\`, so a pointer such as `<TS>-handoff-x/../../../outside.md` passed the
  bare-filename check and the named file was joined, opened and parsed, with
  its entries echoed back in cumulative findings. The pattern tightens to
  `[^/\\]+`, and `validate_doc` now applies the realpath containment check
  `cmd_new` already makes for `--previous`, before `is_file()`, so a symlinked
  predecessor is rejected too. The `handoffs/`-prefixed pointer keeps failing
  with the same bare-filename message it always did.
- **`hop_chain.py`'s `skill_order` check matches the Skill tool's `skill`
  key.** `skill_evidence` tested `SKILL_NAME in json.dumps(input)`, a substring
  match over the whole serialized input, so a `Skill` call to some other skill
  whose `args` merely mentioned `session-flow:handoff` satisfied the check. It
  now tests `input["skill"] == SKILL_NAME`. The dry-run suite gains a case
  covering exactly that transcript, going from 18 to 19 cases.
- **The retro chain walker resolves a `handoffs/`-prefixed `previous_handoff`
  pointer by basename.** `skills/retro/scripts/parse_transcript.py` truncated
  the chain to a single id when the pointer carried its directory prefix; it now
  falls back to the pointer's basename beside the current file.
- **`validate` refuses a bulleted `Next:` headline.** `_check_rails_block`
  counted the headlines, held `Then:` last and capped them at five, but never
  applied `BULLET_RE`, so a headline written as `- do the thing` validated
  clean and `emit` published it. The contract has always refused a bullet
  there; the check now names the offending line.
- **`validate` refuses a required section whose body is empty.** The heading
  walk checked the 17 section names and their order only, so `## Completion
  criteria`, `## Environment to re-establish` or `## Remaining actions, in
  order` could carry nothing at all and the file still exited 0. Every section
  is always present and says something: a section with nothing to report reads
  `None.` plus a reason, which is what tells a cold reader "nothing to report"
  apart from "the author forgot".
- **`validate` refuses a `handoff_shape` below 1, and stops mislabelling a
  literal `-1`.** `Doc.shape` returned `-1` as its unparsable marker, so
  `handoff_shape: -1` was reported as "not an integer", while `0` and `-3` fell
  through every branch and validated as shape 2 with `validate: PASS`. The
  marker is now a distinct sentinel object, a genuinely unparsable value keeps
  the "not an integer" FAIL, and any integer shape below 1 fails with its own
  message. A shape above the known one still exits 3.
- **`hop_chain.py`'s `skill_order` check orders two tool calls made in the same
  assistant message.** `_tool_uses` keyed every block by its record index, so a
  `[Write(handoffs/x.md), Skill(session-flow:handoff)]` pair in one message
  compared equal and passed, and the disk fallback could not catch it either
  because the file is created after the record is logged. The key is now
  `(record index, block ordinal)` and the comparison is on the tuple.
- **`hop_chain.py` no longer scores a pre-skill `save_point.py validate` as a
  free-hand write.** `is_write_indicator` fired on any `python …` command, so
  the predecessor check a resuming hop legitimately runs (which also names
  `handoffs/`) failed `skill_order`, against what the comments beside both
  regexes claimed. The read-only `validate` and `emit` forms are now exempted
  before the interpreter rule when the command carries no redirect or write
  verb, and the two comments say what the code does. The dry-run suite gains
  the three cases these two defects need, going from 19 to 22.

## [0.34.24]

### Changed

- **`running-retro/scripts/observer.py` drops a dead binding and two redundant
  guards.** The watch loop bound `last_record` to every summarized record and
  never read it back, so the summary is now written straight to the observation
  file. `summarize_record` stripped the same assistant text twice: the strip
  moves onto the join, and the emptiness test reads the stripped value. The
  human-narration guard was `if humans and any(h.strip() for h in humans)`,
  where `any()` over an empty list is already false, so the leading conjunct is
  dropped. Verified over 902 differential cases comparing summarized output,
  with four positive controls confirming the comparison discriminates. Observer
  defaults, state machine and emitted record shape are unchanged.

## [0.34.23]

### Fixed

- **`check-usage-limit-reset.py` now passes the repo's pinned ruff.** The
  `zoneinfo` import raised `E402` on `main`; it carries a `noqa` marker. The
  marker's note deliberately does not claim the import must follow the tzdata
  bootstrap, because it need not: CPython resolves `tzdata` lazily inside
  `ZoneInfo(key)` construction, and the bootstrap has already extended
  `sys.path` by then. Hoisting the import and dropping the marker is the better
  end state and is left as a follow-up.

### Changed

- **Retro and observer tidyings from the repo-wide sweep.**
  `parse_transcript.py` drops three wildcard `case _:` arms whose bodies were
  `continue` or `pass`; each was the last case of a match that is itself the last
  statement of its loop, so falling through is the same edge. Verified over a
  36-invocation differential corpus comparing stdout bytes, exit codes and
  recursive JSON key order, plus a 2,000-seed fuzz, with zero divergences.
  Test-side duplication is folded into one spawn helper and one patch context
  manager, and an env-dict build adopts the spread idiom used elsewhere in the
  same file. Suites unchanged at 13, 37 and 73 checks.

## [0.34.22]

### Changed

- **The running-retro observer growth case sets its own idle confirmation.** The
  case inherited the production 30-second idle confirmation from the test
  harness, so it could only ever end at the lifetime deadline rather than when
  the tail actually went idle. It now sets a one-second confirmation and a
  ten-second deadline, which is what the case was always asserting. Test-side
  only; the observer's own defaults are unchanged.

## [0.34.21]

### Changed

- **Options reference cites the plugin-reconfiguration convention.** The generated
  How-to-set-these block no longer restates the 2.1.240 verified-version record.

## [0.34.20]

### Changed

- **setup:** cite the plugin-reconfiguration convention for the native
  `/plugin configure` / headless `--config` path instead of restating the
  verified-version record inline.

## [0.34.19]

### Changed

- `setup` is check-only: the no-op `apply` action is dropped per PLUGIN-PHILOSOPHY's Check-only carve-out, and its reconfiguration guidance is now printed by `check` (#3583, customization-consistency Phase 1b).

## [0.34.18]

### Fixed

- **`running-retro`: `arm_observer.py` now forwards `--idle-confirm-seconds`.** The launcher
  never declared the flag, so passing it raised an argparse error even though `observer.py`
  already supports it (default 30s). The launcher now accepts the same default and puts the
  flag and value on the detached observer argv.

## [0.34.17]

### Changed

- **`orchestrate`: the token-multiplier line reconciled against the upstream measurement it
  contradicted.** Imperative 1 carried "3-10x the tokens" as a bare figure while Anthropic's
  multi-agent research write-up measures agents at roughly 4x a chat interaction and multi-agent
  systems at roughly 15x, with token usage alone explaining most of the performance variance it
  regressed. A reader who checked the source found the skill quoting a lower number with no
  citation. The range is now labeled as this plugin's own operating figure and as a floor rather
  than a ceiling, with the upstream measurement cited beside it and the instruction to size
  research-shaped fan-outs against the higher number.
- **`orchestrate`: "compressed return" gained a magnitude.** The tiered-delegation section required
  compressed verdicts without saying what compressed means, which is an unfalsifiable instruction.
  It now carries the upstream shape, a sub-agent may explore across tens of thousands of tokens
  and return roughly 1,000 to 2,000, with its citation, and the explicit caveat that this is a
  target shape and not a budget to spend up to.

## [0.34.16]

### Added

- **`workflow`: five-pass pre-implementation cross-ref.** One doc line under the at-a-glance
  diagram noting that stages 0-3 expand, for unfamiliar territory, into the known five-pass
  order (blindspot → brainstorm/prototype → interview → reference port → plan), stated with
  rationale in `docs/FINDING-YOUR-UNKNOWNS.md` in the marketplace repository. Recorded at the
  finding-your-unknowns integration sign-off (Q7); no contract or trigger change, so no eval
  delta.

## [0.34.15]

### Changed

- **`show-options`: stamped the listing-behavior section in `context/candidate-ladder.md`.** The
  "why the in-context listing cannot be the sole source" bullets restated the budget keys, drop
  order, and `disable-model-invocation` visibility with no citation; the section now names its
  owning pages with a verified date (2026-08-31) and a divergence trigger, per the marketplace's
  upstream-drift convention. Found in the frontmatter-alignment sweep.

## [0.34.14]

### Changed

- **`setup`: normalized the probe-don't-recite directive and repaired residual grammar defects.**
  The directive had fractured under the same per-plugin de-slop campaign;
  `docs/PLUGIN-PHILOSOPHY.md` now owns the rule under a `runtime-grounded` clause, and the eighteen
  sites that campaign fractured carry one wording. Twenty setup skills assert the rule; the other
  two, `context-usage` and `rate-limits`, state it about their own scripts in their own words
  and are left for a separate pass, so the fleet is not yet down to a single form. Whole-repo
  extract-ssot sweep.

## [0.34.13]

### Changed

- **Authoring-doctrine pass over `README.md`, `skills/find-handoff/reference/rung-1-known-location.md`, `skills/workflow/context/continuation.md`.** Fixed pointers and cross-references that did not resolve; counts and inventories that had drifted from the tree; sentences that parsed two ways. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.34.12]

### Changed

- **`find-handoff` no longer reaches into `claude-ops`' skill-private script.** Rung 1 cited
  `skills/lanes/scripts/lane-launcher.sh` and its internal `load_sessions` function by path to
  corroborate a `claude agents --json --all` claim the same sentence already sources first-hand from
  `claude agents --help`. `session-flow` declares no dependency on `claude-ops`, so that path is
  absent whenever `session-flow` is installed alone. The corroboration is now presence-framed prose
  with no path or symbol reach. Coupling pass, apply lane; the normative instruction is unchanged.

## [0.34.11]

### Changed

- **Shared `parse-concern-value.sh` comment cleanup.** Comment-only sync from `lib/parse-concern-value.sh`: the pre-centralization history narration in the header is now a present-tense rationale; no behavior change.

## [0.34.10]

### Changed

- **`keep-going`'s `check-usage-limit-reset.py` collapses a boolean ladder.** An if/else returning
  booleans is now the expression itself, and the UTC-fallback branch is
  `resolve_zone(name) or resolve_zone("UTC")`. Same results on every input. Code-tidying sweep,
  behavior-preserving.

## [0.34.9]

### Changed

- **Comment triage pass (`/code-tidying:dissolve-comments`).** Removed one zero-information
  comment in `skills/retro/scripts/parse_transcript.py` (it inaccurately restated the adjacent
  prepend condition); no behavior change.

## [0.34.8]

### Changed

- **Long files carry a `## Contents` index.** The 438-line plugin README and the 442-line
  reference/structure.md gained Contents sections, including the handoff document's own body
  sections as lookup targets. Purely additive. Progressive-disclosure audit, missing-toc
  treatment.

## [0.34.7]

### Changed

- **`retro`'s ecosystem-improvement catalog points at the hook-events docs instead of copying them.** The ~25-row Hook Events table (a capability list the official docs own, and one that grows faster than a copy can track) is replaced by a pointer to <https://code.claude.com/docs/en/hooks>. From the repo-wide derivability/point-dont-copy audit (PR #3387).

## [0.34.6]

### Changed

- **Long reference files carry a `## Contents` index.** 2 reference files in this plugin gained one.

  The predicate is `audit-progressive-disclosure`'s own: a reference file over 300 lines with no
  table of contents, which both official sources agree on by that length. Scope came from the
  detector's tier classification rather than a line count, so `SKILL.md` files are excluded by
  construction: they are invocation tier, not the on-demand reference tier the rule names. Files
  with fewer than five H2s were held out, because a three-row index on a long file earns nothing and
  the doctrine offers a grep recipe instead. Purely additive, with anchors generated from each
  file's own headings and verified to resolve. Docs-hygiene sweep, L2-progressive-disclosure.

## [0.34.5]

### Changed

- **`retro`'s ecosystem improvement catalog is linked from `SKILL.md` with its read condition.** It
  was reachable only from `context/session.md`, which put it two levels from the hub. The
  `context/session.md` pointer is unchanged. Docs-hygiene sweep, L2-progressive-disclosure.

## [0.34.4]

### Changed

- **`find-handoff`'s recovery ladder keeps its spine and moves two rungs to spokes.** Rungs 1 and
  3 were 230 of the body's 486 lines and are attempted in order, so a run that resolves at rung 1
  never executes rung 3's grep machinery and a run that reaches rung 3 has finished with rung 1's
  glob rules. Each rung now has its own file under `skills/find-handoff/reference/`, cited from a
  ladder that still reads end to end. Rungs 2, 4, 5, and 6 stay in the body: rung 2 is seven lines
  and rungs 4 to 6 are the confirmation gate and the handoff every path reaches. Docs-hygiene
  sweep, L2-progressive-disclosure.

## [0.34.3]

### Changed

- **The README's opening sentence splits in two.** 86 words carrying seven appositives before the
  reader reached a verb they could act on. The `fourteen skills` count is unchanged. Docs-hygiene
  sweep, L8-write-for-humans.

## [0.34.2]

### Changed

- **Options-reference regeneration.** `scripts/sync-plugin-options-docs.py` dropped the
  phrase `in order to` from its shared options template, per the repo's own
  write-for-humans style rule that the phrase is just `to`. The generated options
  block in `README.md` regenerated with the shorter wording; no other change.

## [0.34.1]

### Changed

- **Behavior-preserving simplification pass (repo-wide batch-simplify).** keep-going:
  `check-usage-limit-reset.py`'s nested day-rollback conditional flattened (equivalent by
  construction, both branches else-less; a 553k-case brute-force sweep over reset strings,
  zones, and DST-transition days found zero mismatches) and a misleading `owner_id` local
  renamed `getuid`; its test file splits a mislabeled assertion into its own test (13 tests).
  retro: `parse_transcript.py`'s two byte-identical emit-and-exit branches fold into
  `_emit_multi_and_exit()`; a test reuses the existing `_run_script` helper. running-retro:
  `arm_observer.py`'s function-body imports hoisted to module level. Suites green
  (13 + 37 + 72); every change AST-diff-verified.

## [0.34.0]

### Added

- **Conversation-export suggestions (export-session-flow Brief, #3355).** Three skills now
  suggest the built-in `/export` command at their natural decision points, closing the one
  durability gap the artifact layer leaves open: the conversation itself, whose transcript is
  retention-swept (`cleanupPeriodDays`, default 30 days) and has no durable home. `clean-stop`
  names the conversation as a machine-local item in its durability sweep (with an off-machine
  caveat, since the export destination dies with the disk too); `handoff` offers the export on
  its prompt-only path, where the transcript is the handoff's only record; `retro` offers it
  after the chain-coverage report, since a session worth retrospecting is worth keeping. All
  three suggestions are presence-gated per the native-references convention (never asserting
  the command exists), name the shared destination `<memory_dir>/exports/<TS>-<topic>.txt`
  (now a reserved concern directory in the topic-docs convention, 2.5.2), require the memory
  root's self-ignore guard before the path is offered, and are offer-only: nothing invokes
  `/export` (built-ins are user-invoked and the command has no headless form) and nothing
  records whether the user ran it. Overlap verdict for the referenced native surface:
  `docs/native-surfaces/records.json` (`export` × `session-flow:clean-stop`, complementary).

## [0.33.0]

### Added

- **`orchestrate`: SendMessage worker-continuation guidance (#3341 follow-on decision, topic
  `list-agents-send-message-plugin-fit`).** The priming addendum now names `SendMessage` as the
  mechanism behind imperative 4's worker reuse and mid-flight intervention, presence-gated on the
  tool resolving in the session, with the three operative caveats (completed workers auto-resume,
  user-stopped workers refuse, re-invoking the dispatch tool spawns a second worker instead of
  resuming). Export modes still omit the addendum, so the pasted brief stays tool-agnostic. Backing
  quotes, version floors (v2.1.191/v2.1.199), the derived deny-rule caveat, and a same-day
  empirical probe (two completed subagents resumed by agent ID in a cloud session) land in
  `context/sources.md` under "SendMessage worker continuation", verified 2026-08-24 against the
  sub-agents and cross-session-messaging pages with the standard recheck triggers.

### Fixed

- **`reference/observer.md`: corrected the SendMessage gating claim.** The findings-return channel
  previously said reaching a still-running session is "gated behind experimental agent-teams",
  which conflated two surfaces: cross-session messaging is its own feature (v2.1.224+, native
  Windows v2.1.234+; per the page, once a session meets the requirements it is "on with nothing
  to enable"), and only structured team-protocol messages require agent teams. The bullet now quotes and stamps the availability sentence
  (verified 2026-08-24) and keeps the design decision unchanged on its surviving grounds: consent,
  next-tool-round delivery latency, and the durable ledger as the crash-safe primary.

## [0.32.6]

### Changed

- **Instruction-surface de-slop (#2891, shard 2).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. The generated options block is ignore-fenced because
  `scripts/sync-plugin-options-docs.py` still emits em dashes from its shared template.
  Protocol strings that producers emit or consumers match (`Re-arm <i> of <n> — <L> lines:`,
  the fenced `ORCHESTRATION BRIEF` title, the workflow glance map) stay as written; the
  detector declines fenced and inline-code spans.

## [0.32.5]

### Changed

- **setup:** normalized restated setup-contract prose (preamble, probe-ladder
  opening, never-writes boundary, and/or headless-reconfigure recipe as present) to the
  canonical fleet wording, keeping the operable text inline with a provenance-only citation
  (whole-repo extract-ssot batch, #2698).
- Normalized fleet-wide framing this plugin restates (cross-vendor advisor
  fallback, untrusted-content posture, attribution/idiom prose, as touched) to the canonical
  SSOT wording, operable text kept inline with provenance-only citations (#2698).

## [0.32.4]

### Fixed

- **`setup` skill:** the headless reconfiguration route no longer prescribes `claude plugin
  uninstall` + reinstall. That instruction rested on an unversioned claim that `claude plugin
  install --config` is ignored once a plugin is installed, and following it dropped the plugin's
  whole stored `pluginConfigs` entry, resetting every declared option to its manifest default.
  On Claude Code 2.1.240 a plain `claude plugin install … --config` against an already-installed
  plugin prints `already installed` and still writes the value, so that is now the documented
  route, stamped with the CLI version it was verified against
  ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)). `apply` also
  now separates the write from its effect: the stored value changes immediately, but the running
  session's hooks keep the `CLAUDE_PLUGIN_OPTION_*` they were handed at session start, so
  verification means rerunning `check` in a FRESH session. A same-session rerun reports the old
  value, which is not a failed write. It never asserts an unobserved change.
- **Docs:** the generated options block's headless route no longer implies `--config` applies
  only at install time, and now carries the CLI version its claim was verified against
  ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)). The block also
  now separates the write from its effect: the value is stored immediately, but hooks are handed
  their `CLAUDE_PLUGIN_OPTION_*` at session start, so a check run in the same session still
  reports the old value and that is not a failed write. Two upstream links that pointed at empty
  backward-compatibility anchors on the settings page were repointed at the headings that hold
  the content.

## [0.32.3]

### Changed

- **Handoff instruction walk compressed (#3018).** `docs-hygiene:compress` over the three files
  loaded at `/session-flow:handoff` invocation: `reference/save-point.md`,
  `reference/structure.md`, and `skills/handoff/SKILL.md`. It drops flavor (articles, filler,
  hedging, verbose verbs) and leaves every required contract intact: the `find-handoff`
  detection signals (rails, `` `/clear`, then copy everything between the dashed lines ``,
  `Read @…-handoff-…` directive, `Re-arm <i> of <n> — <L> lines:` length-delimited entries), the
  redaction rules (git-remote-URL userinfo strip vs shape markers), rooted-path / `Handoff origin:`
  rationale, and both-path original-goal / claim-provenance / purpose rules. Measured
  `LC_ALL=C.UTF-8 wc -c` against the pre-compress snapshots: save-point **40831 → 40679** (152 B,
  0.37%), structure **23296 → 23269** (27 B, 0.12%), SKILL **19641 → 19632** (9 B, 0.05%), for
  **188 B total, 0.22%**. Line counts are essentially unchanged (one wrap-only extra line on save-point).
  The walk was already author-time-disciplined; remaining yield sits under the compress skill's
  2–3% always-loaded bound. Shipped under the issue's explicit `--force` (named-file compress of
  this walk), not as a claim that the files were verbose.

  **Stop-hook escalation re-reviewed; still deferred.** 0.26.1 recorded a lightweight Stop-hook
  validator (`last_assistant_message` regex for the detection-contract signals, PostToolUse
  skill-ran marker, one bounded block, fail-open, hook-budget README share, sibling contract test)
  as the next step *if the rails prompt goes missing again after that reorder*. This pass found no
  remaining instruction defect that would cause a rails-drop: STOP still ends the underlying task
  and never the response before the prompt is on screen; the emit box is still never satisfied by
  writing the file; output order is still panel → checklist → rails-last. The original deferral
  grounds still hold: a single observed occurrence, file-mode recovery via `find-handoff` rung 1,
  and a false-positive block that lands at the degraded occupancy the skill runs under. A
  0.22% flavor cut does not change occupancy enough to flip them. No hook shipped.

## [0.32.2]

### Fixed

- **`running-retro` and `retro` routed a skill candidate to a surface that cannot take one.**
  0.32.0 had both skills "hand an accepted candidate to `/playbooks:skill-authoring`" and hand the
  shape over rather than drafting one inline. But that skill takes no arguments and performs no
  actions: it is a knowledge surface. Handing it a candidate resolves to nothing, so the
  destination 0.32.0 set out to give a candidate did not exist. Both now say to read it for the
  doctrine and draft against it, still gated on `/skill-quality:check` and still presence-gated
  with the recorded-but-no-authoring-route fallback. The reason for not drafting ad hoc is
  unchanged and now attaches to the right mechanism: the playbook carries the conventions a
  retro-tail draft is most likely to miss.

  **0.32.1's Skill-tool phrasing is kept, not reverted.** That release respelled
  `retro/context/session.md`'s route as an explicit Skill-tool invocation and deliberately left
  `running-retro`'s list alone, because that list sits under "Offer routing, never auto-apply".
  The two changes compose: 0.32.1 fixed how the invocation is spelled, this one fixes what the
  invocation was claimed to do. `session.md` therefore still names the Skill tool, invoking the
  skill to *read* it, while `running-retro` keeps its offer-shaped wording, so the asymmetry
  0.32.1 argued for survives.

## [0.32.1]

### Changed

- **Cross-skill chains name the Skill tool (#3002).** `find-handoff`'s deliberate-save-point
  hand-off to `/session-flow:keep-going`; `handoff`'s route to the
  `/session-flow:continue-in-background` sibling; `keep-going`'s two hand-backs to
  `/session-flow:handoff`; `reanchor`'s two hand-offs to `/session-flow:keep-going`;
  `show-options`' durable-state probe route to `/session-flow:orient`;
  `workflow/context/spec-first.md`'s mid-stage `/session-flow:handoff` escape hatch;
  `retro/context/session.md`'s skill-candidate hand-off to `/playbooks:skill-authoring`;
  `workflow/context/steps.md`'s phase-boundary save-point.
  `running-retro`'s routing list is untouched. Its section is titled
  "Offer routing, never auto-apply", and so is `workflow/context/wrap-up.md`, whose table
  column is literally "Suggest" under a heading that says to *suggest* these before the user
  leaves. Wording only.

## [0.32.0]

### Added

- **`running-retro` and `retro`: a new-skill candidate now has somewhere to go.** Both skills are
  required to produce skill candidates: `running-retro`'s checkpoint block ends with a
  "New-skill candidates" line, and `retro`'s skill-candidate analysis is marked REQUIRED. Yet
  neither named a destination. `running-retro` offered exactly three routes (codify, tracker,
  nothing), none of them authoring; `retro` gave a recommendation format and stopped. A candidate
  with no destination is a finding that evaporates between sessions.

  Both now hand an accepted candidate to `/playbooks:skill-authoring`, gated on
  `/skill-quality:check`, presence-gated with the stated fallback of recording it and saying there
  is no authoring route here. Both also say to hand the shape over rather than drafting one inline:
  a skill written ad hoc at the end of a retro is the one most likely to miss the conventions the
  authoring surface exists to carry.

  Absorbed from an upstream cursor/plugins skill (`docs/upstream/cursor-pstack.md`, the `reflect`
  section), whose contribution here is routing an accepted learning by edit size. An adversarial
  audit of the plan widened the fix: the plan had scoped it to `running-retro` on the reasoning that
  `retro`'s five dimensions are closed, which is a non-sequitur. `retro` closes its *scoring*
  dimensions, not the improvement analysis that produces the candidates.

## [0.31.0]

### Changed

- **`show-options` is model-invoked (#3024).** It landed a day after course lane 8's fleet grade,
  so the rubric's table never covered it and its `true` sat un-attributed to any exception class.
  Graded now against `docs/conventions/invocation-mode/README.md`, none of the three fits: the
  Spotlight ledger is incidental bookkeeping rather than a side effect whose timing must be a
  human's, the skill is a one-shot render rather than a persistent mode-entry, and, unlike
  `discipline:wait-what`, the class-(i) skill it most resembles, its trigger is *uttered*
  ("what are my options", "what am I forgetting"), not a state only the human can detect. It is
  also not the rubric's rejected router, which routes **the agent** to hidden skills: this one
  renders a menu and does not execute the pick, and `claude-ops:inventory` (itself model-invoked)
  and `docs/SKILL-CHEAT-SHEET.md` already name the hidden set to a human from model-reachable
  surfaces. The flip was gated on re-checking ADR 0016's latent rationale for shipping V1
  manual-only, and it does not hold it. See that ADR's two revision notes.

  Unlike the prior flip (`planning:questionnaire`, #2969), **no trigger-phrase work was needed**:
  this description was written with real phrases from the start, so the flip makes phrases that
  already existed reachable rather than adding any. What the `true` cost was that a human saying
  "what are my options" out loud reached nothing, and that `workflow`'s boundary paragraph pointed
  the model at a target the invocation-reach invariant made unreachable. Both are now paid.

- **`workflow`'s description routes the option-menu ask to `show-options`.** The reciprocal
  amendment ADR 0016 made, that `workflow`'s "never present both" governs **stage** routing and
  cedes option surfacing, lived only in `workflow`'s body, which is loaded *after* description matching
  has already picked a skill. With `show-options` now model-invoked, the two are matched against
  the same user text, and "what comes next" sits one phrasing away from "what should I run next".
  The disambiguation therefore has to be in the description to fire at all, so it is: `workflow`
  now names `show-options` as the owner of the ranked menu. Behavior at every other trigger is
  unchanged.

## [0.30.0]

### Changed

- **`workflow`'s pre-PR sequence cites an owner doc for its order, and its override-boundary
  paragraph is corrected (closes #3047).** `pre-pr.md` declared its step order "fixed plugin
  identity … there is no seam to reorder it," while a sibling plugin in the same fleet was
  reordering it at the handoff point: `implementation:implement`'s completion step, titled *"Hand
  off to the pre-PR sequence,"* prescribed outcome verification **before** review, where this
  sequence puts review at step 2 and outcome verification at step 7. That made the
  no-seam claim inaccurate as written, whichever order won.

  The order is unchanged. It was right. Outcome verification renders on the code that ships, and
  steps 4–6 (simplify, review the simplify diff, re-test) mutate the diff between review and
  verification; a verdict rendered before them describes code that no longer exists by step 8. The
  competing reading ("confirm it works before spending review effort") is already served earlier,
  by step 1 and by the caller's own build check and test pass.

  What changed is **who owns the order**: `docs/conventions/pre-pr-ordering/` now does, with a
  registry row in `PLUGIN-PHILOSOPHY.md`. The registry's own trigger, a new cross-plugin
  convention landing in an owner doc *before a second plugin adopts it*, had already fired. This
  file keeps ownership of what each step does and cites the owner for the order, and the
  override-boundary paragraph now says the order is **fleet identity rather than this plugin's
  identity**: a sibling prescribing a different order at a handoff is a defect against that
  convention, not a permitted local variation. Consumer gates, commands, and review criteria are
  honored exactly as before.

## [0.29.0]

### Added

- **Save-point engine: a "You are here" position panel for the operator.** Both save-point skills
  produced exactly two things a human could see: a ticked enforcement checklist, which is the
  skill's own audit trail, and the rails resume prompt, which is a block to copy. Everything that
  answers "what did we do, where are we, what is next" was computed and then filed into the handoff
  document, whose stated reader is a session with no prior context (`reference/structure.md`), so
  the operator never read it. On the prompt-only path there is no file at all, and the recap existed
  nowhere. At the moment the human is deciding whether this is a sane place to stop and whether the
  work is still pointed where they wanted it, the skill showed them a compliance checklist.

  **The panel renders state that was already established.** A new engine section, "Emit the position
  panel", owns it once for both citing skills: a vertical rail with one line per unit, the current
  position marked in the gutter, a completeness read, and three one-line blocks (done this session /
  where we are / up next). It restates what "Locate the position first" and the sections above
  already produced. It triggers no read the save-point did not already need, which is the line
  between it and `orient`'s on-demand durable + off-thread sweep.

  **The count is of completed units only.** An in-progress unit counts against the total, never
  toward it. Rounding the current unit up reports work as landed while the operator is looking at
  the line saying it is not, and it is the one arithmetic a progress read is most tempted into.

  **Units are resolved from the work, not assumed.** A first-match ladder takes workflow-checklist
  stages, then plan/spec/PRD phases, then an issue chain, then live `TaskList` items (full path
  only, where they are already fetched; prompt-only skips that rung, since "no non-trivial task
  list to reconstitute" is one of the criteria that selects prompt-only, and makes the one call
  when that path was forced), then
  completion criteria, so the panel reads differently on differently-shaped work. Work with none of
  those gets the three prose blocks and explicitly no rail: inventing phases to have something to
  draw produces a map of a plan that does not exist, which the operator would then resume against.

  **The rail is vertical because a horizontal one wraps.** One unit per line, one line per block,
  never a continuation line. A `→`-chained row wraps at whatever width the terminal happens to be,
  and the wrap orphans the position marker from the unit it marks, destroying the single thing the
  panel exists to show. Above 8 units the middle elides to a `… N more` line, keeping the ends and
  the current position; the whole panel is capped at 16 lines.

  **It cannot become a reason to lose the rails prompt.** The one observed failure of this engine is
  a turn that ends before the prompt reaches the screen, and the panel is new text standing between
  the start of the response and that prompt. So the caps are hard limits, an uncertain panel
  degrades to one abbreviated line rather than growing, and the engine states outright that the
  panel never gates the rails. `handoff` fixes its order as panel → checklist → rails, keeping the
  rails-last rule intact; `continue-in-background` emits panel → rails → launch and passes the agent
  exactly the text between the rails, never a line of the panel.

  Not a detection-contract change: the panel sits above every keyed signal and outside the copy
  region, so `find-handoff` recovers exactly what it recovered before and needs no edit. Four evals
  join the two suites, grading the shape rather than mere presence: vertical rail, elision above 8
  units, prose fallback with no invented units, and the agent payload staying panel-free.

## [0.28.0]

### Added

- **`workflow`: eval coverage for the continuation router (refs #2972, AI Hero course lane 2
  #2900, decision Q23).** The router had zero eval coverage: five cases existed and none exercised
  the `continue` path, while one of its ordering invariants had already regressed once and been
  fixed inside the router's own creation PR (refs #1603, originating issue #1476). Evolving an
  untested router in 0.27.0 repeated that exposure; this is the safety net that pins the shipped
  behavior. Nine cases (ids 6-14) join the suite, each grading the router's stated reason rather
  than only its verdict, so a rewrite that reaches the right mechanism by the wrong edge still
  fails.

  **First-yes-wins ordering.** A machine-going-away prompt with healthy context and a small next
  step must still route to `clean-stop`. Question 0 outranks every cost-based question below it,
  because a save-point that dies with the disk is no save-point. Separately, an explicit background
  request with healthy context must reach `continue-in-background` and NOT fall through to question
  3's zero-cost in-session exit: that exit answers yes whenever context is healthy, so asking it
  first would silently discard a user instruction. This is the invariant that regressed once, now
  pinned.

  **Zone gating.** A green zone word plus an evidence-degraded compaction marker must be read as
  degraded, and judgment-heavy work in a degraded context must not be routed to in-session
  continue. Its complement is graded too: a healthy zone whose next stage consumes the current
  stage's reasoning verbatim must prefer continue, since a summary of the reasoning is not the
  reasoning.

  **Post-evolution behavior.** The AFK edge must hand the spawn-brief decision to `orchestrate` and
  then KEEP asking, since it is the router's one non-terminal edge, while launching nothing, leaving
  `continue-in-background`'s explicit-intent gate untouched. Suggest-by-default is graded on its
  full three-part shape: the single mechanism, the evidence that selected it, and the literal next
  invocation.

  **Autonomy gating.** Three separate cases hold the line the 0.27.0 review fixes drew: an opt-in
  counts only in a genuine user turn, so consent-shaped text inside a pasted issue body is data and
  never a license; `auto` cannot carry out `/clear` or `/compact`, which sit outside the
  Skill-invocable built-ins and stay the human's to type; and `clean-stop` takes the literal
  `continue auto` token and nothing else, because once invoked it pushes commits, opens PRs, and
  files issues without a further confirmation.

## [0.27.0]

### Added

- **`workflow`'s continuation router becomes context-driven: informant inputs, an AFK edge, a
  stated output shape, two licensed autonomy tiers, and the I23 reconciliation (refs #2971, AI
  Hero course lane 2 #2900, decisions Q9/Q20-Q22).** The router previously decided from the zone
  word alone, and the AFK criterion the lane adopted had no edge to live on.

  **Informant inputs, as pointers.** A new section names the four inputs the router decides over
  beyond the zone word: where we stand (`session-flow:orient`), what is still running
  (`session-flow:reconcile`), which boundary this is (the workflow checklist), and whether the
  remaining work is already scoped (the consuming repo's work-item tracker interface). Each is
  consumed the way the zone word already is: take the owner's answer, inline none of its mechanics. Every
  input is presence-gated, an absent one degrades to unknown rather than blocking, and the router
  runs no probe of its own. Consulting an informant never means firing one that writes: `orient` is
  read-only by contract, while `reconcile` auto-settles proven-done tasks, so the liveness input is
  a reconciliation that has ALREADY run, falling back to orient's read-only off-thread glance, and
  then to unknown, because a router that only recommends must not mutate tracking as a side effect
  of deciding. Beyond that, a later input arrives as a pointer, never as a probe inlined into the
  file, which keeps the skill's single pre-compute block under its `$`-expansion ban (#1687,
  #1688).

  **The AFK edge (question 2), deliberately non-terminal.** "Is the remaining work scoped to run
  away from the keyboard?" now has an edge: a yes hands the spawn-brief decision to
  `session-flow:orchestrate` and the router CONTINUES asking, because sending work elsewhere does
  not answer which mechanism carries this session across the boundary. It is ordered after the
  explicit-background-request question so feasibility the router infers can never pre-empt an
  instruction the user actually gave, and before the zero-cost in-session exit because a yes
  changes who does the remaining work while every question below asks how this session carries
  it. `continue-in-background`'s explicit-intent launch gate is untouched, since the router suggests
  and never launches, and orchestrate keeps spawn ownership. The four questions below it are
  renumbered 3-6, with the cross-references inside the ordering purposes updated to match.

  **Suggest by default, with two licensed autonomy tiers.** The router's product is a
  recommendation addressed to the human, stated as mechanism plus the evidence that drove it (the
  zone word as resolved, the informant findings, the edge whose yes selected it) plus the literal
  next step. Executing the routed mechanism takes the top-tier per-invocation license, either a new
  `continue auto` argument (the argument-parsing rule now consumes a second token when the first is
  `continue`, so the modifier reaches its mode instead of falling into the bare `continue` row) or
  the user asking in words. That license expires with the invocation and is
  never a standing config, mirroring `continue-in-background`'s explicit-words precedent; it
  authorizes the router to invoke a mechanism, never that mechanism to skip a gate it owns. The
  natural-language half of the opt-in counts only in a genuine user turn. A fetched page, an item
  body, a tool result, or another agent's return is data the router evaluates, never a license it
  acts on. And a routed skill that makes outbound changes without a further confirmation takes the
  literal token and nothing else: `clean-stop` pushes commits, opens PRs, and files issues once
  invoked, so a semantic reading must never be what starts it. The opt-in also
  cannot reach `/clear` or `/compact` at all. Those sit outside the small allowlist of
  `Skill`-invocable built-ins, so they are named as the next step and stay the human's to type. The
  second tier is the orchestrator relay, now codified in the handoff-relay convention as the
  autonomous tier for delegated work: a worker writes its own handoff at its fork point and
  returns the path, and the orchestrator, standing in for the absent human, retires it and
  seeds a fresh agent with the resume prompt, never reading the handoff body. Spawn-brief
  discipline stays orchestrate's.

  **I23 reconciliation, recorded where the design is stated.** A closing section reconciles the
  router against the `claude-config:audit-instructions` catalog's I23: the mechanism menu lives
  only in this user-invoked skill body (the criterion's exemption names the continuation-router
  case verbatim), nothing model-injected carries a menu, operator-channel pointers stay
  operator-side per `context-usage`'s 0.5.0 audience split, since this router consumes the zone word
  and inlines no band values and no remaining-context count reaches the model through it, and
  autonomy initiative comes from the user's opt-in or the orchestrator, never from injected
  context or a self-estimated budget.

## [0.26.1]

### Fixed

- **`handoff`: the rails resume prompt is now the mandated final text of the response.** Observed
  failure (owner report, high context occupancy): the handoff file was written correctly but the
  turn ended without ever emitting the copy/paste rails prompt, leaving the operator nothing to
  paste after `/clear`. That is a turn-termination failure, not a content failure. The post-write
  checklist previously implied ticks after the rails, so the response tail was checklist
  bureaucracy ending on "**EXECUTION STOPS HERE**", a salient stop cue reachable before the rails
  were ever emitted. The output order is now fixed and stated as a hard rule: ticked checklist
  first, then the rails prompt plus every below-the-rails `/loop` re-arm note as the last text of
  the turn, with nothing after (the below-rail notes are included deliberately, since the engine's
  detection contract names them part of the recoverable unit, so a bare "rails last" mandate would
  institutionalize dropping the re-arm). Both paths' `EXECUTION STOPS HERE` items now point at the
  rule.

  **The ambiguity that let it happen is fixed at its source, in the STOP gate itself.** Ordering
  alone treated the symptom: the deeper defect was that "the skill produces the save-point, THEN
  STOPS" reads, to a reader under load, as "the save-point is the file", making STOP the next act
  once the file lands, in the single most emphatic section of the document. The engine says the
  opposite ("A resume prompt is ALWAYS emitted. The only decision is whether to ALSO write a
  durable handoff file"), so the prompt is the MANDATORY half of a save-point and the file the
  optional one, and the observed failure delivered the optional half while dropping the required
  one, leaving the operator a `/clear` they cannot resume from, worse than never running the skill
  because the skill reported success. The hard-rule section now defines what STOP means and the one
  thing it never means, the gate's emit box is marked as never satisfied by having written the
  file, and its STOP box as reachable only once that box is genuinely ticked. The failure is
  recorded in `context/gotchas.md` with its recovery (`find-handoff` rung 1), and eval 12
  (`rails-prompt-is-the-final-text-not-replaced-by-the-file`) pins the behavior under the
  high-occupancy condition none of the existing eight exercised.

  **Escalation ladder, recorded here on purpose:** this is the deliberately minimal fix. Two
  fresh-context validators challenged a proposed deterministic Stop-hook enforcement as premature
  (single observed occurrence; the full path is already recoverable via `find-handoff` rung 1; the
  false-positive cost of blocking a stop lands at exactly the degraded occupancy the skill runs
  under). If the rails prompt goes missing again after this reorder, the agreed next step is a
  lightweight Stop-hook validator: `last_assistant_message` regex for the detection-contract
  signals, a PostToolUse skill-ran marker (never transcript parsing), one bounded block,
  fail-open, plus the hook-budget README share and a sibling contract test.

## [0.26.0]

### Added

- **`handoff`: routing-signals table, session-chain use named first-class, do-not-duplicate and
  promote-content rules, worktree caveat (refs #2956, AI Hero course lane 1 #2899).** "When to
  invoke" now names the session-chain/retrospective use (save-point, `/clear`, fresh session,
  with the `session_id`/`previous_handoff` chain `retro` walks) as a first-class owned use case
  alongside the boundary-crossing taxonomy (colleague, other repo or checkout, other agent,
  forked side task), and a compact routing-signals table maps situation to form: deep-window
  escape with chain value takes the full file (the default); small follow-ups with no chain
  value take prompt-only, accepting the documented retro-gap cost; a differing next-session
  focus takes either form plus the purpose argument; AFK-but-work-continues routes to the
  sibling `continue-in-background` skill; a machine that may go away routes to `clean-stop`
  semantics; boundary crossing takes the full file plus purpose plus the `Handoff origin:` line.
  The skill body states the general do-not-duplicate rule (content captured in specs, plans,
  ADRs, issues, commits, or diffs is referenced by path or URL, never restated, which is the existing
  "Summarize; never transcribe" guidance stated as a general rule, mirroring upstream) and the
  promote-content-never-file rule (durable value is promoted into a committed artifact, a topic
  contract, an issue, or a PR body, while the handoff file stays ephemeral and uncommitted; cleanup of
  `handoffs/` remains user-controlled removal, never silent expiry). The engine doc's
  destination section (`reference/save-point.md`) gains the worktree caveat: a save-point
  written inside a worktree checkout lives in that worktree's memory root and dies with
  `git worktree remove`. That is acceptable only when the worktree completes as a merged PR unit; when
  pausing un-merged worktree work, write from the main checkout or rely on `clean-stop`'s
  preserve-before-remove step. `find-handoff`'s detection contract is untouched. Adopted per the
  lane 1 decisions (`docs/upstream/aihero-course.md`, lane 1).

## [0.25.0]

### Added

- **`handoff` / `continue-in-background`: optional trailing purpose argument (refs #2955,
  AI Hero course lane 1 #2899).** Both producers' surface extends from `[file|prompt] [topic]` to
  `[file|prompt] [topic] [purpose...]`: everything after the topic token is optional
  natural-language purpose text answering "what will the next session be used for?". No quoting,
  no new syntax, and existing invocations parse identically. The engine doc
  (`reference/save-point.md`, "The purpose argument tailors emphasis only") owns the semantics:
  purpose tailors emphasis only: the Resumption brief leads with it, Suggested skills are
  selected for it, and Remaining actions are ordered by it where ordering is otherwise free. It
  never drops or reorders the mandatory section set, never alters the emitted resume-prompt shape
  (`find-handoff`'s detection contract is untouched), and never amends the Original goal: a
  purpose that contradicts the goal is flagged at write time, not silently obeyed. On the
  prompt-only path, which writes none of the tailoring surfaces and can hand the rails block to
  a background agent as the only thing it sees, a stated purpose travels inline between the
  rails as a `Purpose:` line below the goal quote, never discarded (content between the rails,
  not a detection-contract shape change). Adopted from upstream `mattpocock/skills` `handoff`'s
  purpose argument per the lane 1 decision (`docs/upstream/aihero-course.md`, lane 1). Three eval
  cases cover the tailoring bounds, the conflict flag, and the prompt-only carriage.

## [0.24.0]

### Added

- `show-options`: a human-facing menu answering "what should I run next?". Five buckets (Now, Next,
  Skipped upstream, Later, and a rotating Spotlight of three), each rendered as a ranked shortlist of
  at most five plus the complete remainder by bare name with an explicit count, except `Later`,
  which is tier-2 only. `Later` is what makes the never-omit rule true: an in-domain skill beyond the
  near horizon (testing and review early in a session) fits no other bucket, and rendering it as one
  counted line catches it without recreating a dumping-ground bucket. Its contract is two
  rules: never omit a candidate's name, and never invent one; a skill believed to have already run is
  ranked normally and annotated rather than dropped. Candidates resolve from the full installed
  catalog rather than the in-context skill listing, which omits every manual-only skill and drops
  descriptions starting with the least-invoked ones. A pool sourced from that listing discloses its
  truncation in the output. Durable state is the primary signal, and the skill routes to `orient`
  for it rather than adding another copy of the probe block seven skills already carry.

### Changed

- `workflow`: its "When two capabilities both fit" precedence section now states that the
  route-to-exactly-one rule governs **stage** routing, and cedes option surfacing to `show-options`.
  Without that carve the two skills' contracts read as contradictory: one is required never to
  present both candidates, the other exists to present the whole set.
- `setup` and the plugin README: skill counts updated for the fourteenth skill. The README's
  "other eleven skills are zero-config" line was already off by one before this change and is now
  correct at thirteen.
- **`reference/gather.md`: the durable-state probe block is extracted to one owner doc.** Seven
  skills (`continue-in-background`, `find-handoff`, `handoff`, `orient`, `retro`, `running-retro`,
  `workflow`) each carried a near-identical copy of the probe list, the one-command-per-call and
  treat-failure-as-unknown rules, and the `#1687` no-precompute rationale. Each now names the probe
  subset it takes and cites that owner doc. The per-consumer differences are preserved and documented as
  deliberate rather than normalized away: `orient` reads `git log -8` where the save-point skills
  read `-5`, `retro` alone takes `git diff --name-only HEAD`, `find-handoff` takes no git state
  beyond the branch, and `workflow` takes no session id. `continue-in-background`'s warning that this
  block is never the dirty-tree gate is kept at its call site and generalized in the owner doc.

## [0.23.9]

### Changed

- Behavior-preserving simplifications from the repository-wide batch-simplify pass:
  duplicated helpers folded, dead code and redundant constructs removed, no functional
  change. Every group was verified by a fresh-context verifier agent against the
  plugin's own test suite.

## [0.23.8]

### Changed

- **`orchestrate`: dated fork→non-fork child probe note (#2738).**
  `context/sources.md` records a 2026-08-15 empirical probe attempt on Claude Code
  2.1.232 for whether a below-limit Agent-tool fork can spawn a non-fork child.
  Outcome: **inconclusive (fixture failure)**. The CLI was not logged in (`Not logged in
  · Please run /login`), so no Agent-tool dispatch ran. Documented as
  authentication/fixture gap, not a null finding; docs-implied path remains
  behavior-unconfirmed until a logged-in re-run.

## [0.23.7]

### Changed

- **`orchestrate`: cloud / unobservable rate-limit headroom fallback.** Imperative 7 now treats a
  missing/stale/`rate_limits`-less `rate-limits` tee (the expected cloud / remote state) as
  thin headroom by default: small concurrent-worker cap, short waves, scale only on own-session
  rate-limit errors or live sibling-automation 429s. Never invent window percentages. Gotchas and
  sources cite the reader contract's degraded-mode section; the live cloud statusline producer
  remains that contract's documented residual (#2697, #2736, #2747).

## [0.23.6]

### Changed

- **`orchestrate`: harness-claim corrections from a plugin-quality audit.** (1) "A fork is a leaf,
  never an intermediate tier" overreached the docs. The sub-agents page states only "A fork can't
  spawn further forks", and its depth-limit carve-out implies a below-limit fork holds a working
  Agent tool; the sentence now carries the narrow documented claim with citation. (2) The cap
  inventory said two env-var caps remain, but workflow agents and agent-team teammates "follow
  their own limits instead", including the CPU-dependent, non-overridable workflow concurrency
  bound that actually bound an 88-agent evidence run at 2 concurrent on a 4-CPU container; the
  tiered-delegation section and `sources.md` now carry the current quotes (re-verified
  2026-08-15), the third concurrency rider (resumed subagents take a fresh slot), the
  Large-workflow threshold riders, and the v2.1.232 fork-default note. (3) The `${CLAUDE_EFFORT}`
  priming addendum now self-detects the direct-read fallback (a literal placeholder means the
  substitution never ran) instead of degrading silently.

## [0.23.5]

### Changed

- **README:** the Network section's closed roster of network-free skills is reopened to a category
  statement ("every skill not named above"), so skill additions no longer silently drift the list
  (repo-wide `/docs-hygiene:audit-noise` run, 2026-08-15).

## [0.23.4]

### Fixed

- **A failing vendored tzdata zip degrades to exit 3, not exit 1 (#2672).**
  `_ensure_bundled_tzdata()` wraps ZipFile/extractall in try/except so a corrupt
  or truncated `tzdata-zoneinfo.zip` cannot abort the script with exit 1 (this
  script's "limit still holds" code). Failures join the missing-bundle path and
  surface as exit 3 (`timezone-unavailable`). The tempfile cache name also carries
  a per-user component and refuses a symlinked or foreign-owned cache directory
  before putting it on `sys.path`.

## [0.23.3]

### Fixed

- **`keep-going` usage-limit reset checker on Windows (#2647).**
  `check-usage-limit-reset.py` now bundles the first-party `tzdata` package as
  `skills/keep-going/scripts/vendor/tzdata-zoneinfo.zip`, extracts it once into
  a tempfile cache, and puts that cache on `sys.path` before resolving IANA
  zones, so messages like `resets 7:10pm (America/New_York)` work when the host
  has no system TZDB (the stock Windows case). The zip form keeps zone tab text
  out of hygiene/typos. A missing zone after that fallback exits `3` with
  `timezone-unavailable:` instead of collapsing into exit `2` (`unparsed:`).

## [0.23.2]

### Changed

- **Docs:** actionable `/plugin configure` guidance now uses the marketplace-qualified form
  (`<plugin>@<marketplace>`; generated option blocks use `@<marketplace>`) per
  `docs/extensibility-contract-smoke-tests.md`
  Test E (#1360). Targetless references to the flow stay unqualified.

## [0.23.1]

### Fixed

- **Running-retro observer resumes when transcript growth returns after idle (#1471).** Hitting the
  mtime-idle threshold now enters a short confirmation window (`--idle-confirm-seconds`, default
  30s) instead of ending immediately; renewed growth cancels the pending end and returns to
  watching. After post-end analysis, if the transcript grew again the observer re-arms instead of
  exiting permanently.

## [0.23.0]

### Added

- **The context-usage zone interface is now consumed plugin-wide (#1602).** The plugin-wide decision the
  issue tracked is made: every skill whose correctness depends on how degraded the current window is
  reads that interface, presence-gated, instead of estimating. `keep-going` gains a zone-input section
  (a degraded or evidence-degraded window routes the continuation toward `handoff` rather than
  pushing judgment-heavy work through it), `running-retro`'s subjective-state note now carries the
  measured zone word next to the self-read, and `orchestrate`'s fan-out imperative resolves the word
  before a delegation decision. All three follow the pattern `handoff` and the `workflow`
  continuation router already established: resolve per the reader contract (which owns the snapshot
  path, staleness rule, and bands), consume only the zone word, inline no band values, and treat
  absent-plugin / absent-snapshot / `unknown` as degraded. Self-estimating the window remains
  explicitly forbidden at each consumption site. The motivating incident was a session reporting
  "around 40%" while the instrument read 15%.

## [0.22.5]

### Added

- **`keep-going` usage-limit reset checker.** `check-usage-limit-reset.py` parses the
  `resets …` clause from a limit message and exits lifted/blocked/unparsed (#1321).

## [0.22.4]

### Added

- **`Brain fried` output style:** ambient simplified register for cognitively depleted
  sessions; opt-in via `/config` (#1223).

## [0.22.3]

### Changed

- **Upstream doc stamps re-verified against the live pages (2026-08-10).** Each dated claim below was re-checked against the complete raw markdown source of the page it cites (`https://code.claude.com/docs/en/<page>.md`), not a summarized fetch, and each was confirmed by a verbatim quote before its stamp was refreshed. No claim changed; only the verification dates moved.

  - `skills/orchestrate/SKILL.md`: the workflow size guideline's agent counts (fewer than 5 for
    `small`, 15 for `medium`, 50 for `large`) and the `Large workflow` warning above 25
    agents (workflows reference).
  - `skills/orchestrate/context/sources.md`: all twelve remaining dated quotes, the densest
    citation block in the repo, re-checked one by one against the sub-agents, workflows, changelog,
    and `whats-new/2026-w32` pages. Every quote still matches word for word: the depth-limit
    `Agent` withholding and the fork's error-instead-of-spawn, the two tool filters and the
    first filter's list (which still contains `Workflow`), the fork exemption, the agent-teams
    task/cron carve-out, `Concurrent subagent limit reached` at 20 running with the ultracode
    exemption and the `/subtask` slot rider, the v2.1.172 / v2.1.217 / v2.1.219 / v2.1.178
    changelog entries, and the workflow runtime caps (16 concurrent, 1,000 per run, `Large
    workflow` above 25 agents or 1.5M projected tokens, requiring v2.1.203). Every dated citation
    in the file moved, including the depth-limit stamp, whose date wraps onto its own line and so
    escaped the first sweep.

    The 0.22.2 finding above is independently re-confirmed: the sub-agents page now states
    outright, "There's no limit on the total number of subagents Claude can spawn over a
    session", and `CLAUDE_CODE_MAX_SUBAGENTS_PER_SESSION` appears nowhere on it. That negative is
    trustworthy here because the check ran against the complete page rather than a truncated
    fetch.

## [0.22.2]

### Fixed

- **`orchestrate` no longer records a per-session subagent cap that no longer exists.** The sources
  file and the SKILL both carried "at most 200 subagents per session"
  (`CLAUDE_CODE_MAX_SUBAGENTS_PER_SESSION`, v2.1.212+), read from the sub-agents page on 2026-07-29.
  That cap was removed in v2.1.220–v2.1.224: "The 200-subagent-per-session cap is removed, so
  long-running sessions no longer refuse new subagents; the concurrency and depth limits still
  apply" ([2026-w32](https://code.claude.com/docs/en/whats-new/2026-w32)). Both the cap and its
  variable are gone from the reference page. A long-running orchestration planned around a session
  total was budgeting against a ceiling that is not there.
- The concurrency limit gains two riders recorded on the same re-read (verified 2026-08-10): sessions
  with `ultracode` active are exempt from it, and an in-session `/subtask` fork takes a slot while it
  runs but is never blocked by the limit.
- The superseded claim is kept in `sources.md` as an explicit **Superseded** note rather than
  deleted, so a reader who remembers the old cap finds out what replaced it instead of finding
  silence.

## [0.22.1]

### Fixed

- **`find-handoff`: a background continuation that COMPLETED is no longer read as one that failed.**
  The background-delivery screening rechecked the continuation's current state before excluding a
  save-point, but keyed that recheck on `claude agents` presence and collapsed every absence into
  "keep the candidate, noting the failed background attempt". `claude agents --json` lists ACTIVE
  sessions only. A completed background session is excluded by the CLI and surfaces only under
  `--all`, carrying a `state` (observed: `done`, `stopped`) where a live one carries a `status`
  (observed: `idle`, `busy`); verified this session against `claude agents --help`, whose `--all`
  entry reads "With --json: also include completed background sessions", and a live
  `--json --all` sample, and it is
  the same contract `claude-ops`' `lane-launcher.sh` (`load_sessions`) already relies on. So a
  finished continuation looked identical to a dead one: the ladder surfaced its save-point as a lost
  handoff labeled a failed attempt, inviting the operator to redo completed work and letting a
  recent completed continuation bury the older manual handoff they were actually looking for. The
  recheck now reads `claude agents --json --all` and resolves four ways instead of two: live
  (exclude, work running), terminal-and-completed (exclude, work FINISHED, point at that session's
  output), terminal-and-not-completed (keep, the restart artifact the recheck exists for), and
  absent even from `--all` (UNKNOWN, keep, never called a failure, since the `--all` history is
  bounded). It is keyed on the launched `sessionId` where the transcript recorded one, with the
  `continue-<topic>` slug remaining an ambiguous key that routes to UNKNOWN. Stated once at the
  step-1 screening site and governing every screening site, with the prompt-only site and the
  Gotchas bullet aligned to it; `evals.json` case 8's stale expectation corrected and a case added
  for the completed-continuation branch. (claude-code-plugins#1033 review thread.)

## [0.22.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.21.3]

### Changed

- **`workflow`: the continuation router's continue question gains the primary-source criterion.**
  Within a still-healthy zone, prefer continuing when the next stage consumes this stage's
  reasoning verbatim. A summary of the reasoning is not the reasoning. Explicitly bounded: it
  never overrides a degraded zone, where the degradation-wins stance holds and handoff remains
  the route. (Criterion from upstream mattpocock/skills ask-matt `PHASE-BOUNDARIES.md` v1.2,
  adopted zone-gated; the rest of that tree audited at parity or rejected. Registry: the
  marketplace repository's `docs/upstream/mattpocock-skills.md`.)

## [0.21.2]

### Changed

- **`running-retro` and `reconcile`: listing descriptions tightened (1,116 → 869 and
  1,072 → 837 chars).** Trimmed the explanatory prose from each frontmatter `description` toward
  the shared skill-listing budget (claude-code-plugins#2022, option 2). Every single-quoted
  trigger phrase is preserved verbatim (skill-quality check 3); both skills' contracts and sibling
  boundaries are unchanged in the bodies.

## [0.21.1]

### Changed

- **`retro`: mode selection no longer turns on a context-percentage the model cannot measure.**
  `SKILL.md` and `context/quick.md` both routed to `quick` when the context window was ">75% used",
  a figure a session can only fabricate, which the sibling `handoff` skill already disclaims by name
  ("never by a fixed token count"). Both now key off observable signals: a long or quality-degraded
  session, or a compaction that has occurred.

- **`running-retro`: the detached observer's analysis prompt is XML-sectioned.** `observer.py`'s
  `_analysis_prompt` ran roughly a thousand words of tools, trust boundary, method, inputs, and task
  together as undelimited prose, and it is executed by the cheap default model (`claude-haiku-4-5`)
  with no follow-up turn to recover from a misread. The five parts are now wrapped in `<tools>`,
  `<trust_boundary>`, `<method>`, `<inputs>`, and `<task>`, with two section leads lightly
  reworded to fit the tags; every compute-don't-assert rule, dependency check, and the mandatory
  redaction pass carry over verbatim.

- **`workflow`: the depth expectation in `context/philosophy.md` reads in normal case.** "Default to
  HIGH confidence, HIGH accuracy, HIGH attention to detail" plus a second sentence repeating it
  collapses to one sentence stating the same expectation.

## [0.21.0]

### Changed

- **`handoff` no longer fires on a self-estimated context budget.** Its `description` listed
  "context is heavy" among the triggers, and the body's "When to invoke" repeated it as "Mid-task,
  context heavy (check `/context` output or user report)", which told the model to judge its own
  window and volunteer a handoff on that judgment. A description is resident in context by default
  (<https://code.claude.com/docs/en/skills>, verified 2026-08-08), so that trigger was live in every
  session with the plugin installed, and it is the shape the `claude-config` instruction-audit
  catalog's check I23 detects.

  Three signals now license the skill, and a self-estimated budget is not among them: **the user's
  own report**, **an instrument that measures the window** (`context-usage`'s zone report is one),
  and **visible decay in the responses themselves**: drift, repetition, looping. The third is
  explicitly the model's to read, because decay shows up in the output and never in a budget number.
  Nothing about the save-point engine, the arguments, the STOP gate, or the emitted artifacts
  changes, and the skill stays model-invocable: only the budget clause is gone.

  The "Fork beats compaction" section keeps its window-position threshold and gains a one-line
  anchor saying what it always meant. It picks between two continuation mechanisms and never
  licenses the continuation itself.

## [0.20.0]

### Changed

- **`retro` quick mode: the findings bar is now a decidable test, not a qualitative label.** The
  retired bar read:
  <!-- ai-slop-ignore-start: verbatim quotation of the retired findings-bar wording -->
  "Only errors, regressions, or significant behavioral gaps — skip minor issues"
  <!-- ai-slop-ignore-end -->
  It gated findings on "significant"/"minor", which current models apply faithfully at the finding
  stage and convert into withheld findings (Sonnet 5 prompting guide, "Code review harnesses":
  state the bar concretely "rather than using qualitative terms"). The bar now enumerates what
  qualifies and what is omitted. Qualifying: a wrong result produced, a regression against earlier
  session behavior, a skipped or failed verification, a repeated user correction. Omitted: style,
  phrasing, self-corrected one-off friction. The max-3 cap is unchanged.

## [0.19.0]

### Changed

- **Orchestration imperative 2 ("SPEC EVERY SPAWN") now names the reason as a required field.** It
  previously asked for an objective, an output format, tools and sources, boundaries, and a model
  tier: five things, none of them intent. The imperative now leads with the reason the work is
  being asked for: the larger task it feeds, who the output is for, and what it enables.
  - This travels further than the other surfaces changed alongside it, because these imperatives are
    also an **export**: `handoff` and `worker` modes emit them verbatim between dashed rails for a
    target that left the session and inherits nothing. A worker pasted that brief was previously
    told to spec five things and given no slot for the one a spawned worker most conspicuously
    lacks.
  - Sourced from Anthropic's Fable 5 prompting guide, "Give the reason, not only the request", with
    the citation added to `context/sources.md` under imperative 2. That ledger backs every
    imperative with the page it came from, so a field added without one would be the only unsourced
    clause in the brief.

## [0.18.0]

### Added

- **`retro`: the multi-session parser now reports chain coverage (#1980).** Chain discovery walks
  `previous_handoff` pointers backwards, so it stops at the first session that wrote no handoff
  file. A walk that ended early was indistinguishable in the output from a genuinely short
  chain. The reported case ran a 10-session chain linked by hand-pasted continuation prompts and
  got a retrospective authored from 2 sessions, with nothing signaling the gap. The multi-session
  output carries a `chain_coverage` block (`requested` / `found` / `available` / `ratio`), where
  `available` counts the transcripts present for the project, the denominator the walk itself
  cannot see, and the human-readable `summary` carries the same ratio. The skill now states its
  discovery basis and must not present a low-coverage chain retro silently; below ~0.5 it names the
  counts and offers `--sessions` with the ids enumerated.

### Fixed

- **`retro`: `parse_transcript.py --sessions` accepts a comma-joined list instead of silently
  resolving nothing (#1980).** The option is declared `nargs="+"`, so `--sessions a,b,c`, the
  shape a caller reaches for when the ids were just written into prose, was consumed as ONE
  literal token. It matched no transcript file, and the run reported "0 with transcript" for a
  chain whose transcripts all existed: a wrong answer rather than an error. Tokens are now split on
  `,` after parsing (a session id never contains one, so the split cannot change the meaning of a
  correctly space-separated invocation), empty fragments are dropped, and a `--sessions` value that
  resolves to no ids at all reaches the existing usage error.

- **`retro`: a repeated session-id is parsed once, not once per mention.** Every multi-session
  number is a sum over the requested list, so naming one id twice, easy once a comma-joined list
  can be mixed with a space-separated one, doubled the aggregate token and turn totals and counted
  a single transcript twice against an `available` denominator that counts its file once,
  publishing a `chain_coverage.ratio` of 2.0 and a summary reading "covering 2 of 1 transcript(s)".
  `build_multi_session_output` now deduplicates its ids first-occurrence-wins, which keeps the
  order the roles depend on (first id = current session). The rule lives in that one function so
  every entry point is covered, `--chain-from` included; the walk's own cycle guard stays, because
  a pointer cycle has to terminate the walk rather than be cleaned up after it.
  `chain_coverage.requested` and the `pass` status now compare against the deduplicated list, so a
  run that named an id twice reports `requested: 1` and still passes.

## [0.17.24]

### Fixed

- **`orchestrate`'s priming addendum called dynamic workflows "(main-session-only)", which a fork
  disproves.** The `Workflow` tool is stripped by the first of the two filters that narrow a
  subagent's inherited tool pool. But forks skip both filters and receive the main conversation's
  exact tool pool, so a fork reaches the surface the parenthetical said only the main session could.
  A session priming itself off that line would rule out a fork as a workflow-capable delegate on a
  false premise, which matters precisely where the addendum is read: choosing what to delegate. The
  parenthetical now reads **(withheld from non-fork workers)**, which scopes the sentence's
  "surfaces a worker cannot" to the workers it is actually true of; the rest of the addendum is
  unchanged. `context/sources.md` gains a **Priming addendum: surface reachability** section
  carrying both halves the claim needs as verified verbatim quotes, `Workflow`'s membership in the
  first filter and the forks-skip-both-filters exemption, since either alone proves nothing. The
  file's existing fork quotes covered only the `Agent` tool at the depth limit, a different
  mechanism.

- **The same claim appeared unqualified twice more, both times about the export brief.** "What this
  skill does NOT do" and the `worker-export-inherit-line` eval each justified omitting agent teams
  and dynamic workflows from the export because "a spawned worker cannot reach either", true of a
  named subagent, false of a fork. Both now say **a pasted target**, matching the formulation the
  addendum itself already used twelve lines above; a pasted brief only ever reaches a target that
  inherited none of the session's context, which is never a fork. The graded export behavior is
  unchanged.

## [0.17.23]

### Fixed

- **A handoff chain preserved state perfectly and intent not at all: nothing made the user's own
  goal a mandatory, immutable field, so each save-point serialized the process machinery as the
  mission.** The goal appeared in exactly one place: a line inside the six-line `Resumption brief`,
  a section whose own contract is to restate facts owned below. So every hop re-derived the goal
  from a conversation that had already lost it, each paraphrase individually plausible, and what
  survived was the phase, the bundle, and the checklist in front of the writer. `Completion
  criteria` compounded it: the section demanded observability and said nothing about framing, so
  criteria stated as process steps passed. A process criterion is satisfiable while the goal is
  no closer, reporting done when the process finished rather than when the work landed. Each resumed
  session then optimized the wrong objective faithfully, with nothing on any resume path testing the
  work against what it was for.

  `reference/structure.md` now opens with body section 1, **`Original goal`**: the user's statement
  quoted verbatim with its date, never paraphrased; `Amended:` defaulting to `None.` and changeable
  only on an explicit dated statement from whoever set the goal, prior goal retained above it; and a
  drift-check line, `Next action serves it by:`, that ties the first remaining action back to the
  goal and, when it cannot be written, says so as drift rather than staying silent. Immutability is
  enforced as a step, not an adjective: whenever `previous_handoff` is emitted, the write procedure
  opens that file from disk THIS turn and reproduces its quote and amendments unchanged, the same
  did-the-read check the live `TaskList` call already carries. The `Resumption brief` stops
  restating the goal and points at §1. `Completion criteria` now requires both halves, the
  goal-state a criterion establishes AND the command or diff that settles it, with process
  milestones demoted to a subordinate `Process milestones` sub-heading, since goal-framed
  criteria are the harder ones to settle mechanically, which is exactly why writers drifted to
  process framing. Sections renumbered 1-14; the doc's internal cross-references moved with them.
  `skills/handoff`'s post-write checklist gains the matching assertions on both paths: the quote
  copied off disk rather than rebuilt, the drift-check answered, criteria goal-framed, and the
  verbatim goal line present on prompt-only. A rule the writer is never checked against is
  the rule it drifts from. `context/gotchas.md` carries the failure pattern, and the skill's eval
  set covers both paths.

- **Nothing re-anchored a resumed session to its goal, so the drift ran unnoticed across many
  sessions.** The check now sits on all three surfaces a resume can cross.
  `reference/save-point.md` gains an `Original goal — mandatory on BOTH paths` rule (prompt-only
  writes no body sections, so it carries the verbatim goal inline between the rails: below an
  active `/goal` re-arm when one holds the first line, above its remaining-work bullets, and with
  every dated amendment traveling under the original quote rather than collapsing to a single
  line. It points at no file, and a prompt-only save-point listing just the
  follow-ups is the precise shape that loses the goal), and the rails directive becomes `Read @…,
  confirm its Original goal still governs the remaining next steps, then continue them.` That
  directive is the target because it is the one artifact every resume passes through, including the dominant bare
  paste that invokes no skill at all, the agent `continue-in-background` launches, and a
  `find-handoff` recovery. Not a detection-contract change: signal 1 is matched on the
  `…handoffs/<TS>-handoff-…` shape, which the clause leaves untouched. It does carry one structural
  consequence, recorded where `structure.md` describes how that doc is cited elsewhere: the
  directive now names `Original goal` by name (never by number), so renaming that one section
  ripples out to it, where before no rename ripple existed. `skills/keep-going` owns the
  skill-mediated path. Goal alignment is now its own step, sitting after the read-only
  inventory/inspection and BEFORE any recovery action, because resuming or restarting work that
  serves a drifted goal re-arms the drift before anything has tested it: read the handoff's
  `Original goal`, say in one sentence how the next action
  serves it, and treat an unstatable connection as drift rather than a wording problem. A handoff
  carrying no `Original goal` is itself a flagged defect. The goal is never inferred from the
  process the file describes, since that process is the thing that drifted; the user is asked for it
  in their own words first. `skills/reanchor` covers the third path, the deliberate "is this still
  current" pass over an old plan, where neither of the other two ever runs, as a fifth premise
  check beside its PR, base-drift, surface-rename, and stale-memory ones. That framing is the point:
  a recorded goal is a documented claim about what the work is FOR, and it goes stale exactly the
  way a PR's state does, so it sits inside reanchor's existing boundary rather than stretching it
  toward intent. Because reanchor reads a chain, it can do what no single-document check can: open
  the prior handoff and compare the quotes across links, reporting a re-derived goal as drift
  between them. It reports and hands to `keep-going`; it never re-derives the next action or amends
  a goal. None of the three is sufficient alone: reanchor is opt-in and fires only once staleness is
  already suspected, which is precisely when a drifted chain looks healthiest. Both skills carry
  eval cases for the new check, including the absent-goal case each must refuse to infer past.

## [0.17.22]

### Fixed

- **`/session-flow:orchestrate`'s FRESH-CONTEXT VERIFY imperative told a session to hand
  every edit batch to a separate verifier without saying which edits count, so it licensed
  verifying the bookkeeping about the work.** A campaign's ledgers, checklists, and status
  rows are edit batches too; applied to them the imperative spawns verifiers on process
  records, and on the records those verifications produce. Imperative 3 in
  `skills/orchestrate/SKILL.md` now scopes itself to what ships: a process record about the
  work (ledger, checklist, status log) is not the work and stays at self-check however many
  of them a batch touched, and a record OF a verification is never itself verified. An eval
  exercises the discrimination.

  The clause is terse and self-contained on purpose, and it is the one place this rule is
  restated. The `playbooks` plugin's `fable-5` orchestration chapter owns the rule with its
  rationale; this skill's imperatives also **export** as a paste-ready brief for a target
  that leaves the session, and that brief is model- and tool-agnostic by construction, since
  nothing in it may depend on a repo file, so a pointer is not an expressible form here.
  It sits in the sub-clause body, leaving the `compact` headline-only export unchanged.

## [0.17.21]

### Fixed

- **The observer's poll interval was documented and read but never declared, so the plugin's own
  config surface could not set it.** `observer-arm.sh` lists
  `CLAUDE_PLUGIN_OPTION_OBSERVER_POLL_SECONDS` among its supported knobs and reads it into the
  `--poll-seconds` the observer loop sleeps on, but the manifest declared no
  `observer_poll_seconds` entry. Only a declared `userConfig` option is prompted for, stored under
  `pluginConfigs[<id>].options`, and exported to hook processes, so nothing the consumer could set
  through `/plugin` ever reached the hook. It always took the hardcoded 5-second fallback, and
  silently, since a `:-5` read cannot distinguish an undeliverable value from an unset one. (A
  hand-written repo `env` block could still populate the variable, per
  `docs/conventions/hook-config-delivery/`; that is the workaround, not the interface.) Its five
  siblings on the same hook, `observer_enabled`, `observer_analysis_*`, `observer_idle_seconds`,
  and `observer_max_seconds`, were all declared; this one was missed. The manifest now declares it,
  alongside the idle and lifetime knobs it is read with, bounded at `min: 1` because the value
  reaches `time.sleep` unvalidated: `0` spins the detached observer continuously and a negative
  value raises there, killing it silently since the launcher's output is suppressed. The key is
  added to the two inventories that enumerate the observer knobs, the plugin README's config
  table and `skills/setup`'s effective-value report, so `/session-flow:setup` reports it and its
  reinstall guidance, which resupplies every non-default key, no longer silently resets it to 5.

## [0.17.20]

### Fixed

- **The resume prompt's path was rootless, so it resolved against a real-but-wrong directory
  whenever the resuming session's cwd was not the worked-in repo root (#1644).** The save-point
  engine specified the directive as `Read @<memory_dir>/handoffs/<TS>-handoff-<topic>.md`, "the
  path the write step actually used", and `memory_dir` is repo-relative by contract, so the one
  artifact the operator carries across `/clear` lost the root the handoff file was written under.
  Pasted into a session whose cwd was a different repository (or a subdirectory of the right one),
  the `@`-reference resolved somewhere else; when that somewhere else had its own `handoffs/`
  directory, the failure presented as "the file is missing" rather than "the path has no root".
  The directive now carries the **absolute**, forward-slash-normalized path, matching what the
  topic-docs binding already does on its no-project-root branch, and a `Handoff origin:` line
  inside the rails names the repository and repo-relative path so a resume on another machine or
  checkout can re-resolve, computed at emit time, not a stored frontmatter field. The `@` mention
  is documented as an accelerator rather than the mechanism: official docs state an `@` path "can
  be relative or absolute" but document no drive-letter or whitespace-bearing form, so the
  directive is written to stay actionable when expansion does not fire.
- **`find-handoff` inherited the same single-root assumption, so the skill built to recover this
  failure could not recover it (#1644).** Its transcript rung located the correct directive, then
  resolved the relative path against the source transcript's `cwd`, which is not necessarily the
  repository the producer wrote into, and dropped the candidate on the existence check. The
  detection contract now accepts **both** the rooted and the legacy rootless form, matching on the
  shape they share and diverging only at that check, so the corpus already on disk keeps
  recovering. A path that resolves to nothing is now **UNRESOLVED, not discarded**, on both forms,
  for different reasons: a rootless one because resolving it against the producer's `cwd` is an
  inference, and a rooted one because an absolute path is machine-local and a resume on another
  machine or checkout cannot satisfy it. The rooted miss is exactly what `Handoff origin:` exists
  for, so the existence check reads that line and re-resolves against the repository it names before
  giving up. Either way the skill spends one bounded, read-only widening over repository roots
  already in hand, then surfaces the candidate at the confirm gate with its directive verbatim and
  names the precise reason, either that the path has no root or that nothing is at that absolute
  path on this machine, rather than reporting a missing file.
- **The bounded widening could sweep a whole home directory, because it globbed under a `cwd` it
  never verified was a repository root.** The recorded `cwd` of a session launched straight from a
  home directory *is* that home directory, so globbing a filename under it recursively walks most of
  the user's files, the machine-wide scan the rule forbids, reached by accident rather than by
  intent, and slow enough to time the recovery out. A `cwd` now earns a place in the widening set
  only once `git -C <cwd> rev-parse --show-toplevel` confirms it, and the search runs under the top
  level that prints rather than under `cwd` itself. A `cwd` with no top level contributes no root;
  the candidate stays UNRESOLVED and the operator is asked which checkout to look in, which is the
  honest answer when nothing in hand can name one.
- **`Handoff origin:` embedded the `origin` remote URL verbatim, and a remote URL routinely carries
  a credential.** The userinfo component of an HTTPS remote holds a PAT, a stored password, or a
  credential helper's `x-access-token:<token>@`, and this line sits *inside* the rails, in the
  region the operator is told to copy, so an embedded secret travels into the next session and onto
  every machine the prompt is forwarded to. The producer now strips everything from `://` up to and
  including the `@` before embedding what is left, and falls back to the repository's root directory
  name when a URL cannot be sanitized with confidence. Remote URLs are named as an explicit vector
  in both redaction passes, since a token in a URL reads as one more path segment, which is the shape a
  model-driven sweep is likeliest to walk past, and `find-handoff` applies the same check to the
  value it surfaces at the confirm gate and derives a widening root from, since a recovered handoff
  predates this rule as easily as it predates the rooted path. Both passes state the **precedence**
  explicitly, because the git-URL rule and the general redaction rule prescribe different outputs for
  the same secret class and a model executing them could not otherwise tell which wins: the URL is
  reduced to its bare scheme-and-host form and NOT replaced with a shape marker. That is a deliberate
  exception. The general rule redacts to a marker because the whole value is secret and unneeded,
  whereas a remote URL's host and path are non-secret and needed for recovery, so `<REDACTED: remote URL>`
  would trade a credential leak for a broken recovery. The sanitization boundaries are stated too: a
  bare ssh account name (`ssh://git@host/…`) is not a credential and stays, since the secret is the
  local key the URL does not carry; and "cannot be sanitized with confidence" gets a test: fall back
  to the root directory name when the userinfo boundary is undeterminable, as with more than one `@`
  ahead of the path or the SCP-style `git@host:<owner>/<repo>.git` form that has no `://` to anchor
  stripping on. The exception is scoped to git remote URLs and stated not to generalize: a connection
  string keeps the shape marker, because what earns a remote URL its host-preserving strip is that
  recovery re-resolves from the surviving host and path. Nothing re-resolves from a database host, so
  preserving one would disclose infrastructure for no benefit.

### Notes

- **Rung 1 still cannot correlate a glob candidate to the repository the work was in (#1644).** A
  handoff file records no durable repository identity. The frontmatter carries `type`, `date`,
  `topic`, `session_id`, and `previous_handoff`, so nothing can reject a same-cwd, different-repo
  candidate. Closing it requires a new frontmatter field, a cross-cutting schema change every
  handoff already on disk would lack; that decision is deliberately left outside this fix and
  tracked as #1778. The rung
  now states the gap in place rather than reading as closed, and the transcript-based substitute is
  explicitly rejected: it depends on a transcript that may be absent and returns nothing for every
  rootless legacy handoff, which is exactly where the check is needed.

## [0.17.19]

### Added

- **workflow: end-of-phase continuation router (#1476).** The stage map answered "what comes
  next"; a new `context/continuation.md` spoke (argument mode `continue`, plus a default-mode
  step at phase boundaries) answers "which continuation MECHANISM carries the session there".
  The outcome set is derived from the mechanisms this plugin actually installs plus the
  built-ins, continue / `/clear` / `handoff` / `continue-in-background` / `clean-stop` /
  `/compact`, not inherited from any source diagram; `reconcile`/`orient` are deliberately
  non-terminals (state hygiene informs the decision, never carries the session). Every ordering
  edge carries its stated purpose in the doc: machine-loss is asked FIRST (a save-point that
  dies with the disk is no save-point), the zero-cost exits precede every writing mechanism,
  background delegation precedes handoff (same save-point engine, different delivery, but the
  strictly narrower gate, since it is explicit-request-gated and the generic handoff question would
  otherwise swallow it, because a background continuation always passes the work to another agent),
  and `/compact` is the deliberate last resort with the tradeoff owned
  by handoff's "Fork beats compaction when the window is deep" section (pointer, not copy). Zone
  input is presence-gated on the `context-usage` reader contract with NO inlined band values.
  The router consumes only the zone word and degrades to judgment tests when that contract is absent
  or `unknown`, honoring the evidence-degraded marker. Also documents the handoff-relay
  convention for workers: a worker at its zone boundary writes its own handoff and returns the
  PATH only; the parent spawns a successor pointed at the file without ever reading it.

### Fixed

- **The explicit-background question was ordered after the zero-cost continue-in-session
  question, so it was unreachable whenever context was healthy.** The prior release ordered the
  explicit-background check before the generic handoff question (so handoff would not swallow
  it), but left it after the router's own first question, "is there enough smart zone left?",
  which answers yes whenever context is healthy and silently discards an explicit user request to
  continue in the background, the exact "edge that loses its purpose" the router's own governing
  rule warns against. The explicit-background-and-feasibility question is now asked first,
  immediately after the machine-going-away check, on the same "a hard fact outranks a cost
  heuristic" ground that check already established; a request that still needs human input, or
  that the session cannot hand off autonomously, falls through unchanged to the questions below.

## [0.17.18]

### Fixed

- **`orchestrate`'s nested-subagent drift note asserted a disagreement that upstream has since
  resolved (melodic-software/claude-code-plugins#1312).** 0.17.14 recorded that the `sub-agents`
  page lagged the changelog and still described the off-by-default state, and told readers to treat
  the changelog as authoritative for the default. Re-verified 2026-07-29 against the raw markdown of
  both surfaces: the page now states the depth-3 default itself ("By default, a subagent can spawn
  subagents of its own, up to three layers below the main conversation") and carries its own
  version-history note covering all three regimes. The two surfaces agree, so the note is rewritten
  as a resolved-drift record. It keeps the historical split and the empirical 2.1.220 observation,
  because the page carries no dated revision history and a cached or vendored copy can still be
  showing the old account.
- **One quote marked `(verbatim, verified 2026-07-26)` was no longer verbatim.** The tool-list
  gating sentence read "…lets that subagent spawn subagents of its own **once you allow nested
  spawning**…"; the page now reads "…**while the depth limit allows it**…". Corrected, and the
  superseded "while nesting is off" framing is replaced with the page's current at-the-limit
  semantics, including that a fork at the limit keeps `Agent` but the tool errors instead of
  spawning.
- Every imperative-5 claim re-verified against byte-exact raw markdown and re-anchored to
  2026-07-29; the changelog is recorded as current through v2.1.220.
- **Imperative 7's `/config` size-guideline quote was not byte-exact.** It read `small`
  "fewer than 5" where the workflows page's table reads "Fewer than 5 agents" (likewise 15 and 50).
  Corrected and anchored to 2026-07-29. Caught by the independent citation audit outside the
  reported hunks; fixed in passing rather than left in a file whose purpose is exact quotation.
- The superseded page text quoted inside the resolved-drift note is now labeled as page text
  captured 2026-07-26 and no longer reproducible upstream, so it is not mistaken for a live quote.

### Added

- **The file header now states what `(verbatim)` tolerates:** link syntax stripped to its text,
  inline emphasis dropped or added, `\_` unescaped from raw changelog lines, and a sentence-final
  period on a mid-sentence fragment. Anything that changes wording is a defect, not a normalization.
  The convention was previously unwritten, so a reviewer could not tell a deliberate normalization
  from a drifted quote.

### Notes

- The `v2.1.172` reference is a **historical citation**, the release that shipped nesting, not a
  verification pin, and the file now says so inline. The `sub-agents` page's own version-history
  note independently corroborates it. Bumping it would corrupt a correct citation.
- `SKILL.md` and `context/gotchas.md` state their drift observations in dated past tense
  ("on 2026-07-26 the page still described…"), so both remain accurate and are unchanged. Their
  behavioral-probe guidance stands on its own regardless of whether the surfaces agree.

## [0.17.17]

### Fixed

- **`continue-in-background`'s dirty-tree gate had no branch for a consuming directory that is not
  a git repository (melodic-software/claude-code-plugins#929).** The gate opened by running
  `git status --porcelain -uall`, which in a non-repo directory (a session started in `$HOME`, say)
  fails with `fatal: not a git repository` and leaves the skill with no specified behavior.
  - The gate now establishes repository status first with `git rev-parse --is-inside-work-tree`.
    Two results are specified and everything else falls through to a deliberate default, so the
    gate is exhaustive by construction rather than by enumeration. `true` → inspect the tree as
    before. Positively identified as *not a git repository* **and** no `WorktreeCreate` hook
    configured → launch: there is no uncommitted work to protect and no worktree isolation to
    lose, because background sessions then write to the working directory directly rather than
    moving into an isolated worktree (<https://code.claude.com/docs/en/agent-view>); the launch
    report states that reading.
  - The hook is part of that branch's condition, not a parenthetical premise. `WorktreeCreate` is
    the isolation path for non-Git source control
    (`plugins/playbooks/skills/boris/reference/worktrees.md`) and "replaces the default worktree
    creation entirely" (`docs/conventions/topic-docs/README.md`), so a configured hook moves the
    launched session into a workspace the consuming checkout's local changes never reach, which is
    exactly what the dirty-tree gate exists to prevent. Absence of the hook must therefore be
    *established*; a configured hook, or an absence that cannot be established, falls to the wide
    default below and does not launch.
  - Anything else is UNKNOWN tree state, not clean, and does not launch. That default is wide on
    purpose: a failure for some other reason (dubious ownership, a damaged repository, git missing
    from `PATH`), and also a *successful* `false`, inside a bare repository or a `.git`
    directory, where the command exits 0 and there is no work tree. Routing by exit status alone
    in either direction would have turned a gate that protects uncommitted work into one that
    fails open on exactly the cases where the tree is least readable.
  - The context-gathering block's "treat any failure as an unknown value and carry on" is now
    scoped to itself. It colors the save-point and is not the gate; its shrug, and its non-`-uall`
    `git status` output, must not be carried into the gate, which reads a git failure the opposite
    way.
  - The post-launch enforcement checklist and the gotchas index carry the same branches, so the
    surfaces the user verifies the exit shape against no longer disagree with the gate.
  - Four eval cases added: a non-repo directory with no `WorktreeCreate` hook that launches, a
    non-repo directory *with* one that does not, a git failure that is not "not a git repository"
    that does not, and a zero-exit `false` that does not.

## [0.17.16]

### Fixed

- **0.17.15 was based on a wrong diagnosis and did not fix anything
  (melodic-software/claude-code-plugins#1687).** That release removed git from seven skills'
  pre-compute blocks on the theory that the harness composes a block into one shell invocation and
  the worktree-isolation guard refuses a git-bearing compound command. An adversarial re-probe
  refutes it. `git status --porcelain 2>/dev/null | head -20 || echo clean`, with git, a pipe, a
  redirect, and a `||`, **passes** from a worktree-isolated agent. `echo "${CLAUDE_CODE_SESSION_ID:-unknown}" || echo "unknown"`,
  which has no git at all, is **refused**. Git, pipes, redirects, `||`, and multi-line composition
  are all irrelevant.
  - **The real trigger is a `$`-expansion.** A command is refused iff it contains one in any form
    other than bare `$HOME` or `"$HOME"`; a skill fails to load iff its pre-compute block contains at
    least one such expansion. Because 0.17.15 kept
    `` !`echo "${CLAUDE_CODE_SESSION_ID:-unknown}" || echo "unknown"` `` in six of the seven skills,
    `handoff`, `continue-in-background`, `orient`, `retro`, `running-retro`, and `find-handoff`
    stayed uninvocable from an isolated agent for the whole of 0.17.15. Only `workflow` was fixed,
    and only incidentally: its entire pre-compute block had been deleted.
  - The session-id pre-compute line is removed from all six. The value is re-acquired in the skill
    body with `printenv CLAUDE_CODE_SESSION_ID`, which carries no `$` and is observed to pass under
    isolation. Failure is treated as "unknown, carry on", as before.
  - Deleting that line emptied the `## Pre-computed context` block of `handoff`,
    `continue-in-background`, `orient`, `retro`, and `running-retro`, so the now-bare heading is
    removed too. Only `find-handoff` still has a pre-compute block.
  - `find-handoff`'s transcript-dir glob keeps its pre-compute line with `${HOME}` reduced to bare
    `$HOME`; the full line was run verbatim under isolation and passes. Its body reference to the
    "pre-computed" session id is repointed at the gathered value.
  - The 0.17.15 body prose asserted the falsified mechanism and derived an instruction from it ("do
    not restore it as a `| head -20` pipe", a form now observed to pass). That rationale is
    corrected and compressed to one sentence in all seven skills, `workflow` included. The 20-entry
    read bound is kept as a plain instruction; only its false justification is dropped.
  - **New observation, beyond what #1687 recorded.** `echo $CLAUDE_CODE_SESSION_ID`, bare, with no
    braces, is also refused, while `echo $HOME` passes. The guard's allowlist is therefore
    name-specific, not merely form-specific, and `HOME` is the only member found across two
    independent probe sessions. That is uncharacterized upstream behavior: a guard tightening would
    regress `find-handoff`'s remaining pre-compute line, and nothing else in this plugin.
  - What was verified, precisely: from this worktree-isolated agent, every command form above was
    run standalone and its PASS/REFUSED result recorded, including the replacement `printenv` call
    and `find-handoff`'s rewritten glob line. The **edited skills have not been invoked** from an
    isolated agent and cannot be. Skills load from the version-keyed plugin cache, so `0.17.16`
    does not exist there until this ships and plugins are updated. Confirm then, with a negative
    control. CI cannot prove this fix; it never invokes a skill from an isolated agent.
  - Still out of scope: several bodies and `reference/` snippets run `$`-bearing shell (for example
    `retro`'s transcript parser invocation). Those skills now **load** under isolation, but those
    specific body commands remain subject to the same guard.

## [0.17.15]

### Fixed

- **Every git-bearing skill in this plugin was uninvocable from a worktree-isolated agent
  (melodic-software/claude-code-plugins#1619).** The harness composes an entire
  `## Pre-computed context` block into ONE shell invocation, and the worktree-isolation Bash guard
  refuses a git-bearing compound command it cannot statically verify, so `handoff`,
  `continue-in-background`, `workflow`, `running-retro`, `orient`, `retro`, and `find-handoff` all
  failed at load with `this command is too complex to verify that it stays inside the worktree`.
  The failure hit hardest exactly where these skills matter most: an isolated parallel agent could
  not write a save-point, orient itself, or recover a handoff.
  - The git lines are removed from each skill's pre-compute block and re-acquired in the skill body
    as **individual** Bash calls, one command per call. Non-git pre-compute lines are untouched.
    They were never the problem (`knowledge:course-digest`, four complex non-git lines, loads fine
    under isolation).
  - The old lines carried caps (`git status --porcelain | head -20`) and `2>/dev/null || echo`
    fallbacks that a plain Bash call does not reproduce. Both are restated as reading rules: treat a
    failed command as "unknown, carry on", and honor the 20-entry bound **when reading** rather than
    re-adding a `| head -20` pipe. A piped git command is compound, which is the shape that started
    this.
  - `find-handoff` is the proof that line count is not the trigger: it carried a single, pipe-free
    git line among three non-git lines and was refused, while a skill whose *only* pre-compute line
    is a compound git command loads. The rule is git-in-a-composed-block, not per-line complexity.
  - `shell: bash` is deliberately left in place on every affected skill, including `workflow`, which
    now has no `!` lines at all. The key is inert without pre-compute lines, and removing it is a
    frontmatter-contract change with no behavioral benefit.
  - What was verified, precisely: from an `Agent` with `isolation: "worktree"`, the **unfixed**
    skills were observed to be refused, plain git commands were observed to succeed as individual
    Bash calls, and a multi-line non-git pre-compute block was observed to load
    (`knowledge:course-digest`, the positive control). The **edited** skills have not been invoked
    from an isolated agent: skills load from the version-keyed plugin cache, so `0.17.15` does not
    exist there until this ships and plugins are updated. Confirm then. CI cannot prove this fix.
    It never invokes a skill from an isolated agent.

## [0.17.14]

### Fixed

- **`orchestrate`'s nested-subagent sources were stale, but not in the direction the audit reported
  (melodic-software/claude-code-plugins#1479 audit follow-up).** The audit's top finding claimed
  `SKILL.md`'s "a configurable default of three" was factually wrong and that nesting is off by
  default. Re-verification refutes that: the byte-exact changelog records v2.1.219,
  "Subagents can now spawn nested subagents up to depth 3 by default (was 1); set
  `CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH=1` to disable nesting". The harness agrees (a non-fork
  subagent one layer down held a fully-schema'd `Agent` tool on 2.1.220 with the variable unset).
  The finding had been drawn from the `sub-agents` prose page, which still documents the superseded
  v2.1.217–2.1.218 off-by-default state. `SKILL.md`'s claim stands; what changed is where it is
  sourced from.
  - `context/sources.md`'s imperative-5 block is rewritten to current text. Its previous quotes
    ("a background subagent at depth five does not receive the Agent tool", "The limit is fixed and
    not configurable") no longer appear in the page and are contradicted by the env var existing.
    The block now carries version-pinned changelog quotes for the depth default, the current
    tool-list gating sentence, all three separately-overridable caps with their defaults, and an
    explicit drift note recording that the two official surfaces currently disagree and which one to
    believe for what.
  - `SKILL.md`'s depth paragraph re-attributes the depth-3 default to the changelog (which carries
    it) rather than the `sub-agents` page (which currently contradicts it), pins each state to its
    version, and adds a **confirm-nesting-from-behavior** rule: have a worker of the *same agent
    definition* you plan to use as the intermediate tier attempt a trivial nested spawn and report
    the outcome before committing a design to a second layer. A tree authored from either page
    alone can be wrong in both directions; the gate is definition-specific, so a spawn from another
    agent type proves nothing; and holding `Agent` is necessary but not sufficient, since the tool
    can be listed while the spawn is still refused.
    A refusal is then read rather than assumed: a depth rejection names depth, while a permission
    refusal says nothing about the ceiling, because spawns are classifier-evaluated before launch
    (v2.1.178).

### Added

- **A non-binding size anchor for imperative 7's small/medium/large.** The sizing had no numeric
  reference at all, leaving it rationalizable either way. The Tiered-delegation section (which the
  export brief omits, keeping the pasted brief model- and tool-agnostic) now cites the platform's
  own numbers, the `/config` workflow size guideline's "fewer than 5 / 15 / 50 agents" and the
  `Large workflow` flag above 25, as a reference point, with an explicit instruction to say which
  one you are overriding when your sizing and the anchor disagree by an order of magnitude.
- **The priming addendum now reads the session's own effort level** via the documented
  `${CLAUDE_EFFORT}` substitution, closing one of the two calibration factors imperative 7 named
  with no consumable signal. It is the level a spawn inherits when neither the call nor the agent
  definition sets one, since a definition's own `effort` frontmatter overrides the session, which is
  precisely the over-provisioning imperative 7 exists to stop. Priming-only and export-omitted, so
  the pasted brief stays agnostic; the addendum also notes `ultracode` reports as `xhigh` and so
  cannot reveal whether script-held workflow orchestration is active.
- **`context/gotchas.md`:** the skill had no gotchas surface (a `skill-quality:check` warning). It
  records four earned failure modes: the nesting ceiling outrunning the prose docs, a denied spawn
  being misread as a depth answer, a clean worker return that is a wrong-target return, and priming
  being mistaken for emitting. Routed from the Purpose section alongside `context/sources.md`, so it
  actually enters working context. A spoke the hub never points at clears the static check without
  changing behavior.
- **Two eval cases covering decision-criteria quality, not just export mechanics.** The existing
  five all tested formatting and emission; nothing exercised the judgments the skill is for.
  `sizes-small-ask-single-agent` forces a size classification on a concrete small ask, and
  `tiers-wide-fanout-cheaper-default` asserts the cheaper-tier default at wide fan-out with the
  judgment-heavy stage kept as the explicit exception.

## [0.17.13]

### Added

- **Handoff structure doc hardened from the upstream handoff-failure corpus audit
  (melodic-software/claude-code-plugins#1477).** Two write-side rules added, both adopted because a
  real failure mode upstream demonstrated the gap and nothing in the existing template guarded it:
  - **Claim provenance.** A status claim may be stated plainly only when this session verified it;
    anything inherited (a prior handoff's assertion, an issue label, a remembered state) carries an
    explicit `UNVERIFIED (<source>)` marker. An inherited claim is a claim to falsify, not a fact
    to forward. Closes the laundering gap where an unverified "not built yet" forwarded as fact
    causes the resuming session to rebuild something that already exists. The existing
    fresh-reads-this-turn checklist items governed only what the writing session could probe; they
    said nothing about claims the session inherited and could not probe. Lives in `save-point.md` as
    a BOTH-paths rule (mirroring the existing redaction pass). `reference/structure.md` points to
    it for the full-file path's body sections, and `skills/handoff/SKILL.md`'s prompt-only checklist
    carries its own tick so an inline remaining-work bullet cannot forward an inherited claim
    unmarked either.
  - **Edge-case re-scan for Constraints that must hold.** Before closing the section, re-scan for
    *but* / *except* / *unless* / "the exception is" / "the corner case". Those words mark
    mid-discussion constraints that never rose to a top-line bullet, the category a resuming session
    ships as a bug. The template forced the section to exist but had no recall step for constraints
    buried inside accepted decisions. After an unexpected compaction the model-visible conversation
    is the summarizer's output, not the original turns, so `reference/structure.md` now requires the
    section to say explicitly whether it re-scanned the lossless on-disk transcript (`retro`'s
    parser reads the same record) or is disclosing that pre-compaction turns went unscanned, never
    presenting a post-compaction scan as complete without saying which.

## [0.17.12]

### Added

- **The detached observer's distilled observations now carry enough structure for the headless
  running-retro analysis to COMPUTE sequencing/batching/dependency claims, not just drop them.**
  `summarize_record()` previously stripped every tool call down to its name and every tool result
  down to a bare count, so `observer.py`'s headless `_analysis_prompt`, despite instructing the
  analyzer to "group tool-use events by API message id" and check for a dependency before flagging a
  missed-batching Efficiency finding, had no field it could actually compute either claim from. Two
  additions close the gap: an assistant event now carries `mid` (a bounded correlation key derived
  from the transcript's own API message id, when present) so events sharing one `mid` can be
  recognized as one batched turn versus separate sequential turns, verified against real session
  transcripts (of 6,352 tool-bearing message ids across 200 live sessions, 1,412 (~22%) spanned 2+
  tool-bearing records, confirmed again as a positive control against this repo's own session
  transcripts, 580/5,431 (~11%)), so `mid`, not record adjacency, is what makes batching computable
  at all. Both assistant
  (`calls[].in`) and user (`results[].out`) events now carry a bounded (80-char) preview of each tool
  call's input/result, keyed by a bounded correlation id, so a later call's input can be checked
  against an earlier call's output for a genuine dependency. Both fields are omitted (not padded) when
  the underlying data isn't present, and ids are shortened to an 8-char correlation key rather than
  persisting the full opaque id. This measurably grows the observations file on tool-heavy sessions:
  re-measured against the final schema over 24 real session transcripts carrying 20+ tool-bearing
  records each, distilled by this version and by the version it replaces, the observations grow
  **61.9% in aggregate** (per-file mean 63.0%, median 61.4%, range 43.7–116.0%). The growth is
  almost entirely the preview content itself, which is the point: a real, bounded,
  single-analysis-call cost against a cheap model, not an unbounded one. Every field has a hard cap,
  and the flags below are emitted only when they apply. Redundant/wasteful bytes (verbose ids, a
  `tool_results` count now superseded by `len(results)`, JSON-dumping a tool-result content-block
  list instead of extracting its text) were cut wherever doing so didn't reduce the analyzer's
  actual computing capability.
  Every bounded field pairs with an out-of-band flag when the preview is incomplete (`cut` on a
  `calls`/`results` entry, `say_cut`/`human_cut` beside the narration), so a value cut short of a
  dependency reads as unknown rather than as a clean absence that would license an
  asserted-and-wrong finding. The flag is out-of-band rather than a trailing marker in the text
  because an in-band marker can't be told apart from a value that genuinely ends in those characters
  (a complete tool result reading `Processing complete...`), which would suppress computable
  findings in the other direction. `cut` also covers a mixed content-block result. Text alongside
  an image or document block keeps only the text, so the preview is incomplete even though it fits
  the limit. A `results` entry additionally carries `err` when the call failed, because a failed
  call's own output preview is routinely empty and a later retry is control-dependent on having
  seen that failure.
  `_analysis_prompt` updated to reference the new fields and flags. Its dependency check is now five
  explicit places rather than two, any one of which makes a sequential pair correctly sequential:
  it compares the earlier call's own `calls[].in` against the later call's, since a side-effecting
  call (`mkdir` before a `Write` into that directory) returns nothing and narrates nothing so a
  result-only comparison read a required sequence as a missed batch; it treats a state-wide consumer
  (a build, test, lint, typecheck, or VCS command) after a state mutation as dependent even though
  neither input names a shared path, since `Edit foo.py` then `Bash pytest` is the most common
  sequential pair in a coding session and the resource comparison structurally cannot see it, with an
  undecidable mutation dropping rather than routing; and it treats a retry after an
  `err` result as control-dependent, recognized by a shared resource, repeated arguments, or a
  visible correction of the failed input (`git stats` → `git status`), but never by tool name alone,
  since a failed `Read` of one file followed by a `Read` of another is two independent calls.
  Where a failure sits in the pair and none of that evidence is legible, the pair is unknown rather
  than independent and the claim is dropped. A failure between two calls is never license to report
  a missed batch. A candidate pair must also sit inside one user turn, with no
  intervening `human` or `turn_boundary` event, before the dependency test runs at all, since two
  calls answering different human prompts could never have been batched however independent they
  are. That precondition needs the boundary to be visible, and keying it off extractable text left it
  invisible in every session carrying no `stop_hook_summary` record at that point. A prompt encoded
  as `content: ["next request"]` (a bare string, which retro's canonical `parse_transcript.py`
  already counts as a human message) emitted no `human`, and an image- or document-only prompt yields
  no readable narration at all, so calls answering prompts on either side became a candidate pair.
  `summarize_record()` now reads a bare string as a human message like a `text` block, and marks the
  boundary STRUCTURALLY: any user record carrying content that is not a `tool_result` is the human
  speaking, whether text, a bare string, an image, a document, or a block type that does not exist yet,
  while a pure tool-result record stays inside the turn, since marking those would split every
  genuinely batched turn and suppress real findings. Its grouping rule no longer both asserts sequential
  execution for a missing `mid` and calls
  that case uncomputable. A missing grouping key is now uniformly uncomputable, never evidence of
  sequential execution.
  `tools` is unaffected and still carries the tool-call names a "delegation" finding needs (a Task/
  Agent tool name), so delegation required no new field. The gap #1485 closes is sequencing/batching/
  dependency only. The in-session checkpoint path (which reads the raw transcript directly) is
  unaffected. Follow-up from #1473 (PR #1482) and Codex's review of it, filed as #1485, scoped to the
  schema change deferred out of that PR. This supersedes the headless prompt's 0.17.5 caveat that
  `summarize_record()` never preserves a message id: it now does, so the prompt's absent-key wording
  is scoped to the per-record case (the raw record carried no id) rather than to the schema.

## [0.17.11]

### Fixed

- **Two surfaces still described the pre-0.17.9 re-arm shape.** 0.17.9 made the loop re-arm one
  counted, length-delimited entry per surviving loop, but `handoff`'s gotcha entry was not swept
  with the rest. It still warned about "an active `/loop`" singular and called the re-arm a single
  unstructured follow-up message, which is the shape the engine stopped emitting. It now names the
  one-per-loop rule and the counted header, so the checklist, the engine doc, and the gotcha say the
  same thing.
- **The entry header no longer spells out an ungrammatical worked example.** `<L>` is a fixed
  `lines` token deliberately, since a parser should not need English plurals to find a boundary, but the
  no-launch-signal fallback illustrated it as the literal `Re-arm 1 of 1 — 1 lines:`, putting
  "1 lines" into terminal output an operator reads. The invariance is now stated once as a property
  of the header, and both the engine doc and `find-handoff` reference the generic form, so the
  fallback needs no example of its own and `1 lines` reads as well-formed rather than as drift.

## [0.17.10]

### Fixed

- **`observer.py`'s `_pid_alive` Windows liveness check no longer assumes a fixed decoder for
  `tasklist` output.** #1483/#1496 (0.17.7-era) hardcoded `encoding="utf-8"` with
  `errors="replace"` on the `subprocess.run` call. `tasklist`'s piped output actually follows the
  **console output code page**, which is not fixed. Measured on one machine, the same command in
  the same session returned UTF-8 bytes under `GetConsoleOutputCP=65001` and CP437 bytes under
  `GetConsoleOutputCP=437` (two shells in one session genuinely disagreed), so a hardcoded `oem`
  would have been wrong in the opposite direction just as often. Before #1496's `errors="replace"`,
  a CP437 console plus a process name containing an undefined-in-cp1252 byte (e.g. `ü`) raised
  `UnicodeDecodeError` inside `subprocess`'s reader thread, leaving `out.stdout` as `None` and
  `str(pid) in out.stdout` raising out of `_pid_alive`. That `errors="replace"` closed the crash path
  but left the decoder assumption in place as a correctness smell (harmless today only because the
  predicate matches ASCII digits, which mojibake in a process *name* cannot change). `_pid_alive`
  now drops decoding entirely and matches `str(pid).encode("ascii")` against `tasklist`'s raw
  `stdout` bytes, removing the code-page question from the call site altogether (#1512).

## [0.17.9]

### Fixed

- **The multi-loop re-arm landed on the producer only, so recovery and the handoff checklists still
  spoke of one loop.** 0.17.8 taught `save-point.md` to emit "one re-arm message per loop left
  standing", but the surfaces that consume that output were not moved with it: `find-handoff`'s
  capture step asked for "the re-arm instruction" and matched a single `send /loop …` shape, its
  confirm gate surfaced the note "when one was found", and both of `handoff`'s enforcement
  checklists still read "if a loop is active, a below-the-rails note". A handoff written with three
  surviving loops therefore recovered one of them and dropped two after `/clear`, the producer-side
  failure 0.17.8 fixed, reintroduced one layer down in the consumer, which is the same shape as the
  two recovery defects already fixed in this series. The capture now keeps matching past the first
  hit; the confirm gate surfaces all of them; the redaction invariant and the
  *does NOT do* list are pluralized so they cannot be read as licensing a single-note recovery; and
  `save-point.md`'s own detection contract names the recoverable unit as every re-arm message the
  producer wrote, so the two sides state one rule.
- **The re-arm entries are length-delimited, so an arbitrary multi-line loop prompt survives
  recovery.** The producer quotes the original prompt verbatim and a `/loop` prompt can carry
  newlines, so an entry is not reliably one physical line, and no content test can bound it.
  Matching command wording cuts the first multi-line prompt in half and swallows every entry behind
  it; a marker fares no better, since a verbatim prompt is allowed to contain whatever marker is
  chosen and would then split its own command. Each entry is now headed
  `Re-arm <i> of <n> — <L> lines:` with the body on exactly the next `<L>` lines, and the block is
  emitted last in the message. Counting lines is the one boundary that cannot collide with what it
  delimits. `<n>` is retained as a self-check rather than a scanner: `find-handoff` reports what it
  recovered against what the producer said it wrote, instead of presenting a subset as the whole
  set. `save-point.md`'s detection contract states the same boundary, so the stable contract an
  agent reads cannot send it back to the wording match its consumer no longer performs.

## [0.17.8]

### Fixed

- **The save-point engine's resume prompt dropped the `/loop` wrapper.** The engine doc's
  goal-aware re-arm rule ("Emit the copy/paste resume prompt") had no loop-aware counterpart, so a
  resume prompt written for a session running under `/loop` read as a bare continuation task.
  Pasted after `/clear`, which clears every session-scoped scheduled task
  (<https://code.claude.com/docs/en/scheduled-tasks#limitations>), that ran the continuation once
  and silently dropped the recurring behavior, with no error to signal it. `save-point.md` now
  carries a loop-aware re-arm rule: the rails block stays the unwrapped resume directive, and a note
  below the bottom rail has the reader send `/loop [<interval>] <original prompt>` as a SEPARATE
  follow-up message, quoting the interval and prompt verbatim from the launch turn. The re-arm
  carries the ORIGINAL loop prompt rather than the resume directive because `/loop` re-runs the
  prompt it was given on *every* iteration
  (<https://code.claude.com/docs/en/scheduled-tasks#run-a-prompt-repeatedly-with-%2Floop>) while a
  save-point is an immutable record of one moment. Wrapping the directive would make every later
  tick re-read that frozen file and replay an already-finished remainder instead of doing the loop's
  actual recurring job. Order is stated (bootstrap first, re-arm second) so the re-armed loop's first
  iteration cannot run ahead of the continuation it resumes into. Both re-arm rules now key off a
  concrete conversational signal, this session's own `/loop` launch turn (corroborated, never
  gated, by a later `ScheduleWakeup` reschedule) and an established `/goal` call, rather than
  "infer from conversation" prose. Neither re-arm can ride inside the other's prompt argument, since
  a command is recognized only at a message's start
  (<https://code.claude.com/docs/en/commands>), so each is its own message: `/goal` keeps the first
  line between the rails, `/loop` follows separately. The launch-turn signal is read as a set rather
  than a single find: a session can hold up to 50 scheduled tasks at once
  (<https://code.claude.com/docs/en/scheduled-tasks#manage-scheduled-tasks>) and `/clear` takes all
  of them, so the rule enumerates every surviving loop and emits one re-arm message per loop.
  A singular rule would have preserved one and silently dropped the rest. Elapsed time retires a
  launch from that set alongside an explicit stop: a recurring task expires seven days after creation
  (<https://code.claude.com/docs/en/scheduled-tasks#seven-day-expiry>), so a launch turn older than
  that is already gone and re-arming it would resurrect a schedule that had already ended.
  `handoff/SKILL.md`'s two enforcement checklists and `handoff/context/gotchas.md` are updated to
  match.
- **Lost-handoff recovery dropped that same `/loop` re-arm.** The re-arm note is the one piece of a
  resume prompt that cannot sit between the rails. A command is recognized only at a message's
  start (<https://code.claude.com/docs/en/commands>), so it is a separate follow-up message and its
  instruction lives below the bottom rail. `find-handoff` recovered only the block between the
  rails, so an operator who ran `/clear` before copying and then recovered the handoff got the
  continuation back and the loop not at all, the very failure the re-arm rule exists to prevent,
  reintroduced one layer down. `save-point.md`'s detection contract now defines the recoverable
  resume prompt as the rails block PLUS the below-rail re-arm note, and `find-handoff` captures it
  (shape-matched and anchored to the bottom rail, on both file and prompt-only modes) and surfaces
  it at the confirm gate. The capture is deliberately not a detection key. It is read only from an
  already-qualified candidate, so it admits no new false positives, and it runs through the same
  redaction pass as everything else, since it quotes the operator's original loop prompt verbatim.
  The capture also runs on the known-location glob short-circuit, which reaches the confirm gate
  without a transcript in hand: it pulls step 5's `session_id` → `<session_id>.jsonl` lookup ahead
  of the gate and reads that one file's tail, so the default discovery path surfaces the note too
  rather than promising it and delivering nothing.
  The note is bound to its candidate by content, the rails block whose `Read @…` directive names
  that exact file, rather than by reading the transcript's tail, since one session can emit
  several handoffs and a loop stopped and relaunched between them would otherwise re-arm the wrong
  recurring work. Same correlate-by-content rule the background-delivery screening already uses.
- **The `/loop` re-arm note is now conditioned on the paste, not on the citing skill.** The engine
  is shared with `/session-flow:continue-in-background`, whose successful launch clears nothing and
  pastes nothing. It hands the rails prompt straight to a detached agent, so the loop stays armed
  on the foreground session and the note's unconditional "after pasting the block above" wording
  described a paste that never happens. Keying the note off the citing skill would have been just
  as wrong in the other direction: the engine emits the prompt BEFORE that skill's dirty-tree gate
  and launch run, and either can fall back to `/clear`-then-paste, which does clear. The note is
  therefore worded conditionally: re-arm if you paste after `/clear`, including on those
  fallbacks; a launch that succeeds needs none. Transferring the loop *into* the launched agent is
  deliberately not done: arming a recurring schedule inside a detached session the operator is not
  watching is a behavior to decide on its own merits, not a side effect of writing a save-point.

## [0.17.7]

### Fixed

- **`observer.py`'s `_pid_alive` Windows liveness check now decodes `tasklist` output as UTF-8
  explicitly.** Its `subprocess.run` call passed `text=True` with no `encoding=`, so Python fell
  back to the platform code page (cp1252 on Windows) instead of UTF-8, the same class of defect
  `_run_analysis`'s subprocess call was fixed for (#1472). Currently harmless in practice (the only
  check is an ASCII integer substring match against `tasklist`'s stdout), but left implicit it
  risked the same silent-corruption pattern if the check's output-parsing ever changed.
  `errors="replace"` is set alongside it for the same reason as `_run_analysis`'s fix: a
  truncated/invalid byte sequence decodes rather than raising. A full sweep of every other
  `subprocess.run`/`subprocess.Popen` and `open()`/`read_text`/`write_text` call across
  `session-flow`'s production scripts (`observer.py`, `arm_observer.py`,
  `retro/scripts/parse_transcript.py`) found every other text-mode call site already
  UTF-8-explicit or intentionally binary (`"rb"` mode, or a raw `os.open` file descriptor with no
  text decoding involved) (#1483).

## [0.17.6]

### Fixed

- **`running-retro`'s detached observer launcher can spawn again. Both the manual `arm` action and
  the opt-in SessionStart auto-arm hook were dead.** `arm_observer.py`'s spawn call referenced an
  undefined `observer` name for the child process's working directory (the resolved script-path
  variable is `observer_py`), raising an unhandled `NameError` on every invocation. Both entry points
  route through this same launcher, so the entire detached-observer feature was inoperable on any
  platform. Fixed the undefined name and widened the narrow `except OSError` guard around the spawn
  call to catch any spawn-time exception, so a future failure at that call site degrades gracefully
  (`observer: failed to spawn: ...`, exit 0) instead of escaping as a raw traceback.

## [0.17.5]

### Fixed

- **running-retro's analysis prompts had no rule requiring structural transcript claims to be
  computed rather than asserted.** An independent fresh-context validation found the checkpoint
  analyzer accurate on findings that harvested the session's own self-declared observations but
  0/2 on independently inferred structural claims (tool-call sequencing/batching/delegation,
  "emerging pattern" occurrence counts), with one asserted-and-wrong claim routed as a tracker issue a
  human would have filed for a non-problem. Both callers of the checkpoint method now carry a
  compute-don't-assert rule naming the observed failure modes: the in-session checkpoint
  delegation (`context/checkpoint.md`'s Method section and delegation prompt template) and the
  detached observer's headless analysis prompt (`observer.py`'s `_analysis_prompt`, which has no
  delegation prompt to fall back on and needed the rule inline). A structural claim that can't be
  computed from the record must now be dropped rather than asserted uncomputed (#1473). The
  headless prompt's message-id-grouping guidance now notes explicitly that the distilled
  observations it receives may not carry a message-id field at all, because `summarize_record()` never
  preserves one, so an absent field reads as uncomputable rather than as license to assert from
  impression. The compute-don't-assert rule now also covers the judgment built on top of a
  computed structural fact: a correctly computed sequencing fact does not by itself prove a missed
  batching opportunity (genuinely dependent calls are correctly sequential, not a miss), so both
  prompts now require checking for a dependency before routing an Efficiency finding for
  unbatched/sequential calls. That check is not narrowed to data flow alone: a control,
  resource, or side-effect dependency (e.g. a directory created before a file is written into it)
  is just as real a reason two calls had to run in order.

## [0.17.4]

### Fixed

- **The running-retro detached observer's analysis subprocess no longer flashes a visible console
  window on Windows, and no longer corrupts non-ASCII ledger entries into mojibake.** `observer.py`'s
  `_run_analysis` called `subprocess.run` for the headless `claude -p` analysis pass with no
  `creationflags` (unlike `arm_observer.py`'s own windowless `spawn_detached`, whose flag set was
  never carried to this later call) and no explicit `encoding=`, so Windows decoded UTF-8 output with
  the platform's cp1252 default. Both are now set explicitly: `CREATE_NO_WINDOW` on Windows only, and
  `encoding="utf-8", errors="replace"` unconditionally. The `errors="replace"` keeps a truncated/invalid
  byte sequence from raising past the surrounding `TimeoutExpired`/`OSError` handling (#1472).

## [0.17.3]

### Fixed

- **The shared concern-value parser no longer reads a declared key as absent over YAML key spacing.**
  `parse-concern-value.sh` anchored on the exact regex `^<key>:`, so `memory_dir : .work` (YAML
  permits whitespace before the `:`) and a root block mapping written at a uniform indent both
  resolved to the caller's fallback, substituting a value the repo never chose for one it did.
  Both shapes now resolve, matched at the document's own base indentation so a same-named key
  nested under another mapping never answers for the root one, including when the root key is
  present but deliberately empty. Synced from `lib/parse-concern-value.sh`; version bumped so installed
  copies receive it.

## [0.17.2]

### Fixed

- **Setup's headless reconfigure recipe no longer claims `-y` is CLI-required for a non-TTY
  `uninstall`.** Verified against the live CLI (2.1.220) and current docs: `-y` only skips
  `uninstall`'s `--prune` confirmation, and this recipe never passes `--prune`, so `-y` had no
  effect and is no longer part of the recipe (#1410).

## [0.17.1]

### Changed

- **Setup's `apply` now documents the headless reconfiguration route beside the interactive one.**
  Every observer tunable is native `userConfig`, and `apply` routed reconfiguration through
  `/plugin configure session-flow` only. A headless or CI consumer reading that had no path at all,
  and the obvious guess, re-running `claude plugin install --config`, silently does nothing on an
  already-installed plugin, so the reader would have concluded the value was set when it was not.
  The flag's fresh-install-only behavior is now stated where the reconfiguration guidance lives,
  along with the uninstall-then-reinstall route it forces and the note that one install should carry
  every key being changed. The recipe passes `-s <scope>` on both halves and `-y` on the uninstall:
  both commands default to `-s user`, so an unscoped pair removes a separate user record while a
  project- or local-scoped install keeps loading, and a non-TTY uninstall requires the confirmation
  flag to run at all.

## [0.17.0]

### Changed

- **handoff: the save-point body-section taxonomy is restructured.** The old eight sections led with
  the costly layer, so a resuming session learned what to do next in section six of eight, which
  inverts the ladder the org's `progressive-disclosure` convention prescribes. The set now opens
  with a six-line `Resumption brief` a reader can stop at, and the remaining sections are ordered
  frame, world, memory, frontier. Three kinds of state that previously had no home are now owned:
  invariants that must hold, persistent side effects that must not be repeated, and hard-won
  findings that are neither a decision nor a failed approach. `Open questions / next steps` is split
  four ways, because a slash in a heading meant it owned more than one taxon, and its numbered list mixed
  the ordered remainder of the work with self-resolvable unknowns and outside blockers. The
  `Progress` / `Files modified` overlap is resolved into a single file-role map. Every section is now always
  present, with an explicit "nothing to report" rather than an omission, so a cold reader can tell
  silence from oversight. The file-role map owns *how far each file's change got*, not just its
  role: the old blanket "nothing about what changed inside it" left completed progress and
  half-finished uncommitted edits with no owner at all, since completion criteria describe outcomes and
  the ordered remainder describes future work, so a cold session had to reconstruct both from the
  working tree, the exact rediscovery this document exists to prevent. Committed work still points
  at its commit range rather than transcribing a diff; uncommitted or half-done work says which part
  is implemented and working and which part is not, because no commit records that.
- **handoff: the emitted resume directive no longer names a section.** It read
  `continue per its "Open questions / next steps"`; it now reads `continue its remaining next steps`.
  The heading was the only runtime coupling to the taxonomy, so the section set can move again
  without touching `save-point.md`, and handoffs already on disk stay resumable. Nothing parses a
  handoff body heading, so existing save-points are unaffected.
- **handoff: consumers cite the section list instead of restating it.** `save-point.md` carried a
  full inline recap that had already drifted from the owner doc on two of eight names, and four more
  files carried partial or differently-spelled copies. One section had accumulated five spellings.
  Per the org's `reference-dont-duplicate` convention a closed enumeration is a mapping table that
  must be cited, never recapped, so `reference/structure.md` is now the single home and the copies
  are pointers.
- **handoff: the "all eight body sections present" checklist assertion is retired.** A count is
  satisfiable by eight wrong sections, it has gone stale before, and it duplicated a value derivable
  from the doc it described. The checklist now walks the structure doc.
- **orchestrate: documents the shape of a multi-tier delegation tree:** what the top tier owns,
  why coordination belongs low in the chain, what a tier-crossing return payload should carry,
  ephemerality as a cost control rather than tidiness, and why a clean worker return is not
  evidence of a correct one. No new machinery; the existing imperatives already permit the tree,
  this names its shape.

### Removed

- **handoff: the write-only `previous_session_id` frontmatter field.** The chain walker
  (`skills/retro/scripts/parse_transcript.py`) only ever read `session_id` and `previous_handoff`;
  the third field was written by the spec, asserted by five documents, seeded by test fixtures, and
  consumed by nothing. Storing the prior session's id in a second place invited the two pointers to
  disagree. The walker resolves it by reading the prior file's own `session_id`. Chain-walking is
  unchanged, verified by the existing chain tests with the field removed from their fixtures.
  The `running-retro` ledger's own `previous_session_id` is a separate, live field and is untouched.

## [0.16.0]

### Added

- find-handoff: new skill (#976). Recovers a lost handoff after `/clear`, the
  failure mode where `/session-flow:handoff` wrote a save-point but the operator
  cleared the session before copying the dashed-rail resume prompt, leaving the
  fresh session with zero context and no path to the handoff on disk. Runs a
  read-only detection ladder: known-location glob of the current repo's
  `<memory_dir>/handoffs/`, then a bounded, recency-ranked scan of transcripts
  (excluding the current session's own file, since `/clear` opens a new transcript in
  the same project dir, so the pre-clear content is a sibling) for the handoff
  directive and dashed-rail markers, then a confirm-before-resume gate. Detection
  is substring matching over transcript JSONL (empirically verified: the
  `Read @…-handoff-*.md` directive and `─` rails survive verbatim), not JSON
  parsing, so the skill ships no parser and does not couple to `retro`'s
  transcript parser. Handles both handoff output modes (file-based and
  prompt-only, which writes no file). Read-only and redaction-aware throughout:
  surfaces only the resume prompt + handoff metadata, never raw transcript
  content. Routes to `/session-flow:keep-going` when the recovered session ended
  mid-work. Chains in from `keep-going` step 4 when a post-`/clear` session has no
  known handoff path.

### Changed

- reference/save-point.md: documented the resume-prompt output shape (the
  `Read @…-handoff-*.md` directive, the `─` rails + instruction line, and
  `Prior session: <UUID>`) as a stable detection contract `find-handoff` keys
  off, so a future format change is a knowing break. reference/structure.md notes
  the `type: handoff` frontmatter is part of the same contract, and
  reference/topic-docs.md lists `find-handoff` among the skills that read the
  topic-docs binding to locate the handoffs directory. keep-going step 4 routes
  to `find-handoff` when the handoff path was lost.

## [0.15.2]

### Fixed

- **`reanchor`'s eval case 7 renamed off the pre-rename plugin name (`#1328`).**
  `skills/reanchor/evals/evals.json` still named the negative-routing case
  `negative-routing-rule-discipline-is-re-anchor-plugin` after the `re-anchor` -> `discipline`
  plugin rename (`#1276`); the case's `expected_output` and `expectations` were rewritten in that
  commit but its `id` field was missed. Renamed to
  `negative-routing-rule-discipline-is-discipline-plugin`, matching the sibling
  `negative-routing-*` case names. No other file references the old name.

## [0.15.1]

### Changed

- All five skills whose pre-computed context block injects the session id
  (`orient`, `retro`, `running-retro`, `handoff`, `continue-in-background`) now
  carry a `|| echo "unknown"` fallback on that injection, matching the sibling
  git injections in the same block. Injection failure, timeout, and stderr
  semantics are undocumented upstream, so the standing convention is a
  `|| <fallback>` on every injected command. `skill-quality:check` flags a
  missing one as an advisory WARN. On this particular line the guard is
  unreachable in practice (`${VAR:-unknown}` resolves at expansion time, so
  `echo` receives a formed string and exits 0); it buys block-wide uniformity
  and a quiet gate, not protection against a failure mode the sibling git lines
  genuinely have.

## [0.15.0]

### Added

- running-retro: detached-observer substrate + lifecycle. Evolves running-retro
  from PULL-only (invoked in-session) to a path that can also fire *after* the
  session ends, which a `/loop` structurally cannot. A stdlib-only Python 3.10+ tailer
  (`skills/running-retro/scripts/observer.py`, launched detached by
  `arm_observer.py`) outlives the session, tails the transcript out-of-band at
  zero context cost via a no-persistent-handle poll→open→read-new-bytes→close
  loop (safe by construction against the Windows share-mode write edge), detects
  end by mtime-idle, then runs the same checkpoint method headless (a cheap
  `claude -p`) and appends the redacted findings to this session's ledger. The
  analysis run is Read-only (`--allowedTools Read` under `--permission-mode
  dontAsk`), with no code execution over untrusted transcript content, and is the
  single semantic redaction pass; the transient distilled observations are
  machine-local (`${CLAUDE_PLUGIN_DATA}/session-flow-observer/`) and deleted
  after use, so only redacted findings reach the durable ledger. Entry: a new
  `arm` action on running-retro is primary; an OPT-IN SessionStart hook
  (`observer_enabled`, default off, so zero-config behavior is unchanged) automates the
  same launcher, guarded against self-arming (`CLAUDE_CODE_ENTRYPOINT`, stdin
  `agent_type`, `source`, analysis-run marker). Untrusted-data boundary cites the
  shared `reference/off-thread-work.md`. Native Observer-Agents recorded as a
  deferred alternative (trigger: transcript-level feed / documented-stabilized
  upstream), substrate kept thin so migration stays cheap. Full substrate +
  lifecycle in `reference/observer.md`. The plugin now bundles twelve skills.
- setup: new check-centric skill (`disable-model-invocation`), added because the
  observer introduced an external prerequisite (Python 3.10+) and a `userConfig`
  surface, the uniform setup contract's trigger. `check` verifies the observer's
  prerequisites (Python 3.10+, `jq`, `claude` on PATH) and reports the effective
  config, flagging the `--bare`/OAuth-auth and idle-threshold hazards; no write
  path (reconfiguration routes through `/plugin configure`).
- `userConfig`: the plugin's first config surface, six observer keys
  (`observer_enabled`, `observer_analysis_enabled`, `observer_analysis_model`
  [default `claude-haiku-4-5`, the cost lever], `observer_analysis_bare`,
  `observer_idle_seconds`, `observer_max_seconds`), all defaulting to zero-config
  behavior.
- hooks: opt-in `SessionStart` hook (`hooks/observer-arm.sh`), the plugin's
  first hook asset; no-ops unless `observer_enabled` is on.

### Notes

- `--bare` on the analysis run is off by default and gated behind
  `observer_analysis_bare`: verified on CLI 2.1.218, `--bare` drops the OAuth-login
  credential state and the run reports "Not logged in". The measured cost lever is
  the model, not `--bare` (which was a projected, never-measured optimization in
  the design memo). Enable it only where auth is an env-var API key that survives it.

## [0.14.0]

### Added

- reconcile: new skill. The prune-and-reconcile counterpart to
  `keep-going`'s resume. Where keep-going asks "is it stuck, pick it back up",
  reconcile asks "is anything still running that should be retired, and
  does the task ledger
  match reality?" Inventories the off-thread work this session spawned, inspects
  each item's real state, retires the genuinely finished by clearing them from
  tracking, and closes this session's task-ledger items whose work is proven
  complete. Also reports the read-only liveness of sibling sessions in the same
  project, using transcript mtime plus a coarse tail read, never a deep parse of the
  officially-unstable JSONL. Auto-settles the provably-finished (closing a task
  is evidence-gated, the mirror of keep-going's "never kill what you cannot
  prove is dead"); GATES any kill of still-running work, the gate kept in-skill
  because the three inventory skills' blast radii differ. Fixes this session
  only: sibling sessions are visible but report-only, and a spawned subagent's
  internal task list is not readable. MCP / browser / playwright tool-state
  enumeration is deferred with a trigger (no generic tool-state surface exists;
  closing user-owned state would be destructive-against-user). The plugin now
  bundles eleven skills.
- reference/off-thread-work.md: shared engine doc. The open-ended
  off-thread-work inventory kinds and the inspect-real-state-first invariant,
  the mechanics `keep-going`, `orient`, and `reconcile` all share (Rule of
  Three), are extracted to a plugin-level reference all three cite via
  `${CLAUDE_PLUGIN_ROOT}`, each thinned to its own delta (same
  point-not-copy shape as `reference/topic-docs.md` and re-anchor's
  `context/re-anchor-audit-correct.md` engine doc). The three skills' autonomy
  gates are deliberately NOT extracted: different blast radii, kept in-skill.

### Changed

- keep-going: inventory + inspect steps now cite the shared
  `reference/off-thread-work.md` for the off-thread kinds and the
  inspect-real-state invariant rather than restating them inline; the duplicated
  "tools change over time" gotcha (now owned by the shared doc) is removed. The
  richer Active-verification protocol stays in keep-going (reconcile
  cites it). Description gains a reciprocal boundary line pointing at
  `reconcile` for
  retire/reconcile vs resume; all prior trigger phrases preserved.
- orient: the off-thread-work glance in "What it reads" now points at the shared
  `reference/off-thread-work.md` for the full open-ended kinds set while keeping
  its at-a-glance examples; no behavior change.

## [0.13.1]

### Changed

- Fresh-eyes review/verify delegation sites now prefer a cross-vendor
  advisor when one is installed, with the fresh-context same-vendor
  subagent as the stated fallback, presence-gated per the seam-phrasing
  convention (#933). `workflow`'s Review stage (`context/steps.md`) names
  the example command (the OpenAI Codex plugin, invoked per its own docs);
  `orchestrate`'s fresh-context-verify imperative states the preference
  tool-agnostically and names no command, because that imperative is
  exported verbatim into the skill's model- and tool-agnostic
  worker/handoff brief, where a named command would be exactly the
  unresolvable route the rule forbids.

## [0.13.0]

### Added

- continue-in-background: new skill (#233). Background delegation extracted from
  `/handoff --bg` into its own honestly named, discoverable entry point: produce a
  save-point, then launch a detached `claude --bg` session seeded with the rails
  resume prompt. Owns the delivery: explicit-intent hard gate (model-invocable for
  discoverability, but launches only on the user's explicit request, never
  self-elected, with an eval covering the gate), dirty-tree gate,
  launch + report, fallback-on-failure, and its own STOP rule. Also surfaces the
  The rails prompt is passed to the launch via a temp file rather than an inline
  heredoc, because prompt content is untrusted session text and a crafted line matching
  a heredoc sentinel could otherwise break out of the quoting into the shell; the
  resolved topic slug is sanitized to `[a-z0-9-]` before it reaches the `--name`
  flag for the same reason. Also surfaces the
  launched-session behavior the flag never documented: the agent is a NEW session
  that inherits neither the current session's CLI flags nor its model/effort
  choices. Both resolve from the launch command's own flags and the launch
  directory's settings (per the agent-view and env-vars official docs, cited in
  the skill).
- reference/save-point.md: shared save-point engine. Save-point production,
  covering destination resolution, locate-position, full-vs-prompt-only choice, mandatory
  redaction pass, handoff-file write, and the rails resume prompt, is extracted from the
  handoff skill into a plugin-level reference both delivery skills cite via
  `${CLAUDE_PLUGIN_ROOT}` (same shape as `reference/topic-docs.md`). No content
  duplicated in either skill; no runtime skill-to-skill invocation. The handoff
  document-structure doc moves with it (`skills/handoff/context/structure.md` →
  `reference/structure.md`) so the shared engine never reaches into one
  consumer's internal layout.

### Changed (breaking)

- handoff: `--bg` removed outright, with no alias and no deprecation window. `/handoff`
  is now purely the manual `/clear`-then-paste save-point; background delegation
  lives in `continue-in-background`. The background trigger phrase ("continue in
  the background") moves from handoff's description to the new skill's. The
  trigger partition leaves zero overlap. Handoff's two `--bg` evals
  (no-launch-default, dirty-tree fallback) migrate to the new skill's eval set,
  rephrased for the new entry point; handoff keeps default-path coverage.

### Fixed

- retro / handoff: reconciled the "declared save-point" vocabulary mismatch between the
  retro multi-session snippet and the handoff skill's "Where handoffs live". Both now
  consistently name the CLAUDE.md/`.claude/rules`-inferred rung-2 value a **working-docs
  convention** resolving the memory-tier ROOT (`memory_dir`), never the full handoffs
  path directly. Previously, a declared handoffs location such as `.claude/handoffs`
  passed through retro's snippet doubled into `.claude/handoffs/handoffs` because the
  snippet's "save-point convention" label implied a full location while its code appended
  `/handoffs` to it. The snippet's env var is renamed `DECLARED_SAVEPOINT` ->
  `DECLARED_MEMORY_DIR` to match. The snippet also no longer silently swallows a missing
  handoff chain: an empty `ls` result now surfaces an explicit fallback message and drops
  to the single-session parser form instead of passing an empty `--chain-from` value.

## [0.12.3]

### Changed

- orchestrate: sharpened imperative 7's per-worker tiering into an explicit volume-based default.
  Past a wide fan-out the cheaper tier is now the DEFAULT the whole fleet inherits (volume
  multiplies every notch of over-provisioning), with an explicitly-hard stage (verify,
  judge/adjudicate, judgment-heavy synthesis) as the standing exception that keeps the parent
  tier, closing the residual enhancement from the spawn-inherit fix. Tier is also broadened
  beyond model to reasoning effort: the doc-confirmed per-worker `effort` lever means a cheaper
  tier can be a cheaper model, a lower effort, or both. Guidance stays model-/tool-agnostic in the
  imperatives and export brief; the version-pinned platform specifics behind it (the fleet-model
  inherit mechanism, the platform's own wide-run threshold, and the `effort` enum) are recorded as
  citations in the skill's `context/sources.md`.

## [0.12.2]

### Changed

- Skills with `!` dynamic-context injections now declare `shell: bash` explicitly, per
  the pinned precompute convention. Bash-only pipelines must not fall through to a
  PowerShell host.

## [0.12.1] - 2026-07-21

Changed:

- handoff: the "Full-path write procedure" doc's `MEMORY_ROOT` placeholder
  note now points at the shared `parse-concern-value.sh` helper (the
  retro skill's Phase 1.1 snippet is the worked call form) instead of a
  bare "resolve it first" reminder with no mechanism named. Doc pointer
  only. The handoff skill has no script of its own to rewire.

## [0.12.0] - 2026-07-21

Added:

- orient: new skill. Read-only session orientation, answering "where do we stand,
  what are we doing, and why" by synthesizing both the live conversation and the
  durable, off-thread state a conversation does not hold: handoff save-points,
  the workflow checklist, running-retro ledgers (resolved through the plugin's
  topic-docs binding), plus git state, open PRs, open work-items, and a glance at
  off-thread work. It complements the built-in `/recap` (conversation-only,
  auto-fires) by adding the durable layer recap never sees; a skill cannot invoke
  `/recap` (built-ins other than a small allowlist are not Skill-invocable), so it
  synthesizes the conversation summary inline. Strictly read-only: it writes
  nothing, ends nothing, and routes rather than acts: freshness verification to
  `reanchor`, off-thread recovery to `keep-going`, next-stage to `workflow`,
  learnings to `retro`. The plugin now bundles nine skills.

Changed:

- keep-going: hardened. (1) Broadened from "after an interruption" to also cover
  a live-session poke: "check the monitor", "poke it", "is it stuck", "stop
  staring at it". That case carries an active-verification protocol: read the real
  monitor/subagent output first, treat progress-vs-elapsed as a suspicion-raiser
  only, and act on evidence; killing or restarting off-thread work is now gated
  as a side effect so live-but-slow work is not killed on a hunch. (2) Usage-limit
  stall fix: once a limit lifts and the session is executing again the block is
  already over, so it continues rather than summarizing-and-stalling; the
  time-vs-reset check is scoped to the orchestration case (a limited worker),
  reset information being available in-session only via the limit message text and
  interactive `/usage`. While still blocked it hands back via `/session-flow:handoff`
  rather than self-arming a scheduler. (3) Intent is inferred from the
  conversation, arguments optional. Existing recovery behavior and all prior
  trigger phrases are preserved.

## [0.11.0] - 2026-07-20

Added:

- running-retro: new skill. Takes an in-flight retrospective checkpoint
  mid-session, the live counterpart to `retro`'s end-of-session pass. Zero-arm:
  nothing to set up in advance, because the session transcript on disk is
  lossless across compaction (the same record `retro`'s parser already reads in
  production). The main agent contributes a 2-3 line subjective-state note, the
  one signal disk cannot hold, then delegates the analysis to a fresh subagent
  that runs `retro`'s parser and selectively reads flagged transcript spans,
  classifies each finding by category and suggested resolution route (CLAUDE.md
  fix / rule fix / skill change / new-skill candidate / tracker issue), and
  returns a compact findings block. Findings append to a cumulative running
  ledger, one stable file per session chain, resolved through the plugin's
  topic-docs binding (`<memory_dir>/running-retros/`, default
  `.work/running-retros/`, memory-tier, never committed). It captures and routes
  only: codification stays with `/session-flow:retro codify`, tracker filing is
  offered never automatic, the session is never scored, and the skill is
  non-terminating (unlike `handoff`, it does not `/clear`). A mandatory redaction
  pass runs on both the subagent findings and the ledger write. Composes with
  `/loop` for periodic checkpoints; ships no scheduler of its own. The plugin now
  bundles eight skills.

## [0.10.4] - 2026-07-20

Fixed:

- retro: the Phase 1.1 multi-session snippet no longer truncates a quoted
  `memory_dir` at an interior `#`. `HANDOFF_DIR` resolution now routes through the
  shared `parse-concern-value.sh` helper (materialized from
  `lib/parse-concern-value.sh`), which peels surrounding quotes *before* stripping
  comments, so `memory_dir: "a#b"` resolves to `a#b` rather than `a`. The snippet
  also surfaces resolution rung 2, a save-point convention inferred from
  `CLAUDE.md` / `.claude/rules` and passed as `DECLARED_SAVEPOINT`, instead of
  collapsing straight from an absent concern file to `.work`; prose stays an
  inference source the agent resolves, not a machine key.
- retro: a comment-only `memory_dir` (e.g. `memory_dir: # use default`, YAML-null)
  now resolves through the fallback instead of being taken literally as
  `# use default/handoffs`, so the handoff-chain search degrades to the declared
  save-point / `.work` default rather than a bogus directory.

## [0.10.3] - 2026-07-19

Changed:

- workflow / retro: the override boundary is now explicit. The stage taxonomy
  and the pre-PR sequence skeleton (workflow) and the five scoring dimensions
  (retro) are documented as fixed plugin identity with no consumer-config setting
  to swap them. What adapts is stage execution, gate commands, and the
  conventions each dimension scores against, all flowing through the consumer
  conventions the skills already name, never by editing the plugin. Documents
  the existing boundary per the extensibility contract; no behavior change.

## [0.10.2] - 2026-07-19

Fixed:

- retro: the Phase 1.1 multi-session snippet now derives `HANDOFF_DIR` from the
  resolved `memory_dir` (reads the `.claude/topic-docs.yaml` concern file, falls
  back to `.work`) instead of hard-coding the bare default `.work/handoffs`. A
  copy-as-is run of the snippet previously bypassed `memory_dir` resolution, missing
  the handoff chain in any repo that relocates its memory tier.

## [0.10.1] - 2026-07-19

Changed:

- Topic-docs binding points instead of restating (fleet conformance wave,
  registry single-home): the binding doc no longer restates the contract's
  five-rung resolution order and runtime guards. It applies the contract's
  own sections and keeps only the plugin-specific no-project-root fallback
  detail.

## [0.10.0] - 2026-07-18

Added:

- clean-stop: new skill. Gets a session to a durable, linked stopping point
  before the machine may go away: inspect every repo/worktree touched, push
  unpushed or coherently committable work durable (surfacing ambiguous WIP and
  stashes rather than force-committing or dropping them), ensure every pushed
  branch has a PR, file follow-ups as issues linked to that PR, and put the
  resume context in PR/issue bodies (never only a local file) to a cold-agent
  acceptance bar. Prunes only provably-safe branches and worktrees; gates
  destructive cleanup on proven safety. Closes on a free-and-clear verdict or a
  named dangling list. It is the go/stop mirror of keep-going (which recovers
  after an interruption; this makes the interruption safe beforehand) and
  supersedes a local handoff when the machine itself may go away. PR / issue /
  worktree mechanics route to whatever capabilities are installed, falling back
  to direct git / gh. The plugin now bundles seven skills.

## [0.9.1] - 2026-07-18

Fixed:

- orchestrate: worker model tier is now an explicit spawn decision. SPEC EVERY SPAWN adds the
  model tier to the per-worker spec, and CALIBRATE TO CONDITIONS adds per-worker tiering (cheap
  tier for high-volume mechanical work, parent tier reserved for judgment-heavy
  synthesis/verify; wider fan-out defaults cheaper). Closes the failure mode where a wide
  fan-out silently inherited the parent session's premium model on every worker. An omitted
  model defaults to `inherit` per the subagents doc (resolution order and cost-control quote
  now cited in `context/sources.md`).

## [0.9.0] - 2026-07-18

Added:

- reanchor: new skill. Verifies a session's working assumptions against live
  reality before it builds on them. For the PRs/issues/branches a handoff or
  locked plan references it confirms each is still in the claimed state, reports
  current behind-base divergence, confirms cited skills/plugins still exist under
  that name and that installed versions match the repo source, and flags
  memory-tier entries whose subjects have since landed. It reports the drift and
  re-anchors; it does not resume the work (the keep-going sibling), enumerate
  worktrees, or triage PR feedback. The plugin now bundles six skills.

## [0.8.0] - 2026-07-17

Changed:

- Adopt topic-docs contract 2.0.0 (visibility semantics): `reference/topic-docs.md` states
  handoffs and the workflow checklist are checkout-local; the checklist is the stage-ledger kind
  the contract's `.worktreeinclude` template carries into new worktrees, while handoffs are
  session-scoped and deliberately not carried.

## [0.7.1]

### Changed

- References to the renamed `/planning:plan` skill (was `/planning:architect`, planning 0.13.0 breaking rename) retargeted. Version bumped so existing installs receive the rewritten prompts.

## [0.7.0] - 2026-07-17

Added:

- keep-going: new skill. Recovers and continues a session after any
  interruption (rate limit, crash, disconnect, gap): inventory off-thread
  work, inspect each item's real state from its artifact rather than
  assuming, resume the resumable / restart the dead / surface the
  unrecoverable, then reconcile the main thread from a fresh read of its
  backing plan or handoff file and continue. Safe/idempotent work
  auto-resumes; re-running side-effectful work (push, PR comment, deploy) is
  gated against double-firing. It is the resume counterpart to handoff, and
  the interruption cause is deliberately not diagnosed (recovery is
  identical regardless). The plugin now bundles five skills.

## [0.6.0] - 2026-07-16

Changed:

- orchestration-brief renamed to `orchestrate`. The default action
  arms/primes the current session, the skill's primary job, which the old
  name undersold by foregrounding the secondary export brief; the verb also
  matches the action-skill naming convention. Invocation is now
  `/session-flow:orchestrate`; the old `/session-flow:orchestration-brief`
  token no longer resolves. Export modes are unchanged (`handoff` / `worker`
  args), and the exported document is still an orchestration brief.

Added:

- orchestrate: seventh imperative CALIBRATE TO CONDITIONS, which sizes the whole
  orchestration (whether to delegate at all, fan-out width, nesting depth) to
  the active model's capability, advisor/verifier availability, context
  pressure, and concurrent-session / rate-limit headroom, with
  small/medium/large fan-out sizing and single-agent as the floor.

## [0.5.0] - 2026-07-15

Added:

- handoff: mandatory redaction pass over ALL outbound handoff content
  (file, resume prompt, `--bg` launch): secrets/tokens/credentials/PII
  replaced with shape markers before anything is written or emitted; the
  `--bg` process-argument visibility note now leans on it. New checklist
  ticks on both paths.
- handoff: mandatory "Suggested skills" body section, holding fully-qualified,
  "if installed"-qualified forward pointers naming the skills the
  resuming session should invoke for the remaining work (eight body
  sections now).
- handoff: fork-beats-compaction guidance. Once the session is deep
  enough into its context window that reasoning quality degrades
  (roughly beyond the final third), a fresh-session fork from the
  handoff file beats continuing over a compacted history; threshold is
  relative, never a token count.
- handoff: re-read-from-disk + append-over-rewrite discipline when
  extending a handoff file that already exists on disk.
- workflow: on-ramp classes that merge into the stage sequence partway
  (raw bug/issue intake via diagnosis into implement, foggy
  too-big-to-plan efforts via wayfinding into plan, codebase-upkeep
  findings entering a fresh cycle), with graceful if-installed
  cross-plugin routing and no enumerated skill catalog.
- workflow: single-owner routing when two adjacent capabilities both
  fit. Exclusion language wins, then the more specific claim, then the
  earlier stage.
- workflow: stale-map gotcha. Re-check the described flows against the
  actual capability inventory whenever capabilities are added, renamed,
  or retired.

## [0.4.0] - 2026-07-15

Added:

- retro: `reference/ecosystem-improvement-catalog.md`, holding a placement decision
  tree (project vs personal scope, laptop-dies test), per-target
  recommendation formats (memory, rules, hooks, skills, agents, MCP
  servers, settings), and a hook-event table verified against the current
  official hooks docs. Loaded by session-mode Phase 3.
- handoff: `context/gotchas.md`, holding failure patterns (prompt-only when
  durability is required, plan-anticipated work dropped on batch pushback,
  handoff without verifiable sanity-check evidence, continuing past an
  explicit stop). Loaded on demand from the SKILL.md checklist.

## [0.3.0] - 2026-07-14

Adopt the marketplace topic-docs convention
(`docs/conventions/topic-docs/`, contract v1.0.0):

- Handoff save-points move from `.claude/handoffs/` to the memory
  tier's concern-scoped handoffs directory, `<memory_dir>/handoffs/`
  (default `.work/handoffs/`), never committed. The workflow
  checklist moves to the topic's own memory slice,
  `<memory_dir>/<slug>/workflow-checklist.md` (default
  `.work/<slug>/`), a per-topic stage ledger: a fixed filename in the
  shared handoffs directory would clobber across two in-flight
  topics. The session's first memory-tier write verifies the resolved
  memory root's self-ignore guard (a `.gitignore` containing `*`),
  creating it (announced) when absent. No skill edits the consumer's
  root `.gitignore`. A consumer-declared convention
  (`.claude/topic-docs.yaml`, `CLAUDE.md` / rules) still wins;
  filename timestamps stay ISO-basic UTC.
- New `reference/topic-docs.md`, the plugin's binding to the contract
  (memory tier, handoffs concern directory, resolution order, guards).
  The handoff, workflow, and retro skills resolve placement through
  it; none bakes its own paths.
- The prior `.claude/handoffs/` location is retired outright, with no
  compatibility layer, no dual-read window, no migration tooling;
  move residual content manually.
