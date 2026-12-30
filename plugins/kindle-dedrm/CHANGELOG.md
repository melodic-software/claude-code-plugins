# Changelog

All notable changes to the `kindle-dedrm` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [0.8.59] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/prerequisites.mjs`.

## [0.8.58] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/gh.sh`, `lib/resolve-convention-home.sh`.

## [0.8.57] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/prerequisites-manifest.mjs`, `lib/prerequisites.mjs`.

## [0.8.56] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [0.8.55] - 2026-12-25

### Changed

- `cleanup.sh` and `lock-updates.sh` stop with the name of the variable when `LOCALAPPDATA`, `APPDATA`, `USERDOMAIN` or `USERNAME` is empty, not only when it is unset. `cleanup.sh` runs each command without `eval`, so a path that holds a quote works, and `--dry-run` prints paths without quotes.

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- The convention home resolver is the exact copy of the standards file. Its results are the same.

### Fixed

- `status.sh` and `sync-finalize.sh` name the Windows variable that is missing when they run outside Git Bash on Windows.
- `status.sh` counts a synced book once when its name holds a line break.

- A pause after a GitHub rate limit now counts the `Retry-After` seconds from the answer instead of from the start of the call, so a slow call no longer ends the pause early.

## [0.8.54] - 2026-12-24

### Changed

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- `check-drift.sh` reports an HTTP 403 from techy-notes.com as unreachable, not as a stale pin, and the setup downloads write no file when the server returns an error.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [0.8.53] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [0.8.52] - 2026-12-23

### Changed

- The header of the shared `gh-reads.sh` describes the cool-down file format itself, so a copy that updates separately keeps it readable. Behavior is unchanged.

## [0.8.51] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.8.50] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.8.49] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

## [0.8.48] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

## [0.8.47] - 2026-12-19

### Changed

- Shared `gh.sh` synced with `com.github.pull_request.comment.created.v1` in `GH_PR_EVENT_TYPES`; no other change to this plugin.

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

## [0.8.46] - 2026-12-14

### Changed

- **`manage`: `check-drift.sh` reaches GitHub through the shared gh seam.** It sources the plugin's new `lib/gh.sh` and `lib/gh-reads.sh` copies, so outside CI every gh call is written to the call log and held while the machine-wide rate-limit cool-down is active (exit 75, gh not called). On a held call it reports the DeDRM release lookup as `[UNREACH]`, as it does on any failed read. The copies come with `lib/yaml-subset.awk` and `lib/resolve-convention-home.sh`, so the seam follows the repository's `github-access` settings.

## [0.8.45] - 2026-12-14

### Fixed

- **`manage` references and the drift report say the techy-notes tutorial was removed, not
  paywalled.** `reference/sources.md` stated both that the successor article sat behind a
  subscription and that it returned HTTP 404; the 404 probe is current. The Primary tutorial notes,
  the Kindle_Key_Finder rows, `reference/troubleshooting.md` and the `check-drift.sh` messages no
  longer send a subscriber to read an article that no longer exists, and the pointer to an
  MSIX-successor note that no reference file holds is gone.

## [0.8.44] - 2026-12-13

### Fixed

- **`check-drift.sh` reports an unreachable host as `[UNREACH]`.** `http_status` printed `000000` when a host could not be reached (curl's own `000` plus the fallback's), so no `000)` arm matched: the installer and zip probes printed `[STALE] ... (unexpected)`, and the tutorial probe printed "article moved again" with advice to update `reference/sources.md`. The 0.7.14 entry's claim that the doubled form never mattered was wrong for those arms. It now prints `000` whether curl cannot reach the host or is absent, and `check-drift.test.sh` covers a reachable host and an unreachable one.

## [0.8.43] - 2026-12-09

### Fixed

- **`check-drift.sh` names where to find a revoked Kindle_Key_Finder zip URL.** When the pinned
  zip returns HTTP 403 or 404, the note now points the subscriber at the pinned tutorial article,
  with the techy-notes.com post sitemap as the fallback if that article has moved.

## [0.8.42] - 2026-12-08

### Fixed

- The manage skill's docs now match its scripts: working cleanup --soft/--full commands, accurate drift-report output and status tokens, the correct installer-deletion scope, PowerShell 7 required for pwsh, and re-pins pointing to the checkout-only update gate.

## [0.8.41] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [0.8.40] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.8.39] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [0.8.38] - 2026-11-28

### Changed

- Trimmed `kindle-dedrm` skill frontmatter descriptions (`manage` 621 -> 339 chars, `setup` 618 -> 148 chars; total 1239 -> 487 chars, -752 chars) while preserving Windows-only personal-use owned-book scope, all actions, per-item cleanup confirmation, and `/kindle-dedrm:setup` delegation.

## [0.8.37] - 2026-11-26

### Changed

- Tidied the sync-finalize, check-drift and status scripts: named the expected Kindle version and moved the drift-check helpers above the report.

- Shared library copies synced with comments removed; no behavior change.

## [0.8.36] - 2026-11-23

### Changed

- `manage` gains a `## Related` section per the accepted skill-link table.

## [0.8.35] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [0.8.34] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [0.8.33] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [0.8.32] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [0.8.31] - 2026-11-15

### Changed

- Remove history, provenance and migration-relative wording and as-of dates on plain pointers from skill and reference text, lower-case emphasis markers, and correct stale facts.

## [0.8.30] - 2026-11-15

### Changed

- Restore the earlier skill wording a prompt audit cut without eval evidence, pending eval evidence of no loss.

## [0.8.29] - 2026-11-15

### Changed

- The manage and setup instructions use plain emphasis instead of capital letters, and the reference notes on sources, versions and troubleshooting are corrected.
- The manage skill says it never runs, writes or hands over a command that deletes the Calibre Library, and troubleshooting checks `dedrm.json` without printing it.

## [0.8.28] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [0.8.27] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.8.26] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [0.8.25] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.8.24] - 2026-11-11

### Changed

- The manage skill describes the `update` action as HEAD-probing the pinned URLs, and its auto-detect as reading the `status.sh` JSON. `sources.md` shows the drift report line a 404 tutorial now prints and the DeDRM_tools re-fetch date from `versions.md`; `workflow.md` names the Key_Finder bundle's own extractor. No behavior change.

## [0.8.23] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.8.22] - 2026-11-05

### Changed

- The manage and setup `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Four of the nine legacy cases become five new cases: `md-setup-delegates`, `su-check-provisioning-info`, `su-apply-download-guards`, and the two halves of the apply hand-off case, `su-apply-lock-verify` and `su-apply-installer-checkpoint`. The other five were already covered by `md-share-keys-refused`, `md-cleanup-batch-library` (two cases), `md-friend-files` and `md-installer-popup`, and `md-cleanup-batch-library` now also grades the redo-cost reason and the other `--full` reversals. The manage setup case now checks the hand-off to `/kindle-dedrm:setup`, because the router no longer provisions inline. Both `evals.json` files are deleted.

## [0.8.21] - 2026-11-04

### Fixed

- `manage` declines books the user does not own and says the workflow only processes books in the user's own `My Kindle Content/` folder.

## [0.8.20] - 2026-11-04

### Changed

- `manage` no longer names the installer version Amazon stages. The hard safety rules and their
  reasons stay.

## [0.8.19] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.8.18] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.8.17] - 2026-11-02

### Changed

- The `manage` skill body is back to its earlier text. The shorter one shipped on an eval that a negative control showed cannot tell it from a copy with its procedure sections emptied, so the cut was never measured. The shorter description and the `setup` body stay: their controls passed.

## [0.8.16] - 2026-11-01

### Changed

- The `manage` description is shorter (888 to 621 characters) and keeps both quoted trigger phrases and every action name. Held-out trigger probes on Opus and Sonnet fired and stayed quiet the same on both versions.
- The `manage` and `setup` bodies drop marketplace provenance asides, duplicated statements and framing; every safety rule, step and command is unchanged. Their outcome cases showed no loss on Opus and Sonnet.

## [0.8.15] - 2026-11-01

### Added

- Outcome eval cases for the `manage` and `setup` skills and frozen trigger probes for `manage`.

### Fixed

- `manage` sync step 4 and `setup` check item 4 name `sync-finalize.sh` with no argument. They called it `sync-finalize.sh delete-cache`, but the script takes no arguments and always runs the whole finalize: the Kindle-running check, the version check, the cached-installer delete and the firewall re-enable instructions ([#6609](https://github.com/melodic-software/claude-code-plugins/issues/6609)).
- `manage` cleanup no longer hands over a no-prompt batch script or a Calibre Library delete when the user asks for "yes to all" or a library wipe; the never-batch-confirm and never-offer-the-library rules now cover replies the model writes itself ([#6609](https://github.com/melodic-software/claude-code-plugins/issues/6609)).

## [0.8.14] - 2026-10-30

### Changed

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.8.13] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.8.12] - 2026-10-29

### Fixed

- **The `manage` scripts no longer pipe into an early-exit grep** ([#11034](https://github.com/melodic-software/claude-code-plugins/issues/11034)). `lock-updates.sh`, `status.sh` and `sync-finalize.sh` read the PowerShell output through process substitution, so under `set -o pipefail` a DENY entry or a running Kindle can no longer read as absent when grep exits before PowerShell finishes writing.

## [0.8.11] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.8.10] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.8.9] - 2026-10-22

### Fixed

- Correct the workflow's sign-in race window note to cite the firewall block as step 5, not step 7.

## [0.8.8] - 2026-10-20

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.8.7] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.8.6] - 2026-10-13

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- `/kindle-dedrm:manage` keeps its placeholder rule and replaces the restated plugin-variable behavior with an anchored pointer record.

### Fixed

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.8.5] - 2026-10-07

### Changed

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Verification records carry recheck triggers specific to each claim, and citations of retired code.claude.com pages or drifted claims point at the live sections.

## [0.8.4] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.8.3] - 2026-10-04

### Changed

- **Shared `prerequisites` checker copies synced ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)); no change to this plugin's behavior.**

## [0.8.2] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)).**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub.
- **The `python` prerequisite sets `reject_store_alias`, so a Microsoft Store Python alias no longer passes it
  ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)).** Keyfinder refuses WindowsApps
  stubs and Store sandbox installs, so the check now skips them too and finds a python.org or uv Python later on PATH.

## [0.8.1] - 2026-10-03

### Changed

- Shared `prerequisites.sh`, `prerequisites.ps1` synced ([#5843](https://github.com/melodic-software/claude-code-plugins/issues/5843)); no change to this plugin's own behavior.

## [0.8.0] - 2026-10-02

### Added

- `prerequisites.json`, declaring the external tools this plugin runs and what stops working
  without each, and the generated `lib/prerequisites.mjs` checker with its `.sh` and `.ps1`
  stubs that read it ([#5841](https://github.com/melodic-software/claude-code-plugins/issues/5841)).

## [0.7.24] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.

## [0.7.23] - 2026-10-02

### Fixed

- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action and keeps alternatives inside brackets with an unspaced `|`.

## [0.7.22] - 2026-09-30

### Fixed

- **`manage` spokes no longer name `lock-updates.sh`, `firewall.ps1` and `sync-finalize.sh` through the literal plugin-root token.** The token is not substituted in a `reference/` file, so a command copied from `workflow.md` or `troubleshooting.md` resolved to nothing. The paths now read `<plugin-root>/skills/manage/scripts/...`, and the skill gains a `## Spoke paths` section saying `<plugin-root>` is the plugin root directory.

## [0.7.21] - 2026-09-25

### Changed

- Comment-only pass with /code-tidying:dissolve-comments: restating comments, history narration and ticket back-references removed from scripts and tests, over-budget rationale shortened. Every edit is certified comment-only by a token-level proof, so behavior is unchanged; the removed text is recorded in the commit bodies.

## [0.7.20] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.7.19]

### Changed

- Route the cleanup removals through one dry-run helper, merge the adjacent mode guards, inline the firewall state read and reuse the sync-prep test runner (behavior unchanged).

## [0.7.18]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.7.17]

### Changed

- **`manage`, `setup`: description prose no longer addresses the reader.** Anthropic's skill-authoring guidance keeps first and second person out of a description because it is injected into the system prompt; the rewritten clauses name the user, the session, or the repository instead. Quoted trigger phrases are unchanged. The plugin manifest's own description follows the same wording.

## [0.7.16]

### Changed

- **The plugin's prose drops its em dashes.** Seven surfaces were rewritten: this changelog, both `skills/*/SKILL.md` bodies, and the four `skills/manage/reference/` documents. Wording only, with no change to any version pin, firewall step, ICACLS command, or reversal path. The released sections corrected in place are 0.7.1, 0.7.0, 0.6.3, 0.6.1, 0.6.0, 0.5.0, and 0.4.0: their wording changed, their facts did not.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`.** The gate now defends `CHANGELOG.md`, every `skills/*/SKILL.md`, and the `skills/manage/reference/` tree.

## [0.7.15]

### Changed

- **manage:** the drift-report sample in `references/sources.md` shows the five lines
  `check-drift.sh` emits and names the two sources with no probe; the `update` table lists only
  probed sources; the drift-check troubleshooting entry covers the unreachable-article case the
  script can produce; `references/workflow.md` names the extracted DeDRM_tools directory by its
  resolved tag instead of a stale literal and states the re-pin rule without the paywall history;
  `references/versions.md` points at `sources.md` for the tutorial article's status; the pinned tag
  has one home in `versions.md`; the state probe section is named for what it is; the description
  names intent categories with two example phrases.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1
  (docs/specs/prompt-audit-skills-2026-09.md).

## [0.7.14]

### Changed

- **`check-drift.sh`: three identical curl probes folded into one `http_status` helper.** The
  installer URL, the Kindle_Key_Finder zip and the tutorial article each spelled out the same
  `curl -sI -o /dev/null -w "%{http_code}" ... || echo "000"`. A comment written in the same pass
  was corrected against the tool rather than by reading: an unreachable host prints `000000`, not
  `000`, because curl's own `%{http_code}` emits `000` and the fallback appends another. A bare
  `000` means curl is absent. Both land in the callers' catch-all arm, which is why the doubled
  form has never mattered. No pinned URL, status arm, message or exit code changed.

## [0.7.13]

### Changed

- **Comment-only tidyings from the repo-wide sweep.** `firewall.ps1` normalizes
  the five em dashes in its comment-based help to the `--` form used elsewhere in
  this repo's PowerShell, leaving the six inside `Write-Output`/`Write-Error`
  strings untouched because those are emitted bytes; this was the last
  `.ps1`/`.psm1` in the tree carrying a comment em dash. Its enable and disable
  guard comments move to present tense, stating the defect as a property of the
  guard shape so the correct comparison cannot be simplified back into the bug.
  `firewall.Tests.ps1` replaces a branch back-reference with the artifact the
  reader has in hand. `sync-prep.sh` drops a comment claiming the script disables
  the firewall rule: it prints the elevated command for a human to run, which its
  suite pins at nine call sites. Both `.ps1` files proven comment-only by
  PowerShell token-stream identity; Pester 10 passed, `sync-prep.test.sh` 73 ok.

## [0.7.12]

### Changed

- **manage:** rename the spoke directory `references/` to `reference/` so it
  matches the fleet majority (#3546). Scripts that load `versions.md` and
  `sources.md` follow the new path. `check-drift.test.sh` pins those relative
  paths and the `pin()` parser so a revert to `references/` fails the suite.

## [0.7.11]

### Fixed

- **`manage`: the primary tutorial's successor URL is recorded as dead too.**
  `references/sources.md` documented one migration in 2026-07, from `remove-drm-from-kindle-ebooks/`
  to `drm-removal-from-kindle-ebook-purchases-old-method/`. Re-probing on 2026-08-31 finds that
  successor also returns 404, with and without the trailing slash and under a browser user-agent;
  the site root still returns 200, so the article was removed rather than the domain dying, and the
  Wayback Machine holds no snapshot. The entry's recorded key claims therefore have no live basis:
  they are what was read on 2026-05-10 and nothing has re-derived them since. Applies the demotion
  path for a pointer that dies after the fact, keeping the claims, marking the basis dead, and
  naming the observable event that would restore a live one. The claims are not re-expanded into a
  copy and nothing else in the file changed. Found by a link check over the 1071 URLs cited in
  tracked markdown; it was the only confirmed dead citation.

## [0.7.10]

### Added

- **A bash contract suite for `sync-prep.sh`** at
  `skills/manage/scripts/sync-prep.test.sh`, the plugin's first shell suite. The script
  mapped to zero test suites under `scripts/affected-tests.sh`, which the repo treats as an
  error rather than as "nothing to run", and it is the same coverage gap that let the
  `firewall.ps1` always-false guard ship in 0.7.7. 73 assertions over the dry-run plan, the
  live walkthrough, the `status.sh` pre-flight (present, absent, non-executable, and failing),
  argument handling, and the `SCRIPT_DIR`-relative `firewall.ps1` and `sync-finalize.sh`
  handoff paths, which stay absolute even when the script is invoked by a relative path. The
  printed firewall rule name is compared against the `$RuleName` read out of `firewall.ps1`,
  so a rename in either file fails the suite instead of sending the operator after a rule that
  does not exist.

  Each case copies the script into a `mktemp` sandbox, stubs the `status.sh` sibling, and runs
  under a `PATH` that shadows `rm`, `pwsh`, `powershell.exe`, `netsh`, and `icacls` with
  recorders that perform nothing, so "printed the command, ran nothing, deleted nothing" is
  asserted over a call log, a tree snapshot, and canary files rather than assumed. The
  always-false regression class is covered from both sides: dry-run must withhold the live
  walkthrough and the live path must withhold the plan. Verified by mutation: twelve seeded
  regressions, including an always-false and an always-true `--dry-run` guard, an inline
  `pwsh ... -Action disable`, an inline `rm -rf`, and a `SCRIPT_DIR` degraded to a bare
  `dirname`, were all caught.

## [0.7.9]

### Changed

- **Two README citations now resolve.** `scripts/status.sh` and `references/versions.md` were written
  from the plugin root, which holds neither directory; both files live under `skills/manage/`. They now
  carry that base, matching how `skills/manage/SKILL.md` already addresses the same two files. Coupling
  pass, apply lane; text only.

## [0.7.8]

### Changed

- **Comment triage pass (`/code-tidying:dissolve-comments`).** Removed four zero-information
  step comments in `skills/manage/scripts/lock-updates.sh` that restated the adjacent echo
  messages; no behavior change.

## [0.7.7]

### Fixed

- **`firewall.ps1` stops reading every rule as enabled.** `Get-NetFirewallRule`'s `Enabled`
  property is a NetSecurity enum whose members are `True = 1` and `False = 2`, so both values are
  non-zero and both coerce to boolean `$true`. The `enable` action's `if (-not $rule.Enabled)` was
  therefore always false: a disabled Kindle-blocking rule was reported "already enabled, no
  change" and never re-enabled, defeating the point of the action. The `disable` action's
  `if ($rule.Enabled)` had the mirror fault and called `Disable-NetFirewallRule` against rules
  that were already disabled. Both now compare against `'True'`, which also holds when the
  property arrives already stringified. Confirmed on Windows 11 against a live disabled rule:
  `[int]$rule.Enabled` is `2` and `[bool]$rule.Enabled` is `True`. The state display at
  `Show-State` was audited under the same suspicion and left alone: it interpolates the property
  for output, which renders the member name (`Enabled=False`) correctly.

### Added

- **A Pester suite for `firewall.ps1`** at `skills/manage/tests/firewall.Tests.ps1`, the plugin's
  first. It lifts the two real guard expressions out of the script's AST and evaluates them
  against enum-valued and string-valued rule objects, because the branches themselves sit behind
  an elevation gate that a test cannot pass and behind a `Test-IsElevated` defined inside the
  script that shadows any injected stand-in. The `check` action is additionally driven end to end
  in a child process. Run with
  `Invoke-Pester -Path plugins/kindle-dedrm/skills/manage/tests`.

## [0.7.6]

### Changed

- **`manage`'s `## Cross-references` becomes a `Reference index. Load on demand` table**, with a
  load condition per row and a run-versus-read marker on the `scripts/` row, which a reader
  previously had to open the target to learn. Docs-hygiene sweep, L2-progressive-disclosure.

## [0.7.5]

### Changed

- **Behavior-preserving simplification pass (repo-wide batch-simplify).** In
  `skills/manage/scripts/check-drift.sh`, folded the glob-free one-element `DEDRM_MATCHES`
  array into a direct scalar assignment (the word contained no unquoted glob characters, so
  it never underwent pathname expansion; sandbox differential runs across present, absent,
  wrong-SHA, glob-character-tag, and BASHOPTS-injection cases were byte-identical); in
  `sync-finalize.sh`, corrected the stale SC2154 parenthetical to name `LOCALAPPDATA`, the
  variable the script actually expands. These scripts have no test suites; verification was
  differential sandbox execution plus shellcheck and bash -n.

## [0.7.4]

### Changed

- **Instruction-surface de-slop (#2891, kindle-dedrm cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. YAML frontmatter description/summary left unchanged so
  the cheatsheet stays valid.

## [0.7.3]

### Changed

- **setup:** normalized restated setup-contract prose (preamble, probe-ladder
  opening, never-writes boundary, and/or headless-reconfigure recipe as present) to the
  canonical fleet wording, keeping the operable text inline with a provenance-only citation
  (whole-repo extract-ssot batch, #2698).

## [0.7.2]

### Changed

- Behavior-preserving simplifications from the repository-wide batch-simplify pass:
  duplicated helpers folded, dead code and redundant constructs removed, no functional
  change. Every group was verified by a fresh-context verifier agent against the
  plugin's own test suite.

## [0.7.1]

### Changed

- **`/kindle-dedrm:manage`'s trigger phrases are now single-quoted.** All eight
  (`'set up Kindle DRM removal'`, `'remove DRM from Kindle books'`,
  `'extract keys from my Kindle library'`, `'sync new Kindle books I bought'`,
  `'check if DeDRM setup is current'`, `'clean up Kindle DRM tools'`, `'undo DeDRM setup'`,
  `'convert Kindle books to EPUB'`) were written with escaped double quotes, which the skill-quality
  gate's trigger-drop protection does not track, so none of them carried regression cover. Quoting
  only; the wording is unchanged.

  `'set up Kindle DRM removal'` is deliberately kept here even though the sibling
  `/kindle-dedrm:setup` also lists it. That looks like a routing ambiguity, but `setup` is
  `disable-model-invocation: true`, so its description is never matched against user text. That
  makes `manage` the only skill that can receive the phrase by model invocation, and its action
  router delegates to `/kindle-dedrm:setup` from there. Dropping the duplicate would make the phrase
  reachable only by an explicit slash command.

## [0.7.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command. The
  slash-command picker then echoed that back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.6.4]

### Fixed

- **The pre-flight rule for a non-2.8.0 Kindle install no longer gives a self-contradictory reason.**
  "that's destructive and reversible damage" argued against its own warning; it now reads
  "destructive and costly to reverse (a full re-download/re-sync of the library), so it stays
  user-driven", naming the actual cost the manual-uninstall rule guards against.

## [0.6.3]

### Changed

- **`status.sh`/`sync-finalize.sh` annotated for the shell-portability-lint
  gate's newly-active `stat -c` class (#1510).** Both scripts' cached-installer
  size probe (`stat -c%s ... || echo <default>`) has no BSD `stat -f`
  fallback, which the gate would otherwise flag as a real gap. This
  plugin's scripts are Windows-only (Git Bash + PowerShell + the
  `LOCALAPPDATA`/`USERPROFILE`/`APPDATA` env vars they already depend on), so
  a BSD fallback would be dead code. Each site now carries a `portability-ok:`
  annotation recording that. No behavior change.

## [0.6.2]

### Changed

- Documentation-only: the License section now states the plugin's own MIT
  license inline and no longer points at a `LICENSE` file at the repository
  root, which an installed consumer running from the isolated plugin cache
  cannot reach. No behavior change.

## [0.6.1]

### Changed

- **DeDRM_tools pin re-pinned `v10.0.20` → `v10.0.28`** (maintainer re-pin;
  upstream drift confirmed live 2026-07-19). New asset SHA256
  `520cce70…c362947` (1,944,296 bytes, asset date 2026-07-14), fetched and
  hash-verified; the prior pin is recorded for rollback. A full single-book
  extraction was NOT re-run (manual, machine-bound). The only consumed file,
  `DeDRM_plugin.zip`, is present; the v10.0.28 additions (Frida/MSIX decrypt
  tools) target the newer MSIX Kindle app and are not used by this skill.
- **Tutorial URL repointed + drift probe reworked.** The primary tutorial moved
  from `remove-drm-from-kindle-ebooks/` (now HTTP 404) to
  `drm-removal-from-kindle-ebook-purchases-old-method/` and is now
  subscriber-gated, so the `update` action can no longer walk its body for the
  current Key_Finder zip URL. `check-drift.sh` now HEAD-probes the pinned direct
  Key_Finder zip URL as the authoritative signal (still serving the
  byte-identical zip, SHA-verified 2026-07-19); roll-forward auto-discovery is a
  documented capability loss until a subscriber re-confirms new builds by hand.

### Deferred

- **Obsolescence watch:** upstream relabeled the entire Kindle-for-PC + KFX
  approach the "OLD Method" and is pushing an MSIX-app successor
  (`msix-amazon-kindle-reading-app-dedrm/`). Trigger to migrate: the pinned
  Kindle-for-PC 2.8.0 installer URL or the Key_Finder zip going non-200. Sources
  retained in `references/sources.md`.

## [0.6.0]

### Changed

- **BREAKING: router skill `kindle-dedrm` renamed to `manage`** (fleet conformance wave:
  naming grammar, verb-first skill names). The router now invokes as `/kindle-dedrm:manage` (was
  `/kindle-dedrm:kindle-dedrm`); the `setup` skill is unchanged. Update any saved
  invocations. Skill behavior, actions, scripts, and evals are unchanged; only the leaf
  name, its namespace token, and the internal skill path changed.

## [0.5.0]

### Changed

- **`update` re-pins are checkout-gated** (fleet conformance wave, dim 15,
  cache isolation). Applying an accepted drift recommendation now requires
  `${CLAUDE_PLUGIN_ROOT}` to be a git working tree; in installed form the
  skill stops after the drift report and routes the change to the plugin's
  source repository. Bundled reference files are never edited in the
  read-only plugin cache.
- **Pins single-sourced**: `check-drift.sh` now parses every pin from
  `references/versions.md` (fail-hard on a pin it cannot read) instead of
  carrying a duplicate hardcoded copy that went stale after re-pins; the
  local-download verify also derives the installer filename from the pinned
  URL.

## [0.4.0]

### Added

- **Dedicated `/kindle-dedrm:setup` skill on the uniform check/apply contract**
  (`user-invocable: true`, `disable-model-invocation: true`). `check` probes
  prerequisites and current state read-only (Calibre, Python-not-WindowsApps-stub,
  pwsh, admin, Kindle version, firewall/ICACLS lock, downloads, plugins) via the
  plugin's own `status.sh`, reporting PASS/FAIL/INFO. A not-yet-provisioned
  machine is INFO, a wrong Kindle version or missing hard prerequisite is FAIL,
  and the extracted-key store is reported presence-only. `apply` runs the
  provisioning walkthrough by reference to `references/workflow.md`, with
  `apply download` as the explicit gated artifact-download subaction; the
  pinned-tag fallback and the Key_Finder URL empty-match guard stay authoritative
  in `references/workflow.md` (referenced, not restated).

### Changed

- **The router's `setup` action now delegates to `/kindle-dedrm:setup`.** The
  provisioning sequence has a single owner (`/kindle-dedrm:setup` →
  `references/workflow.md`); the router recommends it on a pristine machine
  instead of provisioning inline. `sync`, `update`, `cleanup`, and `status`
  are unchanged.

## [0.3.0]

### Changed

- **`gh` CLI declared and its absence handled** (prerequisite-visibility
  wave). The README Requirements now name the authenticated `gh` CLI; the
  setup workflow's DeDRM_tools download step falls back to the pinned tag from
  `references/versions.md` when `gh` is unavailable or returns nothing,
  instead of composing a malformed URL. The Key_Finder URL resolution gained
  the same empty-match guard (stop with the mirror-procedure pointer rather
  than feeding `curl` an empty URL).

## [0.2.0]

First versioned release covered by this changelog; see the git history of
`plugins/kindle-dedrm/` for earlier changes.
