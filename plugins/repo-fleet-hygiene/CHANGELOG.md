# Changelog

All notable changes to `repo-fleet-hygiene` are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [0.28.70] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/prerequisites.mjs`.

## [0.28.69] - 2026-12-28

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `skills/audit/scripts/audit-fleet.test.sh`.

## [0.28.68] - 2026-12-27

### Changed

- Resolve user-scope Claude configuration paths via `CLAUDE_CONFIG_DIR` (falling back to `$HOME/.claude`) across runtime scripts instead of hardcoding `$HOME/.claude`.

## [0.28.67] - 2026-12-26

### Changed

- Split `audit-fleet.sh` `analyze_repo` into sourced collection and classification stages (`audit-repo-inventory.sh`, `audit-pr-evidence.sh`, `audit-classify-local.sh`, and `audit-classify-remote.sh`), unified alias-paged GraphQL PR queries and exact-ref live-tip probes, scoped stage variables to avoid leaked globals, and made all functions sourceable without running an audit.

## [0.28.66] - 2026-12-25

### Changed

- The worktree root resolver and its legacy reader are exact copies of the standards files. Their results are the same.

- The Python programs that read and print the action plan are in their own files.

## [0.28.65] - 2026-12-24

### Changed

- Audit plans stay valid JSON when a path or evidence holds a backslash, sync no longer skips a repository whose path begins another repository's path that contains a space, and the apply summary counts a removed worktree even when its branch moved.

- On Bash 4.4 and later a command substitution in `apply-plan.sh` ends at its first failing step, instead of running on.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- The shared `worktree-root-legacy.sh` names its shell in a ShellCheck directive. Its behavior is the same.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [0.28.64] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [0.28.63] - 2026-12-23

### Changed

- README: described the `gh` timeout fallback once, under Requirements.

- Audit, apply and sync start fewer Git processes and avoid repeated scans on large fleets; output and behavior are unchanged.

## [0.28.62] - 2026-12-23

### Changed

- Simplified the worktree root scripts; which folder they pick and what they write to git config is unchanged.

### Fixed

- `/repo-fleet-hygiene:audit` says where to read the names of branches that look merged in local Git, and that per-finding handoffs print only with `--detail`.

- `audit`: a branch whose merge check failed is reported as untested, instead of being left out when no branch looks merged.

## [0.28.61] - 2026-12-23

### Fixed

- `audit`: a request to clean up branches or worktrees across repositories now gets the report and a pointer to `/repo-fleet-hygiene:apply`, instead of deletions run by hand after the report. Branches the plan leaves out for lack of GitHub evidence are named as not verified.

## [0.28.60] - 2026-12-23

### Changed

- `/repo-fleet-hygiene:audit` is half its former length. It keeps every safety stop and drops repeated explanations; the branch-family table moved to `reference/official-sources.md`.

## [0.28.59] - 2026-12-22

### Fixed

- Update the `git-worktree` `DETAILS` fragment in `skills/audit/reference/official-sources.md` from `#_details` to `#DETAILS`.

## [0.28.58] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.28.57] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.28.56] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

## [0.28.55] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

## [0.28.54] - 2026-12-19

### Fixed

- `worktree-root-resolve.sh --all` lists the global `worktreeroot.path` and every `includeIf` root however the caller's working directory matches, so a worktree reap run from inside a repository an `includeIf` covers still scans the global root; a repository's own resolution keeps last-wins.

## [0.28.53] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- `audit`: `audit-fleet.sh` keeps the 10 newest default action plans.

## [0.28.52] - 2026-12-16

### Fixed

- The Windows install hint for Python names `Python.PythonInstallManager`, which provides the `python3` command, in place of the outdated `Python.Python.3.12`, which does not.

## [0.28.51] - 2026-12-08

### Fixed

- `/repo-fleet-hygiene:audit` now lists `--named <dir>` as a supported flag, so the first rung of the no-scope ladder can be reached instead of being rejected as an unknown flag.

## [0.28.50] - 2026-12-03

### Changed

- `worktree-root-resolve.sh` resolves each config file's path once per run, in one `realpath` call, and reads root keys from the config listing it already makes, so listing worktree roots starts a fixed number of processes however long the global git config is.

## [0.28.49] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [0.28.48] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [0.28.47] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.28.46] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [0.28.45] - 2026-11-28

### Changed

- Trim skill frontmatter descriptions across `apply` (645 -> 145 chars), `audit` (616 -> 336 chars), `setup` (510 -> 141 chars), and `sync` (359 -> 146 chars, now naming the switch to the default branch), reducing total frontmatter description length from 2,130 to 768 characters (-1,362 chars).

## [0.28.44] - 2026-11-27

### Changed

- `/repo-fleet-hygiene:audit` points at GitHub's GraphQL `Repository` reference and the "Search by branch name" section for how `headRefName` and the `head:` qualifier match a branch name, instead of stating it ([#19075](https://github.com/melodic-software/claude-code-plugins/issues/19075)).

## [0.28.43] - 2026-11-26

### Changed

- `audit-fleet.sh`, `sync-fleet.sh`, and `setup-config.sh` share one config-resolution ladder in `scripts/fleet-discovery.sh` (`fleet_resolve_config`, `fleet_clean_project_dir`, `fleet_default_config_path`).

- Synced `scripts/worktree-root-resolve.sh` from canonical `lib/worktree-root-resolve.sh` with `--all`, `worktree_root_collect_includes`, and `worktree_root_list_all` for conditional `includeIf` root enumeration.

### Fixed

- `sync-fleet.sh` now honors `USERPROFILE` when `HOME` is unset, strips literal `${...}` project-dir placeholders, and fails closed on malformed Git config syntax.
- `setup-config.sh` strips literal `${...}` placeholders from `CLAUDE_PROJECT_DIR` before computing the default config path.

## [0.28.42] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.28.41] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [0.28.40] - 2026-11-23

### Changed

- `apply` and `sync` gain a `## Related` section, and `audit` gains `## Next` and `## Related`, per the accepted skill-link table.

## [0.28.39] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [0.28.38] - 2026-11-19

### Changed

- `worktree-root-resolve.sh` states again, in its header, the order in which it picks the git it runs. No behavior change.

## [0.28.37] - 2026-11-18

### Changed

- The shared `worktree-root-resolve.sh` runs its git calls through `hook::git_untrusted` when a caller loaded `hook-utils.sh` and defined no `_worktree_root_git`. The fleet audit defines `_worktree_root_git`, so it behaves as before.

## [0.28.36] - 2026-11-18

### Changed

- The audit's `official-sources.md` no longer paraphrases each linked Claude Code, Git, GitHub and coreutils page. Each entry states what the collector does and points to the page section to read live, and the Git links now go to the exact option or section.

## [0.28.35] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [0.28.34] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [0.28.33] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [0.28.32] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [0.28.31] - 2026-11-15

### Changed

- Remove history, provenance and migration-relative wording and as-of dates on plain pointers from skill and reference text, lower-case emphasis markers, and correct stale facts.

## [0.28.30] - 2026-11-15

### Changed

- Restore the earlier skill wording a prompt audit cut without eval evidence, pending eval evidence of no loss.

## [0.28.29] - 2026-11-15

### Changed

- Fleet skill text and script help read in plain case instead of capital-letter emphasis; the README marks merged remote-branch reporting as shipped.
- The sync skill points at the ghq README for which roots `ghq root --all` prints instead of restating it.

## [0.28.28] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [0.28.27] - 2026-11-12

### Changed

- Internal restructuring, no behavior change.

## [0.28.26] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.28.25] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [0.28.24] - 2026-11-12

### Changed

- Internal simplification, no behavior change.

## [0.28.23] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.28.22] - 2026-11-11

### Changed

- `setup` now says a no-argument audit with no config follows the audit's no-scope ladder and exits 3 only when no rung resolves. The ghq README links in `audit` and `sync` point at a section that exists, and the GraphQL limits and `${CLAUDE_SKILL_DIR}` substitution notes point at the live docs sections. No behavior change.

## [0.28.21] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [0.28.20] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [0.28.19] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

## [0.28.18] - 2026-11-04

### Changed

- audit-fleet starts fewer processes per repository: Git probe output and lowercase keys no longer go through `tr`, which cuts its run time on Windows Git Bash.

## [0.28.17] - 2026-11-04

### Changed

- The apply script's decision recorder now appends its fields in parameter order; behavior is unchanged.

## [0.28.16] - 2026-11-03

### Changed

- `/repo-fleet-hygiene:audit` no longer restates git worktree list ordering, GitHub's GraphQL
  limits, Git Bash's handling of Windows junctions, or what `core.bare` does and its remedy
  command (`bare-repo-with-working-tree` stays manual review). It keeps its own
  rules and links the upstream sections with an as-of date and a recheck trigger.

## [0.28.15] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.28.14] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.28.13] - 2026-10-30

### Changed

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.28.12] - 2026-10-29

### Fixed

- **`audit-fleet.sh` and `setup-config.sh` no longer pipe into an early-exit grep** ([#11034](https://github.com/melodic-software/claude-code-plugins/issues/11034)). The `timeout --help` probe and the existing-entry check read their input through process substitution, so under `set -o pipefail` a supported `--kill-after` or a present entry can no longer read as absent when grep exits before the producer finishes writing.

## [0.28.11] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.28.10] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.28.9] - 2026-10-20

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.28.8] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.28.7] - 2026-10-13

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- The audit skill's project-directory note, its `claude/*` branch-family claim and its official-source record, and the apply skill's reason for being a separate skill, now point at the exact Claude Code docs sections (as-of date, recheck trigger) instead of restating substitution, `allowed-tools` and permission-rule behavior. The `claude/*` family now names Claude Code cloud sessions, with the routines page as the documented source of the prefix beside the fleet-remote observation.

### Fixed

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.28.6] - 2026-10-07

### Changed

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Verification records carry recheck triggers specific to each claim, and citations of retired code.claude.com pages or drifted claims point at the live sections.

## [0.28.5] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.28.4] - 2026-10-04

### Changed

- **Shared `prerequisites` checker copies synced ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)); no change to this plugin's behavior.**

## [0.28.3] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.28.2] - 2026-10-03

### Changed

- `scripts/allowed-tools-pairing.test.sh` declares the files it reads without naming them in a `# test-scope:` header, so CI's test selection runs it when one of them changes. Nothing the plugin runs changed.

## [0.28.1] - 2026-10-03

### Changed

- Shared `prerequisites.sh`, `prerequisites.ps1` synced ([#5843](https://github.com/melodic-software/claude-code-plugins/issues/5843)); no change to this plugin's own behavior.

## [0.28.0] - 2026-10-02

### Added

- `prerequisites.json`, declaring the external tools this plugin runs and what stops working
  without each, and the generated `lib/prerequisites.mjs` checker with its `.sh` and `.ps1`
  stubs that read it ([#5842](https://github.com/melodic-software/claude-code-plugins/issues/5842)).

## [0.27.3] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.

## [0.27.2] - 2026-10-02

### Fixed

- The `audit` `argument-hint` uses Claude Code's official bracket notation: it keeps alternatives
  inside brackets with an unspaced `|`.
- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action and keeps alternatives inside brackets with an unspaced `|`.

## [0.27.1] - 2026-09-30

### Changed

- Test-only: the suites remove their temporary directories on exit. No behavior change.

## [0.27.0] - 2026-09-29

### Added

- **`audit` reports never-PR and closed-unmerged remote branches, and `apply --remote-branches` deletes them one branch at a time** ([#5322](https://github.com/melodic-software/claude-code-plugins/issues/5322)).
  A remote head with no pull request ever, or only closed unmerged pull requests with one at the live tip, is a `HIGH` `unmerged-remote-branch` finding (class `never-pr` or `closed-unmerged`). `MEDIUM` `unmerged-remote-branch-unverified` and `unmerged-remote-branch-review` rows are never deletion candidates. The flag is opt-in: without it `delete-remote-branches` plan rows are skipped and no remote is contacted. With it, each branch gets its own prompt that `--yes` never answers, and a session without a terminal deletes nothing. Before any prompt the live tip is re-read, the remote's fetch and push URLs must still name the audited repository (`remote_key` in the plan row), and the branch's pull requests are re-read for `github_repo`: an open or merged pull request, a changed class, or a failed read skips the row, and both checks run again after the prompt is answered. The tip goes to `<plan-file>.tip-ledger` with a restore command before a lease-guarded push. Branches with a merged pull request stay out of scope.

## [0.26.0] - 2026-09-29

### Added

- **`sync` accepts `--skip`, `--extend-skip`, `--skip-from`, `--repos-from` and `--dry-run`** ([#5294](https://github.com/melodic-software/claude-code-plugins/issues/5294)).
  `--dry-run` states the default explicitly and exits 2 when combined with `--apply`.
  An explicit `--skip` or `--skip-from` set replaces the default skip names (`vendor`,
  `node_modules`, ...), as it does in `audit`, and `--extend-skip` adds names to whichever set is in
  effect. `--repos-from` restricts the run to the checkouts listed one per line. Every plan line, and
  every skipped line, ends with a tab-separated `rung=<rung>` field naming the scope rung that found
  the repository.
- **Scope resolution probes every `ghq root` and an ancestor rung.** `scope-resolve.sh` reads
  `ghq root --all`, and walks up to 4 levels from the working directory's checkout, accepting an
  ancestor only when it directly holds 2 or more repositories.

### Changed

- **A bare `audit` or `sync` run inside a checkout covers its sibling fleet.** When a parent up to 4
  levels above the checkout holds 2 or more repositories, that parent is the root; the checkout
  alone is the scope only when no such parent exists. Both verbs share this ladder, so a bare
  `audit` inside a checkout now audits the siblings too.
- **`audit` and `sync` share one discovery script**, `scripts/fleet-discovery.sh`, for the default
  skip list, fleet config scope and depth loading, and the repository walker. `sync` now honors
  `fleet.skip`, `fleet.skipAppend` and `fleet.maxDepth`, stops at the first checkout on each path
  instead of also reporting repositories nested inside it, and reaches one level deeper by default.
  The skip-list drift-guard test is removed.

## [0.25.0] - 2026-09-29

### Added

- **`audit` reports remote branch families** ([#5220](https://github.com/melodic-software/claude-code-plugins/issues/5220)).
  A last-fetched remote-tracking branch named `agent-<hex>`, `claude/*`, `plan/*`, `stranded/*` or
  `pre-wipe/*` that no `merged-remote-branch` finding covers gets one `LOW` `remote-branch-family` row with
  the family, tip, age in days and whether the tip is on the default branch. It is report-only: no remote
  probe, handoff or deletion preview.
- **`merged-remote-branch` covers a tip that is an ancestor of the merged head.** When the PR's
  `headRefOid` differs from the remote-tracking tip, the tip is an ancestor of it and that commit is in the
  clone, the finding is `MEDIUM` (never `HIGH`, since no live probe runs). A head commit absent from the
  clone emits nothing.

## [0.24.2] - 2026-09-29

### Fixed

- **`audit` withholds the per-repository `merged-remote-branch` `MEDIUM` rows when every live `ls-remote` probe in the run fails** ([#4211](https://github.com/melodic-software/claude-code-plugins/issues/4211)). The run now reports only the single fleet-level `UNKNOWN` `ls-remote-fleet-unavailable` finding, whose handoff is to confirm `git ls-remote --heads` works by hand and rerun. A mixed run with at least one successful probe still reports the per-repository `MEDIUM` rows, and `HIGH` rows are unchanged.

## [0.24.1] - 2026-09-29

### Fixed

- **`discovery-skip` and `discovery-symlink-skip` no longer make the fleet verdict BLOCKED**
  ([#4220](https://github.com/melodic-software/claude-code-plugins/issues/4220)). Both findings stay
  `UNKNOWN` and disclosed, but a non-repository `.git` husk or a symlinked directory under the root
  no longer turns an otherwise clean fleet into `BLOCKED (evidence gap)`. Every other `UNKNOWN`
  kind, including `stale-config-entry` and `ls-remote-fleet-unavailable`, still does.

## [0.24.0] - 2026-09-29

### Added

- **`/repo-fleet-hygiene:setup apply` writes the fleet config through `setup-config.sh`**
  ([#4220](https://github.com/melodic-software/claude-code-plugins/issues/4220)). The script
  validates bare skip names and `--max-depth`, refuses a symlink target, and writes with
  `git config --add` after an exact-match check, so a repeated run is idempotent and unrelated
  entries survive. The `discovery-skip` and `discovery-symlink-skip` findings now name
  `/repo-fleet-hygiene:setup apply --extend-skip <name>` when the target is a printable bare
  directory name.

### Fixed

- **`sync` stashes and restores by marker SHA, never by stack position**
  ([#3992](https://github.com/melodic-software/claude-code-plugins/issues/3992)). Another session's
  stash entry on the same repository can no longer be applied or dropped by mistake. The run
  resolves its own entry from a per-run marker and skips, dropping nothing, unless exactly one entry
  matches.
- **`sync` exits 1 when any repository was skipped or failed.** Skip lines keep their leading
  columns and gain `git-exit` and `remedy` columns. A dry run that plans a skip still exits 0.
- **`sync` reads the worktree helper's exit status.** Exit 4 or 5 with a path means the worktree
  exists, so the park continues; exit 2 or 3, or 4 without a path, unparks the repository.
- **`sync` no longer probes a sibling plugin's install directory.** `--worktree-create <path>` is the
  only way to name the helper, and it must be an existing file named `worktree-create.sh`, else exit 2.
  With no helper, a dirty repository is skipped as `worktree-create-missing` and nothing is stashed.
  `--worktree-root` is now an optional override; unset, the helper resolves the root from the target
  repository.
- **`sync` no-scope exit 3 lists what each rung probed and the remedy per rung.** The walk prunes
  `.git` as `audit` does, a test fails when the two skip lists differ, and the skill joins the
  allowed-tools pairing gate. The consent eval now runs a dry run, an explicit go-ahead, then
  `--apply --yes`.

### Changed

- **Docs.** The README documents `sync`. `audit` owns the no-scope ladder and the README and `setup`
  point to it. `security-review.md` names the `Bidi_Control` marks and the `LC_ALL=C` control check,
  `confidence-model.md` and `official-sources.md` are corrected, and each git claim the skill bodies
  restate carries its basis, as-of date and recheck trigger.
- **Released entries 0.23.38 and 0.23.39 corrected in place.** 0.23.38 now says it re-records the
  `ls-remote` transport change released in 0.23.37 and changed no behavior. 0.23.39 no longer
  overstates how a repository with no worktree root key of its own resolves its root; 0.23.41 changed
  that.
- **`audit` default-origin rejection exit code is 3, not 2.** A run with no scope that resolves
  nothing on the no-scope ladder has exited 3 since 0.23.43. That change was never recorded. An
  explicitly supplied bad path still exits 2.

## [0.23.44] - 2026-09-28

### Changed

- **Argument hints** on `audit`, `setup` stay inside the 100-character house style
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)).
  Examples, defaults, and flag catalogs that exceeded the budget now live in the skill body.

## [0.23.43] - 2026-09-28

### Added

- **`/repo-fleet-hygiene:sync`** ([#3992](https://github.com/melodic-software/claude-code-plugins/issues/3992)).
  Bare invocation prints a dry-run plan. `--apply` fast-forwards each canonical checkout onto the
  remote default branch after one confirmation (`--yes` when there is no terminal, passed only
  after the user has seen the dry-run plan and explicitly said to go ahead). Dirty work is
  parked in a linked worktree. Non-fast-forward, dubious ownership, and a partial stash apply are
  skipped and reported. Scope with no arguments uses named paths, then `ghq` roots, then the
  working directory, else exit 3. `audit` uses that same fallback and still does not treat the
  project directory as a repo.

## [0.23.42] - 2026-09-28

### Added

- `audit --extend-skip <name>` and the config key `fleet.skipAppend` add discovery skip names to
  whichever list is in effect (the defaults, or an explicit `--skip` / `fleet.skip` list). Adding
  one name no longer means restating the defaults. `setup` documents and writes `skipAppend`.

### Changed

- The default discovery skip list now covers the package-manager cache trees `.pnpm-store`,
  `.yarn`, `.npm`, `.cargo`, `.rustup`, `.gradle`, `.m2`, `.nuget`, `__pycache__`, and `.tox`,
  alongside `node_modules`, `vendor`, and `.venv`. None of them holds a repository, and a plain
  `audit D:` on a dev drive no longer needs hand-found skips. A pnpm-store junction is no longer
  reached under the defaults, so it no longer turns the fleet verdict `BLOCKED (evidence gap)`. A
  link the operator walks into explicitly still reports `UNKNOWN`.

## [0.23.41] - 2026-09-28

### Fixed

- `audit` classifies each repository's linked worktrees against that repository's own
  `worktreeroot.path`, read with `git -C <canonical> config` so an `includeIf` override applies.
  It used one root for the whole fleet, taken from the first target that resolved one, so a
  repository whose `includeIf` set a different root had its correctly placed worktrees reported as
  `worktree-outside-configured-root`, with a remedy naming the other repository's root. A
  repository with no key of its own falls back to the project directory's key, then source-control
  `worktree_root`. When repositories resolve different roots, `worktree-root-conformance-summary`
  lists each root with its repository count.

## [0.23.40] - 2026-09-28

### Added

- **`audit` emits one fleet-level `UNKNOWN` `ls-remote-fleet-unavailable` finding when every live `ls-remote` probe in the run fails** ([#4211](https://github.com/melodic-software/claude-code-plugins/issues/4211)). Per-repository `merged-remote-branch` rows stay MEDIUM cached observations; they are not independent. Empty ls-remote (head already gone) is a successful probe and does not count as a failure. A mixed run with at least one success does not emit the fleet finding.

## [0.23.39] - 2026-09-28

### Fixed

- **`audit` classifies each repository's worktrees against that repository's own worktree root** ([#4212](https://github.com/melodic-software/claude-code-plugins/issues/4212)). One root was resolved for the whole fleet from the first target that had one. With a global `worktreeroot.path = D:/worktrees` and an `includeIf` giving the chezmoi source `~/.local/share/chezmoi-worktrees`, an audit that reached chezmoi first reported a correctly placed `D:/worktrees/github-iac-*` worktree as `worktree-outside-configured-root`. It then advised recreating it under the chezmoi root. Each canonical checkout's `worktreeroot.path` is now read with `git -C <canonical>`, which honors `includeIf`, and that repository's findings and rollup name the root it used. Version 0.23.41 changed how a repository with no key of its own resolves its root.

## [0.23.38] - 2026-09-28

### Fixed

- **Docs only.** Re-records the `ls-remote` transport fix released in 0.23.37 ([#4211](https://github.com/melodic-software/claude-code-plugins/issues/4211)); behavior is unchanged.

## [0.23.37] - 2026-09-28

### Fixed

- **`audit` can confirm `merged-remote-branch` at `HIGH` again on hosts whose Git transport lives in global or system config.** The live `ls-remote` probe went through the same wrapper as every local probe, which pins `GIT_CONFIG_GLOBAL` and `GIT_CONFIG_SYSTEM` to `/dev/null`. That also dropped a global `core.sshCommand` (Git for Windows' bundled ssh cannot reach the Windows OpenSSH agent) and a system `credential.helper`, so every probe failed. Heads already deleted upstream were then reported at `MEDIUM`, and live ones never reached `HIGH`. The probe now keeps global and system config, with the same argv allowlist and `GIT_TERMINAL_PROMPT=0`. It runs only when `remote get-url` names the same github.com repository with and without that config, so a global `url.*.insteadOf` can rewrite the transport but cannot redirect the probe to another repository. A mismatch counts as a probe failure (`MEDIUM`). Every other probe still pins global and system config.

## [0.23.36] - 2026-09-27

### Fixed

- `audit` records a `.git` marker under `--root` that is not a working tree as a `discovery-skip`
  finding and audits the rest of the fleet. It exited 2 with no report on the first such husk, for
  example the zero-byte `.git` uv writes into `packages/uv/sdists-v9`. A `--repo` target or the
  implicit default target that is not a working tree still stops the run.

## [0.23.35] - 2026-09-27

### Fixed

- `audit` on Windows Git Bash prints the `Action plan:` path and the `Apply dry-run:` plan argument
  as a native `C:/...` path through `cygpath -m`. It printed the MSYS `/tmp/...` form, which
  PowerShell, editors, and `/repo-fleet-hygiene:apply` in a PowerShell tool cannot open. Without
  `cygpath`, and on every other host, the path prints unchanged.

## [0.23.34] - 2026-09-27

### Fixed

- `audit` `display_value` walks UTF-8 byte-wise (RFC 3629) instead of the 0.23.33 regex
  allowlist, so LRM/RLM (U+200E/U+200F) and ALM (U+061C) from Unicode `Bidi_Control` escape
  too. bash 3.2 signed-byte `printf '%d' "'c"` is corrected. Em dashes and other printable
  UTF-8 still render raw.

## [0.23.33] - 2026-09-27

### Fixed

- `audit` escapes C1 controls (including the one-byte CSI), U+2028/U+2029, bidi override and
  isolate controls, and malformed UTF-8 in report values again. 0.23.32 printed them raw, so a
  crafted path could inject terminal controls. Other printable UTF-8 still prints as itself.
- A repository with no findings shows `Kind counts: none` instead of an em dash.

## [0.23.32] - 2026-09-27

### Fixed

- `audit` `display_value` no longer `%q`-escapes printable UTF-8 under `LC_ALL=C`.
  Control bytes still take the `%q` path so crafted paths cannot forge report lines.

## [0.23.31] - 2026-09-23

### Changed

- `apply` reports failed and skipped targets first, each with its reason, then the applied count.

## [0.23.30] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.23.29]

### Changed

- The allowed-tools pairing suite now prints a NOTE line for any skill that names no expected-granted arm instead of silently skipping the granted-set comparison. Exit codes and every PASS and FAIL string are unchanged.

## [0.23.28]

### Changed

- The repo-fleet-hygiene audit routes its six membership loops through the shared array-contains helper and drops unread locals and dead resets in the audit and apply scripts, with byte-identical plans, findings, and GraphQL queries.

## [0.23.27]

### Changed

- worktree-root-legacy.sh drops an unreachable no-tab branch in its promote/retire loop, worktree-create.sh merges its two drive-letter regexes, worktree-claim.sh drops an unreachable dispatch arm, landed-work.sh hoists a per-iteration reason reset, worktree-root-doctor.sh splits its list output once, and babysit-readiness-gate.sh names its unreadable-bodies failure. No behavior change.

## [0.23.26]

### Changed

- The `allowed-tools` pairing gate's header and fail message no longer give "never substituted there, inert grant" as their reason. `${CLAUDE_PLUGIN_ROOT}` does substitute in a plugin skill's `allowed-tools`, with a v2.1.0 floor. The gate is unchanged and still requires the skill-local path, because the docs establish substitution rather than runtime matching on every host.

## [0.23.25]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.23.24]

### Changed

- **The plugin's prose drops its em dashes.** Five surfaces were rewritten: this changelog, `skills/setup/SKILL.md`, and three `skills/audit/reference/` documents. Wording only, with no change to any confidence tier, finding kind, collector, or remedy string. The tier table in `confidence-model.md` keeps every finding-kind name in its first column byte-identical, so the set-equality assertion in `audit-fleet.test.sh` still compares the same names. The released sections corrected in place are 0.23.7, 0.23.5, 0.23.2, 0.23.1, 0.23.0, 0.22.2, 0.22.0, 0.21.0, 0.18.0, 0.14.0, 0.13.1, 0.12.1, 0.12.0, 0.11.0, 0.10.0, 0.9.0, 0.8.0, 0.7.1, 0.7.0, 0.6.0, 0.5.0, 0.4.1, 0.4.0, 0.3.0, and 0.2.0: their wording changed, their facts did not.
- **`confidence-model.md` says what the merged-PR signal carries instead of calling it load-bearing.** On a squash-merging fleet it is now "the signal the classification rests on", which names the thing the reader needs. The `audit` skill's eval for the same scenario was reworded with it, so the document and the answer it expects still describe the evidence the same way.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`.** The gate now defends `CHANGELOG.md`, every `skills/*/SKILL.md`, and the `skills/audit/reference/` tree.

## [0.23.23]

### Changed

- **A finding's kind is now a registry entry rather than a hand-written
  argument tuple at each call site.** Severity, confidence, the branch and
  worktree actions, and the disposition were repeated at every emit, so the
  same kind could be emitted with different severities from different places.
  One registry row per kind now carries them, and emitting a finding names
  only its kind. Four kinds that genuinely vary keep an explicit form. The
  registry is printable, so a test can assert against it rather than against a
  transcript.
- **Classifying branches and worktrees no longer probes.** Collection gathers
  the evidence and classification reads it, so the classifier is a pure
  function of arrays and can be tested without a repository.

## [0.23.22]

### Changed

- audit: still dual-reads a retired worktree-root alias so old-key-only
  machines count as configured, but reports `source: worktreeroot.path` and
  does not write git config (audit stays read-only). The rewrite peel lives
  in `scripts/worktree-root-legacy.sh`. Remedy strings name only
  `worktreeroot.path`.

## [0.23.21]

### Changed

- audit: dual-read `worktreeroot.path` then the legacy alias
  `melodic.worktreeroot` (new key wins; old-key-only still counts as
  configured). Convention-git allowlist admits both keys and both argv
  shapes (`--get-all --type=path` and `--get-all --show-origin --type=path`).
  Remedy strings name `worktreeroot.path`. Shared resolver:
  `scripts/worktree-root-resolve.sh`.

## [0.23.20]

### Changed

- Isolate the collector suite's main fleet run from the operator's own source-control worktree_root, and skip the symlink and unreadable-root cases on a host whose ln -s copies and whose chmod does not deny the owner (prompt-audit follow-up F10)

## [0.23.19]

### Changed

- `audit-fleet.sh`'s worktree-containment comment writes both drive spellings with a `<repo>`
  placeholder. The contrast it draws between the filesystem form and the git-emitted form is
  unchanged, and the org machine-specific-path detector no longer reads the example as a leaked path.

## [0.23.18]

### Changed

- audit: `reference/security-review.md` states the current posture with one dated review and a recheck trigger instead of four re-check narratives; the two facts only those narratives carried (remote-only head names in the egress list, the GraphQL and `ls-remote` allowlist shape) move into the review surfaces and adversarial checks. SKILL.md drops the issue links, "On this release", "This retires", "remains", and "as before"; the no-fallback rule is stated in the present tense; the description names five intents. `reference/confidence-model.md` drops the drift narration, the "27 of 506" figure, and the issue numbers; `reference/official-sources.md` gains a recheck trigger. Eval case 14 asserts the shipped `/repo-fleet-hygiene:apply` consumer instead of calling it unshipped.
- apply: the contract sentence drops its issue numbers.
- setup: the `check` config-presence step agrees with the audit that a bare no-scope run fails instead of defaulting to the current project; "now requires" and "currently no way" read as current rules; the `fleet.skip` replace semantics are stated once, in "Configuration grammar", with the two action paths pointing at it.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1 (docs/specs/prompt-audit-skills-2026-09.md).

## [0.23.17]

### Changed

- **`audit/scripts/audit-fleet.sh` drops three per-call subshells.**
  `select_remote`'s sole-remote fallback ran two pipelines over the same text,
  `sed | wc | tr` to answer how many remotes there are and `sed` again to answer
  which one; one read loop now collects the non-empty names into an array that
  answers both, and empty input still yields zero names and returns 1. The
  `GitHub evidence:` line's `$([[ ... ]] && echo available || echo unavailable)`
  becomes an `elif` arm, so neither branch forks. The findings JSON prints
  `${R_COUNTED[$ri]}` straight into `"audited": %s`, because that array already
  holds the JSON literal: `begin_repo_record` seeds `false` and
  `mark_repo_counted` writes `true`, so the subshell test was re-deriving the two
  strings it had been handed.
- **`apply/scripts/apply-plan.sh` reads two loops from herestrings.** The plan-line
  split and the per-unit `IFS=$'\037' read` each fed on `< <(printf '%s\n' "$x")`,
  a fork and a subshell to supply a trailing newline that `<<<"$x"` supplies for
  free. One `append_decision` call also loses a stray `${tip}` brace form, matching
  the sibling arm four lines above it.
- **Six show-ref blocks in `apply-plan.test.sh` become two assert helpers.**
  Whether a branch survived a run is the mutation evidence most cases in that
  suite turn on, and it was written out as an if/else over
  `git show-ref --verify --quiet` at six sites; `assert_branch_kept` and
  `assert_branch_deleted` take the label/repo/branch shape the file's other
  asserts already use, and each still reports through the same `pass`/`fail`.

  Declined again, as in the earlier pass: `apply-plan.sh`'s guards, ordering,
  confirmation gate and mutation invocations are untouched, including the
  duplicated `skip "canonical path missing"` arm at two sites. Folding either
  would restructure the code that decides which repositories get written to,
  which is not a tidy.

## [0.23.16]

### Added

- **The target dedupe now has a test that can fail.** `audit-fleet.sh` collapses
  a target carrying more than one finding into a single block, at three sites.
  Instrumenting every call shows 152 calls across the suite with exactly **2
  hits**, both from the one fixture that puts two findings on a single target, so
  a dedupe that stops suppressing duplicates emits that target's whole 13-line
  block twice and every count the suite checks still matches. The new assertion
  pins the block to exactly one occurrence: it passes on the real code and fails
  on the over-firing mutant. The match is whole-line, because the roll-up prints
  the same path with a `(N linked)` suffix that a substring match counts as a
  second block.

### Changed

- **`audit-fleet.sh`: three copies of an order-preserving linear scan became
  `array_contains`, and the porcelain record flush became
  `push_worktree_record`.** Checked against the pre-image over 15 adversarial
  inputs, including glob metacharacters, empty strings in every position,
  embedded newlines, a leading `-n` and interleaved duplicates: identical results
  with order preserved. Two variables that had been implicit globals are gone
  entirely.
- **`apply/scripts/apply-plan.sh`: the five mutation sites share `git_mutate`.**
  All five carried one spelling of the `GIT_TERMINAL_PROMPT=0
  GIT_OPTIONAL_LOCKS=0 git -C` prefix, confirmed by extraction; `git_probe`'s
  distinct prefix is untouched. The file-wide `SC2310` disable now names
  `git_mutate` alongside `git_probe`, since the helper adds six sites the old
  justification did not cover.
- **Both `allowed-tools-pairing.test.sh` copies in this plugin's family were
  shfmt-formatted in step.** Formatting only, established with two independent
  shell parsers whose sensitivity was proven by nine seeded semantic mutations,
  every one caught, against two controls that correctly did not fire.

### Known issues

- **The worktree-lane OID-drift gates have no coverage at either end.** Disabling
  the plan-time gate and the execution-time gate *together* leaves the suite at 23
  passing, 0 failing. The branch lane is covered by that pairing (2 failures), but
  the worktree lane is not covered at all. Pre-existing; this is the first time it
  was measured.
- **Two `array_contains` over-fire mutants survive the suite**: a never-matching
  scan at the `repo_verdict` site alone is genuinely equivalent (zero difference
  in any artifact the suite writes), but a prefix-glob comparison escapes
  undetected.
- **Drift across the five-copy `allowed-tools-pairing.test.sh` family fell in
  net** (252 differing lines to 228, with four copies now differing pairwise by
  exactly their `SKILLS=` line) **but grew by 12 lines against the `repo-hygiene`
  copy**, which is a genuine superset and now the family's only unformatted
  member. No cross-plugin consolidation was made, and the drift gate still
  reports the family as differing rather than identical, which is what keeps it
  green.

## [0.23.15]

### Changed

- **setup:** after a team-layer write, re-run the tracked-file pair
  (`git check-ignore -v` no match AND `git ls-files --error-unmatch` exit 0).
  Non-zero `ls-files` means written but untracked: commit it to share with
  the team, never success. When `--config` points at a file in another
  worktree, both probes run with `git -C` in that worktree, not the current
  project's index.

## [0.23.14]

### Changed

- **Comment-residue cleanup (`/code-tidying:audit-comment-residue`).** History narration, plan/session references, and stale back-references in code comments rewritten as present-tense rationale or removed. Comment-only, no behavior change.

## [0.23.13]

### Changed

- **The first audit-report bullet parses on the first read.** Its parenthetical opened with a
  subordinate clause, ended a sentence inside itself, and then ran twenty more words before closing.
  Docs-hygiene sweep, L8-write-for-humans.
- **The capability table's availability column stops carrying release records.** Four rows read
  `Shipped in <PR> / <issue>`, which tells a reader when a capability was built rather than what the
  plugin does. They now read `Shipped`; the release records are in this file. Docs-hygiene sweep,
  L8-write-for-humans.

## [0.23.12]

### Changed

- **Behavior-preserving simplification pass (repo-wide batch-simplify).** Removed two
  never-called functions from `skills/audit/scripts/audit-fleet.sh`
  (`update_repo_canonical`, `print_finding_block`; no literal, fragment, dynamic, or
  test-sourced reference anywhere in the repo, and the arrays they touched keep their live
  data paths), and corrected `skills/apply/scripts/apply-plan.test.sh`'s stale section-4
  comments to describe the actual non-tty confirmation-stop flow. Both suites, both fleet
  CI gates (doc grammar, 40-kind finding coverage), and shellcheck green.

## [0.23.11]

### Changed

- **Repo-wide `/ai-slop:audit fix` pass (#3359).** The `setup/SKILL.md` phrase
  "not merely aliased but unreachable" tightened to "unreachable outright"; the
  aliasing case is carried by the surrounding two-case structure.

## [0.23.10]

### Changed

- **Instruction-surface de-slop (#2891, repo-fleet-hygiene cluster).** Rewrote this plugin's
  `README.md` and every `SKILL.md` to drop em dashes under the repo's zero-tolerance house
  policy, using `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence,
  never parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change.

## [0.23.9]

### Changed

- **setup:** normalized restated setup-contract prose (preamble, probe-ladder
  opening, never-writes boundary, and/or headless-reconfigure recipe as present) to the
  canonical fleet wording, keeping the operable text inline with a provenance-only citation
  (whole-repo extract-ssot batch, #2698).

## [0.23.8]

### Changed

- **Fixture-building tests clear inherited git environment (#2872).** Suites
  that build a git fixture now unset `GIT_DIR`, `GIT_WORK_TREE`, and
  `GIT_CONFIG` so an inherited environment cannot write the fixture identity
  into the caller's repository. Test-only; no plugin behavior change.

## [0.23.7]

### Changed

- **`setup`: the real-audit hand-off names the Skill tool (#3002).** Step 5's "hand off to
  `/repo-fleet-hygiene:audit`" became "hand off by invoking `/repo-fleet-hygiene:audit`
  via the Skill tool". That step is the route taken when the user wants the end-to-end fleet
  walk this skill deliberately never runs. The target is `disable-model-invocation: false`, so
  the rubric's invocation-reach invariant permits it. Wording only: the refusal to run the
  collector for verification, and the reason for it, are unchanged. The `audit` skill's own
  "Handoff (not executed here)" integration table is deliberately untouched. Its column heading
  says it does not execute, which the rubric classes as a mention. Rule:
  `docs/conventions/invocation-mode/README.md` ("Cross-skill invocation phrasing"), now
  unconditional after the fleet sweep.

## [0.23.6]

### Changed

- **Explicit `disable-model-invocation` on `audit` (#2968).** The skill now states the
  invocation mode the harness already applied for an absent key (`false`), so the choice is
  auditable and gated by `skill-quality:check` check 24. No behavior change. Rubric:
  `docs/conventions/invocation-mode/README.md`.

## [0.23.5]

### Fixed

- `audit-fleet.test.sh`: the unreadable-discovery-root case no longer reports a false FAIL when the
  suite runs as uid 0. Root bypasses the permission bits the case asserts on, so `chmod a-rx` leaves
  the directory traversable, the run legitimately succeeds, and the assertion reported a product
  defect that does not exist. The case is now skipped as root with its reason named. CI is
  unaffected. GitHub-hosted Ubuntu runners execute as a non-root user, so the assertion still
  discriminates there; only root containers (a common local and cloud-session shape) see the skip.

## [0.23.4]

### Fixed

- **`audit` human-relays `/repo-fleet-hygiene:apply` (#2940).** Apply is
  `disable-model-invocation: true`; operative instructions that told the agent to execute,
  prefer, or hand execution to `:apply` now tell the user to run
  `/repo-fleet-hygiene:apply`. Ownership prose ("Actual fleet mutation belongs to …")
  unchanged.

## [0.23.3]

### Changed

- Behavior-preserving simplifications from the repository-wide batch-simplify pass:
  duplicated helpers folded, dead code and redundant constructs removed, no functional
  change. Every group was verified by a fresh-context verifier agent against the
  plugin's own test suite.

## [0.23.2]

### Changed

- **The `.git` discovery skip is documented as defense in depth, and defended by a test that can
  actually fail (#2844).** `should_skip_dir_name`'s unconditional `.` / `..` / `.git` arm is
  unreachable from its only caller: the child loop's globs (`*`, `.[!.]*`, `..?*`) can never
  yield `.` or `..`, and for `.git` the nested-repository early return fires first on the
  identical path and predicate. The arm stays as defense in depth against a future refactor of
  that early return, and both it and its call site now say so. The discovery-level case
  `--skip omitting .git still skips .git and reaches vendor/` was replaced by a direct
  `should_skip_dir_name` contract assertion, because that case passed identically with the `.git`
  change reverted, as did all nine cases in the skip block. No runtime behavior changes.
- **`security-review.md` names the `gh` timeout constants instead of restating them as literals
  (#2845).** The Accepted data-egress item said "a 30-second deadline plus a five-second KILL
  grace"; it now names `GH_TIMEOUT_SECONDS` and `GH_KILL_AFTER_SECONDS`, the constants that own
  those values, the same drift vector #2709 and #2825 closed elsewhere in that document. The
  aliased-GraphQL rate claim is qualified to the alias count it was actually measured at.
- **Declared in-place correction to the released `## [0.23.1]` section (#2388 sanction).** Its
  `.git` bullet moved from `### Fixed` to `### Changed`, and its causal clause ("so reaching a
  repo under `vendor/` cannot start walking `.git` internals") was replaced: the end state was
  true, but the claim presented as newly established a guarantee the nested-repository early
  return already provided, and the behavioral delta was zero. No other released entry is touched.

## [0.23.1]

### Changed

- **`.git` is now an unconditional discovery skip (#2826).** The nested-repository early return
  already stopped discovery descending into any directory holding a `.git` marker, so this
  changes no observable behavior; making `.git` unconditional is defense in depth against a
  future refactor of that return, not a fix for a reachable exposure. Replace semantics are
  unchanged; the replaceable default list is `node_modules`, `vendor`, `.venv`; to extend, pass
  those three plus extra names. (Corrected in 0.23.2, see #2844.)

### Fixed

- **security-review.md no longer restates the aliased-GraphQL page size as a literal `100`
  in a current-state claim (#2825).** The Accepted egress sentence now names
  `MERGED_PR_GRAPHQL_ALIAS_PAGE`, matching the live collector constant (historical literals
  in the 2026-07-31 re-check paragraph are unchanged).

## [0.23.0]

### Added

- **Configurable discovery skip list via `--skip` / `fleet.skip` (#2712).** Repeatable CLI
  `--skip <name>` and config `fleet.skip` replace the default directory-name skip list
  (`.`, `..`, `.git`, `node_modules`, `vendor`, `.venv`) rather than appending, so an operator
  can shrink (reach a repo under `vendor/`) or extend (skip a differently named vendored tree).
  CLI and config compose additively with each other like other scope inputs. Values must be bare
  directory names; empty values (including a bare `skip =` config line) and path separators
  hard-fail. `.` and `..` stay skipped
  unconditionally. Nested-repository early return (stop descending when a directory carries a
  `.git` marker) is documented in the audit skill. Setup `apply --skip` writes `fleet.skip`.

## [0.22.5]

### Fixed

- **Symlinked/junctioned intermediate directories under discovery are disclosed, not silent (#2711).**
  Discovery still does not follow links. Each skipped intermediate symlink (or Windows directory
  junction, which tests as a symlink under Git Bash) becomes an `UNKNOWN` `discovery-symlink-skip`
  finding and is counted on the `Discovery skips:` header line. Symlinked discovery roots remain
  refused as before. Fleet-level `UNKNOWN` findings (including these skips) now also move the
  overall `Fleet verdict` off `CLEAN`, so a root whose only content is a skipped symlink cannot
  report a clean walk.

## [0.22.4]

### Fixed

- **Audit `Scope:` header no longer conflates `--root` and `--repo` counts (#2710).**
  Provenance now reports each flag's count separately (omitting zeros) so a
  `--repo`-only invocation cannot read as mixed `--root/--repo` scope.

## [0.22.3]

### Fixed

- **security-review.md no longer names deleted REST-era `MERGED_PR_BATCH_LIMIT` /
  `MERGED_PR_HEAD_LIMIT` constants (#2709).** The live GraphQL collector constants
  (`MERGED_PR_GRAPHQL_ALIAS_PAGE`, `MERGED_PR_GRAPHQL_JQ`) are documented instead,
  with historical wording for the retired names so an auditor is not sent looking
  for symbols that do not exist.

## [0.22.2]

### Fixed

- **Exact-OID merged evidence on a protected branch is no longer computed and discarded (#2687).**
  A branch carrying a `MERGED` PR whose `headRefOid` equals the local tip fell through both arms
  of the match block when it was also protected: `merged-worktree` requires a non-main worktree,
  and `merged-local-branch` requires `protected=false`, so a branch checked out in the main
  worktree, or the canonical checkout's current branch, satisfied neither and emitted nothing.
  The weaker `merged-pr-tip-drift` below carries no protection guard and did emit, so silence on
  the strong path read as "nothing merged" rather than "merged, but protected". A new `HIGH`
  `merged-protected-branch` finding reports it and names which protection applies. It is `HIGH`
  because the evidence is the same successful `MERGED` PR with an exact `headRefOid` match that the
  sibling kinds carry, and the confidence model separates evidence strength from disposition. The
  protection rule is unchanged: the kind is absent from `branch_action_kind()`, so it never becomes
  a cleanup candidate, inflates a rollup count, or enters an action plan. Only the main-worktree
  and current-branch protections are reachable; the default branch is excluded from merge-evidence
  collection upstream and never reaches this classification.

## [0.22.1]

### Fixed

- **Documented audit argument grammar restored after a silent prose revert (#2599).** Bare
  positional paths and drive roots, `--project-dir` as a config rung only, the hard no-scope
  failure, and the `bare-repo-with-working-tree` handoff row again match `audit-fleet.sh` (the
  #2646 rebase had carried pre-#2638 skill prose forward). README / plugin / skill copy no longer
  claim machine-wide no-argument discovery as shipped; Quick start uses an explicit `--repo`.

## [0.22.0]

### Added

- **`/repo-fleet-hygiene:apply` executes a prior audit action plan behind one gate (#2597).**
  New skill + `apply-plan.sh` consume the machine-readable plan from `:audit` (`--plan-file`).
  Default is dry-run with live OID refresh; `--apply` requires interactive confirmation or
  `--yes` for non-interactive consent. One confirmation covers the whole fleet plan. Branch
  deletes run before worktree cleanups. Mutable tips are re-derived immediately before every
  delete; OID drift, missing plan OIDs, protected/current/attached branches, and dirty/unpushed
  worktrees skip fail-closed. Batched `merged-local-branch` deletion is owned here so
  `audit-fleet.sh` stays read-only (no execute flag on the auditor allowlist) and
  `repo-hygiene:clean` keeps its per-branch interactive deletion model.

### Changed

- **Fleet cleanup-plan contract marked shipped.** README epic table and audit skill prose point
  operators at `:apply` for execution; audit `--apply-plan` remains the read-only approval
  artifact.

## [0.21.1]

### Fixed

- **Bare-repo-with-working-tree coverage restored in the audit suite (#2656).** The collector
  still emitted the finding after the #2633/#2640 rewrite, but the suite no longer asserted
  `Finding: bare-repo-with-working-tree` under `--detail`. Coverage is restored, and the
  out-of-suite finding-kind gate now requires that needle (not a bare token / `F_KIND`
  mention) so false-green setup references cannot satisfy it.

## [0.21.0]

### Fixed

- **Worktree layout naming matches `/source-control:worktree create` (#2606 review).** Expected
  dirnames use `origin` only (else `<checkout-basename>-<slug>`); under-root paths whose basename
  already carries the create-time `<owner>-<repo>-<slug>` / `<repo>-<slug>` prefix stay conforming
  after branch rename or detach instead of recomputing layout from porcelain's current branch.

### Added

- **Worktree-root conformance against the configured convention (#2606).** The audit reads
  `melodic.worktreeroot` (git config, gated on `rev-parse --git-dir`, attributed with
  `--show-origin`) when present on the first resolvable TARGET, else source-control's
  `worktree_root` (`CLAUDE_PLUGIN_OPTION_*` or user `pluginConfigs`). Linked worktrees that pass
  existence and root-verifiability checks are classified as conforming, outside the root /
  wrong `<owner>-<repo>-<slug>` (or `<repo>-<slug>` without origin) layout (expected location named;
  physical-path comparison so symlink aliases of the configured root do not false-positive), or
  tool-owned (Codex/Cursor). Missing / unverifiable / non-root registrations keep their own findings
  and are excluded from conformance denominators. The collector uses one fleet-wide root
  (intentionally different per-repository `includeIf` roots are not modeled). When `pluginConfigs`
  cannot be read because `jq` is missing, emit `UNKNOWN` `worktree-root-pluginconfigs-unreadable`
  instead of a false unconfigured report. When no root is configured, placement is reported without
  asserting a convention. Per-repository and fleet rollups always state the classifiable counts,
  including when every classifiable linked worktree already conforms.

## [0.20.0]

### Added

- **`merged-remote-branch` findings for heads still on origin after merge (#2607).** When
  `delete_branch_on_merge` is not enabled (or a remote head survived), the collector reports merged
  remote branches that remain on the configured remote and hands off exact cleanup guidance.
  Enabling GitHub auto-delete remains complementary and is not changed by this release.

### Fixed

- **`merged-remote-branch` requires live remote proof for HIGH (#2607 review).** A last-fetched
  remote-tracking tip match alone does not prove the head still exists after merge-and-auto-delete
  without a pruning fetch. The collector now runs allowlisted `git ls-remote --heads` before HIGH;
  probe failure demotes to MEDIUM (cached observation); empty ls-remote emits no finding.

## [0.19.2]

### Changed

- **The plugin contract now matches its fleet-level job (#2597).** README, manifest, and audit-skill
  framing assign machine-wide discovery, evidence rollup, and action-plan handoff to
  `repo-fleet-hygiene`, while per-repository branch/worktree decisions and cleanup remain with
  `repo-hygiene` and `source-control`.
- **The fleet cleanup-plan boundary is explicit.** The machine-readable rollup from #2608 is on
  `main`; a future consumer groups repository-qualified actions for the sibling owners, requires one
  explicit fleet confirmation, and re-derives mutable OIDs before execution. This release still
  refuses to invent an execute/auto-delete mode until that consumer ships.
- **Remaining unshipped epic capabilities are named as contracts, not advertised as commands.**
  Worktree-root conformance (#2606) remains a child-issue contract. GraphQL merge evidence (#2604)
  and rollup/handoff framing (#2608/#2609) are on `main`; merged remote branches (#2607) track the
  open follow-up PR.

## [0.19.1]

### Changed

- **Bare paths and drive roots are valid discovery roots (#2599).** A positional `<dir>` (including
  Windows drive roots such as `D:`) is equivalent to `--root <dir>` (normalized to `D:/`). Symlinked
  discovery roots are refused. A `--root` that exists but is not readable/executable hard-fails with
  `discovery root is not traversable` instead of recording a `ROOT_LABEL` and reporting a clean empty
  audit. An empty walked root remains a valid zero-repository audit.
- **No-argument audits no longer fall back to the session project directory (#2599).** Without a
  bare path, `--root`/`--repo`, or config-supplied `fleet.root`/`fleet.repo`, the collector hard-fails
  and names how to set scope (`/repo-fleet-hygiene:setup apply` or explicit CLI roots). This is a
  breaking change for bare `/repo-fleet-hygiene:audit` invocations that previously audited
  `$CLAUDE_PROJECT_DIR` as an implicit `--repo`.

## [0.19.0]

### Fixed

- **Restore aliased GraphQL merge evidence, per-repository rollup, and fleet action plans after
  the #2633 squash regression.** The bare-repo merge accidentally replaced the collector with a
  pre-GraphQL script, dropping `MERGED_PR_GRAPHQL_*`, rollup/`--apply-plan`, and related tests
  while the changelog still documented 0.17.0/0.18.0 behavior. Re-integrates those surfaces with
  `#2602` bare-repo classification and `#2598` discovery-skip degradation.

## [0.18.2]

### Added

- **`bare-repo-with-working-tree` finding (#2602).** A path with `core.bare=true` that still has
  populated working-tree content or registered linked worktrees is classified as `MEDIUM` manual
  review instead of rejected as "not a Git working tree". The finding names
  `git config --local core.bare false` as the preferred remedy and states that linked worktrees are
  unaffected. Discovery and `--repo` no longer abort the whole run on this administrative anomaly.
  Ordinary `git init --bare` hubs (administrative entries at the repository root, no `.git`
  subdirectory) are not this finding.

## [0.18.0]

### Added

- **Per-repository rollup is the default audit presentation (#2608).** The report opens with a
  fleet header and a per-repository rollup of counts by finding kind, plus an explicit
  `CLEAN` / `N candidates` / `BLOCKED (evidence gap)` verdict (and a fleet verdict). Per-item
  evidence moves behind `--detail`, where findings are collapsed to one entry per target so a
  path that carries both `locked-worktree` and `worktree-nested-in-repository` is triaged once.
- **Fleet-scale action plan + `--apply-plan` dry-run (#2609).** Every audit writes a
  machine-readable action-plan JSON (path via `--plan-file`, otherwise a temp file named in the
  report) that lists recommended skill invocations once per repository: `/repo-hygiene:clean git`
  for merged local branches, `/source-control:worktree cleanup --dry-run` for worktree candidates.
  They are ordered so branch cleanups precede worktree cleanups. `--apply-plan PATH` re-renders that plan as
  a single-gate dry-run approval artifact; producing or applying the plan never mutates. Re-derive
  OIDs at real execution time.

### Fixed

- **Plan JSON preserves UTF-8 paths (#2608/#2609 review).** `json_escape` no longer turns each
  non-ASCII UTF-8 byte into a separate `\u00XX` code point (which mojibaked paths such as `répô`);
  ASCII controls stay escaped and UTF-8 sequences pass through intact.
- **Action-plan targets are real array elements (#2609 review).** Paths may legally contain
  newlines, and bash scalars cannot store NUL, so in-band delimiters are unsafe. Targets are kept
  as parallel `ACTION_TARGET_OWNER` / `ACTION_TARGET_VALUE` entries so one path cannot forge several
  plan targets.
- **Unwritable `--plan-file` fails closed (#2609 review).** A failed plan redirection now exits
  nonzero via `fail` before the report claims `Action plan: <path>` or prints an `--apply-plan`
  command for a missing artifact.
- **Rollup candidates track actionable kinds (#2608 review).** `N candidates` / fleet candidate
  counts follow `merged-local-branch` and worktree cleanup plan kinds, not mere HIGH/MEDIUM
  confidence, so manual-review findings such as `locked-worktree` or `merged-pr-tip-drift` no longer
  inflate candidates while `Actions: none`.

## [0.17.0]

### Changed

- **Merged-PR evidence uses aliased GraphQL and retires REST window/privacy findings (#2604).** One
  `gh api graphql` query per repository page (≤100 exact `headRefName` aliases, `first:1`,
  `states:[MERGED]`) replaces per-repo `gh pr list --state merged` and the privacy-gated `--head`
  fallback. Measured rate cost stays 1 per call. Retires `merged-pr-window-truncated` and
  `merge-evidence-privacy-gated`. Fail-closed `github-pr-evidence-unavailable` when GraphQL fails.
  Branch matching stays exact (`feature/auth` never conflates with `feature/auth-v2`).

## [0.14.1]

### Fixed

- **Discovery husks under `--root` no longer abort the fleet (#2598).** A path discovered beneath a
  `--root` that is unreadable or not a Git working tree (despite a `.git` marker) now degrades
  per-entry like a stale config entry: the audit continues, the header reports
  `Discovery skips: N non-repository, M unreadable`, and each `.git` husk becomes an `UNKNOWN`
  `discovery-skip` finding. An explicitly supplied `--repo` that is not a working tree still
  hard-fails. SKILL.md graceful degradation and the confidence-model tier table updated to match.

## [0.14.0]

### Changed

- **Worktree disposability ownership moves to `source-control:worktree` (#2605).** Linked unlocked
  worktrees with reliable admin emit one `MEDIUM` `worktree-status-handoff` per repository naming
  those paths and routing to `/source-control:worktree status` (stranded / unknown / safe). The
  collector no longer emits `reclaimable-worktree` or `worktree-disposability-unverifiable` from
  `git status --porcelain`. When `source-control` is absent, name the listed targets and the missing
  collaborator. Do not substitute a weaker verdict. Retires the weaker fleet-local reclaimable axis
  relative to #2601's ignored-files hardening of that same finding.

## [0.13.2]

### Fixed

- **Moved-identity checkouts keep branch and worktree analysis (#2600).** Emitting
  `github-remote-moved` no longer reads as a silent stop: evidence states that classification
  continues against the resolved `full_name`, and the collector regression fixture requires both
  `merged-worktree` and `merged-local-branch` exact-OID findings from that resolved identity.

## [0.13.1]

### Fixed

- **`merged-pr-tip-drift` evidence no longer claims commits "may never have been pushed" (#2603).**
  Absence from the last-fetched remote-tracking ref does not prove the tip was never on GitHub.
  Post-merge head deletion plus prune is the common case, and the tip object may still exist on the
  remote. The non-matching push-state clause now states that the tip differs from the merged PR
  `headRefOid` and that commits may still be on the remote.

## [0.13.0]

### Added

- **`reclaimable-worktree` finding (#1776).** Linked, unlocked worktrees with reliable admin and an
  empty `git status --porcelain` at the work-tree root emit `MEDIUM` evidence for a worktree cleanup
  dry-run handoff. Working-tree cleanliness is not proof the checkout is still wanted; stash list is
  deliberately out of scope. A failed status probe emits `UNKNOWN`
  `worktree-disposability-unverifiable`.

## [0.12.1]

### Fixed

- **`merge-evidence-privacy-gated` handoff no longer prescribes impossible remedies (#1796).** The
  aggregate handoff had told operators to push or re-fetch pruned branches to "restore remote
  evidence". But for the dominant population (merged heads auto-deleted on GitHub, then pruned
  locally) re-fetch cannot restore a ref that no longer exists upstream, and the skill boundary
  forbids suggesting `git fetch` inline. The handoff now distinguishes never-pushed locals (push,
  then rerun) from auto-deleted merged heads (verify merge state with
  `gh pr list --repo github.com/<owner>/<repo> --state merged --head <branch> --json headRefOid`
  per named branch and confirm `headRefOid` equals the local tip; merged PRs stay queryable after head
  deletion). Matching prose updates in `SKILL.md`, `confidence-model.md`, and eval expectations.

## [0.12.0]

### Fixed

- **`setup`'s verify step stays within its own boundary (#1801).** `apply` step 5 now enumerates the
  config-only `check` probes: parse validity, per-entry path resolution, `maxDepth`, and identity
  normalization. It explicitly forbids invoking the collector. A genuine end-to-end proof remains an
  opt-in handoff to `/repo-fleet-hygiene:audit`, stated as a real audit.
- **`setup` can set `maxDepth` through its argument grammar (#1801).** The body now documents
  `--max-depth <1..12>` alongside the frontmatter `argument-hint`, so the skill that owns the config
  file can write `[fleet] maxDepth` without hand-editing.
- **Cross-volume fleet roots no longer read as consumer error (#1801).** When a Windows fleet root sits
  on a different volume from the config file, the gotcha now states that the absolute path is the only
  honest form and names remedies when a path-portability guard still rejects it: colocate on one
  volume, exempt the file or path, or keep a user-global config outside the guard's scan.

## [0.11.0]

### Fixed

- **`/repo-fleet-hygiene:audit`'s grant has been dead since #1798 "fixed" it, for a reason nobody
  filed: a quote mismatch.** That issue corrected the variable half
  (`${CLAUDE_PLUGIN_ROOT}` → `${CLAUDE_SKILL_DIR}`) and explicitly parked quoting as "Unverified, not
  asserted." The shipped rule wrote the path unquoted,
  `Bash(bash ${CLAUDE_SKILL_DIR}/scripts/audit-fleet.sh *)`, while the body ran
  `bash "${CLAUDE_SKILL_DIR}/scripts/audit-fleet.sh" …` with the path quoted. A Bash rule is matched
  against the literal command string, so the character after the wrapper name is a closing quote
  where the rule expects a path: the grant never matched, and the fleet audit has been prompting or
  falling to the classifier ever since.

  The remaining half of #1798's advice, "drop the `bash` prefix only", would not have fixed it
  either, and that correction is the point. `bash` is not among the wrappers Claude Code strips
  before matching (`timeout`, `time`, `nice`, `nohup`, `stdbuf`, `command`, `builtin`, `noglob`), so
  a rule without `bash` stops matching a body that still says `bash <path>`, and dropping the prefix
  addresses nothing about the quoting. The change is **paired** on both axes: the body invokes the
  script directly and unquoted, and the rule names that exact string,
  `Bash(${CLAUDE_SKILL_DIR}/scripts/audit-fleet.sh:*)`. The arguments the skill passes stay quoted
  individually. It is a prefix rule, so their quoting does not affect the match.

### Added

- **`scripts/allowed-tools-pairing.test.sh`**, which encodes the failure #1798 could not assert:
  besides rejecting an interpreter-led grant and `${CLAUDE_PLUGIN_ROOT}` in `allowed-tools`, it fails
  on a quoted bundled-script path in any skill markdown, because an unquoted rule will not match one.

## [0.10.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.9.0]

### Added

- **Three worktree findings the collector could not previously express.**
  `worktree-not-a-root` (HIGH) fires when a registered path exists but
  `git rev-parse --show-prefix` is non-empty: the path is a subdirectory of a work tree rather than
  its root, so every `git -C` probe of it answers with the CONTAINING repository's state at exit 0.
  That is indistinguishable from a healthy clean worktree, and it is the shape that makes a
  leftover directory read as safe to remove. `worktree-root-unverifiable` (UNKNOWN) covers the
  case where that probe itself fails; both stop worktree classification for that registration
  rather than describing the wrong repository. `worktree-nested-in-repository` (MEDIUM) reports a
  non-main registration whose root sits inside the canonical checkout's own working tree instead
  of at an external root, the placement that makes a read matching a path-scoped rule's glob also
  load the parent checkout's copy of that rule.

  `rev-parse --show-prefix` joins the probe allowlist, matching `--show-toplevel`'s shape:
  read-only, operand-free, fixed arity. The containment test resolves the canonical checkout
  through git rather than reusing the discovered path, so both operands come from one source. A
  filesystem-derived path and a git-emitted one differ by drive spelling on Windows, and the
  comparison would silently never match.

### Fixed

- **A bare-clone hub silently skipped the placement check.** `canonical_top` is resolved with
  `git rev-parse --show-toplevel`, which fails on a bare repository by design, so
  `worktree-nested-in-repository` was never evaluated for any registration under a bare hub and
  nothing said so. A placement check that quietly did not run reads identically to one that ran
  and found nothing. A bare hub is now recognized as such (it has no working tree for a worktree to
  be nested inside, so the skip is legitimate) and any OTHER failure to resolve the working-tree
  root emits `worktree-placement-unverifiable` (UNKNOWN), matching what every sibling probe in the
  same function already does. `--is-bare-repository` joins the probe allowlist in the same
  read-only, operand-free, fixed-arity shape as `--show-toplevel` and `--show-prefix`.

- **`worktree-root-unverifiable` had no test coverage.** The mock's `--show-prefix` arm returned
  success for every input, so the collector's probe-failure branch was dead code as far as the
  suite was concerned. A regression in it, a wrong confidence tier, message drift, or a dropped
  `continue` that let the wrong-repository probes run anyway, would have gone undetected. A
  fixture now fails that probe, following the same shape the suite already uses for the worktree
  inventory.

- **The SKILL.md handoff row overstated what one of two findings proves.** It asserted that "every
  `git -C` probe describes the containing repository" for `worktree-not-a-root` AND
  `worktree-root-unverifiable`, but that is established only for the former. The latter's probe
  FAILED, so root-ness is unproven rather than disproven, which `confidence-model.md` already
  stated correctly. The two now have separate rows.

## [0.8.1]

### Fixed

- **The merged-PR evidence window now covers busy fleet repositories (#1795).** The
  repository-scoped `gh pr list --state merged` query now covers the most recent 1000 PRs instead
  of 200 while preserving the existing `UNKNOWN merged-pr-window-truncated` disclosure when that
  finite cap binds. The batch and exact-head limits are shared with the probe allowlist so their
  admitted arguments cannot drift from the call sites.

## [0.8.0]

### Fixed

- **Canonical resolution can no longer select a linked worktree (#1797).** Discovery reaches a
  linked worktree and its own main worktree through the same glob, and both map to one
  `--git-common-dir` dedup key, so the winner was decided by glob order. A sibling whose directory
  name sorts before the canonical one under `LC_ALL=C` therefore became "Canonical", and every
  emitted handoff carries that path, so per-repository cleanup would be aimed at a checkout that is
  not the repository of record, while the real canonical checkout was deduplicated away and never
  reported. `add_target` now resolves each candidate to its main worktree, read as the first record
  of `git worktree list --porcelain` (which lists the main worktree first wherever it runs), before
  the dedup tie-break. `rev-parse --show-toplevel` cannot make this distinction: inside a linked
  worktree it returns the linked root. The extra probe is gated on the candidate's `.git` being a
  file rather than a directory, so an ordinary fleet sweep pays nothing per repository. The
  operator named one path and the report is about another, so the substitution is disclosed rather
  than applied silently, on one `Resolved to main worktree:` header line per repository naming
  every path that resolved into it. Several worktrees of one repository therefore cannot read as
  several repositories against the discovered count. Evidence rule 1 in both skills is corrected
  to match.

  The porcelain's first record is **not** always a checkout, and three ordinary shapes all present a
  `.git` file so they reach the retarget: a submodule reports the superproject's
  `.git/modules/<name>` administrative directory, `--separate-git-dir` reports the detached git
  directory, and a worktree of a bare repository reports the bare repository. Adopting any of them
  would aim every handoff *inside* another repository's administrative directory, the precise harm
  this retarget exists to prevent. The porcelain's answer is therefore re-resolved as a working tree
  before it is adopted: bare and `--separate-git-dir` fail that probe and are skipped, a submodule
  resolves back to the path already held and self-cancels, and a genuine linked worktree retargets.
  All four shapes are pinned by regression fixtures.
- **The `allowed-tools` grant used a variable that is not substituted there (#1798).** The rule named
  `${CLAUDE_PLUGIN_ROOT}`, which the skills documentation does not list among the variables
  substituted in skill content or `allowed-tools` Bash rules. Only `${CLAUDE_SKILL_DIR}` and
  `${CLAUDE_PROJECT_DIR}` are. The rule stayed a literal string, never matched the real invocation,
  and the skill's one permission grant was inert in a workflow built for unattended sweeps. Both the
  grant and the documented invocation now use `${CLAUDE_SKILL_DIR}`.
- **The project-scoped config rung is reachable again (#1798).** The collector read
  `CLAUDE_PROJECT_DIR` from its own environment, where it is not provided. That variable is
  documented for hooks, MCP stdio servers, and skill content, not for Bash tool invocations. The
  project rung of the config ladder therefore resolved against nothing, and the zero-argument
  fallback silently became `$PWD`, an agent session's incidental working directory. The skill body
  now passes `--project-dir "${CLAUDE_PROJECT_DIR}"`, where the documented substitution applies; the
  environment variable is still honored for callers that genuinely have it, and a value left as an
  unexpanded `${...}` placeholder counts as absent. When no project directory resolves, the run
  stops with the scope remedies instead of auditing whatever directory the shell was sitting in.
- **Report text no longer asserts things the run contradicts (#1800).** The header printed a fixed
  `Config: none (… current-project scope)` literal that could contradict the very next lines. It
  claimed project scope on a run whose scope came from `--root`, and described a mode that was not
  reachable at all. A computed `Scope:` line now names each rung that actually contributed and its
  entry count, which also discloses that config-supplied scope is additive to CLI-supplied scope.
  `Mutation count: 0` was a hardcoded literal that would have read identically in a build that
  mutated; it is replaced by a statement of the enforcing mechanism (the read-only git/gh command
  allowlists), because a real counter would undercount. Most probes run inside command
  substitution, so increments are lost with the subshell. On Windows, MSYS-style `/c/...` paths are
  converted to `C:/...` for presentation only, since the report is actionable text whose paths get
  pasted into tools that reject the MSYS form. The two differently-scoped `repositories` counts are
  now labeled distinctly (`Repositories discovered (audit targets after deduplication)` and
  `repositories_audited`). An empty `--root`/`--repo`/`--config` value stops the run rather than
  being counted toward the scope the header reports and then skipped by the discovery loops.
- **`setup`'s verify step no longer violates `setup`'s own boundary (#1801).** `apply` step 5
  prescribed running the collector, which is the full fleet walk the skill states it never performs:
  minutes of per-repository network queries in a step described as validating that a config parses.
  Verification is now config-only (parse validity plus per-entry path resolution); an end-to-end run
  is an explicit handoff to `/repo-fleet-hygiene:audit`.
- **`setup` can set `maxDepth` (#1801).** The grammar `setup` documents and owns includes `maxDepth`,
  and the collector implements `--max-depth`, but `setup`'s argument grammar had no way to write it,
  so a consumer needing a non-default depth had to hand-edit the file `setup` manages. `--max-depth`
  is now part of `setup`'s grammar, and `--max-depth` was missing from the audit skill's
  `argument-hint` as well.

### Changed

- **A truncated merged-PR window is disclosed (#1803).** The batched merged-PR query returns at most
  200 rows; a repository with more merged history silently lost the remainder, and a branch merged
  before the window then produced no merged finding, indistinguishable in the report from a branch
  that was never merged. A full window now emits `merged-pr-window-truncated` (`UNKNOWN`) saying
  that absent merged findings in that repository are unproven. It cannot distinguish "exactly 200"
  from "far more" and deliberately errs toward warning.
- **The confidence model documents every finding kind and what the tiers rest on (#1799).** The tier
  table covered 12 of 24 emitted kinds, so a consumer meeting an untabulated kind had no documented
  disposition. It now covers all 25, and a test asserts set equality in both directions between the
  table and the collector's emitted kinds, so this drift is a test failure rather than a later
  discovery. `ACKNOWLEDGED` is documented as a prominence demotion of an `UNKNOWN`, not a fifth
  confidence value. Evidence rule 3 now describes the mechanism that actually runs, one batched
  query per repository plus a privacy-gated per-branch fallback, rather than a per-branch
  authoritative query. Two undisclosed dependencies are stated: the `LOW` ancestry tier is near-inert
  under squash merges, and `missing-worktree` versus `prunable-worktree` turns on the user-tunable
  `gc.worktreePruneExpire` window rather than on evidence strength. The two reference files that had
  no pointer from the hub are now linked.

### Added

- **Behavioral coverage for the failures a real fleet produced (#1803).** The suite exercised the
  documented happy path while a single 11-repository run surfaced defects none of it could reach.
  New executable assertions cover canonical selection against an earlier-sorting linked worktree
  (constructed red first), the computed scope-provenance line, merged-PR window truncation,
  unauthenticated-`gh` degradation, and tier-table/collector drift. New model-graded evals cover
  privacy-gated branches as unverified rather than unmerged, squash-merge semantics, worktree
  disposability as deliberately out of scope, and, for `setup`, config-only verification,
  cross-volume paths, and `maxDepth`.

## [0.7.1]

### Fixed

- **A no-scope audit from a non-Git project directory now names the remedy (#1771).** With no
  `--root`, `--repo`, or `--config` and no config on the ladder, the audit uses the session's
  project directory as an exact repository target. When that directory is not a Git working tree,
  the shape of the very first invocation on a machine whose fleet lives elsewhere, the run stopped
  at `Error: not a Git working tree: <path>` and said nothing else, so recovering meant reading the
  collector source to learn that the implicit default was a `--repo` rather than a discovery root.
  The implicit target now carries its own rejection origin: it still fails closed, and the failure
  now lists `--root`, `--repo`, and `--config` with a pointer to `/repo-fleet-hygiene:setup apply`.
  An explicitly supplied bad path stays terse. The operator just passed a scope, so repeating how
  to pass one is noise. When a config WAS consumed but carries no `fleet.root`/`fleet.repo` entries
  (only `maxDepth`, acknowledgments, or overrides), the rejection no longer claims `--config` was
  omitted: it names the consumed config and directs scope into it. The skill body described the
  same default in discovery-root terms and now states that it is an exact target.

## [0.7.0]

### Changed

- **Stale config entries degrade per-entry, not per-run (#1121).** A config-sourced
  `fleet.repo`/`fleet.root` path that is missing or no longer a Git working tree becomes an
  `UNKNOWN stale-config-entry` finding (naming the path, the reason, and the config source) and the
  rest of the fleet is still audited. Deleting five repositories right after an audit no longer
  aborts every subsequent run until the config is edited. CLI-supplied `--repo`/`--root` paths still
  hard-fail (a typo should stop the run), as does invalid config syntax. SKILL.md graceful
  degradation updated to match.

### Added

- **Duplicate checkouts surfaced (#1121).** Multiple audited checkouts resolving to the same
  normalized GitHub identity are still audited independently (correct, since same-identity clones
  have independent local state), but the coincidence now yields one LOW informational
  `duplicate-checkout` finding per identity listing the checkout paths. Guaranteed LOW-only.
- **README names the deletion-triage owner (#1121).** "Can I delete this repository safely?" is
  disposability analysis owned by `/repo-hygiene:clean` (scan/stash/git tiers); the README's new
  "What this does not answer" section points there. The deletion-triage inventory itself was
  declined by design for this read-only report, recorded in the source handoff item's resolution.

## [0.6.0]

### Added

- **Drift findings name the push state (#1120).** `merged-pr-tip-drift` evidence now states whether
  the local tip matches the last-fetched remote-tracking ref, the fact that changes the cleanup
  risk profile. The wording is deliberately cached-observation, not current-reachability: a
  tracking ref only records what the remote advertised at the last fetch (the branch may have been
  deleted or force-pushed since), so a match reads "pushed as of the last fetch; verify current
  remote state before relying on recoverability". Computed from the remote-ref OIDs the
  enumeration already collected and previously discarded; purely local, no network. When the
  remote-tracking inventory is unavailable the evidence says "push state unknown" instead of
  guessing.
- **Report header names the authenticated gh account (#1120).** `GitHub evidence: available
  (account: <login>)` is now printed. A dozen `HTTP 404` UNKNOWNNs read very differently under the
  wrong login than under the right one. Probed via a narrowly allowlisted `gh api user` GET with a fixed
  template (mirroring the `repos/{slug}` allowlist shape); any probe failure keeps the plain
  header line. This is the cheap subset of the tracked per-domain-gh-auth request.
- **Clean repositories say so (#1120).** A finding-less repository section now ends with an
  explicit `Findings: none` line and the same `---` terminator finding blocks use, so clean output
  is distinguishable from truncated output.

## [0.5.0]

### Fixed

- **One repository with zero remote-tracking refs no longer aborts the whole fleet report (#1119).**
  The merged-PR exact-fallback gate expanded `REMOTE_BRANCH_NAMES` unguarded, the script's only
  value-expansion of a possibly-empty array without the `:-` idiom its siblings use. Under `set -u`
  on bash ≤ 4.3 (macOS system bash is 3.2.57; bash 4.4 removed the behavior) that expansion is a
  fatal unbound-variable error, and `analyze_repo` runs in the main shell. A never-fetched clone,
  a fully-pruned repo, or the partial-failure reset killed the entire run mid-report. Guarded with
  the sibling idiom plus an empty-string skip; repo-b in the test suite is documented as the
  empty-remote-inventory regression fixture.

### Added

- **Privacy-gated merged-branch misses are now visible (#1119).** The exact `--head` fallback stays
  fail-closed (a branch name never observed on the remote is never transmitted to GitHub), but the
  skip is no longer silent: branches with no batch evidence that the gate blocks from exact lookup
  are reported once per repository as an `UNKNOWN merge-evidence-privacy-gated` aggregate finding.
  The merged-then-auto-deleted-then-pruned branch now surfaces as a reportable evidence gap instead
  of vanishing. A repo-wide failed remote-ref scan keeps the aggregate quiet (the existing
  `remote-branch-inventory-unavailable` finding already covers every branch; new `rref-fail`
  fixture proves no double-report). The misleading fallback comment ("prevents a false negative",
  untrue after head auto-delete + prune) is corrected, and the deferred widenings
  (`branch.<name>.merge`/`.remote` proof of prior push; batch-window pagination) are recorded there.

## [0.4.1]

### Added

- **Per-root discovery counts in the audit report header (#1101).** The header printed only the total
  `Repositories discovered: N`; a discovery root that walked to zero repositories left no trace, so a
  directory the user expected to be a repo had to be diffed against memory. Each `--root`/config `root`
  now prints `Root <path>: <k> repositories`, keeping a zero-contribution root visible without any
  per-directory noise. Covered by `audit-fleet.test.sh`.
- **`## Gotchas` surfaces on both skills (#1101).** The `audit` and `setup` skills now document the
  real first-contact gotchas: a project-scoped config is consumed only from its own project (fleet
  configs belong at the user-global path), and absolute paths in tracked config can trip a consumer's
  write-time path-portability guard where the relative form passes and resolves identically.

### Changed

- **`setup apply` prefers relative-to-config-dir paths (#1101).** `apply` now writes any
  root/repository/canonical target relative to the config file's directory when expressible that way.
  The two forms audit identically, and the relative form avoids consumer write-time path guards that
  reject absolute paths in tracked config.
- **`audit` skill trigger phrases are single-quoted (#1101).** The `Use when:` triggers are now
  single-quoted so the skill-quality checker's trigger-drop regression protection tracks them; every
  existing trigger keyword is preserved.

## [0.4.0]

### Added

- **`fleet.ackUnavailable`: acknowledge known-inaccessible GitHub identities (#1100).** In real
  fleets, many `github-identity-unavailable` UNKNOWNNs are foreseeable 404s (upstream repos made
  private/deleted; repos owned by a different GitHub account than the authenticated `gh` login) and
  re-reported at full prominence every run. The repeatable `ackUnavailable = github.com/owner/repo`
  config key demotes a 404/403 identity failure for that identity to a new `ACKNOWLEDGED`
  confidence, still reported with its real HTTP reason and the ack source, never suppressed, and
  counted separately in the summary (`acknowledged=N`). Acks never touch non-404/403 failures
  (network errors keep UNKNOWN prominence even for acked identities) or successful-response
  evidence (a rename still reports HIGH). The read-probe allowlist is extended narrowly
  (`--null --get-all fleet.ackUnavailable`); malformed ack values fail loud. Documented in the
  setup grammar and `check` (INFO listing); covered by ack-hit, unacked-404, and
  non-404-on-acked-identity test cases.

## [0.3.0]

### Fixed

- **Fleet config is no longer silently ignored outside the project that wrote it (#1099).**
  The audit consumed config only from `${CLAUDE_PROJECT_DIR}/.claude/repo-fleet-hygiene.conf`,
  so a machine-scoped fleet config authored in one directory vanished the moment the audit ran
  from any real project, silently narrowing to that single project with no mention of the
  existing file. The collector now owns a resolution ladder: explicit `--config`, else the
  project-scoped file, else the user-global `~/.claude/repo-fleet-hygiene.conf` (a file placed
  there is recorded user intent, not a guessed machine root; `$HOME` with `%USERPROFILE%`
  fallback). The report header names the consumed config and its source, or states that none
  was consumed, so silent non-consumption cannot recur. An invalid auto-probed config fails
  loud rather than falling back to a narrower scope. Setup's `check`/`apply` output states the
  scoping rule and the user-global placement option. Ladder covered by four new test cases.

## [0.2.0]

### Changed

- **`setup` split onto the uniform check/apply contract.** `check` inspects the optional
  `.claude/repo-fleet-hygiene.conf` read-only for presence, parse validity, entry-path resolution,
  `maxDepth` range, and canonical-key normalization, then reports a PASS/FAIL/INFO table. An absent
  file is INFO, since the audit defaults to the current project. `apply` creates or updates the file
  non-interactively from its argument grammar, then re-runs `check` to verify. Config-writing behavior
  and the argument grammar are unchanged; the read-only inspection path and the argument-hint gain the
  `check | apply` prefix.

## [0.1.0]

### Added

- Read-only fleet discovery across explicit repositories and bounded repository-tree roots.
- Git-native canonical checkout resolution with explicit/configured overrides.
- Per-repository GitHub merged-PR evidence with local-tip drift detection.
- Worktree porcelain parsing, missing/prunable registration reporting, and actual-versus-expected
  common-directory mismatch detection.
- GitHub transfer/rename detection by comparing the configured remote identity with the REST result's
  canonical `full_name`; hard 404/403/network failures remain unknown.
- Fail-closed canonical-identity and worktree-inventory gates that prevent unrelated local evidence or
  a failed attachment query from producing a cleanup candidate.
- Control-safe report rendering: newline/ANSI-bearing paths are encoded as one field and cannot forge
  finding, confidence, or handoff lines.
- Fail-closed Git/gh command allowlists, Git lazy-fetch/optional-lock suppression, and explicit GET-only
  GitHub API access with non-interactive/update-free environment controls.
- NUL-delimited branch inventory with producer-status capture; partial or failed ref enumeration is
  discarded as `UNKNOWN` and does not increment the successful-repository count.
- Bounded GitHub calls with a 30-second TERM deadline, five-second KILL escalation, compatible
  coreutils detection, and a portable Bash watchdog fallback.
- Confidence-tiered reports, exact non-destructive handoffs, setup/config documentation, contract
  tests, model evals, and a plugin-acceptance security review.
