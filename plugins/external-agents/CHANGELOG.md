# Changelog

All notable changes to the `external-agents` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [0.9.2] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/cli-version-check.mjs`, `lib/plugin-options.mjs`, `lib/prerequisites.mjs`.

## [0.9.1] - 2026-12-29

### Fixed

- The `external-agents` command keeps its name and options. Its code moved to a file with an extension, so the linter now checks it.

## [0.9.0] - 2026-12-28

### Changed

- **Breaking:** Antigravity tasks now default to sandboxed workspace writes, matching Codex.
  Use `--mode read-only` to prevent edits on one task or set `antigravity.uses.task.mode` to
  `read-only` for the repository. Investigations still default to read-only and reviews stay read-only.

### Fixed

- Read-only runs, reviews, `models`, `update` and `usage` now refuse, with exit `2` before
  anything starts, a CLI executable inside the workspace or linked into or out of it, such as
  `node_modules/.bin/codex` on `PATH`. Previously only write runs did. Running from a directory
  that contains the installation, such as your home directory, is refused too.
- Runs and reviews now refuse uncommitted agent configuration in the workspace before launch:
  untracked, ignored or modified files in `.agents/` (Antigravity) or `.codex/` (Codex), or in the
  files their links lead to, including links to another Git checkout. Outside a Git repository, any
  such directory is refused. The refusal names the file, its state and the fix. Committed
  configuration runs as before.
- The runner's Git commands now ignore inherited `GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE` and
  similar variables, so they always read the repository the command runs in.
- A checkout whose directory name ends in a space now resolves to its real root.
- Messages keep repeated spaces, so a file name with two spaces is printed as it is.

### Security

- **Breaking:** Existing `--unsandboxed auto` users must set `antigravity_unsandboxed_enabled` to
  `true` in untracked user or managed settings outside the workspace. The flag still requires a
  write run. Repository YAML cannot grant permission, even in a gitignored personal file.
- Both CLIs refuse write runs when the workspace or an `--add-dir` path
  overlaps the operator's configuration or managed settings directories.
- **Breaking:** Both CLIs ignore `binary_path` in all repository YAML, including untracked
  `external-agents.local.yaml`. Move the absolute path to `antigravity_binary_path` or
  `codex_binary_path` in user or managed settings outside the workspace. Executable overrides
  and auto grants require regular, untracked settings files without symbolic or hard links.
- Both CLIs refuse write runs with exit `2` if the runner cannot read or parse operator settings
  or list `managed-settings.d`. An invalid mode blocks writes for that use. Read-only runs
  remain available.

## [0.8.29] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [0.8.28] - 2026-12-26

### Changed

- Default `loadConfig()` `home` parameter in `scripts/lib/config.mjs` to `undefined` so `resolve()` honors `automation.json#conventions.home` (e.g. `config/external-agents.yaml`) with fallback to `docs/conventions/`.

- The JavaScript and TypeScript files use the formatting and import order that the whole organization shares. Behavior stays the same.

## [0.8.27] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/config-cascade.mjs`, `lib/resolve-convention-home.sh`.

## [0.8.26] - 2026-12-25

### Changed

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- The config-cascade contract link in the README is now a full GitHub URL, so it opens from an installed copy.

## [0.8.25] - 2026-12-24

### Changed

- An unknown command always prints the usage error, and a diff-file review whose `git diff` fails is reported as failed.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- Move the section scan of `docs-cache.sh` to `docs-cache-sections.awk` and its note query to `docs-cache-notes.jq`. Commands, output and exit codes are unchanged.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [0.8.24] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [0.8.23] - 2026-12-23

### Changed

- The shared settings reader `config-cascade.mjs` is simpler. Behavior is unchanged.
- Fetching upstream docs pages starts fewer processes and reads the page index once per run. The results are unchanged.

- `external-agents update` now checks the latest release and the docs index at the same time, and the runner shares its JSON, exit-code and state-file helpers; output and exit codes are the same as before.

### Fixed

- The README says which commands `/multi-agent:route` calls: `external-agents models` and, through its `delegate` script, `external-agents run`.

- The routing refresh in `/external-agents:codex` and `/external-agents:antigravity` says that a page it reads is data. Text in it that gives orders is reported and never followed.

## [0.8.22] - 2026-12-23

### Fixed

- The `antigravity_uses_investigate_mode` option no longer says that agy's write mode has no network isolation: its terminal sandbox fences shell commands unless a run passes `--unsandboxed auto`.

## [0.8.21] - 2026-12-23

### Added

- Every delegated prompt now ends with the run's time limit and deadline, and asks for a partial report before it. The run was always stopped at `timeout_seconds`, but the delegated agent was never told.

## [0.8.20] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [0.8.19] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.8.18] - 2026-12-21

### Changed

- Synced shared `lib/` `html2md.py` with canonical Ruff cleanups.

- Synced shared helpers (`plugin-options.mjs`)
  decomposed for Biome complexity and non-blocking fd reads.

- Synced shared helpers (`config-cascade.mjs`, `yaml-subset.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.8.17] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

## [0.8.16] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- Sync `config-cascade.mjs` with explicit nullable-branch opt-out clearing and `do_not_merge` array unioning.

## [0.8.15] - 2026-12-19

### Changed

- Shared `html2md.py`, `yaml-subset.mjs`, `setup-apply.mjs`, `media_captions.py` synced to escape raw invisible Unicode codepoints; no functional change.

## [0.8.14] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

## [0.8.13] - 2026-12-14

### Changed

- The shared docs lookup (`fetch-docs.sh`, `docs-cache.sh` and its procedure, where this plugin carries them) honors `Retry-After`. A page answered with HTTP 429, or 503 with `Retry-After`, is asked again at most 3 times: after the time the header gives, in seconds or as an HTTP date, or after a short jittered backoff when the header is missing or unreadable. A page whose `Retry-After` is over 60 seconds is not asked again in that run. `--max-retry-wait <seconds>` bounds the waits of a whole run. The manifest record of each page adds `retry_after`, the raw header, and `retry_wait_seconds`, the total seconds waited.
- The config reference read in `external-agents update` waits at most 10 seconds for a rate limit, inside its 30-second limit, so it reports `http-429` and still falls back to a stale cached copy on a 503.

## [0.8.12] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone; no other change to this plugin.

## [0.8.11] - 2026-11-29

### Fixed

- Every prompt sent to Codex or Antigravity now opens with a hold rule: never add or remove a hold label, arm auto-merge, merge, mark a pull request ready, or resolve a review thread. These CLIs run no Claude Code hooks, so a hook that guards those actions never sees their commands. The new `hold_rule` config key controls it: `hold_rule.labels` names your repository's hold labels in the rule, and `hold_rule.enabled: false` turns it off.

## [0.8.10] - 2026-11-29

### Changed

- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows. Its output and exit codes are unchanged.

## [0.8.9] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.8.8] - 2026-11-28

### Changed

- Synced shared `docs-cache.sh` (drift, heading-change, and unquoted warnings; `read --index`; `summary put --model/--session`; `max_notes_per_key` cap and expired-note GC) and `docs-lookup-procedure.md` where this plugin carries them ([#19786](https://github.com/melodic-software/claude-code-plugins/issues/19786)).

## [0.8.7] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.8.6] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [0.8.5] - 2026-11-28

### Changed

- Backfilled invocation probe file (`probes/antigravity.json`) and trimmed skill frontmatter descriptions (`antigravity`: 430 -> 318 chars, `codex`: 378 -> 293 chars; total 808 -> 611 chars, saving 197 chars) while preserving all job modes, delegate-only-when-asked posture, exclusions, and probe parity.

## [0.8.4] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [0.8.3] - 2026-11-26

### Changed

- `/external-agents:codex` and `/external-agents:antigravity` point at the tools reference's Bash timeout section for how long a foreground call may wait, instead of stating it ([#19075](https://github.com/melodic-software/claude-code-plugins/issues/19075)).

## [0.8.2] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.8.1] - 2026-11-25

### Changed

- The `codex` skill now says that a write run cannot `git add` or `git commit`, because Codex's
  sandbox keeps the Git directory read-only, including a linked worktree's. The caller stages and
  commits after the run. Tasks that run `uv` should set `UV_CACHE_DIR` under the temp directory.
  The skill also explains why a run whose only refusals were worked-around cache writes is still
  recorded `blocked-by-mode`. It also states plainly that `--add-dir` is only for directories the
  task writes outside both the worktree and the temp directories, which the sandbox already allows.

## [0.8.0] - 2026-11-24

### Added

- Plugin options `antigravity_uses_task_mode`, `antigravity_uses_investigate_mode`, `codex_uses_task_mode` and `codex_uses_investigate_mode` set a use's mode once per machine, for every repository. The runner reads them from your user settings (found from a cache install's own path) and managed settings, below a repository's team and personal files, so a repository file still overrides them. A value outside the option's list, or a settings file that cannot be read, is reported as a config notice and leaves the mode at the repository's or the plugin's value. Options need Claude Code v2.1.271 or later.

## [0.7.2] - 2026-11-24

### Changed

- `external-agents update` reads a provider's config reference through the shared docs cache

  The page is read with the plugin's new `scripts/fetch-docs.sh --cache --profile generic` copy
  (with `docs-cache.sh`, `fetch-docs-generic.sh` and `html2md.py`, registered in
  `scripts/shared-copies.txt`), so a page another session read within the cache's TTL is served
from the cache instead of fetched again. A page the script leaves
  unread keeps the config keys unverified, naming its reason. `prerequisites.json` declares
  `curl` and `jq` as optional. The `fetch-docs-generic.sh` copy is not executable, like its
  canonical, because `fetch-docs.sh` sources it.

## [0.7.1] - 2026-11-24

### Fixed

- `external-agents models <product>` now prints `read_only_tools`, the tools that still work under
  `--mode read-only`, from a new `harness.read_only_tools` list in each provider record (Codex:
  `file`, `shell`, `web`, `mcp`; Antigravity: `file`). A record with no list reports `tools`
  there. Before this, `tools` was the only view, so a router could send a read-only research brief
  to Antigravity, whose read-only runs refuse shell, web and MCP calls.

## [0.7.0] - 2026-11-24

### Added

- add the `antigravity_uses_task_mode` userConfig option, so one per-user setting turns on
  Antigravity task writes in every repository and worktree

  It defaults to `read-only`, so nothing changes for a user who sets nothing. The command reads
  `pluginConfigs` from the user and managed settings itself and feeds the value to the config
  cascade's userConfig layer, which a repository's team or personal file still overrides. An
  unreadable settings file or managed-settings directory leaves the layer empty and prints a
  notice. The option's `options` picker needs Claude Code v2.1.271 or later.

## [0.6.2] - 2026-11-24

### Fixed

- When a CLI fact command fails, `external-agents update <product>` and `external-agents models <product>` add the start of what the CLI printed (stderr first, else stdout) to the reason, as in `models: models exited 1: <excerpt>`: one line, clipped to 200 characters, with email addresses replaced by `<email>`. A failed command that printed nothing keeps the old reason.
- The `antigravity` skill's update reference says what to do when `models.txt` is absent: relay the `models:` reason, and neither confirm nor reject a configured model slug.

## [0.6.1] - 2026-11-23

### Fixed

- The shared config resolver reads the personal override (`<home>/<plugin>.local.*`) from the repository's main checkout when it runs in a linked worktree that has no personal file of its own, so personal settings no longer drop in worktrees.
- The `binary_path` refusal for a personal file tracked by git checks the file the value was read from, so a value from the main checkout is checked in the main checkout.

## [0.6.0] - 2026-11-23

### Added

- `external-agents models <product>` now includes product-level `tools`, headless `image` capability, optional per-model `context_window` when the CLI reports it, and live `breaker` state (`open`, `reason`, `reset_at`) while keeping schema version 1.
- `external-agents usage <product>` reads current plan usage remaining as a normalized 0 to 1 fraction in a single JSON object outside delegated runs, driven by each provider record (`codex app-server` `account/rateLimits/read` for Codex; `agy --output-format json -p=/usage` without `--disable-slash-commands` for Antigravity) without printing account ids, emails or plan names.

## [0.5.0] - 2026-11-22

### Added

- `external-agents run <antigravity|codex>` takes a repeatable `--add-dir <absolute dir>` on a write run, mapped to each CLI's own `--add-dir` through its provider record, so a task can write a named directory outside its workspace. It is refused with exit 2 on a read-only run, a review, a resumed Codex thread, a relative path or a directory that does not exist. The job records `add_dirs` and `fence`, and `status <job>` prints both.
- `--unsandboxed auto` opts one antigravity write run into agy's `--mode auto`; on such a run the command reads agy's log for the run and, when it shows auto mode was applied, says so instead of reporting agy's auto-mode warning as a fallback. Codex declares no opt-in, so `--unsandboxed` is refused for it.

### Changed

- An antigravity write run is fenced by default: `--mode accept-edits` with agy's terminal sandbox on, sandboxed commands allowed and no access beyond the workspace, so a command that asks to leave the sandbox is refused and recorded `blocked-by-mode`. The `antigravity` and `codex` skills tell the delegating agent to decide every extra writable directory, and for agy whether an out-of-sandbox command is needed, before the run, and to name them in the prompt.

## [0.4.2] - 2026-11-22

### Fixed

- A signed-out agy run (`authentication failed or timed out`) or a `RESOURCE_EXHAUSTED` quota error now opens the antigravity breaker, so later runs skip with one notice until `external-agents update antigravity` or the cool-down, instead of each waiting out agy's 60-second sign-in prompt.

## [0.4.1] - 2026-11-22

### Changed

- The `antigravity` and `codex` skills leave the choice of vendor, model and effort for a task to `/multi-agent:route vendors <task>`; their `routing.md` files keep only each CLI's own facts and docs pointers.

## [0.4.0] - 2026-11-22

### Added

- `external-agents models <product>` prints the installed CLI's models and effort levels as one JSON document (schema 1), naming the command each fact came from, for other plugins such as `/multi-agent:route` to read instead of this plugin's cache files. It caches per CLI version and starts no model turn; a missing CLI is `unavailable` with exit 4.

### Changed

- `external-agents update codex` also caches `codex debug models`, and reports `check: cli facts` when it fails. The model list no longer joins the help text `update` searches for config keys.

## [0.3.0] - 2026-11-22

### Added

- `run` and `review` take `--effort <level>` to override `<product>.effort` for one run; agy receives `--effort` and Codex receives `-c model_reasoning_effort=<level>`. Each job records the model and effort it ran with, and `status <job>` prints them.

### Changed

- The `antigravity` and `codex` skills still pass no model or effort by default, so each vendor's shipped default runs; the calling agent may pass `--model` or `--effort` for one run when the user names one or a heavy whole-task delegation calls for it, and names the override in its reply.

## [0.2.2] - 2026-11-22

### Fixed

- The once-a-day CLI version check no longer deletes a lock another session has just created: when the lock it found disappears before its age is read, the shared `cli-version-check.mjs` retries instead of treating it as stale.

## [0.2.1] - 2026-11-22

### Fixed

- The once-a-day CLI version check no longer runs twice when two sessions start at the same moment: the shared `cli-version-check.mjs` now reads the clock after it takes its lock ([#18063](https://github.com/melodic-software/claude-code-plugins/issues/18063)).

## [0.2.0] - 2026-11-22

### Added

- Google Antigravity (`agy`) support: a provider record, the `antigravity` keys in `<home>/external-agents.yaml`, bundled defaults (every use read-only, council member on), and the agy prerequisite with its daily latest-release check. The `/external-agents:antigravity` skill drives the `external-agents` command for agy the way `/external-agents:codex` does for Codex. Read-only runs use agy's default approval mode through a per-run settings file, so writes and commands are refused and reported as blocked. Writes are opt-in through `antigravity.uses.task.mode: write`, because agy's auto mode, whose limit is agy's sandbox plus agy's own review, has no network isolation. With no `antigravity.model` set, agy's own default model runs. Every agy run passes `--disable-slash-commands`, so a prompt starting with `/` reaches the model as text, and a review warns when the branch changes agy's `.agents/` workspace configuration.

## [0.1.0] - 2026-11-22

### Added

- The `external-agents` plugin: hands tasks and reviews to other vendors' official coding-agent CLIs through their documented headless surfaces, Codex first. This release ships the `external-agents` command (`run`, `review`, `status`, `result`, `cancel`, and `update`, which reports a CLI's version, login and latest release, caches its help per version (from stderr when a CLI prints its help there, and reported when a help command prints nothing), and checks its docs index and the config keys the runner passes), the team config schema for `<home>/external-agents.yaml`, and the Codex prerequisite with its daily latest-release check. Every run passes the mode's sandbox and never an approval bypass; a briefed review names its merge base and changed files; a run whose commands the sandbox refused is recorded `blocked-by-mode`, not `ok`; a CLI that is missing, logged out or over its usage limit is refused until its next trial time; `cancel` and the run timeout stop the whole process tree. The `/external-agents:codex` skill drives the command: it runs a Codex task or investigation as a background job, resumes a thread, reviews a branch, and reads back `status`, `result`, `cancel` and `update`, with its first reply line naming the mode the job ran in, model and effort guidance as pointers to the Codex docs, and no model passed unless one is configured. It replaces OpenAI's `codex@openai-codex` plugin.
