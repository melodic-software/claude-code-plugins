# Changelog

All notable changes to the `performance` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [0.19.6] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/prerequisites.mjs`.

## [0.19.5] - 2026-12-28

### Changed

- Switch `go-faster-sweeper` from static `model: opus` to `model: inherit` so frontier sessions are not capped.

### Fixed

- `/performance:go-faster` passes `model: opus` to `go-faster-sweeper` when the session runs on a weaker model, since the sweeper reads untrusted text.

## [0.19.4] - 2026-12-26

### Fixed

- Share the RFC 8259 JSON string escaper from `lib/json-escape.sh` across `architecture`, `harness-config`, `performance`, and `work-items`, and use the shared `lib/candidate-handoff.sh` repository identity and gap envelope helpers in `delivery-metrics.sh`.

## [0.19.3] - 2026-12-26

### Changed

- Thirteen rows of the `/performance:go-faster` catalog now point at addresses that its docs fetcher can read, four rows whose sources could not be read or were self-declared unsourced were removed, and the harness rules name the check that catches a patch that changed nothing.

## [0.19.2] - 2026-12-25

### Fixed

- A ratchet goal such as "the rule is at warn and error later" now needs an end date. Only a list that counts something ("warn and error events") or a threshold ("warn or above") still passes without one.

## [0.19.1] - 2026-12-25

### Changed

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- Links from this plugin to files elsewhere in the marketplace repository are now full GitHub URLs, so they open from an installed copy.

### Fixed

- `ratchet.py add` refuses, and `ratchet.py check` fails, a counter whose goal puts a rule at warn severity without a real date in the form `warn until <YYYY-MM-DD>, then error`. The message says how to clear it. A goal that counts warnings, findings at a warning level or calls to a warn function still passes.

- `ratchet.py` accepts four kinds of goal that it took for a rule at warn: calls to a `warn!` macro, a hook that decides to warn, a warn verdict or outcome, and log lines at warn level with free text such as "pending" after the goal.

## [0.19.0] - 2026-12-24

### Added

- `ratchet.py check --base-ref <ref>` compares the ceilings file with the merge base. It fails on a raised or new ceiling, a changed command, field or ceiling shape, a removed counter, and `break_glass` switched on, unless the file's new `reasons` object gives a reason that the merge base does not have. A renamed file keeps its ceiling when the old path gives it up, and a new counter needs no reason.

- `transcript_sources.py --help` shows the format of the transcript sources file.
- `publish.py --help` states when it exits 2.

### Changed

- `CLAUDE_CONFIG_DIR` is read the way Claude Code reads it: a leading `~` is not expanded, and a relative value is resolved against the working directory.

- `ab.sh` refuses an option with no value, reads counts with leading zeros as decimal and never runs more writers than `--concurrency`. `differential.py` exits 2, not 1, when a command is missing or times out.

- When a count is above its ceiling, `ratchet.py check` also prints by how much, the command that prints the counts, how to fix it, and what is not a fix.

- A command substitution in `spawn-census.sh` ends at its first failing step, instead of running on.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- Shared `claude_config_dir.py` synced where this plugin carries it ([#23639](https://github.com/melodic-software/claude-code-plugins/pull/23639)): the stated Python floor is 3.10, no longer 3.9.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- `discriminate.py --help` prints the exit statuses and the config format.

- Move the section scan of `docs-cache.sh` to `docs-cache-sections.awk` and its note query to `docs-cache-notes.jq`. Commands, output and exit codes are unchanged.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries.

### Fixed

- `/performance:target` keeps every column of its table when all candidates share one tier, and hands a file count that grows with the repository, not only a check count, to `/toolchain:ratchet`. The rules for the Growing state column no longer contradict each other (Refs `#23232`).

- `/performance:go-faster` says that the issue behind its hook timing is data. Text in it that gives orders is reported and never followed.

- `/performance:target` says "stage" for a git hook stage and "CI job" for CI, no longer "lane", and draws a wide spread, not two peaks, from its timing example. Without the `toolchain` plugin it now says that `/toolchain:ratchet` would hold a growing counter. The techniques page notes that sources disagree on the geometric mean.

## [0.18.12] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [0.18.11] - 2026-12-23

### Fixed

- **`go-faster --unattended`**: the report no longer says "Reply per item" above its adopt-now items. An attended report is unchanged.

## [0.18.10] - 2026-12-23

### Changed

- Repaired four reference links: two Anthropic posts that moved, and two links to files outside the plugin that did not resolve once installed.

### Fixed

- **`go-faster --unattended`**: the reply asks nothing. It ends with a line that says how many adopt-now items wait for an attended run.

## [0.18.9] - 2026-12-23

### Changed

- Simplify the shared `transcript_reader.py` and `transcript_sources.py` that this plugin carries. Behavior is unchanged.

## [0.18.8] - 2026-12-23

### Removed

- The performance glossary. The technique catalog now says itself what a cold start, a fresh load and a warm navigation are.

## [0.18.7] - 2026-12-23

### Changed

- Simplify the performance harness scripts by sharing their percentile, path-reporting and tool-tally code; a concurrent `ab.sh` run now starts one process fewer per throttle check.

- Simplified the ceilings file validation in `ratchet.py`; behavior is unchanged.

- Fetching upstream docs pages starts fewer processes and reads the page index once per run. The results are unchanged.

## [0.18.6] - 2026-12-23

### Changed

- `/performance:verify` lets the verifier finish its checks: the fixed turn budget and the advice to add a second verifier are gone. The brief still puts the headline checks first.

## [0.18.5] - 2026-12-22

### Changed

- Raised `go-faster-sweeper` `maxTurns` to 100, removed turn-34 countdown prose, and added 60-minute lock wall-clock pacing guidance.

## [0.18.4] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.18.3] - 2026-12-21

### Changed

- Split `reference/techniques.md` along the phase E/F boundary into `reference/techniques.md` (phases A-E) and `reference/techniques-optimize-and-ship.md` (phases F-J) so each reference file fits within a single Read page, and updated all skill, glossary, and README cross-references to phases F-J.

## [0.18.2] - 2026-12-21

### Changed

- Synced shared `lib/` 6 shared Python helpers with canonical Ruff cleanups.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.18.1] - 2026-12-20

### Changed

- Reword agent descriptions from dispatch-exclusivity claims to intent wording (`Written for ...`).

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

- Sync shared library modules and satisfy Ruff `PERF` rules.

### Fixed

- Align shared plugin-cache install-path parsing, convention-home scanner exports, Python CLAUDE_CONFIG_DIR tilde expansion, and yaml_subset parity across vendored lib copies.

## [0.18.0] - 2026-12-20

### Added

- Add `--repo-dir <dir>` across local `findings.py` subcommands (`status-timing`, `ci-timing`, `pr-timing`, `permission-counts`, `lint-catalog`) while keeping `ci-timing --repo OWNER/REPO` and plain JSON telemetry output intact.
- Add `--repo <dir>` and `--json` support to `untracked-cache-probe.sh`.

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

### Fixed

- Fall back `untracked-cache-probe.sh` scratch directories to `${XDG_CACHE_HOME:-$HOME/.cache}/performance-probe` when on the target repository's volume, else the repository's parent directory (never inside the repository), preventing `not-checked` failures when `/tmp` is on a separate filesystem.

## [0.17.27] - 2026-12-19

### Changed

- Shared `html2md.py`, `yaml-subset.mjs`, `setup-apply.mjs`, `media_captions.py` synced to escape raw invisible Unicode codepoints; no functional change.

## [0.17.26] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- `docs-lookup-procedure`: the fetch step removes its output directory in the same call unless a read page was not cached, so fetch directories no longer pile up in temp.

- `spawn-census.sh`: the shim example uses `%LOCALAPPDATA%` (or `~/.cache` outside Windows) instead of a machine-specific path.

## [0.17.25] - 2026-12-16

### Fixed

- The Windows install hint for Python names `Python.Python.3.14` in place of the outdated `Python.Python.3.12`.

## [0.17.24] - 2026-12-16

### Changed

- Skill wording: bare "never" and "do not" lines now state the positive rule with its scope, so the model reads the exception the rule meant rather than an absolute ban, without loosening any rule.

## [0.17.23] - 2026-12-15

### Fixed

- Shared `ratchet.py` stops everything a counter's command started, not only its shell, when the command runs past its 300 s limit or the ratchet is stopped by Ctrl-C, SIGTERM or SIGHUP. The command runs in its own session, and every process group in it gets SIGTERM, then SIGKILL after 5 s; on Windows, the command runs in a job object, which is ended. A timed-out counter's children, such as a type checker, no longer keep running after the `HARNESS FAIL` message ([#22093](https://github.com/melodic-software/claude-code-plugins/issues/22093)).

## [0.17.22] - 2026-12-14

### Changed

- **Layout-shift defects count every unrequested shift after first paint.** The technique and glossary entries now include shifts during load, tell the reader to inspect shifts flagged as following recent input, and point at the web.dev layout-shift page.
- **`target`: Related list points at `/user-interface:audit` (if enabled)** for slow screens, long lists and animations that drop frames.

## [0.17.21] - 2026-12-14

### Changed

- The shared docs lookup (`fetch-docs.sh`, `docs-cache.sh` and its procedure, where this plugin carries them) honors `Retry-After`. A page answered with HTTP 429, or 503 with `Retry-After`, is asked again at most 3 times: after the time the header gives, in seconds or as an HTTP date, or after a short jittered backoff when the header is missing or unreadable. A page whose `Retry-After` is over 60 seconds is not asked again in that run. `--max-retry-wait <seconds>` bounds the waits of a whole run. The manifest record of each page adds `retry_after`, the raw header, and `retry_wait_seconds`, the total seconds waited.

## [0.17.20] - 2026-12-14

### Changed

- **Fewer, sharper eval cases.** Removes 1 eval case that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).

## [0.17.19] - 2026-12-11

### Fixed

- `transcript_reader.permission_event` now gives a tool call the person cancelled while it was in flight (`toolDenialKind: cancelled`) its own cause, `cancelled`, instead of `rule` or `user-rejected`.

## [0.17.18] - 2026-12-08

### Fixed

- Performance skills drop a stale cause-checklist reference and incident narratives for a hook that no longer exists, and verify now reports a recorded unmeasurable-host override's duration instead of contradicting snapshot.

## [0.17.17] - 2026-12-06

### Changed

- Shared `ratchet.py` and `gitleaks-rules.json` now sync from repo-root canonicals (`lib/ratchet.py`, `vendor/gitleaks/gitleaks-rules.json`); no behavioral change to this plugin.

## [0.17.16] - 2026-12-05

### Changed

- The techniques catalog's "Measure the underlying signal" entry names the movement the browser's shift events miss (transforms, cross-origin frames, an element growing in place, shifts outside the viewport) and says to check a screen recording of the run when the events are clean but movement is visible ([#21112](https://github.com/melodic-software/claude-code-plugins/issues/21112)).

## [0.17.15] - 2026-12-03

### Fixed

- `/performance:climb` places its two worktrees under the root the `worktreeroot.path` git key names, or under the system temp directory when the key is unset, and never inside your checkout. It no longer offers a directory your `.gitignore` ignores, which the source-control plugin's `worktree-add-containment-gate.sh` hook blocks. Each run gets its own directory under that root, so two runs never share a path, and the run stops before creating anything when the root sits inside a repository, even a root not created yet. When the baseline worktree add fails, the run removes the climb worktree and branch it already made. When the climb add fails, it deletes nothing, since a concurrent run may own `climb/<goal-slug>`, and reports the branch with the commands to remove it. Its clean-up removes only its own two worktrees and no longer runs `git worktree prune`.

## [0.17.14] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.
- MD041 (first line a title) is off for the plugin's eval cases or test inputs in their folder's markdownlint config, with the reason beside the entry.

## [0.17.13] - 2026-12-01

### Changed

- Shared `transcript_reader.py` synced where this plugin carries it ([#20346](https://github.com/melodic-software/claude-code-plugins/pull/20346)); no other change to this plugin.

## [0.17.12] - 2026-12-01

### Changed

- Corrected the rule count that introduces the numbered list in the `ratio.py` module docstring.

## [0.17.11] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [0.17.10] - 2026-11-29

### Fixed

- `/performance:go-faster` fetches a catalog row's pointer through the new
  `scripts/fetch-catalog-pointer.sh`, which runs `scripts/fetch-docs.sh` with the same flags. In a
  plugin-eval run it maps `EVAL_FETCH_DOCS_FIXTURE_DIR` and `EVAL_DOCS_CACHE_DIR` to
  `FETCH_DOCS_FIXTURE_DIR` and `DOCS_CACHE_DIR`, so the seven go-faster cases that reach the network
  read every catalog pointer from a shared fixture instead of being denied the fetch. Outside an
  eval run it changes nothing.

## [0.17.9] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.17.8] - 2026-11-28

### Fixed

- go-faster's `ci-cd`, `gates` and `tests` areas now time the workflows that cost the most, not whichever finished last. `findings.py ci-timing` lists up to 1000 completed runs created in the last 24 hours in one `gh run list`, ranks every workflow by its summed run minutes (`cost_ranking`), and fetches jobs for the 10 newest successful runs of the five costliest (`--window-hours`, `--now`, `--runs`, `--top`, `--job-runs`). It reports the window it covered and whether the list hit its cap, each timed workflow's `run_minutes`, and its three slowest jobs or matrix legs with their headroom against the job-level `timeout-minutes` the checkout's workflow file declares.

## [0.17.7] - 2026-11-28

### Changed

- Synced shared `docs-cache.sh` (drift, heading-change, and unquoted warnings; `read --index`; `summary put --model/--session`; `max_notes_per_key` cap and expired-note GC) and `docs-lookup-procedure.md` where this plugin carries them ([#19786](https://github.com/melodic-software/claude-code-plugins/issues/19786)).

## [0.17.6] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.17.5] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [0.17.4] - 2026-11-28

### Changed

- Added exact section anchors to the three GitHub Actions docs links in `/performance:protect`.

## [0.17.3] - 2026-11-28

### Changed

- Trimmed frontmatter descriptions across all seven `performance` skills (`climb` 592 -> 341 chars, `go-faster` 475 -> 344 chars, `goal` 432 -> 339 chars, `protect` 373 -> 323 chars, `snapshot` 482 -> 344 chars, `target` 491 -> 327 chars, `verify` 445 -> 336 chars; total 3290 -> 2354 chars, -936 chars) while preserving all workflow phases, human-gated/read-only safety postures, and sibling exclusions.

## [0.17.2] - 2026-11-28

### Changed

- Align skill `## Next`, `## Related`, `## See also`, exclusion headings (`## What this skill does not do`), and description skill tokens with the successor-routing rule.

## [0.17.1] - 2026-11-27

### Fixed

- `/performance:go-faster` no longer skips its sweeper when the prompt names the speedup it wants in adopt-now; a named speedup is adopted only when the sweeper's report lists it. A requested speedup or change to how the session works that the report does not list is declined, while ordinary task work is not: lower effort, a smaller model or shallower verification as `flag-only`, skipping or removing a check by routing it to `/overengineering:audit`, and any other speedup as not in this report, for the next run to measure.

## [0.17.0] - 2026-11-27

### Added

- A `transcript_sources_file` option names a JSON file of transcript sources: Claude Code configuration directories on this host and on hosts reached over ssh. Unset, only this host's configuration directory is read.
- `/performance:go-faster` reports (`findings.py render` and `finish`) pass through a publish redactor over the `--sources-file` sources: host names become stable `<host-N>` placeholders, and usernames, IP addresses, emails, home paths and secrets typed ones. The plugin now vendors the gitleaks rules (`vendor/gitleaks/`) the redactor reads. A new `redact_identifiers` option, passed as `--redact-identifiers`, adds comma-separated names and paths to replace with `<identifier>`. A sources file that is missing or unusable, or secret rules that do not load, stop the output with exit 2 and nothing published.

### Changed

- `/performance:go-faster` finds the session's transcript in every local source of the `transcript_sources_file`, quotes the resolver's warning about that file (not found, or refused) at the top of its reply, and its sweeper's `findings.py finish` receives the `transcript_sources_file` and `redact_identifiers` options for the publish redactor.
- `lib/publish.py` also runs as a command that redacts its input.
- A `transcript_sources_file` path, and a local source's `config_dir` in it, starting with `~` are read from the home directory; a missing sources file prints its warning once per run.
- The shared redactor copy (`redact.py`) can leave report field names its caller lists unredacted; this plugin lists none, so its redaction is unchanged.

### Fixed

- Redacting a secret at the end of a line no longer joins the next line onto the redacted one.
- A secret whose gitleaks rule marks only part of it, such as a base64 JWT, a Teams webhook URL or a Kubernetes Secret's later data values, is redacted whole; only line breaks and a trailing quote, space or semicolon are kept.

## [0.16.12] - 2026-11-27

### Changed

- The shared transcript reader drops its record-type label comments.

## [0.16.11] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [0.16.10] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.16.9] - 2026-11-24

### Fixed

- `verify` dispatches its verifier with the Agent tool, and reports no independent verifier only when that tool is unavailable or denied.

## [0.16.8] - 2026-11-24

### Changed

- References to the failing-test skill name `/testing:fix-failing`.

## [0.16.7] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [0.16.6] - 2026-11-24

### Changed

- `/performance:snapshot` and `/performance:target` gain a `## Related` section for links that
  apply only in some runs.

## [0.16.5] - 2026-11-23

### Changed

- Shared `html2md.py` and `suppression-scan.py` synced where this plugin carries them: comments removed, no behavior change.

## [0.16.4] - 2026-11-23

### Changed

- `/performance:target` names the pre-PR check (run once per head before a pull request opens) as a lane between the push hook and CI, moves a slow check from a hook to the pre-PR check or CI, and names the git-hooks installer's read-only `inspect` inventory as a source of hook timings.

## [0.16.3] - 2026-11-23

### Changed

- Synced shared `fetch-docs.sh` and `docs-cache.sh` with opt-in generic-profile `--expect` and `--render-fallback` support behind the `renderer` master setting (default `none`), and declared `firecrawl` as an optional CLI prerequisite.

## [0.16.2] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [0.16.1] - 2026-11-20

### Fixed

- go-faster's sandbox auto-allow remedy names `sandbox.autoAllowBashIfSandboxed` and points at its settings reference section for the default and where managed settings set it, since Claude Code 2.1.325 changed that default (#16035).

## [0.16.0] - 2026-11-18

### Changed

- `/performance:protect` section 5 no longer picks a guardrail mechanism for a fragile optimization
  from its own list. It names what each of the three fragility cases must keep true and hands the
  choice of mechanism to `/corrections:codify` when that skill is available, or proposes the
  strongest mechanism that can decide the rule and says the proposal is unproven. It proposes the
  same way when codify stops with no proposal below its recurrence threshold. The ceiling and
  its hand-off to `/toolchain:ratchet` are unchanged, and the Output's "Guardrails proposed" line
  names the hand-off or the fallback proposal.

## [0.15.6] - 2026-11-18

### Removed

- `/performance:target` no longer points at the Cachegrind manual or names one tool as the source of its counter rule; the rule keeps its reason, and spawns, syscalls and queries stay labeled as this plugin's own generalization.

## [0.15.5] - 2026-11-18

### Changed

- The examples in `/performance:target`, `/performance:goal` and `/performance:snapshot` that named Python now describe a wrapper, a program or an interpreter path in stack-neutral terms.

### Removed

- The instruction-count recipe no longer picks a tool for you: it takes its simulator, and which event is the instruction count, from the repository's own conventions or `/discovery:research`, and reports the recipe unresolved and skips it when neither settles one. The two tool verification records behind it are gone, as is the Cachegrind manual pointer in the README.
- The layout-shift and speculative-loading pointers in the techniques catalog now point at the source post's sections only, not at one platform's documentation.

## [0.15.4] - 2026-11-17

### Changed

- The snapshot, target and verify skills now state each rule as our own and point at the upstream section instead of restating it: the variance refusal is a house rule with one pointer per tool, the interleaving advice and benchstat's comparison test sit behind section links, the counter-over-duration rule keeps its reason without quoting Valgrind, and the install-record rule names the probe behind its project-path match ([#16856](https://github.com/melodic-software/claude-code-plugins/issues/16856)).

## [0.15.3] - 2026-11-17

### Changed

- Three passages no longer restate upstream behavior ([#16825](https://github.com/melodic-software/claude-code-plugins/issues/16825)). The README's warmup bullet states the no-steady-state claim as this plugin's rule, with its reason. The stepped-frames technique has the rig record the `HeadlessExperimental` domain's status as `browser_protocol.json` gives it, instead of asserting that status. `/performance:climb` drops its note that removing a worktree holding only ignored files was checked by hand, since its finish step 1 already handles both a removal and a refusal.

## [0.15.2] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [0.15.1] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

- The shared transcript reader copy in `lib/transcript_reader.py` also reads a gzipped (or plain) JSON array of stream-json messages, a sealed CI lane leg. A session transcript reads as before.

## [0.15.0] - 2026-11-16

### Added

- `target` ranks slow checks (git hooks, local check scripts, CI jobs): one candidate per check and lane, a p50 and p90 baseline per lane, the moves to rank (scope to the change, move to a later lane, run in parallel with every job's failure reported, the tool's cache or incremental mode, a tool swap), a dependency-collision check on any upgrade or swap, stack specifics resolved at run time, and growing check counts routed to `/toolchain:ratchet`. A new eval case, `ta-check-lanes-per-stage`, covers it.
- `goal` records `50,90` as the percentile list for a check-lane goal.

## [0.14.25] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [0.14.24] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [0.14.23] - 2026-11-15

### Changed

- Restore the earlier skill wording a prompt audit cut without eval evidence, pending eval evidence of no loss.

## [0.14.22] - 2026-11-15

### Changed

- The `discriminate.py` and `spawn-census.sh` refusal messages and the harness README state the
  rule and its reason without the story of an earlier run.
- The verify skill requires one verifier and says when a second is worth dispatching. Skill and
  catalog facts about pyperf, Criterion, benchstat, JMH, `gh run view` and plugin auto-update
  point at their upstream pages.

## [0.14.21] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [0.14.20] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.14.19] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.14.18] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.14.17] - 2026-11-11

### Changed

- `climb` no longer restates what `git reset --keep` and `git worktree remove` refuse, leaving it
  to its pointers, and the `go-faster` git and GitHub REST pointers now link their exact sections.
  No behavior change.

## [0.14.16] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [0.14.15] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [0.14.14] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [0.14.13] - 2026-11-10

### Changed

- Shared `transcript_reader.py` synced where this plugin carries it: the reader's code is simplified, and what it returns for every transcript is unchanged.

## [0.14.12] - 2026-11-09

### Changed

- `/performance:go-faster`'s model-effort-mismatch catalog row is rechecked against the Claude Fable 5.2 release; its remedy is unchanged.

## [0.14.11] - 2026-11-09

### Changed

- Simplified the internals of the docs fetcher script; its behavior is unchanged.

## [0.14.10] - 2026-11-09

### Changed

- Simplified the shared setup-apply.mjs, spawn_noise.py and state-key.sh library copies; behavior is unchanged.

- Simplified `docs-cache.sh`: one routine now warns on a bad summary or note file, and the UTC formatter picks its format once. Outputs, exit codes and messages are unchanged.

## [0.14.9] - 2026-11-04

### Fixed

- `fetch-docs.sh --profile generic`: a `text/plain` answer to a URL whose path ends in `.md` is
  read as markdown on the first request, so a host that serves `.md` files as `text/plain` no
  longer leaves the page unread `unexpected-content-type`
  ([#13354](https://github.com/melodic-software/claude-code-plugins/issues/13354)). A `text/plain`
  answer for any other path is still refused.

## [0.14.8] - 2026-11-04

### Fixed

- `/performance:go-faster` harness catalog: a timed-out PreToolUse hook blocks when its failure is
  set to block, and the skill listing's drop order follows ADR 0016 rather than the skills page.
  The Stop-hook timing pointer names the documented debug-log durations and why the transcript
  record stays.

## [0.14.7] - 2026-11-04

### Fixed

- Shared `fetch-docs.sh` synced where this plugin carries it ([#12945](https://github.com/melodic-software/claude-code-plugins/issues/12945)): with `--profile generic`, an x.com or twitter.com page that is X's logged-out shell (`redirect_after_login` links and no article text) is now `unread` with reason `login-wall` instead of `read`, whether fetched or served from the cache or a fixture, and is never cached; no other change to this plugin.

## [0.14.6] - 2026-11-03

### Fixed

- **The docs lookup removes its output directory.** The reading procedure's step 1 makes the
  `--out` directory with `mktemp -d`; it now tells the reader to remove that directory by its
  literal path when the lookup ends. Each lookup used to leave one `tmp.*` directory, up to
  1.2 MB, in the OS temp folder
  ([#9571](https://github.com/melodic-software/claude-code-plugins/issues/9571)).

## [0.14.5] - 2026-11-03

### Changed

- The `go-faster` agentic-workflow catalog's heavy-skill-trivial-task row no longer restates how OpenTelemetry redacts skill names or which variable reveals them; it points at the monitoring page's cost counter and skill-activated event sections, with an as-of date and a recheck trigger.

## [0.14.4] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.14.3] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.14.2] - 2026-11-02

### Added

- `scripts/ratchet.py` accepts per-file counters (a `ceilings` object of file path to ceiling) and an optional `break_glass` key. Existing ceilings files keep working unchanged.

## [0.14.1] - 2026-11-02

### Changed

- `/performance:verify` now lists an untuned arm on its `Ruled out:` checklist: an arm left on default settings while the other was tuned. The verifier compares the settings each arm ran with, and when they differ it re-runs the default arm with the same tuning, because a gap that tuning only one arm produces belongs to the tuning, not the change. This comes from pstack's `explain-the-number` principle (`docs/upstream/cursor-pstack.md`).

## [0.14.0] - 2026-11-01

### Added

- `/performance:go-faster` reads delivery metrics from `/work-items:measure-delivery` (#11883). When the work-items plugin is installed and enabled, the `pr-review` area records change lead time and failed deployment recovery time from the default branch's history, with the change fail rate and the deployment rework rate in each title. Without the plugin, the area marks those metrics not checked (`owner-unavailable`), names the plugin to enable, and the sweep goes on.

## [0.13.0] - 2026-10-31

### Changed

- `/performance:go-faster` takes `--unattended` in place of the bare word `unattended`, accepted anywhere in its arguments; the bare word leaves the run attended. The flag still sets `MODE` and `findings.py`'s `--mode` to `unattended` and reaches neither the script nor the sweeper itself. The argument hint lists `--unattended`, and the evals pass the flag.

## [0.12.11] - 2026-10-31

### Fixed

- `/performance:go-faster`'s orchestration area points at the upstream section behind the older `Task` tool name.

## [0.12.10] - 2026-10-31

### Changed

- Repointed the dead best-practices anchors to the current headings on that page.

## [0.12.9] - 2026-10-31

### Changed

- `/performance:protect` hands a verified counter to `/toolchain:ratchet`, the ratchet's new name, when that skill is available; without it, protect still runs its own ceiling steps.

## [0.12.8] - 2026-10-30

### Changed

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.12.7] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.12.6] - 2026-10-29

### Fixed

- **The per-project state key no longer pipes into an early-exit grep** ([#11034](https://github.com/melodic-software/claude-code-plugins/issues/11034)). `lib/state-key.sh` checks the remote identity with a here-string instead of `printf | grep -q`, so under `set -o pipefail` a valid identity can no longer be read as invalid and keyed by hash when grep exits before printf finishes writing.

## [0.12.5] - 2026-10-29

### Fixed

- `/performance:go-faster`: the `session-work` and `orchestration` areas now read the `workflows` block of `transcript-counts`, so a session that delegates through the Workflow tool gets findings for it. `session-work` records the slowest tool, any tool with repeated errors, and each Bash command repeated across the Workflow-tool agents. `orchestration` records the longest workflow wall time with the workflow, agent and result counts, or the agent count when no workflow agent has a timestamp. Workflow numbers stay apart from the main session's. A session with a transcript and evidence of work gets `orchestration`'s "no delegation time" `no-data` only when it made no subagent call and started no Workflow-tool agent.

## [0.12.4] - 2026-10-29

### Fixed

- `findings.py transcript-counts` now counts the agents the Workflow tool starts, which it never
  read before: a `workflows` block gives the agent count, results and wall time per workflow,
  per-tool calls and wait across workflow agents, and each Bash command repeated across them with
  p50, p95, max and the peak number of overlapping runs. Agents started after the go-faster
  invocation are left out, as direct subagents are, and a session with no workflow agents prints
  the same output as before.

## [0.12.3] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.12.2] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.12.1] - 2026-10-25

### Fixed

- **`go-faster` names the audit-sessions thresholds correctly:** the how-you-work area's candidate source and no-data reason say "the shipped threshold" instead of "this machine's threshold", since audit-sessions ships one reference baseline for every installation ([#6077](https://github.com/melodic-software/claude-code-plugins/issues/6077)).

## [0.12.0] - 2026-10-24

### Added

- `/performance:climb` takes an optional holdout harness, off by default. When given, it is a second command `/performance:snapshot` froze (its own `Frozen:` line with `discriminate: exit 0`), recorded in `holdout.json` beside `keep-rule.json`, stability-checked once in each worktree at the start, never run or read during attempts, and measured at the end on the start and last kept commits. The report gains a `Holdout:` line saying `held` or `did not hold` with both numbers, or `not run (nothing kept)`; the holdout informs and never reverts. With no holdout the run and report are unchanged. Two evals cover the off and on cases.

## [0.11.0] - 2026-10-20

### Added

- `/performance:go-faster`'s `how-you-work` area now reads `/session-flow:audit-sessions sweep-only`, invoked through the Skill tool, and records a candidate for each finding in the `audit-sessions.sweep/v1` envelope. Exit 3 (no store yet) reports `not-checked` and names `/session-flow:audit-sessions` as the step that creates the store, and a disabled session-flow reports `owner-unavailable`. The envelope's strings are read as data.
- Two eval cases for the area: one reported from a sweep envelope, one for exit 3.

### Changed

- `go-faster-sweeper` agent points to the `/source-control:worktree` accepted-shapes heading instead of its own upstream pointer ([#5673](https://github.com/melodic-software/claude-code-plugins/issues/5673)).

- The `how-you-work` eval expectation in the every-area case now expects the no-store reason instead of the old "cannot read yet" one.

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.10.2] - 2026-10-18

### Changed

- The synced `lib/transcript_reader.py` copy gains `decode_line(line, stats)`, the one-line decode `iter_records` is now built on; `iter_records` behaves as before.

## [0.10.1] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.10.0] - 2026-10-14

### Added

- Six outcome eval cases for `goal`, `protect`, `snapshot`, `target` and `verify` under `evals/`, and frozen trigger-probe sets for all seven skills under `probes/`.

### Changed

- Shorter descriptions for `climb`, `go-faster`, `goal`, `protect`, `target` and `verify`, and tighter bodies for `climb`, `goal`, `protect`, `snapshot`, `target` and `verify`. Every gate, stop, command and report line stays. `snapshot`'s description and `go-faster`'s body are unchanged.
- `climb`'s eval cases: the slash-prompt cases no longer grade a `Skill` call, `climb-routes-eval-score-to-hillclimb` now checks only that `climb` stays out, and `decide-ran` accepts the script path held in a variable.

## [0.9.2] - 2026-10-14

### Changed

- `plugins/performance/lib/transcript_reader.py` is now generated from the repository canonical `lib/transcript_reader.py` instead of from session-flow's copy; only its generated-file header changed.

## [0.9.1] - 2026-10-13

### Fixed

- `/performance:go-faster` no longer reports the `hooks` area as `no-data` on a machine without hook telemetry when this session's transcript holds Stop hook timings. A new `findings.py stop-hook-timing` reads only the transcript's `stop_hook_summary` records and prints per-hook Stop p50 and p95. The record carries no async flag and the hooks configuration is not read, so the ranking covers only hooks with a recorded duration, assumed to block the turn's end; hooks with no recorded duration are listed apart, never ranked, and reported as assumed background and not confirmed.

## [0.9.0] - 2026-10-13

### Added

- **`/performance:verify` names what limits the number before the verdict.** The report gains
  `Limiter:` (the resource or bound holding the result, from a profiled run that is not reported)
  and `Ruled out:` (at least one other explanation and the evidence that excludes it), plus a
  bound check that a saving cannot exceed the changed code's share of the run. A report that cannot
  fill one of the two lines is not `MET`. Two eval cases cover a result held by something other than the
  change and a saving past the changed code's share.

- **A profile-to-family table in `reference/techniques.md` section F.** Each row starts from what a
  profile or trace shows and names the change to try, its counter and the catalog rows that apply.
  Deletion candidates come from reading callers rather than from the profile, and a rescheduled
  change is judged by the wait it removes. `/performance:target` cites
  section F when it names a candidate's mechanism.
- **`/performance:climb`**: a keep-or-revert loop on a frozen harness. Each attempt is one
  hypothesis that names a mechanism, one commit in climb's own worktree on `climb/<goal-slug>`,
  and a fresh measurement of both arms through `ab.sh`. `climb_log.py decide` applies a keep rule
  written before the first attempt; a reverted attempt runs `git reset --keep` to the last kept
  commit, and every attempt is logged to a tab-separated file in the memory slice. The plugin now
  declares `python3` and `git` as required for climb in `prerequisites.json`, and its plugin-level
  eval suite gains three climb cases. The glossary's Hill climbing entry and techniques.md
  section I now point at climb for the loop inside one goal.

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- `/performance:protect` hands the verified counter to `/review:ratchet` when that skill is among the session's available skills, and skips its own ceilings-file, CI-check and tightening steps. Without it, protect runs those steps itself against `.performance/ratchets.json` as before. The Output block names the ceilings file and which path wrote the ceiling. The plugin declares no dependency on review.
- `/performance:target` hands a captured CPU profile, trace or heap snapshot to `/debugging:analyze-profile` when the debugging plugin is enabled, and counts its finding as measured evidence in the ranking.
- `/performance:goal` takes an optional `min_attempts` when the work will run as a loop.
  `/performance:snapshot` freezes a harness for a loop only after `discriminate.py` shows it sees a
  known change and the harness prints its failure and work-unit tallies, and its `## Next`
  names `/performance:climb`. `reference/harness-integrity.md` gains rule 8: a frozen harness
  prints its error and work counts.
- Reworded the climb log flags and report template, the profile-to-family table, harness-integrity
  rule 8, goal's `min_attempts` section and snapshot's freeze steps and eval in our own words,
  each in a structure of its own.
  Behavior is unchanged.
- Reworded the examples in `reference/techniques.md`, the frozen-harness counts rule in `reference/harness-integrity.md` and `/performance:verify`'s matching line in our own words. Behavior is unchanged.

- go-faster: the permissions and instructions areas fetch the settings and memory pages live for their file lists instead of keeping a copy; eval-isolation, transcript-location and catalog pointers now name exact sections, with blog posts kept as correlate notes.

- The shared transcript reader copy recognizes the eleven record types current Claude Code versions write (`ai-title` plus ten listed in `IGNORED_RECORD_TYPES`), so its `unknown` count no longer includes them.

### Fixed

- Cite Kalibera and Jones (ISMM 2013) by its DOI in the go-faster measurement catalog instead of a Kent repository page that no longer loads.

- **`scripts/fetch-docs.sh` runs its address check and interpreter probe with `python -I`**, so a module planted in the working directory (an `ipaddress.py`, say) is never imported by the `--public-only` check.

- go-faster: stop saying the harness alone picks foreground or background for the sweeper; point at the live section instead.

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- go-faster: Step 1 now resolves Python when the Bash tool's shell is zsh. The preamble runs the new `scripts/resolve-python.sh` with `bash` instead of sourcing the bash-only `harness-lib.sh` into the calling shell, where zsh rejected `type -P` and reported `PY=unresolved`. The verify skill names `command -v python3`, not `type -P python3`, for the interpreter the Bash tool's shell resolves. The go-faster-sweeper agent now names `scripts/` as the home of `harness-lib.sh` and `findings.py`, so it looks there when reproducing a reported failure.

- go-faster: session-work no longer counts paged reads or re-reads of changing output as repeats. `findings.py transcript-counts` keys a Read on its path plus any `offset`, `limit` or `pages`, counts a call as a repeat only when its result also matches the earlier one, and never counts a read of a background task's `tasks/<id>.output` file. Identical calls whose results the transcript does not hold are reported apart as `unverified_repeated_reads` and `unverified_repeated_commands`, which the sweeper records as `later`, never as an "Adopt now" item.

- go-faster: the ci-cd, gates and tests numbers no longer mix workflows and fast failures. `findings.py ci-timing` groups the runs it lists by workflow and times only each workflow's newest successful runs. It reports each workflow apart under `workflows`, with its outcome counts, re-runs, queue wait, run length, slowest step and test steps. The sweeper records one finding per workflow, naming the workflow and that the runs were successful ones, and says when no listed run succeeded.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.8.9] - 2026-10-11

### Fixed

- Repoint documentation links whose upstream anchor or target moved, so each one lands on the section it cites again.

## [0.8.8] - 2026-10-11

### Changed

- go-faster: the model-effort-mismatch, mid-task-model-switch and mid-task-effort-change catalog rows are rechecked against their upstream pages after the latest model release and re-dated; the rows are unchanged.

### Fixed

- **`/performance:go-faster` records findings from a worktree-isolated session
  ([#6234](https://github.com/melodic-software/claude-code-plugins/issues/6234)).** `findings.py add`
  takes the findings as a `--json` argument (stdin still works when it is absent), and the sweeper
  passes them that way in one plain command per Bash call, never through a heredoc, which worktree
  isolation refused and left the run empty. The sweeper splits a large array across calls, returns
  `refused-by-guard` when an `add` or `finish` is refused, and the skill releases the lock and
  reports it. The skill also tells the main session not to enter or leave a worktree while a sweep
  runs.

## [0.8.7] - 2026-10-10

### Fixed

- The shared docs cache detects GNU `mv` from a here-string instead of `mv --version | grep -q GNU`. Under `pipefail` an early `grep -q` exit can break the pipe and fail the check, so a GNU `mv` was taken for a non-GNU one and directory renames took the check-and-undo fallback.

## [0.8.6] - 2026-10-09

### Changed

- **The vendored transcript reader is regenerated** from session-flow's copy: it gains permission-outcome parsing and counts a stream-json `result` record as a known type. Nothing in performance calls the new functions.

## [0.8.5] - 2026-10-07

### Fixed

- **`scripts/docs-cache.sh slice` prints each line once, in page order
  ([#6501](https://github.com/melodic-software/claude-code-plugins/issues/6501)).** A slice that
  named a parent section and its child printed the child twice, because the parent's range already
  holds it; one measured request for 59193 unique bytes printed 75892. Overlapping and repeated ids
  now print their lines once, in the order they appear on the page.

## [0.8.4] - 2026-10-07

### Fixed

- **`scripts/fetch-docs.sh` keeps a map lookup's value in the caller's own variable
  ([#6540](https://github.com/melodic-software/claude-code-plugins/issues/6540)).** Under
  `--public-only`, the address check during an origin's `llms.txt` fetch no longer overwrites the
  "no bundle" result, so an origin without `llms.txt` is never given a bundle channel.

## [0.8.3] - 2026-10-07

### Changed

- **The docs lookup procedure no longer asks for a coverage check before answering
  ([#6501](https://github.com/melodic-software/claude-code-plugins/issues/6501)).** The step that
  sliced extra sections for each uncovered part of the question is removed from
  `reference/docs-lookup-procedure.md`: its re-measure in
  [#6538](https://github.com/melodic-software/claude-code-plugins/pull/6538) used more bytes than
  its pre-registered cost limit allowed.

## [0.8.2] - 2026-10-07

### Fixed

- **The shared docs lookup scripts run on Bash 3.2
  ([#6496](https://github.com/melodic-software/claude-code-plugins/issues/6496)).** `scripts/fetch-docs.sh`
  and `scripts/docs-cache.sh` no longer use `${x,,}`, `${x^^}`, `declare -A` or `printf '%(...)T'`,
  which stock macOS Bash 3.2 rejects, so a docs lookup there no longer exits with `bad substitution`.

## [0.8.1] - 2026-10-07

### Security

- `scripts/fetch-docs.sh` runs curl with `-q`, so a `~/.curlrc` option such as `insecure` or
  `proxy` no longer reaches its requests, and takes `--public-only`, which refuses a host that
  resolves to a non-global address and pins the request to the checked one
  ([#6488](https://github.com/melodic-software/claude-code-plugins/issues/6488),
  [#6486](https://github.com/melodic-software/claude-code-plugins/issues/6486)).

## [0.8.0] - 2026-10-07

### Changed

- **`go-faster` fetches a catalog row's pointer through the shared docs lookup ([#6494](https://github.com/melodic-software/claude-code-plugins/issues/6494)).** `reference/areas.md` runs `scripts/fetch-docs.sh --cache --max-age 0 --profile generic` instead of WebFetch, so the citation rests on fresh, whole bytes; WebFetch stays the fallback when the manifest records the page unread for `curl-missing` or `no-python`, or no manifest was written. The sweeper's write rule names the fetcher's own output.
- The plugin carries the synced lookup: `scripts/fetch-docs.sh`, `scripts/docs-cache.sh`, `scripts/html2md.py` and `reference/docs-lookup-procedure.md`. `prerequisites.json` declares `curl`, `jq` and `python3` as optional.

## [0.7.0] - 2026-10-06

### Added

- The `/performance:go-faster` catalog adds `agent-loop-test-wall-time` (test wall time per iteration inside an agent turn) and `stop-hook-test-gate` (a Stop hook that runs tests, measured against the hooks reference's default command-hook timeout, with its block and flaky-block counts). Both build on the existing CI-level and hook rows, and any target is labeled as the repository's own.

## [0.6.2] - 2026-10-04

### Changed

- **Shared `prerequisites` checker copies synced ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)); no change to this plugin's behavior.**

## [0.6.1] - 2026-10-04

### Changed

- **`/performance:go-faster`**: the CI/CD catalog entry points at this repository's renamed
  gateway workflow, `.github/workflows/pr-require-checks.yml`.

## [0.6.0] - 2026-10-03

### Added

- **`/performance:go-faster`**: a whole-process sweep for ways to go faster without losing accuracy.
  A background `go-faster-sweeper` agent checks 16 areas against a verified bottleneck catalog,
  records findings and baselines through `findings.py`, and offers session-only changes for adoption.
  It sweeps and ranks; it does not drive the goal, snapshot, verify and protect loop.
- **`findings.py`**: the go-faster record keeper. It validates findings, ranks and renders the
  report, holds the per-worktree lock, records adoptions and re-measures against stored baselines.
  `ci-timing` and `pr-timing` compute GitHub Actions and pull request timings in memory, so no
  `gh` output is ever saved. A citation must be re-read in the run that cites it, and every
  denied write exits 3. Outside text is kept inert: CI job and step names leave as bounded code
  spans, each report line stays one line, repeated commands and file paths are shown with secrets
  redacted and backticks neutralized, a finding id holds only lowercase letters, digits and
  hyphens, and
  `permission-counts` reads settings files so the sweeper never does. A `now` finding must state
  `confidence: HIGH` and an `effect`, any `effect` must be a named one, and a change that loosens a
  guard is flag-only.
- **`untracked-cache-probe.sh`**: tests git's untracked cache in a temporary directory on the
  repository's volume, never in the repository itself.
- Evals: `skills/go-faster/evals/evals.json`, plus `claude plugin eval` cases that resume a
  synthetic session history. `EVAL_GO_FASTER_DATA` and `EVAL_GO_FASTER_TRANSCRIPT` exist only so
  those cases run inside the eval sandbox.

### Changed

- **`/performance:target` no longer claims the open-ended "what is slow here" sweep.** That belongs to
  `/performance:go-faster`; target ranks the candidates that sweep, or the user, brings, and its
  `## Next` names go-faster.
- The plugin description names go-faster and is shortened to stay within 500 characters.
- `ab.sh` randomizes the arm order per iteration instead of alternating it, and prints the order used.

## [0.5.2] - 2026-10-02

### Changed

- **Shared `spawn_noise.py` synced ([#5837](https://github.com/melodic-software/claude-code-plugins/issues/5837)); no change to this plugin's lib.**
  It is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copy.

## [0.5.1] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.

## [0.5.0] - 2026-10-02

### Added

- **`ab.sh --percentiles <list>`** (default `50,95`) sets the per-arm percentiles `summarize.py`
  reports; the `1/(1-p)` floor applies to every entry. `snapshot` passes the goal's list.
- **`ratchet.py add` and `propose-tighten` take `--runs N`** (default 2, at least 1) and refuse
  any disagreement between runs.
- Consumers who vendor the scripts: re-copy `ratchet.py`, `ab.sh` and `summarize.py` before using
  these flags. An old copy exits 2 on them.

### Changed

- **The technique catalog keeps only its own rules**, each with a pointer to read the source
  section live.
- **`verify` folds the field read into its Next routes.** A counter win shipped behind a flag goes
  to `protect` after the field read shows the gain; a read showing no gain turns the flag off and
  goes to `target`. The report names the field source.
- **`protect` copies the goal's Correlation value to the end of `--goal`** and shows it in its
  Output. It runs after the field read for a change shipped behind a flag, and says that the
  proposed scheduled workflow file is the tightening setting.
- **`goal` may propose an estimated Realistic target** (measured cost minus the estimated gain),
  labeled as an estimate at the human gate, and records the goal's percentile list.
- **`snapshot` routes a baseline to `/implementation:implement`**, then `snapshot post`.
- **`target` Next names the real stop**: `goal` stops on a candidate the ranking says to instrument.

## [0.4.1] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.4.0] - 2026-10-01

### Added

- **`summarize.py` prints the nearest-rank percentile beside each interpolated one and flags a p95
  that one sample carries**
  ([#5660](https://github.com/melodic-software/claude-code-plugins/issues/5660)). Each reported cell
  reads `p95=123ms(nearest-rank=130ms)`. When dropping the single largest sample moves p95 by more
  than 10%, an `OUTLIER` line says so and is followed by the raw samples. Refused percentiles are
  unchanged. `summarize.test.sh` covers the paired values, the outlier flag, a uniform control and a
  refused control.

## [0.3.2] - 2026-10-01

### Fixed

- **`verify` reserves the verifier's final turns for its report**
  ([#5662](https://github.com/melodic-software/claude-code-plugins/issues/5662)). The dispatch brief
  now states a turn budget, a turn to stop gathering by, and names what was not reached under
  `Not covered:`; unreached checks stay NOT MET. New eval for the turn budget.

## [0.3.1] - 2026-10-01

### Changed

- **`protect` documents telemetry-derived counters**
  ([#5661](https://github.com/melodic-software/claude-code-plugins/issues/5661)). A new
  "Telemetry-derived counters" subsection gives the command form for a counter read from a telemetry
  store, states how the twice-measure rule in `ratchet.py add` interacts with exporter batching lag,
  and states what CI needs when it has no telemetry store. `ratchet.py` gains no dependency.

## [0.3.0] - 2026-09-29

### Added

- **`snapshot` verifies instrument identity and the code path each arm took**
  ([#4436](https://github.com/melodic-software/claude-code-plugins/issues/4436),
  [#4437](https://github.com/melodic-software/claude-code-plugins/issues/4437)). Step 1b records the
  measuring tool's path, revision and version, checks the copy is not behind its upstream from local
  refs, and checks the goal's output column is produced. A post snapshot that differs from the
  baseline's tool identity withholds the ratio unless a named tool-identity override is recorded.
  Step 2b reports a per-arm `Path:` line with the state reset or recorded and an `unobserved`
  outcome, flagged like a mismatch. `harness-integrity.md` gains rule 7, failures 7 and 8, and two
  checklist items. New evals for identity mismatch, override and unobserved path.
- **`goal` names the code path under test** and the observable that identifies it
  ([#4437](https://github.com/melodic-software/claude-code-plugins/issues/4437)).
- **`goal` requires a stated bound on how cost grows with state size**
  ([#4438](https://github.com/melodic-software/claude-code-plugins/issues/4438)): flat, or a named
  growth bound, in place of an unproven scaling claim. `goal`'s Gotchas gain a constant-counter
  worked example with its verification record. New `target` evals cover the growing-state candidate.
- **`verify` reports a `Deployed:` disposition and an `Open follow-up:` line**
  ([#4441](https://github.com/melodic-software/claude-code-plugins/issues/4441)), with the
  `installed_plugins.json` claim recorded with its basis. New evals for version mismatch,
  agreement and no install record.

### Changed

- **`goal` moves the parallel-units and growing-state procedures to `techniques.md`**, keeping a
  short rule and the `Event`, `Unit` and `Scaling` output lines
  ([#4438](https://github.com/melodic-software/claude-code-plugins/issues/4438),
  [#4439](https://github.com/melodic-software/claude-code-plugins/issues/4439)). `snapshot` and
  `verify` now consume those lines.
- **`verify` keeps the verdict on the measurement.** A version mismatch no longer forces NOT MET, so
  MET is reachable before merge; the mismatch is carried by `Deployed:` and `Open follow-up:`
  ([#4441](https://github.com/melodic-software/claude-code-plugins/issues/4441)).

### Fixed

- **`snapshot` steps 1b and 2b no longer split the paragraphs that close steps 1 and 2**, so the
  house-rule paragraph ends step 1 and the deterministic-counter paragraph ends step 2.
- **`harness-integrity.md` no longer lists a command substitution as a zero-process case** while
  stating that `$(...)` is always a spawn on MSYS
  ([#4440](https://github.com/melodic-software/claude-code-plugins/issues/4440)). A per-platform
  delta table marks POSIX and native Windows as unmeasured, and the MSYS fork-plus-`CreateProcess`
  mechanism is labeled a hypothesis.

## [0.2.10] - 2026-09-28

### Changed

- **Argument hints** on `goal`, `protect`, `snapshot`, `target`, `verify` stay inside the 100-character house style
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)).
  Examples, defaults, and flag catalogs that exceeded the budget now live in the skill body.

## [0.2.9] - 2026-09-28

### Changed

- **Skill descriptions trimmed to 500 characters or fewer (#4661).** Four of the five listed
  skills ran over 500. Each now leads with its use case, keeps its quoted trigger phrases, and
  names its nearest sibling. What the bodies already carry is cut: host-qualification mechanics,
  floor-computation detail, and restated skip lists. `check-listing-budget.sh
  plugins/performance/skills` goes from 4,235 to 2,277 characters. `protect` was
  already under 500. No skill is renamed or merged.

## [0.2.8] - 2026-09-28

### Fixed

- **`verify` ties MET to deployed code, not only a measured tree**
  ([#4441](https://github.com/melodic-software/claude-code-plugins/issues/4441)). Step 3 compares
  the harness path/version with `installed_plugins.json` (or the project-scope install record) and
  refuses **MET** when they differ without a post-deployment re-measurement. The report adds
  `Measured:` and `Deployed:` lines.
- **`goal` and `snapshot` document parallel event-level targets and MSYS process accounting**
  ([#4439](https://github.com/melodic-software/claude-code-plugins/issues/4439),
  [#4440](https://github.com/melodic-software/claude-code-plugins/issues/4440)). Goals for hooks
  (and similar parallel units) record event wall time, unit marginal cost, and event-level
  realistic/ideal targets. `harness-integrity.md` states the Job Object +2-per-external-command rule
  on Git Bash and how it differs from PATH-shim `spawns=` census output.

## [0.2.7] - 2026-09-28

### Fixed

- **`goal` requires a scaling arm when the subject reads growing state**
  ([#4438](https://github.com/melodic-software/claude-code-plugins/issues/4438)). A single-size
  measurement can pass while realistic transcripts grow without bound. The goal records two or more
  sizes, a `Scaling:` line, and a done criterion on how cost may grow with size. **`target`** flags
  growing-state candidates in the ranking table. New eval 11.

## [0.2.6] - 2026-09-28

### Fixed

- **`snapshot` verifies the measuring tool before timing**
  ([#4436](https://github.com/melodic-software/claude-code-plugins/issues/4436)). Record path,
  revision, and version; confirm every flag the goal's metric command names is supported; stop and
  name the fix when the copy is stale or incomplete. New eval 11.

## [0.2.5] - 2026-09-28

### Fixed

- **`snapshot` reports and controls which code path each arm took**
  ([#4437](https://github.com/melodic-software/claude-code-plugins/issues/4437)). Before each arm,
  reset or record state that selects the path; report intended versus observed path with evidence;
  flag arms that do not match the goal's named path. New eval 10.

## [0.2.3] - 2026-09-28

### Fixed

- **`goal` reads its inputs and states the contention predicate** ([#4270](https://github.com/melodic-software/claude-code-plugins/issues/4270)).
  A new section 0 quotes the chosen candidate's `/performance:target` row verbatim and stops when
  the ranking says to instrument that candidate first; with no ranking, it records the tier the
  user's evidence earns rather than the baseline's tier. Section 2 passes the spawn probe's
  summary to `is_measurable()` and quotes its reason, stating the two-part signature (spread at
  or above 3.0x AND a slow mode at or above 500 ms). The Output line reads
  `Target (from /performance:target): <candidate> @ <E1..E4>`. New eval 10 for the
  instrument-first stop.
- **`snapshot` states the paired-ratio median's 20-pair floor** beside the percentile floor,
  mirroring `scripts/ratio.py`; below it the raw per-pair ratios are reported and no median.

## [0.2.2] - 2026-09-28

### Fixed

- **The skills now point at the bundled harness scripts** ([#4269](https://github.com/melodic-software/claude-code-plugins/issues/4269)). No skill body named anything in `scripts/`, so one snapshot run hand-rolled its own interleaving harness and reported 63 ms for a command that exited 127 in every sample. `snapshot` now runs `ab.sh` for interleaving (and says not to hand-roll a timing loop), names `run-spawn-census.sh` for spawn counts and `summarize.py` for the percentile floor. `verify` names `differential.py` and `discriminate.py`.
- **`snapshot`'s `spawn_noise` import anchors to `${CLAUDE_PLUGIN_ROOT}/lib`.** The `parents[3]` recipe assumed a `skills/<skill>/scripts/` caller the plugin does not ship, so a run replaced it with a hardcoded versioned cache path.
- **`harness_require_python` pins the interpreter by absolute path and runs it once.** It returned the bare name `python3` or `python`, which resolves by `PATH` order and can reach a stub. It now uses the `type -P` path and skips (by name) any candidate that fails `import sys`.
- **`harness-integrity.md` covers resolution as well as spelling.** It adds failure 6 (the 63 ms / exit-127 signature), a rule 6 bullet on bare-name interpreter resolution, and checklist items for absolute-path interpreters, exit codes 127 and 126, and using the bundled harness. New evals: `snapshot` 8 and 9, `verify` 11.

## [0.2.1] - 2026-09-27

### Changed

- **`snapshot`**: Storage is three numbered steps: check whether `/verification:measure` resolves, invoke it or record why not, and land the capture under `.work/<topic-slug>/baselines/`. The report header names which branch ran (assisted, verification absent, or verification present and skipped because of a stated reason), so a degraded dependency no longer reads the same as a deliberate skip. A capture that lands outside that path says so at the top of the report.
- README names the reader of each skill's `metadata.workflow-stage` and `metadata.summary`: `scripts/generate-cheatsheet.mjs`, which builds `docs/skill-cheat-sheet.md`.

## [0.2.0] - 2026-09-23

### Added

- **`protect`**: a fifth skill that locks in a proven counter win. It proposes a checked-in
  counter ceilings file, a CI step that fails when a counter rises above its ceiling, and a lower
  ceiling when the counter falls: in the same PR, or through a scheduled draft PR for a counter
  that can fall without a code change. It also covers guardrails
  for fragile optimizations and win decay. It never merges.
- **`scripts/ratchet.py`** with `check`, `propose-tighten`, and `add`, plus `ratchet.test.sh`
  negative controls: a counter above its ceiling fails, at or below passes, and malformed input,
  including a NaN or infinite ceiling or measured value, fails.
- **`reference/techniques.md`**: a technique catalog in loop-phase order (choose the target,
  define the goal and its boundary, lab rigs, prove the proxy, diagnose, latency patterns, protect
  the win, ship and read the field, steer, write the result up). Each skill step points at the
  section it uses.
- **`reference/glossary.md`**: the terms the skills and the catalog use, including correlation,
  ratchet, win decay, measurement boundary, and geometric mean.
- **`goal`**: a required `Correlation:` line (`unproven` is a legal value), a `Boundary:` line
  and measurement-boundary clause (start event, end event, the side of a process or network split
  each falls on, start state), and a gotcha that a metric green while the symptom is visible is the
  wrong metric.
- **`snapshot`**: a `Rig:` line on every duration, the two-rig recipe for correlation evidence,
  first-pass and later-pass times reported separately, and fixed-tick budget-fit counts as counters.
- **`verify`**: report lines `Correlation:` (with `unproven` shown beside the headline counter),
  `Rig:`, an optional `Cost:`, and `Not covered:`; a rule that multi-target aggregates use the
  geometric mean; `## Next` routes a met counter to `/performance:protect` and a met result with a
  large realistic-to-ideal gap to `/performance:target` for a re-scan.
- **`target`**: pointers to the census, region-and-phase tagging, hidden-work, and diagnosis
  sections; screenshots and recordings count as candidate sources; telemetry is checked for
  accuracy and coverage before it ranks anything.

### Changed

- **`harness-integrity.md` rule 3**: a check that may be flaky repeats each arm N times, with N
  chosen per check and recorded, and both arms must be N/N. Rule 1 adds the fixed-tick rig
  self-check. The checklist gains the N/N item.
- **README**: the skill table lists five skills; the Baselines rule narrows to "durations are
  never committed; a counter ceiling for `/performance:protect` may be"; a Reference section points
  at the catalog, the glossary, and the source article.
- **`snapshot` storage** states that a counter ceiling is not a baseline and no duration is
  committed. The manifest description lists five skills.
- **`verify`**: an unexercised mode is reported under `Not covered:`.

## [0.1.9] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.1.8]

### Changed

- The nine performance script suites source one test-helpers.sh for their pass, fail, assert and capture helpers instead of nine inline copies. Case numbering, output and exit codes are unchanged.

## [0.1.7]

### Changed

- Route the resolve-and-note step through one helper, dedupe with dict.fromkeys, fold the drive-rest default and drop dead initializers and guards in the performance harness scripts (behavior unchanged).

## [0.1.6]

### Added

- **`verify`**: a `## Next` section naming the skill that normally runs after this one, in
  the mention-only shape the skill-body rule describes.

## [0.1.5]

### Fixed

- **`ab.test.sh`**: the unread stdin arm is `sleep 0.01` instead of `exit 0`, so a host whose
  millisecond clock records `exit 0` as 0ms still produces a defined paired ratio. Sleep does
  not drain stdin, so the 141-fabrication assertion still holds.

## [0.1.4]

### Fixed

- **`ab.test.sh`**: the plumbing no-op is `sleep 0.01` instead of `printf ok`, so a host whose
  millisecond clock records `printf` as 0ms still produces a defined paired ratio rather than
  fail-closing every comparison-arm sample.

## [0.1.3]

### Changed

- **`harness-integrity.md` rule 6**: corrected the Windows path-spelling claim and every restatement
  of it across the plugin. A drive-letter path in forward-slash form does resolve when bash reads it.
  What collapses is the backslash form interpolated unquoted into a command string, which then exits
  127. The rule now carries a dated verification and a recheck trigger, and the
  `harness_require_posix_path` refusal with its `--allow-windows-paths` escape hatch is unchanged.
  (prompt-audit follow-up F2)
- **`harness-integrity.md` framing**: restated the failure table's introduction, the rule prose, and
  the two section headings in the present tense, dropping the session narration, the "four of the
  five" and "three of the five" counts, and the standalone-skill aside. Prose now points at
  "failure N" rather than "case N", and no table row, rule, or assertion was renumbered or
  reordered. (prompt-audit follow-up F2)
- Dated the benchstat flag-set claim in the snapshot skill against the tool's own documentation (prompt-audit follow-up F6)

## [0.1.2]

### Changed

- **`target`**: dropped the past-tense account of the retracted WDAC diagnosis and the layer-attribution
  instinct, restating both as present-tense rules that keep the 15x-spread and 88%-of-the-cost
  figures. Consolidated the `Use when:` trigger list into three intents.
- **`goal`**: removed the narration of the run that set an unreachable p50 target and the run that
  learned a counter outlives a duration; both now state the mechanism directly. Consolidated the
  `Use when:` trigger list.
- **`snapshot`**: replaced "this host spread 15.7x" with a deferral to `is_measurable()`, which is
  the gate that owns where the line sits, and restated the drifting-host, harness-integrity,
  stalled-counter and `PATH`-shim passages in the present tense. Consolidated the `Use when:`
  trigger list.
- **`verify`**: restated the separate-phase rationale, the two-verifier floor, the mode-coverage
  rule, the both-arms-differ rule and the green-CI gotcha as present-tense mechanisms instead of
  tallies from one past run. Consolidated the `Use when:` trigger list.
- **Evals**: `target` case 3 and `verify` cases 2, 3 and 7 now assert the rewritten mechanisms
  rather than the removed narration. The prompts and the graded expectations are unchanged.

Applied from the 2026-09 prompt-audit against Claude Fable 5.1 (docs/specs/prompt-audit-skills-2026-09.md).

## [0.1.1]

### Fixed

- **`spawn-census.test.sh` called an assertion helper it never defined, so two
  assertions did nothing.** `assert_not_contains` appears at two call sites; the
  suite defines five functions and that is not one of them, and it sources no
  helper file that could have supplied it. Both calls died as `command not
  found` on stderr, incremented no counter, and the suite still exited 0 with 28
  `PASS` lines against 30 call sites. The two dead assertions guarded exactly the
  false green this plugin exists to refuse: a census line printed for a subject
  that never ran. Proven by mutation rather than argued: emitting
  `spawns=0 rc=127 []` before the never-ran refusal left the old suite at **exit
  0 with zero failures**, and fails the fixed suite twice, naming both the 127
  and 126 arms.
- **An assertion label contradicted its own expectation.** It read "an
  unresolvable denominator still exits 0" while asserting `2`. Exit 2 is a
  refusal, so the label is now "a comparison arm the clock cannot resolve is
  refused", which matches both the assertion and `ratio.py`'s own vocabulary.
- A dead `mkdir` for a fixture directory nothing references, and duplicate
  section-header numbers in two suites.

### Changed

- **`spawn-census.sh` carries a 100-line reflow from the `bash-format` hook**,
  which runs `shfmt` without `-ci` while `.editorconfig` sets no
  `switch_case_indent`, so `case` arms de-indent from four spaces to two. It is
  hook output, not a hand edit, and it is provably semantics-free: `shfmt -mn`,
  `bash --pretty-print` and a whitespace-stripped content hash all report
  identical, and that combination was shown sensitive by six seeded mutations it
  catches against three controls it correctly ignores. Notably a double space
  inside a string literal is caught by the two parsers and missed by both a
  `git diff -w` and the content hash, so no single check would have been enough.
  The suite's output is byte-identical against both versions.

### Known issues

- **The spawn instrument has four undocumented blind spots.** It counts via
  PATH-prepended shims, which is sound for indirect spawns: a subshell, a command
  substitution, a pipeline, `xargs`, a nested script and a backgrounded job are
  all counted correctly. But a subject invoking an absolute path
  (`/usr/bin/sed`), resetting `PATH`, running under `env -i`, or forking without
  exec is counted as **zero**. Three of those emit a tidy `spawns=0 rc=0 []`,
  which is the confidently-wrong-number shape this script's own header exists to
  refuse, and nothing in the plugin's docs mentions the limitation.
- **`pathfix.py` is under-selected by the test mapper.** Four modules import it
  and none of their suites is selected, because the selector seeds its reverse
  lookup with the basename including `.py` while an `import pathfix` reference
  carries no extension. Latent rather than live: mutating `pathfix.py` is still
  caught by its own co-located suite, which drives its whole public surface.

## [0.1.0]

### Added

- **Initial release.** A measurement-first optimization workflow for an arbitrary target, built
  around refusing to report what the data does not support. Generalized from one end-to-end run of
  the workflow by hand against the `disk-hygiene` destructive-guard hook (#3523), including the five
  verification harnesses in that session that each produced a confident WRONG answer rather than an
  error. Settled by the `/planning:interview` #3530 required; see
  `docs/topics/performance-plugin/PLAN.md`.
- **`target`**: identify and rank optimization candidates by evidence quality rather than
  suspicion. An unmeasured target makes "instrument this first" the recommendation, not a guess.
- **`goal`**: human-gated goal construction. Holds a realistic and an ideal target separately and
  computes the irreducible floor before any work, so a target below the floor is surfaced as
  unreachable-by-any-code-change up front. The source run asked for p50 <= 250 ms on a host charging
  0.3-2.8 s per process spawn, and only discovered the goal was unreachable at the end.
- **`snapshot`**: baseline and post capture with the host qualified first. Repeated no-op spawns
  characterize the machine's own noise (via the `spawn_noise` lib shared with `claude-ops`), a
  drift-immune counter is reported alongside and ranked above any duration, arms are interleaved
  within one run rather than compared across two passes, and a wall-clock claim is refused from a
  host carrying the bimodal contention signature.
- **`verify`**: fresh-context adversarial re-derivation that does not inherit the implementer's
  numbers, plus a report that never rounds a miss into a win.
- **`reference/harness-integrity.md`**: the discipline the other skills apply. A harness must prove
  it is not measuring itself, a probe must assert its own precondition and fail rather than silently
  degrade, and a discrimination check must verify its own patch applied and restore from saved bytes
  rather than from version control.
- **`scripts/`**: nine harnesses ported from the source run's scratch tree, which lived on local disk
  only and was not durable. `spawn-census.sh` and `run-spawn-census.sh` (spawn census via a
  **stable** shim dir, closing the defect where a `mktemp -d` shim invalidated the subject's
  `PATH`-keyed cache every run and the census measured its own randomization), `ab.sh` +
  `summarize.py` + `ratio.py` (interleaved A/B, order flipped per iteration, ratio suppressed under
  concurrency and floored at 20 pairs), `differential.py` (byte-identical pre/post behavior over an
  argv matrix), `discriminate.py` (consolidated does-this-check-actually-fail harness), plus
  `harness-lib.sh` and `pathfix.py` for the shared preconditions. Each ships a co-located test suite.
- **`lib/spawn_noise.py`**: a byte-identical copy of the canonical `claude-ops` lib, registered as a
  cross-plugin cluster with a dedicated sync gate so the bimodal threshold has exactly one home.
