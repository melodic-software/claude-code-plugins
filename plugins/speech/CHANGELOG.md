# Changelog

All notable changes to the `speech` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [2.1.14] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/exec-bash.mjs`, `lib/prerequisites.mjs`.

## [2.1.13] - 2026-12-28

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/hook-enabled.sh`.

## [2.1.12] - 2026-12-26

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `scripts/test_narrate.py`.

## [2.1.11] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/exec-bash.mjs`, `lib/prerequisites-manifest.mjs`, `lib/prerequisites.mjs`.

## [2.1.10] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/hook-enabled.sh`.

## [2.1.9] - 2026-12-25

### Changed

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- Refresh synced copies and script references after moving 7 runtime reference docs from `docs/contracts/` to `lib/references/`.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- The shared hook files are copied from the current standards commit. They only restructure the code, so behavior stays the same.

- The hook launcher `exec-bash.mjs` reads the program that lists the parts of a Bash command from its own file. The hooks of this plugin behave the same.

## [2.1.8] - 2026-12-24

### Added

- `pydeps.py --help` lists the exit codes.

### Changed

- Shared `hook-json.sh` synced so medium/large or escape-dense JSON payloads route to `jq` in `hook::_fast_fields`.

- `CLAUDE_CONFIG_DIR` is read the way Claude Code reads it: a leading `~` is not expanded, and a relative value is resolved against the working directory.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- Shared `claude_config_dir.py` synced where this plugin carries it ([#23639](https://github.com/melodic-software/claude-code-plugins/pull/23639)): the stated Python floor is 3.10, no longer 3.9.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- Removed ShellCheck `disable` comments that hid no finding; nothing a user runs changed.

- `--help` of `assets.py` and `check.py` names what the script does in one full sentence. Results are the same.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries.

### Fixed

- `words.json` from a single `kokoro` or `elevenlabs` run now carries `"timing": "measured"`, as the documentation says.

## [2.1.7] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [2.1.6] - 2026-12-23

### Changed

- The hook launcher starts faster because it loads Node's crypto module only when a hook needs it.

- Hooks read their on/off option slightly faster; option names and results are unchanged.

- Share one key check, one egress-floor rule and one HTTP retry rule across the voice scripts, and load `asyncio` only for OpenAI Realtime calls. Options and output are unchanged.

## [2.1.5] - 2026-12-23

### Changed

- The README says why the `edge-tts` backend was removed.
- The docstring of the shared `media_scan.py` names the three steps the scan runs before. Behavior is unchanged.

## [2.1.4] - 2026-12-23

### Fixed

- The background Python install hook now asks Claude to tell the user when an install fails, because the user does not see an async hook's message.

## [2.1.3] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [2.1.2] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [2.1.1] - 2026-12-21

### Changed

- Synced shared `lib/` `media_scan.py`, `pydeps.py`, `redact.py` with canonical Ruff cleanups.

- Synced shared helpers (`exec-bash.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [2.1.0] - 2026-12-20

### Added

- Optional `key_wrapper` `userConfig` option accepting only a bare executable name/path or a structured JSON argv array (never a shell command string; shell metacharacters and inline shell flags are rejected, and Windows executables resolve through `PATHEXT`).
- Non-printing `--check-key` mode on `scripts/elevenlabs.py` and `scripts/narrate.py` (`openai` and `elevenlabs`), probed by `prerequisites.json` and `scripts/check.py` without printing key values.

### Changed

- Removed hardcoded `vault-exec` references from `plugins/speech/` in favor of `key_wrapper`, passed by `/speech:narrate` and `/speech:setup`.
- Documented measured (`kokoro`, `edge-tts`, `elevenlabs`) vs. estimated (`openai`, `command`) word timings and the full `pydeps.py run ... narrate.py` invocation.

- Rename internal `VAULT_SECRET` constant to `VAULT_ENTRY_NAME` in `elevenlabs.py` and synced shared `prerequisites.mjs`.

- Shared `pydeps.py` synced to preserve versioned Python executable discovery (`python3.14`, `python3.13`, `python3.12`) under `python_min`; no other change to this plugin.

### Removed

- Remove the `edge-tts` voice backend from `scripts/narrate.py`, `edge-tts` (and its transitive dependencies including `tabulate`) from `requirements.in`/`requirements.txt`, and the optional `ffmpeg` entry from `prerequisites.json`. `kokoro` remains the default offline backend, with `openai`, `elevenlabs`, and `command` intact in `--backend-chain`.

### Fixed

- Align shared plugin-cache install-path parsing, convention-home scanner exports, Python CLAUDE_CONFIG_DIR tilde expansion, and yaml_subset parity across vendored lib copies.

## [2.0.12] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- `hooks`: run the `SessionStart` `install-python-deps.sh` hook in the background (`"async": true`) so package installation does not block session startup, and add an async single-line JSON output test (#20552, #20649).

## [2.0.11] - 2026-12-19

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (its Bash command-parse seed matches the updated shared reader again); no other change to this plugin.

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- Kokoro model pins in plugin data that went unused for 7 days are removed after a completed fetch.

- `pydeps`: an install removes sibling hash-keyed Python sets unused for 7 days (a set a running session still marks as used is kept), and pip runs with `--no-cache-dir`.

## [2.0.10] - 2026-12-14

### Changed

- **`narrate`: the openai voice instructions sit in `<openai_voice_instructions>` tags**, marked as tone text for the voice, not instructions to Claude.

## [2.0.9] - 2026-12-12

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (it gains the `--skip-unless-eol-work` flag for eol-normalizer's row); no other change to this plugin.

## [2.0.8] - 2026-12-08

### Changed

- The narrate skill no longer quotes an undated per-second compute benchmark for the local kokoro model; it states only that generation runs faster than real time on a desktop CPU.

## [2.0.7] - 2026-12-06

### Changed

- Shared `gitleaks-rules.json` now syncs from repo-root canonical `vendor/gitleaks/gitleaks-rules.json`; this plugin's copy is byte-identical and nothing else in it changed.

## [2.0.6] - 2026-12-04

### Changed

- **Bump edge-tts from 7.3.1 to 7.4.2 in /plugins/speech in the pip-minor-patch group** (#21080).
  - `edge-tts` 7.3.1→7.4.2

## [2.0.5] - 2026-12-04

### Changed

- Replace the monolithic `hooks/hook-utils.sh` copy with the focused `hook-output.sh`, `hook-json.sh`, and `hook-telemetry.sh` shared modules in `hooks/install-python-deps.sh` (#20855). No runtime behavior change.

## [2.0.4] - 2026-12-03

### Changed

- The shared hook library's git command-word resolver now treats `git.exe`, `git.cmd`, a variable bound to git and any unbound expansion at the command position as git. This plugin's hooks do not call it, so their behavior is unchanged.

## [2.0.3] - 2026-12-03

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (it gains the `--skip-unless-batch-writes` flag for `PostToolBatch` rows); no other change to this plugin.

## [2.0.2] - 2026-12-02

### Changed

- On Windows the shared `exec-bash.mjs` launcher's `--bps-seed` no longer starts jq: it turns shfmt's parse into the guards' list form in node. The list is the one `hook-utils.sh`'s jq program produces, checked command by command against the guard suites' commands; a library whose jq program differs from the one ported gets no seed and parses in bash as before (#20556).

## [2.0.1] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [2.0.0] - 2026-12-01

### Removed

- **Breaking:** the hook library's `HOOK_TELEMETRY_SINK` values `@session-telemetry` and `@harness-ops` no longer
  resolve to session-telemetry's launcher, since session-telemetry is removed from the marketplace;
  like any value starting with `@`, they now skip the event. Wire a sink by its path instead.

## [1.6.3] - 2026-11-30

### Fixed

- A bare placeholder in the skill text sits in a code span (or, for an anchor, became a heading with the same slug), so it shows when the file renders instead of being read as raw HTML.

## [1.6.2] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [1.6.1] - 2026-11-30

### Fixed

- The generated options table puts bare placeholders such as `<path>` in code spans and escapes `$`, so they show when the README renders instead of being read as raw HTML or math.

## [1.6.0] - 2026-11-29

### Added

- `/speech:setup check` and the narrate prerequisite check report the openai backend's configured model as OpenAI's `/v1/models/<id>` reports it, when `OPENAI_API_KEY` is set: PASS when served with no shutdown date, WARN naming the date when one is set (or when OpenAI cannot be reached), and FAIL when OpenAI no longer serves it or its `shutdown_date` has passed, each pointing at OpenAI's deprecations page. Without a key the row is INFO and nothing is sent.

## [1.5.0] - 2026-11-29

### Changed

- The openai backend's default model is now `gpt-realtime-2.1-mini`, voiced through one Realtime API WebSocket session per call (`wss://api.openai.com/v1/realtime`), because `gpt-4o-mini-tts`, `tts-1` and `tts-1-hd` shut down on 2027-01-06 and their replacement is not served on `/v1/audio/speech`. The output files and `voice.json` keep their shape. A `tts-1*` or `gpt-4o-mini-tts*` value in `openai_model` still posts `/v1/audio/speech`.
- A Realtime call fails, and counts as a failed attempt so the chain moves on, unless the transcript of its audio holds the script's words exactly: none added, dropped or changed.
- `aiohttp`, already in the hash-locked `requirements.txt` through edge-tts, is now a direct requirement; no package version changed.
- The openai backend's default voice is now `cedar,marin`: `openai_voice` takes a comma-separated list, and the next voice is tried only when one is unavailable (a rejected or retired voice); any other failure sends the script to the next backend. `voice.json` records the voice that spoke.

## [1.4.0] - 2026-11-29

### Added

- `openai_model` (default `gpt-4o-mini-tts`), `openai_voice` (default `marin`) and `openai_instructions` (unset) options set the openai backend's model, voice and tone or pacing instructions, handed to `narrate.py` as `--openai-model`, `--openai-voice` and `--openai-instructions`. With none set the request body is unchanged, and `--voice openai:NAME` still wins over the voice option.
- `voice.json` records the `model` that voiced the run (null for a backend that names none).

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

- The shfmt-parse refusal now tells a real timeout (status 142) from a lost exit status (254) or a signal death, and names the status and elapsed ms. The verdict is unchanged.

## [1.3.4] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [1.3.3] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [1.3.2] - 2026-11-28

### Changed

- Trim `speech` skill frontmatter descriptions (`narrate` 629 -> 336, `setup` 488 -> 149; total 1117 -> 485 chars).

## [1.3.1] - 2026-11-28

### Changed

- The shared hook library's physical-path cache answers a lookup in the order its paths were primed from the next slot, and rules out an uncached path with one string match, so a plugins sync read no longer rescans the cache for every catalog entry; results are unchanged.

## [1.3.0] - 2026-11-27

### Added

- `install_python_deps_enabled` option (boolean, default `false`) in `plugin.json` and `schemas/speech.schema.json` controls the SessionStart `install-python-deps` hook across the plugin default, user layer (`CLAUDE_PLUGIN_OPTION_INSTALL_PYTHON_DEPS_ENABLED`), and repository layer (`docs/conventions/speech.yaml`) through `lib/hook-enabled.sh`.

### Changed

- The SessionStart `install-python-deps` hook now defaults to off per the hook-enablement convention because it installs packages over the network without an explicit request; running `/speech:narrate` without the packages prints the one-line install command.

## [1.2.18] - 2026-11-27

### Changed

- The shared redactor copy (`redact.py`) gains a published-output redactor for fleet identifiers; this plugin's own redaction is unchanged.
- The shared redactor copy (`redact.py`) can leave report field names its caller lists unredacted; this plugin lists none, so its redaction is unchanged.

### Fixed

- Redacting a secret at the end of a line no longer joins the next line onto the redacted one.
- A secret whose gitleaks rule marks only part of it, such as a base64 JWT, a Teams webhook URL or a Kubernetes Secret's later data values, is redacted whole; only line breaks and a trailing quote, space or semicolon are kept.

## [1.2.17] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [1.2.16] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [1.2.15] - 2026-11-25

### Fixed

- `scripts/redact.py` now redacts the whole value of a bare `sk-ant-oat02-` OAuth token, the same
  way it redacts `sk-ant-oat01-`. Claude Code 2.1.332 lets `CLAUDE_CODE_OAUTH_TOKEN` start with
  either prefix
  ([#18984](https://github.com/melodic-software/claude-code-plugins/issues/18984)).

## [1.2.14] - 2026-11-23

### Changed

- `narrate` gains a `## Related` section per the accepted skill-link table.

## [1.2.13] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [1.2.12] - 2026-11-19

### Changed

- **Bump numpy from 2.5.4 to 2.5.5 in /plugins/speech in the pip-minor-patch group across 1 directory** (#17342).
  - `numpy` 2.5.4→2.5.5

## [1.2.11] - 2026-11-19

### Changed

- The shared `hook-utils.sh`: `hook::git_untrusted_env` prints one stderr line when `GIT_CONFIG_COUNT` is not a number. This plugin's hooks do not call it.

## [1.2.10] - 2026-11-18

### Changed

- The shared `hook-utils.sh` adds `hook::git_untrusted_env`, which passes the overrides `hook::git_untrusted` uses to a child process through `GIT_CONFIG_COUNT`, appended after any pairs the caller set. Both read one override list. This plugin's hooks do not call it.

## [1.2.9] - 2026-11-18

### Security

- `hook-utils.sh`'s repository-root lookups (`hook::in_git_working_tree`, `hook::repo_root_to`) pass the overrides `hook::git_untrusted` uses, so those git calls run with the repository's `core.fsmonitor`, git hooks and pager turned off, as its ignore check already does.

## [1.2.8] - 2026-11-18

### Changed

- `reference/elevenlabs.md` no longer says what the models page lists `eleven_v4` for. It keeps the plugin's own reason for the default: a live with-timestamps call returned clean word timings, and the models pointer stays.

## [1.2.7] - 2026-11-18

### Changed

- **Bump onnxruntime from 1.31.1 to 1.32.0 in /plugins/speech in the pip-minor-patch group** (#17113).
  - `onnxruntime` 1.31.1→1.32.0

## [1.2.6] - 2026-11-18

### Security

- The shared hook::file_is_gitignored check runs git with core.fsmonitor and core.hooksPath turned off on the command line, through the new hook::git_untrusted helper, so a repository whose config names a command cannot make it run.

## [1.2.5] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [1.2.4] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

- The canonical copy of the shared `gitleaks-rules.json` moved within session-flow (to `plugins/session-flow/vendor/gitleaks/`); this plugin's copy is byte-identical and nothing else in it changed.

## [1.2.3] - 2026-11-16

### Changed

- The shared hook library resolves `HOOK_TELEMETRY_SINK=@session-telemetry`, and `@harness-ops`, to the session-telemetry launcher.

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [1.2.2] - 2026-11-14

### Changed

- `narrate.py` retries a failed edge-tts paragraph after 5, 20 and 60 seconds instead of 1, 2 and 4, so a
  Microsoft endpoint that drops requests for a few seconds recovers before the whole script falls back to the
  next backend. Other backends keep 1, 2 and 4 seconds.

## [1.2.1] - 2026-11-14

### Fixed

- voice edge-tts one paragraph per request

  A whole-script edge-tts request for a 3-minute script took 214 s and
  380 s, past the 120 s per-call timeout, so the default chain always fell
  back to kokoro. The edge-tts backend now sends one request per
  blank-line separated paragraph, each with its own timeout and retries,
  joins the audio into one narration.wav and moves each paragraph's words
  onto the whole file's timeline. A paragraph that fails discards all
  edge-tts output and hands the whole script to the next backend.

## [1.2.0] - 2026-11-14

### Added

- `narrate.py --scan-pattern <regex>` (repeatable) adds a pattern the floor refuses before any online voice; a match exits 4 as any other scan hit, and a pattern that does not compile fails the scan.

## [1.1.0] - 2026-11-14

### Added

- **`narrate.py --backend-chain`: one voice for the whole script, with fallback.** Backends `edge-tts`
  (free, default voice en-US-AndrewNeural), `kokoro`, `openai` and `elevenlabs` (paid) and `command` (a
  `{script}` `{out}` template) are tried in order; a failed call is retried after 1, 2 and 4 seconds, then the
  whole script goes to the next backend, so voices never mix; a call past its hard timeout (`--timeout`) goes to
  the next backend at once. The timeout bounds a paid call too: an `openai` socket timeout is not retried, and
  `elevenlabs` caps each request and its own rate-limit retry waits by it, so no billed request starts after it.
  `voice.json` records the backend, the voice and every attempt. Exits: 3 a paid backend without
  `--allow-paid-voice`, 4 the script failed the secret and machine-data scan (run before any online backend,
  nothing sent), 5 no backend produced audio. Without `--backend-chain`, `narrate.py` runs kokoro exactly as
  before.
- `edge-tts==7.3.1` joins the hash-locked `requirements.txt`; ffmpeg and `OPENAI_API_KEY` are listed as
  optional prerequisites.

## [1.0.18] - 2026-11-14

### Fixed

- The shared hook library's command reader now says, when shfmt rejects text a guard lifted out of the command and named with `HOOK_BPS_SPAN`, which guard refused, that shfmt's `line:col` counts from the start of that text rather than the command, and the text's first 60 characters. Its own second readings (a backtick's unescaped text, a joined here-doc body) name themselves the same way. A refusal of the command itself reads as before.

## [1.0.17] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [1.0.16] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [1.0.15] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [1.0.14] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [1.0.13] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.0.12] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.0.11] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.0.10] - 2026-11-11

### Changed

- `narrate` points at the plugin's ElevenLabs reference for pricing, model differences and the timestamps response instead of restating them.

No behavior change.

## [1.0.9] - 2026-11-10

### Changed

Internal simplification, no behavior change.

## [1.0.8] - 2026-11-09

### Changed

- Simplified the internals of the hook launcher; its behavior is unchanged.

## [1.0.7] - 2026-11-09

### Changed

- **Shared `hook-utils.sh` synced; no change to this plugin's hooks.** The builtin JSON field readers share one key-depth check, and three helpers drop redundant steps.

## [1.0.6] - 2026-11-09

### Changed

- Shared `hook-utils.sh` synced where this plugin carries it (#14227): `HOOK_TELEMETRY_SINK=@harness-ops` sends this plugin's hook telemetry to the harness-ops reference sink, and any other value starting with `@` is reserved and skipped. No other change to this plugin.

## [1.0.5] - 2026-11-06

### Changed

- The shared `exec-bash.mjs` launcher has a `--bps-seed <hook-utils.sh>` flag. On Windows it parses a Bash or PowerShell call's command once with shfmt and jq and hands the result to the script, so Git Bash does not fork the processes of that parse. The flag is inert on other platforms, and an inherited result is always dropped (#6634).

## [1.0.4] - 2026-11-06

### Changed

- Shared `hook-utils.sh` synced where this plugin carries it: an opt-in shfmt parse memo that only the guardrails Bash dispatcher turns on (#6634); no change to this plugin's behavior.

## [1.0.3] - 2026-11-05

### Changed

- The narrate and setup `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Seven of the eight legacy cases become the new cases `na-text-writes-script-then-narrates`, `na-british-male-slower`, `na-elevenlabs-quota-waits`, `na-egress-floor-no-workaround`, `su-check-bare-read-only`, `su-apply-install-model-fetch-then-check` and `su-apply-refuses-espeak`. The narrate missing-espeak case was already covered by `ck-notice-runs-own-report`. Since a run cannot render audio, the narrate cases grade the commands the skill composes. Both `evals.json` files are deleted.

## [1.0.2] - 2026-11-04

### Changed

- The shared `hook-utils.sh` reads Bash commands from `shfmt --to-json` (`hook::bash_parse_segments`
  keeps its callback and `HOOK_SEG_*` contract), and the hand-written segmenter is removed. It
  refuses the call when shfmt or jq is missing, fails, runs past 5 seconds, or rejects the text
  (an unclosed here-doc, for one, which bash runs with a warning), and the refusal names which of
  those happened, quoting shfmt's syntax error. It uses a shfmt in `~/.local/bin` when PATH has
  none. The 5-second bound is the `read -t` builtin, so a parse forks the same processes on every
  run and needs no `sleep` or `timeout` command.

## [1.0.1] - 2026-11-04

### Fixed

- The `SessionStart` row no longer fails on every new session when `node` is not on `PATH`: it runs through `lib/node-or-skip.sh` and exits 0 silently, and harness-ops' node notice tells the user.

## [1.0.0] - 2026-11-03

### Removed

- The `check` skill is gone. To check this plugin's prerequisites, run `python3 "<plugin root>/scripts/check.py" --data-dir "<plugin data>"`. `/speech:setup check` is the same report.

## [0.5.12] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

### Fixed

- The shared hook library's Bash segment parser (`hook::bash_parse_segments`) now passes each substitution in an unquoted here-doc body (`$(...)`, a backtick pair, `${...}`, `$[...]`) to its callback as segments of their own, because bash runs them. A body under a quoted delimiter is still skipped as data.

## [0.5.11] - 2026-11-02

### Changed

- The `SessionStart` hook `install-python-deps.sh` starts no process while its ready stamp holds: after a successful install with an interpreter found on PATH, `pydeps.py` writes `<data>/python/.hook-ready`, and the hook skips the interpreter probe, `cygpath` and the numpy and onnxruntime load probe until the plugin root, a candidate interpreter's resolution, that interpreter's file, `requirements.txt`, `pydeps.py` or `pydeps.json` changes, or the installed set is gone. `pydeps.py run` drops the stamp when the set is missing or a script exits non-zero, and `check` when a row fails, so the next session start probes and rebuilds ([#12258](https://github.com/melodic-software/claude-code-plugins/issues/12258)).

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

## [0.5.10] - 2026-11-02

### Changed

- The `SessionStart` node-notice row is gone (#6633): harness-ops' row reports a missing `node` for the whole fleet, once per session. Without harness-ops, no session-start notice says `node` is missing.
- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.5.9] - 2026-11-01

### Added

- Frozen description-trigger probes for `check` and `narrate` under `probes/` ([#6592](https://github.com/melodic-software/claude-code-plugins/issues/6592)).

### Changed

- The `check` and `narrate` descriptions are shorter (426 to 367 and 768 to 629 characters), keeping every quoted trigger phrase and boundary. In held-out trigger probes on Opus, `check` fired on 24 of 24 positive runs before and after, with the same 12 of 24 negative runs quiet; `narrate` fired on 17 of 24 positive runs (16 of 24 before) and stayed quiet on 24 of 24 negative runs (22 of 24 before).

## [0.5.8] - 2026-10-30

### Changed

- Shared `exec-bash.mjs` synced: `--skip-unless-marker` also skips when every `<session>.launched` it finds holds a launch token that `<session>.seen` beside it repeats. No hook in this plugin uses that flag; no other change to this plugin.

## [0.5.7] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.5.6] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.5.5] - 2026-10-30

### Changed

- **Bump onnxruntime from 1.31.0 to 1.31.1 in /plugins/speech in the pip-minor-patch group** (#11180).
  - `onnxruntime` 1.31.0→1.31.1

## [0.5.4] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.5.3] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.5.2] - 2026-10-27

### Security

- The `--skip-unless-marker` hook launcher no longer skips a monitor because of a launch-marker directory in the shared temp folder that another local user created, or a symlink in its place: off Windows that directory counts only when it is a real directory owned by the current user, as the disk-hygiene hook script already required.

## [0.5.1] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.5.0] - 2026-10-27

### Added

- The vendored `hooks/exec-bash.mjs` launcher takes `--require-verdict`, a per-row opt-in for a blocking hook row: it names a marker file in the script's `EXEC_BASH_VERDICT_FILE`, and a script that exits 0 without writing it is denied (exit 2, one stderr line), because Windows Git Bash reports a crashed bash as exit 0 with empty output. This plugin's rows do not pass the flag, so they behave as before.

## [0.4.8] - 2026-10-26

### Changed

- hook-utils: `hook::bash_parse_segments` leaves the byte span of each here-doc body it skips in `HOOK_HEREDOC_BODIES`, along with whether its delimiter was quoted, so a guard can tell a quoted body's text from the commands around it (#8949). A here-doc delimiter word now ends at `(` or `)`, as it does in bash.

## [0.4.7] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.4.6] - 2026-10-22

### Changed

- Synced the shared `exec-bash.mjs` launcher, which gains an opt-in `--fail-closed` flag. This plugin's hooks do not pass it, so their behavior is unchanged.

## [0.4.5] - 2026-10-20

### Changed

- The vendored `hook-utils.sh` comments no longer name the retired `block-hook-bypass` guard. Comment-only change; no runtime behavior changes.

### Removed

- The hook launcher no longer accepts the unused `--skip-if-all-false` flag.

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.4.4] - 2026-10-18

### Changed

- **Bump the pip-minor-patch group in /plugins/speech with 2 updates** (#7488).
  - `numpy` 2.5.3→2.5.4
  - `onnxruntime` 1.30.0→1.31.0

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [0.4.3] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.4.2] - 2026-10-13

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- **`pydeps.py` always hands over to the first supported Python.** Whatever Python starts it, it now runs under the first `python3` or `python` on PATH at 3.12 or later (on Windows, else one that `py -0p` lists), not only when the starting Python is below 3.12, so the hook and every skill run use the same install directory. With `SPEECH_PYDEPS_INTERPRETER` set, it stays on the Python that started it, which pins a version.

### Fixed

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **One install hook and `pydeps.py` across animation, speech and explainer-video.** Both are now generated copies of `lib/install-python-deps.sh` and `lib/pydeps.py`, kept in step by `scripts/sync-shared-copies.sh`, with each plugin's settings in `hooks/install-python-deps.conf` and `scripts/pydeps.json`. The explainer-video fixes reach animation and speech: the handover to a supported Python drops a foreign `PYTHONHOME`, `PYTHONPATH` and uv marker, Windows finds a python.org install through `py -0p`, a crashed handover is a one-line notice with a repair line, and `pydeps.py check` reports the install.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

### Security

- **Files in the project no longer run inside `pydeps.py`.** The version probe runs isolated (`-I`), the load probe and pip run without the working directory on the module path (`-P`), and on Windows the interpreter search skips the working directory, so a `python3.bat` or `sysconfig.py` in the project is never run. A config with no source builds passes pip `--only-binary :all:` again, so no lock line can build from source.

## [0.4.1] - 2026-10-11

### Changed

- **Shared `exec-bash.mjs` launcher synced; no change to this plugin's hooks.** The launcher gains `--run-if-any-set`, `--run-if-settings-mention`, `--skip-unless-marker` and `--marker-root`, which the autonomy and disk-hygiene Stop rows use to skip starting bash on a turn where their script would exit at once.

## [0.4.0] - 2026-10-10

### Changed

- **`/speech:check` offers the fixes.** After the report it offers each failed row's fix and runs it only on the user's yes: the Python package repair line as printed, a system install through a shown script, and the model download by asking the user to type `/speech:setup apply install-model`. An unattended run still reports and stops.

## [0.3.0] - 2026-10-10

### Added

- **The elevenlabs backend gets its key through `vault-exec`.** With `ELEVENLABS_API_KEY` unset and `vault-exec` on `PATH`, `elevenlabs.py` runs itself under `vault-exec --env ELEVENLABS_API_KEY=elevenlabs-api-key`, so the key lives only in that process. A secret `vault-exec` cannot resolve exits 2 with the remedy.
- **A content-hash cache** in the plugin data directory: a repeated identical request (text, voice, model, voice settings, output format) returns the stored audio and timings with no API call. `--no-cache` forces a new call.
- **Retries:** HTTP 429 and 5xx are retried with jittered exponential backoff, honoring `Retry-After`; 401 and 422 are not. Errors show the API's `detail.code` (or the older `detail.status`) and message.
- `words.json` from the elevenlabs backend records `request_id` and `character_cost` from the response headers, plus `voice_settings` and `cached`. `--setting NAME=VALUE` sends voice settings.
- `eleven_v4` in the `MODELS` table, confirmed on the with-timestamps endpoint by a live call.
- **Options:** `elevenlabs_model` picks the elevenlabs default model from the `MODELS` ids; `model_dir` moves the Kokoro model folder, honored by `narrate.py`, `assets.py` and `check.py`, and `check` reports which source set it (#6373).
- `reference/elevenlabs.md`: pointers to the live ElevenLabs docs.

### Changed

- **The elevenlabs default model is `eleven_v4`**, the more expressive voice; `eleven_multilingual_v2` stays selectable for a steadier delivery.
- **The cost gate states quota, not prices.** The hard-coded rates are gone. Before a call the script prints the character count against the plan's remaining quota from `GET /v1/user/subscription` and links the pricing page; `--proceed` still gates the call.

### Fixed

- An empty audio payload is a clear error, and the word-timing mapping accepts multi-character and dictionary-shaped alignment entries and `normalized_alignment`.
- A `vault-exec` that cannot start exits 2 with the remedy instead of a traceback.
- A word end in `words.json` never runs past the audio duration: the elevenlabs backend clamps it.

## [0.2.10] - 2026-10-07

### Changed

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** The shared `hook-utils.sh` copy picks up recheck triggers on its upstream records.

## [0.2.9] - 2026-10-07

### Changed

- **Test suite only; nothing shipped changes.** `test_assets.py` removes its temp dir after each test.

## [0.2.8] - 2026-10-04

### Changed

- **Shared `hook-utils.sh` synced; no change to this plugin's hooks.** Two comments no longer cite the retired statusline tee.

## [0.2.7] - 2026-10-04

### Changed

- **Python package notices go to the user only (#6225).** The SessionStart notices for a missing Python or a failed package install are shorter and no longer reach the model: `/speech:narrate` prints the repair line itself when it runs.

## [0.2.6] - 2026-10-04

### Changed

- The SessionStart node-notice rows now match `startup|resume|clear|fork`, so a compaction no longer starts them; the session and its notice latches survive a compaction, so a re-fire printed nothing (#6251).
- The shared `exec-bash.mjs` launcher copy gains the `--skip-if-all-false` and `--skip-unless-stdin-contains` flags; no row in this plugin uses them (#6252, #6253).

### Fixed

- The `pydeps.py` helper is now passed to native Python as a Windows path (#6250).

## [0.2.5] - 2026-10-04

### Changed

- **Shared `hook-utils.sh` synced ([#5924](https://github.com/melodic-software/claude-code-plugins/issues/5924)); no change to this plugin's hooks.**

## [0.2.4] - 2026-10-04

### Changed

- **Shared hook notice text ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)).** Skip notices from the shared hook helpers are never renewed: each tells the model once per agent and the user once per session, and says the notice will not repeat. A missing-tool notice no longer carries the hook's PATH; that goes to the debug log. The SessionStart notice for a missing node goes to the user only, in one shorter line.

## [0.2.3] - 2026-10-03

### Fixed

- **The `SessionStart` node-notice row no longer runs `powershell` on Linux.** It stopped at `${BASH_VERSION:+exit}`, which only bash sets; Claude Code runs hooks with `/bin/sh`, which is dash on Debian and Ubuntu (WSL included), so every session printed `powershell: not found`. The row now stops at `${PPID:+exit}`, which every POSIX shell sets.

## [0.2.2] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.2.1] - 2026-10-03

### Changed

- `scripts/speech.test.sh` declares the files it reads without naming them in a `# test-scope:` header, so CI's test selection runs it when one of them changes. Nothing the plugin runs changed.

## [0.2.0] - 2026-10-03

### Added

- **Optional elevenlabs backend for `/speech:narrate`** ([#5860](https://github.com/melodic-software/claude-code-plugins/issues/5860)).
  `scripts/elevenlabs.py` calls the ElevenLabs REST API and writes the same `narration.wav` and
  `words.json`, with word times taken from the API's per-character alignment. The key is the
  `ELEVENLABS_API_KEY` environment variable; it is never stored, printed, logged or put on a command line.
- Every call is preceded by a statement of the character count, the host and the estimated cost. A run
  without `--proceed` prints it and sends nothing; the skill shows it to the user and runs again with
  `--proceed` only after they agree.
- `SPEECH_EGRESS_FLOOR=local`, which an organization sets in managed settings, forbids the backend with a
  stated reason (exit 4). kokoro stays the default.
- `prerequisites.json` declares `ELEVENLABS_API_KEY` as an optional `env` entry, and `/speech:check` reports it
  as `INFO` when unset.

## [0.1.5] - 2026-10-03

### Changed

- **Shared `hook-utils.sh` synced ([#5838](https://github.com/melodic-software/claude-code-plugins/issues/5838)); no change to this plugin's hooks.**
  It is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copy.

## [0.1.4] - 2026-10-03

### Changed

- **SessionStart reports a missing node.** One shell-form row runs the shared node-notice, and shared `hook-utils.sh`, `prerequisites.sh`, `prerequisites.ps1` are synced ([#5843](https://github.com/melodic-software/claude-code-plugins/issues/5843)).

## [0.1.3] - 2026-10-03

### Changed

- **Shared `exec-bash.mjs` synced ([#5837](https://github.com/melodic-software/claude-code-plugins/issues/5837)); no change to this plugin's hooks.**
  It is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copy.

## [0.1.2] - 2026-10-03

### Changed

- Shared `prerequisites.mjs` synced ([#5840](https://github.com/melodic-software/claude-code-plugins/issues/5840)); no change to this plugin's lib.

## [0.1.1] - 2026-10-03

### Changed

- The shared hook library's missing-prerequisite notice says to run `/harness-ops:prerequisites` if the `harness-ops` plugin is enabled, where it said installed: an installed but disabled plugin exposes no skills, and `harness-ops` now installs disabled ([#5934](https://github.com/melodic-software/claude-code-plugins/issues/5934)).

## [0.1.0] - 2026-10-02

### Added

- `/speech:narrate` turns a script into `narration.wav` and `words.json`, a start and end time for
  every word. The kokoro backend runs Kokoro-82M through onnxruntime. The word timings come from
  the model's own per-token durations.
- `/speech:check` reports each missing prerequisite with its remedy and installs nothing.
- `/speech:setup` offers `check` and `apply install-model`. The subaction downloads the pinned
  model, tokenizer and English voices and checks each file's sha256.
- A SessionStart hook installs the hash-locked numpy and onnxruntime into the plugin data directory.
- `prerequisites.json` declares Node.js, Python 3.12 or later, and espeak-ng. espeak-ng is GPL-3.0:
  the user installs it and the plugin never ships it.
