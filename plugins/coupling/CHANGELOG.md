# Changelog

All notable changes to the `coupling` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [2.0.6] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/prerequisites.mjs`.

## [2.0.5] - 2026-12-28

### Changed

- Fold the retired `## Composition` section in `reduce` into `## Related` and remove its entry from `scripts/skill-prose-rules-baseline.txt`.

## [2.0.4] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/gh.sh`, `lib/resolve-convention-home.sh`.

## [2.0.3] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/prerequisites-manifest.mjs`, `lib/prerequisites.mjs`.

## [2.0.2] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/references/pr-scope-budget.md`, `lib/references/target-scope.md`, `lib/resolve-convention-home.sh`.

## [2.0.1] - 2026-12-25

### Changed

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- The convention home resolver is the exact copy of the standards file. Its results are the same.

### Fixed

- A pause after a GitHub rate limit now counts the `Retry-After` seconds from the answer instead of from the start of the call, so a slow call no longer ends the pause early.

## [2.0.0] - 2026-12-24

### Changed

- The cross-repository scans of `/coupling:reduce` report bad input the same way: a label is built from only the host and path of the origin URL, an entry with an empty path is skipped, and a repository list that cannot be read exits 2 with a one-line reason. The second-list check skips a JSON file nested too deeply to read and goes on with the next one.

- `/coupling:reduce` builds a requested abstraction in the first run when the request shows that you know the trade-off, or names a real second use. Any other such request still gets one round of advice first.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- **Breaking:** The scripts need Python 3.10 or later. Python 3.9 is out of support. Migration: put a newer `python3` on `PATH`.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- `cross-repo-dups.py --help` and `cross-repo-cochange.py --help` print the full usage and row format.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [1.2.17] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [1.2.16] - 2026-12-23

### Fixed

- `/coupling:reduce` no longer applies a smaller change nobody asked for when it turns down a requested abstraction. It proposes the change in the reply and the ledger instead, and no later run applies it before you agree.

## [1.2.15] - 2026-12-23

### Changed

- The reduce skill links the hardcoded-specifics rule by its full web address, so the link works outside this repository.

### Fixed

- `/coupling:reduce` applies a named constant for a repeated literal even when several files hold it, within the hard cap on files. Some runs read the cross-file rule as forbidding it and applied nothing. Moving a boundary across files still waits for you, and the README now says both.

## [1.2.14] - 2026-12-23

### Fixed

- `reduce`: a request that names the abstraction, such as "wrap every service in an interface", gets advice first when the abstraction would not reduce coupling. The skill builds it only if the person still asks for it after that.

## [1.2.13] - 2026-12-23

### Fixed

- `reduce`: the changelog fix no longer has to come last in the list. The report still names release files once and keeps them out of the ledger.

## [1.2.12] - 2026-12-23

### Changed

- `/coupling:reduce` scripts classify and compare fewer files for the same output: `cross-repo-dups.py` no longer reads variants past its cap, and `value-sites.py find` classifies only files with a match.

### Fixed

- A read-only `/coupling:reduce change` run names the apply command with the same scope and `--repo` target it was given.

- `reduce`: a release file such as a changelog has its fix last in the list. None of five replies did that on `main`; all put it first.

## [1.2.11] - 2026-12-23

### Changed

- `/coupling:reduce` changes existing files with the Edit tool and never with `sed`, a script or a whole-file Write (generated files and `change apply` aside), and a read-only `change` run names the `change apply` command that makes the edits.

## [1.2.10] - 2026-12-23

### Changed

- `/coupling:reduce` scans inline by default and reads the change-mode pattern list from `value-sites.py rules` instead of a copy in its reference file.

## [1.2.9] - 2026-12-23

### Changed

- The header of the shared `gh-reads.sh` describes the cool-down file format itself, so a copy that updates separately keeps it readable. Behavior is unchanged.

## [1.2.8] - 2026-12-22

### Changed

- `reduce` change mode still leaves decision records alone, and now gives the reason as ADR changes going through `/architecture:adr`.

## [1.2.7] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [1.2.6] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [1.2.5] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

## [1.2.4] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- Sync `reference/target-scope.md` with opt-in `--sort-by activity` and `--top-active <N>` multi-repo activity ordering and shallow-clone fallback.

## [1.2.3] - 2026-12-19

### Changed

- Shared `gh.sh` synced with `com.github.pull_request.comment.created.v1` in `GH_PR_EVENT_TYPES`; no other change to this plugin.

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

## [1.2.2] - 2026-12-16

### Fixed

- The Windows install hint for Python names `Python.PythonInstallManager`, which provides the `python3` command, in place of the outdated `Python.Python.3.12`, which does not.

## [1.2.1] - 2026-12-14

### Changed

- **`reduce`: `collision-hotspots.sh` reaches GitHub through the shared gh seam.** It sources the plugin's new `lib/gh.sh` and `lib/gh-reads.sh` copies, so outside CI every gh call is written to the call log and held while the machine-wide rate-limit cool-down is active (exit 75, gh not called). On a held call it exits 2 and names the version-control fallback, as it does on any failed read. The copies come with `lib/yaml-subset.awk` and `lib/resolve-convention-home.sh`, so the seam follows the repository's `github-access` settings.

## [1.2.0] - 2026-12-11

### Added

- **`cross-repo-cochange.py` measures which repositories change together.** Over two or more repositories, `/coupling:reduce` phase B now counts, per repository pair, the commits that change together (the same author within `--window-hours`, default `48`, or a shared issue or PR reference), the coupling ratio, shared references and lockstep pin bumps, reading history from each object store only. Bot authors are excluded by default, no output names a person, and `--json` prints a `candidate-handoff/v1` envelope of Rung 2 candidates.

## [1.1.4] - 2026-12-08

### Changed

- Sync the bundled PR scope budget contract reference with its canonical text.

## [1.1.3] - 2026-12-03

### Changed

- `reference/target-scope.md` states the no-target default directly: a bare run, or a run given one path, covers that path, else the skill's default, which for most skills is this checkout.

## [1.1.2] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [1.1.1] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [1.1.0] - 2026-11-28

### Added

- Add `--min-similarity` (default `0.35`) and `--json` flags to `cross-repo-dups.py`, `--format json` to `value-sites.py`, and `--json` and `--unattended` flags to `collision-hotspots.sh`.

### Changed

- Stream blob reads via persistent `git cat-file --batch` processes and exclude `evals/` and test trees in `cross-repo-dups.py`.
- Pre-filter `value-sites.py find` candidate files with `git grep` before Python line parsing while preserving full-scan fallback and parity.
- Keep `collision-hotspots.sh` strictly read-only against `.git/objects` and `.git/refs` using a side-effect-free `merge-tree -h` capability check and a temporary bare git store with object alternates.

## [1.0.2] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [1.0.1] - 2026-11-28

### Changed

- Trimmed `coupling` skill frontmatter description (`reduce`: 982 -> 344 chars, -638 chars) with zero body changes.

## [1.0.0] - 2026-11-26

### Changed

- **`/coupling:reduce` splits findings into an apply step and a route step.** "Lane" now means
  only a worker that serves one pipeline stage. The ledger field is `step: apply | route` (rename a
  `lane:` field to `step:`, with no alias).

## [0.5.9] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.5.8] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [0.5.7] - 2026-11-23

### Changed

- add a `## Related` section to reduce, matching the committed skill-link table

  It lists the skill's context-dependent links after `## Next`, one condition
  per line.

## [0.5.6] - 2026-11-23

### Changed

- `/coupling:reduce` gather their repository context as separate Bash calls sent in parallel in one message, one turn instead of one per command, with the rule text generated from `docs/conventions/gather-block/block.md`.

## [0.5.5] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [0.5.4] - 2026-11-19

### Changed

- **`reference/target-scope.md` regenerated.** The contract's adopters are now listed one file per
  adopting plugin in the repository's `docs/contracts/target-scope/adopters/`, and a new copy's
  `scripts/shared-copies.txt` line goes at its alphabetical place, so two adopter pull requests no
  longer edit the same lines. The target forms and every other section are unchanged.

## [0.5.3] - 2026-11-19

### Changed

- **`reference/target-scope.md` regenerated.** The contract's Adopters table moved to
  `docs/contracts/target-scope/adopters.md` in the repository, so a new adopter no longer changes
  this copy. The target forms and every other section are unchanged.

## [0.5.2] - 2026-11-19

### Changed

- The shipped `reference/target-scope.md` copy lists `/docs-naming:audit-file-names` and
  `/docs-naming:realign-file-names` as adopters.

## [0.5.1] - 2026-11-19

### Changed

- The shipped `reference/target-scope.md` copy lists `/improvement:find` and
  `/improvement:improve` as adopters.

## [0.5.0] - 2026-11-18

### Added

- `/coupling:reduce` runs across several repositories when `--repo`, `--repos-from`, `--owner` or `--fleet` names them, per the new shared target-scope contract (`reference/target-scope.md`): one pass per repository, findings ranked on one scale, and one pull request per repository. The default stays this repository.
- `scripts/cross-repo-dups.py` lists files copied between repositories: blobs tracked in two or more of them, and file names whose copies drifted apart, with their line similarity. Copies a sync manifest or vendoring registry declares, generated files and fixture paths are left out and counted.

## [0.4.26] - 2026-11-18

### Changed

- `reference/pr-scope-budget.md` regenerated: its "What counts" rule says machine-generated lockfiles do not count, without naming any ecosystem's lockfile ([#16795](https://github.com/melodic-software/claude-code-plugins/issues/16795)).

## [0.4.25] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [0.4.24] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [0.4.23] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [0.4.22] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [0.4.21] - 2026-11-15

### Changed

- The reduce skill routes any finding not shown to meet all four in-place conditions, and change
  mode writes contract corrections under `<memory_dir>/coupling/` (`.work/` by default).

## [0.4.20] - 2026-11-15

### Changed

- Tidied the reduce scripts: import order in derivable-list.py, an unused parameter default in value-sites.py, and a missing shellcheck disable reason in collision-hotspots.sh.

## [0.4.19] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [0.4.18] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.4.17] - 2026-11-11

### Fixed

- The `reduce` skill no longer says the Bash tool returns a command's complete output into context. The rule
  stands (the pipe is the bound, so it belongs in the command); the reason now points at the Output
  limits section of the Claude Code tools reference for what a result returns inline.

## [0.4.16] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.4.15] - 2026-11-11

### Changed

- The `reduce` skill now cites the gather-block convention record, "The pre-compute block runs as one shell
  invocation", instead of restating how the harness runs the pre-compute block. No behavior
  change.

## [0.4.14] - 2026-11-11

### Changed

- The reduce skill's source record links the GitHub node-limit and `git merge-tree` sections by anchor, and `remediations.md` no longer cites a wrong line range for the catalog generator's header. No behavior change.

## [0.4.13] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.4.12] - 2026-11-04

### Changed

- Prose uses the vocabulary the planning chain settled on (scope, fallback chain, personal override, the Brief), and names the file or setting it means.

## [0.4.11] - 2026-11-03

### Changed

- The eval suite moved from `skills/*/evals/evals.json` to `evals/<case>/case.yaml` and `prompt.md`, with deterministic graders where an expectation is mechanical and a scaffold repository for each case whose prompt describes files ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)).

## [0.4.10] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.4.9] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.4.8] - 2026-11-02

### Changed

- `/coupling:reduce`'s rung 1 (de-globalizing shared mutable state) now says that instructions and conventions are not concurrency control: a rule telling writers to take turns guards nothing at run time, so a write target that must stay shared needs a lock, a phased order or a single writer (pstack's `separate-before-serializing-shared-state` principle) ([#12147](https://github.com/melodic-software/claude-code-plugins/issues/12147)).

## [0.4.7] - 2026-11-01

### Changed

- `reduce` offers `/corrections:codify findings <file>` for a duplicate-writer ownership-rule file, in place of `/review:audit-enforceability`.

## [0.4.6] - 2026-10-30

### Changed

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.4.5] - 2026-10-29

### Changed

- Synced contract copies name their canonical source at `docs/contracts/<name>/`, where the plugin contracts moved from `docs/conventions/<name>/`.

## [0.4.4] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.4.3] - 2026-10-25

### Added

- Trigger probe set `probes/reduce.json` for the model-invoked `reduce` skill, written blind from its current description and frozen as the baseline for a later description rewrite. No skill behavior changes.

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.4.2] - 2026-10-20

### Changed

- `reduce` gains a `## Next` section naming `/verification:confirm` as its successor ([#7972](https://github.com/melodic-software/claude-code-plugins/issues/7972)).

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.4.1] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.4.0] - 2026-10-13

### Added

- **Collision-hotspot lens in `reduce`.** `scripts/collision-hotspots.sh` reads recent pull requests through `gh`, pairs those that were open at the same time and share a file, replays each pair with `git merge-tree --write-tree`, and ranks files by measured conflicts once at least 3 pairs touched them. Changelogs, lockfiles and version manifests are left out of the ranking and named on one `known bump hotspots` line; replays are capped by `--max-pairs` (default 200); the repository is resolved once (`--repo`, else `gh`'s default repository) and both the listing and the head fetch use it: heads come from `origin` when its URL names that repository (any https or SSH form), else from `gh`'s URL for it (the SSH one for an SSH `origin`), a GitHub Enterprise repository is listed as host/owner/repo, a fetch never waits on a credential prompt, and an unfetched head's `gap:` line carries git's error; PR heads are fetched into a per-run ref namespace that is deleted on exit. Without `gh`, `jq` or a `git` with `merge-tree --write-tree`, the scan falls back to co-change mining and reports a `gap:` line. The plugin now declares `gh` and `jq` in `prerequisites.json` and ships the prerequisites checker copies.
- **One-writer-per-value candidate in `reduce`.** The coupling model's common-coupling entry now names the duplicate writer: one durable key, path or table that more than one owner writes. It is always a structural route-lane ledger entry, never part of the apply batch. A confirmed one hands its ownership rule to a review-findings file under `<memory_dir>/coupling/<branch-slug>/`, written with the memory-tier write discipline; the ledger and report name the file and offer `/review:audit-enforceability` when it is available.
- **Second-list check in `reduce`'s hotspot lens.** `scripts/derivable-list.py` reads each ranked hotspot and flags a hand-kept list of at least 5 entries where at least 80% name a file or folder git tracks (both judgment values, stated in the skill, not settings), listing each entry that names nothing. It takes the ranked paths on stdin or from a file (`--paths-from`), never as command-line words, and skips a tracked symlink that resolves outside the root. The plugin now declares Python 3.9 or later in `prerequisites.json` for `reduce`. A confirmed second list is report-only and route-lane: the report compares keeping the list, build-time discovery where the stack has a loader, and generating the list from the tree with a `--check` drift step, in the new remediation catalog section "Second lists". The control-coupling remedy's "registration table" now points there when each case already has its own file.

### Changed

- **Shared mutable state: split the write target before adding a lock.** The remediation catalog's shared-mutable-state entry gains a first rung: when several writers update one file, row or cache key and the proposed fix is a lock, check whether each writer can own its own target so nothing is shared. The entry's "not when" covers a store holding one value every writer must agree on, which keeps one target and serializes the writes.
- Reworded the passages of `reduce`'s `reference/remediations.md` adapted from an upstream skill in our own words, and recast the shared-mutable-state first rung as a decision table with its own example; every remedy and condition is unchanged.
- **`reduce` sizes `--prs` from git history instead of a `gh` query.** The daily merge rate now comes from first-parent commits on the default branch over the last few days, so the skill text names no forge command.

### Fixed

- The prerequisites probe's shared `prerequisites.mjs` and `prerequisites.sh` comments no longer give a wrong reason for always exiting 0 (https://github.com/melodic-software/claude-code-plugins/pull/7242); no other change to this plugin.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.3.5] - 2026-10-04

### Changed

- **`/coupling:reduce` reads its per-run budget from the shared PR scope budget convention.** The
  plugin ships a generated copy at `reference/pr-scope-budget.md`, and the apply step points there
  instead of restating the target and hard cap. The convention leaves overflow handling to each
  adopter, so overflow still stays `proposed` in the ledger.

## [0.3.4] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.

## [0.3.3] - 2026-10-02

### Fixed

- The `reduce` `argument-hint` uses Claude Code's official bracket notation: it keeps alternatives
  inside brackets with an unspaced `|`.

## [0.3.2] - 2026-10-01

### Changed

- Removed `reference/topic-docs.md` and its binding to the repository's topic-docs convention, which no longer exists. Plans, specs and findings live in the pull request body, the linked issue and the memory slice.

## [0.3.1] - 2026-09-28

### Changed

- **`reduce` remediations (#4583).** Externalize-environment-varying-values routes to
  `docs/plugin-philosophy.md` for the hardcoded-consumer-specifics doctrine instead of restating it.

## [0.3.0] - 2026-09-27

### Added

- `reduce change <old> <new>`: when one value changes, find every site that states it and
  classify each as setup, record, contract, fixture, generated, protected (CI, agent settings,
  hooks, lint configs, lock files, migrations), or unknown (a file kind the script does not
  recognize). `value-sites.py rules` prints every enforced pattern, and change-mode.md lists the
  same patterns under a suite check that fails when the two differ.
  Read-only; it reports the sites and proposes a reference form for each setup site.
- `reduce change apply <old> <new>`: after the human confirms the site list, change the setup sites,
  convert them to a reference form, and write contract corrections to a proposal file beside the
  ledger. A confirmed site set is not capped by the per-run budget.
- `skills/reduce/scripts/value-sites.py`: the deterministic inventory (every separator, escape,
  drive, and case spelling of the value, token boundaries, longest form first, path-based classes
  with a default-deny for unknown file kinds, a content anchor per row covering the line and its two
  neighbors, control bytes, Unicode line breaks, and bidi controls escaped in the row text, and a
  skip row for each binary, UTF-16, UTF-32, or outside-root file) and a byte-level `apply` that takes
  `path:line:col:anchor` sites and replaces only the match at that column. It refuses a site whose
  line changed since `find`, record, contract, generated, protected, and unknown sites, fixture
  sites without `--allow-fixture`, sites that are not tracked files inside the root, symlinks,
  hardlinks, binary and UTF-16 or UTF-32 files, unwritable targets, and any write that changes a
  file's control-byte count. It writes each file through a temp file and restores every replaced
  file if a write fails. Covered by `value-sites.test.sh`.
- `skills/reduce/reference/change-mode.md`: site classes, reference forms, the apply sequence, and
  pitfalls.

## [0.2.0] - 2026-09-23

### Changed

- `reduce` closes its report with what waits on the human first (the PR to merge, candidates
  needing a decision), then the ledger path and what was applied and routed.
- Scan subagents' briefs state when each is done and when it returns early.

## [0.1.8]

### Changed

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's em-dash gate reads.
- **The plugin's prose drops its em dashes.** Six surfaces were rewritten: this changelog, `reference/topic-docs.md`, `skills/reduce/SKILL.md`, and three `skills/reduce/reference/` documents. Wording only, with no change to any coupling category, connascence level, remediation, or ledger status. The skill body keeps all twelve trigger phrases byte-identical. Two headings changed anchor, and the two Contents rows that linked them were updated in the same pass; nothing outside the file referenced either. `reference/topic-docs.md` now matches its seven sibling copies byte for byte rather than drifting from them. The released sections corrected in place are 0.1.1 and 0.1.0: their wording changed, their facts did not.
- **`seam` stays where this plugin defines it and goes where it does not.** `reference/coupling-model.md` keeps the published-seam entry, which names an explicit contract, a versioned API, or a documented extension point and then teaches that a seam is the fix working rather than the disease; `skills/reduce/SKILL.md` keeps "introduce a seam" in its list of architectural moves, the Feathers sense that document defines. The deletion test now reads "the new indirection", the word its own neighboring sentences use, and the ledger's rejected-reason placeholder states the condition instead of calling it load-bearing.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`.** The gate now defends `CHANGELOG.md`, `reference/topic-docs.md`, every `skills/*/SKILL.md`, and the `skills/reduce/reference/` tree.

## [0.1.7]

### Changed

- **reduce:** the inert `shell: bash` frontmatter key is dropped, since no injection remains in the file (prompt-audit follow-up F12).
- **reference/topic-docs.md:** the contract pointer is the raw markdown URL again; the blob view with a section anchor is not fetchable at run time (prompt-audit follow-up F2).

## [0.1.6]

### Changed

- **reduce:** the gotchas section states its counterweights as current rules without the
  observed-failure framing, and the unverified-scan-claims rule keeps its reason without the
  incident that motivated it.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1 (docs/specs/prompt-audit-skills-2026-09.md).

## [0.1.5]

### Fixed

- **`reduce`:** the git pre-compute lines moved out of `## Pre-computed context` into a "Repository
  context. Gather first" body section of individual Bash calls, one command per call, each `head`
  bound kept inside its command and a failure read as an unknown value. The harness composes a
  skill's whole pre-compute block into one shell invocation, and a worktree-isolated session refuses
  a git-bearing compound command, which blocked these skills from loading inside a worktree. Same
  shape as the worktree skill's fix in #1619. Non-git pre-compute lines stay where they were.

## [0.1.4]

### Changed

- **Dynamic-context probe fallback made reachable.** The working-tree-status injection piped its
  probe into `head` before `||`, so the fallback could never run and a failed probe rendered an
  empty string under a label that reads as a clean tree. The fallback now sits in a brace group with
  the probe and the cap applies outside it. Whole-repo extract-ssot sweep.

## [0.1.3]

### Fixed

- **`reduce`'s coupling model has a working table of contents.** Its `## Contents` section listed
  all six headings as plain bullets with no links at all, so a reader of a 130-line reference could
  see the sections but not jump to one. Each row now links its heading and keeps the descriptive
  gloss as a when-to-read cue. Found while validating the sweep's table-of-contents pass, not by the
  audit itself. Docs-hygiene sweep, L2-progressive-disclosure.

## [0.1.2]

### Changed

- **Instruction-surface de-slop (#2891, coupling cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change.

## [0.1.1]

### Changed

- **`reduce`: the hand-off table and its two prose chains name the Skill tool (#3002).** The
  `When | Then` table gains a one-line preamble stating that every skill in the `Then` column is
  invoked via the Skill tool; the PR step (`/source-control:pull-request create`) and the
  design-exploration hand-off (`/architecture:improve`) say so inline, as does the route-lane
  filing arm (`/work-items:track add`) in the same sentence as that hand-off. The table's
  preamble does not reach it, since it is prose outside the table. Wording only; presence
  gates and fallbacks unchanged.

## [0.1.0]

### Added

- `reduce` skill: iterative coupling reduction at four altitudes (docs, code, application,
  repository): model-typed scan with a verification gate, two-lane partition (safe
  behavior-preserving reductions applied under a scope budget; cross-file and architectural
  candidates surfaced and routed, never auto-applied), and a durable per-repo ledger via the
  topic-docs memory tier so successive runs resume instead of restarting.
- `reference/coupling-model.md`: the assessment model, covering the change-centric coupling definition,
  structured-design strength ladder, connascence (strength × degree × locality), volatility
  weighting, per-altitude mechanisms, and the not-a-finding list.
- `reference/remediations.md`: mechanism catalog (dependency injection, owned interfaces at
  volatile boundaries, configuration externalization, events/mediator, single-source-of-truth
  pointers, published contracts) with an explicit over-abstraction counterweight per entry.
- Topic-docs binding (`reference/topic-docs.md`) for the repo-scoped coupling ledger.
