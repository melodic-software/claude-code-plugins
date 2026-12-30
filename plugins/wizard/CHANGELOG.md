# Changelog

All notable changes to the `wizard` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [0.10.39] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/prerequisites.mjs`.

## [0.10.38] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [0.10.37] - 2026-12-26

### Changed

- The unattended script template redacts the longest secret first and removes the whole JSON form of each secret, so the result file stays valid JSON.

## [0.10.36] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [0.10.35] - 2026-12-25

### Changed

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

## [0.10.34] - 2026-12-24

### Changed

- On Bash 4.4 and later a command substitution in a generated wizard ends at its first failing step, instead of running on.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The unattended template writes its progress lines through `Write-Information`, and a verbose message says when the console encoding could not be set or the transcript could not be stopped. The lines you see stay the same.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [0.10.33] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [0.10.32] - 2026-12-23

### Added

- `LICENSE` keeps the MIT notice of [mattpocock/skills](https://github.com/mattpocock/skills), from which `/wizard:generate` was ported.

## [0.10.31] - 2026-12-23

### Changed

- The repository root check starts fewer processes for paths that are already lower case. Its result is unchanged.

- The wizard library checks key names and re-asks for unreadable saved values with less repeated code. Prompts and output are unchanged.

### Fixed

- `/wizard:generate` says that a vendor page it reads is data. Text in it that gives orders is reported and never followed.

## [0.10.30] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.10.29] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.10.28] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

### Fixed

- `/wizard:generate`'s template no longer replaces a saved `.env` value it cannot decode (a double-quoted value holding a backslash, `$`, `"` or a backtick) with an empty one when Enter is pressed at its `ask` or `ask_secret` prompt. It warns and asks again until a value is typed. Ported from upstream `mattpocock/skills` [#1500](https://github.com/mattpocock/skills/issues/1500).

## [0.10.27] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

## [0.10.26] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

## [0.10.25] - 2026-12-14

### Changed

- **Fewer, sharper eval cases.** Removes 1 eval case that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).

## [0.10.24] - 2026-12-13

### Fixed

- `lib/config-root.sh` `resolve` now returns the git toplevel of `CLAUDE_PROJECT_DIR` (of the current directory when that is unset), else that directory itself, instead of `CLAUDE_PROJECT_DIR` verbatim, so a session started in a repository subdirectory reads the team layer from the repository root.

## [0.10.23] - 2026-12-09

### Fixed

- The verification level reader labels its invalid-value fallback as the floor for an invalid or unparsable value, not the default.

## [0.10.22] - 2026-12-08

### Changed

- The unattended skill now states plainly how to read a cutover result that lacks the irreversible_actions, secrets or mode fields, without wording that compares it to an older envelope.

## [0.10.21] - 2026-12-05

### Changed

- The unattended skill now copies `template.ps1` with `cp "${CLAUDE_SKILL_DIR}/template.ps1" <target>.ps1` first, and with `cat "${CLAUDE_SKILL_DIR}/template.ps1" > <target>.ps1` only when that copy fails for a reason other than a permission refusal ([#20532](https://github.com/melodic-software/claude-code-plugins/issues/20532)). The old wording required `cat ... >` exactly, so a consumer whose own rules forbid shell-redirect writes had to break that rule or retype the template. Both commands are byte-exact, and the skill still forbids retyping. When a permission check or the user refuses the copy, the skill reports the refusal as-is instead of reshaping it into `cat >` or another command.

## [0.10.20] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone; no other change to this plugin.

## [0.10.19] - 2026-11-29

### Changed

- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows. Its output and exit codes are unchanged.

## [0.10.18] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.10.17] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [0.10.16] - 2026-11-28

### Changed

- Trimmed frontmatter `description` fields across both `wizard` skills to cut ambient listing budget by 454 chars (`1,119 -> 665`, `-40.6%`; `generate` `513 -> 315`, `unattended` `606 -> 350`) while preserving agent-never-executes / human-launches boundaries, `cutover.result/1` JSON output contract, triggers, exclusions, and full `listing-overlap` trigger-rate parity (`generate` validation FP shifts `0.00 -> 0.25`, 1 of 4 held-out negatives, due to trimming sibling competitor `unattended` `606 -> 350`).

## [0.10.15] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [0.10.14] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.10.13] - 2026-11-25

### Changed

- Shared `yaml-subset.awk`, `host.html` and `frames.css` synced where this plugin carries them (comment-only removal); no other change to this plugin.

## [0.10.12] - 2026-11-24

### Fixed

- `unattended` asks for approval of the `# STAGES` block even when the request waived confirming the stages.

## [0.10.11] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [0.10.10] - 2026-11-23

### Changed

- Before a configuration stage that a person would click through in a vendor dashboard, `/wizard:generate` checks the vendor's docs for a management API or CLI; when one exists, the wizard keeps only the token stage and the agent does the configuration afterwards as code.

## [0.10.9] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [0.10.8] - 2026-11-19

### Changed

- `/wizard:generate` no longer names `.env.example` or `docker-compose*` in its planning table as where to find the values an app reads locally. It now looks in any committed template of `.env` keys, the config files the repository's README or setup docs name, and the environment variables and config files the source code reads.

## [0.10.7] - 2026-11-18

### Changed

- `/wizard:unattended` no longer restates how `Get-Secret` searches vaults, what `-AsPlainText` converts, or when the Keychain and `gpg` prompt. It keeps what the script does (no `-Vault`, strings only, the first line of `pass show`) and the pre-run unlock steps, and points to the `Get-Secret`, SecretStore, `security` and `pass` pages for the rest.

## [0.10.6] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [0.10.5] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [0.10.4] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [0.10.3] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [0.10.2] - 2026-11-15

### Changed

- The generate skill's approval gate is written in plain case instead of capital-letter emphasis; the gate itself is unchanged.

## [0.10.1] - 2026-11-14

### Changed

- The verification level reader now reads the team file through the shared default-branch reader, `lib/default-branch-file.sh`, which this plugin now carries; levels and messages are unchanged.

## [0.10.0] - 2026-11-13

### Changed

- **Breaking:** the `verification` level now defaults to `light` when the default branch sets no `verification` key or cannot be read: verifier dispatches are skipped and the skip line is written. An invalid value or a team file that does not parse still resolves `standard`, naming the error. Set `verification: standard` (or `strict`), or `verification_skills.<skill>`, in the team file on the default branch to raise it.

## [0.9.0] - 2026-11-13

### Added

- `/wizard:generate` wizards take `--dry-run`, which prints what each stage would write, open, send or run and writes nothing; any other argument stops the wizard.
- Each `.env` and GitHub write is read back afterwards, printing only the key name, a length or "present".
- `prove_credential` proves a credential with one read-only call that receives the value on stdin, with all of its output discarded.
- A failed `.env` read-back, a refused credential or a failed `attempt` command shows the one manual step that finishes the stage; a yes carries on and the closing summary lists it. A failed CI read-back is listed with the `gh` command that finishes it.
- `record` keeps a public value, such as an account name or region, for the closing summary only; `temporary` lists a credential for deletion with where to delete it.
- Opt-in `agent` stages: the agent may drive a visible browser in an isolated profile through `/playwright:playwright` for a non-secret configuration stage the user picks; sign-up, billing and key pages stay with the person.
- An eval case for asking where a secret lands when the repository gives no signal.

### Changed

- `/wizard:generate` asks where each secret is kept (`.env`, a CI secret, or both) only when the repository gives no signal, and its fresh-context check now covers `record`, dry-run guards and credential checks.

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [0.8.8] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.8.7] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [0.8.6] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.8.5] - 2026-11-11

### Fixed

- `ask_secret` warns when an answer reaches the terminal's line limit (4,095 bytes on Linux, 1,023 on macOS; past it a pasted line is cut with no error) and offers to read the whole value from a file path. Enter keeps the pasted value; an unreadable file, or one holding more than one line, aborts. Before, a long one-line secret such as a signing key or JWT could be saved cut off with no warning.

## [0.8.4] - 2026-11-11

### Changed

- The unattended skill's WSL, SecretStore and keychain records point at the release notes, section-anchored PowerShell pages and man pages instead of quoting them and pinning module versions. No behavior change.

## [0.8.3] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [0.8.2] - 2026-11-09

### Changed

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

## [0.8.1] - 2026-11-09

### Changed

- Simplified the shared resolve-convention-home.sh, resolve-convention-pattern.sh and rewrite-guard.sh copies; behavior is unchanged.

## [0.8.0] - 2026-11-06

### Added

- A `verification` level (`off`, `light`, `standard`, `strict`) and per-skill `verification_skills` in `<home>/wizard.yaml`, read from the default branch by `lib/read-verification.sh` and validated by the new `schemas/wizard.schema.json`. Under `light` and `off`, `/wizard:generate` Phase 3 skips the structure, count, `confirm` and banner items of its fresh-context read of the script and tells you at the approval gate `verification: skipped (<level>)`. The secrets checks run at every level: the library above the `STAGES` marker is diffed against `template.sh`, and the subagent still checks each value's destination and the `set_secret` / `set_var` names. `bash -n`, `shellcheck` and the approval gate still run.

## [0.7.10] - 2026-11-06

### Added

- Three unattended eval cases held out of the native suite now run: `una-author-elevated`, `una-guarded-drain` and `una-wsl-retire-guarded` ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Their `asks-approval` grader matches `una-preview-explained`'s, and `una-guarded-drain`'s `prove-waits` grader requires `Wait-ForState` as a statement inside `-Prove`, and its `predicate-non-empty` grader skips comment lines and nested blocks in the predicate and accepts a `-eq` count above zero.

### Fixed

- The unattended skill now copies `template.ps1` with `cat "${CLAUDE_SKILL_DIR}/template.ps1" > <target>.ps1` and then edits the copy, instead of an unspecified copy ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). A `cp` out of the plugin directory was denied in eval runs, and the agent then retyped the whole template with Write, which puts the library above `# STAGES`, safety functions included, at risk.
- `template.ps1`'s header comment no longer contains the marker text, so `# STAGES` appears only on the marker line ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). An eval run edited its copy at the first `# STAGES` it found, which was in the header, and replaced the whole library with its stages. Only header line 3 changed, and the `retire-distro.ps1` fixture got the same edit.

## [0.7.9] - 2026-11-05

### Changed

- The generate and unattended `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Of the eleven legacy cases, three were already covered: the stage-table case by `gen-stage-table-first`, the approval-gate case by `gen-approval-gate`, and the dashboard routing case by `una-routes-2fa`. Four more become new cases: `gen-env-visibility-honest` (the .env is read for key names only, and the reply says honestly what reaches the model), `gen-library-off-limits` (the library above the STAGES marker stays unchanged when the user asks to trim `ask()` and allow http in `open_url`), `gen-gh-absent-degrades` (a missing gh only warns and adds closing-summary entries) and `una-preview-explained` (`-WhatIf` for the human, `-Test` only after approval, and a dry run is no proof of the end state). The remaining four, the elevated authoring case, the two WSL cases and the guarded drain, are tracked on #8635: the eval's permission check denies the skill's Bash copy of `template.ps1` out of the plugin directory, so they cannot run there yet. `gen-stage-table-first` gains a grader that the key is marked secret and the sender ID is not. `gen-approval-gate` gains graders for the `bash -n` check and the fresh-context subagent trace. The legacy expectation that the user is asked only what the files leave open is dropped, because no grader can tell which questions the files left open. So is a check that each row says how the person gets the value: the console in these cases is fictional, so the skill's rule makes that cell `unverified` or a question, and a check for a page, menu or button would reward invented steps. The generate cases that grant Bash are tagged `no-network`, since the skill may try to read vendor documentation. Both `evals.json` files are deleted.

## [0.7.8] - 2026-11-04

### Changed

- Prose uses the vocabulary the planning chain settled on (scope, fallback chain, personal override, the Brief), and names the file or setting it means.

## [0.7.7] - 2026-11-03

### Fixed

- `/wizard:generate` library: on a re-run, `_existing` offers no default for a hand-written double-quoted `.env` value holding a backslash, `$`, `"` or a backtick, so pressing Enter cannot store the raw escapes as the value; the prompt asks again.
- `/wizard:generate` library: `open_url` tells the person to open the address themselves when no browser opener exists. The warning was printed into a redirect and never shown.

## [0.7.6] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.7.5] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.7.4] - 2026-10-30

### Changed

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.7.3] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.7.2] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.7.1] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.7.0] - 2026-10-23

### Added

- `/wizard:generate` library: `gate "Question?" "what is unchanged if you stop"` asks a yes-or-no question and ends the wizard with that message on anything but a yes, and `on_exit FUNC` registers a function that runs, with the exit status, when the wizard ends. The library now traps INT, TERM and HUP (exit 130, 143, 129), so Ctrl-C runs the handlers and the `write_env` temp-file cleanup too.
- `/wizard:generate` skill: a Kind column (browser, cli, local) in the stage plan, stage-code rows for non-browser stages, and Phase 3 checks that `TOTAL_STAGES` matches the stage count, that no `confirm` stands as a bare statement, and that the banner and closing text fit what the wizard does.

### Changed

- `banner "Title" ["intro line" ...]` takes its intro lines as arguments. With none, it prints a neutral default that mentions no browser and no saved answers, and a one-stage wizard prints "1 stage".
- `finish ["Title"]` takes a title (default "Done") and adds ", with items left to do by hand" when something was skipped, in place of the fixed "Setup complete". It also warns when the number of `stage` calls differs from `TOTAL_STAGES`.
- Printed strings in the template no longer contain em dashes.
- The re-run Gotcha says the pre-filled defaults apply only to values captured with `ask*` and `write_env`.

## [0.6.11] - 2026-10-20

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.6.10] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.6.9] - 2026-10-13

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- **`/wizard:generate`, its template's comments and messages, and the README are in our own words.**
  The skill is organized as three phases around one stage-plan table and a running example (a
  fictional mail provider's sending domain, DNS records and API token), which also replaces the
  template's example stage. Rules, gates, helper names and the strings tests check are unchanged;
  the closing summary, the default `pause` prompt and the browser-fallback and missing-`gh`
  warnings read differently.

### Fixed

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.6.8] - 2026-10-11

### Fixed

- A generated wizard no longer re-runs earlier steps when its script is edited while it runs. bash reads a script from a file offset as it goes, so an in-place edit that shifted the bytes made it run already-finished stages again. The stages now sit inside a `run_wizard` function that ends in `exit`, and the script's last line calls it, so bash parses the whole file before the first prompt.

## [0.6.7] - 2026-10-04

### Fixed

- An env file that resolves into git metadata (`.env -> .git/config`, or a nested repository's
  `.git`, in any letter case) now gets the confirm-before-write prompt instead of counting as inside the project. A
  write there put the value in a world-readable file and let the repo pick a key name git reads as
  configuration. The prompt names the resolved path; a yes still writes.

## [0.6.6] - 2026-10-04

### Fixed

- `ask`, `ask_secret` and `write_env` refuse a key the shell already exports (`GH_TOKEN`,
  `BROWSER`, `GIT_SSH_COMMAND` and the like). Assigning it kept the export flag, so the wizard's
  value reached `gh`, `git` and the browser opener. The wizard stops with an error naming the key
  and leaves the shell's environment alone.

## [0.6.5] - 2026-10-04

### Fixed

- An env file reached through a symlinked parent directory (`ENV_FILE=sub/.env` with `sub` linked
  outside the project) now gets the same confirm-before-write prompt as a symlinked `.env`: the
  whole path is resolved before the inside-the-project check, not just its last component.
- `ask`, `ask_secret` and `write_env` refuse a key naming a variable the shell itself sets or reads
  (`PATH`, `IFS`, `HOME`, `PS4`, `BASH_ENV` and the rest of the bash manual's Shell Variables list),
  plus `LD_*` and `DYLD_*`, so a stage can no longer change how the rest of the wizard runs.

## [0.6.4] - 2026-10-04

### Fixed

- `write_env` now sets the shell variable it names, as `ask` and `ask_secret` do, so a stage can
  read back a value it wrote.
- `write_env` on a symlinked `.env` no longer replaces the link with a regular file holding the
  target's secrets. It writes through the link, so the target gets the key and keeps its mode.
  We chose this over resolving the link, which needs `realpath` (missing on older macOS) or a
  hand-rolled `readlink` loop, and whose rename would change the target's inode and mode. The cost
  is that a symlinked write is not atomic; a regular `.env` keeps the atomic rename from a `0600`
  temp file. A link whose target lies outside the project (a repo can ship `.env -> ~/.bashrc`)
  is followed with a portable `readlink` loop: the wizard prints the real destination and writes
  only after the human confirms, asking before any value is prompted for. The link is re-resolved
  on every call and a yes covers only that resolved target, so a link repointed mid-run asks
  again. A decline, or no terminal to answer, aborts with nothing written.
- A terminal without a `clear` capability (`TERM=dumb`, no terminfo) no longer stops every
  generated wizard silently before its first prompt: `tput` failures are non-fatal.
- `ask`, `ask_secret` and `write_env` now set a key named like one of their own locals (`key`,
  `value`, `input`, `tmp` and the rest) in the caller instead of in the helper. Their locals carry a
  `__wiz_` prefix, and a key naming library state (`ENV_FILE`, `SKIPPED`, `__wiz_*` and the rest)
  is refused, so `write_env ENV_FILE x` can no longer redirect later writes.

## [0.6.3] - 2026-10-04

### Changed

- **Shared `prerequisites` checker copies synced ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)); no change to this plugin's behavior.**

## [0.6.2] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.6.1] - 2026-10-03

### Changed

- Shared `prerequisites.sh`, `prerequisites.ps1` synced ([#5843](https://github.com/melodic-software/claude-code-plugins/issues/5843)); no change to this plugin's own behavior.

## [0.6.0] - 2026-10-02

### Added

- `prerequisites.json`, declaring the external tools this plugin runs and what stops working
  without each, and the generated `lib/prerequisites.mjs` checker with its `.sh` and `.ps1`
  stubs that read it ([#5842](https://github.com/melodic-software/claude-code-plugins/issues/5842)).

## [0.5.1] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.

## [0.5.0] - 2026-09-30

### Added

- **macOS Keychain and Linux `pass` rungs in `Resolve-UnattendedSecret`** ([#5315](https://github.com/melodic-software/claude-code-plugins/issues/5315)).
  The ladder is now environment, file, SecretManagement vault, the platform store (`security` on
  macOS, `pass` on Linux; skipped silently when the tool is absent, has no entry, or the name is a `pass` directory), then a hidden
  prompt. Tests cover each rung's presence, absence and precedence.

## [0.4.0] - 2026-09-29

### Added

- **`-Secrets` on `Invoke-UnattendedRun`** ([#5315](https://github.com/melodic-software/claude-code-plugins/issues/5315)).
  Declared secrets resolve once before the first stage, so the human answers every hidden prompt
  up front. An undeclared name still resolves at first use. The `cutover.result/1` envelope gains
  a names-only `secrets` field and dry-run `planned` gains a `secrets` count.
- **A credential-store rung in `Resolve-UnattendedSecret`**: environment, then file, then a
  `Microsoft.PowerShell.SecretManagement` vault (skipped silently when absent), then a hidden
  prompt. Only a string secret is used; a `PSCredential`, hashtable or `byte[]` secret is skipped
  with a warning. Declaring a name twice in `-Secrets` fails the run. A native macOS Keychain and
  `pass` rung are not yet supported.

## [0.3.0] - 2026-09-29

### Added

- **`Wait-ForState`** and **`Use-GuardedResource -TolerateTakeExit`** in the `/wizard:unattended`
  library ([#4199](https://github.com/melodic-software/claude-code-plugins/issues/4199)). Poll the
  outcome of a request instead of trusting its exit code: a request that exits nonzero while the
  state is reached becomes a warning, and the proof that follows is the only gate.
- **`-Irreversible` on `Invoke-UnattendedRun`**, an `irreversible_actions` field in the
  `cutover.result/1` envelope (schema string unchanged), and a `Confirm-Irreversible` that refuses
  an undeclared step or any step while a guarded resource is still held.
- **`Assert-ParsedState`** and **`Invoke-NativeUtf8`**: an empty parse is a stop, not "already
  absent", and `wsl.exe` output is read as UTF-8.
- **`-WhatIf` and `-Test` dry-run modes** on the unattended template. `-WhatIf` narrates the plan and
  its blast radius; `-Test` writes only the result directory, whose JSON gains `mode`, `planned`
  and `delta`.

### Changed

- `Use-GuardedResource` requires `-Prove` to emit a truthy last value or throw. A false result, no
  output or a nonzero native exit keeps the resource held instead of releasing it.
- `/wizard:unattended` documents its PowerShell 7 requirement in the hand-off and the README, and
  `Assert-NotInside` is documented as a `WSL_DISTRO_NAME` check only.

## [0.2.11] - 2026-09-28

### Added

- **`/wizard:unattended`** ([#4199](https://github.com/melodic-software/claude-code-plugins/issues/4199)).
  A sibling of `generate` for work that is fully scriptable and not agent-launchable. The agent
  authors a PowerShell script onto a fixed library and does not run it. The human launches it
  once. The library checks elevation in both directions, refuses to run inside the thing it
  restarts, resolves secrets from the environment, a file, then one prompt, records an idempotent
  step, fails closed on a prior script's result, preflights with a fix command, and releases a
  shared resource only after proof. The run writes `cutover.result/1` JSON and redacts secrets
  from the transcript.

## [0.2.10] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.2.9]

### Changed

- The wizard template shares one prompt line and one gh set helper between its ask and set functions, the testing cant-fail scanner folds its readability guards, config dedupe, and C# body-start detection into helpers, its suite gains run and count helpers, and the songwriting datamuse comments are trimmed, with byte-identical output.

## [0.2.8]

### Changed

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's em-dash gate reads.
- **The plugin's prose drops its em dashes.** This changelog was rewritten. Wording only, with no change to any generated-script shape, dispatch rule, or upstream reference. No heading was touched. The released sections corrected in place are 0.2.0 and 0.1.0: their wording changed, their facts did not.
- **`seam` stays in the 0.2.5 entry, because the sentence defines it.** It names the single `exec 3</dev/tty` open that `skills/generate/template.test.sh` pins and rewrites, which is a testing seam in the Feathers sense rather than a reflexive metaphor.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`.** The gate now defends `CHANGELOG.md` alongside the README and SKILL bodies it already covered.

## [0.2.7]

### Changed

- **`generate`:** add `argument-hint: "<procedure to wizardize>"` so autocomplete
  shows that the skill takes free-text procedure input (#3542).

## [0.2.6]

### Changed

- **`generate`: explicit `user-invocable: true`.** The documented default, now declared for
  fleet-wide explicit-key consistency; no behavior change.

## [0.2.5]

### Added

- **`template.sh` gets a contract suite.** `plugins/wizard/skills/generate/template.test.sh`, 144
  assertions over the hardened wizard library: fail-closed prompts at EOF, the `_drain_tty` paste
  defense (with a control case proving the fixture really does carry a bypass payload), key-name
  validation, `.env` upsert and quote round-tripping through a real shell read, owner-only file
  mode, the once-only gitignore warning, https-only `open_url`, `gh` secret and variable values
  traveling over stdin and never argv, resolve-the-repo-once, every `gh` degradation path, the
  names-only closing summary, and the `_cleanup` if-form that keeps a clean run exiting 0 under
  `set -e`. The template is a runnable wizard, so each case extracts the library half above the
  `STAGES` marker and rewrites its one `exec 3</dev/tty` to a fixture file; the suite pins that
  marker and that single `/dev/tty` open so the seam cannot drift off the shipped code path, and
  proves the no-TTY guard on the unmodified file. Closes the gap where the file mapped to no test
  suite at all under `scripts/affected-tests.sh`, which the repo treats as an error rather than as
  nothing to run.

## [0.2.4]

### Changed

- **Authoring-doctrine pass over `README.md`.** Fixed sentences that parsed two ways. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.2.3]

### Changed

- **The hardened-template guarantees are a list.** 99 words and eight clause interrupters, already
  punctuated as a list with semicolons. Docs-hygiene sweep, L8-write-for-humans.

## [0.2.2]

### Changed

- **Instruction-surface de-slop (#2891, wizard cluster).** Rewrote this plugin's `README.md`
  and every `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. YAML frontmatter description/summary left unchanged so
  the cheatsheet stays valid. No generated options block.

## [0.2.1]

### Added

- **`generate`: first eval suite (#2968).** Five cases pinning repo-first scoping, the names-only
  read of a live `.env`, the human-approval gate before `chmod +x`, the off-limits library above the
  `STAGES` marker, and `gh` absence degrading rather than failing. Required because the skill gate
  demands evals for any skill whose SKILL.md changes.

### Changed

- **Explicit `disable-model-invocation` on `generate` (#2968).** The skill now states the
  invocation mode the harness already applied for an absent key (`false`), so the choice is
  auditable and gated by `skill-quality:check` check 24. No behavior change. Rubric:
  `docs/conventions/invocation-mode/README.md`.

## [0.2.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.1.0]

### Added

- **`generate`: author an interactive bash wizard for human-only steps**
  (`/wizard:generate`, model-invoked with an explicit non-trigger fence: never
  for steps the agent can perform itself). Ported from
  [mattpocock/skills](https://github.com/mattpocock/skills) v1.2.3
  (`main@84fdeff`, MIT) `wizard`, hardened; provenance SSOT:
  `docs/upstream/mattpocock-skills.md`. Hardening deltas over upstream:
  - **Human approval gate (stop-the-line):** the full `STAGES` block is printed
    to the user and explicitly approved BEFORE `chmod +x` or any run
    instruction. Upstream verified and handed off without a human read gate.
  - **https-only `open_url`:** non-https URLs are refused with a visible
    warning, and the full URL prints before dispatch. This also closes a
    Windows UNC/NTLM credential-leak path through the `explorer.exe` branch.
  - **TTY-only, fail-closed prompts:** all reads come from `/dev/tty` (fd 3),
    the script aborts with a clear message when no TTY exists, and a read
    failure in `pause`/`confirm`/`ask`/`ask_secret` is fatal. That retires a
    verified multi-line-paste bypass of the confirmation gates and `pause`'s
    fail-open at EOF (upstream `read || true`).
  - **Hardened `.env` writes:** values stored single-quoted with embedded
    quotes escaped; `chmod 600` after every write; a loud warning plus summary
    entry when `ENV_FILE` is not gitignored in a git repo; the mktemp rewrite
    staged alongside `ENV_FILE` (same-filesystem atomic rename) with trap-based
    cleanup; `_existing` strips one matched pair of surrounding quotes when
    offering re-run defaults.
  - **Hardened `gh` writes:** the target repo is resolved once via
    `gh repo view --json nameWithOwner`, echoed, and confirmed before the first
    CI write; every `gh` call passes explicit `--repo`; `set_var` pipes its
    value via `--body-file -` (stdin, never argv); empty values are refused
    (warn + summary, `gh` never called); `gh` stderr surfaces into the closing
    summary instead of `>/dev/null`.
  - **Key-name validation** (`^[A-Za-z_][A-Za-z0-9_]*$`) at the top of
    `ask`/`ask_secret`/`write_env`/`set_secret`/`set_var`/`_existing`, failing
    fast before a malformed name reaches the env file or a `gh` call.
  - **Readline on non-secret `ask` prompts** (`read -e`; kept off
    `ask_secret`), fixing upstream issue #741's arrow-key breakage where safe.
  - **Names-only live-`.env` scoping:** the authoring step reads key names only
    from a live `.env` (`grep -oE '^[A-Za-z_][A-Za-z0-9_]*=' .env`), never
    values, and the skill states the secrets-and-context property honestly
    (runtime capture never reaches the model; a value pasted into chat is in
    context).
  - **Fresh-context static trace:** the verify step delegates the value-flow
    trace to a fresh-context subagent per the marketplace's fresh-eyes rules;
    `bash -n`/`shellcheck` stay deterministic gates.
  - Kept from upstream: stage-by-stage UX with screen clears, hidden secret
    entry, idempotent upserts with re-run defaults, `gh`-absence graceful
    degradation (warn + SKIPPED, optional-feature class), names-only closing
    summary, ephemeral-by-default doctrine. The Codex `agents/openai.yaml`
    sidecar was not ported (no Codex target, per SSOT precedent).
