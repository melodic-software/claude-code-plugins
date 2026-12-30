# Changelog

All notable changes to the `autonomy` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [7.0.10] - 2026-12-30

### Changed

- Inline the settled agent-run artifact attestation scope boundary in `plugins/autonomy/README.md` and remove references to the retired `docs/out-of-scope/` directory.

- The stop rule in `reference/guardrails.md` says that a stop rule recorded by the organization replaces the three built-in reasons, except that a HIGH or CRITICAL security or cost risk always stops for a person. `structural-plan-approval` now follows the stop rule like the other classes, so a plan with a HIGH or CRITICAL security or cost risk also stops for a person. Nothing else changes for an organization that recorded none.

## [7.0.9] - 2026-12-28

### Changed

- Surface wall-clock deadline budgets (`started_at`, `deadline_at`, `budget_minutes`, `max_turns`) and add non-item harness problem reporting to `reference/autonomous-pipeline-reminder.md` and `reference/runner/escalation.md`.

### Fixed

- `lib/report-harness-problem.sh` gives each report its own `obs_id`, so two runs that report the same problem both stay in the findings buffer, and writes a lane file whole or not at all, leaving no `.tmp.*` file when the write fails.
- `lib/report-harness-problem.sh` redacts credential flags (`--token <value>`, `--password <value>`, `--api-key <value>`), `Authorization: token` headers, Hugging Face, PyPI and Slack app tokens, and Slack webhook URLs.
- `lib/report-harness-problem.sh` lets only one writer hold its lock directory where neither `flock` nor perl is available and `mkdir` reports success to two racing callers, as uutils coreutils does.

## [7.0.8] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/hook-stdin.sh`.

## [7.0.7] - 2026-12-26

### Changed

- The runner escalation and seams references say that the telemetry contract defines no escalation token and that the escalation leaf adds it at build.

## [7.0.6] - 2026-12-25

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `README.md`, `reference/prerequisite-resolution.md`.

## [7.0.5] - 2026-12-25

### Changed

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- Shared `hook-test-sink.sh` synced (dropped retired `legacy conventions-home envelope schema` fallback); no behavior change.

- Shared `hook-test-sink.sh` synced after moving hook-telemetry envelope schema to `schemas/hook-telemetry/envelope.schema.json`; no runtime behavior change.

- The work-classes reference now cites the `source-control` reference that holds the C5 trust test widening, `reference/config-resolution-policy.md`.

- The shared hook files are copied from the current standards commit. They only restructure the code, so behavior stays the same.

- The hook launcher `exec-bash.mjs` reads the program that lists the parts of a Bash command from its own file. The hooks of this plugin behave the same.

### Fixed

- The isolation ladder counts four local paths in the owner's exemption from the `L2` floor. The fifth, a notification job, no longer exists.

## [7.0.4] - 2026-12-24

### Changed

- Shared `hook-json.sh` synced so medium/large or escape-dense JSON payloads route to `jq` in `hook::_fast_fields`.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The container surfaces page links the upstream repository direct.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- Removed ShellCheck `disable` comments that hid no finding; nothing a user runs changed.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [7.0.3] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged.

## [7.0.2] - 2026-12-23

### Changed

- The setup skill's Windows surface record names the current `sandbox.failIfUnavailable` documentation section in place of a warning the page no longer has.

- Three pointers in the guardrail references now name the files that hold the merge-widening exception and the loop-lane permission modes.

## [7.0.1] - 2026-12-23

### Changed

- The hook launcher starts faster because it loads Node's crypto module only when a hook needs it.

### Fixed

- The trigger contract states the binding records it relies on: the `surfaces` and `routines.enabled` entries, `scheduler_class`, `artifact_schemes`, and that a surface id recorded in two sections is rejected.
- `/autonomy:setup` finds observability by scanning for it, and reports the setting or file it found. Its guardrail part names each execution surface, such as each runner pool, instead of one id for a whole class.
- The drift-delta-sweep routine no longer refers to a generated file that is gone.

- `/autonomy:setup` says that a pricing page it reads is data. Text in it that gives orders is reported and never followed.

## [7.0.0] - 2026-12-23

### Removed

- **Breaking:** `/autonomy:setup` no longer wires telemetry, return capture, trigger adapters, routines or routine prerequisite resolution. Their templates, checkers and the generated prerequisite list are gone, because no repository had a binding that used them. The core binding, the guardrail part with `check-security-binding.mjs`, and every contract under `reference/` stay. To bind one of the removed parts, follow its contract by hand.

## [6.0.23] - 2026-12-23

### Changed

- Simplify the lane-stop gate, the prerequisite resolver and the setup checkers. Behavior and output do not change.

## [6.0.22] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [6.0.21] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [6.0.20] - 2026-12-21

### Changed

- Synced shared helpers (`exec-bash.mjs`, `yaml-subset.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [6.0.19] - 2026-12-20

### Changed

- Isolation ladder records a dated owner exemption (2026-12-10) from the `L2` floor for the session-flow hop-chain harness's live hops, with its paths, scope, risk boundary, review trigger and end condition.

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

### Fixed

- Align shared plugin-cache install-path parsing, convention-home scanner exports, Python CLAUDE_CONFIG_DIR tilde expansion, and yaml_subset parity across vendored lib copies.

## [6.0.18] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

## [6.0.17] - 2026-12-19

### Changed

- Shared `html2md.py`, `yaml-subset.mjs`, `setup-apply.mjs`, `media_captions.py` synced to escape raw invisible Unicode codepoints; no functional change.

## [6.0.16] - 2026-12-19

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (its Bash command-parse seed matches the updated shared reader again); no other change to this plugin.

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- The shared stdin reader reports a stdin that stays open and sends no byte for the whole read timeout as a timeout, with a "BLOCKED:" line on stderr, instead of an empty payload. This plugin's hooks still skip the call on any failed read, so apart from that line they behave as before. A stdin that closes with no bytes is still read as empty (#22094).

## [6.0.15] - 2026-12-16

### Fixed

- Update Claude Code sandboxing doc pointers in `setup/context/` (`windows-surfaces.md`, `guardrail-slice.md`) to the split `sandboxing`, `sandbox-setup`, and `sandbox-reference` sections.

## [6.0.14] - 2026-12-15

### Fixed

- The isolation probe's workspace host-write check writes into the VCS control plane with `git -C <workspace-mount> config --local probe.<randomized> <randomized>` instead of a shell append to `.git/config`. Guardrails' `block-no-verify` refuses that append before it runs, which left the before and after `.git/config` digests equal without the write ever reaching the mount. The probe's key name is `p` followed by random hex (`probe.p3f9c1a`), since git rejects a variable name that does not start with a letter or holds characters other than letters, digits and `-`. Before the write, the probe adds the mount to `safe.directory` in the global config of the boundary's own `HOME`, so git 2.35.2 and later do not refuse a mount owned by another uid; `-c safe.directory=` would be ignored from 2.35.2 through 2.37. The probe now fails when git is absent inside the boundary or the write does not succeed there, since a write that never landed would read as contained.

## [6.0.13] - 2026-12-12

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (it gains the `--skip-unless-eol-work` flag for eol-normalizer's row); no other change to this plugin.

## [6.0.12] - 2026-12-09

### Fixed

- The runner escalation contract treats a second or later `cap-exceeded` stop on the same work item, where the runner can see that item's earlier `runner-cap-exceeded` escalation item, as a HIGH cost risk under the guardrail stop rule, so it files human-gated on the owning lane's route; the first stop files there without the gate.

## [6.0.11] - 2026-12-09

### Fixed

- The runner escalation contract routes a `cap-exceeded` stop's `runner-cap-exceeded` item to the lane that owns the work, human-gated only under the guardrail stop rule, as a failed gate already is. `runner-needs-human` stays a kept control that always stops for a person, and the guardrail escalation contract points at the runner escalation leaf for both.

## [6.0.10] - 2026-12-09

### Fixed

- The isolation ladder names no vendor again: its host-platform rules are stated in surface classes, and the WSL and Windows-only level guidance now lives in guided setup's Windows surface records.

## [6.0.9] - 2026-12-08

### Fixed

- Autonomy setup and runner references now agree with their owning contracts: setup persists inferred conventions only after the operator confirms, the runner's `escalated` state files the escalation item and leaves its outcome, route, human gate and severity to the escalation leaf, and the stale stamps and overclaims about the security binding, schedule registration, promotion and L2 containers are gone.

## [6.0.8] - 2026-12-04

### Fixed

- The setup skill names the sandcastle upstream record by its marketplace path instead of a relative link that is dead in an installed copy.

## [6.0.7] - 2026-12-04

### Changed

- Sync `hooks/hook-stdin.sh` to restore `readonly HOOK_STDIN_READ_TIMEOUT_MIN_MICROS=10` after removing `lib/hook-utils.sh` coexistence (#20855).

## [6.0.6] - 2026-12-04

### Changed

- Replace the monolithic `hooks/hook-utils.sh` copy with the focused `hook-git.sh`, `hook-json.sh`, `hook-output.sh`, `hook-stdin.sh`, and `hook-telemetry.sh` shared modules in `hooks/lane-stop-gate.sh` (#20855). No runtime behavior change.

## [6.0.5] - 2026-12-03

### Changed

- The shared hook library's git command-word resolver now treats `git.exe`, `git.cmd`, a variable bound to git and any unbound expansion at the command position as git. This plugin's hooks do not call it, so their behavior is unchanged.

## [6.0.4] - 2026-12-03

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (it gains the `--skip-unless-batch-writes` flag for `PostToolBatch` rows); no other change to this plugin.

## [6.0.3] - 2026-12-02

### Changed

- On Windows the shared `exec-bash.mjs` launcher's `--bps-seed` no longer starts jq: it turns shfmt's parse into the guards' list form in node. The list is the one `hook-utils.sh`'s jq program produces, checked command by command against the guard suites' commands; a library whose jq program differs from the one ported gets no seed and parses in bash as before (#20556).

## [6.0.2] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.
- Removed an autonomy setup test fixture no test read.

## [6.0.1] - 2026-12-02

### Changed

- The admission policy states that a repo-local surface may only tighten admission, such as turning back on a hold that guards against the consumer's own actors, and never lifts a hold on untrusted provenance or an outside actor's content.

## [6.0.0] - 2026-12-01

### Removed

- **Breaking:** the hook library's `HOOK_TELEMETRY_SINK` values `@session-telemetry` and `@harness-ops` no longer
  resolve to session-telemetry's launcher, since session-telemetry is removed from the marketplace;
  like any value starting with `@`, they now skip the event. Wire a sink by its path instead.

## [5.2.23] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

- The shfmt-parse refusal now tells a real timeout (status 142) from a lost exit status (254) or a signal death, and names the status and elapsed ms. The verdict is unchanged.

## [5.2.22] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [5.2.21] - 2026-11-28

### Changed

- The shared hook library's physical-path cache answers a lookup in the order its paths were primed from the next slot, and rules out an uncached path with one string match, so a plugins sync read no longer rescans the cache for every catalog entry; results are unchanged.

## [5.2.20] - 2026-11-28

### Changed

- Trimmed `/autonomy:setup` user-invoked frontmatter description (511 -> 138 chars) to a one-line summary without trigger phrasing.

### Fixed

- Updated the retired `code.claude.com/docs/en/slack#access-and-permissions` pointer in `trigger-adapters.md` to link the live Slack retirement page and Claude Tag migration guide.

## [5.2.19] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [5.2.18] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [5.2.17] - 2026-11-26

### Changed

- **The `drift-delta-sweep` routine runs three checks.** Its definition and the routines catalog
  call the instruction-placement delta, the enforcement-surface delta and the repository drift
  audit "checks", since "lane" now means only a worker that serves one pipeline stage. What the
  sweep runs is unchanged.

## [5.2.16] - 2026-11-24

### Changed

- The README describes the trigger-dispatch contract's stamping as work-class stamping from the
  security surface's classification rules, matching `reference/trigger-dispatch.md`.

## [5.2.15] - 2026-11-23

### Changed

- add a `## Next` section to `/autonomy:setup`: `check` after `apply`, then the work loop

## [5.2.14] - 2026-11-22

### Changed

- The toolchain prerequisite probe reads ecosystem records from `docs/conventions/ecosystems/`, else the legacy `.claude/ecosystems/`, and names the directory it read in its provenance, plus each legacy file a same-named `docs/conventions/ecosystems/` file shadows.

## [5.2.13] - 2026-11-22

### Changed

- **The lane-stop-gate arm record now lasts 31 days, up from 7.** Before this change, a lane that ran past day 7 lost its arm record, and every later stop went through without the gate. One constant, `GATE_ARM_TTL_DAYS` in `hooks/lane-stop-gate-lib.sh`, now sets the lifetime for both the gate's TTL check and the arm helper's cleanup sweep, so the two can no longer drift apart (#17834).

## [5.2.12] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [5.2.11] - 2026-11-21

### Fixed

- setup's Windows surfaces record now matches Claude Code 2.1.328: when the sandbox cannot start
  and `sandbox.failIfUnavailable` is not `true`, the next sandboxed Bash command is refused with a
  message that the sandbox is off for the session. The record used to say commands run
  unsandboxed. Setup still records no boundary there (#17915).

## [5.2.10] - 2026-11-20

### Fixed

- setup's Windows surfaces record reads what `sandbox.failIfUnavailable` does at startup, locally and in Anthropic-hosted sessions, from its settings reference section instead of restating it, after Claude Code 2.1.325 added a hosted-session exception (#16035).

## [5.2.9] - 2026-11-20

### Added

- `/autonomy:setup`'s guardrail slice now has a study of a container as the `L2` substrate for local lanes (`skills/setup/context/container-surfaces.md`), read at its detect step for a container candidate. It measures the reference dev container against each `L2` clause and finds four gaps: egress open past the allowlist on ports 22 and 53 and to the host subnet, a read-write workspace bind, lane tokens readable inside, and a container definition the lane can edit. It lists the acceptance tests any container picked must pass, drawn from the sandcastle upstream record's rows. It picks no instance.

## [5.2.8] - 2026-11-19

### Changed

- The shared `hook-utils.sh`: `hook::git_untrusted_env` prints one stderr line when `GIT_CONFIG_COUNT` is not a number. This plugin's hooks do not call it.

## [5.2.7] - 2026-11-18

### Changed

- The shared `hook-utils.sh` adds `hook::git_untrusted_env`, which passes the overrides `hook::git_untrusted` uses to a child process through `GIT_CONFIG_COUNT`, appended after any pairs the caller set. Both read one override list. This plugin's hooks do not call it.

## [5.2.6] - 2026-11-18

### Changed

- **Owner exemptions for local lanes in the isolation ladder.** `reference/guardrails/isolation-ladder.md` says what an owner exemption from the `L2` floor for local lanes records (paths, grant date, end condition, what stays required), that the floor applies again when it ends, and that the `L2` level, the unattended floor, the CI-lane section and the fail-closed rule each exempt a covered local path only while its exemption holds. It also states this marketplace's exemption: granted by the owner on 2026-11-18 for five local paths, ending when the repository has no open issues and no open pull requests.

## [5.2.5] - 2026-11-18

### Security

- `hook-utils.sh`'s repository-root lookups and `lane-stop-gate.sh`'s branch read pass the overrides `hook::git_untrusted` uses, so those calls run with the repository's `core.fsmonitor`, git hooks and pager turned off, as the ignore check already does.

## [5.2.4] - 2026-11-18

### Security

- The shared hook::file_is_gitignored check runs git with core.fsmonitor and core.hooksPath turned off on the command line, through the new hook::git_untrusted helper, so a repository whose config names a command cannot make it run.

## [5.2.3] - 2026-11-18

### Changed

- `reference/routines.md`, the `setup` skill and its trigger-adapters template no longer restate upstream behavior: what a cloud session loads from a repository's settings, which skills reach a cloud run, which settings scopes supply plugin options, and how a repository role maps to the permission value the label kick checks. Each passage now states this plugin's rule with its reason and points at the upstream section; the dated cloud-session record in `routines.md` is replaced by that pointer (#16844).

## [5.2.2] - 2026-11-17

### Added

- The routines catalog has a `formal-verification-upkeep` row: a report, a work item and one pull request confined to the formal-area folder and the paths its sync file lists, deferred until a consumer records repeated manual runs of `/formal-verification:specify refresh`. A class parameter states how it differs from `formal-logic-modeling`.

## [5.2.1] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [5.2.0] - 2026-11-17

### Added

- **Pipeline slots in `autonomy:setup`.** Discovery gains a fourth step for the four slots an autonomous agent pipeline needs: runner, git host, ticket tracker and observability. Each slot reads the discovery that already owns it (substrate, role homes, the work-items tracker binding, the telemetry slice), lists option classes with no preference, and hands wiring to that owner. A new `context/pipeline-slots.md` holds the table, the option classes and a live price-research step: prices are fetched from the vendor's page at run time and shown, cited, in the reply only, never stored. Two evals cover the slot flow and the price rule.
- **WSL and local-lane rungs in the isolation ladder.** `reference/guardrails/isolation-ladder.md` records that default WSL adds no isolation (`L0`), WSL2 with the per-command sandbox is `L1`, what `/etc/wsl.conf` interop and automount keys narrow without raising a level, local lanes as unattended with no exemption yet (a known gap), and guidance for a machine where only Windows is allowed.

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [5.1.0] - 2026-11-16

### Added

- **A `whole-map-live-verification` routine class.** `reference/routines.md` lists it under Code quality / knowledge (`AGT`, `R + WI`, `repo`, `C1`) with status `join: proven recurring manual pattern`. Its Class parameters bullet says the pass is `/testing:run-e2e map`, starts by hand, and takes any cadence the consumer picks. No leaf under `routines/` is written until a consumer records a manual run.

## [5.0.18] - 2026-11-16

### Changed

- The isolation ladder's credential condition for CI lanes no longer says the token is revoked
  when the job ends: the job revokes it where it can, and the one-hour expiry is the bound.

## [5.0.17] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

- The shared hook library resolves `HOOK_TELEMETRY_SINK=@session-telemetry`, and `@harness-ops`, to the session-telemetry launcher.

## [5.0.16] - 2026-11-16

### Changed

- The drift delta sweep records a lane as not run when its plugin is not enabled, and its report names enabling the plugin as the remedy, after installing it when it is not installed.

## [5.0.15] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [5.0.14] - 2026-11-15

### Changed

- Remove history, provenance and migration-relative wording and as-of dates on plain pointers from skill and reference text, lower-case emphasis markers, and correct stale facts.

## [5.0.13] - 2026-11-15

### Changed

- Restore the earlier skill wording a prompt audit cut without eval evidence, pending eval evidence of no loss.

## [5.0.12] - 2026-11-15

### Changed

- Reference docs and the setup skill drop capital-letter emphasis, issue numbers, version labels
  and dated edit notes; the pipeline reminder's clause count reads eight.
- The cloud-session provenance record binds committed skills only, since the cloud environments
  page says a cloud session does not install repository-enabled plugins, and the schedule
  trigger's limits point at GitHub's schedule docs instead of restating them.

## [5.0.11] - 2026-11-15

### Changed

- The recheck trigger for the rule that no agent estimates the two human-attested fields is an
  eval in the repository showing a model's estimates match human-attested bands. A model release
  that claims calibrated estimates no longer fires it.

## [5.0.10] - 2026-11-15

### Changed

- `reference/return-accounting.md` states the never-estimate constraint's recheck trigger as an
  observable event: a model release whose notes or docs claim calibrated effort estimates, or an
  eval in this repository showing a model's estimates match human-attested effort bands. The
  setup eval's expected output follows it. The constraint itself is unchanged.

## [5.0.9] - 2026-11-15

### Changed

- The guardrail and routine references call the C1 to C5 classes work classes, the glossary's term, in place of risk classes.

## [5.0.8] - 2026-11-14

### Fixed

- The shared hook library's command reader now says, when shfmt rejects text a guard lifted out of the command and named with `HOOK_BPS_SPAN`, which guard refused, that shfmt's `line:col` counts from the start of that text rather than the command, and the text's first 60 characters. Its own second readings (a backtick's unescaped text, a joined here-doc body) name themselves the same way. A refusal of the command itself reads as before.

## [5.0.7] - 2026-11-13

### Changed

- References to the rate-limit windows plugin use its new name, rate-limits: the `/rate-limits:setup` command, the `mcp__rate-limits__status` tool and the `~/.claude/rate-limits/` directory.

## [5.0.6] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [5.0.5] - 2026-11-13

### Changed

- References to the context-window plugin use its new name, context-usage: the `/context-usage` commands, the `mcp__context-usage__status` tool and the `~/.claude/context-usage/` directory.

## [5.0.4] - 2026-11-12

### Changed

- Corrected in place: the released entries [0.11.7] now name the spell-check plugin `spelling`, its current name.

## [5.0.3] - 2026-11-12

### Changed

- Internal restructuring, no behavior change.

## [5.0.2] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [5.0.1] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [5.0.0] - 2026-11-12

### Changed

- The prerequisite-resolution reference and the backlog-readiness, duplicate-detection, issue-triage and pr-queue-tending routines name only the YAML binding.

### Removed

- The prerequisite resolver (`skills/setup/scripts/resolve-prerequisites.mjs`) no longer reads a repo-root `.work-item-tracker.json`. The tracker need is present only when `docs/conventions/work-items.yaml` sets a `tracker` mapping; otherwise it is absent, and routines that need the tracker resolve `unsupported`. The absent detail names `/work-items:setup apply` as the fix, and names the JSON file when one is present.

## [4.1.24] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [4.1.23] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [4.1.22] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [4.1.21] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [4.1.20] - 2026-11-11

### Changed

- The `setup` skill's trigger adapters no longer restate GitHub, routines and Slack
  documentation: each keeps the skill's own trigger rule and links the exact upstream sections to
  read live, with an as-of date and a recheck trigger naming what would make the rule wrong. No
  behavior change.

## [4.1.19] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [4.1.18] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [4.1.17] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [4.1.16] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

## [4.1.15] - 2026-11-09

### Changed

- The autonomous-pipeline reminder now says the repository's Worker and Merge lane prompts carry its recovery clause, deliberate-block sentence included, alongside the end-of-turn clause.

## [4.1.14] - 2026-11-09

### Changed

- The autonomous-pipeline reminder adds a clause that stops recovery at anything put in the run's way on purpose (a protected path, a refused permission, a safety control): the run does not route around it, reports what blocked it, and reaches the goal by another permitted path. The README cites the Claude Fable 5.2 guide section it rests on.

## [4.1.13] - 2026-11-09

### Changed

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

- Internal simplification of the shared hook test sink helper, no behavior change.

- Simplified the internals of the hook launcher; its behavior is unchanged.

## [4.1.12] - 2026-11-09

### Changed

- **Shared `hook-utils.sh` synced; no change to this plugin's hooks.** The builtin JSON field readers share one key-depth check, and three helpers drop redundant steps.

## [4.1.11] - 2026-11-09

### Changed

- The work-classes guardrail no longer says the trust hold reads a legacy label name.

## [4.1.10] - 2026-11-09

### Changed

- Shared `hook-utils.sh` synced where this plugin carries it (#14227): `HOOK_TELEMETRY_SINK=@harness-ops` sends this plugin's hook telemetry to the harness-ops reference sink, and any other value starting with `@` is reserved and skipped. No other change to this plugin.

## [4.1.9] - 2026-11-06

### Fixed

- The setup resolver's tracker probe reads the binding from the `tracker` mapping of `docs/conventions/work-items.yaml` first, and the legacy `.work-item-tracker.json` only when that file binds none, so a repository `/work-items:setup` migrated is no longer reported as having no tracker. The plugin now ships its own copy of the repository's YAML subset parser for that read.

## [4.1.8] - 2026-11-06

### Changed

- The shared `exec-bash.mjs` launcher has a `--bps-seed <hook-utils.sh>` flag. On Windows it parses a Bash or PowerShell call's command once with shfmt and jq and hands the result to the script, so Git Bash does not fork the processes of that parse. The flag is inert on other platforms, and an inherited result is always dropped (#6634).

## [4.1.7] - 2026-11-06

### Changed

- Shared `hook-utils.sh` synced where this plugin carries it: an opt-in shfmt parse memo that only the guardrails Bash dispatcher turns on (#6634); no change to this plugin's behavior.

## [4.1.6] - 2026-11-05

### Changed

- name provenance: untrusted in the merge gate's trust hold

  The work-classes reference names `provenance: untrusted` as the label
  the unattended merge gate holds, and notes that it reads the legacy
  name too.

## [4.1.5] - 2026-11-05

### Changed

- name `provenance: untrusted` as the label the merge trust hold reads

  The work-classes guardrail now names `provenance: untrusted`, the
  label that marks C5 untrusted provenance, in place of the legacy
  `work-class:` name.

## [4.1.4] - 2026-11-04

### Changed

- Prose uses the vocabulary the planning chain settled on (scope, fallback chain, personal override, the Brief), and names the file or setting it means.

## [4.1.3] - 2026-11-04

### Changed

- The README, the binding-seam reference, `setup` and its evals now call the binding ladder's
  untracked `binding.local.json` layer the personal override, the marketplace's name for it
  (#13192). The skill's behavior is unchanged. The setup check eval case is renamed
  `su-check-reports-personal-override`, and its layer grader now accepts "personal override" in
  place of the old word, beside "local" and `binding.local.json`.

## [4.1.2] - 2026-11-04

### Added

- A new test checks each escalation event class in `guardrails.md` against the stop rule. `gate-failure`, `verification-divergence`, `admission-rejection` and `demotion` stop for a person only under the stop rule. `structural-plan-approval` stops only on an intent or primary-design change, and `untrusted-provenance` always stops. The test also checks that `check-security-binding.mjs` requires a route for every class, and that `merge_policy.C5` (untrusted-provenance work) stays `human`.

## [4.1.1] - 2026-11-04

### Changed

- The shared `hook-utils.sh` reads Bash commands from `shfmt --to-json` (`hook::bash_parse_segments`
  keeps its callback and `HOOK_SEG_*` contract), and the hand-written segmenter is removed. It
  refuses the call when shfmt or jq is missing, fails, runs past 5 seconds, or rejects the text
  (an unclosed here-doc, for one, which bash runs with a warning), and the refusal names which of
  those happened, quoting shfmt's syntax error. It uses a shfmt in `~/.local/bin` when PATH has
  none. The 5-second bound is the `read -t` builtin, so a parse forks the same processes on every
  run and needs no `sleep` or `timeout` command.

## [4.1.0] - 2026-11-04

### Changed

- **Escalation routes to the owning lane unless the stop rule applies.** The guardrail escalation
  contract (`reference/guardrails.md#escalation`) adds a "Stops for a person" column and a stop
  rule: `gate-failure`, `verification-divergence` and `demotion` go to the lane that owns the
  follow-up, an `admission-rejection` stays final on the audit trail, and each stops for a person
  only for an intent or vision change, a finding that alters intent or the primary design, or a
  HIGH or CRITICAL security or cost risk. `structural-plan-approval` stops only when the plan
  changes intent or the primary design, and `untrusted-provenance` still always stops. The
  matrix's escalation cells, the unanimity rule (here and in `guardrails/verification-topology.md`)
  and the runner's `gate-failed` outcome (`runner/escalation.md`) no longer send a dissent or
  failed gate to the human gate by default. An item on a lane's route that no lane claims within
  the staleness window re-escalates once to intake, one severity level up, so a stopped lane
  cannot hold it unseen. The binding schema is unchanged (#11024).

## [4.0.3] - 2026-11-03

### Fixed

- **The trigger-adapters template states the drain's admission labeler check correctly.** The drain reads who last applied the autonomous-eligible role label only, never a `work-class:` label (#12748).

## [4.0.2] - 2026-11-03

### Changed

- **README, prerequisite resolution, setup:** passages that restated Claude Code behavior (the `/goal` evaluator, the `pluginConfigs` shape, how an option value reaches a hook, project MCP server approval settings, and the telemetry variables and export path) now keep only this plugin's decision and point at the live docs section, with an as-of date and a recheck trigger.

## [4.0.1] - 2026-11-03

### Changed

- Sorted the setup scripts' node: imports and collapsed a wrapped ternary in check-prerequisite-resolution.mjs; no behavior change.

## [4.0.0] - 2026-11-03

### Removed

- The `check` skill is gone. To check this plugin's prerequisites, run `node "<plugin root>/lib/prerequisites.mjs" check "<plugin root>"`, the command the hook notices already print.

## [3.1.3] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

### Fixed

- The shared hook library's Bash segment parser (`hook::bash_parse_segments`) now passes each substitution in an unquoted here-doc body (`$(...)`, a backtick pair, `${...}`, `$[...]`) to its callback as segments of their own, because bash runs them. A body under a quoted delimiter is still skipped as data.

## [3.1.2] - 2026-11-02

### Fixed

- `check-security-binding.mjs` evaluation mode now counts a contrary event in a cell's promotion epoch when its `discovered` time is at or after the cell's `ratified_at`, even if its `at` is earlier. Before, an event with a backdated `at`, such as a revert's committer date, was dropped as pre-epoch. An event with no `discovered` is still assigned by its `at`. An event dated before `ratified_at` whose `discovered` does not parse now counts as contrary, so the check fails closed.

## [3.1.1] - 2026-11-02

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

## [3.1.0] - 2026-11-02

### Changed

- A demoted promotion cell is promoted again from run evidence, with no person ratifying it again and no binding update. `check-security-binding.mjs` evaluation mode reads a `re-earned` event (`{cell, event: "re-earned", at, since}`) for the cell itself: when its `since` is at or after the `at` and the `discovered` time of every contrary event in the cell's epoch, its prerequisites' included, and its `at` is at or after `since`, the cell resolves effective promoted. A malformed re-earn, or a contrary event whose `at` or `discovered` does not parse, keeps the cell unpromoted, and a prerequisite's re-earn never revives a dependent.

## [3.0.2] - 2026-11-02

### Changed

- The `SessionStart` node-notice row is gone (#6633): harness-ops' row reports a missing `node` for the whole fleet, once per session. Without harness-ops, no session-start notice says `node` is missing.
- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [3.0.1] - 2026-11-02

### Changed

- The work-class guardrails say a person re-ratifies a cell's promotion after a demotion, and that only a demotion record's label and routing depend on whether its evidence clears without a person: a record that clears once main is green at a later commit carries no human-gated label, unless its filer needs one to keep intake admission off it (the lanes App's `--remediate` record) or a failing check got no fix issue.

### Fixed

- The work-classes leaf now names the `provenance: signal` label as a third `C5` trigger, beside the fork and author-trust tests. An item carrying the label is `C5` whatever its `work-class:` label says, a class a routine run stamped included. The test reads the label, never the item body, and only a person with `write` removes the label. The guardrail contract's class list and the trigger-dispatch work-class section say the same, and the leaf notes that the babysit unattended merge gate's trust hold reads only `work-class: untrusted-provenance`, not `provenance: signal`.

## [3.0.0] - 2026-11-02

### Changed

- `C4` may auto-merge after the `C3-auto-merge` promotion. Only `C5` is human-merged always and never promotes. `C4` has no promotion cell of its own, and a `C4` outcome counts as `C3` evidence for that cell. `check-security-binding.mjs` now accepts `merge_policy.C4: "auto"` when `promotion_state.C3-auto-merge` is ratified `promoted`, and refuses it otherwise. It still refuses `merge_policy.C5: "auto"`. The guardrail matrix, the work-classes leaf and the binding schema say the same.
- `C4` no longer requires a mandatory human review. Its blocking deterministic and AI-review floors stay, and so do its verification topology and cost tier.

## [2.0.0] - 2026-11-02

### Changed

- The shipped admission defaults no longer hold `C3` or `C4` items, or an item with no class. They ship two `human-gated` rows, `C5` and the `channel-feed` surface class; those rows apply beneath a binding's own rules, so a binding need not restate them. Every other item is `autonomous-eligible` within caps, and that is now the default where no rule matches. An item with no stamped class is evaluated with the work-class axis `"*"` once the `C5` trust tests have run, so it matches only rules whose work class is `"*"`. `check-security-binding.mjs` now accepts a `C3` or `C4` `autonomous-eligible` rule without `override_justification`, and rejects a `C5` or `channel-feed` one that has none. Once a binding classifies `channel-feed` signals, a wildcard-surface `autonomous-eligible` rule binding a work class also needs one.
- Two trust holds stay `human-gated`: a routine identity claim that fails the identity-to-surface association check, and an `agent-internal` signal whose parent item the seam cannot verify. An item with no stamped class whose observed state is neither a PR nor an issue, such as a detector-fired `temporal` item backstopping a `channel-feed` surface or a `tracker-vcs-event` on a discussion, fails the `C5` trust tests closed and is `C5`, so it stays `human-gated`. A `channel-feed` signal is held by its own surface row instead.

### Removed

- The `C4` upfront plan approval. The runner lifecycle drops its two-phase plan-approval drain, and the runner escalation leaf drops the "missing plan approval" stop. The `structural-plan-approval` event class stays a valid escalation route and severity key.

## [1.0.0] - 2026-11-02

### Changed

- The intake-admission charge terms and the edit-history hold, which sat inside the removed section, now sit in their own "Intake admission charge terms" section with the same meaning.

### Removed

- Rule admission. The admission-policy leaf drops its "Rule admission (C1/C2)" section, and the security binding drops `admission.rule_admission` and its `RuleAdmission` definition. A binding that still carries `rule_admission` is now invalid: `check-security-binding.mjs` reports `admission: unknown key "rule_admission"` and no longer checks rules against the posture or the decision table. To fix such a binding, delete the key; items enter the work-loop only through the autonomous-eligible role label.

## [0.32.15] - 2026-11-01

### Fixed

- The guardrails reference's per-invocation merge widening section names the C5 untrusted-provenance hold as its bound, matching the `source-control` config-resolution reference, instead of an unconditional C4/C5 human-merge floor (#9668).

## [0.32.14] - 2026-11-01

### Changed

- `work-classes.md` names the babysit merge gate's rungs `merge` (`C2`) and `merge-reviewed` (`C3`) where it maps each rung to its promotion cells (#7469).

### Fixed

- The routines contract's `dynamic workflow` row no longer says a workflow is always composed at
  run time: each run is session-scoped, and its script can be saved in the project or a plugin.
  The README says a command hook, not every hook, cannot re-run the `/goal` evaluator, and points
  at the goal and hooks pages (#6916).

## [0.32.13] - 2026-10-31

### Changed

- The drift-delta sweep routine invokes `/overengineering:delta` with `--unattended`, the spelling that skill now takes.

## [0.32.12] - 2026-10-31

### Changed

- The setup skill's trigger-adapter templates point at the Claude Tag page and the earlier Claude Code in Slack page as two separate products, each with an as-of date and a recheck trigger. The Routine triggers entry now lists issue events among the GitHub triggers, re-dated 2026-10-31.
- The setup skill's agent-session telemetry records point at the monitoring page's "Attribute telemetry to cloud sessions" section for `ccr.session.id`, with an as-of date and a recheck trigger.

## [0.32.11] - 2026-10-31

### Changed

- `admission-policy.md` states what intake admission's charge check reads (the title and the body's
  task items and work sections, or a whole unstructured body), its hold on an edit that moves a
  charge term from prose into code, the measured-pass exemption and the escaped-backtick rule.

## [0.32.10] - 2026-10-30

### Changed

- Shared `exec-bash.mjs` synced: `--skip-unless-marker` also skips when every `<session>.launched` it finds holds a launch token that `<session>.seen` beside it repeats. No hook in this plugin uses that flag; no other change to this plugin.

## [0.32.9] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.32.8] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.32.7] - 2026-10-30

### Changed

- The admission policy's cost hit no longer refuses a subscription login or usage of the subscribed model vendor's subscription, which are model usage and not cost; any other subscription, a change to or purchase of that one and another vendor's subscription usage included, a seat and a paid plan still refuse.

## [0.32.6] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.32.5] - 2026-10-29

### Changed

- The shared `hook-test-sink.sh` test helper reads the hook-telemetry envelope schema from `docs/contracts/hook-telemetry/`, and from `docs/conventions/hook-telemetry/` only when the new path is absent, ahead of the plugin-contracts move.

## [0.32.4] - 2026-10-28

### Changed

- The admission policy's cost hit skips fenced code blocks and inline code spans, and a hosted runner or macOS minutes refuse only on a repository that is not public.

## [0.32.3] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.32.2] - 2026-10-27

### Security

- The `--skip-unless-marker` hook launcher no longer skips a monitor because of a launch-marker directory in the shared temp folder that another local user created, or a symlink in its place: off Windows that directory counts only when it is a real directory owned by the current user, as the disk-hygiene hook script already required.

## [0.32.1] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.32.0] - 2026-10-27

### Added

- The vendored `hooks/exec-bash.mjs` launcher takes `--require-verdict`, a per-row opt-in for a blocking hook row: it names a marker file in the script's `EXEC_BASH_VERDICT_FILE`, and a script that exits 0 without writing it is denied (exit 2, one stderr line), because Windows Git Bash reports a crashed bash as exit 0 with empty output. This plugin's rows do not pass the flag, so they behave as before.

## [0.31.5] - 2026-10-26

### Changed

- hook-utils: `hook::bash_parse_segments` leaves the byte span of each here-doc body it skips in `HOOK_HEREDOC_BODIES`, along with whether its delimiter was quoted, so a guard can tell a quoted body's text from the commands around it (#8949). A here-doc delimiter word now ends at `(` or `)`, as it does in bash.

## [0.31.4] - 2026-10-25

### Changed

- The routine catalog's `feature-map-upkeep` class is now `control-skill-upkeep`: its pass is `/app-control:map refresh`, and a cloud run installs the app-control plugin in place of testing.

## [0.31.3] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.31.2] - 2026-10-25

### Changed

- The admission policy's rule-admission cost hit splits charge terms, which always refuse, from spend words, which refuse unless a phrase naming the subscribed model vendor claims them; the evaluator holds both closed lists and refuses any spend word not tied to that vendor, matching `rule-admit.sh`.

## [0.31.1] - 2026-10-23

### Changed

- The `C4` (structural) class reference says a merge authority that reads the class merges it as `C3`.

## [0.31.0] - 2026-10-22

### Changed

- Rule admission refuses an issue whose title or body names a charge (cost, billing, quota, retention, a larger or hosted runner and similar): work that adds or raises a charge waits for an owner decision.

## [0.30.0] - 2026-10-22

### Changed

- Synced the shared `exec-bash.mjs` launcher, which gains an opt-in `--fail-closed` flag. This plugin's hooks do not pass it, so their behavior is unchanged.

- The isolation ladder names the CI-lane surface on provider-hosted runners: while its five conditions hold it runs unattended without default-deny egress, and every other surface keeps the `L2` floor.
- The work-class contract states that no merge rung reaches `C4` or `C5`, and that a merge authority reading no class, such as the pr-merge lane, merges on the verifier verdict and still refuses `C5`.

### Deprecated

- `executor_class` in the security binding is optional and ignored. A binding that still carries it stays valid, and `check-signal-envelope.mjs` no longer requires it.

### Removed

- The vendor-hosted merge cap. `check-security-binding.mjs` accepts `merge_policy` `"auto"` under `executor_class: vendor-hosted`, and promotion ratification and checker unanimity now apply to every binding. The trigger contract, the runner pack and the routine leaves no longer state the cap.

## [0.29.3] - 2026-10-20

### Changed

- The vendored `hook-utils.sh` comments no longer name the retired `block-hook-bypass` guard. Comment-only change; no runtime behavior changes.

### Removed

- The hook launcher no longer accepts the unused `--skip-if-all-false` flag.

### Fixed

- The README now points at the live hooks-guide section for Claude Code's cap on consecutive Stop-hook continuations, with an as-of date and recheck trigger.

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.29.2] - 2026-10-18

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [0.29.1] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.29.0] - 2026-10-15

### Added

- **`check-security-binding.mjs --evidence -` reads the events from stdin**, so a caller that
  computed them need not write a file. Every evaluation-mode fixture now also runs through stdin
  and must print the same verdict.

## [0.28.0] - 2026-10-14

### Added

- The security binding takes an optional `admission.rule_admission[]` of owner-written C1/C2 rules, each `{id, work_class, proposed_class}`; the schema and `check-security-binding.mjs` validate it, including a finding when `dispatch_posture` is `human-gated-only` or the decision table gates a rule's class. The admission-policy leaf's "Rule admission" section defines the precedence, shared predicate and trust-surface deny list, states that C1 rule admission is not yet enabled, and records agent-filed issues reading as owner-authored as an accepted risk.

## [0.27.0] - 2026-10-13

### Added

- **A `feature-map-upkeep` routine class.** `reference/routines.md` lists it under Code quality / knowledge with status `join: proven recurring manual pattern`, and its Class parameters bullet sets isolation by driver, the cloud setup note and the cadence. No leaf under `routines/` is written until a consumer records a manual run.
- **The eng-metrics digest reports trust inputs.** A `## Trust inputs` section in `reference/routines/eng-metrics-digest.md` names the inputs the work-class suggested default predicates use (autonomous completions, deterministic-gate pass rate, human-reverted merges, demotion events, missed-blocking AI-review findings) by pointer to their owner, and the output contract says the narrative includes them. The digest reports them and decides no promotion.
- **A GitHub label kick for the trigger.** `skills/setup/templates/trigger-adapters.md` gains a kick with no enqueue for the autonomous-eligible label (`on: issues` type `labeled`). Only a trusted human's label kicks: the event's `sender` is a `User` whose repository permission is `admin` or `write`, read through the permissions API, never from issue text; a bot, App or untrusted label does nothing. The kick fires a `cloud-routine` drain through the routine's `/fire` trigger only when the `execution_target` for `work-items:work-loop` is `cloud-routine` and the execution-target convention admits that stage to cloud hosts, which it does not today. For a `local-worktree` or `local-background` target the job does nothing and the scheduled drain picks the item up; for `cloud-session`, `cloud-project` or a refused `cloud-routine` the job does nothing and the scheduled drain also skips the lane, so the item waits until the target is local. An App acting through a write user's user access token labels as that user and passes the check; the App exclusion holds for installation tokens only. No workflow ships in this repository.

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- **The label kick's notes say a bot-applied label leaves the drain idle.** `skills/setup/templates/trigger-adapters.md` adds a note that a label an App applies through its installation token carries the App's `[bot]` login, which the drain refuses, so an App-run triage lane never makes an item admissible; the role and `work-class:` labels must come from a user with `write` or higher.
- **The label kick's notes say the drain now checks the labeler.** `skills/setup/templates/trigger-adapters.md` no longer leaves a triage user's label to the drain as an open question: `/work-items:work-loop` admits an item only when whoever last applied its role and `work-class:` labels holds `write` or higher.
- **`reference/trigger-dispatch.md` points host choice at the execution-target convention.** "Executor surface classes" says which host runs each local-lane stage is set by `docs/conventions/execution-target/`, separate from `executor_class`, and changes no merge policy.

- Upstream Claude Code specifics restated in the setup and check skills, the agent-session telemetry records, the trigger-dispatch slice, the CI OTLP template, the telemetry, escalation and isolation-ladder references, the README and the lane-stop-gate comments are replaced with pointer records (section anchor, as-of date, recheck trigger). The vendor-neutral references point at new records in the guardrail slice context, and the lane-stop-gate comments point at the README.

### Fixed

- The prerequisite-resolution contract, its setup slice and the setup skill no longer say that `AGENTS.md` reaches a session only through an import when a `CLAUDE.md` is present. Which instruction files a session loads is now a pointer record in the slice context, anchored to the live memory page sections.

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.26.15] - 2026-10-11

### Changed

- **The lane-stop gate's Stop row no longer starts bash in a session with no gate configured.** The launcher now makes the script's own pre-filter test first: it runs the gate when `lane_stop_gate_arm_id` or `lane_stop_gate_enabled` is set, or when the user settings beside a plugins/cache install or a managed settings file mentions `lane_stop_gate`. An armed lane is never skipped, and the script keeps its own check. Shared `exec-bash.mjs` synced.

## [0.26.14] - 2026-10-11

### Fixed

- Repoint documentation links whose upstream anchor or target moved, so each one lands on the section it cites again.

## [0.26.13] - 2026-10-07

### Changed

- **Upstream records (#6498).** Verification records carry recheck triggers specific to each claim, and citations of retired code.claude.com pages or drifted claims point at the live sections.

## [0.26.12] - 2026-10-07

### Changed

- **Docs links (#6498).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.26.11] - 2026-10-04

### Changed

- **Shared `hook-utils.sh` synced; no change to this plugin's hooks.** Two comments no longer cite the retired statusline tee.

## [0.26.10] - 2026-10-04

### Changed

- **Shorter lane-stop gate text (#6225).** The Stop block reason keeps every directive and the completion token in about half the length. The gate-off notices (stale arm record, enablement claimed only on the environment channel) and the missing-jq notice go to the user only and are shorter: on Stop, context for the model would continue the conversation for a notice only the operator can act on.

## [0.26.9] - 2026-10-04

### Changed

- The SessionStart node-notice rows now match `startup|resume|clear|fork`, so a compaction no longer starts them; the session and its notice latches survive a compaction, so a re-fire printed nothing (#6251).
- The shared `exec-bash.mjs` launcher copy gains the `--skip-if-all-false` and `--skip-unless-stdin-contains` flags; no row in this plugin uses them (#6252, #6253).

## [0.26.8] - 2026-10-04

### Changed

- **Shared `hook-utils.sh` synced (#5924); no change to this plugin's hooks.**

## [0.26.7] - 2026-10-04

### Changed

- **Shared hook notice text (#6225).** Skip notices from the shared hook helpers are never renewed: each tells the model once per agent and the user once per session, and says the notice will not repeat. A missing-tool notice no longer carries the hook's PATH; that goes to the debug log. The SessionStart notice for a missing node goes to the user only, in one shorter line. The jq `degrade` text in `prerequisites.json` no longer says the skip lasts the session or that the hook says so once.

## [0.26.6] - 2026-10-04

### Changed

- **Upstream plugin doc links repointed to the split `plugins/` pages (#5962).** The README options block now links `plugins/cli-reference#plugin-install` for the `--config` flag, since the old `plugins-reference` page no longer carries that section, and `plugins/manifest-reference#user-configuration` for the `userConfig` schema.

## [0.26.5] - 2026-10-03

### Changed

- **`lane-stop-gate.sh` comments no longer cite the retired `statusline-tee.sh`.** No behavior change.

## [0.26.4] - 2026-10-03

### Fixed

- **The `SessionStart` node-notice row no longer runs `powershell` on Linux.** It stopped at `${BASH_VERSION:+exit}`, which only bash sets; Claude Code runs hooks with `/bin/sh`, which is dash on Debian and Ubuntu (WSL included), so every session printed `powershell: not found`. The row now stops at `${PPID:+exit}`, which every POSIX shell sets.

## [0.26.3] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced (#6084); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.26.2] - 2026-10-03

### Changed

- `skills/setup/scripts/check-prerequisite-resolution-slice.test.sh`, `skills/setup/scripts/check-security-binding.fixtures.test.sh`, `skills/setup/scripts/generate-identity-prerequisites.test.sh`, and `skills/setup/scripts/resolve-prerequisites.fixtures.test.sh` declare the files they read without naming them in `# test-scope:` headers, so CI's test selection runs them when one of those files changes. Nothing the plugin runs changed.

## [0.26.1] - 2026-10-03

### Changed

- **Shared `hook-utils.sh` synced (#5838); no change to this plugin's hooks.**
  It is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copy.

## [0.26.0] - 2026-10-03

### Added

- A `SessionStart` hook row reports a missing `node` once per session, on both hook channels, and works on Windows without Git Bash. The notice names `/autonomy:check`. The row is shared across plugins, so a session with several of them sees one notice.
- `lib/prerequisites.mjs`, `lib/prerequisites.sh` and `lib/prerequisites.ps1`, the generated copies of the shared prerequisites checker and its `node-notice` stubs.

### Changed

- The shared hook helper has `hook::require <id>` in place of `hook::require_jq`. Its skip notice is built from the plugin's declared `prerequisites.json` entry and names `/<plugin>:check`, not `/harness-ops:prerequisites`.
- Hooks call `hook::require jq` where they called `hook::require_jq`.

## [0.25.11] - 2026-10-02

### Changed

- **Shared `exec-bash.mjs` synced (#5837); no change to this plugin's hooks.**
  It is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copy.

## [0.25.10] - 2026-10-03

### Changed

- `prerequisites.json` is converted to the schema `docs/conventions/prerequisites/` owns: a `requires` list whose entries carry `id`, `kind`, `need`, `for`, `detect`, `degrade`, `install` and `check`, in place of the retired `tools` list (#5840). The plugin now ships the shared checker, `lib/prerequisites.mjs` with its `lib/prerequisites.sh` and `lib/prerequisites.ps1` stubs, generated from the repository's canonical copy.

## [0.25.9] - 2026-10-03

### Changed

- The shared hook library's missing-prerequisite notice says to run `/harness-ops:prerequisites` if the `harness-ops` plugin is enabled, where it said installed: an installed but disabled plugin exposes no skills, and `harness-ops` now installs disabled (#5934).

## [0.25.8] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.

## [0.25.7] - 2026-10-02

### Changed

- The shared hook helper's posture comment no longer names a fixed member count.

## [0.25.6] - 2026-10-02

### Changed

- Option titles and descriptions follow the plugin option naming convention
  (`docs/conventions/plugin-option-naming/`): titles are sentence case ("Lane-stop gate",
  "Lane-stop operator alert", "Verification lens pool"), and every description is 300 characters
  or fewer in plain text, with the cut detail moved to the README's "Option details". No key,
  type, or default changes.

## [0.25.5] - 2026-10-02

### Fixed

- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action and keeps alternatives inside brackets with an unspaced `|`.

## [0.25.4] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.25.3] - 2026-10-01

### Changed

- Dropped citations of the removed topic-docs convention and the `docs/specs` tree.

## [0.25.2] - 2026-10-01

### Changed

- **The `lane-stop-gate.sh` comments describe the missing-`jq`, stale-arm and untrusted-enable notices as once per session and agent.** Each notice is shown once per session and agent and renewed every eighth skip; the comments said once per session. Shared `hooks/hook-utils.sh` resynced (comment wording only, no behavior change).

## [0.25.1] - 2026-10-01

### Changed

- **`prerequisites.json` declares `node`.** The hooks run it, so `/claude-ops:prerequisites` now reports a missing `node` and names `/autonomy:check`, which probes it.

## [0.25.0] - 2026-10-01

### Added

- **`/autonomy:check` reads whether `jq` resolves for the autonomy hooks.** The skill is model-invocable, read-only and never installs. A new `prerequisites.json` declares `jq` and points at it, so `/claude-ops:prerequisites` and the per-plugin check read the same list.

## [0.24.23] - 2026-10-01

### Changed

- **Shared library sync: `hook-utils.sh` `jq` notices name `/claude-ops:prerequisites` when the claude-ops plugin is installed.** No behavior or exit-code change.

## [0.24.22] - 2026-09-30

### Fixed

- **`setup` slice files link to the plugin's `reference/` pages relatively.** The links in the capture, guardrail, prerequisite-resolution, routine, trigger-dispatch and Windows-surface slices carried the literal plugin-root token, which is not substituted in a `context/` file, so none of them resolved.

## [0.24.21] - 2026-09-30

### Changed

- **Shared library sync: `hook-utils.sh` now adds cygpath spellings of the temp root on Windows shells.** No behavior change off Windows.

## [0.24.20] - 2026-09-30

### Changed

- Test-only: the shared test helper `hooks/hook-test-sink.sh` gains the schema-driven envelope assertion `check_envelope`. No behavior change.

## [0.24.19] - 2026-09-30

### Changed

- **Shared library sync: `hook-utils.sh` now carries `hook::file_is_gitignored` and `hook::gitignored_out_of_scope`.** No behavior change.

## [0.24.18] - 2026-09-29

### Changed

- Test-only: the hook suites use the shared telemetry-sink test helper `hooks/hook-test-sink.sh` instead of an inline copy. No behavior change.

## [0.24.17] - 2026-09-29

### Fixed

- **Shared launcher sync: `exec-bash.mjs` finds bash on `PATH`, runs through a symlinked path, and names the hook that did not run.** A launch failure prints one stderr line naming the script.

## [0.24.16] - 2026-09-29

### Changed

- **`reference/return-accounting.md` points at the attestation decision instead of restating it (#4703).** The section "Agent-run artifact attestation is out of scope (#4703)" keeps its heading and now names `docs/out-of-scope/agent-run-artifact-attestation.md` and keeps a two-sentence statement of the decision in the plugin, because the ledger is not shipped with an installed plugin. The options list and the Claim, Basis, As of and Recheck lines are removed from this plugin; the ledger holds them. The decision is unchanged.
- **The 0.24.9 entry body is corrected in place.** It repeated the 0.24.8 text and now states that 0.24.9 changed no plugin file.
- **Five entries that described shared-library code this plugin never calls are reduced to one line.** 0.24.3, 0.24.4, 0.24.11, 0.24.13 and 0.24.15 now read "Shared launcher/library sync; no change to this plugin's behavior." Released headings and order are unchanged.
- **The README declares Node.js and states the launcher's cost.** Requirements lists Node.js on PATH, because every hook row runs through `node hooks/exec-bash.mjs`. The setup `check` reports whether `node` resolves. Hook cost notes the `node` process ahead of the script, and its default-path row now reads 0 creations, as the suite pins.

## [0.24.15] - 2026-09-28

### Changed

- Shared launcher/library sync; no change to this plugin's behavior.

## [0.24.14] - 2026-09-28

### Changed

- README: a missing-tool skip says it fires once per session and agent, renewed every eighth skip, to both Claude and the user (#4612).

## [0.24.13] - 2026-09-28

### Fixed

- Shared launcher/library sync; no change to this plugin's behavior.

## [0.24.12] - 2026-09-28

### Changed

- **The README points at the agent-run artifact attestation decision (#4703).** A one-line
  out-of-scope note links `docs/out-of-scope/agent-run-artifact-attestation.md`, where the
  decision recorded in 0.24.5 lives.

## [0.24.11] - 2026-09-28

### Changed

- Shared launcher/library sync; no change to this plugin's behavior.

## [0.24.10] - 2026-09-28

### Changed

- Hook rows that were a `bash` command line now launch as exec form: `"command": "node"` and `hooks/exec-bash.mjs`, then the same script and arguments (#3686). `node` is the gate-legal Windows executable. The launcher finds Git Bash and never `System32\\bash.exe`. A row that needs a shell stays shell form.

## [0.24.9] - 2026-09-28

### Changed

- **Version bump only.** This release changes no plugin file; the #4027 change shipped in 0.24.8.

## [0.24.8] - 2026-09-28

### Changed

- **Unattended executor examples name `--permission-prompts none`** (#4027).
  From Claude Code 2.1.259 the flag keeps the chosen permission mode and denies only a call
  that would have prompted. The dispatch slice cites the headless page read on 2026-09-28.

## [0.24.5] - 2026-09-28

### Changed

- **Agent-run artifact attestation is out of scope (#4703).** Signed SLSA / in-toto
  predicates for what instructions, prompts, and runs produced a commit are CI/CD
  supply-chain tooling, not this plugin. Return accounting stays human-attested
  effort and counterfactual. Recorded in `reference/return-accounting.md` and
  `docs/out-of-scope/agent-run-artifact-attestation.md`.

## [0.24.4] - 2026-09-28

### Changed

- Shared launcher/library sync; no change to this plugin's behavior.

## [0.24.3] - 2026-09-27

### Changed

- Shared launcher/library sync; no change to this plugin's behavior.

## [0.24.2] - 2026-09-27

### Changed

- `lane_notify_os_toast_enabled` names its platforms: macOS (osascript) or Linux (requires notify-send), and no effect on Windows, where the terminal channels carry the alert. The generated README options table and the lane-stop options table say the same.

## [0.24.1] - 2026-09-26

### Fixed

- `lane-stop-gate.sh` and `lane-stop-gate-lib.sh`: the user `settings.json` opt-in is found on Windows. Claude Code passes `CLAUDE_PLUGIN_ROOT` with `\` separators there, so the plugin root never matched the `plugins/cache/<marketplace>/<name>/<version>` anchor and only the environment and managed settings could enable the gate or arm a lane. A hook path with a drive letter now has `\` folded to `/` before the anchor is matched, by parameter expansion with no added process. POSIX paths are unchanged: a `\` there is a filename byte.

## [0.24.0] - 2026-09-25

### Added

- The security-binding level entry gains `host_interop` (`"none"` or `"wsl2"`), the human-ratified
  statement of whether the surface's host can launch host binaries from inside the boundary. With
  `"wsl2"`, `check-security-binding.mjs` requires the probe transcript's fourth assertion,
  `interop_launch_denied`: a present Windows executable (`test -x` succeeded) whose launch
  succeeded in the outer context and was denied inside, with an inner exit code from 1 to 123, or
  126 (124 and 125 are timeouts, 127 is command not found, and 128 or above is death by signal).
  The inner launch is bound to the outer control: `arguments` and `outer_arguments` must be
  byte-identical, `executable_sha256` and `outer_executable_sha256` must be equal, and
  `executable_magic` must be `4d5a`, the PE `MZ` header. A recorded interop assertion is validated whatever the binding ratifies, and a `"none"` binding
  whose capture reached a Windows drive mount (the default `/mnt/<letter>/` automount root, matched
  after path normalization) stays unproven. The WSL2 interop launch check is now checker-enforced
  instead of confirmed by the reviewing human. Still confirmed by the reviewing human, not the
  checker: the per-run ephemerality of an `L3` microVM, its `--static-mcp` tool-server mode, and
  the SSH agent forwarding condition.
- The level entry gains `base_egress_allowlist`, an informational record of the base egress
  allowlist. The checker checks only its shape: it is never merged into
  `component_reachable_hosts`, never counts as probe coverage, and is never proof that other
  traffic is denied.

### Changed

- Every existing `L2`/`L3` level binding goes UNPROVEN until it declares `host_interop`, the same
  fail-closed rule an absent `component_reachable_hosts` follows. Under `autonomous-enabled` that is
  a finding; add `"host_interop": "none"`, or `"wsl2"` with a re-probed transcript, on the
  agent-unwritable binding.
- `templates/isolation-probe.md` documents the interop launch probe shape and the capture field;
  `context/windows-surfaces.md` and `context/guardrail-slice.md` describe the enforced check and
  both new fields.
- `reference/telemetry.md` Pillar 3 records, dated 2026-09-25, that relying on native inbound trace
  context was evaluated and not adopted: Claude Code reads inbound `TRACEPARENT` only in Agent SDK
  and `-p` sessions, and its tracing is beta, so the Pillar 2 attribute join stays the contract's
  join. The record names surface classes and points at the vendor records in
  `context/agent-session-telemetry.md`, which that same read reconfirmed.

## [0.23.24] - 2026-09-25

### Changed

- hook-utils.sh: `hook::_fast_fields` also answers a `.key` or `.key.sub` filter followed by `// false | tostring` without jq: an absent or null value gives `false`, a boolean gives `true` or `false`, a string itself. Same values as jq's; a number, array or object still goes to jq.
- hook-utils.sh: the builtin JSON parse (`hook::_fast_file_path_to`, `hook::_fast_fields`, `hook::json_compact_to`) runs in the C locale and puts the caller's `LC_ALL` back afterwards. Under a UTF-8 locale bash split and scanned the payload one multibyte character at a time, and the cost grew faster than the payload; under C it is a byte walk. Every answer is still proven equal to jq's or handed to jq. A raw C1 character (U+0080 to U+009F) in a string is now proven by the builtin parse instead of sent to jq.
- hook-utils.sh: `hook::buffer_stdin_to` validates an object payload that the builtin JSON skeleton accepts without spawning `jq -e .`; any other payload still goes to jq.
- hook-utils.sh: `hook::begin` reads the file path from the payload it already buffered, through the new `hook::read_file_path_to`, instead of piping it through a capture subshell to `hook::read_file_path`, and takes the raw path with the new `hook::raw_file_path_to`. `hook::read_file_path` and `hook::raw_file_path` keep their print forms.
- hook-utils.sh: `hook::repo_relative_path_to` looks for `cygpath` only on a Windows bash (`OSTYPE` msys, cygwin or win32). Elsewhere the lookup always missed and probed every `PATH` directory, which on WSL includes the `/mnt/c` entries. Windows behavior is unchanged.
- hook-utils.sh: `hook::read_file_path_uncached_to` and `hook::repo_root_uncached_to` name the bodies behind `hook::read_file_path_to` and `hook::repo_root_to`, for a dispatcher that caches in front of them.
- hook-utils.sh: on Linux, `hook::physical_path_to` and `hook::_physical_prime` read a physical path with `cd -P` in one subshell (the new `hook::_physical_builtin_to`) instead of starting `realpath`, when every path is absolute and is an existing directory or an existing file that is not a symlink. Any other path, and every path on Git Bash and macOS, still goes to realpath. The answer is realpath's.
- hook-utils.sh: the builtin JSON skeleton finds a raw control byte and an invalid escape with one regex search each instead of glob scans and escape deletions, and the key walks in `hook::_fast_file_path_to` and `hook::_fast_fields` take a key's text from its split part when no escape was rewritten in it, instead of slicing the whole payload for every short string. Same verdicts and values; a large payload parses in about half the time.
- hook-utils.sh: the builtin JSON skeleton checks the grammar with a few whole-string rewrites instead of one regex match per token, and looks for an invalid escape and a raw control byte with one search over the whole payload instead of one per string. Same verdicts; a small hook payload parses in about a fifth of the time. A payload whose structure outside strings runs past 8192 characters now goes to jq instead of through the builtin walk.

## [0.23.23] - 2026-09-25

### Changed

- Comment-only pass with /code-tidying:dissolve-comments: restating comments, history narration and ticket back-references removed from scripts and tests, over-budget rationale shortened. Every edit is certified comment-only by a token-level proof, so behavior is unchanged; the removed text is recorded in the commit bodies.

## [0.23.22] - 2026-09-24

### Fixed

- hook-utils.sh: `hook::under_temp_root` normalizes its target the way it already normalized its candidates, on Windows Git Bash hosts only. A target spelled `/c/...` was compared against candidates spelled `C:/...` and never matched, so a caller passing the Git Bash drive spelling never saw a path as under the host temp tree. POSIX hosts are unchanged: a `\` there is a filename byte, not a separator, and is not folded. No behavior change in this plugin's hooks: they reach this function through `hook::read_file_path`, whose target is already normalized; the shared library is re-synced.

## [0.23.21] - 2026-09-24

### Added

- The setup skill's guardrail slice gains `context/windows-surfaces.md`, dated records for
  Windows execution surfaces, each verified 2026-09-23 or 2026-09-24. Native Windows has no
  Claude Code sandbox, and sandbox settings alone never evidence `L1` there. A bare WSL2
  distribution is not `L2` or `L3`, its built-in sandbox is `L1`, and its `L2` candidates carry
  the sandbox runtime's launch limits and an interop launch check a human confirms beside the
  probe transcript. An `L3` microVM on a Windows host (a marked example) needs a sandbox created
  and removed per run, a clone or mountless workspace, a pruned egress allowlist, an explicit
  permission posture, SSH agent forwarding disabled or its signing capability ratified, and static
  tool-server mode with no host-executing server attached. The fail-closed consequence names the
  compliant paths.

### Changed

- The isolation ladder states that a protocol-connected tool surface the substrate brokers from
  the host keeps executing on the host at `L2` and `L3`.
- The guardrail slice's detect and probe steps and the setup skill's guardrail slice paragraph
  point to the Windows records.

## [0.23.20] - 2026-09-23

### Changed

- `lane-stop-gate.sh` decides whether the gate could be configured before it sources any library.
  A session with no gate footprint (the interactive default) now exits without parsing
  `hook-utils.sh`, `lane-notify.sh` and `lane-stop-gate-lib.sh`. The pre-filter still
  reads the same opt-in sources: the arm-id and enabled env presences, the install-anchored user
  settings.json, and every platform's managed-settings file and drop-ins. The suite pins its copy
  of the managed paths to the lib's literals. `gate_managed_candidates_load` is removed from the
  lib; the pre-filter was its only caller.
- The Stop registration runs `bash "${CLAUDE_PLUGIN_ROOT}/hooks/lane-stop-gate.sh"` with
  `"shell": "bash"`, dropping the `env` process the `#!/usr/bin/env bash` shebang added. Each Stop
  now starts two processes instead of three. Blocking decisions, messages and notifications are
  unchanged in every mode (#4415).

## [0.23.19] - 2026-09-23

### Fixed

- The setup skill's agent-session wiring step no longer says headless `-p` sessions inherit
  `TRACEPARENT` only under the enhanced-telemetry beta. Headless and Agent SDK sessions read
  inbound trace context, and their event records carry the inbound trace ID without the beta flag
  or a traces exporter; spans still need both. The slice keeps joining on
  `autonomy.work_item.url`.
- The CI template's trace-context wording and session env block comment match that behavior.

### Added

- `context/agent-session-telemetry.md` gains dated records for resource attributes, inbound trace
  context (with a probe on Claude Code 2.1.281), and the traces beta, each verified 2026-09-23.

## [0.23.18] - 2026-09-23

### Added

- The telemetry contract gains a "Native agent-surface evidence" section. A binding that must show
  a guardrail fired reads the agent surface's native permission-decision record and its recorded
  limits. A dated record says the GenAI conventions have no release or schema URL, so no `gen_ai.*`
  name is pinned. Agent memory observability is a DEFERRED gap with a trigger.
- The setup skill's agent-session wiring gains `context/agent-session-telemetry.md`, the dated
  Claude Code records behind that section: the `tool_decision` event's `source` attribute and its
  limits in headless sessions, the logs exporter it needs, and the auto memory startup-load gap.
  Each record is verified 2026-09-23.

## [0.23.17] - 2026-09-23

### Changed

- The `lane-stop-gate` block reason names a status summary and an offer to continue as
  non-completion, asks for status notes in the same message as the next action, and tells a lane
  that is blocked, or whose next step is destructive and not authorized by its prompt, to say what
  it is blocked on and stop again.
- The operator alert for a lane that stopped without signaling completion now says the lane may be
  down, stuck, or waiting on you, since a blocked lane now stops on purpose.

## [0.23.16] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.23.15]

### Changed

- The prose-context platform bound in `reference/prerequisite-resolution.md`, and the one clause each in the setup skill and the resolution slice that point there, say what the harness now does: a secondary agent-instruction file loads at session start where no primary instruction file sits in the working directory or above it, and reaches a session through a reference otherwise. The dated record is re-verified against harness 2.1.278, superseding the 2026-09-06 reading that the secondary file was never read.

## [0.23.14]

### Changed

- hooks: the Stop hook's payload-free pre-filter decides the managed-settings root by which fixed path exists rather than by asking `uname -s` which one to test, and the manifest read that names an unanchored install moves below the pre-filter. Outside a lane the hook now creates no process of its own (measured on Windows Git Bash: 6 creations to 4 for an anchored install, 8 to 4 for an unanchored one, against a 4-creation harness floor; the `$(uname -s)` alone cost 3 of them). Inside a lane the count is unchanged at 19 and the block decision is byte-identical. The trust boundary is unchanged: the candidate scan only routes, and every managed VALUE still comes from the `uname`-selected, absoluteness-asserted list, because the platform is now decided by which root-owned path exists, which a repository can no more forge than it could forge uname's answer.

## [0.23.13]

### Changed

- hook-utils.sh: `hook::jq_fields` answers a well-formed payload's plain-string fields with the library's builtin JSON parser and spawns jq only for a shape it cannot prove (a NUL escape, a duplicate key, a non-string value), so a hook that reads `.tool_input.command` and `.tool_name` from an ordinary payload spawns nothing; `hook::jq_fields_uncached` names the same body for a dispatcher that caches in front of it; `hook::emit_document` is the one function every stdout document goes through; `hook::extract_bash_subject_to` is the in-shell form of the telemetry subject. Every hook's decision is unchanged: the builtin answer is proven equal to jq's, or jq runs.
- hook-utils.sh: the builtin field parser is gated on Bash 4.0, the floor its associative-array index needs. A 3.2 shell (what macOS ships, and the floor these hooks document support for) goes straight to jq instead of failing `local -A` on every `hook::jq_fields` call.
- hook-utils.sh: the builtin field parser skips a string body without decoding it only past six times the longest REQUESTED key name, the width of `\uXXXX` per identifier character, rather than past a fixed 60 bytes. A requested key longer than 60 characters is no longer proven absent while it is present, and a key of 11 or more characters spelled entirely with `\u` escapes is still recognized.

## [0.23.12]

### Changed

- The emission-conformance and signal-envelope checkers share one canonical-URL predicate module, and the two fixture suites share one pass/fail harness with their own summary wording kept. Findings, messages and exit codes are unchanged.

## [0.23.11]

### Changed

- setup scripts: apply-prerequisite-resolution.mjs walks identity rows through one generator and a prose-rule table, resolve-prerequisites.mjs finds the first existing candidate through one helper and drops unused probe parameters, generate-identity-prerequisites.mjs merges inherited needs once, check-security-binding.mjs names its bare-host and admission vocabularies once, and the emission and envelope checkers drop an out-parameter and a repeated identity test. Output byte-identical.

## [0.23.10]

### Changed

- hooks: lane-stop-gate-lib.sh gains gate_plugin_root_to, the one spelling of the plugin-root derivation both entry scripts carried, and drops three print-form helpers with no callers (gate_data_dir, gate_trusted_data_dir, gate_user_settings_file; the `_to` forms remain); lane-stop-gate.sh strips and chomps its payload fields in one loop and reuses chomp_nl when loading the arm record. Process budgets unchanged. No behavior change.

## [0.23.9]

### Changed

- Refreshes this plugin's vendored copy of the shared shell library from the marketplace's canonical lib/ source after a behavior-preserving simplification: hook-utils.sh folds two identical path-probe guards into one and shares the orphaned-redirect handling across the bash segment parser; index-regen.sh folds two identical frontmatter skip guards; resolve-convention-pattern.sh drops a redundant quote-match clause. Parser output, hook JSON, and every resolver result are byte-identical before and after.

## [0.23.8]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.23.7]

### Changed

- **Options reference drops its em dashes.** The generated How-to-set-these block is rewritten by `scripts/sync-plugin-options-docs.py`, which is the fix site: its output is regenerated, never hand-edited. The block no longer needs the ignore marker that exempted it from the repository's em-dash gate, so that marker is gone as well.

- **Every markdown surface in the plugin passes `/ai-slop:audit`.** Em dashes in the plugin's own
  prose (the README, this changelog, the role-topology, binding-seam, wiring-vs-advisor, telemetry,
  return-accounting, trigger-dispatch, prerequisite-resolution, and autonomous-pipeline-reminder
  references, the guardrails and runner leaves, all ten standing-routine leaves, the setup skill
  body with its context slices, and the setup templates) are rewritten as a comma, a period, a
  colon where a definition or list follows, or a restructured sentence. Headings that carried one
  take the colon form; no file links to a renamed anchor. Em dashes inside fenced blocks that are
  YAML, shell, or JSON templates stay, since they are literals a consumer copies. No contract,
  work class, isolation rung, guardrail floor, routine, adapter, or schema changed.
- **`seam` keeps its name throughout.** The decision to drop reflexive uses of the word does not
  reach this plugin: `reference/binding-seam.md` and `reference/runner/seams.md` define the term
  and enumerate the runner's eight seams as its interface set, which is the exception the decision
  names, and the seam headings are linked from inside and outside the plugin.
- **The manifest description and four option descriptions drop their em dashes.** Wording only;
  every option name, type, default, and bound is unchanged. The plugin description renders into
  `docs/CATALOG.md`, which the repository's em-dash gate reads.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`,** so the gate defends
  it from here on. The two setup fixture trees hold markdown a script parses as input and are left
  undeclared.
- **Changelog, in-place wording corrections to released entries:** the same rewrite was applied
  inside
  `[0.22.26]`, `[0.22.4]`, `[0.22.2]`, `[0.22.1]`, `[0.20.0]`, `[0.19.1]`, `[0.19.0]`, `[0.18.0]`,
  `[0.17.0]`, `[0.16.11]`, `[0.16.3]`, `[0.16.2]`, `[0.16.0]`, `[0.15.1]`, `[0.15.0]`, `[0.14.3]`,
  `[0.14.2]`, `[0.14.1]`, `[0.14.0]`, `[0.13.1]`, `[0.13.0]`, `[0.12.3]`, `[0.12.2]`, `[0.12.1]`,
  `[0.12.0]`, `[0.11.8]`, `[0.11.7]`, `[0.11.6]`, `[0.11.5]`, `[0.11.3]`, `[0.11.2]`, `[0.11.0]`,
  `[0.10.0]`, `[0.9.0]`, `[0.8.0]`, `[0.7.4]`, `[0.7.3]`, `[0.7.2]`, and `[0.7.1]`. Wording only;
  every entry's facts are unchanged.

## [0.23.6]

### Changed

- **Vendored `hook-utils.sh` refresh.** The shared library gained one exit arm
  (`hook::finish`) and one ceiling-bounded parent walk (`hook::walk_up_to`),
  and retired seven value-printing helpers whose whole body called their
  caller-writes-to-a-variable twin, so each call site stops paying a subshell
  fork for a value the shell already has. This plugin's own hooks are
  unchanged; the version moves so consumers receive the library.

## [0.23.5]

### Fixed

- **The multi-key settings reader chomps a trailing CR as well as a trailing
  newline.** A jq that writes stdout in text mode (the native Windows build)
  turns every LF inside a string value into CRLF, so a string option whose value
  carries a newline came back with a CR left embedded on the end. Both the
  multi-key and the single-key print form read through this one reader, so both
  are corrected.

## [0.23.4]

### Changed

- setup and the reference contracts: the AGENTS.md platform bound gains one dated owner record with two sites citing it; the telemetry, escalation, routines, trigger-dispatch, and verification-topology claims are verified, corrected, dated, or removed (prompt-audit follow-up F6)

## [0.23.3]

### Changed

- **reference/autonomous-pipeline-reminder.md:** a long session or context is not a reason to stop (prompt-audit follow-up F18).
- **guardrails, prerequisite-resolution, setup:** name the marketplace's liveness-assertion and seam-phrasing conventions and the `source-control` config-resolution reference by class in words, replacing six relative links that resolve only in the marketplace checkout and that the plugin's org- and vendor-agnostic contract forbids writing as URLs (prompt-audit follow-up F8).
- **reference/autonomous-pipeline-reminder.md, README:** the pasted block now tells a run to check that its evidence supports a state-changing command before running it, and to recover from an error or a gap rather than end the turn on one; the README provenance stamp carries the new source, its fetch date, and a widened recheck trigger (prompt-audit follow-up F2).
- **reference prose:** dropped the sampling-parameter rebuttal from the verification-topology lane rationale, the drafting history from the reminder's applicability section, and two sentences restating rules their own files state elsewhere (prompt-audit follow-up F2).
- Hook prompt text: drop the issue number from the two lane-stop-gate skip notices that reach model context (prompt-audit follow-up F2)

## [0.23.2]

### Changed

- **Vendored `hook-utils.sh` tells a hook payload cut short at EOF from
  stdin that is not JSON.** `hook::buffer_stdin` returns a new rc 3 when
  what arrived is a well-formed JSON prefix and the pipe then closed (jq's
  own "Unfinished" parse verdict on an end-of-file read), and rc 2 as before
  for text that never parsed and for a pipe that stayed open past the idle
  bound with an incomplete document (the "timed out before a complete JSON
  payload" line is unchanged; a stall stays fail-closed). New
  `hook::stdin_cut_short_notice` emits the exit-0 notice for callers that
  block on rc 2. The successful stdin path still probes with a direct
  `printf | jq` (no stderr-capturing subshell); the diagnostic jq runs only
  after that probe has failed. None of this plugin's hooks branches on which
  non-zero status the read returned, so their behavior is unchanged; the
  copy is bumped because `scripts/sync-hook-utils.sh` keeps every carrying
  plugin byte-identical.

## [0.23.1]

### Changed

- **`hooks/lane-stop-gate.sh` spends one process on the interactive default path, and
  about a fifth of what it did on an enabled lane's stop.** Counted with
  `strace -f -e trace=clone,clone3,fork,vfork,execve` from a staged install: the default
  path (no gate footprint in any settings file, the path every interactive `Stop` takes)
  went from 4 process creations and 2 launches (`grep`, `uname`) to 1 and 1 (`uname`); an
  enabled lane's first unsignaled stop from 48 creations and 18 launches to 10 and 5; a
  signaled stop from 44 and 16 to 9 and 4; an armed lane's stop from 60 and 20 to 11 and 5.
  The cost was in how the work was written, not in what the work was: every `$( )` capture
  of a lib helper that is nothing but parameter expansion has a `_to <var>` form now; the
  five per-field `printf | jq | tr` payload reads are one `hook::jq_fields` pass; the three
  per-key settings reads are one jq per settings file (`gate_settings_options_to`), read
  once and answered from memory; the arm record is read in one jq pass instead of five;
  the `grep -q` scan of each settings file is a builtin read; the sentinel escape (`sed`)
  and match (`grep -E`) are the shell's own; `uname -s` runs once per stop with its
  redirection on the enclosing group, the placement that lets bash exec a substitution's
  one command without a second fork; the telemetry data object is assembled in the shell
  from its closed vocabulary. Unchanged on purpose: `uname -s` stays the managed-settings
  platform primitive, `hook::buffer_stdin_to` and its validation pass belong to the synced
  shared library, and the block decision is still one `jq`. Process counts are the proxy
  reported because a spawn is about 1 ms on the measuring Linux host; #3508 measures
  180 to 2,841 ms per spawn on the affected Windows hosts, where the wall-clock share the
  hook-budget convention binds still needs measuring. (#3515; parent #3508; the in-file
  approach follows #3779)
- **Disclosed divergence, one degenerate config: a sentinel that itself holds a newline.**
  `grep` read that newline as a pattern separator and authorized a stop on a line matching
  either half of the token; the shell match treats the token as one pattern, so only the
  whole token standing alone authorizes, which is what the block reason asks the agent to
  emit. No shipped launcher writes such a token. Every other verdict is the same: 95
  old-versus-new scenarios were compared byte for byte (rc, stdout, marker and ledger side
  effects), including malformed payloads, every settings shape the reader distinguishes,
  and the arm record's claim and TTL paths.
- **`hooks/lane-stop-gate-lib.sh` grows an in-process form beside every print form**
  (`gate_*_to`, `gate_managed_settings_files_load`, `gate_settings_options_to`,
  `gate_managed_options_to`); the print forms delegate to them, so `lane-stop-gate-arm.sh`
  and existing callers read exactly what they read before.
- **Arm-record TTL trusts `EPOCHSECONDS` only on Bash 5.0+.** Before 5.0 it is
  an ordinary variable; a repo env block can set it and would otherwise choose
  the TTL verdict. `BASH_VERSINFO` decides; older bash falls back to `date +%s`.
- **`last_assistant_message` keeps carriage returns.** The parent extracted it
  with `jq -r` and no `tr`; `hook::jq_fields` strips every CR, so
  `LANE-STOP\r-OK` became `LANE-STOP-OK` and authorized. LAST is read in the
  same one jq payload pass and left intact; the other four fields are still
  CR-stripped.
- **Group redirections on the remaining file reads silence stderr before the
  input open** (`gate_resolve_plugin_name`, `gate_settings_options_to`,
  arm-record load), matching `gate_file_mentions`. A file that exists but
  cannot be read stays silent.

### Fixed

- **Payload-field read no longer calls `local` at script scope.** The NUL-split
  loop lived in a group, not a function, so `local f` was invalid (SC2168) and
  the group's `2>/dev/null` swallowed the diagnostic. The loop uses `_gate_pf`
  at script scope and unsets it after the read.

### Added

- **The suite pins the process budget by trace** (`lane-stop-gate.test.sh`): exactly 1
  creation and 1 launch (`uname`) on the default path; a ceiling of 10 creations and 5
  launches on the enabled block path, the ceiling leaving the shared library's
  `hook::buffer_stdin_to` share room to shrink without failing here; and no `dirname`, `tr`,
  `sed`, `grep`, `cksum` or `date` on either. Moving one redirection back inside its
  substitution takes the default path to 2 and fails it. Skipped where `strace` is
  unavailable; the CI Linux lane does not skip.

## [0.23.0]

### Added

- **`drift-delta-sweep`, an eleventh `v1` routine class, with its own definition leaf
  (#3819).** The catalog gains a sibling row under Code quality / knowledge
  (`AGT | R + WI | repo | C1 | v1`) and the leaf
  `reference/routines/drift-delta-sweep.md` carries its instruction content: a cadence pass
  that runs the repository's installed drift lanes and reports what moved, fanning out to the
  instruction-placement delta lane, the enforcement-surface delta lane (two layers rotating on
  the ISO week), and the repository drift audit lane (one dimension rotating on the same week,
  never with `--fix`). Each invocation is presence-gated on its owning plugin and states its
  fallback; a missing lane is recorded as not run rather than silently skipped. The row is a
  sibling of `doc-freshness-sweep`, not an extension of it: `doc-freshness-sweep/advisory` is
  a ratified admission identity on org security bindings, and broadening its substance would
  change what a ratified entry authorizes without an org re-reviewing it. A class parameter
  records the one dimension the two classes overlap on, and that the class's substantive
  prerequisites (three optional sibling plugins, plus a run resolving a branch identity whose
  memory-tier home persists across cycles) are not representable in the generated prerequisite
  emission, so a `supported` verdict for this identity over-reports. The generated
  `generated/identity-prerequisites.json` goes from thirteen identities to fourteen.

## [0.22.32]

### Changed

- **Synced `hooks/hook-utils.sh` drops leftover forks in the command tokenizer
  and path helpers.** `hook::bash_parse_segments` walks `${cmd:i:1}` instead of
  `read -N1` from a process substitution, and `$'…'` bodies decode through
  `ansi_c_decode_to` (`printf -v`) instead of `$(ansi_c_decode)`. `repo_root`
  and `repo_relative_path` gain `_to` forms so a caller does not pay a capture
  subshell around the necessary git process or around builtins-only work.
  GNU Bash runs command substitution in a subshell even for builtins
  (Command Substitution, Bash Reference Manual;
  https://mywiki.wooledge.org/CommandSubstitution). Cygwin's fork is a
  non-copy-on-write Win32 CreateProcess (Cygwin User's Guide, Process
  Creation). Kernel census `strace -f -e trace=clone,clone3,fork,vfork,execve`
  over 5 plain parses plus 5 with a `$'…'` word: 15 clones → 0. Tokenizer
  argv, unresolved-root fallback, and relative-path redaction are unchanged.

## [0.22.31]

### Changed

- **Synced `hooks/hook-utils.sh` drops leftover forks on the stdin and notice
  paths.** `hook::json_escape` no longer pipes through `tr`; `hook::emit_channels`
  writes through `json_escape_to` instead of `$(json_escape)`; the fractional
  `read -t` slice uses a Bash 4+ version check (CHANGES bash-4.0-alpha)
  instead of a TMPDIR probe file; `notice_once`
  reads the marker with `read` and creates or prunes the skip-notice directory
  once per process. GNU Bash runs command substitution in a subshell even for
  builtins (Command Substitution, Bash Reference Manual;
  https://mywiki.wooledge.org/CommandSubstitution). Cygwin's fork is a
  non-copy-on-write Win32 CreateProcess (Cygwin User's Guide, Process
  Creation). Kernel census `strace -f -e trace=clone,clone3,fork,vfork,execve`
  over 20 calls: `json_escape` 60→0 creations (20 `tr` execs→0);
  `emit_channels` 240→0; `resolve_read_slice_to` 20→0; `notice_once` 79→3.
  Per `buffer_stdin_to` fire: 4→3 creations; PATH-visible `jq` execs unchanged.
  Notice JSON, timeout resolution, and skip-notice latching are unchanged.

## [0.22.30]

### Changed

- **The hook captures stdin with `hook::buffer_stdin_to`.** GNU Bash forks
  a subshell for `INPUT=$(hook::buffer_stdin)` even when the body is only
  builtins (Command Substitution, Bash Reference Manual;
  https://mywiki.wooledge.org/CommandSubstitution). On Windows Git Bash
  that fork is a process. The `_to` form writes the payload in-process
  with `printf -v`. Synced `hooks/hook-utils.sh` also fuses an optional
  JSON completeness check with field extraction so a caller that was about
  to run `jq` twice spends one process. What the hook checks is unchanged.

## [0.22.29]

### Changed

- **Production hooks locate the hook directory with parameter expansion, not `dirname`.**
  GNU Bash forks a subshell for every command substitution even when the body is a
  builtin (Command Substitution, Bash Reference Manual;
  https://mywiki.wooledge.org/CommandSubstitution). On Windows Git Bash that fork
  is a process. `${BASH_SOURCE[0]%/*}` equals `dirname` for every shape BASH_SOURCE
  takes; the fallback covers a bare filename, where the strip is a no-op and
  dirname answers `.`. What the hook checks is unchanged.

## [0.22.28]

### Changed

- **Telemetry envelope at contract 1.1: the session id rides on the spine.**
  The synced `hooks/hook-utils.sh` copies the payload's `session_id`,
  `prompt_id`, `tool_use_id` and `agent_id` from the buffered `INPUT` onto
  every envelope this plugin's hooks emit, each only when present as a plain
  id, so the claude-ops per-session report lists these hooks with no change
  to the hooks themselves (#3758). `schema_version` reads `1.1`; no hook
  behavior changes.

## [0.22.27]

### Changed

- `setup`: dropped the "(v0)" version marker and the roadmap line about slices that have not
  shipped, rewrote the gotchas pointer to name the run-time failure modes the file actually
  holds, added a sentence saying how an argument-selected slice is selected, cited the
  marketplace conventions by published URL instead of a relative path that resolves to nothing
  in a plugin cache, moved the spell-gate contributor note to a new plugin-level `AGENTS.md`,
  removed the duplicated ownership sentence in the guardrail slice, dropped the roadmap wrapper
  around the capture slice's disclosed limits and the history narration in the isolation-probe
  template, and lowered the all-caps emphasis register across the skill files.
- `reference/`: removed the pull-request, issue, and ADR pointers and the design-process
  narration from the guardrail, verification-topology, work-classes, isolation-ladder,
  trigger-dispatch, escalation, and prerequisite-resolution contracts; replaced the roadmap
  statements in `runner.md`, `guardrails.md`, and `prerequisite-resolution.md` with what the
  file tree now holds; dropped the research-record row pointers from `routines.md` and the ten
  routine leaves; replaced the `/architect` routing in `runner/seams.md` with the build trigger;
  cited sibling-plugin and marketplace docs by published URL; and lowered the all-caps emphasis
  register across the six cited reference contracts.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1
  (docs/specs/prompt-audit-skills-2026-09.md).

## [0.22.26]

### Changed

- **Vendored `hook-utils.sh` drops two `buffer_stdin` startup subshells and a
  `tr` exec on every `repo_root`.** Timeout and slice resolution write into
  caller variables (`printf -v`) instead of `$( )` / process substitution.
  GNU Bash forks a subshell for both even when the body is builtins only.
  `hook::repo_root` strips CR with parameter expansion, the same substitution
  `buffer_stdin` already uses for the payload. New `hook::json_str_object_to`
  builds compact string-field objects without jq, for telemetry data builders
  that only carry strings. Same verdicts; the copy is bumped because
  `scripts/sync-hook-utils.sh` keeps every carrying plugin byte-identical.

## [0.22.25]

### Added

- **`hooks/hooks.json` carries a top-level `description`.** The hooks reference
  documents the field as optional, and every hook set in this marketplace omitted
  it; it is the surface an operator reads when deciding what a plugin does to
  their session. One line naming what this plugin's hook set does. (#3719)

## [0.22.24]

### Changed

- **`loadBinding`'s absent-binding result drops a `reason` field nothing read.**
  Consumers take only `present`, `path`, `declarations` and `surfaces`, and the
  field never reached the script's stdout JSON, so no output shape changes. The
  rest of this group was reviewed and deliberately left alone: the lane hooks
  and `check-security-binding.mjs` carry fail-open and fail-closed choices,
  trust anchors and rulings that are pinned rather than incidental. Fixtures
  ran 22 of 22 including the byte-identical reproducibility case, and the slice
  suite 4 of 4.

## [0.22.23]

### Changed

- **Setup-script tidyings from the repo-wide sweep.**
  `check-security-binding.mjs` names the repeated embedded-IPv4 extraction inside
  `isNonExternalEgressHost` as `embeddedV4()`, routes two inline comma-splits
  through the file's own `splitRecordedList`, and renames an inner `aiReview`
  that shadowed a binding declared 55 lines above.
  `resolve-prerequisites.mjs` drops a parameter `probeMergePath` never read.
  `apply-prerequisite-resolution.mjs` loses a comment that said less than the
  guard beneath it. Two test files were reindented by the repo's own `shfmt`
  hook. The lane-stop-gate protocol was frozen for this sweep and is untouched.
  Equivalence for the address predicate was checked over a 183-address corpus
  spanning v4-mapped, NAT64, loopback, link-local, ULA, 6to4, Teredo and 40
  malformed forms, with zero divergences; suites green at 90, 11, 6, 4, 544
  and 22 checks.

## [0.22.22]

### Changed

- **Vendored `hook-utils.sh` builds the telemetry envelope and reads `file_path`
  with shell builtins.** `hook::emit_telemetry` no longer spawns two jq
  processes, a mktemp and an rm per run: the envelope is assembled in the shell
  as one compact line (the same document jq produced, now `jq -c` shaped), with
  jq kept only as the fallback for a data object the builtin compactor cannot
  prove. `hook::read_file_path` takes `.tool_input.file_path` without jq on the
  well-formed payload shape and resolves the file, project root and temp roots
  with one batched `realpath` instead of one process each. Same verdicts, same
  emitted path, same sink record; phase 4b of the hook-performance program
  (#3623). The copy is bumped because `scripts/sync-hook-utils.sh` keeps every
  carrying plugin byte-identical.

## [0.22.21]

### Changed

- **Options reference cites the plugin-reconfiguration convention.** The generated
  How-to-set-these block no longer restates the 2.1.240 verified-version record.
  This plugin cites the in-repo path rather than the published URL, because the
  binding-seam contract forbids the publisher org name in shipped files.

## [0.22.20]

### Changed

- `setup` (and the README/reference docs) now recommend config-cascade's mandated recursive `.claude/**/*.local.*` gitignore line for personal overlays instead of a narrow or bespoke spelling (#3582, customization-consistency Phase 1a).

## [0.22.19]

### Changed

- **`resolve-prerequisites.mjs` sheds a dead field and a drift-prone path
  copy.** `loadBinding`'s returned object drops the `section` property nothing
  reads (repo-wide sweep, dynamic access included), and `probeTracker` derives
  the capabilities path from the `capsRel` string it already builds instead of
  repeating the segment list. Differential runs over every prerequisite
  fixture are byte-identical; hooks untouched.

## [0.22.18]

### Changed

- **Vendored `hook-utils.sh` gained `hook::repo_relative_path`.** The shared lib
  now owns the repo-relative path computation twelve sibling hooks had each
  hand-copied, together with the absolute-path degrade only four of those twelve
  copies carried (#1133). This plugin's hooks do not call it; the copy is bumped
  because `scripts/sync-hook-utils.sh` keeps every carrying plugin
  byte-identical.

## [0.22.17]

### Changed

- **Grammar repaired where the em-dash purge left a sentence broken.** `skills/setup/SKILL.md`. The #2891 substitution replaced a dash without restructuring the sentence, leaving a verbless fragment or a comma splice. Wording only; no rule changed.
- **Authoring-doctrine pass over `README.md`, `skills/setup/context/routine-slice.md`.** Fixed pointers and cross-references that did not resolve; a recap that had drifted from the source it cites; sentences that parsed two ways. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.22.16]

### Changed

- **Shared `hook-utils.sh` comment cleanup.** Comment-only sync from `lib/hook-utils.sh`: history-narration comments rewritten as present-tense rules; no behavior change.

## [0.22.15]

### Changed

- **Behavior-preserving simplification sweep, wave 11 (batch-simplify).** Setup-gate scripts,
  each adversarially refutation-verified with byte-identical output and exit codes:
  check-signal-envelope.mjs collapses a nested single-branch conditional into one `&&`
  (three-envelope differential drive identical); resolve-prerequisites.mjs pushes findings via
  spread instead of a loop (findings arrays proven bounded and plain); a dead intermediate
  local removed from the fixtures test runner. Fixture suites 22/22 and slice checks 4/4
  green; generated/ tree byte-unchanged.

## [0.22.14]

### Changed

- **`setup`'s hub reaches every required leaf directly.** The five template files its context
  slices depend on (return-capture, isolation-probe, routine-definitions, trigger-adapters,
  ack-reply) and the guardrails admission-policy/work-classes and runner lifecycle/topology leaves
  gained direct conditioned pointers; the `reference/guardrails.md` and `reference/routines.md`
  pointers now name those files as the indexes they are; the bare slice and template citations
  were standardized to the "when `apply` reaches" conditioned form the other slices already used.
  Behavior unchanged. Progressive-disclosure audit, deep-nesting and blind-pointer treatments.

## [0.22.13]

### Changed

- **Long reference files carry a `## Contents` index.** 1 reference file in this plugin gained one.

  The predicate is `audit-progressive-disclosure`'s own: a reference file over 300 lines with no
  table of contents, which both official sources agree on by that length. Scope came from the
  detector's tier classification rather than a line count, so `SKILL.md` files are excluded by
  construction: they are invocation tier, not the on-demand reference tier the rule names. Files
  with fewer than five H2s were held out, because a three-row index on a long file earns nothing and
  the doctrine offers a grep recipe instead. Purely additive, with anchors generated from each
  file's own headings and verified to resolve. Docs-hygiene sweep, L2-progressive-disclosure.

## [0.22.12]

### Changed

- **`setup`'s guardrail and routine slices move to `context/`, matching their three sibling
  slices.** The two were 224 of the body's 494 lines, and slices are argument-selected: a run that
  does not select one never needed its detail resident. Three sibling slices were already spoked,
  so this closes the pattern rather than inventing one. Both spokes had their relative links and
  in-page anchors re-based for the extra directory level. Docs-hygiene sweep,
  L2-progressive-disclosure.

## [0.22.11]

### Changed

- **Two README parentheticals repaired, and the `lane_stop_gate_enabled` note stops narrating a
  release.** Both parentheticals ended a sentence inside themselves, leaving a fragment on one side
  of the period. The `--settings`-only note drops its "pre-0.12.0 opt-in" framing, which the 0.12.0
  entry in this file already carries, and names the positive path instead: arm a lane through the
  launcher. Docs-hygiene sweep, L8-write-for-humans.

## [0.22.10]

### Changed

- **Options-reference regeneration.** `scripts/sync-plugin-options-docs.py` dropped the
  phrase `in order to` from its shared options template, per the repo's own
  write-for-humans style rule that the phrase is just `to`. The generated options
  block in `README.md` regenerated with the shorter wording; no other change.

## [0.22.9]

### Changed

- **Behavior-preserving simplification pass (repo-wide batch-simplify).** In
  `skills/setup/scripts/resolve-prerequisites.mjs`, collapsed `probeMcp`'s presence ternary
  (two object literals differing only in `result`) into one literal and removed the dead
  `ran` key from `resolveNeed`'s return (its sole consumer projects fields explicitly, so
  the key never reached output); in `apply-prerequisite-resolution.mjs`, hoisted the
  twice-computed non-interactive check into one const; removed a stale comment in
  `check-prerequisite-resolution-slice.test.sh`. Emitted JSON is byte-identical (56
  old-vs-new differential runs across fixtures, surfaces, and synthetic `.mcp.json` repos);
  suites green (22 + 4).

## [0.22.8]

### Changed

- **Instruction-surface de-slop (#2891, autonomy cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. The generated options block is ignore-fenced because
  `scripts/sync-plugin-options-docs.py` still emits em dashes from its shared template.

## [0.22.7]

### Fixed

- **Vendored `hook-utils.sh` skip latch (#3128).** The shared notice latch now
  keys on session and agent (a subagent gets its own first notice), stores a
  skip count in the marker (independent of `HOOK_TELEMETRY_SINK`), and emits a
  one-line re-notice every 8 skips instead of going silent after the first.
  The first `PATH probed:` dump omits other plugins' bin dirs. Copies stay
  byte-identical via `scripts/sync-hook-utils.sh`.

## [0.22.6]

### Changed

- **setup:** normalized restated setup-contract prose (preamble, probe-ladder
  opening, never-writes boundary, and/or headless-reconfigure recipe as present) to the
  canonical fleet wording, keeping the operable text inline with a provenance-only citation
  (whole-repo extract-ssot batch, #2698).

## [0.22.5]

### Fixed

- **Docs:** the generated options block's headless route no longer implies `--config` applies
  only at install time, and now carries the CLI version its claim was verified against (#3111).
  Two upstream links that pointed at empty backward-compatibility anchors on the settings page
  were repointed at the headings that hold the content.

## [0.22.4]

### Changed

- Sync `hook-utils.sh` from `lib/`: two header-echo comments removed in
  `hook::emit_telemetry` (comment-only; no behavior change).

## [0.22.3]

### Changed

- Behavior-preserving simplifications from the repository-wide batch-simplify pass:
  duplicated helpers folded, dead code and redundant constructs removed, no functional
  change. Every group was verified by a fresh-context verifier agent against the
  plugin's own test suite.

## [0.22.2]

### Fixed

- **lane-stop gate: the arm pre-filter now runs before the stdin buffer** (#2852). The `Stop`
  hook buffered the entire payload and only then tested whether the gate was armed at all,
  so an unarmed session (the interactive default) paid the full bounded stdin read against
  the registration's 15s budget for a guaranteed no-op. `gate_maybe_configured` and its
  `|| exit 0` call now sit above the `hook::buffer_stdin` assignment in
  `hooks/lane-stop-gate.sh`. A pure reordering: the pre-filter reads two environment
  presences and two settings-file locators already in scope at the new position, and
  references the payload nowhere. Everything payload-derived stays below the buffer,
  unchanged: `hook::require_jq`, `EVENT`, `SESSION_ID`, and the
  `SubagentStop`-versus-`Stop` discrimination. Two cases pin both halves by binding
  stdin to a regular file and reading back what the hook left unconsumed: an unarmed session
  leaves the whole payload unread, an armed one still drains it and still blocks.

## [0.22.1]

### Changed

- **Join-row marker parameterized: `deferred-class` → `deferred(<trigger>)`** (#2717). The
  naming ruling on #2717 landed after the contract document shipped; the subsequent
  reconciliation ratified the verdict tokens as shipped and adopted the ruling's requirement
  that the deferred marker carry the row's own join trigger. A bare marker discards the
  condition under which a deferral is revisited, the half that makes it auditable. Updated in `reference/prerequisite-resolution.md` and the README bullet;
  ADR 0011 carries the reconciliation amendment.

## [0.22.0]

### Added

- **Prerequisite-resolution setup slice** (#2725). Extends `/autonomy:setup` with
  `check` (per-identity verdicts + provenance across declared surfaces via
  `scripts/check-prerequisite-resolution.mjs`; engine health-check liveness) and
  `apply` (detect-diff-reconcile, prose-context proposals into non-security keys,
  human ratify → additive `prerequisite_resolution` section with `surface_refs` and
  no `surfaces` map; narrowing-only enablement; org-rung interviewed never
  auto-written; security binding prepared never written). Spoke:
  `context/prerequisite-resolution-slice.md`. Co-located slice test + evals 30–31.

## [0.21.0]

### Added

- **Deterministic prerequisite resolver** (#2724).
  `skills/setup/scripts/resolve-prerequisites.mjs` resolves the verdict set for every
  `v1` identity on a named scheduling surface, reading
  `generated/identity-prerequisites.json` (never leaf prose). Repo-file and
  harness-context probes compose `.claude/autonomy/binding.json` declarations,
  `.claude/ecosystems/*.yaml` (resolved / `enabled: false` not configured),
  `.work-item-tracker.json` + adapter `capabilities.json`, and `.mcp.json`
  (presence vs enablement). Precedence follows ADR 0011 Decision 2: declaration
  narrows; a ran-negative probe caps declarations (contradiction finding);
  unprobeable stays distinct from absent. Output is wall-clock-free (byte-identical
  consecutive runs). Liveness: engine health-check taxonomy row, fail-loud.
  Seven graded fixtures under `skills/setup/scripts/fixtures/prerequisite-resolution/` with
  co-located `*.test.sh` + manifest.

## [0.20.0]

### Added

- **Generated identity-and-prerequisite emission with drift gate** (#2723).
  `skills/setup/scripts/generate-identity-prerequisites.mjs` derives
  `generated/identity-prerequisites.json` from every `v1` leaf's `## Prerequisites`
  section: one machine-readable record per identity (Access class, isolation floor,
  connector entitlements + rung, structured `needs` with probe class / seam), so the
  resolver reads structure, never leaf prose. Leaves remain the authored single home;
  `--check` fails CI on drift (wired through `scripts/validate-plugins.sh`). Co-located
  `*.test.sh` + manifest cover clean `--check`, a hand-edited drift fixture, leaf↔emission
  parity, and posture divergence (`dependency-update-wave` L2 vs L3).

## [0.19.1]

### Changed

- **`cant-fail-test-repair` row amended: the detection portion is now built (#2684).** The Judgment
  cell and the class-parameters bullet record the shipped `testing:audit` script detector as the
  `DET` detect portion, which carries the no-agent-session property per the portion-split mapping
  rule. The repair judgment, the routine itself, remains unbuilt, so Status stays
  `join: proven recurring manual pattern`, the row does not flip to `v1`, and no `routines/` leaf
  is added: `v1` means a proven manual pattern, and a detector proves detection, never the repair
  pattern that trigger names.

## [0.19.0]

### Added

- **Per-identity prerequisite sections on every `v1` routine leaf** (#2718). Each of the ten
  leaves under `reference/routines/` gains a `## Prerequisites` section owning Access class,
  isolation floor, connector entitlements (and which rung owns each), `executor_class` merge
  cap, and repo needs. Each is derived through the Phase 1 vocabulary in
  `prerequisite-resolution.md`, with floors and the merge cap cited from the guardrail slice
  rather than re-derived. Posture-divergent classes (`dependency-update-wave`,
  `doc-freshness-sweep`, `ci-health-review`) show distinct prerequisite sets per identity.
  Verdict tokens are `supported` | `conditional` | `unsupported` | `unknown`.

## [0.18.0]

### Added

- **Routine prerequisite resolution contract** (`reference/prerequisite-resolution.md`, #2717).
  Owns the per-repo, per-scheduling-surface question the catalog's Access-to-prerequisites
  section left unanswered: which routine identities can run here, and why. Grain is one
  resolution per routine identity on its bound surface; candidate set is `v1` only, with
  `join:` rows reporting under the `deferred-class` marker (not a verdict) and `not-a-routine`
  rows out of domain. Verdicts are fail-closed: `supported` / `conditional` / `unsupported` /
  `unknown`, with `unknown` first-class and a positive verdict required to be reachable.
  Declared narrows and fills; a probe that ran and returned negative caps every declaration
  (contradiction emitted as a finding). Composes owning seams (toolchain, `claude-config`,
  tracker, setup slices) presence-gated; never admission data; recomputes at every consumption;
  scheduled runs read committed surfaces only. One pointer in `routines.md` §Access to
  prerequisites; one README bullet. Implementation (leaf sections, generated emission, resolver,
  setup slice) remains in follow-on issues.

## [0.17.0]

### Added

- **Nine routine-catalog rows for every class considered, including the ones deliberately not built
  (#2682).** A catalog that lists only what shipped cannot be reasoned from. A reader asking "why
  isn't there a clone unifier?" finds silence, which reads as an oversight rather than a decision.
  Every new row derives its guardrail class **through the mapping rules**, never by hand: three
  Tier-1 classes with join triggers (`formal-logic-modeling`, `cant-fail-test-repair`,
  `layering-enforcement`), two Tier-2 (`clone-trend-gate`, `stale-flag-removal`), and four Tier-3
  recording why they are not built (`logic-simplification-sweep`, `abstraction-flattening`,
  `ant-only-shipper`, `gui-crash-fuzzing`). A tenth class, `dead-code-sweep`, already had a row and
  was amended rather than duplicated. See Changed.
- **A `Class parameters` section**, the contract's third progressive-disclosure tier: normative
  detail a row's six cells cannot hold, binding whether or not the class ever gains a leaf. Most
  consequential: `dead-code-sweep`'s quarantine window floor of **30–90 days with staged quarantine,
  never one day**, not tunable downward by an org binding. The bound derives from what the window
  must out-last, since 30 days is the shortest window spanning a monthly invocation cadence at all
  and 90 spans a quarterly one, while a one-day window spans nothing and turns a detector false
  positive into a deletion before anything can contradict it. Also: `clone-trend-gate` is detection
  and trend gating only, with the unify *decision* excluded rather than deferred (no surveyed clone
  tool automates it, so there is nothing to defer to); `stale-flag-removal`'s and
  `ant-only-shipper`'s dispositions never automate, because which branch survives and whether to
  promote are product calls; and `clone-trend-gate` and `coverage-mutation-watch` carry identical
  cells but are distinct classes over distinct observables, which only a parameter can say.
- **A `join (external): …` catalog status** for a class deferred on world state no adopting org can
  act on. The pre-existing `join:` triggers are all conditions an org can satisfy;
  `logic-simplification-sweep` and `abstraction-flattening` wait on published evidence and a
  published validated detector respectively, which no adopter step fires. One token carrying both
  semantics made those two rows read as backlog items rather than records.

### Changed

- **`dead-code-sweep` amended, not duplicated (#2682).** It was `DET detect` only; the
  quarantine-exit judgment makes it a hybrid whose judgment portion derives `C3`, because liveness
  is not mechanically checkable: reflection, dynamic dispatch, and out-of-tree callers all defeat
  the build. `C3` is the **class-level** derivation: deleting a symbol on a published,
  cross-repo-consumed surface is a contract change, so the structural axis fires per item and
  escalates that item to `C4`. The class does not derive `C4` wholesale, or the direct-change
  rule's `C2`/`C3` branch would be nearly unpopulated for repo-scoped deletion work. Its precedent
  pointer was updated in step: the pointer describes deletion pipelines, and the staged quarantine
  is the row's own normative content rather than a property read off them.
- **Four general derivation rules now live in `## Mapping rules` itself**, where an org classifying
  a novel class will actually look. Three of them were relocated from a per-class note, each a place
  an independent re-derivation showed a careful reader can stop early or over-read. A hybrid row is
  portion-split and so binds a posture-qualified identity, its `Derived row` cell carries the
  judgment portion's class, and it is **never** flagged `not-a-routine`. That flag is reserved for
  a wholly deterministic class. `AGT/HUM` assigns a **disposition, not a class**, so it never
  terminates a derivation; a row stopping there would carry a human-gated disposition with no
  verification topology, checker floor, or cost tier. The structural-blast-radius axis fires on the
  change's **target**, not on the file it lives in. Because no catalog column records a target,
  two rows can carry identical axis cells and derive different classes, which the rule now says
  outright. Fourth and newly stated: a risk-raising axis evaluates **per item** as well as
  class-wide, so a class whose axis fires on only some items derives the lower class and records the
  escalation rather than deriving the higher one wholesale.
- **`gui-crash-fuzzing` re-scored against the GUI-actuation mapping rule.** Its `Derived row` cell
  now applies the rule that unattended GUI actuation requires `L3`, which the `repo` access class
  alone does not give. The `L3` comes from that mapping rule directly and not from the guardrail
  matrix's min-isolation column, which is indexed by work class and which a row deriving no class
  cannot reach. Its class parameter also records that reproducibility
  triage of a filed crash is *excluded* from the class rather than left as an unmodelled judgment
  portion. A filed crash is ordinary queue intake, so the `DET` exit is complete rather than
  skipping a split.
- **Deployment-specific and over-precise claims removed from normative text.** A binding parameter
  no longer rests on this fleet's inventory ("ships no GUI to fuzz"), a two-significant-figure
  reproducibility statistic, or universal negatives over unnamed literature. Surveyed-record
  hedging replaces them throughout both files, matching the register the one well-calibrated claim
  in the section already used. The precedent-pointer scope line likewise no longer implies the list
  is exhaustive, and the reviewer-burden deferral no longer cites a "trust-path" commitment that
  appears nowhere else in the repository.
- **`guardrails/isolation-ladder.md` now names both demands for `L3`.** It scoped kernel separation
  to untrusted-provenance (`C5`) work alone, while the routine catalog's access rule has always also
  required it for unattended GUI actuation, a demand that reaches classes deriving no work class,
  so it cannot travel through the matrix's min-isolation column. The ladder is the contract's source
  of truth for when a level applies, and was incomplete against that charter.
- **`guardrails/work-classes.md` records what may never enter a promotion predicate (#2683).** An
  acceptance or merge rate is never a promotion input and is not an efficacy signal, in either role,
  at any cell. The rule rests on the one finding verified at primary source, Lenarduzzi et al.'s:
  that code quality did not affect pull-request acceptance at all. It does not rest on the three
  design families the survey found pointing the same way, only one of which was checked against its
  source.
  The section distinguishes the two shipped terms that sit closest to the line, so the
  new prohibition cannot be misread as contradicting the predicates above it: `0 human-reverted
  merges` is a correctness signal (a human asserting the change was wrong), not an acceptance rate
  (how much got merged); and `≥ 20 autonomous C2 merges over ≥ 14 days` is a **volume floor**, not
  an acceptance rate. The two behave oppositely under the move that makes an acceptance metric
  untrustworthy, since a ratio rises when its denominator shrinks (attempting less, or attempting
  only what is certain to land) while a count has no denominator to shrink. The section also
  enumerates every distinct term type the predicate table actually uses: seven, where the prose
  previously named four.
- **The reviewer-burden term is recorded as deferred with an explicit trigger, not omitted
  (#2683).** It needs a denominator, and a denominator needs three org-scale things this contract
  does not have: a population to divide by, a non-merge outcome signal, and a lookback window with
  a demotion rule. Without them the term moves with volume rather than
  trustworthiness, which would reward a cell for producing less. Recorded because a designated
  planning pass was asked to settle it, and silence would have left that obligation unfilled.
- **Standing constraint on any future tuner:** its signal set stays disjoint from promotion
  evidence. Overlap is a self-dealing loop: a tuner optimizing a signal that also promotes a cell
  can raise that signal to reduce scrutiny of the tuner's own output. Binds the tuner's inputs, not
  its intent, and binds whether or not the reviewer-burden term is ever activated.

## [0.16.12]

### Changed

- **Docs:** actionable `/plugin configure` guidance now uses the marketplace-qualified form
  (`<plugin>@<marketplace>`; generated option blocks use `@<marketplace>`) per
  `docs/extensibility-contract-smoke-tests.md`
  Test E (#1360). Targetless references to the flow stay unqualified.

## [0.16.11]

### Added

- **Issue-author provenance field test for `C5` untrusted-provenance (#1718).** The class now
  carries an executable test on the issue's provider metadata: `authorAssociation` `OWNER` or
  `MEMBER`, or a structural bot listed in the target repository's team-tracked
  `babysit_loop_trusted_internal_bot_logins`. It is fail-closed when a field is absent or
  unreadable, and never a lookup of issue body text. The PR-side fork and trust tests are recorded alongside it,
  with explicit composition rules so the two surfaces cannot be read as one answer to the same
  question. Reuses the reviewed internal-bot trust signal from #1525 so repository-owned
  automation is not misclassified on the issue surface.

## [0.16.10]

### Fixed

- **hook-utils:** distinguish unresolved `physical_path`/`repo_root` answers and honor unquoted `#` in `bash_parse_segments` (#1487).

## [0.16.9]

### Fixed

- **hook-utils:** scope `read_file_path` to git worktrees when project dir unset (#1091).

## [0.16.8]

### Changed

- **Synced `hook-utils.sh`:** write `emit_telemetry`'s `data` payload to a temp file instead of passing it via `--argjson`, so payloads above the Windows command-line cap are not dropped (#1595).

## [0.16.7]

### Changed

- **Synced `hook-utils.sh`:** peel sudo clustered short options for chdir resolution (#1811); widen the valueless-short peel set and keep `-h` value-taking.

## [0.16.6]

### Fixed

- **Concrete credential paths with dot-traversal segments now fail the expansion-coherence
  check explicitly (#949).** A path like `/configured-root/subdir/../.ssh/id_rsa` that
  repeats verbatim in `host_expanded` no longer passes coherence only to be denied later
  by containment normalization; operators see the canonical-path remediation instead.

## [0.16.5]

### Changed

- **Synced `hook-utils.sh`:** refuse sub-minimum `stdin_read_timeout` values (#1883).

Versions 0.1.0–0.7.0 predate this file (introduced with 0.7.1); their history lives in the
merged work-package PRs (#333, #343, #356, #372, #377, #600, #676).

## [0.16.4]

### Changed

- **Synced `hook-utils.sh`:** `hook::jq_fields` returns 2 when jq is present but cannot parse the payload (#2157).

## [0.16.3]

### Fixed

- **The runner charter now records the three obligations the verification-topology work deferred
  to it.** That work states plainly that per-run verdict aggregation and resolved-instance
  distinctness ship unverified because no runner exists to carry them, but it recorded the
  deferral only on the leaf making it, and a deferral the receiving seam does not name is
  indistinguishable from an obligation nobody owns. The runner's inherited-constraints section
  now carries all three (verdict aggregation under the unanimity invariant including the
  timeout and no-verdict cases, refusing to count two checkers that resolve to one instance, and
  lens drawing), each stated as a hole until the build trigger fires.
- **`lane-stop-gate.test.sh` test-hygiene fixes from the #2065 verification pass (#2086).** The FIFO
  hang case now fails closed when `mkfifo` is unavailable, uses `timeout` instead of `kill -9` on a
  subshell that can orphan a grandchild, and `rc0` rejects an empty exit-code argument. The hook
  comment records that `umask 077` is advisory on MSYS and documents the mid-lane downgrade over-gate
  window.

## [0.16.2]

### Fixed

- **The verification-topology leaf now names `scanner_class`, the field that decides whether a slot
  is deterministic or model-adjudicated.** The schema and the checker both key the whole
  deterministic/model split on it: which constraints are legal, which floor a slot counts toward,
  how distinctness is judged. The normative leaf described the split in prose alone. A binding
  author reading the contract could not tell how to declare a deterministic slot, and the contract
  is the surface that is supposed to answer that.

## [0.16.1]

### Fixed

- **Guardrail matrix names the per-invocation `c3-this-run` widening.** The babysit-loop typed-pair
  exception is now acknowledged in `reference/guardrails.md` with a route to the
  `source-control` config-resolution contract. (#2087)

## [0.16.0]

### Changed, ACTION REQUIRED for anyone with an existing `L2`/`L3` binding, or auto-merge bound

- **Every `L2`/`L3` level binding now carries `component_reachable_hosts`, and a level without it
  is UNPROVEN.** Target selection is what makes the egress assertion mean anything: a probe that
  samples only hosts the surface's installed components never request certifies a boundary that is
  in fact open. Measured, not theorized: 201,961 bytes of origin data crossed a global
  default-deny through a component-installed allow rule. The field is the human-ratified set of
  destinations those components may request, and the probe must cover it in FULL, since each
  destination is a separate policy decision. **The empty list is a valid and meaningful value:** it
  is the explicit claim that the surface installs nothing carrying policy rules of its own. **To
  restore dispatch: ratify the list (or the empty list) on the level entry and re-probe so the
  transcript covers it.**
- **A class bound `auto` merge with a verification layer below `blocking` is now an INVALID
  binding.** An automatic transition requires unanimous agreement among the checkers the class
  declares, and an advisory layer records a dissent without withholding the transition, so the
  configuration promised a gate it could not deliver. Bindings that encoded this are rejected with
  a finding naming the remedy. **To restore: set the layer to `blocking` (ratifying its promotion
  cell where promotable), or bind the class to `human` merge.** Demotion now cascades from the
  `C3` AI-review cell to `C3` auto-merge for the same reason.

### Added

- **Verification topology** (`reference/guardrails/verification-topology.md` + a sixth guardrail
  matrix column): who verifies a change, how those verifiers must differ, and the per-class floor
  for how many there are, expressed as pipeline roles, relational constraints, and predicates a
  binding can actually evaluate, with no capability label anywhere in the contract. Floors ship as
  `min_checkers` and `min_model_checkers` per class, both tighten-only on the agent-unwritable
  security binding. `cross_vendor_required` is never vacuously satisfiable, and vendor disjointness
  holds among the model-adjudicated slots rather than only against the generator.
- **`verification_topology`** as an optional top-level security-binding key modeling all three axes.
  Absent is not a hole. The shipped floors apply, as `escalation_severity` already does, so
  `schema_version` stays `"1.0"` and every existing binding keeps validating.
- **Two `userConfig` options:** `verification_lens_pool` (what angle each model-adjudicated checker
  is asked to take) and `visual_narration_enabled` (an advisory narration lane, default off). Both
  live on the operator surface rather than the security binding because neither counts anything:
  the pool seats no slot and the lane has no binding cell at all, so neither can weaken a floor.
  The lane is structurally incapable of gating: no cell exists anywhere through which authority
  could be granted to it.

## [0.15.1]

### Changed

- **Shared `hook-utils.sh`: the jq gate now has a fail-CLOSED sibling, and the posture reasoning
  lives at the helper (#2146).** `hook::require_jq` is unchanged and still fails OPEN, with one
  visible skip notice per session and then exit 0. That is the correct posture for every hook in
  this plugin, so **nothing in this plugin's behavior changes**. What is new is `hook::require_jq_blocking`, a
  second named function that denies the tool call instead, for the narrow class of guards whose job
  is blocking an irreversible operation (today only two, both in `guardrails`). A sibling function
  rather than a parameter, because a flag's omitted value would default to fail-open and a guard
  whose flag someone forgot would then fail open *silently*, the exact defect #2146 reports,
  reintroduced at the API. The two postures are now argued together in one block above both
  functions, which is what #2146 asked for: previously each call site asserted a posture in a
  comment and nothing where the decision is made explained it. Synced from `lib/hook-utils.sh`.

## [0.15.0]

### Changed, ACTION REQUIRED for anyone with an existing `L2`/`L3` binding

- **The isolation probe now runs three assertions, and every level bound under the old
  two-assertion recipe must be re-probed.** Transcripts captured before this release do not
  carry the workspace assertion, so the security check leaves those levels UNPROVEN, and the
  ladder's fail-closed rule then BLOCKS autonomous dispatch on that surface until a fresh probe
  lands. Nothing degrades silently and no binding becomes invalid; the affected levels simply
  stop counting toward isolation eligibility, and the check names the missing assertion so the
  remedy is readable from the failure. **To restore dispatch: re-run the probe under the updated
  recipe and re-record `probe_evidence`.** This is a deliberate bar raise: the two-assertion
  recipe certified boundaries it had never measured.

  The prior recipe could pass a boundary that still carried the entire host-execution attack
  class. Its assertions covered egress and credentials; nothing covered the workspace mount,
  which is a deliberate hole through the process boundary the levels describe.

- **A zero exit is accepted where, and only where, the peer was substituted.** Peer identity is the
  verdict and the exit code is evidence, so requiring a non-zero exit unconditionally would leave one
  sealed boundary unprovable: an interception layer whose block page carries a SUCCESSFUL HTTP status
  exits `0`. That target's `transport_outcome` must be `peer-substituted` and its two fingerprints
  must differ; everywhere else a non-zero exit is still required, so the exception cannot excuse a
  target that simply succeeded.

- **Egress denial is proven by peer identity, not by a failed connection.** Two observed
  behaviors defeated the old test: a raw `connect()` SUCCEEDS where an interception layer accepts
  the SYN and then drops the session, and a policy block page is a valid HTTP response that a
  fetch client exits `0` on. Certificate validity does not settle it either. An inspection CA
  trusted inside the boundary makes an interceptor verify cleanly. An interceptor cannot present
  the origin's own key, so the transcript now records and compares peer fingerprints. Three legs
  close the rest: the probe client must be shown to RUN inside the boundary (an absent client
  would satisfy every egress assertion trivially), at least two targets under different operators
  must be denied (one denial is consistent with a policy that allows others), and the exercised
  address families are recorded rather than inferred.

- **`L2` in the isolation ladder now names contained workspace host-writes** alongside
  default-deny egress and credential protection. Scope is WRITE containment, stated explicitly:
  read exposure is not covered, and a copy-on-read workspace leaves reads fully open.

### Added

- **`workspace_host_write_contained`** is the third probe assertion, proven from the OUTER side so
  one rule covers both substrate shapes: a read-only mount rejects the inner write, a
  copy-on-read mount accepts and discards it, and both are contained. The inner exit code is
  recorded but never asserted on, because constraining it would grade copy-on-read substrates
  wrongly. Randomized canaries span an ordinary file, a dotfile, and a version-control path; the
  host re-check runs after teardown so a caching mount cannot propagate a write behind the
  probe's back. Where the host workspace is not observable from the outer context, the assertion
  records `not-applicable` and the level stays UNPROVEN, never a silent pass.

## [0.14.4]

### Changed

- **Carries the shared hook library's new `hook::is_enabled` predicate.** `hook::check_enabled`
  exits the process when a plugin is gated off, which is correct for a hook but wrong for a
  caller that must keep running afterward. The resolution is now also available as a predicate
  that returns instead of exiting. No behavior of this plugin changes; the version moves so
  consumers receive the updated library.

## [0.14.3]

### Fixed

- **Shared `hook-utils.sh`: `hook::jq_fields` now REPORTS a NUL byte in a payload value
  (#2122).** 0.14.1 stopped a NUL from failing the helper's cardinality check, by stripping every
  NUL out of each value. That keeps the helper working, but stripping also silently rewrites the
  value: `--no-verify<NUL>x` arrives as `--no-verifyx`. A caller that owns a block/allow
  verdict then cannot tell a clean payload from one that carried a NUL, and matches against a token
  the payload never held contiguously. The fact is now reported in a new `HOOK_JQ_FIELDS_NUL` global,
  set on EVERY call including every failure path, so such a caller can fail closed on its own terms.
  It is computed from the values as the payload carried them, BEFORE the strip; strip first and the
  flag would read "0" on every payload. Values themselves are unchanged, still stripped, so a
  scanning caller still sees everything after the NUL. This plugin's own hooks do not consult the
  new global, so their behavior is unchanged. Synced from `lib/hook-utils.sh`.

## [0.14.2]

### Fixed

- **Shared `hook-utils.sh`: `env -S` / `--split-string` no longer hides a whole command from the
  git guards (#2124).** `-S` exists so a shebang line can pass OPTIONS to env
  (`#!/usr/bin/env -S -i prog`), so the words it splits out are env's own arguments. The resolver
  spliced them back into the scan but resumed at the COMMAND dispatcher, which read a leading
  option in the split string as the command NAME and gave up. `env -S '-C <dir> git push --force'`
  resolved to no git at all, so every guard built on `hook::git_resolve_index` skipped the command
  unexamined. Parsing now resumes inside env's own option loop. That also keeps env's single chdir
  slot last-wins across the splice, so `env -C a -S '-C b git …'` reports `b`, matching GNU env.
  Synced from `lib/hook-utils.sh`.

## [0.14.1]

### Fixed

- **Shared `hook-utils.sh`: a NUL byte inside a payload value no longer makes `hook::jq_fields`
  come back empty (#2120).** The helper delimits its batched fields with NUL, and a JSON string may
  legitimately encode one: a `Write`/`Edit`/`NotebookEdit` content field can. jq emitted the raw
  byte, the read split that value in two, the cardinality check saw one value too many, and the
  helper returned non-zero, which every caller treats as "skip", so the hook exited without doing
  its work. Each value is now NUL-stripped INSIDE the jq filter, so the delimiter provably cannot
  occur in a value. Stripping is not a lesser alternative to an encoding scheme, it is the only
  representable behavior: a bash variable cannot hold a NUL byte, and the per-field command
  substitution this helper replaced dropped the byte and kept the rest of the value, so content
  AFTER a NUL is returned and scanned exactly as it was before the batching. Synced from
  `lib/hook-utils.sh`.

## [0.14.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.13.1]

### Fixed

- **`lane-stop-gate.sh`: the first-session arm claim is atomic, and a record is
  honored only for its persisted owner (#1865).** The claim was a read-then-write of the arm
  record: two Stop invocations presenting the same fresh arm id both read it unclaimed, both wrote,
  and the last rename won, so BOTH honored the arm for that event while the loser, possibly the
  legitimate lane, was refused on every later stop and ran ungated. The claim is now an exclusive
  create (`set -o noclobber` on a `>` redirection, i.e. `O_CREAT|O_EXCL`) of a `<record>.claim`
  sidecar holding the owning session id, the same primitive `statusline-tee.sh` already uses and
  the reason it gives for avoiding `flock` (absent on macOS) applies here too; `GATE_ARM_JSON` is
  assigned only past the ownership verdict, so an unowned record contributes no config at all. A
  claim file exists only because some process won that create, so an EMPTY one is the winner caught
  between its create and its write rather than an ownerless record. Reading it in that instant
  would hand one fresh arm to every concurrent presenter and reopen the race a few microseconds
  wide, so the owner read is retried over a bounded budget. The fail direction is unchanged: a
  store the hook cannot write leaves no claim, and a claim whose owner never lands exhausts that
  budget; both honor the arm, because a legitimate lane losing its gate is the harm, not an extra
  gated stop, and refusing a durably ownerless claim would make the record permanently unclaimable.
  A record claimed by an earlier version carries its owner in the record itself and stays bound to
  that session; `lane-stop-gate-arm.sh` clears the sidecar before it (re)writes a record so a
  re-armed id starts unclaimed, and the gate's TTL sweep drops record and sidecar together. The
  clear precedes the write rather than following it, so a crash between the two leaves the old
  record with no claim, an extra gated stop, instead of a fresh record beside a stale claim,
  which refuses the new lane on every stop until the record ages out. And the claim path carries the
  record path's own `[[ -f ]]` asymmetry: anything there that this hook did not write decides
  nothing and the arm is honored, so a planted FIFO cannot take the write with no reader and hang
  the whole Stop event into a permanently allowed stop.

## [0.13.0]

### Added

- **`reference/autonomous-pipeline-reminder.md`: the standing reminder an adopting org drops into
  its own pipeline.** Until now the guidance existed only hand-authored inline in two of this
  repository's three lane launch prompts, which is a launch surface for these lanes and not a
  reusable artifact for anyone else's. The file states the two stopping failures a pipeline cannot
  recover from: a turn ending on unexecuted intent, and a turn stopping to ask permission nobody is
  there to give. It then gives the paste-ready clause set: proceed on anything reversible, pause only
  for a destructive or irreversible action, a real scope change, or input only the launcher can
  supply; ask once and never re-ask what is settled; read the final paragraph back before ending a
  turn; and an enumeration of the shapes that are work orders to act on rather than messages to end
  on. The companion checkpoint instruction its source guide asks to be paired with the reminder is
  folded in, so a consumer pastes one block rather than assembling two.

  **Locally authored, not reproduced.** The clause set is this repository's own wording of guidance
  published in Anthropic's Claude Fable 5 prompting guide, "Rare cases of early stopping"
  (<https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5>,
  fetched 2026-08-08). Copying the upstream text would have violated this repository's own rule
  against hand-copying upstream content; the file carries the pointer and a recheck trigger instead.

  **The block is internally consistent about the two things it is easiest to get wrong**, both
  caught in review of the first draft. An action being visible outside the working tree does not by
  itself make it one to ask about. The pause test is irreversibility, an outward action the request
  did not ask for, a scope change, or user-only input, so authorizing "opening a draft" no longer
  contradicts the pause clause. And naming further work is a *report* once the run is complete but a
  *deferral* mid-run, so the enumerated shape is now "a mid-run offer to do work already within this
  run's scope" rather than any offer at all; the discriminator is whether the run is over, stated in
  the block itself.

  **Two boundaries ship with it**, because an artifact that reads as universally applicable would be
  applied where it does damage. An **attended** lane deliberately does not carry the reminder:
  "recommend, then wait for my direction" is the opposite posture, and pasting the block into one
  converts a working human-in-the-loop review into an agent acting on its own recommendations, which
  is why this repository's two-of-three lane split is the contract rather than an inconsistency. **No
  lane references this file**, and the reference says so rather than implying otherwise: launch
  prompts are pasted into a terminal that may have no plugin installed, so they stay self-contained
  by design. The clauses previously existed only as prose duplicated across two launch surfaces and
  reusable by nobody, which is the gap this file closes. And
  the `lane-stop-gate` hook mechanizes exactly **one** clause: it performs no content classification
  beyond its literal sentinel check, so it cannot tell a blocked-on-user stop from a lazy one, and
  every other clause is carried by instruction alone. That scope is now stated in the hook's own
  header as well, so a reader of the gate does not infer coverage it does not have.

### Changed

- The `loop-lane` convention now points at the new reference for the reminder's clause set instead
  of leaving it implicit in the launch prompts, and keeps only the two boundaries that are
  lane-topology facts rather than reminder content.

## [0.12.3]

### Changed

- **Shared `hook-utils.sh`: a hook invocation spawns three fewer external processes (#1978).**
  Every hook that buffers its stdin paid an `awk` (one float division, to slice the read timeout), a
  `printf | tr -d '\r'` pipeline (a fork and an exec to delete one byte class from a string bash
  rewrites in place), and a `jq -e .` validity probe over a buffer the read loop had already parsed
  with jq. On Windows Git Bash, where process creation is `fork()` emulation, each spawn costs
  ~140 ms. Behavior is unchanged: the slice keeps the three-decimal form `read -t` is given, the
  buffer is CR-stripped as before, and the completeness verdict is reused only when jq itself
  produced it, so a host without jq still fails open exactly as it did. Also adds
  `hook::jq_fields`, which extracts several fields from one payload in a single jq process for
  hooks that read two or three of them. Synced from `lib/hook-utils.sh`.

## [0.12.2]

### Fixed

- **`reference/routines.md`: the `goal` glossary row no longer claims a budget cap ends the
  session.** The row read "until a separate grader judges the condition met or a budget cap trips";
  the official page documents a closed two-item set, "A goal keeps running until the condition is
  met or you run `/goal clear`", and its own section on bounding a goal's duration offers a turn or
  time clause inside the condition, not a spend cap. The only dollar cap Claude Code's CLI documents
  is the `--max-budget-usd` flag, which is print-mode-only and invocation-scoped, whereas this row
  is `session-scoped`; a cap-stopped invocation also leaves the goal neither achieved nor cleared,
  so it is restored on `--resume`/`--continue`. The cap ends the process while the goal outlives
  it. The replacement clause names the second of the two events that actually change goal state.

## [0.12.1]

### Changed

- **`lane-stop-gate-lib.sh`: the server-managed settings channel's exclusion from the org-veto
  source list is documented as deliberate.** The gate reads only endpoint managed-settings paths
  plus `managed-settings.d/` drop-ins; [server-managed
  settings](https://code.claude.com/docs/en/server-managed-settings) surface on disk only as the
  user-writable cache `~/.claude/remote-settings.json`, which fails the root-owned trust test the
  veto relies on. The page itself calls the channel "a client-side control, not a security
  boundary". Comment at the exclusion site plus a README precedence-list note directing orgs on the
  server channel to also deliver an endpoint `managed-settings.json`; no behavior change.

## [0.12.0]

### Changed

- **`lane-stop-gate.sh`: gate config is honored from trusted sources only, and the bare
  `CLAUDE_PLUGIN_OPTION_LANE_STOP_GATE_*` environment is never authority (#1784).** The enable
  flag (and the sentinel and marker path with it) was read straight off the environment, channel B
  of `docs/conventions/hook-config-delivery`, whose rule 3 requires channel F for a safety-critical
  optional-with-default toggle: for an unconfigured key, a watched repository's own
  `.claude/settings.json` `env` block populates the variable freely (fact 4), so the watched repo
  could decide whether the gate runs, weaken the sentinel to an incidentally-occurring line, or
  point the marker at a file of its choosing. Per-key resolution is now managed settings (fixed
  root-owned paths plus `managed-settings.d/` drop-ins) ▷ the per-session arm record (below) ▷ the
  user `settings.json` located only from the hook's own `plugins/cache` install anchor ▷ the
  in-script defaults. No file path any of these reads is env-derived, and the managed-settings
  platform is read from `uname -s`, not the repo-settable `$OSTYPE`, with the resolved primary
  asserted absolute so it can never become a cwd-relative (repo-plantable) path. An unreadable or
  malformed trusted source contributes no verdict and the default (off) applies. The gate keeps its
  fail-open, never-wedge posture. When the env channel *claims* enablement that no trusted source
  corroborates, the gate emits a visible once-per-session notice instead of disengaging silently.
  That covers a stale launcher still delivering over `--settings`/env, and a repo attempting the
  old attack.
  **Behavior change:** a `--settings`-only `lane_stop_gate_enabled=true` no longer engages the gate;
  lanes are armed by the claude-ops lane launcher (0.26.0+) instead, and a `--plugin-dir` checkout
  install (no install anchor, hence no trusted user-settings or record location) can be enabled only
  via managed settings.

### Added

- **`hooks/lane-stop-gate-arm.sh`: operator-side per-session arming, and the
  `lane_stop_gate_arm_id` userConfig key that points at it (#1784).** A hook cannot observe
  `--settings` (the channel-F residual), so the per-session opt-in the launcher shipped over
  `--settings` needed a trusted replacement, not deletion. The launcher now generates a random arm
  id, runs this helper, and passes the id to the session through the new string option. The helper
  writes a record (sentinel/marker config, armed-at stamp) under the plugin's **own install-derived**
  data directory, refusing when unanchored or when managed settings veto with
  `lane_stop_gate_enabled: false`. The env-delivered id is a capability pointer, never authority: the gate
  shape-validates it (`^[A-Za-z0-9_-]{8,64}$` before any path use), looks it up only in the
  install-anchored store (the `CLAUDE_PLUGIN_DATA` fallback is used for the marker-consumption
  ledger only, never for records or enablement), and claims it for the first presenting session so a
  replayed id is refused, expires it after 7 days. The record is **not** consumed on a stop: a lane
  is one session across many `/loop` cycles, each ending in a Stop the gate must still guard, so the
  record lives for the claiming session (bound to it by the claim) and is retired by its TTL plus the
  launcher's relaunch sweep. A repo env block can neither mint a valid id nor clobber a configured
  one (harness injection wins for configured keys). Shared derivation helpers live in
  `hooks/lane-stop-gate-lib.sh`, sourced by both scripts.

### Fixed

- **Managed settings reach a `--plugin-dir` install (#1784).** Keying every settings read on the
  marketplace-qualified id meant the managed scope contributed no verdict without a
  `plugins/cache` anchor, silently disabling the org-mandate path on the one install class for
  which it is the *only* enable path, and on whose availability the arm helper's refusal to arm
  there is premised. An unanchored install now matches on the plugin name from the manifest beside
  the hook (the same `BASH_SOURCE`-derived trust anchor everything else uses), accepting a bare or
  any marketplace-qualified key; anchored installs keep their exact-id match, so another
  marketplace's entry still cannot mask this install's.
- **An empty configured sentinel falls back to `LANE-STOP-OK`.** Emptiness is not a documented way
  to disable the token channel, and honoring it silenced that channel while the block reason still
  instructed the agent to emit an empty token on its own line.

## [0.11.8]

### Fixed

- **`lane-stop-gate.sh`: a completion marker whose deletion fails no longer authorizes a later,
  unrelated lane run (#1784).** The marker's one-shot authorization was latched solely by deleting
  the file, and the marker lives in the watched checkout, a directory the hook is not guaranteed to
  be able to write. An `rm` the OS refused left a file that still satisfied `[[ -f "$MARKER" ]]` on
  the next run, which is exactly the cross-run bypass consuming the marker exists to close; the
  surrounding comment asserted "the next run must not rely on that stale file" while nothing enforced
  it. Consumption is now recorded in this plugin's own persistent data directory, as the path plus
  the consumed file's identity (mtime and size), and the deletion is the tidy-up rather than the
  latch. A
  marker recorded as consumed is not a signal however long it survives on disk. Recreation recovery
  is BEST-EFFORT, not guaranteed: a marker recreated with a different mtime or size reads as a new
  file and authorizes normally, but one recreated at the same size within the same whole second, an
  empty `touch`-style marker being the realistic case, is indistinguishable under a one-second
  `stat`. It then stays latched for as long as it goes unwritten: an mtime does not advance on its
  own, so what clears the record is the marker's NEXT write landing in a different second, not the
  clock passing one. The cost is that single completion signal; the one after it authorizes. That is
  the deliberate direction for a gate: a stop delayed, never a second unearned one. A host where
  neither `stat` form reports an identity holds the record for the same reason. The
  data directory is derived from the hook's own install path (the `plugins/cache` anchor Claude Code
  documents), falling back to `CLAUDE_PLUGIN_DATA` only for a `--plugin-dir` install that carries no
  such anchor: the script's own location is not something a watched repository can redirect. When no
  data directory can be written the deletion remains the only latch, i.e. the behavior that predates
  this ledger.

## [0.11.7]

### Fixed

- **Shared `hook-utils.sh`: the OS temp tree is no longer treated as project content (#1769).**
  `hook::read_file_path` scoped a file to the project by prefix-matching `CLAUDE_PROJECT_DIR`, so a
  session whose project directory is the user's home admitted everything under the OS temp root,
  including Claude Code's own per-session scratchpad, which lives there. Hooks that lint, rewrite, or
  autocorrect then ran on throwaway files that are not project content and carry no project config to
  opt out with; the reported case was `spelling` autocorrecting a shell variable in a scratch
  script and silently breaking it. The guard now rejects a file inside the OS temp tree when the
  project root is outside it. The exemption is deliberate, and this repository's own hook suites
  depend on it: when the project root itself lives under temp, as it does for the `mktemp -d`
  fixture checkout those suites run in, its files are still accepted. Temp roots come from `TMPDIR` / `TMP` / `TEMP` plus the
  POSIX defaults, canonicalized through the same pipeline the membership comparison already uses.
  Synced from `lib/hook-utils.sh`.

## [0.11.6]

### Fixed

- **Shared `hook-utils.sh`: a wrapper's working-directory change is no longer lost when a caller
  parses only git's own global options (#1503).** `hook::git_resolve_index` walks wrapper programs
  (`env`, `sudo`, …) to reach the real `git` token, and a caller that scopes its git-global parsing
  to the slice starting at that token cannot see a relocation the wrapper already performed. GNU env
  documents `-C, --chdir=DIR` as "change working directory to DIR". The resolver now reports those
  directories in a new `HOOK_GIT_RESOLVED_WRAPPER_DIRS` result global, in execution order, so a
  caller composes them ahead of git's own globals instead of dropping them. Five spellings are read
  (`-C DIR`, `-CDIR`, `--chdir DIR`, `--chdir=DIR`, and a clustered `-vC DIR`), a repeat within one
  `env` is last-wins as env itself resolves it, and sudo's `-D`/`--chdir` is read in its unclustered
  spellings. A chdir spelled inside `-S`/`--split-string` is NOT read; that path already fails open
  for any command on `main` and is tracked in #1814. This plugin does not consume the new global; the sync keeps its copy
  byte-identical with the source. Synced from `lib/hook-utils.sh`.

## [0.11.5]

### Fixed

- **`lane-notify.sh` no longer claims no remote/Slack/push transport exists (#1650).** The header
  stated "there is no remote/Slack/push transport here (none exists as a marketplace primitive
  yet)", which was stale on both clauses, since first-party off-machine transports do exist today. The
  comment now says so and points at the loop-lane convention's out-of-band notification seam (§2),
  which owns that seam and its verified grounding, instead of restating the mechanisms and their
  citations here. The primitive's own local-only reach and its closed-laptop/dead-process caveat
  are unchanged. Comment-only, no hook behavior change.

### Changed

- **`reference/runner/escalation.md`: severity fan-out legs grounded in shipped transport surface
  classes (#1650).** The channel-notification and personal-push legs were unbuilt design with no
  named surface class. A new "Fan-out transport grounding" subsection assigns the channel leg to
  the deterministic hook-transport class and the personal-push leg to the model-discretionary
  push-notification surface class, records each class's dependency profile, and states that both
  classes have shipped mechanisms today, so neither leg waits on a primitive that has to be
  invented. Per this plugin's contract boundary the subsection names no vendor and no instance:
  concrete adapters are bound and re-verified at build, and the consuming-side wiring lives in the
  loop-lane convention's seam.

## [0.11.4]

### Fixed

- **Shared `hook-utils.sh`: an in-project file spelled as a Windows 8.3 short name is no longer
  silently skipped by the shared membership guard (#1636).** `hook::physical_path` canonicalized
  with GNU realpath, which under Git Bash resolves symlinks but leaves 8.3 short names
  (`KYLESE~1`) unexpanded, so a short-form `file_path` failed the `CLAUDE_PROJECT_DIR` prefix
  comparison in `hook::read_file_path`. The lib now expands short names on Windows/MSYS hosts
  (new `hook::expand_8dot3`, via `cygpath -l`) before the comparison, and only when the expanded
  form actually differs; a genuinely out-of-project file is still skipped. 8.3 generation is a
  per-volume property (`fsutil 8dot3name query`), so the defect was live only for checkouts on a
  volume that generates short names. Synced from `lib/hook-utils.sh`; this plugin's own hooks do
  not consume the membership guard, so their behavior is unchanged.

## [0.11.3]

### Fixed

- **Shared `hook-utils.sh`: a large tool payload no longer makes this plugin's hooks silently
  skip (#1563).** `hook::buffer_stdin` read the hook payload with `read -d ''`, which consumes a
  pipe one byte at a time (~32 KB/s on Git Bash), so the `stdin_read_timeout` bound was really a
  ~64 KB throughput ceiling rather than the stall detector it was written to be. Past that ceiling
  the read returned a truncated payload and rc 1, and this plugin's hooks took their `|| exit 0`
  branch. The hook did not run at all, with no diagnostic, on exactly the large writes it was
  most wanted for. The read is now chunked (`read -N`), which bash satisfies with block reads, and
  the bound became a true idle bound: `read -t` is a deadline for the whole requested read rather
  than an inactivity timer, so a timed-out read that nevertheless returned bytes is now treated as
  progress: its partial chunk is kept and a fresh window is armed. Only a window that delivers
  nothing at all is a stall. `read -N` is Bash 4.1+, and these hooks support Bash 3.2+ (macOS
  system bash), so the pre-4.1 path falls back to the delimiter read inside the same re-arming
  loop. Measured: 50 KB drops from ~2100 ms to ~20 ms, 200 KB from ~6800 ms to ~85 ms. Synced
  from `lib/hook-utils.sh`; this plugin's own hook behavior is otherwise unchanged.

## [0.11.2]

### Changed

- **Test scaffolding: migrated `mktemp -p` temp file/dir creation to the portable `mktemp "$DIR/template"` form.** BSD/macOS `mktemp` has no `-p` flag; the directory now rides in the positional TEMPLATE argument instead, which both GNU and BSD `mktemp` accept identically. Test-only, no hook behavior change. Part of #1527 (`lane-stop-gate.test.sh`).

## [0.11.1]

### Fixed

- **Shared `hook-utils.sh`: a bare or trailing unquoted `NAME=value` Bash
  command no longer leaks the assignment value into the privacy-safe
  telemetry/audit subject.** `hook::extract_bash_subject` stripped a leading
  `VAR=value` prefix only when a following command word consumed it, so a
  command whose LAST token was an unquoted assignment (e.g. `TOKEN=ghp_…`)
  survived to the subject and emitted `Bash:TOKEN=ghp_…` into
  `hook-events.jsonl` and any wired `HOOK_TELEMETRY_SINK`. A resolved token
  still shaped like a shell assignment now bails to the bare `Bash` subject,
  matching the existing quoted-value bail (`VAR=x cmd` still reduces to
  `Bash:cmd`). Synced from `lib/hook-utils.sh`; the subject is
  telemetry/audit-only, so no hook block/allow behavior changes.

## [0.11.0]

### Added

- **Deterministic lane-stop gate (`Stop` hook), the plugin's first hook** (#535 member 3). "A lane
  that stops itself before its goal is met is a bug" was previously only a prompt admonition. The new
  `hooks/lane-stop-gate.sh` fires on every stop attempt of an opted-in lane and structurally
  intercepts it: unless completion is EXPLICITLY signaled, the first stop is blocked with a
  re-injected completion self-check (`decision:"block"` + reason), converting a silent premature stop
  into "keep going or declare done." It directly counters the fabricated-context-percentage
  premature-stop failure (#576/#577). The reason states that a self-estimated "~50% context", a turn
  count, or a vague sense of "enough" is not a completion condition. Completion is signaled
  deterministically (a shell hook cannot re-run the `/goal` evaluator model): either the exact
  sentinel token (default `LANE-STOP-OK`, matched only when alone on its own line) in the agent's final message, or
  the existence of a configured marker file, the settings-scoped, cross-session sibling of `/goal`'s
  session-only condition (#481). The marker is consumed (deleted) when it authorizes a stop: one
  marker, one stop. A file left in the checkout by a prior completed run therefore never authorizes
  the stops of a later lane run. The shipped standing-lane launch flow wires the opt-in per lane: the
  `claude-ops` lane launcher's new per-lane `settings` passthrough (its changelog) carries the
  documented `--settings` override, so lanes get the gate from tracked lane config rather than
  persistent global configuration. **Default OFF**: a Stop-blocking hook must never engage for an
  interactive session, so it is inert unless a lane opts in via `lane_stop_gate_enabled=true`. It is
  **fail-open** on unreadable stdin, missing `jq`, or a non-`Stop` event (a `SubagentStop` never trips
  it), and bounded against runaway: the `stop_hook_active` guard makes the gate block a stop at most
  once before allowing it, with Claude Code's own consecutive-block cap as the ultimate backstop.
  Scope: it catches a graceful **self-stop** only. A closed laptop,
  a killed process, or `/loop` expiry emit no `Stop` event and are out of this member's scope.
- **Operator notification on a genuine lane stop** (#535 member 4, evidence #582). When a lane still
  stops after the one structural nudge, the gate treats it as a down/stuck lane, allows the stop (never
  wedges it), and alerts the operator via the new self-contained `hooks/lane-notify.sh`, an OS-native
  toast (macOS/Linux) plus a best-effort terminal bell + OSC 9. Reach is **local-machine only**: there
  is no remote/Slack/push transport (none exists as a marketplace primitive yet), so it does not cover
  an away operator. It reimplements rather than sources the `desktop-notification` plugin because a
  `Stop` hook's stdout is parsed for `decision`/`reason` and cannot use the `terminalSequence` field
  that plugin's `Notification` hook relies on, a genuinely different emission path (direct
  `/dev/tty`), and because cache-isolated plugins cannot source each other at runtime. No separate
  repeated-failure counter was built: a lane that keeps stopping simply re-fires this notification each
  time (and API-error telemetry is already owned by `claude-ops`'s `StopFailure` hook).
- **Six `userConfig` options** gating the above: `lane_stop_gate_enabled` (default false),
  `lane_stop_gate_sentinel`, `lane_stop_gate_marker`, `lane_notify_enabled`,
  `lane_notify_os_toast_enabled`, `lane_notify_terminal_enabled`. The plugin now carries the shared
  `hooks/hook-utils.sh` copy (Win32-safe stdin buffering, prerequisite-visibility helpers).
- **Lane-stop telemetry** (hook-telemetry convention). The gate emits one fire-and-forget envelope
  per **evaluated** outcome when the consumer sets `HOOK_TELEMETRY_SINK`: `blocked`/`nudged` for the
  one structural nudge, `ok`/`completion-signaled` (with the signaling channel, `sentinel` or
  `marker`) for a legitimate stop, and `ok`/`stopped-after-nudge` for the down-lane path that fires
  the operator notification. Premature lane stops are therefore measurable and the local alert is
  correlatable in the fleet's hook observability pipeline. Default-off and fail-open exits stay
  silent. The `data` payload is a closed fixed vocabulary (published at
  `docs/conventions/hook-telemetry/data/lane-stop-gate.schema.json`) and never carries the sentinel
  token value, marker path, cwd, or branch.

## [0.10.0]

Tier ratified as **minor**, which under this plugin's `0.x` scheme is the breaking/vocabulary slot,
not the lesser of the two readings. The determinism rule below is contract vocabulary an adopting
org classifies novel routine classes against, and both its wording and its named rule token change,
so it takes that slot. The narrower reading, a **patch** (`0.9.1`) on the grounds that the
classification's substance is unchanged and every derived guardrail row is byte-identical, was
considered and not taken.

### Changed

- **`routines.md`: the determinism rule now fixes a property, not a mechanism.** "Deterministic
  checks are never routines … run as plain cron" prescribed a substrate in a contract whose own
  §Hosting stance holds that hosting is a deployment-owned binding. The invariant is **no agent
  session, zero agent tokens**; the substrate carrying it binds per deployment like every other
  hosting choice. The categorical "never" also concealed the hybrid `DET`-detect / `AGT`-judgment
  split defined two paragraphs below, a split the catalog uses on nearly as many rows as it flags
  `not-a-routine`, so the rule now states that determinism is a per-PORTION verdict and rarely a
  reason to stop classifying. The mapping rules, the catalog status legend, every `routines/` leaf
  that echoed the mechanism, and the setup skill's reconciliation rule and its evals move with it.
  **Bump ambiguity:** the substance of the classification is unchanged and every derived guardrail
  row is identical, which reads as a clarification and a **minor**; but the rule is contract
  vocabulary an adopting org classifies novel routine classes against, and both its wording and its
  named rule token change, which reads as a vocabulary change and a **major**.
- **The one-entrypoint invariant has one canonical statement.** It was restated six ways across
  five documents, and the restatements had already drifted apart. Each named a different subset of
  the paths it forbids a second of. `trigger-dispatch.md` §Dispatch now states it canonically, and
  the adapter obligation, the constraints list, `routines.md` §Hosting stance, `guardrails.md`
  §Escalation, `runner.md`, and `runner/seams.md` cite it. The **escalation** channel stays a
  separate, narrower invariant owned by `guardrails.md`, and the runner's single hand-back path
  stays a separate runner-new one. Collapsing either into the dispatch invariant would have been a
  regression wearing deduplication's clothes.

### Added

- **The one-entrypoint invariant's scope boundary is written.** The invariant had no stated scope,
  so whether a surface that touches a repository without claiming a queued item fell under it was
  unanswerable from the contract. It now governs the governed-queue path, claiming a queued item
  or dispatching autonomous execution against one, and the boundary keys on what a surface DOES,
  never on what it is called. The `source-control` babysit lane is outside it today because it
  claims no work items, which its own skill body states; the boundary starts deciding cases the
  moment a second claiming surface exists, which is why it lands before the runner is built rather
  than after two surfaces disagree.

## [0.9.0]

### Changed

- **Credential-probe validation is now deny-by-default against a configured `--credential-roots`
  allowlist.** The security-binding checker no longer recognizes a probed host-credential path by
  static structural shape. A static checker cannot know an org's real credential locations, and for
  any open-ended structural recognizer an adversary can craft a plausible-but-invented path (an
  invented home user, a mount that need not exist) whose failing read proves nothing while real host
  credentials stay readable. A filesystem credential entry now counts as credential-absence evidence
  only when its recorded host-side expansion, resolved lexically, `..`-safe, and
  filesystem-independent, lands under one of the operator-configured trusted roots passed via the new `--credential-roots
  <path,path,...>` flag, mirroring the `--egress-hosts` seam; with no roots configured, every
  filesystem credential entry is untrusted and the level fails closed. Membership under a configured
  root is the sole test, so the previously non-converging location enumeration is dissolved. A
  cloud-metadata-endpoint route and a well-known credential env token remain bounded closed sets that
  need no allowlist, and the expansion-coherence guard is retained. The egress-side seam is unchanged.

## [0.8.0]

### Added

- **Instruction-provenance clause added to the routines contract.** A new normative clause in
  `reference/routines.md` fixes that a routine's instruction content lives in a
  version-controlled, reviewable artifact and the stored prompt is a thin pointer to it;
  pasted-prose prompts are non-compliant, retaining no history and drifting invisibly against
  the repository state each run executes on. The clause is surface-agnostic. Its rationale is
  that a scheduling surface holding the prompt centrally exposes no prompt history, diff, or
  rollback, so behavior change is auditable only where the pointed-to artifact is versioned.
  Surface-class mappings (a cloud scheduling surface → a skill committed to a selected
  repository's skills directory; a desktop scheduling surface → a per-task instruction
  file under the deployment's version-controlled dotfiles) appear only as illustrative
  deployment-owned bindings, consistent with the contract's Hosting stance.

## [0.7.4]

### Changed

- **Boris-intent attribution seams marked across the guardrail contract.** Three surgical
  attributions distinguish this contract's own instantiation from the source playbook's posture,
  closing UNMARKED-EXTENSION seams a Boris-intent audit found (zero violations, three seams). The
  guardrail hub now states that the step-4 sentence it quotes verbatim is the playbook's while the
  five-class taxonomy, blocking knobs, and promotion predicates are this contract's mechanism; the
  security-review leaf marks review-as-merge-gate (the `blocking` knob) as this contract's own
  layer over the playbook's advisory-review-feeding-a-human-merge posture; and the work-classes
  leaf attributes the numeric-predicate promotion/demotion apparatus as this contract's
  quantification of the playbook's qualitative "earned widespread trust" bar. Documentation only,
  no contract semantics change.

## [0.7.3]

### Added

- **Security-binding golden suite is graded (`#662`).** A table-driven runner
  (`check-security-binding.fixtures.test.mjs` + its co-located expectations manifest) runs
  every fixture under `evals/fixtures/security-binding/` through
  `check-security-binding.mjs` and asserts exit code + defect-naming findings: 109 fixtures
  (14 pass-expected, 95 reject-expected), zero quarantined, with the fixtures' 67 probe
  transcripts enumerated as suite inputs. Self-policing in both directions: an ungraded
  new fixture, an unlisted transcript, or a manifest entry whose file vanished all fail the
  suite, and the repo's orphaned-fixture gate no longer grandfathers the set.

## [0.7.2]

### Changed

- **Pillar 3 reconciled with the audited native-surface reality (`#351` audit).** The
  causal-tree contract now states explicitly that `traceparent` propagation binds
  CONTRACT-AUTHORED emissions, and that a native agent surface ignoring inbound context (a
  default surface may, honoring it only behind an opt-in) does not break the tree. Its
  session emissions attach query-side through the Pillar 2 join attribute, and relying on
  direct native span joining is a recorded migration trigger, not an assumption. The CI
  OTLP template's trace-context-injection section carries the same surface-specific caveat
  plus the `OTEL_RESOURCE_ATTRIBUTES` injection the setup flow already wires. No emission
  or checker behavior changes.

## [0.7.1]

### Added

- **D1 deferral sweep: every out-of-package note from the WP1–WP7 design rounds now has a
  durable trigger record (`#353`).** The README roadmap gains the fleet guardrail
  materializations, fleet routine stand-up + existing-scheduler reconciliation,
  vendor-binding capability templates, and cost-enforcement rows; the trigger register gains
  the second-binding-consumer cross-repo drift check; `reference/return-accounting.md`
  records the per-work-class precision-graduation deferral beside its band-stability rule.
  Documentation only, no contract semantics change.
