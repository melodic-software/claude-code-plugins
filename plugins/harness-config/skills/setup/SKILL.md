---
description: "Check jq, curl, awk, sort and python3 prerequisites and harness-config.yaml suppressions (check, default), apply fixes (apply), or print WSL hardening (wsl-profile)."
argument-hint: "[check|apply|wsl-profile]"
user-invocable: true
disable-model-invocation: true
allowed-tools:
  - "Bash(command -v jq*)"
  - "Bash(command -v curl*)"
  - "Bash(command -v awk*)"
  - "Bash(command -v sort*)"
  - "Bash(command -v python3*)"
  - "Bash(bash ${CLAUDE_PLUGIN_ROOT}/skills/setup/scripts/wsl-profile.sh *)"
shell: bash
---

# Setup

## Pre-computed context

`check`'s tool probes ran at load time. Read these rows instead of re-issuing them; each shows the
tool's path when present, or `absent` when missing:

- `jq`: !`command -v jq 2>/dev/null || echo absent`
- `curl`: !`command -v curl 2>/dev/null || echo absent`
- `awk`: !`command -v awk 2>/dev/null || echo absent`
- `sort`: !`command -v sort 2>/dev/null || echo absent`
- `python3`: !`command -v python3 2>/dev/null || echo absent`

A row reading `[shell command execution disabled by policy]` carries no result: run that tool's
`command -v` probe via Bash instead.

- **Pointer**: for the placeholder a skipped load-time command leaves, fetch
  [skills § Inject dynamic context](https://code.claude.com/docs/en/skills#inject-dynamic-context)
  live.
- **As of**: 2026-11-11
- **Recheck trigger**: the placeholder text changes.

## Purpose

Setup per the uniform setup contract (`docs/plugin-philosophy.md` "Setup is explicit and repeatable" in
the marketplace repository): `check` inspects and reports, `apply` resolves. This plugin's
`userConfig` options are set in `/config`, never by this skill. The `audit_pass_suppressions_file`
option reads `${user_config.audit_pass_suppressions_file}` here; empty or a literal
`${user_config.…}` placeholder means unset. The skill has two setup concerns:

- the external command-line tools its bundled scripts require, where `apply` is guidance-and-verify
  with no write path: it points at platform install instructions and never installs a system package;
- the **tracked consumer-project configuration** `audit` and `audit-pass` read, the `suppressions`
  mapping of `<home>/harness-config.yaml`, the one file `apply` may write. `<home>` is the
  convention home the repository binds in the pointer region of its `AGENTS.md` or `CLAUDE.md`
  (`bash ${CLAUDE_PLUGIN_ROOT}/lib/resolve-convention-home.sh` prints it), else `docs/conventions`.

Action routing: no argument or `check` runs the check; `apply` runs the check first, then remediation;
`wsl-profile` runs only its own section. All are non-interactive, so never prompt when the action is
given.

## `check` (read-only)

The bundled scripts are the single source of truth for what this plugin requires.

**Read it first.** Probe what it actually does, don't recite this file. Then read the
pre-computed tool rows, run the remaining probes via Bash, and report a PASS/FAIL/INFO table with one remediation line per FAIL. Do not modify anything.

The runtime scripts and their tools:

- `${CLAUDE_PLUGIN_ROOT}/skills/audit/scripts/check-plugin-drift.sh`: jq **and** curl
- `${CLAUDE_PLUGIN_ROOT}/scripts/fetch-docs.sh`, the docs fetcher behind `audit-engine.sh`, `check-effort-pins.sh` and `check-doc-citations.sh` (which also calls jq itself): jq (`exit 2` without it) **and** curl (each page comes back `unread` without it); python3 or python only to convert a page that serves HTML alone (that page is `unread` with reason `no-python` without it)
- `${CLAUDE_PLUGIN_ROOT}/skills/setup/scripts/wsl-profile.sh`: jq for `print` and `lint` (`exit 2` without it)
- `${CLAUDE_PLUGIN_ROOT}/skills/audit/scripts/check-structure.sh`, `check-hook-coverage.sh` and `fix-plugin-drift.sh`: jq
- `${CLAUDE_PLUGIN_ROOT}/skills/audit/scripts/audit-engine.sh`: jq plus awk and sort; `check-effort-pins.sh`: jq plus awk
- `${CLAUDE_PLUGIN_ROOT}/skills/audit-automation-gaps/scripts/inventory.sh`: jq plus awk
- `${CLAUDE_PLUGIN_ROOT}/skills/audit-permission-grants/scripts/permission-rule-check.sh`: jq plus awk and sort
- `${CLAUDE_PLUGIN_ROOT}/skills/audit-permission-state/scripts/*.sh`: jq (required; `permission-state.sh` exits 2 without it), awk and sort; `automode-block-lint.sh` adds python3 or python for an optional lane (it prints a skip note without it)
- `${CLAUDE_PLUGIN_ROOT}/skills/draft-auto-mode-rules/scripts/draft-automode-block.sh`: jq
- `${CLAUDE_PLUGIN_ROOT}/skills/audit-pass/scripts/run-state.sh`: jq (falls back to python3, then to a scan that announces itself)
- `${CLAUDE_PLUGIN_ROOT}/lib/check-retirements.sh`: awk (no jq)
- `${CLAUDE_PLUGIN_ROOT}/skills/audit-pass/scripts/state-digest.sh` and `finding-identity.sh`: `sha256sum` or `shasum`, and sort; `finding-identity.sh validate-record` and `guarded-append` also need python3 and exit naming it without it
- `${CLAUDE_PLUGIN_ROOT}/skills/audit-pass/scripts/assemble.sh`: python3 (exits naming it without it)
- `${CLAUDE_PLUGIN_ROOT}/skills/audit-instructions/scripts/instruction-scan.sh`: grep, tr and awk (no jq)
- `${CLAUDE_PLUGIN_ROOT}/skills/audit-instructions/scripts/conflict-scan.sh`: awk **and** sort (no jq)
- `${CLAUDE_PLUGIN_ROOT}/skills/audit-instructions/scripts/restatement-scan.py`: python3
- `${CLAUDE_PLUGIN_ROOT}/skills/audit-instructions/scripts/lane-runs.sh`: `sha256sum` or `shasum` for `partition` and `digest` (`exit 2` naming both without either), and awk

Most scripts that need `jq` probe for it, but only `conflict-scan.sh` and `instruction-scan.sh` probe
for `awk` and `sort`; the rest call those with no guard, so read each script's actual calls rather than trusting a single script's prerequisite block to
speak for the plugin.

1. **`jq`**, from the pre-computed `jq` row. FAIL if absent: the JSON-parsing scripts need it (`inventory.sh` degrades
   to an empty inventory; `run-state.sh` falls back to python3, then to a structural scan that says so;
   the others `exit 2` with an install remediation). Missing `jq` blocks every
   skill whose scripts parse JSON (`audit`, `audit-automation-gaps`, `audit-permission-grants`,
   `audit-permission-state` and `draft-auto-mode-rules`); `audit-pass`'s run-state helper degrades
   rather than stops, and `audit-instructions` scans markdown and is unaffected.
2. **`curl`**, from the pre-computed `curl` row. FAIL if absent, but scoped to `audit`'s network
   reads (the plugin-drift check and the docs fetcher listed above), and no script exits on it:
   repo-sourced marketplaces without a local clone are skipped fetch failures, docs-dependent rows
   are `not-inspectable`, the citation check skips, and the effort-pin check makes no claim. The
   plugin's other skills still run; say so in the remediation line, naming those `audit` rows.
3. **`awk` and `sort`**, from the pre-computed `awk` and `sort` rows. FAIL if either is absent, and **not**
   scoped to one skill: `conflict-scan.sh` and `instruction-scan.sh` probe and `exit 2` naming the
   missing one, while the other scripts in the list above that use them have no prerequisite check
   at all, so their skills fail mid-run on a bare `command not found` rather than on a named
   prerequisite. Say in the
   remediation line that this FAIL reaches six skills (`audit`, `audit-automation-gaps`,
   `audit-pass`, `audit-permission-grants`, `audit-permission-state` and `audit-instructions`), not
   just `audit-instructions`. Report `awk` and `sort` by name rather than as one row, since a
   minimal shell can carry one and not the other.
4. **`python3`**, from the pre-computed `python3` row, or the `command -v` call that replaces a disabled
   one, and then a probe, because a path does not show that it runs as Python 3. If the lookup reads
   `absent`, or runs and finds nothing, FAIL without running the probe. If it shows a path, run
   `bash "${CLAUDE_PLUGIN_ROOT}/skills/setup/scripts/probe-python3.sh"` via Bash and grade only on what
   that prints: a path alone is a PASS; `absent` or `not-python3: <path>` is a FAIL. If either call is
   refused, disabled or gives none of these results, report the row as not verified, never as a PASS,
   and give the probe command for the user to run. `not-python3` means a `python3` resolves but does
   not run as Python 3, as the Microsoft Store stub and an install manager with no runtime do on
   Windows, or that only a relative `PATH` entry holds it; name its path. A FAIL is scoped to two skills:
   `audit-pass`, whose `finding-identity.sh guarded-append` refuses every record without it, so no lane
   persists a finding and `assemble.sh` exits naming it; and `audit-instructions`, whose
   `restatement-scan.py` does not run, so the `I29` pre-scan rows are missing while the two bash scans
   still run. Name both in the remediation line, and say in the same line that these only degrade:
   `audit-permission-state` skips its `autoMode` block lane, the docs fetcher leaves an HTML-only page
   `unread`, and `run-state.sh` uses python3 only when `jq` is absent too. A `python` that is Python 3
   serves the first two of those, not the two skills that FAIL, which call `python3` by name.
5. **Bash shell**, INFO: the scripts are bash (arrays, `[[ ]]`, process substitution, `BASH_SOURCE`),
   run through Claude Code's Bash tool. Report the resolved interpreter; FAIL only if no bash is
   resolvable. Pointer: for which shell a platform's sessions get, native Windows included, fetch
   [tools reference: PowerShell tool](https://code.claude.com/docs/en/tools-reference#powershell-tool)
   live.
6. **Network reachability**, INFO only: `audit` reads docs pages from `code.claude.com` through
   `${CLAUDE_PLUGIN_ROOT}/scripts/fetch-docs.sh` and marketplace catalogs from
   `raw.githubusercontent.com`, and a failed fetch leaves the rows resting on it SKIP or
   `not-inspectable` rather than failing setup. Do not fetch here; `check` performs no network call.

### The `audit-pass` suppression record

`audit-pass` reads a tracked suppression record layered per the marketplace's config-cascade
convention. Read the operative shape from
`${CLAUDE_PLUGIN_ROOT}/skills/audit-pass/reference/suppression.md` rather than inferring it. That
reference ships inside this plugin, so it resolves in an installed cache where a path out to the
marketplace's own docs does not. The cross-consumer key contract is the marketplace's published
**finding-suppression** convention, which is not a runtime dependency of this plugin. All layers
absent is a valid state (no suppressions), so report INFO, never FAIL, when none exists.

Anchor at the repo root (`${CLAUDE_PROJECT_DIR}`, else `git rev-parse --show-toplevel`), never a
CWD-relative read, which resolves a different (or missing) file depending on the subdirectory or
nested worktree the skill was invoked from, then report one row per layer. The same
tracked/ignored question has opposite correct answers per layer, so verify each on its own terms:

- **userConfig** the file `audit_pass_suppressions_file` names: outside the worktree; no git
  command applies. INFO only, `unset` when the option is.
- **team** `<home>/harness-config.yaml`: must be tracked, probed as the pair:
  `git check-ignore -v` reports no match (a match is FAIL with the pattern) and
  `git ls-files --error-unmatch` exits 0. Untracked while present is a hard STOP:
  teammates never receive the shared suppressions. Parse it with
  `awk -v STRICT=1 -f ${CLAUDE_PLUGIN_ROOT}/lib/yaml-subset.awk <file>`, the parser the audit engine
  uses: a non-zero exit is FAIL with the line it prints, because the engine then drops the whole team
  layer. The common cause is an unquoted `anchor/v1` key; the parser takes a plain key only of
  letters, digits, `_` and `-`, so the key is written `"anchor/v1":`.
- **personal override** `<home>/audit-pass.local.md`: must be gitignored and never staged. Staged or
  tracked is a FAIL: a personal deviation can reach team history.
- **retired conventions**: run
  `bash "${CLAUDE_PLUGIN_ROOT}/lib/check-retirements.sh" --manifest "${CLAUDE_PLUGIN_ROOT}/retirements.yaml" --root "<root>"`,
  with `<root>` the repo root anchored above. Exit 0 → PASS. Exit 1 → one finding per TSV row:
  `migrate` is FAIL, `delete`/`remove-line` WARN, `report-only` INFO.
  Exit 2 → FAIL, never silent. Bash unavailable → report the step UNKNOWN with remediation, never
  green. Record `harness-config-r001` (`.claude/audit-pass.local.md`) is `report-only`:
  harness-config no longer reads that file. See [config locations](../../reference/config-locations.md).

Parse each present layer and report as malformed any entry missing **any** of its five required
keys: `check`, `claim`, `sites`, `reason`, `date`. Checking only `reason` and `date` would pass an
entry that `audit-pass` itself rejects, so readiness would report green on configuration that cannot
suppress anything. Report as malformed too an entry whose stored constituents do not hash to its own
key: the constituents are authoritative and the key is derived from them. A malformed entry does not
suppress, and a silent partial parse would turn a formatting slip into a lost check.

Report a **`userConfig` or personal override entry for an id the team layer does not carry** as INFO
`personal-only, not applied`, naming promotion to the team layer as what makes it take effect. The
team layer is the only one that enacts a suppression, so a personal-only entry that looks live is a
finding the operator believes is accepted and is not.

## `apply` (idempotent)

Run `check`, then for each FAIL give the platform install instructions from the README Requirements.
This skill never installs system packages:

- **missing `jq`:** the platform's jq install (for example `winget install jqlang.jq`, `brew install
  jq`, or `apt-get install jq`); rerun `check` after.
- **missing `curl`:** the platform's curl install. Modern Windows and Git Bash already ship `curl`.
  Only the plugin-drift check and the docs fetcher need it; `check` step 2 names what degrades
  meanwhile.
- **missing `awk` or `sort`:** both ship with every POSIX userland, so absence means the shell
  environment is minimal rather than that one package is missing. Git Bash and Windows `busybox`
  shims are where this shows up. Remediate by installing a full userland rather than the single tool:
  Git for Windows, which bundles both; the distribution's `gawk`/`mawk` and `coreutils` on Linux;
  `brew install gawk coreutils` on macOS. Report the two separately, since a minimal shell can carry
  one and not the other. The skills `check` step 3 names depend on them, and only
  `conflict-scan.sh` and `instruction-scan.sh` `exit 2` cleanly, so do not offer the others as still
  working meanwhile.
- **missing `python3`:** the platform's Python 3 install (for example `winget install
  Python.PythonInstallManager`, `brew install python`, or `apt-get install python3`); rerun `check` after.
  After the winget install, add a runtime with `py install default` before that rerun
  ([Python on Windows](https://docs.python.org/3/using/windows.html#python-install-manager)). For
  `not-python3` on Windows, also turn off App Installer's `python3.exe` alias under Settings > Apps >
  Advanced app settings > App execution aliases; on macOS, `/usr/bin/python3` needs
  `xcode-select --install`, or a Homebrew Python ahead of it on `PATH`. Where only a relative `PATH`
  entry holds it, make that entry absolute. The
  probe needs the name `python3` on `PATH`: where an install provides only `python` or `py`, say that
  the row still fails until `python3` resolves. `check` step 4 names what is blocked and what only
  degrades meanwhile.
- **no resolvable bash:** also not remediable by one package. The scripts use arrays, `[[ ]]`,
  process substitution, and `BASH_SOURCE`, so they need a real bash on `PATH`: Git for Windows on
  native Windows, the distribution's `bash` elsewhere. Nothing bundled runs until it resolves, so
  say that this FAIL blocks the plugin rather than offering a partial workaround.

The network row stays INFO and has no `apply` entry on purpose: a failed fetch degrades to SKIP by
design, so there is nothing to remediate.

After any install, re-run the relevant probe via Bash (`command -v <tool>`, or
`bash "${CLAUDE_PLUGIN_ROOT}/skills/setup/scripts/probe-python3.sh"` for `python3`; the pre-computed
rows predate the install) and report its actual result. Report it resolved
only after the rerun probe passes; the install command's exit code alone is not evidence. Re-running `apply` once every probe passes changes nothing and
reports "already configured".

Then converge the one surface this plugin owns, conservatively:

- **No suppression record anywhere**: leave it that way and say so. Absent is valid; an empty
  scaffold is noise. Scaffold `<home>/harness-config.yaml` with the documented shape only on an
  explicit request.
- **Team layer present but untracked**: report the STOP and the exact `git add` the operator should
  run. Never stage on their behalf.
- **Personal override present but not ignored**: recommend the recursive `<home>/**/*.local.*` line
  and leave the `.gitignore` edit to the consumer.
- **Malformed or unrecognized entries**: report them and stop. Never rewrite, reorder, or drop an
  operator's suppression: an entry this skill cannot reconcile is a question for the operator, and a
  silent rewrite would hide the very finding the entry was suppressing.

Every write names the file and the exact change before making it, and preserves unrelated content.

## `wsl-profile` (print only)

An opt-in settings profile for Claude Code inside WSL. Read
[reference/wsl-profile.md](reference/wsl-profile.md) for what it holds and its limits.

1. Run `bash ${CLAUDE_PLUGIN_ROOT}/skills/setup/scripts/wsl-profile.sh detect`. Exit 1 means this is
   not a WSL host: say the profile does not apply and stop.
2. Run `bash ${CLAUDE_PLUGIN_ROOT}/skills/setup/scripts/wsl-profile.sh print`. It fills in the
   running user's paths and the Windows host's `/mnt/<drive>/Users/<user>` directories. Show the
   block, relay its stderr notes (several Windows users, or placeholders left to fill in), and tell
   the user to merge it into their own settings file.
3. State the limit from the reference: deny rules do not stop a script that opens files itself; the
   sandbox is the OS-level control.
4. Name `appendWindowsPath=false` in `wsl.conf` and the PowerShell symlink as host steps the human
   runs.

This action writes no file, edits no settings and never touches `wsl.conf` or creates the symlink. To
check an edited profile, run `... wsl-profile.sh lint <file>`.

## Gotchas

- **Never run a git command against the `userConfig` layer.** The option's file sits outside the worktree, so `git check-ignore` and `git status` return a meaningless verdict there, or a
  confidently wrong one when the home directory is itself a git repository.
- **Missing config is not a failure.** All three suppression layers absent means no suppressions,
  which is the normal state for a repo that has never suppressed a finding. INFO, never FAIL.
- **Recommend the recursive gitignore line, and leave the edit to the consumer.** `<home>/**/*.local.*`
  covers flat, folder-form, and profiled personal overrides alike; the narrower `<home>/*.local.*`
  silently misses any nested personal override. The consumer's ignore file is their artifact; this skill never writes it.
- **An install command's exit code is not verification.** After any install, re-run the probe and
  report its actual result.

## What this skill does not do

- Run an audit; that is the plugin's audit and drafting skills (`/harness-config:audit`,
  `audit-automation-gaps`, `audit-instructions`, `audit-pass`, `audit-permission-grants`,
  `audit-permission-state`, `audit-prompting-postures`, `draft-auto-mode-rules`, `unhobble`).
- Write the plugin cache, Claude Code user settings, or `pluginConfigs`; `wsl-profile` prints a block and the user merges it.
- Install system packages.
- Write the consumer's `.gitignore`, stage anything, or edit an operator's suppression entries.
- Download anything. `check` makes no network call; the audit skills' own doc/marketplace fetches are
  theirs, not setup's.
