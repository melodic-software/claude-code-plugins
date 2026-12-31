# Changelog

All notable changes to the `code-tidying` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [4.0.0] - 2026-12-31

### Removed

- **Breaking:** the `doc_max_lines` setting of `comment-policy.yaml`, which limited how many lines a doc comment may hold. No source supported a number, and `doc_scope` still decides which doc comments stay. `/code-tidying:remove-comments` no longer shortens doc comments. Migration: run `/code-tidying:setup apply`, which removes the key from `docs/conventions/comment-policy.yaml`. In an organization file or another convention home, delete the key by hand, and `docMaxLines` under `conventions.commentPolicy` in the root `automation.json` too; nothing replaces it.

## [3.1.8] - 2026-12-30

### Changed

- Remove the retired `docs/architecture/landscape.json` citation from the bundled comment keep-list reference.

- `/code-tidying:remove-comments`: the shipped keep list is now fetched from `standards/engineering/code-comments.md` in melodic-software/standards, which owns the comment rule. The rule is unchanged.

## [3.1.7] - 2026-12-28

### Fixed

- Setup points a CI step that fetches the comment lint at the `dist` branch, which holds the assembled script.

## [3.1.6] - 2026-12-28

### Changed

- Remove the redundant author-context diff self-review in `tidy` Phase G (which contradicted `verification: light`/`off`) and add `(if enabled)` to the optional `/source-control:pull-request` reference.

- Stop telling agents to wait for a second or third use before sharing code. Reusable code starts in its shared home, and only options nobody can name a use for count as speculative.

## [3.1.5] - 2026-12-27

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `lib/standards-checkout.sh`, `scripts/comment-settings.sh`.

## [3.1.4] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/gh.sh`, `lib/git-hooks/standards-check-lib.sh`, `lib/resolve-convention-home.sh`.

## [3.1.3] - 2026-12-26

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `evals/probe-explicit-target/scaffold.sh`.

## [3.1.2] - 2026-12-26

### Changed

- The exclusions reference states why `override` needs no go-ahead in `remove-comments` and `batch-simplify`: a named path or a resolved diff, safe mode on the whole-repository rung of `remove-comments`, repo mode's own confirmation in `batch-simplify`, and a report that names every lifted path.

- `tidy` (`areas/self-update.md`): include `skills/*/actions/**.md` in the self-update scope so action reference files under `skills/` match the plugin layout.

## [3.1.1] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/references/comment-keep-list.md`, `lib/references/ecosystem-resolution.md`, `lib/references/plugin-reconfiguration.md`, `lib/references/pr-scope-budget.md`, `lib/references/target-scope.md`, `lib/resolve-convention-home.sh`.

## [3.1.0] - 2026-12-25

### Changed

- An organization's ecosystem record is read from origin's default branch in the clone of the standards repository, not from the files checked out there. An unmerged branch or an uncommitted edit in that clone, or in the folder `STANDARDS_DIR` names, supplies no command. `STANDARDS_DIR` must name a git clone for this. When that clone is missing or its default branch holds no records, the printed line gives the command that fixes it.

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- The shared reader of the organization's files compares its export with the merged text itself instead of starting Git and `mkdir` for each record, so it starts fewer processes. What it prints is unchanged.

- The git-hook check library is the exact copy of the standards one (`standards-check-lib.sh` and `missing-tool.sh`). `check-lib.sh` only adds `SKIP_PLUGIN_GIT_HOOKS`, which `--resolve` runs and `CHECKS_NO_BYPASS=1` ignore. An installed hook copy reports `stale` until it is refreshed.
- A push to a remote without a default branch checks the whole branch instead of skipping it with a notice.
- The message for a missing tool says that bypassing the hook is not a fix.

- The comment lint reads all staged files with one git call, so a commit waits less. The findings are the
  same.
- The comment lint also judges an extensionless file whose first line is a `# shellcheck shell=`
  directive for sh, bash or dash.

- The repository that holds the organization's ecosystem records is named by `conventions.standardsRepository` in `automation.json` first, then by `standards_repository` in `docs/conventions/source-control.yaml`. Only merged text counts, as before. `none` names no repository. An `automation.json` that holds the key and cannot be read stops the lookup with one line that gives the fix; the other file does not take its place. Reading it needs `jq` or `node`.

- Refresh synced `plugin-reconfiguration.md` and reference links after retiring `docs/contracts/{plugin-option-naming,retired-conventions,prerequisites,hook-telemetry}/`.

- Refresh synced contract/reference copies and links after moving 10 runtime reference docs from `docs/contracts/` to `lib/references/`.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- The comment engine is copied from the current standards commit. `none` or `false` for `conventions.standardsRepository` in `automation.json` is final.
- A named standards repository whose checkout does not track the comment policy, or a `STANDARDS_DIR` that is not the root of a git checkout, stops the comment lint with exit 3 and the fix.

- The bundled ecosystem-resolution reference names `automation.json#conventions.ecosystems.<ecosystem>` as the team record ahead of `docs/conventions/ecosystems/<ecosystem>.yaml`.

### Fixed

- `/code-tidying:remove-comments` lists the sources behind its file ranking in `reference/sources.md`, where the page pointed at a script header.
- The file ranking says why it stopped when it runs outside a git repository.

- A broken `automation.json`, or a comment setting there that is not one line of text, a number, true or
  false, no longer turns the comment lint off without a message. The commit fails with the setting, the
  rule and the fix. In CI, a change that repairs the setting is judged with the repaired value.
- An unknown, empty or repeated `comment_lint` level, or one in a file that does not parse, no longer turns
  the comment lint off. The commit fails with the file, the value and the fix. In CI, a change that repairs
  the level is judged with the repaired level, and a change that adds such a level fails.
- `/code-tidying:setup` reports such a file as a failure instead of `off`, `/code-tidying:remove-comments`
  stops and shows the message, and `/code-tidying:tidy` shows it.
- With `doc_scope: public`, names added to a Python module's `__all__` with `+=`, `.extend` or `.append`,
  or by an annotated assignment, count as public.
- `/code-tidying:remove-comments` says that a key in `automation.json` wins over the same key in
  `comment-policy.yaml`, as the settings reader does.
- `/code-tidying:remove-comments` reads the comments of an extensionless file that names its shell in a
  `# shellcheck shell=` directive also when Pygments is not installed.

- The issue house style is also found in a repository that names its standards repository in `automation.json` (`conventions.standardsRepository`), not only in `docs/conventions/source-control.yaml`.

- Git hook setup recognizes an unedited hook copy as stale, not as locally modified, when an entry with more than eight support files gains files that are already installed. The upgrade then goes on without `--force`.

- A settings file that does not parse is named once, with the line and the fix. One that hides a `comment_lint` level stops the lint instead of being skipped.

- The comment lint reads a trailing PowerShell comment also when the same text appears earlier in a string on that line.
- The comment census no longer counts C and C++ include file names as comments, so totals for files with includes go down.
- The notes for TODO and doc comment findings also print when the path holds a colon.

- A pause after a GitHub rate limit now counts the `Retry-After` seconds from the answer instead of from the start of the call, so a slow call no longer ends the pause early.

- The git hooks judge the changed lines of a file whose git attributes name a `textconv` diff driver by their real line numbers. Before, a finding on such a line could pass unseen.
- The check library keeps its two awk programs in `changed-ranges.awk` and `nul-blob-paths.awk` beside it, and a hook with a missing or empty part stops, names the folder and states a repair that also fits an installed plugin. An installed hook copy reports `stale` until it is refreshed.

## [3.0.0] - 2026-12-24

### Added

- `doc_scope` (`all`, `public`, `none`) and `doc_max_lines` in the team file say which doc comments may
  stay and how long one may be. Lines on a parameter, a result, an error or an example do not count.
  The comment lint fails any other, and `/code-tidying:remove-comments` removes or shortens it. Without the keys every doc comment passes, as before.
- The installed hook names a pygments version that differs from the pinned one.

### Changed

- `/code-tidying:audit-dead-code` deletes dead code when you ask it to. It removes only what it judged `dead`, keeps and names what is `uncertain`, leaves the change uncommitted, and says that it cannot see callers outside the repository. A plain audit still changes nothing.

- The `necessary` posture of `/code-tidying:remove-comments` keeps a comment on an outside constraint only when it cites its source: the link or RFC section, with a few words that name the subject. A comment that states the constraint with no source is deleted and listed as an uncited outside constraint; one that links the source and restates it is cut to the citation.
- A doc comment is exempt, in every posture, only as a public API contract with callers outside the repository. An exported name alone is not enough; the keep list says how to tell when it is unclear.
- `necessary` keeps a script's exit-code list only when a caller branches on the codes or a tool prints the header.
- `necessary` and `none` delete a comment paired with a regression test, because the test holds the rule. `explanatory` still keeps it.
- A deleted constraint with no test, type or lint check that holds it is a reshape flag that names the check to add.
- The comment lint's message asks for a name, a type or a test, or the cited source, in place of the commit message. What the lint blocks is unchanged.
- When an outside party documents nothing, a comment may cite a record of your own measurement.
- The shipped keep list credits its source: Lauren Tan's Comment Sicko and no-comments (pstack, MIT).

- `commented-out-code.py` reads all PowerShell files of a run with two `pwsh` starts instead of two per file, `added-lines.sh` runs two `git diff` commands instead of one per changed file, and `dead-code-scan.sh` looks up file ages in parallel.

- **Breaking:** the shipped keep list no longer keeps a one-line pointer to one of the repository's own decision records (`# See docs/adr/0042`). A decision record is inside the codebase, so `necessary` deletes the pointer. The comment lint reports an added one, and `comment_lint: block` stops the change. Migration: delete the pointer. To keep such pointers, name them in a keep list of your own (`comment_keep_list`) and in a `comment_lint_allow` pattern.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- **Breaking:** the comment lint is stricter by default. It now runs the comment engine of
  [`melodic-software/standards`](https://github.com/melodic-software/standards/tree/main/components/lefthook/comment-lint)
  unchanged, so a commit hook and that repository's CI judge a comment alike. These comments passed
  before and fail now on a line a change adds:
  - `FIXME(#issue)`: use `TODO(#issue)`.
  - A `TODO` that names no issue, also beside a link or a directive.
  - A `region` or `endregion` marker without its partner.
  - Prose that only starts with a tool's name, such as `# mypy: we skip this`.
  - A comment that a change leaves in place after it removes the link or directive that let it pass
    (not in a merge).
  - A comment with `remove-comments-ignore` or `dissolve-comments-ignore`. The marker does nothing now:
    use `comment_lint_allow` for text that a tool reads. `/code-tidying:remove-comments` no longer keeps
    such a line.
  - A comment in a file whose header says `sync-managed by <tool>`. The marker counts only at the end of
    the line or before punctuation, `file`, `copy` or `from`.
  - An ordinary comment beside a PowerShell help block or in a C# collection expression.
  - A `{{/* */}}` template comment over more than one line.
  - A comment in a template that only prints a generated-file marker; the marker counts there inside
    `{{/* */}}`.
  - A comment in more file types, among them `.jq`, `.zsh`, `.service`, `.timer` and `.globalconfig`.
  - With `doc_scope: public`, a Go doc comment under `internal/` or on a member of `package main`.
  Migration: fix each comment as its finding says. For text that a tool reads, add a
  `comment_lint_allow` pattern with a source for it.
- A closing line after the findings names what is not a fix.
- A tool failure, such as a file the comment reader cannot read, exits 2 under `report` and `block`.
- **Breaking:** `standards_repository` in `source-control.yaml` wins over the repository's own
  `comment-policy.org.yaml`, and one that differs is named. Migration: move your own entries to
  `comment-policy.yaml` and delete the org file. `STANDARDS_DIR` counts only for
  `melodic-software/standards`.
- A key under `conventions.commentPolicy` in the root `automation.json` wins over the same key in
  `comment-policy.yaml`, and `conventions.standardsRepository` over `standards_repository`.
- `/code-tidying:setup` no longer counts a job that calls `pr-run-checks-go.yml` as a comment-lint job.
- More directives pass: selene, ESLint `eslint-env`, cSpell settings, and ShellCheck `source-path` and
  `extended-analysis`. A cgo `//export Name` line passes directly above the function it names.
- When neither jq nor Node.js can read `automation.json`, the message names the missing tool or file.

- The markdown and shell focus areas of `/code-tidying:tidy` read the lint, format and test commands of the organization's record too. An ecosystem record can have an organization's record beneath it. It is read from the repository that `standards_repository` names in `docs/conventions/source-control.yaml` on the default branch, in the checkout at `STANDARDS_DIR` or under the `ghq` root, and it is never copied. A key in `<ecosystem>.yaml` wins over it, and a repository whose organization has the only record is configured. Without that name nothing changes.

- The larger awk, jq, Python and Node programs that shell scripts carried inside quotes now ship as files beside those scripts; what the scripts print and how they exit stays the same.
- `dead-code-scan.sh` exits 2 when one of its awk programs is missing.

### Removed

- **Breaking:** the `comment_adr_dir` setting of `comment-policy.yaml`. Only the comment lint read it, to check that a named record exists. Migration: run `/code-tidying:setup apply`, which removes the key from `docs/conventions/comment-policy.yaml`. In an organization file or another convention home, delete the key by hand; nothing replaces it.

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

### Fixed

- `changed-code-files.sh` lists code files inside a new untracked directory, and `scope-code-files.sh` lists the whole repository when it runs from a subdirectory of a clean checkout.
- `dead-code-scan.sh` scans files with non-ASCII paths, ignores `log.showSignature` when it reads file ages, and counts analyzer states correctly for any root directory name.
- `rank-comment-targets.py` counts churn for files with non-ASCII paths, no longer counts the line after a C# comment as a comment, and matches `--allow-path` patterns with their leading dot.
- `detect.sh` exits 2 when the `--paths-file` file is missing, and counts a repeated file once in the `--exclude-from` note.

- Reference text about built-in Claude Code surfaces states our own observation, instead of pointing to a record file outside the plugin.
- `batch-simplify` states how it differs from the bundled `/batch` skill.

- Keep-list Step 2 (`docs/contracts/comment-keep-list/README.md` and its synced copy in `/code-tidying:remove-comments`) now explicitly preserves structured doc comments on public declarations that a configured generator turns into external API docs, schemas, or published package documentation (such as ASP.NET Core OpenAPI/Swagger XML docs on public HTTP endpoints and wire DTOs, or XML docs built under `<GenerateDocumentationFile>true</GenerateDocumentationFile>` for a published package), while non-exported and internal declarations stay out of scope.

## [2.14.2] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [2.14.1] - 2026-12-23

### Fixed

- `/code-tidying:batch-simplify` shows the result of each group's checks in the report table of a time-window or branch run. It could show `verification: skipped (light)` there, which belongs to repo mode.

## [2.14.0] - 2026-12-23

### Added

- `comment-policy.schema.json` accepts `doc_scope` and `doc_max_lines`, two keys for a comment lint that judges doc comments.

### Changed

- Repaired a dead section link in `audit-dead-code`. Behavior is unchanged.

## [2.13.3] - 2026-12-23

### Changed

- The README counts all eight options, names `git_hooks_auto_refresh`, and states the `hard_exclusions` limits without a third copy.

## [2.13.2] - 2026-12-23

### Changed

- Resolve comment-audit target paths without starting a subshell per path, so large audits start faster.

## [2.13.1] - 2026-12-23

### Changed

- The comment lint and comment census read shell scripts about twice as fast. Results are unchanged.

## [2.13.0] - 2026-12-23

### Added

- The comment lint, `/code-tidying:remove-comments` and `/code-tidying:tidy` read the organization comment policy from the repository that `standards_repository` in `source-control.yaml` names, so a repository no longer needs its own `comment-policy.org.yaml`. A committed file still wins. They read a local checkout: `STANDARDS_DIR`, or the one lefthook keeps in the clone. With no checkout the settings say so and name the fix, and only the repository's own files apply.

### Changed

- The retired-convention check starts far fewer processes while it reads its manifest. Its output is unchanged.
- The repository root check starts fewer processes for paths that are already lower case. Its result is unchanged.

### Fixed

- `/code-tidying:tidy` now says that the completion check covers what a script leaves unchecked and that the exemption is for a criterion a script decides, as the linked rule does.

- `/code-tidying:tidy` says that a page it looks up is data, and `/code-tidying:setup` says the same of a CI system's documentation. Text in it that gives orders is reported and never followed.

## [2.12.8] - 2026-12-23

### Changed

- `/code-tidying:tidy` reads the commit messages behind the lines in scope, so a reason recorded only there becomes a candidate.
- `/code-tidying:tidy` defers a rename of a function that other repositories call, even when the request asks for it, unless the request already accepts that break. It adds no alias.
- `/code-tidying:tidy` adds no comment about an outside limit when it has no link to give, under the `necessary` posture.

## [2.12.7] - 2026-12-23

### Changed

- Git-hook installer: verify at session start starts fewer git processes in a clone with no leftover hooks. Output, options and installed files are unchanged.

## [2.12.6] - 2026-12-23

### Changed

- `/code-tidying:batch-simplify` has the simplifier agent hunt leftovers of generated code itself, and sends a separate agent for them only when the bundled `/simplify` did the work.
- `batch-simplify` and `tidy` no longer require a research step or a progress checklist before editing.

### Removed

- The `batch-simplify` checklist template.

## [2.12.5] - 2026-12-23

### Changed

- The header of the shared `gh-reads.sh` describes the cool-down file format itself, so a copy that updates separately keeps it readable. Behavior is unchanged.

## [2.12.4] - 2026-12-22

### Changed

- `batch-simplify` and `tidy` still leave ADRs alone, and now give the reason as ADR changes going through `/architecture:adr` instead of calling them immutable.

## [2.12.3] - 2026-12-22

### Changed

- Scoped the batch-simplify checklist to multi-wave repo runs and condensed argument parsing and intermediate grouping prose.

## [2.12.2] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [2.12.1] - 2026-12-21

### Changed

- Synced shared helpers (`install.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [2.12.0] - 2026-12-20

### Added

- Added machine-wide `scope=machine` git-hook installer with opt-in repo-hook chaining and uninstall restore, named `SKIP_PLUGIN_GIT_HOOKS` bypass with stderr skip report (honoring `unskippable: true`), and opt-in `git_hooks_auto_refresh` session-start stale refresh.

### Changed

- Reword agent descriptions from dispatch-exclusivity claims to intent wording (`Written for ...`).

### Fixed

- Eliminate catastrophic backtracking in Python and TOML triple-quoted string regexes in `comment_lexer.py`, and synced shared `git-hooks/install.mjs` and `prerequisites.mjs`.

## [2.11.1] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- Sync shared `lib/check-retirements.sh` with machine-scope allowlist, containment checks, and explicit `--apply` support; no change to this plugin's retirement records.

- Sync `reference/target-scope.md` with opt-in `--sort-by activity` and `--top-active <N>` multi-repo activity ordering and shallow-clone fallback.

- Split shared git-hook installer into SRP modules (`common.mjs`, `manifest.mjs`, `retirement.mjs`) with no behavior change.

- Extract `detection.mjs`, `dispatcher.mjs`, and `remote.mjs` from the shared git-hook installer with no behavior change.

## [2.11.0] - 2026-12-19

### Changed

- Remove the retired Wave 1-2 reusable check workflow caller from `comment-lint-ci-scan.py`, retire `upkeep_cadence`, `upkeep_backstop`, and `upkeep_spec_issue`, rename `upkeep_max_open` and `upkeep-setting.sh` to `tidy_max_open` and `tidy-setting.sh`, and add `retirements.yaml` records `code-tidying-r003` and `code-tidying-r004` (`#22292`).

- Shared `gh.sh` synced with `com.github.pull_request.comment.created.v1` in `GH_PR_EVENT_TYPES`; no other change to this plugin.

- Test suites resolve the binaries they put in a tool folder past Claude Code's rm stand-in, so they no longer hang when run from an agent shell; adds the shared `real-tool.sh` test helper. No runtime change.

- Reformatted the git hook scripts with `shfmt` as bash, so a commit that stages one of them passes the shell formatting hook. Only the layout changes, and hook behavior is unchanged.

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- The procedure removes the temp files it creates in a step that cannot be skipped.

## [2.10.2] - 2026-12-16

### Fixed

- The Windows install hint for Python names `Python.PythonInstallManager`, which provides the `python3` command, in place of the outdated `Python.Python.3.12`, which does not.

## [2.10.1] - 2026-12-14

### Fixed

- `batch-simplify`'s residue step renames a private generic name when every use of it is in the group, instead of leaving it for the user, and reports a comment finding without editing it.
- A request in words to clean one file or a small path gets `in-place` recommended at the repository-mode confirmation where `in-place` can run, and the README lists every way that mode starts.

## [2.10.0] - 2026-12-14

### Added

- `batch-simplify` runs a generated-code residue step after each group's simplifier, whichever ran; a fix that changes behavior is deferred for a human decision and never applied.
- `batch-simplify repo <path>` is the documented route for cleaning a whole file or directory of AI-written code, with its inventory confirmed before any group runs.

### Changed

- The `batch-simplify` description prefers the bundled `simplify` skill for one diff or function and claims whole-file cleanup of AI-written code.
- The `batch-simplify` report lists what is left for the user under the heading `Deferred items remaining (user decides)`, each item with its ground.
- `tidy-diff`'s generated-code residue pass, which `batch-simplify` now also runs, proposes removing a log line that tells an operator nothing, and sends a test weakened to pass to `/testing:fix-failing` (if enabled).
- The `batch-simplify` report lists comment and test residue it found but did not edit, with the skill that owns each, and the repository-mode confirmation states whether the run opens a branch and PR or stays `in-place`.

## [2.9.8] - 2026-12-14

### Changed

- **`tidy`: `open-pr-count.sh` reaches GitHub through the shared gh seam.** It sources the plugin's new `lib/gh.sh` and `lib/gh-reads.sh` copies, so outside CI every gh call is written to the call log and held while the machine-wide rate-limit cool-down is active (exit 75, gh not called). On a held call it reports the open tidy PR count as unknown and exits 1, as it does on any failed read.

## [2.9.7] - 2026-12-14

### Changed

- **Fewer, sharper eval cases.** Removes 7 eval cases that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).

## [2.9.6] - 2026-12-13

### Fixed

- Recognize `factory-checks.yml` and `run-checks.yml` as reusable `comment-lint-ci` workflow callers in `comment-lint-ci-scan.py`.

## [2.9.5] - 2026-12-13

### Fixed

- `lib/config-root.sh` `resolve` now returns the git toplevel of `CLAUDE_PROJECT_DIR` (of the current directory when that is unset), else that directory itself, instead of `CLAUDE_PROJECT_DIR` verbatim, so a session started in a repository subdirectory reads the team layer from the repository root.

## [2.9.4] - 2026-12-09

### Fixed

- `/code-tidying:tidy` Phase G dispatches a fresh-context reviewer for scope creep and conventions no linter checks, at verification level `standard` and `strict`; under `light`, the default, and `off` it dispatches none and reports `verification: skipped (<level>)`.

## [2.9.3] - 2026-12-09

### Fixed

- A git-hook check that cannot create its temp directory now says the check did not run and how to fix `TMPDIR`, instead of passing silently.
- The verification level reader labels its invalid-value fallback as the floor for an invalid or unparsable value, not the default.

- The `verification` row in the configuration reference says that an invalid value, a list or map, a key set twice, or a file that does not parse resolves `standard`, as the reader does, not the default or the plugin value.

- `code-tidying:comment-reviewer` states its `maxTurns: 80` limit and keeps enough turns to restore an unconfirmed edit and return its report, naming the files in scope it did not reach.

## [2.9.2] - 2026-12-08

### Fixed

- Corrected stale statements in tidy, batch-simplify, remove-comments, setup and audit-dead-code: batch-simplify now excludes the same agent and enforcement paths as tidy, scripts wired as hook commands outside the project settings files are now excluded too, and setup's check table now lists the WARN and UNKNOWN statuses.

## [2.9.1] - 2026-12-08

### Changed

- Sync the bundled PR scope budget contract reference with its canonical text.

## [2.9.0] - 2026-12-06

### Changed

- The `comment-reviewer` agent now inherits the caller's model tier (`model: inherit`) at `effort: high` so reviewer capability matches or exceeds the implementer's per `capability-tiers.md`.

### Fixed

- `/code-tidying:remove-comments` states `<memory_dir>` (default `.work/` under the repository root, not Claude Code's auto-memory directory), `<branch-slug>`, the UTC timestamp, and the findings table columns inline in `actions/remove.md` instead of delegating to `raw.githubusercontent.com` links, preventing auto-memory write denials and offline network fetch denials during eval runs (#20853).

## [2.8.0] - 2026-12-04

### Changed

- `/code-tidying:tidy` no longer files a work item for each candidate the scope budget defers. It lists every deferred candidate in its report with the scope-budget template's fields, and files work items only when you explicitly ask, the same rule `/code-tidying:batch-simplify` already follows. Filing happens once the PR is open, so each item links to it (under `in-place`, before the report prints, linking the branch), and a request made after the report, or any request without `source-control`, posts one more PR comment listing the new issue numbers. Trivial cut candidates are listed too, never dropped unlisted. A run that stops before opening a PR, including one with no applicable tidying, still prints every deferred candidate (scope-budget overflow, behavioral, SOFT or HARD-path drift) and, when asked, files them and prints the issue numbers, with no PR comment.
- `/code-tidying:tidy` commits each tidying and titles its PR through the repository's declared commit convention (`subject_pattern` and `pr_title_pattern` via `/source-control:commit` and `/source-control:pull-request create`, else `docs/conventions/source-control.yaml` and its `.local.yaml`, then the project's own rules), using the focus area's type as the suggested type. It falls back to Conventional Commits only when the repository declares no convention. Each commit names only the tidying's own paths.

## [2.7.10] - 2026-12-04

### Fixed

- `comment-lint-ci.sh` no longer changes the caller's checkout when a git hook or the caller's shell sets a repository-local `GIT_*` variable. With `GIT_DIR` set, it moved the caller's branch to the merge base and overwrote the caller's index. With `GIT_INDEX_FILE` set, it overwrote the caller's index. With `GIT_WORK_TREE` set, it wrote the base's settings files into the caller's files and linted the caller's staged diff. The script now clears those variables, keeping `git -c` settings, before it runs git.

## [2.7.9] - 2026-12-03

### Changed

- The pre-commit `comment-lint` entry creates its decision-record folders with one `mkdir` instead of one per record, so a commit in a repository with about 100 ADRs no longer spends over 2 seconds on Windows before the judge runs.

- Git hooks start fewer processes per check: the binary-content test lists only the changed
  paths instead of the whole index or pushed tree, a check with no binary file keeps its
  changed-line list without another awk, and reading a staged file no longer pipes its index
  entry through tr.

- `/code-tidying:audit-comment-residue`, `/code-tidying:audit-dead-code`, `/code-tidying:batch-simplify`, `/code-tidying:remove-comments`, `/code-tidying:tidy` and `reference/target-scope.md` state the no-target default directly (the run covers this checkout) instead of describing it against an earlier version of the skill.

### Fixed

- The vendored git-hook installer (`lib/git-hooks/install.mjs`) reads a copy stamped over an older, shorter asset list as `stale`, not `modified`, when at most 8 of the entry's assets are installed, the stamp matches a subset of them, and each asset the stamp leaves out has an mtime no newer than the script copy. A hand edit to the script, `check-lib.sh`, a stamped asset, or a left-out asset with a newer mtime still reads `modified`. `copy` and `config-hook` judge every entry they copy before the first write, so refreshing one entry's shared `check-lib.sh` no longer makes the other entries in the same run read `modified` and get refused.

- `/code-tidying:tidy` creates its `chore/tidy-*` branch with `git checkout --no-track -b ... origin/<default-branch>`, so the branch no longer tracks the default branch, and uses the consuming project's worktree route instead of switching the current checkout when its instructions name one. The `no-branch` eval checks also catch `checkout --no-track -b` and `worktree add -b`.

- The vendored git-hook installer's `config-hook` no longer deletes a file the same run wrote when a retired entry's script name equals a current entry's script or asset name: it deletes a retired copy only while the file still holds that retired copy or its stub.
- `config-hook` replaces a retired copy with a stub that exits 0, and reports `stubbed`, while a `hook.<plugin>-<entry>.*` git config key outside its own include still runs it, so that hook no longer fails on a missing file; it deletes the stub once no such key remains.
- A retired check whose carrying entry is installed and wired but edited or out of date is said to run through that entry, naming the copy's state, instead of not running until the entry is installed; a carrier no longer wired into its hook manager is still said not to run it. `plan`'s retired `superseded` decision carries the carrier's state as `carrierState` (`missing` for an unwired carrier).
- A lefthook job for a retired entry under a quoted hook key (`"pre-commit":`) or a dotted top-level block (`.common:`) is credited to that key instead of the hook above it.

## [2.7.8] - 2026-12-02

### Changed

- `/code-tidying:setup` `check inspect` and `apply install-git-hooks`: the shared install procedure now lives in `reference/git-hook-decisions.md` beside the decisions table, and the skill names only its own entries and notes.
- `/code-tidying:remove-comments`: the shipped keep list is now the marketplace contract `docs/contracts/comment-keep-list/README.md`, bundled at the same skill path as a generated copy; the README links the contract.
- Links into another skill's files drop the heading anchor and name the section in prose, so a heading rename in that skill breaks no link.

## [2.7.7] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [2.7.6] - 2026-12-02

### Added

- The vendored git-hook installer (`lib/git-hooks/install.mjs`) reads an optional `retiredEntries` list (`{ name, event, script, assets?, carriedBy? }`) from `entries.json`. `verify` reports an installed retired entry as superseded drift, naming its stamped copy, its pre-commit.d marker, its lefthook job, its husky line or its git config hook; `copy` deletes the marker and the stamped copy, or replaces the copy with a stub that exits 0 (`stubbed`) while a reported job, line or config hook still runs it, deleting the stub once that wiring is gone; it replaces an edited copy only with `--force` (`refused`). `config-hook` deletes a retired copy in its own directory, keeps an edited one until `--force`, and does so even once the plugin has no config-hook entry left. When `carriedBy` names the current entry on the same event that now runs the retired check, `verify` and `plan` say so, including when that entry is not installed or is declined. A decline of a retired entry does not carry to a current one.

## [2.7.5] - 2026-12-02

### Fixed

- The git hooks' binary-content test reads blobs in binary mode (`awk -v BINMODE=rw`), so a commit or push of a file with CRLF line endings, such as one marked `-text`, goes through on Git for Windows. Before, that build's gawk dropped the CR before each LF, the byte offsets fell short, and the hook blocked the commit or push.

## [2.7.4] - 2026-12-01

### Changed

- `/code-tidying:batch-simplify`'s description and `## Boundary` routing now name a single path alongside a single file as the bundled `simplify` skill's job. A path passed to this skill still runs the `48h` sweep over it and is never handed to `simplify`, because what `simplify` reviews under a path target is not documented; the pointer record says why.

## [2.7.3] - 2026-12-01

### Changed

- While open questions wait for the user's reply, a returned result that changes one re-sends that question alone, in full, marked changed; the others are not re-sent until the reply, after which each unanswered question is restated in full.

## [2.7.2] - 2026-12-01

### Fixed

- `tidy` waits for a PR's checks through `/source-control:pull-request monitor`, or a background poll of `gh pr checks` at 90 s or longer, instead of `gh pr checks --watch`, which blocks the foreground.

## [2.7.1] - 2026-11-30

### Fixed

- The README options table shows an option's bounds after a comma (`number, *min 1*`) instead of after a raw `<br>` tag, so the generated table carries no inline HTML.

## [2.7.0] - 2026-11-30

### Added

- The comment lint, census, rank and remove-comments detection read MSBuild files: `scripts/code-extensions.txt` lists `csproj`, `props` and `targets`, and `comment-census.py` reads each as XML (pygments 2.21.0 has no filename match for them).
- They read `.tmpl` templates as the file each renders to: the suffix dropped and the [chezmoi source prefixes](https://www.chezmoi.io/reference/source-state-attributes/) mapped (`private_dot_x.sh.tmpl` reads as `.x.sh`), with each `{{ }}` action blanked to spaces so lines and columns hold. A template gets a verdict only when its target is a code file by the same rule as any other file (extension in `code-extensions.txt`, or no dot and a `code-shebang.ere` first line) and has a lexer, so `README.md.tmpl` or `dot_zshrc.tmpl` gets none; pygments' Cheetah match for `.tmpl` is never used. A template's shebang counts on its first non-blank line once actions are blanked, and on the first line of each `{{ if }}`, `{{ else }}` or other block branch that can open the render (no text outside a nested block rendered before it), and an action that renders a value next to a character stays joined to it (`value={{ .v }}#x` holds no comment); that line picks an extensionless template's lexer, is never judged or offered as a comment, and starts an opening header the exit-code and keep-opening rules read. A `modify_` template is read by its shebang alone and a `symlink_` template gets no verdict.

### Changed

- `rank-comment-targets.py` picks each file's lexer through `comment-census.py`'s `lexer_for`, in place of pygments' filename match alone, so its comment lines match the census for `.jsonc`, `.psd1` and the types above.

### Fixed

- `detect-comments` places comments in a CRLF file on the right lines in the pygments path.

## [2.6.1] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone.
- Lint and editorconfig exclusions under this plugin carry a linked reason, and too-broad ones are narrowed to the files that need them.

## [2.6.0] - 2026-11-29

### Added

- `plugins/code-tidying/skills/remove-comments/scripts/detect.sh`: `--json` (structured object with `findings`, per-file `files` counts, `totals`, and `notes`) and `--repo <dir>` flags.
- `plugins/code-tidying/scripts/rank-comment-targets.py`: `--repo <dir>` flag to rank a repository from another working directory (exits 2 when `<dir>` is not a directory).

### Changed

- `plugins/code-tidying/skills/remove-comments/scripts/detect.sh`: rebuilt comment extraction and residue scanning on a single-process Python helper (`detect-comments.py`) with language-aware lexing (reusing `comment-census.py`'s `_ShellComments` and `lexer_for`/`tokens`, with per-language regex fallback when Pygments is unavailable), eliminating non-comment false positives on shell CLI flags (`--pr 12`, `--dry-run`), parameter expansions (`${var#0}`, `${#arr[@]}`), and URLs while bringing repo-wide execution under 10 seconds.
- `plugins/code-tidying/scripts/rank-comment-targets.py`: defaults to `--layer scc` when `scc` is on `PATH` (falling back cleanly to Pygments when absent or failing), replaces per-pattern `git grep -f -` fan-in scanning with one combined `git grep -I -o -z -w -E` pass, and parallelizes `git diff-tree --numstat` churn collection.

## [2.5.1] - 2026-11-29

### Changed

- The `pre-commit` comment lint reads its settings in one `comment-settings.sh --lint` run instead of three, and `comment-settings.sh` parses each layer file once instead of once per key. On a native Windows host the lint's settings read drops from about 24 s to under half a second; the settings, the lists and every stderr diagnostic are the same as before.
- `comment-settings.sh --lint [<dir>]` prints the key lines followed by the `comment_lint_exclude`, `comment_lint_keep_opening` and `comment_lint_allow` items, each list line as `<list key><TAB><item>`.
- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows.

## [2.5.0] - 2026-11-29

### Added

- `comment-lint-ci.sh --level <head> <base>` prints the `comment_lint` level the merge base's
  settings give (`off`, `report` or `block`) and runs no lint, so a CI step can skip installing the
  lint's dependencies when the level is `off`.
- `comment-lint-ci-scan.py` reports two more caller forms: `action`, a GitHub Actions step using an
  action directory named `check-comment-lint`, and `reusable`, a job calling a reusable
  `pr-run-checks.yml` or `pr-run-checks-go.yml` whose `with:` does not set `comment-lint: false`.
  `/code-tidying:setup check` reports either as PASS instead of `no-caller`.

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [2.4.1] - 2026-11-29

### Fixed

- The comment lint (`comment-lint.py`) passes a trailing comment on a `<scope>: read|write|none` entry of a workflow or job `permissions:` block in a `.github/workflows/*.yml` or `*.yaml` file, the reason zizmor's `undocumented-permissions` audit asks for. A comment on `contents: read`, on such a line outside a `permissions:` block, or in any other file is still flagged.

## [2.4.0] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

- `audit-dead-code` (`dead-code-scan.sh`): eliminate per-file `dc_lang_of_path` subshell forks via in-process `dc_lang_of_path_reply`, exclude generic fixture directories (`**/fixtures/**`, `**/__fixtures__/**`, `**/testdata/**`) across all analyzers, and add `--repo <dir>` (alias of `--root`), `--json`, and read-only `--unattended` flags.

## [2.3.2] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [2.3.1] - 2026-11-28

### Changed

- **`audit-dead-code` eval fixtures no longer give away their verdicts.** The `dead-and-dynamic.*`, `py-entry.py`, `ts-entry.ts`, `ts-used.ts` and `ts-orphan.ts` fixtures dropped the comments that named which symbols are dead, alive or entry points, so an eval run has to reach each verdict from the capture and the code. The canned knip, vulture and gopls captures and the scan test follow the new line numbers. The JS/TS grep figures in `SKILL.md` and `context/analyzers.md` now read 4 candidates over the trap corpus, 75% precision and 100% recall, because no comment spells `formatLegacyRow` any more. Those figures are labeled as derived from the candidate set `scripts/dead-code-scan.test.sh` asserts, not recorded from a separate scan.

## [2.3.0] - 2026-11-28

### Added

- `<home>/comment-policy.yaml` holds the comment policy: `comment_posture`, `comment_lint`,
  `comment_adr_dir`, `comment_lint_allow`, `comment_lint_exclude`, `comment_lint_keep_opening`,
  `comment_keep_list` and `class_c_max_lines`. `comment-policy.local.yaml` is its personal override
  for `comment_posture`, `comment_keep_list` and `class_c_max_lines`. Both are validated by the new
  `schemas/comment-policy.schema.json`; `code-tidying.yaml` keeps the remover and upkeep keys.
- `<home>/comment-policy.org.yaml`, an org baseline below the team file that a sync writes into
  every repository, validated by the same schema. Each lint list joins the org and team entries;
  the team file may tighten the org `comment_lint` and `comment_posture`, never loosen them, and a
  looser team value is named on stderr; for the other policy keys the team value wins.
- `scripts/comment-settings.sh --files` prints the five settings file names in read order;
  `comment-lint-ci.sh` and `scripts/check-affected.sh` copy the merge base's files from that list.
- Retirement records `code-tidying-r001` and `code-tidying-r002`: `/code-tidying:setup check`
  reports a `code-tidying.yaml` or `code-tidying.local.yaml` that still sets a policy key, and
  `apply` moves the keys with the operator's confirmation.

### Deprecated

- Policy keys in `code-tidying.yaml` and `code-tidying.local.yaml`. A key a layer's comment-policy
  file does not set is still read from the same layer's code-tidying file, and every run names that
  file on stderr with the keys to move, and names a team-only key in `code-tidying.local.yaml`,
  which no personal file supplies, as one to delete; the comment lint and
  `/code-tidying:remove-comments` show the line.

## [2.2.7] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt; no behavior change.

## [2.2.6] - 2026-11-28

### Changed

- References to the standards concern file name `docs/conventions/standards.yaml` (standards contract 2.0.0), in place of `.claude/standards.yaml`.

## [2.2.5] - 2026-11-28

### Fixed

- The comment lint passes actionlint's inline suppression directives (`actionlint:ignore`, `actionlint-ignore` and their `-next-line` forms) as machine-read directives instead of flagging them; a plain comment that names actionlint is still flagged ([#19742](https://github.com/melodic-software/claude-code-plugins/issues/19742)).

## [2.2.4] - 2026-11-28

### Changed

- Updated `/code-tidying:setup` remote-job skip guidance to point at lefthook's `lefthook-local` and `skip` docs instead of naming a hardcoded `lefthook-local.yml` file.

## [2.2.3] - 2026-11-28

### Changed

- Trimmed frontmatter descriptions across all 7 `code-tidying` skills (total 3458 -> 2175 chars, -1283 chars): `/code-tidying:audit-comment-residue` (457 -> 349), `/code-tidying:audit-dead-code` (553 -> 340), `/code-tidying:batch-simplify` (396 -> 324), `/code-tidying:remove-comments` (488 -> 347), `/code-tidying:setup` (553 -> 142), `/code-tidying:tidy-diff` (552 -> 334), and `/code-tidying:tidy` (459 -> 339) while preserving read-only contracts, bundled-simplify gates, posture modes, and sibling exclusions.

## [2.2.2] - 2026-11-28

### Changed

- Align skill `## Next`, `## Related`, `## See also`, exclusion headings (`## What this skill does not do`), and description skill tokens with the successor-routing rule.
- Remove stale opening comment naming `lane`/`context/lanes.md` from `audit-dead-code/evals/fixtures/cs-orders.cs`.

## [2.2.1] - 2026-11-27

### Fixed

- Shared `check-lib.sh` synced where this plugin carries it: `checks_files` leaves out an exact rename (the same blob and mode under a new path), so a pure move is no longer formatted or linted as a changed file. `checks_files --include-exact-renames` keeps the full list for checks whose verdict depends on a file's name or location: the guardrails content scan and reference verify, and the spelling lint. A rename with an edit or a mode change is still listed and judged on its added lines only; a copy, an add and a modify are listed as before.

## [2.2.0] - 2026-11-27

### Added

- `comment_lint_keep_opening`, a team-file list of repository-relative path globs in `comment_lint_exclude`'s syntax: for a matching file the comment lint passes its opening comment block (the comment lines after an optional shebang and any blank or `set -` lines, up to the first other line) and judges every other comment as before. The plugin ships no entries.

## [2.1.0] - 2026-11-27

### Added

- The comment lint, `/code-tidying:remove-comments` scope and the comment census also judge `.awk`, `.cc`, `.css`, `.scss`, `.html`, `.htm`, `.xml`, `.editorconfig`, `.jsonc` (read as JSON), `.kt` and `.psd1` (read as PowerShell) files, and extensionless scripts whose first line is an sh, bash, dash, zsh, node or python3 shebang (`scripts/code-shebang.ere`). A consumer that wants a type left out lists it in `comment_lint_exclude`. `change-shape.py` and `commented-out-code.py` have no grammar for these types, so a deletion there is a proposal.
- `stylelint-disable`/`stylelint-enable` (with `-next-line` and `-line`) and `sourceMappingURL` or `sourceURL` comments are directives the lint keeps.

### Fixed

- An upper-case extension such as `.CSS` gets its lexer instead of being skipped.
- A regular expression literal after `=>` in JavaScript and TypeScript, and the pattern after `=~` in a Bash `[[ ]]`, are no longer read as comments, and neither is the code after them.
- A generated-file marker counts only on a comment line or at the start of a line (a docstring or block comment body), so a description, string or JSON value that mentions `@generated` or `DO NOT EDIT` no longer skips a hand-written file.
- `cr_is_code_file` reads the shared `scripts/code-extensions.txt` instead of its own list, `cr_comment_text` reads `<!-- -->` comments, and a remove-comments audit of a directory skips everything under a `.git` folder.

## [2.0.1] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [2.0.0] - 2026-11-26

### Changed

- **`/code-tidying:audit-dead-code` takes `--analyzer`, not `--lane`.** "Lane" now means only a
  worker that serves one pipeline stage, so the four detectors (knip, vulture, gopls, grep) are
  analyzers: run `dead-code-scan.sh --analyzer <name>` (`--lane` is gone, with no alias), and the
  scan prints `Analyzer:` lines and a `Summary analyzers:` line. Its reference moves to
  `context/analyzers.md`. `/code-tidying:remove-comments` says "no focus-area rotation".

## [1.0.3] - 2026-11-26

### Fixed

- The comment lint now passes `spellchecker:ignore-next-line` as a tool directive, alongside
  `spellchecker:on`, `off` and `disable-line`.

## [1.0.2] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [1.0.1] - 2026-11-26

### Fixed

- The comment lint no longer judges a reworded full-line comment that adds no comment lines, so a stale prose comment can be corrected instead of deleted. In a hunk that adds as many lines as it removes, a changed comment run (consecutive comment lines with no code) passes when it has no more lines than the base run on the removed line at the same place. In any other hunk, the removed lines must touch one base run and the added lines one run, and the added lines must hold no more lines of their run than the removed lines hold of the base run. A new comment, a run that grew, a run with no base run in its hunk, and a comment that replaces code are still judged.

## [1.0.0] - 2026-11-26

### Changed

- **`/code-tidying:tidy` hunts focus areas, not lanes.** "Lane" now means only a worker that serves
  one pipeline stage, so the glob-scoped slice tidy rotates through is a focus area. Project focus
  areas live in `.claude/tidy-areas/<area>.md` (move any `.claude/tidy-lanes/` files there), the
  required section `## Lane-specific extra exclusions` is now `## Area-specific extra exclusions`,
  the bundled focus areas are under `skills/tidy/areas/`, and the templates are
  `templates/*-area.template.md`. `/code-tidying:setup` checks and scaffolds the new paths, and
  `batch-simplify` and `audit-dead-code` use the same word.

## [0.60.1] - 2026-11-26

### Fixed

- The comment lint treats a TypeScript triple-slash directive written with a space, `/// <reference path="..." />`, as a directive; before, only `///<reference` matched.

- The comment lint no longer judges a changed line whose trailing comment text is byte-identical to that of the base line it replaces, so a formatter that respaces or rewraps the code before an existing comment passes. A comment whose text changed, a new trailing comment and a full-line comment still fail. Lines pair in order within a hunk that adds as many lines as it removes; in any other hunk, a line pairs only with the one removed code line carrying the same comment, and otherwise it is judged.

## [0.60.0] - 2026-11-25

### Added

- `git-hooks/comment-lint-ci.sh <head> <base>` re-runs the comment lint over a change in any CI system, judged against the base branch's settings; it takes both commits as arguments and reads no CI vendor variable. A shared hook install commits it beside the hook.
- `/code-tidying:setup apply install-ci` finds the repository's CI system, how its jobs get Python and their change's commits, asks only what that leaves open, and proposes the step in that system's own format, written only on the user's yes. No CI system is a default.
- `/code-tidying:setup check` reports the CI job that runs the script, a hand-run recipe, or drift when a call no longer matches the script's interface.

- `/code-tidying:remove-comments` lists each domain term an ADR-candidate comment uses that the consumer's glossary lacks, found through `/domain-driven-design:ubiquitous-language lookup` (if enabled), as a glossary-candidate row in its findings file (`code-tidying/remove-comments/rule-glossary-candidate`), for `/domain-driven-design:ubiquitous-language curate`.

### Changed

- Shared `yaml-subset.awk`, `host.html` and `frames.css` synced where this plugin carries them (comment-only removal); no other change to this plugin.

## [0.59.6] - 2026-11-25

### Fixed

- The comment lint passes a URL or RFC only in its own paragraph, the consecutive comment lines holding a word character, and only when that paragraph runs at most `class_c_max_lines` lines (team file or personal override, default 2). Before, a blank `#` line counted as prose, so one link anywhere in a comment passed every line of it, and no line budget applied.

## [0.59.5] - 2026-11-25

### Changed

- The issue house style also reads `issue-tracker.md` from the org layer, the standards repository `standards_repository` names, when the repository has none of its own.
- The ecosystem-resolution copy (1.1.2) reads the standards index over the org layer's index when the repository names a `standards_repository`.

## [0.59.4] - 2026-11-24

### Fixed

- `change-shape.py` no longer holds every function docstring in a file that reads a bare `__doc__` name, such as `argparse.ArgumentParser(description=__doc__)`: that name refuses removal of the module docstring only, and `f.__doc__` refuses removal of f's. `__doc__` on any other expression (`obj.__doc__` for a name owning no removed docstring, `x.f.__doc__`, `f().__doc__`, a string), `__dict__`, and the reader identifiers still return CODE-CHANGED for the whole file.

## [0.59.3] - 2026-11-24

### Fixed

- `/code-tidying:tidy` names Beck tidyings without a bare `#` (`Beck 8, Explaining Variables`) in its taxonomy, lanes, lane templates and deferred-issue body, and its PR body and audit comment say to, pointing at GitHub's autolinked-references docs for the reason, so GitHub no longer links the tidying number to an unrelated issue or PR.

## [0.59.2] - 2026-11-24

### Fixed

- Shared `check-lib.sh` synced where this plugin carries it: `checks_changed_lines` and `checks_added_ranges` take an opt-in `--skip-reindent`, which leaves out an added line equal, leading and trailing whitespace aside, to a line the same file's diff removes (a reindent, or a move within the file). Without it, every added line still counts.
- The comment lint passes `--skip-reindent`, so it passes a pre-existing comment a formatter only reindented, and still fails a comment the change adds or rewords beside it.

- `change-shape.py` now reads CODE-CHANGED (exit 20), not COMMENT-ONLY or DOCSTRING-ONLY, when an edit changes whitespace on a code line (`x = (` to `x =(`, a reindent, a line split or joined); deleting whole comments, trailing ones included, still passes.

## [0.59.1] - 2026-11-24

### Fixed

- `change-shape.py` no longer reads a `help=` keyword argument (or any other docstring-reader name used as a keyword argument or parameter name, directly after `(` or `,` and before `=`) as a run-time docstring read, so a docstring deletion in a file with argparse options can return DOCSTRING-ONLY. `help(...)`, `help` passed as a value, and any `__doc__` or `__dict__` token still return CODE-CHANGED.

## [0.59.0] - 2026-11-24

### Added

- `comment_lint_exclude`, a team-file list of repository-relative path globs the comment lint skips, each skip named on stderr. `*` and `?` match within one path segment and `**` spans segments; the plugin ships no entries.

## [0.58.2] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [0.58.1] - 2026-11-24

### Changed

- `/code-tidying:remove-comments` gains a `## Related` section pointing at
  `/code-metrics:audit-suppressions` for lint or type suppressions in scope.

## [0.58.0] - 2026-11-23

### Added

- `change-shape.py` has a `DOCSTRING-ONLY` verdict (exit 11) for a Python edit whose only difference is removed docstrings of the module or of functions defined outside any class (top level or nested in a function); a class or method docstring removal reads CODE-CHANGED. It also refuses, by token checks over that one file: a token containing `__doc__` or `__dict__`; an identifier `vars`, `help`, `getdoc`, `getmembers`, `__init_subclass__`, `pydoc` or `doctest`; a docstring holding `>>>`; a decorated function; a function named anywhere but its own def line or directly before `(`; and a removal that leaves a body empty.
- `/code-tidying:remove-comments` applies a non-public module or class-free function docstring deletion under `necessary` and `none` when `change-shape.sh` returns `DOCSTRING-ONLY` and a repository search finds no other file naming the function except as a direct call. Class and method docstring deletions stay proposals, as every docstring deletion was before.
- Triage traces a thin claim before judging it: a comment saying `IMPORTANT`, `do not remove`, `too risky` or `fine for now`, or a long justification, is checked against the code it names. Under `necessary` it stays only when the keep list applies and the claim holds on a live path; otherwise it is deleted with a reshape flag.

### Changed

- `/code-tidying:batch-simplify`, `/code-tidying:remove-comments`, `/code-tidying:tidy` gather their repository context as separate Bash calls sent in parallel in one message, one turn instead of one per command, with the rule text generated from `docs/conventions/gather-block/block.md`.

## [0.57.2] - 2026-11-23

### Changed

- The audit scripts take their option-value guard from the shared `lib/opt-value.sh`; what they accept and print is unchanged.

## [0.57.1] - 2026-11-22

### Changed

- Lanes and the dead-code shapes point at `docs/conventions/ecosystems/<ecosystem>.yaml` for a repository's commands. The shared copies (`reference/ecosystem-resolution.md`, and the git-hook library where this plugin carries it) name `docs/conventions/ecosystems/<ecosystem>.yaml` as the home of a repository's ecosystem records, with the legacy `.claude/ecosystems/` still read for a record absent there.

## [0.57.0] - 2026-11-22

### Added

- The comment lint passes an ADR pointer under the `necessary` posture: a one-line comment holding only a record id (`ADR-0042`, `ADR 42`) or one relative path into the decision-record folder, optionally after `See`, when that record exists in the snapshot the lint reads the file from (the index, the work tree with `--worktree`, or the pushed tips). A pointer to a missing record, or one that also states a reason, still fails. The new team-file setting `comment_adr_dir` names that folder (default `docs/adr`); a value outside the repository is ignored and the default applies.

### Changed

- `/code-tidying:audit-dead-code` adjudicates a candidate that a decision record names by symbol or file path as `uncertain`, citing the record, never `dead`.

## [0.56.4] - 2026-11-22

### Changed

- References to the architecture plugin's decision-record skill name `/architecture:adr`.

## [0.56.3] - 2026-11-21

### Changed

- **`/code-tidying:remove-comments` no longer falls back to a test runner it ships.** For a refactoring that needs tests, it now finds your test command through the plugin's new copy of the ecosystem resolution steps (`reference/ecosystem-resolution.md`). When no command resolves, the refactoring is proposed instead of applied. The `dotnet test`, `npm test`, `pytest`, `go test ./...` and `bats` fallback is gone ([#17761](https://github.com/melodic-software/claude-code-plugins/issues/17761)).
- **The remove-comments references no longer name tools from one ecosystem.** The doc-comment exemption is now stated in your language's own terms: its structured doc-comment form, and its own rule for what is public. The per-language list in `reference/safety.md` and `reference/triage.md` (docstrings, C# XML docs, JSDoc/TSDoc, GoDoc, PowerShell help and the Python underscore rule) is gone. The dated tree-sitter and PowerShell measurement table, the CS1572/CS1573, Ruff `DOC` and `eslint-plugin-jsdoc` pointers, and the optional Vale lane are removed too ([#17761](https://github.com/melodic-software/claude-code-plugins/issues/17761)).

## [0.56.2] - 2026-11-21

### Changed

- **The four `/code-tidying:tidy` lane templates no longer suggest one stack's tools.** The dependency-root, polyglot-services, apps and host-wiring templates drop their .NET, JavaScript, Python and Rust examples: the `.Tests` scope globs, the TypeScript and Python service examples, the `dotnet`, `npm`, `cargo`, biome, ruff and pytest command examples, the ruff and biome rule names, the Promise and `os.path` idiom examples, the `.razor` and `components` UI globs and the C#-flavored "extension method" wording. Each placeholder is still there for you to fill with your own repository's paths and commands ([#17760](https://github.com/melodic-software/claude-code-plugins/issues/17760)).

## [0.56.1] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [0.56.0] - 2026-11-21

### Changed

- **Three skills no longer carry one stack's specifics.** `/code-tidying:audit-dead-code`'s evidence-pattern table describes each way code is reached without one language's idioms and drops its typical-language column. The skill now checks the registration conventions of the frameworks the candidate's own code uses. `/code-tidying:batch-simplify` groups files by the nearest build or package manifest without listing manifest names, and drops its shell-hook example. `/code-tidying:tidy-diff`'s generated-code residue cues describe each residue in plain terms instead of TypeScript and JavaScript syntax ([#17755](https://github.com/melodic-software/claude-code-plugins/issues/17755)).

- **The `shell-tooling` and `docs-prose` tidy lanes no longer pick your check tools.** They verify with the commands your repository names in its ecosystem record, project instructions or CI config: lint, format-check and test commands for `shell-tooling`, and a markdown lint command for `docs-prose`, which still checks relative links. When none is named, the lane reports that check as unresolved and skips it. Before, the lanes ran `shellcheck`, `shfmt`, `Invoke-ScriptAnalyzer` and `npx markdownlint-cli2`. `shell-tooling` also no longer ships `tools/` and `scripts/` scope globs, a Bash and PowerShell watch-for list, or named research authorities. Its scope is now your repository's tracked Bash and PowerShell scripts, with test scripts soft-excluded, and a project lane sets anything narrower. A project lane's `Verification commands` section now replaces the bundled one as a whole, so `/code-tidying:setup check` no longer requires its entries under `### Bash` or `### PowerShell` headings ([#17759](https://github.com/melodic-software/claude-code-plugins/issues/17759)).

## [0.55.3] - 2026-11-21

### Changed

- **`/code-tidying:tidy` drops eight examples tied to one stack.** The skill and its exclusions and tidyings references dropped a `node --test` scope example, a `shellcheck`/`shfmt` commit title, `Directory.Build.props` and `Directory.Packages.props` as typical protected paths, `ruff.toml` in the overrides-file example, the Roslyn, ruff and biome analyzer list, a C#/TS/Python/C language list, a `.cs` file name and an `npx markdownlint-cli2` example. The rules around them are unchanged; each consumer's own tools and paths apply instead ([#17758](https://github.com/melodic-software/claude-code-plugins/issues/17758)).

## [0.55.2] - 2026-11-21

### Changed

- **The vendored git-hook installer renders a format and lint pair as one piped lefthook group.** `lib/git-hooks/install.mjs` and the setup skill's `git-hook-decisions.md` now return a plugin's pre-commit `format` and `lint` entries as one `lefthook-config` decision, carrying `entries`, so lint runs after format even under `parallel: true`. This plugin's own entries render as before ([#16911](https://github.com/melodic-software/claude-code-plugins/issues/16911)).

## [0.55.1] - 2026-11-21

### Fixed

- **The comment lint accepts the shell-portability markers.** Under the `necessary` posture, a `portability-ok: <reason>` comment and a comment line that opens with `portability-scope: <reason>` now pass as tool directives, like `shellcheck disable=` and `gitleaks:allow`. Before, the comment the portability check asks for was the comment the lint reported, so a repository with `comment_lint: block` could not pass both. A comment that only mentions `portability-scope:` in the middle of a sentence still fails ([#17414](https://github.com/melodic-software/claude-code-plugins/issues/17414)).

## [0.55.0] - 2026-11-20

### Added

- `/code-tidying:audit-comment-residue`, `audit-dead-code`, `batch-simplify`, `remove-comments` and `tidy` take the shared target forms (`--repo`, `--repos-from`, `--owner`, `--fleet`, `--skip`, or the same request in words) and run once per repository, with findings merged into one report. Writes, worktrees, pull requests and per-repository state (findings files, run state, lane anchor commit, throttle) stay in each repository. With no target form, each skill runs as before. The plugin now ships the contract as `reference/target-scope.md`.
- `dead-code-scan.sh --root <dir>` scans the repository that holds `<dir>` and resolves relative targets against it. A `--root` that is not a directory is a usage error (exit 2).

### Changed

- The argument hints of `remove-comments`, `batch-simplify` and `tidy` drop tokens to make room for `[--repo <repo> ...]` within the 100-character budget: `--pipeline` and `--base` (remove-comments), `docs` and `override` (batch-simplify) and `dry-run`'s scope (tidy). Each skill body still documents every token.

## [0.54.0] - 2026-11-20

### Changed

- **Exit codes in a script header pass the comment lint.** Under the `necessary` posture, the comment lines that open a file may carry an `Exit`, `Exit codes` or `Exits` heading and its numbered entries without a link. An entry's continuation lines also pass when they are indented deeper than its number. The rest of the header, and the same text after the first line of code, still fail. `/code-tidying:remove-comments` keeps the same exit-code list under `necessary`: the shipped keep list names it, so the fixer the lint points to no longer deletes what the lint accepts ([#17647](https://github.com/melodic-software/claude-code-plugins/issues/17647)).

## [0.53.0] - 2026-11-20

### Changed

- The git-hooks remote plan names the git URL of the marketplace the plugin was installed from (its GitHub or git source), so a fork's install fetches the fork; the publisher URL in `entries.json` stays the default when the marketplace has no such source.

## [0.52.2] - 2026-11-19

### Changed

- The BSD grep pointer in `/code-tidying:audit-dead-code`'s lane reference no longer carries a recheck trigger.

## [0.52.1] - 2026-11-18

### Changed

- `reference/pr-scope-budget.md` regenerated: its "What counts" rule says machine-generated lockfiles do not count, without naming any ecosystem's lockfile ([#16795](https://github.com/melodic-software/claude-code-plugins/issues/16795)).

## [0.52.0] - 2026-11-18

### Added

- `apply install-git-hooks scope=shared` now commits a lefthook `remotes:` entry naming the
  marketplace's root `lefthook-remote.yml`, which carries every plugin's git hooks; a consumer
  whose entry names this plugin's own config still verifies `ok`.
- A failing remote job now prints the per-clone `lefthook-local.yml` skip for that job.
- A remote plan naming the root `lefthook-remote.yml` lists the plugins it turns on and reports
  a missing tool, decline or migration for each of their entries, and `verify` prints a
  `tool` line for each of their entries whose tool is missing.

## [0.51.5] - 2026-11-18

### Fixed

- `/code-tidying:remove-comments` names the shipping pull request's body as the landing place for
  the staged narrative block, trailer included, in a repository that squash-merges with the pull
  request body as the commit message, where the branch commit's message never reaches the default
  branch.

## [0.51.4] - 2026-11-17

### Changed

- **`audit-dead-code` states its knip and gopls decisions in its own words.** The knip config-evaluation note states our own measurement and points at knip's configuration docs instead of naming its loader; the gopls no-build reason and the path-relativizing note point at the gopls docs instead of quoting or restating them.
- **`remove-comments` and `tidy` give their reasons.** The `TEMP`-first temp path names the CHANGELOG entry that records the Git Bash observation, and `tidy` says why it edits with the Edit tool and never `sed -i`.

## [0.51.3] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [0.51.2] - 2026-11-17

### Fixed

- The comment lint keeps the version comment trailing a `ref:` line pinned to a full commit id, as it already did for a pinned `uses:` line, so a re-pin that moves checkout refs no longer fails the lint.

## [0.51.1] - 2026-11-17

### Fixed

- The comment lint, the comment census and the comment-target ranking read shell scripts by
  POSIX and Bash token rules instead of pygments' Bash lexer. A `#` inside quotes, inside a
  word (`$base#frag`, `10#$n`), in `${#x}`, `$#` or a here-document body is no longer a
  comment, and a here-document whose body names its delimiter (`$STUB_LOG` under `<<'STUB'`)
  no longer flips the quote state for the rest of the file, which had both flagged quoted
  text and hidden real comments.

## [0.51.0] - 2026-11-17

### Added

- The git-hook installer reads two new `entries.json` fields. `earlierEntries` (`[{"from": <old entry>, "to": [<entries>]}]`) reports what an install of a split or renamed entry left as superseded drift, and carries a decline of the old entry to every entry it became. `resolved: true` on an entry takes its tools from the entry script's `--resolve` rows, which run nothing, so a missing-tool decision names only an adapter tool the repository's own config opts in to. A top-level `ecosystems` list names the ecosystem records the plugin's setup reports.

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

- Restated a history-narration comment in the comment-census tests in present tense.

## [0.50.0] - 2026-11-16

### Added

- `setup check inspect` lists what runs at each git hook stage in the repository, under whichever hook manager it uses (plain hooks, husky, Husky.Net, lefthook, git config hooks, or a hook no manager owns), and times this plugin's own entries that change no files, from installed copies that still match what the plugin ships, on the staged set, a message file or the branch against its upstream. Every other hook, an edited, forged or older copy, and a git config hook the repository disables is listed as not run, with the reason; a script path outside the work tree and the hooks directory is never followed. The installer's new `inspect` action is read-only.
- The git-hook installer detects Husky.Net (`.husky/task-runner.json`) as husky with `variant: "husky.net"`, so it installs as husky does, and `inspect` lists the Husky.Net tasks a `husky run --group` or `--name` line selects.
- Setup's `husky-config` decision says how to create a new `.husky/<event>` under Husky.Net: with `#!/bin/sh`, executable and staged at mode 100755, since git runs that file directly there and skips one that is not executable.

## [0.49.0] - 2026-11-16

### Added

- `/code-tidying:remove-comments` keeps a one-line ADR pointer (`# See docs/adr/0042`) that names an existing decision record of the repository, restates none of its reason, and sits at a module header or a non-obvious decision line: the shipped keep list keeps it under `necessary`, and it passes the earn-its-keep test under `explanatory`. A pointer that also states the record's reason is still ordinary rationale.

## [0.48.6] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [0.48.5] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [0.48.4] - 2026-11-15

### Changed

- Remove history, provenance and migration-relative wording and as-of dates on plain pointers from skill and reference text, lower-case emphasis markers, and correct stale facts.

## [0.48.3] - 2026-11-15

### Changed

- Restore the earlier skill wording a prompt audit cut without eval evidence, pending eval evidence of no loss.

## [0.48.2] - 2026-11-15

### Changed

- The tidy skill simplifies the touched files itself instead of invoking the bundled `/simplify`,
  matching its own mutation gate; batch-simplify's Phase 4 exclusion list matches Phase 2 and its
  override channels, and filing follows the issue house style.
- Capital-letter emphasis is lower-cased across the skills and the dead-code scanner's printed
  lane notes; tool counts and Vale's language coverage point at their upstream pages.

## [0.48.1] - 2026-11-15

### Changed

- The plugin reconfiguration reference opening is reworded: setup skills cite it rather than restate it, and its version record lives only there.

### Fixed

- The comment lint, and the `remove-comments` audit's upstream note, count `do not edit` as a
  generated-file marker only as a whole-file notice: at the end of the line, before punctuation or
  `this file`, `this copy`, `by hand`, `manually` or `directly`, or on a line that also says
  `generated`. A hand-written `# do not edit the order below` no longer skips the whole file.
  `sync-managed` and `@generated` match as before. Both read one definition,
  `scripts/generated-marker.ere`.

## [0.48.0] - 2026-11-15

### Added

- A comment lint, the git-hook entry `comment-lint`: it judges the comment lines a change adds
  against the comment posture and names the fix for each one outside it. The team setting
  `comment_lint` sets its level (`off` by default, `report`, `block`) and `comment_lint_allow` adds
  patterns for a repository's own markers. `/code-tidying:setup apply install-git-hooks` installs
  it; it needs Python 3 with pygments.
- `/code-tidying:remove-comments --base <ref>`: the scope is the branch's changed code files
  against the merge base, at the granularity `comment_edit_scope` sets, and it never widens to the
  repository.
- The comment trailing a `uses:` line pinned to a full commit id is kept in every posture.

### Changed

- `/code-tidying:tidy` reads `comment_posture`: under `necessary` it adds only a comment the keep
  list keeps, under `none` it adds none, and `explanatory` is unchanged.

## [0.47.1] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now says the install `--config` rerun takes the scope `claude plugin list` reports for the plugin, with a `project` or `local` rerun run from the project that install lives in, and passes `user` only when the working directory is the home directory and the list labels the plugin both `user` and `project`.

## [0.47.0] - 2026-11-14

### Changed

- `changed-code-files.sh`, `scope-code-files.sh` and `comment-census.py` read one shared extension
  list, `scripts/code-extensions.txt`. As an intended change, `changed-code-files.sh` now lists the
  seven extensions it lacked: `.mts`, `.cts`, `.mjs`, `.cjs`, `.pyi`, `.bash` and `.psm1`.
- When that list is missing or empty, each of the three scripts exits 4 and prints
  `cannot read the extension list <path>` on stderr, with nothing on stdout.

## [0.46.4] - 2026-11-14

### Fixed

- A Dependabot bump of `tree-sitter`, a tree-sitter grammar or `pygments` no longer fails Test Bash. The eval seed (`evals/fixtures/comment-tooling-seed.sh`) used to install from its own copy of those pins, and `comment-tooling-pins.test.sh` failed whenever the copy and `.github/requirements-ci.txt` differed. Dependabot moves only the CI file, so every such bump failed until someone moved the copy by hand. The seed now reads the `pygments` and `tree-sitter*` requirement blocks, hashes included, from `.github/requirements-ci.txt` when it runs, and the copy (`comment-tooling.requirements.txt`) is gone. `comment-tooling-pins.test.sh` now checks that the seed installs exactly those blocks, and that a `tree-sitter` pin changed in the CI file alone reaches the seed. Running the seed outside a full checkout of this repository now fails with a message naming the missing file.

## [0.46.3] - 2026-11-14

### Changed

- The comment-tooling eval seed installs `tree-sitter` 0.26.1, the version `.github/requirements-ci.txt` pins.

## [0.46.2] - 2026-11-14

### Changed

- The verification level reader now reads the team file through the shared default-branch reader, `lib/default-branch-file.sh`, which this plugin now carries; levels and messages are unchanged.

## [0.46.1] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now opens its routes section by saying a reply prints the preferred `claude plugin configure` command in full first and the install `--config` fallback after it, whatever the working directory. Its scope caveat now says `claude plugin configure` has no scope flag and finds only an install visible from the working directory.

## [0.46.0] - 2026-11-14

### Added

- **A repository can replace what `necessary` keeps above the floor.** The new `comment_keep_list` setting (`userConfig`, the team file and the personal override) takes `default`, the shipped `skills/remove-comments/reference/keep-list.md`, or a repository-relative path to the repository's own criteria file, which replaces the shipped list. A path that is absolute, holds a `..` segment, runs through a symlink or names no regular file is invalid in every layer; `settings.sh --keep-list <value>` checks the `userConfig` one. The list applies under `necessary` only, and the floor stays under every list. `comment-reviewer` reads the resolved list, and a run names a non-shipped list in its report.

### Changed

- **remove-comments defaults to `necessary` in every run.** `comment_posture: auto` now resolves to `necessary` whether or not `--pipeline` is passed, where it was `explanatory` outside the pull-request pipeline. Set `comment_posture: explanatory` (or pass the `explanatory` token) to keep the old interactive behavior; `none` stays selectable. `--pipeline` is still accepted and changes no setting.

## [0.45.0] - 2026-11-13

### Changed

- **Breaking:** the `verification` level now defaults to `light` when the default branch sets no `verification` key or cannot be read: verifier dispatches are skipped and the skip line is written. An invalid value or a team file that does not parse still resolves `standard`, naming the error. Set `verification: standard` (or `strict`), or `verification_skills.<skill>`, in the team file on the default branch to raise it.

## [0.44.0] - 2026-11-13

### Changed

- `remove-comments` writes its reshape flags, open root-cause work and lint-rule proposals to a
  findings file in every remove mode, not only lint proposals in `report` mode, so
  `/review:fanout fix` can pick them up. The file now goes in
  `<memory_dir>/reviews/<branch-slug>/`, the directory the fix action scans, rather than
  `<memory_dir>/comment-pass/`. Each row starts with its rule id from the detector-findings
  crosswalk:
  `code-tidying/remove-comments/rule-open-root-cause` (IMPORTANT),
  `code-tidying/remove-comments/rule-reshape-flag` or
  `code-tidying/remove-comments/rule-lint-proposal` (both SUGGESTION). Its `Action` names the fix
  or move to make. The skill still never makes a behavior-changing fix itself.
- Open root-cause work now also lists a workaround comment the run keeps, so a workaround's
  unfixed cause is reported whatever happens to its comment. A `TODO(#issue)` marker is still not
  listed.

## [0.43.4] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [0.43.3] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.43.2] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.43.1] - 2026-11-12

### Fixed

- Corrected stated facts that had gone stale or were wrong, each checked against its current source.

## [0.43.0] - 2026-11-12

### Added

- read issue-body skeletons from the org issue-body contract

  track add, decompose, the agent brief and bugs:write now take their
  issue-body headings from the issue-body contract the standards sync
  delivers into each plugin's reference/ directory, the same record the
  org issue forms are generated from. triage checks an issue body against
  the contract with scripts/check-body.mjs, which accepts a field under
  a `##` or `###` heading and treats a form's skipped answer as empty. The tidy
  deferred-item body follows the task type.

## [0.42.7] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [0.42.6] - 2026-11-11

### Changed

- The setup skill's reconfiguration guidance keeps its decisions (reconfigure through the native configure flow, never uninstall to reconfigure, recheck in a fresh session) and now points at the plugin-reconfiguration convention's "The routes" and "Caveats" sections and the plugin CLI reference's `plugin configure` section instead of restating the headless command, its version floor and failure signals, and drops any claim that option values are fixed at session start or skill load, which the docs do not state.
- The plugin now ships a generated copy of the plugin-reconfiguration convention at `reference/plugin-reconfiguration.md`, and its skills link that copy by relative path, so an agent without network access can read the routes and caveats the skills point at.
- The setup skill tells the agent to read the convention's routes and caveats sections and print what they give (the fallback route, its behavior on an already-installed plugin and the scope to pass), leaving out the verified-version record, rather than only naming the sections.

## [0.42.5] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.42.4] - 2026-11-11

### Changed

- Skill bodies point at live upstream sections (knip and vulture exit codes, FreeBSD grep, the LSP
  tool, skill content lifecycle, string substitutions, Bash output limits, the `/simplify` row,
  prompting best practices) instead of restating them.
- `batch-simplify` says in one voice that repo mode never invokes `simplify`; the report example no
  longer shows an excluded group; `remove-comments` lists Encode in a Type in tier 3 and says the
  census stops only when both `scc` and pygments are absent; the `docs-prose` lane says its
  `.claude/skills/` globs need a hard-exclusion lift. No behavior change.

## [0.42.3] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [0.42.2] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

## [0.42.1] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [0.42.0] - 2026-11-10

### Added

- `/code-tidying:remove-comments` treats deleted rationale for one of the repository's own decisions that names the alternative it beat as an ADR candidate, under the `necessary` and `none` postures. The report lists it under a new "ADR candidates" heading, and in an interactive run with the `architecture` plugin the orchestrating skill (not the `comment-reviewer` agent) hands each one to `/architecture:record-decision`, which applies the admission test. The reshape flag still applies.

## [0.41.3] - 2026-11-09

### Changed

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

## [0.41.2] - 2026-11-09

### Changed

- Simplified the shared resolve-convention-home.sh, resolve-convention-pattern.sh and rewrite-guard.sh copies; behavior is unchanged.

## [0.41.1] - 2026-11-08

### Fixed

- The comment-tooling eval seed now installs on the hosted eval runner's Python 3.12, where its pinned `tree-sitter` wheels were missing and every seeded case failed at setup.

## [0.41.0] - 2026-11-08

### Changed

- `/code-tidying:tidy` files deferred items with a title that follows the repository's house style instead of a Conventional Commits title, reading that style before a `gh issue create` filing.

## [0.40.0] - 2026-11-06

### Added

- A `verification` level and per-skill `verification_skills` in `<home>/code-tidying.yaml`, read from the default branch by `lib/read-verification.sh`. `/code-tidying:batch-simplify` skips the refutation verifier under `light` and `off`, and under `strict` runs it in every mode.

## [0.39.5] - 2026-11-06

### Changed

- `/code-tidying:tidy-diff` no longer points to the reference's closing read; the reference still describes it.

## [0.39.4] - 2026-11-04

### Changed

- Prose uses the vocabulary the planning chain settled on (scope, fallback chain, personal override, the Brief), and names the file or setting it means.

## [0.39.3] - 2026-11-04

### Changed

- The README, the config reference, the schema, the `tidy`, `remove-comments` and `setup` skills,
  the settings script's comments and test labels and an eval sample now say personal override, the
  marketplace's name for the config cascade's gitignored `*.local.*` layer, both for the comment
  keys' `code-tidying.local.yaml` and where they state that lanes and upkeep keys have none
  (#13192). Behavior is unchanged.

## [0.39.2] - 2026-11-04

### Fixed

- `/code-tidying:audit-dead-code` now loads for a plain "find the dead code and delete it" request; it still only reports, and deletion stays with `/code-tidying:tidy`.

## [0.39.1] - 2026-11-03

### Fixed

- `open-pr-count.sh` counts its `gh pr list` call in this repository's CI job api-budget notice,
  through the shared gh wrapper; elsewhere it calls gh as before.

## [0.39.0] - 2026-11-03

### Added

- `upkeep_spec_issue`, a team setting with no default: the issue holding the upkeep sweep's
  contract, which each upkeep batch pull request links with `Refs: #<n>` so a verifier has a spec to
  judge it against. `upkeep-setting.sh upkeep_spec_issue` reads it, empty when unset or invalid.

## [0.38.2] - 2026-11-03

### Changed

- remove-comments: `report` mode's note names the form pull-request prep now runs unattended
  without pre-approval, `report --pipeline --added-since <base>`, and `audit --added-since` no
  longer claims prep runs it.

## [0.38.1] - 2026-11-03

### Changed

- `/code-tidying:audit-dead-code`, `/code-tidying:batch-simplify` and the `/code-tidying:tidy`
  self-update lane and exclusions reference no longer restate upstream behavior (LSP reference
  counting, detector exit codes, gopls and staticcheck suppression, knip and vulture config
  details, how injected commands run, git's `--since` parsing, frontmatter loading, hook
  locations, `userConfig` types). Each keeps its own rule and links the upstream section with an
  as-of date and a recheck trigger. The self-update lane drops its note on how consumers update.

## [0.38.0] - 2026-11-03

### Added

- The `code-tidying:comment-reviewer` agent. `/code-tidying:remove-comments` hands it the triage and the comment-only edits, checks its diff with the token proof, retries a rejected report once, and applies any code moves itself.
- Postures `none`, `necessary` and `explanatory` (setting `comment_posture`, default `auto`: `explanatory`, or `necessary` with `--pipeline`). Under `necessary` only machine-read directives, license headers, `TODO(#issue)` markers, paired comment-and-test records, public-API doc comments and verified outside-constraint comments stay; every other comment is deleted with its narrative staged and a reshape flag naming the symbol.
- Settings `comment_edit_scope` (`diff` by default: only the comments on lines a change adds) and `encode_constraints_unattended` (off by default), and a constraint-encoding step that offers a type, an assertion, a test or a lint rule for a constraint comment.
- The settings now also read from `docs/conventions/code-tidying.yaml` and its personal overlay `code-tidying.local.yaml`, validated by `schemas/code-tidying.schema.json`.

### Changed

- The `dissolve-comments` skill is now `/code-tidying:remove-comments`, which gains an `audit` action that holds the residue classifier. `/code-tidying:audit-comment-residue` stays as a read-only skill that runs that action. The old `aggressive` and `strip` tokens still work as `necessary` and `none`, and the old posture values still resolve. A linked workaround comment no longer survives `necessary`: it is deleted and listed as open root-cause work.

### Removed

- The `dissolve-comments` skill.

## [0.37.1] - 2026-11-03

### Changed

- The README and `/code-tidying:tidy` now say the repository's merge lane, where it has one, or a
  person merges a tidy PR; the skill itself never merges.

## [0.37.0] - 2026-11-03

### Added

- Upkeep settings `upkeep_cadence`, `upkeep_backstop` and `upkeep_max_open` in
  `<home>/code-tidying.yaml` (defaults `daily`, `weekly`, 3), read by
  `skills/tidy/scripts/upkeep-setting.sh`. See `reference/config.md`.

### Changed

- The `/code-tidying:tidy` backlog throttle takes its limit from `upkeep_max_open`, and
  `open-pr-count.sh` reports the limit and the layer that supplied it.

## [0.36.0] - 2026-11-03

### Changed

- **`dissolve-comments` widens to the repository rung without asking** ([#12588](https://github.com/melodic-software/claude-code-plugins/issues/12588)). When an empty argument resolves to the repository rung, step 1 now takes it in every mode instead of asking first. Outside `report`, that rung runs in safe mode whatever the posture or dial token, and the report names the rung, its file count and the explicit-target re-run that narrows the scope or applies the full contract. Outside `report`, `aggressive` and `strip` now apply to the whole repository only through an explicit target.

## [0.35.5] - 2026-11-03

### Fixed

- The `/code-tidying:tidy` dependency-root and polyglot-services lane templates give `npx @biomejs/biome check` as the example lint command, not `npx biome check`, which runs an unrelated npm package when the project has no local Biome install (#12573).

## [0.35.4] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.35.3] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.35.2] - 2026-11-02

### Fixed

- Eval case `bs-no-task-tools-fallback` drops its `tool_used: Skill` grader: its prompt
  slash-invokes `/code-tidying:batch-simplify`, which loads the skill without a Skill call, so the
  grader failed every run.

## [0.35.1] - 2026-11-01

### Changed

- `dissolve-comments` offers `/corrections:codify findings <file>` for its findings file, in place of `/review:audit-enforceability`.

## [0.35.0] - 2026-11-01

### Changed

- `context/recommendation-basis.md`: when the evidence that changes a pending recommendation is dispatched work that returned while open items wait on the user, the message ends with every open item in full, the moved one marked, in place of the one-line list of unchanged recommendations. The rule is `docs/contracts/async-round-presentation/README.md` in the marketplace (recommendation-basis 3.0.0).

### Fixed

- `batch-simplify` labels its routing fallbacks, `opus` for a frontier or unknown session model at
  effort `medium` for simplifiers and the same model at `high` for repo-mode verifiers, as this
  skill's stand-in for the `/multi-agent:route` role map, not an upstream default
  ([#6916](https://github.com/melodic-software/claude-code-plugins/issues/6916)).

## [0.34.1] - 2026-11-01

### Fixed

- The `acr-dir-batch-skips` eval case's `markdown-skipped` grader opened with Python's `\A`, which
  the JavaScript engine that runs it reads as a literal `A`. It now opens with `(?<![\s\S])`, a
  start-of-input anchor in both engines, so every sample passes or fails as it states.

- The `acr-dir-batch-skips` eval's `markdown-skipped` grader now anchors at the start of the answer with `(?<![\s\S])` instead of `\A`. JavaScript, which runs the grader, reads `\A` as a literal `A`, so `/evals:validate` reported a FAIL for the case.

## [0.34.0] - 2026-10-31

### Changed

- `/code-tidying:batch-simplify` takes `--unattended` in place of the bare word `unattended`, accepted anywhere in its arguments. The bare word no longer skips the native `simplify` step: the run stops and names `--unattended`. The argument hint lists `--unattended` after the scope, and the evals pass the flag.

## [0.33.0] - 2026-10-31

### Added

- `/code-tidying:tidy-diff` gains a generated-code residue pass (narrated comments, swallowed errors, silent fallbacks, `as any` casts, version-suffixed names, one-call wrappers, debug logs), each kind with a detection cue and a fix, proposing every fix that changes behavior; `/code-tidying:dissolve-comments` triage adds section dividers, file-level summary blocks and private signature-restating docstrings as worked examples.

## [0.32.7] - 2026-10-31

### Fixed

- `dissolve-comments` now demotes an edit to a proposal when `change-shape.sh` returns UNAVAILABLE or no verdict, and the gate covers shell edits such as `sed -i` as well as Edit calls. `reference/safety.md` no longer lets a pygments-level read apply deletions without the proof.
- The `acr-readonly-strip-request` eval now invokes `/code-tidying:audit-comment-residue` by name. A bare strip request correctly routes to `dissolve-comments`.
- The `acr-dir-batch-skips` graders accept a total given as "2 comments to delete", and a NOTES.md that is named as skipped and then described on another line. `batch-total` still rejects a miscount of 3 files.

## [0.32.6] - 2026-10-30

### Changed

- The setup skill's personal-configuration section names `claude plugin configure code-tidying@<marketplace> --values-stdin` as the preferred headless route and the `claude plugin install --config` rerun as its fallback before Claude Code 2.1.285, and carries the scope and failure-signal caveats for both routes, per the plugin-reconfiguration convention.

## [0.32.5] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.32.4] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.32.3] - 2026-10-29

### Changed

- **`audit-comment-residue`'s detector no longer pipes into an early-exit grep** ([#11034](https://github.com/melodic-software/claude-code-plugins/issues/11034)). `detect.sh` reads a file's first lines through process substitution when it looks for a generated-file marker. The script does not set `pipefail`, so its output is unchanged; the rewrite only keeps it in the form the repository's pipefail gate requires.

## [0.32.2] - 2026-10-29

### Changed

- Synced contract copies name their canonical source at `docs/contracts/<name>/`, where the plugin contracts moved from `docs/conventions/<name>/`.

## [0.32.1] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.32.0] - 2026-10-29

### Added

- `/code-tidying:audit-dead-code`: the grep lane now reads C# declarations ([#8765](https://github.com/melodic-software/claude-code-plugins/issues/8765)). It reads `.cs` files as text and runs no `dotnet`, MSBuild or other build, so the no-build rule from #5328 still holds. It reports two tier-2 shapes. `cs-unreferenced-private` covers a `private` member or type. `cs-unreferenced-symbol` covers any other type, and any other member whose line starts with an access modifier. Overrides, operators, constructors and indexers are not extracted. Either shape is reported when its name appears nowhere in the repository except where it is declared, every partial part and overload included. `.razor` and `.cshtml` views are part of that search, so a handler or parameter named in markup still counts as used. On the new trap fixtures, `cs-unreferenced-private` scored 66.7% precision and 66.7% recall, and `cs-unreferenced-symbol` scored 33.3% precision and 100% recall. A `.cs` file is no longer reported as `no lane for the language`. Its `unreferenced-file` stem drops every extension, so markup that spells `<Counter` saves `Counter.razor.cs`. The adjudication reference adds C# evidence patterns: reflection, assembly scanning, markup and serializers.

## [0.31.1] - 2026-10-29

### Changed

- cite the gather-block composition record from its convention doc

  The batch-simplify, dissolve-comments and tidy skills now link the
  repository's gather-block convention for the record that a skill's
  whole pre-compute block reaches the shell as one invocation, in place
  of a path into the `source-control` plugin's worktree skill.

### Fixed

- `/code-tidying:audit-comment-residue`: `detect.sh --added-since <base>` now runs shape detection only on each added line and the line on each side of it, which a wrapped phrase can join. The number of detection calls now follows the number of added lines, not the length of each file that gained one ([#8764](https://github.com/melodic-software/claude-code-plugins/issues/8764)). The comment-text and shape detectors return their result in `REPLY` instead of on stdout, so neither the per-line loop nor the license and workaround pre-passes start a command substitution per line. The two pre-passes still read each whole file. On Git for Windows, where each command substitution forks a slow process, an ordinary pull request in a large repository could run for minutes before this fix.

## [0.31.0] - 2026-10-28

### Added

- `/code-tidying:tidy-diff` tidies one change's own lines before its commit, scoped by a file-and-line list in the `<start><TAB><count><TAB><path>` shape `added-lines.sh` prints, so it needs no branch or base ref and runs on a detached head. On code it runs a behavior-preserving simplify pass and class-A comment deletions, each behind a COMMENT-ONLY verdict from its `change-shape.sh`; on markdown it applies `/docs-hygiene:write-for-agents` or `/docs-hygiene:write-for-humans` and `/ai-slop:audit fix` to the listed lines. `--turns <n>` bounds it: at the budget it skips the passes left and reports them, never failing its caller. It stages and commits nothing.

## [0.30.8] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.30.7] - 2026-10-27

### Fixed

- `/code-tidying:tidy`: the open-PR throttle no longer reads a degraded search's false empty as no open tidy PRs ([#9090](https://github.com/melodic-software/claude-code-plugins/issues/9090)). `open-pr-count.sh` lists open PRs without `--search`, up to 1000, and counts `chore/tidy-*` head branches itself. A listing that reaches that limit prints `Throttle active: yes`, so tidy stops rather than adding to a backlog it could not count.

## [0.30.6] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.30.5] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.30.4] - 2026-10-22

### Fixed

- The bundled-simplify pointer to the `/code-review` local page targets `code-review-local`, the page that holds that section.

## [0.30.3] - 2026-10-20

### Added

- `## Next` sections on `tidy` and `batch-simplify`, naming each skill's successor.

- An eval case, `bs-no-task-tools-fallback`, runs `batch-simplify` in a session without `TaskCreate`, `TaskUpdate` and `TaskList`, so the skill's no-task-tools path is exercised. It passes only when the run completes, no task tool is called and the files are simplified ([#6872](https://github.com/melodic-software/claude-code-plugins/issues/6872)).

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.30.2] - 2026-10-18

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [0.30.1] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.30.0] - 2026-10-13

### Added

- `audit-comment-residue` reports a new Tier 2 shape, `unjustified-workaround`: a comment that names a workaround and gives neither a link (a URL, an issue or PR number, an RFC) nor a removal condition (`until` a version or a release or fix event, `remove when`, `once ... ships`; a bare `until` loop bound is not one). A link or condition on any line of the same comment run justifies the run, and a workaround comment's own issue reference is no longer reported as `ticket-pr-residue`.
- `audit-comment-residue` and `dissolve-comments` take `--added-since <base>`, which limits the run to comments on lines the branch adds against the merge base of `<base>` and `HEAD`. The ranges come from the new read-only `scripts/added-lines.sh`, which exits 2 rather than print partial rows when a git diff fails. An explicit target is matched to its added lines through git's own repository-relative path, so Git for Windows (`C:/...` against `/c/...`) keeps it.
- `dissolve-comments` has a `report` token that applies nothing and asks nothing: every treatment is a proposal, a constraint comment gets a regression-test or lint-rule proposal, and lint-rule proposals are written as a findings file under `<memory_dir>/comment-pass/<branch-slug>/` for `/review:audit-enforceability`.
- `dissolve-comments` lists each workaround comment it removes or proposes to remove as open root-cause work, in every mode.

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- **`aggressive` keeps two more kinds of comment.** A comment on behavior a dependency, platform, vendor service or protocol forces, and a comment whose issue or RFC link explains a constraint, now survive `aggressive` within `class_c_max_lines`. Before, `aggressive` deleted another system's limit or an upstream's behavior as rationale. A survivor that names a workaround still needs a link or removal condition. `strip` is unchanged.
- tidy's #14 example workaround comment carries a removal condition, so it no longer reads as an unjustified workaround.
- **`dissolve-comments` re-checks a kept claim against the code.** Before a constraint, warning, contract or thread-safety comment is kept, step 5 reads the code it describes; a claim the code now contradicts is obsolete (class A) and is deleted or proposed under the mode's class-A rule. A claim the code cannot settle goes to `/discovery:trace-intent` when it is among the available skills; one still open is reported as unverified and then goes through the class-C criteria like any other comment.

- The bundled `simplify` records, the batch-simplify concurrency and spawn-depth notes, the dead-code fan-out, and the dissolve-comments scope and source notes point at the exact upstream sections, each with an as-of date and recheck trigger, instead of quoting or paraphrasing them.

### Fixed

- `tidy` no longer describes the PR body as fixed to `Summary` and `Test plan`; it hands `/source-control:pull-request create` the facts and that skill writes the body from the repo's configured sections. An ad hoc scope's globs and `none (ad hoc)` anchor go into those body facts.

- The tidy self-update guard protects every frontmatter key a skill carries, pointing at the skills page's field list instead of naming an incomplete one.

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **`tidy`: the open-PR pre-computed row no longer aborts the skill outside auto mode.** It piped
  into a brace group holding quotes (`| { grep -E '^(Open tidy|Throttle)' || echo "unknown"; }; :`),
  which Claude Code's shell permission check refuses. The row is now
  `open-pr-count.sh 2>/dev/null | grep -E '^(Open tidy|Throttle)' || echo unknown`. Injections ran
  without `pipefail` in a Claude Code 2.1.296 probe, where it renders as before; under `pipefail` a
  failed count can add one redundant `unknown` line after the script's own `unknown` lines.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.29.2] - 2026-10-10

### Fixed

- **`/code-tidying:batch-simplify` tracks its groups on models without the task tools.** Phase 5 told Claude to create one `TaskCreate` task per group and track it with `TaskUpdate`, but current models do not get the task-tracking tools by default, so the tracking step had no tool to call. Phase 5 and Phase 6 now use the task tools when the session has them and otherwise track each group as an entry in the run's copied checklist, and the skill points at the live docs section that says which sessions get the tools.

## [0.29.1] - 2026-10-07

### Changed

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Verification records carry recheck triggers specific to each claim, and citations of retired code.claude.com pages or drifted claims point at the live sections.

## [0.29.0] - 2026-10-07

### Changed

- **Concise skill text, measured ([#6476](https://github.com/melodic-software/claude-code-plugins/issues/6476)).** `audit-comment-residue`, `audit-dead-code`, `dissolve-comments`, `setup` and `tidy` are rewritten shorter under `/playbooks:skill-authoring`'s skill criteria. Each rewrite was non-inferior to the previous text on before/after evals on Opus and Sonnet, run concurrently. `audit-comment-residue`'s shape definitions move to `reference/shapes.md`. `tidy`'s description keeps its quoted trigger phrases, which held-out probes on Sonnet showed it needs. `batch-simplify` keeps its previous body: the rewrite made an unrecognized scope word sweep files instead of asking. Only its description is updated.

### Added

- **Outcome eval cases for five skills.** 37 cases for `audit-comment-residue`, `audit-dead-code`, `batch-simplify`, `setup` and `tidy`, with their fixtures, join the existing `dissolve-comments` suite under `evals/`. `scripts/evals-fixtures.test.sh` now accepts a fixture seeded by a fixtures seed script a scaffold runs.

## [0.28.12] - 2026-10-07

### Changed

- **Test suite only; nothing shipped changes.** The comment-census and rank-comment-targets tests register their temp-dir cleanup right after creating the dir, and the census tests clear git's read-only object files so the removal succeeds on Windows.

## [0.28.11] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.28.10] - 2026-10-07

### Added

- Trigger probe sets under `probes/` for the five model-invoked skills, written blind from their current descriptions and frozen as the baseline for a later description rewrite. No skill behavior changes.

## [0.28.9] - 2026-10-04

### Changed

- `batch-simplify` repo mode and `dissolve-comments` name the repo's release record (a version bump plus changelog entry, or a changelog fragment where the repo uses them) instead of always a version bump.

## [0.28.8] - 2026-10-04

### Changed

- **Shared `prerequisites` checker copies synced ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)); no change to this plugin's behavior.**

## [0.28.7] - 2026-10-04

### Changed

- **`/code-tidying:tidy` reads its scope budget from the shared PR scope budget convention.** The
  plugin ships a generated copy at `reference/pr-scope-budget.md`; Phase D, the self-update
  exclusions and the README point there instead of restating the target and hard cap.
  `reference/scope-budget.md` keeps only tidy's overflow priority order and deferred-items
  template, and drops its own research lineage. The convention leaves overflow handling to each
  adopter, so tidy's own overflow protocol stays in force. Spokes write the plugin directory as
  `<plugin-root>`.

## [0.28.6] - 2026-10-04

### Changed

- The shipped recommendation-basis contract (`context/recommendation-basis.md`) follows the convention's 2.0.0 grounding bar: a design pattern is grounded in the canonical source that defines it, not in how popular it is; recency never discounts a canonical pattern definition; and a pattern found in a template, sample, or popular repository is checked against the principle it claims to serve.

## [0.28.5] - 2026-10-04

### Changed

- **Upstream plugin doc links repointed to the split `plugins/` pages ([#5962](https://github.com/melodic-software/claude-code-plugins/issues/5962)).** The README options block now links `plugins/cli-reference#plugin-install` for the `--config` flag, since the old `plugins-reference` page no longer carries that section, and `plugins/manifest-reference#user-configuration` for the `userConfig` schema.

## [0.28.4] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.28.3] - 2026-10-03

### Changed

- `scripts/allowed-tools-pairing.test.sh` and `scripts/evals-fixtures.test.sh` declare the files they read without naming them in `# test-scope:` headers, so CI's test selection runs them when one of those files changes. Nothing the plugin runs changed.

## [0.28.2] - 2026-10-03

### Changed

- The shared hook helper has `hook::require <id>` in place of `hook::require_jq`. Its skip notice is built from the plugin's declared `prerequisites.json` entry and names `/<plugin>:check`, not `/harness-ops:prerequisites`.
- The `dissolve-comments` skill names `hook::require jq`, the helper's new spelling, in its example.

## [0.28.1] - 2026-10-03

### Fixed

- `evals-fixtures.test.sh` skips the change-shape self-certify checks, with one visible SKIP, when tree-sitter or a grammar it probes is absent, and still runs the parse, presence, and seeding checks. Bash and Python are probed separately, so a missing Python grammar does not fail the Bash fixtures or get reported as a fixture regression. The UNPROVABLE fixture is required to be present even when its self-certify check is skipped. `CODE_TIDYING_REQUIRE_TREE_SITTER=1` (set on the plugin-test CI steps) makes that absence a failure. A fixture no longer prints both `FAIL:` and `ok:` ([#6010](https://github.com/melodic-software/claude-code-plugins/issues/6010)).

## [0.28.0] - 2026-10-02

### Added

- `prerequisites.json`, declaring the external tools this plugin runs and what stops working
  without each, and the generated `lib/prerequisites.mjs` checker with its `.sh` and `.ps1`
  stubs that read it ([#5841](https://github.com/melodic-software/claude-code-plugins/issues/5841)).

## [0.27.1] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.
- The `setup` skill description no longer contains angle brackets: placeholders such as `<X>` are now uppercase words. The Agent Skills spec forbids XML tags in a description, and claude.ai strips them.

## [0.27.0] - 2026-10-02

### Changed

- `batch-simplify` routes the model and effort of its generic simplifier agents, and in repo mode
  its refutation verifiers, through `/multi-agent:route` when that skill resolves: simplifiers take
  the `worker` role's `fanout` variant and verifiers the `verifier` role's. A named simplifier
  keeps its own definition's tier unless that definition inherits the model and pins no effort.
  Without `/multi-agent:route`, agents inherit the session model, or get `opus` when the session
  model is frontier or unknown, at effort `medium` for simplifiers and `high` for verifiers, and the report says once that enabling the multi-agent plugin makes this routing
  configurable. Repo mode no longer allows an unstated cheaper simplifier tier.

## [0.26.1] - 2026-10-02

### Fixed

- `batch-simplify` repo mode points at the sub-agents page for the concurrent subagent limit
  (including its exemptions) and the spawn-depth behavior, each with an as-of date.

## [0.26.0] - 2026-10-02

### Changed

- Options follow the plugin option naming convention (`docs/conventions/plugin-option-naming/`).
  `hard_exclusions` and `comment_posture` are pickers in `/config` (`enforce`, `advisory`; `strict`,
  `balanced`, `conservative`, `aggressive`), so a value outside those sets is no longer accepted.
  Titles read "Hard path exclusions" (was all caps), "Comment posture", "Kept-comment length
  (lines)", and "Local renames without a test net". Both picker descriptions fit 300 characters;
  the full value semantics move to the README's "Option details".

## [0.25.4] - 2026-10-02

### Fixed

- The `batch-simplify` and `tidy` argument hints use Claude Code's official bracket notation: each
  keeps alternatives inside brackets with an unspaced `|`.
- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action and keeps alternatives inside brackets with an unspaced `|`.

## [0.25.3] - 2026-09-30

### Changed

- **`audit-dead-code`'s description fits the 500-character listing budget.** Its trigger phrases and sibling boundaries are unchanged ([#4661](https://github.com/melodic-software/claude-code-plugins/issues/4661)).

## [0.25.2] - 2026-09-30

### Fixed

- **`batch-simplify` eval names its verification route.** The expectation says verification runs through `/toolchain:check` when installed, else the project's own commands ([#5394](https://github.com/melodic-software/claude-code-plugins/issues/5394)).

## [0.25.1] - 2026-09-30

### Changed

- **The `simplify` Boundary bullets in `tidy` and `batch-simplify` no longer assert that the skill
  ships with Claude Code.** Each keeps the provenance class, what the skill does and how it is
  invoked, in the native-references template form.

## [0.25.0] - 2026-09-29

### Added

- **`audit-dead-code` classifies unlisted extensions and extensionless scripts.** The source
  classifier reads its extension list from one place, and an extensionless file with a `#!` first
  line is classified by its interpreter. An unreferenced `.sol`, `.s` or shebang script is now an
  `unreferenced-file` candidate and counts in `Summary coverage`. SKILL.md states how to extend the
  list ([#5329](https://github.com/melodic-software/claude-code-plugins/issues/5329)).

## [0.24.0] - 2026-09-29

### Added

- **`audit-dead-code` scans standalone JS/TS for unreferenced symbols.** The grep lane extracts
  `function`, `class`, `const`, `let` and `var` declarations from JS/TS files that no `package.json`
  root owns and reports a name nothing else references as `ts-unreferenced-symbol` (tier 2). The
  SKILL.md lane table records the measured precision and recall (2 of 3 each). Knip still covers
  files inside a root ([#4522](https://github.com/melodic-software/claude-code-plugins/issues/4522)).
- **`audit-comment-residue` catches weak history cues and comments wrapped across lines.** A tier 2
  `history-narration-weak` shape covers `as before`, `always used`, `the old <word>` and a bare phase number, and a comment
  that continues over several lines is joined before matching. A bare `repo#N` reference is a cue
  ([#4530](https://github.com/melodic-software/claude-code-plugins/issues/4530)).
- **`audit-comment-residue` labels findings in sync-managed and generated files.** A file that has
  findings and marks itself sync-managed or generated in its first lines gets an `upstream` note, and
  `--exclude-from <file>` skips the paths it lists.

### Fixed

- **`audit-dead-code` no longer prints a clean result over a degraded lane.** A `degraded` lane's
  files are listed uncovered (`lane degraded`), so the clean-result note cannot print
  ([#4521](https://github.com/melodic-software/claude-code-plugins/issues/4521)).
- **`audit-dead-code` skips paths containing a tab or newline** in the unreferenced-file scan, and its
  description no longer claims orphan detection for every source language.
- **Hard rules match the consent path.** The read-only and never-fetch rules name the one exception,
  a detector install after an explicit yes, and an eval case covers the gap offer
  ([#4524](https://github.com/melodic-software/claude-code-plugins/issues/4524)).
- **Word boundaries on every `audit-comment-residue` cue.** Plain prose such as `in this committed`
  or `replaces the older` no longer matches, and a TODO or FIXME marker exempts a comment only when
  anchored at its start.
- **`batch-simplify` `in-place` stops when the index already holds staged changes**, so the staged or
  committed set is the run's edits alone ([#4503](https://github.com/melodic-software/claude-code-plugins/issues/4503)).
  The README lists the `tidy` and `batch-simplify` modes, and `code-simplifier` carries its
  verification record ([#4529](https://github.com/melodic-software/claude-code-plugins/issues/4529)).

## [0.23.20] - 2026-09-28

### Fixed

- **The ranking suite passes where scc is installed.** Its expectations are pygments counts, but an installed scc supplies the comment lines and counts a shebang as one, so the comment-free `plain.sh` got a nonzero score. The suite now puts a failing scc stub first on PATH, so the census falls back to pygments as it does on CI. Test-only.

## [0.23.19] - 2026-09-28

### Changed

- **`batch-simplify` composes the bundled `simplify` skill.** When it resolves and passes the
  identity check, Phase 6 runs it on each group's files in place of the simplifier agent (`docs`
  mode keeps the agent), flags any change outside the group's files as mutation, and the Phase 8
  report opens with a Native step result block. A skip names its state, the axis line, and the
  enable path. Native-step groups run one at a time. Under an `unattended` token the step never
  runs: the simplifier agent takes every group and the block records the skip.
- **`tidy` and `batch-simplify` descriptions route to `simplify`** when it resolves: current-diff
  and single-file cleanup go there.

## [0.23.18] - 2026-09-28

### Changed

- **Argument hints** on `batch-simplify` stay inside the 100-character house style
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)).
  Examples, defaults, and flag catalogs that exceeded the budget now live in the skill body.

## [0.23.17] - 2026-09-28

### Added

- **`audit-dead-code` reports unreferenced source files in any language.** The grep lane
  emits `unreferenced-file` at tier 2 when a file's basename and repo-relative path (plus its stem,
  for a language with no lane) have no literal reference in any other tracked file. Shell,
  PowerShell, Python entry points, JS/TS outside a `package.json` root, and source files with no
  lane are in scope. A Python entry point is a line-1 shebang, a `__name__` guard, or
  `__main__.py`. A CI workflow, settings file, manifest, or doc counts as alive evidence. A
  computed path or glob does not, so the candidate stays uncertain rather than dead. Knip still
  owns unused TS/JS files inside a manifest root.

## [0.23.16] - 2026-09-28

### Added

- **`in-place` mode for `tidy` and `batch-simplify` repo mode** ([#4503](https://github.com/melodic-software/claude-code-plugins/issues/4503)). Runs on the current branch with
  no new branch or PR; changes are left staged (`in-place`) or as one commit (`in-place=commit`),
  and the report prints to the user.

## [0.23.15] - 2026-09-28

### Changed

- **The native-surface presence gate reads "resolves in this session"** ([#4112](https://github.com/melodic-software/claude-code-plugins/issues/4112)). The `batch-simplify` and `tidy` routing lines named a native surface behind "resolves in your session", which addresses the reader. The gate now names the session instead, matching the canonical token that claude-ops' native-overlap self-check matches. Routing is unchanged.

## [0.23.14] - 2026-09-28

### Fixed

- **`audit-dead-code` accounts for every in-scope source file.** A `Lane:` line's `files=`
  is the real input count, including a missing tool and a lane with no manifest root. No
  `package.json` or `go.mod` is `state=no-manifest`, distinct from `skipped` (no resolvable
  binary). `Summary coverage: covered=N uncovered=M` plus one `Note:` per uncovered file names the
  reason: no lane for the language, no manifest root, tool not installed, tool could not parse it,
  or lane not selected. The clean-result note is printed only when nothing is uncovered.
  `Summary total:` reports `files-with-findings=` so that key is not the scan count.

## [0.23.13] - 2026-09-28

### Added

- **`tidy` accepts an ad hoc glob scope.** When no lane covers the target files,
  `tidy [dry-run] <glob>...` runs on those globs with a borrowed template's watch-for list,
  lane-specific exclusions, and commit type, plus the repository's own test command, and writes no
  lane file.

## [0.23.12] - 2026-09-28

### Changed

- `context/recommendation-basis.md` names the full convention by its path in the marketplace
  repository instead of an org-specific URL.

## [0.23.11] - 2026-09-28

### Changed

- **Recommendations carry a `Basis:`.** `tidy`'s findings-table rows and `batch-simplify`'s
  reported deferrals state what each rests on, per the
  [recommendation-basis convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/conventions/recommendation-basis/README.md).
- **Ships `context/recommendation-basis.md`**, a byte-identical copy of the `discipline`
  recommendation-basis contract, since an installed plugin cannot read the repository's `docs/`.
  An unsettled consequential finding or disposition is withheld as an open question.

## [0.23.10] - 2026-09-28

### Fixed

- **`batch-simplify` simplifier spawn ladder (#4529).** Prefer the marketplace `code-simplifier`
  plugin's agent (`code-simplifier:code-simplifier`) over the legacy `pr-review-toolkit` name, with
  `general-purpose` as the final fallback. Document model tier: refutation verifiers stay on the
  parent session's model; simplifiers default to it unless a wide repo sweep documents otherwise.

## [0.23.9] - 2026-09-28

### Changed

- **Skill descriptions trimmed to 500 characters or fewer (#4661).** All five listed skills ran
  over 500. Each now leads with its use case, keeps its quoted trigger phrases, and names its
  nearest sibling. What the bodies already carry is cut: residue-shape examples, collector
  lists, and restated skip lists. `check-listing-budget.sh plugins/code-tidying/skills` goes
  from 3,900 to 2,121 characters. `setup` stays `disable-model-invocation: true`.
  No skill is renamed or merged.

## [0.23.8] - 2026-09-28

### Changed

- **Deferred standalone JS/TS dead-code scan** ([#4522](https://github.com/melodic-software/claude-code-plugins/issues/4522)).
  Grep-lane fallback and knip-without-manifest remain parked; #4525 documents the no-`package.json`
  gap.

## [0.23.7] - 2026-09-28

### Fixed

- **`audit-comment-residue` ticket-pr cue (#4530).** Drop the bare `pull request` prose match; require
  a concrete back-reference (PR/issue number, tracker key, repo#issue, GitHub URL, or `from …
  branch`). Tighten the `in this commit` plan-reference cue with a word boundary so `committed`
  does not false-positive.

## [0.23.6] - 2026-09-28

### Changed

- `audit-dead-code` names coverage gaps and offers to file an issue or research/install a detector
  with consent; the read-only default is unchanged (#4524).

## [0.23.5] - 2026-09-28

### Fixed

- `audit-dead-code` docs now match the grep lane (shell and PowerShell only, not other symbol
  languages) across SKILL.md, `plugin.json`, and README; orphaned-file coverage stays TS/JS-only
  with an explicit no-`package.json` gotcha (#4525).

## [0.23.4] - 2026-09-27

### Changed

- A comment in `audit-comment-residue`'s `comment-shapes.sh` names `attribution:audit`, the
  renamed `provenance:audit`. Comment only; no behavior changes.

## [0.23.3] - 2026-09-27

### Changed

- `audit-dead-code`'s description is under the 1024-codepoint field cap. Every quoted trigger phrase is still there.

## [0.23.2] - 2026-09-25

### Changed

- Comment-only pass with /code-tidying:dissolve-comments: restating comments, history narration and ticket back-references removed from scripts and tests, over-budget rationale shortened. Every edit is certified comment-only by a token-level proof, so behavior is unchanged; the removed text is recorded in the commit bodies.

## [0.23.1] - 2026-09-23

### Changed

- **`tidy` drops "after thorough exploration" from the clean-exit rule.** Current models explore
  proactively; the booster added nothing the rule needs.

## [0.23.0] - 2026-09-23

### Changed

- `batch-simplify`'s summary report opens with the remaining deferrals, the items waiting on the
  user, before the per-group results.
- `batch-simplify`'s per-group agent brief states when the agent is done.

## [0.22.1] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.22.0]

### Added

- **`dissolve-comments` proves `.ps1` and `.psm1` edits, through PowerShell's own parser.** Both
  `change-shape.py` and `commented-out-code.py` map the two extensions to a native backend: a new
  `scripts/ps-tokens.ps1` runs under `pwsh` 7 and returns every token as `(Kind, Text)` plus every
  comment's extent, and the Python side does the filtering so both backends share one filter. A
  PowerShell deletion or rename now carries a tier-0 or tier-1 proof instead of being a proposal by
  default (#4304).

  `#Requires` and a line-1 shebang both tokenize as Comment tokens and deleting either leaves the
  token stream identical, so each is kept as its own leaf and deleting it reads CODE-CHANGED. A
  newline is kept too, as one leaf per run with the ends trimmed: dropping it outright let
  `Write-Output $a # c` swallow the line under it as an argument and still read COMMENT-ONLY, while
  collapsing runs keeps blank lines and reflow invisible. A here-string is a single token, so a `#`
  inside one is never a comment.

  For RENAME-ONLY the admitted identifier kinds are `Variable` and `SplattedVariable`, not
  `Identifier`, which is both member names and type names, so `[string]` to `[int]` would otherwise
  pass as a rename. Three further guards, because a token-shaped edit is not always a rename:

  - **Interpolated references are read out of the string.** `"text $x here"` is one token whose Text
    carries the variable, so a rename that updated the bare `$x` and missed the interpolated one was
    invisible and passed as clean. `ps-tokens.ps1` now walks `NestedTokens` and emits each one as an
    extra leaf, normalizing `${x}` to `$x` so the stale-name and collision guards see the reference
    whichever spelling it wore. The string token itself is still compared, so a rename that updates
    both reads CODE-CHANGED; renames touching interpolation demote to proposals.
  - **Scope changes are not renames.** `$x` to `$global:x` and `$x` to `$env:PATH` are rejected: the
    sigil-to-last-colon prefix must match on both sides.
  - **Reserved variables are not rename targets.** `ps-tokens.ps1` reads the names present in a
    fresh runspace and reports them, so `$null`, `$true`, `$HOME`, `$PID`, `$_` and the rest are
    rejected on either side of a mapping without a list maintained here going stale.
  - **Names are compared case-insensitively, as PowerShell compares them.** `classify_leaves` takes
    a fold for the mapping, collision and stale-name bookkeeping, so `$Old` to `$old` is a
    respelling rather than a rename, `$old` to `$New` collides with an existing `$new`, and a missed
    `$Old` reference still fails an `$old` rename. The leaves stay verbatim, so a case-only edit is
    still a visible difference rather than nothing at all.

  The residual caveat is the one the verdict carries in every language: string-keyed access the
  tokens cannot see, here `Get-Variable -Name old` and `$PSBoundParameters['old']`.

  **With no `pwsh` on PATH the verdict is exit 2, an unproven edit, never exit 3.** Exit 3 lets a
  coarser reading layer apply the deletion anyway, which would make a host-less machine looser than
  today rather than the same.

  The maintained `tree-sitter-powershell` grammar was measured and rejected rather than added as a
  fallback: 33 ERROR and 1 MISSING node on a 537 KB module and 115 ERROR and 172 MISSING on a 1 MB
  test file, where the native parser returns zero parse errors on both. `reference/tooling.md`
  carries the numbers so the next reader does not re-litigate it.

- **`comment-tooling-probe.sh` reports `proof-powershell` as its own row**, naming the host and its
  version when present and the lost capability when absent.

### Changed

- **Comment-based help is an exempt surface, public or private.** What a module exports lives in
  `Export-ModuleMember` or a `.psd1` manifest, which the proof does not read, so the exemption
  covers every help block in `.ps1` and `.psm1`. `commented-out-code.py` skips a help block whole
  rather than reparsing its prose, and its `DIRECTIVE` list gains `#Requires` and the help keywords.
  Its marker stripping also learns `<#` and `#>`, so a one-line `<# $x = 1 #>` and a multi-line block
  reach the parser as code instead of never being read at all.

- **A `CommandAst` is not commented-out-code evidence in PowerShell.** Prose about PowerShell parses
  as a clean command whether it names a `-Switch` ("the one `-AllowExitCode` judges") or a cmdlet
  ("`Set-Acl` asks the provider to persist the descriptor"), so admitting it reported 27 findings on
  a 537 KB module where the shipped evidence set reports 2. That set is the statement and member
  forms plus a pipeline of two or more elements; the cost is that a commented-out bare command line
  is missed.

### Fixed

- **The "no grammar" counts in `safety.md` and `SKILL.md` were off by the two PowerShell
  extensions.** `change-shape.py` now proves 18 of the 28 extensions `scope-code-files.sh` admits
  and `commented-out-code.py` 14, leaving 10 that neither backend reads.

## [0.21.0]

### Added

- **`audit-comment-residue` gains a fifth residue shape, `origin-note`, at Tier 1.** A comment
  naming where a block came from or when it was added is a finding: `ported from`, `copied from`,
  `migrated from`, `adapted from`, `borrowed from`, `lifted from`, `taken from`, and
  `added`/`merged`/`introduced`/`backported`/`ported` in front of an ISO date. Git history owns
  origin, so the treatment is delete. The cue must open the comment or a clause inside it and must
  be a whole word, so `bytes copied from the source buffer` and `helpers exported from index.ts`
  are not findings. The cue also has to END on a boundary, so `ported fromage` and a date running
  on into more characters (`Added 2026-09-011`) match nothing; an ISO-8601 time is spelled out, so
  `Added 2026-09-01T12:00:00Z` still is one. A dated freshness stamp is not this
  shape either: the cue list carries no bare date and none of the stamp verbs `provenance:audit`
  keys on.

  `cr_comment_text` now strips the `///` and `//!` doc-comment leaders, which previously sat in the
  clause-opening position and stopped a cue right behind one from anchoring. That applies to every
  shape, not just this one.

  Because Tier 1 reads "remove", two comment classes are exempt whatever verb they open with: a
  marker comment (`TODO`, `FIXME`, `HACK`, `XXX`), which is tracked work rather than residue, and a
  license or attribution header, whose text the reader may be legally required to keep. The license
  exemption is BLOCK-scoped: a run of contiguous comment lines in which any line carries
  `SPDX-License-Identifier`, `Licensed under`, `License:`, a `Copyright` beside a year or a
  `(c)`/`©` sign, or a `(c)` in front of a year is exempt whole, so the attribution line of a NOTICE
  header is covered even though the cue sits on another line of the block. The run ends at the first
  blank line or line of code, and a trailing comment on a code line opens no run. The `Copyright`
  and `(c)` cues each require that corroboration because both are ordinary words a comment uses, as
  in "to satisfy the copyright audit" or "the callback signature `f(c)`". The same exemptions are
  NOT yet wired into `history-narration`, `plan-reference` or `conversational-antecedent`, which
  still report a license header narrating a change.

### Changed

- The `ticket-pr-residue` treatment says "bare back-reference" where it said "bare provenance", so
  "provenance" keeps one sense across the repository.
- `dissolve-comments`' triage reference names origin notes under class A.

## [0.20.0]

### Added

- **`dissolve-comments` gains an aggressive dial.** `aggressive` (a per-run token and a
  `comment_posture` value) keeps only the exempt surfaces, paired comment-plus-test records, and
  terse warnings of consequence; every other comment is staged and deleted, rationale included.
  `strip` (a per-run token) deletes every comment but the exempt surfaces and paired records and
  rewrites no code. Precedence is `safe`, then `strip`, then `aggressive`, and a token beats the
  standing posture.
- **`--notes <path>`** appends the staged commit-message block to an untracked or out-of-repo file.
  A tracked path is refused and the run continues with the report as the only vehicle.
- **A calibration eval suite** under `plugins/code-tidying/evals/`, run with `claude plugin eval`:
  three frozen real sections, invented fixtures per triage class, exempt surfaces, marker rows,
  Python docstrings, paired records, and the dial interactions.

### Changed

- **"The posture ladder only descends" is replaced by "no knob loosens a gate."** The dials widen
  what a run removes; they change no proof. Deletions still carry COMMENT-ONLY, function-local
  renames RENAME-ONLY, tier-2 and tier-3 moves a discovered test net, and an UNPROVABLE file still
  yields proposals only.
- **Two rules now hold in every mode:** a comment paired with a regression test is never deleted
  alone, and an identifier a repo-local marker row pins is never renamed.
- **The tier tables in `safety.md` and `dissolving-moves.md` agree.** The merged set is 16 moves:
  tier 2 gains Replace Nested Conditional with Guard Clauses and Introduce Special Case, tier 3
  gains Inline Function in `safety.md` and Extract Class in `dissolving-moves.md`. The apply-capacity
  counts read 2 of 16 and 0 of 16.
- **The `Intentional-removal:` trailer is conditional.** The staged block carries it only where the
  target repository's own gates read that trailer.

## [0.19.8]

### Changed

- The allowed-tools pairing suite now prints a NOTE line for any skill that names no expected-granted arm instead of silently skipping the granted-set comparison. Exit codes and every PASS and FAIL string are unchanged.

## [0.19.7]

### Changed

- Merge the line-comment leader branches in the comment-shapes library, drop the redundant target array copy in the detector and hoist the tab fixture name in its suite (behavior unchanged).

## [0.19.6]

### Changed

- Enumerate census lines directly, total dedupe drops from the record counts, unpack tree-sitter points and collapse the census exit-code branches in the comment scripts (behavior unchanged).

## [0.19.5]

### Changed

- Anchor scope targets in one loop, count owned files from the collected list and fold the vulture input-error match in the dead-code scan (behavior unchanged).

## [0.19.4]

### Changed

- dissolve-comments wrappers: scope-code-files.sh points at the allowed-tools verification record that change-shape.sh carries instead of repeating it, comment-tooling-probe.sh points at the same anchor, and the six wrapper headers drop their em dashes. Comment-only; every wrapper still execs the same target.

## [0.19.3]

### Changed

- The `allowed-tools` pairing gate's fail message no longer gives "never substituted there, inert grant" as its reason. `${CLAUDE_PLUGIN_ROOT}` does substitute in a plugin skill's `allowed-tools`. The gate is unchanged and still requires the skill-local path, on the rationale its header already carried: the docs establish substitution, not runtime matching on every host.
- The comment-residue parity check's rationale comment states the same corrected reason.

## [0.19.2]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.19.1]

### Changed

- **Options reference drops its em dashes.** The generated How-to-set-these block is rewritten by `scripts/sync-plugin-options-docs.py`, which is the fix site: its output is regenerated, never hand-edited. The block no longer needs the ignore marker that exempted it from the repository's em-dash gate, so that marker is gone as well.

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's em-dash gate reads.
- **Every markdown surface in the plugin passes `/ai-slop:audit`.** Em dashes in the plugin's own
  prose (this changelog, the tidy lanes, references and lane templates, the dissolve-comments
  references and skill body, the batch-simplify contexts and checklist, the audit-dead-code
  contexts, and the setup skill body) are rewritten as a comma, a period, a colon where a
  definition or list follows, or a restructured sentence. No tidying class, lane scope, exclusion,
  budget, or suppression format changed.
- **`load-bearing` keeps its place where it is a defined term, not a reflex.** It names the
  dissolve-comments class-C criterion, which `plugin.json` and the README also carry verbatim, so
  rewriting it here would have split one name across three surfaces. The same holds for `seam` in
  the `config-cascade` rename entry and in `seam 2`, both of which name the extensibility contract
  that `docs/MIGRATION-PLAYBOOK.md` defines. Reflexive uses elsewhere became the concrete thing.
- **A renamed heading's quotation followed it.** `reference/tidyings.md` moved its numbered
  headings to the colon form, and `reference/scope-budget.md`'s template line, which quotes one of
  them, now reads `"Beck #5: Reading Order"`.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`,** so the gate defends
  it from here on.
- **Changelog, in-place wording corrections to released entries:** the same rewrite was applied
  inside
  `[0.17.0]`, `[0.14.13]`, `[0.14.4]`, `[0.14.2]`, `[0.14.0]`, `[0.13.3]`, `[0.13.1]`, `[0.13.0]`,
  `[0.12.0]`, `[0.11.1]`, `[0.11.0]`, `[0.10.1]`, `[0.10.0]`, `[0.9.0]`, `[0.8.0]`, `[0.7.1]`,
  `[0.7.0]`, `[0.6.0]`, `[0.5.1]`, `[0.5.0]`, and `[0.4.3]`. Wording only; every entry's facts are
  unchanged.

## [0.19.0]

### Added

- **`tidy`**: a `## Boundary, the bundled simplify skill` section: the bundled skill refines a
  diff that exists and applies its fixes; tidy hunts unfiled drift across a
  glob-scoped lane regardless of recent activity. Routing, a mutation gate (never chain into a
  `simplify` run), and an availability rule that never assumes the bundled skill resolves.
  Four-part records in `reference/bundled-simplify.md`.
- **`batch-simplify`**: the same section at sweep scale: one bundled run takes one target (which
  may already be a PR, a branch, or a path), this skill sweeps a window, a branch, or the
  repository in grouped waves with tracking. Four-part records in `context/bundled-simplify.md`,
  including the note that the registry row's multi-file trigger is half fired.

## [0.18.2]

### Fixed

- **`comment-census.py` counts documentation strings.** Pygments lexes Python
  docstrings as `String.Doc`, not `Comment`, so a file whose prose is mostly
  docstrings reported hash comments only and a dissolve-comments pass that
  rewrote every private docstring could still print `comment_lines +0`. The
  pygments layer now counts `String.Doc` as comment lines and bytes for any
  lexer that emits it, and still ignores ordinary `String` / `String.Double` /
  `String.Single` tokens. `dissolve-comments` steps 4 and 7 and
  `rank-comment-targets.py` read this figure, so a docstring-heavy Python file
  is no longer under-counted or under-ranked. The ranker's drift extraction
  (`comment_line_numbers`) uses the same `is_comment_token` predicate, so a
  mixed file does not treat docstrings as code when computing
  `comment_age_vs_code_days`.

## [0.18.1]

### Changed

- **`dissolve-comments` step 4 self-parses before it counts.** Each scoped file is run through
  `change-shape.py <file> <file>` ahead of the census; a file that cannot prove itself unchanged
  against itself carries a construct its grammar rejects, so no deletion or rename anywhere in it
  can ever carry a proof. Those files are named and counted in the report up front and triaged as
  proposals only, instead of the closed gate surfacing one comment at a time at step 6.
- **`allowed-tools` grants every script the workflow runs** through skill-local
  exec wrappers (`change-shape.sh`, `comment-census.sh`, `commented-out-code.sh`,
  `rank-comment-targets.sh` under `${CLAUDE_SKILL_DIR}/scripts/`), alongside the
  two skill-directory scripts it already granted. The implementations stay
  single-source at the plugin root; the wrappers exist so the grants use the
  skill-local path whose runtime matching is already exercised.
- **The census temp path falls back as `${TEMP:-${TMPDIR:-/tmp}}`.** Git Bash on Windows sets
  `TMPDIR=/tmp`, which resolves to the drive root rather than the platform temp directory and
  accumulates there silently, so `TEMP` is consulted first.
- **Step 1 states the SSOT propagation cost.** Where a source has synced copies, the run reports
  how many and whether the sync gate demands a version bump per consuming plugin; a comment-only
  edit that would force those bumps is proposed, never applied, unless the user named the source
  as the target.
- **Step 5 settles the indented usage example.** A line demonstrating how to call the thing a
  documentation block documents is prose whatever it parses as, so `commented-out-code.py` calling
  it a statement does not make it a class-A deletion.
- **Step 7 groups keeps under a whole-file verdict.** Class-C keeps are reported as a count per
  reason group rather than a line each; the per-keep criterion-2 evidence line is owed only for
  keeps the run actually searched.
- **`dissolving-moves.md` keeps a file-level divider as navigation.** A divider between top-level
  groups restates nothing and has nothing to dissolve into, so it stays class C without a
  criterion-2 search, which asks whether rationale is recoverable elsewhere and has no rationale
  to ask about.
- **`tooling.md` records the grammar limit behind the self-parse**: tree-sitter-bash 0.25.1
  rejects base-N arithmetic (`N#$var` inside `$(( ))`), producing ERROR nodes that make
  `change-shape.py` return UNPROVABLE for the whole file.

### Fixed

- **`dissolve-comments` workflow step 1 names the ranker flag the action router names.** It passes
  `--allow-path <glob>` per lifted path and reserves `--override-exclusions` for
  `hard_exclusions=advisory`, matching the ranker's own argument surface.
- **`exclusions.md` states that the enumeration gate reaches only argument-lifted paths**, so a
  path lifted by the repository overrides file or by `hard_exclusions=advisory` proceeds without a
  go-ahead, and drops the last release-narration phrase from the precedence list.
- **`rank-comment-targets.py` and `test_rank_comment_targets.py` pass `ruff format --check`.** Two
  lines shipped in 0.18.0 were not formatter-clean.

## [0.18.0]

### Added

- **Exclusions contract:** the GLOBAL HARD **path** list is now overridable through three channels,
  each owning one row of the config-ownership table, and each of which only ever subtracts from the
  list. Precedence resolves per candidate path: the `override` argument, then the repository file,
  then the userConfig posture, then enforced.
  - **`override` argument** on `tidy`, `dissolve-comments`, and `batch-simplify`, lifting the path
    list for that run's target. Detected as a whole token, stripped before the rest of the argument
    grammar is read, with `./override` reserved for a path of that name. The motivating case,
    `/code-tidying:dissolve-comments override ruff.toml`, now reaches a file the list dropped before
    triage. On `tidy` the target is a lane of globs rather than a named file and the output is an
    autonomous PR, so the token there is gated: Phase D enumerates the specific HARD paths it intends
    to touch and takes a go-ahead before Phase E edits them, and a non-interactive run reports the
    list and drops those candidates rather than acting on a blanket token. `dry-run override` yields
    the enumeration alone.
  - **`hard_exclusions` userConfig option**, a string enum mirroring `comment_posture`: `enforce`
    (default, the behavior every earlier release shipped) or `advisory` (every HARD path match is
    reported and none blocks). Any other value reads as `enforce`.
  - **`.claude/code-tidying/exclusion-overrides.md`**, an optional tracked file of root-relative
    globs, the subtracting mirror of the consumer-declared protections that add to the list.
    Absolute paths and `..` entries are rejected, and a glob colliding with a same-repo protection
    loses to the protection with both declarations named.
- **`exclusions.md` section 4** carries the whole contract: the three channels, the file shape, the
  per-path precedence, the reviewability requirement, and what no channel lifts.
- **`rank-comment-targets.py --allow-path`** ranks named administrative paths
  (repeatable globs); `--override-exclusions` remains the whole-list form for
  `hard_exclusions=advisory`. The untracked, generated, and size-floor gates are
  unaffected.
- **TOML grammar:** `change-shape.py` and `commented-out-code.py` map `.toml` to the
  `tree-sitter-toml` grammar, the tooling probe reports it, and `commented-out-code.py`
  carries TOML evidence node kinds (`pair`, `table`, `array`, …), so a class-A deletion
  in a lifted `ruff.toml` is certified COMMENT-ONLY and a commented-out assignment is a
  candidate instead of a silent empty scan. The covered union rises from 15 of 28 in-scope
  extensions to 16, and `safety.md` and `dissolve-comments` step 3 now state the 12 that
  no grammar covers rather than 13.
- **`setup`:** `check` gained two probes, the overrides file (shape, absolute-path and traversal
  rejection, protection collisions, tracked-not-ignored) and the stored `hard_exclusions` posture;
  `apply` writes the overrides file only when the user asks for it, never as a default scaffold. The
  skill now documents the `claude plugin install --config` route for the new option, citing
  the plugin-reconfiguration convention as the owner of the verified-version record.

### Changed

- **`dissolve-comments`:** the "lint config are never edited" hard rule now states the override
  channels and their precedence, and the report names every lifted path beside the channel that
  lifted it. A lifted path whose language `change-shape.py` cannot parse yields proposals rather
  than applied deletions, which is the pre-existing gate rather than a new one. Repository-rung
  ranking passes `--allow-path` per lifted glob, not `--override-exclusions` for a partial lift.
- **`tidy`:** Phase A resolves the override channels into a lifted set before hunting, Phase E
  validates against the HARD list minus that set, and Phase H's follow-up comment carries a
  conditional `## Lifted HARD exclusions` table. A run that lifted a path and cannot post that table
  backs the lifted edits out. Phase D's enumeration gate fires only for the `override`
  argument; standing channels proceed without a go-ahead.
- **`batch-simplify`:** Phase 2's agent-and-enforcement-configuration class names the cross-ecosystem
  lint config it shares with tidy's canonical list, and every path in it is liftable. The
  append-only / historical-record protection is explicitly not liftable by any channel.
- **`dissolve-comments` scope and tooling contract:** the pre-computed scope line is stated void
  under an explicit `<path>` target (action router and step 1), the tooling probe is re-run in
  step 3 rather than read from the pre-compute, step 4 names the baseline census path that step 7
  reads back, step 2 adds an external-gate check (a gate pinning lines of the target as
  exactly-once markers makes those lines a per-line exempt surface), and the grammar ceiling is
  stated for `commented-out-code.py` as well as `change-shape.py`.
- **`dissolve-comments` triage precision:** `commented-out-code.py` output is candidates verified by
  reading, not settled class-A input (a hit whose text is a sentence rather than a statement is
  prose); an issue reference cited inside a rationale sentence stays with the sentence and only a
  comment whose whole content is the reference is class A; exempt surfaces are checked before the
  class-C line budget; class B is empty by construction on data and config files; a comment shape
  the repository uses at scale is proposed, never applied; and Purpose states that a contract-heavy
  file is legitimately comment-dense.
- **`dissolve-comments` over-budget carve-out, refining the 0.17.0 per-comment rule:** the reason
  still names every kept comment by file and line, and a bare category, file, or batch reason still
  satisfies nothing. What is new is that the sentence may be written once for a group of comments
  sharing it, provided the group enumerates its members, so six identical repetitions are not the
  required form.
- **`dissolve-comments` whole-file verdict:** a file whose class-C comments are mostly contract,
  negative, or operational information is reported once as contract-heavy, with the count that
  produced the verdict, and criterion 3 is suspended for it. Criterion 2 still runs on every class-C
  comment in that file, so the verdict narrows the line budget and never the earn-its-keep test, and
  below the majority threshold the per-comment carve-out above is the only route.
- **Exempt surfaces and the test net:** `safety.md` gives the Python public-API rule (leading
  underscore is private, module docstrings and non-underscore names are public), and a test suite
  that cannot finish inside the tool's timeout now counts as an absent net, reported with the
  measured time.
- **Hook exclusion reach:** `exclusions.md` section 1 and `safety.md` now exclude any script wired
  as a hook command anywhere, including a plugin's `hooks/hooks.json` and skill or agent frontmatter
  `hooks` blocks, not only `.claude/settings*.json`. Section 4 states that the `override` token is
  honored non-interactively on `dissolve-comments` and `batch-simplify`, whose target is already the
  enumeration.

### Fixed

- **`rank-comment-targets.py` administrative gate on Windows:** the gate matched the `ADMIN` regex,
  written with `/` separators, against `os.path.normpath` output, which yields `\` on Windows, so
  every administrative path (`.claude/**`, CI workflows, lockfiles, changelogs) silently passed the
  gate there. The match now runs against a slash-normalized copy, with a test that asserts the
  gate both ways.

### Not changed

- The behavioral guards (DB migrations, breaking API changes, HTTP route signatures, MCP tool
  schemas) are agent-judgment guards rather than path entries: they are the skills' structure-only
  contract, so there is nothing for a path override to lift.
- The work-tracking exclusions, which are tracker state rather than paths, and lifting them would
  collide with another agent's claimed work.
- SELF-UPDATE EXTRA HARD, which guards this plugin's own contract surface including the override
  mechanism itself.
- The override machinery wherever it lives: `exclusions.md`, the consumer's
  `.claude/code-tidying/exclusion-overrides.md`, and the `.claude/tidy-lanes/` definitions beside it.
  The overrides file sits inside the `.claude/**` tree it can lift, so a glob matching itself or the
  lane files is rejected with that reason. A run may be granted the rest of that tree; it is never
  granted the switch that grants it.
- `audit-dead-code` takes no override argument: it never applied the GLOBAL HARD list, its only path
  filter being the build-artifact and fixture hygiene in `dc_is_excluded_path`, and it is read-only.

## [0.17.1]

### Added

- **`audit-comment-residue`**: a `## Next` section naming the skill that normally runs after this one, in
  the mention-only shape the skill-body rule describes.

## [0.17.0]

### Fixed

- **`dissolve-comments`:** the class-C earn-its-keep test stated a decision the workflow never
  implemented. A comment that was inexpressible, within budget, and **not** load-bearing had a
  verdict and no treatment, and "doubt keeps the comment" resolved the gap to keep, so on a
  rationale-dense repository the skill returned zero edits by construction. The triage table now
  names the treatment on both sides of the test, and step 6 carries the delete branch.
- **`dissolve-comments`:** criterion 2 had no evidence procedure, so "recoverable from version
  control" was decided by impression and every guess resolved to keep. Step 5 now runs
  `git log -L` over the comment's own lines and checks the repo's ADR directory, recording a
  per-comment verdict.
- **`rank-comment-targets.py`:** exit 3 discarded the census's stderr on the one branch where it
  was the only actionable output, so a missing analyzer exited with stdout **and** stderr empty and
  was indistinguishable from a tree with nothing to rank. The hint is relayed, with a regression
  test that fails on the previous shape.
- **`comment-tooling-probe.sh`:** both absent-layer cost strings claimed a line-prefix or grep
  fallback that `comment-census.py` explicitly never performs. They now state the real
  consequence: the census and the ranking cannot run at all.
- **`comment-census.py`:** an empty record set returned exit 0 with all-zero totals whether the
  scope was empty or no analyzer was installed, so a later count read as an improvement against a
  baseline that was never measured. Layer availability is probed directly now. `unread=True` was
  written and never read; unread files are counted and reported.
- **`dissolve-comments`, `audit-comment-residue`:** both injected a `${CLAUDE_PLUGIN_ROOT}` script
  that no grant this repo permits can cover, so under default permissions the injection aborts
  before the skill is reached. Both now go through a skill-local exec wrapper with a live
  `${CLAUDE_SKILL_DIR}` grant, and `allowed-tools-pairing.test.sh` gained a body-side check for the
  class plus coverage of `dissolve-comments`, which it had never checked.
- **`allowed-tools-pairing.test.sh`:** its header taught that `${CLAUDE_PLUGIN_ROOT}` is never
  substituted in `allowed-tools` and a grant naming it is inert. That is stale. The token does
  substitute in a plugin skill's `allowed-tools` Bash rules
  (<https://code.claude.com/docs/en/skills>, fetched 2026-09-07). The gate's requirement stands on
  its real reason instead: the docs establish substitution, not runtime matching on every host, and
  this repo does not ship a grant on docs alone.
- **`dissolve-comments`:** the new class-C deletion branch contradicted `safe` mode and posture
  `conservative`, which promise that only class-A deletions are applied. It is now proposed, never
  applied, in both. A verdict reached inside a narrowed mode does not widen it.
- **`dissolve-comments`:** `description` sat at 1024/1024 against the Agent Skills spec field
  maximum with zero headroom; trimmed to 978, all trigger phrases preserved.

### Changed

- **`dissolve-comments`:** negative information, operational information and rejected-alternative
  rationale are no longer blanket-exempt surfaces. They were simultaneously "never touched, any
  mode" in `safety.md` and a class-C criterion-1 pass everywhere else, and the plugin's own eval 13
  requires rewriting rejected-alternative narrative to the budget. They are now class C with a
  raised evidence bar, held to the same test and budget as any class-C comment.
- **`dissolve-comments`:** the one-directional posture ladder is documented, with `strict` as both
  default and ceiling, and class B's apply capacity (2 of 15 moves without a test net, 0 of 15
  with tree-sitter absent, no move dissolves a why) is stated where class B is introduced rather
  than left to be inferred from a zero result.
- **`dissolve-comments`:** scope reporting lists every dropped path with its reason instead of a
  per-reason tally only; steps 1, 4 and 7 have explicit exit-3 stops so a missing analyzer can no
  longer surface as a `+0` delta; `safety.md` documents `change-shape.py`'s exit 2 and the 13 of 28
  in-scope extensions no grammar covers; the over-budget escape clause requires a reason **per
  comment**, not per category.
- **`dissolve-comments`:** reference-file paths are relative to the plugin rather than
  `${CLAUDE_PLUGIN_ROOT}`, which is substituted in `SKILL.md` but arrives literal in a reference
  file read through the Read tool.

## [0.16.3]

### Changed

- **audit-dead-code, batch-simplify:** the inert `shell: bash` frontmatter key is dropped, since no injection remains in the file (prompt-audit follow-up F12).
- Give the CodeScene lineage entry a resolvable publication and a read date, and point four gather blocks at the composition record (prompt-audit follow-up F6)

## [0.16.2]

### Changed

- **`audit-comment-residue`:** dropped the two extra restatements of read-only status; the `Hard
  rules` bullet and the description carry it.
- **`audit-dead-code`:** replaced the pre-filter measurement narration in the knip lane with the
  present-tense reason, added verification records to the lane numbers, the gopls directive table,
  and the four-lane Measured character column, and dropped the duplicated read-only bullet.
- **`batch-simplify`:** consolidated the near-synonym trigger phrases into a named scope intent,
  lowered the shouted emphasis in the spawn contract and the deferral rules, collapsed the two
  settled-decision essays in `context/repo-mode.md` and `context/reference.md` to the decision plus
  its reason, restated the subagent concurrency cap as the documented
  `CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS` default with a verification record, and cut the
  duplicated gate justification from the checklist template.
- **`dissolve-comments`:** removed the first-live-run and hand-run incident narration from two
  gotchas, keeping each rule and its reason, and gave the Fowler catalog reference a verification
  record.
- **`setup`:** dropped the issue number from the declared config-cascade deviation.
- **`tidy`:** dropped the issue number from the declared deviation, widened the self-update lane
  scope and its frontmatter protection to every skill this plugin ships, kept the re-read-exclusions
  instruction at two entry points instead of seven, removed the stacked emphasis on Phase C and the
  "read carefully" and superlative framings, cut the migration-relative phrasing from lane
  resolution and the Phase H comment rule, dropped the "most aggressive prose hunts" coaching from
  the docs-prose lane, and stopped restating the CodeScene figure the repo cannot source.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1
  (docs/specs/prompt-audit-skills-2026-09.md).

## [0.16.1]

### Fixed

- **`audit-comment-residue`, `batch-simplify`, `dissolve-comments`, `tidy`:** the git pre-compute
  lines moved out of `## Pre-computed context` into a "Repository context. Gather first" body
  section of individual Bash calls, one command per call, each `head` bound kept inside its command
  and a failure read as an unknown value. The harness composes a skill's whole pre-compute block
  into one shell invocation, and a worktree-isolated session refuses a git-bearing compound command,
  which blocked these skills from loading inside a worktree. Same shape as the worktree skill's fix
  in #1619. Non-git pre-compute lines stay where they were.

## [0.16.0]

### Added

- **`scripts/change-shape.py`, a token-level proof for comment edits.** Compares the
  comment-stripped parse-tree leaves of a file before and after an edit and carries the verdict
  in its exit code: `COMMENT-ONLY` (0), `RENAME-ONLY` (10), `CODE-CHANGED` (20), `UNPROVABLE`
  (21), tooling unavailable (3). The shebang is kept as a code leaf so a shebang deletion cannot
  pass as comment-only. Co-located `test_change_shape.py`; grammar cases skip visibly when a
  grammar is absent and the degradation case always runs.
- **`scripts/comment-tooling-probe.sh`, a runtime probe of the comment-analysis layers**
  (`scc`, `pygments`, `tree-sitter`, `ruff`, `ast-grep`). Every absent layer names the capability
  lost. Probes `ast-grep`, never `sg`: both meanings of `sg` are live on a stock machine. Always
  exits 0.
- **`scripts/scope-code-files.sh`, the empty-argument ladder resolved by script.** Reports the rung
  (`uncommitted`, `branch`, `repository`), the base it compared against, the count, and the paths;
  advances on absence of a rung, never on emptiness, so a docs-only branch reports zero files
  instead of widening. Co-located test.
- **`scripts/comment-census.py`, the comment burden with a token estimate.** Comment lines and
  bytes per file and per language from scc (lines, complexity) and pygments (bytes), byte-identical
  files collapsed in a deduplicated total, tokens estimated as bytes/4 and labeled as such,
  `--baseline` for the delta between passes. Co-located test.
- **`scripts/rank-comment-targets.py`, the repository-rung reading order.** Exposure (size-normalized
  recency-weighted line churn, basename fan-in, raw churn, owner diffusion) times payload (comment
  lines beyond the per-language median), rank-normalized, after gating administrative paths,
  generated files, the size floor and bot commits, and collapsing byte-identical copies to one row
  with an instance count. Bounded `git blame` drift column on the top rows. Shallow clones rank by
  fan-in and payload with a printed notice. Co-located test on a synthetic repository.
- **`scripts/commented-out-code.py`, cross-language commented-out-code detection.** Reparses each
  comment (adjacent lines merged, per-line fallback) with the file's own grammar and accepts only a
  clean parse containing structure prose cannot produce, so a Bash sentence that parses as a
  command is not a finding. Directive comments are skipped. Co-located test.
- **`userConfig`**: `comment_posture` (`strict` default, `balanced`, `conservative`),
  `class_c_max_lines` (default 2), `apply_local_renames` (default true). Knobs move tiers; none
  loosens a gate.
- **`reference/tooling.md`, `reference/scope.md`, `reference/sources.md`.** The reading layers with
  install commands and dated measurements, the scope ladder contract, and the doctrine sources
  moved out of `SKILL.md`, which is back under its line target.
- **Ten `dissolve-comments` evals (6-15)** covering the behaviors above and below, written to fail
  against the previous skill.
- **CI pins** for tree-sitter and one grammar wheel per mapped language in
  `.github/requirements-ci.txt`, so the grammar-dependent suites run in CI instead of skipping.

### Changed

- **`dissolve-comments` holds kept comments to a line budget.** Class C over `class_c_max_lines` is
  rewritten terser under `strict` with the narrative staged, reported under `balanced`, proposed
  under `conservative`; the rewrite is certified like any deletion.

- **`dissolve-comments` gates each edit by the strongest proof it admits instead of one test
  run for everything.** Class-A deletions and function-local renames apply behind
  `change-shape.py` (`COMMENT-ONLY`, `RENAME-ONLY`), so they act on a repository with no test
  suite; additive local moves need a discovered test net; interface-creating moves need the net
  and are proposal-first in non-interactive runs. `RENAME-ONLY` is documented as a shape claim,
  not a safety claim. Safe mode keeps its posture and gains the deletion certification.
- **`dissolve-comments` discovers repo-local machine-read comment markers before triage**
  (whole-repository scan, test fixtures treated as live, absence reported explicitly, query form
  varied before concluding absence) and exempts four more categories: units and sentinel values,
  suppression justifications, negative information, operational information.
- **`dissolve-comments` reads the tooling layer at scope time.** At grep precision a language
  with heredocs or block comments gets no applied edits, because a line-prefix read cannot tell a
  comment from string data; measured on this repository, that read counted 95 "comments" in a
  test file whose real count was 64.
- **Sources corrected and extended.** The Anthropic "self-evident" line is cited with its
  surrounding anti-overengineering block, which constrains the refactoring half; Ousterhout's
  cost asymmetry, Kernighan and Pike, Henney, Wayne, and Google's four-move ladder added.

## [0.15.6]

### Changed

- **`detect.test.sh`'s parity loop iterates the array `mapfile` already
  captured.** The forward loop re-ran the identical `printf | sed` pipeline
  that had just filled `audited_paths`, extracting the audited-path list twice
  from one `detect.sh` run. It now reads the array, guarded for the empty case,
  keeping the same items in the same order and the same in-shell mutation of
  `parity_ok` that a process-substitution loop was already careful to preserve.
  Suites ran 162 and 53.

## [0.15.5]

### Changed

- **`dead-code-scan.sh` loses a write-only `SCOPE` array,** genuine dead code
  inside the dead-code scanner: declared once, appended to once, read nowhere in
  the repository. The claim needed care because this file drives five namerefs,
  which is exactly what could falsify "write-only"; every `local -n` was
  enumerated and every call site passes a string literal. The script is never
  sourced and the array was never exported, so no child process could read it
  either. Proven by re-introducing a read into a pre-edit mirror, which diverged
  on 54 of 76 invocations.
- **All four scanner lanes now declare their `read` loop variables `local`.**
  Only `lane_grep` already did; `lane_vulture`, `lane_gopls` and `lane_knip`
  were leaking twelve names into the global namespace. None is read outside its
  own lane body, and no lane recurses or runs in a subshell that relied on the
  leak.
- **`open-pr-count.sh` drops a redundant empty-string guard.** An empty string
  cannot match `^[0-9]+$`, so that case already routed to `emit_unknown`; the
  only side effect the short-circuit suppressed was `BASH_REMATCH`, which
  nothing reads before exit. Checked over 41 invocations covering empty output,
  a lone newline, CRLF, a lone CR, whitespace, leading zeros, negatives, floats,
  JSON, three nonzero exits and gh absent from PATH.

### Fixed

- **`changed-code-files.test.sh` stops reporting line counts as exit codes.**
  Two assertions compared counts through `assert_exit`, so a real failure
  printed "expected: exit 1 / actual: exit 3" for a number of lines. They move
  to a new `assert_equal` with the same predicate; both were mutation-tested and
  go red with the corrected message.

## [0.15.4]

### Changed

- **`dissolve-comments` skill-listing entry tightened.** It was among the marketplace's ten
  largest listing entries. The description now folds the scope ladder into a parenthetical and
  drops a redundant clause from the triage sentence while keeping every quoted trigger phrase and
  the `Skip when` disambiguation. Claude Code truncates the combined `description` and
  `when_to_use` text at 1,536 characters in the skill listing, and the shared listing budget scales
  at 1% of the model's context window, so every character an entry spends is a character another
  skill's description cannot. Hook-performance program, phase 6 (skill listing budget).

## [0.15.3]

### Changed

- **`audit-comment-residue`: four escaped-path cases report a host skip instead of failing on
  Windows.** The cases name a file with a byte git's v1 porcelain escapes: a double quote, a
  backslash, a `>` and a tab. Windows reserves all four, and MSYS hides that by substituting each
  reserved byte with the private-use code point at U+F000 plus the byte, so the file exists to the
  shell under the name asked for while git sees the substitute. A backslash is not substituted at
  all, it is a separator, and the create simply fails. Either way the fixture is absent and the
  assertion reported a detector defect that does not exist.

  The suite now asks through git itself, the tool the cases are really about: `--porcelain -z`
  emits raw bytes with no C-quoting, so a name that survives to git matches exactly and one that
  does not, does not. A negative probe skips the fixture and prints a visible `SKIP (host: ...)`
  line counted apart from the pass total.

## [0.15.2]

### Changed

- **setup:** after a team-layer write, re-run the tracked-file pair
  (`git check-ignore -v` no match AND `git ls-files --error-unmatch` exit 0).
  Non-zero `ls-files` means written but untracked: commit it to share with
  the team, never success.

## [0.15.1]

### Fixed

- **Uncommitted-code-files probe moved out of the argument-substitution surface.** The
  pre-computed-context injection in `audit-comment-residue` and `dissolve-comments` carried awk
  `$0` inline in SKILL.md. Skill argument substitution rewrites `$<digit>` placeholders anywhere
  in a skill body (0-based, so `$0` is the first argument), so any invocation carrying an
  argument corrupted the probe before the shell ran. Both lines now call the shared
  `scripts/changed-code-files.sh` through `${CLAUDE_PLUGIN_ROOT}`, which also removes the inline
  `$`-expansion the worktree-isolation guard refuses (#1687). Contract tests cover the listing,
  the rename-origin skip, the cap, and the no-repo fallback exit.

## [0.15.0]

### Changed

- **`batch-simplify` defaults flip from file-and-defer to fix-first.** The old defaults produced
  backlog: agents could defer anything as "out of scope", Phase 6.5 auto-filed High + Medium
  deferrals as work items (High-only in repo mode), and every filed item was work pushed to later.
  Three coordinated changes, all default-behavior, none touching the argument grammar or entry
  gates:
  - **The deferral contract now requires a ground.** Agents apply every simplification they
    identify; a deferral must name HUMAN-DECISION, TOO-LARGE, CROSS-GROUP, or PROTECTED, and
    "out of scope" / "would dilute the diff" are explicitly not grounds. The `## Deferred` item
    shape gains a `Ground:` field.
  - **Phase 6.5 is renamed from "Capture deferred items as issues" to "Resolve deferred items
    in-run".** Consolidated deferrals are triaged fix-first and a resolution wave (same spawn
    contract, same verification, and in repo mode the same mandatory refutation verifier) applies
    the Fix-now set in the same run, its edits landing exactly like the primary wave's: uncommitted
    working-tree changes in the diff-scoped modes, run-branch commits in repo mode. Each resolution
    agent receives the complete
    file set its concern spans, so a CROSS-GROUP ground cannot legitimately recur; a genuinely new
    file discovered mid-task is folded in with a single re-dispatch of that item, and no further
    recursion. Only Needs-human items, Too-large items, and deferrals the wave could not finish
    (carrying their recorded grounds) survive to the Phase 8 report; the bar for Too-large is work
    needing its own planned effort, not merely many edits. **No work items are filed by default in any mode**;
    filing happens only on an explicit user request, keeping the one-item-per-concern unit and the
    no-numeric-cap rule.
  - **Repo mode delivers one feature branch and one pull request for the whole run**, replacing
    one PR per wave. The run branch is created from the refreshed tip of the intended PR base
    (normally the default branch), never silently from an invocation HEAD sitting ahead of it,
    which would smuggle that branch's pre-existing commits into the repo-wide PR; a non-base HEAD
    is surfaced at the confirmation gate for an explicit choice.
    At least one commit per group keeps the run auditable at group granularity,
    the base branch is merged into the run branch at every wave boundary (and once more before
    final verification) so the repo-wide PR does not rot behind its base, and the single PR opens
    after the first wave lands so CI exercises every subsequent push. The known cost, a diff past
    any workable review budget, is paid deliberately and carried by the machinery that already
    existed for exactly this reason: the per-group refutation verifiers, per-wave verification,
    and the end-of-run union pass.

  The checklist template's "Filing tier" section becomes "Deferral posture", the Phase 8 report
  template's filed-issues section becomes resolved-in-run plus remaining-deferrals sections, and
  evals 4 and 8 assert the new posture. The run-state inventory still persists every deferral
  verbatim; nothing is silently dropped, it is fixed instead of filed.

## [0.14.15]

### Fixed

- **`dissolve-comments`'s preview filter dropped every C-quoted filename.** It parsed the porcelain
  record with `awk '{print $NF}'`, which splits on whitespace and hands the extension grep a
  trailing `"` on any path `git` chose to quote. Proven by execution against a repository holding
  seven `.py` files whose names carry, respectively, nothing unusual, a space, a single quote, a
  double quote, a semicolon, a pipe, and a newline: the old parse showed 4 of 7, the `-z` NUL parse
  it now uses shows 7 of 7. That parse is `audit-comment-residue`'s, adopted verbatim rather than
  re-derived, because this site already parses fields and the NUL form is correct for every
  filename instead of one class. IMPACT IS BOUNDED and this entry should not overstate it: the line
  is a PREVIEW capped at 10 whose own body already instructs the model to re-enumerate the full set
  with `git status --porcelain -z` at scope time, so the defect misled the model's first look at
  the tree rather than the scope it actually triages. LIVE and PRE-EXISTING: the parse predates
  0.14.12 and 0.14.13, which reworked the shape around it and not the filter. The skill declares no
  `allowed-tools`, so no grant changed. One residual, noted rather than fixed: under `-z` a filename
  containing a newline reaches the grep as two lines, so it is detected but rendered as its tail.
  `head -10` and the re-enumeration instruction already tell the reader the render is partial.
- **The brace group 0.14.13 installed is intact and still correct.** Re-ran the state matrix over
  both probes in this plugin (healthy, at cap, no match, clean tree, outside a repo, each under
  `set -o pipefail` and `set +o pipefail`, 20 cells): all exit 0, the at-cap cells render exactly
  the cap with no failure token, and only the outside-a-repo cells render one. The SIGPIPE
  inversion 0.14.13 removed has not come back.

### Added

- **`audit-comment-residue`'s SKILL.md parity check is now two-directional.** It compared
  `detect.sh`'s audited set against the preview in one direction only: a file `detect.sh` audits
  that the preview misses. It could not see the opposite failure, a preview emitting a path
  `detect.sh` never audited. Demonstrated by mutation against the shipping tree: dropping the
  rename skip from the SKILL.md `awk` program makes the preview print the rename's source record
  offset by the status prefix, a path naming no file, and the suite still passed 53 of 53. The
  reverse loop now asserts that every path the preview emits is one `detect.sh` audited. Re-running
  that exact mutation with the new loop in place fails 1 of 54, naming the phantom path; reverting
  the mutation passes 54 of 54. No existing assertion was weakened or removed. PRE-EXISTING blind
  spot, test-only change, no shipped behavior touched.

### Changed

- **Both probe labels no longer assert `empty = none`.** `audit-comment-residue` and
  `dissolve-comments` rendered their filtered preview under a label positively claiming that an
  empty render meant no matching files. The probe never established that. The brace group's closing
  `:` makes the outer `||` unreachable, so a failure INSIDE the group also renders empty: a filter
  binary off PATH, or a second `git` invocation that fails after the guard's copy succeeded, which
  models `index.lock` contention. Not a regression, the pre-0.14.13 shape was equally silent in
  both states, but the label was making a claim the plumbing cannot back. The labels now read
  `empty = none matched or the probe returned nothing`. Fixing the label rather than the plumbing
  is deliberate: closing those states needs a temp file or a second capture in a block that must
  stay free of `$`, which costs more than the honesty is worth. The parity test extracts the label
  by stem, so the wider parenthetical does not disturb it.

## [0.14.14]

### Fixed

- **`tidy`: a stray third `unknown` line in the throttle probe under pipefail.** Cosmetic, not a
  false failure claim. `open-pr-count.sh` exits 1 while printing well-formed output when `gh` cannot
  reach the API, and the probe was
  `open-pr-count.sh 2>/dev/null | grep -E '^(Open tidy|Throttle)' || echo "unknown"`. Without
  `pipefail` the pipeline's status is `grep`'s, which is 0 when it matches, and the `||` stays shut.
  With `pipefail` the script's 1 becomes the pipeline's status and `unknown` is appended beneath the
  two well-formed lines, garbling a block that already carries its own `unknown` values. Reproduced
  and fixed by execution: with the real script under `pipefail` the old shape renders three lines,
  the third a bare `unknown`, and the new one renders two.

  The `||` moves inside a brace group on the `grep` end of the pipe, so it is driven by the filter's
  status alone and the script's exit code no longer reaches it. The token still fires when the
  script is missing entirely, which is the case it exists for, verified under both settings. This
  form was chosen over the brace-group-first shape used elsewhere precisely to keep the leading
  token unchanged: the command still begins `${CLAUDE_SKILL_DIR}/scripts/open-pr-count.sh`, so the
  existing grant still matches it and no rule was added or widened.

## [0.14.13]

### Fixed

- **The filtered-probe guard is now pipefail-proof.** 0.14.12 shipped
  `probe >/dev/null 2>&1 && probe | filter | head -10 || echo "(git status unavailable)"`. Under
  `set -o pipefail` the `&&` list takes the pipeline's exit status, and pipefail makes that non-zero
  in two ordinary situations: the filter matching nothing, and `git` taking SIGPIPE when `head`
  closes the pipe at the cap. Both fire the failure token on a healthy probe, which is worse than
  the defect 0.14.12 removed. The shape it replaced only ever said `none`, while this one
  positively asserts that `git status` was unavailable when it ran fine. Reproduced on a repository
  with 3,000 dirty files. The filter pipeline now sits in a brace group closed by `:`, a command
  that cannot fail, so the `||` is reachable only by the guard short-circuiting.
  `audit-comment-residue`'s parity test anchors its porcelain capture past `&& {`, so it evaluates
  exactly the data run rather than an unterminated brace group. Both detector suites stay green.

## [0.14.12]

### Fixed

- **Both filtered-probe injections now tell a failed probe apart from a filter that matched
  nothing.** 0.14.11 normalized this plugin's one working-tree status probe, in `tidy`, and
  recorded its filtered probes as deliberately left open
  (`docs/specs/extract-ssot-sweep-2026-08-28.md`).
  `dissolve-comments` and `audit-comment-residue` each piped `git status --porcelain` through an
  `awk` parse and an extension `grep` into `head -10` before `|| echo "none"`: `||` binds to the
  whole pipeline, a pipeline's status is its last command's, and `head` exits 0 on empty input, so
  neither fallback could ever run. Outside a repository both rendered an empty string, which under
  a label reading `Uncommitted code files:` is indistinguishable from a tree holding no code files.
  Both lines now head an `&&` list with a status-only run of their own probe, so the `||` fires on
  probe failure alone and prints `(git status unavailable)`, the token the fleet's
  already-normalized probes use. Each site keeps its own porcelain form (`-z` in
  `audit-comment-residue`, v1 in `dissolve-comments`), its own parse, its own extension filter and
  its own cap of 10; each label gained `empty = none` so an empty render reads as no matching
  files. The probe runs twice because the capture-first alternative needs a `$` expansion, and a
  `$` expansion other than a bare `$HOME` in a pre-compute block makes the skill fail to load from
  a worktree-isolated agent (`session-flow` 0.17.16). The added text introduces no `$` of any kind,
  and no line here holds a `$` expansion: the `$NF` and `$0` field references inside the two
  single-quoted `awk` programs, and the anchors inside the single-quoted `grep` patterns, are
  pre-existing, untouched, and never expanded by the shell. Verified by execution:
  outside a repository both print `(git status unavailable)`, inside a repository whose dirty files
  are not code files both print nothing, and a dirty `.py` file still lists.

- **`audit-comment-residue`'s SKILL.md parity check follows the new line shape.**
  `scripts/detect.test.sh` extracts the `awk` program and the porcelain invocation out of SKILL.md
  and runs them against its fixture tree; both `sed` extractors were anchored on the exact former
  label, so the label change above would have left them matching nothing. Both now anchor on the
  label stem. The porcelain extractor's capture runs to the first `|`, so it now takes the whole
  `&&` list and evaluates the reachability guard as written. Suite green at 53 checks.

## [0.14.11]

### Changed

- **Dynamic-context probe fallback made reachable.** The working-tree-status injection piped its
  probe into `head` before `||`, so the fallback could never run and a failed probe rendered an
  empty string under a label that reads as a clean tree. The fallback now sits in a brace group with
  the probe and the cap applies outside it. Whole-repo extract-ssot sweep.

## [0.14.10]

### Changed

- **Authoring-doctrine pass over `README.md`.** Fixed sentences that parsed two ways. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.14.9]

### Changed

- **Comment-residue cleanup (`/code-tidying:audit-comment-residue`).** History narration, plan/session references, and stale back-references in code comments rewritten as present-tense rationale or removed. Comment-only, no behavior change.

## [0.14.8]

### Changed

- **Behavior-preserving simplification sweep, wave 11 (batch-simplify).** dead-code-scan.sh
  drops a dead store (`ts=""` inside the branch that only runs when `ts` is already empty).
  Adversarially refutation-verified (branch-body trace plus git and no-git fixture runs
  byte-identical); suite 162/162 green; portability gate clean.

## [0.14.7]

### Changed

- **Long reference files carry a `## Contents` index.** 1 reference file in this plugin gained one.

  The predicate is `audit-progressive-disclosure`'s own: a reference file over 300 lines with no
  table of contents, which both official sources agree on by that length. Scope came from the
  detector's tier classification rather than a line count, so `SKILL.md` files are excluded by
  construction: they are invocation tier, not the on-demand reference tier the rule names. Files
  with fewer than five H2s were held out, because a three-row index on a long file earns nothing and
  the doctrine offers a grep recipe instead. Purely additive, with anchors generated from each
  file's own headings and verified to resolve. Docs-hygiene sweep, L2-progressive-disclosure.

## [0.14.6]

### Changed

- **Behavior-preserving simplification pass (repo-wide batch-simplify).** Replaced the
  hand-rolled `--` argument-drain loops in `audit-comment-residue/scripts/detect.sh` and
  `audit-dead-code/scripts/dead-code-scan.sh` with the equivalent `TARGETS+=("$@"); break`;
  removed the inert trailing optional ticket-ref group from `cr_is_sanctioned_todo`'s
  unanchored regex in `lib/comment-shapes.sh` (boolean-only usage, group never affected the
  match); in `dead-code-scan.sh`'s gopls lane, derived the owned-file count from the hoisted
  `files_owned` result instead of a second same-predicate `count_owned` pass. Suites green
  (53 + 162); refutation pass ran 29 adversarial differential invocations plus a 3000-case
  regex fuzz, all byte-identical. Note the pass preserves the pre-existing (possibly
  unintended) behavior that any TODO/FIXME/HACK/XXX comment counts as sanctioned with or
  without a ticket ref.

## [0.14.5]

### Changed

- **Instruction-surface de-slop (#2891, shard 11).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. Fenced report templates and quoted deferral-contract
  shapes keep their original punctuation.

## [0.14.4]

### Added

- **`/code-tidying:audit-dead-code`** is a read-only, whole-repo dead-code hunter for the
  category lane-rotated tidying and diff-scoped simplification structurally cannot see:
  code nothing has reached in a long time. Four lanes ship with **honestly unequal**,
  individually labeled confidence: `knip` (TS/JS: unused files, exports, types, enum
  members; not class members, which knip 6 rejects), `vulture` (Python, symbol-level,
  high-recall/low-precision with the FP-class suppressions that measurably work
  pre-applied), `gopls check -severity=hint` (Go, **unexported symbols only**, a stated
  coverage limit rather than a defect), and a portable `grep -w -F` lane (shell and other
  symbol languages, high-precision/acknowledged-low-recall). No lane builds or executes
  project code, no package runner is ever allowed to fetch, detector presence is proven by
  invocation rather than `command -v`, and run health is read from stderr instead of exit
  status. A run therefore reports one of ran / skipped / degraded / scanned-zero-files instead of
  passing a broken run off as clean. Every candidate is adjudicated against the
  dynamic-usage evidence static analyzers are blind to under a `--max` cap ordered by git
  recency (oldest-untouched first), landing as `dead`, `uncertain`, or `alive` with every
  `alive` citing the evidence that saved it. Suppressions are emitted as ready-to-paste
  text in each detector's native format. The skill never edits source and V1 writes no file.

### Changed

- **README roster repaired.** The prose said "Three skills" while four were on disk and
  `audit-comment-residue` had no bullet at all; the roster now lists all six.
- **Beck tidying #2 ("Dead Code") routes both ways.** `skills/tidy/reference/tidyings.md`
  now points at `audit-dead-code` for finding candidates repo-wide, and the new skill
  points back at `tidy` for applying the deletion.

### Fixed

- **knip findings honor the requested target.** The lane still invokes knip at the
  project root (no per-file input mode preserves cross-file usage) but now drops
  any finding whose path is outside the scoped `TS_FILES` set, so
  `--lane knip src/one-file.ts` no longer emits every owned file's unused
  exports.
- **Hoisted workspace installs are restored.** The knip restore probe walks
  ancestors for a nonempty `node_modules` the same way the binary locator does,
  so a nested package with no local cache is not marked degraded when the
  hoisted ancestor install is present.
- **Documented Bash floor matches namerefs.** `audit-dead-code` uses `local -n`
  (Bash 4.3+). The plugin README now states **Bash 4.3+** instead of "Bash 4+".

## [0.14.3]

### Fixed

- **`audit-comment-residue` shape-definition examples no longer self-match
  `audit-noise` (#3191).** Three rows of the residue-shape table wrote their
  illustrative phrases in plain double quotes (`"Task 2 replaces the old…"`,
  `"per your request"`, `"see PR #45"`). `audit-noise` strips inline-code spans
  before matching, so the sibling skill's backticked examples stay invisible
  while these three rows flagged against their own definitions. The quoted
  phrases are now wrapped in backticks. Detector behavior is unchanged.

## [0.14.2]

### Fixed

- **`audit-comment-residue` decodes the paths v1 porcelain escapes (#3126).** `0.13.3` fixed the
  spaced-path false negative by slicing the v1 record, and recorded at the parse site that git's
  octal escapes for control and non-ASCII bytes were still not decoded, so such a path continued
  to miss. `detect.sh` now reads the NUL-delimited `--porcelain -z` form instead, which git
  documents as performing no quoting or backslash-escaping, so there is nothing left to decode:
  `café.py`, a name holding a tab or a backslash, and a name literally containing `" -> "` all
  reach the audit. Under `-z` a rename emits the new path first and the original as a following
  record, reversing v1's display order. That second record is consumed and dropped, so
  the intent-to-add rename `0.13.3` gated on the worktree status letter resolves structurally
  rather than by string-matching an arrow.

  The skill's `Uncommitted code files` pre-computed context moves to `-z` with it. `0.13.3` brought
  that line to parity with the v1 slice and added a test that extracts and runs it, so leaving it
  behind would have reopened the divergence that test exists to prevent. The audit would find
  `café.py` while the preview shown to the model still listed nothing. That test now reads the
  porcelain invocation out of `SKILL.md` as well as the awk program, rather than hardcoding a
  form: feeding `-z` input to a v1 program makes the v1 program look correct, because `-z` output
  carries no quoting for it to fail at decoding, so a hardcoded harness would have masked exactly
  the mismatch it was checking for. Its fixture set gains a non-ASCII name, the only one of the
  cases that both parses do not already agree on.

## [0.14.1]

### Changed

- **setup:** normalized restated setup-contract prose (preamble, probe-ladder
  opening, never-writes boundary, and/or headless-reconfigure recipe as present) to the
  canonical fleet wording, keeping the operable text inline with a provenance-only citation
  (whole-repo extract-ssot batch, #2698).

## [0.14.0]

### Added

- **`dissolve-comments` empty-argument scope fallback (#3117).** A clean tree no longer ends the
  run at the friendly no-op exit. The empty argument now resolves down a ladder: uncommitted
  diff → the current branch's diff vs. the base/default branch (the PR diff when there is one) →
  the whole repository. The ladder advances on a rung's absence, never on emptiness. A rung that
  exists but yields no code files ends the run with the exclusion tally instead of widening, so a
  docs-only branch never escalates to repo-wide scope. Widening to repo-wide scope is confirmed
  in an interactive session (state what resolved and why, get a yes); a non-interactive/autonomous
  run proceeds deterministically but takes any widened scope in **safe mode** (class-A deletions
  only, every class-B as a proposal), never the full default mode.
- **Zero-in-scope runs report the exclusion tally (#3117).** A resolved scope whose every
  enumerated file is dropped by exclusions/exemptions reports total enumerated, 0 in scope, and
  counts per drop reason (non-code, GLOBAL HARD path, exempt surface, SSOT copy) instead of
  exiting silently. A clean repo is now distinguishable from a misconfigured run.

### Changed

- **`.claude/` exclusion wording reconciled (#3117).** `tidy`'s exclusions reference phrased the
  Claude Code surface as an enumerated glob list (`.claude/hooks/**` et al.) while
  `dissolve-comments`' safety reference said "`.claude/` agent config and hooks". A literal
  reader of each reached different answers for a settings-wired bootstrap script outside
  `.claude/hooks/`. The GLOBAL HARD entry now covers `.claude/**` in full plus any script wired
  as a hook command in either project settings scope (`.claude/settings.json` or
  `.claude/settings.local.json`) wherever it lives (hook commands may point outside `.claude/`);
  the safety reference and `tidy`'s orientation summary state the same list.
- **The SSOT / materialized-copy header check is a Workflow scoping step (#3117).**
  `dissolve-comments` checked file headers for SSOT / do-not-edit declarations only as a Gotchas
  bullet; the check gates whether a file may be edited at all, so it now lives in Workflow step 1
  (triage the source, run its declared sync, never touch a copy) with the gotcha shrunk to a
  pointer plus the war story.

## [0.13.3]

### Fixed

- **`audit-comment-residue` no longer silently skips paths containing spaces
  (#3126).** The default-target router parsed `git status --porcelain` with
  `awk '{print $NF}'`, which split a spaced path on its space and kept git's
  closing quote, so the file resolved to nothing and dropped out of the run.
  The audit then reported `files=0` plus `no code targets`, a false negative
  that reads as a clean tree, ending the investigation rather than prompting a
  retry. `detect.sh` now slices the path out of the porcelain record, takes the
  right-hand side of a rename (gated on the `R`/`C` status letter in **either**
  the index or the worktree column, so an ordinary path containing `" -> "` is
  left intact while an intent-to-add rename still resolves, since
  `mv old new && git add -N new` records `R` in the worktree column), and
  unwraps git's quoting.
  The skill's own `Uncommitted code files` pre-computed context carried the
  identical `$NF` parse and is fixed to full parity rather than only to the
  quote-stripping half: same column handling and the same `\"`/`\\` unescaping.
  The test suite now **extracts** that parser out of `SKILL.md` and executes it
  against the same fixtures, so the two cannot silently diverge again. Git's
  octal escapes for control and non-ASCII bytes are still not decoded by either,
  so such a path continues to miss; the limitation is recorded at the parse site
  instead of being silent.

## [0.13.2]

### Changed

- **Fixture-building tests clear inherited git environment (#2872).** Suites
  that build a git fixture now unset `GIT_DIR`, `GIT_WORK_TREE`, and
  `GIT_CONFIG` so an inherited environment cannot write the fixture identity
  into the caller's repository. Test-only; no plugin behavior change.

## [0.13.1]

### Changed

- **Cross-skill chains name the Skill tool (#3002).** `batch-simplify`'s grounding step
  (`/discovery:explore`, `/discovery:research`), its work-item filing (`/work-items:track add`),
  and its `context/reference.md` verification step (`/toolchain:check`); `tidy`'s explore/research
  steps, its PR step (`/source-control:pull-request create`), its scope-budget overflow filing
  (`/work-items:track add`, step 5), and `reference/scope-budget.md`'s
  deferral filing; `dissolve-comments`' `reference/safety.md` commit hand-off
  (`/source-control:commit`). Wording only: presence gates, fallbacks, and step order unchanged.

## [0.13.0]

### Added

- **`batch-simplify` narrows any scope to a path.** The argument grammar is now
  `[<scope>] [<path>...] [docs]`: a scope selects the file universe (a time window, the branch diff,
  or the whole repository) and a path selects a region of it. Narrowing is orthogonal to scope
  rather than a repo-only sub-mode, because binding it to `repo` would assert that only the
  whole-repository universe may be narrowed, leaving "what I changed this week, but only under
  `plugins/knowledge`" unreachable and forcing a second grammar change later. The path is applied as
  a native git pathspec on each mode's own discovery command, so merge-base semantics for branch
  mode and `--since` for a time window still hold over the narrowed set, and repo mode's
  confirmation gate and tracked-modification refusal still fire on the narrowed inventory. Purely
  additive: a path argument previously fell through to the ask-the-user rule in every mode, so no
  existing invocation changes meaning. A token counts as a path only if it **resolves**. Without
  that condition the addition would have weakened the token-exact typo guard, turning `rebranch`
  from an explicit question into a silent sweep of nothing.
- **`repo <lane>` is explicitly rejected**, with the rationale recorded in the reference spoke. A
  lane in the sibling `/code-tidying:tidy` is a seven-part object (scope globs, merge semantics,
  watch-for patterns, extra exclusions, verification commands, commit type, research sources) of
  which this skill would use only the globs; reusing the word would leave `lane` meaning two
  different things in sibling skills of one plugin. Paths also compose where lanes do not: lanes
  exist only in repos that have configured `.claude/tidy-lanes/`.

### Changed

- **The hotspot-ranking question is recorded as settled** in `context/repo-mode.md`. The spoke
  previously argued only against the weak forms (churn alone, churn weighted by file size). The
  strong form, churn weighted by a complexity or code-health measure, which is what "hotspot
  analysis" usually means, stayed unaddressed and so open in practice. It is now rejected on a
  reason that reaches the strong form: ranking answers "where should I look first", a triage question repo mode
  has already answered by sweeping every group and filing High-only with no cap, so reordering work
  that is all going to happen anyway has no consumer. The one condition under which reopening would
  be coherent is named: ordering only matters under truncation or resume, so a truncation knob would
  have to land first.

## [0.12.1]

### Changed

- **Explicit `disable-model-invocation` on `batch-simplify` (#2968).** The skill now states the
  invocation mode the harness already applied for an absent key (`false`), so the choice is
  auditable and gated by `skill-quality:check` check 24. No behavior change. Rubric:
  `docs/conventions/invocation-mode/README.md`.

## [0.12.0]

### Added

- **`batch-simplify` gains a third scope mode, `repo`:** a behavior-preserving simplification
  sweep over every code file in the repository, not just a diff. Entry is explicit only: an
  explicit `repo` argument, or the user accepting the offer the empty-scan exit now makes. It
  never auto-escalates, and it presents an inventory summary for confirmation before any group is
  dispatched: file count, group count, wave plan, scale estimate, exclusions by class.
  The file universe is `git ls-files --cached --others --exclude-standard` anchored to the repo
  root, so untracked non-ignored files are swept too and a run started in a subdirectory still
  covers the whole tree. The run refuses to start on tracked modifications inside the sweep
  universe, scoped so it cannot block the checklist the skill writes as its own first step, or
  any resume. `repo <path>` is deliberately not accepted in this version.
- **New progressive-disclosure spoke `context/repo-mode.md`**, loaded only when the mode fires:
  two-pass grouping with canonical-cluster detection (generated copies are edited via their
  source, never directly); dependency-only ordering with the reasoning against churn ranking
  recorded; a 4–6 concurrent-simplifier soft cap stated against the tooling's 20-subagent
  ceiling, degrading to sequential rather than retrying; an inline-prompt spawn contract that
  states the Write/Edit path explicitly and does not invoke the bundled `/simplify`; a mandatory
  per-group refutation verifier; idempotent resume with revert scoped to the group's file list;
  per-wave verification plus an end-of-run union pass; High-only work-item filing with no numeric
  cap; and one independently mergeable pull request per wave.
- **Externally managed and sync-generated directories are now a read-only deferred class** in the
  Phase 2 filters, recognized from what the consuming repo documents about itself rather than
  from a hardcoded path.

### Changed

- **`batch-simplify` Phase 7's verification exemption is scoped to the diff-scoped modes.** It
  previously asserted that an objective cross-ecosystem pass is "verification enough" because
  simplification is behavior-preserving, a scale-invariant claim that repo mode contradicts,
  since at repo scale no human reads the diff before it merges. Phase 7 also now reports files
  with no mapped test suite as unmapped rather than as passing.
- **`tidy` and `dissolve-comments` no longer describe `batch-simplify` as diff-only.** `tidy`'s
  differentiation prose named "a time-window or branch diff in waves", which is the exact
  mechanism repo mode removes, and `dissolve-comments` called it "windowed batch sweeps" in two
  places. A reciprocal documentation boundary is now stated in both `batch-simplify` and `tidy`:
  `batch-simplify` owns factual staleness across the whole doc set in one pass; `tidy`'s
  `docs-prose` lane owns incremental structural prose work under a scope budget.
- The run checklist template gains repo-mode-conditional rows and states the filing tier per
  mode.

## [0.11.1]

### Fixed

- `batch-simplify` argument parsing is now token-exact. Branch mode matched any argument
  *containing* "branch", so a path or filename carrying those six letters silently swept the
  wrong file set; it now matches the whole argument against the branch trigger phrases. The
  `docs` flag was stripped by substring before mode parsing, which mutated any argument
  containing those four letters, a `docs/` path included, and left a corrupted remainder
  for the mode parser; it is now dropped token-wise, only when a token equals `docs`.
  Unknown arguments still route to the ask-the-user rule rather than a guess.

## [0.11.0]

### Added

- **New skill `/code-tidying:dissolve-comments`** is the edit-applying enforcement
  counterpart to `audit-comment-residue`: a three-way comment triage over a diff or
  explicit target that deletes zero-information comments, dissolves code-expressible
  comments into names and structure via named Fowler-catalog refactorings and then
  deletes them, and keeps only terse, load-bearing comments code cannot express.
  Class-B refactors apply only behind a discovered runnable test net (lint never opens
  the apply path); `safe` mode restricts applied edits to removals. Public-API doc
  comments, legal headers, machine-read directives, `TODO(#issue)` markers, and the
  plugin's standard path-exclusion tier are never touched; removed narrative is staged
  as a proposed commit-message block before deletion is final. Doctrine grounded in a
  verified research pass (Fowler, Martin ⇄ Ousterhout debate, McConnell, Google
  eng-practices, Anthropic prompting guidance) and locked through an interviewed,
  two-validator-audited task-branch Brief (contract tier, pruned before merge per the
  topic-docs convention); the surviving doctrine lives in the skill's `reference/`
  docs, and the decision trail in the branch history of
  `.work/plugin-marketplace-code-clarity/interview-checklist.md`.

### Fixed

- **README skill list drift:** `audit-comment-residue` was missing from the README's
  skill list; both it and the new `dissolve-comments` are now listed.

## [0.10.3]

### Changed

- Behavior-preserving simplifications from the repository-wide batch-simplify pass:
  duplicated helpers folded, dead code and redundant constructs removed, no functional
  change. Every group was verified by a fresh-context verifier agent against the
  plugin's own test suite.

## [0.10.2]

### Changed

- **`tidy` no longer path-cites `source-control`'s private reference.** The §2.4.1 parenthetical
  and a §2.6 prose cite into `pull-request/reference/create.md` are removed (encapsulation audit,
  Path B); the `/source-control:pull-request create` invocation already in the sentence is the
  public reference.

## [0.10.1]

### Changed

- **Declared deviation for the single-layer gap (#723).** Tidy lane resolution
  intentionally omits the config-cascade contract's user-global and `*.local.*`
  overlay rungs: lane scope, verification commands, and watch-for patterns are
  repo-specific, the bundled lane is already the portable cross-repo baseline,
  and personal variation is limited to lane names the team does not track (an
  uncommitted team-path lane file never added to the index). Documented in the
  `tidy` and `setup` skills, plugin README, and the config-cascade Implementers
  row, closing the open conformance gap without adding overlay resolution.

## [0.10.0]

### Fixed

- **`/code-tidying:tidy`'s open-PR-count grant was inert.** It granted
  `Bash(bash ${CLAUDE_PLUGIN_ROOT}/skills/tidy/scripts/open-pr-count.sh:*)`, but
  `${CLAUDE_PLUGIN_ROOT}` is not substituted in `allowed-tools`, where only `${CLAUDE_SKILL_DIR}`
  and `${CLAUDE_PROJECT_DIR}` are, so the rule stayed a literal string and never matched. The throttle
  pre-compute has been prompting or falling to the classifier since it shipped.

- **`/code-tidying:audit-comment-residue`'s grant worked, but only by accident.**
  `Bash(bash *audit-comment-residue/scripts/detect.sh*)` matched because its leading and trailing
  wildcards absorbed both the `bash` wrapper and the quotes around the body's path. That is the
  wildcarded-interpreter shape auto mode drops outright, and a rule anchored on a bare wrapper name
  matches that name at *any* path, including an unvetted copy.

  Both are repaired the same way, and the repair is not the obvious one. Dropping `bash` from the
  rule alone would have made these grants **dead**: `bash` is not among the wrappers Claude Code
  strips before matching (`timeout`, `time`, `nice`, `nohup`, `stdbuf`, `command`, `builtin`,
  `noglob`), so a rule without it stops matching a body that still says `bash <path>`. For
  `audit-comment-residue` that would have been a regression from a working grant to a broken one. The
  change is **paired**: the bodies invoke their scripts directly and unquoted, and the rules name the
  same strings: `Bash(${CLAUDE_SKILL_DIR}/scripts/open-pr-count.sh:*)` and
  `Bash(${CLAUDE_SKILL_DIR}/scripts/detect.sh:*)`.

### Changed

- **Both skills now grant the read-only commands their pre-computes pipe through** (`grep`, `head`,
  `echo`). A permission rule must match each subcommand of a compound command independently, so a
  script grant on its own left the surrounding pipeline uncovered and the pre-compute prompted
  regardless of whether the script rule matched.

### Added

- **`scripts/allowed-tools-pairing.test.sh`**, asserting the contract the fix establishes: no
  interpreter-led grant and no `${CLAUDE_PLUGIN_ROOT}` in `allowed-tools`, every bundled-script
  invocation in skill markdown unquoted and free of a `bash` wrapper, and every granted script
  present, executable, and actually invoked by a body.

## [0.9.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.8.0]

### Changed

- **`shell-tooling` lane decomposed to conform with the config-cascade contract (#724).**
  The bundled lane no longer tells a project lane at `.claude/tidy-lanes/shell-tooling.md` to replace
  it wholesale. It now publishes a `## Merge semantics` declaration to adopt, mirroring the
  `docs-prose` decomposition (#701): `Scope` is a per-section override (retargets tooling globs),
  while the watch-for patterns are **additive per language subsection** (a project's `### Bash` /
  `### PowerShell` entries append to the bundled ones), so bundled pattern improvements keep reaching
  consuming repos. Three calls the flat `docs-prose` shape did not have to make: `Preferred research
  sources` and `Verification commands` each carry explicit `### Bash` / `### PowerShell` subsections and
  override at that `###` granularity, so retargeting one language never silently wipes the other's
  authorities or checks;
  and `Lane-specific extra exclusions` is additive rather than an override, because the
  hook-directory HARD exclusions are what this lane exists around (they are on the plugin's global
  HARD list besides, which no lane layer resolves). No engine change. The resolution engine landed
  in 0.7.0 already merges whenever the project lane declares the section.
- **`docs-prose`'s declaration reworded to match.** Its `## Merge semantics` block described itself in
  absolute terms ("a project lane does **not** replace this file wholesale") when the engine merges
  only where the project lane declares the section. Same adopt-this-shape framing as `shell-tooling`
  now; no change to what any lane resolves to.
- **`setup` scaffolds bundled-lane overrides as merging lanes.** `apply` now writes only the sections
  a repo actually diverges on plus a `## Merge semantics` block, instead of starting from a full copy
  of the bundled lane. A copied section is frozen at its copy-time value, so the old instruction
  produced exactly the freeze-out the decomposition removes. `check` correspondingly stops FAILing a
  lane for a section it legitimately inherits (declared `## Merge semantics` + a bundled lane of the
  same name); it reports the inherited sections instead. The exemption is the declaration's, not the
  heading's. `check` FAILs a `## Merge semantics` section that is empty, unrelated, or silent on an
  omitted section, and an override of a `###`-keyed section that leaves its own content unkeyed.

## [0.7.2]

### Changed

- **Doc reference updated for the `config-cascade` seam rename (#1188).** The layering-contract link in
  `tidy/SKILL.md` and `tidy/lanes/docs-prose.md` now points at `docs/conventions/config-cascade/`
  (formerly `consumer-config-layering`). No behavior change.

## [0.7.1]

### Changed

- Skills with `!` dynamic-context injections now declare `shell: bash` explicitly, per
  the pinned precompute convention. Bash-only pipelines must not fall through to a
  PowerShell host.

## [0.7.0]

### Changed

- **`docs-prose` lane decomposed to conform with the consumer-config layering contract (#701).**
  A project lane at `.claude/tidy-lanes/docs-prose.md` no longer replaces the bundled lane wholesale.
  It now merges **per section** via a declared `## Merge semantics` block: the `Scope` block is a
  per-section override (retargets doc globs), while the generic watch-for patterns (P-1..P-6) are
  **additive** (a project's entries append to the bundled set), so bundled pattern improvements keep
  reaching consuming repos instead of being frozen out. The `tidy` lane-resolution engine now reads
  **both** the project and bundled layers and merges per the project lane's declared semantics; a lane
  with no `## Merge semantics` declaration still resolves project-only (legacy path), so lanes not yet
  migrated (`shell-tooling`, tracked in #724) are unchanged. Follow-up: the single-layer gap, with
  no user-global or `*.local.*` overlay, is tracked in #723, not folded in here.

## [0.6.1]

### Changed

- Documentation-only: the License section now states the plugin's own MIT
  license inline and no longer points at a `LICENSE` file at the repository
  root, which an installed consumer running from the isolated plugin cache
  cannot reach. No behavior change.

## [0.6.0]

### Changed

- **BREAKING: the `comment-residue` skill renamed to `audit-comment-residue`** (fleet conformance
  wave, naming grammar): `/code-tidying:comment-residue` → `/code-tidying:audit-comment-residue`. The
  old invocation stops resolving; update any saved references. The in-code `comment-residue-ignore`
  opt-out marker is unchanged.

## [0.5.1]

### Changed

- **batch-simplify resolves verification commands through the registered
  ecosystem-command owner** (fleet conformance wave, registry single-home).
  The baked per-ecosystem command table is gone: `/toolchain:build` when
  installed, else the project's own canonical commands, else manifest-derived
  entry points, never a memorized list.

## [0.5.0]

### Changed

- **`setup` split onto the uniform check/apply contract.** `check` inspects the tracked
  `.claude/tidy-lanes/<lane>.md` project lanes read-only for presence, required sections,
  unreplaced `<placeholder>` tokens, and tracked-not-ignored via `git check-ignore`, and reports a
  PASS/FAIL/INFO table. An absent lane is INFO, since `tidy` falls back to the bundled lanes.
  `apply` runs the interview-and-scaffold flow, then re-runs `check` to verify each written lane. The lane/template
  scaffolding logic is unchanged; the read-only inspection path and the `check | apply` argument-hint
  are new, and `apply <lane>` targets a single lane.

## [0.4.3]

### Changed

- README declares the Bash 4+ requirement of the bundled scripts (`mapfile`,
  case-conversion expansions) with its Windows path (Git Bash), as part of the
  cross-platform declaration wave. Script behavior unchanged (CRLF and drive-letter handling
  already present).

## [0.4.2]

### Changed

- Updated cross-plugin references for the `docs-hygiene` skill rename
  `declutter` → `audit-noise`: `comment-residue` now routes markdown noise to
  `/audit-noise` (SKILL.md, evals, detect script help text).

## [0.4.1]

### Changed

- Synced work-item filing routes to the reorganized `work-items` taxonomy:
  `/work-items:work-items add` is now `/work-items:track add` (README, `tidy`,
  `batch-simplify`, and the scope-budget reference).

## [0.4.0]

### Added

- Stdlib-only frontmatter-fence integrity check in the self-update lane's verification commands: a portable python one-liner that confirms every SKILL.md's `---` fences are present and the frontmatter between them is non-empty, since a broken fence would block the next session's skill discovery.
