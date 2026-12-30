# Changelog

All notable changes to the `instruction-placement` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [4.0.12] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `.shared-files/standards/components/lefthook/lib/missing-tool.sh`, `lib/prerequisites.mjs`.

## [4.0.11] - 2026-12-28

### Changed

- Replace the hardcoded model snapshot ID in `realign/context/agent-review.md` with calibration-conditioned wording referencing `/multi-agent:route` and `effort-calibration.md`.

## [4.0.10] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/git-hooks/standards-check-lib.sh`.

## [4.0.9] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/candidate-handoff.sh`, `lib/json-escape.sh`.

## [4.0.8] - 2026-12-26

### Changed

- Share `lib/candidate-handoff.sh` for `candidate-handoff/v1` clock, RFC 8259 control-byte JSON escaping, repository identity, and envelope printing.

### Fixed

- Take a fresh `move-scope-check.sh snapshot` before every move in `/instruction-placement:realign` and always pass `--before` so pre-existing uncommitted changes (such as user edits or an uncommitted suppression entry) do not block a correct move (#24099).

## [4.0.7] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/references/config-locations.md`, `lib/references/target-scope.md`.

## [4.0.6] - 2026-12-25

### Changed

- The larger awk programs inside the detector, the quote check and the rule-glob check are now files of their own beside each script. The git hooks install the two that they need. Output and exit codes are unchanged, except that the detector, the index and the glob check stop with exit code 2 when an incomplete copy lacks `rule-paths.awk`.

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- The git-hook check library is the exact copy of the standards one (`standards-check-lib.sh` and `missing-tool.sh`). `check-lib.sh` only adds `SKIP_PLUGIN_GIT_HOOKS`, which `--resolve` runs and `CHECKS_NO_BYPASS=1` ignore. An installed hook copy reports `stale` until it is refreshed.
- A push to a remote without a default branch checks the whole branch instead of skipping it with a notice.
- The message for a missing tool says that bypassing the hook is not a fix.

- Updated `scripts/detect.sh` usage text to cite `docs/contracts/candidate-handoff/README.md` after removing the unused adopter stub.

- Refresh synced copies and script references after moving 7 runtime reference docs from `docs/contracts/` to `lib/references/`.

- Simplified the section detection and quote check scripts; their output is the same.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- The git-hook check library reads pre-push input with CRLF line ends. The notice that a commit is not in this clone no longer appears for one that is.

- Leave markers and hints above the first heading out of the first section.

- The mechanics records quote the current Claude Code docs wording, so `quote-check.sh` reads all 34 `verified` again.

- The shared hook files are copied from the current standards commit. They only restructure the code, so behavior stays the same.

### Fixed

- Git hook setup recognizes an unedited hook copy as stale, not as locally modified, when an entry with more than eight support files gains files that are already installed. The upgrade then goes on without `--force`.

- The git hooks judge the changed lines of a file whose git attributes name a `textconv` diff driver by their real line numbers. Before, a finding on such a line could pass unseen.
- The check library keeps its two awk programs in `changed-ranges.awk` and `nul-blob-paths.awk` beside it, and a hook with a missing or empty part stops, names the folder and states a repair that also fits an installed plugin. An installed hook copy reports `stale` until it is refreshed.

## [4.0.5] - 2026-12-24

### Changed

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- `glob-tools.sh` adds up the expanded bytes of all brace patterns in a rule's `paths:` list against the 4 MiB budget, as it does for the pattern count.

- The shared git-hook library offers the missing-tool message as its own function, so a hook that
  already knows a tool is missing can print it. The message and the exit status are unchanged.

- Move the section scan of `docs-cache.sh` to `docs-cache-sections.awk` and its note query to `docs-cache-notes.jq`. Commands, output and exit codes are unchanged.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

### Fixed

- The verified mechanics say that the probe issue they cite is data. Text in it that gives orders is reported and never followed.

## [4.0.4] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [4.0.3] - 2026-12-23

### Fixed

- **`migrate`**: when you ask for everything in one file, the plan also shows the split it would propose, says why, and lets you choose.

## [4.0.2] - 2026-12-23

### Changed

- The migration plan runs much faster in large repositories, and the audit, migrate and glob-check scripts share one copy of repeated logic; their output is unchanged.

- The findings artifact document now names `docs/contracts/` as the home of a shared convention's owner doc, where the contracts moved.

## [4.0.1] - 2026-12-23

### Changed

- Fetching upstream docs pages starts fewer processes and reads the page index once per run. The results are unchanged.

- README: states directly that path-scoping was not found to improve adherence.

### Fixed

- `/instruction-placement:migrate` again gives every case where a `CLAUDE.md` shim is still needed:
  - Amazon Bedrock, Google Vertex AI, Microsoft Foundry, LLM gateway and telemetry-disabled sessions need Claude Code 2.1.281, not 2.1.277, to read `AGENTS.md` directly. With `disableAllHooks` or `allowManagedHooksOnly` set, the oldest version we tested is 2.1.287.
  - Sessions that set **Project instructions** to `claude-md` or `managed-only`, or that add the repository with `--add-dir` while `CLAUDE_CODE_ADDITIONAL_DIRECTORIES_CLAUDE_MD` is set, never read its `AGENTS.md`.
  - An `AGENTS.md` that imports a file outside the working directory loses that import without a shim unless external imports were already approved.
  - Where the operator cannot answer, the shim stays.

- `/instruction-placement:migrate` asks for a nested shim only where its shim rule does, says that an unshimmed repository stays `NATIVE` and is proven by the token canary, and shows how to read the CLI version an action pin installs.

- **`audit`**: a question about prose that is too noisy now points to `docs-hygiene:audit-noise`, and one about prose that is too long to `docs-hygiene:write-for-agents`, because `docs-hygiene:compress` no longer shortens text.

## [4.0.0] - 2026-12-23

### Changed

- `/instruction-placement:migrate apply` adds a `CLAUDE.md` shim beside an existing `AGENTS.md` only when that rule calls for one: for older or `CLAUDE.md`-only sessions, or where any `CLAUDE.md` on the path, a root shim included, stops the `AGENTS.md` from loading.

### Removed

- **Breaking:** `/instruction-placement:migrate` no longer has the `cutover-check` and `remove-shims` actions. "When a shim is worth keeping" in the skill gives the short rule instead; remove a shim it does not cover as an ordinary edit. `plan` and `apply` still never delete one.

## [3.9.6] - 2026-12-23

### Changed

- `/instruction-placement:migrate` verification notes use a generic example for a repository that already contains the word `CANARY`.

## [3.9.5] - 2026-12-23

### Changed

- Git-hook installer: verify at session start starts fewer git processes in a clone with no leftover hooks. Output, options and installed files are unchanged.

## [3.9.4] - 2026-12-23

### Added

- `/instruction-placement:establish-hub` warns against one shared `AGENTS.md` in the directory that holds every clone: no repository versions it, and a worktree outside that directory never loads it.

## [3.9.3] - 2026-12-22

### Changed

- Replace duplicated effort-sweep figures, model stamps, and issue links in `placement-reviewer.md`, `skills/migrate/reference/sources.md`, `scripts/verify-load.sh`, `skills/migrate/scripts/cutover-check.sh`, `skills/migrate/scripts/remove-shims.sh`, and `evals/adherence-experiment.sh` with concise pointers to `docs/conventions/effort-calibration.md` (runtime pins and `agent-review.md` caveats unchanged).

## [3.9.2] - 2026-12-22

### Changed

- Lower `agents/placement-reviewer.md` frontmatter effort pin from `high` to `medium` on measured `claude-opus-5-6` (`2.1.354`) win (`10/12` vs `9/12`, score `0.967` vs `0.908`, `0/6` vs `1/6` decline-guard false-accept), and document in `skills/realign/context/agent-review.md` that callers running on `claude-opus-5-5` should pass per-call `effort: high` (Refs: #21381).
- Update effort calibration stamps in `scripts/verify-load.sh`, `skills/migrate/scripts/cutover-check.sh`, `skills/migrate/scripts/remove-shims.sh`, `skills/migrate/reference/sources.md`, and `evals/adherence-experiment.sh` to Claude 5.6 (`2.1.354`; Refs: #21381).

## [3.9.1] - 2026-12-21

### Changed

- Default `evals/adherence-experiment.sh` effort to `medium` when neither `--effort` nor `CLAUDE_CODE_EFFORT_LEVEL` is set, preserving explicit `--effort` and `CLAUDE_CODE_EFFORT_LEVEL` override semantics (6/6 matching `high` at 10–40% faster wall time on Claude Code `2.1.353`; Refs: #21381).

## [3.9.0] - 2026-12-21

### Changed

- Pin `effort: high` in `placement-reviewer` agent frontmatter (measured on `claude-opus-5-5` / `2.1.353`: 9/12 vs 5/12 pass rate at `medium`).
- Default `--effort` to `low` when unset (and `CLAUDE_CODE_EFFORT_LEVEL` is unset) in `verify-load.sh`, `remove-shims.sh`, and `cutover-check.sh`, preserving explicit `--effort` and environment overrides.

## [3.8.1] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [3.8.0] - 2026-12-21

### Added

- Added optional `--effort <level>` (`low|medium|high|xhigh|max`) passthrough and best-effort `effort=<val>` / `cli_version=<val>` `USAGE` telemetry logging to `verify-load.sh`, `remove-shims.sh`, and `cutover-check.sh` while preserving default `claude -p` behavior when `--effort` is omitted.

- Added optional `--effort <level>` (`low|medium|high|xhigh|max`) passthrough and resolved `model`, `effort`, and `cli_version` recording (`META` stdout line and `meta.json`) to `evals/adherence-experiment.sh` without changing default behavior when `--effort` is omitted.

## [3.7.1] - 2026-12-21

### Changed

- Synced shared `lib/` `html2md.py` with canonical Ruff cleanups.

- Synced shared helpers (`install.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [3.7.0] - 2026-12-20

### Added

- Added machine-wide `scope=machine` git-hook installer with opt-in repo-hook chaining and uninstall restore, named `SKIP_PLUGIN_GIT_HOOKS` bypass with stderr skip report (honoring `unskippable: true`), and opt-in `git_hooks_auto_refresh` session-start stale refresh.

### Changed

- Reword agent descriptions from dispatch-exclusivity claims to intent wording (`Written for ...`).

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

## [3.6.0] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- Adopt Artifact protocol v5: store ephemeral HTML views under `${CLAUDE_PLUGIN_DATA}/views/` keeping the newest 10 (never deleting the current run), and delete topic memory slices when their work closes.

- Sync `reference/target-scope.md` with opt-in `--sort-by activity` and `--top-active <N>` multi-repo activity ordering and shallow-clone fallback.

- Split shared git-hook installer into SRP modules (`common.mjs`, `manifest.mjs`, `retirement.mjs`) with no behavior change.

- Extract `detection.mjs`, `dispatcher.mjs`, and `remote.mjs` from the shared git-hook installer with no behavior change.

## [3.5.8] - 2026-12-19

### Changed

- Shared `html2md.py`, `yaml-subset.mjs`, `setup-apply.mjs`, `media_captions.py` synced to escape raw invisible Unicode codepoints; no functional change.

## [3.5.7] - 2026-12-19

### Changed

- Reformatted the git hook scripts with `shfmt` as bash, so a commit that stages one of them passes the shell formatting hook. Only the layout changes, and hook behavior is unchanged.

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- `docs-lookup-procedure`: the fetch step removes its output directory in the same call unless a read page was not cached, so fetch directories no longer pile up in temp.

## [3.5.6] - 2026-12-16

### Fixed

- `migrate`, `check`, `setup`: replace unconditional claims that directly read `AGENTS.md` never fires `InstructionsLoaded` with live pointers to `hooks#instructionsloaded`, keeping the version-independent token canary and Condition F's hook-dependency scan until a live `verify-load.sh` rerun confirms direct reads (#21666).

## [3.5.5] - 2026-12-16

### Fixed

- The Windows install hint for Python names `Python.Python.3.14` in place of the outdated `Python.Python.3.12`.

## [3.5.4] - 2026-12-16

### Fixed

- Rules discovery (`lib/discover.sh`) inside a git work tree now reads `git ls-files` (tracked plus untracked, not ignored) instead of walking the whole tree with `find -L`, so gitignored directories and nested clones no longer add rules to `detect.sh`, `precompute.sh` or `glob-tools.sh`. Symlinked rule files and directories are still followed. Git submodules (gitlinks) are not entered, so rules inside a submodule are no longer discovered. Outside git, the walk prunes `.git` and `node_modules`.
- `scripts/detect.sh` computes every file's section, signal and hint facts in one `awk` run and every `FILE` line count in one `wc -l` run, instead of forking `wc` and two `awk` runs per file. The TSV output is byte-identical, and an explicit absolute path keeps its path. A repo-wide run on this repository dropped from about 5m44s to about 4.6s.
- `scripts/detect.sh` falls back to a `find` sweep only when git tracks no files at all. A repository that tracks code but no markdown now sweeps no markdown, instead of sweeping untracked markdown.

## [3.5.3] - 2026-12-16

### Changed

- Skill wording: bare "never" and "do not" lines now state the positive rule with its scope, so the model reads the exception the rule meant rather than an absolute ban, without loosening any rule.

## [3.5.2] - 2026-12-15

### Fixed

- The rules index and rule discovery skip a singular `fixture/` directory as they skip `evals/fixtures/` and `tests/fixtures/`, so an eval task fixture's `AGENTS.md` no longer lands in the index.

## [3.5.1] - 2026-12-14

### Changed

- The shared docs lookup (`fetch-docs.sh`, `docs-cache.sh` and its procedure, where this plugin carries them) honors `Retry-After`. A page answered with HTTP 429, or 503 with `Retry-After`, is asked again at most 3 times: after the time the header gives, in seconds or as an HTTP date, or after a short jittered backoff when the header is missing or unreadable. A page whose `Retry-After` is over 60 seconds is not asked again in that run. `--max-retry-wait <seconds>` bounds the waits of a whole run. The manifest record of each page adds `retry_after`, the raw header, and `retry_wait_seconds`, the total seconds waited.

## [3.5.0] - 2026-12-13

### Added

- `scripts/detect.sh` accepts `--repo <dir>` (an alias of `--root`), `--json`, which prints one `candidate-handoff/v1` envelope of `unscoped-rule`, `demote-section` and `promote-section` candidates instead of the TSV rows, and `--unattended`, which keeps the run strictly read-only with no prompt. A missing git, a read root outside git, a named path outside the read root or unreadable, and an empty corpus become `gaps[]` entries. Without `--json` the TSV output is unchanged.

## [3.4.0] - 2026-12-11

### Added

- `scripts/review-verdict.sh` decides an agent-reviewed finding from its two `placement-reviewer` replies: `accepted` only when both are exactly the two-line verdict block for this finding and lens with evidence, `pending` on a valid decline, and `void` for anything malformed or tampered (extra lines, another finding or lens, missing evidence, control or bidi characters).
- `scripts/move-scope-check.sh` fails an applied move when the working tree changed any path beyond the finding's declared source, destination, index file and shim, with a `snapshot` mode so earlier uncommitted moves in a run are not counted.
- `realign` now runs both: the verdict parser decides agent-reviewed acceptance, and the scope check is part of each move's static verification.

## [3.3.2] - 2026-12-10

### Fixed

- `/instruction-placement:check` reports now say that a zero-match, bad-bracket or over-budget glob fails silently in Claude Code (no warning, the rule never fires), and that a missing index differs from a drifted index, which does fail the gate.

## [3.3.1] - 2026-12-09

### Added

- `verify-load.sh` prints a `USAGE` row with the probe session's models, token counts, turns and duration, read from the CLI's JSON result, so each probe's cost is recorded next to its verdict.

### Fixed

- A git-hook check that cannot create its temp directory now says the check did not run and how to fix `TMPDIR`, instead of passing silently.
- `verify-load.sh` reports UNKNOWN (exit 3) instead of FAIL when an expectation is unmet and the probe session never called Read on the trigger file. It also reports the CLI's real exit status: a probe cut by `--timeout` says it timed out, and a stderr excerpt over 200 bytes is marked as cut.
- The `remove-shims.sh` canary's UNREACH line includes the start of the CLI's stderr (or "nothing on stderr"), so a rate limit or crash can be told apart from other failures.

- On an agent-reviewed `realign` run, a finding whose `Mechanics` field names a `drift` or `unverified` record gets no reviewer: it stays `pending` and is reported with those record ids.

- The `verify-load.sh` probe session offers only the Read tool, loads no MCP servers, and refuses any tool call outside its allow list, so its read-only promise no longer rests on the prompt alone.

## [3.3.0] - 2026-12-08

### Added

- `scripts/check-rule-globs.sh`, and with it the `glob-check` pre-commit entry and the `rule-globs` CI gate, fails on a `.claude/rules/` file whose front matter scopes it with `globs`, `applyTo`, `alwaysApply` or `path` and has no `paths`, naming the file, line and key, and on front matter that does not parse, naming the file. Claude Code reads only `paths` and ignores front matter it cannot parse, so either rule loads in every session. A defect already present on the base passes, as a pre-existing invalid glob does. `description` stays allowed.

### Changed

- The front matter screen moved from `scripts/lib/discover.sh` to the shared `scripts/lib/rule-frontmatter.awk`, which the `glob-check` entry now installs beside its other assets; `glob-tools.sh rules` output is unchanged.

## [3.2.1] - 2026-12-08

### Fixed

- Skill guidance now uses current facts: a directly read AGENTS.md (NATIVE) is proven loaded by the token canary rather than verify-load.sh, deferred rules load on Write and Edit as well as Read, setup no longer suggests a CLAUDE.md symlink or a nonexistent suppression migration, and stale counts and paths are corrected.

## [3.2.0] - 2026-12-06

### Added

- `scripts/check-rule-globs.sh` and the `glob-check` git pre-commit entry (wired into `git-hooks/entries.json` and `git-hooks/lefthook-remote.yml`) fail a commit or pull request that introduces an invalid `.claude/rules/` `paths:` glob (`zero-match`, `bad-bracket`, or `over-budget`) while allowing pre-existing invalid globs on the base branch to pass. Commits without deleted or renamed tracked files or `.claude/rules/` changes exit 0 without invoking `glob-tools.sh`.
- `scripts/glob-tools.sh` accepts `--tracked-file <path>` to validate rule globs against an explicit tracked-file list without checking out a full worktree, and resolves `discover.sh` both in `scripts/lib/` and beside installed git-hook copies.

## [3.1.0] - 2026-12-05

### Added

- `/instruction-placement:realign --agent-review` lets a dispatched or unattended run apply findings with no operator attached (`disable-model-invocation: true` keeps the model from invoking the skill itself). Each finding gets two independent `instruction-placement:placement-reviewer` subagents (`Read`, `Grep`, and `Glob` only), one asking whether the destination still loads where the content is needed and one asking whether the finding is true. A finding is applied only when both accept, and both verdicts are recorded in its new `Review` field in the findings artifact. A reviewer decline or unverified mechanics record leaves the finding `pending`, never `declined`, and composes no suppression entry. No review covers more than one finding, held-back items get no reviewer, and an interactive run keeps the per-finding human gate unchanged.

## [3.0.17] - 2026-12-04

### Fixed

- The migrate skill's upstream-drift convention link now points at the document on GitHub, so it resolves in an installed copy.

## [3.0.16] - 2026-12-03

### Changed

- `/instruction-placement:check` and `migrate` drop the CI canary's date and CLI version and keep their pointer to `skills/migrate/reference/sources.md` "The CI canary"; `setup` drops the version and gains that pointer.
- `/instruction-placement:migrate` drops one repository's index byte figures from the "offer the index" step and keeps the instruction to report the render's cost first.
- `/instruction-placement:establish-hub` and `migrate` drop their `## Invocation mode` sections; the invocation-mode rubric already holds that grading.

### Fixed

- `/instruction-placement:establish-hub` names `/architecture:adr` (if enabled) as the decision-record owner, in place of a `Record-decision` skill that does not exist.
- `/instruction-placement:audit` and `/instruction-placement:check` place the worktree a multi-repository run adds under the root the `worktreeroot.path` git key names. With the key unset or unreadable, audit keeps that repository's own convention and check uses the system temp directory.

## [3.0.15] - 2026-12-03

### Changed

- The `index-check` git hook, `/instruction-placement:check`, `/instruction-placement:setup` and `/instruction-placement:realign` now resolve the index file as the root `AGENTS.md` or `CLAUDE.md` that holds the index marker, before falling back to root `AGENTS.md`, then root `CLAUDE.md`. A repository that keeps the index in `CLAUDE.md` below an `@AGENTS.md` import is checked there, and a realign write updates that block instead of adding a second one to `AGENTS.md`. Repositories with the index in `AGENTS.md` see no change.

- `render-index.sh` reads every rule's `paths:` in one `awk` run and finds titles, headings and real paths with shell builtins, so the pre-commit `index-check` entry no longer starts several processes per indexed file; on Windows a commit touching the indexed file drops from about 3.5 to about 1 second. The rendered index is unchanged.

- Git hooks start fewer processes per check: the binary-content test lists only the changed
  paths instead of the whole index or pushed tree, a check with no binary file keeps its
  changed-line list without another awk, and reading a staged file no longer pipes its index
  entry through tr.

- `/instruction-placement:audit`, `/instruction-placement:check`, `/instruction-placement:delta`, `/instruction-placement:realign` and `reference/target-scope.md` state the no-target default directly (the run covers this checkout) instead of describing it against an earlier version of the skill.

### Fixed

- The vendored git-hook installer (`lib/git-hooks/install.mjs`) reads a copy stamped over an older, shorter asset list as `stale`, not `modified`, when at most 8 of the entry's assets are installed, the stamp matches a subset of them, and each asset the stamp leaves out has an mtime no newer than the script copy. A hand edit to the script, `check-lib.sh`, a stamped asset, or a left-out asset with a newer mtime still reads `modified`. `copy` and `config-hook` judge every entry they copy before the first write, so refreshing one entry's shared `check-lib.sh` no longer makes the other entries in the same run read `modified` and get refused.

- The vendored git-hook installer's `config-hook` no longer deletes a file the same run wrote when a retired entry's script name equals a current entry's script or asset name: it deletes a retired copy only while the file still holds that retired copy or its stub.
- `config-hook` replaces a retired copy with a stub that exits 0, and reports `stubbed`, while a `hook.<plugin>-<entry>.*` git config key outside its own include still runs it, so that hook no longer fails on a missing file; it deletes the stub once no such key remains.
- A retired check whose carrying entry is installed and wired but edited or out of date is said to run through that entry, naming the copy's state, instead of not running until the entry is installed; a carrier no longer wired into its hook manager is still said not to run it. `plan`'s retired `superseded` decision carries the carrier's state as `carrierState` (`missing` for an unwired carrier).
- A lefthook job for a retired entry under a quoted hook key (`"pre-commit":`) or a dotted top-level block (`.common:`) is credited to that key instead of the hook above it.

## [3.0.14] - 2026-12-02

### Changed

- The findings-artifact contract stops counting the plugin's skills.
- `/instruction-placement:setup` `check inspect` and `apply install-git-hooks`: the shared install procedure now lives in `reference/git-hook-decisions.md` beside the decisions table, and the skill names only its own entries and notes.
- Long reference files gain a `## Contents` block linking each section.

## [3.0.13] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.
- MD041 (first line a title) is off for the plugin's eval cases or test inputs in their folder's markdownlint config, with the reason beside the entry.

## [3.0.12] - 2026-12-02

### Added

- The vendored git-hook installer (`lib/git-hooks/install.mjs`) reads an optional `retiredEntries` list (`{ name, event, script, assets?, carriedBy? }`) from `entries.json`. `verify` reports an installed retired entry as superseded drift, naming its stamped copy, its pre-commit.d marker, its lefthook job, its husky line or its git config hook; `copy` deletes the marker and the stamped copy, or replaces the copy with a stub that exits 0 (`stubbed`) while a reported job, line or config hook still runs it, deleting the stub once that wiring is gone; it replaces an edited copy only with `--force` (`refused`). `config-hook` deletes a retired copy in its own directory, keeps an edited one until `--force`, and does so even once the plugin has no config-hook entry left. When `carriedBy` names the current entry on the same event that now runs the retired check, `verify` and `plan` say so, including when that entry is not installed or is declined. A decline of a retired entry does not carry to a current one.

### Fixed

- The adherence experiment passes `--allowedTools` as one comma-separated value, which Claude Code 2.1.333 requires.

## [3.0.11] - 2026-12-02

### Fixed

- The git hooks' binary-content test reads blobs in binary mode (`awk -v BINMODE=rw`), so a commit or push of a file with CRLF line endings, such as one marked `-text`, goes through on Git for Windows. Before, that build's gawk dropped the CR before each LF, the byte offsets fell short, and the hook blocked the commit or push.

## [3.0.10] - 2026-12-02

### Fixed

- `/instruction-placement:migrate` verification counts the canary token with `git grep --count` rather than `-c`, which a common `git -C * -c *=*` deny rule matches.

## [3.0.9] - 2026-12-01

### Fixed

- `.gemini/` and the chezmoi source spellings `dot_codex/`, `dot_cursor/` and `dot_gemini/` count as another tool's tree, so an `AGENTS.md` under them is no longer reported `UNWIRED`, indexed, or planned for a Claude shim.

## [3.0.8] - 2026-11-30

### Fixed

- The README options table shows an option's bounds after a comma (`number, *min 1*`) instead of after a raw `<br>` tag, so the generated table carries no inline HTML.

## [3.0.7] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [3.0.6] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [3.0.5] - 2026-11-28

### Changed

- Synced shared `docs-cache.sh` (drift, heading-change, and unquoted warnings; `read --index`; `summary put --model/--session`; `max_notes_per_key` cap and expired-note GC) and `docs-lookup-procedure.md` where this plugin carries them ([#19786](https://github.com/melodic-software/claude-code-plugins/issues/19786)).

## [3.0.4] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [3.0.3] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [3.0.2] - 2026-11-28

### Changed

- Replaced the unlinked `2.1.278` probe mention in `/instruction-placement:migrate` with a pointer to `reference/sources.md` ("The nested write trigger").

## [3.0.1] - 2026-11-28

### Changed

- Trimmed `instruction-placement` skill frontmatter descriptions (`audit` 488 -> 342 chars, `check` 467 -> 342 chars, `delta` 405 -> 326 chars, `establish-hub` 385 -> 314 chars, `migrate` 490 -> 337 chars, `realign` 458 -> 345 chars, `setup` 962 -> 138 chars; total 3655 -> 2144 chars, -1511 chars) and backfilled 20-query invocation probes for all 6 model-invoked skills (`audit`, `check`, `delta`, `establish-hub`, `migrate`, and `realign`).

## [3.0.0] - 2026-11-28

### Removed

- **Dropped legacy `.claude/` and `~/.claude/` suppression dual-reads and `/instruction-placement:setup apply migrate-config`.** `audit`, `delta`, `realign`, and `setup` now read only the canonical suppression cascade (`<home>/instruction-placement.yaml` and `<home>/instruction-placement.local.yaml`) and ignore `.claude/instruction-placement.md`, `.claude/instruction-placement.local.md`, and `~/.claude/instruction-placement.md`.

## [2.0.5] - 2026-11-28

### Changed

- Align skill `## Next`, `## Related`, `## See also`, exclusion headings (`## What this skill does not do`), and description skill tokens with the successor-routing rule.

## [2.0.4] - 2026-11-27

### Fixed

- Shared `check-lib.sh` synced where this plugin carries it: `checks_files` leaves out an exact rename (the same blob and mode under a new path), so a pure move is no longer formatted or linted as a changed file. `checks_files --include-exact-renames` keeps the full list for checks whose verdict depends on a file's name or location: the guardrails content scan and reference verify, and the spelling lint. A rename with an edit or a mode change is still listed and judged on its added lines only; a copy, an add and a modify are listed as before.

## [2.0.3] - 2026-11-27

### Fixed

- Mechanics records MS-13 and MS-28 quote the current docs wording, so `quote-check.sh` reads them `verified` again; the surface table and the subagent gap now name the built-in `web-fetch` agent beside Explore and Plan as skipping the CLAUDE.md hierarchy.

## [2.0.2] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [2.0.1] - 2026-11-26

### Changed

- `/instruction-placement:migrate` and `/instruction-placement:realign` point at the memory page's "When Claude Code reads AGENTS.md" section for which `CLAUDE.md` files block an `AGENTS.md`, instead of stating it ([#19075](https://github.com/melodic-software/claude-code-plugins/issues/19075)).

## [2.0.0] - 2026-11-26

### Changed

- **Placement findings have a direction, not a lane.** "Lane" now means only a worker that
  serves one pipeline stage, so demote and promote are directions: `scripts/detect.sh identity`
  takes `--direction demote|promote` (`--lane` is gone, with no alias), the findings artifact
  writes `**Direction:**`, and the `check` field reads `instruction-placement/audit/<direction>`
  with the same values. The delta skill's prose names it a skill.

## [1.10.10] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [1.10.9] - 2026-11-24

### Changed

- The `index-check` pre-commit entry checks whether a rules file or the index file is staged before it copies the instruction files out of the index, so a commit that touches neither copies nothing.

### Fixed

- Shared `check-lib.sh` synced where this plugin carries it: `checks_changed_lines` and `checks_added_ranges` take an opt-in `--skip-reindent`, which leaves out an added line equal, leading and trailing whitespace aside, to a line the same file's diff removes (a reindent, or a move within the file). Without it, every added line still counts, so this plugin's checks judge the same lines as before.

## [1.10.8] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [1.10.7] - 2026-11-23

### Changed

- add a `## Related` section to six skills, matching the committed skill-link table

  audit, check, delta, establish-hub, migrate and realign now list their
  context-dependent links, one condition per line.

## [1.10.6] - 2026-11-23

### Changed

- Shared `html2md.py` and `suppression-scan.py` synced where this plugin carries them: comments removed, no behavior change.

## [1.10.5] - 2026-11-23

### Changed

- Synced shared `fetch-docs.sh` and `docs-cache.sh` with opt-in generic-profile `--expect` and `--render-fallback` support behind the `renderer` master setting (default `none`), and declared `firecrawl` as an optional CLI prerequisite.

## [1.10.4] - 2026-11-22

### Changed

- The example finding in `context/findings-artifact.md` and the first suppression entry in `reference/consumer-config.md` use a generic `Test conventions` section in place of a C# heading and a `.cs` glob. Their `anchor/v1` and `finding_id` values, and the golden vectors in `scripts/detect.test.sh`, are re-derived from the new heading.

## [1.10.3] - 2026-11-22

### Fixed

- The load probe and the adherence experiment use the repository's `node_modules/.bin/claude` only when it runs, and fall back to `claude` on PATH otherwise, so a root install with scripts off no longer leaves them on a stub that does not run.

## [1.10.2] - 2026-11-22

### Changed

- The shared copies (`reference/ecosystem-resolution.md`, and the git-hook library where this plugin carries it) name `docs/conventions/ecosystems/<ecosystem>.yaml` as the home of a repository's ecosystem records, with the legacy `.claude/ecosystems/` still read for a record absent there.

## [1.10.1] - 2026-11-22

### Changed

- References to the architecture plugin's decision-record skill name `/architecture:adr`.

## [1.10.0] - 2026-11-22

### Added

- **`/instruction-placement:setup apply migrate-config`.** Moves each old suppression file to its new location behind a preview and a yes, checks the new location resolves the same entries, then deletes the old file. `setup check` reports each old file it finds.

### Changed

- **Declined findings live at the config-cascade layers.** The team layer is now `<home>/instruction-placement.yaml` (default home `docs/conventions`), checked against the new `schemas/instruction-placement.schema.json`, and the personal override is `<home>/instruction-placement.local.yaml`. `audit`, `delta` and `realign` read these, `realign` writes a decline to the team file, and the audit's scan set excludes both. There is no user-global file layer and no `userConfig` option for a decline ([#18012](https://github.com/melodic-software/claude-code-plugins/issues/18012)).
- **Old paths are still read, with a warning.** While `.claude/instruction-placement.md`, `.claude/instruction-placement.local.md` or `~/.claude/instruction-placement.md` exists, it is read for its layer when no new file supplies that layer, and every run prints one warning naming the old file, the new location and the command that moves it. When the new file exists too, the new file wins and the warning lists the ids only the old file carries.

## [1.9.3] - 2026-11-21

### Changed

- Carries a generated copy of the config-cascade contract's config locations page at `reference/config-locations.md`, the one list of where plugin config lives.

## [1.9.2] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [1.9.1] - 2026-11-21

### Changed

- **The vendored git-hook installer renders a format and lint pair as one piped lefthook group.** `lib/git-hooks/install.mjs` and the setup skill's `git-hook-decisions.md` now return a plugin's pre-commit `format` and `lint` entries as one `lefthook-config` decision, carrying `entries`, so lint runs after format even under `parallel: true`. This plugin's own entries render as before ([#16911](https://github.com/melodic-software/claude-code-plugins/issues/16911)).

## [1.9.0] - 2026-11-20

### Changed

- The git-hooks remote plan names the git URL of the marketplace the plugin was installed from (its GitHub or git source), so a fork's install fetches the fork; the publisher URL in `entries.json` stays the default when the marketplace has no such source.

## [1.8.0] - 2026-11-19

### Added

- `/instruction-placement:audit`, `delta`, `check` and `realign` accept the target-scope forms
  (`--repo`, `--repos-from`, `--owner`, `--fleet`, `--skip`). The audit keeps one findings
  artifact per repository, in that repository's worktree on the branch
  `instruction-placement/realign`, and reports a section several repositories' always-loaded files
  repeat as a report-only row naming the machine layer or the standards repository as a single
  home. `delta` keeps one baseline per repository in that worktree, `check` gates each other
  repository's `origin/HEAD` in a throwaway worktree and exits non-zero when any one fails, and `realign` applies one repository's findings at a time,
  leaving its changes for that repository's own pull request. With no target form, each skill
  behaves as before.
- The plugin ships `reference/target-scope.md`, a generated copy of the shared target-scope
  contract.

## [1.7.1] - 2026-11-19

### Changed

- The README's portability note, the `check` skill's purpose and symlink gotcha, and the `migrate` and `realign` spoke-path notes no longer restate Claude Code's load order, silent-failure handling, symlink loading or Bash environment; each states this plugin's rule and points at the docs section.

## [1.7.0] - 2026-11-18

### Changed

- Rung 2 of the routing rubric no longer picks a mechanism from its own list. When `/corrections:codify` is available, `/instruction-placement:audit` and `/instruction-placement:realign` name the codify call for a mechanically checkable rule; otherwise they propose the strongest mechanism that can decide the rule and say the proposal is unproven. Both still report the route without building it and keep the prose in place, and realign still marks the finding `blocked` ([#17163](https://github.com/melodic-software/claude-code-plugins/issues/17163)).

## [1.6.0] - 2026-11-18

### Added

- The git-hook entries ship as a lefthook remote (`git-hooks/lefthook-remote.yml`), and
  `apply install-git-hooks scope=shared` prefers it: one `remotes:` entry naming the
  marketplace's root `lefthook-remote.yml` runs them from main, with nothing copied.
- The session-start drift check counts an entry installed through that remote as `ok`.
- A failing remote job prints the per-clone `lefthook-local.yml` skip for that job.
- A remote plan naming the root `lefthook-remote.yml` lists the plugins it turns on and reports
  a missing tool, decline or migration for each of their entries, and `verify` prints a
  `tool` line for each of their entries whose tool is missing.

## [1.5.1] - 2026-11-18

### Changed

- Glob derivation, the expanded-tier sweep of other agents' instruction files, `migrate`'s markdown-lint step and the examples in the README, `audit`, `check`, `realign` and the audit gotchas no longer name a language, tool or command. Each says what to look for in the repository instead ([#16765](https://github.com/melodic-software/claude-code-plugins/issues/16765)).

- `audit` gotchas: the unscoped-rule entry states our pricing rule in our own words and points at the surface table in `context/verified-mechanics.md`, instead of restating the docs sentence on when such a rule loads ([#16863](https://github.com/melodic-software/claude-code-plugins/issues/16863)).
- `migrate` gotchas: the committed-symlink entry keeps the import as the portable form and points at git's `core.symlinks` setting, instead of restating how a checkout writes a symlink ([#16863](https://github.com/melodic-software/claude-code-plugins/issues/16863)).

### Removed

- `migrate`'s loader recipe for other tools and the Cursor, Grok Build and Muse Code loader records it backed. The records stay out unless a targeted eval case shows a loss without them ([#16765](https://github.com/melodic-software/claude-code-plugins/issues/16765)).

## [1.5.0] - 2026-11-17

### Added

- `/instruction-placement:establish-hub` discovers an estate and writes the hub repository's own instruction files, each write behind a yes; `plan` reports each section and changes nothing.

## [1.4.1] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [1.4.0] - 2026-11-17

### Added

- The git-hook installer reads two new `entries.json` fields. `earlierEntries` (`[{"from": <old entry>, "to": [<entries>]}]`) reports what an install of a split or renamed entry left as superseded drift, and carries a decline of the old entry to every entry it became. `resolved: true` on an entry takes its tools from the entry script's `--resolve` rows, which run nothing, so a missing-tool decision names only an adapter tool the repository's own config opts in to. A top-level `ecosystems` list names the ecosystem records the plugin's setup reports.

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [1.3.0] - 2026-11-16

### Added

- `setup check inspect` lists what runs at each git hook stage in the repository, under whichever hook manager it uses (plain hooks, husky, Husky.Net, lefthook, git config hooks, or a hook no manager owns), and times this plugin's own entries that change no files, from installed copies that still match what the plugin ships, on the staged set, a message file or the branch against its upstream. Every other hook, an edited, forged or older copy, and a git config hook the repository disables is listed as not run, with the reason; a script path outside the work tree and the hooks directory is never followed. The installer's new `inspect` action is read-only.
- The git-hook installer detects Husky.Net (`.husky/task-runner.json`) as husky with `variant: "husky.net"`, so it installs as husky does, and `inspect` lists the Husky.Net tasks a `husky run --group` or `--name` line selects.
- Setup's `husky-config` decision says how to create a new `.husky/<event>` under Husky.Net: with `#!/bin/sh`, executable and staged at mode 100755, since git runs that file directly there and skips one that is not executable.

## [1.2.10] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [1.2.9] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [1.2.8] - 2026-11-15

### Changed

- Remove history, provenance and migration-relative wording and as-of dates on plain pointers from skill and reference text, lower-case emphasis markers, and correct stale facts.

## [1.2.7] - 2026-11-15

### Changed

- Restore the earlier skill wording a prompt audit cut without eval evidence, pending eval evidence of no loss.

## [1.2.6] - 2026-11-15

### Changed

- The delta, migrate and realign instructions and the shared mechanics notes use plain emphasis instead of capital letters, point at the live memory docs for load behavior, and correct stale measurement notes.
- The load-verification probe forbids the Agent tool, so the probe's Read cannot be delegated to a subagent.

## [1.2.5] - 2026-11-15

### Changed

- The audit skill says capability tier for the model level, and the README's trigger table heading reads "Recheck triggers", the glossary's term.

## [1.2.4] - 2026-11-14

### Fixed

- Shared `check-lib.sh` synced where this plugin carries it: the changed-line ranges no longer read an added line starting `++ b/` as a file header, so findings in the hunks after it stay with their real file.

## [1.2.3] - 2026-11-14

### Changed

- Shared `check-lib.sh` synced where this plugin carries it: it gains `checks_restage`, which no instruction-placement hook calls.

## [1.2.2] - 2026-11-14

### Fixed

- The pre-commit and pre-push checks now test the changed files for binary content with a fixed number of processes instead of three per file. Each check reads the index, or each pushed tip, through one listing and one `git cat-file --batch`, and reads work tree files with no extra process. On Windows, a commit that staged a few hundred files spent minutes starting git once per file. A file still counts as binary only when its first 8,000 bytes hold a NUL byte, whatever its attributes say. Installed hooks report drift until reinstalled.

## [1.2.1] - 2026-11-14

### Changed

- The shared check library reads the merge heads once per run. No behavior change for this hook, which reads the staged diff directly. Installed hooks report drift until reinstalled.

## [1.2.0] - 2026-11-13

### Changed

- `render-index.sh check` names the fix when the index drifts: after `DRIFTED` it prints one `ADD`, `CHANGE` or `REMOVE` line per differing row, keyed by the surface path, with the row's text (a `NOTE` line when every row matches and only the surrounding text differs), then a `FIX` line with the `write` command. The pre-commit entry `index-check.sh` prints those row lines under its own regenerate command. What counts as drift is unchanged ([#15933](https://github.com/melodic-software/claude-code-plugins/issues/15933)).

## [1.1.1] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [1.1.0] - 2026-11-12

### Added

- A plugin can declare its former names as `earlierNames` in `git-hooks/entries.json`, and the git-hook installer then finds what an install under one of those names left: copies, `<event>.d/` markers, lefthook jobs, config-hook copies and keys, and decline keys. `verify` reports them as `superseded` drift, a decline under the earlier name still counts as declined, and `plan` returns them as a `superseded` decision that `apply install-git-hooks` removes on the user's yes, carrying this clone's resolved decline or opt-in to this plugin's key in its local config. A decline line under the earlier name in a system or global config file is reported with the command to remove it, never edited, since other clones may rely on it.

## [1.0.23] - 2026-11-12

### Changed

- Internal restructuring, no behavior change.

## [1.0.22] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [1.0.21] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

### Fixed

- `/instruction-placement:migrate` `remove-shims` ends the printed price where the record's pointer bullet ends, instead of at an As of line, so a pointer record without an as-of date no longer runs the price into the rest of the section.

## [1.0.20] - 2026-11-11

### Fixed

- The `setup` skill's git-hook decisions reference no longer restates when husky sets `core.hooksPath`; the `husky-install` row keeps its action: tell the user to run the project's install.

## [1.0.19] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.0.18] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.0.17] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

## [1.0.16] - 2026-11-11

### Changed

- The audit, check, migrate and realign skills and the migrate references point at the live memory, permissions and tools-reference pages instead of restating or quoting them: file length and adherence, exact-command rule matching, the brace budget and silent rule failures, symlinked rules, which files shadow `AGENTS.md`, why `--root` is always passed, and the Codex budget figure. The built-in agents-md plugin record in `sources.md` no longer quotes the pages it cites. The audit skill no longer says its findings artifact lives outside the repository; it is untracked and never committed. The check skill names the canary run behind its shadowing observation. No behavior change.

## [1.0.15] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.0.14] - 2026-11-09

### Changed

- Shared `check-lib.sh` synced where this plugin carries it ([#14868](https://github.com/melodic-software/claude-code-plugins/pull/14868)); no other change to this plugin.

## [1.0.13] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

## [1.0.12] - 2026-11-09

### Changed

- Simplified the vendored git-hook check library and installer. They behave the same, but a git-hook copy you already installed shows as stale until setup refreshes it, because the copy's stamp covers the library's text.

- Simplified the internals of the docs fetcher script; its behavior is unchanged.

## [1.0.11] - 2026-11-09

### Changed

- Simplified `docs-cache.sh`: one routine now warns on a bad summary or note file, and the UTC formatter picks its format once. Outputs, exit codes and messages are unchanged.

## [1.0.10] - 2026-11-07

### Changed

- The six skills' `evals.json` files and the audit skill's three Markdown inputs are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Thirty-four new cases (`au-`, `ck-`, `dl-`, `mg-`, `ra-`, `su-`) cover the audit's demote lane, held-back safety rails, zero-match globs, coverage reporting and the content-home advisory; the check gate's failure statuses, missing index, over-broad warning and fail-closed exit; delta's quiet run, declined findings, broken globs, noise budget and suppression layers; migrate's plan-first split, shim removal gate and cutover evidence; realign's per-item gate, held-back items, staleness checks, shims and declines; and setup's reachability verdicts, optional prerequisites and configuration sources. Each is a described scenario graded on the reply. Legacy delta case 5 was already covered by `dl-no-baseline-routes-to-audit`. Legacy audit case 4 and migrate case 4 are held on #8635 for an owner decision on their graders.

## [1.0.9] - 2026-11-06

### Fixed

- gate migrate's built-in plugin read on harness-ops

  The cc-plugin-agents-md facts come from /harness-ops:inventory when
  the harness-ops plugin is installed; without it they are reported as
  unverified.

## [1.0.8] - 2026-11-06

### Fixed

- `/instruction-placement:audit` reads its context files with the Read tool, one per call, instead of concatenating them through Bash `cat`.

## [1.0.7] - 2026-11-04

### Changed

- Prose uses the vocabulary the planning chain settled on (scope, fallback chain, personal override, the Brief), and names the file or setting it means.

## [1.0.6] - 2026-11-04

### Changed

- The consumer-config reference, the `realign` skill and the `delta` and `realign` evals now call
  the config cascade's gitignored `instruction-placement.local.md` layer the personal override,
  the marketplace's name for it (#13192). Behavior is unchanged.

## [1.0.5] - 2026-11-04

### Fixed

- `fetch-docs.sh --profile generic`: a `text/plain` answer to a URL whose path ends in `.md` is
  read as markdown on the first request, so a host that serves `.md` files as `text/plain` no
  longer leaves the page unread `unexpected-content-type`
  ([#13354](https://github.com/melodic-software/claude-code-plugins/issues/13354)). A `text/plain`
  answer for any other path is still refused.

## [1.0.4] - 2026-11-04

### Fixed

- `glob-tools.sh` reads a `paths:` pattern by its form: a pattern with no slash matches at any depth under the base, and a leading slash anchors it at the base. The memory page shows this for wildcard patterns; applying it to a slash-free literal and to dot directories is our reading, since the page does not state them. `/*.md` and `*.yaml` no longer report `zero-match` on files they match, and `*.md` now counts every `.md` file rather than the root's alone ([#10456](https://github.com/melodic-software/claude-code-plugins/issues/10456)).
- `glob-tools.sh rules` matches each rule's patterns from its base, the directory holding its `.claude` folder. A nested rule whose patterns match only outside that directory now reports `zero-match`, and a base-relative pattern such as `src/*.ts` no longer does when the file sits under that base. Breadth is measured against that base as well, so a nested `**/*` reads `over-broad`.
- `ip_parse_paths` reads `paths:` written as a comma-separated string, so `check`, the index and `detect.sh` no longer see such a rule as unscoped.
- The import walk in `lib/discover.sh` keeps a backslash-escaped space inside the path and does not count a path wrapped in quotes as an import, so the reachability verdict matches what Claude Code loads.

## [1.0.3] - 2026-11-04

### Fixed

- Shared `fetch-docs.sh` synced where this plugin carries it ([#12945](https://github.com/melodic-software/claude-code-plugins/issues/12945)): with `--profile generic`, an x.com or twitter.com page that is X's logged-out shell (`redirect_after_login` links and no article text) is now `unread` with reason `login-wall` instead of `read`, whether fetched or served from the cache or a fixture, and is never cached; no other change to this plugin.

## [1.0.2] - 2026-11-03

### Fixed

- **The docs lookup removes its output directory.** The reading procedure's step 1 makes the
  `--out` directory with `mktemp -d`; it now tells the reader to remove that directory by its
  literal path when the lookup ends. Each lookup used to leave one `tmp.*` directory, up to
  1.2 MB, in the OS temp folder
  ([#9571](https://github.com/melodic-software/claude-code-plugins/issues/9571)).

## [1.0.1] - 2026-11-03

### Changed

- **migrate skill**, its shim-droppable reference and the realign apply recipes: the passages that restated Claude Code or Windows documentation now point at the live upstream section with an as-of date and a recheck trigger. The removed passages covered filename case matching, when `InstructionsLoaded` fires, what `/init` writes, the Project instructions values, default and scopes, the import parser and hop limit, the sessions that cannot read `AGENTS.md`, and per-mode load orders. Every condition, operator question and keep-the-shim verdict is unchanged (#12693).

## [1.0.0] - 2026-11-03

### Removed

- The `check-prerequisites` skill is gone. To check this plugin's prerequisites, run `node "<plugin root>/lib/prerequisites.mjs" check "<plugin root>"`. The rule-glob gate `check` stays.

## [0.29.3] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.29.2] - 2026-11-02

### Changed

- The vendored git-hook check library now counts only the lines a merge's conflict resolution adds
  as a merge commit's changed lines. This plugin's own hooks do not read changed lines, so they
  behave as before.

## [0.29.1] - 2026-11-02

### Fixed

- **A shared git-hook install stages every copy that starts with a shebang as `100755`.**
  `install.mjs copy --scope shared` staged the check lib and shebang assets at `100644` and wrote
  them `0644` on disk, which a consumer's hygiene check rejects. Copies with a shebang are now
  executable on disk and in the index, every other copy is `100644`, and a rerun repairs a copy
  whose exec bit is wrong
  ([#9426](https://github.com/melodic-software/claude-code-plugins/issues/9426)).

## [0.29.0] - 2026-11-02

### Changed

- Its `SessionStart` rows are gone (#6633): `prerequisites.json` declares `session_probe`, and harness-ops' one `SessionStart` runner starts this plugin's probe, so a missing tool or a drifted git-hook entry is still reported at session start while harness-ops is enabled. A missing `node` is reported by harness-ops' row. `hooks/hooks.json` is removed, since no hook remained.
- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.28.9] - 2026-11-01

### Changed

- The audit, check, check-prerequisites and delta skill bodies drop flavor and repeated clauses;
  every rule, default, example and gate is unchanged.

### Fixed

- The shared git hook library this plugin carries now fails a hook when git or awk fails while it lists the changed lines or filters findings to them. This plugin's hook does not use that scan, so its behavior is unchanged.

- The surface table and the MS-13 row now say an `omitClaudeMd` agent whose definition comes from
  managed settings loads no instruction file, as the MS-13 quote already does, and MS-13's recheck
  trigger covers what such an agent keeps. `migrate`'s verification probe gives its reason for
  `--model sonnet` and points at the model aliases section
  ([#6916](https://github.com/melodic-software/claude-code-plugins/issues/6916)).

## [0.28.8] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.28.7] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.28.6] - 2026-10-30

### Changed

- Shared `install.mjs` synced where this plugin carries it: the vendored git-hook installer gains
  a `config-hook` action for `commit-msg` entries, which this plugin has none of; its own entries
  install and verify as before
  ([#9775](https://github.com/melodic-software/claude-code-plugins/issues/9775)).

## [0.28.5] - 2026-10-29

### Fixed

- **`migrate`'s cutover check no longer pipes into an early-exit grep** ([#11034](https://github.com/melodic-software/claude-code-plugins/issues/11034)). `cutover-check.sh` matches the bundle window with a here-string and the evidence page's AGENTS.md lines through process substitution, and the adherence experiment's scorer does the same, so under `set -o pipefail` a match can no longer read as a miss when grep exits before the producer finishes writing.

## [0.28.4] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.28.3] - 2026-10-28

### Changed

- The `remotes:` entry `install.mjs plan --scope remote` writes into a consumer's `lefthook.yml` now sets `refetch_frequency: 1h` instead of `24h`, so a hook fix merged to `main` reaches each clone's commits and pushes within an hour. A consumer that already committed the entry keeps `24h` until it edits the line.

## [0.28.2] - 2026-10-28

### Changed

- **Subagent Write and Edit rule loads are now measured ([#6758](https://github.com/melodic-software/claude-code-plugins/issues/6758)).** On Claude Code 2.1.312 a Write or an Edit inside a general-purpose subagent loads a matching path-scoped rule and a nested `CLAUDE.md`, after the tool runs, and the `InstructionsLoaded` record carries the subagent's `agent_id`, `agent_type` and `effort`. `context/verified-mechanics.md` records the probe and replaces the "unmeasured" subagent cells and the inferred write-trigger timing with the measurement; the routing rubric, README and audit eval drop "not yet measured". The record's newest measurement is now 2.1.312, so the audit header reads `not stale` on that CLI.

## [0.28.1] - 2026-10-28

### Fixed

- `cutover-check.sh` condition 1 no longer reads a `sub-agents.md` link on a line that mentions a flag as the env-vars page tying `AGENTS.md` to a flag. The "moved bullet" check now matches `AGENTS.md` case-sensitively and as a whole name, so a delisted page grades `[MET]` instead of `[UNREACH]`.

## [0.28.0] - 2026-10-28

### Added

- **`audit`, `realign` and `migrate` run `scripts/quote-check.sh` first** ([#9698](https://github.com/melodic-software/claude-code-plugins/issues/9698)). Each skill grants the script by its exact path with no `*`, so the grant covers the bare command only. Each run lists every `drift` result at the top of its output, with the record's section and both wordings, and names the wording a dependent proposal rests on. Each proposal quotes the deciding sentence of every docs record it relies on, and one that relies on an `unverified` or drifted record is labeled "unverified as of `<date>`". `audit` writes those records into a new `Mechanics` field of each finding, described in `context/findings-artifact.md`. `realign` presents them at its per-item gate and applies no finding whose record drifted until a re-audit. The audit's read-only rule now names the docs cache the check refreshes.

### Changed

- **`migrate` no longer grants `WebFetch`.** Its docs reads go through `scripts/fetch-docs.sh`, which takes a permission prompt per call, so the standing grant contradicted the skill's own rule that fetchers stay out of `allowed-tools`.
- **The README revisit trigger for the `Write`-triggered rule names its records**: MS-5 for the path-scoped rule, MS-2 for a nested `CLAUDE.md`, and the write-trigger gap in `context/verified-mechanics.md`.

## [0.27.0] - 2026-10-28

### Added

- **`scripts/quote-check.sh` checks each mechanics quote against its docs section** ([#9697](https://github.com/melodic-software/claude-code-plugins/issues/9697)). It reads only `context/mechanics-sources.tsv` and takes no arguments. Each page is fetched once through `scripts/fetch-docs.sh --cache`, and the section the URL's anchor names is taken with `scripts/docs-cache.sh slice`. It prints one line per record: `verified <id>`; `drift <id> <url>`, followed by the stored quote and the section's closest sentence; or `unverified <id> as of <as_of>` when the page could not be read fresh. It exits 0 whatever the results are. `QUOTE_CHECK_FIXTURE_DIR` points it at local page snapshots, so `scripts/quote-check.test.sh` covers the verified, drift and unverified cases without touching the network.

## [0.26.8] - 2026-10-28

### Changed

- **The loading-mechanics record cites the docs by pointer record** ([#9696](https://github.com/melodic-software/claude-code-plugins/issues/9696)). Each docs-backed cell of the surface table in `context/verified-mechanics.md` now names a record id (`MS-<n>`) instead of a bare *(doc)* marker. The new `context/mechanics-sources.tsv` holds one row per record: the section URL with its anchor, the sentence quoted from that section, and the date it was read. A new "Pointer records" table says what each record decides and when to recheck it. Every measured result now carries the CLI version it ran on, including four that had none. `context/routing-rubric.md` names record ids where it prices a move instead of restating the docs.
- **Cells the docs re-read changed.** The memory page now says a nested `CLAUDE.md` loads on a Read, Write or Edit in its subtree. The skill listing is rebuilt and re-injected after compaction on 2.1.304 and later. A subagent that skips the CLAUDE.md hierarchy (Explore, Plan, `omitClaudeMd`) still loads a nested `CLAUDE.md` or a matching path-scoped rule when it works with files there. A bare nested `AGENTS.md` beside a `CLAUDE.md` never loads only under the default **Project instructions** setting. That a bare nested `AGENTS.md` reloads when its subtree is touched again is now marked inferred, since no docs sentence states it.

## [0.26.7] - 2026-10-28

### Fixed

- A git-hook entry installed before its manifest listed an asset now reads `stale` rather than `modified` in `verify` and `plan`, so `copy` refreshes it and adds the asset without `--force`. Deleting an asset the install's stamp covers still reads `modified`.

## [0.26.6] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.26.5] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.26.4] - 2026-10-26

### Added

- The git-hook installer's shared plan (`lib/git-hooks/install.mjs plan --scope shared`, plain hooks, `core.hooksPath` not yet `.githooks`) returns a `shared-entries` decision before `hooks-path`, listing what setting `core.hooksPath` would also run that this plugin did not install: `<event>.d/` markers other than its own, any `.githooks/*.pre-checks` hook, any other hook file there that is not the dispatcher, and every tracked file under `.githooks/local/` ([#7613](https://github.com/melodic-software/claude-code-plugins/issues/7613)). Setup shows the list and sets `core.hooksPath` only on the user's yes. With none present the plan is unchanged.

## [0.26.3] - 2026-10-25

### Changed

- **The migrate sources cite `/performance:verify` by slash invocation.** The user-root resolution note names the skill instead of a path to its `SKILL.md` in another plugin.

## [0.26.2] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.26.1] - 2026-10-25

### Fixed

- **Git hook entry:** `index-check.sh` starts under `sh` and starts no `bash` by name, which on Windows can be System32's WSL launcher. The vendored check lib reruns it under the first bash on `PATH` outside System32, and it starts `render-index.sh` through the lib's `checks_bash_run`, never a bash found by name; with no bash, bash is a missing tool under the check-placement contract (`checks.skipmissing`, else fail for an agent and a notice for a person). The vendored installer's plain dispatcher runs an entry that starts `#!/bin/sh` with `sh` (an older copy by its own first line until it is refreshed), its lefthook and husky run lines read `sh <path>`, and it replaces a dispatcher an earlier release wrote instead of refusing it as modified. Rerun `/instruction-placement:setup apply install-git-hooks` to pick it up ([#9774](https://github.com/melodic-software/claude-code-plugins/issues/9774)).

## [0.26.0] - 2026-10-25

### Changed

- `cutover-check.sh` condition 2 resolves a `claude-code-action` pin that is missing from the release map live, by reading `base-action/action.yml` at the pinned ref and taking its `CLAUDE_CODE_VERSION`. A failed fetch, or a file with no such assignment, stays `[UNREACH]`. The map in `sources.md` is now the offline cache. A new `--action-fetch` option overrides how the file is fetched.

## [0.25.3] - 2026-10-24

### Changed

- The vendored git-hook installer (`lib/git-hooks/install.mjs`) accepts an optional `remote` block in `git-hooks/entries.json` and a `plan --scope remote` that returns a lefthook `remotes:` entry for it; a plugin without the block behaves as before, and `copy --scope remote` is a usage error.

## [0.25.2] - 2026-10-20

### Added

- The bundled git-hook check library's `checks_file_text` takes `--tip` and, in pre-push mode, reads a path from the tip of the pushed range that changed it; the new `checks_regular_file` reports whether the path is a regular file in the same place.

### Fixed

- The shared git-hook check library reads the range diff with `--text`, so a tracked `-diff` attribute no longer hides a text file's added lines from a check, and drops a file whose content holds a NUL byte in its first 8000 bytes, so binary content never reaches a check as changed lines.

## [0.25.1] - 2026-10-20

### Fixed

- The `migrate` skill's AGENTS.md source record now points at the "Develop without a marketplace" section of the plugin-creation page with an anchor, an as-of date and a recheck trigger, in place of a quoted passage.

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.25.0] - 2026-10-18

### Added

- Git-hook drift notices honor a decline key at any git config scope: `decline --global` declines an entry in every clone, `checks.git-hooks.declined` set true declines every entry of every plugin, and an entry's own key set to `false` in a clone opts it back in.

- `/instruction-placement:check` fails a `.claude/rules/` file whose YAML frontmatter will not parse. Claude Code ignores such frontmatter and loads the rule as if it had no `paths`, so the rule silently applies to every session. `glob-tools.sh rules` prints a `FRONTMATTER` row per file (line and reason) and exits 1. It screens for a tab in indentation, a plain value starting with `*`, `@` or a backtick (the unquoted `paths: **/*.ts`), and a plain value holding a colon followed by a space or ending in a colon; it is not a full YAML parser.

### Changed

- The routing rubric names a path-scoped skill (a `SKILL.md` with `paths:`) as a destination for procedure content scoped to file types; constraints stay in rules. It records that the deny on routing file-creation rules to `paths:` stays until a canary measures whether a Write-triggered rule arrives before the file is written.

- Setup links the marketplace adoption guide for what each install scope means to the user.

### Fixed

- The setup git-hook decisions reference now covers the `unsafe-path` decision and the fuller `modified` case the installer reports, and is generated from one shared source so it no longer falls behind.

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [0.24.1] - 2026-10-16

### Fixed

- The pre-push range reader treats an all-zero object id of any width as zero, so in a SHA-256 repository a new branch is checked from its merge-base and a deletion is skipped instead of the hook checking nothing.

## [0.24.0] - 2026-10-16

### Added

- A git pre-commit entry, `index-check`, that fails a commit touching a `.claude/rules/` file or the index file when the generated rules index no longer matches, and prints the regenerate command. A repository with no index block is never failed. `/instruction-placement:setup apply install-git-hooks [scope=local|shared]` registers it with lefthook, husky or plain git hooks, and `check` reports its drift.
- The SessionStart probe reports a missing, stale or edited git-hook entry once per session.

### Changed

- **Breaking:** the per-edit `index-drift` PostToolUse hook and its `index_drift_hook_enabled` option are removed. The model is no longer told about index drift after each rules edit; the pre-commit entry and `/instruction-placement:check` in CI report it instead. Decline the entry per clone with `setup`.
- `render-index.sh` finds `discover.sh` beside itself when run from an installed git-hook copy.

## [0.23.1] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.23.0] - 2026-10-13

### Added

- **The `audit` and `realign` headers say when the loading-mechanics record is older than the installed CLI ([#6100](https://github.com/melodic-software/claude-code-plugins/issues/6100)).** `scripts/precompute.sh` compares `claude --version` with the newest version named in a `*(measured ...)*` marker of `context/verified-mechanics.md` and prints `Mechanics record: STALE` when the CLI is newer, `not stale` when it is the same or older, and `unchecked` when either version is unreadable. The `STALE` line says which measured cells are unverified on this CLI, so a proposal priced on mechanics measured on an older CLI arrives with that caveat in the skill's own context. Versions from changelog-only markers never count as measurements. The `delta` and `setup` headers share the audit mode, so the line appears there as well. On Claude Code 2.1.296 the shipped record (newest measurement 2.1.278) reads `STALE`, which is the trigger the record's re-verification section names.

- migrate: `cutover-check.sh` runs a nested write probe after its four graded conditions. One metered `claude -p` turn offered only the Write tool writes into `sub/` of a scratch tree with a root and a `sub/` `AGENTS.md` and no `CLAUDE.md`, and prints `[LOADS]`, `[NO-LOAD]` or `[UNREACH]` for the nested file. The probe is reported, not graded, so the exit status is unchanged; `--skip-canary` skips it too, and the new `--skip-write-probe` skips only the probe.
- migrate: `remove-shims.sh` adds the nested write-trigger loss to the price it prints when the repository has a nested `AGENTS.md`. After `cutover-check` runs, it repeats that loss with the probe's result unless the result is `[LOADS]`. For a repository with no nested `AGENTS.md` it passes `--skip-write-probe`, so through `remove-shims` the probe costs a metered turn only where its answer is priced; a direct `cutover-check` run spends it unless skipped. The nested count skips `node_modules`, and a failed count refuses.

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- The realign recipes point at the live memory page sections for the sessions that lack direct `AGENTS.md` support, how nested instruction files combine, and which rule frontmatter fields Claude Code reads, instead of restating them.

- **One version comparator.** `cutover-check.sh` and `remove-shims.sh` each carried their own copy of the dotted-version comparison; both now source `scripts/lib/version.sh`, which `precompute.sh` uses too. A copy missing the lib exits 2, and a version component that is not a number now fails the comparison instead of being evaluated as bash arithmetic. `remove-shims.sh` refuses when any installed copy's version is unreadable.

### Fixed

- **`scripts/fetch-docs.sh` runs its address check and interpreter probe with `python -I`**, so a module planted in the working directory (an `ipaddress.py`, say) is never imported by the `--public-only` check.

- `/instruction-placement:migrate` no longer names only the built-in AGENTS.md plugin's earlier settings ID. The skill body and `reference/sources.md` point at the memory page section that names the current and earlier IDs, and condition B of `reference/shim-droppable.md` reads the **Project instructions** option under both IDs, so a value set under the current ID is no longer missed. The stale quotes about that ID, the `managed-only` loading rule and the unavailable-session list are gone from the record.

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- migrate: `reference/shim-droppable.md` gains condition G, so a repository with nested `AGENTS.md` keeps its nested `@AGENTS.md` shims when the memory docs name a load trigger for a subdirectory's `CLAUDE.md` that they do not name for its `AGENTS.md`, or when the write probe did not print `[LOADS]`, unless the operator accepts the loss. Before, nothing in the droppability check covered a load only the shim carries, and `remove-shims` takes root and nested shims together.
- migrate: the `CLAUDE.local.md` blocker in condition A and the skill's gotcha now offer a gitignored `.claude/rules/<name>.local.md` as a replacement that does not suppress `AGENTS.md`, marking an `@` import inside a rule as undocumented and measured per release. `reference/sources.md` records the five load probes, re-run on Claude Code 2.1.296, under "The nested write trigger".

- The rules index, the glob gate and the wiring gate now skip any `tests/fixtures/` tree the way they already skipped `evals/fixtures/`, so a unit-test fixture's `AGENTS.md`, `CLAUDE.md` or rule file no longer shows up as one of this repository's on-demand conventions or makes `check` report drift.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.22.5] - 2026-10-11

### Changed

- **Shared `exec-bash.mjs` launcher synced; no change to this plugin's hooks.** The launcher gains `--run-if-any-set`, `--run-if-settings-mention`, `--skip-unless-marker` and `--marker-root`, which the autonomy and disk-hygiene Stop rows use to skip starting bash on a turn where their script would exit at once.

## [0.22.4] - 2026-10-11

### Fixed

- migrate: the headless canary checks in `cutover-check.sh` and `remove-shims.sh`, and the command in `reference/verification.md`, now run with `--model sonnet` instead of `haiku`.

## [0.22.3] - 2026-10-10

### Fixed

- **The generated rules index no longer says deferred surfaces load only on read.** The preamble `render-index.sh` writes into every consuming repo's always-loaded file said each surface "enters context automatically when Claude reads a file it covers", which has been false for path-scoped rules and nested `CLAUDE.md` since Claude Code 2.1.288. It now says a surface loads once a file it covers triggers it, and links the Claude Code memory docs sections for rules and nested `CLAUDE.md` and for `AGENTS.md` instead of listing the triggers, so the next release that adds a trigger does not make every consuming repo's index wrong again. Re-run `render-index.sh write` (or `/instruction-placement:realign`) to pick up the new wording.
- **The realign skill, the README and the adherence experiment state the same trigger correctly.** The realign skill's "the rule fires on read", the README's "a read happens to match it", and the adherence experiment's and results record's read-only trigger wording now point at `context/verified-mechanics.md` for the triggers by version. The recorded adherence results are unchanged, and creation-governing content is still denied the path-scoped destination. The migrate skill's verification guide no longer says a nested `AGENTS.md` attaches only on a Read, and it records that the changelog and the memory docs disagree on what attaches one.

## [0.22.2] - 2026-10-10

### Fixed

- The shared docs cache detects GNU `mv` from a here-string instead of `mv --version | grep -q GNU`. Under `pipefail` an early `grep -q` exit can break the pipe and fail the check, so a GNU `mv` was taken for a non-GNU one and directory renames took the check-and-undo fallback.

## [0.22.1] - 2026-10-08

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

- **The docs lookup procedure checks every part of the question against the sections it read
  before answering ([#6487](https://github.com/melodic-software/claude-code-plugins/issues/6487)).**
  Step 3 of `reference/docs-lookup-procedure.md`, synced from the shared copy, now has the reader
  slice the sections for any part of the question none of its slices covers, and the section of
  every item when the question asks the same thing for each of many events, options or keys.

- **`migrate`'s cutover check reads the env-vars page through the plugin's docs fetcher ([#6494](https://github.com/melodic-software/claude-code-plugins/issues/6494)).** `cutover-check.sh` runs `scripts/fetch-docs.sh --cache --max-age 0` instead of `curl`, so the page is slug-checked against the docs index, fresh, and never a partial body; an unread page names the manifest's reason. The test suite isolates the docs cache and covers a fetched page and an unread one.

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

### Security

- `scripts/fetch-docs.sh` runs curl with `-q`, so a `~/.curlrc` option such as `insecure` or
  `proxy` no longer reaches its requests, and takes `--public-only`, which refuses a host that
  resolves to a non-global address and pins the request to the checked one
  ([#6488](https://github.com/melodic-software/claude-code-plugins/issues/6488),
  [#6486](https://github.com/melodic-software/claude-code-plugins/issues/6486)).

## [0.22.0] - 2026-10-07

### Changed

- `/instruction-placement:migrate` reads the memory docs page's "Path-specific rules" section through the shared docs lookup ([#6484](https://github.com/melodic-software/claude-code-plugins/issues/6484)): `fetch-docs.sh --cache` fetches and caches it, `docs-cache.sh slice` returns the section, and the page's age is reported. The plugin declares `python3` as an optional prerequisite for pages served only as HTML.

## [0.21.12] - 2026-10-04

### Changed

- **Shared `hook-utils.sh` synced; no change to this plugin's hooks.** Two comments no longer cite the retired statusline tee.

## [0.21.11] - 2026-10-04

### Changed

- **Index-drift notice goes to the model (#6225).** The agent that edited the rule is the one that can regenerate the index, so the notice is now context for the model with the full `render-index.sh write` command, naming the edited file and its repository with `--file` and `--root` so it does not render against the session's working directory, in place of a user message naming a bare script.

## [0.21.10] - 2026-10-04

### Changed

- The SessionStart node-notice rows now match `startup|resume|clear|fork`, so a compaction no longer starts them; the session and its notice latches survive a compaction, so a re-fire printed nothing (#6251).
- The shared `exec-bash.mjs` launcher copy gains the `--skip-if-all-false` and `--skip-unless-stdin-contains` flags; no row in this plugin uses them (#6252, #6253).

## [0.21.9] - 2026-10-04

### Changed

- **Shared `hook-utils.sh` synced ([#5924](https://github.com/melodic-software/claude-code-plugins/issues/5924)); no change to this plugin's hooks.**

## [0.21.8] - 2026-10-04

### Changed

- **Shared hook notice text ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)).** Skip notices from the shared hook helpers are never renewed: each tells the model once per agent and the user once per session, and says the notice will not repeat. A missing-tool notice no longer carries the hook's PATH; that goes to the debug log. The SessionStart notice for a missing node goes to the user only, in one shorter line.

## [0.21.7] - 2026-10-04

### Changed

- **Upstream plugin doc links repointed to the split `plugins/` pages ([#5962](https://github.com/melodic-software/claude-code-plugins/issues/5962)).** The README options block now links `plugins/cli-reference#plugin-install` for the `--config` flag, since the old `plugins-reference` page no longer carries that section, and `plugins/manifest-reference#user-configuration` for the `userConfig` schema.

## [0.21.6] - 2026-10-04

### Fixed

- **Four stale loading-mechanics claims are corrected against the current Claude Code docs ([#6101](https://github.com/melodic-software/claude-code-plugins/issues/6101)).**
  `context/verified-mechanics.md` now records that a path-scoped rule fires on Read, Write or Edit from Claude Code 2.1.288 (Read only before), and that a nested `CLAUDE.md` gains the same Write and Edit trigger on the 2.1.288 release note alone; that an invoked skill body is re-injected after compaction within the documented caps while the skill listing is not; that unscoped rules reach a non-fork subagent; and that root `CLAUDE.md`, its imports and the generated index do not reach Explore, Plan or an `omitClaudeMd` agent, while a fork inherits the parent conversation. The stale skill-body note is gone, and the surface-table pointer record now cites the context-window, skills, sub-agents and changelog pages.
  The creation-governing deny in `context/routing-rubric.md`, the README and audit eval 6 keeps its verdict. Its stated reason is now the version floor plus the unmeasured timing of a Write-triggered rule, and the README revisit trigger for dropping it names that measurement. No script, gate or rendered index text changed, so consumers need not re-render their index.

## [0.21.5] - 2026-10-04

### Fixed

- **`migrate` no longer treats a shim that only loads like `@AGENTS.md` as the finished target ([#5788](https://github.com/melodic-software/claude-code-plugins/issues/5788)).**
  Beside a non-empty `AGENTS.md`, `plan-migration.sh` reported `@./AGENTS.md`, CRLF lines, or blank lines and whitespace around the import as `shim`. Apply does nothing for `shim`, so these files were never rewritten to the documented `@AGENTS.md`, and `remove-shims.sh` deleted them as finished.
  The plan now reports them as `shim-noncanonical`, a new row in the Apply table that rewrites `CLAUDE.md` to exactly `@AGENTS.md`, and `remove-shims.sh` refuses them as not the target shape. A byte-exact `@AGENTS.md`, with or without its trailing newline, is still `shim`. This is the non-empty-`AGENTS.md` case of the 0.21.4 fix.

## [0.21.4] - 2026-10-04

### Fixed

- **`migrate`'s plan no longer reports a shim over an empty `AGENTS.md` as `content-in-claude` ([#5788](https://github.com/melodic-software/claude-code-plugins/issues/5788)).**
  A `CLAUDE.md` that is exactly `@AGENTS.md` beside a zero-byte or missing `AGENTS.md` took the content branch before the shim test ran, so Apply's table sent the operator into the full split sequence for a file that holds nothing.
  `plan-migration.sh` now runs the shim test first and reports that case as `shim-empty-target`, a new row in the Apply table: nothing to move, ask whether the empty `AGENTS.md` is deliberate. `remove-shims.sh` still refuses it as an empty target. Only the exact target shape qualifies, one `@AGENTS.md` line with or without its trailing newline: a commented import, `@./AGENTS.md`, a repeated import or CRLF lines over an empty `AGENTS.md` stay `content-in-claude`, so Apply still rewrites them to the exact import.

## [0.21.3] - 2026-10-03

### Fixed

- **The `SessionStart` node-notice row no longer runs `powershell` on Linux.** It stopped at `${BASH_VERSION:+exit}`, which only bash sets; Claude Code runs hooks with `/bin/sh`, which is dash on Debian and Ubuntu (WSL included), so every session printed `powershell: not found`. The row now stops at `${PPID:+exit}`, which every POSIX shell sets.

## [0.21.2] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.21.1] - 2026-10-03

### Changed

- **Shared `hook-utils.sh` synced ([#5838](https://github.com/melodic-software/claude-code-plugins/issues/5838)); no change to this plugin's hooks.**
  It is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copy.

## [0.21.0] - 2026-10-03

### Added

- A `SessionStart` hook row reports a missing `node` once per session, on both hook channels, and works on Windows without Git Bash. The notice names `/instruction-placement:check-prerequisites` and is silenced by the plugin's kill switch. The row is shared across plugins, so a session with several of them sees one notice.
- `lib/prerequisites.mjs`, `lib/prerequisites.sh` and `lib/prerequisites.ps1`, the generated copies of the shared prerequisites checker and its `node-notice` stubs.
- `/instruction-placement:check-prerequisites`, a read-only report of whether node and jq resolve, through the shared Node checker. `/instruction-placement:check` keeps its rule-glob gate.
- `prerequisites.json` declaring node and jq.

### Changed

- The shared hook helper has `hook::require <id>` in place of `hook::require_jq`. Its skip notice is built from the plugin's declared `prerequisites.json` entry and names `/<plugin>:check`, not `/harness-ops:prerequisites`.

## [0.20.1] - 2026-10-02

### Changed

- **Shared `exec-bash.mjs` synced ([#5837](https://github.com/melodic-software/claude-code-plugins/issues/5837)); no change to this plugin's hooks.**
  It is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copy.

## [0.20.0] - 2026-10-02

### Added

- `prerequisites.json`, declaring the external tools this plugin runs and what stops working
  without each, and the generated `lib/prerequisites.mjs` checker with its `.sh` and `.ps1`
  stubs that read it ([#5841](https://github.com/melodic-software/claude-code-plugins/issues/5841)).

## [0.19.4] - 2026-10-03

### Changed

- The shared hook library's missing-prerequisite notice says to run `/harness-ops:prerequisites` if the `harness-ops` plugin is enabled, where it said installed: an installed but disabled plugin exposes no skills, and `harness-ops` now installs disabled ([#5934](https://github.com/melodic-software/claude-code-plugins/issues/5934)).

## [0.19.3] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.

## [0.19.2] - 2026-10-02

### Changed

- The shared hook helper's posture comment no longer names a fixed member count.

## [0.19.1] - 2026-10-02

### Fixed

- `render-index.sh` no longer indexes rules or nested instruction files inside an `evals/fixtures/` tree. Those trees imitate a consuming repository as test input, and their rows were reaching this repository's always-loaded `AGENTS.md` index.
- `glob-tools.sh rules` (the `/instruction-placement:check` glob gate) no longer checks rules inside an `evals/fixtures/` tree, so a fixture rule whose globs name the fixture's files no longer fails the gate as a zero match. The exclusion lives in the shared discovery layer (`lib/discover.sh`), so the index, the glob gate, `detect.sh` and the wiring gate apply one filter.

## [0.19.0] - 2026-10-02

### Changed

- Option titles follow the plugin-option-naming convention
  (`docs/conventions/plugin-option-naming/`): `Index-drift hook`, `Over-broad glob ceiling
  (percent)` and `Index rows before grouping`, in sentence case, and each description states its
  default.
- `breadth_max` declares `min` 0 and `max` 100, since it is a percent of tracked files. A value
  above 100, which could never report a glob over-broad, is now rejected when set.

## [0.18.4] - 2026-10-02

### Fixed

- `migrate`'s shim rule checks every directory between the repository root and a nested
  `AGENTS.md` for a `CLAUDE.md`, `.claude/CLAUDE.md` or `CLAUDE.local.md`, with the same walk as
  `ip_entry_points_on_path`, instead of only the directory holding the file. A blocker anywhere on
  the path, or an unreadable directory, keeps every shim (#5800).
- The shim rule's `InstructionsLoaded` condition also scans the `hooks:` frontmatter of skill,
  command and agent files in the repository, the config root, the plugins root, the managed
  settings directory and each `--add-dir` directory the operator names, following symlinked
  roots and links inside them. A hit, a root that cannot be resolved or read, a symlink loop, an
  unnamed `--add-dir` set, or a source not on disk keeps the shim until the operator answers for
  it (#5794).

## [0.18.3] - 2026-10-02

### Changed

- **`remove-shims.sh` prints the shim-cost record by its new labels.** The price of removal is the
  decision paragraph directly above the record's `Pointer` line plus the pointer itself, stopping
  before the as-of line, in place of the old claim-to-basis span. A new test fixture pins that
  output.
- **The `migrate` sources and verification references, the `check` and `setup` skills, the README
  and `verified-mechanics.md` hold decisions plus pointers.** Each record states our decision in our
  words and points at the exact documentation section, an as-of date and a recheck trigger, with
  no upstream text. `cutover-check.sh` names the same pointer-record shape in its comments and
  usage.
- `migrate`'s prose-shim gotcha states the plan's action in our words and points at the memory
  page's workaround section.

## [0.18.2] - 2026-10-02

### Changed

- **`remove-shims.sh` names the shim-doctrine floor by the current plugin id, `harness-memory`,
  only.**

## [0.18.1] - 2026-10-02

### Fixed

- The `realign` shim recipe and `render-index.sh` no longer list hooks settings among the reasons
  `AGENTS.md` is unread, and date the provider and telemetry gap to versions before 2.1.281.
- `migrate`'s record of the built-in `agents-md` plugin notes the legacy `projectInstructions`
  key, which still sets the mode while `instructionFiles` is at its default.

## [0.18.0] - 2026-10-02

### Added

- **`/instruction-placement:migrate` decides shim removal against the built-in `AGENTS.md`
  loader.** A new step before `remove-shims`, detailed in `reference/shim-droppable.md`,
  recommends dropping the `@AGENTS.md` shim only when six conditions hold: no `CLAUDE.md`,
  `.claude/CLAUDE.md` or `CLAUDE.local.md` takes precedence at or above the working directory or in
  a nested `AGENTS.md` directory; this machine's **Project instructions** mode reads `AGENTS.md`
  without a `CLAUDE.md`; the built-in `agents-md` plugin is present and not disabled, read at run
  time from `/harness-ops:inventory` and settings; the operator confirms no other user, organization,
  session type or surface (Agent SDK, cloud, `claude-code-action`) needs the shim; no `AGENTS.md`
  imports a file outside the working directory; and no hook depends on `InstructionsLoaded` for
  the load. Unknown counts as failed and keeps the shim. Nested shims stay under every mode where
  the memory page does not say when a subdirectory's `AGENTS.md` loads. Nothing is removed
  automatically; the dated quotes are in `reference/sources.md`. Precedence is checked by walking
  every ancestor directory to the filesystem root, and the `InstructionsLoaded` check covers user,
  managed, `--settings` and installed-plugin hooks, not only the repository's, plus plugins loaded
  with `--plugin-dir`, `--plugin-url`, `CLAUDE_CODE_PLUGIN_DIRS` or from `~/.claude/skills/`. The
  external-import check walks the whole `@` import graph to the four-hop limit with the plugin's
  own `discover.sh` model, and a closing operator question catches any loading path not listed.
  User settings and plugins are read under `${CLAUDE_CONFIG_DIR:-$HOME/.claude}` and
  `CLAUDE_CODE_PLUGIN_CACHE_DIR` rather than a fixed `~/.claude`, and the operator is asked whether
  contributors set either, a question that also covers condition A's user `CLAUDE.md`. Under
  `disableAllHooks` or `allowManagedHooksOnly`, the loader counts as present only on v2.1.287 or
  later, where built-in mods are verified to keep running.

### Fixed

- **An unimported nested `AGENTS.md` is no longer said to load under
  `claude-md-and-agents-md`.** The memory page does not say when a subdirectory's `AGENTS.md`
  loads under that value, so `UNWIRED` stays a finding there; the migrate skill body and the
  `render-index.sh` comment now say so.

## [0.17.1] - 2026-10-02

### Fixed

- The `migrate` `argument-hint` uses Claude Code's official bracket notation: it keeps alternatives
  inside brackets with an unspaced `|`.
- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action and keeps alternatives inside brackets with an unspaced `|`.

## [0.17.0] - 2026-10-01

### Added

- **`/instruction-placement:audit` reports a content-home advisory.** For each tracked `CLAUDE.md`
  that migrate's plan covers (never `.claude/CLAUDE.md`, which the plan skips) whose content is
  anything other than `@AGENTS.md`, it points to
  `/instruction-placement:migrate plan`, keeps the `CLAUDE.md` as the `@AGENTS.md` shim, leaves
  shim removal to migrate's `cutover-check`, and routes Claude-specific text to `.claude/rules/`
  with a `paths:` glob. The advisory has no `finding_id` or status and lands in a new advisory
  section of the findings artifact, which `realign` does not act on. `## Next` names the migrate
  skill beside `realign`.

## [0.16.12] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.16.11] - 2026-10-01

### Added

- **`/instruction-placement:migrate` names the built-in `cc-plugin-agents-md` plugin it works
  beside.** A `## Boundary` section separates the plugin, which loads `AGENTS.md` as project
  instructions, from this skill, which moves content into `AGENTS.md` and decides about the shim.
  The dated record is in `reference/sources.md`.

## [0.16.10] - 2026-10-01

### Changed

- Removed `reference/topic-docs.md` and its binding to the repository's topic-docs convention, which no longer exists. Plans, specs and findings live in the pull request body, the linked issue and the memory slice.

## [0.16.9] - 2026-10-01

### Changed

- Shared `hooks/hook-utils.sh` resynced from the repository library (comment wording only, no behavior change).

## [0.16.8] - 2026-10-01

### Changed

- **Shared library sync: `hook-utils.sh` `jq` notices name `/claude-ops:prerequisites` when the claude-ops plugin is installed.** No behavior or exit-code change.

## [0.16.7] - 2026-09-30

### Fixed

- **`migrate` and `realign` spokes no longer name `glob-tools.sh`, `render-index.sh` and `verify-load.sh` through the literal plugin-root token.** The token is not substituted in a `context/` or `reference/` file, so a command copied from one resolved to nothing. The paths now read `<plugin-root>/scripts/...`, and both skills gain a `## Spoke paths` section saying `<plugin-root>` is the plugin's root directory.

## [0.16.6] - 2026-09-30

### Changed

- `cutover-check.sh` removes its action-map temp file when the release-map parse fails; the suites remove their temporary directories.

## [0.16.5] - 2026-09-30

### Changed

- **Shared library sync: `hook-utils.sh` now adds cygpath spellings of the temp root on Windows shells.** No behavior change off Windows.

## [0.16.4] - 2026-09-30

### Fixed

- **Test suites put every fixture under one trapped temp root.** The `discover`, `render-index`, `detect`, and `glob-tools` tests remove their fixtures on exit, including after an assertion abort.

## [0.16.3] - 2026-09-30

### Changed

- **Shared library sync: `hook-utils.sh` now carries `hook::file_is_gitignored` and `hook::gitignored_out_of_scope`.** No behavior change.

## [0.16.2] - 2026-09-30

### Changed

- **`migrate` sources record the observed Cursor, Grok Build and Muse Code loader behavior.** The parked-install record is replaced by the results of running the loader recipe against each tool, with the bullets that stay open and their reasons. `verification.md` carries the recipe and expected results, and the record cites the upstream pages that exist
  ([#4283](https://github.com/melodic-software/claude-code-plugins/issues/4283)).

## [0.16.1] - 2026-09-30

### Fixed

- `migrate`, `check`, `setup`, the README, `verified-mechanics.md` and `render-index.sh` now agree that `/memory` lists a directly read `AGENTS.md` from v2.1.280 and that no `InstructionsLoaded` hook fires. The shim-deletion eval case states the same.
- The `index-drift` test runs the hook body on a rules-tree Write payload instead of exiting at the hot-path guard ([#3713](https://github.com/melodic-software/claude-code-plugins/issues/3713)).

### Added

- The README lists Node.js on `PATH` as a requirement, and `setup check` probes `node`, since every hook row launches through `node hooks/exec-bash.mjs`. `audit`, `check` and `delta` name `/instruction-placement:realign` in a `## Next` section.

### Changed

- `migrate/reference/sources.md` keeps one Current fleet grade record. The install-dependent loader test record for [#4283](https://github.com/melodic-software/claude-code-plugins/issues/4283) states the pending owner decision instead of an encoded choice.
- The CI-canary record for [#4282](https://github.com/melodic-software/claude-code-plugins/issues/4282) names knowledge-corpus run `36666844023` (2026-09-30, `claude-code-action` v1.0.235, CLI 2.1.283), where a lone `AGENTS.md` loaded in both sessions. The owner chose that re-run on #4282, so cutover condition 2 is no longer marked provisional. `cutover-check.test.sh` expects the new run id.

## [0.16.0] - 2026-09-29

### Added

- **`detect.sh identity` derives a finding's anchor and `finding_id`.** `audit` and `delta` call it instead of computing `anchor/v1` and `finding_id` by hand, so both skills produce the same identity for the same finding
  ([#5166](https://github.com/melodic-software/claude-code-plugins/issues/5166)).
  It rejects a `--file` that is not a canonical relative path and fails when neither `sha256sum` nor `shasum` exists, so no alias or unhashed value produces an id.

## [0.15.22] - 2026-09-29

### Fixed

- **Shared launcher sync: `exec-bash.mjs` finds bash on `PATH`, runs through a symlinked path, and names the hook that did not run.** A launch failure prints one stderr line naming the script.

## [0.15.21] - 2026-09-28

### Changed

- **Argument hints** on `audit`, `check`, `delta`, `migrate`, `realign` stay inside the 100-character house style
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)).
  Examples, defaults, and flag catalogs that exceeded the budget now live in the skill body.

## [0.15.20] - 2026-09-28

### Changed

- **Missing external tools surface to the session, with a model-invocable check (#4240).** A `prerequisite` notice latches once per session and keeps its install route on renewal. Format hooks probe at session start. `/claude-ops:prerequisites` reads each plugin's `prerequisites.json` and does not install.

## [0.15.19] - 2026-09-28

### Fixed

- hook-utils.sh: `hook::repo_relative_path_to` trims a trailing separator and, on Windows, compares the prefix case-insensitively, then falls back to the caller's own spelling when `cygpath` sends the two sides to different trees. Telemetry `data.file` stays `src/run.sh` instead of the basename ([#4527](https://github.com/melodic-software/claude-code-plugins/issues/4527)).

## [0.15.18] - 2026-09-28

### Changed

- **Standing cutover-check refresh (#5163).** `cutover-check.sh` re-graded the nine
  repositories this host can read, at 12:31 UTC, from origin/main
  `5e6eade117ec3e6737840434602dbfb930f5ab3e` plus the eight other commits already
  listed under "Accessible fleet graded 2026-09-28". `medley`, `songwriting`,
  `claude-code-proxy`, `knowledge-corpus`, and `provisioning` still answer
  repository-not-found. Condition 1 is `[MET]` (CLI 2.1.282, code default true at
  offset 225456771). Condition 2 is `[MET]` (ci-workflows pins
  `756cc22e19660d20e8cc9496b4f242475a7f7790`, CLI 2.1.283; CI canary run
  `35475056935` unchanged). Condition 3 is `[UNREACH]`: `claude auth status`
  reports `loggedIn: false`, and both canary legs exit 1 with `Not logged in ·
  Please run /login`. Condition 4 is `[MET]` (68 acknowledged rows). Verdict NOT
  MET. Shim removal stays blocked. `last_checked` on `agents-md-cutover-check`
  stays 2026-09-20. Do not close #5163.

## [0.15.17] - 2026-09-28

### Changed

- The shared exec-form launcher copy exits 0 before spawning bash when `--require-true` or `--run-if-unset-or-true` says the hook has nothing to do ([#3686](https://github.com/melodic-software/claude-code-plugins/issues/3686)). This plugin's hook rows are unchanged.

## [0.15.16] - 2026-09-28

### Changed

- Hook rows that were a `bash` command line now launch as exec form: `"command": "node"` and `hooks/exec-bash.mjs`, then the same script and arguments ([#3686](https://github.com/melodic-software/claude-code-plugins/issues/3686)). `node` is the gate-legal Windows executable. The launcher finds Git Bash and never `System32\\bash.exe`. A row that needs a shell stays shell form.

## [0.15.15] - 2026-09-28

### Changed

- **Fleet cutover-check on the repositories this host can read (#4281).** `cutover-check.sh`
  named this marketplace plus standards, ci-runner, ci-workflows, claude-code-account-rotation,
  cursor-plugins, agent-plugins, codex-plugins, and `.github`. `medley`, `songwriting`,
  `claude-code-proxy`, `knowledge-corpus`, and `provisioning` were not readable here, so the
  historical ten on #4281 are not fully graded. Condition 1 is `[MET]` (CLI 2.1.282, code
  default true). Condition 2 was `[UNREACH]` until the release map gained `claude-code-action`
  `v1.0.235` (`756cc22e19660d20e8cc9496b4f242475a7f7790`, CLI 2.1.283), the pin in ci-workflows
  `claude-review.yml` and `claude-security-review.yml`. With that row, condition 2 is `[MET]`
  for the named trees. The CI canary run stays `35475056935` (`v1.0.231` / CLI 2.1.278); #4282
  still declines a replacement host, so the newer pin does not replace that run. Condition 3
  is `[UNREACH]`: `claude auth status` reports `loggedIn: false`, and both canary legs exit 1
  with `Not logged in · Please run /login`. Condition 4 is `[MET]` (68 acknowledged rows). Shim
  removal stays blocked. `last_checked` on `agents-md-cutover-check` stays 2026-09-20.

## [0.15.12] - 2026-09-28

### Changed

- **Cutover sources rechecked on Claude Code 2.1.282 (#4281).** The bundle's code default for
  `tengu_agents_md_mod` is true (`var W=!0` at offset 225456771). The env-vars feature-flag list
  no longer mentions `AGENTS.md`. The memory page still floors direct reading at v2.1.277, says
  Bedrock and telemetry-disabled sessions failed only before v2.1.281, and says `/memory` lists a
  directly read `AGENTS.md` from v2.1.280. `InstructionsLoaded` still does not fire for that
  direct read. Recorded in `skills/migrate/reference/sources.md` and in "Why the shim stays".
- **This-repo cutover-check, canary attempted.** `cutover-check.sh --repo` this checkout, without
  `--skip-canary`. Conditions 1 and 2 are `[MET]` for this repo. Condition 3 is `[UNREACH]`:
  `claude auth status` is logged out, and both canary legs exited 1 (`Not logged in`). Condition
  4 is `[MET]` after acknowledging `user-scope.sh`'s user-scope `CLAUDE.md` inventory line. The
  other nine repos were not in this checkout. The recurring issue stays open. `last_checked` on
  `agents-md-cutover-check` stays 2026-09-20.

## [0.15.11] - 2026-09-28

### Changed

- **Skill descriptions trimmed to 500 characters or fewer (#4661).** Five of the five listed
  skills ran over 500. Each now leads with its use case, keeps its quoted trigger phrases, and
  names its nearest sibling. What the bodies already carry is cut: destination enumerations,
  silent-failure ladders, and shim-removal mechanics. `setup` is
  `disable-model-invocation: true`, is never listed, and is unchanged. `check-listing-budget.sh
  plugins/instruction-placement/skills` goes from 4,732 to 2,308 characters. No skill is renamed
  or merged.

## [0.15.10] - 2026-09-28

### Changed

- **Cursor, Grok Build, and Muse Code loader tests parked (#4283).** Empirical
  AGENTS.md loader claims for those three tools stay at docs or source grade.
  This checkout does not install them. Recheck when a maintainer host runs the
  loader recipe. Recorded in `skills/migrate/reference/sources.md`.

## [0.15.9] - 2026-09-28

### Changed

- **CI-canary host parked (#4282).** `melodic-software/claude-lane-sandbox` stays
  archived; this marketplace does not grow a `claude-code-action` canary
  workflow. Cutover condition 2 continues to rest on the knowledge-corpus run
  already recorded in `reference/sources.md`. A maintainer who wants the two-pin
  three-case matrix runs it on a host they choose and replaces that run id.

## [0.15.8] - 2026-09-28

### Fixed

- **`index-drift` no longer exits 1 with empty stderr** ([#3713](https://github.com/melodic-software/claude-code-plugins/issues/3713)). An advisory PostToolUse hook that dies of a hard error used to leave Claude Code a `hook_non_blocking_error` with no hook text. An EXIT trap now writes one stderr line (`instruction-placement index-drift: did not run (status N); fail-open`) and exits 0. Chosen status is 0 only; the kill switch still returns before the trap is installed. The injected-abort case feeds stdin from a file so a closed pipe cannot turn `pipefail` into SIGPIPE 141 (#4458).

## [0.15.7] - 2026-09-28

### Changed

- hook-utils.sh: `hook::shell_c_operand` reads a `wsl` / `wsl.exe` command word as a child shell. It hands back the command line wsl runs inside the Linux distribution (`hook::wsl_operand`), read the way wsl's own `WslClient.cpp` reads it: for the default shell, the remaining words rebuilt with the MSVCRT quoting Git Bash uses for a Windows command line; after `-e`, `--exec` or `--shell-type none`, re-quoted argv. A leading distro GUID and `~` are stripped, and wsl's `-d`, `-u`, `--cd`, `--distribution-id`, `--shell-type` and `--parent-console` operands are stepped over. A hook that re-parses a `sh -c` operand now reads past a `wsl` prefix too ([#4242](https://github.com/melodic-software/claude-code-plugins/issues/4242)).

## [0.15.6] - 2026-09-27

### Changed

- hook-utils.sh: `hook::bash_parse_segments` splits a command in time linear in its length. It took one `${cmd:i:1}` per character, and bash measures the whole string on each of those, so a parse was quadratic: 1.27 s for a 10,000-character heredoc under en_US.UTF-8 against 84 ms now. The command is split in 4096- and 64-byte blocks under the C locale, and the caller's `LC_ALL` is put back afterwards. Every segment it reports is byte-identical to before under en_US.UTF-8, C.UTF-8 and C. The parse is also reachable as `hook::bash_parse_segments_uncached`, for a dispatcher that shares one parse across the hooks of an event ([#4528](https://github.com/melodic-software/claude-code-plugins/issues/4528)).

## [0.15.5] - 2026-09-25

### Changed

- hook-utils.sh: `hook::_fast_fields` also answers a `.key` or `.key.sub` filter followed by `// false | tostring` without jq: an absent or null value gives `false`, a boolean gives `true` or `false`, a string itself. Same values as jq's; a number, array or object still goes to jq.
- hook-utils.sh: the builtin JSON parse (`hook::_fast_file_path_to`, `hook::_fast_fields`, `hook::json_compact_to`) runs in the C locale and puts the caller's `LC_ALL` back afterwards. Under a UTF-8 locale bash split and scanned the payload one multibyte character at a time, and the cost grew faster than the payload; under C it is a byte walk. Every answer is still proven equal to jq's or handed to jq. A raw C1 character (U+0080 to U+009F) in a string is now proven by the builtin parse instead of sent to jq.
- hook-utils.sh: `hook::buffer_stdin_to` validates an object payload that the builtin JSON skeleton accepts without spawning `jq -e .`; any other payload still goes to jq.
- hook-utils.sh: `hook::begin` reads the file path from the payload it already buffered, through the new `hook::read_file_path_to`, instead of piping it through a capture subshell to `hook::read_file_path`, and takes the raw path with the new `hook::raw_file_path_to`. `hook::read_file_path` and `hook::raw_file_path` keep their print forms.
- hook-utils.sh: `hook::repo_relative_path_to` looks for `cygpath` only on a Windows bash (`OSTYPE` msys, cygwin or win32). Elsewhere the lookup always missed and probed every `PATH` directory, which on WSL includes the `/mnt/c` entries. Windows behavior is unchanged.
- hook-utils.sh: `hook::read_file_path_uncached_to` and `hook::repo_root_uncached_to` name the bodies behind `hook::read_file_path_to` and `hook::repo_root_to`, for a dispatcher that caches in front of them.
- index-drift.sh: `file_dir` is initialized before `hook::dirname_to` writes it, so ShellCheck sees the assignment (SC2154). No behavior change.
- hook-utils.sh: on Linux, `hook::physical_path_to` and `hook::_physical_prime` read a physical path with `cd -P` in one subshell (the new `hook::_physical_builtin_to`) instead of starting `realpath`, when every path is absolute and is an existing directory or an existing file that is not a symlink. Any other path, and every path on Git Bash and macOS, still goes to realpath. The answer is realpath's.
- hook-utils.sh: the builtin JSON skeleton finds a raw control byte and an invalid escape with one regex search each instead of glob scans and escape deletions, and the key walks in `hook::_fast_file_path_to` and `hook::_fast_fields` take a key's text from its split part when no escape was rewritten in it, instead of slicing the whole payload for every short string. Same verdicts and values; a large payload parses in about half the time.
- hook-utils.sh: the builtin JSON skeleton checks the grammar with a few whole-string rewrites instead of one regex match per token, and looks for an invalid escape and a raw control byte with one search over the whole payload instead of one per string. Same verdicts; a small hook payload parses in about a fifth of the time. A payload whose structure outside strings runs past 8192 characters now goes to jq instead of through the builtin walk.

## [0.15.4] - 2026-09-25

### Changed

- Prompt audit for Claude Fable 5.1 and Opus 5.5: removed dated prompt patterns (history narration, migration-relative phrasing, stale references, stacked emphasis) from model-read reference text. Behavior and contracts are unchanged.
- Comment-only pass with /code-tidying:dissolve-comments: restating comments, history narration and ticket back-references removed from scripts and tests, over-budget rationale shortened. Every edit is certified comment-only by a token-level proof, so behavior is unchanged; the removed text is recorded in the commit bodies.

## [0.15.3] - 2026-09-24

### Changed

- Hook registrations run `hooks/index-drift.sh` through `bash` with `"shell": "bash"`, the #4421
  shape, so each fire no longer execs `/usr/bin/env` (the `#!/usr/bin/env bash` shebang) before
  bash. Hook behavior is unchanged (#4442).

## [0.15.2] - 2026-09-23

### Fixed

- hook-utils.sh: `hook::under_temp_root` normalizes its target the way it already normalized its candidates, on Windows Git Bash hosts only. A target spelled `/c/...` was compared against candidates spelled `C:/...` and never matched, so a caller passing the Git Bash drive spelling never saw a path as under the host temp tree. POSIX hosts are unchanged: a `\` there is a filename byte, not a separator, and is not folded. No behavior change in this plugin's hooks: they reach this function through `hook::read_file_path`, whose target is already normalized; the shared library is re-synced.

## [0.15.1] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.15.0]

### Added

- `migrate` gained `reference/sources.md`: one four-part dated record (claim, basis, as-of date, recheck trigger) per upstream fact the AGENTS.md cutover turns on. The GrowthBook flag `tengu_agents_md_mod` and how its code default is resolved from the shipped bundle without hardcoding the minifier-assigned identifier; the `env-vars` section "Features that need feature-flag fetching" and its AGENTS.md bullet, quoted; the CLI floor of 2.1.277; the `claude-code-action` release to installed CLI map, re-derived per tag from `base-action/action.yml` rather than copied (`v1.0.213` installs 2.1.258, `v1.0.222` 2.1.269, `v1.0.228` 2.1.275, `v1.0.231` 2.1.278, so only the last clears the floor); the CI canary result on a fresh-install runner, including that `claude-code-action` rejects the `push` event and has to be dispatched by REST; and what shim removal costs, which is that a directly read `AGENTS.md` is not listed in `/memory` or `/context` and fires no `InstructionsLoaded` hook. The canary recipe is pointed at, not restated.
- A record in that file for what the observability loss means for measurement: `verify-load.sh` detects a load through the `InstructionsLoaded` hook, so it measures a shimmed surface and reports `VERDICT FAIL` for an `AGENTS.md` Claude reads directly, even when a headless canary from the same directory shows the file loaded. Measured on 2.1.278.

- `migrate` gained two arguments and the two scripts behind them. `scripts/cutover-check.sh` is read-only: it grades the four cutover conditions, prints `[MET]`, `[UNMET]` or `[UNREACH]` per condition with the evidence the verdict rests on, and exits non-zero unless every one is `[MET]`. Condition 1 resolves the flag's code default out of the installed bundle at run time (`grep -abo` for every occurrence, a byte window flattened with `tr`, the minifier-assigned identifier captured from `isOnByDefault:()=>X` and resolved from `var X=!0|!1`, so neither the identifier nor the offsets are ever hardcoded) and fetches the `env-vars` feature-flag list; either the default being true or the AGENTS.md bullet being gone satisfies it, and a bundle with no readable window or a page with no such heading is `[UNREACH]`. Condition 2 maps every `claude-code-action` pin from `plan-migration.sh`'s `ACTION` rows to the CLI it installs and compares it against the floor, and reads the CI canary from its record. Condition 3 is a token canary from a cwd under home and a cwd on a second drive or path, in scratch directories the script creates and removes, run with **no tools available** (`--tools ""`): with a `Read` tool and an `AGENTS.md` in the working directory, a reply quoting that file is equally consistent with the model having read it for itself, so the tool-less session is what makes the quotation evidence of a load. Proven before adoption on 2.1.278 (a lone `AGENTS.md` returned its token line with no tools; a directory without one answered `NONE`). A scratch root inside a git repository is refused, and every scratch directory is removed by the `EXIT`/`INT`/`TERM` trap. Condition 4 matches every `PATHDET` row against the repository's reviewed `.claude/cutover-pathdet-ack.txt`. A `--repo` the plan cannot read exits 2 rather than grading anything, and a plan carrying no `ACTION` or no `PATHDET` row at all, or one carrying that kind's new `ERROR` row, is `[UNREACH]` for the condition that reads it: a scan that failed and a scan that found nothing are the same empty output, and both conditions would otherwise pass on that silence. A pin whose ref the script cannot parse is `[UNREACH]` too, rather than prefix-matching the release map's first row and borrowing its CLI version. Condition 1's env-vars probe uses `curl --fail`, checks its exit status, requires a marker from later in the page before an absent bullet means anything, and reports `[UNREACH]` when the bullet left the list while the page still ties `AGENTS.md` to a flag elsewhere: a moved bullet and a deleted one look identical from inside one section. Condition 4's unmet line carries its denominator. The floor, the release map and the canary run are parsed from `reference/sources.md` rather than copied into the script, and an unparsable record exits 2 rather than skipping the check.
- `scripts/remove-shims.sh`, the skill's only deleting surface, behind six fail-closed gates: it prints what removal costs, refuses without `--confirm`, refuses unless the installed `claude-memory` and `instruction-placement` are at or above the corrected-doctrine releases (0.12.9 and 0.15.0, the release where the last of the old doctrine left this plugin's own `apply-recipes.md` and `routing-rubric.md`), read as the **lowest** version installed in any scope, because a stale project-scope copy beside a newer user-scope one is the copy that answers in the repository being de-shimmed, refuses unless `cutover-check` reports every graded condition `[MET]` in the same run, refuses unless every instruction directory is already at the target shape (a zero-byte `AGENTS.md` cannot be canaried, so it is never de-shimmed), and resolves a canary line and a trigger file for every directory before it removes anything. Root and nested shims come out together, because a lone nested `AGENTS.md` never attaches while a root `CLAUDE.md` exists. The post-removal canary runs against a distinctive line of each directory's own `AGENTS.md` with no tools available, so no token is written into a real repository, and any miss, any unmeasurable result, any failure part way through the removal and any signal restores every shim the run removed: the restore hangs off one `EXIT` trap rather than a list of signals that has to stay complete, because a named `INT`/`TERM` pair left `HUP` and `PIPE` out and `remove-shims | head` was enough to leave a repository de-shimmed and unverified. The restore writes the one import line back and verifies it byte for byte rather than taking git's index copy, which a staged edit would have replaced; a restore that did not land says so by name and the run still exits non-zero.
- `PATHDET` stops being a list of existence-test spellings. A list missed `-e`, `test -e`, `Test-Path`, `os.stat`, `File.exist?`, `fs.accessSync`, `Path(...).exists()` and a variable holding the name, and every miss reported a clean tree and cleared the condition. Any existence-ish mention in a code file is now a row, comments and longer filenames aside, so prose in an eval file lands there too: over-reporting costs one line in the acknowledgement list, under-reporting clears a cutover that breaks a repository. Measured on this repository: 8 rows before, 54 after, against 519 for a bare "any mention of the name", which is the point at which a list stops being read and starts being rubber-stamped.
- `remove-shims`' canary line must appear in no other `AGENTS.md` that loads beside it, by **containment** rather than equality. The index is built from the filesystem (every `AGENTS.md` under the repository, tracked or not, symlinked or not, plus every ancestor up to and including the drive or filesystem root), because Claude Code loads by filesystem and a gitignored intermediate file is in no plan row while still answering a nested directory's probe. The walk prunes `.git` and `node_modules` and prints what it pruned; it refuses on a non-zero `find` status and on any de-shimmed directory whose own `AGENTS.md` did not reach the index, because a walk that saw nothing scores every line unique. The canary passes on a substring match, so an ancestor line that merely contains the nested one (the same sentence plus a clause) answers the probe just as well as an identical one, and the nested surface passed while loading nothing of its own: a fail-open in the only deleting script. A file with no such line is refused before anything is removed. A session started in a nested directory loads that directory's file AND every ancestor's (measured on 2.1.278 with no tools available, which also settles how the nested leg triggers its load: running from the directory is the trigger, so no Read is needed), so a line the nested file shares with the root file is answered by the root file and the nested surface would pass its canary while loading nothing of its own.
- A source line carrying a literal tab is compared as a space on both sides, because the tab-separated acknowledgement file cannot otherwise express such a row, and a row nobody can write down fails closed forever.
- `cutover-check.sh` keys its per-repository plan files by position rather than by a punctuation-normalized path: `/repos/foo-bar` and `/repos/foo_bar` normalized the same, so the second plan overwrote the first and one repository was graded twice while the other was not graded at all. A repeated `--repo` is now a usage error rather than a doubled count.
- `plan-migration.sh` scans `.claude/` for path detection like any other tree, minus each repository's own `.claude/cutover-pathdet-ack.txt`, whose every line quotes a detector by design; a hook or helper script there locates a path exactly as one anywhere else does. `ACTION` also scans `.github/actions/` and matches the `claude-code-action/base-action@...` subpath form, so a composite action that pins the CLI is no longer reported as no pin at all. Both scans distinguish "found nothing" (`NONE`) from "did not complete" (a new `ERROR` row carrying the exit status).
- Condition 4's acknowledgement mechanism, and this repository's own file. A grep cannot tell "reads `CLAUDE.md` as an instruction file" from "locates a path by its existence", and that distinction is the condition, so the judgment lives in a reviewed per-repository `.claude/cutover-pathdet-ack.txt` of tab-separated path, trimmed source line and one-line reason. Matching is on path plus exact source text, never line number, so a row that moves still matches and a row whose code changed falls out and has to be re-reviewed. An unacknowledged row is `[UNMET]` and is named, acknowledged rows are printed with their reasons as evidence, and no path convention exempts anything: excluding test trees is the obvious shortcut and would hide the one real blocker in this fleet, a repository-root finder under `tests/`.

### Changed

- `migrate`'s description drops the closing "Not for removing shims" sentence, which stopped being true, and names the two new arguments in the room that bought. The trigger 'make AGENTS.md the source of truth' goes with it, for the remaining characters: 'migrate to AGENTS.md' and 'move CLAUDE.md content to AGENTS.md' carry that intent, and 'can we drop the CLAUDE.md shims yet' is the one the skill could not be reached by before.
- The old shim doctrine survived in two places and is corrected: `realign`'s apply recipe B said "Claude-specific additions go in the `CLAUDE.md` below the import line", and `context/routing-rubric.md` said the same in passing. Under the target shape a `CLAUDE.md` beside an `AGENTS.md` is exactly the one import line, and genuinely Claude-specific text goes to a `.claude/rules/` file scoped to the subtree.
- `plan-migration.sh --help` documents the `RULES` row and its columns, which it has emitted since 0.14.0 without listing them, and the header comment gains the same row.

## [0.14.0]

### Added

- New skill `/instruction-placement:migrate`: moves a repository's instruction content to `AGENTS.md` as the one content home and keeps a one-line `@AGENTS.md` `CLAUDE.md` shim while a shim is still what makes it load. `scripts/plan-migration.sh` is the read-only plan (`--dry-run` is the only mode): one state per directory (`content-in-claude`, `shim`, `agents-only`, `both-with-content`, `zero-byte`), Codex's 32,768-byte project-doc budget summed along each root-to-directory path, case-variant filenames, bare `~/CLAUDE.md` suppressors, code that finds a path by the existence of `CLAUDE.md`, markdown links resolving into `CLAUDE.md`, the detected docs home, and every `claude-code-action` pin. Removing shims is a separate cutover and has no code path here.

### Changed

- `render-index.sh reachable` and `wiring` decide on what a repository can show rather than on the claim that Claude Code never reads `AGENTS.md`. A `CLAUDE.md`, `.claude/CLAUDE.md` or `CLAUDE.local.md` on the file's own path is what makes an unimported `AGENTS.md` inert, so `UNREACHABLE` and `UNWIRED` now fire only where one of those is read instead of the file. A file nothing blocks gets the new `NATIVE` verdict, which is not a pass either: availability, and a `CLAUDE.md` above the repository root, are outside what a static check can see. Exit codes are unchanged for the blocked case.
- `lib/discover.sh`'s `ip_index_target_loaded` gained the `NATIVE` verdict on the same rule, and only for the `AGENTS.md` names Claude Code reads on its own.
- `ip_discover_nested_instructions` skips another tool's `AGENTS.md` under `.codex`, `.cursor` and `.github`. It was listed in the rendered index as a Claude on-demand surface and reported `UNWIRED` by the wiring gate, so `check` failed on any repository carrying a `.cursor/AGENTS.md`. The skip is keyed on the FILE, not the directory: a `CLAUDE.md` in one of those directories is Claude's (`.github/CLAUDE.md` is how a repository states conventions for its workflow files) and is still discovered. Two variables now carry the rule, `IP_EXCLUDED_TREES` (unconditional: `.claude`, `node_modules`, `vendor`, `.git`) and `IP_FOREIGN_AGENT_TREES`, and the index, the wiring gate and `plan-migration.sh` all read them.
- `ip_index_target_loaded` and the wiring gate share one entry-point walk, `ip_entry_points_on_path`. The reachability verdict previously checked only the root triple while its NATIVE branch matched nested targets, so a `svc/CLAUDE.md` beside a `svc/AGENTS.md` produced `NATIVE` from `reachable` and `UNWIRED` from `wiring` for the same tree.
- That walk counts `.claude/CLAUDE.md` at every level, not only at the repository root, as both a blocker and an entry point. The memory page counts "a CLAUDE.md, .claude/CLAUDE.md, or CLAUDE.local.md in your working directory or any directory above it" (fetched 2026-09-19), so a subdirectory's own `.claude/CLAUDE.md` displaces the `AGENTS.md` beside it and an import from it wires that file.
- `plan-migration.sh` resolves `--root` to the repository toplevel before planning: pointed at a subdirectory it described that subtree as if it were the whole repository. It also reports a new state, `shim-with-comment`, for a `CLAUDE.md` that is the import plus an HTML comment and nothing else (single-line or spanning lines). That file loads like a shim but is not the target shape, and both `dotfiles` and `medley` are in it today; it used to read as `both-with-content`.
- `CODEX_PROJECT_DOC_BUDGET` carries its four-part dated record, sourced to `openai/codex` `codex-rs/config/defaults.toml` (`project_doc_max_bytes = 32768`) and `codex-rs/core/src/agents_md.rs`, which seeds one shared remaining-bytes counter and so makes the budget cumulative rather than per file. The published config reference documents the key but no default.
- `setup`'s `check` verdict table gained a `NATIVE` row, reported as unblocked and never as loaded, naming `verify-load.sh` as the only proof of an actual load. `setup` and `realign` each gained an eval case covering that branch, and `setup` gained the `## Next` section that routes a repository to `audit`, `migrate` or `check` by outcome.
- `render-index.sh write` writes no block when there is nothing to index, and removes one that is already there, reporting `NO-INDEX-NEEDED`. It used to append an always-loaded block whose entire content was "No path-scoped rules or nested instruction files are present in this repository": 202 bytes of every-session text that says nothing, which is the cost the index exists to avoid and which the script's own pure-shim rule already refuses one row of. `check` agrees with the writer: no block and nothing to index is `IN-SYNC`, and a block left behind after the last rule went away is `DRIFTED`. `index-drift` already treated a repository with no block as one that never opted in, and is unchanged. Observed on the first real migration run (`songwriting`).
- `migrate`'s body: `--root` is shown on the plan command, since a shell's working directory does not survive between tool calls; the `shim-with-comment` state and its treatment are documented; `CASE` is a step-0 fix, `CITE` is retargeted in the same change, and `PATHDET`, `ACTION` and `SUPPRESS` are stated as reported-not-acted-on with where each goes; moved text moves verbatim, with write-side doctrine governing new text only; the canary's clean-tree check is stated for after the token is removed rather than before, since the tree is dirty by construction during the run; "nothing to split" is named as a valid outcome; a dispatched run's brief is the acceptance, with the plan still returned to the dispatcher; and Apply ends by running the repository's own markdown lint, which a regenerated block or a moved heading can trip.
- `CITE` matches a path-plus-heading citation (`` `CLAUDE.md` "Verify your changes" ``, backticked or bare, quoted or section-signed) as well as a markdown link, over `*.md` and `*.mdc`. `medley` uses that form exclusively and enforces it on pre-commit; `CITE` reported `NONE` against thirteen live citations, and a migration trusting that ships thirteen dead cites.
- `.lefthook/`, `.husky/` and `.githooks/` join `.claude/` and `.github/` in the never-rolled-up set. `medley` rolled `.lefthook/` up to 15 rows and buried two hooks that key on `CLAUDE.md`.
- `ACTION` matches a `uses:` line, not a comment naming the action.
- A `CLAUDE.md` carrying more than one `@AGENTS.md` import is no longer reported as `shim`: the target shape is exactly one line, so a repeated import is content to resolve.
- New `RULES` row: how many `.claude/rules/**/*.md` exist, how many lack `paths:`, and the total bytes of the unscoped ones, so "is this text already homed, and what is always-loaded today" is answerable without reading a hundred files by hand.
- `plan-migration.sh --help` lists the `DOCSHOME` row kind it already emitted, documents every row's columns (`DIR` and `BUDGET` were guesswork before), and describes `--dry-run` as accepted and ignored, which it always was.
- `MENTION` includes `.claude/`, which is where a Claude-configured repository most often enumerates its own instruction files (settings, bootstrap hooks, rules). Only `.claude/CLAUDE.md` is excluded, as an instruction file rather than a reference to one.
- `MENTION` rolls a directory holding more than ten rows up to one `<dir>/ <count> rows` line, with `--expand-mentions` to print them all. A corpus repository produced 108 rows of captured third-party prose, and a report nobody reads is the same as no report. Ten is a judgment call, stated as one in the code. `.claude/` and `.github/` are never rolled up at any count: they are precisely where an instruction-surface leak lives, so summarizing them would hide the rows the kind exists to show.
- `SUPPRESS` prints its path through `cygpath -m` where that exists, so a Windows operator gets a path their own tools resolve instead of `/c/Users/...`. Hosts without cygpath pass the path through unchanged.
- `render-index.sh wiring` prints `NONE` when a repository has no nested instruction files, for the same reason the plan rows do. The line is emitted by the subcommand, not by `nested_agents_wiring`, so the write-time warning that consumes those rows and filters on `UNWIRED` never sees it. `check/SKILL.md` says so too.
- `render-index.sh --help` states the split between `render`, which always prints a well-formed block because it answers "what would the index hold", and `write`, which decides whether one is worth writing.
- The generated rules index is opt-in in `migrate`, not a default Apply step. It is a Claude-only block inside the tool-agnostic `AGENTS.md`: in `medley` the render was 6,860 bytes, +52% on the always-loaded file, pushing the worst Codex path to 28,870 of 32,768. Apply now runs `render` first, reports the byte cost and the resulting worst-path `BUDGET`, and writes only on acceptance. A repository that declines it is not broken: `check` reports `NO-BLOCK` and `index-drift` stays quiet, because one that never adopted an index is not drifting from one.
- `migrate`'s body: every bundled-script invocation is written in the form its `allowed-tools` grant matches (direct path, unquoted, no `bash` wrapper), per the pairing contract in `plugins/docs-hygiene/scripts/allowed-tools-pairing.test.sh`; a step to find repository gates that classify changed paths by directory prefix, which read `<dir>/CLAUDE.md` as code and tripped a pre-push gate in `medley`, with the fix belonging to the gate and its tests rather than a bypass; and the two forward references to `cutover-check` marked as shipping separately.
- `reference/verification.md`: grep the chosen token rather than the word `CANARY`, since a repository can legitimately contain it; the nested canary's trigger must be a non-instruction file, because reading the `AGENTS.md` under test puts the token in the transcript by hand; and a stated fallback when the migration created no new `paths:` rules file (canary an existing one and report that none was created).
- `migrate`'s body: a table of the shortest Apply path per `DIR` state, because no step created a shim and `agents-only` (three of the repositories migrated so far) is a one-step job where four steps are no-ops; who triages rows under a dispatched run; the before-and-after `reachable` capture as the root-level parallel of `wiring`. The worked verification detail moved to `reference/verification.md` to keep the hub navigable: `verify-load.sh` per surface, where the canary token goes (its own paragraph under the first heading, never under a pointer), that `git grep -c CANARY` prints nothing and **exits 1** on success, the Codex rollout check as a dated record (`~/.codex/sessions/YYYY/MM/DD/rollout-*.jsonl`, a `custom_tool_call` record, observed on codex-cli 0.155.1), and a caveat that the progressive-disclosure detector assigns a root `AGENTS.md` the wrong tier and counts only markdown-link pointers, so its findings are hand-checked (#4292).
- `plan-migration.sh` gained a `MENTION` row: every other tracked occurrence of the literal `CLAUDE.md` outside the instruction files themselves, outside changelogs, and outside what `CITE` and `PATHDET` already report. A YAML list entry and a comment are neither a markdown link nor a filesystem-existence call, so both older rows missed them; `claude-code-proxy` carried the case, a `DOCUMENTATION_ROOTS` list in a CI workflow whose gate the new top-level `AGENTS.md` failed.
- Every row kind that can be empty prints a tab-separated `<KIND>` / `NONE` row rather than nothing. "Checked, and there is none" and "this kind never ran" were the same output, so a clean repository was indistinguishable from a broken script.
- `render-index.sh` resolves a relative `--file` against `--root` when `--root` was given. `check --file AGENTS.md --root <repo>` from outside the repository died with "--file is not a readable file", which is what an agent whose working directory does not survive between tool calls writes. Without `--root` the caller's directory is still the anchor, so nothing is re-anchored that was not asked for.
- `migrate`'s body: the "never write into `.cursor`/`.codex`/`.github`" rule is restated by purpose (never create or move instruction files there; a CI or tooling file that merely enumerates instruction-file paths is in scope for the move and is edited minimally as its own item); worked `verify-load.sh` invocations for the root, nested and rules-file cases, each with `--root`; a presence-gated Codex canary with the rollout check that no shell command searched for the token; a provisioning caveat on the lint step; a destination row for tool-agnostic text about one file or area; and "no Claude-specific text" named as a result rather than a skipped step.
- The plugin description, `README.md`, `setup`, `check` and `realign` bodies, `context/routing-rubric.md`, `context/verified-mechanics.md` and `realign/context/apply-recipes.md` restate the shim as conditional, each with the four-part dated record. `realign` and `migrate` are named as the two mutating surfaces, replacing "the only mutating surface".

## [0.13.11]

### Changed

- hook-utils.sh: `hook::jq_fields` answers a well-formed payload's plain-string fields with the library's builtin JSON parser and spawns jq only for a shape it cannot prove (a NUL escape, a duplicate key, a non-string value), so a hook that reads `.tool_input.command` and `.tool_name` from an ordinary payload spawns nothing; `hook::jq_fields_uncached` names the same body for a dispatcher that caches in front of it; `hook::emit_document` is the one function every stdout document goes through; `hook::extract_bash_subject_to` is the in-shell form of the telemetry subject. Every hook's decision is unchanged: the builtin answer is proven equal to jq's, or jq runs.
- hook-utils.sh: the builtin field parser is gated on Bash 4.0, the floor its associative-array index needs. A 3.2 shell (what macOS ships, and the floor these hooks document support for) goes straight to jq instead of failing `local -A` on every `hook::jq_fields` call.
- hook-utils.sh: the builtin field parser skips a string body without decoding it only past six times the longest REQUESTED key name, the width of `\uXXXX` per identifier character, rather than past a fixed 60 bytes. A requested key longer than 60 characters is no longer proven absent while it is present, and a key of 11 or more characters spelled entirely with `\u` escapes is still recognized.

## [0.13.10]

### Changed

- Merge the exclusion and tier case arms, share the skip-row writer and the language-hint scan in detect, fold the brace-split and escape arms in glob-tools and share the first-heading read in render-index (behavior unchanged).

## [0.13.9]

### Changed

- Merge the trials and filler parse arms, accumulate adherence results per arm and route index-drift through the shared hook path helpers and fixture setup (behavior unchanged).

## [0.13.8]

### Changed

- Refreshes this plugin's vendored copy of the shared shell library from the marketplace's canonical lib/ source after a behavior-preserving simplification: hook-utils.sh folds two identical path-probe guards into one and shares the orphaned-redirect handling across the bash segment parser; index-regen.sh folds two identical frontmatter skip guards; resolve-convention-pattern.sh drops a redundant quote-match clause. Parser output, hook JSON, and every resolver result are byte-identical before and after.

## [0.13.7]

### Fixed

- **The remaining surfaces that priced demotion as unreachability now price it as non-inheritance and silence.** `skills/audit/SKILL.md` (its `description` and its Demote lane), `skills/realign/SKILL.md`'s index-regeneration gotcha, `skills/delta/SKILL.md`'s `index-drift` row, `context/routing-rubric.md`'s pricing instruction, and the `Cost:` line of the worked example in `context/findings-artifact.md` all said a deferred surface is invisible to, unreachable from, or absent from subagents. A first-party probe on Claude Code **2.1.268**, recorded with its four-part verification record in `context/verified-mechanics.md`, shows a non-fork subagent does receive a path-scoped rule or a nested `CLAUDE.md`/`AGENTS.md` pair when it reads a path that surface covers, with the glob matched against the requested path so even a read that finds no file fires it. Each surface now states the two claims that do hold: nothing is inherited, and no deferred surface announces that it exists, so an un-indexed rule goes unnamed until a read happens to match its glob. No rubric rung, hard-deny class, artifact field, or gate moved; only the stated cost.

- **`README.md` cites the measurement that stands rather than the one it supersedes.** The "why this is not just move things into `.claude/rules/`" section asserted "everything that defers is invisible inside subagents" on the **2.1.238** run. That run dispatched its subagent after the parent had loaded every surface and never had the subagent read a covered path, so it measured non-inheritance and was over-read as non-triggering. The paragraph now reports the **2.1.268** result, including the requested-path match, and re-states the index's value as inheritance plus naming rather than as the only route in. The full evidence pointer to `context/verified-mechanics.md` above it is unchanged, and that record carries the dated four-part verification.

- **The pricing line, the index's stated value, and the revisit trigger move with it.** `skills/audit/SKILL.md` step 6 and `skills/realign/SKILL.md`'s present-before-asking rule told the operator to price "subagent invisibility"; `skills/check/SKILL.md`'s missing-index paragraph and `hooks/index-drift.sh`'s `WHY IT EXISTS AT ALL` comment called the index what makes a rule reachable; `evals/adherence-results.md` listed reachability as one of the three demonstrable justifications. Each now states naming rather than reachability, which is what the index actually supplies. `README.md`'s revisit-trigger table asked what to do if Claude Code ever makes deferred surfaces visible to subagents, a trigger that has now fired and been acted on; the row is re-aimed at the residual, Claude Code announcing a deferred surface so an agent learns it exists without reading a covered path. The hook's emitted message, its test, and every exit code are untouched.

- **Three eval expected outputs stop grading the superseded rationale.** `skills/audit/evals/evals.json` case 2 and `skills/realign/evals/evals.json` case 3 justified holding back a safety rail with "deferred surfaces are invisible inside subagents"; `skills/check/evals/evals.json` case 2 explained the index as what makes deferred surfaces "reachable". All three now carry the corrected reason. The graded behavior is identical in every case: the safety rail is still held back with no destination, and a missing index is still a recommendation rather than a gate failure.

## [0.13.6]

### Fixed

- **The drift hook and the check skill no longer price a stale index as unreachability.** `hooks/index-drift.sh` told the operator that "an un-indexed rule is unreachable from subagents", and `skills/check/SKILL.md`'s What-it-checks table gave the same consequence for a failed sync check. A first-party probe on Claude Code **2.1.268** shows the injection does fire inside a subagent that reads a covered path, so the index was never what made a rule reachable. Both surfaces now state the consequence that actually holds: an un-indexed rule goes unnamed, and nothing tells any agent that it exists until a read happens to match its glob. The check's verdict, exit codes, and mechanisms are unchanged; only the stated failure meaning moves. `hooks/index-drift.test.sh` still asserts that the notice says why drift matters, now against the wording the notice actually carries.

- **A renderer assertion description no longer names a gap the rendered block stops describing.** `scripts/render-index.test.sh` labeled its `subagents` substring check "the block explains the subagent gap" while the block it guards now explains that the trigger fires in subagents as well as in the main session. The assertion itself is untouched, so the coverage is identical; the description now says what it is checking.

## [0.13.5]

### Fixed

- **The generated rules index no longer tells every session that on-demand loading skips subagents.** The always-loaded preamble `render-index.sh` renders stated that the read trigger "does **not** fire inside subagents". A first-party probe on Claude Code **2.1.268** shows it does: a general-purpose subagent that reads a path a surface covers receives that surface, for a path-scoped `.claude/rules/` file and for a nested `CLAUDE.md`/`AGENTS.md` shim pair alike, and the glob is matched against the **requested** path, so a read of a covered path that does not exist injects the rule onto the failed tool result. The preamble now states that, keeps the compaction half unchanged, and keeps the standing advice to read a covered surface directly when its content is not already in context. Consuming repositories pick the correction up by re-rendering their index.

- **`context/verified-mechanics.md` records what the 2.1.238 run actually measured.** Finding 4 observed that a subagent inherits none of its parent's deferred loads and was read as "deferred surfaces do not load inside subagents at all"; the run never had the subagent read a covered path, so it measured non-inheritance and not non-triggering. The finding is corrected in place, the surface table's subagent column is re-stated per row, and a new `Subagent visibility, re-measured on 2.1.268` section carries the repro, the two boundaries the measurement does not cross (it covers `Read` and says nothing about `Write`; the unscoped-rule row stays unmeasured at 2.1.268 for want of an unscoped rule to probe), and the four-part verification record the upstream-drift convention requires.

- **The subagent gap is re-stated rather than dropped.** Demotion still costs something real: a subagent starts without every surface the parent had loaded and re-acquires one only by reading a covered path, and no deferred surface announces that it exists to any context that has not touched one. The always-loaded index is still the mitigation, now for discoverability rather than for reachability. The manifest description and the generator's `WHY` comment carry the same correction.

## [0.13.4]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.13.3]

### Changed

- **`audit`: description prose no longer addresses the reader.** Anthropic's skill-authoring guidance keeps first and second person out of a description because it is injected into the system prompt; the rewritten clauses name the user, the session, or the repository instead. Quoted trigger phrases are unchanged.

## [0.13.2]

### Changed

- **Options reference drops its em dashes.** The generated How-to-set-these block is rewritten by `scripts/sync-plugin-options-docs.py`, which is the fix site: its output is regenerated, never hand-edited. The block no longer needs the ignore marker that exempted it from the repository's em-dash gate, so that marker is gone as well.

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's em-dash gate reads.

## [0.13.1]

### Changed

- **Vendored `hook-utils.sh` refresh.** The shared library gained one exit arm
  (`hook::finish`) and one ceiling-bounded parent walk (`hook::walk_up_to`),
  and retired seven value-printing helpers whose whole body called their
  caller-writes-to-a-variable twin, so each call site stops paying a subshell
  fork for a value the shell already has. This plugin's own hooks are
  unchanged; the version moves so consumers receive the library.

## [0.13.0]

### Added

- **render-index:** a `wiring` subcommand reports, for every nested `AGENTS.md` the index lists, whether an instruction entry point reaches it (the `CLAUDE.md` or `CLAUDE.local.md` beside it, one in any ancestor directory, or the root `.claude/CLAUDE.md`, by symlink or by import within the loader's four hops), and exits 1 on any `UNWIRED` row. The shared import chase now stops examining imports at the fourth hop instead of accepting a fifth-hop match. Claude Code reads `CLAUDE.md`, not `AGENTS.md`, so an indexed nested file with no such sibling was in sync, reachable, and never loaded, and `check` could not tell because it compares text. `write` now warns on stderr for each unwired file it indexes; the row stays, since the shim is the fix.
- **check:** the gate's table and running steps carry the wiring row beside sync and reachability.

## [0.12.2]

### Changed

- realign: a dated record for the AGENTS.md nearest-wins and CLAUDE.md ancestor-chain claims (prompt-audit follow-up F6)
- **verify-load:** an expected surface is matched on a separator-normalized path, so a rule Claude Code reports with backslashes is no longer called MISSING after the probe watched it load (prompt-audit follow-up F10)
- **verify-load:** each InstructionsLoaded hook invocation writes its own record file instead of appending to one shared log that concurrent hook processes clobber (prompt-audit follow-up F10)
- **verify-load:** the probe prompt names the Read call as the measurement itself, so the session makes the call instead of answering from context (prompt-audit follow-up F10)

## [0.12.1]

### Changed

- **Vendored `hook-utils.sh` tells a hook payload cut short at EOF from
  stdin that is not JSON.** `hook::buffer_stdin` returns a new rc 3 when
  what arrived is a well-formed JSON prefix and the pipe then closed (jq's
  own "Unfinished" parse verdict on an end-of-file read), and rc 2 as before
  for text that never parsed and for a pipe that stayed open past the idle
  bound with an incomplete document (the "timed out before a complete JSON
  payload" line is unchanged; a stall stays fail-closed). New
  `hook::stdin_cut_short_notice` emits the exit-0 notice for callers that
  block on rc 2. The successful stdin path still probes with a direct
  `printf | jq` (no stderr-capturing subshell); the diagnostic jq runs only
  after that probe has failed. None of this plugin's hooks branches on which
  non-zero status the read returned, so their behavior is unchanged; the
  copy is bumped because `scripts/sync-hook-utils.sh` keeps every carrying
  plugin byte-identical.

## [0.12.0]

### Added

- **`reference/artifact-protocol.md`**: the marketplace's shared lifecycle artifact protocol,
  byte-identical to the canonical copy. This plugin is now a protocol participant, and
  `scripts/validate-plugin-contracts.mjs` checks its copy alongside the other five.
- **`reference/topic-docs.md`: the binding that resolves both memory-tier homes.** Constant slug
  `instruction-placement`, branch-keyed below it, with the rung order, the child-slice
  non-predicate, the detached-`HEAD` consequence, and the self-ignore guard all cited from the
  contract rather than restated. The slice root carries an `INDEX.md` because it holds two artifact
  families, written at the same first memory-tier write as the guard.
- **The spine baseline, in the protocol's `baselines/` slot.** `delta` captures
  `<branch-slug>/baselines/spine-baseline.md` at the end of a cycle that completed its comparison:
  this run's detector spine and nothing else. Its frontmatter, its one body table, and the four
  rules binding a capture are owned by `context/findings-artifact.md` under "The baseline-capture
  obligation"; a baseline whose `branch:` does not match is refused rather than compared.
- **`reference/consumer-config.md` and the tracked suppression surface
  `.claude/instruction-placement.md`.** A declined finding is recorded against the marketplace's
  finding-suppression contract, layered across the three config-cascade layers with per-key merge
  on `finding_id` and the policy-floor precedence inversion, and registered in the cascade's
  implementers table. `suppressions` is the surface's only key; the plugin's `userConfig` dials stay
  personal and are never keys here. One declared deviation, recorded in that document: a scoped run
  adds a fifth reporting-only disposition, `not evaluated this run`, for entries outside its scope.
- **`instruction-placement:realign` writes the decline.** Two writes: `declined` into the
  branch-scoped findings artifact, and an entry on the tracked surface. That entry is offered in
  full, written only on an explicit yes, team layer only, with a required operator-authored reason
  and the run stating that the file must be committed to reach another checkout.
- **Finding ids and their constituents**, in `context/findings-artifact.md`: what `check`, `claim`,
  and `sites` hold for a placement finding, and this plugin's `anchor/v1`, the `sha256` of the
  `US`-joined enclosing heading path, truncated to 8 hex. Deliberately not a digest of the section's
  bytes, so a copy-edit cannot resurrect an accepted decline; the collision that trade accepts is
  recorded beside it.
- **The Finding record carries its `Suppression key` and its ordered heading path**, written by
  `audit`, which holds the detector stream. `realign` has no detector and carries those values
  verbatim rather than re-deriving an anchor from its own heading parse. A second parse that
  disagreed would mint a well-formed entry nothing ever matches, losing the decline with no error.

### Changed

- **Persistence moves from the `${CLAUDE_PLUGIN_DATA}` state key to two homes chosen by what the
  state is** (#3811). Evidence and the diff spine are memory tier and branch-keyed
  (`<memory_dir>/instruction-placement/<branch-slug>/`), because both are recomputed by the next run
  and are worthless outside the checkout that produced them. The operator's judgment is tracked,
  because git is the only mechanism that reaches another checkout: the topic-docs contract states a
  memory document is visible only in the checkout that wrote it, marks a sibling worktree
  `invisible`, and refuses to carry this file class with `.worktreeinclude` ("never baselines or raw
  scratch"). This is the same split the sibling `overengineering` plugin makes.
- **The state key is removed rather than re-scoped.** Its second segment was a
  `<worktree-discriminator>`, a hash of the checkout root, present by design so two worktrees "must
  not share a report". Correct for a per-checkout report, and exactly wrong for a decline.
- **`audit` and `delta` read the suppression surface and never write it**, reporting every entry
  that did and did not suppress with its contributing layer, and excluding the surface and its
  layers from the candidate set after the detector has run. What `delta` detects, its noise budget,
  and its report shape are unchanged.
- **`delta` merges its discoveries into the findings artifact before it captures the spine.** A
  `new` finding and a re-derived `changed` line range are its only durable output for `realign`,
  which reads the artifact and never the spine; capturing first leaves a baseline that has moved on
  from a finding no record carries, so the discovery is lost with no error. It writes records, and
  the only status it ever writes is the `accepted` to `pending` reset below. All four
  baseline/artifact combinations are enumerated, including the bootstrap where an artifact exists
  and no baseline does, the shape a first run in a fresh worktree takes.
- **A `RULE` row in the spine carries its glob-validation verdict.** `broken-glob` is a transition,
  not a state, and a rule whose file and glob text are both unchanged is exactly the case where
  nothing else in the row moves when the code the glob described is renamed elsewhere. Without the
  stored verdict a re-run either re-announces every already-broken glob every cycle or reports none
  of them. It now fires on `valid` to invalid, counts invalid to invalid as still-broken in the
  suppressed total, and stays silent on a glob that started resolving again.
- **`realign` reads the suppression surface before it presents anything.** This checkout's artifact
  is whatever the last local `audit` left behind and knows nothing about a decline another checkout
  committed since; consulting the surface after presenting would ask the operator to re-judge what
  their team already settled. A suppressed finding is never presented, accepted, or applied.
- **An `accepted` finding whose source changed resets to `pending`.** An acceptance is scoped to the
  text the operator read and to the range they were shown, and `realign` excises by that range, so
  carrying it forward authorizes an edit to content nobody approved. `declined`, `applied`, and
  `blocked` are carried, for reasons stated per status rather than by symmetry.
- **A bootstrap cycle captures the detector's own output, not a spine derived from the artifact.**
  The artifact holds classified candidates and held-back records, not every `SECTION` and `RULE`,
  so an artifact-derived spine is partial and the next cycle reports every record it never carried
  as `new`. The bootstrap states its cost instead: no `new` and no `broken-glob` this cycle, and a
  candidate that arose between the audit and the bootstrap is absorbed unreported, which is the one
  sanctioned exception to the merge-before-capture rule and routes to a full `audit` when the
  artifact is old enough for the tree to have moved on.
- **The `Status` vocabulary gains its one backward arc, and the writer rule is stated per arc.**
  Every forward move is `realign`'s and records a decision; the `accepted` to `pending` reset is
  written by whichever skill re-derives the record and withdraws a decision whose subject is gone.
  A decline the operator gave no reason for has no suppression entry and is durable only within its
  checkout, which `realign` now says at the moment it records one.
- **`realign`'s missing-artifact stop names the branch, not the project key.** The refusal to act on
  another home's artifact is argued from stale line ranges rather than from cross-project collision,
  which is what the branch axis actually protects against.
- **`context/findings-artifact.md` is `schema: 2`.** Its location formula changed, which is
  reader-breaking under that document's own stability rule; the stability section says so, and the
  state-key language about identifiers being stable "within a key" is replaced by the resolved home
  plus the cross-checkout `finding_id`.

### Removed

- **`lib/state-key.sh`.** No skill in this plugin resolves a machine-global key any more, and the
  file is dropped from the `scripts/sync-state-key.sh` carrier list rather than left unreferenced.

## [0.11.32]

### Changed

- **Synced `hooks/hook-utils.sh` drops leftover forks in the command tokenizer
  and path helpers.** `hook::bash_parse_segments` walks `${cmd:i:1}` instead of
  `read -N1` from a process substitution, and `$'…'` bodies decode through
  `ansi_c_decode_to` (`printf -v`) instead of `$(ansi_c_decode)`. `repo_root`
  and `repo_relative_path` gain `_to` forms so a caller does not pay a capture
  subshell around the necessary git process or around builtins-only work.
  GNU Bash runs command substitution in a subshell even for builtins
  (Command Substitution, Bash Reference Manual;
  https://mywiki.wooledge.org/CommandSubstitution). Cygwin's fork is a
  non-copy-on-write Win32 CreateProcess (Cygwin User's Guide, Process
  Creation). Kernel census `strace -f -e trace=clone,clone3,fork,vfork,execve`
  over 5 plain parses plus 5 with a `$'…'` word: 15 clones → 0. Tokenizer
  argv, unresolved-root fallback, and relative-path redaction are unchanged.

## [0.11.31]

### Changed

- **Synced `hooks/hook-utils.sh` drops leftover forks on the stdin and notice
  paths.** `hook::json_escape` no longer pipes through `tr`; `hook::emit_channels`
  writes through `json_escape_to` instead of `$(json_escape)`; the fractional
  `read -t` slice uses a Bash 4+ version check (CHANGES bash-4.0-alpha)
  instead of a TMPDIR probe file; `notice_once`
  reads the marker with `read` and creates or prunes the skip-notice directory
  once per process. GNU Bash runs command substitution in a subshell even for
  builtins (Command Substitution, Bash Reference Manual;
  https://mywiki.wooledge.org/CommandSubstitution). Cygwin's fork is a
  non-copy-on-write Win32 CreateProcess (Cygwin User's Guide, Process
  Creation). Kernel census `strace -f -e trace=clone,clone3,fork,vfork,execve`
  over 20 calls: `json_escape` 60→0 creations (20 `tr` execs→0);
  `emit_channels` 240→0; `resolve_read_slice_to` 20→0; `notice_once` 79→3.
  Per `buffer_stdin_to` fire: 4→3 creations; PATH-visible `jq` execs unchanged.
  Notice JSON, timeout resolution, and skip-notice latching are unchanged.

## [0.11.30]

### Changed

- **Synced `hooks/hook-utils.sh`.** `hook::buffer_stdin_to` captures the
  hook payload in-process (no command-substitution subshell) and can fuse
  the JSON completeness check with field extraction so a caller that was
  about to run `jq` twice spends one process. This plugin's own hook
  behavior is unchanged.

## [0.11.29]

### Changed

- **`hooks/index-drift.sh` locates the hook directory and the edited file's
  directory with parameter expansion, not `dirname`.** GNU Bash forks a
  subshell for every command substitution even when the body is a builtin
  (Command Substitution, Bash Reference Manual). `${BASH_SOURCE[0]%/*}`
  and `${file_path%/*}` equal `dirname` for every shape those paths take. The
  hot-path guard (a write outside `.claude/rules/`) still returns before any
  subprocess. What the hook notices is unchanged.

## [0.11.28]

### Changed

- **Telemetry envelope at contract 1.1: the session id rides on the spine.**
  The synced `hooks/hook-utils.sh` copies the payload's `session_id`,
  `prompt_id`, `tool_use_id` and `agent_id` from the buffered `INPUT` onto
  every envelope this plugin's hook emits, each only when present as a plain
  id, so the claude-ops per-session report lists this hook with no change to
  the hook itself (#3758). `schema_version` reads `1.1`; no hook behavior
  changes.

## [0.11.27]

### Changed

- setup: no longer claims to be the only surface that verifies index reachability; `check` gates both sync and reachability on every run, and setup asks the reachability question once before the first audit.
- audit: the gotchas pointer drops its drifted "ten" count; the adherence paragraph points at the measurement file instead of restating its trial count and percentage; the empty-detector gotcha states the awk-panic cause in the present tense.
- check: the reachability row is introduced without "newest".
- delta: the quiet-run report states the window and the suppressed count instead of a one-line ceiling; eval case 1 renamed and reworded to match.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1 (docs/specs/prompt-audit-skills-2026-09.md).

## [0.11.26]

### Changed

- **`hooks/index-drift.sh` reads its kill switch before sourcing the library.**
  `index_drift_hook_enabled` was read through `hook::check_enabled`, which only
  exists once the 2,766-line `hook-utils.sh` is sourced, so a DISABLED hook
  parsed the whole library before learning it had nothing to do. The predicate
  is now inlined above the `source` line, in the one shape
  `scripts/check-killswitch-hoist.sh` pins to `hook::is_enabled` (the gate
  scans PostToolUse rows from this change on, so the order cannot drift back).
  Measured on the Linux CI host on three standalone hooks of this shape, N = 15:
  the disabled path drops from 6.1 to 6.5 ms to 3.1 to 3.2 ms against a 1.8 ms
  spawn floor, so a consumer who turns the hook off stops paying for the
  library. Enabled behavior is unchanged.

## [0.11.25]

### Changed

- **Vendored `hook-utils.sh` drops two `buffer_stdin` startup subshells and a
  `tr` exec on every `repo_root`.** Timeout and slice resolution write into
  caller variables (`printf -v`) instead of `$( )` / process substitution.
  GNU Bash forks a subshell for both even when the body is builtins only.
  `hook::repo_root` strips CR with parameter expansion, the same substitution
  `buffer_stdin` already uses for the payload. New `hook::json_str_object_to`
  builds compact string-field objects without jq, for telemetry data builders
  that only carry strings. Same verdicts; the copy is bumped because
  `scripts/sync-hook-utils.sh` keeps every carrying plugin byte-identical.

## [0.11.24]

### Added

- **`hooks/hooks.json` carries a top-level `description`.** The hooks reference
  documents the field as optional, and every hook set in this marketplace omitted
  it; it is the surface an operator reads when deciding what a plugin does to
  their session. One line naming what this plugin's hook set does. (#3719)

## [0.11.23]

### Changed

- **`index-drift.sh` derives its own directory once.** The always-on hook called
  `dirname "${BASH_SOURCE[0]}"` twice, once to source `hook-utils.sh` and once to locate the
  renderer; `hook_dir` is now computed once and reused, removing one subshell from the fire path
  and none from the early-exit path, which returns before the second use.
- **Two dead `SUBCOMMAND=""` stores removed**, from `glob-tools.sh` and `render-index.sh`. Neither
  script ever reads the name again; both dispatch on `"${1:-}"` directly.
- **The shared-sort claim in `render-index.sh` is corrected in place, because measurement
  contradicted it.** Sharing one sort between the listed head and the grouped tail removes a
  `sort` from the grouped-tail path only, which had sorted the same rows twice, and costs a
  subshell on the common path, where one sort already sufficed. The two-spawn saving the hook
  sees comes from the marker-count change in `check` and `write`, not from this sort.
- **`glob-tools.test.sh` names its over-budget row count.** Three budget cases repeated the same
  awk-and-count pipeline; a comment now records why the cases assert on the count rather than on
  a named pattern, since which of a rule's globs trips a shared budget is not part of the
  contract.

## [0.11.22]

### Changed

- **`glob-tools.sh` drops a temp-file lifecycle per pattern.** The match count
  wrote grep output to a `mktemp`, sorted it and removed it; it now pipes
  directly into the same `LC_ALL=C sort -u`. The old temp file was never in the
  trap, so it leaked on an abort. Deduplication scope is unchanged, which was the
  risk: the temp file was created inside the per-pattern block, so it was never
  global. Confirmed across 88 micro-cases and 52 fixture runs under four locales.
- **`lib/discover.sh` drops an unreachable awk guard** and the state variable
  that fed it. Instrumented in the original rule set, it fired zero times across
  20 input shapes including CRLF, CR-only, a missing closer and a byte-order
  mark, with identical output over all 1,389 tracked markdown files.
- **`detect.sh` merges two `trap ... EXIT` registrations** where the second
  silently replaced the first, combines two `BEGIN` blocks, and collects section
  markers directly instead of building a comma string and splitting it back to
  sort. That round trip would have shredded any marker containing a comma; the
  vocabulary happens never to contain one. Output byte-identical over the whole
  repository, 25,689 lines.
- **`render-index.sh` sorts its row array once** instead of up to three times per
  render, and four smaller cleanups. The generated index is byte-identical across
  80 render comparisons, and this repository's own index still reports IN-SYNC.
- **`index-drift.sh`** replaces a two-branch `case` whose default was a bare
  no-op with an `if`, keeping the rationale. Traced: identical external-command
  counts, one builtin removed, 11 ms per run before and after.

## [0.11.21]

### Changed

- **Vendored `hook-utils.sh` builds the telemetry envelope and reads `file_path`
  with shell builtins.** `hook::emit_telemetry` no longer spawns two jq
  processes, a mktemp and an rm per run: the envelope is assembled in the shell
  as one compact line (the same document jq produced, now `jq -c` shaped), with
  jq kept only as the fallback for a data object the builtin compactor cannot
  prove. `hook::read_file_path` takes `.tool_input.file_path` without jq on the
  well-formed payload shape and resolves the file, project root and temp roots
  with one batched `realpath` instead of one process each. Same verdicts, same
  emitted path, same sink record; phase 4b of the hook-performance program
  (#3623). The copy is bumped because `scripts/sync-hook-utils.sh` keeps every
  carrying plugin byte-identical.

## [0.11.20]

### Changed

- **`index-drift` carries an `if` filter, `Edit(**/.claude/rules/*.md)`.** The hook only
  ever acts on a rule file under `.claude/rules/`, which is also its own first check, so
  every other Write/Edit no longer spawns it.

## [0.11.19]

### Fixed

- **`render-index.sh` read a drive-letter `--file` and `--root` as relative, so the index-drift
  hook was a no-op on every Windows write.** `git rev-parse --show-toplevel` answers `C:/repo`
  under Git Bash, and that is the spelling `hooks/index-drift.sh` hands the renderer. The absolute
  test looked only for a leading `/`, so the target was joined to the calling directory, `check`
  died on an unreadable file, and the hook swallowed the error and exited 0. Nothing about the
  repository looked wrong and no stale-index notice ever appeared. `[A-Za-z]:[\/]` is now absolute.

- **`reachable` and `write`'s reachability warning stripped a root prefix that could not match.**
  Both strip `"$PWD"/` from the target after entering `--root`, and `$PWD` is the shell's own
  spelling (`/c/repo`) while the target stayed in git's (`C:/repo`), so the strip silently left the
  path absolute: `reachable` asked about a target it could not name, and `write` warned that a
  reachable index was unreachable. The target is now re-spelled through `cd "$dir" && pwd`, the
  same call that produced `$PWD`, for those two comparisons only. The path the caller wrote is
  untouched, so every read, write and status line still names it.

- **A backslash drive-letter `--file` or `--root` (`C:\repo\AGENTS.md`) is re-spelled with forward
  slashes at intake.** GNU `dirname` and `basename` do not treat `\` as a separator, so the target
  split to `.` plus the whole string, the re-spelled target became `$PWD/C:\repo\AGENTS.md`,
  `reachable` asked about a path that does not exist, and `write` could warn that a reachable
  index was unreachable. Only the drive-letter shape is touched; a POSIX path carrying a literal
  backslash passes through unchanged. Status lines for a backslash input now print the
  forward-slash form.

### Changed

- **`scripts/lib/discover.test.sh` reports a host skip instead of failing on a copied symlink.**
  Under MSYS without `winsymlinks`, `ln -s` copies its target. Most cases survive that, but the one
  asserting a `CLAUDE.md` symlinked to `AGENTS.md` is reachable has no subject at all. It now
  probes the link round trip and prints a visible `SKIP (host: ...)` line counted apart from the
  pass total.

## [0.11.18]

### Changed

- **Options reference cites the plugin-reconfiguration convention.** The generated
  How-to-set-these block no longer restates the 2.1.240 verified-version record.

## [0.11.17]

### Fixed

- **`lib/state-key.sh` now exits 2 when neither `sha256sum` nor `shasum` is on PATH, and prints no key.** The helper's `exit 2` ran inside a command substitution, so a host without either digest tool continued and printed a malformed key at exit 0. Synced from the canonical `claude-config` copy via `scripts/sync-state-key.sh`.

## [0.11.16]

### Changed

- **`routing-rubric.md`: Gate 0 names its deletion counterpart.** The six hard-deny classes now
  govern two operations across two owners. This rubric decides relocation, and the marketplace's
  instruction exception register adopts the same classes by reference to decide deletion. Gate 0
  gained a note saying so, and saying which question routes where, so a consumer asking "may this
  be deleted" does not read a relocation verdict as an answer. The class list is not re-enumerated
  anywhere else; this rubric stays its sole owner, which is what keeps one concern on one
  adjudication chain instead of two lists that drift apart.

## [0.11.15]

### Changed

- **`routing-rubric.md`: stamped the listing-cost restatement.** The rubric's step-3 note (a new
  skill's listing entry, truncated at 1,536 chars) cited nothing; it now cites the frontmatter
  reference with a verified date (2026-08-31) and a divergence trigger, per the marketplace's
  upstream-drift convention. Found in the frontmatter-alignment sweep.

## [0.11.14]

### Fixed

- **`render-index.sh` no longer corrupts brace globs in the rendered rule index.** The glob-list
  prettifier joined paths with `paste -sd,` and then padded every comma via
  `sed 's/,/, /g'`, which also padded commas inside brace expressions: `src/*.{ts,tsx}` rendered
  as `src/*.{ts, tsx}`. The join now inserts the `", "` separator directly in awk, so only
  join-inserted separators are padded and brace commas are never touched. Reproduced against a
  fixture rule before the fix and pinned by two new suite cases (one asserting the correct
  rendering, one asserting the corrupted form is absent); the suite grows from 61 to 63 cases.

## [0.11.13]

### Changed

- **Behavior-preserving simplification sweep (batch-simplify).** `detect.sh` collapses the
  manual `--` argument-capture loop into the marketplace's precedented `EXPLICIT+=("$@"); break`
  form and drops a dead `SECTION_COUNT=0` initializer (the variable is unconditionally
  reassigned before its only read). Emitted rows, exit codes, and `--help` text unchanged;
  refutation-verified across 23 argv edge cases and the full 40-case suite.

## [0.11.12]

### Changed

- **Vendored `hook-utils.sh` gained `hook::repo_relative_path`.** The shared lib
  now owns the repo-relative path computation twelve sibling hooks had each
  hand-copied, together with the absolute-path degrade only four of those twelve
  copies carried (#1133). This plugin's hooks do not call it; the copy is bumped
  because `scripts/sync-hook-utils.sh` keeps every carrying plugin
  byte-identical.

## [0.11.11]

### Fixed

- **`adherence-experiment.sh` scored its underscore criterion against the whole file.** The seeded
  `Billing.cs` already declares `private readonly decimal _unitPrice`, so the check returned 1
  before the model had written anything and no run could ever fail it. The check is now scoped to
  the body of the class the task asks for, by a scanner that biases toward under-crediting: a
  body-less primary-constructor declaration, a brace inside a string or comment, and any other
  shape that leaves the body undelimited all score 0 rather than running on into a later class and
  crediting a field the task never asked for. For an instrument whose numbers get published, a
  false 1 is the unrecoverable error. `adherence-results.md` carries a correction noting that the
  recorded run's `underscore` and `both` columns were constants, not measurements; the conclusion
  is unchanged, since it rests on the `sealed` criterion, which was scored correctly.
- **Both class matches now require a non-identifier boundary after the name.** `InvoiceTotal` is a
  prefix of `InvoiceTotals` and `InvoiceTotalizer`, so a trial that produced a differently named
  class scored full compliance on both criteria. The boundary still admits the three shapes that
  occur here: the bare name, `InvoiceTotal {`, and `InvoiceTotal(decimal seed);`.
- **The underscore criterion credits a FIELD, not any member carrying an underscore name.** The
  convention is about field naming, but the match accepted an auto-property
  (`private decimal _total { get; set; }`), an expression-bodied property (`private decimal _Total
  => x;`) and a method (`private decimal _GetTotal() => x;`). The name must now be followed by a
  `;` or by an initializer `=` that is not the `=>` of an expression-bodied member. A
  multi-declarator line credits on its first name only, per the same under-crediting bias.
- **The usage banner documents `--filler`.** The flag has always been parsed, and
  `adherence-results.md` gives `--filler 120` as the re-run command, but neither the banner nor the
  header comment listed it.

### Added

- **`adherence-experiment.test.sh` covers the experiment harness.** 52 cases driving the harness
  through a stub CLI, so every trial's output is controlled and nothing is skipped: argument
  validation and the exit-3 unmeasurable path, arm construction (identical filler and identical
  seed file in both arms, the convention delivered inline in one and as a `**/*.cs` path-scoped
  rule in the other), scoring asserted in both directions, against the three C# shapes that decide
  whether a field from another class is credited and the three near misses that carry the right
  characters in the wrong construct, per-trial reset, the ERROR row for a failed trial and its
  exclusion from the arm's `n`, and fixture cleanup. The file previously mapped to no suite under
  `scripts/affected-tests.sh`.

## [0.11.10]

### Changed

- **Shared `hook-utils.sh` comment cleanup.** Comment-only sync from `lib/hook-utils.sh`: history-narration comments rewritten as present-tense rules; no behavior change.

## [0.11.9]

### Changed

- **`glob-tools.sh` collapses a bracket-negation if/elif chain.** The two branches computed the
  same result; one expression now does. `render-index.sh` merges two consecutive `sed` passes
  into one. Output is byte-identical in both scripts. Code-tidying sweep, behavior-preserving.

## [0.11.8]

### Changed

- **The `@import` rule in `realign`'s apply recipes states the positive.** It said only what fails.
  It now says to cite the shared file by path, carrying the same prohibition and the same rationale.
  Docs-hygiene sweep, L5-noise.
- **The generated options block sits under `## Configuration`.** It was under `## Revisit triggers`,
  a maintainer watchlist whose own lead sentence says so. The generated table itself is unchanged; a
  `## Configuration` heading was added above it. Docs-hygiene sweep, L8-write-for-humans.

## [0.11.7]

### Changed

- **Options-reference regeneration.** `scripts/sync-plugin-options-docs.py` dropped the
  phrase `in order to` from its shared options template, per the repo's own
  write-for-humans style rule that the phrase is just `to`. The generated options
  block in `README.md` regenerated with the shorter wording; no other change.

## [0.11.6]

### Changed

- **Behavior-preserving simplification pass (repo-wide batch-simplify).** Corrected
  `hooks/index-drift.sh`'s header to the kill switch's real
  `CLAUDE_PLUGIN_OPTION_INDEX_DRIFT_HOOK_ENABLED` spelling; removed dead `tier` plumbing
  from `scripts/detect.sh`'s `emit_file_facts` (the awk program never read it); removed a
  redundant array re-initialization in `scripts/glob-tools.sh`; `scripts/lib/discover.sh`'s
  rule emitter streams to stdout instead of staging through a temp file (all consumers read
  to EOF and no caller runs errexit, so failure semantics are unchanged); dropped
  doubly-redundant `|| true` at two `branch()` call sites in `scripts/precompute.sh`.
  All seven suites green (38/40/56/23/61/18/17); independent refutation pass including a
  mid-failure streaming experiment found no counterexample reachable in this codebase.

## [0.11.5]

### Changed

- **Instruction-surface de-slop (#2891, instruction-placement cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. The generated options block is ignore-fenced because
  `scripts/sync-plugin-options-docs.py` still emits em dashes from its shared template.

## [0.11.4]

### Fixed

- **Vendored `hook-utils.sh` skip latch (#3128).** The shared notice latch now
  keys on session and agent (a subagent gets its own first notice), stores a
  skip count in the marker (independent of `HOOK_TELEMETRY_SINK`), and emits a
  one-line re-notice every 8 skips instead of going silent after the first.
  The first `PATH probed:` dump omits other plugins' bin dirs. Copies stay
  byte-identical via `scripts/sync-hook-utils.sh`.

## [0.11.3]

### Fixed

Four defects raised in review on #3225, each reproduced before it was fixed.

- **The index-drift kill switch read a variable nothing sets, so the option did nothing.** The hook
  called `hook::check_enabled "INSTRUCTION_PLACEMENT_INDEX_DRIFT"`, which resolves to
  `CLAUDE_PLUGIN_OPTION_INSTRUCTION_PLACEMENT_INDEX_DRIFT_ENABLED`. The declared userConfig key is
  `index_drift_hook_enabled`, which Claude Code mirrors as
  `CLAUDE_PLUGIN_OPTION_INDEX_DRIFT_HOOK_ENABLED` -- the name `README.md` already documented.
  `hook::is_enabled` treats an unset variable as enabled, so setting the option `false` had no
  effect. The suite hid it twice over: the case set the same wrong name the implementation read, and
  it ran against a repository an earlier case had already brought in sync, so the hook was silent
  either way. Now `INDEX_DRIFT_HOOK`, tested on a freshly drifted fixture, with a control case
  proving the fixture drifts and a negative case proving the old spelling does **not** silence it.

- **`validate` pooled the brace budget across unrelated `--glob` flags.** Every CLI glob was tagged
  with the same `<cli>` source, and the budget resets on a source change, so two independently legal
  512-expansion globs in one invocation charged 1,024 against one budget and the first was reported
  `over-budget`. The budget belongs to a rule's whole `paths:` list; a standalone `--glob` is nobody's
  list. Budget grouping is now a key distinct from the displayed source.

- **The symlink backfill re-admitted files the corpus exclusions had just rejected.** `detect.sh`
  skips an excluded path in the tracked walk, then the backfill loop that recovers symlink-only rules
  added it back because it only asked whether the path was already in the file list -- emitting a
  `SKIP` row *and* a `FILE` row for one path and counting it in both summary totals. `context/corpus.md`
  states exclusions are absolute and applied before any classification; the second entry point now
  enforces the same rule.

- **An absolute index target outside `--root` was reported as not existing.** `ip_index_target_loaded`
  prefixed the root unconditionally, building `<root>//abs/path`, which collapses to a path under the
  root that is not there -- so `reachable` and `write`'s post-write check both said "does not exist"
  about a file plainly present. Easy to hit with the default `--root .` and a `--file` elsewhere.

### Known issue, not fixed here

- `lib/state-key.sh`'s `sha256` helper runs as a non-last pipeline stage, so its `exit 2` on a host
  with neither `sha256sum` nor `shasum` exits only that stage: `cut` reads nothing and the caller
  returns a malformed key with status 0 instead of failing cleanly. The file is byte-identical to the
  canonical `plugins/claude-config/lib/state-key.sh` and shared by six plugins, so the fix belongs
  with the canonical copy and its sync cluster rather than in this plugin's PR. Raised on #3225.

## [0.11.2]

### Fixed

- **`awk -v` mangled every value carrying a backslash, and it broke the suite on CI.** POSIX requires
  a `-v` assignment to process escape sequences, so the two awks disagree on any value containing
  one: gawk drops an unknown escape's backslash (`\[` becomes `[`, with a warning on stderr) and
  reads `\t` as a tab, while mawk passes both through untouched. Three sites were exposed.

  `glob-tools.test.sh`'s `row_field` helper passed the pattern under test through `-v`, so the
  escaped-literal case this suite exists to pin -- `photos \[2024/**` -- had its backslash stripped
  before the field comparison, matched nothing, and returned empty. **This was the real cause of the
  red `plugin-gate` on every CI run of this branch**, and it was invisible locally because this
  container has mawk and the runner has gawk.

  `render-index.sh` passed the generated index block through `-v repl=`, and `detect.sh` passed each
  file path through `-v path=`. Both carry repository-derived text: a rule path containing a
  backslash would have been silently rewritten on the way in, corrupting the written index in the
  first case and misattributing every emitted fact in the second.

  All three now travel through `ENVIRON`, which both implementations pass through literally. The
  whole suite is now run under **both mawk and gawk** -- 242 cases, 0 failures in each -- rather than
  under whichever one the box happens to have.

## [0.11.1]

### Fixed

- **Skill-header orientation counted rules with the open-coded pattern the shared layer replaced.**
  `precompute.sh audit` and the `check` skill's inline injection both ran a bare
  `find .claude/rules`, which is the exact line whose four bugs motivated `lib/discover.sh` in
  0.2.0: it sees only the root tree and only real directories. On a repository with a nested
  `packages/*/.claude/rules` and a symlinked shared set it reports **1** where the gate walks
  **3**. Nothing downstream used the number, since the engines were already consolidated, but the
  header is what the model reads before any work starts, and an orientation that understates the
  repository by two thirds sets the wrong expectation for the sweep it introduces. Both sites now
  count through `ip_discover_rules`, and the nested-instruction count through
  `ip_discover_nested_instructions`, so the header and the gate tell one story. Raised in review on
  #3225.

### Changed

- `precompute.sh` gains a `check` mode, so the `check` skill composes its header through the one
  script like every other skill in the plugin rather than open-coding three inline injections.
  Its presence probes drop their backticks to match the `audit` mode's wording.

### Added

- `precompute.sh` gets its own suite (23 cases), covering the count agreement on a fixture that
  hides rules from a root-only `find`, the corpus rules for nested instruction files, and the
  degradation contract every mode owes a skill header: exit 0 and a printable value even where
  there is nothing to read.

## [0.11.0]

### Fixed

Five defects raised in review on #3225, each reproduced first and then fixed. Four were P1.

- **A `.claude/rules` that is itself a symlink was invisible.** The outer `find` required `-type d`
  without `-L`, so a symlinked rules root never matched and the inner symlink-following scan was
  never reached. This is strictly worse than the symlink bug fixed in 0.2.0: that one lost a single
  linked rule, this one loses an **entire shared rule set**, and sharing a whole set by symlink is
  the documented layout. A symlinked `.claude` directory had the same shape one level up. Both are
  now covered.

- **Brace commas inside an inline flow list were treated as list separators.** A valid
  `paths: ["src/*.{ts,tsx}"]` was split into `src/*.{ts` and `tsx}`, two zero-match failures
  reported against a rule that was correct. The parser now splits only at brace depth zero and
  outside quotes.

  **The same bug existed in three copies**, in `glob-tools.sh`, `render-index.sh`, and `detect.sh`,
  so the fix is one parser (`ip_parse_paths` in `lib/discover.sh`) and the deletion of all three.
  Three copies meant three places to fix and three places to drift, the same reasoning that moved
  discovery into that file in 0.2.0.

- **The brace budget was charged per pattern instead of per rule.** The documentation is explicit
  that "a rule's whole `paths:` list shares one budget of 1,000 expanded patterns", quoted
  correctly in the script's own header while the code reset the counter for every pattern. A rule
  with two 512-expansion globs passed the gate while its combined 1,024 expansions exceed what the
  loader will expand, so `check` reported green for a rule Claude Code silently leaves unexpanded.
  Now tracked as a running total per rule, with a test that the budget does not leak between rules.

- **`verify-load.sh --expect` matched a bare substring.** `rules/rule.md` was reported `MET` when
  the only loaded path was `.../old-rules/rule.md`, letting the empirical verifier emit
  `VERDICT PASS` for a surface that never loaded. For a tool whose entire job is not lying about
  what loaded, a false `MET` is the worst available defect. Matching is now whole-path or
  path-component suffix, with a live-CLI test asserting the near-miss is `MISSING`.

- **The declared `userConfig` options did nothing.** `breadth_max` and `index_max_rows` were
  advertised in the manifest and reported by `setup`, while both scripts hardcoded their defaults
  and only command-line flags had any effect. An option that is documented and inert is worse than
  one that does not exist. Both scripts now read the native `$CLAUDE_PLUGIN_OPTION_<KEY>` mirror,
  fall back to the default on a non-numeric value, and still let an explicit flag win.

### Changed

- `declare -A` replaced with a running counter in `glob-tools.sh`: associative arrays are bash 4+
  and macOS ships 3.2, the same portability trap that `mapfile` hit in 0.4.0.

## [0.10.1]

### Changed

- **The findings artifact declares its stability guarantees, and its owner doc is deliberately not
  written.** Promoting the contract to a `docs/conventions/` cross-plugin convention was considered
  and declined *for now*: the artifact has three consumers, all inside this plugin, so a shared
  convention would fix a shape against requirements that do not exist yet. An interface with one
  implementation is a guess. The convention registry's rule is a deadline ("before a second plugin
  adopts it"), not an instruction to publish early.

  What landed instead is the part that is defensible today: explicit guarantees a future consumer
  can hold (`schema: 1` is a real version; field names and the status vocabulary are fixed within a
  version; fields may be added; identifiers are stable and never reused; the location formula is
  fixed), and the three prerequisites promotion would need: a real second consumer with stated
  needs, a decision on the auto-apply boundary that does not launder the per-item gate, and the
  owner doc landing before that consumer ships.

## [0.10.0]

### Added

- **`delta` skill: report only what moved.** A full audit is worth running rarely and reading
  carefully; this is the lane for the other times. The failure it exists to prevent is specific: a
  re-run that re-presents the same forty findings the operator already worked through trains them to
  skim, and a skimmed report is how a bad migration gets approved.

  The five movement shapes are `new`, `changed`, `broken-glob`, `index-drift`, and `stale`, with an
  explicit list of what is *not* movement. **`broken-glob` is the shape that most justifies a cadence**: a
  glob breaks when the code it described is renamed or moved, which is an ordinary refactor nowhere
  near the rules tree, produces no signal at the time, and leaves the rule silently not firing.
  Nothing else in the plugin notices between `check` runs.

  Decisions are respected rigorously: `declined` stays declined and is never resurrected as `new`,
  `changed`, or "for review". Suppression below the noise budget is always **counted in the report**.
  A delta that hides its own filtering is precisely the failure it was built to avoid. A quiet run
  is one line, with no padding to look useful.

## [0.9.0]

### Changed

- **Route-out is operative, not decorative.** The six sibling-plugin boundaries were prose in the
  README and nothing in the skill. They are now presence-gated Skill-tool invocations with a
  documented fallback each, owned by
  [`skills/audit/context/routing-out.md`](skills/audit/context/routing-out.md), plus two rules that
  keep routing from degrading into silent dropping: a routed candidate is reported *as routed*, and
  routing one question never cancels a placement finding on the same section. A section can be both
  misplaced and duplicated.

- **The audit skill practices the disclosure it preaches.** Adding the routing table pushed
  `SKILL.md` to 224 lines, past the soft target, in a plugin whose entire subject is progressive
  disclosure. The routing table and the gotchas moved to spokes behind conditioned pointers; the hub
  is back to 181 lines. `context/gotchas.md` remains a recognized gotchas surface, so the signal is
  relocated rather than lost.

## [0.8.0]

### Added

- **`PostToolUse` index-drift hook (14 contract tests).** Index drift is silent by construction: a
  rule added without regenerating the index is a rule no subagent can reach, and nothing about the
  repository looks wrong until someone runs the gate. This shortens the feedback loop from "next CI
  run" to "next tool call". Advisory and non-blocking: it always exits 0, and
  `/instruction-placement:check` remains the authoritative gate.

  **The matcher is `Write|Edit`, which the fleet hook-budget convention counts as always-on**, so
  the hot path was designed and then measured rather than assumed. After the kill switch, the first
  thing the hook does is a substring test on the written path; every write outside a `.claude/rules`
  tree returns before any subprocess, git call, or index render. Measured cost on that path: **~9 ms
  per invocation including bash startup**, against a ≤1 s per-tool-call budget. The suite asserts a
  generous ceiling so an accidental git or render call landing on the hot path fails a test.

  It stays quiet where quiet is right: an in-sync index emits nothing, and a repository that never
  adopted an index is never nagged into adopting one. Kill switch: `index_drift_hook_enabled`.

### Fixed

- **`hook::repo_root` was handed a file path instead of a directory** during development. It returns
  the input unchanged with a non-zero status, which an `|| true` swallowed into a silent no-op, the
  exact failure shape (`hook_non_blocking_error`, hook enforces nothing, nobody notices) that this
  repository's hook conventions exist to prevent. Caught by the drift-detection tests failing while
  every robustness test passed.

## [0.7.1]

### Changed

- **Eval fixtures replace narration.** Four of the audit's six cases were graded against a described
  situation rather than real content, which grades the description as much as the skill. They now
  run against two committed fixtures. The first is a bloated `AGENTS.md` carrying the full spread
  the rubric has to separate: safety rails, path-local conventions, a creation-governing checklist,
  and a derivable directory listing. The second is a contributor guide with genuine conventions
  buried among history, setup prose, and release process, which is the promote lane's actual
  discrimination problem.

  The two remaining cases keep `narration: true` honestly: both describe repository state (a repo
  with no Rust files; a bare invocation's coverage report) that no single fixture file can express.

## [0.7.0]

### Added

- **`setup` skill and consumer configuration.** The plugin earns one on all three of the setup
  contract's criteria, but one carries the weight: **the index target is an external referent whose
  validity a configuration prompt cannot establish.** A prompt stores the path you typed; it cannot
  tell you Claude Code will never read it. `check` runs the reachability probe and leads with that
  verdict, because it is the single failure every other gate reports green through.

  Also verifies `git` (tracked-file discovery degrades without it) and reports the Claude Code CLI
  and `jq` as *optional* prerequisites that affect only the empirical load probe. The report states
  "optional, absent" and "missing" as different things.

  Configuration reporting names each value's **source**, not just its value: "75 (default)" and
  "75 (configured)" are different facts about a repository, and only one of them explains a
  surprising result.

  `apply` writes nothing on its own. Every remediation here edits a file that steers agent behavior,
  so it presents the exact change and asks, then re-verifies, because an apply that does not
  re-verify has not finished.

- `userConfig`: `breadth_max` (default 75) and `index_max_rows` (default 40). Both have defaults that
  behave, so the plugin still runs with no configuration at all, and `setup` says so rather than
  presenting configuration as a prerequisite to a first audit.

## [0.6.0]

### Added

- **The index has a size posture.** It had none: no cap, no ranking, no truncation. Since the index
  is always-loaded, a large monorepo would have turned the mechanism that *frees* always-loaded
  budget into a consumer of it, and with the adherence claim gone (0.5.0), reachability is now the
  main thing the index is for, so it cannot be allowed to become the bloat it prevents.

  Past `--max-rows` (default 40, roughly a screenful), the index lists that many surfaces
  individually and groups the remainder by directory with a count. What was collapsed is **stated**,
  never silently dropped: a truncated index that reads as complete is the failure mode, and the
  grouped tail still tells a reader where to look and what to do.

## [0.5.0]

### Changed

- **The adherence claim was measured and removed.** This plugin shipped asserting that a convention
  delivered when a matching file is read is followed more reliably than the same text buried in a
  large always-loaded file. `evals/adherence-experiment.sh` tested exactly that, and it did not
  reproduce: **32 trials, two bloat levels, 100% compliance in every cell.** Even a 1,927-line
  always-loaded file, nearly ten times the official 200-line guidance, produced no measurable
  difference against a path-scoped rule.

  The claim is removed from the README and from the audit skill's framing rather than hedged; an
  unmeasured claim that measurement contradicts does not get to survive as a caveat. The plugin's
  justification now rests only on what is demonstrable: context economy, the promote lane (content
  Claude loads *never* has no presence to lose), and index reachability.

  The run's limits are stated as plainly as its result in
  [`evals/adherence-results.md`](evals/adherence-results.md). The control arm scored 100%, so the
  experiment had a ceiling and could not have detected a smaller effect. Untested: conventions that
  conflict with a strong default or with each other, many rivalrous conventions at once, weaker
  models, and instruction shapes subtler than a crisp checkable rule.

### Added

- **`evals/adherence-experiment.sh`**: the harness, kept so the result can be re-derived rather
  than trusted. Interleaves arms so service drift hits both alike, defines compliance before any
  trial runs, and takes `--filler` to vary bloat. It is built to be able to fail, and did.

## [0.4.1]

### Fixed

Hint precision, measured by running `detect.sh` over a real 1,137-file corpus rather than over
fixtures. Both over-firings were invisible at fixture scale and obvious at repository scale.

- **Directory names were being reported as file extensions.** `.claude` was the single most common
  "extension" in the corpus at 840 hits, with `.work`, `.github`, `.git`, and `.local` close behind.
  Three rules now apply: a token followed by `/` is a directory component, a known config dotdir or
  dotfile is never an extension, and an extension must be lowercase, which also drops `.NET` and
  `.DS_Store` without listing either.
- **Language hints matched ordinary English.** Lowercase `go` produced 338 false hits from the verb,
  and `shell`/`bash` produced 675 more from prose about shells. The table is now case-sensitive and
  split in two: spellings that are never ordinary English (`TypeScript`, `PowerShell`, `C#`) match in
  any case, while names that collide with common words (`Go`, `Rust`, `Swift`, `Java`) match only in
  their conventional capitalized form.

Net effect on the same corpus: 9,528 hints → 7,217, with the removed entries being false positives
and the genuine signal intact (`Go` mentions fell 338 → 33). Also confirms the detector handles
repository scale: 1,137 files and 11,084 sections in 11 seconds, with clean stderr.

## [0.4.0]

### Added

- **`scripts/verify-load.sh`: empirical load verification (16 tests, including a live one).** Every
  other check in this plugin is static: the glob parses, it matches tracked files, the index is in
  sync. None of them observes Claude Code actually loading anything, and that gap is precisely
  where this plugin's own four bugs lived. A rule can pass every static gate and still never enter
  context.

  It runs the real CLI with an `InstructionsLoaded` hook attached, reads a file the surface claims
  to cover, and reports which instruction files actually loaded and why. The repository under test
  is never modified: the hook lives in a temporary `--settings` file, the probe is read-only and
  confined to `--allowedTools Read`, and the log is written outside the tree.

  It is honest about not knowing. Absent CLI, missing `jq`, a timeout, or a hook that produced no
  records all report `VERDICT UNKNOWN` and exit 3, never a pass. A verification tool that reports
  success because it could not measure is worse than no tool.

  Its own suite drives the real CLI, and asserts **both directions**: reading a `.cs` file loads the
  C# rule and the imported root surface, and does *not* load the TypeScript rule. The negative case
  is what actually demonstrates that path scoping defers rather than assuming it.

  Wired as an escalation in `check` (for "why is my rule not firing despite a green gate") and as an
  optional post-apply step in `realign` (worth it on the first move of a migration, not on every
  finding, since it costs a model call).

## [0.3.0]

### Added

- **`scripts/detect.sh`: deterministic fact emitter for the audit (38 tests).** The judgment layer
  decides *where* content belongs; it should not also be enumerating the corpus, finding section
  boundaries, or counting normative markers by reading. Emits `FILE` / `SECTION` / `SIGNAL` / `HINT`
  / `RULE` / `SKIP` / `SUMMARY` records as sorted TSV and adjudicates nothing.

  Two consequences make this more than tidiness. **`realign` excises by the line range the finding
  carries**, so a range that came from a model reading a file is a guess about which text gets
  deleted from someone's instruction file; now it is a fact. And two audit runs over an unchanged
  repository now produce the same candidate set, which no amount of careful reading guarantees.

  `HINT` records are raw material for glob derivation, deliberately not decisions: literal `ext` and
  `dir` tokens found in the prose, plus `lang` hints from a small documented language→extension
  table. The skill derives a glob from them and still has to validate it.

### Fixed

- **`detect.sh` regex portability, caught before release.** The first implementation used an
  interval expression (`{0,7}`) in a hint pattern; mawk 1.3.4 does not merely mismatch it, it
  panics, and with stderr suppressed the script emitted an empty fact set, which reads exactly like
  "this file has no sections". Rewritten without intervals, stderr is no longer suppressed, and the
  suite asserts both that no panic reaches the output and that a headed file yields a non-zero
  section count.

## [0.2.0]

### Fixed

Four discovery-layer bugs, all found by probing 0.1.0 rather than by its own test suite. The suite
covered glob *semantics* exhaustively and file *discovery* barely. Every bug lived in one
open-coded `find .claude/rules` line, which is why discovery is now a shared `lib/discover.sh` with
its own fixtures and 24 tests of its own.

- **Nested `.claude/rules/` trees were invisible.** Only the root tree was scanned, so a monorepo's
  per-package rules passed `check` while being entirely unverified, and never reached the index.
- **Symlinked rules were invisible.** `find -type f` never matches a symlinked file and does not
  traverse a symlinked directory. Since symlinking is the *documented* way to share one rule set
  across projects, a team using it got zero coverage and zero index entries, silently.
- **Untracked and gitignored files were indexed.** `corpus.md` promises neither is swept, but both
  reached the generated index, including vendored third-party `AGENTS.md` files, which put someone
  else's instructions into the consuming repository's always-loaded surface.
- **The index could be written where Claude Code never reads it.** Claude Code reads `CLAUDE.md`,
  not `AGENTS.md`. A repository carrying both with no import between them got a correct, in-sync
  index that never entered context, the entire subagent-gap mitigation inert while every gate
  reported green.

### Added

- **`render-index.sh reachable`**: answers whether Claude Code would load a given index target at
  all, by walking the import graph from each root memory file (depth-bounded at the documented four
  hops, skipping fenced blocks and inline code spans, and honoring the `CLAUDE.md`-symlinked-to-
  `AGENTS.md` form). `write` now warns on stderr when it writes into an unreachable target rather
  than leaving it for a later gate, and the `check` skill gates on it. Sync and reachability are
  independent questions and a repository can pass one while failing the other.
- **`lib/discover.sh`**: the shared discovery layer, with the two asymmetries documented in
  `corpus.md`: rules follow symlinks and do not require tracked status; nested instruction files
  require tracked status and skip vendored trees.

### Changed

- **Two previously-inferred claims are now measured** on 2.1.238 and recorded in
  `verified-mechanics.md`: an undocumented `description:` key in rule frontmatter is harmless, and
  block-level HTML comments are stripped from an `AGENTS.md` reached by `@import`, which is what
  makes the index markers genuinely free.

## [0.1.0]

### Added

- **`audit`: read-only placement sweep.** Two lanes over a two-tier corpus: **demote** (content in
  an always-loaded `CLAUDE.md`/`AGENTS.md` or an unscoped rule whose real scope is one file kind or
  one subtree) and **promote** (normative conventions stranded in ordinary markdown that Claude
  loads never). Candidates are classified against a decision ladder, every path-scoped proposal
  carries a machine-validated `paths:` glob, and every proposal is priced with its cost as well as
  its saving. Emits a diffable findings artifact under a project-keyed plugin-data path; mutates
  nothing in the repository.

- **`realign`: per-item human-gated apply.** Consumes the audit's artifact and never re-judges the
  surface. Five recipes (path-scoped rule, nested `AGENTS.md` plus shim, promote-by-move or
  promote-by-pointer, re-scope in place, delete) each create before excising, so an interruption
  leaves content duplicated rather than deleted. Every accepted move regenerates the always-loaded
  index. No blanket-approve path exists, including on request.

- **`check`: deterministic gate.** Verifies every `.claude/rules/` glob still resolves and that the
  index matches the rules on disk. Read-only, CI-shaped, and deliberately blind to the findings
  artifact so a stale audit can never make a broken repository look healthy.

- **`scripts/glob-tools.sh`: glob validation engine (45 tests).** Validates `paths:` globs against
  the repository's tracked files: zero-match, malformed bracket expression, and the documented
  1,000-pattern / 4 MiB brace-expansion budget are all hard failures, over-broad is a warning. Brace
  expansion is hand-rolled rather than delegated to shell `eval`, because the input is repository
  content and a crafted rule file must not be able to run commands, covered by a test asserting
  exactly that.

- **`scripts/render-index.sh`: always-loaded index generator (47 tests).** Renders, checks, and
  writes a marked block listing every instruction surface that loads on demand. Indexes only
  surfaces that defer: an unscoped rule already loads every session, so indexing it would spend
  always-loaded budget restating what is already present. Delimited by HTML comments, which Claude
  Code strips from memory files before injection, so the markers cost no context.

- **First-party loading measurements on Claude Code 2.1.238**, recorded in
  `context/verified-mechanics.md` with the `InstructionsLoaded` payloads they came from. Four
  findings shape the design: an `@import` inside a *nested* `CLAUDE.md` defers with its parent
  (unlike one inside a path-scoped rule, which does not); a nested `AGENTS.md` with no `CLAUDE.md`
  shim is never loaded; a subagent sees only the root instruction pair, inheriting none of its
  parent's on-demand loads; and the index is therefore the only mechanism that reaches a subagent.

- **Hard-deny classes.** Irreversible actions, secret handling, data integrity, external
  publication, legal and compliance obligations, and bounds on the agent's own authority are
  excluded from the candidate set entirely rather than surfaced as risky options. `audit` reports
  what it held back; `realign` has no code path that can apply one. Two further structural denies
  come from the mechanics rather than from consequence: creation-governing content cannot use a
  path-scoped destination (the trigger is a read), and a candidate whose body is only an `@import`
  is never routed to one (the import inlines at session start and defeats the scoping).
