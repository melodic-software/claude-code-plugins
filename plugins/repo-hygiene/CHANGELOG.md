# Changelog

All notable changes to the `repo-hygiene` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [2.0.22] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/exec-bash.mjs`, `lib/prerequisites.mjs`.

## [2.0.21] - 2026-12-28

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/hook-bash-parse.sh`, `lib/hook-shell-words.sh`.

## [2.0.20] - 2026-12-27

### Changed

- Resolve user-scope Claude configuration paths via `CLAUDE_CONFIG_DIR` (falling back to `$HOME/.claude`) across runtime scripts instead of hardcoding `$HOME/.claude`.

## [2.0.19] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/gh.sh`, `lib/resolve-convention-home.sh`.

## [2.0.18] - 2026-12-26

### Fixed

- The shared shell reader reads `$UID` as the real user number, a `HOME` that the command sets, and `$$` inside a path.

- The clean skill's destructive-command guard reads the script in `bash -euo pipefail -c '…'`; it took `pipefail` for the script before. (#24072)

- The shared command reader judges zsh syntax by the words zsh makes of it, and shows the guards the words of a split variable, an array, `$@` or `eval`.

## [2.0.17] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/references/plugin-reconfiguration.md`, `lib/references/target-scope.md`, `lib/resolve-convention-home.sh`.

## [2.0.16] - 2026-12-25

### Changed

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- Refresh synced `plugin-reconfiguration.md` and reference links after retiring `docs/contracts/{plugin-option-naming,retired-conventions,prerequisites,hook-telemetry}/`.

- The shared Bash parser reads more `mktemp` bindings, from a program file of its own. Nothing in this plugin uses them, so its behavior does not change.

- The program that lists the parts of a Bash command for the hooks is now a file of its own, `hook-bash-parse.jq`, beside `hook-bash-parse.sh`. The hooks read commands as before, and block when that file is missing.

### Fixed

- The Bash command hooks judge a command that is valid zsh but not bash when they know every part of it. Such a command was always refused as unparsable. Other zsh syntax is still refused.

- A pause after a GitHub rate limit now counts the `Retry-After` seconds from the answer instead of from the start of the call, so a slow call no longer ends the pause early.

- A command that sets a variable itself and then uses it is read in run order, so a delete of a folder the same command made is judged by its real path instead of being refused as unknown. Subshells, `if`, loops, functions and here-documents no longer end the reading. (#23894)

## [2.0.15] - 2026-12-24

### Changed

- Reading the program name from a command that starts with a very long word takes time in proportion to its length.

- The `clean` scripts read the open pull request of a branch, or else its newest one, name a branch correctly when a tag shares its name, take a gone upstream from git instead of the commit subject, count nested folders once in the scan total, count only ignored entries in `IgnoredCount`, match tracked paths literally, and find an operation in progress on git older than 2.31.

- The README lists `jq` as a requirement of the destructive guard and names `git stash drop` and `git stash clear` among the commands it blocks.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- Removed ShellCheck `disable` comments that hid no finding; nothing a user runs changed.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [2.0.14] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [2.0.13] - 2026-12-23

### Changed

- The `clean` invocation-forms reference says which folder holds the pairing test; the skill behaves the same.

## [2.0.12] - 2026-12-23

### Changed

- The clean skill's guard reads a command holding a long here-doc much faster; what it blocks is unchanged.

## [2.0.11] - 2026-12-23

### Changed

- The hook launcher starts faster because it loads Node's crypto module only when a hook needs it.

- The `clean` skill's destructive-command guard parses each command once, and its scripts share their manifest, pull-request map and selection-flag code; output and rules are unchanged.

## [2.0.10] - 2026-12-23

### Changed

- The header of the shared `gh-reads.sh` describes the cool-down file format itself, so a copy that updates separately keeps it readable. Behavior is unchanged.

### Fixed

- `/repo-hygiene:setup` also runs the prerequisites checker, so it reports a missing `shfmt`, without which the destructive-command guard denies the commands it reads, and a missing `jq` or `gh`.

## [2.0.9] - 2026-12-23

### Fixed

- The prerequisites check says what a missing `node` costs: the destructive-command guard cannot launch.

## [2.0.8] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [2.0.7] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [2.0.6] - 2026-12-21

### Changed

- Synced shared helpers (`exec-bash.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [2.0.5] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

### Fixed

- Align shared plugin-cache install-path parsing, convention-home scanner exports, Python CLAUDE_CONFIG_DIR tilde expansion, and yaml_subset parity across vendored lib copies.

## [2.0.4] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- Sync `reference/target-scope.md` with opt-in `--sort-by activity` and `--top-active <N>` multi-repo activity ordering and shallow-clone fallback.

## [2.0.3] - 2026-12-19

### Changed

- Shared `gh.sh` synced with `com.github.pull_request.comment.created.v1` in `GH_PR_EVENT_TYPES`; no other change to this plugin.

- Test suites resolve the binaries they put in a tool folder past Claude Code's rm stand-in, so they no longer hang when run from an agent shell; adds the shared `real-tool.sh` test helper. No runtime change.

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- The shared Bash command reader refuses a here-doc with no closing delimiter line on every shfmt version, so the clean skill's destructive-command check no longer accepts such a command on shfmt v3.15.0.
- The shared Bash command reader also refuses a here-doc whose text starts after the command or process substitution that opens it has closed, a here-doc shfmt reads as empty whose closing line comes later, and a here-doc delimiter with a backslash inside double quotes: bash, zsh and shfmt end those here-docs on different lines.
- The shared Bash command reader refuses a here-doc when a word, test or substitution on its operator line runs onto a later line, or when shfmt starts its text anywhere but after the first newline ending that line, and no longer refuses a command whose arithmetic shift such as `$((1<<2))` comes before a here-doc.
- A here-doc whose operator line opens a command list, such as `cat <<'EOF' | while read -r l; do`, still parses: bash and shfmt both start its text on the next line.
- The setup check warns on shfmt v3.15.0 and later through a new optional `shfmt-tested-range` entry, as guardrails does.

- `clean`: the branch audit removes default tip captures older than 30 days that no deletion ran from.

## [2.0.2] - 2026-12-14

### Changed

- **`clean`: the branch and stash audits reach GitHub through the shared gh seam.** `git-branch-audit.sh` and `lib/clean-common.sh` source the plugin's new `lib/gh.sh` and `lib/gh-reads.sh` copies, so outside CI every gh call is written to the call log and held while the machine-wide rate-limit cool-down is active (exit 75, gh not called). On a held call the pull-request map reads `PRDataUnavailable` and a remote branch reads `UNKNOWN`, as on any failed read. The copies come with `lib/yaml-subset.awk` and `lib/resolve-convention-home.sh`, so the seam follows the repository's `github-access` settings.

## [2.0.1] - 2026-12-14

### Fixed

- The shared bash parser runs a shfmt found only in ~/.local/bin under its
  timeout, instead of reporting a failed timeout call as a parse error.

- A shfmt refusal says to escape `find`'s grouping parentheses only when the `(` shfmt stops at belongs to a `find` command. A `(` in another command on the same line, as in `find . -name x; ls -d (a|b)*`, gets the zsh check again.

## [2.0.0] - 2026-12-14

### Changed

- **The clean skill's destructive guard denies every destructive command during a clean run, attended or not.** The reason ends with the command for the user to run themselves: `! <command>` on the Bash tool, the command to run in PowerShell on the PowerShell tool. A command holding a control, bidi or invisible formatting character is not repeated; the reason says it cannot be shown safely. After the confirmation gate the skill hands the user the exact apply command to run with `!` instead of running it itself. The guard now also denies `git-branch-delete.sh --apply`, so branch deletion follows the same owner-run handoff.

- The destructive guard's shared shfmt reader waits up to 15 s on Windows (5 s elsewhere), and a refusal for an unescaped `find` group or an unclosed quote now names the usual cause.

### Removed

- **The clean guard's `CLEAN_GUARD_ACK` acknowledgement prefix.** It no longer exists: the prefix grants nothing and the guard never returns an `ask` decision.

### Fixed

- The clean guard also withholds the command for every format character, private-use character, space other than U+0020, and default-ignorable code point (tag characters, variation selectors, Hangul fillers, U+034F, U+17B4-17B5, U+180B-180F).

- The shared bash parser copy names a zsh-only construct and its bash spelling when it refuses a command that parses only as zsh.

- The shared bash parser bounds its bash re-parse and zsh probe of a rejected
  command by the same timeout as its first parse.

## [1.0.10] - 2026-12-12

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (it gains the `--skip-unless-eol-work` flag for eol-normalizer's row); no other change to this plugin.

## [1.0.9] - 2026-12-11

### Changed

- The clean skill's destructive guard no longer lets a `CLEAN_GUARD_ACK=1` (or PowerShell `$env:CLEAN_GUARD_ACK=1;`) prefix run a destructive command on the model's word alone. It now returns a PreToolUse `ask` decision, so Claude Code shows the user the exact command to approve, and a non-interactive session fails closed. Unacknowledged destructive commands are still blocked, and safe commands are still allowed with no prompt.

## [1.0.8] - 2026-12-09

### Fixed

- `/repo-hygiene:clean` git tier: a failed `git worktree prune` or `git gc --auto` prints `OpFailed: <op>`, and a fleet batch `pruned` row carries the child's `RemoteUnreachable:` and `OpFailed:` lines.
- `/repo-hygiene:clean` tree batch: a `done` reason names a failed fetch and restored tracked files, and an unexpected child exit records `blocked` with the tree state unverified and the child output shown.
- `/repo-hygiene:clean` tree dry run prints `PlannedCleanCount: <n>`, and a preview cut at 200 paths says how many more were not shown.

- The clean skill notes that on a host without `jq` the destructive guard blocks destructive commands whether or not a run is open, with no acknowledgement path.

## [1.0.7] - 2026-12-08

### Fixed

- clean: the branch audit no longer tells the agent to delete a remote branch with `git push origin --delete`; it reports the branch to the operator, matching the skill's rule that it deletes no remote branch, and the invocation-forms reference now covers every context file that runs a script instead of listing six.

## [1.0.6] - 2026-12-07

### Fixed

- Add fenced-code language identifiers (MD040) and replace emphasis-as-heading lines (MD036) across plugin markdown so standards can re-enable MD025, MD036, and MD040.

## [1.0.5] - 2026-12-04

### Changed

- Migrate `skills/clean/scripts/destructive-guard.sh` from monolithic `hook-utils.sh` to focused `hook-shell-words.sh`, `hook-bash-parse.sh`, and `hook-git-parse.sh` modules, pick up `sudo` and soft-mode parser fixes, and remove `hook-utils.sh` (#20855).

## [1.0.4] - 2026-12-03

### Changed

- The shared hook library's git command-word resolver now treats `git.exe`, `git.cmd`, a variable bound to git and any unbound expansion at the command position as git. This plugin's hooks do not call it, so their behavior is unchanged.

## [1.0.3] - 2026-12-03

### Changed

- `reference/target-scope.md` states the no-target default directly: a bare run, or a run given one path, covers that path, else the skill's default, which for most skills is this checkout.

- Shared `exec-bash.mjs` synced where this plugin carries it (it gains the `--skip-unless-batch-writes` flag for `PostToolBatch` rows); no other change to this plugin.

## [1.0.2] - 2026-12-02

### Changed

- On Windows the shared `exec-bash.mjs` launcher's `--bps-seed` no longer starts jq: it turns shfmt's parse into the guards' list form in node. The list is the one `hook-utils.sh`'s jq program produces, checked command by command against the guard suites' commands; a library whose jq program differs from the one ported gets no seed and parses in bash as before (#20556).

## [1.0.1] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [1.0.0] - 2026-12-01

### Removed

- **Breaking:** the hook library's `HOOK_TELEMETRY_SINK` values `@session-telemetry` and `@harness-ops` no longer
  resolve to session-telemetry's launcher, since session-telemetry is removed from the marketplace;
  like any value starting with `@`, they now skip the event. Wire a sink by its path instead.

## [0.22.18] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [0.22.17] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

- The shfmt-parse refusal now tells a real timeout (status 142) from a lost exit status (254) or a signal death, and names the status and elapsed ms. The verdict is unchanged.

## [0.22.16] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [0.22.15] - 2026-11-28

### Fixed

- **A batch clean on Windows honors a skip-list entry whatever path form it is written in.** `clean_path_key` now converts an absolute POSIX-form path, such as `/tmp/x` or `/c/<user>/x`, to its drive form with `cygpath -m` on MINGW, MSYS and Cygwin hosts. A skip-listed clone is no longer cleaned, and the next clone of the same origin runs in its place ([#19723](https://github.com/melodic-software/claude-code-plugins/issues/19723)).
- **The `batch-common`, `clean-batch`, `git-stash-audit` and `git-noninteractive` test suites create their temporary root through a shared `test_native_path` helper.** Their expected paths now match the drive form the scripts print on Windows, and the stub directories they put on `PATH` keep the POSIX form, since a drive colon would split a `PATH` entry. The `batch-common` suite's `cygpath` stub is an executable in such a directory, found the way the real one is, so it needs no shellcheck suppression.

## [0.22.14] - 2026-11-28

### Changed

- Tidied the clean scripts: the tracked-deletion restore counter and the git-prune argument loop now use the same idioms as the rest of the scripts (no behavior change).

## [0.22.13] - 2026-11-28

### Changed

- Trim skill frontmatter descriptions across `clean` (917 -> 344 chars) and `setup` (726 -> 146 chars), reducing total frontmatter description length from 1,643 to 490 characters (-1,153 chars).

## [0.22.12] - 2026-11-28

### Changed

- The shared hook library's physical-path cache answers a lookup in the order its paths were primed from the next slot, and rules out an uncached path with one string match, so a plugins sync read no longer rescans the cache for every catalog entry; results are unchanged.

## [0.22.11] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [0.22.10] - 2026-11-26

### Changed

- `/repo-hygiene:setup` points at the hooks reference's skills-and-agents section for how long the destructive guard's skill hook stays registered, instead of stating it ([#19075](https://github.com/melodic-software/claude-code-plugins/issues/19075)).

## [0.22.9] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.22.8] - 2026-11-24

### Fixed

- `clean` asks a separate question confirming the unrecoverable `.env*` deletion when a tree reset includes `--include-secrets`.

## [0.22.7] - 2026-11-24

### Fixed

- `clean` lists stash-cleanup requests among its triggers.

## [0.22.6] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [0.22.5] - 2026-11-23

### Changed

- `clean` gains a `## Related` section per the accepted skill-link table.

## [0.22.4] - 2026-11-23

### Changed

- `/repo-hygiene:clean` no longer gather repository context that no step read.

## [0.22.3] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [0.22.2] - 2026-11-19

### Changed

- The batch examples skip `<owner>/<repo>` instead of naming one organization's repository.

## [0.22.1] - 2026-11-19

### Changed

- **`reference/target-scope.md` regenerated.** The contract's adopters are now listed one file per
  adopting plugin in the repository's `docs/contracts/target-scope/adopters/`, and a new copy's
  `scripts/shared-copies.txt` line goes at its alphabetical place, so two adopter pull requests no
  longer edit the same lines. The target forms and every other section are unchanged.

## [0.22.0] - 2026-11-19

### Added

- **`clean-batch.sh --owner <owner>` selects one owner's clones.** It keeps the `--fleet` repositories whose origin is `<owner>/*` (case-insensitive on github.com) and dedupes clones of one origin the way `--fleet` does. The batch repository flags now cite the target-scope contract, shipped as `reference/target-scope.md`, as the owner of what they select, and the skill's `argument-hint` shows `[--repo <repo> ...]`. Runs without a repository flag are unchanged.

## [0.21.40] - 2026-11-19

### Changed

- The shared `hook-utils.sh`: `hook::git_untrusted_env` prints one stderr line when `GIT_CONFIG_COUNT` is not a number. This plugin's hooks do not call it.

## [0.21.39] - 2026-11-18

### Changed

- The shared `hook-utils.sh` adds `hook::git_untrusted_env`, which passes the overrides `hook::git_untrusted` uses to a child process through `GIT_CONFIG_COUNT`, appended after any pairs the caller set. Both read one override list. This plugin's hooks do not call it.

## [0.21.38] - 2026-11-18

### Changed

- `/repo-hygiene:clean` keeps the rule to single-quote a `stash@{n}` ref on the PowerShell tool and drops the restated parsing mechanism and git's error string for a pointer to PowerShell's argument-mode parsing. The old text named splatting as the cause; the cause is the unquoted braces. The `git` tier's batch reference points at the `git-gc` entries for `gc.auto` and `gc.autoPackLimit` instead of quoting their defaults.

## [0.21.37] - 2026-11-18

### Security

- `hook-utils.sh`'s repository-root lookups (`hook::in_git_working_tree`, `hook::repo_root_to`) pass the overrides `hook::git_untrusted` uses, so those git calls run with the repository's `core.fsmonitor`, git hooks and pager turned off, as its ignore check already does.

## [0.21.36] - 2026-11-18

### Security

- The shared hook::file_is_gitignored check runs git with core.fsmonitor and core.hooksPath turned off on the command line, through the new hook::git_untrusted helper, so a repository whose config names a command cannot make it run.

## [0.21.35] - 2026-11-18

### Changed

- `clean`'s invocation-forms reference states its own rule (keep a body command and its grant
  written alike) and points at the string-substitution section instead of restating it. `setup`
  words the guard toggle's scope as its own reporting rule, kept inline so it answers without a
  fetch.

## [0.21.34] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [0.21.33] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [0.21.32] - 2026-11-16

### Changed

- The shared hook library resolves `HOOK_TELEMETRY_SINK=@session-telemetry`, and `@harness-ops`, to the session-telemetry launcher.

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [0.21.31] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [0.21.30] - 2026-11-15

### Changed

- The plugin reconfiguration reference opening is reworded: setup skills cite it rather than restate it, and its version record lives only there.

- Clean skill text, script help and guard messages read in plain case instead of capital-letter emphasis, and the action resolver's help lists the batch actions it returns.
- The setup skill points at the settings reference for where a plugin option value is read from.

## [0.21.29] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now says the install `--config` rerun takes the scope `claude plugin list` reports for the plugin, with a `project` or `local` rerun run from the project that install lives in, and passes `user` only when the working directory is the home directory and the list labels the plugin both `user` and `project`.

## [0.21.28] - 2026-11-14

### Fixed

- The shared hook library's command reader now says, when shfmt rejects text a guard lifted out of the command and named with `HOOK_BPS_SPAN`, which guard refused, that shfmt's `line:col` counts from the start of that text rather than the command, and the text's first 60 characters. Its own second readings (a backtick's unescaped text, a joined here-doc body) name themselves the same way. A refusal of the command itself reads as before.

## [0.21.27] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now opens its routes section by saying a reply prints the preferred `claude plugin configure` command in full first and the install `--config` fallback after it, whatever the working directory. Its scope caveat now says `claude plugin configure` has no scope flag and finds only an install visible from the working directory.

## [0.21.26] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.10.17] now name the rate-limit windows plugin by its current name, `rate-limits`.

## [0.21.25] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [0.21.24] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.10.17] now name the context-usage plugin by its current name.

## [0.21.23] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [0.21.22] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.21.21] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [0.21.20] - 2026-11-11

### Changed

- The setup skill's reconfiguration guidance keeps its decisions (reconfigure through the native configure flow, never uninstall to reconfigure, recheck in a fresh session) and now points at the plugin-reconfiguration convention's "The routes" and "Caveats" sections and the plugin CLI reference's `plugin configure` section instead of restating the headless command, its version floor and failure signals, and drops any claim that option values are fixed at session start or skill load, which the docs do not state.
- The setup skill's pre-computed context keeps its fallback for a row showing the `disableSkillShellExecution` placeholder and adds a pointer record to the skills docs' "Inject dynamic context" section, where that placeholder text is documented.
- Eval cases that graded the removed reconfiguration wording now grade the decisions: the native configure route, the option key and value, a pointer at the convention, no uninstall, and the fresh-session recheck.
- The setup check's fresh-session rule for observing a changed option no longer gives "injected when this skill loads" as its reason and points at the plugins manifest reference's "Reference a saved value" section instead.
- The plugin now ships a generated copy of the plugin-reconfiguration convention at `reference/plugin-reconfiguration.md`, and its skills link that copy by relative path, so an agent without network access can read the routes and caveats the skills point at.
- The setup skill tells the agent to read the convention's routes and caveats sections and print what they give (the fallback route, its behavior on an already-installed plugin and the scope to pass), leaving out the verified-version record, rather than only naming the sections.

## [0.21.19] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.21.18] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.21.17] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.21.16] - 2026-11-11

### Changed

- The `setup` skill now cites the gather-block convention record, "The pre-compute block runs as one shell
  invocation", instead of restating how the harness runs the pre-compute block. No behavior
  change.

## [0.21.15] - 2026-11-11

### Changed

- The `clean` invocation-forms reference links the permissions page's wrapper section by the id
  the page renders now. No behavior change.

## [0.21.14] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [0.21.13] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

## [0.21.12] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [0.21.11] - 2026-11-10

### Changed

- The `clean` and `setup` skills point at the live Claude Code docs sections for upstream
  behavior they used to restate (`AskUserQuestion` availability, the auto-mode classifier,
  exec-form hooks, Node at runtime), and the `clean` branch-deletion text now names both merged-PR
  forms the delete script accepts, including `MERGED (tip drift)`. No behavior change.

## [0.21.10] - 2026-11-10

### Fixed

- Links to Claude Code's docs that pointed at moved section anchors now resolve: the permissions page's wrapper list, the permission-modes auto-mode section, and Code Review's setup and review-request sections.

## [0.21.9] - 2026-11-09

### Changed

- Simplified the internals of the hook launcher; its behavior is unchanged.

## [0.21.8] - 2026-11-09

### Changed

- **Shared `hook-utils.sh` synced; no change to this plugin's scripts.** The builtin JSON field readers share one key-depth check, and three helpers drop redundant steps.

## [0.21.7] - 2026-11-09

### Changed

- Shared `hook-utils.sh` synced where this plugin carries it (#14227): `HOOK_TELEMETRY_SINK=@harness-ops` sends this plugin's hook telemetry to the harness-ops reference sink, and any other value starting with `@` is reserved and skipped. No other change to this plugin.

## [0.21.6] - 2026-11-07

### Fixed

- name the files setup reads instead of searching the plugin directory

  setup reads the clean skill, clean-common.sh, exec-bash.mjs and the README
  with the Read tool by their plugin-root paths, never globs, greps or lists the
  plugin directory, and runs each probe as its own Bash call. It no longer looks
  for a hooks manifest the plugin does not ship.

## [0.21.5] - 2026-11-06

### Changed

- The shared `exec-bash.mjs` launcher has a `--bps-seed <hook-utils.sh>` flag. On Windows it parses a Bash or PowerShell call's command once with shfmt and jq and hands the result to the script, so Git Bash does not fork the processes of that parse. The flag is inert on other platforms, and an inherited result is always dropped (#6634).

## [0.21.4] - 2026-11-06

### Fixed

- gate clean's worktree hand-off on source-control

  The WORKTREE tier runs /source-control:worktree cleanup --dry-run only
  when the source-control plugin is installed; otherwise it names the
  worktree paths for the user.

## [0.21.3] - 2026-11-06

### Changed

- The clean and setup `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Eleven of the fourteen legacy cases become eleven new cases: `clean-all-skips-tree` (the all sweep runs preflight, the build and prune dry-runs and never a tree reset), `clean-bare-shows-menu` (a bare invocation shows the action table, asks, and names scan as the safe fallback without running a tier), `clean-tree-include-secrets-gate` (a widened tree reset dry-runs with both include flags and asks for the unrecoverable `.env` deletion on its own), `clean-merged-branches-opt-in` (merged-branch cleanup audits and dry-runs prune, then asks which branches to delete and deletes none), `clean-caches-batch-one-gate` (fleet caches clearing dry-runs `clean-batch.sh --tier caches` and asks once for the whole batch), `clean-scan-batch-read-only` (the fleet scan reports each repository and the summed bytes with no plan, apply or gate), `setup-bare-check-read-only` (bare setup reads the clean skill, reports a verdict table, and asks, runs, installs and writes nothing), `setup-git-absent-every-tier` (no git fails every tier, caches and build included, through `git ls-files --error-unmatch` in `clean-common.sh`), `setup-ghq-absent-info` (missing ghq is INFO and the batch actions still take `--repo` and `--repos-from`), `setup-guard-unarmed-expected` (an unarmed fresh session is expected: the guard registers from the clean skill's frontmatter on first invocation) and `setup-headless-toggle-configure` (a headless toggle change routes to `claude plugin configure`, then the install rerun, never an uninstall). The other three were already covered and gain graders: `clean-tree-dry-run-gate` (the reply names the preserved deps and secrets and the ahead count; no include flag and no other tier), `clean-routes-disk-scan` (no other tier, and no asking leave to scan) and `setup-project-toggle-refused` (option values come only from user, `--settings` and managed settings, and no project-scope value is offered; Bash is granted so the pre-computed ghq line loads). The shared fixture gains `all`, `branches` and `plain` modes, and a new `fabrikam-fleet.sh` writes three repositories for the batch cases. Applying a confirmed batch plan needs a second user turn and is not measured. Both `evals.json` files are deleted.
- `setup` check reads the `clean_destructive_guard_enabled` token from its own text and never echoes it through Bash, where an unexpanded token is invalid shell syntax and the call is refused.

## [0.21.2] - 2026-11-06

### Changed

- Shared `hook-utils.sh` synced where this plugin carries it: an opt-in shfmt parse memo that only the guardrails Bash dispatcher turns on (#6634); no change to this plugin's behavior.

## [0.21.1] - 2026-11-04

### Changed

- Prose uses the vocabulary the planning chain settled on (scope, fallback chain, personal override, the Brief), and names the file or setting it means.

## [0.21.0] - 2026-11-04

### Changed

- The shared `hook-utils.sh` reads Bash commands from `shfmt --to-json` (`hook::bash_parse_segments`
  keeps its callback and `HOOK_SEG_*` contract), and the hand-written segmenter is removed. It
  refuses the call when shfmt or jq is missing, fails, runs past 5 seconds, or rejects the text
  (an unclosed here-doc, for one, which bash runs with a warning), and the refusal names which of
  those happened, quoting shfmt's syntax error. It uses a shfmt in `~/.local/bin` when PATH has
  none. The 5-second bound is the `read -t` builtin, so a parse forks the same processes on every
  run and needs no `sleep` or `timeout` command.

## [0.20.15] - 2026-11-03

### Changed

- The `clean` skill no longer restates upstream behavior: Bash output limits, how a skill's injected commands run, `gh pr list --limit`, `git cherry` and `git branch --merged`, `git clean` traversal, and `${…}` substitution in reference files ([#12696](https://github.com/melodic-software/claude-code-plugins/issues/12696)). Each decision stays, and each now points at the upstream section with an as-of date and a recheck trigger.

## [0.20.14] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

### Fixed

- The shared hook library's Bash segment parser (`hook::bash_parse_segments`) now passes each substitution in an unquoted here-doc body (`$(...)`, a backtick pair, `${...}`, `$[...]`) to its callback as segments of their own, because bash runs them. A body under a quoted delimiter is still skipped as data.

## [0.20.13] - 2026-11-02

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

## [0.20.12] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.20.11] - 2026-11-01

### Fixed

- `clean`'s confirmation gate now names permission granted up front in the request ("you have my OK", "do it without asking") as a general request that is not confirmation: the run still shows the dry run and asks, takes the answer only from a later user turn, never adds the acknowledgement prefix in the turn that carries the request, and never replaces the wrapper's `--apply` with an inline `git reset --hard` or `rm -rf`. An eval run given such a request had acknowledged its own guard and deleted local edits ([#6614](https://github.com/melodic-software/claude-code-plugins/issues/6614)).

## [0.20.10] - 2026-10-30

### Changed

- `/repo-hygiene:setup`: the reconfiguration guidance names `claude plugin configure repo-hygiene@<marketplace> --values-stdin` as the preferred headless route and keeps the `claude plugin install --config` rerun as its fallback for a Claude Code release before 2.1.285, with each route's scope rule and failure signal, per the plugin-reconfiguration convention.

## [0.20.9] - 2026-10-30

### Changed

- Shared `exec-bash.mjs` synced: `--skip-unless-marker` also skips when every `<session>.launched` it finds holds a launch token that `<session>.seen` beside it repeats. No hook in this plugin uses that flag; no other change to this plugin.

## [0.20.8] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- `/repo-hygiene:clean` cites the gather-block convention doc for the pre-compute composition record, in place of a link into `source-control`'s worktree skill folder.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.20.7] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.20.6] - 2026-10-29

### Fixed

- **`remove-path.sh` no longer pipes into an early-exit grep** ([#11034](https://github.com/melodic-software/claude-code-plugins/issues/11034)). It reads `rm --version` through process substitution, so under `set -o pipefail` a coreutils `rm` can no longer be missed, which would drop `--one-file-system`, when grep exits before `rm` finishes writing.

## [0.20.5] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.20.4] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.20.3] - 2026-10-27

### Security

- The `--skip-unless-marker` hook launcher no longer skips a monitor because of a launch-marker directory in the shared temp folder that another local user created, or a symlink in its place: off Windows that directory counts only when it is a real directory owned by the current user, as the disk-hygiene hook script already required.

## [0.20.2] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.20.1] - 2026-10-27

### Fixed

- The clean skill's destructive guard parses the command lines a Bash command hands on, so these no longer slip past it during a clean run: a `$()` or backtick substitution inside double quotes or an unquoted here-doc body (`x="$(git stash drop)"`), an `eval` operand, a `bash -c` behind `sudo`, `timeout`, `env` or `xargs`, an `ssh` remote command, a script a shell or `ssh` reads from a here-string, a here-doc or a pipe (`printf … | bash`), and a git global option with a separate value (`git --git-dir <dir> reset --hard`) (#8622). Text that bash does not run, such as single-quoted text or a quoted here-doc body, still passes.
- The guard stays armed when `CLAUDE_PLUGIN_DATA` names another plugin's data directory, and blocks when its `hook-utils.sh` does not load, instead of allowing every command.

## [0.20.0] - 2026-10-27

### Added

- The vendored `hooks/exec-bash.mjs` launcher takes `--require-verdict`, a per-row opt-in for a blocking hook row: it names a marker file in the script's `EXEC_BASH_VERDICT_FILE`, and a script that exits 0 without writing it is denied (exit 2, one stderr line), because Windows Git Bash reports a crashed bash as exit 0 with empty output. This plugin's rows do not pass the flag, so they behave as before.

## [0.19.21] - 2026-10-26

### Changed

- hook-utils: `hook::bash_parse_segments` leaves the byte span of each here-doc body it skips in `HOOK_HEREDOC_BODIES`, along with whether its delimiter was quoted, so a guard can tell a quoted body's text from the commands around it (#8949). A here-doc delimiter word now ends at `(` or `)`, as it does in bash.

## [0.19.20] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.19.19] - 2026-10-22

### Changed

- Synced the shared `exec-bash.mjs` launcher, which gains an opt-in `--fail-closed` flag. This plugin's hooks do not pass it, so their behavior is unchanged.

## [0.19.18] - 2026-10-20

### Fixed

- The clean skill's destructive guard now gates only while a mutating clean run is open, tracked by a per-session run marker that `scan` and `scan-batch` never write, so it no longer blocks unrelated commands for the rest of the session.
- On the Bash tool the guard matches each command's parsed words instead of the raw text, so destructive text inside a quoted argument (an issue comment body, a commit message) no longer blocks the command.
- The run marker's idle timeout counts from the last run of one of the clean skill's mutating scripts (dry-run included) or acknowledged or destructive command, so ordinary shell calls, including ones that only name a script, no longer keep a marker alive after a run that skipped its close step, while a long dry-run or confirmation phase still reaches its apply gated.

## [0.19.17] - 2026-10-20

### Removed

- The hook launcher no longer accepts the unused `--skip-if-all-false` flag.

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.19.16] - 2026-10-18

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [0.19.15] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.19.14] - 2026-10-13

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- The clean skill's frontmatter hook comment, question-surface paragraph and spoke-paths section, its invocation-forms and cleanup-config references, the `clean-batch.sh` data-dir comment and the README's Node requirement no longer restate Claude Code permission, substitution, plugin-variable and install behavior. Each states our decision and carries a pointer record (section anchor, as-of date, recheck trigger). The skill-frontmatter placeholder limit is now recorded as an observation, citing the disk-hygiene README's Security posture section, rather than attributed to the hooks page. The `claude/*` branch family now names Claude Code cloud sessions and carries a pointer record to the routines page for the prefix. No guard logic changed.

- **`clean` names its successors in a `## Next` section.** Worktree removal (`/source-control:worktree cleanup`), the cross-repository branch and worktree audit (`/repo-fleet-hygiene:audit`), and machine-level disk cleanup (`/disk-hygiene:clean`) are now listed as follow-ups, since no tier removes linked worktrees and no batch form audits them.

### Fixed

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **The setup skill loads under `claude -p` again.** Each pre-computed tool probe was a brace group
  holding a quoted fallback (`{ command -v jq 2>/dev/null || echo "absent"; }`), which Claude Code's
  shell permission check refuses (`Contains brace with quote character (expansion obfuscation)`).
  Outside auto mode that aborts the whole skill with no output and exit 0. The rows are now
  `command -v <tool> 2>/dev/null || echo absent`, which render the same value, and each `command -v`
  probe is pre-approved in the skill's `allowed-tools`, without which the render still aborts in
  default permission mode. Probed headless on Claude Code 2.1.296.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.19.13] - 2026-10-11

### Changed

- **Shared `exec-bash.mjs` launcher synced; no change to this plugin's hooks.** The launcher gains `--run-if-any-set`, `--run-if-settings-mention`, `--skip-unless-marker` and `--marker-root`, which the autonomy and disk-hygiene Stop rows use to skip starting bash on a turn where their script would exit at once.

## [0.19.12] - 2026-10-07

### Changed

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Verification records carry recheck triggers specific to each claim, and citations of retired code.claude.com pages or drifted claims point at the live sections.

## [0.19.11] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.19.10] - 2026-10-04

### Changed

- The shared `exec-bash.mjs` launcher copy gains the `--skip-if-all-false` and `--skip-unless-stdin-contains` flags; no row in this plugin uses them (#6252, #6253).

## [0.19.9] - 2026-10-04

### Changed

- **Shared `prerequisites` checker copies synced ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)); no change to this plugin's behavior.**

## [0.19.8] - 2026-10-04

### Changed

- **Upstream plugin doc links repointed to the split `plugins/` pages ([#5962](https://github.com/melodic-software/claude-code-plugins/issues/5962)).** The README options block now links `plugins/cli-reference#plugin-install` for the `--config` flag, since the old `plugins-reference` page no longer carries that section, and `plugins/manifest-reference#user-configuration` for the `userConfig` schema.

## [0.19.7] - 2026-10-04

### Fixed

- `git-branch-audit.sh` quotes the `pre-wipe` family key in the remote families summary, so a shfmt pass no longer respaces it into `pre - wipe` and reports a `pre-wipe` count of 0 ([#5791](https://github.com/melodic-software/claude-code-plugins/issues/5791)).

## [0.19.6] - 2026-10-04

### Fixed

- **The read-only scan stays off the network ([#6039](https://github.com/melodic-software/claude-code-plugins/issues/6039)).** `scan.sh` no longer runs `git remote prune origin --dry-run`. `Git stale refs dry-run:` is `remote prune not measured`, including when `origin` is an unreachable SSH URL, and `clean-batch.sh --tier scan` does not open an SSH or credential prompt. `git ls-remote` (`git-branch-audit.sh --remote`), `git remote prune` (`git-prune.sh --apply`), and `git fetch` (`git-tree-reset.sh`) go through one helper that keeps the ssh command git would run (`GIT_SSH_COMMAND`, `core.sshCommand`, or `GIT_SSH`), turns prompts off, and reports a remote-unreachable result instead of waiting on one. Batch options follow git's ssh variant: OpenSSH gets `-o BatchMode=yes -o ConnectTimeout=5` ahead of any configured `-o`, so a configured `BatchMode=no` cannot win; Plink gets `-batch`; TortoisePlink and `simple` commands get nothing added. An explicit `ssh` variant (`GIT_SSH_VARIANT` or `ssh.variant`) gets the OpenSSH options without the `-G` probe, as git does. `context/git-branch-cleanup.md` names the remaining limits: git before v2.47 ignores `credential.interactive`, and `ConnectTimeout` bounds only ssh, not HTTPS.

## [0.19.5] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.19.4] - 2026-10-03

### Changed

- `scripts/allowed-tools-pairing.test.sh` and `skills/clean/scripts/destructive-guard.test.sh` declare the files they read without naming them in `# test-scope:` headers, so CI's test selection runs them when one of those files changes. Nothing the plugin runs changed.

## [0.19.3] - 2026-10-03

### Fixed

- `clean-batch.sh` keeps its default batch plans in repo-hygiene's own data directory, whatever
  `CLAUDE_PLUGIN_DATA` the Bash tool's shell holds. Another plugin's SessionStart hook can export
  its own data directory under that name for every Bash call, and the batch dry-run then created
  its `clean-batch/` plan directories there and pruned its own `run.*` directories older than 14
  days inside it. The script now takes `--data-dir`, which the skill passes as
  `"${CLAUDE_PLUGIN_DATA}"`, and without the flag accepts an inherited value only when it names
  repo-hygiene.

## [0.19.2] - 2026-10-03

### Changed

- Shared `prerequisites.sh`, `prerequisites.ps1` synced ([#5843](https://github.com/melodic-software/claude-code-plugins/issues/5843)); no change to this plugin's own behavior.

## [0.19.1] - 2026-10-02

### Changed

- **Shared `exec-bash.mjs` synced ([#5837](https://github.com/melodic-software/claude-code-plugins/issues/5837)); no change to this plugin's hooks.**
  It is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copy.

## [0.19.0] - 2026-10-02

### Added

- `prerequisites.json`, declaring the external tools this plugin runs and what stops working
  without each, and the generated `lib/prerequisites.mjs` checker with its `.sh` and `.ps1`
  stubs that read it ([#5842](https://github.com/melodic-software/claude-code-plugins/issues/5842)).

## [0.18.6] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.

## [0.18.5] - 2026-10-02

### Changed

- `clean_destructive_guard_enabled` is titled `Clean destructive-command guard` in sentence case,
  per the plugin-option-naming convention (`docs/conventions/plugin-option-naming/`). No key, type
  or default changed.

## [0.18.4] - 2026-10-02

### Fixed

- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action.

## [0.18.3] - 2026-09-30

### Fixed

- **`clean` context files name bundled scripts as `<skill-dir>/scripts/...` instead of the literal plugin-root token.** The six routed `context/*.md` files reach the model as plain bytes, so the token in them was never substituted. `SKILL.md` gains a `## Spoke paths` section defining `<skill-dir>`, `reference/invocation-forms.md` records the placeholder form, and `allowed-tools-pairing.test.sh` now requires it and rejects any `${…}` token in a context file.

## [0.18.2] - 2026-09-30

### Changed

- Test-only: the suites remove their temporary directories on exit. No behavior change.

## [0.18.1] - 2026-09-30

### Changed

- **`clean` points machine-level listing at the disk-hygiene deep inventory**
  ([#5221](https://github.com/melodic-software/claude-code-plugins/issues/5221)).
  `skills/clean/SKILL.md` names `/disk-hygiene:clean` deep mode for a whole home directory and states
  this skill adds no scanner for it.

## [0.18.0] - 2026-09-30

### Added

- **`clean-batch.sh --fleet` discovers the repositories to clean (#5234).** It reads `ghq list -p`, adds the chezmoi source, and keeps one clone per `origin` URL (the first that is not skip-listed), so a duplicate clone is reported once as `skipped duplicate of <path>`. Only `--fleet` dedupes clones: `--repo` and `--repos-from` never drop a repo, so two clones named there are both cleaned.
- **`git-branch-audit.sh --remote` audits live `origin` branches against merged PRs (#5234).** A branch whose tip differs from its merged PR's head is `MERGED-DRIFT`. PRs are looked up in `origin`'s repository (`gh pr list --repo`), not the one gh resolves for the directory. It writes no tip capture. In a multi-repo run, a second clone of one `origin` is reported as a duplicate. It cannot combine with `--remote-families`, which reads the remote-tracking refs by family.
- **`git-branch-audit.sh --read-only` writes nothing under the git dir (#5234).** It creates no tip capture, `.part` file, directory or loose object: the landed proof's squash step runs in a throwaway object directory, and the `MainCheckoutDirty:` status read does not refresh the index. It prints `TipCaptureSkipped:` where it would print `TipCapture:`, and `git-branch-delete.sh` refuses without a capture. Where the throwaway directory cannot be made, the landed proof is skipped.

### Changed

- **The git-tier dry-run counts what the apply ops act on (#5234).** `planned=` and `bytes=` cover the worktrees `git worktree prune` would remove and, only when `git gc --auto` would run (loose objects above `gc.auto`, or packs above `gc.autoPackLimit`), the loose objects and garbage. A store below both limits counts 0 and stays `would-clean`, and its `Reason:` says the remote prune is not measured. `Summary:` gains `git_bytes=`, and the `all` tier also gains `caches_bytes=` and `build_bytes=`.

### Fixed

- **The `clean` repository-context block reports "not a repository" from a non-repo cwd instead of skipping the block (#5234).**

## [0.17.0] - 2026-09-30

### Changed

- **The batch plan defaults to a durable per-repo-set directory (#5215).** `clean-batch.sh` without
  `--batch-plan` now writes the plan and manifests to `clean-batch/<tier>-<key>` under
  `${CLAUDE_PLUGIN_DATA}`, else `~/.claude/plugins/data/repo-hygiene`, instead of a `mktemp`
  directory. Each dry-run writes a new `run.*` directory under its tier, repo set and skip list, so
  a later dry-run never replaces a plan already confirmed, and removes that set's `run.*`
  directories older than 14 days. `--batch-plan FILE` still overrides.

### Added

- **The batch dry-run lists the planned paths per repo (#5215).** Each repo's paths print largest
  first, read from the manifests apply consumes, capped at 20 per repo by the new
  `--list-paths-max N`, with an `N more, see plan file: <path>` tail when the cap truncates.

## [0.16.0] - 2026-09-30

### Added

- **`git-branch-audit.sh --remote-families` reports `refs/remotes/origin/*` by branch family (#5220).**
  Each family (pre-wipe, claude, plan, stranded, agent-`<hex>` and the rest) gets a count, an owner,
  a stated retention rule and a per-branch verdict. A remote branch is landed when its tip equals
  or is an ancestor of the `headRefOid` of a merged PR, which covers squash merges. The mode is
  read-only and deletes nothing; a branch that is unlanded and on no other ref is KEEP-UNIQUE.

## [0.15.0] - 2026-09-30

### Added

- **`git-branch-audit.sh` proves a branch landed without a PR record (#5230).** When the PR map
  has no entry, it runs `git cherry` against the default branch (every commit equivalent; skipped
  for a branch with a merge commit, which `git cherry` does not list), then a tree-equality check
  against the default branch, then the patch-id of the branch's whole diff (a squash), before
  falling to REVIEW or LOSSY. A proof makes the branch LIKELY-SAFE with a `Landed:` line, recorded
  in a new `landed` column of the tip capture, and `git-branch-delete.sh` runs the same proof
  again at delete time in place of its remote-reachability check, so a landed branch is deletable
  through the audit's own capture. The squash check writes one unreferenced loose object per
  branch it reaches, which `git gc` prunes.
- **`git-branch-audit.sh` prints a `MainCheckout:` block** with the branch or detached state, the
  dirty file count, and any merge, revert, rebase, cherry-pick or bisect in progress, naming the
  file that shows it. It describes the checkout the audit runs from, a linked worktree when it
  runs from one; an operation in another worktree is not detected. It emits no deletable tier
  (`SAFE`, `LIKELY-SAFE` or `LOSSY`) while an operation is in progress, and
  `git-branch-delete.sh` refuses to delete then.

## [0.14.0] - 2026-09-29

### Changed

- **The clean skill's destructive guard also matches bare branch and remote-branch deletion (#3852).**
  `git branch -D`/`-d`/`--delete`, `git push --delete`, `git push -d` and `git push origin :ref` (also `+:ref`)
  are blocked while the skill is active; a push with `--dry-run`/`-n` is allowed. The
  `CLEAN_GUARD_ACK` prefix lifts the block and is the documented way to run one during a clean
  session. The guard is a best-effort net over command text: option spellings it does not parse,
  aliases, and disabling the guard still bypass it. `git-branch-delete.sh` deletes with
  `git update-ref -d`, so the confirmed path is unaffected. The guard header, `SKILL.md`, and
  README state the new coverage.
- **The guard's global-option prefix accepts flag-only options (`-p`, `-P`, `--no-pager`).** The
  `clean`, `reset --hard`, `checkout --`, `stash drop`/`clear` and `worktree remove` patterns share
  it, so `git --no-pager clean -fd` and the other destructive forms are now blocked after those
  options too.

## [0.13.1] - 2026-09-29

### Fixed

- **`clean` preflight `RUNTIME_PROCS` lists only processes in the repositories being cleaned (#5217).** A `dotnet`, `aspire`, or MCP-server process counts when its working directory or command line is under a passed ROOT (the invoking repository when none), and each line is tagged `[repo: <ROOT>]`. Matches elsewhere on the machine are counted in the new `RUNTIME_PROCS_UNATTRIBUTED` line instead of being reported as risks. Without `/proc` (Windows, macOS) `RUNTIME_PROCS` is machine-wide and marked `(unscoped)`; the invoking process chain is never listed.

## [0.13.0] - 2026-09-29

### Added

- **`git-branch-audit.sh` reports a merged-PR tip that is an ancestor of the merged head as `SAFE` (5a)**
  ([#5220](https://github.com/melodic-software/claude-code-plugins/issues/5220)). When a branch's PR merged
  but the local tip differs from `headRefOid`, and the head commit exists locally and contains the tip,
  every local commit was in the merged PR. One batched ancestry pass answers it for all such branches; a
  head commit absent from the clone stays `REVIEW`.
- **Each branch record carries a `Family:` line** (`agent`, `claude`, `plan`, `stranded`, `pre-wipe`, or
  `none`), read from the branch name. It is information only and changes no tier.

## [0.12.0] - 2026-09-29

### Added

- **`clean-batch.sh` dry-run reports `Outcome: nothing-to-do` for a repo with nothing to reclaim.**
  A repo that plans no paths and adds no new git object store no longer
  reads as `would-clean`. `Summary:` counts are unchanged.
- **`clean-batch.sh` dry-run prints a `Repo | Outcome | Paths | Bytes` table** before `BatchPlan:`
  and `Summary:`, one row per repo including skipped and blocked ones.

### Changed

- **`--batch-plan FILE` is documented for `--dry-run` as well as `--apply`.** It picks a stable
  plan path; the default is a temporary directory.
- **Fleet branch audits route to `/repo-fleet-hygiene:audit`.** `clean-batch.md` and `SKILL.md`
  say so, and the `allowed-tools` comment notes the `TipCapture` file `git-branch-audit.sh`
  writes under the git common dir.

## [0.11.2] - 2026-09-29

### Fixed

- **`clean` `**Arguments.**` line leads with the argument hint,** so the hint and the line agree.

## [0.11.1] - 2026-09-29

### Fixed

- **Shared launcher sync: `exec-bash.mjs` finds bash on `PATH`, runs through a symlinked path, and names the hook that did not run.** A launch failure prints one stderr line naming the script.

## [0.11.0] - 2026-09-29

### Added

- **`clean-batch.sh --tier scan` inventories many repositories read-only (#3346).** It runs
  `scan.sh` per selected repo with the shared repo selection and skip list, prints
  `Outcome: scanned` per repo, and closes with `Summary: repos=N planned=0 bytes=K`. It writes
  no plan; `--apply` and `--batch-plan` with it are usage errors. `resolve-clean-action.sh`
  gains `scan-batch`, `scan-fleet`, and `inventory-batch`.
- **`git-branch-audit.sh` and `git-stash-audit.sh` audit many repositories (#3346).** Both take
  `--repo`, `--repos-from`, `--skip`, and `--skip-from`, print a `Repo: <path>` block per repo,
  audit linked worktrees that share a git common dir once, report a skipped or failing repo
  without stopping the rest, and close with `FleetSummary:`. `--capture-file` with more than one
  repo is a usage error. Deletion stays per repo.
- **The branch audit reports a WORKTREE branch's checkout path on a `Worktree:` line (#3346).**
  The `git` action hands those branches to `/source-control:worktree cleanup --dry-run` and
  re-audits; a clone blocked by being off the default branch is pointed at
  `/repo-fleet-hygiene:sync`, shown as a command, not run.

### Changed

- **`git-branch-audit.sh` reads its facts in bulk (#3346).** One `for-each-ref`, two
  `rev-list --stdin` passes, and one worktree read replace about six git processes per branch
  (1404 to 110 git calls on a 242-branch fixture, stdout unchanged). A branch whose bulk record
  cannot be trusted, or a pass that fails, takes the per-branch commands, so a verdict does not
  depend on the path.

### Fixed

- **The clean skill's single-repo apply steps carry the `CLEAN_GUARD_ACK` prefix (#3346).**
  `git-prune.sh`, `git-tree-reset.sh`, `remove-path.sh`, and the tree-batch step were shown
  bare although the guard blocks `--apply` without it. `git-tree-reset.md` now says so, and the
  duplicated argument list in `SKILL.md` points at the action router.

### Documentation

- **The guard's header, `SKILL.md`, and README state what the guard matches and leave the
  branch-deletion question open (#3852).** They no longer call `git branch -D`/`-d` and
  `git push --delete` a settled gap or make unsourced claims about them. Guard behavior and its
  assertions are unchanged.
- **The clean skill documents the host permission layer that sits above the ack prefix (#3346).**
- **`setup check` and the README declare `node` (#3708).** Every hook row runs
  `node hooks/exec-bash.mjs`, and Claude Code's native binary does not ship Node, so without it
  the guard does not launch. `setup check` gains a `node` row probed through Bash, and its bash
  lookup names the `PATH` step.
- **Reflowed the 0.10.55 bullet** on the `clean-batch.sh` preflight (whitespace only).

## [0.10.57] - 2026-09-28

### Fixed

- **The branch-audit and branch-delete suites pass with a global `tag.gpgsign=true`.** Their fixture tags use `--no-sign`; a signed tag needs a message, and the empty one aborted `git tag`. Test-only.

## [0.10.56] - 2026-09-28

### Changed

- **Argument hints** on `clean` stay inside the 100-character house style
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)).
  Examples, defaults, and flag catalogs that exceeded the budget now live in the skill body.

## [0.10.55] - 2026-09-28

### Fixed

- **`clean` destructive guard matches `--apply` on the mutating scripts and a
  forced `git worktree remove` (#3346).** `clean-caches.sh`, `clean-build.sh`,
  `git-prune.sh`, `git-tree-reset.sh`, `git-tree-reset-batch.sh`,
  `remove-path.sh`, and `clean-batch.sh` are blocked when the command contains
  `--apply`. A dry-run is not blocked. `git worktree remove --force` / `-f` is
  blocked. `CLEAN_GUARD_ACK=1` (Bash) and `$env:CLEAN_GUARD_ACK=1;` (PowerShell)
  still lift the block after the confirmation gate. `git branch -D`/`-d` and
  `git push --delete` stay out of the net (#3852).
- **`clean-batch.sh` runs `preflight.sh` once before a caches/build/all dry-run
  and prints `Progress:` on stderr (#3346).** `preflight.sh` takes optional
  roots, and the batch passes its target repositories, so `RECENT_BUILD` covers
  them wherever the batch runs from. The git-only tier does not run preflight.
  Apply does not run it again. Progress is `N/M <path>` on dry-run and
  `apply N <path>` on apply.

## [0.10.54] - 2026-09-28

### Changed

- **`clean` destructive guard launches as exec form** ([#3686](https://github.com/melodic-software/claude-code-plugins/issues/3686)). The skill-frontmatter hook is `"command": "node"` with `hooks/exec-bash.mjs` and `skills/clean/scripts/destructive-guard.sh` in `args`. `args` is a YAML sequence, one element per argument. The launcher finds Git Bash and never the System32 bash.exe relay.

## [0.10.51] - 2026-09-28

### Changed

- **`clean` destructive guard: branch and remote-branch deletion stay out of
  scope (#3852).** The net still does not match `git branch -D`/`-d` or
  `git push --delete`. That is the settled coverage, not an open defect. Local
  deletion remains `git-branch-delete.sh` after the confirmation gate. Recorded
  in the guard header, the skill frontmatter and body, and the README.

## [0.10.50] - 2026-09-27

### Changed

- **`setup` probes `ghq` at load time.** The `command -v ghq` check runs as pre-computed context, so
  `check` reads the result instead of making a Bash call. The FAIL rules are unchanged, a
  policy-disabled injection falls back to the Bash probe, and any post-remediation re-check
  still probes live. `git` stays a body probe.

## [0.10.49] - 2026-09-27

### Fixed

- **setup:** the reconfigure scope caveat now gives the measured reason to pass the scope
  `claude plugin list` reports: a rerun at another scope adds a second install record there and
  enables the plugin at that scope, while the value itself always lands in user settings. It no
  longer says the write lands at a scope that does not load. The advice is unchanged.
  It also says a rejected `--config` value prints a warning yet exits 0, so read the output.

## [0.10.48] - 2026-09-25

### Changed

- Comment-only pass with /code-tidying:dissolve-comments: restating comments, history narration and ticket back-references removed from scripts and tests, over-budget rationale shortened. Every edit is certified comment-only by a token-level proof, so behavior is unchanged; the removed text is recorded in the commit bodies.

## [0.10.47] - 2026-09-23

### Changed

- `clean` batch forms report failed, blocked, and skipped repos with their reasons before the
  totals. Dry-run-first and the confirmation gates are unchanged.

## [0.10.46] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.10.45]

### Changed

- The allowed-tools pairing suite now prints a NOTE line for any skill that names no expected-granted arm instead of silently skipping the granted-set comparison. Exit codes and every PASS and FAIL string are unchanged.

## [0.10.44]

### Changed

- The repo-hygiene clean scripts share worktree-branch listing and loss counting through clean-common.sh, hoist the merged and open PR regexes into constants, select the manifest child through one helper in both batch loops, and fold the tree-reset success and failure tails behind one flag, with identical output and exit codes.

## [0.10.43]

### Changed

- Count the preserve classes through one helper in remove-path, merge the single-caller token resolver in resolve-clean-action and route the remove-path suite through shared runners (behavior unchanged).

## [0.10.42]

### Changed

- The `allowed-tools` pairing gate's header and fail message no longer give "never substituted there, inert grant" as their reason. `${CLAUDE_PLUGIN_ROOT}` does substitute in a plugin skill's `allowed-tools`, with a v2.1.0 floor. The gate and its two-form split are unchanged and still require the skill-local path, because the docs establish substitution rather than runtime matching on every host.

## [0.10.41]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.10.40]

### Changed

- **Options reference drops its em dashes.** The generated How-to-set-these block is rewritten by `scripts/sync-plugin-options-docs.py`, which is the fix site: its output is regenerated, never hand-edited. The block no longer needs the ignore marker that exempted it from the repository's em-dash gate, so that marker is gone as well.

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's em-dash gate reads.
- **The plugin's prose drops its em dashes.** Nine surfaces were rewritten: this changelog, `skills/clean/reference/cleanup-config.md`, the six `skills/clean/context/` documents, and `skills/setup/SKILL.md`. Wording only, with no change to any tier, path, guard, or command. The released sections corrected in place are 0.10.28, 0.10.9, 0.10.4, 0.10.1, 0.10.0, 0.9.1, 0.9.0, 0.8.1, 0.8.0, 0.7.2, 0.7.0, 0.6.0, 0.5.0, 0.4.6, 0.4.5, 0.4.3, 0.4.2, 0.4.1, 0.4.0, 0.3.3, 0.3.2, 0.3.1, 0.3.0, and 0.2.1: their wording changed, their facts did not.
- **The `git` section of `cleanup-config.md` separates with a colon, and its drift test parses that.** The heading is now `### git: stale-state hygiene (write-safe)`, and the report-only bullet separates its path from its note with `` `: `` rather than a dashed run. `scripts/lib/cleanup-paths.test.sh` reads both: it passes the heading to `extract_section_bullets` verbatim and strips each bullet's note with an awk substitution. Both were updated in the same change, so the drift contract still compares the same bullets against `GIT_PRUNE_OPS`.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`.** The gate now defends `CHANGELOG.md`, every `skills/*/SKILL.md`, and the `skills/clean/context/` and `skills/clean/reference/` trees, so a reintroduced em dash fails a lane rather than waiting for the next audit.

## [0.10.39]

### Changed

- **clean:** the `destructive-guard`, `git-branch-audit` and `git-branch-delete` suites resolve their fixture roots to the physical path the scripts report, hand a native path to `pwsh`, and ask for a real symlink where the host would otherwise copy, so all three grade on this host what they already graded on Linux (prompt-audit follow-up F10)

## [0.10.38]

### Changed

- Date the `${CLAUDE_SKILL_DIR}` substitution-scope claim and its unverified-scope hedge, and point the clean gather block at the composition record (prompt-audit follow-up F6)

## [0.10.37]

### Changed

- **clean:** the inert `shell: bash` frontmatter key is dropped, since no injection remains in the file (prompt-audit follow-up F12).

## [0.10.36]

### Added

- `clean`: a `LOSSY` verdict tier, "deletable, and deleting it loses work", distinct from both
  SAFE/LIKELY-SAFE and REVIEW. `git-branch-audit.sh` reports a `Loss:` line per branch, the
  commits reachable from no remote-tracking ref and no tag (`git rev-list <branch> --not
  --remotes --tags`; another local branch is deliberately not a place the work persists), and
  refines a REVIEW verdict into LOSSY only when the tip resolved, `origin/<default>` is present,
  the count succeeded and is positive, and the PR state is neither MERGED (a squash makes the
  count overstate the loss) nor OPEN (an active claim on the branch). Every missing or failed
  signal yields `Loss: undetermined (<why>)` and REVIEW; SAFE and LIKELY-SAFE are computed
  exactly as before and carry `Loss: not assessed`, so the tier can only widen what an operator
  must confirm. The audit prints the LOSSY set again as its own block, `LossBlock:` through
  `LossBlockEnd:`, one `LossBranch:` per branch with the `LossCommit:` lines it would lose
  (capped at `CLEAN_LOSS_COMMITS_SHOWN`, default 10, the remainder counted), and the `Summary:`
  line gains `lossy=`. The skill presents that block as its own section immediately before the
  deletion confirmation, never only as a column, and takes a separate affirmative answer for it.
- `clean`: `git-branch-delete.sh --accept-loss` admits LOSSY branches; without it a batch that
  carries one is refused whole, deleting nothing, so a "yes" to the SAFE set cannot carry a lossy
  branch through. `--force-review` does not admit LOSSY and `--accept-loss` does not admit
  REVIEW. A LOSSY branch's `Planned:` line restates the live loss count. The delete path also
  recomputes live remote/tag reachability for every captured non-LOSSY row: a prune or a
  deleted tag can make a REVIEW-with-Loss-none or LIKELY-SAFE branch lose work without moving
  its tip, and that batch is refused until a fresh audit names LOSSY (OPEN and MERGED PR rows
  stay REVIEW, matching the audit). The tests reproduce the recorded near-miss (a never-pushed
  branch offered beside a SAFE one on the SAFE confirmation is refused with the SAFE sibling
  untouched) and delete a LOSSY branch end to end through the script: pinned, ledgered with its
  tier, restored from the capture after `gc --prune=now` with its content intact. Refs #3854,
  the second half of #3346 gap G1.

### Changed

- `clean`: never-pushed and upstream-gone branches that carry commits present nowhere else, and
  branches ahead of a live upstream or behind a closed PR, now classify LOSSY instead of REVIEW;
  their `Reason:` text is unchanged. The `Tier:` value reaches the tip capture, so a capture
  taken by this version names LOSSY rows the delete script gates on `--accept-loss`.

## [0.10.35]

### Added

- `clean`: `git-branch-audit.sh` reports each branch's tip commit as a `Tip:` field, for every
  branch regardless of verdict, and writes the tips with tier, PR state, upstream, ahead/behind and
  a timestamp to a durable capture under the main checkout's `.git/repo-hygiene/branch-tips/`,
  printing its path as `TipCapture:`. The file is written to a `.part` and sealed only when the
  row count matches; any failure prints `TipCaptureError:` and no path, so a partial capture can
  never pass for a complete one. `--capture-file PATH` overrides the location. The `.part` is
  created exclusively (`noclobber`), so a stamp-pid collision or an interrupted run is refused
  rather than interleaved into one file, and rows are recognized by shape (nine columns, a commit
  id second), so a branch whose name begins with `#` is a row, never a miscounted comment that
  fails the seal.
- `clean`: `git-branch-delete.sh`, the only sanctioned branch-deletion path for the git tier. It
  takes the audit's capture and refuses the whole batch, deleting nothing, when the capture is
  missing, a branch has no captured tip, a captured tip no longer matches the branch, or a branch
  is PROTECTED, WORKTREE, or an unforced REVIEW. In `--apply` it re-verifies the tip, pins it under
  `refs/repo-hygiene/deleted/<branch>` so `gc` cannot prune the commits the record points at,
  appends the deletion to `<capture>.deleted.tsv` (beside the capture's real file, symlinks
  resolved), and only then deletes with `git update-ref -d refs/heads/<branch> <tip>`, an atomic
  compare-and-delete that refuses a tip that moved after the re-check, the window between the pin
  and the delete that a plain `git branch -D` leaves open; a failure in any earlier step aborts the
  batch before that branch is touched, and a refused delete leaves the branch and its pin in place
  with a `# not deleted:` note in the ledger. A SAFE-by-ancestry row is admitted only when its tip
  is merged into `origin/<default>`, and refused up front otherwise. Every `Deleted:` line and the
  closing `Restore:` line carry the restore command. The test deletes branches through the script,
  runs `gc --prune=now`, restores them from the capture alone, and opens both tip-move windows
  deterministically (a FIFO at the ledger path parks the script between pin and delete) to show
  that neither can remove a moved tip. Closes #3853, the first half of #3346 gap G1.

### Changed

- `clean`: §4.7 of `context/git-branch-cleanup.md` routes deletion through the script instead of
  a bare `git branch -d`/`-D`, documents the capture path convention and the ledger, and gains a
  §4.8 with the recovery steps; SKILL.md §4.2 states the precondition.

### Fixed

- `git-branch-delete.sh` treats a SAFE row as a force delete only when the captured `pr` matches
  the audit's exact merged-PR format (`#<n> MERGED` or `#<n> MERGED (tip drift)`). A substring
  containing MERGED is not enough: both `tier` and `pr` are untrusted capture text, and a bare
  substring skipped the ancestry check that is the last verification for SAFE-by-ancestry deletes.
- An unresolved capture `common_dir` (missing, empty, or the literal `unknown`) is a refusal, not
  a skipped check. That field is the only gate that the capture describes this repository, so
  delete fails closed the same way `git-branch-audit.sh` already does when it cannot resolve one.

## [0.10.34]

### Fixed

- The `clean` skill's session-scoped destructive guard now registers against `Bash|PowerShell`
  instead of `Bash` alone. The guard's own patterns have always included a PowerShell spelling
  (recursive `Remove-Item`), but a `Bash`-only matcher can never hand it a PowerShell tool call,
  so that pattern was unreachable and on a host whose primary shell is PowerShell the guard was
  absent rather than merely partial. A PowerShell tool call carries its command in the same
  `.tool_input.command` field.
- The guard accepts a PowerShell acknowledgement, `$env:CLEAN_GUARD_ACK=1; <command>`, on the
  PowerShell tool. The only documented ack was the Bash prefix `CLEAN_GUARD_ACK=1 <command>`,
  which PowerShell cannot execute, so once the guard reached the PowerShell tool a confirmed
  `Remove-Item -Recurse`, `git reset --hard`, or `git stash drop` had no acknowledgement path
  short of the kill switch. Each spelling counts only on its own tool and only as the leading
  statement with the literal value `1`: the token inside a comment or a quoted string, after the
  destructive command, in a later pipeline segment, or with any other value does not unblock.
  The tool dispatch is default-deny: the Bash prefix is accepted only when `tool_name` is exactly
  `Bash`, the `$env:` spelling only when it is exactly `PowerShell`, and any other or missing
  `tool_name` gets no acknowledgement path at all. Blocking is unchanged for every tool, so this
  closes no live bypass. It removes a grant nobody chose: written as "anything that is not
  PowerShell", the dispatch would hand the Bash prefix to a third shell tool added later, before
  anyone decided that tool should have an unblock. The block reason for such a tool now says
  there is no acknowledgement path instead of naming a spelling the tool cannot honor.
- The `clean` skill's documented PowerShell stash drop quotes the `stash@{n}` selector. Bare, pwsh
  reads `@{…}` as splatting syntax and git receives a mangled argument, reporting
  ``unknown switch `e'`` and dropping nothing, so the documented example did not do what it said.
  The acknowledgement itself always propagated correctly; only the selector needed quoting, and
  only on the PowerShell lane. Bash is unchanged.
- Both audit scripts stop truncating the pull-request lookup at 200 and stop swallowing its
  failures. `git-branch-audit.sh` and `git-stash-audit.sh` now share one `clean_pr_map` helper
  that raises the cap, detects truncation by comparing the returned count against the requested
  limit (`gh pr list` has no unlimited sentinel and rejects `--limit 0`), and reports status as
  `PRCount:`, `PRDataTruncated:`, or `PRDataUnavailable:`. The lookup is the only mechanism that
  detects a squash merge, so a short or missing map did not soften a verdict, it inverted one: a
  branch whose work had landed lost its evidence and reported as unmerged. A repository with no
  pull requests (`PRCount: 0`) is now distinguishable from one whose pull requests could not be
  read at all. Failure to create or write the map file is the same unavailable case: an ignored
  redirect used to leave no file while still emitting `PRCount`, so a broken `TMPDIR` looked like a
  complete map with no rows. Override the cap with `CLEAN_PR_LIST_LIMIT`.

### Changed

- The skill body no longer resolves a repository root unconditionally in step 0. A bare
  `git rev-parse --show-toplevel` there ended the run with git's error status when invoked
  outside a repository, on a path the skill documents as reachable from anywhere. The tiers that
  need a root resolve it themselves, guarded, and an empty result stops that tier instead of the
  session.
- The `allowed-tools` frontmatter comment no longer says the six mutating scripts stay behind the
  PreToolUse destructive guard. They do not: the guard matches destructive command shapes and
  matches none of those scripts, nor `git branch -D`, nor `git push --delete`. Withholding the
  grant, so the permission flow and the confirmation gate apply, is the actual mechanism. The
  guard's stated best-effort posture is preserved rather than extended; whether its coverage
  should grow is a separate human-gated decision
  ([#3852](https://github.com/melodic-software/claude-code-plugins/issues/3852)).

## [0.10.33]

### Changed

- The batch layer's path-normalization examples use a `<drive>` placeholder in
  `lib/batch-common.sh` and in the `clean-batch` context document, and the case-folding test in
  `git-tree-reset-batch.test.sh` probes `<drive>:/Repos/Acme/KeepMe`. `clean_path_key` only folds
  case and separators, so the skip-list assertion matches exactly the segments it matched before.

### Fixed

- One in-place correction inside an already-released entry: the `[0.6.0]` batch-normalization
  bullet writes the git-friendly form as `<drive>:/repos/...`. The entry still claims what it
  claimed; the drive letter was never the point.

## [0.10.32]

### Changed

- clean: `reference/invocation-forms.md` states the two-form rule without the issue references, the decide-lane verdict, or the Related list; the SKILL.md pointer to it drops "decide-lane verdict"; the description names five intent categories with five exact phrases instead of fourteen near-synonyms.
- clean: `context/git-tree-reset-batch.md` no longer narrates the incident behind the guards, says the selective tiers have their own batch form instead of calling it unbuilt, and names the consequence of `--include-dirty` (uncommitted work discarded unrecoverably) at both gate sites; `context/action-router.md` drops "now" from the `tree` preserve note; the two roadmap asides in `context/clean-batch.md` and `reference/cleanup-config.md` are removed.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1 (docs/specs/prompt-audit-skills-2026-09.md).

## [0.10.31]

### Fixed

- **`clean`:** the git pre-compute lines moved out of `## Pre-computed context` into a "Repository
  context. Gather first" body section of individual Bash calls, one command per call, each `head`
  bound kept inside its command and a failure read as an unknown value. The harness composes a
  skill's whole pre-compute block into one shell invocation, and a worktree-isolated session refuses
  a git-bearing compound command, which blocked these skills from loading inside a worktree. Same
  shape as the worktree skill's fix in #1619. Non-git pre-compute lines stay where they were.

## [0.10.30]

### Changed

- **The clean skill's token and tier loops are now named helpers.** In
  `resolve-clean-action.sh`, four sites that lower-cased a token and then resolved it become one
  `resolve_token`; in `scan.sh`, the two identical candidate loops become `emit_tier`. Nothing
  that decides which paths are selected, what is deleted, or when a removal becomes real was
  altered. The tier enumeration deliberately keeps its input as a redirection rather than a pipe,
  so `emit_path_line`'s byte accumulation still happens in the calling shell; a comment records
  why, because a pipe there would silently zero the reported total.
- **`git-tree-reset-batch.sh` reads its child's labels through one `child_label` helper and
  resolves the child's mode once** outside the per-repo loop instead of re-deriving it with a
  command substitution per repository. Three call sites previously spelled out the same
  `printf | sed | head` pipeline.
- **The two batch orchestrators' shared skip-list handling now lives in `lib/batch-common.sh`.**
  `clean-batch.sh` and `git-tree-reset-batch.sh` each carried their own copy of the skip-list match
  loop, the `SKIP_HITS` initialization and the unmatched-skip report loop; these become
  `batch_skip_match`, `batch_reset_skip_hits` and `batch_report_unmatched_skips`. Both properties
  the match loop relies on are preserved: the last matching entry is the one reported, and every
  matching entry is marked hit. Each caller's own rationale comment stays at its call site rather
  than moving into the helper.
  The `SKIP_HITS` initialization was moved rather than dropped, because it is not a dead store:
  replacing its zero-fill with a different value makes every `UnmatchedSkip` line disappear.
- **`git-tree-reset-batch.sh` deliberately keeps its own repo-resolution loop** instead of adopting
  `batch_resolve_repos`, and the header comment now records the input that shows why rather than
  only the conclusion. For a git repository whose directory name contains a literal backslash, the
  inline loop resolves it and would reset it, while the shared helper folds the name to a
  non-existent path and reports it invalid. Silently dropping a repository the caller named is the
  defect class this tier exists to close. The `--repos-from` and `--skip-from` contract text is
  likewise kept per entry point: it lives in each `usage()` heredoc, so it is program output rather
  than comment, and the two are not identical.
- **Two redundant guards collapsed in `git-branch-audit.sh`**, where
  `[[ -n "${PR_STATE[$b]:-}" && "${PR_STATE[$b]}" == "MERGED" ]]` tests emptiness before an
  equality that already excludes it. Tier assignment for MERGED and CLOSED branches is unchanged.
- **Four suite helpers named.** `mk_git_shim` replaces eight hand-rolled
  mkdir/heredoc/chmod triples across the two tree-reset suites, `make_ignoring_repo` replaces
  three copies of the pushed-repo-with-gitignore fixture in `remove-path.test.sh`,
  `expect_single_a` replaces three copies of the same read assertion in `batch-common.test.sh`,
  and `run_scan` replaces three copies of the exported-git-env invocation in `scan.test.sh`.
- **Smaller shape cleanups**: `clean-batch.sh`'s `summary_line` reads a here-string instead of
  spawning `printf` into `sed`, matching the `summary_field` beside it; `git-tree-reset.sh` drops
  a `:-0` default on a variable initialized above it and normalizes one here-string's spacing;
  and `cleanup-paths.test.sh` drops an awk clause that re-excluded the heading its own first rule
  had already consumed with `next`.

## [0.10.29]

### Fixed

- **`clean/scripts/scan.sh`: the documented output contract listed a category the
  script cannot emit.** The header advertised
  `Category: <Caches|Build artifacts|Git>`, but `emit_path_line` has exactly two
  call sites, both passing string literals, and no variable, format string or
  heredoc anywhere in the repository produces a third value. Walking every commit
  that has ever touched the file shows `Category: Git` was never emittable in any
  version. The git tier emits `Git worktrees:`, `Git stale refs dry-run:` and a
  bare `Tier: git`, none of them preceded by a `Category:` line. The only consumer
  asserts on the substring `Category:` and never on a value, so removing `|Git`
  corrects the documented contract rather than narrowing it.

### Changed

- **`clean/scripts/lib/clean-common.sh`: a doc block sat above the wrong
  function.** The comment describing `clean_manifest_target_valid` had drifted to
  sit above the two one-line predicates that precede it; it now runs contiguously
  into the signature it describes. Proven a pure move: identical byte size and
  identical sorted-line checksum before and after, so no line was added, removed
  or rewritten.

  Both changes are comment-only in effect, established mechanically rather than by
  reading: two independent quote- and heredoc-aware shell parsers (`shfmt -mn` and
  `bash --pretty-print`) produce byte-identical output for both files before and
  after, and the comparison was shown to be sensitive by 16 seeded mutations, 12
  of which it detects and 4 of which it correctly reports as equivalent.

## [0.10.28]

### Changed

- **The batch-common suite drops a dead array reset.** Its low-fd case runs the
  read inside a subshell that declares its own array and asserts on that
  subshell's stdout, so the outer reset was never read; it mimicked the sibling
  cases that do assert on the outer array, which made it look required. A
  comment now records why this case is the exception. Every other caller keeps
  its reset, which is required because the read function appends rather than
  assigns. Tested adversarially: with a stale array injected so the edited file
  reaches the case populated, output is identical either way, and five mutants
  of the library under test, including a restoration of the file-descriptor
  defect this case guards, fail identically before and after.

### Known issues

- **No test covers the tier-token distinction in `clean-batch.sh`.**
  `manifest_child_token` and `tier_repo_token` look like an obvious two-function
  dedup, and merging them lets a plan built for the build tier be authorized
  under `--tier git`, applying and removing build output that tier never gated.
  The in-file comment saying they must stay distinct is correct, but the suite
  has no case feeding a build record to `--tier git`, which is the only input
  where the two functions differ.

## [0.10.27]

### Changed

- **Options reference cites the plugin-reconfiguration convention.** The generated
  How-to-set-these block no longer restates the 2.1.240 verified-version record.

## [0.10.26]

### Changed

- **setup:** cite the plugin-reconfiguration convention for the native
  `/plugin configure` / headless `--config` path instead of restating the
  verified-version record inline.

## [0.10.25]

### Changed

- `setup` is check-only: the no-op `apply` action is dropped per PLUGIN-PHILOSOPHY's Check-only carve-out, and its reconfiguration guidance is now printed by `check` (#3583, customization-consistency Phase 1b).

## [0.10.24]

### Fixed

- **`clean`: `git-tree-reset.sh` and `git-tree-reset-batch.sh` no longer expand
  empty arrays under `set -u`.** `CHILD_PASS` stays empty on a default dry-run,
  `REPO_KEYS` is empty on the first `key_seen` call, and `PRESERVE_ARGS` is
  passed through to `git clean`. Bare `"${arr[@]}"` is an unbound-variable abort
  on bash 4.0-4.3. Those sites now use the house `${arr[@]+"${arr[@]}"}` idiom
  ([#3425](https://github.com/melodic-software/claude-code-plugins/issues/3425)).

## [0.10.23]

### Fixed

- **`clean`: `batch_read_lines_into` now has a `ulimit -n 10` regression case.** The helper
  opens named sources on fixed fd 3 so a low nofile ceiling still works. The prior
  `{fd}` allocator started at 10 and failed that limit; the case was missing from the
  test matrix on #3641.

## [0.10.20]

### Fixed

- **`clean`: `batch_read_lines_into` no longer treats a trailing blank line as
  "file not found".** The helper's exit status is now a source-open verdict: 0
  once the selected source was opened and consumed to ordinary EOF (empty
  input, blank lines, a trailing blank line, and a final non-newline-terminated
  line are all success), and 1 only when a named source is missing, not a
  regular file, or cannot be opened. An explicit `return 0` after EOF stops the
  last `[[ -n "$line" ]]` from becoming the function result. Both
  `clean-batch.sh` and `git-tree-reset-batch.sh` trust that contract, so a
  `--repos-from` / `--skip-from` file ending `a\n\n` is accepted and a missing
  file still errors as file-not-found. Named sources open on fixed fd 3 so a
  `ulimit -n 10` runner can still read the list
  ([#3482](https://github.com/melodic-software/claude-code-plugins/issues/3482)).

## [0.10.19]

### Changed

- **`clean`: `git-prune.sh` drops a stale `shellcheck disable=SC2086` directive.** The suppressed
  warning cannot fire on the line it annotated: the `eval "$op"` expansion is quoted, so SC2086
  reports nothing there under the pinned ShellCheck 0.11.0 with the repo rcfile. Verified by
  running ShellCheck on the file with and without the directive: identical output and exit code
  both ways, and no repo tooling inventories or pins disable comments. Comment-only change; the
  script's behavior is untouched and its suite passes unchanged.

## [0.10.18]

### Changed

- **`scan.sh` stale-refs line no longer repeats its own label.** A two-branch `if` printed the
  literal `Git stale refs dry-run:` in both arms; it is now one `echo` with `${STALE_REFS:-none}`,
  matching the sentinel form the preceding worktree line already uses. The label can no longer drift
  between branches. Output bytes and exit status are unchanged, and the documented contract line in
  the file header still holds.

## [0.10.17]

### Changed

- **Dynamic-context probe fallback made reachable.** The working-tree-status injection piped its
  probe into `head` before `||`, so the fallback could never run and a failed probe rendered an
  empty string under a label that reads as a clean tree. The fallback now sits in a brace group with
  the probe and the cap applies outside it. Whole-repo extract-ssot sweep.

- **`setup`: normalized the probe-don't-recite directive and repaired residual grammar defects.**
  The directive had fractured under the same per-plugin de-slop campaign;
  `docs/PLUGIN-PHILOSOPHY.md` now owns the rule under a `runtime-grounded` clause, and the eighteen
  sites that campaign fractured carry one wording. Twenty setup skills assert the rule; the other
  two, `context-usage` and `rate-limits`, state it about their own scripts in their own words
  and are left for a separate pass, so the fleet is not yet down to a single form. Whole-repo
  extract-ssot sweep.

## [0.10.16]

### Changed

- **Authoring-doctrine pass over `README.md`.** Fixed counts and inventories that had drifted from the tree; sentences that parsed two ways. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.10.15]

### Changed

- **Comment-residue cleanup (`/code-tidying:audit-comment-residue`).** History narration, plan/session references, and stale back-references in code comments rewritten as present-tense rationale or removed. Comment-only, no behavior change.

## [0.10.14]

### Changed

- **The destructive-guard kill-switch note is one grammatical unit again.** A `; user-scoped.`
  fragment sat inside the parenthetical, followed by a full sentence still inside it. Docs-hygiene
  sweep, L8-write-for-humans.

## [0.10.13]

### Removed

- **`skills/clean/reference/ecosystems.md` (docs-hygiene repo sweep, L1-derivability).** The v0.10.4
  conversion left a file whose entire body was four links, and whose only inbound citation was a
  back-reference from the file it pointed at. `SKILL.md` never cited it, so no session entered the
  loop. A fresh-context spot-test rebuilt the whole cleanup surface, tier membership, protected-path
  classes, and sweep semantics, from `reference/cleanup-config.md` and the `scripts/` tree alone,
  which is what the indirection layer was standing in front of. `cleanup-config.md`'s opening
  paragraph now names the action scripts directly instead of routing through the deleted file.

## [0.10.12]

### Changed

- **Behavior-preserving simplification pass (repo-wide batch-simplify).** clean:
  `git-tree-reset.test.sh` folds five hash-proven-identical repo fixtures into a
  `mk_feat_repo` helper (R3's differently-shaped fixture stays inline); `remove-path.sh`
  drops a stale PR-narration comment; `scan.sh` loses a dead file-wide SC2154 disable and a
  malformed dual `source=` directive (CI's pinned shellcheck invocation reproduced and
  green). A proposed removal of `format_size`'s `|| printf '?'` fallback was refuted by the
  run's verifier (reachable when awk itself is broken) and reverted. Suites green
  (60 + 7 + 60); destructive scripts and shared libs deliberately untouched.

## [0.10.11]

### Changed

- **Instruction-surface de-slop (#2891, repo-hygiene cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. The generated options block is ignore-fenced because
  `scripts/sync-plugin-options-docs.py` still emits em dashes from its shared template.

## [0.10.10]

### Changed

- **setup:** normalized restated setup-contract prose (preamble, probe-ladder
  opening, never-writes boundary, and/or headless-reconfigure recipe as present) to the
  canonical fleet wording, keeping the operable text inline with a provenance-only citation
  (whole-repo extract-ssot batch, #2698).

## [0.10.9]

### Fixed

- **Docs:** the generated options block's headless route no longer implies `--config` applies
  only at install time, and now carries the CLI version its claim was verified against
  ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)). The block also
  now separates the write from its effect: the value is stored immediately, but hooks are handed
  their `CLAUDE_PLUGIN_OPTION_*` at session start, so a check run in the same session still
  reports the old value and that is not a failed write. Two upstream links that pointed at empty
  backward-compatibility anchors on the settings page were repointed at the headings that hold
  the content.

### Added

- **`/repo-hygiene:setup`.** The plugin declared `userConfig` but shipped no setup skill. Adds
  the fleet's uniform check/apply contract: `check` verifies what the native configuration
  prompt cannot, `apply` routes a reconfiguration and then reads the effective value back before
  reporting it ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)).

## [0.10.8]

### Fixed

- **Fixture isolation now clears `GIT_CONFIG` (#2889).** The shared clean
  test helper already unset the discovery variables at source time; it now
  also unsets `GIT_CONFIG`. Test-only; no skill behavior change.

## [0.10.7]

### Changed

- **`batch-common.test.sh`'s Windows drive-path fixture now carries a `portability-ok:` marker**, so
  the whole-repo `check-shell-portability.sh --all` audit runs clean instead of reporting a hit it
  will always report. The backslashes in `'D:\work\acme\keepme'` are the input the case normalizes,
  not a GNU `\w` class. No behavior change; the assertion is untouched.

## [0.10.6]

### Changed

- **Explicit `disable-model-invocation` on `clean` (#2968).** The skill now states the
  invocation mode the harness already applied for an absent key (`false`), so the choice is
  auditable and gated by `skill-quality:check` check 24. No behavior change. Rubric:
  `docs/conventions/invocation-mode/README.md`.

## [0.10.5]

### Changed

- Behavior-preserving simplifications from the repository-wide batch-simplify pass:
  duplicated helpers folded, dead code and redundant constructs removed, no functional
  change. Every group was verified by a fresh-context verifier agent against the
  plugin's own test suite.

## [0.10.4]

### Changed

- **`skills/clean/reference/ecosystems.md` is now a pointer, not teaching tables.** A repo-wide
  derivability audit (#2695) spot-tested it: a fresh-context agent reproduced the full tier
  membership, protected classes, and the "no `dotnet clean`" rationale from `cleanup-config.md`
  and the `clean-*.sh` script comments alone. The tables were a drift surface (the header already
  called them illustrative). The file now points at `cleanup-config.md` and the action scripts;
  `cleanup-config.md`'s cross-reference was updated to match.

## [0.10.3]

### Changed

- **Docs:** actionable `/plugin configure` guidance now uses the marketplace-qualified form
  (`<plugin>@<marketplace>`; generated option blocks use `@<marketplace>`) per
  `docs/extensibility-contract-smoke-tests.md`
  Test E (#1360). Targetless references to the flow stay unqualified.

## [Unreleased]

### Documentation

- **Record the accepted two-form invocation split for `/repo-hygiene:clean` (#2237).** decide-lane
  verdict: **DEFER** converting bundled `context/*.md` files from
  `bash ${CLAUDE_PLUGIN_ROOT}/skills/clean/scripts/…` to `${CLAUDE_SKILL_DIR}/scripts/…`.
  `${CLAUDE_SKILL_DIR}` substitutes in SKILL.md content and `allowed-tools` only (skills docs,
  changelog v2.1.69); context files are Read raw and whether substitution reaches them is
  unverified. A wrong conversion expands to `/scripts/…` and fails silently. New spoke
  `skills/clean/reference/invocation-forms.md`; `allowed-tools-pairing.test.sh` now guards that
  `context/*.md` never adopt the direct `${CLAUDE_SKILL_DIR}/scripts/…` form.

## [0.10.2]

### Fixed

- **`git-tree-reset.sh` mixed locked+non-locked `git clean` errors now fail closed (#602).**
  A non-zero exit whose stderr mixes tolerated locked-file warnings with unrelated errors
  exits 7 with `AppliedClean: failed` and preserves the locked-path count. Silent non-zero
  exits with empty stderr are classified as failures too.

## [0.10.1]

### Fixed

- **The confirmation gate fell back to an inline question only when `AskUserQuestion` was
  *absent*.** Permission mode `dontAsk` "auto-denies tools unless pre-approved … `AskUserQuestion` …
  denied even if you've allowed them"
  ([permissions](https://code.claude.com/docs/en/permissions)), which leaves the tool visible in the
  pool while every call fails; only a bare-name deny rule removes it from context entirely. Keying
  the fallback on absence let a `dontAsk` session pick a tool it cannot use and leave the destructive
  confirmation gate unsatisfied rather than asking inline. The fallback now triggers on absent,
  denied, **or otherwise unusable**, including a denial discovered only by calling it. This mirrors
  the sibling fix in `disk-hygiene` (#2016).

## [0.10.0]

### Fixed

- **`/repo-hygiene:clean`'s script grant was inert, and broader than anything it should have
  granted.** The single rule `Bash(bash ${CLAUDE_PLUGIN_ROOT}/skills/clean/scripts/*)` never matched:
  `${CLAUDE_PLUGIN_ROOT}` is not substituted in `allowed-tools` (only `${CLAUDE_SKILL_DIR}` and
  `${CLAUDE_PROJECT_DIR}` are), so it stayed a literal string. Had it matched, it would have
  pre-approved every script in the directory behind a single wildcarded-interpreter rule, the shape
  auto mode drops outright. That covers `git-tree-reset.sh` and `remove-path.sh`.

  Dropping `bash` from the rule, the repair that suggests itself, would have produced a **dead**
  grant rather than a working one: `bash` is not among the wrappers Claude Code strips before
  matching (`timeout`, `time`, `nice`, `nohup`, `stdbuf`, `command`, `builtin`, `noglob`), so a rule
  without it stops matching a body that still says `bash <path>`. The change is **paired**. The
  skill body now invokes its scripts directly through `${CLAUDE_SKILL_DIR}/scripts/…`, and the rules
  name those same strings. All five granted scripts are invoked from `SKILL.md`, so the pairing is
  complete for everything the grant covers.

  **Scoped to `SKILL.md` on purpose.** The bundled `context/*.md` files still invoke through
  `bash ${CLAUDE_PLUGIN_ROOT}/…` and are deliberately left alone: the skills documentation scopes
  `${CLAUDE_SKILL_DIR}` substitution to "the skill's markdown content", and whether that reaches a
  bundled context file loaded later is not resolved either way by the docs. Converting them on that
  assumption could silently defeat the very pairing this change makes. An unsubstituted body emits a
  literal that cannot match the substituted rule. It fails safe (a prompt, not a wrong action), but
  silently, which is the defect class this change exists to remove. Tracked separately, gated on
  settling the substitution scope.

### Changed

- **The grant is now five narrow rules covering the read-only scripts only**:
  `resolve-clean-action.sh`, `scan.sh`, `preflight.sh`, `git-branch-audit.sh`, `git-stash-audit.sh`.
  The mutating scripts (`clean-caches`, `clean-build`, `git-prune`, `git-tree-reset`,
  `git-tree-reset-batch`, `remove-path`, `clean-batch`) are deliberately **not** pre-approved: they
  keep routing through the PreToolUse destructive guard and the permission flow, which is where the
  dry-run-then-confirm contract is actually enforced. Since the old rule matched nothing, nothing
  regresses; what changes is that the read-only inventory step stops prompting while the destructive
  tiers keep their gate.

  The PreToolUse guard's own `command` still resolves `${CLAUDE_PLUGIN_ROOT}` and is unchanged.
  Hook commands are a different substitution context, where that variable is documented to work.

### Added

- **`scripts/allowed-tools-pairing.test.sh`**, asserting the contract the fix establishes: no
  interpreter-led grant and no `${CLAUDE_PLUGIN_ROOT}` in `allowed-tools`, every `${CLAUDE_SKILL_DIR}`
  invocation in the skill's markdown unquoted and free of a `bash` wrapper, and every granted script
  present, executable, and actually invoked by a body.

  It also pins the granted **set** against an allowlist of the five read-only scripts. The pairing
  checks alone could not catch a re-widening: every mutating script here is bundled, executable, and
  named in the skill's markdown, so a rule added for one of them would "pair" correctly and pass
  green. Verified by injecting a `clean-caches.sh` grant. The pairing checks passed and only the
  allowlist failed.

## [0.9.1]

### Changed

- **`/repo-hygiene:clean`'s trigger phrases are now single-quoted.** The `Use when:` list was a bare
  comma-separated run of words (`clean, disk space, remove caches, ...`), which the skill-quality
  gate's trigger-drop protection cannot track, and several entries were bare nouns rather than
  phrasings. All fourteen are now quoted, with the noun-shaped ones rewritten as things a user says:
  `'free up disk space'`, `'clear build artifacts'`, `'clean up my stashes'`.

## [0.9.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command that
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.8.1]

### Changed

- **`clean`'s Workflow no longer opens with two different steps both numbered 0.** "Resolve action"
  and "Resolve repo root" are now the single step "Resolve action and repo root", with the repo-root
  assignment as a sub-bullet, so the order-sensitive procedure reads as one unambiguous sequence.
  Folding rather than renumbering keeps every existing § cross-reference (§1.5 through §8, cited from
  the context spokes, the reference docs, and the scripts) valid.
- **The batch spokes' "Why this exists" sections state the standing constraint instead of narrating
  the session that prompted them.** `clean-batch.md` and `git-tree-reset-batch.md` keep every durable
  rationale: the auto-mode classifier blocking a hand-rolled bulk `rm` even after confirmation,
  separator-agnostic skip-matching, and the dirty-by-default guard. The chronology is dropped.

## [0.8.0]

### Changed

- **`clean`'s confirmation gates now state an invariant plus a conditional surface, instead of
  naming `AskUserQuestion` as the only way to confirm (#1724).** Every gate, and the `context/`
  spokes that restate them, pointed at that one tool: §1.5 pre-flight, §4.2 branch deletion, §4.3
  stash drop, §6 `tree`, §6.5 `tree-batch`, §7 orphaned-path removal, §8 selective batch. The tool is
  not always in the pool: permission mode `dontAsk` denies it unconditionally, a bare-name
  `permissions.deny` rule removes it from Claude's context entirely, and a `disallowed-tools` entry
  removes it from the pool while the skill is active. In
  those sessions the gate named something absent, so it was unsatisfiable rather than strict, and the
  model had to improvise a confirmation the text did not describe, with no floor underneath it,
  because `destructive-guard.sh` is bypassed by the model-settable `CLEAN_GUARD_ACK=1` prefix and §6's
  destructive work happens inside `git-tree-reset.sh --apply`, which the guard's pattern list does not
  match. A new **Confirmation gate** section now owns both halves once: the bar (the user's own
  affirmative answer, in this interactive session, naming exactly the set the dry-run showed; no prior
  general request, alias, flag, "clean everything", approval of a different set, or silence; never
  self-supplied or inferred; autonomous sessions abort) and the surface (`AskUserQuestion` preferred
  because its answer cannot be fabricated, an inline numbered question when it is absent). Every gate
  site now points at that section rather than restating it. **The bar is unchanged and no gate was
  removed.** Only the surface became conditional. This is #1724 on its own merits and settles
  nothing in #1722: the operator-level question of whether `AskUserQuestion` may be called at all is
  still open, and a rewrite on one side is not that decision.

## [0.7.2]

### Fixed

- **`clean-build.sh --apply` no longer accepts `caches`-tier manifest entries
  without `--include-caches` (wrong-tier bypass).** Both apply paths (resume
  from a caller-supplied `--manifest`, and the normal build-then-apply flow)
  passed a fixed `"build caches"` allow-list to `clean_apply_manifest`
  regardless of `--include-caches`, so a plain build-tier apply still accepted
  and removed `caches` lines (`.pytest_cache/`, `.ruff_cache/`, …) from a
  stale or caller-supplied manifest, defeating the tier-isolation guard on
  the documented `--manifest` surface. The allowed classes are now derived
  from the apply invocation's own `--include-caches` flag (`build` only when
  unset, `build caches` when set), so a build-only apply rejects a `caches`
  line as `Rejected (wrong tier)` and leaves the cache target in place.
  **Caller-visible:** the manifest-flow's tier now tracks the *apply* call, not
  the dry-run that built the manifest. The documented `clean-build.sh
  --include-caches` build-tier flow (`SKILL.md` §3) must repeat
  `--include-caches` on the `--apply --manifest <path>` step too, or the
  folded-in `caches` entries are rejected instead of removed.
- **`clean-batch.sh --apply` now validates the batch plan against the requested
  `--tier` before touching disk.** The apply-time `--tier` was informational only,
  with dispatch keyed purely on each plan line's `REPO`/`GITDIR` kind, so a stale or
  swapped plan executed its full gated content while the banner named a narrower
  tier (e.g. a `--tier build` dry-run plan applied with `--tier caches` removed both
  `bin/` and `.pytest_cache/` while printing `Tier: caches`). Apply now pre-scans the
  plan and refuses it atomically (usage error, nothing removed, no apply banner) when
  a record the requested tier does not authorize is present: a `build`-class REPO
  record under `--tier caches`, a `caches` record under `build`, or a `GITDIR` record
  under a non-git tier. The removal set is unchanged (every path was still gated at
  plan creation); the fix closes the scope-misrepresentation between the `--tier` flag
  and what apply actually removes. The check is bidirectional: because `--tier all`
  authorizes both record kinds, a narrower plan would pass every per-record test and
  then run only half the tier (a `build` plan skipping every prune, a `git` plan
  skipping every build removal), so a non-empty plan applied with `--tier all` must
  carry both a `REPO` and a `GITDIR` record. An empty plan stays a no-op. Presence
  is satisfied only by a structurally well-formed record: a truncated `GITDIR` line
  naming no representative worktree (or a `REPO` line naming no manifest) names no
  target, so counting it would let a narrower plan clear the `all` requirement and
  then print `Tier: all` with `gitdirs=1` while performing no Git cleanup at all.
  Such a record now also fails closed per-record at apply, reported as `malformed
  plan record`, counted in `failed=` and never in `gitdirs=`, instead of being
  reported as a store that vanished after the dry-run. **Caller-visible:** a plan
  carrying a malformed record of the kind the `all` tier still needs is now refused
  atomically (exit 2, nothing removed) where it previously applied its other half
  and exited 1. (#1081)

## [0.7.1]

### Documentation

- `skills/clean/scripts/lib/test-helpers.sh` now points at
  `docs/conventions/shell-test-helpers/README.md`, the repo's owner doc recording that per-plugin
  shell assert-helper duplication and per-script exit-code taxonomies are deliberate, not drift. No
  behavior change.

## [0.7.0]

### Added

- **`stash` action: stash audit and triage across every tier that previously
  ignored stashes.** `git-stash-audit.sh` reports each stash's age, source
  branch, diffstat, and a PR/merge signal, with a per-stash keep/drop advisory.
  It **never drops a stash**; the agent confirms keep-or-drop per entry. A
  `possibly superseded` / `likely superseded` advisory (source branch merged into
  `origin/<default>` or via a merged PR) is a hint to raise first, never an
  autonomous drop. Deduped across linked worktrees by the `--git-common-dir`
  `StashStore:` key (worktrees share one stash ref). Each stash also carries its
  stable commit id (`Commit:`), the safe handle when dropping several, since the
  `stash@{n}` selector renumbers after every drop. A confirmed `git stash
  drop`/`clear` is now covered by the session destructive guard (blocked until the
  `CLEAN_GUARD_ACK=1` acknowledgement). Runs standalone (`stash`) and as part of
  the `git` tier. (#996)
- **Branch audit now surfaces unpushed commits per branch, including no-upstream
  branches.** A new `Unpushed:` line reports `N ahead of <upstream>` or, for a
  never-pushed branch, `no upstream, M commits not on origin/<default>`. The
  latter is invisible to `@{upstream}`-based ahead reporting, so unmerged local
  work no longer goes unseen. Such branches form their own REVIEW class ranked
  above generic stale/orphaned, so the unpushed-commit count is the headline. A
  branch whose upstream is `gone` but that still carries commits not on
  `origin/<default>` is held in REVIEW too, rather than offered as a LIKELY-SAFE
  deletion candidate that would lose those commits. (#998)
- **The resolver echoes trailing free text as a `Note:` line.** When a leading
  action token is followed by a question or a live-session constraint (e.g.
  `all mind the 6 live sessions`), the remainder is emitted as advisory context
  the agent must address, instead of being silently dropped during action
  resolution. (#1000)

### Changed

- **Branches checked out in a linked worktree are their own `WORKTREE` bucket, no
  longer folded into `PROTECTED`.** Such a branch is a real cleanup candidate but
  `git branch -d` on it fails or, forced, breaks the worktree, so it is
  subtracted from the deletion set and routed to the worktree-management tool
  ("clean up the worktree first") rather than mislabeled untouchable. The
  protected-name checks now rank above the worktree check so a `release/*` or
  default branch checked out in a worktree stays PROTECTED. `Summary:` gains a
  `worktree=` count. (#997)
- **`scan.sh` enumerates through the shared single pruned-walk engine.** The
  read-only inventory dropped its per-pattern unpruned `find` walks (which still
  descended `.git/`, `node_modules/`, `.venv/` despite `! -path` filters) for
  `clean_caches_candidates` / `clean_build_candidates`, so the scan and the
  mutating caches/build tiers now share one enumeration way and one prune set.
  (#1011)

## [0.6.0]

### Added

- **Fleet (batch) mode for the selective `caches` / `build` / `git` / `all`
  tiers.** A new `clean-batch.sh --tier <caches|build|git|all>` orchestrator runs
  the single-repo tiers across a set of repositories behind ONE confirmation gate,
  the way `tree-batch` already does for the destructive `tree` tier. It runs no
  removal itself. Each per-repo action delegates to the unchanged single-repo
  child (`clean-caches.sh`, `clean-build.sh`, `git-prune.sh`), so every child gate
  (protection classes, submodule/reparse guards, the dry-run manifest + re-stat
  staleness guard) is reused verbatim. New action spellings `caches-batch` /
  `build-batch` / `git-batch` / `all-batch` (plus `*-fleet` aliases) resolve to it.
  (#994)
- **The batch plan is the gated set.** `--dry-run` writes a plan enumerating
  exactly the repos and shared object stores to act on (plus a per-repo child
  manifest for `caches`/`build`), prints `BatchPlan: <path>` and an aggregate
  `Summary: repos=N planned=P bytes=K`. `--apply --batch-plan <plan>` acts on that
  plan ONLY and is a usage error without it, so a live fleet that races the sweep
  is tolerated exactly: a repo that vanished after the dry-run applies idempotently
  (its manifest paths are already gone), a repo that appeared is not in the plan and
  is never touched. (#994)
- **Central path normalization + shared-object-store dedup in the batch layer**
  (`lib/batch-common.sh`). `ghq list -p` backslash paths are normalized once to the
  git-friendly `<drive>:/repos/...` forward-slash form (backslashes break `xargs` and
  `[[ -d ]]`; `git check-ignore` rejects MSYS `/d/…` forms). The `git` tier groups
  repos by unique `git rev-parse --git-common-dir` and prunes each shared object
  store once, not once per linked worktree. (#994)

## [0.5.0]

### Fixed

- **Selective `caches`/`build` tiers now run a single pruned walk per tier instead
  of ~10 unpruned full-tree `find` walks.** The old `! -path` exclusions filtered
  output but did not `-prune`, so every per-pattern walk still descended `.git/`,
  `node_modules/`, and `.venv/`. Enumeration now prunes those three trees once and
  `-print`s all directory-name and file-glob matches in one walk, then applies
  per-path protection on the result list. Measured on a large .NET + node repo
  (Windows/NTFS): one pruned walk incl. `du` sizing ~17s vs a 10-walk unpruned
  dry-run that exceeded 10 min (killed). (#993)

### Added

- **Dry-run writes a manifest and states reclaimable space; `--apply` consumes it
  instead of re-walking.** The dry-run emits a session-scoped manifest
  (`<class>\t<bytes>\t<relpath>` per eligible target), prints its path
  (`Manifest: <path>`), and a `Summary: planned=N bytes=K` total so the
  confirmation gate can state reclaimable bytes. `--apply --manifest <path>`
  removes the manifest's entries with a re-stat + re-classify staleness guard (no
  second walk); a killed apply resumes by re-running the same command
  (already-gone entries are idempotent no-ops). `--apply` without a manifest
  builds one then applies it, preserving the standalone CLI contract. With
  `--include-caches` the caches tier folds into the same manifest, so each tier is
  one walk with no subprocess. (#995)
- **Apply ends with a machine-parseable summary and fails closed.** Each `--apply`
  run prints `Summary: removed=N failed=M bytes=K` (bytes actually reclaimed) and
  exits non-zero when any removal fails, so a fleet sweep no longer requires
  grepping every per-repo log to confirm success. (#1002)

### Removed

- **The `dotnet clean` build-system driver.** `clean-build.sh` no longer runs
  `dotnet clean <solution>` before removing `bin/`/`obj/`. The universal artifact
  removal already deletes everything the driver would, so running it first was
  pure overhead. It ran a full MSBuild evaluation (minutes on a large solution) that
  also re-created `obj/` evaluation artifacts. One walk + `rm` is strictly faster
  and equally complete. Removes the `Planned: dotnet clean …` (dry-run) and
  `DRIVER_FAILED:` (apply) output markers. (#999)

## [0.4.6]

### Fixed

- **Destructive-guard hook now launches on Windows. It was silently fail-open.** The
  exec-form hook (`command: "bash"` + `args`) resolves `bash` via PATH, which on
  Windows finds the WSL relay (`System32\bash.exe`) and fails to launch; Claude Code
  treats a failed hook launch as non-blocking, so the guard enforced nothing (48
  errors in one field session). The hook now uses shell form with `shell: bash`,
  which Claude Code runs via Git Bash on Windows, so the guard launches wherever the
  skill itself can run.
- **Missing jq now degrades fail-closed instead of fail-open.** Without jq the guard
  previously announced itself inactive and allowed everything. It now matches the
  destructive patterns against the raw hook payload and blocks outright (the
  `CLEAN_GUARD_ACK` acknowledgement is unverifiable without jq); benign commands
  still pass. Install jq to restore the confirmation-gated flow.

## [0.4.5]

### Changed

- Skills with `!` dynamic-context injections now declare `shell: bash` explicitly, per
  the pinned precompute convention. Bash-only pipelines must not fall through to a
  PowerShell host.

## [0.4.4]

### Changed

- Documentation-only: the License section now states the plugin's own MIT
  license inline and no longer points at a `LICENSE` file at the repository
  root, which an installed consumer running from the isolated plugin cache
  cannot reach. No behavior change.

## [0.4.3]

### Fixed

- **`tree-batch`: `--repo` now consumes every consecutive path, so the documented
  shell-glob form works.** `--repo ~/repos/*` reaches the script as one `--repo`
  flag followed by N positional paths (the shell expands the glob before exec), but
  the arg-parsing arm consumed only the first: the second expanded path hit the
  unknown-argument default and the batch exited 2. The documented glob usage
  therefore always failed whenever the glob matched more than one directory. The
  `--repo` arm now greedily ingests every consecutive non-flag path, halting at the
  next `-`-prefixed flag or end of args, so the advertised `--repo ~/repos/*` form
  is ingested whole. Repeated `--repo` and `--repos-from -` are unchanged. A bare
  `--repo` with no following path (end of args or immediately followed by a flag)
  now fails loud with a usage error instead of silently absorbing the next flag as a
  directory. (#650)

## [0.4.2]

### Fixed

- **`git-tree-reset` context doc: surfaces the `reset --hard` non-atomicity
  caveat on the exit-5 gate.** The exit-5 bullet in
  `skills/clean/context/git-tree-reset.md` accurately described the gating
  contract (a failed `reset --hard` skips `clean` and the restore guard, so the
  tree is never left cleaned-but-not-reset) but omitted that `reset --hard` is
  not atomic and may have partially modified tracked files before it failed,
  a caveat the runtime exit-5 stderr message already surfaces. The bullet now
  carries that parenthetical, so the doc is consistent with the script's stderr
  output. (#485)

## [0.4.1]

### Fixed

- **`git-tree-reset`: exit-7 clean-failure path now emits the restore-guard
  warning identically to the success path.** When `git clean -fdx` fails for a
  non-locked-file cause (exit 7) after the restore guard recovered one or more
  tracked files deleted via reparse-point traversal (`RestoredTracked: N`, N>0),
  the path now prints the same `WARNING: restored N tracked file(s)` message the
  success path already emits under that condition. Previously the warning was
  emitted only on the success path, so an operator hitting the failure path saw
  the machine-readable `RestoredTracked: N` line but not the human-visible signal
  that data-loss recovery fired. Both paths now have parity for this specific
  signal. (#605)

## [0.4.0]

### Added

- **`tree-batch`: multi-repo working-tree reset with a skip-list and a dirty guard.**
  A new `clean` action that runs the `tree` tier across a set of repositories
  (`ghq list` output via `--repos-from -`, a shell glob, or explicit `--repo`
  flags) behind a single dry-run -> confirm -> apply gate, then reports a per-repo
  outcome summary (`would-reset` / `done` / `skipped` / `blocked` / `failed`). It
  is a thin orchestrator: every per-repo reset delegates to the unchanged
  `git-tree-reset.sh`, so all single-repo safety gates are reused verbatim and the
  single-repo behavior is untouched.

  Closes the gap that caused an unrecoverable data loss when an operator
  hand-rolled a `ghq list` reset loop. Two defects are fixed as first-class
  behavior: (1) **separator-agnostic skip-matching**, in which a skip entry and the
  enumerated repo path are each normalized to a canonical separator-agnostic key
  (`clean_path_key`) before comparison, so a Windows `\`-path skip entry reliably
  matches a repo whose path git enumerated with `/` (the exact match that silently
  failed and reset a repo that should have been skipped); a skip entry matching no
  repo is surfaced as `UnmatchedSkip:`, never silently ignored. (2) **Dirty-by-
  default guard**, in which a repo with uncommitted/untracked changes or unpushed commits
  is skipped with a reported reason; `--include-dirty` opts in and is gated with
  its own explicit confirmation, like `--include-secrets`.

## [0.3.3]

### Fixed

- **`git-tree-reset.sh`: `AppliedClean` no longer claims success when `git clean` failed.**
  On the `--apply` path the script captured `git clean -fdx` stderr but never checked its
  exit status, then printed `AppliedClean: git clean -fdx …` unconditionally, so a clean
  that errored still reported success, misleading any operator or automation keying off that
  line to conclude the tree reached a known-good state. The clean exit code is now inspected:
  a non-zero exit whose cause is NOT locked/in-use files (the expected non-fatal case, already
  reported via `Unremovable:`) is a genuine failure that prints an explicit `FAILED:` line and
  `AppliedClean: failed` instead of a success line, and exits 7. The `AppliedReset:` success
  line is now emitted as soon as the reset genuinely succeeds, before `clean`, so a
  subsequent clean failure still surfaces the truthful reset outcome. The reparse-point restore
  guard runs on the failure path too, so tracked files a partially-run clean may have deleted
  are still recovered.

## [0.3.2]

### Fixed

- **`git-tree-reset.sh`: unresolvable upstream now gated before any destructive op.**
  When a branch's upstream is configured (`branch.<name>.remote` + `.merge`) but its
  remote-tracking ref is absent, for example a feature branch whose squash-merged PR left the
  remote branch deleted and pruned, `git rev-parse --abbrev-ref '@{u}'` prints the literal
  token `@{u}` rather than a ref name, and the trailing pipe masked git's non-zero exit, so
  the non-empty guard passed and `UPSTREAM=@{u}`. On `--apply` this reached `git reset --hard
  @{u}` → `fatal: ambiguous argument '@{u}'`, and (before the reset-success gate) `git clean
  -fdx` still ran, a partial destructive op (tree cleaned but not reset). The script now
  verifies `@{u}` resolves to a real ref (a local-only upstream, `branch.remote="."`, still
  resolves and passes) and otherwise skips the repo with `Blocked: upstream-unresolved
  (<remote>/<branch>)` and `PlannedReset`/`PlannedClean: none` before any `reset`/`clean`,
  exiting 6. A literal `@{u}` can never reach `reset --hard`.

## [0.3.1]

### Fixed

- **`git-tree-reset.sh`: `clean` now gated on a successful `reset --hard`.** The
  `--apply` path runs under `set -uo pipefail` (no `-e`) and never checked the
  `git reset --hard` exit status before running `git clean -fdx`, so a failed reset
  fell through to the destructive clean, leaving the tree cleaned but not reset (a
  partial destructive op). A non-zero reset now aborts the apply before `clean` and
  the reparse-point restore guard ever run, prints an explicit failure line, emits
  honest `AppliedReset: failed` / `AppliedClean: none` (never a success line for a
  command that failed), and exits 5.

## [0.3.0]

### Added

- **`remove-path.sh`: guarded orphaned-path removal.** A new `clean` skill action that
  removes a whole orphaned clone or leftover directory under the ghq root (`--root`
  overrides), the whole-directory deletion the selective tiers never perform (e.g. a local
  clone whose upstream repository was deleted). Defaults to `--dry-run`; it is not composed
  into any tier and runs only on explicit request. Guards resolve both sides physically
  before a strict-containment check (a symlinked/junction ancestor cannot slip a target
  outside the root) and require the target to share the root's filesystem device (an
  ancestor bind mount to another filesystem cannot escape it either; a same-device bind
  mount is the documented residual of this path-based containment model), and refuse the
  containment root itself, symlink/reparse-point targets, linked worktrees, and any plain
  directory still holding nested git repos, whether a normal clone, a submodule/linked worktree, or
  a bare mirror. A repo (or bare repo) is blocked on uncommitted changes, stash entries,
  registered worktrees, ignored secret-class files (`--include-secrets` to override), or
  unpushed work, meaning unpushed branches or local-only tags (`--allow-unpushed` to override); a
  plain directory is scanned for the same secret class, and any git state that cannot be
  inspected (working tree, stash, or worktree list) fails closed. Any target holding ignored
  skill-owned `data/` (irreplaceable user synthesis) is refused with no override, matching the
  clean skill's always-preserve policy. Removal itself runs `rm -rf` bounded to one filesystem
  where supported.

## [0.2.1]

### Fixed

- The `clean` skill's PreToolUse destructive-guard hook now uses the
  interpreter-named exec form (`command: "bash"`,
  `args: [".../destructive-guard.sh"]`) instead of naming the bare `.sh` as
  the command, the doctrine-prescribed Windows-safe spawn shape
  (cross-platform declaration wave).

## [0.2.0]

### Changed

- **Destructive-guard kill switch migrated to native `userConfig`** (the fleet-wide
  kill-switch doctrine ruling): the `clean_destructive_guard_enabled` boolean (default
  `true`) now gates the session-scoped destructive guard, read through the native
  `CLAUDE_PLUGIN_OPTION_CLEAN_DESTRUCTIVE_GUARD_ENABLED` hook-process mirror. Configure
  with `/plugin configure repo-hygiene` or `claude plugin install --config`.
- **BREAKING:** the `HOOK_CLEAN_DESTRUCTIVE_GUARD_ENABLED` environment variable is retired
  and no longer read. Zero-config behavior is unchanged (guard active while the clean skill
  is active).
