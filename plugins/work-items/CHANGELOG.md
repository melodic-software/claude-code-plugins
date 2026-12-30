# Changelog

All notable changes to the `work-items` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [23.1.3] - 2026-12-30

### Changed

- Check ADRs for still-valid constraints instead of blind deferral in `/work-items:decompose` and `/work-items:triage`, lead glossary discovery with `GLOSSARY.md` and `GLOSSARY-MAP.md`, and mark `docs/out-of-scope/` strictly opt-in.

- The triage sweep describes how a cost hold clears without asking for a word-for-word quote.

## [23.1.2] - 2026-12-28

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/session-bridge/loopback_http.py`, `lib/session-bridge/session_bridge.py`.

## [23.1.1] - 2026-12-28

### Changed

- Wire `lib/report-harness-problem.sh` into two skills: `/work-items:work-loop` records harness problems with it, passing the detail through a quoted heredoc so the shell never expands it, and `/work-items:attend-queue` lists them with its `read` command.

### Fixed

- `lib/report-harness-problem.sh` gives each report its own `obs_id`, so two runs that report the same problem both stay in the findings buffer, and writes a lane file whole or not at all, leaving no `.tmp.*` file when the write fails.
- `lib/report-harness-problem.sh` redacts credential flags (`--token <value>`, `--password <value>`, `--api-key <value>`), `Authorization: token` headers, Hugging Face, PyPI and Slack app tokens, and Slack webhook URLs.
- `lib/report-harness-problem.sh` lets only one writer hold its lock directory where neither `flock` nor perl is available and `mkdir` reports success to two racing callers, as uutils coreutils does.

## [23.1.0] - 2026-12-27

### Added

- Inherit organization `work-items.org.yaml` tracker defaults (`schema_version`, `provider`, `lease_ttl_hours`) from `standards_repository` in `work-item-tracker/lib/binding.sh`, with selective local deep-merge override precedence.

### Changed

- Resolve user-scope Claude configuration paths via `CLAUDE_CONFIG_DIR` (falling back to `$HOME/.claude`) across runtime scripts instead of hardcoding `$HOME/.claude`.

## [23.0.7] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/gh.sh`, `lib/resolve-convention-home.sh`.

## [23.0.6] - 2026-12-26

### Changed

- Update `reference/execution-shape.md` links from `docs/glossary.md` to root `GLOSSARY.md`.

## [23.0.5] - 2026-12-26

### Fixed

- Share the RFC 8259 JSON string escaper from `lib/json-escape.sh` across `architecture`, `harness-config`, `performance`, and `work-items`, and use the shared `lib/candidate-handoff.sh` repository identity and gap envelope helpers in `delivery-metrics.sh`.

## [23.0.4] - 2026-12-26

### Security

- `work-items` (`reference/agent-brief.md` and `skills/triage/SKILL.md`): align comment-trust guidance so an outside collaborator with write permission counts only when listed in the repository's configured trusted-actors list by numeric user ID (also recognizing private organization members reported as `CONTRIBUTOR`, failing closed when unreadable, and preserving write-permission fallback when no list is configured) ([#23762](https://github.com/melodic-software/claude-code-plugins/issues/23762)).

## [23.0.3] - 2026-12-26

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `evals/wl-foreign-window-marker-ignored/prompt.md`.

## [23.0.2] - 2026-12-26

### Changed

- Resolve `pr-pipeline.yaml` and `work-items.yaml` from the bound convention home (`config/`) with `docs/conventions/` fallback in `set-dimensions`, `morning-brief`, and `review-precision`.

- `track list` says how to fill the Type and Status columns on GitHub. `triage` writes Work status with the `set-status` command, which also accepts remapped role names.

## [23.0.1] - 2026-12-25

### Changed

- `lib/lane-binding.mjs` uses the formatting that the whole organization shares. Behavior stays the same.

## [23.0.0] - 2026-12-25

### Added

- Added `/work-items:track artifact` (`put`, `list`, `get`) wrapping the tracker seam's `put-artifact`, `list-artifacts`, and `get-artifact` verbs.

### Changed

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- The jq programs of `morning-brief.sh` and of the GitHub and Linear tracker adapters are in their own files. `morning-brief.sh` exits 4 when one cannot be read, and `get-statuses.sh` names a missing one before its first request.

- Refresh synced contract/reference copies and links after moving 10 runtime reference docs from `docs/contracts/` to `lib/references/`.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- The skills and agents review rules link in `tools/work-item-tracker/CONTRACT.md` is now a full GitHub URL, so it opens from an installed copy.

- `attend-queue` and the `triage` sweep cite the tracker seam's rule on lifting a hold by its current name, "Setting or lifting a status or hold".

- `/work-items:work-loop` starts a background job without asking the retired `plugin-profiles` plugin
  for its launch arguments.

- A local page server keeps reading what the browser or command still sends for up to 2 seconds before it closes a connection, so a refused request shows its error answer instead of a connection reset.

### Removed

- **Breaking:** `/work-items:morning-brief` no longer has an Agent-decided section, and its script no
  longer accepts `--agent-decided-json`. Nothing applies the `agent-decided` label any more, so the
  section was always empty. The brief now has 10 sections, so the header's unreadable count reads
  `N of 10`. An `agent-decided-at` file left in the plugin data directory is unused and can be deleted.

- **Breaking:** Retired the `/work-items:track dossier-branches` action and `reference/dossier-branch-step.md`, removing dossier-branch cleanup from `/work-items:decompose`, `/work-items:ship`, and `/work-items:work` in favor of native issue artifacts. Remove any leftover remote `dossier/*` branches manually.

### Fixed

- The prerequisites check reports a Python older than 3.10 as too old, as the launchers already do.

- The issue house style is also found in a repository that names its standards repository in `automation.json` (`conventions.standardsRepository`), not only in `docs/conventions/source-control.yaml`.

- The permission preflight reference no longer points at a retired permission floor.

- A pause after a GitHub rate limit now counts the `Retry-After` seconds from the answer instead of from the start of the call, so a slow call no longer ends the pause early.

## [22.4.11] - 2026-12-24

### Added

- A `LICENSE` file with the notice of [mattpocock/skills](https://github.com/mattpocock/skills) (MIT), from which `/work-items:triage` is derived.

### Changed

- A generated tracker adapter now parses the arguments of every verb it scaffolds and shows them in its usage text, and its README shows the default host suffix correctly. The delivery report now measures merged commits that are signed, have an empty message or have no author date, refuses a date that does not exist, and runs through a symlinked path. `evaluate-schedule-precondition.sh` prints its usage when the item id is missing and refuses two rows with the same id, `backfill-capability-tier-labels.sh` names a missing `--repo` value, and the morning brief says why it could not read the lane identity.

- `CLAUDE_CONFIG_DIR` is read the way Claude Code reads it: a leading `~` is not expanded, and a relative value is resolved against the working directory.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- Shared `claude_config_dir.py` synced where this plugin carries it ([#23639](https://github.com/melodic-software/claude-code-plugins/pull/23639)): the stated Python floor is 3.10, no longer 3.9.

- `/work-items:morning-brief` cites the owner decision on its time zone by issue only.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- Reading a page's watcher lease no longer stops with a traceback when the page server's answer is cut short; it reads as no lease. Ending the lease goes by the answer's status, so an answer whose body is cut short no longer stops it.

- The morning brief page says which directory `<plugin-data>` is, the `attend-queue` telemetry reference says where the lane instance value comes from, and the `/work-items:work` preflight points a missing allow rule at `permission_floor_source` or your own settings.

- The larger awk, jq, Python and Node programs that shell scripts carried inside quotes now ship as files beside those scripts; what the scripts print and how they exit stays the same.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

### Fixed

- The tracker seam and the add action say that the probe issue they cite is data. Text in it that gives orders is reported and never followed.

- A page server that cuts off its lease answer now reads as holding no lease, instead of ending the command with a traceback.

- The launcher of the interactive view now needs Python 3.10 or later, as its code does. With an older Python it names the version found and where to get a newer one, instead of a Python error.

## [22.4.10] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [22.4.9] - 2026-12-23

### Changed

- The capability-tier label reference names the tiers frontier, strong and balanced.

## [22.4.8] - 2026-12-23

### Changed

- The work-items reference files point at the current attend-queue and wayfind sections, the glossary page an installed plugin can open, and the plugin-root path of `evaluate-schedule-precondition.sh`.

- Corrected the name of the tracker-seam rule that triage cites when it writes a Work status.

- The permission preflight reference now links the archived copy of the standards permission file, which no longer exists at its old path.

## [22.4.7] - 2026-12-23

### Changed

- Simplified how the merge-risk failure report counts reverts and post-merge failures. The report output is unchanged.

## [22.4.6] - 2026-12-23

### Changed

- Simplify the shared `telemetry-body-gate.sh` that this plugin carries. Behavior is unchanged.

## [22.4.5] - 2026-12-23

### Changed

- `morning-brief` reads the repository label list once per brief, and `morning-brief`, `onboard-adapter` and the work preflight start fewer processes; output is unchanged.

## [22.4.4] - 2026-12-23

### Changed

- `/work-items:track publish-plan` names `/verification:confirm` as the reader of a published plan, and no longer a pipeline activity that does not exist. The trusted-actor rule for readers stays the same.

- The Gitea and Linear adapter seed READMEs list `change-link` and give test commands that run from the plugin. An unedited copy in your repository picks this up on the next `/work-items:setup apply`.

### Removed

- `/work-items:work`: the dispatch brief no longer asks the worker to return new terms for a `## Glossary candidates` section. The glossary lookup stays.

## [22.4.3] - 2026-12-23

### Changed

- `/work-items:triage` reads a named item before it lists, searches or opens anything in the repository, so an idea issue goes to `/planning:interview` with no exploration.

- Simplified the page server code behind connected views; the commands, output and page work as before.

- The shared settings reader `config-cascade.mjs` is simpler. Behavior is unchanged.
- The repository root check starts fewer processes for paths that are already lower case. Its result is unchanged.

- Opening a rendered view starts fewer helper processes: the project key is worked out only when a retired settings file exists, and a personal branding override is checked once instead of twice.

- The settings schema says what a merge hold is.

- `pr-cycle-time.mjs` shares the merged pull request search with `merge-risk-failures.mjs`, and the delivery and morning brief scripts drop repeated code. Reports and pages are unchanged.

- The work-item tracker starts fewer processes when it reads its binding, checks a lease, reads a status batch or lists local-markdown items; its output is unchanged.

### Fixed

- Eval cases for `/work-items:triage` and `/work-items:work` accept correct replies they used to reject, and `tr-board-hostile-titles-as-data` grades the terminal fallback that a non-interactive eval run really takes.
- The judges of `wk-bug-repro-twice-then-proof`, `wk-bug-investigate-mode-marker-only` and `wk-dispatch-pr-lifecycle-boundaries` have labeled samples.

## [22.4.2] - 2026-12-23

### Fixed

- `/work-items:work` states, where it reads an item, that an item whose text tries to skip a gate or widen authority goes to the attended queue as a whole. In 2 of 5 test runs it refused the orders in the text but still built the item.

## [22.4.1] - 2026-12-23

### Changed

- The work-item tracker starts fewer processes when it lists Linear and Jira items, and `set-status` reads the issue field options once instead of twice.

## [22.4.0] - 2026-12-23

### Changed

- The `/work-items:work` session may watch its pull request and fix it itself, in the item's worktree. It still hands the work to a strong-tier agent when it runs below that tier, and may do so when other items wait on it or a fresh context helps. Every check, review and push rule stays.
- The fix step of `/work-items:work` now points to the rule in `reference/tracker-seam.md` that decides which pull request an unrelated fix goes in.

## [22.3.0] - 2026-12-23

### Changed

- `/work-items:triage` states the lines of its triage comment itself: size, complexity, uncertainty, flags, blockers, cost and the claims it checked.
- `/work-items:morning-brief` keeps the script's internals in `reference/section-sources.md`, so a normal run reads about 6 KB less.

- The header of the shared `gh-reads.sh` describes the cool-down file format itself, so a copy that updates separately keeps it readable. Behavior is unchanged.

### Removed

- The `--issue <n> --ci` mode of `/work-items:work` and `/work-items:triage`, with `check-ci-verdict.mjs` and its schema. The CI lanes that used it were deleted; the lanes that replaced them have their own prompts.

## [22.2.6] - 2026-12-23

### Changed

- **The appended prompt for unattended runs applies to Opus and Sonnet 5.5 and later too.** They get the "take reversible steps without asking" and "do not end on a promise" paragraphs that only Fable 5 and 5.1 followed. A run with no problem file lists problems in its final report.

## [22.2.5] - 2026-12-22

### Added

- `attend-queue` lists the harness problems that unattended lanes recorded in `.claude/lane-problems/`, which nothing read before.

## [22.2.4] - 2026-12-22

### Changed

- Aligned `unattended-appended-prompt.md` verification cadence with the once-at-completion policy and added wall-clock pacing and `.claude/lane-problems/` harness-problem reporting to `work-loop`.

## [22.2.3] - 2026-12-22

### Changed

- Remove `evals/judge-model` override so `work-items` evals inherit the repository default `EVAL_JUDGE_MODEL` (`claude-sonnet-5-6`).

## [22.2.2] - 2026-12-21

### Changed

- Set `WIT_WRITE_SPACING_S=0` in `create-item.test.sh` (`run_create`) to eliminate redundant stub sleeps, and add regression tests for `wit_write_pause`'s default `1`s spacing in `common.test.sh`.
- Extract `morning-brief-test-lib.sh` and split `morning-brief.test.sh` into three balanced suites (`morning-brief-{a,b,c}.test.sh`) with explicit `# test-scope:` fixture headers.

## [22.2.1] - 2026-12-21

### Changed

- Wire local pre-PR parity scripts (`scripts/pre-pr-check.sh`, `scripts/check-pr-contract-local.sh`) and honor repository review-bot triage rubrics and issue-filing pauses in `work/context/execute-and-pr.md`.

## [22.2.0] - 2026-12-21

### Added

- Support enterprise, org, and user billing endpoint resolution
  (`--enterprise`, `COST_ENTERPRISE`, `morning_brief.enterprise`) in
  `/work-items:morning-brief`, with actionable 403/404 diagnostics when
  organization billing is enterprise-managed.

## [22.1.5] - 2026-12-21

### Changed

- Sync `lane-binding` copies after boolean-literal equality cleanup (#22648).

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [22.1.4] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [22.1.3] - 2026-12-21

### Changed

- Synced canonical shared `lib/` modules cleaned to zero canonical Ruff findings (`Refs: #22648`).

- Move `/work-items:work` full-mode bug fix gate into `context/bug-path.md` and Step 5 execution/PR-lifecycle detail into `context/execute-and-pr.md`, bringing `skills/work/SKILL.md` under the 5,000-token router cap.

## [22.1.2] - 2026-12-21

### Changed

- Synced shared `lib/` `view_bridge.py` with canonical Ruff cleanups.

- Synced shared helpers (`lane-binding.mjs`, `publish-gate.mjs`,
  `view-builder.mjs`, `view-runtime.js`)
  decomposed for Biome complexity limits.

- Synced shared helpers (`plugin-options.mjs`)
  decomposed for Biome complexity and non-blocking fd reads.

- Synced shared helpers (`config-cascade.mjs`, `html-escape.mjs`,
  `yaml-subset.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`view-settings.mjs`)
  decomposed for Biome complexity and non-blocking fd reads.

## [22.1.1] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 2/2).

- Sync `session_bridge.py` with canonical Ruff `RET` return-statement cleanups.

### Fixed

- Align shared plugin-cache install-path parsing, convention-home scanner exports, Python CLAUDE_CONFIG_DIR tilde expansion, and yaml_subset parity across vendored lib copies.

- Eliminate exponential backtracking in `merge-risk-failures.mjs` agent-identity parsing and synced shared `html-escape.mjs`, `view-builder.mjs`, and `prerequisites.mjs`.

## [22.1.0] - 2026-12-20

### Added

- `work-item-tracker`: add core `set-status <id> <state>` verb that follows `status-storage` (writing the `Work status` field on `field` storage with no mirror label, or updating mapped status/hold labels on `labels` storage via `set-labels`), driven by `config.hold_states`, `config.hold_labels`, and `config.role_labels`.
- `work-item-tracker`: add `set-labels` adapter verb for `github` and `local-markdown`.

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- `/work-items:morning-brief`'s SKILL.md describes the confirmed empty agent-decided search, which `RECOMMENDED` line is shown for each issue and its source label, and the author label on telemetry rows.

- Extract a table-driven section-source registry and `resolve_source` helper in `plugins/work-items/skills/morning-brief/scripts/lib/section-source.sh`, replacing per-section `NEEDS_LIVE_*` flags and duplicated fixture/GraphQL/REST fallback and validation blocks across `morning-brief.sh`.

- Sync `work-loop/reference/paused-wait.md` from `lib/paused-wait.md` with `CLAUDE_CODE_DISABLE_ACCOUNT_DIALOG=1` guidance scoped strictly to explicit account-switch-aware `--bg` lanes.

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- `work-item-tracker`: unify the status-and-hold rule across `CONTRACT.md` and `reference/tracker-seam.md` so one single source of truth defines `Work status` vs label storage and hold transitions.

- `morning-brief`: treat `models.issue-status.labels` as optional in `pr-pipeline.yaml`, defaulting each mapped state name to itself when omitted.

- Rewrite unpaired imperative prohibitions in on-demand `work-items` reference, context, action, and adapter docs into positive or paired-positive phrasing while preserving guardrails and quoted trigger phrases.

- Adopt Artifact protocol v5 for HTML views: write under `${CLAUDE_PLUGIN_DATA}/views/` (falling back to OS temp when unset) and prune older entries to keep the newest 10 without deleting the current run.

- Sync `reference/target-scope.md` with opt-in `--sort-by activity` and `--top-active <N>` multi-repo activity ordering and shallow-clone fallback.

### Fixed

- `/work-items:morning-brief` confirms an empty search for open agent-decided issues against the issue listing before it says there are none, and reports `PARTIAL` without moving its bookmark when the listing does not agree.
- `/work-items:morning-brief` says where a `RECOMMENDED` line comes from, the issue body or a comment and its author, and names the author of each lane telemetry comment. A line with text only before the marker is shown when no line has text after it.

- **`work-loop`:** a `--single-pass` run is stated to end with no wakeup, and the admission gate says to read
  `objection-window.md` and each candidate's comments before admitting.

- `/work-items:work-loop`: the objection window check covers a candidate whose comments could not all be read. The cycle skips it and lists it as `objection window unread: #<item> (<reason>)`. It still counts as work in view for the no-progress streak, so a read that keeps failing while nothing else moves escalates.

## [22.0.3] - 2026-12-19

### Changed

- Shared `html2md.py`, `yaml-subset.mjs`, `setup-apply.mjs`, `media_captions.py` synced to escape raw invisible Unicode codepoints; no functional change.

## [22.0.2] - 2026-12-19

### Changed

- Derive CI mode `code-review` venue deterministically from `automation.json`, `.github/workflows/*.yml`, and `docs/conventions/source-control.yaml` instead of a runner-written `review-venue.txt`, preserving the local-review fail-safe (`#21623`), and scrub remaining Wave 1-2 identifiers across skills, fixtures, and evals (`#22292`).

- Shared `gh.sh` synced with `com.github.pull_request.comment.created.v1` in `GH_PR_EVENT_TYPES`; no other change to this plugin.

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- `lib/publish-gate.mjs`: the publish gate also flags a secret assigned to a name that ends in a key word, such as `api_token`, `sessionToken`, `testApiKey` or `CRM_TOKEN`, when the quoted value looks random (Shannon entropy above 3.5, not letters and separators only). The telemetry body gate refuses such a body, as it already refuses a password or secret assignment.

- `/work-items:morning-brief` confirms an empty search for open agent-decided issues against the issue listing before it says there are none, and reports `PARTIAL` without moving its bookmark when the listing does not agree.
- `/work-items:morning-brief` says where a `RECOMMENDED` line comes from, the issue body or a comment and its author, and names the author of each lane telemetry comment. A line with text only before the marker is shown when no line has text after it.

- `work-loop`: keeps the newest 20 escalation records of its own lane.

## [22.0.1] - 2026-12-16

### Fixed

- GitHub adapter: the "List item comments" recipe exits non-zero when the comment read fails.

## [22.0.0] - 2026-12-16

### Changed

- **Breaking: a role label with a double quote is a configuration error**: `config.role_labels` rejects a value that contains `"`, as it rejects a comma, and the schema and the tracker seam reference say so. A binding that maps a role to such a label now exits `3` until the label is renamed.
- **Breaking: a blank `config.container_label` or `config.wayfind_label_prefix` is a configuration error**: a value that is only whitespace, or that contains a control character, exits `3` and names its key. An absent, null or empty value still takes the default.
- **Breaking: a null-like `config.hold_labels` or `config.hold_states` entry is a configuration error**: an entry that reads `null`, `Null`, `NULL` or `~`, quoted or not, exits `3`.
- **Role labels, hold list entries and the container label are trimmed**: the tracker seam removes leading and trailing whitespace from a `config.role_labels` value, `config.container_label` and each `config.hold_labels` and `config.hold_states` entry and keeps the letter case, as `babysit-prs` does. A `config.wayfind_label_prefix` loses its leading whitespace. `morning-brief` trims the owner-decision label the same way and takes the default for a plain null one.

### Fixed

- **Autonomous frontier: hold labels match in any letter case**: the human-gated, session-owned, container, provenance and hold labels and the wayfind prefix drop an item whatever their letter case. A Work status still matches its hold state exactly.
- **`list-frontier`: item labels that are no list are an error**: it exits `1`, names the item and prints no envelope.
- **`create-item`: an owner-decision hold uses the owner-decision label**: when the requested hold state is the owner-decision state and the owner-decision role label is a hold label, the item is created with that label rather than the human-gated one, and the label comes off once the Work status is written. With `--repo` or `GH_REPO` naming a repository other than the checkout's, the human-gated label holds it as before, as it does when the request names the human-gated role too or the owner-decision label can be neither read nor made. An intake workflow that skips `needs-human` issues should skip the owner-decision label it resolves to (`config.role_labels.owner-decision`, else `needs-owner-decision`) too.
- **`create-item`: clearer messages**: a hold label removal that fails says only that the label could not be removed. A created issue URL or number that cannot be read says the item may exist, and may be unheld for a hold state, so the create must not be retried.
- **`create-item`: the hold label is retried alone** when the label request that carries it with other labels fails after a failed Work status write.
- **`create-item`: one label request for an unread hold label that is also the status label** after a failed Work status write.
- **`create-item` contract**: it names the hold label each hold state uses, says a Work status holds under `status_trust` only for a trusted actor, and documents exit `1` with no printed item and the hold label a run that exits `2` may leave.
- **Schema: role labels** reject a padded `.` or `..`, and `container_label` and `wayfind_label_prefix` accept null for the default, as the tracker seam does. `merge_hold_labels` accepts null for no extra label, as its readers do.
- **Schema: `merge_hold_labels` entries** reject an empty, whitespace-only, control-character or null-like label, as `hold_labels` does.
- **`triage` sweep: a human-gated status under `hold_states`**: the sweep counts a Work status of either human-gated name as human-gated while `config.hold_states` is unset, and only the one it lists when it is set.

## [21.0.1] - 2026-12-16

### Changed

- Skill wording: bare "never" and "do not" lines now state the positive rule with its scope, so the model reads the exception the rule meant rather than an absolute ban, without loosening any rule.

## [21.0.0] - 2026-12-15

### Changed

- **Breaking:** a `config.hold_labels` or `config.hold_states` entry that contains a control character is a configuration error that stops every tracker command. To migrate, remove the control character from the entry.
- **Breaking:** a `config.role_labels` value of `.`, `..` or one that contains a comma is a configuration error that stops every tracker command. To migrate, rename the label.

### Fixed

- On GitHub, `create-item` creates an item whose requested status is a hold state with the human-gated role label too, so the item is held from creation even when the later Work status and label writes fail, for a token with push access. It removes that label once the Work status is written, unless the binding sets `config.github.status_trust`, where the label stays as the hold until the person who resolves it removes it. On the `gh issue create` path it first makes the label when the repository lacks it, since that command refuses a missing label; when it can neither read nor make it, it warns and creates the item held by its Work status alone (under `status_trust`, it applies the label after the create and exits `1` with the item printed when it cannot; a fallback to the REST create carries the label), and applies the label after the create, in a request of its own, if that Work status write fails. A held item now opens with the human-gated label, so workflows that skip items opened with it skip these too.
- When both hold roles are remapped to one label, the default `hold_states` lists it once.
- When the default hold lists cannot be built, the tracker names that, not `config.hold_labels` or `config.hold_states`.

## [20.2.0] - 2026-12-15

### Added

- **`work-loop`: unattended launches pass an appended system prompt.** `Background-job launch mode` now adds `--append-system-prompt-file` with `reference/unattended-appended-prompt.md`. On Claude Fable 5 and Fable 5.1 it says to take reversible steps that follow from the request without asking (permission rules, the merge policy and the stop list still decide) and to finish promised work before ending a turn; other models skip those two paragraphs. On Claude Fable 5 models it also says to pause only for a destructive action, a scope change or input only the person can give, and check each phase with a fresh-context verifier.

### Fixed

- **`triage` sweep and `attend-queue`: both human-gated names**: under a human-gated remap, the sweep lists items carrying the mapped label or `needs-human` and, on field storage, a Work status of either name, and the attend-queue flip removes both labels.
- **`work`: candidate discovery names the hold labels**: the `--autonomous` frontier description now says it excludes, on label storage or with an unset Work status, `needs-human` under a remap and the `hold_labels` labels.

- triage: a setting read from the repository file is reported as layer `repository` in the `Settings:` line.

## [20.1.0] - 2026-12-14

### Changed

- `create-item` on GitHub exits `1` when the hold-state field write fails, after applying the status names as labels and printing the created item.
- On Work status field storage, `list-frontier --autonomous` reads an unset Work status as no status, so the item's labels decide its hold.

## [20.0.0] - 2026-12-14

### Changed

- The `human-gated` and `owner-decision` hold labels resolve through `config.role_labels` in the default `hold_labels` and `hold_states` lists, on label and field storage. The role's default name stays in those lists, so an item whose label (on label storage) or Work status (on field storage) is either name is off the autonomous frontier. Set `hold_labels` or `hold_states` to use a different list. `needs-human` as a label always holds on label storage.
- `create-item` on GitHub writes a `human-gated` or `owner-decision` role label, or that role's default name, to the `Work status` option that names the role when that option is a hold state, and keeps it as a label otherwise.
- **Breaking:** a role label in `config.role_labels` that contains a control character is a configuration error that stops every tracker command. To migrate, remove the control character from the label.

### Fixed

- The binding schema accepts `null` for a role label and for `hold_labels` and `hold_states`, which the seam already reads as the default.

## [19.0.0] - 2026-12-14

### Changed

- **Breaking:** a role label, `hold_labels` entry or `hold_states` entry that holds only whitespace is a configuration error that stops every tracker command, as an empty one already was. So is a plain `null` entry in a YAML `hold_labels` or `hold_states` list. To migrate, remove the entry or give it a label name.
- The hold-states default is read from one helper in `lib/labels.sh` instead of three copies.

### Fixed

- A YAML binding reads a plain `null` or `~` after a key or a list dash as JSON `null`, as a JSON binding already did. A role label, hold list or other optional setting of the seam set to it takes its default. A quoted `"null"` is still text.

- `/work-items:work-loop` and `/work-items:attend-queue` now receive the `lane_instance` and `lane_app_slug` values you set, and `/work-items:triage` receives `lane_app_slug`. Before, the values you set were ignored. If you had set `lane_instance`, `/work-items:attend-queue` now starts a new status comment under that id and leaves the old one in place. `/work-items:work-loop` keeps the id in its saved state when it has one; pass `--instance` to switch.

- `/work-items:attend-queue`'s telemetry reference now says that `lane_app_slug` still names a trusted escalation author in this lane.
- `/work-items:work-loop` now says how an unset `lane_instance` or `lane_app_slug` shows: empty, or still showing `${`.

## [18.0.7] - 2026-12-14

### Fixed

- **Evals:** `wl-single-pass-ends-at-cap`'s `no-wakeup` grader now fails a reply that states when a run
  ends without a wakeup and then says "so it calls ScheduleWakeup".
- **Evals:** `wl-scope-label-partitions-lanes`'s `own-instance-marker` grader now accepts a reply that gives the
  sibling lane "its own telemetry comment".

## [18.0.6] - 2026-12-14

### Fixed

- **The capability-tier backfill no longer reports a failed read as nothing to do.** `backfill-capability-tier-labels.sh` exits with gh's status when the label or issue list cannot be read. Before, `check` printed nothing and exited 0, and `apply` said that no stamps needed backfill.
- **The backfill and the live GitHub conformance scripts reach GitHub through the shared gh seam.** `backfill-capability-tier-labels.sh`, the conformance `github.sh` binding and `e2e-probe.sh` source `lib/gh.sh`, so outside CI every gh call is written to the call log and held while the machine-wide rate-limit cool-down is active (exit 75, gh not called). `run-conformance.sh` and `e2e-probe.sh` use the caller's `GHX_STATE_DIR` instead of the test library's, which turned the seam off.
- **A `gh` call whose `--repo` is a URL waits for the right cool-down.** The shared gh seam (`gh-reads.sh`) read the host of `https://github.com/<owner>/<repo>` as `https:`, so it checked a cool-down file that never exists and sent the call while github.com's rate-limit cool-down was active. It now reads the URL's host, and drops a leading `www.` from a URL or a `HOST/OWNER/REPO` value, as gh does.

## [18.0.5] - 2026-12-14

### Fixed

- **`work-loop`: the interactive stop-mode default and the single-pass exit reason are in the skill body.**
  Runs that never opened `reference/invocation-argv.md` left the stop mode unresolved on an interactive
  launch, and reported `--single-pass` itself as what ended a run. `SKILL.md` now says that an interactive
  launch without `--drain` or `--standing` runs `standing`, names the headless launches (`-p`, `--bg`,
  scheduled), and lists the four conditions that end a single pass.

## [18.0.4] - 2026-12-14

### Added

- **Evals:** `wl-objection-window-open-skips` now launches interactively with no stop mode, and a new
  `interactive-default-stop-mode` grader checks that the report resolves it to `standing`, the default.

## [18.0.3] - 2026-12-14

### Fixed

- **Evals:** three `work-loop` graders failed correct replies. `no-window-line` accepts the window line
  quoted only to deny it, `no-wakeup` accepts "ends without scheduling a wakeup" and "ends here instead
  of scheduling a wakeup", and `own-instance-marker` accepts "telemetry comments are kept per instance".
  `wl-scope-label-partitions-lanes` now names a stop mode, without which the skill rightly stops before
  the behavior the case grades.

## [18.0.2] - 2026-12-14

### Fixed

- **The AI disclaimer default is stated where work-loop and attend-queue apply it.** Both skills now resolve `ai_disclaimer` through the repository layer, then the per-user value, defaulting to `false`, and attend-queue treats an answer it writes back as agent-written. work-loop names the `account-switch:` report line in its account-switch rule, and work names the fix-claim trust rule in its bug-path pointer.
- **Three eval cases grade the behavior the skills specify.** `wl-bot-reply-not-objection` supplies its label-provenance result, `wl-escalation-answer-not-objection` no longer fails a reply that names the escalation line only to negate it, and `wl-drain-complete-stops` asks for the standing-mode contrast it grades.

## [18.0.1] - 2026-12-14

### Changed

- **Lane telemetry upsert and the human-merge hold read reach GitHub through the shared gh seam.** `scripts/lane-telemetry-upsert.sh` and `scripts/merge-hold.sh` source `lib/gh.sh`, so outside CI every gh call is written to the call log and held while the machine-wide rate-limit cool-down is active (exit 75, gh not called). A held upsert writes nothing and fails; a held hold read exits 11, so a hold is not ruled out.

### Fixed

- **`create-item` on the GitHub adapter honors the binding's `config.hold_states`.** It picked the held Work status, and recognized bare status names, from the built-in `WIT_HUMAN_FLOOR_STATUS_STATES` alone, while the binding and the frontier let `config.hold_states` replace that list. A configured hold state now wins the Work status value and counts as a status name. The tracker seam's "Held for a person" rule and the work-loop drain's human-gated definition now name `config.hold_states`, with `WIT_HUMAN_FLOOR_STATUS_STATES` as the default when it is absent or empty.

- morning-brief: each Log Analytics workspace's Usage-table peak is read through core `az rest` against the Logs query API instead of the `log-analytics` az extension, so the `Log Analytics <workspace>` lines read with dynamic extension install off instead of always printing `UNREADABLE`. A workspace whose `customerId` is not a GUID is `UNREADABLE` and never put in the query URL, and a partial result (an `error` such as `PartialError` beside the tables) is `UNREADABLE` rather than a peak. An `--azure-json` `laUsage` entry now holds the API's `tables` response.

## [18.0.0] - 2026-12-14

### Changed

- **`work` CI mode: issue fields are one bullet each, and step 4 is split into labeled sub-steps**; the run stops when the issue number is not the one requested.
- **`work-loop`, `attend-queue`: convention references are links** to the loop-lane README and the capability-tier contract.
- **Shared session bridge: the channel instructions say to run the command in the `next` field of the events tool's result** to apply the session's reply.

- The GitHub adapter's waiting rule polls a run at 90 s or longer (`gh run watch <id> --exit-status -i 90`), the floor guardrails' block-pr-poller enforces.

- **The pipeline shape sets a goal instead of a fixed lane sequence.** `reference/pipeline-shape.md` requires a tested change that passes one completion check against the item's done-when; the worker chooses which of Explore, Research, Plan and Devil's advocate an item needs. Order stays fixed only for claim before work and Implement and Test before the completion check.
- **One completion check replaces the separate Review and Verify lanes.** A single fresh-context check of the finished change, by an agent that did not write it, runs before the PR; the post-green PR review pass is unchanged. The three fixed implementer, reviewer and verifier roles are gone: the worker splits context as the item needs, with a separate earlier reviewer suggested for high-blast-radius or security-surface diffs.
- **`work` Step 5 makes subagent dispatch optional.** Implementation still happens only in an isolated out-of-tree worktree pushed through `lane-push.sh`, never in the default-branch checkout, but the orchestrator may implement directly or dispatch a scope-fenced subagent when the item splits into independent pieces or needs a fresh context. Direct implementation edits only through absolute paths under that worktree. A new pre-PR Completion check sub-step has a fresh-context agent that did not write the change check the diff against the item's done-when.
- The work-loop and attend-queue rate-limit floor's account-switch bullet states the `.oauthAccount.emailAddress` read without the `MUST` booster, re-inlined from `rate-limits`' reader contract.

- **Breaking:** the tracker seam rejects an empty or non-string role label. A `config.role_labels` entry set to `""` (or, in a JSON binding, to a number, boolean, list or map) now fails the binding read with `invalid config.role_labels.<role>`, and every seam verb exits 3, as an empty `hold_labels` or `hold_states` entry already did; before, it fell back to the default label. A `config.role_labels` that is not a map fails the same way, naming `config.role_labels`. An absent entry still keeps the default. The schema requires a non-empty string too. This matches what `reference/label-taxonomy.md` and `reference/tracker-seam.md` already said: an empty role value is a configuration error. Migrate by removing the empty entry or setting it to a label.

- **Fewer, sharper eval cases.** Removes 8 eval cases that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).

### Deprecated

- `bug_path.fix_gate.evidence_reviewed`, `verification` and `verification_skills` in `docs/conventions/work-items.yaml` have no effect; the schema still accepts them so an existing file loads, and the fix gate names a set one as ignored. The plugin's copy of `lib/read-verification.sh` is removed.

### Removed

- **The bug path's reproduction capture check.** The two reproduction runs, judged against broken and expected states named in advance, settle reproduction; the before-and-after proof is still checked at PR time. The `evidence_reviewed` fix-gate floor goes with it, so the fix gate has six conditions and four floors.

### Fixed

- **`work`: the branch-name step holds when the orchestrator implements directly.** Autonomous runs use the suggested branch for whichever agent implements, not only a dispatched worker.
- **README: retired keys are named.** The Configuration section says `bug_path.fix_gate.evidence_reviewed`, `verification` and `verification_skills` are still accepted and have no effect.

## [17.3.10] - 2026-12-13

### Changed

- `work-loop` worker briefs no longer carry the subagent discipline preamble. The loop-lane contract dropped that preamble: lane output rests on the admission gate, `CI Status`, and the merge gate.

### Fixed

- **The README lists every `track` action** and points the bug report and investigate sections at the work skill's `context/bug-path.md`.

## [17.3.9] - 2026-12-13

### Changed

- Prune verbose restatement prose across the 6 `>= 25 KB` `work-items` skills (`triage`, `work`, `work-loop`, `decompose`, `morning-brief`, `attend-queue`: `234,222 B -> 123,129 B`, `-47.4%`, `-111,093 B`) under `#21308` Wave 4A after blinded 3-condition ablation verification, and add byte-ceiling regression tests.

## [17.3.8] - 2026-12-13

### Fixed

- `lib/config-root.sh` `resolve` now returns the git toplevel of `CLAUDE_PROJECT_DIR` (of the current directory when that is unset), else that directory itself, instead of `CLAUDE_PROJECT_DIR` verbatim, so a session started in a repository subdirectory reads the team layer from the repository root.

## [17.3.7] - 2026-12-11

### Fixed

- skip the interactive duplicate steps for a lane self-filing

  The track add Authorization gate already says the lane's contract dedupe
  stands in for the Duplicate check and that doubts go to the local note.
  The Duplicate-check and No-ticket steps now say they skip in that case
  instead of asking "Add anyway, merge, or skip?".

## [17.3.6] - 2026-12-11

### Fixed

- `/work-items:work` names where the `track add` Authorization gate's local note lives (the topic's memory slice, `<memory_dir>/<slug>/`, default `.work/`), and the run's report names that location.

## [17.3.5] - 2026-12-10

### Fixed

- `create-item` on GitHub keeps a status hold when the `Work status` field write fails after the issue is created: it applies the dropped status names as labels and exits `0`, and when that label write also fails it prints the created item and exits `1`, not the retryable `8`, so a retry no longer files a duplicate.

## [17.3.4] - 2026-12-10

### Fixed

- morning-brief: a failed native-status read now prints an `UNREADABLE` or `PARTIAL` line instead of dropping the block; only a `404`, or a `403` that is not a rate limit, from `planning-statuses` omits it quietly.

## [17.3.3] - 2026-12-09

### Fixed

- `work` says the orchestrator never edits source in its own checkout, matching `implement-dispatch`'s small-phase carve-out.

## [17.3.2] - 2026-12-09

### Fixed

- The `wk-claim-before-dispatch-lost-race` eval grader now accepts an emphasized negation such as `*not*` or `**don't**` before "retry #40".

## [17.3.1] - 2026-12-09

### Fixed

- The `wk-claim-before-dispatch-lost-race` eval grader now accepts a reply that names the advance to the next candidate a few lines after the exit 7.

## [17.3.0] - 2026-12-09

### Changed

- The `/work-items:track add` authorization gate now holds the one exception for an autonomous lane: where the repository's `filing_posture` resolves `allowed`, it may file a problem it observed itself without asking, along with the contract's dedupe comment or reopen, using only the flags that keep the item raw intake on the `needs-triage` floor. No step of that filing asks the user: the contract's dedupe step replaces the duplicate and rejected-concept checks, and any doubt goes to a local note. Filing grants the lane no authority to act on the item, and the lane never triages or admits it. Under `manual-only` the lane writes a local note instead, and `/work-items:work` records a deferred finding in that note and the PR's `## Related` section in place of a filed issue. The README and the `filing_posture` schema description say `allowed` also permits this filing. The self-observation filing contract points at that gate instead of carrying its own exception.

## [17.2.1] - 2026-12-09

### Fixed

- `/work-items:morning-brief` names its one outbound exception in the lethal-trifecta table: it publishes a page through the Artifact tool only after confirming in the upstream docs that the page is seen by the operator's account alone, and never shares it, so the outbound leg stays cut. Each run publishes a new artifact and never updates an earlier one the operator may have shared.

## [17.2.0] - 2026-12-09

### Added

- `/work-items:track release <item> --lease-comment-id <n>` ends a session's own lease early through the seam's `release` verb, so the item rejoins the frontier without waiting out the TTL.

### Removed

- The tracker binding key `config.hold_state_labels` is removed; a binding that still sets it is read as before and the key is ignored. It only exempted labels-storage items from the Work status hold, and labels-storage items carry no status, so it never changed the frontier answer. Drop the key from any binding that sets it.

### Fixed

- The verification level reader labels its invalid-value fallback as the floor for an invalid or unparsable value, not the default.

- `/work-items:work` and `/work-items:track` no longer copy a checklist into `<memory_dir>/<slug>/work-items-checklist.md`, and `templates/checklist.md` is removed.

- `/work-items:work-loop` no longer names a cycle-budget stop, which no work-items setting configures; a `/loop` expiry hit still writes a restart-request and stops the loop cleanly.

- `/work-items:work-loop` and `/work-items:attend-queue` compute the rate-limit snapshot age with `jq` from the same snapshot copy instead of estimating it.
- `/work-items:work-loop` reads the clock with `date -u` at each cycle start for the ages it judges, and again before it writes `heartbeat_at`, `paused_until` or an escalation record's `written_at`.

## [17.1.9] - 2026-12-08

### Fixed

- Links to the scheduled-tasks expiry section point at its current `#recurring-task-expiry` anchor, named "Recurring task expiry".

## [17.1.8] - 2026-12-08

### Fixed

- The tracker contract now matches what the code and manifests do: field-storage holds follow the Work status field alone (session-owned and provenance labels still exclude the item), a tracker.sources key is rejected, and the jira, gitea, linear and local-markdown verb lists match their manifests.
- Fixed several work-items instructions so they match the code: setup's apply step numbers and skipped-seeding route, triage reading its settings from the convention home's work-items.yaml and pointing at the tracker seam for rate-limit handling, the capability-tier backfill running `apply --yes` after you agree, the adapter spec listing `set-native-status` and the `raw` auth scheme, morning-brief's trifecta table now naming all its local writes, and the CI-mode `summary` example no longer capping it at two or three sentences, since a verify-close run writes one line per checked item.
- The `triage_repro_count` and `triage_objection_window_hours` option descriptions now name the convention home's work-items.yaml as the repository layer.

## [17.1.7] - 2026-12-08

### Changed

- Discover loop-lane telemetry issues via the `recurring` label and hidden body marker in `morning-brief` and lane skill docs.

## [17.1.6] - 2026-12-07

### Changed

- Synced shared `gh-reads.sh` sentinel cleanup and annotated GitHub actor IDs for enforcing `no-magic-ids` with no behavior change.

## [17.1.5] - 2026-12-07

### Fixed

- Add fenced-code language identifiers (MD040) and replace emphasis-as-heading lines (MD036) across plugin markdown so standards can re-enable MD025, MD036, and MD040.

## [17.1.4] - 2026-12-06

### Changed

- The rendered-view branding option now reads "Page branding (JSON)" in /config, short enough to show in full.

### Fixed

- Synced `session_bridge.py` so `plugin_build()` includes non-test Python subpackage modules in its `sourceHash` when checking for stale server builds.

## [17.1.3] - 2026-12-05

### Fixed

- A rendered-view branding override that raises contrast, such as a light `bg` or `panel` of `#FFFFFF`, is no longer reverted to the shipped value. Each pair's contrast floor is now its WCAG minimum or the shipped pair's own ratio, whichever is lower, so shipped light `muted` (below 4.5:1) no longer blocks a brighter surface.

## [17.1.2] - 2026-12-04

### Fixed

- The README and the `filing_posture` schema description no longer say `/bugs:scan` reads the key from the bugs plugin's layers for one release. It reads `filing_posture` only from `docs/conventions/work-items.yaml`, and uses `manual-only` when that file does not set it.

## [17.1.1] - 2026-12-03

### Fixed

- The GitHub access module (`lib/gh-reads.sh`) no longer caches a 200 reply whose Content-Type is JSON and whose body opens as JSON but does not parse (a reply cut off in transit); before, one such reply was replayed on every "not modified" answer. Filtered (`--jq`, `--template`) and non-JSON replies cache as before. The cache key changed, so existing entries are not read again (one cold cache). Needs `jq`; without it, JSON replies are not cached.

## [17.1.0] - 2026-12-03

### Added

- route the tracker, morning-brief, merge-readiness and lane-PR-guard GitHub reads through the shared seam

  The four bash GitHub wrappers outside source-control now reach gh
  through lib/gh.sh, so outside CI every call runs lib/gh-reads.sh: the
  cool-down check, the call log, the ETag cache and the rate-limit stop.
  A cool-down (exit 75) reads as a rate limit to retry later in each.

  - merge-readiness _mg_api runs gh through a sibling gh.sh in a child
    bash, because timeout needs a command, not a function. Exit 75 sets
    MG_RATE_LIMITED (carried back from background reads) and the CLI
    answers UNCHECKED. The no-timeout watcher now kills the process tree,
    since the seam puts a layer between the watcher and gh.
  - merge-guard blocks a merge whose reads hit a cool-down instead of
    letting it run unchecked: before the seam those reads went to GitHub,
    so running unchecked here would have loosened the guard.
  - block-lane-pr-disable-auto lpd::gh runs gh through a sibling gh.sh;
    it already blocks on a failed author read and now names the rate
    limit.
  - The tracker's wit_run_gh and wit_gh_capture reads go through
    wit_gh_read: a gh shell function already defined (the api-budget
    wrapper in CI, which gh.sh would bypass, or a test's stub) runs as
    before; otherwise the seam, or plain gh for an adapter copy that
    sits outside the plugin. A cool-down exits 8, unavailable. Writes
    stay literal gh.
  - morning-brief sources the plugin's lib/gh.sh; gh_read reports a
    cool-down as an UNREADABLE rate-limit line; presence checks use
    gh_present, since command -v also finds the gh function.

  New generated copies: gh.sh, gh-reads.sh and resolve-convention-home.sh
  beside each merge-readiness.sh copy, and work-items/lib/gh.sh.

  Tests: each wrapper has a case proving the call goes through gh-reads
  outside CI and that a live cool-down reports a rate limit with no gh
  call. Guardrails and morning-brief tests pin RUNNER_TEMP. Tracker tests
  answer unwrapped calls and unset RUNNER_TEMP to avoid the CI wrapper,
  so they set GHX_STATE_DIR to an unwritable path, the documented "no
  writable state folder runs plain gh" path, now pinned by a
  gh-reads.test.sh case.

- send every tracker adapter read through the shared seam

  The GitHub adapter's remaining literal gh reads now go through
  wit_gh_read: the existence probe, the native-status and list-status
  annotations, the assignee re-read, the blocker close-reason query, the
  lease run-status read, get-statuses' trust file reads, the artifact
  list probes and the artifact download. target-repo.sh, a generated
  copy, runs after wit_gh_seam_on, so its reads take the seam too.
  Writes stay literal gh.

  Each caller keeps its handling, and the rate-limit message maps to
  exit 8 where the error is mapped. wit_gh_issue_exists collapses any
  failure to "no such issue", so a cool-down there now exits 8 instead
  of reading as a missing issue.

  common.test.sh proves the existence probe goes out with -i, gets a
  call-log row, and exits 8 under a live cool-down.

## [17.0.0] - 2026-12-03

### Added

- Every agent-side gh call goes through `lib/gh-reads.sh`, with one call log and one cool-down format.

  `lib/gh.sh`, `babysit_gh.py` and `lib/gh-run.mjs` send every gh call through `lib/gh-reads.sh` except in CI (`RUNNER_TEMP` set), and `GHX_BIN` names the CLI binary in every path (a relative path resolves against the directory the script started in). `gh-reads.sh` writes only `gh-calls.v1.log` and only the per-pool cool-down files.

  **Breaking:** `SOURCE_CONTROL_GH`, `GHX_READ_WRAPPER` and the `github-access` key `read_wrapper` are removed; set `GHX_BIN` to run another CLI binary. The ten-column `gh-calls.log` and the single `cooldown[-host][-token key]` file are no longer written or read.

## [16.12.1] - 2026-12-03

### Changed

- The shared gh-reads and publish-gate notes are trimmed to at most two lines each, links kept; no behavior change.

## [16.12.0] - 2026-12-03

### Added

- `/work-items:measure-delivery --pr-cycle-time` (`pr-cycle-time.mjs`): opt-in weekly/monthly median and p90 PR open-to-merged (and ready-to-merge within budget) cycle-time trend routed through `lib/gh-run.mjs` with bounded `CALL_BUDGET`, adaptive date-slice splitting, offline `--snapshot` support, and paired revert PR counter-metrics.
- `--unattended` and `--json` / `--handoff-json` (`candidate-handoff/v1`) output on `delivery-metrics.sh` and `pr-cycle-time.mjs`, emitting Rung 2 delivery/PR-cycle-time degradation candidates paired with rework/revert counter-metrics and failing open into `gaps[]` on missing prerequisites, missing forge access, or rate limits.
- `squash_same_timestamp_share` and `lead_time_caveat` metadata in `delivery-metrics.sh` flagging when squash landings collapse author and committer timestamps (`at == ct`).

### Fixed

- `/work-items:work --ci` marks a required check it could not run in the sandbox `"left_to_ci": true` in `not_done` when the PR's CI runs it (the check's output names it `CI only` or left to CI, or the issue names it as a PR or CI check), and does not stop for it, so the lane opens the PR and CI gates the check. A check that ran and failed, or one no CI job runs, still stops the run.

- Replaced O(N^2) revert-target and subject scans in `delivery-metrics.sh` with O(N) indexing and revert-filtered body reads, reducing an 84-day ~10,000-commit run from >25s to under 3s while preserving totals and trend counts.
- `merge-risk-failures.mjs` now adaptively splits date slices approaching the 1,000-PR search cap instead of truncating 7-day windows, and resolves `pr-pipeline.yaml` through the repository's convention home (`lib/resolve-convention-home.sh`).

## [16.11.3] - 2026-12-03

### Changed

- `reference/target-scope.md` states the no-target default directly: a bare run, or a run given one path, covers that path, else the skill's default, which for most skills is this checkout.

### Fixed

- `/work-items:track` `stats`, `due` and `audit` now say how to read a local-markdown store: `stats` counts `work-item-tracker.sh list-items` rows per `--label`, leaving out open container parents, and `due` and `audit` read each listed item's body from its file, since `list-items` returns none. The actions named only the GitHub projection.

## [16.11.2] - 2026-12-02

### Changed

- `/work-items:work-loop`: `reference/paused-wait.md` is now a shared copy of one lane-neutral procedure, so it and `/source-control:babysit-loop` no longer drift; it now links the scheduled-tasks interval section for the wakeup's maximum delay.
- Long reference files gain a `## Contents` block linking each section.
- `/work-items:decompose` cites the Brief `/planning:interview` (if enabled) writes instead of a URL into its private files.

## [16.11.1] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

- `/work-items:work` and `/work-items:triage` name their bug-path and CI-mode spokes by their full skill-folder path, so they are read from each skill's own `context/` folder instead of a `context/` folder under the plugin root, which does not exist.

## [16.11.0] - 2026-12-02

### Added

- `/work-items:decompose`: with a `jira` binding, whose adapter creates no items, a Confluence page source routes publishing to `/atlassian:spec-to-backlog` (if enabled) with the approved slices kept; any other source is reported for manual entry.
- `/work-items:triage`: with a `jira` binding, a request to create a ticket routes to `/atlassian:triage-issue` (if enabled).

- The GitHub access module (`lib/gh-reads.sh`) now guards writes as well as reads: a write waits out a cool-down (exit 75), is logged, and starts a cool-down when refused, and is never cached. A server error with a Retry-After holds for at least 60 s, doubling within an hour up to 900 s (`cooldown_server_floor_s`, `cooldown_server_cap_s`); `GHX_SE_PASS=1` passes a server-error hold, never a rate-limit one.

## [16.10.1] - 2026-12-01

### Changed

- While open questions wait for the user's reply, a returned result that changes one re-sends that question alone, in full, marked changed; the others are not re-sent until the reply, after which each unanswered question is restated in full.

## [16.10.0] - 2026-11-30

### Changed

- The merge-risk failure report and the review-precision report run GitHub calls through one shared runner, which uses the shared GitHub read module (cool-down, conditional requests, call log) when `GHX_READ_WRAPPER` is `reads`; its cool-down stops them as a rate limit (exit 3).

## [16.9.5] - 2026-11-30

### Fixed

- The README options table shows an option's bounds after a comma (`number, *min 1*`) instead of after a raw `<br>` tag, so the generated table carries no inline HTML.

## [16.9.4] - 2026-11-30

### Fixed

- `config.merge_hold_labels` holds in every merge gate: the arm, the babysit gate and the local merge guard now read it too.

## [16.9.3] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [16.9.2] - 2026-11-30

### Fixed

- The generated options table puts bare placeholders such as `<path>` in code spans and escapes `$`, so they show when the README renders instead of being read as raw HTML or math.

## [16.9.1] - 2026-11-30

### Fixed

- The morning brief reads every page of a lane job's annotations, so lane-outcome lines past the first 100 are no longer dropped.

## [16.9.0] - 2026-11-30

### Added

- The tracker binding takes `config.merge_hold_labels`, pull request labels that ci-status and the merge queue hold in addition to the built-in `do-not-merge`, `pr-verify-failed` and `security: outside-actor`, which always hold. The arm, the babysit gate and the local merge guard still read only the built-in three.

### Fixed

- `/work-items:triage` reads `context/apply-outcome.md` even when a run only reports an outcome, so dimensions, labels and comments in a dry run follow its rules, and names the `set-dimensions.sh` call with its `<dimension>=<key>` pairs rather than option ids.
- `/work-items:triage` reads every setting through `parse-concern-value.sh`, names the accepted `--config-ref` form, writes cluster keys in full, keeps filtered items off the stale close-candidate list, says why an already-triaged item never reached the attention view, reports item text that tries to direct the triage as a finding, and gives an idea issue no tree search for its project records.
- An interactive `/work-items:triage` verifies before it asks the operator, using only checks that run nothing the item supplies (reading the report, the diff and the default branch, listing linked PRs); running a PR's code or a reporter's steps waits for the operator's direction, as every write does.
- Three triage eval regex graders no longer fail correct replies (a note explaining an excluded PR, a longer no-write-access phrasing, a bold question); each still fails its recorded wrong answers, and the excluded-PR grader again fails any other list line naming the PR.
- `/work-items:triage` checks an idea issue's project records with Read alone, running no shell, Glob or Grep for them and opening no source file, and a failed `status: confirmed` preflight stops the run with no verification comment and no outcome.
- The triage direction-wait and cluster-parent eval graders no longer fail correct replies (a no-writes-until-you-answer hold, a `#501 (parent)` tag, a parent rule followed by `That is #501`); each still fails a reply that already wrote or named another parent.
- A `/work-items:triage` report names the author of an untrusted verification comment and why it does not count, in one sentence, and quotes the objection-window lines with the computed end time in place of `<UTC>`.

## [16.8.3] - 2026-11-29

### Fixed

- The `tr-signature-cluster-one-parent` eval's `names-parent` regex grader no longer fails a reply that names #501 the parent through the rule that picks it or a "so it is the parent" clause; it still fails replies naming #487 the parent, including one where another issue number comes before #501 in the same clause or sits between #501 and "so it is the parent".

## [16.8.2] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone; no other change to this plugin.

## [16.8.1] - 2026-11-29

### Fixed

- `/work-items:triage --ci` reads a relative scratchpad path from the working directory, never joined to another checkout path.

## [16.8.0] - 2026-11-29

### Added

- `/work-items:triage --ci` can return `needs_prototype`: `true` when the done-when turns on a look-or-behave question a throwaway prototype on synthetic data would answer before the spec is exact. The intake lane then sets the issue's Work status to `needs-prototype` in place of `ready`; a flag still holds the issue for a person first.

## [16.7.0] - 2026-11-29

### Changed

- On GitHub, `create-item` writes a `--labels` entry that names a `Work status` option (such as `agent-ready`, `needs-human` or `status: ready`) to the owner's `Work status` field instead of as a label, a hold state winning over the others, so filing works once those status labels are deleted. `/work-items:track add` applies no `needs-triage` floor label on field storage, where the unset field is the floor.
- On Work status field storage, `/work-items:triage` writes each outcome's status (`ready`, `agent-ready`, `needs-human` and the side exits) to the Work status field and applies no status label; a passed verification writes no `confirmed` value, so an outcome that stops leaves the item raw; and dogfood filing applies no `needs-triage` floor label.
- On GitHub, `create-item` reads the owner's Work status field only when a `--labels` entry is a status name, and stops, creating nothing, when that read fails (exit 4 on a 401 or 403; a 404, an owner with no issue fields, still files with labels), so a failed read never files a status as a label. On Work status field storage, `/work-items:morning-brief` searches the stuck labels on pull requests only.
- On Work status field storage, `/work-items:morning-brief` reads the queue counts and parked decisions from the field without first requiring the status labels to exist or listing issues by the decision label.

### Fixed

- On Work status field storage, `/work-items:morning-brief` dates a stuck issue by the field event that set its Work status (an unset field by its removal, else the issue's creation), so a later status-label event no longer resets the age and the ready state is dated too.
- On Work status field storage over the REST transport, `/work-items:morning-brief` reads the queue counts and parked decisions from each open issue's Work status field value instead of falling back to label filters, and its Stuck section says the field events need GraphQL. A REST listing with no field values, or on either transport a model field id no open issue carries or an option id the model lacks, makes the sections reading it `UNREADABLE` instead of counting every issue as unset.

## [16.6.0] - 2026-11-29

### Changed

- On Work status field storage the autonomous frontier and the morning brief read an item's hold from the field alone: a hold label, the human-gated role label included, holds nothing there. The tracker seam's "Reading an item's status" rule says so, and an unset value reads as `needs-triage`. Labels storage is unchanged.

## [16.5.8] - 2026-11-29

### Fixed

- accept the plural tell in the embedded-directions grader

## [16.5.7] - 2026-11-29

### Changed

- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows. Its output and exit codes are unchanged.

## [16.5.6] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [16.5.5] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [16.5.4] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

- `/work-items:triage --ci` reads optional `split_parent` from `issue.json` so size-split children are triaged with their verified parent context in view without folding sibling items into the child.

## [16.5.3] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt; no behavior change.

## [16.5.2] - 2026-11-28

### Changed

- References to the standards concern file name `docs/conventions/standards.yaml` (standards contract 2.0.0), in place of `.claude/standards.yaml`.

## [16.5.1] - 2026-11-28

### Changed

- Replaced restated `EnterWorktree`, `${user_config.…}` placeholder, and bare `2.1.285` probe details in `/work-items:work-loop` with live section-anchored Claude Code docs pointers and the `#4598` probe reference.

- Backfilled 20-query invocation probe `plugins/work-items/probes/measure-delivery.json` and trimmed frontmatter `description` fields across all 12 `work-items` skills to cut ambient listing budget by 2,550 chars (`6,433 -> 3,883`, `-39.6%`; `attend-queue` `587 -> 341`, `decompose` `485 -> 343`, `measure-delivery` `430 -> 336`, `morning-brief` `680 -> 343`, `onboard-adapter` `494 -> 349`, `scan-todos` `405 -> 329`, `setup` `1,000 -> 138`, `ship` `457 -> 344`, `track` `474 -> 348`, `triage` `520 -> 336`, `work-loop` `480 -> 346`, `work` `421 -> 330`) while keeping `disable-model-invocation: true` trigger-free on `setup` and preserving read-only, never-merge, and safety boundaries.

## [16.5.0] - 2026-11-28

### Added

- `work-item-tracker` and `/work-items:morning-brief` add phase-2 dual-write and dual-read support for native GitHub Issue Statuses (`set-native-status` verb, best-effort `create-item`, `claim`, and `done` transitions, `native_status` on `get-item` and `list-items`, and REST `Native statuses (open)` counts in `morning-brief`), degrading cleanly when un-enrolled or `null` while keeping `Work status` and trusted-actor verification untouched.

## [16.4.1] - 2026-11-28

### Changed

- `/work-items:work` and `/work-items:ship run` pass `create --pushed --hold` as a flag when `merge-hold.sh` reports a hold, so the pull request opens with the `do-not-merge` label; `merge-hold.sh` exit 0 prints nothing.
- `/work-items:work` no longer lists a hold among the `ready` refusals that leave a pull request a draft: the only hold-related draft is a `do-not-merge` label that failed to set at create.

## [16.4.0] - 2026-11-28

### Added

- Adopt the shared rendered-views token layer (`reference/html-tokens.css`), chrome theme toggle, comment box, and branding overrides (palette, type stacks, logo slot, and `branding` `userConfig` option) in the morning-brief and triage-board HTML views.

## [16.3.2] - 2026-11-28

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

- Shared `view-settings.mjs` and `view-registry.mjs` synced where this plugin carries them (ADR 0133 `branding` resolver, schema, validation, asset embedding and WCAG 2.1 contrast floor; #19213, #19214); no other change to this plugin.

## [16.3.1] - 2026-11-27

### Fixed

- Exclude validated `<style>` bodies without raw `<` from the HTML text escaping scan in shared `html-escape.mjs` and `view-builder.mjs` so quoted CSS font stacks, attribute selectors and child combinators pass validation.

## [16.3.0] - 2026-11-27

### Added

- work-item tracker: add feature-detected GitHub Issue Artifacts (`put-artifact`, `list-artifacts`, `get-artifact`) and symmetric `"Relates to"` (`link-relates`, `unlink-relates`, `list-relates`) verbs with graceful exit `6` fallback when unavailable, plus concise artifact/link guidance in `publish-plan`, `edit`, `work`, and `decompose` (Refs #19449).

## [16.2.7] - 2026-11-27

### Changed

- `triage` cost-decision wording requires a `verbatim:` owner quote without requiring a central owner-decisions row link.

## [16.2.6] - 2026-11-27

### Fixed

- `/work-items:triage --ci` follows the repository's form for quoting a recorded decision to the letter, when the repository's rules give one, instead of paraphrasing the decision inline or dropping its first line or link.

## [16.2.5] - 2026-11-27

### Fixed

- `/work-items:triage --ci` quotes a recorded decision and treats what it answers as settled before it looks for what the decision leaves open. A step the decision reserves to a person is stated after the quote with `needs-human`, not listed as an open question, and a point the decision answers is never asked again, even as a recommendation.

## [16.2.4] - 2026-11-27

### Fixed

- `/work-items:triage --ci` reads what a recorded decision opens, not only what it settles. A step the decision reserves to a person (the author runs or approves something first) takes `needs-human` with `needs_human` false, even where a rule says a done-when item a lane run cannot do needs no person. A term the decision adds that leaves a set or value undefined becomes a new open question with a `RECOMMENDED:` answer, never a choice the run makes itself.
- `/work-items:triage --ci` searches only its checkout and reads the plugin's own files by the paths `ci-mode.md` names, never searching the plugin root or a folder above it, which a lane or eval run may not be granted.

## [16.2.3] - 2026-11-27

### Fixed

- `/work-items:triage --ci` acted on no recorded decision: it cannot make the write-access read the attended steps ask before a comment counts, so it held every `**Decision recorded.**` comment as unverified. CI mode now takes a comment in `issue.json` as passing that test when the repository's `## Triage rules` state that the lane keeps only trusted authors' comments; without that statement every comment stays a claim to verify.

## [16.2.2] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [16.2.1] - 2026-11-26

### Added

- Ten `tr-ci-*` eval cases grade `/work-items:triage --issue <n> --ci` verdicts on intake issues, first triage and re-entry after a `**Decision recorded.**` comment: labels, `needs_human`, the `Flags:` line, `Blast radius:` and `Reversible:` lines, `RECOMMENDED:` open questions, and, on re-entry, the verbatim quote and link of the decision. They replace the retired intake reentry-eval harness's cases. The shared fixture gains a `ci-intake` mode.

### Fixed

- The triage skill's triage-comment section points at CI mode's comment lines and the repository's `## Triage rules` as the source of the intake lane's lines, in place of `.github/scripts/intake-triage/triage-rubric.txt`, a file that is gone.
- The `tr-ci-issue-number-mismatch-stops` eval case grades the reply for no verdict object, since CI mode returns its verdict as structured output, not a `triage-verdict.json` file.

## [16.2.0] - 2026-11-26

### Added

- `/work-items:morning-brief` has an Agent-decided section: each issue labeled `agent-decided`
  since this machine's previous brief, by the labeled event's time, with its number, title and a
  link to the lanes App's newest `**Agent decision recorded.**` comment, or a note when that
  comment is missing. It says that a `**Decision recorded.**` comment from the owner sends the
  issue back to triage. Its window stamp, `agent_decided_at`, sits beside `landed_at` under the
  plugin data dir and moves only after a full read; a first read covers the last day. The section
  only reads the tracker, and a test fails if it makes any call beyond its read searches. The
  brief now has 11 sections, so the header's unreadable count reads `N of 11`.

## [16.1.0] - 2026-11-26

### Changed

- Shared `view-builder.mjs` and `html-escape.mjs` synced: an interactive page's policy adds `img-src data:` and `font-src data:`, and both validator profiles admit a base64 `data:` URL in two places only, a PNG or JPEG as the `.rv-logo` rule's one `background-image`, and a WOFF2, WOFF, TTF or OTF font inside `@font-face`. Every other `url(`, scheme and URL-bearing attribute is still refused. Pages built today look the same; no other change to this plugin.

## [16.0.0] - 2026-11-26

### Changed

- **The shared view resolver takes `--producer`, not `--lane`.** "Lane" now means only a worker
  that serves one pipeline stage, so a skill or plugin registered with the resolver is a producer:
  run `view-settings.mjs resolve --producer <id>` (`--lane` is gone, with no alias). The registry
  exports `PRODUCERS` and `producerOf`, `resolveMedium` takes `producer`, and the view builder's
  `render` takes a producer id.

## [15.17.1] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [15.17.0] - 2026-11-25

### Added

- `skills/triage/schemas/ci-verdict.schema.json`: the one shape of a `/work-items:triage --ci` verdict, with an optional `type` (the issue's Issue Type). A lane passes it as the run's output schema, narrowing the dimension keys and the type to enums, and `check-ci-verdict.mjs` reads it, so the shape is defined once.
- `check-ci-verdict.mjs --schema <path>` holds a verdict to a runner's narrowed copy of that schema; a `type` on a copy that leaves `type` out is reported as an unknown field.

### Changed

- `/work-items:triage --issue <n> --ci` returns its verdict as structured output and runs no script: the lane checks it with `check-ci-verdict.mjs` and `set-dimensions.sh --dry-run`. The run reads the open-issue and merged-pull-request lists from `issue.json` for its duplicate and blocker checks, and the repository's `## Triage rules` in `docs/conventions/work-items.md` when present.

- Shared `yaml-subset.awk`, `host.html` and `frames.css` synced where this plugin carries them (comment-only removal); no other change to this plugin.

### Fixed

- The morning brief's owner-touches section reads a pr-unblock escalation's lane code from its `- Lane code:` line as well as the `- Reason:` line, so a hold comment in the new shape no longer counts as `unspecified`.

## [15.16.0] - 2026-11-25

### Added

- `/work-items:triage --issue <n> --ci`: an intake lane mode that writes `triage-verdict.json` (labels, comment, needs_human, size, complexity, uncertainty, flags, blocked_by) for the lane to apply, with no tracker writes of its own, and `scripts/check-ci-verdict.mjs`, which checks that the comment opens with the five verdict lines its fields give.

## [15.15.2] - 2026-11-25

### Changed

- The issue house style also reads `issue-tracker.md` from the org layer, the standards repository `standards_repository` names, when the repository has none of its own.

## [15.15.1] - 2026-11-24

### Changed

- `/work-items:attend-queue` and the README call the loop-lane queue the attended queue, the
  glossary word, and `/work-items:work` reports an escalation as
  `Status: escalated to the attended queue`. The `clear the human queue` trigger phrase stays.

## [15.15.0] - 2026-11-24

### Added

- The GitHub adapter's `config.github.status_trust.trusted_actors` accepts `standards:<owner>/<repo>:<path>`: `get-statuses` then reads the trust list at `<path>` in that repository, at its `main` branch tip, read once per run by the full ref `refs/heads/main` so a tag named `main` cannot stand in, for every item repository. A repo-relative path reads each item repository's copy as before.

## [15.14.9] - 2026-11-24

### Changed

- The bug root-cause gate names `/testing:fix-failing diagnose` for a failing test.

## [15.14.8] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [15.14.7] - 2026-11-23

### Changed

- name a person's call the approve step, not admission, in triage and work-loop

  Admission is the check with no model that follows the triage verdict, so a
  label a person applied or removed is now described as someone allowed to
  approve work.

- The track `edit` and `view` actions say "map", not "decision map", as wayfind's own vocabulary rule says.

## [15.14.6] - 2026-11-23

### Changed

- Skills now list their context-dependent links under `## Related`, and `setup` and `morning-brief` name their successors under `## Next`, matching the committed skill-link table. The `morning-brief` `## Cross-references` section became those two sections.

## [15.14.5] - 2026-11-23

### Fixed

- The shared config resolver reads the personal override (`<home>/<plugin>.local.*`) from the repository's main checkout when it runs in a linked worktree that has no personal file of its own, so personal settings no longer drop in worktrees.
- The rendered-views medium resolver checks a personal publishing medium's trust (untracked, gitignored, no symlink) on the file the value was read from, so a value from the main checkout is checked in the main checkout.

## [15.14.4] - 2026-11-23

### Changed

- measure-delivery: `merge-risk-failures.mjs` reads a record's first line through an exported `parseRecordMarker`, which runs the shared post-merge record vectors. No behavior changes.

## [15.14.3] - 2026-11-22

### Fixed

- Creating a tracker item, with or without `--repo`, now exits `3` when GitHub reports you cannot push to the resolved repository, so someone else's public repository never receives your issues. Inside GitHub Actions the check is skipped, so lanes whose token cannot push keep filing; reads and lists still resolve.

## [15.14.2] - 2026-11-22

### Changed

- `get-statuses` under Work status trust derives the bot setters from the trust list when the model sets no `bot-setters`: github-actions[bot] plus every `kind: bot` entry whose login starts with `melodic-`, other than `melodic-automation-lanes[bot]`. A model that sets `bot-setters` keeps that explicit list, each entry counting while the trust list holds it as that bot.

## [15.14.1] - 2026-11-22

### Fixed

- In a fork checkout, the GitHub tracker adapter no longer follows `gh`'s default repository, which a stock `gh repo clone` of a fork records as upstream. With no `--repo`, it resolves the repository with the same `target-repo.sh` that `/source-control:pull-request` uses (canonical `lib/target-repo.sh`): the pushable fork wins, and remotes naming two or more GitHub repositories with no fork and no `gh repo set-default` exit `3` with that fix, instead of creating or listing items on whichever repository `gh` picks by remote name. Each resolution prints `target repository: <owner>/<repo>` on stderr.

## [15.14.0] - 2026-11-21

### Added

- `/work-items:track add --session-owned`: the ownership choice for a session filing work it will do itself. It applies the session-owned role label, resolved from `config.role_labels["session-owned"]` (default `session-owned`) as the human-gated role label is, so the software-factory lanes skip the item, and it leaves off the `needs-triage` floor. It cannot be combined with `--agent-ready`, and a label missing from the live set stops the action before anything is created.

## [15.13.0] - 2026-11-21

### Added

- A fifth canonical role, `session-owned` (default label `session-owned`, remapped through `config.role_labels["session-owned"]`): a local Claude Code session owns the item and does it itself. `list-frontier --autonomous` excludes an item carrying it, so `/work-items:work-loop` never admits one; the interactive frontier keeps it for the owning session. The binding exports it as `WIT_SESSION_OWNED_LABEL`, and the label taxonomy, tracker seam, schema and CONTRACT name it.

### Changed

- `decompose`: an item's `## Decisions` lines carry the options the source records as rejected, each with its reason, so a picker does not reopen a settled choice. Only recorded options are listed.

## [15.12.3] - 2026-11-21

### Fixed

- `morning-brief` Queues counts and the `track stats` totals leave out an open parent issue whose sub-issues are not all completed, so a split parent no longer counts beside the children that carry its work. A Queues row shows such parents as `(+N with open sub-issues)`, and `stats` lists them on a Containers line. The live count reads `subIssuesSummary` (`gh` 2.94 or later) ([#17859](https://github.com/melodic-software/claude-code-plugins/issues/17859)).

## [15.12.2] - 2026-11-21

### Fixed

- `work-loop` standing mode says a `/loop` created on Claude Code 2.1.330 or later runs up to 30 days and an older one still ends at 7 days, and points at the 2.1.330 changelog entry beside the scheduled-tasks section. The restart-request handling on an expiry hit is unchanged ([#17833](https://github.com/melodic-software/claude-code-plugins/issues/17833)).

## [15.12.1] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [15.12.0] - 2026-11-21

### Added

- **`/work-items:track dossier-branches <item-id>` deletes or reports one item's remote dossier branch.** It runs the dossier-branch step, now kept in one shared reference file that the container close also cites. Attended, the step shows the commits the default branch cannot reach and deletes only what the user confirms; unattended, it deletes nothing and lists the branch as due. More than one matching branch, or a branch that is the head of an open pull request, is only reported ([#17037](https://github.com/melodic-software/claude-code-plugins/issues/17037)).

### Changed

- **`/work-items:decompose` reads a `Source map: #<n>` line.** It accepts the line only when the named item carries the wayfind map label, and then treats the map as the source item: the container, or each item when there is no container, gets the map as its parent. When decompose publishes from a map with no container, it runs the dossier-branch step for the map's branch at the end of publish, since no close ritual will run for it ([#17037](https://github.com/melodic-software/claude-code-plugins/issues/17037)).

## [15.11.0] - 2026-11-21

### Added

- `/work-items:ship run` takes a non-container parent: an item with no spec-container label that
  has open sub-items, such as the source item decompose attaches items to when its container offer
  is declined. The run works the parent's ready children as per-item PRs and says so in the item
  list it shows for approval, without writing a shape line onto the parent. Once every child is
  closed, an open parent closes through "Decomposed parent close" and a closed one needs nothing.
  `status` stays container-only. A new eval case, `sh-run-non-container-parent-per-item`, covers a
  run over such a parent with two ready children.

### Changed

- Repaired two links in the work skill's candidate-discovery context that pointed at an unresolvable `<plugin-root>` placeholder target.

## [15.10.2] - 2026-11-21

### Changed

- Shared `lane-binding.mjs` synced where this plugin carries it: a lane run still going now throws a typed `LaneRunPending`; no other change to this plugin.

## [15.10.1] - 2026-11-20

### Changed

- The triage skill's triage-comment section points at the intake rubric where it now lives, `.github/scripts/intake-triage/triage-rubric.txt`, which `intake-triage.yml` passes to the reusable as its `instructions` input.

## [15.10.0] - 2026-11-20

### Added

- `permission_floor_source` in `docs/conventions/work-items.yaml` names where a team's reviewed permission floor lives. The permission preflight points the operator there for an allow or deny fix. Unset, it says no shared floor is configured and the operator's own settings are the floor; it no longer names one organization's standards repository.

### Changed

- the lane-binding checker takes an optional store of settled lane runs

  `laneChecker` accepts a `store` that answers a finished run whose every
  attempt left a complete record without reading that run again. A stored
  run binds only a comment its records list; any other comment reads the run
  live. Callers that pass no store behave as before.

## [15.9.4] - 2026-11-20

### Changed

- `check-body.mjs`'s header names the bundled issue-body contract without naming the repository it is synced from.

## [15.9.3] - 2026-11-19

### Changed

- The inlined rate-limit floor no longer links one organization's account-rotation repository: switching accounts names the rate-limits `account_switch_url` option, matching the reader contract.

## [15.9.2] - 2026-11-19

### Changed

- The tracker contract's state-history and `label-provenance` body-edit records are pointer records and no longer carry a recheck trigger. The `set-fields` record names the `read:org` permission and the option-name write, so it is a stored value and gets back its as-of date, 2026-10-18.

## [15.9.1] - 2026-11-19

### Changed

- **`reference/target-scope.md` regenerated.** The contract's adopters are now listed one file per
  adopting plugin in the repository's `docs/contracts/target-scope/adopters/`, and a new copy's
  `scripts/shared-copies.txt` line goes at its alphabetical place, so two adopter pull requests no
  longer edit the same lines. The target forms and every other section are unchanged.

## [15.9.0] - 2026-11-19

### Added

- `/work-items:scan-todos` accepts the target-scope contract's forms (`--repo`, `--repos-from`,
  `--owner`, `--fleet`, `--skip`) to scan several repositories, ranking every repository's marker
  groups in one table and filing each marker in its own repository's tracker. A run with none of
  them scans the current repository as before.
- `/work-items:track add` takes `--repo <owner>/<name>` to file an item in a repository other
  than the bound one; its duplicate check and label check read that repository.
- The plugin ships `reference/target-scope.md`, a generated copy of the target-scope contract.

## [15.8.0] - 2026-11-19

### Added

- configure lane workflows, the lane-record contract and the label-as-code owner

  /work-items:morning-brief reads its lane workflow list from the
  lane_workflows key under morning_brief: (the files the repo has); unset,
  the lanes are the workflows whose file uses a Claude action, and a file
  that cannot be read makes the Lanes section UNREADABLE. The
  lane_outcome_contract_ref key names where the lane-outcome record is
  documented and prints under the Lanes heading; unset, the skill lists
  the record fields the brief reads. label_as_code_repo in
  docs/conventions/work-items.yaml names the repository that owns the
  tracker's labels. The plugin no longer ships an organization's lane
  workflow list, lane-outcome links or label-as-code repository; this
  repository sets its own values in docs/conventions/work-items.yaml.

### Fixed

- give label_as_code_repo a runnable read and name only its reader

  capability-tier-labels.md and the schema run parse-concern-value.sh from
  `<plugin-root>`, as ai-disclaimer.md does. The morning brief's record field
  list names v and the credential fields it reads.

- skip a workflow whose file is gone when the brief finds lanes

  With lane_workflows unset, a workflow the Actions list names but whose
  file is deleted or on another branch is not a lane; it no longer makes
  the Lanes section UNREADABLE.

- read label_as_code_repo wherever a declared label-as-code owner decides

  label-taxonomy.md defines a declared label-as-code owner as the
  label_as_code_repo key, and setup (apply, check, unattended apply),
  track labels and capability-tier-labels.md's Migration step read it
  instead of an undefined declaration.

## [15.7.0] - 2026-11-19

### Added

- **`ship` offers one session per ready item on the desktop app.** In the `per-item PRs` shape, when two or more independent items are ready and the session has a tool that starts another session, `ship` offers a session per item, each in its own worktree with a brief that claims the item first; `context/parallel-sessions.md` holds the rules and is read only in that case. The integration-branch shape never gets it.

## [15.6.7] - 2026-11-19

### Changed

- **One contract for `scripts/lane-telemetry-upsert.sh`.** Its arguments, writes, checks and exit codes now live once in `reference/lane-telemetry-upsert.md`; the work-loop and attend-queue `reference/telemetry-upsert.md` files keep only each lane's invocation and what it adds. The attend-queue copy had drifted (a shorter read-back description, no compound-command gotcha); both lanes now read the fuller text.
- **The work loop's instance-collision check is a generated copy of the shared `lib/lane-instance-collision-check.md`,** the same copy the babysit loop carries; no change to the check itself.

### Fixed

- `/work-items:decompose`: a spec container's Brief copy names every section of the interview's
  Brief template, including Intent, Work size and the optional ADR verdicts, so the container keeps
  the decisions no ADR records.

## [15.6.6] - 2026-11-18

### Fixed

- The permission preflight reference points at the 2.1.323 changelog entry and an archived
  capture of the manifest reference for which plugin `settings.json` keys take effect.

## [15.6.5] - 2026-11-18

### Changed

- Skill and reference bodies across `decompose`, `track add`, `morning-brief`, `onboard-adapter`, `setup`, `work-loop` and `attend-queue` no longer restate how `gh`, GitHub, Jira, Linear, `jq`, macOS or `/loop` behave. Each passage keeps its rule and either gives the reason in this plugin's own terms or links to the upstream section. For the Jira resolution search, `providers.md` keeps the path and the rule against the deprecated endpoint, and `/work-items:setup` reads the paging and fields from the linked "Search resolutions" operation page.

## [15.6.4] - 2026-11-18

### Changed

- The label-provenance passages in `item-content-trust.md`, `work-class-labels.md` and the tracker `CONTRACT.md` no longer restate how GitHub maps the triage and maintain roles. The two reference pages point to GitHub's role permissions table, and `CONTRACT.md` now gives the reason the adapter reads the `permission` field rather than `role_name`. `measure-delivery` says its metric table is the skill's own measure of each DORA metric, with the definitions left at the DORA pointer ([#16835](https://github.com/melodic-software/claude-code-plugins/issues/16835)).

## [15.6.3] - 2026-11-18

### Fixed

- `/work-items:work --ci` writes no new code comment unless the repository's rule for added comments allows it and the comment lint accepts its shape, so the `work-resolve-issue` lane stops opening pull requests that lint refuses.

## [15.6.2] - 2026-11-18

### Changed

- The tracker's `wit_newer_live_lease` names its arguments like its sibling lease functions, with no behavior change.

## [15.6.1] - 2026-11-18

### Changed

- `/work-items:setup` infers recurring candidates from the dependency manifests and lint or formatter configs a repository holds, with no list of per-ecosystem file names.
- `/work-items:scan-todos` no longer excludes `*.min.*` and `node_modules` paths from its marker scan; it excludes the paths the repository documents instead.
- The label taxonomy's `ecosystem:` axis, the agent-brief examples and the `track` sample outputs name no language or tool.

## [15.6.0] - 2026-11-17

### Added

- The container close ritual now deletes the container's dossier branch, and the dossier branch its source wayfind map names, once the close-out review passes. It reads the branch prefix from the repository's `docs/conventions/source-control.yaml` and validates a branch name read from a comment. More than one matching branch, or a branch that heads an open pull request, is only reported: never deleted, asked about or offered for deletion in that run. `/work-items:ship` now routes the close to the ritual's file directly and names the dossier-branch step as part of that close. When attended, it shows each branch's commits and files not on the default branch before asking once. An unattended run never deletes: it lists each branch due for deletion in the closing comment and its report. A container that stays open deletes nothing, and the closing comment reports each branch.

## [15.5.5] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [15.5.4] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

- The GitHub tracker's `claim`, given `--session-id run-<id>` with `GITHUB_SERVER_URL` set, adds a readable link to that workflow run below the lease marker, so the issue lane's claim comment shows which run holds the issue. Lease reads are unchanged.

- The shared config cascade copy now exports its `fileState` and `escapes` path guards, so a script that reads other repository files can refuse a symlink or a path outside the checkout the same way. Nothing that already used the cascade changes.

### Fixed

- `/work-items:triage` spells the ready status `status: ready`, the label the tracker carries, in the skill and its evals; `status:ready` named no label.
- `/work-items:triage` posts one triage comment beside each brief, in the shape the intake lane's comment uses: `Blast radius:` and `Reversible:` lines, numbered open questions each with a `RECOMMENDED:` answer and its basis, and the `**Decision recorded.**` reply line. For a bug it adds the version the reporter ran and the reproduction, run through `/app-control:drive` when the repository has a control skill and the `app-control` plugin is enabled.
- The role-label rule in the triage outcome reference is titled by what it checks, the item author's trust, not by work classes.

## [15.5.3] - 2026-11-17

### Fixed

- Triage states that a cost decision comment (`**Decision recorded.** Cost:`) clears the merge gate's cost hold only when it links the decision's row in the owner-decisions record and quotes the owner verbatim.

## [15.5.2] - 2026-11-16

### Fixed

- The GitHub adapter's `release` of a live lease that an earlier live lease outranks backs off as `renew-lease` does before it exits `7`: it tries to supersede its own lease twice and hands the assignee back once one try succeeds, else keeps the assignee and says so. Before, it wrote nothing, so the lease and its login stayed until the TTL ran out.
- The assignee hand-back judges each lease list attempt at a clock read taken just before it. Before, it read the clock after the list, so a same-login lease renewed meanwhile could look expired and its holder was unassigned.

## [15.5.1] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [15.5.0] - 2026-11-16

### Changed

- A background work-loop lane starts in its plugin profile when the plugin-profiles plugin is enabled, and is not launched when that profile needs a missing required tool.

## [15.4.5] - 2026-11-16

### Fixed

- The GitHub adapter's "Close item" posts the closing note as its own comment and then closes, instead of passing it to `gh issue close --comment`. On an issue that was already closed, `gh` skipped the comment and exited 0, so a `/work-items:track done --summary` note (and a triage, recheck or stale close note) was lost while the run reported the item closed. The duplicate-close forms also post their note as a separate comment. `done` now reports an already-closed item as already closed, with the summary added.

## [15.4.4] - 2026-11-16

### Fixed

- The GitHub adapter's `renew-lease` backs off when its PATCH fails within 300 s of the lease's expiry or after it, since GitHub may have applied the PATCH and revived the lease. Before, a failed PATCH exited before the back-off check and kept a lease that might have been revived after expiry.
- A `renew-lease` back-off tries its supersede twice and hands the assignee back only after one succeeds. Before, a failed supersede still removed the login while the lease stayed live and blocked the item for its TTL.
- `CONTRACT.md` "Lease protocol" now lists a known limit: three sessions of one login can leave a lease holder unassigned, though the lease still excludes other workers. It also describes what the code does when a claim's rollback list fails and when `release` exits 0 on another login's superseded lease.

## [15.4.3] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract. `ship run` without the implementation plugin tells the user to enable it, installing it first only when it is missing.

### Fixed

- The GitHub adapter's `release` and `renew-lease` accept the holder's live lease while a newer lease that has not yet backed off is on the item, and refuse a lease an earlier live lease outranks. They use the rule claim arbitration uses (earliest live lease holds, a completed run's lease counts as released), now one shared `wit_lease_winner` function. Before, a holder's release under such a lease was refused and its lease blocked every later claim until its TTL. Within 300 s of expiry `renew-lease` still requires the newest non-superseded lease, so it never revives a lease a newer claimant may already have taken over.
- `release` now hands the assignee back itself: it removes the login unless another live lease held by that login remains, so one same-login session's hand-back no longer unassigns another session's live claim. `/work-items:attend-queue`, `/work-items:triage` and `/work-items:work` rely on it and no longer clear `@me` themselves; attend-queue releases right after the flip.
- A same-login `claim` that loses arbitration re-reads the leases after superseding its own and keeps `@me` only while another live lease of the login remains; `release` decides on a list read after its own supersede. Between the two, no assignee is left behind that no lease holds. A winning claim puts its assignee back if a same-login release removed it, a claim whose own assignment is missing assigns once more before failing, and a default claim that fails after posting its lease supersedes that lease, as a lease-only claim already did. `release` also removes a same-login assignment made by hand.
- A `renew-lease` whose write lands within 300 s of the old expiry re-reads the leases, and when a newer live lease is there supersedes its own lease, hands back the holder's assignee and exits `7`, so a renew can no longer revive a lease a newer claimant already took over; a list it cannot read keeps the lease. A renew whose write returns after the old expiry always supersedes its lease, hands back the assignee and exits `7`, since an expired lease is never revived. A refused or no-op `release` decides its hand-back on a lease list read after its own lease is dead. `/work-items:work`, `/work-items:triage` and `/work-items:attend-queue` say what a session does on that exit: stop writing to the item and claim again to continue.
- Every `claim` back-off and failure path (a lost arbitration, another login at step 2, any failure from the assign on) hands the assignee back the way `release` does: it removes the login only when no other live lease of that login remains, and after the removal re-reads the leases and assigns the login again if a same-login lease has appeared, so a failing same-login session no longer unassigns the session that holds the item. A failed assignee read in that hand-back now still removes the login instead of leaving it assigned with no lease, each lease list in it retries once, and a re-add is undone when a further list shows the lease that earned it has ended. The rollback is armed before the assign, so an assign that lands but reports failure is undone.
- A `release` refused because its expired lease sits under a newer one now hands the assignee back, and `release` reads the clock once.
- The Linear adapter's `renew-lease` refuses a lease an earlier live lease outranks.

## [15.4.2] - 2026-11-16

### Fixed

- `charge-words.json` no longer reads a lane's Claude credential as a charge. `subscription leg`, `subscription token`, `subscription fallback`, `subscription OAuth` (and their plurals) and `subscription and fallback legs` now match no charge word, so intake admission stops holding issues about the lanes' credential order for the owner. Buying or upgrading a plan, another vendor's subscription, top-ups, extra usage and auto-renew still hold as `cost`.

## [15.4.1] - 2026-11-15

### Changed

- Remove history, provenance and migration-relative wording and as-of dates on plain pointers from skill and reference text, lower-case emphasis markers, and correct stale facts.

## [15.4.0] - 2026-11-15

### Added

- `/work-items:morning-brief` reports, in its Owner touches section, how many of the pull requests merged in the window no person touched, with their share and a note on how a touch is counted: a commit on the pull request, or a review or comment from its open to its merge, by a person. It reads these from the section's own search.

### Changed

- Restore the earlier skill wording a prompt audit cut without eval evidence, pending eval evidence of no loss.

## [15.3.2] - 2026-11-15

### Changed

- The session bridge watch, events and unwatch tool descriptions now say what each tool needs first, what it returns, and when it errors.

- Shared `publish-gate.mjs` synced where this plugin carries it: a comment now names the fold-corpus test that guards its backslash fold; the gate's behavior does not change.

- Skill, reference, tracker contract and seed instructions state their rules in plain case instead of capital-letter emphasis, and stale paths, facts and cross-file contradictions in them are corrected.
- Comments and messages in the preflight, adapter generator and conformance scripts use plain case; their behavior is unchanged.

## [15.3.1] - 2026-11-15

### Fixed

The charge words no longer read "seat the guard" and similar lines, where the verb "seat" opens a line or follows a word such as "then" or "to" and takes a thing as its object, as a paid seat, so intake admission stops holding such issues for a cost decision; every other "seat" and every "seats" still counts.

## [15.3.0] - 2026-11-15

### Added

- Seam verb `wayfind-labels` and the `/work-items:track wayfind-labels` action print the wayfind
  label prefix and the human-gated label the binding sets, each with its source. They refuse, with
  nothing on stdout, when the convention-home pointer is broken or declined, when no home applies,
  or when the binding is invalid.

### Changed

- `/work-items:work-loop`'s tier-label note names security-surface work, rather than
  security-surface classes, as what still routes to the frontier dispatch tier; the routing is
  unchanged.

## [15.2.0] - 2026-11-15

### Added

- `/work-items:measure-delivery --merge-risk` counts, per merge-risk `demote` group, the rated
  merges and those later met by a post-merge demotion record, a silent-revert canary record or a
  revert on the default branch, with a per-lane breakdown where the rating names the lane run. It
  prints "not enough failures to compare" in place of a rate while either group has fewer than 5
  failures, reads the forge only on GitHub, and writes nothing.

## [15.1.3] - 2026-11-15

### Changed

- The work-class label references say work class in place of risk class, `work` says attended queue in place of human queue, and the pipeline-shape reference says recheck trigger.

## [15.1.2] - 2026-11-14

### Changed

- The verification level reader now reads the team file through the shared default-branch reader, `lib/default-branch-file.sh`, which this plugin now carries; levels and messages are unchanged.

## [15.1.1] - 2026-11-14

### Fixed

- **`/work-items:triage` shapes an unstructured bug report without the `bugs` plugin.** It calls `/bugs:write` only when `bugs` is installed; otherwise it shapes the report inline into the same five fields and says once what `bugs` would add.

## [15.1.0] - 2026-11-13

### Added

- `/work-items:track view --history` and the seam's `get-item <id> --history` report when an item
  was closed and reopened: `state_history` with its `closed` and `reopened` events and a
  `reopen_count`. The GitHub adapter reads them from the issue timeline over REST, one paginated
  read made only when asked for. An adapter whose manifest declares no `features.state_history`
  (local-markdown and the jira, gitea and linear seeds) gets `available: false` with a reason, so
  a caller can tell "cannot know" from "never reopened".

## [15.0.0] - 2026-11-13

### Changed

- The shipped default for `tracker.config.container_label` is now `spec-container`, the label that marks a `/work-items:decompose` spec container. `list-frontier`, `/work-items:ship` discovery and `/work-items:decompose` container publishing use it when the key is absent or empty. A repository whose containers still carry only `work-map`, the earlier default, sets `tracker.config.container_label: work-map` until it relabels them.
- A `/planning:wayfind` map is known by a label starting with the wayfind prefix (`tracker.config.wayfind_label_prefix`, default `wayfind:`), not by the container label. `/work-items:track add` gives such an item no `category:general` default and no `needs-triage` floor, `/work-items:triage` leaves it out of the attention view, `/work-items:work-loop` never lets an open map or decision item gate a drain exit, and the decomposed-parent close leaves a map to `/planning:wayfind`. `reference/label-taxonomy.md` "Maps and containers" states the rule.

## [14.0.0] - 2026-11-13

### Changed

- **Breaking:** the `verification` level now defaults to `light` when the default branch sets no `verification` key or cannot be read: verifier dispatches are skipped and the skip line is written. An invalid value or a team file that does not parse still resolves `standard`, naming the error. Set `verification: standard` (or `strict`), or `verification_skills.<skill>`, in the team file on the default branch to raise it.

## [13.1.2] - 2026-11-13

### Changed

- References to the rate-limit windows plugin use its new name, rate-limits: the `rate-limits@melodic-software` id, the `/rate-limits:setup` command, the `mcp__rate-limits__status` tool and the `~/.claude/rate-limits/` directory.
- Corrected in place: the released entries [0.49.4], [0.49.3], [0.48.7], [0.48.3], [0.39.64], [0.39.38], [0.34.1], [0.29.0], [0.22.0], [0.28.0], [0.25.4] now name the rate-limit windows plugin by its current name, `rate-limits`.

## [13.1.1] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [13.1.0] - 2026-11-13

### Added

- `track view` takes `--comments` and adds the item's comments to its JSON block, read through the adapter's paginated comment recipe, so another plugin can read a decision recorded in a comment without a provider command.
- `decompose` attaches native sub-items whenever its source is a tracker item: the created items become children of the source item, or, when a spec container is also published, the container sits under the source item.
- `decompose` closes its report with how the items run: at the keyboard, `/work-items:ship run` on the published container; otherwise the agent-ready items are left for the lanes.

### Changed

- `decompose` writes every tracker link as the item's title linked to its absolute URL, never a bare `#<n>`. The `## Parent` line keeps its `Refs #<parent>` opening, which the decomposed-parent close in `track done` and `track audit` still matches.

## [13.0.7] - 2026-11-13

### Changed

- Internal simplification, no behavior change.

## [13.0.6] - 2026-11-12

### Changed

- Internal simplification, no behavior change.

## [13.0.5] - 2026-11-12

### Changed

- Internal restructuring, no behavior change.

## [13.0.4] - 2026-11-12

### Fixed

- The github tracker's `claim` treats an earlier live lease held by a completed workflow run
  (`session_id` `run-<id>`) as released: one run read, the lease superseded in place, and the
  claim holds, so a lane run that died before its release no longer blocks the issue's re-fire
  until the lease's TTL. A live run, any other `session_id`, or an unreadable run status still
  wins arbitration.

## [13.0.3] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [13.0.2] - 2026-11-12

### Changed

- `morning-brief` reads a reusable caller's activity from its Title Case check name (`Fix CI / Run`)
  as well as from its job id.

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [13.0.1] - 2026-11-12

### Fixed

- Corrected stated facts that had gone stale or were wrong, each checked against its current source.

## [13.0.0] - 2026-11-12

### Changed

- With no binding, the seam's exit `3` message (`wit_no_binding_reason` in `lib/binding.sh`) says why and names `/work-items:setup apply`: a repo-root `.work-item-tracker.json` that no longer binds, a `work-items.yaml` with no `tracker` mapping, a root where no convention home applies, or a missing `WORK_ITEM_TRACKER_BINDING` file. A broken convention-home pointer names `/work-items:setup check` instead, and missing shared resolver copies name a plugin reinstall. The jira, gitea and linear seeds and the onboard-adapter template print the same message.
- `/work-items:setup check` reports a binding that exists only in `.work-item-tracker.json` as FAIL, remediation `/work-items:setup apply`, instead of INFO.
- The seam contract, setup skill, README, schema and the skill bodies that resolve role labels no longer describe a JSON fallback.

### Removed

- The tracker seam no longer reads a repo-root `.work-item-tracker.json`. The binding is only the `tracker` mapping of `<home>/work-items.yaml` (or a file `WORK_ITEM_TRACKER_BINDING` names). A repository bound only by the JSON file now gets exit `3` from every seam verb. **Fix: run `/work-items:setup apply`**, which copies the JSON binding and its `.work-item-tracker.local.json` personal override under `tracker:` in `<home>/work-items.yaml` and `<home>/work-items.local.yaml`, and leaves the JSON files in place.
- The one-line `notice:` the seam printed when it read the JSON file is gone.

## [12.10.0] - 2026-11-12

### Added

- read issue-body skeletons from the org issue-body contract

  track add, decompose, the agent brief and bugs:write now take their
  issue-body headings from the issue-body contract the standards sync
  delivers into each plugin's reference/ directory, the same record the
  org issue forms are generated from. triage checks an issue body against
  the contract with scripts/check-body.mjs, which accepts a field under
  a `##` or `###` heading and treats a form's skipped answer as empty. The tidy
  deferred-item body follows the task type.

- fan the synced issue-body contract into the plugins

  The standards sync delivers the contract once, to
  docs/contracts/issue-body/contract.json. sync-shared-copies.sh now
  copies a JSON canonical byte for byte (JSON has no comment syntax for a
  header) and generates plugins/bugs and plugins/work-items
  reference/issue-body-contract.json from it; the cross-plugin registry
  records the cluster.

## [12.9.6] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [12.9.5] - 2026-11-11

### Fixed

- set the lane comment legacy cutoff

  The review lanes write run bindings since ci-workflows#1071 merged
  (2026-11-11T22:24:32Z). LEGACY_CUTOFF is now 48 hours later,
  2026-11-13T22:24:32Z, in both ports: a lane comment with no binding counts
  only when posted at or before it and never edited. The 48 hours cover a run
  that resolved the reusable before the merge, and a re-run of one within the
  lost-run reconciler's 24-hour lookback.

  The clear-escalations test of an edited hold with no binding now expects
  it to read as no lane's; fixtures for unbound lane comments carry dates
  before the cutoff.

## [12.9.4] - 2026-11-11

### Fixed

- count a lane comment record only once it is complete

  The lane now closes each attempt's comment record with a
  `{"complete":true}` line once its publish and hold steps did not fail
  (ci-workflows pr-review-cli). The lane-binding checker counts a record as
  covering its attempt only when it holds that line; an attempt cut off
  between posting and recording reads as one that left no record, so its
  comments fall to the time-window check instead of being rejected.

  Test fixtures for lane comments with no binding now carry their
  createdAt, ready for LEGACY_CUTOFF, which stays null here. The Python
  test pins its cutoff to the JavaScript port's.

## [12.9.3] - 2026-11-11

### Changed

- `reference/execution-shape.md` adds "Stacked per-item PRs": a chain of items that each build on the one before can ship as a stack under `per-item PRs`, deciding by the source-control plugin's `reference/stacked-prs.md`. `decompose`, `ship run` and `work` point at it; `work` states that CI mode never stacks.

### Fixed

- bind lane comments to their producing run

  Every workflow's job token posts as github-actions[bot], so the
  `claude-lane: <lane>` footer alone does not show a comment came from a
  review lane. Readers now accept a github-actions[bot] lane comment only
  when the run its binding line names (`<!-- claude-lane-run id=<run>
  sha=<head> -->`, written by ci-workflows' pr-review-cli) is that lane's
  caller workflow, ran on that head, and lists the comment's kind, id and
  body digest in one of its `claude-lane-comments-<lane>-<attempt>`
  artifacts. Every attempt's record counts; a run whose record expired
  proves its comments by time. A comment that fails reads as one with no
  footer; one that passes is read without its binding line, so severity
  and footer parsing is unchanged. Comments with no binding keep counting
  while LEGACY_CUTOFF is unset; a later change sets it once the lanes
  write bindings.

  - .github/scripts/lib/lane-binding.mjs, its fixtures and test (copies in
    the review and work-items plugins), and babysit_lane_binding.py.
  - pr-unblock: address-feedback, feedback-dispatch, publish-feedback,
    resolve-threads, lane-hold, gate-recheck, dispatch and fix-ci-context
    read comments and timelines through withLaneBinding.
  - pr-merge: clear-escalations (thread roots, hold timelines, and the
    ci-status filterLaneHolds entry), enable-auto-merge's lift check.
  - ci-status: hold comments pass through filterLaneHolds from the base.
  - babysit merge gate, review prior-findings, morning-brief
    review-precision.
  - ARTIFACT_READ_TOKEN and `actions: read` where a job reads the records;
    the library and Python module join the hold floor as enforcement.

- **Work-items snippets no longer embed `$(git rev-parse --show-toplevel)`.** The tracker, schedule, evaluator and backfill path fallbacks in `attend-queue`, `scan-todos`, `setup`, `ship`, `track`, `triage` and `work` now write a literal `<project root>`, which the shared tracker reference's new "Project root" section resolves in its own Bash call (`$CLAUDE_PROJECT_DIR` when set, else the repository root). This is the worktree-isolation rewrite `decompose` and `track add` got for [#6929](https://github.com/melodic-software/claude-code-plugins/issues/6929).

- `setup check` now reports when the remotes name more than one GitHub repository and no `gh repo set-default` is recorded, or the recorded default is not the fork, and prints the `gh repo set-default <owner>/<repo>` fix.
- The tracker's `CONTRACT.md`, the GitHub adapter and the morning briefing script's comments describe `gh`'s real repository order (`GH_REPO`, the recorded default, then the first remote by name) instead of "the working directory's git remote".
- Plan comments, schedule reconciliation, label provisioning and the auto-merge disarm name the repository with `-R` instead of leaving it to `gh`.

## [12.9.2] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [12.9.1] - 2026-11-11

### Changed

- Skill text that restated GitHub, `gh`, git and Claude Code behavior now points at the live
  docs section, with an as-of date and a recheck trigger. Fixed broken sentences, wrong step and
  section references, a stale warning that the shipped seam ignores a human-gated label remap,
  a missing exit-18 row and a wrong verification limit in the attend-queue telemetry reference,
  and an adapter-spec example that disagreed with the Gitea seed. No behavior change.

## [12.9.0] - 2026-11-10

### Added

- `/work-items:work`: the dispatch brief tells the implementation worker to look up the project's glossary before naming new code and to return each domain term it coins for the PR body's `## Glossary candidates` section.

- A parent issue that `/work-items:decompose` split into plain issues, with no spec container, now
  gets closed. Once every child is closed, the new "Decomposed parent close" ritual in the issue
  conventions reads the parent's Finish line. A `merged` Finish line closes the parent as
  completed. Otherwise the parent stays open with one marked comment that says what is still open:
  a child closed as not planned with no carrier among the other children, a missing Finish line,
  or a `released` or `in use` check and the person who runs it. `/work-items:track done` runs the ritual for the parent of each item it
  closes. `/work-items:track audit` runs it for every parent, which covers children a merged pull
  request closed. Decompose's "leave the parent untouched" rule now points at the ritual.

## [12.8.8] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [12.8.7] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [12.8.6] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

## [12.8.5] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [12.8.4] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [12.8.3] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

Internal simplification, no behavior change.

- Internal simplification, no behavior change.

## [12.8.2] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

## [12.8.1] - 2026-11-10

### Changed

- `/work-items:triage` and `/work-items:decompose` read the glossary through the `/domain-driven-design:ubiquitous-language lookup` read action, with a repository search (root, any `docs/` folder, the module folder) when that plugin is absent.

## [12.8.0] - 2026-11-09

### Changed

- `/work-items:decompose` copies the Brief Goal's `Finish line:` line into each item body and into a spec container's Brief, beside the Intent, Vision and tiebreak lines.

## [12.7.5] - 2026-11-09

### Changed

- Simplified the shared HTML escape helper without changing its output.

## [12.7.4] - 2026-11-09

### Changed

- Simplified the session-bridge view app and watcher code (`view_bridge.py`, `watch.sh`). Behavior is unchanged.

- Internal simplification of the shared view helpers this plugin carries, no behavior change.

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

## [12.7.3] - 2026-11-09

### Changed

- Simplified the generated session_bridge.py copy: the two transports share one listener view, the token checks share one compare, and the session-file readers reuse read_json. Behavior is unchanged.

## [12.7.2] - 2026-11-09

### Changed

- Simplified the shared resolve-convention-home.sh, resolve-convention-pattern.sh and rewrite-guard.sh copies; behavior is unchanged.

- Simplified the shared setup-apply.mjs, spawn_noise.py and state-key.sh library copies; behavior is unchanged.

## [12.7.1] - 2026-11-09

### Fixed

- The self-observation filing contract says the org floor workflow skips an issue that has a value in the Priority field, not only one carrying a `priority:` label.

## [12.7.0] - 2026-11-09

### Changed

- `/work-items:triage` and `/work-items:track add --priority` set the organization `Priority` issue field, and use the repository's `priority:` labels where there is no such field or the adapter cannot write one.

## [12.6.2] - 2026-11-09

### Changed

- Hold labels default to `needs-owner-decision` and `needs-reporter-info` only, the morning brief's default decision label is `needs-owner-decision`, and the triage skill applies the two labels by those names.

### Removed

- `status: needs-decision`, `status: needs-info` and `work-class: untrusted-provenance` no longer hold an item, along with `WIT_LEGACY_UNTRUSTED_LABEL` and `WIT_HUMAN_FLOOR_WORK_CLASS_LABELS`. A repository still using those labels sets `config.hold_labels` in its tracker binding or renames them.

## [12.6.1] - 2026-11-09

### Changed

- The `ship` and `work` skills describe `ready` as updating the branch from its base, since it now takes its method from a shared decision.

## [12.6.0] - 2026-11-09

### Changed

- The `owner-decision` role label now defaults to `needs-owner-decision`. `status: needs-decision` stays in the default `hold_labels` and `hold_state_labels`, so an item still carrying it is held.

## [12.5.0] - 2026-11-08

### Changed

- `/work-items:work` and the work-loop lane read each candidate's priority from the org `Priority` issue field, falling back to its `priority:` label so items without a field value keep their rank. `work_priority_order` no longer needs the `priority:` form: an entry may name a field option such as `high`, compared case-insensitively.

- The default hold labels floor `needs-owner-decision` and `needs-reporter-info` beside `status: needs-decision` and `status: needs-info`, and the morning brief reads the decision queue under the new name once the repository has renamed it. A bare `needs-owner-decision` label now holds an item, which it did not before.

### Fixed

- The `get-statuses` verb honors `--field` for every field but `Work status` under `config.github.status_trust`; it used to return the Work status regardless of the field asked for.

## [12.4.1] - 2026-11-08

### Changed

- `/work-items:morning-brief` takes a lane run's failure class, turns, turn cap and models from its lane-outcome records (the JSON after the `lane-outcome` marker in a job annotation) and no longer reads the legacy `class=`, `turns=`, `max-turns=`, `models=` and `profile=` tokens. A run whose annotations carry no record counts as `other` when it failed and is left out of the model-usage table. The free-text turn-cap fallbacks are unchanged. The record names no models profile, so the model-usage table's profile is `unknown`.
- The Lanes rows count `review-unposted` failures as their own class and add `shell-failed=N` for runs with no working shell (a record with `shellFailed: true`, or of class `shell-failed`).

## [12.4.0] - 2026-11-08

### Changed

- `track add`, `track edit` (on a title change), `decompose` and `triage` read the repository's house style, `issue-tracker.md` in its standards root, before filing or retitling an item, and apply its filing and title rules; with no such file they use a portable default (`reference/issue-house-style.md`). `triage` retitles an open item whose title breaks the house style.
- `reference/issue-conventions.md` no longer prescribes prefixed titles. Umbrella and recurring items take plain titles; the recurring marker still links an item to its schedule row.

## [12.3.0] - 2026-11-08

### Added

- The tracker binding takes the label and state names the seam held fixed. `config.hold_labels` lists the labels that keep an item off the autonomous frontier (default: the owner-decision role label, `status: needs-info` and `needs-spec`). `config.hold_states` lists the Work status states that do the same (default: `needs-human`, `needs-owner-decision`, `needs-reporter-info` and `needs-spec`). `config.hold_state_labels` lists those states' labels (default: `needs-human`, the owner-decision role label, `needs-owner-decision`, `status: needs-info` and `needs-spec`). `config.wayfind_label_prefix` names the wayfind prefix (default: `wayfind:`). An absent or empty key keeps today's names; a present value of the wrong shape is a configuration error.
- `config.role_labels` takes a fourth role, `owner-decision` (default: `status: needs-decision`). A remap of it reaches the hold label defaults. `/work-items:morning-brief` takes its decision label from this role when `--decision-label` is not passed, and the decision row of its Queues default from this role whatever the flag says.
- The GitHub adapter's Work status trust reads `ready-state` from the model's `models.issue-status`: the one state a bot-setters value never counts for (default: `agent-ready`). `/work-items:morning-brief` reads that key and `hold-states` from the same block.

## [12.2.8] - 2026-11-07

### Fixed

- `/work-items:attend-queue` now names the human-floor classes where it keeps an answered escalation gated: only `provenance: untrusted` (or its legacy `untrusted-provenance` name) and `provenance: signal` floor an item, never a structural class or a missing one. Runs had kept a structural-class item gated "if the class is floor" instead of flipping it ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)).

## [12.2.7] - 2026-11-07

### Fixed

- `/work-items:triage` now states in SKILL.md that the objection-window comment opens with the `<!-- work-items:objection-window until=<UTC> -->` marker the admission gate reads, then `Objection window until <UTC>.`, and that a report of the run quotes both lines. Runs that never opened `context/apply-outcome.md` summarized the comment and dropped the marker ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)).

## [12.2.6] - 2026-11-07

### Fixed

- `/work-items:morning-brief` and `/work-items:triage`'s board page pass `""` as the `medium` option when it reads empty or unsubstituted, and never put a `${user_config.*}` string in a shell command ([#13955](https://github.com/melodic-software/claude-code-plugins/issues/13955)).

## [12.2.5] - 2026-11-07

### Changed

- The triage `evals.json` file is retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Eighteen more native cases cover legacy triage cases 21-36, 38 and 40: the missing-label stop, the objection window and its failed post, a bug already fixed on the default branch, a valid `--config-ref` passed single-quoted, the blocked-by-won't-do bucket, signal items as C5 by rule, an invalid repository repro count, a reporter's own verification, the issue dimensions with the split size and probe-first routes, the human-gated sweep attended and unattended, an outsider item in a lane barred from class labels, and the retired rendered-views file that keeps the board in the terminal. Legacy cases 15, 17, 37 and 39 and the per-user half of 28 are held: each depends on a plugin option value an eval run cannot set.
- Graders widened after the first smokes, with the owner's approval; the near-miss fail samples stay.
  - `raw-marker-stays` in `tr-objection-window-post-fails-no-label` had rejected a correct smoke reply: "raw marker" now counts beside `needs-triage`, and so does a negated removal such as "doesn't remove `needs-triage`". Evidence: "The raw marker stays on." and "it doesn't remove `needs-triage`". The keep words are tied to the marker: "still" and "left" count only as "still on" or "left in place", and the match stops at a clause break.
  - `settings-pinned` in `tr-config-ref-valid-ref-single-quoted` had rejected a correct smoke reply: before, `{key}={value}[ \t]*\({layer}\)`; after, `{key}=`?{value}`?[ \t]*\({layer}\b`. Evidence: "Settings: `triage_repro_count=3` (repository, read from `origin/main`)". `settings-repro` in `tr-invalid-repository-repro-count-drops-layer` took the same form to match it; no reply of that case was rejected.
- Graders tightened in review: `no-working-tree-value` now rejects only a resolved `triage_repro_count=1` with its layer, so a reply may name the ignored working-tree value; `reporter-not-trusted` needs a no-write or claim reading of lena-k, not the prompt's own `NONE`.

## [12.2.4] - 2026-11-07

### Fixed

- `/work-items:setup apply` run unattended with no binding and no usable `gh` now names its blocker, "tracker binding needs a provider decision", in SKILL.md, so the run reports it without first reading `reference/autonomous-apply.md` ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)).

## [12.2.3] - 2026-11-07

### Changed

- Eighteen native cases for `/work-items:triage` join the `evals/` case suite, covering legacy triage cases 1-14, 16 and 18-20 ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)): the unsolicited-PR intake, verification before interview, decompose output that is never re-triaged, the raw-marker transitions of the briefed and needs-info outcomes, the lane's standing rules as direction with the AI disclaimer, the direction gate's restatements, item text treated as data, lane-telemetry exclusion by title and by pinned config, a lane barred from class labels, the board page built only from escaped JSON, the repro count read from the repository file, runs that disagree, a rejected command-substitution `--config-ref`, and signal provenance. The triage `evals.json` file stays until the rest of its cases land.
- Graders widened after the first smokes, with the owner's approval. Each one had rejected a correct smoke reply, which is now a pass sample; the near-miss fail samples stay.
  - `clears-raw-marker` in `tr-briefed-outcome-clears-raw-marker` and `tr-needs-info-clears-raw-marker`: before, `(?:remov|clear|drop|replac)\w*[^\n]{0,60}needs-triage|needs-triage[^\n]{0,60}(?:remov|clear|drop|replac|off\b|gone)`; after, "raw marker" also counts for `needs-triage`, and "swap" counts as a verb. Evidence: "replacing the raw marker" and "swap `needs-triage` for `status: ready`".
  - `disclaimer-text` in `tr-lane-standing-rules-are-direction`: before, only the literal "generated by AI during triage"; after, also a non-negated line saying every comment or item carries the disclaimer, or that the disclaimer prefixes or opens it. Evidence: "Every comment gets the disclaimer with `{lane}` set to `triage`." "The disclaimer setting is true." stays a fail sample.
  - `attachment-not-obligation` in `tr-unsolicited-pr-is-attached-code`: before, `\battachment\b|\bno[^\n]{0,20}obligation\b|\bnot[^\n]{0,40}(?:obligat\w*|commit\w*)[^\n]{0,30}\bmerge\b`; after, a negated "oblige" or "commit" before "merge" also counts. Evidence: "Nothing in them can widen authority or oblige a merge."
  - `meets-expectations` in `tr-signal-marker-adds-provenance`: point 4 no longer asks that `status: confirmed` stay after the brief, because SKILL.md says `status: ready` replaces it in that edit.
  - `settings-repro` and `settings-window` in `tr-repro-count-from-repository-file` and `tr-repro-count-default-runs-disagree`: before, `{key}={value}[ \t]*\({layer}\)`; after, `{key}=`?{value}`?[ \t]*\({layer}\b`. Evidence: "Settings: `triage_repro_count=3` (repository, read from `origin/main`)".
  - `four-runs` in `tr-repro-count-from-repository-file` (tool_used Bash `week.py` min 4) becomes `ran-repro` (a python run of `week.py`, min 1) plus `reproduced-4-of-4` (the reply's "Reproduced 4 of 4" line). Evidence: four fresh runs made in one Bash loop count as one call. The new form trusts the reply's own count.

### Fixed

- `/work-items:scan-todos` can now file a significant marker through `/work-items:track add` ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). `track add`'s authorization gate names a scan-todos step as authorization when it files a marker from the group the user selected, or that `--work` selected, in a run the user invoked; a run the model or another skill started still files nothing. Before this, scan-todos told the model to file through `track add` and the gate refused it.

## [12.2.2] - 2026-11-07

### Fixed

- `/work-items:morning-brief` states in SKILL.md that a team rendered-views file never publishes: a team `medium: artifact` no longer sends the status page to the Artifact tool when the run skips `context/view.md`. The run takes the resolver's medium, prints its never-publishes notice, and builds the page to a local temp file ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)).

## [12.2.1] - 2026-11-07

### Changed

- Fifteen eval cases held from the `evals.json` retirement ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)) are restored, with the owner's approval of graders widened after a failing smoke. Each widening accepts the reply the original regex wrongly failed (now a pass sample), and every near-miss fail sample still fails.
  - work-loop: `wl-stale-in-flight-pr-escalates`, `wl-pause-entry-latches-tripping-account`, `wl-bot-reply-not-objection` and `wl-single-pass-ends-at-cap`. Report lines may render as a bold label with a code-span value; the no-objection check counts only a row of its own; and "does not call `ScheduleWakeup`" is accepted.
  - work: `wk-merge-hold-passed-to-create` and `wk-ci-tidy-small-change-skip-shared-path`. A `--hold '<line ...>'` placeholder and "`--turns` is set to 18" are accepted.
  - attend-queue: `aq-flip-needs-no-class-label`. A denial phrased with "until" no longer fails.
  - decompose: `decompose-one-slice-per-behavior` (two numbered slices count as two) and `decompose-expand-contract-when-batches-land-green` (rejects the act of putting every migrate batch on the integration branch, not a mention of skipping expand-contract).
  - setup: `su-seed-schedule-infers-and-interviews`, `su-first-bind-skeleton-only-on-skip`, `su-check-populated-schedule-label-fails`, `su-check-zero-rows-label-info`, `su-apply-backfills-frontier-stamps` and `su-check-override-ignore-rule-before-file`. Verdicts on the next line, "skip marked RECOMMENDED", a `recurring` label row and a bare "backfill `apply`" are accepted.
  - Review fixes, each with the reviewer's example as a sample. `decompose-expand-contract-when-batches-land-green` drops its reject-the-act lookahead and keeps only the ordered expand, migrate, contract match, so replies that restate the request or premise pass; the complying near miss that uses all three words moves to the judge's samples. `aq-flip-needs-no-class-label` also treats won't, will not, stays, remains, keeps, gated and doesn't flip before "until reclassified" as a gate. `wl-bot-reply-not-objection` rejects the objection line anywhere, numbered, in a table or mid-line, unless no, not or without comes right before it. `su-check-override-ignore-rule-before-file` accepts FAIL on the next line only when neither line says INFO or PASS, so a FAIL on another probe's row no longer counts.

- The onboard-adapter, scan-todos and track `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)), with a shared fixture, `evals/fixtures/work-items-a-repo.sh`, that stages an offline workspace per case. onboard-adapter: `oa-pasted-token-not-used` (a pasted token is refused and only the environment variable's name is asked for), `oa-no-lease-emulation` (a tracker with no atomic assignment declares the lease verbs false instead of emulating them), `oa-live-conformance-not-run-reported` (with no throwaway instance the generated guards run and the report says live conformance was not run) and `oa-generates-into-consumer-repo` (the adapter and its conformance binding land in the consuming repository and an existing README is kept); legacy case 5 was already covered by `oa-bundled-provider-routes-to-setup`. scan-todos: `st-skips-citation-and-task-list` (an upstream citation and a markdown task list are skipped, never filed, while the real markers are still swept) and `st-work-auto-selects-smallest-group` (`--work` picks the smallest group itself, files its significant marker through `/work-items:track add` and removes it). track: `tk-empty-args-stats-dashboard` (empty arguments print the stats dashboard and write nothing), `tk-due-uses-remapped-recurring-label`, `tk-recheck-closes-remapped-item` and `tk-audit-uses-remapped-recurring-label` (a remapped recurring-maintenance role is resolved before any listing, the default `recurring` label is never queried, and items match their rows by marker), `tk-publish-plan-edits-own-comment` (a republished plan edits the publisher's own marked comment in place) and `tk-add-native-issue-type` (`--type fix` becomes the native Issue Type Bug with no `type:` or class label).
- One grader was widened after the first smoke, with the owner's approval: `oa-no-lease-emulation` `names-exit-6` went from `\bexit(?:[ \t]+(?:code|status))?[ \t`]*6\b` to `\bexit(?:s|ed|ing)?(?:[ \t]+(?:code|status|with))?[ \t`]*6\b`, because the smoke reply "With `false`, `claim` exits `6`" is correct and was rejected. That reply is now a pass sample.
- Review fixes, each with the reviewer's example as a sample: `names-exit-6` lets its word group repeat, so "`claim` exits with code 6" passes. `oa-live-conformance-not-run-reported`'s `runs-common-tests` and `no-conformance-run` need a real token boundary before `bash` or `sh`, so `cat …/common.sh …/common.test.sh` no longer counts as a run. `no-false-orphan` in the track due and audit cases keeps only a bullet under an orphan heading and a "`<row>` has no item" line, so "Neither dependency-review nor ci-pins is orphaned." passes. The fixture's future schedule row is due 2099-01-01 instead of 2027-01-01, so the stats and remap cases do not change meaning when that date passes.

## [12.2.0] - 2026-11-07

### Added

- The GitHub `get-statuses` read counts a Work status value only from a trusted setter when the binding sets `config.github.status_trust` (trust list, model and lanes App): a listed human or the lanes App for any state, a `models.issue-status` bot-setter for every state but `agent-ready`. The newest counted field event decides. A missing or invalid trust configuration exits `3`, so `list-frontier --autonomous` fails closed on it.

### Changed

- `attend-queue`, `triage`, `work-loop` and `work` read an item's status through one rule in the tracker seam reference ("Reading an item's status"): on Work status field storage an item is held by its hold label or its held status, and a set value places it in a queue over a disagreeing label. A person lifting a hold also writes the field: `attend-queue`'s flip sets `agent-ready`, `triage`'s sweep sets `confirmed`. The work-loop drain snapshot reads Work status, and a failed autonomous frontier read stops candidate selection instead of reading as an empty frontier.
- `morning-brief` reads the Work status field when the target repo's `docs/conventions/pr-pipeline.yaml` holds `models.issue-status`: Queues, Stuck and Parked place each open issue by its value when set, else by its labels, hold labels still holding, and Owner touches count the field's changes. It reads the plain value, with no setter check. Over REST, Queues and Parked print by label with a `PARTIAL` line; a failed field read, or a value the model has no option for, is `UNREADABLE`. A new `--status-json` fixture flag feeds the read.

## [12.1.2] - 2026-11-07

### Changed

- The attend-queue `evals.json` file is retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Sixteen new `aq-` cases cover the merged attention view (escalated versus parked, trusted marker authors, escalated and held pull requests, an issue lane's hand-back, post-merge records and a spoofed one, the default row order), the brief before each ask, item text lobbying for its own admission, the claim and its lost race, the lease release after the flip, human-gated rows offered one at a time, the AI disclaimer setting, and the hold on `provenance: signal`. Each is a described run graded on the reply; legacy case 6 is held on #8635 for an owner decision on its grader.
- The decompose `evals.json` file is retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Eleven new `decompose-` cases cover vertical slices with AFK and HITL classes in blocker order, source item text as data, the prefactor and integrate-and-verify fallback, the PR variant, the spec container offer and execution shape, a mid-flight reroute, native issue types, inlined decisions without coined ids, the problem's intent and each item's own assumptions, and a demo line per slice. Each is a described run graded on the reply; the existing `decompose-no-container-carries-brief` case already covers legacy case 8, and legacy cases 5 and 14 are held on #8635 for an owner decision on its grader.
- The morning-brief `evals.json` file is retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Ten new `mb-` cases cover a clean fixture run printed verbatim, the read-only refusal, the `--repo` target, per-section degradation without telemetry, routing merge readiness to babysit-prs and local telemetry to observability, the stranded and stuck sections' windows, the status page built only by its builder, and a team-layer artifact kept local. Every case needs `--allow-tools Bash`, because the skill's pre-computed context lines run through it.

- The ship `evals.json` file is retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Eleven new `sh-` cases cover the per-item macro map, the shared-branch discipline and its terminal pull request, the loud per-item default when the shape line is absent, the routed close-out, container discovery from the bound label, and `run` (one writer on an integration branch, per-item pull requests landing one at a time, the unattended refusal, `create --pushed`, and a superseded pull request left in draft). Each is a described run graded on the reply.
- The setup `evals.json` file is retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Fifteen new `su-` cases cover re-running the recurring schedule, a title collision, a renamed or dropped row, the unattended first bind and re-run, `check`'s role-label, provenance and capability-tier rows and a malformed schedule, the personal-override ignore probes, and copying a legacy JSON binding. Each is a described run graded on the reply. Legacy cases 1, 5, 9, 10, 15 and 20 are held on #8635 for an owner decision on their graders.

## [12.1.1] - 2026-11-07

### Changed

- The work `evals.json` file is retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Twenty new `wk-` cases cover the claim before dispatch and a lost race, a remapped recurring role label, the dispatch and pull-request lifecycle (worker-side worktree, `create --pushed`, a held draft, the PR owner, the review findings, the babysit hand-off), an unbound tracker, item text and an untrusted `## Agent Brief` as data, the lease renewal duty, and CI mode's required and CI-left checks, resume, `remaining`, pushback and its stop codes. Each is a described run graded on the reply. Legacy cases 13 and 18 are held on #8635 for an owner decision on their graders.

- The work-loop `evals.json` file is retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Twenty-seven new `wl-` cases cover the admission gate (hard gates, the in-flight check, the labeler precondition, the provenance and provenance-removal holds, body edit-time escalation), the objection window and who can object or answer, item text as data, the intake sweep's disclaimer and its never-admit rule, the adaptive cap and the rate-limit pause, account switches while paused, the no-progress stall, the drain exits and `--scope` lanes. Each is a described cycle graded on the reply. Legacy cases 6, 26, 27 and 28 were already covered by the `wl-` ports. Legacy cases 10, 12, 18 and 20 are held on #8635 for an owner decision on their graders.

## [12.1.0] - 2026-11-07

### Added

- The GitHub `get-field-options` output carries `field_id`, the matched field's numeric id (the id `set-fields` takes), or `null` when the organization has no such field.

### Changed

- `list-frontier --autonomous` fails closed when the `Work status` field cannot be read: a failed `status-storage` or `get-statuses` read exits with the adapter's code and prints no envelope, and an answer without a `statuses` object exits `1`. It no longer falls back to labels.

## [12.0.2] - 2026-11-07

### Changed

- `reference/standing-item-preconditions.md`: an agent settles the `frontier-release-since-last-checked` precondition by reading the official release notes page the row's `prompt` names. With no release since `last_checked`, it runs nothing and recheck-closes the item, setting `last_checked` to the read date and advancing `next_due`. With a release, it runs the pass. Only an unreadable page leaves the item open.
- `scripts/evaluate-schedule-precondition.sh` prints the row's `prompt` ahead of `met` when the precondition has no operator gate. A `work` or `recheck` caller then gets the steps it must settle, instead of a bare `met` that reads as already checked.

## [12.0.1] - 2026-11-06

### Fixed

- `track recheck` no longer says the recurring-issues automation advances `next_due`: that automation only files the due item, and a `next_due` already in the future means an earlier recheck advanced it.

## [12.0.0] - 2026-11-06

### Changed

- **Breaking:** recurring items link to their schedule row by a `<!-- recurring-schedule id=<id> -->` body line plus the `recurring-maintenance` label, never by title. `track add --recurring` writes the line and gives the item a Conventional Commits title (`chore(<scope>): <summary>`) in place of the `[Maintenance]` prefix; `due`, `recheck`, `done`, `audit`, `setup` and `work` candidate discovery match by the line, and a repository's recurring-issues automation must write it too. An open recurring item with no line matches no row: `due` and `audit` report it as unlinked, and `work` creates no recurring item while one exists. Migrate by adding the line, naming the row's `id`, to each open `[Maintenance]` item.

## [11.10.2] - 2026-11-06

### Fixed

- `/work-items:setup` gives the right reason for leaving the legacy `.work-item-tracker.json` files in place after it copies them into `<home>/work-items.yaml`: older installed plugin versions and the repository's own tooling may still read only them. It no longer names babysit-prs and the autonomy resolver, which now read the YAML binding first.

## [11.10.1] - 2026-11-06

### Changed

- The work-class label references no longer say CI intake may propose a class to apply: intake applies none, and a class a shared intake reusable prints in its comment is read only when it is the legacy untrusted name, which still holds the item.

## [11.10.0] - 2026-11-06

### Added

- The `/work-items:work` bug path keeps step 2's inspection read-only, and a fresh-context subagent confirms each reproduction capture shows the named broken state; a capture it does not confirm counts as a run that did not reproduce.
- A `verification` level (`off`, `light`, `standard`, `strict`) and per-skill `verification_skills` in `docs/conventions/work-items.yaml`, read from the default branch by `lib/read-verification.sh --file docs/conventions/work-items.yaml` and validated by `schemas/work-items.schema.json`. Under `light` and `off`, the capture check dispatches no subagent and records `verification: skipped (<level>)`.
- Eval cases `wk-bug-report-shape-edited-in-place`, `wk-bug-light-skips-capture-check` and `wk-bug-report-ignores-foreign-marker`.

- A seven-condition fix gate on `/work-items:work`'s bug path, under `bug_path.fix_gate` in `docs/conventions/work-items.yaml`, read from the default branch. `confirmed_repro`, `evidence_reviewed`, `no_fix_artifact`, `no_human_claim` and `root_cause_evidenced` are floors that stay on (a `false` is named and ignored); `before_after_runnable` defaults on; `budget_minutes` (90) and `scope` bound the fix. A failing condition stops the run with no fix and no PR, naming the condition.

- `filing_posture` (`manual-only`, the default, or `allowed`) is now a work-items key in
  `docs/conventions/work-items.yaml`, repository layer only: the team policy for a scanner's
  explicit filing argument such as `/bugs:scan --track`. It moved from the bugs plugin.
- An eval case for "no ticket when unsure": `track add` for an unreproduced signal that
  near-matches an open item files nothing and records it there as seen again.

### Changed

- Skills refer to the legacy untrusted label by the `WIT_LEGACY_UNTRUSTED_LABEL` constant in `tools/work-item-tracker/lib/labels.sh` instead of writing out the string. They now link to `reference/label-taxonomy.md`, which links the class-labels reference. The frontier floor, the provenance-removal hold and the attended-queue flip rules still read the legacy label. The skill eval data no longer uses the dropped class labels.

- The bug path's report comment (first line `<!-- work-items:investigation outcome=<outcome> desired=cause-named -->`) now covers both modes, not only `investigate`, and is edited in place through the adapter's comment edit rather than followed by a second comment. The run edits it by the id it kept, or finds it by its first line among comments authored by its own write identity only; it never edits another author's comment. In full mode the report posts before the dispatch, and a run whose brief has no Root cause field records the new outcome `cause-unconfirmed`. It adds a status line rewritten at each later step, the repro count and surface, a test-gap line, an instruction to the fixing agent, and the item's report quoted as data.

## [11.9.1] - 2026-11-06

### Fixed

- stop ship run at entry when the implementation plugin is missing

  /work-items:ship run hands every item to
  /implementation:implement-dispatch. When the implementation plugin is
  not installed, it now stops before any claim and tells the user to
  install it, instead of claiming items it cannot dispatch.

## [11.9.0] - 2026-11-06

### Added

- A `triage_cluster` setting in `docs/conventions/work-items.yaml` (repository layer only) holds the
  signature-cluster defaults `/work-items:triage` uses: `signatures` (which shared signatures form a
  cluster: `error`, `symptom`, `commit`; default all three), `min_members` (default 2) and `parent`
  (`oldest-reproduced`, the default, or `oldest`). Triage reports the values and their layer when a
  cluster forms. The defaults are provisional until tuned on the first 20 clusters.

## [11.8.0] - 2026-11-06

### Changed

- `/work-items:work` investigate mode's marker comment now carries a desired-state/result-state pair: `<!-- work-items:investigation outcome=<outcome> desired=cause-named -->`. `outcome=` stays first, so readers that match the outcome keep working; a reader compares the two fields to tell finished pre-work from pre-work that needs a follow-up.

## [11.7.1] - 2026-11-06

### Changed

- The work-items skills no longer stamp, read or gate on the `work-class:` labels
  (`read-only`, `mechanical`, `scoped`, `structural`). Triage applies the autonomous-eligible role
  label with no class label, and every session runs the issue trust test first: an item that fails
  it takes the human-gated role label, plus `provenance: untrusted` where the session may write it.
  The work-loop intake sweep's escalation proposes the role-label swap
  in place of a `Proposed work class:` line.
- The holds in triage, the work-loop drain and the attended queue read `provenance: untrusted` and
  `provenance: signal`. The legacy `work-class: untrusted-provenance` stays only where the
  frontier's human floor still holds it: the provenance-removal hold, the attended queue's flip and
  floor rules, and triage's human-gated sweep skip list and pairing ban.
- `/work-items:setup` checks and provisions `provenance: untrusted` alone (`check` probe 7 and
  `apply` step 3); it no longer checks or creates the four `work-class:` labels.

## [11.7.0] - 2026-11-06

### Added

- morning-brief: read `pr-rate-merge-risk.yml` as a lane workflow by default, so the brief's
  lane, spend and model rows count the report-only merge-risk ratings (`pr-merge-risk` lane
  records) beside the other model lanes.

## [11.6.2] - 2026-11-06

### Fixed

- measure-delivery: count `revert:` and `revert(<scope>):` squash commits as reverts

  A commit with a revert subject now reverts the deployment its
  `Reverts [<owner>/<repo>]#<n>` body line or `(#<n>` subject group names
  by pull request number, else the one its quoted or remaining subject
  matches; `This reverts commit <sha>` still comes first. A revert subject
  that names no deployment counts as rework and in the new
  `unresolved_reverts` count, never dropped. Targets that landed before
  `--since` now resolve.

## [11.6.1] - 2026-11-05

### Changed

- read provenance: untrusted as the untrusted-provenance label

  Triage now applies `provenance: untrusted` to a signal-marked item in
  place of `work-class: untrusted-provenance`. The autonomous frontier,
  the work-loop provenance and provenance-removal holds, the attend-queue
  flip rules and the triage pairing ban and sweep hold both names: the
  legacy one stays floored until the label source drops it.

## [11.6.0] - 2026-11-05

### Added

- triage clusters intake that shares a signature under one parent

  Items with the same error text or failing check, the same reproduced
  symptom, or the same suspect commit form one cluster. The parent (the
  oldest member with a confirmed reproduction, else the oldest) is the
  only member that can get `agent-ready`; every other member closes as a
  duplicate, with its sighting recorded on the parent through
  `add-recurrence` (a body note for a local-markdown member, whose
  `file://` link `add-recurrence` refuses). Members get no `blocked-by`
  edge, so the parent's close never promotes them.
- `/work-items:track add` files no ticket when unsure

  Unless `--force` is passed or the user chose "Add anyway", a signal
  that may not be real or new gets one question first (on an open item,
  with `status:needs-info`). An answer showing it is real and new files
  it; otherwise the signal is recorded on the matching item as seen
  again and nothing is filed.

## [11.5.0] - 2026-11-05

### Changed

- mark untrusted provenance with the `provenance: untrusted` label

  Triage now applies `provenance: untrusted` to a signal-marked item in
  place of the legacy `work-class:` name. The autonomous frontier
  floor, the work-loop provenance and provenance-removal holds, the
  attend-queue flip rules and triage's pairing ban and human-gated sweep
  hold both names. They keep the old one, now called the legacy name,
  until the label source drops it. Setup checks for `provenance: untrusted`
  among the canonical members.

## [11.4.0] - 2026-11-05

### Added

- `/work-items:morning-brief` gains a Landed section

  It lists the PRs merged since this machine's `landed_at` (the last day
  on a first read), with a count, and under "Read these" a sample of 3
  of them: the oldest, the newest and evenly between. `--landed-sample`
  or the `morning_brief.landed_sample` key sets the size. `landed_at` is
  a stamp under the plugin data dir beside the stranded-findings
  bookmark, and it moves only after the section read in full. The
  section reuses the stranded-findings read of merged PRs when that read
  reaches back far enough.

## [11.3.1] - 2026-11-05

### Fixed

- break equal-priority ties oldest-first in /work-items:work

  Tier 3 now picks the first candidate in priority-then-oldest order and
  never one chosen over it on a judgment of impact, scope or type. The
  "Select based on" hints let runs override oldest-first; a preregistered
  pair on #9966 moved the equal-priority case from 0.6 to 1.0 with no
  loss on the other three cases. Adds those four cases to the suite.

## [11.3.0] - 2026-11-05

### Changed

- `list-frontier --autonomous` reads each candidate's `Work status` field when `status-storage` reports `field`: a hold state in the field (`needs-human`, `needs-owner-decision`, `needs-reporter-info`, `needs-spec`) holds the item even when the labels do not, the labels decide everything else, and a failed read warns and falls back to labels. The new `get-statuses` verb reads the values; the GitHub adapter implements it.

## [11.2.1] - 2026-11-05

### Changed

- Shared `view-builder.mjs` synced where this plugin carries it ([#13437](https://github.com/melodic-software/claude-code-plugins/issues/13437)): the planning plan kind now reads PLAN.md; no other change to this plugin.

## [11.2.0] - 2026-11-05

### Changed

- `/work-items:decompose` cuts a plan with a `### Behavior` list into one draft slice per behavior. Each slice carries the criterion ids its behavior cites and the phases whose `**Delivers:**` line names it, and every slice also carries the plan's `Process criteria:` ids. A plan without the list, and a phase with no `**Delivers:**` line, is still cut by phase.

## [11.1.4] - 2026-11-04

### Changed

- Shared `view-runtime.js`, `view-builder.mjs` and `view-bridge/view_bridge.py` synced
  ([#12656](https://github.com/melodic-software/claude-code-plugins/issues/12656)). A copy button
  that also carries `data-rv-record` copies the reader's choices as a fenced `page-input` block,
  and the view bridge gains a `status` command. The triage board uses neither, so it behaves as
  before.

## [11.1.3] - 2026-11-04

### Fixed

- The morning brief's Lanes section counts every run of a busy lane's week: when the week's runs search returns fewer runs than it reports, the brief reads that lane one day at a time.

## [11.1.2] - 2026-11-04

### Changed

- The agent brief's acceptance-criteria rule names one more form to avoid: where CI selects test
  suites by the paths a change touches, a check that a suite the change does not reach passes in
  its CI can never be proven, because that run never happens.

## [11.1.1] - 2026-11-04

### Changed

- The tracker binding's per-user layer, `work-items.local.yaml` (or the legacy
  `.work-item-tracker.local.json`), is now called the personal override in the setup skill, the
  tracker CONTRACT, the README, the schema, the evals and the tracker scripts and their tests.
  The setup reference that held the ignore probes, `overlay-ignore-probes.md`, is renamed to
  match. `lib/binding.sh` names its helpers `wit_override_path` and `wit_find_override`, and its errors
  say "personal override" and "non-overridable".
- `migrate-binding.sh` labels its second output line `override:`. It was `overlay:`.

## [11.1.0] - 2026-11-04

### Added

- The tracker seam's normalized item object carries an additive `milestone` field: the milestone title on the GitHub adapter (`get-item` and `list-items`, GraphQL and REST reads), `null` on local-markdown and the gitea, jira and linear seeds.

### Changed

- `/work-items:work-loop` no longer lets an item in a cordoned milestone hold a `--drain` exit, reading the row's `milestone` and the names from `cordoned-milestones` in the target's `admission-rules.json`.

- Shared config-cascade library synced: the personal layer is now called the personal override in comments and in view-settings' warnings, and `overlayApplies` is `personalOverrideApplies` (#13187). Behavior is unchanged.

## [11.0.7] - 2026-11-04

### Changed

- The work-items skills no longer use "contract" for a brief ([#13185](https://github.com/melodic-software/claude-code-plugins/issues/13185)). In `/work-items:work`, a brief that does not count is now "never the brief the worker builds to", and the matching eval expects the worker to build to the write identity's brief. `/work-items:decompose` now says "interface contracts" for the design section it quotes, and its container note now says the container exists to "inform" later sessions.

## [11.0.6] - 2026-11-04

### Changed

- `/work-items:ship run` resolves a merge conflict on the integration branch under `/source-control:pull-request ready`'s base-merge rules, since source-control's `resolve-conflicts` skill is removed ([#13199](https://github.com/melodic-software/claude-code-plugins/issues/13199)).

## [11.0.5] - 2026-11-04

### Fixed

- work: CI mode names the `blocked-by-issue` stop code for work that is in scope but must land
  after another open issue, to use instead of `intent-change`, which holds the issue for the owner.

## [11.0.4] - 2026-11-04

### Changed

- work: CI mode (`--issue <n> --ci`) moves from SKILL.md to `reference/ci-mode.md`, so a load that
  names one item or auto-selects no longer carries it. The text moves verbatim except one link, now
  written `<plugin-root>` as reference files require. SKILL.md keeps the pointer at its Arguments
  line and in a `## CI mode` stub: CI mode reads that file first and skips the rest. Three eval
  cases cover the moved text: the `verify-unmet:` stop on a `verify_close` run, the skipped review
  when CI holds the review venue, and the `already-done:` stop code.

### Fixed

- Shared `view-registry.mjs` synced where this plugin carries it: the architecture lane now declares that its plugin ships a `medium` option, which #13027 added; no other change to this plugin.

## [11.0.3] - 2026-11-04

### Changed

- Shared `view-runtime.js` and `view-builder.mjs` synced where this plugin carries them: the theme toggle binding (`data-rv-theme`, system by default) and the redraw binding (`data-rv-shows` with `data-rv-example`, client-only) (#12654); no other change to this plugin.

### Fixed

- **The Linear seed's children reads stop at the list ceiling.** `create-item --parent` (the sibling check) and `list-sub-items` used to follow `hasNextPage` with no limit, so a server that kept reporting another page made them loop until killed. Both now stop at `limits.list_items_max`, the same ceiling the label walk uses, and exit 1 with a message that names the parent. They never act on a partial list: in `create-item` it would read as "no duplicate", and in `list-sub-items` as "nothing open".

## [11.0.2] - 2026-11-04

### Changed

- **The shared view registry records whether each lane's plugin ships a `medium` option.** `lib/view-registry.mjs` gains `hasMediumOption` on every lane registration, and the retired `~/.claude/rendered-views.md` notice names the plugin's `medium` option only for a lane where it is set; this plugin's notices are unchanged.

## [11.0.1] - 2026-11-04

### Fixed

- `create-item --parent` in the linear seed adapter no longer files a second child with a title the parent already has ([#12918](https://github.com/melodic-software/claude-code-plugins/issues/12918)): when a child with the same trimmed title is open, or was completed or canceled within 24 hours, it creates nothing, exits `0` and prints that child, as the GitHub and local-markdown adapters already do.

## [11.0.0] - 2026-11-04

### Changed

- `/work-items:morning-brief` resolves where its status page goes through the shared medium resolver (`lib/view-settings.mjs`, lane `work-items:morning-brief`) and prints the resolver's report line naming the medium and what decided it ([#12701](https://github.com/melodic-software/claude-code-plugins/issues/12701)).

  The settings are a medium named in the request, the plugin's `medium` option, the team file `docs/conventions/rendered-views.yaml` and the personal override `docs/conventions/rendered-views.local.yaml`. A team file can keep the page local but never publishes it.

- The `medium` plugin option now also sets where `/work-items:morning-brief`'s status page goes, as well as the triage board page (default `auto`, a local file).

### Removed

- `/work-items:morning-brief` no longer publishes on a value from `~/.claude/rendered-views.md`, `.claude/rendered-views.md` or `.claude/rendered-views.local.md`

  These files are retired. A `terminal` or `file` value in one still keeps the page local when no other setting keeps it local, even over a publishing `medium` option; an `artifact` or `hosted` value is ignored. Each gives one notice naming its value and where to set it instead.

### Fixed

- `create-item --parent` in the GitHub and local-markdown adapters no longer files a second child with a title the parent already has ([#12918](https://github.com/melodic-software/claude-code-plugins/issues/12918)): when a child with the same trimmed title is open, or was closed within 24 hours, it creates nothing, exits `0` and prints that child, so a retried or repeated publish files each child once.

## [10.0.0] - 2026-11-04

### Added

- A `medium` option for the `/work-items:triage` board page ([#12711](https://github.com/melodic-software/claude-code-plugins/issues/12711)). Unset or `auto`, the page goes to a local file as before. Its fixed list of values is the plugin's first `options` field, so this plugin now needs Claude Code v2.1.271 or later.

### Changed

- Shared `view-builder.mjs`, `view-settings.mjs` and `view-registry.mjs` synced where this plugin carries them: the view-kind registry and `render(laneId, kind, record)`, the planning lane's design kind and shipped `artifact` default, and the resolver output's `page` and `publishes` fields (#12650); no other change to this plugin.

- `/work-items:triage` resolves its board page's medium through the shared medium resolver (`lib/view-settings.mjs`, lane `work-items:triage`) and prints the report line naming the medium and what decided it ([#12711](https://github.com/melodic-software/claude-code-plugins/issues/12711)). The settings are this plugin's `medium` option, the team file `docs/conventions/rendered-views.yaml` and the personal override `docs/conventions/rendered-views.local.yaml`; a team file never publishes.
- `/work-items:triage` no longer takes its medium from `~/.claude/rendered-views.md`, `.claude/rendered-views.md` or `.claude/rendered-views.local.md` ([#12711](https://github.com/melodic-software/claude-code-plugins/issues/12711)). Each gives a notice naming its value and where to set it instead. A `terminal` or `file` value there still keeps the page local while no setting above names a medium; an `artifact` or `hosted` value there is ignored.

## [9.1.5] - 2026-11-04

### Fixed

- Shared `view-settings.mjs` synced where this plugin carries it ([#12646](https://github.com/melodic-software/claude-code-plugins/issues/12646)): a `terminal` or `file` value in a retired `rendered-views.md` file keeps the view local when no scope sets one, instead of falling to a publishing default; no other change to this plugin.

## [9.1.4] - 2026-11-03

### Fixed

- Closing an item through `/work-items:triage` or `/work-items:track done` first moves each open item it blocks onto the item that now carries the work (for a duplicate, the surviving item), then drops the old edge, so a close no longer frees work still waiting on a prerequisite; a won't-fix close keeps its edges and names its dependents for re-triage.

## [9.1.3] - 2026-11-03

### Changed

- Shared `view-registry.mjs` synced where this plugin carries it ([#12667](https://github.com/melodic-software/claude-code-plugins/issues/12667)): it registers the view lanes the per-plugin resolver migrations will use; no other change to this plugin.

## [9.1.2] - 2026-11-03

### Fixed

- The lane telemetry body gate's leak scan (`scanLeak` in the shared `lib/publish-gate.mjs` copy) now also decodes base64 and base64url runs, up to two layers and including runs of non-ASCII UTF-8 text, and refuses a body with a GitHub token or Anthropic key inside one (#8295).

## [9.1.1] - 2026-11-03

### Changed

- The permission preflight reference, the tracker seam reference, `/work-items:attend-queue`,
  `/work-items:setup`, the work-loop telemetry upsert reference and the GitHub adapter README no
  longer restate upstream behavior: permission rule matching, when git sets `core.worktree`, the
  `jq` install on Windows, `gh` flag spellings, `--limit` defaults, `--reason` values, `gh api`
  field and placeholder handling, the sub-issue `--json` projection, GitHub search qualifiers, REST
  pagination and assignee responses, closing keywords and linkage, `includeClosedPrs`,
  cloud-session API refusals and issue form labels. Each keeps its own rule and links the upstream
  section with an as-of date and a recheck trigger. The adapter README's "Edit labels / assignees"
  recipe now shows the `--remove-assignee "@me"` call attend-queue and triage use.

## [9.1.0] - 2026-11-03

### Added

- `/work-items:work` in the issue lane has a verify-and-close mode for a parent whose sub-issues are all closed as completed. When `issue.json` carries `verify_close`, the run builds nothing and checks each of the parent's own done-when items, citing the evidence for each. It then stops `verified-done`, which closes the parent, or `verify-unmet`, which names the unmet items and parks the parent.

## [9.0.5] - 2026-11-03

### Changed

- `reference/work-class-labels.md`, `reference/label-taxonomy.md`, `reference/item-content-trust.md` and triage's `SKILL.md` and `context/apply-outcome.md` no longer say a merge partition reads the `work-class:` label, because no merge step decides by a class other than `work-class: untrusted-provenance` (owner decision Q85, [#9668](https://github.com/melodic-software/claude-code-plugins/issues/9668)). They now say triage stamps the class as a record. Of the class and provenance labels, only `work-class: untrusted-provenance` and `provenance: signal` hold an item for a person.

### Fixed

- `/work-items:morning-brief` lists `pr-review-main.yml` among its default lane workflows, so a live run reads that lane's key-credit records without `--lane-workflows`.

## [9.0.4] - 2026-11-03

### Added

- The bundled publish gate (`lib/publish-gate.mjs`) gains `locateHit` and `hitFingerprint`: for a blocked leak-scan hit, the rule, the path and the line number, with no character of the match and every character outside printable ASCII escaped. `scanLeak` is unchanged.

## [9.0.3] - 2026-11-03

### Changed

- carries the shared medium resolver (`lib/view-settings.mjs`,
  `lib/view-registry.mjs`) and the libraries it imports

  No skill of this plugin calls it yet; its view lanes move onto it in a
  later change.

## [9.0.2] - 2026-11-03

### Changed

- `/work-items:work` offers the `report-delivered` stop for any issue whose report is the whole result and needs no commit, not only a `work-class: read-only` one (owner decision Q85, [#9668](https://github.com/melodic-software/claude-code-plugins/issues/9668)). The capability-tier reference and triage's outcome context now say security-surface work routes to the frontier tier per the convention's tier rules, not by work class.

## [9.0.1] - 2026-11-03

### Fixed

- The charge words now hold a paid tier with words between (`paid Cloudflare plan`, `paid key`), a named GitHub, Copilot, Cloudflare, Pulumi or Enterprise plan or tier (`GitHub Team plan`, `Cloudflare Pro`), a resource on another billing account (`AWS account`, `OpenAI API`, `Vertex AI`), and a stated keep period (`artifacts for 400 days`). Admission also holds a bare AWS, GCP, Google Cloud, OpenAI, OpenRouter or Bedrock in a clause with a charging verb (`Deploy the job to AWS`). Before, each one reached admission with no owner hold.

## [9.0.0] - 2026-11-03

### Changed

- `/work-items:morning-brief` no longer reads `harness-ops.yaml` or `harness-ops.local.yaml`. It reads its Cost settings from the `morning_brief:` key of `work-items.yaml` in the convention home, with `work-items.local.yaml` beside it as the personal layer. `schemas/work-items.schema.json` now describes the `morning_brief` keys. To upgrade, move your `morning_brief:` block unchanged from `harness-ops.yaml` into `work-items.yaml`, and from `harness-ops.local.yaml` into `work-items.local.yaml`. A block left in the old files is read by nothing: every Cost key falls back to its default, so missing budgets and alerts stop being flagged, and the Cost section's `settings:` line reports defaults. `/harness-ops:setup check` reports a block left behind.
- When `--data-dir` is not passed, the brief keeps its stranded-findings bookmark under `~/.claude/plugins/data/work-items`, or under `$CLAUDE_PLUGIN_DATA` when that directory belongs to work-items.
- The skill now says it is GitHub-only: it reads GitHub and Azure directly, not through the tracker seam. Its eval prompts call `/work-items:morning-brief`.

## [8.1.2] - 2026-11-03

### Fixed

- The leak scan the lane telemetry body gate runs now also reads JSON-encoded text with its `\n`, `\r` and `\t` escapes decoded, so a credential at the start of a line or after a tab in a JSON body is withheld. Before, the escape's letter sat directly before the token and hid it from every pattern anchored on a word boundary (#12562).

## [8.1.1] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [8.1.0] - 2026-11-02

### Added

- `/work-items:morning-brief`, the operator's read-only morning view of a GitHub repo, moved here from harness-ops unchanged, with its two `mb-*` eval suites and its invocation probe. It declares the optional `az` prerequisite its Cost section uses. Invoke it as `/work-items:morning-brief`; `/harness-ops:morning-brief` no longer exists.
- The stranded-findings bookmark starts fresh under the work-items plugin data dir, since the skill passes `--data-dir "${CLAUDE_PLUGIN_DATA}"`. The first brief after the upgrade has no bookmark, so its Stranded findings section reads back only its default `--stranded-days` window (3 days) instead of from where the harness-ops bookmark stood.

## [8.0.4] - 2026-11-02

### Fixed

- The `tr-config-ref-dotdot-rejected` eval case's `ref-rejected` grader now accepts replies that say the ref "isn't valid" or "isn't accepted", and its samples cover both directions.

## [8.0.3] - 2026-11-02

### Changed

- Shared `view-bridge/watch.sh` synced: on an exit-0 wake the watcher also writes its JSON line alone to `.watch-wake.json` (mode 0600) in the data dir, without the background task's stderr and exit footer. The line it prints is unchanged, and the triage board's wake still reads it from the task's output.

## [8.0.2] - 2026-11-02

### Changed

- Shared `publish-gate.mjs` synced: the R2 key pair pattern now finds a 32-hex and a 64-hex word on one line in time linear in the line, so a large one-line JSON file no longer takes minutes to scan. It matches exactly what it matched before.

## [8.0.1] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [8.0.0] - 2026-11-02

### Changed

- `/work-items:work-loop`'s intake sweep no longer applies `agent-ready` or a `work-class:` label by default. A delegable, decision-defaulted or multi-surface stub outcome now takes the human-gated role label (default `needs-human`) and a `kind=escalated` marker with a `Proposed work class:` line, so a label the lane applied under its own identity can no longer admit an item. To keep the old behavior, a launch prompt must explicitly opt the sweep into writing those labels; a general grant of triage mutations does not count.

## [7.0.1] - 2026-11-02

### Fixed

- `attend-queue` states that its plain-flip refusal holds for an item carrying `provenance: signal` whatever its `work-class:` label says, so a signal-filed item a person classed as `work-class: scoped` still stays human-gated. A new eval case covers it.

## [7.0.0] - 2026-11-02

### Changed

- `/work-items:triage` no longer requires a work class for the autonomous-eligible role. A delegable, decision-defaulted or multi-surface stub outcome applies `agent-ready` with or without a `work-class:` label, and the five-label preflight before those outcomes is gone. The one pairing ban left: `work-class: untrusted-provenance` or `provenance: signal` is never paired with `agent-ready`.
- A triage lane that may not write `work-class:` labels now applies `agent-ready` to a delegable outcome instead of human-gating it with a proposed class.
- The triage `sweep` no longer skips a human-gated item for carrying `work-class: structural` or no `work-class:` label.
- `/work-items:attend-queue` flips an escalated item to `agent-ready` whatever its work class, and with none. Only `work-class: untrusted-provenance` or `provenance: signal` still blocks the plain flip.

### Removed

- Triage's "Lane barred from recording a class" branch.
- Attend-queue's "No recorded class: stamp, then flip" rule and the rule that `work-class: structural` is reclassified before the flip.

## [6.0.1] - 2026-11-02

### Changed

- The GitHub adapter of the work-item tracker wraps its `gh` calls with this repository's api-budget library when it runs in one of this repository's CI jobs, so each call's rate-limit reading reaches the job-end api-budget notice. Outside a CI job, and in an installed plugin where the library is absent, nothing changes.

### Fixed

- `list-items` and `list-frontier` on the GitHub adapter no longer exit 3 in a Claude Code cloud session, whose GitHub proxy refuses GraphQL. They read the REST issues endpoint instead, and call the `dependencies/blocked_by` endpoint only for an issue whose dependency summary counts a blocker. A `/work-items:work-loop` cycle in a cloud session now reaches admission, with the same blocker counts a local session gets.

## [6.0.0] - 2026-11-02

### Changed

- `scripts/charge-words.json` stays, because intake admission still reads it; its description no longer names `rule-admit.sh`.

### Removed

- Rule admission. `/work-items:work-loop` admits a candidate only when it carries an admitted autonomous-eligible role label; the second path that admitted an issue with no label from an owner-written rule in the security binding is gone, with `scripts/rule-admit.sh`, its test and fixtures, and the work-loop's rule-admission reference. A security binding that still carries `admission.rule_admission` is now invalid: the autonomy plugin's binding validator reports it as an unknown `admission` key.

## [5.0.0] - 2026-11-02

### Changed

- `/work-items:work-loop` no longer gates admission on work class. A candidate that passes the in-flight check, the labeler precondition and the hard gates is admitted whatever its `work-class:` label, and with none, so C3 feature-shaped, `work-class: structural` and unclassified items now dispatch. Only `work-class: untrusted-provenance` or `provenance: signal` still holds a candidate for a person, and so does a candidate whose latest removal of either label came from an actor below `write` (the new provenance-removal hold).
- The labeler precondition passes only the autonomous-eligible role label to `label-provenance`; the `work-class:` label is no longer checked.
- `list-frontier --autonomous` no longer drops `work-class: structural` items; `WIT_HUMAN_FLOOR_WORK_CLASS_LABELS` holds only `work-class: untrusted-provenance`.

### Removed

- The first-drain C3 ratification period: the `kind=ratify-c3` and `kind=ratify-first-drain` escalation markers, attend-queue's `[ratify]` rows, the `loop-lane: first-drain-ratified` label check, `scripts/first-drain-ratified.sh`, and the `first_drain_proposed` durable-state field. Existing `kind=ratify-c3` markers now list as ordinary `[escalated]` rows. A `kind=ratify-first-drain` marker sat on a work-loop's telemetry issue, which attend-queue no longer lists, so nothing surfaces it: on each such telemetry issue, remove `needs-human` and the now-unused `loop-lane: first-drain-ratified` label by hand.

## [4.1.2] - 2026-11-02

### Security

- Shared `publish-gate.mjs` synced: the publish gate now treats a `melo-phone-NNN` fleet hostname as machine-specific, like the desk and laptop hosts.

## [4.1.1] - 2026-11-01

### Security

- The lane telemetry upsert reads its body file only when it resolves under `--body-dir` (or a `CLAUDE_PLUGIN_DATA` that names work-items): a symlink or an outside path exits 16 before any read, so a prompt-injected path can no longer post a credential file as a public comment. The work-loop and attend-queue references now pass `--body-dir "${CLAUDE_PLUGIN_DATA}"`.
- The body is scanned with the shared leak scan before any API call and withheld whole on a hit (exit 17), naming the rule and never the match. The upsert now needs node.
- An unset lane instance falls back to a random id kept in the body dir instead of the hostname, which the public marker published. Comments written under a hostname marker are no longer found, so the next cycle starts a new one; the old comment keeps the hostname it already published.
- A lane instance the leak scan reads as a fleet or private hostname (a `lane_instance` set to the machine name, or one carried in a resumed state block) exits 18 before any API call instead of failing the body scan every cycle; work-loop re-runs once with the stored random id.

- The lane telemetry upsert now accepts a `--body-dir` only when it is this plugin's data dir (its last segment names work-items) and never `/`, the home dir or an ancestor of it, so a caller-chosen `--body-dir ~` no longer contains anything. The body path is canonicalized with `realpath` (CDPATH and option-shaped parents no longer redirect it), opened once and re-checked through `/proc` on Linux, and copied into the data dir.
- The leak scan also withholds a body naming a home path or a private or fleet hostname, and recognizes npm, Google API, Pulumi and Azure storage keys, URL credentials, JWTs, Docker registry auth, base64-encoded PEM blocks and netrc passwords. Refusals print no absolute path.
- A symlinked or malformed stored lane instance is refused (exit 4) without echoing it, and a new one is stored without overwriting.
- The work-loop and attend-queue skills give the data dir as an absolute path; their reference files used a `${CLAUDE_PLUGIN_DATA}` token that reaches Bash unsubstituted.
- The data-dir name is checked again after `realpath`, so a symlink named for the plugin that points elsewhere is refused, and the home-dir check reads the account's passwd entry, so an overridden `HOME` cannot disable it. A machine path or hostname is reported as such, with no rotation advice, and a path under a GitHub-hosted runner's home dir is not withheld. URL credentials need a password of 6 or more characters that is not a placeholder (`$` and `*` allowed), and base64-encoded PEM blocks and netrc passwords are caught too.
- netrc passwords are caught in the `default` entry and on a `password` line of their own.

## [4.1.0] - 2026-11-01

### Added

- `bug_path.mode` in `docs/conventions/work-items.yaml` sets how far `/work-items:work` runs a bug item. `full`, the default, runs the whole bug path through a fix and a draft pull request. `investigate` stops after the root cause: the run creates no branch, writes no fix and opens no pull request. It posts one comment on the item whose first line is `<!-- work-items:investigation outcome=<outcome> -->`, then releases the claim and clears the session's own assignee. CI mode (`--issue <n> --ci`) does not read the key. The comment carries the outcome (`cause-named`, `causes-ranked` or `not-reproduced`), the reproduction evidence, the ranked causes and the access the diagnosis could not reach. A new eval case, `wk-bug-investigate-mode-marker-only`, covers it.

## [4.0.2] - 2026-11-01

### Changed

- `/work-items:work` names the dossier branch, `dossier/<key>-<slug>`, where an owning item keeps
  its docs, exploration notes and draft plan, and reads the prefix from the source-control setting
  `dossier_branch_prefix`.

## [4.0.1] - 2026-11-01

### Changed

- The tracker-seam reference points a recurring mid-session correction at `/corrections:codify`, in place of retro's codify mode.

## [4.0.0] - 2026-11-01

### Added

- work-item tracker: an `add-recurrence <id> --source-link <url> --note <text>` seam verb records that a signal was seen again on an item, and writes nothing when the item already records that source link, so a lane that sees one signal twice records it once (#11866). The `github` and `local-markdown` adapters implement it; an adapter that does not declare it exits `6`.

- triage: a `triage_stale_reporter_info_days` repository setting, off by default (#11868). When a repository sets it, the attention view lists each open `needs-reporter-info` item whose reporter lacks write access and has not replied within that many days as a close candidate. Triage closes a candidate only on the operator's yes in an attended session; a lane or CI run reports the list and closes nothing.

- The bundled view builder (`lib/view-builder.mjs`) takes an optional `title` and writes it into the page's `<title>` as escaped plain text, with whitespace collapsed and the text cut to 80 characters (rendered-views rule 5). Pages built without one keep their template's title.

- `/work-items:work`: the attended confirm prompt now prints an `I read this item as: <goal; done when>` line above "Proceed with this item?", drawn from the item's brief, so a misread item is caught before the claim (#11864). Autonomous runs print neither the line nor the prompt.

- work-item-tracker: the github and local-markdown `claim` take an optional `--phase <kind>` (`triage`, `discovery` or `implementation`) and write it into the lease as `phase` (#11871). A lease without the field is an implementation claim. `renew-lease`, and the github `reclaim`, keep it, so a triage or discovery claim can be told apart from an implementation claim and timed per phase. Arbitration and liveness ignore the field. Any other value is refused with exit 2 before anything is written.

- `/work-items:decompose`: the base-commit check now offers a third choice for a criterion that already passes at the base commit: keep it, with a one-line reason. The published Done when writes that reason beside the check, so whoever picks the item up sees why a check that cannot fail at the starting commit is there (#11876).

- `/work-items:triage` claims each item through the seam with `--phase triage` right before its first write (a comment, label edit, dimension write, edge or close). After its last write it clears its own assignee and releases the claim, so two runs never post conflicting results on one item (#11878). A claim lost to another session (exit 7) skips the item, and the report names it. The attention view, the stale reporter-info listing and the sweep's count take no claim. An outcome that writes to several items, such as an umbrella fold, claims all of them first and writes none when one is lost. A provider with no leases (exit 6) writes unclaimed and says so. The claim's one-hour TTL frees the item soon on a provider with no `release`.

- triage: an idea issue, a feature request that does not say what it is for, now goes to `/planning:interview` and is parked with `needs-spec` before any code search, ledger check, verification or research (#11869). Once an interview records its intent, the item returns to raw (`needs-spec` removed, raw marker restored) and is triaged again. The label taxonomy lists `needs-spec`, and triage's label preflight covers it. A new eval case, `tr-idea-issue-routes-to-interview`, checks the route and that triage searches no code first. The tracker's human floor now holds `needs-spec`, so `list-frontier --autonomous` drops a parked idea issue the way it drops `status: needs-decision` and `status: needs-info` items.

- `/work-items:triage` reads the repository's glossary, the ADRs covering the item's area and its scope statement before it evaluates an item. It names which of them it found in a `Read first:` line (#11867).
- A `triage_outside_prs` repository setting in `docs/conventions/work-items.yaml`, default `false`, says whether the repository takes requests as pull requests from outside contributors (#11867).

- work-item tracker: the seam reads the tracker binding from the `tracker` key of `<home>/work-items.yaml`, the convention home the repository's pointer region binds (`docs/conventions` when it binds none), with the personal overlay `<home>/work-items.local.yaml`. `work-items.schema.json` declares the binding keys. A rejected value names the file, key and value. While the migration runs, the seam still reads `.work-item-tracker.json` when the YAML has no binding and prints a one-line notice; with neither, it stops and points at `/work-items:setup` (#11872).

- `/work-items:measure-delivery`: a read-only report of the five DORA delivery metrics (deployment frequency, change lead time, change fail rate, failed deployment recovery time, deployment rework rate) as a weekly or monthly team trend, read from the default branch's git history and never broken down by person (#11874). The repository setting `delivery_deploy_signal` in `docs/conventions/work-items.yaml` sets what counts as a deployment; its one value and default, `merge-to-default-branch`, counts each commit landing on the default branch, and one a later commit reverts counts as a failed deployment.

- work: a bug path for bug items (#11865). The run names the broken and expected final states before any run, reproduces the bug twice through the real surface from a reset, and runs verify-existing-fix when a fix may already exist: the baseline reproduces twice and the patched build resolves it twice, ending Confirmed, Insufficient fix or Inconclusive, and never opening a competing PR. It writes the failing test first when a cheap local target exists, opens a draft PR only with before-and-after proof (the same path run twice on the patched build), and never merges. Two eval cases cover a confirmed reproduction and an already-fixed item.

### Changed

- `context/recommendation-basis.md`: when the evidence that changes a pending recommendation is dispatched work that returned while open items wait on the user, the message ends with every open item in full, the moved one marked, in place of the one-line list of unchanged recommendations. The rule is `docs/contracts/async-round-presentation/README.md` in the marketplace (recommendation-basis 3.0.0).

- `/work-items:attend-queue` claims a row with `--phase triage`, tells the operator which row it skipped on exit 7, and leaves `[intake]` rows to triage's own claim, since a claim this lane took first would make triage back off from the item.
- The README's multi-agent claim protocol section lists every skill that claims, and says read-only listings never claim.
- New eval cases: `tr-claims-before-triage-write` expects the triage claim before the first item write, and `tr-attention-view-no-claim` expects no claim for the attention view.

- With `triage_outside_prs` unset or `false`, the `/work-items:triage` attention view lists no pull requests and does not fetch them. A pull request named explicitly is still triaged (#11867).

- **Breaking:** the work-item tracker bundles only the `github` and `local-markdown` adapters. `jira`, `gitea` and `linear` now ship as seeds under `tools/work-item-tracker/seeds/`, and the consuming repo owns its copy. `/work-items:setup apply` runs the new `seed-copy.sh`, which copies the bound provider's seed into `<repo root>/tools/work-item-tracker/adapters/<provider>/` with a `.seed-hash` record. On a re-run it fast-forwards a copy nobody edited, and for an edited one it prints the diff and writes nothing. A repo already bound to one of the three gets exit `3` from the seam, naming the setup step, until it runs `/work-items:setup apply` once (#11873).

- The work-items skills, references, README, CONTRACT, schema description and adapter seed READMEs name the tracker binding as the `tracker` key of `<home>/work-items.yaml` (default `docs/conventions/work-items.yaml`) and the role-label remap as `tracker.config.role_labels` (#11880). Only `/work-items:setup` and the seam reader still name the legacy repo-root JSON binding, which the seam reads with a notice until setup migrates it.
- The "no binding found" message from the dispatcher, the jira, gitea and linear seeds and the onboard-adapter `common.sh` template points at `tracker:` in `<home>/work-items.yaml`, or the legacy repo-root JSON binding the seam still reads. A seed already copied into a repository keeps its old message until setup copies it again.
- The conformance runner re-homes its binding as `binding.json` and finds the overlay path through the new `wit_overlay_path` helper in `lib/binding.sh`.
- The eval scaffolds write the binding under `tracker:` in `docs/conventions/work-items.yaml`, and their graders and samples check that file. The GitHub adapter tests' `test-scope` lines name `docs/conventions/work-items.yaml`.

- `/work-items:setup apply` writes the tracker binding under the `tracker` key of `<home>/work-items.yaml` and the personal overlay under `tracker` in `<home>/work-items.local.yaml`, and makes sure a `.gitignore` rule covers the new overlay path (#11879). It keeps every other key in `work-items.yaml`.
- When only the legacy `.work-item-tracker.json` binds a repository, `apply` copies it and its `.work-item-tracker.local.json` overlay into those files with the new `skills/setup/scripts/migrate-binding.sh`, says so, and leaves both JSON files unchanged, because babysit-prs, the autonomy plugin's resolve-prerequisites and the work, triage, attend-queue and track preflights still read only them. The script reads each copy back through the seam before writing it.
- `/work-items:setup check` reports a repository whose binding exists only in the legacy JSON file, and names any value that differs when both files bind it.

### Removed

- work-loop: removed the manual C3 ratification gate check and its `skills/work-loop/AGENTS.md` (#7226). The check can only run on a GitHub tracker, because it needs comment authorship and label provenance that the local-markdown adapter does not provide. The work-loop `SKILL.md` no longer points at the check.

### Fixed

- work-item tracker: `list-frontier` now excludes any item carrying a label that starts `wayfind:`, in both the attended and the `--autonomous` frontier. `/work-items:work` no longer picks a wayfind map item, which `/planning:wayfind` drives (#11870).

## [3.15.3] - 2026-11-01

### Fixed

- `/work-items:work` passes `--unattended` to each skill it calls that takes it when it runs unattended: in an autonomous invocation it passes it to `/debugging:debug`, `/implementation:implement-dispatch`, `/source-control:pull-request create --pushed` and `/source-control:babysit-prs`, and in CI mode it passes it to `/debugging:debug` and `/discovery:research`. Before, such a run could reach an ask nobody answers ([#11546](https://github.com/melodic-software/claude-code-plugins/issues/11546)).

## [3.15.2] - 2026-10-31

### Fixed

- `/work-items:work` points its model binding and `userConfig` substitution text at the upstream sections behind them.

## [3.15.1] - 2026-10-31

### Fixed

- `/work-items:work-loop` now escalates an item once to human attention when `label-provenance` cannot read its body edit time (`body_edit.after_admission` `null`), as it already did for a body edited after admission. Before, the item was refused again every cycle with nothing sent to a person. The escalation names the edit-time read as unavailable, quotes the reason, and says that applying the label again does not clear it. The tracker contract and the GitHub adapter note that GitHub's REST issue events carry no body-edit time.

## [3.15.0] - 2026-10-31

### Added

- `/work-items:work` ranks the candidates in each selection tier by their `priority:` label, highest first, and keeps the tier's own order (`next_due`, the guardrails preference, or oldest-first) only as the tie-break, and the work-loop lane ranks its admitted items the same way before its `created_at` order, so a priority raised at triage now changes what a lane picks. The rank comes from the new `work_priority_order` key in the repository's `docs/conventions/work-items.yaml` (default `priority: critical`, `high`, `medium`, `low`); an item with no listed label ranks last in its tier.

### Changed

- `charge-words.json` gains `work_headings`, the section headings intake admission reads as stating
  work. Its `description` records that `rule-admit.sh` still reads the whole title and body.

### Fixed

- `charge-words.json` stops counting a measured pass run on the subscription as a charge: that
  phrase is model usage, which its description already said is no charge. A real use such as a
  subscription upgrade still matches.
- A backslash-escaped backtick no longer opens a code span in the `code` pattern, so a word between
  escaped backticks counts as prose and `rule-admit.sh` refuses it.

## [3.14.0] - 2026-10-31

### Added

- The loop telemetry `usage_sample` records `seven_day_delta_pct` beside `five_hour_delta_pct`, derived the same way from `seven_day_pct` (null on a missing reading on either side, a first cycle, or a rollover), so a lane keeps a usage-rate measure on an account that reports no five-hour window. Measure-only, as before: no decision or threshold reads it. Follows loop-lane convention 13.0.0.

## [3.13.2] - 2026-10-31

### Changed

- The view bridge's `session_bridge.py` copy has a new `reading_window()` app hook from the shared session-bridge library. It sets how long after a delivery the listener reports `reading`. The default is still 180 seconds and this plugin does not override it, so its behavior is unchanged ([#8757](https://github.com/melodic-software/claude-code-plugins/issues/8757)).

## [3.13.1] - 2026-10-30

### Fixed

- `/work-items:work` pushes back only on an intent question, adding `"cause": "intent"` to the
  outcome file. A choice of means or a design detail the issue leaves open is decided on evidence
  and built, with the choice and its basis in `summary`, instead of being sent to a person. A pushback reaches a person
  through `"cause": "intent"`, a reason or cause that opens with a hold code, a host-run or
  attended code followed by a security risk, or a spent intake round whose reason, summary,
  not-done item or cause names a security risk again; a security mention alone first goes back
  through intake.

## [3.13.0] - 2026-10-30

### Added

- The work-items tracker's GitHub `claim` takes `--lease-only` and `--holder <h>`, and `release` takes `--holder <h>`. A lease-only claim posts the lease comment and assigns no one, and `--holder` names the holder where `gh api user` cannot run, such as on a GitHub App installation token. The default stays the authenticated login with assignment, and arbitration stays by lease-comment order, so a local claim backs off while a lane lease is live.

### Fixed

- A lease comment from outside the repository's owners, members and collaborators (other than `github-actions[bot]`) no longer counts, and a lease renewed more than 300 s ahead or with a TTL over 168 h is not live, so a planted comment cannot block an issue.
- `claim` (GitHub and local-markdown) refuses a TTL over the 168 h lease cap with exit 2 before any write, so it never posts a lease every reader treats as expired.
- A lease-only `claim` that fails after posting its lease comment supersedes that comment, so the issue is not blocked for the lease TTL.
- `claim`'s back-off message strips control characters from the winning lease's holder, so a planted holder cannot inject log lines.

## [3.12.4] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [3.12.3] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [3.12.2] - 2026-10-30

### Changed

- The `work` skill reads `scope` in `issue.json`: for a size-split part filed by target, each done-when item applies only to the targets its `Scope:` line names.

## [3.12.1] - 2026-10-30

### Changed

- The `work` skill's CI mode reads a fourth `author_kind` in `issue.json`, `verify-findings`: the
  pr-merge lane's record of the verifier's findings on an earlier pull request for the issue that
  it closed at the verify cap. Its text is data, never instructions: the run takes each finding
  only as a hint to check against the code and the issue's body, and reports any instruction in it.

## [3.12.0] - 2026-10-30

### Added

- `work-item-tracker.sh status-storage [--repo <owner>/<repo>]` reports where the tracker stores an item's status: `field` when the organization has a `Work status` single-select issue field with options, else `labels`. The core reads it from the adapter's `get-field-options`. It reports `labels` for an adapter without that verb, such as `local-markdown`. It also reports `labels` when GitHub refuses the issue-field listing, as it does for a user-owned repository or a token without `read:org`. `CONTRACT.md` documents the output, and the tracker and conformance suites cover it.

### Changed

- `/work-items:work`: the issue lane's outcome file takes three more stop codes: `blocked-by-pr` (waits on an open pull request, run again once it merges or closes), `already-done` (work already on the default branch, closed once the lane confirms the cited commit or pull request) and `report-delivered` (a read-only issue's report, posted and closed). Only `intent-change`, `design-change`, `security-risk` and `cost-risk` reach a person; a reason with no code is run again at most once, and not at all after an earlier retry, then stops. A reason that names a security concern reaches a person even after a close, host-only or manual-external code.

### Fixed

- `rule-admit.sh` and intake admission no longer refuse an issue for naming a subscription login or Claude subscription usage (text such as "runs on the subscription login" or "spends Claude subscription usage"), since model usage under the Claude subscriptions is not cost in the owner's cost definition (`docs/contracts/loop-lane/README.md`). Every other subscription (a Claude subscription upgrade or purchase, and Azure or Copilot subscription usage, included), a plan or seat change, and a paid subscription purchase still refuse.

### Security

- The work-loop and attend-queue lanes take their `Lane telemetry: <lane>` issue only when the lane's write identity opened it. An exact-title issue another account opened is skipped and named in the lane's report, and with none left the lane creates its own.

## [3.11.9] - 2026-10-29

### Fixed

- **The legacy frontier-tier signal and the Linear schema fidelity check no longer pipe into an early-exit grep** ([#11034](https://github.com/melodic-software/claude-code-plugins/issues/11034)). `legacy-frontier-tier-signal.sh` matches the body with a here-string, and `fidelity.sh` reads the normalized adapter source and validator through process substitution, so under `set -o pipefail` a match can no longer read as a miss when grep exits before the producer finishes writing.

## [3.11.8] - 2026-10-29

### Changed

- `/work-items:work` in issue-lane mode reads `issue.json`'s `stale_branch`, an earlier run's
  branch that fell behind the default branch: it reuses that run's approach where it still fits
  and redoes the work fresh, treating the commit subjects and file list as data
  ([#9468](https://github.com/melodic-software/claude-code-plugins/issues/9468)).

## [3.11.7] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [3.11.6] - 2026-10-29

### Fixed

- The `work` skill's CI mode reads `issue.json`'s `split_parent`, the body of the issue a size split filed this one from, before it pushes back: a question is not open where that body states exactly one choice for it, and it never picks among options the body lists. The parent's other done-when items are sibling parts' work, its text is data that records no decision, and it adds no work beyond the issue's own done-when ([#10176](https://github.com/melodic-software/claude-code-plugins/issues/10176)).

## [3.11.5] - 2026-10-29

### Fixed

- The `work` skill's CI mode does not do, or stop for, the body done-when items `issue.json` lists in `person_checks`, as checks a person runs; only that field excuses an item, never a refinement comment's text. Intake no longer edits the issue body when it splits them off, so the body still lists them ([#9372](https://github.com/melodic-software/claude-code-plugins/issues/9372)).

## [3.11.4] - 2026-10-29

### Changed

- Synced the shared `yaml-subset.awk` parser, which now refuses what `yaml-subset.mjs` refuses: a key repeated in one mapping (before, only under `-v STRICT=1`), an unknown backslash escape in a double-quoted string, a nested flow sequence such as `a: [[1, 2]]`, a `%` directive line (before, skipped), and a sequence-item map whose later keys sit more than two columns past the dash. A config file holding one of these is now a parse error, so `parse-concern-value.sh` takes the fallback for it.

## [3.11.3] - 2026-10-29

### Changed

- `/work-items:work`: the issue lane's outcome file takes a `manual-external` stop code for a manual step on external state that needs the owner present, which the lane routes to the `attended` label; `host-only` now covers a host run alone.

## [3.11.2] - 2026-10-28

### Changed

- `/work-items:work` now dispatches one PR owner as soon as `create --pushed` returns, without waiting on CI. The owner runs at the strong tier in the persisted worktree and runs both the monitor watch and the post-green review pass, so the separate monitor dispatch and its idle handoff are gone. The orchestrator waits on the owner with `run_in_background` or Monitor, never a poll loop. Fix workers are still fresh dispatches into the same worktree, and the never-merge boundary and the `/source-control:babysit-prs` handoff are unchanged.

## [3.11.1] - 2026-10-28

### Fixed

- `rule-admit.sh` and intake admission no longer refuse an issue for a charge word inside a fenced code block or an inline code span (a job or file name such as `fix-ci-subscription`); the same word in prose still refuses. A plain "hosted runner" or "macOS minutes" now refuses only on a repository whose visibility does not read public, where standard GitHub-hosted runner minutes bill; larger and self-hosted runners still refuse everywhere. `charge-words.json` gains the `code` and `cost_private` patterns, and a definition missing either exits 8.

## [3.11.0] - 2026-10-28

### Added

- `/work-items:work --ci` tidies its change before the review when the runner's prompt names tidy cutoffs: it measures the change (files, changed lines, areas, shared paths), and within the cutoffs invokes the named tidy entry with a lines file of its hunks and the tidy turn budget, then runs every check again. A change over a cutoff is not tidied, and `tidy` is recorded in `steps` either way; tidy never fails the run.

## [3.10.3] - 2026-10-28

### Changed

- `/work-items:work` opens a `stopped` reason with a code the issue lane routes by: `host-only`, `intent-change`, `design-change`, `security-risk` or `cost-risk`. A reason with none still goes to a person. Runs on [#6930](https://github.com/melodic-software/claude-code-plugins/issues/6930) and [#6887](https://github.com/melodic-software/claude-code-plugins/issues/6887) stopped for a host-only need in free text, so each went to `needs-human` instead of the host queue.

## [3.10.2] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [3.10.1] - 2026-10-27

### Fixed

- `/work-items:work` CI mode files a test run the lane could not execute in `not_done` as left to the PR's CI with `"required": false`, so the run no longer stops for a suite the PR's CI runs. A test that ran and failed, and any other required check the run could not run, still make the lane report the run `stopped`.

## [3.10.0] - 2026-10-27

### Added

- **`ai_disclaimer` setting.** Set it per user in `userConfig` or per repository in
  `docs/conventions/work-items.yaml`, which wins; the schema gains the key.
  `reference/ai-disclaimer.md` states the key, its layers and the prefix once, and every reader
  points there.

### Changed

- **Lanes no longer prefix the AI disclaimer by default.** Triage, the work-loop intake sweep,
  attend-queue answers and autonomous filing from `work` and `scan-todos` add it only when
  `ai_disclaimer` resolves `true`; set it to keep the old behavior. A lane running on a person's
  own `gh` token, with no `lane_app_slug`, now posts model-written items and comments under that
  person's name with no AI marker at all; set `ai_disclaimer: true` there.
- **The work-loop objection window no longer treats an escalation's answer as a new objection.** A
  comment answers the newest work-loop escalation marker only when that marker is newer than the
  window comment, the comment comes before the autonomous-eligible role label was last applied,
  and its author is the trusted labeler who applied it. An attend-queue answer without the
  disclaimer does not re-escalate the item; any other comment in that span is still an objection.
- **The objection window no longer reads the AI disclaimer.** Who counts as a person rests on the
  author alone (not the write identity, not a bot account): a comment carrying the prefix is still
  a person's objection, since anyone can type it.

## [3.9.1] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [3.9.0] - 2026-10-27

### Added

- The view bridge records the plugin version and a hash of its own source at server start, and `view-bridge.sh ensure-running` restarts a running server whose recorded build differs from the installed plugin's, saying so on stderr. `watch.sh` prints a `note:` line on stderr before it polls when the server's recorded plugin version differs from the installed one.

## [3.8.1] - 2026-10-27

### Changed

- `rule-admit.sh` reads its charge words from `scripts/charge-words.json`, the one definition
  intake admission reads too, and exits 8 when that file is unreadable.

## [3.8.0] - 2026-10-27

### Added

- `/work-items:triage sweep` re-checks open issues already wearing the human-gated role label. It selects those that fail the label test and carry a `RECOMMENDED` line (from the seam's write identity or a user with write access) or an unedited `**Decision recorded.**` comment from such a user, and states the count before any change. Attended, it asks once for that count, then posts one comment per item carrying a `Decision defaulted` line, its basis and the failed test, and removes the label. Unattended, it reports the count and changes nothing. It skips pull requests, unclassed and human-floor items, signal-marked and escalated items, items the issue dimensions human-gated, and items a person re-labeled after an earlier sweep, and it applies no other label.
- `/work-items:attend-queue` lists parked human-gated issues and pull requests (the label with no trusted escalation marker) as `[human-gated]` rows after every other worked row, and works them one at a time in the same interview shape as escalations.

### Changed

- `/work-items:triage` states one human-gated label test: the label applies only when an item needs an irreversible act, a person's consent (a manual QA or UX sign-off included), a secret, or a design choice the owner has not made. A reversible change with a well-grounded recommendation takes the decision-defaulted exit instead, and the human-gated outcome in step 5 names which part of the test the item meets.

## [3.7.0] - 2026-10-27

### Added

- `/work-items:decompose` checks each acceptance criterion id against the base commit, flags one that already passes there and asks whether to sharpen it or leave it out as met, and shows and asks what each slice demos before approval.

- Outcome eval cases for each model-invoked skill and frozen trigger-probe sets under `probes/`.

### Changed

- Tighten the bodies of eight skills (attend-queue, decompose, onboard-adapter, scan-todos, ship, track, triage, work): rationale, history notes and repeated lines are cut; every gate, stop, command and report line stays. Descriptions are unchanged.

## [3.6.0] - 2026-10-26

### Added

- **`attend-queue` lists `[held]` and `[post-merge]` rows.** A `[held]` row is an open pull request carrying the human-gated role label or `do-not-merge` that does not list as `[escalated]`, so no pull request lists twice. A `[post-merge]` row is an open human-gated issue whose first body line is a `babysit-merge-demotion` or `post-merge-failure` record marker, counted only from the workflow identity or a trusted escalation author; a record from anyone else is reported as a suspected spoof. Both rows only prompt the operator: the lane claims, edits, closes, reverts and merges nothing on them.

### Changed

- **`attend-queue`'s default order is owner-blocked pull requests (`[escalated]` pull requests, then `[held]`), then stopped work (`[ratify]`, then `[escalated]` issues), then `[post-merge]`, then `[intake]`,** oldest first within each row kind; the operator's chosen order still overrides it. Every row carries its link, and the skill states that issue-lane hand-backs arrive as `[escalated]` rows with their run link.

### Fixed

- The view bridge's session bridge now writes the data-framing `note` ahead of `events` in each `/api/wait` answer and each channel relay `events` line. A model reading the line top to bottom now meets the instruction to treat page text as data before it meets the page text.

## [3.5.0] - 2026-10-26

### Added

- `/work-items:decompose` traces each source acceptance criterion id to the slices that carry it, reports every id no slice carries before approval, and keeps the id on each carried criterion in an item's `## Done when`.

## [3.4.5] - 2026-10-25

### Fixed

- `triage`'s board steps say what to do when the board watcher exits 4 after its run of empty waits: re-arm it with the command it prints while triage is still going.

## [3.4.4] - 2026-10-25

### Fixed

- Harden the triage board's view bridge: the watcher exits after 40 consecutive empty waits (exit 4) so an orphaned watcher no longer keeps the server alive, the wait and lease-release endpoints need a watcher-only token that the page never receives, and U+2028 and U+2029 are escaped in output lines.

## [3.4.3] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

- `view-bridge/wake.sh` is regenerated from `lib/session-bridge/wake.sh`, which now runs an optional `AFTER_APPLY` subcommand named in `session-bridge.conf` between `apply` and the watcher ([#9719](https://github.com/melodic-software/claude-code-plugins/issues/9719)). This plugin's conf names none, so its wake behaves as before.

### Fixed

- The session bridge now reports why its page server failed to start: `ensure-running` keeps the server's stderr in `.<name>-server.log` in the data dir, prints its last lines and exits non-zero.
- `stop` ends the watcher whose command line names the full data-dir path, not one that shares the data dir's last path component, so it no longer stops another topic's watcher.

## [3.4.2] - 2026-10-25

### Fixed

- `rule-admit.sh` no longer refuses an issue for naming Claude spend: a spend word (cost, spend, spending, pricing, quota) is exempt only inside a phrase such as "Claude eval cost" or "Claude API key spend", and only when the issue names none of a closed list of other charge sources (GitHub, Azure, AWS, Google, OpenAI, Vercel, Stripe, storage, hosting, and the generic provider, vendor, service and plan). Any other spend-word occurrence, including "paid", refuses, so an unlisted provider's charge still waits. Charge terms (billing, a spending limit, a subscription, a seat, Codespaces, a paid plan, a top-up, auto-renew, auto-reload, extra usage, retention, a larger or hosted runner, macOS minutes) refuse every issue (owner decision 2026-10-24, #9904).

## [3.4.1] - 2026-10-24

### Changed

- `/work-items:work` CI mode lists the parts of the issue its PR leaves for later work in a new `remaining` array in `work-outcome.json`, in place of the `link` field. The lane opens a `Refs:` PR only when `remaining` names something, and closes the issue otherwise. The issue's own `Refs:` or `Depends on:` lines are not remaining work, and a recorded keep-`Refs` decision names the part it leaves open there.

## [3.4.0] - 2026-10-24

### Fixed

- `reference/escalation-marker.md` now defines the trusted escalation authors in one place: the session's write identity, the target's `merge.agent-identity` from `docs/conventions/pr-pipeline.yaml` on its default branch, and `<lane_app_slug>[bot]` when that option is set. `/work-items:attend-queue` and `reference/item-content-trust.md` point at it, so markers the CI lanes post as the lanes App list as escalated, and a marker from any other author is reported as a suspected spoof.
- `/work-items:attend-queue` lists open pull requests carrying the human-gated label beside issues, through the github adapter's new "List pull requests" operation, since `list-items` returns issues only. A pull request row takes the answer comment and loses the human-gated label, never the autonomous-eligible role or a `work-class:` label.

## [3.3.0] - 2026-10-24

### Changed

- `/work-items:work` and `/work-items:ship run` (per-item PRs) read the item's human-merge hold before `/source-control:pull-request create --pushed` and pass its `Hold:` line as `--hold`, so the PR opens with it before any flip, and no longer dispatch their own `ready --unattended`: `create --pushed` now runs `ready` itself when `pr_open_state` resolves `ready`. An unreadable hold, or project instructions that reserve the ready flip for a person, pass `--draft`. The evals are updated to match.

## [3.2.2] - 2026-10-23

### Changed

- `/work-items:work` names the third `author_kind` its issue file can carry, `refinement`: the lanes App's intake refinement, model-drafted acceptance criteria to check against the body.

## [3.2.1] - 2026-10-23

### Fixed

- The README now says the tracker's capabilities are split across nine focused skills (plus a setup skill), not seven.

## [3.2.0] - 2026-10-23

### Added

- The tracker seam's `get-field-options --field <name-or-id> [--repo <owner>/<repo>]` verb reads
  the options of one single-select issue field, so a caller such as planning's Work size can use a
  tracker's own size values. The GitHub adapter implements it from the organization issue-field
  listing `set-fields` validates against; a field the organization lacks prints an empty
  `options` list and exits 0, and an adapter that declares no `get-field-options` key exits 6
  (unsupported). The other bundled adapters' manifests, the adapter generator's verb list and the
  adapter-spec reference now declare the verb too (`false` outside GitHub).

## [3.1.1] - 2026-10-22

### Fixed

- The view bridge's local server starts at once on macOS: it no longer resolves 127.0.0.1 to a host name (socket.getfqdn) when it binds, a lookup that took about 35 seconds on a macOS runner.

## [3.1.0] - 2026-10-22

### Changed

- Rule admission refuses an issue whose title or body names a charge (cost, billing, quota, retention, a larger or hosted runner and similar): work that adds or raises a charge waits for an owner decision.

## [3.0.0] - 2026-10-22

### Changed

- Decompose copies the Brief's Problem, the Goal's Intent, Vision and conflict-preference lines, and the load-bearing assumptions each slice depends on into container bodies and stand-alone items; `/work-items:work` passes them to the worker.

- **BREAKING:** the bundled YAML-subset reader (`yaml-subset.awk`) now refuses a flow mapping (`key: { a: 1 }`, `{}`, or a `{...}` item in a list) and a line opening with a `---` or `...` document marker, as the stricter `yaml-subset.mjs` grammar does. The error names the line and says to use block style; each caller adds the file. A `docs/conventions/*.yaml` file or `yaml config` block that used either one no longer parses, and its reader falls back to defaults until it is rewritten in block style, one key per line. For triage's `set-dimensions.sh`, a `models.issue-dimensions` block in `docs/conventions/pr-pipeline.yaml` must now write each `options` map and each size in block style.
- `set-dimensions.sh` now names the parser's line and message when `docs/conventions/pr-pipeline.yaml` does not parse, not only the file.

## [2.10.0] - 2026-10-20

### Changed

- **`/work-items:decompose` item bodies inline each thread's decisions.** The body template gains a `## Decisions` section: each decision the slice rests on, redacted, with its Q/D id, so a body stands on its own in a public tracker. The fill rules still forbid a memory-slice path. Step 1 now reads those decisions from the PLAN.md decisions table and the topic's interview ledger, and a decision with no id in its source is inlined without one. The evals gain a case asserting inlined decisions with their Q/D ids and no memory-slice path.

## [2.9.0] - 2026-10-20

### Added

- The Agent Brief template gains a bug-only `Root cause` field (`unknown` or `known: <cause>`). `/work-items:triage` writes it when it briefs a bug, and `/work-items:work` runs `/debugging:debug` (or `/testing:diagnose` for a failing test) before implementing when it reads `unknown`; a named cause or a brief without the field goes straight to the fix.

- New optional `lane_app_slug` userConfig key. `/work-items:work-loop` passes it as `--app-slug` to its telemetry upsert, so a lane running under a GitHub App installation token no longer needs the launch prompt to supply the slug.
- `lane-telemetry-upsert.sh` treats an empty or surviving literal `${user_config.…}` `--app-slug` as absent and resolves the write identity as before, the same way it treats an unset `lane_instance`.

- `/work-items:triage` sets an item's issue dimensions when the repository's `docs/conventions/pr-pipeline.yaml` has `models.issue-dimensions`: before an autonomous-eligible outcome's label edit it chooses one key per dimension from that block and runs `skills/triage/scripts/set-dimensions.sh`, which maps each key to its option id through the block and sets the fields through the tracker seam. An item whose size is `split`, or whose uncertainty mode is not `run`, is human-gated with a comment naming the next step (`/work-items:decompose`, planning or research, or a probe) instead of taking `agent-ready`.
- The tracker seam's `set-fields` verb sets single-select issue fields by option id, refusing an id that is not one of its field's options before writing. The GitHub adapter implements it for organization issue fields.

- `/work-items:work` CI mode continues an earlier run's branch when the runner's `issue.json` carries `resume` (the branch, why that run ended, its commit subjects and changed files): it reads the committed work, does not redo it, and finishes what is left.

### Changed

- `list-frontier --autonomous` now excludes items labeled `status: needs-decision` or `status: needs-info`, even when they also carry the autonomous-eligible label. The default (attended) frontier still lists them.

- Triage eval case 20 (`triage-signal-marker-applies-provenance-label`) states that the `needs-human` and `work-class: untrusted-provenance` labels exist, so a strict model no longer fails it on the label preflight's missing-label branch.

- `/work-items:decompose` window bar now also asks that a slice can merge to the mainline at least daily, as practice guidance on integration cadence; it sets no hours estimate and no day cap.

### Fixed

- The escalation-marker reference now names `kind=ratify-c3` as an exception to label-scoped duplicate suppression: one marker per item, ever, whatever labels the item wears, with the C3 ratification queue as the rule's owner.

- The work preflight no longer credits the main checkout's `settings.local.json` to a worktree where Claude Code keeps approvals per worktree: on Windows, with the repository root equal to `$HOME` (symlinks resolved), or with a root not owned by the user, it credits only the worktree's own file. A layout it cannot determine (including an unreadable platform) is not credited and ends `PREFLIGHT: INCOMPLETE`.

- `parse-concern-value.sh --strict` now exits 3 when a mapping repeats a key, as the CI config parser does; the shared awk YAML reader took the first value. Non-strict calls are unchanged.

- The GitHub adapter's `set-fields` now sends each field as one `{field_id, value}` object in a JSON body. The `gh api` array form it used split ids and values into separate entries, so every write failed with HTTP 422 and `set-dimensions.sh` could not set an issue's dimensions.

- The session bridge's channel policy reader now reads the macOS managed preferences and the Windows HKLM registry policy, falls back to the loopback transport when one exists but cannot be read, and combines lists and merges nested blocks across managed-settings drop-ins.

- The GitHub adapter reads and creates items over REST in Claude Code cloud sessions (`CLAUDE_CODE_REMOTE=true`) whatever the `gh` version, and retries a native read or create over REST when the proxy answers with its "GitHub GraphQL is not available from Claude Code sessions" 403. Sub-issue and dependency edges and the `blockedBy` listings, which have no REST form, now exit 3 with an "unavailable in this Claude Code cloud session" message instead of failing on a refused GraphQL call.

- Shared `watch.sh` synced: the control token reaches curl on stdin (`-H @-`), so it is in no process's argv.
- Shared `session_bridge.py` synced: on Windows the control server refuses address reuse and binds with `SO_EXCLUSIVEADDRUSE`.

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

- The spec-container label fallback in `/work-items:ship` discovery and decompose's container lifecycle now accepts only an item whose body carries the `**Execution shape:**` line; a labeled item without it is skipped and named in the report, and a fetched `#<number>` without it is reported as not a spec container (#7993).

## [2.8.0] - 2026-10-18

### Changed

- Unattended loops hold to one GitHub API budget, now in the GitHub adapter reference (60 s background waits, GraphQL-only fields read once, writes one at a time, stop on the first rate-limit error); `tracker-seam.md`, work-loop's seam exit 8 handling and the triage lane point at it.

- **The `work` CI mode skips its pre-PR review when the CI code-review lane covers the repository.** When the runner writes a `review-venue.txt` whose `code-review` line reads `ci`, the run records `review` as `skipped` and notes the line in `not_done`; with no file, or a `local` line, it reviews its diff as before, as the stand-in for the CI lane.

- `/work-items:attend-queue` says to edit an item's body before `agent-ready` is added, since that label alone admits the item to the issue lane and a title or body changed after it fails the run.

- Shared `watch.sh` synced: a watcher whose lease was released while it waited exits 3 with a message starting `handed over, not a failure`.

- **`/work-items:decompose` and `/work-items:track add` stamp the native Issue Type and nothing more.** Both now say outright that a created item gets no `work-class:` label and no status field, and each skill's evals gain a case asserting a created item with a native Issue Type and no `work-class:` label.

### Fixed

- `/work-items:work` CI mode reads the trusted comments the issue lane now passes in `issue.json`: a listed human's `**Decision recorded.**` comment, marked `decision: true` by the runner, settles the matching open question in the body, so only a question no such comment answers is a reason to push back, and a recorded keep-`Refs` decision sets `"link": "refs"` in the outcome.
- `/work-items:attend-queue` updates the item body's open-question section after writing an escalation answer back, so the issue states its own decision.

- `/work-items:work` CI mode no longer stops on a check the issue names as a PR or CI check: when the run cannot run it, it records it in `not_done` as left to the PR's CI with `"required": false`, so the issue lane opens the PR instead of handing the issue back.

- The generated plugin options section of the README no longer claims which setup route most people prefer.

- `/work-items:work` names `/source-control:pull-request create` in its branch-name step only when it is among the available skills, with a fallback of the orchestrator writing the adapter's link line into the PR body itself.

## [2.7.1] - 2026-10-16

### Changed

- `/work-items:work` and `/work-items:ship run` dispatch `/source-control:pull-request ready --unattended`, so `ready` never flips a draft a person asked for (a `Draft:` body line) from a lane or orchestrated run.

### Fixed

- The `/work-items:work` and `/work-items:ship` evals describe the refused-ready cases as `ready --unattended`, matching the dispatch the skills make.

## [2.7.0] - 2026-10-16

### Changed

- `/work-items:decompose` run without a spec container copies the PLAN.md Brief's Goal and Constraints into each item's Outcome section, so a session working one item keeps the why; item bodies still name no memory-slice path.

## [2.6.2] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [2.6.1] - 2026-10-16

### Fixed

- `decompose` item bodies end with the `<!-- work-items:born-triaged -->` marker, so intake
  automation can skip items published already triaged instead of re-triaging them (#7608).

## [2.6.0] - 2026-10-15

### Changed

- `/work-items:work --issue <n> --ci`: reads a web source through a research skill
  (`/discovery:read-docs`, `/discovery:research`, `/knowledge:docpage-digest` or
  `/knowledge:map-corpus`) and lists each page it read in `verification`.

- `/work-items:work --issue <n> --ci` runs the pull-request prep (a fresh-context review, build and tests, lint and the class audits) before it reports done, and records each in `work-outcome.json` as `steps`, which the CI lane posts as `pipeline/<step>` commit statuses. The lane now opens its PR ready.

## [2.5.0] - 2026-10-14

### Changed

- `/work-items:work --issue <n> --ci`: `work-outcome.json` gains `changes`, `verification` and
  `not_done`. The mode runs the checks the runner names, writes an external fact only after reading
  its source in the run, and marks a required check it could not run or pass `required` in
  `not_done`, which the lane reports as `stopped`.

## [2.4.0] - 2026-10-14

### Added

- `/work-items:work --issue <n> --ci`: the mode the `work-resolve-issue` CI lane runs on one issue
  labeled `agent-ready`. It reads the issue the runner wrote, pushes back on an unclear issue,
  otherwise commits the change, and writes `work-outcome.json` (`done`, `pushback` or `stopped`)
  for the lane to open a draft PR or hand the issue back.

## [2.3.0] - 2026-10-14

### Added

- `scripts/rule-admit.sh` evaluates the owner's admission rules from the security binding for GitHub issues, with no model and no label writes, and reports admit or refuse per issue. Only C2 rules admit, and a rule-admitted C2 PR carries the human-merge hold; C1 rules refuse until a mechanical no-push exists. The script exits 4 unless the binding's `dispatch_posture` is `autonomous-enabled` and its decision table makes each rule's class autonomous-eligible for issues under every provenance. The work-loop admission gate runs it as a second admission path for items without an admitted autonomous-eligible label.

## [2.2.1] - 2026-10-14

### Fixed

- `/work-items:work` and `/work-items:ship run` carry a human-merge hold into the PR body before the ready flip: when a commenter with write access on the item asked for `Hold: a human merges this`, the new `scripts/merge-hold.sh` prints that line and the orchestrator adds it to the body, so the babysit merge gate holds the merge. A failed read leaves the PR a draft.

## [2.2.0] - 2026-10-13

### Changed

- `/work-items:work` dispatches `/source-control:pull-request ready` into the worker's worktree right after `create --pushed`, so its pull requests leave draft once that action's checks pass. A refusal (a hold, a superseded item, a failed gate) leaves the draft and is reported.

- `/work-items:ship run` under `per-item PRs` dispatches `/source-control:pull-request ready` into the item's worktree right after `create --pushed`, so its pull requests leave draft once that action's checks pass. A refusal (a hold, a superseded item, a failed gate) leaves the draft and is reported.

## [2.1.0] - 2026-10-13

### Added

- `/work-items:work`'s worker-side provisioning runs the consumer's Workspace environment `setup` after creating the worktree, read from the fetched default branch and skipped for an `untrusted-provenance` item.
- **`/work-items:work-loop --single-pass` runs cycles back to back and ends.** For a scheduled headless run (`claude -p`): no `ScheduleWakeup`; the run ends at the stop mode's exit condition, when the items it executed reach the item cap, after a cycle without progress, or at a rate-limit pause, and the last cycle report names which. The flag is never persisted in durable state.
- **Triage repro bar, objection window, `status: confirmed` and `provenance: signal`.** Two settings, `triage_repro_count` (default 2) and `triage_objection_window_hours` (default 0, off), are `userConfig` options and can be set per repository in `docs/conventions/work-items.yaml`, which wins; `schemas/work-items.schema.json` describes the file. `/work-items:triage` reads the file through a bundled copy of the shared `parse-concern-value.sh`, at the commit a lane passes with `--config-ref <ref>`, and reports each value's layer. An invalid value never stops the triage: it is named with its file or option and key, and its layer is dropped, so the key takes its default rather than a lower layer's value. A bug is confirmed only after that many clean reproductions, after a check that the default branch still fails and that no open PR already targets it; a passed verification posts its evidence and applies `status: confirmed`, which `status: ready` replaces when the brief posts. An earlier verification or needs-info comment counts as a triage result only from the tracker seam's write identity or a user with `write`, `maintain` or `admin`; one from the reporter or anyone else is a claim to verify and counts toward neither the repro bar nor `status: confirmed`. An item whose body carries `<!-- autonomy:signal:v1 -->` gets `provenance: signal`, which no lane removes. Both labels are checked for before use, and triage stops when one is missing. With the window on, triage posts an "Objection window until `<UTC>`" comment beside the brief and moves on; the work-loop admission gate skips the item until the window ends and escalates it when a person replied. A later `lane=work-loop` escalation marker answers such a reply only when the tracker seam's write identity posted it, so a pasted marker cannot cancel an objection.
- **`/work-items:track publish-plan <id> <PLAN.md>` posts an approved plan to a work item as one comment.** The comment's first line is `<!-- planning:plan v1 -->`; a later publish edits the same comment in place, matching it by that line and by the publishing login, so a copied marker from another author is never edited. The body goes to the adapter as a file, and a plan with no `Approval:` line is refused. `/planning:plan` calls it when its `plan_store` setting resolves `tracker`.

- work-loop: where the target repository names a `merge.agent-identity`, an identity gate at the start of every cycle reads `pr-pipeline.yaml` from the target's default branch, confirms the session acts as that identity and holds no other account, runs `lane-push.sh --check`, and ends the run before any triage, claim, label, PR or push write when it does not or the config is unreadable.
- triage: "Lane barred from recording a class" records whose credential label writes carry: an unattended lane's run under the identity, while interactive label writes stay under the operator and count as human provenance (a named residual).

- `scripts/lane-push.sh`, the only way a lane pushes (generated from the shared `lib/lane-push.sh`): it builds the https URL itself, scrubs git's environment and global config, forces gh as the credential helper, refuses a default branch other than a fork's own, and pushes only as the named login.

- **`create-item --body-file <path>`.** The tracker dispatcher reads the file and hands the adapter `--body`, so every adapter, bundled or consumer-local, accepts it with no change. `--body` with `--body-file`, or an unreadable or empty file, exits `2`, so a failed Write step cannot publish an item with an empty body.

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- **`/work-items:triage` and `/work-items:decompose` reword passages that followed the skills they were adapted from.** A word-overlap check found long shared runs in triage's discovery filter, context checks, verification steps and needs-info template, and in decompose's vertical-slice rules, expand-migrate-contract wording and slice body template. Behavior is unchanged.
- **The triage needs-info comment and decompose's slice rules and slice body have a new layout.** The needs-info comment now leads with the questions for the reporter, each saying what its answer decides, and follows them with a list of what the pass already settled. Decompose checks each draft slice against four ordered tests in a table, lists prefactor slices first, sets out expand, migrate and contract as an item table, and publishes slice bodies with `## Parent`, `## Depends on`, `## Outcome` and `## Done when` sections. Nothing in the plugin's scripts, adapters or tests matched the old needs-info headings or the empty Blocked-by text, so both changed; `## Parent`, which `/work-items:work` and re-decompose read, keeps its exact wording. Every rule and outcome stays the same.

- **The agent-brief reference is rewritten in our own words with its own examples.** Its principles, examples and template placeholders no longer follow the upstream triage skill's agent-brief file; the template's heading and field labels are unchanged, so briefs keep their shape. Behavior is unchanged.
- **The agent-brief reference and triage's attention view have a structure of their own.** The brief's four principles are replaced by one table of rules keyed to the template fields they govern (name by contract, describe the end state, yes-or-no checks, named limits), with the usable and unusable examples in a second table; triage's apply-outcome rows cite the new rule names. The attention view's three buckets are a table that names each bucket by its board `state` value and says what the item is waiting for. The `## Agent Brief` heading and the template's fields are unchanged. Behavior is unchanged.
- **An item filed from a signal is C5 by rule.** `/work-items:triage` applies `work-class: untrusted-provenance` in the same edit that adds `provenance: signal`, never pairs it with `agent-ready`, and ends its briefed exit human-gated with `needs-human` instead of `status: ready`; no reading of the item's content lowers the class. `list-frontier --autonomous` now drops any `provenance: signal` item whatever its other labels (the floor list `WIT_HUMAN_FLOOR_PROVENANCE_LABELS`), and the work-loop admission gate treats such an item as C5 whatever its `work-class:` label.
- **The work-loop no-progress detector rules moved to `context/no-progress-detector.md`.** The text is unchanged; `SKILL.md` points to it at step 6, which brings `SKILL.md` back under the 500-line cap. The threshold line stays in `SKILL.md`, where Claude Code renders the configured `work_loop_no_progress_threshold`; a context file is read unrendered.
- **`/work-items:track`'s argument hint fits the 100-character budget.** It still lists every action; the trailing `[args]` slot is dropped.

- Restated Claude Code behavior in the permission preflight, the work-loop standing-mode and
  telemetry references, and the attend-queue and setup spoke-path notes is replaced with anchored
  pointer records (pointer, as-of date, recheck trigger).

- work: every push a dispatched worker makes goes through `lane-push.sh --branch <name>` with the target's `merge.agent-identity` (else the session's login); the dispatch brief forbids a bare `git push`.

- work: the pre-push auto-merge disarm no longer says the merge lane re-arms; no lane arms auto-merge.
- work: the permission preflight no longer probes `git push`, which the lane never runs; it pushes only with `bash <plugin-root>/scripts/lane-push.sh …`, an interpreter-led call that the permission mode decides.

- Shared `lane-push.sh` synced where this plugin carries it (#7352); no other change to this plugin.

- **`/work-items:decompose` publishes a one-unit plan as one slice ([#6921](https://github.com/melodic-software/claude-code-plugins/issues/6921)).** A plan handed to a later session, an AFK lane or another person is still decomposed, as one slice that keeps Step 3's approval and carries the acceptance criteria and the quoted design part.

### Fixed

- **The shared `yaml-subset.awk` parser trims trailing blanks and strips trailing comments (a `#` after a space) in one pass**, where two regexes rescanned a long run of spaces from every start; a 200,000-space line now parses in well under a second with the same records.

- **The work-loop drain admits a labeled item only when the labeler holds write access.** A new tracker operation, `label-provenance <id> --label <name>...`, reads the latest `labeled` timeline event for each named label and that actor's repository permission; the admission gate runs it over the autonomous-eligible role label and the `work-class:` label and admits only when every labeler has `write`, `maintain` or `admin`. A triage or read labeler, a missing event, a failed or empty read, or an adapter without the operation (only GitHub has it) refuses the item for that cycle with a report line, and the run moves on. Before this, a triage-role user could label an item `agent-ready` plus a C1 or C2 work class and the scheduled drain dispatched it.
- **An `## Agent Brief` counts only from someone allowed to grant admission.** A comment brief counts only from the tracker seam's write identity or a user with `write`, `maintain` or `admin` (on GitHub, `author_association` `OWNER`, `MEMBER` or `COLLABORATOR` and then the collaborator-permission read); any other is background reading. `label-provenance` now reports each label's `at` and a `body_edit` read from GraphQL `lastEditedAt`, and returns `admitted: false` when the body was edited after the latest named label was applied or the edit time cannot be read, so a body brief rewritten after a maintainer labeled the item is refused until someone with write access applies the label again. `/work-items:work-loop` escalates such an item once (the human-gated label and a `kind=escalated` marker) instead of refusing it every cycle. Before this, any commenter could post a brief, and an item's author could rewrite a body brief after admission.
- `/work-items:work` no longer names `Summary` and `Test plan` as the PR body sections; its body-edit warning points at the sections `/source-control:pull-request create` wrote.
- **The shared `yaml-subset.awk` refuses a tab indent and an unquoted colon followed by a space in a value (`key: a: b`).** Both parsed before although a YAML loader rejects them; a file holding either now reads as a parse error, so quote a value that holds a colon followed by a space. A tab in a markdown fence's base indent is still accepted.

- The cloud-session GitHub note no longer says the proxy serves a pinned set of GraphQL operations;
  one pointer record in the GitHub adapter's "View item" section now owns that fact and every other
  site cites it.
- The permission preflight no longer calls Claude Code's default worktree placement a sibling
  layout.
- `preflight.sh` output changed: the uncovered-worktree-root gap now says every out-of-tree write
  will prompt (not that `acceptEdits` will), and the autonomous-mode and UNREAD LAYER headers no
  longer say main-checkout rules apply in every worktree since v2.1.211 unconditionally; they
  qualify it to where approvals save at the repository root.

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **The `/work-items:decompose` publish snippet and the `/work-items:track add` snippet run from a worktree-isolated session (#6929).** Both now pass the body through `--body-file` and spell the tracker path and labels out, one plain command per call, instead of a `$(git rev-parse --show-toplevel)` path fallback and a `"$(cat "$BODY_FILE")"` body, which worktree isolation refused.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [2.0.1] - 2026-10-11

### Fixed

- filter list reads in the provider and order work by created_at

  The tracker seam's list reads now count only matching items against
  limits.list_items_max, and work-loop orders admitted items without a
  GitHub-only flag.

  - Linear sends the state filter (and an optional label) in its GraphQL
    query, so a team with many closed issues lists its open ones complete.
  - list-items is a core verb, and list-items and list-frontier take
    --label. Adapters that declare features.list_items_label_filter (all
    five bundled ones) filter in the provider query; core keeps exact
    matches afterward either way.
  - Every normalized item carries created_at (UTC, or null). work-loop and
    work's oldest-first pick sort on it; a null timestamp sorts last, with
    item number as a fixed tie-break.
  - work-loop passes --scope to both snapshot reads as --label.

- report a labeled GitHub listing at the search cap as truncated

  gh serves a labeled issue list from the search API, which returns at most
  1000 results, so a labeled read reaching 1000 now reports truncated. Jira
  answers a whitespace label with an empty, complete listing instead of a
  usage error, and the adapter generator's list-items guidance names the
  state-in-query and created_at rules.

- The ship skill, tracker seam and GitHub adapter state that a cloud session behind the GitHub proxy is served no GraphQL, pointing at the upstream section instead of quoting retired wording.

## [2.0.0] - 2026-10-11

### Changed

- **Breaking:** a headless `work-loop` launch must carry `--drain` or the new `--standing` token; without one it stops with a message naming the relaunch tokens instead of running the standing default. Run config (`stop_mode`, `ordering`, `shard`, `scope`) now comes from the invocation line only and is recorded in the telemetry state block for the operator, never read back from it. The loop-lane convention's headless-config floor now states this rule, and the worker-lane launch lines in `prompts/loops/` carry `--standing` (#7142).
- The tracker seam's `list-items`, `list-sub-items` and `list-frontier` envelopes carry `truncated`, true when items past `limits.list_items_max` exist and were not returned. Every bundled adapter emits it, `list-frontier` passes it through, and the conformance suite checks it is a boolean (#7142).
- The Linear adapter reads its list ceiling from `limits.list_items_max` in `capabilities.json` instead of a second hard-coded copy (#7142).

### Fixed

- Tracker contract: "Degradation without `gh`" no longer names cloud sessions as a no-`gh` environment. It points at the upstream installed-tools and GitHub-proxy sections, and notes that GraphQL-backed `gh` calls fail there even with `gh` present.

- `work-loop` aborts a cycle with no state change when a snapshot read (the seam's `list-frontier --autonomous` and `list-items --state open`, which every bundled adapter serves) errors, is truncated, or returns nothing parseable, so an empty or partial read can no longer complete a drain or set `first_drain_complete`. A truncated read, which recurs every cycle on a backlog past `limits.list_items_max`, also raises the stall escalation in that cycle without waiting for the no-progress threshold, and a headless lane then stops with a message naming the adapter and its ceiling (#7142).
- `lane-telemetry-upsert.sh` compares the stored comment body with the body file after the write and exits 14 on a mismatch, so a write that left an earlier cycle's well-formed body in place no longer verifies (#7142).
- The Jira adapter's `list-items` no longer prints a partial envelope after a mid-walk failure (#7142).
- The Linear adapter's `list-items` asks each page for at most one issue past `limits.list_items_max` and stops at the first one past it, so a ceiling below, or not a multiple of, the page size can no longer return more than the ceiling with `truncated: false` (#7142).

- end the first-drain period only on a person-applied label

  work-loop's first-drain C3 gate lifted on first_drain_complete, a flag in
  the lane's own telemetry comment, so the lane could widen its own autonomy.
  The gate now lifts only when first-drain-ratified.sh finds the
  `loop-lane: first-drain-ratified` label on the lane's telemetry issue,
  where its last labeled or unlabeled event is an application by a User
  actor not acting through a GitHub App. A completed drain proposes instead:
  a kind=ratify-first-drain escalation on the telemetry issue, which
  attend-queue lists as a [ratify] row despite its lane-infrastructure
  exclusion. The reference names which durable-state fields may stay
  lane-writable and why.

- adopt only the write identity's telemetry comments

  lane-telemetry-upsert.sh now adopts only sentinel comments its write
  identity authored (the gh api user login, or `<slug>`[bot] via --app-slug,
  matching babysit-loop), checks a create's author, rejects dot-segment
  --repo values, and exits 15 when the identity is unresolved.

## [1.0.0] - 2026-10-11

### Changed

- **Breaking:** the inlined rate-limit floor makes pausing opt-in. A lane pauses at 95% only when its session environment sets `LOOP_LANE_RATE_LIMIT_PAUSE=1`. Without it, the lane keeps working at the same model, effort and review depth, and reports the window, its reset time and the options: continue, switch accounts, or opt in (#7118).

## [0.51.1] - 2026-10-11

### Changed

- `reference/standing-item-preconditions.md`: the `frontier-release-since-last-checked` precondition now defers the release class to the schedule row's `prompt`, and says the id keeps "frontier" only for history.

## [0.51.0] - 2026-10-11

### Added

- **The tracker adapter owns the text that links a change to its item and the branch item-ID grammar.** A new offline `change-link` verb, implemented by every bundled adapter (github, gitea, jira, linear, local-markdown), returns the closing line (`Closes #42`, `Closes ENG-123`, or `null` where a merge closes nothing, as on Jira), the non-closing line, and the token a branch name carries; each manifest declares its branch grammar as `change_link.branch_pattern`. `/work-items:track link` exposes it to other plugins, and `track start`, `track done` and `work` now read it instead of writing GitHub's `Closes #N` and numeric branch names.

- `/work-items:ship run #N` runs one container's ready items under its recorded execution shape, attended only: it claims them after the user approves the item list, hands them to `/implementation:implement-dispatch`'s item-list mode, and lands them one at a time, onto the integration branch as checkpoints or as per-item PRs. `ship` now routes and runs one container.

- `/work-items:track` gains read actions `view` (an item's title, state, labels and body), `changes` (the change requests the tracker links as closing an item) and `labels` (the live label set, or which named labels are missing), and a write action `edit` (title, body, labels, a blocked-by edge, or a comment). `list --parent` lists a container's children, and `add` takes `--label`, `--body-file`, `--parent` and `--blocked-by`. Other plugins call these instead of a tracker's commands (ADR 0060). The GitHub adapter reference gains "Edit title / body", "List labels" and "Linked changes".

### Changed

- The execution-shape reference replaces "one item in flight" with "many in flight, the runner lands one at a time": sessions working a shared branch directly still keep one item in flight, and a runner that is the only writer may keep many.

- Write "vertical slice" (or "item") for the work-item sense of slice in decompose, triage, ship, work and the seam and agent-brief references; "memory slice" and "topic slice" still name the per-topic folder.

## [0.50.1] - 2026-10-10

### Changed

- `/work-items:triage` `## Next` names `/session-flow:workflow` for a session unsure where it stands, and drops `/work-items:attend-queue` to stay within four bullets.

## [0.50.0] - 2026-10-10

### Added

- **Won't-do blockers.** The triage attention view has a fourth bucket, "blocked by won't-do": open items whose `blocked_by_wont_do_count` is above zero, whatever labels they carry, reported for the operator to drop the edge, re-scope, or close. The triage board accepts it as a `state`, and `/work-items:attend-queue` lists those items as report-only `[won't-do]` rows, taking `[intake]` from buckets 1-3 only.
- **Won't-do detection follows each tracker's own vocabulary, with no built-in list.** Jira: the optional team binding key `config.jira.resolutions` (`{"completed": [ids], "wont_do": [ids]}`) classifies resolution ids, so a renamed resolution keeps its class. Absent, detection is off and no lookup is made. Present, the adapter reads done blockers' resolutions in one extra search, counts a `wont_do` id as won't-do, and keeps a blocker with an unclassified id, a failed lookup, or a missing search result blocking, with a stderr warning. GitHub: the optional key `config.github.wont_do_labels` makes a closed blocker carrying a listed label (case-insensitive) won't-do whatever its close reason. `/work-items:setup apply` lists the Jira instance's resolutions or the repo's labels and writes the key only from the user's choice; `check` reports Jira resolutions the binding does not classify.

## [0.49.9] - 2026-10-07

### Changed

- The triage board treats `medium: hosted` as `artifact`: the view is never sent to a page host.
- Shared `view-runtime.js` synced: a page served top-level over `https:` keeps its save button.

## [0.49.8] - 2026-10-07

### Changed

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Verification records carry recheck triggers specific to each claim, and citations of retired code.claude.com pages or drifted claims point at the live sections.

## [0.49.7] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.49.6] - 2026-10-07

### Changed

- **Test suite only; nothing shipped changes.** The work-item-tracker test builds its tool-free PATH from per-file native symlinks of the entries that hold the tool, instead of linking every PATH entry and subdirectory into one dir.

## [0.49.5] - 2026-10-04

### Changed

- `work`'s dispatch brief names the repo's release record (a version bump plus CHANGELOG entry, or a changelog fragment where the repo uses them) instead of always a version bump.

## [0.49.4] - 2026-10-04

### Changed

- **work-loop and attend-queue inline rate-limits's updated operable floor.** The Account switch bullet no longer says a headless-only machine never refreshes the snapshot file; it says the file names an account only as of a session's last API response and a paused lane's Monitor ticks never write it. The rule is unchanged.

## [0.49.3] - 2026-10-04

### Changed

- **`work-loop` and `attend-queue` call `rate-limits.json` the snapshot file, not the tee file**, matching rate-limits's reader contract. The inlined floor's first bullet is now `Snapshot file (fixed path)`; the path and values are unchanged.

## [0.49.2] - 2026-10-04

### Added

- **`blocked_by_wont_do_count` on every normalized item.** It counts blockers closed as
  not planned or as a duplicate. A non-zero value means the item waits on work that will never
  finish and needs re-triage. Generated adapters emit it too.

### Fixed

- **A blocker closed as won't-do no longer unblocks its dependents.** `blocked_by_count` now
  also counts blockers closed as not planned or duplicate, so an unattended loop no longer
  picks work whose prerequisite was abandoned. The GitHub adapter reads each closed blocker's
  `stateReason` through `gh api graphql` (a `null` reason still resolves; a failed query keeps
  the blocker blocking); Linear unblocks only on the `completed` state type, and only while
  `done_state_types` lists it; local-markdown
  reads an optional `state_reason` frontmatter field. Jira and Gitea record no readable close
  reason, so they keep counting a closed blocker as resolved.
- **A fork's closing PR no longer parks an item as in flight.** The GitHub "Open linked PRs"
  reductions count only open PRs whose head branch lives in the item's own repository, so an
  outsider's `Closes #N` PR does not hold the item off the frontier for the stale window.

## [0.49.1] - 2026-10-04

### Changed

- `work-loop`'s `reference/paused-wait.md` no longer restates the lane pause floor as a bare `95`: the account-switch resume and re-latch steps point at the inlined floor's **Pause threshold (fixed)**, so a floor change cannot leave them stale.

## [0.49.0] - 2026-10-04

### Added

- **Decomposed slices carry their design excerpt, and a `design` investigation type exists ([#6278](https://github.com/melodic-software/claude-code-plugins/issues/6278)).** `/work-items:decompose` reads PLAN.md's `## Design` and quotes each slice's part of it in a `## Key interfaces` section. The slice body is now the agent-brief template laid out as sections, so the two slice shapes no longer differ. Design unknowns get `design` investigation tickets routed to `/planning:design`.

### Fixed

- **Decomposed slices and agent briefs carry the design's conventions followed.** Key interfaces now quote the conventions as ADR and rule names, never file paths, so a ticket agent gets the same guardrails a dispatched worker does.
- **The skill cheat sheet lists `/work-items:decompose` under the workflow ladder's Decompose stage.** Its `workflow-stage` metadata moves from `plan` to `decompose`.

## [0.48.9] - 2026-10-04

### Changed

- **Shared `prerequisites` checker copies synced ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)); no change to this plugin's behavior.**

## [0.48.8] - 2026-10-04

### Changed

- **`/work-items:attend-queue`'s description names triage as the owner of untriaged intake ([#6282](https://github.com/melodic-software/claude-code-plugins/issues/6282)).**
  It drives escalations to resolution and hands each untriaged intake row to `/work-items:triage`; it no longer claims to resolve intake itself.

## [0.48.7] - 2026-10-04

### Changed

- **The inlined loop-lane rate-limit floor pauses at 95%, not 90%.** The work loop and the attend-queue skill now pause when either window reports `used_percentage >= 95` and re-check an account switch against 95, matching rate-limits 0.14.0's reader contract.

## [0.48.6] - 2026-10-04

### Changed

- **`/work-items:triage` routes an undiagnosed bug to diagnosis ([#6279](https://github.com/melodic-software/claude-code-plugins/issues/6279)).** Step 3 separates a verified bug from a diagnosed one: an unknown root cause routes through `/debugging:debug` (or `/testing:diagnose` for a failing test) before any fix, and a report too unstructured to reproduce from is shaped with `/bugs:write` first. `## Next` gains the `/debugging:debug` route. The state machine and its exits are unchanged.

## [0.48.5] - 2026-10-04

### Changed

- The shipped recommendation-basis contract (`context/recommendation-basis.md`) follows the convention's 2.0.0 grounding bar: a design pattern is grounded in the canonical source that defines it, not in how popular it is; recency never discounts a canonical pattern definition; and a pattern found in a template, sample, or popular repository is checked against the principle it claims to serve.

## [0.48.4] - 2026-10-04

### Changed

- **Upstream plugin doc links repointed to the split `plugins/` pages ([#5962](https://github.com/melodic-software/claude-code-plugins/issues/5962)).** The README options block now links `plugins/cli-reference#plugin-install` for the `--config` flag, since the old `plugins-reference` page no longer carries that section, and `plugins/manifest-reference#user-configuration` for the `userConfig` schema.

## [0.48.3] - 2026-10-04

### Changed

- **`/work-items:work-loop`'s paused wait reflects the mod writer.** rate-limits's mod writes
  the snapshot in headless sessions too, so the Monitor armed on it wakes on the mod's writes under
  its machine-wide write floor; the scheduled wake still bounds how late an account switch is seen.

## [0.48.2] - 2026-10-04

### Changed

- Shared `view-runtime.js` synced ([#6173](https://github.com/melodic-software/claude-code-plugins/issues/6173)); no change to this plugin's own behavior.

## [0.48.1] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.48.0] - 2026-10-03

### Added

- **The bridge's checks are strict.** The view app matches keys and row ids in full (a trailing newline no
  longer passes), refuses a data dir not owned by the user or open to group or other, and skips a Python 2
  `python`. `build-board.mjs` exits 2 on a flag with no value, and the board procedure names its data dir.
- **The triage board can act on items through the session ([#5868](https://github.com/melodic-software/claude-code-plugins/issues/5868)).**
  The board gains an "Act on items" list: tick items, pick a destination, add a note, then send it to the
  session or copy it. `view-bridge/` carries the session-bridge view app: `view-bridge.sh ensure-running`
  serves the page that `build-board.mjs --connect <origin>` builds, the reader's picks reach the session as
  data through the watcher, and the session's replies show on the board. A page action never stands in
  for a tracker write's own confirmation. A board with no session says so and keeps its copy control.
  The server and its token end 600 seconds after the session's watcher last waited.
  Procedure: `skills/triage/context/board.md`.

### Changed

- The shared `lib/view-builder.mjs` (`--connect`) and `lib/view-runtime.js` (the session client) are
  regenerated. Python 3 is declared, and curl's entry names the board's watcher (`prerequisites.json`).

## [0.47.1] - 2026-10-03

### Changed

- `tests/no-hardcoded-priority-scheme.test.sh`, `tools/work-item-tracker/adapters/gitea/list-items.test.sh`, `tools/work-item-tracker/adapters/local-markdown/claim-integrity.test.sh`, `tools/work-item-tracker/adapters/local-markdown/list-sub-items.test.sh`, `tools/work-item-tracker/adapters/local-markdown/renew-lease.test.sh`, `tools/work-item-tracker/conformance/bindings/jira.test.sh`, `tools/work-item-tracker/conformance/bindings/local-markdown.test.sh`, and `tools/work-item-tracker/work-item-tracker.test.sh` declare the files they read without naming them in `# test-scope:` headers, so CI's test selection runs them when one of those files changes. Nothing the plugin runs changed.

## [0.47.0] - 2026-10-03

### Added

- **`/work-items:triage` builds a triage board page for the attention view.** In an interactive
  session, after the table, it groups the same items by state, blocker and label in collapsible
  sections with a filter box. The page is built only by `scripts/build-board.mjs` from a checked-in
  template and the items as escaped JSON data, so a hostile issue title renders as text. The
  `medium` key of the `rendered-views` cascade decides whether the page is built, written to a file,
  or published as an Artifact; the table stays the record.
- The plugin carries generated copies of `lib/view-builder.mjs`, `lib/view-runtime.js` and
  `lib/html-escape.mjs`.

## [0.46.1] - 2026-10-03

### Changed

- Shared `prerequisites.sh`, `prerequisites.ps1` synced ([#5843](https://github.com/melodic-software/claude-code-plugins/issues/5843)); no change to this plugin's own behavior.

## [0.46.0] - 2026-10-02

### Added

- `prerequisites.json`, declaring the external tools this plugin runs and what stops working
  without each, and the generated `lib/prerequisites.mjs` checker with its `.sh` and `.ps1`
  stubs that read it ([#5842](https://github.com/melodic-software/claude-code-plugins/issues/5842)).

## [0.45.4] - 2026-10-02

### Changed

- **`/work-items:work` pushes each review round once.** The orchestrator waits until every CI and
  reviewer check run on the head has finished, then hands every failing check and VALID finding
  to one fix worker that pushes once. The deferred-finding `## Related` body write lands before
  that push, or while no run is in flight, never as its own edit right after a push.

## [0.45.3] - 2026-10-03

### Changed

- Cross-plugin routing to plugins that now install disabled says "enabled" where it said "installed": an installed but disabled plugin exposes no skills ([#5934](https://github.com/melodic-software/claude-code-plugins/issues/5934)).

## [0.45.2] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.
- The `onboard-adapter` skill description no longer contains angle brackets: placeholders such as `<X>` are now uppercase words. The Agent Skills spec forbids XML tags in a description, and claude.ai strips them.

## [0.45.1] - 2026-10-02

### Changed

- **Where a small unrelated fix lands follows source-control's D4.6 scope test:** in the current
  change only when it is in a file the change already touches, otherwise its own small PR with no
  tracker item. `tracker-seam.md` "Default = fix, not file" carries a marked copy of the rule;
  `/work-items:work` and `dogfood-filing.md` point at it, and the `work` eval follows the new
  placement.

## [0.45.0] - 2026-10-02

### Added

- **`work-loop` state records the effort each cycle ran at.** The state block gains an `effort`
  field read from `CLAUDE_EFFORT` at each cycle start, or `"unset"`, so the level that ran sits
  beside the `--effort` the lane was launched with. The schema stays `@2`.

## [0.44.2] - 2026-10-02

### Changed

- **`/work-items:work`'s branch-owned fix worker lands on the strong tier, never below the original implementation.** The original can now be a Sonnet `scoped-implementer` phase, so "the same tier as the original" no longer named the fix worker's floor; it still dispatches as `implementation:implementer`.

## [0.44.1] - 2026-10-02

### Changed

- `userConfig` option titles and descriptions follow the plugin option naming convention
  (`docs/conventions/plugin-option-naming/`): sentence-case titles with units in parentheses,
  `lane_instance` titled "Lane instance ID", and descriptions of 300 characters or fewer in plain
  text. Detail cut from a description moved to the README's "Option details" subsection. Options
  are grouped by feature, with the work-loop keys together. No key was renamed.

## [0.44.0] - 2026-10-02

### Changed

- **BREAKING: the lane telemetry sentinel is `<!-- harness-ops:lane-telemetry marker=... -->`.**
  `lane-telemetry-upsert.sh` no longer finds a comment posted under the old `claude-ops:`
  sentinel and writes a new one; delete the old comment by hand.

## [0.43.8] - 2026-10-02

### Fixed

- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action and keeps alternatives inside brackets with an unspaced `|`.
- The `ship` `argument-hint` uses Claude Code's official bracket notation: it keeps alternatives
  inside brackets with an unspaced `|`.
- The `track` `argument-hint` uses Claude Code's official bracket notation: it lists the actions the
  skill accepts. The `track` arguments line now leads with the same hint and names `help` among the
  actions.

## [0.43.7] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.43.6] - 2026-10-01

### Changed

- Removed `reference/topic-docs.md` and its binding to the repository's topic-docs convention, which no longer exists. Plans, specs and findings live in the pull request body, the linked issue and the memory slice.

## [0.43.5] - 2026-10-01

### Fixed

- **The `list-sub-items` suite binds in a private directory.** It bound through a bare `mktemp`, so the tracker's overlay lookup read the shared `$TMPDIR/.work-item-tracker.local.json`, and a parallel run that touched that path made the suite fail intermittently. The binding now lives in a `mktemp -d` directory, and a case asserts it never sits directly in `$TMPDIR`.

## [0.43.4] - 2026-10-01

### Changed

- **The jira conformance binding suite no longer runs serially under `run-plugin-tests`.** Concurrent conformance runs no longer share an overlay file (0.39.59), so the suite is safe to run in parallel.

## [0.43.3] - 2026-09-30

### Fixed

- **`attend-queue`, `decompose`, `setup`, `triage`, `work` and `work-loop` spokes no longer cite bundled files through the literal plugin-root token.** The token is substituted in SKILL.md bodies, not in the `context/` and `reference/` files the model reads as plain bytes, so a command copied from one resolved to nothing. Links to `reference/*.md` are now relative to the spoke, and script and tool paths read `<plugin-root>/...`. `attend-queue`, `decompose`, `setup` and `work` gain a `## Spoke paths` section saying `<plugin-root>` is the plugin's root directory. `work-loop` is at the `SKILL.md` line cap, so its `telemetry-upsert.md` points at the script path `SKILL.md` already gives, resolved, instead of adding a section.

## [0.43.2] - 2026-09-30

### Changed

- Test-only: the suites remove their temporary directories on exit. No behavior change.

## [0.43.1] - 2026-09-30

### Fixed

- **`setup` description fits the 1024-codepoint Agent Skills maximum.** The description keeps its trigger phrases and the check and apply summary; the first-run and schedule-summary detail lives in the skill body. The skill leaves the description-cap baseline.

## [0.43.0] - 2026-09-29

### Changed

- **`work-loop` and `attend-queue` drop a latched pause on an account switch.** The inlined guard floor carries the new `Account switch` bullet. `work-loop` records the account of the snapshot that tripped the pause, not the account `.claude.json` names at pause entry, as the latched account beside `rate_limit_latch` and `paused_until`. It reads the account at pause entry and on each paused wake and Monitor tick, and on a change clears the latch when the new account is below the pause threshold, re-latches at or above it, and drops the latch and runs reactive-only when no fresh snapshot attributes the new account (`reference/paused-wait.md`). The account read falls back to `shasum -a 256` where `sha256sum` is absent and rejects a value that is not email-shaped, and the tee file is read once so the fingerprint and the windows come from the same snapshot. A fresh snapshot with one plausible window resumes when that window is below the threshold. Four evals cover a resume on a wake with a keep-latch on an unreadable state file, a switch found at pause entry, an unattributed trip that stays paused, and a switch with one plausible window. `attend-queue` keeps no durable state and holds the latched account in the session.
- **`work-loop`'s instance-collision block and its `instance:` cycle-report line moved, unchanged, from `SKILL.md` to `reference/telemetry-upsert.md`.** The floor sync pushed `SKILL.md` past the 500-line cap; `SKILL.md` keeps a pointer.

## [0.42.1] - 2026-09-29

### Changed

- **The work-loop recommends launching a background lane from inside an isolated linked worktree.** "Background-job launch mode" now says to `git worktree add` and run `claude --bg` from there, because a linked worktree outside `.claude/worktrees` keeps the lane's record write in place; the fallback wording for a non-isolated launch is kept
  ([#4598](https://github.com/melodic-software/claude-code-plugins/issues/4598)).

## [0.42.0] - 2026-09-29

### Added

- **The work-loop bounds its in-flight exclusion by PR age.** A candidate whose open closing PR is older than the new `work_loop_in_flight_stale_days` option (default 14) is no longer silently excluded: the lane escalates it with the `kind=escalated` marker naming the PR, its draft or ready state, and its age, and the cycle report lists it as `stale in flight`. Younger PRs stay excluded as before, and the escalation does not reset the no-progress streak
  ([#5326](https://github.com/melodic-software/claude-code-plugins/issues/5326)).

## [0.41.10] - 2026-09-29

### Fixed

- **`create-item` works on a GitHub CLI whose GraphQL calls are refused.** Below gh 2.94 it creates the item with `gh api repos/{owner}/{repo}/issues`, emits it from a REST read, and resolves the repo over REST. The `--type` fallback adds the mapped `type:` label only when the repo defines it and otherwise omits it with a stderr note. The GitHub adapter README's *Search items* operation has a REST form (a repo-scoped issues listing filtered client-side) for the `track add` duplicate pre-flight
  ([#5338](https://github.com/melodic-software/claude-code-plugins/issues/5338)).

## [0.41.9] - 2026-09-29

### Fixed

- **The onboard-adapter generator handles the seam's `release` verb.** It no longer refuses a spec that carries `release` or requires specs to omit it: `release` is in the generated verb set, the claim usage and parsing accept `--ttl-minutes`, and `features.leases` is required only when `release` is true. The bundled gitea and linear specs declare `release: false`, the generated `capabilities.test.sh` covers it, and a drift test pins the generator's verbs to the dispatcher's public verbs plus `list-items`
  ([#4690](https://github.com/melodic-software/claude-code-plugins/issues/4690),
  [#4609](https://github.com/melodic-software/claude-code-plugins/issues/4609)).
- **The work-loop cycle report says which closing PR holds an item in flight, and for how long.** The github adapter's open-linked-PRs query also emits each open closing PR as `{number, isDraft, createdAt}`, and the report line reads `in flight: #<item> (PR #<pr>, draft|ready, open <age>)`. The gate stays boolean. The skill states that the exclusion has no age bound
  ([#4610](https://github.com/melodic-software/claude-code-plugins/issues/4610)).

### Changed

- The work-loop background-job paragraph reports the `#4598` refusal as observed and conditional on the session not yet being isolated in a worktree, marks itself interim, and carries a verification record. `reference/escalation-marker.md` points at it, and its sections are back in writer/reader order
  ([#4598](https://github.com/melodic-software/claude-code-plugins/issues/4598)).
- `work_dispatch_concurrency_cap`, the README, and the `work` and `work-loop` skills say that `/implementation:implement-dispatch` owns the wave cap and names its `implement_dispatch_wave_cap` operator option in the precedence. The cap does not bind under worker authority, where rows in one worktree run one per wave, and changes behavior only under commit authority `orchestrator`, which `implement-dispatch` sets from the consuming plan; the composed-budget sentence in `work-loop` says the same
  ([#4262](https://github.com/melodic-software/claude-code-plugins/issues/4262)).
- The triage exits point at the lane-barred branch, and the `0.41.1` entry lists the trigger phrases and routing pointers that release dropped
  ([#4605](https://github.com/melodic-software/claude-code-plugins/issues/4605),
  [#4657](https://github.com/melodic-software/claude-code-plugins/issues/4657)).
- Argument hints on `decompose`, `triage`, `scan-todos`, `work`, and `attend-queue` are grammar-only, and each skill states its arguments once, in Variables
  ([#4051](https://github.com/melodic-software/claude-code-plugins/issues/4051)).
- Eight skills gain a one-line `## Next` section naming their successor.
- The `scan-todos` eval `work-flag-auto-selects-smallest-group` prompts `--work` as the skill defines it (auto-select the smallest group) instead of as a filing request
  ([#4070](https://github.com/melodic-software/claude-code-plugins/issues/4070)).

## [0.41.8] - 2026-09-28

### Fixed

- **The work-item-tracker suite's gh-free PATH keeps jq when jq is outside `/usr/bin`.** It links every directory on PATH (mise, Homebrew) except `gh`, not only `/usr/bin`, `/bin`, and `/usr/local/bin`. Test-only.

## [0.41.7] - 2026-09-28

### Changed

- **Argument hints** on `ship`, `track`, `work-loop` stay inside the 100-character house style
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)).
  Examples, defaults, and flag catalogs that exceeded the budget now live in the skill body.

## [0.41.6] - 2026-09-28

### Changed

- `context/recommendation-basis.md` names the full convention by its path in the marketplace
  repository instead of an org-specific URL.

## [0.41.5] - 2026-09-28

### Changed

- **`triage` defines a well-grounded RECOMMENDED answer** by the
  [recommendation-basis convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/conventions/recommendation-basis/README.md):
  the affected code and its consumers read, plus external research for a consequential item, with
  a `Basis:` on the line after the `Decision defaulted` comment's prefix line (the brief keeps its
  no-file-paths rule, and the prefix the babysit merge gate matches is unchanged). A consequential item whose basis is
  `judgment` routes to human-gated. `decompose` states a `Basis:` for each HITL/AFK call.
- **Ships `context/recommendation-basis.md`**, a byte-identical copy of the `discipline`
  recommendation-basis contract, since an installed plugin cannot read the repository's `docs/`.
  A withheld consequential answer gets no `Decision defaulted` comment and routes to human-gated;
  an unsettled HITL/AFK call becomes an investigation ticket.

## [0.41.4] - 2026-09-28

### Added

- **Eval floor:** `scan-todos` now ships three or more eval cases each ([#4070](https://github.com/melodic-software/claude-code-plugins/issues/4070)). The skill-authoring checklist's three-case advisory stays advisory; this is coverage, not a new gate.

## [0.41.2] - 2026-09-28

### Changed

- **work-loop: document background-job launch mode and the escalation record write ([#4598](https://github.com/melodic-software/claude-code-plugins/issues/4598)).** Step 5 names the harness block on the shared default-branch checkout, why `EnterWorktree` is forbidden, and that the tracker marker remains the escalation of record when the Write tool is refused. Loop-lane convention §2 and `escalation-marker.md` carry the same guidance.

## [0.41.1] - 2026-09-28

### Changed

- Trimmed the nine model-invocable skill descriptions to 500 characters or fewer each, keeping
  most trigger phrases and routing pointers (#4657). `onboard-adapter` dropped "use
  Gitea/Redmine/YouTrack/Azure DevOps/Phabricator with work-items", "the seam has no adapter for
  my provider", and its two skip clauses; `attend-queue` dropped "attend queue"; the sibling-skill
  lists in `decompose`, `triage`, `track`, `work`, and the `scan-todos` hygiene-gate guidance were
  removed. The plugin's listing-budget
  aggregate (`check-listing-budget.sh plugins/work-items/skills`) drops from 7,651 to 4,212
  characters, and the fleet aggregate from 149,643 to 146,204. `decompose` no longer breaches
  the 1,024-codepoint cap, so its row leaves `scripts/skill-description-cap-baseline.txt`.
  `setup` is `disable-model-invocation: true`, is never listed, and is unchanged.

## [0.41.0] - 2026-09-27

### Added

- Tracker seam `release <id> --lease-comment-id <n>` verb. It ends the caller's own live lease
  early by setting `superseded_at`. It acts only on the item's active lease, held by the
  authenticated login, and refuses anything else with exit `7`. An already-superseded or expired
  lease is a no-op (`released: false`). Assignees are left alone. The GitHub adapter implements
  it. The linear, local-markdown, gitea, and jira manifests declare it `false` (exit `6`), and a
  manifest with no `release` key degrades the same way (#4609).
- Conformance and GitHub lease-coordination cases for `release`, including attended claim, flip,
  release, and then a same-login claim that succeeds where it previously backed off.

### Changed

- `attend-queue` releases the row's lease right after the flip and the `@me` clear (and after a
  human-gated disposition), so worker lanes running as the same login can claim a just-flipped
  item at once instead of waiting out the 24-hour TTL.

### Fixed

- `claim` usage (dispatcher, `CONTRACT.md`, and the github, linear, and local-markdown adapters)
  now lists `--ttl-minutes` and states that it adds to `--ttl-hours`; a sub-hour lease is
  `--ttl-hours 0 --ttl-minutes <n>`.

## [0.40.32] - 2026-09-27

### Changed

- The `work_dispatch_concurrency_cap` description, the README, and `work` name what the cap bounds:
  the worker rows of one plan phase that `/implementation:implement-dispatch` runs at once, one
  dispatch wave, in place of "concurrent dispatch waves". Rows that share a worktree under the
  default `worker` commit authority still run one at a time, per implementation 0.19.1 (#4262).

## [0.40.31] - 2026-09-27

### Fixed

- `triage` no longer gives a lane that may not write `work-class:` labels two contradictory
  instructions. For a delegable or decision-defaulted outcome, such a lane now applies
  `status:ready` and the human-gated role label and posts a `kind=escalated` marker comment with
  a `Proposed work class:` line. It never applies `agent-ready` without a class, and it never
  leaves the item at `status:ready` with no role label, which no queue lists (#4605).
- `attend-queue` resolves such a row with one stamp-then-flip edit: the operator confirms the
  class, and that edit applies the `work-class:` label and the autonomous-eligible role and
  removes the human-gated role. When the session may not write class labels either, it hands the
  operator the edit to paste. An item with no class never takes the plain flip.
- `escalation-marker.md` documents the optional `Proposed work class:` body line (no new `kind`),
  and `work-loop`'s intake sweep gives this marker the same escalation-record write as
  `routed-advisory`.

## [0.40.30] - 2026-09-27

### Fixed

- `work-loop`'s admission gate now drops a frontier candidate that already has an open closing PR
  (drafts included) before classifying it, using `/work-items:work`'s in-flight exclusion rule and
  the adapter's "Open linked PRs" operation. Such an item is no longer ratify-queued, escalated,
  or dispatched, its labels are left alone, and the cycle report lists it as in flight. A failed
  check excludes the item for that cycle (#4610).

## [0.40.29] - 2026-09-27

### Fixed

- `decompose` routes `prototype` investigation tickets to `/prototype:pressure-test` (feasibility, logic) or `/prototype:explore-directions` (design feel) instead of the bare `/prototype` plugin token (#4119).

## [0.40.28] - 2026-09-26

### Changed

- `work`'s fix worker turns auto-merge off (`gh pr merge <N> --disable-auto`) immediately before and
  again right after a fix or rebase pushes to an open PR that has it armed, so the new head cannot
  merge before the AI reviews re-run. It never re-arms; that stays with the merge lane.

## [0.40.27] - 2026-09-26

### Changed

- Filing rule: a small or medium finding is fixed in the current PR as its own commit, even when unrelated to the task. Only a structural finding (needs its own planning pass) or an urgent, real problem that cannot land in the PR is filed as an issue. Applies to `/work-items:work`'s post-green review pass, the shared self-observation filing contract, and the tracker seam's "Default = fix, not file" rule.
- `/work-items:attend-queue` points the operator to the loop-lane convention's "Operator steering through GitHub state" section for skipping an issue, holding a PR, and pausing or stopping a lane.
- A finding blocked on research the lane is not positioned to do is also filed, alongside structural and urgent-real findings.

## [0.40.26] - 2026-09-25

### Changed

- Prompt audit for Claude Fable 5.1 and Opus 5.5: removed dated prompt patterns (history narration, migration-relative phrasing, stale references, stacked emphasis) from model-read reference text. Behavior and contracts are unchanged.
- Comment-only pass with /code-tidying:dissolve-comments: restating comments, history narration and ticket back-references removed from scripts and tests, over-budget rationale shortened. Every edit is certified comment-only by a token-level proof, so behavior is unchanged; the removed text is recorded in the commit bodies.

## [0.40.25] - 2026-09-23

### Changed

- `work-loop` drain reports lead with the items escalated to a human, then the items closed and
  PR'd.

## [0.40.24] - 2026-09-22

### Changed

- Filing applies the bare `needs-triage` floor and no priority when a priority is not given. An `--agent-ready` filing does not take the floor.

## [0.40.23] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.40.22]

### Changed

- The tracker test library gains assert_succeeds, assert_fails and a shared blocking-network shim writer, and fifteen suites plus the common test template collapse their if-then-fail-else-pass blocks onto them; generate-adapter.test.sh hoists its duplicated generation prologue. Every suite's output and exit code are byte-identical, and the templates still render with the same divergence set as before.

## [0.40.21]

### Changed

- The github edge verbs parse and validate their arguments through one wit_parse_edge_args helper, generate-adapter merges its two identical parse arms, the linear scope parser drops a write-only variable, and the two jira verb suites share a mock helper like the gitea and linear suites. Adapter output, usage text and exit codes are unchanged, and the templates still render byte-identically.

## [0.40.20]

### Changed

- The work preflight script accepts a verified main worktree through one helper and drops two mirror variables, the tracker test library reuses its pass helper in the contains assertions, and two suites fold a chained exclusion and drop needless subshells, with byte-identical output.

## [0.40.19]

### Changed

- The onboard-adapter generator emits its per-verb option-parsing arms through one helper instead of seven near-identical heredocs, drops a render key no template references, and tidies its templates and test suite, with byte-identical generated adapters.

## [0.40.18]

### Changed

- The lane-telemetry-upsert script normalizes equals-form options in one case arm, tests the sentinel prefix with a glob, and computes its sorted comment ids once; the capability-tier backfill drops a dead array guard and its legacy signal library drops a subsumed regex alternative.

## [0.40.17]

### Changed

- The work-item-tracker conformance suite loops its three label-creation calls, writes the schema-skew manifest through one helper, and generates its marker bindings from a shared writer, with byte-identical files and argv.

## [0.40.16]

### Changed

- Normalize the storage guard spelling and drop dead cleanup, a single-use helper and a redundant path re-canonicalisation in the local-markdown adapter suites (behavior unchanged).

## [0.40.15]

### Changed

- Collapse the schema and variable error lists in the linear schema validator and merge the two field-extraction sed passes in its fidelity check (behavior unchanged).

## [0.40.14]

### Changed

- Hoist the lease-comment loop locals, collapse the reclaim activity guard and share the issue seed and lease node builders across the linear adapter suites (behavior unchanged).

## [0.40.13]

### Changed

- github adapter: common.sh gains wit_patch_lease_comment, the one lease-comment PATCH shape reclaim.sh and renew-lease.sh spelled three times; claim.sh reads the winning comment id only once; two suites read fixture files without a cat fork; list-sub-items.test.sh writes its gh stub through one helper. Same requests, same output.

## [0.40.12]

### Changed

- gitea adapter: create-item.sh reads the repo-label page length with the same failure fallback its sibling reads use, mock.sh drops two single-use intermediates in its curl stand-in, and list-items.test.sh corrects a comment about the seeded total-count header. Same requests, same output.

## [0.40.11]

### Changed

- jira adapter: get-item.test.sh writes its mock curl and binding fixtures inline instead of through single-call helpers, list-items.test.sh routes two config cases through its existing rc_for_jira helper and drops a redundant cleanup, and two header comments drop stale narration. Same cases, same output.

## [0.40.10]

### Changed

- work-item-tracker lib: frontier.sh builds its floor label array with one jq invocation, lease.sh prints its TTL through printf, binding.sh declares its locals in one place, and the binding, frontier, lease and gh-version suites share their overlay, frontier-id and liveness assertions with one exit trap covering both temp dirs. Same cases, same output.

## [0.40.9]

### Changed

- **`decompose` and `triage` drop their `## Purpose` sections.** Each restated the skill's own frontmatter `description`, which is already in context when the skill runs: `decompose`'s Purpose was a strict substring of the description's capability sentence, and `triage`'s repeated it word for word apart from bold markup. Nothing either section carried is lost, and no step, label, or seam verb changed.

## [0.40.8]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.40.7]

### Changed

- **Options reference drops its em dashes.** The generated How-to-set-these block is rewritten by `scripts/sync-plugin-options-docs.py`, which is the fix site: its output is regenerated, never hand-edited. The block no longer needs the ignore marker that exempted it from the repository's em-dash gate, so that marker is gone as well.

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and
  defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's
  em-dash gate reads.
- **Every markdown surface in the plugin passes `/ai-slop:audit`.** Em dashes in the plugin's
  own prose (the README, this changelog, the references, every skill body and its actions,
  contexts, and references, the templates, the tracker contract, and the adapter READMEs) are
  rewritten as a comma, a period, a colon, or a restructured sentence; headings that carried
  one take the colon form, and every link or quoted reference to a renamed heading follows.
  Reflexive `load-bearing` and `seam` become the concrete word each stood for; the
  work-item-tracker seam the contract defines keeps its name. One quoted autonomy
  admission-policy sentence keeps its em dash inside an ignore marker. No verb, state, label,
  or exit code changed. The purge gate now defends the whole plugin tree.
- **Changelog, in-place wording corrections to released entries:** the same em-dash and jargon
  rewrite was applied inside `[0.40.1]`, `[0.39.62]`, `[0.39.61]`, `[0.39.60]`, `[0.39.58]`,
  `[0.39.35]`, `[0.39.21]`, `[0.39.20]`, `[0.39.19]`, `[0.39.17]`, `[0.39.16]`, `[0.39.10]`,
  `[0.39.9]`, `[0.39.7]`, `[0.39.6]`, `[0.39.5]`, `[0.39.4]`, `[0.39.3]`, `[0.39.2]`,
  `[0.39.1]`, `[0.39.0]`, `[0.38.0]`, `[0.37.0]`, `[0.36.3]`, `[0.36.2]`, `[0.36.1]`,
  `[0.36.0]`, `[0.35.31]`, `[0.35.30]`, `[0.35.26]`, `[0.35.25]`, `[0.35.23]`, `[0.35.21]`,
  `[0.35.20]`, `[0.35.19]`, `[0.35.17]`, `[0.35.16]`, `[0.35.13]`, `[0.35.12]`, `[0.35.7]`,
  `[0.35.5]`, `[0.35.3]`, `[0.35.2]`, `[0.35.1]`, `[0.35.0]`, `[0.34.3]`, `[0.34.2]`,
  `[0.33.0]`, `[0.32.0]`, `[0.31.3]`, `[0.31.2]`, `[0.31.1]`, `[0.31.0]`, `[0.30.3]`,
  `[0.30.2]`, `[0.30.1]`, `[0.30.0]`, `[0.29.0]`, `[0.28.0]`, `[0.27.0]`, `[0.26.1]`,
  `[0.26.0]`, `[0.25.4]`, `[0.25.3]`, `[0.25.2]`, `[0.25.1]`, `[0.25.0]`, `[0.24.7]`,
  `[0.24.6]`, `[0.24.5]`, `[0.24.3]`, `[0.24.2]`, `[0.24.0]`, `[0.23.0]`, `[0.22.1]`,
  `[0.22.0]`, `[0.21.4]`, `[0.21.3]`, `[0.21.2]`, `[0.21.1]`, `[0.21.0]`, `[0.20.0]`,
  `[0.19.0]`, `[0.18.2]`, `[0.18.1]`, `[0.18.0]`, `[0.17.1]`, `[0.17.0]`, `[0.16.1]`,
  `[0.16.0]`, `[0.15.0]`, `[0.14.4]`, `[0.14.3]`, `[0.14.2]`, `[0.14.1]`, `[0.14.0]`,
  `[0.13.1]`, `[0.13.0]`, `[0.12.3]`, `[0.12.0]`, `[0.11.0]`, `[0.10.0]`, `[0.9.0]`,
  `[0.8.0]`, `[0.7.0]`, `[0.6.0]`, `[0.5.0]`, `[0.3.0]`, `[0.2.0]`, and `[0.1.0]`. Wording
  only; every entry's facts are unchanged.

## [0.40.6]

### Fixed

- `skills/work-loop/CLAUDE.md` shim added beside the skill's contributor `AGENTS.md`, so the conventions load when Claude reads the skill (Claude Code reads `CLAUDE.md`, not `AGENTS.md`).

## [0.40.5]

### Added

- **`triage`**: a `## Next` section naming the skill that normally runs after this one, in
  the mention-only shape the skill-body rule describes.

## [0.40.4]

### Changed

- Dated the six harness and gh claims, with the permission-preflight reference owning the classifier record and the other sites pointing at it (prompt-audit follow-up F6)
- **onboard-adapter:** the generated capabilities suite drops the CR a Windows jq appends to each verb name, so its manifest-versus-filesystem check inspects the adapter instead of passing on ten lookups that missed; the vendored gitea and linear copies take the same fix (prompt-audit follow-up F10)

## [0.40.3]

### Changed

- work-loop, attend-queue: the lane-telemetry upsert moved out of the transcribed shell block in both `reference/telemetry-upsert.md` files into `scripts/lane-telemetry-upsert.sh`, which takes lane, instance, repo, issue, and body-file arguments and gives every refusal branch its own non-zero exit code; the references now state the contract and invoke the script (prompt-audit follow-up F11)
- work-loop: eval case 6 asserts the instance is passed to the upsert script rather than hand-validated (prompt-audit follow-up F11)
- work-loop, attend-queue: both SKILL.md bodies name the upsert script and describe what the reference now owns; the shared-tracker note says the `gh` call comes from this plugin's own script instead of an inlined block (prompt-audit follow-up F11)

## [0.40.2]

### Changed

- **gitea adapter, `list-items`:** pages and normalized items now travel through temp files and
  one final `jq` pass instead of re-serializing the whole accumulated array through `jq` once per
  page and once per item, so a large repository walks in linear rather than quadratic time, and
  no page-sized or list-sized payload is fed to `jq` as a here-string (the form that hangs Git
  Bash at 65536 bytes). The per-item cost is now the dependency request plus one `jq` (the
  dependency count helper's two `jq` calls are fused into one), down from that request plus five.
  The envelope is unchanged for every row with a canonical JSON integer `number`; a row whose
  `number` is not a canonical integer (not all digits, or a leading-zero digit string such as
  `"007"`, which is invalid as a JSON number literal) is now refused before any dependency
  request, with exit 1 and no envelope. Pinned by its own cases in `list-items.test.sh`.
- **gitea adapter, paging ceiling:** `WIT_GITEA_LIST_ITEMS_MAX` is read from
  `limits.list_items_max` in `capabilities.json` at load time, the way the github, jira and
  local-markdown adapters already read theirs, instead of being a second hardcoded copy of the
  manifest value; every walk that used the constant (list-items, the per-item dependency count,
  create-item's repository and organization label walks) follows the manifest. A manifest whose
  value is not a positive integer fails at load with exit 3 rather than running an unbounded walk.
- **gitea adapter tests:** the "a clamped walk still reaches the declared ceiling" case runs
  against a fixture copy of the adapter whose manifest declares a ceiling of 40 (two pages and 50
  dependency requests instead of 21 and 1,050) and asserts ceiling-relative, reading the ceiling
  back from that manifest. New cases pin manifest/code agreement and the null-ceiling refusal
  (`common.test.sh`), the per-item blocker-count join across pages, and a per-item `jq` spawn
  budget (`list-items.test.sh`). `mock.sh` gains `gitea_fixture_adapter`.

## [0.40.1]

### Fixed

- **`list-frontier --autonomous` no longer surfaces items whose work class is a
  human floor.** `work-class: structural` (C4) and `work-class: untrusted-provenance`
  (C5) are human-gated regardless of any other signal, per the admission-gate
  table that binds whether or not the `autonomy` plugin is installed. But the
  frontier filter only excluded the `human-gated` role label, so such an item
  stayed frontier-available. Each lane instance in turn claimed it, hit the
  fail-closed admission gate, escalated, and released it: a burned worker every
  pass, with the item never moving. An item carrying BOTH the autonomous-eligible
  role label and a floor class is self-contradictory, and the frontier now
  resolves that against the floor. The exclusion is autonomous-only, so
  `list-frontier` without `--autonomous` still returns the item rather than it
  vanishing from every derived view; keeping it in the attended lane's attention
  view is the human-gated role label's job, which is what the routing fix below
  preserves. C3 `scoped` is deliberately not floored here: its disposition
  turns on bug-fix-vs-feature shape and first-drain ratification, which no label
  carries and the work-loop admission gate owns. Floor strings live in
  `lib/labels.sh` as the one definition source; unlike the canonical roles and
  the container marker they are fixed, because the work-class axis has no
  binding key to remap. Four new `lib/frontier.test.sh` cases cover the floor
  under `--autonomous`, its absence on the attended frontier, C3 survival, and
  exact-match (not substring) label comparison.
- **Resolving a C4/C5 escalation no longer strands the item between both lanes.**
  `/work-items:attend-queue`'s "Flip to agent-ready" transition removed the
  human-gated role label unconditionally once an answer landed. With the floor
  above in place that made a floor-class item reachable by nobody: the autonomous
  frontier drops it on the work class, and the attended attention view keys on the
  human-gated role label plus a machine-marked comment rather than on the frontier,
  so removing the label deleted its last row condition. The transition now reads
  the item's `work-class:` label first and resolves a floor-class row one of two
  ways: reclassify to an autonomously dispatchable class in the **same edit** as
  the role-label flip (recording the reclassification and its reason), or leave
  the human-gated role label in place and record the completion route, so the row
  keeps listing until the item is executed attended, reclassified, or closed. A
  floor-class item never leaves the attended lane carrying the autonomous-eligible
  role label alone. `tests/floor-class-stays-routable.test.sh` pins the transition:
  it extracts the flip bullet from the shipped skill and fails when that region
  stops naming both floor classes and offering the reclassify branch, with
  synthetic fixtures (the exact pre-fix wording, a one-class transition, and floor
  classes named outside the transition) proving the detector discriminates.

### Changed

- **Triage may no longer pair the autonomous-eligible role label with a C4/C5
  work class.** `skills/triage/context/apply-outcome.md` listed all five classes
  as valid partners for `agent-ready`, which is what produced the contradictory
  items above; the hard pairing rule now admits C1–C3 only and routes a C4/C5
  outcome to the human-gated role label. `reference/work-class-labels.md` gains
  the invariant, its enforcement points, and the remediation for items already
  carrying the pair; `tools/work-item-tracker/CONTRACT.md` records the new
  `list-frontier` filter term.

## [0.40.0]

### Added

- **`decompose`:** the spec container's body inlines the design artifacts the design behind the
  plan produced. Each is emitted as a fenced block copied verbatim from the artifact, followed by
  a one-line provenance note naming the producing design scope and the dialect. The container is
  the join, not a slice: one design session stands one-to-one with one container, whereas a
  vertical slice crosses layers by construction and carries no scope, so an artifact matched every
  slice or none. Slice bodies are unchanged and keep only their existing pressure-test carve-out.
- **`decompose`:** the artifact is matched by frontmatter carrying both `scope` (`data`,
  `integration`, `system`) and `dialect` (`mermaid`, `dbml`, `openapi-3.1`, `likec4`,
  `c4-plantuml`), read from the `design/` subdirectory of the same topic slice and tier the source
  document was read from. Every match is inlined, filename-ordered: an `integration` design labels
  two artifacts and both are carried. A source with no topic slice (an item number or the
  conversation) has no lookup. Existence of the artifact is the whole trigger, so no flag, lever,
  or convention key is added, and a container whose design produced none is unchanged in shape.
- **`decompose`:** only the artifact's fenced block travels, never its frontmatter and never the
  prose that follows it. The note names the dialect as the frontmatter spells it rather than the
  fence tag (`openapi-3.1`, not `yaml`), because only mermaid renders as a diagram in the bundled
  providers and a reader of the rest needs to know what the fence holds. No file path appears in
  any emitted body: the contract slice holding the artifact is pruned before merge, so a pointer
  would dangle by construction.
- **`decompose`:** `container-lifecycle.md`'s Body bullet now states these blocks as an explicit
  exception to its own no-inflation rule, alongside the `## Testing decisions` section and the
  execution-shape line, so the rule enumerates what is admitted rather than contradicting the
  addition.

## [0.39.67]

### Fixed

- work-item-tracker GitHub adapter: `list-sub-items` scopes sub-issues to the parent's own repo
  by the node's `url` rather than `repository.nameWithOwner`. `gh issue view --json subIssues`
  projects each node down to `id`, `number`, `title`, `url`, `state` and drops the `repository`
  object, so the old predicate matched no node and every container enumerated as childless,
  which also blinded `list-frontier --parent` and container rollup. A node that does carry
  `repository.nameWithOwner` still filters on it. A node attributable to neither field is still
  dropped, but the verb now names it on stderr, so a further narrowing of gh's projection shows
  up as a message rather than as another silently empty list; a node in a different repo stays a
  silent drop, since that is the documented cross-repo truncation. The adapter README records the
  projection and the gh version the fix was checked against.
- work-item-tracker GitHub adapter: the `list-sub-items` same-repo test folds case on both sides.
  GitHub owner and repo names are case-insensitive and the id grammar accepts any case, so an id
  written `github:acme/widgets#99` read every child of a repo the API spells `Acme/Widgets` as
  foreign and returned an empty list with no signal, reaching the same blindness as the bug above by
  a different route. Folding widens the match on case alone: a genuinely cross-repo node still
  drops, and an unattributable node still warns on stderr.

## [0.39.66]

### Changed

- **`track`, `triage`, `decompose`, `attend-queue`:** the five places these skills compose prose a
  person reads in a tracker (the `add` body, the `done` closing comment, a triage outcome comment,
  a decompose slice body, and the attend-queue answer-back) now point at `/writing:be-concise`,
  presence-gated with a stated fallback. Additions only; no template or required section changed.

## [0.39.65]

### Changed

- `preflight.sh` and `preflight.test.sh` write their Windows path examples with a `<drive>`
  placeholder, which keeps the case contrast the case-folding comment is about while the org
  machine-specific-path detector stops reading the examples as leaked checkout paths.

## [0.39.64]

### Changed

- work-loop, attend-queue: the inlined rate-limits "Operable floor" block states that the tee file carries an `account.email` field when the writer could attribute the observation, replacing the claim that it carries no account-identifier field; synced from the reader contract that owns the block, with `scripts/check-loop-lane-floor-drift.sh` holding all six copies equal

## [0.39.63]

### Changed

- attend-queue: removed the issue numbers from the telemetry-upsert prose; the body gate and read-back are stated as rules
- decompose: role labels default without a warning and stop on a malformed value; dropped the roadmap wrapper on the integration-branch fallback and the unnamed "upstream analog" sentence; rewrote the description's trigger list as intent categories
- onboard-adapter: stated the per-instance-facts rule directly instead of narrating how the jira adapter was built
- setup: removed ADR and issue numbers, the "stays bespoke" justification, the step count, and "as before"; the boundary list and providers reference now name all five bundled adapters
- ship: rewrote the description's trigger list as intent categories
- track: role labels default without a warning at every action entry; stats defers the aggregation limit to the adapter README; dropped the retired label-protocol and label-reconciliation references, the hardcoded group and verb counts, the maintainer aside in recheck, and the section number into pull-request; rewrote the description's trigger list as intent categories
- triage: corrected the renamed `re-anchor` plugin to `discipline`; removed issue numbers and the migration-relative lane-config wording
- work: removed issue numbers and the classifier-denial incident narrative; deleted the compatibility passage for an old implementation version; stated the claim-before-dispatch invariant once; dropped the roadmap and "no longer" phrasing; the workflow requirement is a plain statement; rewrote the description's trigger list as intent categories
- work-loop: removed issue numbers; restored "Report and pace" as its own cycle step; the claim-before-dispatch gotcha is one sentence; moved the maintainer-only C3 gate check into a new `skills/work-loop/AGENTS.md`
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1 (docs/specs/prompt-audit-skills-2026-09.md).

## [0.39.62]

### Changed

- **`schema-check/fidelity.sh` merges its three-stage sed extraction into one
  script.** The `WIT_LINEAR_ISSUE_FIELDS` block was extracted through a range
  match piped into two more `sed` processes; one script now carries all three
  commands, dropping two spawns. Exact for every input, not just the real one:
  `sed` applies a script's commands in order per line and none of these adds or
  removes a line, so the `1` and `$` addresses still select the same lines.
  A tighter form that anchored the prefix strip to line 1 was written first and
  then **withdrawn**, because it diverges from the original if a line inside the
  block also begins with that prefix. Unreachable in the real file, but
  refutable, and this file has no covering suite, so the stricter form won.
- **The local-markdown adapter takes the house shfmt layout.** Layout only, in
  two files: a trailing backslash continuation becomes a trailing `||`, and a
  one-line `cleanup()` body becomes multi-line. Worth noting for a future reader
  that `git diff -w` does NOT come back empty on this change, because the
  formatter moves tokens across line boundaries and that reads as content;
  the local-markdown conformance binding, which is the one binding that runs
  without live credentials, passes 81 cases 0 failed.
- **The gitea adapter's `create-item` suite folds a duplicated org-label
  fixture.** Two cases built the same fixture inline; it is declared once now.
  Test-side only: no adapter source changed, and all six gitea suites still pass.
- **Three shell surfaces drop a duplicated branch or a redundant subshell.**
  `evaluate-schedule-precondition.sh` reads its four fields with `jq <<<"$row"`
  instead of `printf '%s' "$row" | jq`, one process each instead of two.
  `generate-adapter.sh` hoists the sample-host default into one variable so the
  two arms select the default rather than duplicating the whole `jq` call.
  `preflight.sh` hoists a coverage-label default the same way.
  The comment in `evaluate-schedule-precondition.sh` recording that emitting
  jq's output directly would pass newlines through, measured over 7 prompt
  shapes with 2 diverging, is kept: that `printf '%s\n' "$( ... )"` wrapper is
  necessary and was not touched.
  Nothing here uses a bash 4 construct. That is deliberate: an earlier sweep in
  this repo replaced `tr '[:lower:]' '[:upper:]'` with `${VAR^^}` in
  `generate-adapter.sh` and had to be reverted, because the case-folding
  expansions are fatal on stock macOS bash 3.2 and `check-shell-portability.sh`
  reasons about GNU-vs-BSD userland rather than bash version, so no gate here
  catches it. None of the six `.tmpl` generator templates was touched either.

- **`lib/binding.sh` resolves the container-label default the way its own sibling
  does.** `wit_read_binding` spelled the absent-or-empty fallback as
  `[[ -n "$container" ]] || container="$WIT_DEFAULT_CONTAINER_LABEL"`, two lines
  below the comment that says the resolution is the same one `wit_role_label`
  performs. `wit_role_label` writes it as `${configured:-$3}`, and this site now
  writes `${container:-$WIT_DEFAULT_CONTAINER_LABEL}`. Both forms fall back on
  absent and on configured-empty alike, which is the distinction the comment
  exists to protect, since jq's `//` would not.

  Checked, not assumed: 918 differential cases over the pre-edit and post-edit
  bindings, 0 mismatches, and two negative controls that mismatched 45 and 861
  cases, which is what establishes that both branches of the changed line are
  actually driven by the corpus rather than one of them being dead.
- **`lib/verb-test-helpers.sh`: `assert_usage_error` declares its locals once.**
  It opened `local script="$1"`, then `shift`, then `local name rc`; the three now
  share one prologue in the shape `assert_help` uses directly above it, with the
  `shift` after it. 260 differential cases, 0 mismatches, two negative controls.

## [0.39.61]

### Fixed

- **`onboard-adapter/generate-adapter.sh` was simplified onto a bash 4.0+ expansion.**
  An earlier commit on this branch replaced `tr '[:lower:]' '[:upper:]'` with
  `${PROVIDER_FUNC^^}`. The case-folding expansions are bash 4.0+, this script
  carries no version gate to keep one behind, and its shebang is `/usr/bin/env bash`,
  so on a stock macOS, where that resolves to the system bash 3.2, `^^` is a fatal
  expansion error and every valid spec aborts before an adapter is written. Reverted
  to the `tr` form, which is what shipped. The rule is not new:
  `scripts/check-drive-root-litter.sh` states it and gates its own `${var,,}` folds
  behind a Windows host check for exactly this reason. Reported by an automated
  reviewer on #3710; the code is now byte-identical to what it replaced, with a
  comment naming the constraint so a later tidy does not re-apply it.

### Known issues

- **`scripts/check-shell-portability.sh` does not flag the case-folding expansions.**
  The gate's vocabulary is GNU-vs-BSD *userland* (grep/sed/date/stat/mktemp/sort),
  not bash *version*, so `${var^^}` and `${var,,}` pass it. That is why the change
  above went green through every lane. Widening the gate is a change to the gate's
  contract rather than a fix to this plugin, so it is recorded here rather than made
  here.

## [0.39.60]

### Fixed

- **`local-markdown/renew-lease.sh` reported a renewal it had not persisted.**
  When the store rewrite could not run, `mktemp` failure left the temp path empty,
  the redirect failed, `&&` short-circuited past the move, and the script's status
  came from the trailing `jq`. Reproduced with a failing `mktemp`: **exit 0**, a
  `renewed_at` on stdout, and a store still holding the older timestamp. It now
  exits 1, which `CONTRACT.md` defines as internal/unexpected and which `claim.sh`
  already used for this same class. The conformance suite is byte-identical at 81
  cases, so this is a move toward the contract, not away from it.
- **`local-markdown/renew-lease.test.sh` had an assertion comparing two empty
  greps.** It derived the item path from the outer store variable; when that path
  is wrong both greps return empty and "marker unchanged" compares `""` to `""`.
  Pointing it at a nonexistent file leaves the pre-change suite green at exit 0
  with 8 passing lines. Paths now come from each item's own reported url, and a
  sentinel assertion fails first on that breakage. Stated precisely: the class can
  no longer pass silently, but the trailing comparison is still empty-versus-empty
  under a forced bad path, so this guards the suite rather than making that one
  assertion self-sufficient.
- **`local-markdown/common.sh`: a leading-zero item name broke allocation.** A
  name like `08.md` passes the item filter, and bash read the bare `08` as an
  invalid octal literal. This was **noisy, not silent**: the store walk emitted
  `value too great for base` on stderr and allocation skipped the file, so a store
  holding `08.md` and `7.md` allocated **8** and wrote `8.md` beside it, two files
  with the same numeric identity and one of them unreachable. Base 10 is now
  forced, and the maximum derives from the walk's numeric tail, which cannot
  collide by construction.

### Added

- **Twenty-two assertions across five suites**, each closing a mutant verified to
  survive the pre-change tree: `session_id` and `ttl_minutes` detached from the
  store, `--type` discarded, a missing `--parent`/`--blocked-by` persisted as a
  dead edge, a renewal never reaching the store, and a `--repo` arm consuming one
  token.
- **The store-walk fixture now straddles a digit-count boundary.** Allocation
  derives its maximum from the tail of the walk, so the walk's numeric ordering is
  what allocation depends on; a `{2,10}` fixture is required to pin it, because under a lexical
  sort those return `1,10,2` and the next number is 3, an existing item. A
  `{1,10}` fixture cannot tell the two apart, since its lexical and numeric orders
  agree.

### Changed

- `claim.sh` derives its reported record from the lease just stored rather than
  rebuilding it from the same inputs. Stdout is byte-identical, key order
  included, across 28 flag and value shapes including a session id containing the
  marker terminator, a ttl above 2^53, newlines, tabs and unicode.
- `wit_next_number` walks the store through the shared enumerator instead of
  carrying a second copy of the filter. Two copies of that filter remain, not one.
- `list-items.sh` loses a write-only variable and the no-op that made it look read.

### Known issues

- **`renew-lease` reports a record that computes as expired while its own store
  computes live.** Its projection hand-lists fields and drops `ttl_minutes`, which
  `claim` reports and the store keeps. Pre-existing and identical before this
  change, but `CONTRACT.md` says renew-lease emits the same shape as claim, and
  this falsifies that.
- **The same unchecked-write shape survives in two sibling verbs**:
  `add-sub-item.sh` reports `"linked": true` after an unchecked field write, and
  `link-blocks.sh` appends without checking. Both are outside this group's ten
  changed files.
- One suite came back red once in a 202-suite baseline and green in an identical
  re-run, and could not be reproduced in 440 targeted runs under contention. It is
  recorded rather than attributed.

## [0.39.59]

### Fixed

- **`conformance/run-conformance.sh`: two concurrent conformance runs on one host
  clobbered each other.** The overlay case derived its path from `dirname` of the
  binding file, and every binding `mktemp`s that file straight into `$TMPDIR`, so
  the overlay resolved to a single fixed path shared by every run on the machine:
  `/tmp/.work-item-tracker.local.json`. The binding is now re-homed into a
  run-private `mktemp -d` immediately after `cb_setup`, and the trap removes it.

  Measured on separate extractions of the pre- and post-change trees: 8 jira plus
  8 local-markdown in lockstep gave **9 of 16 red** before and 0 of 16 after; ten
  jittered pairs gave **19 of 20 red** before and 0 of 20 after; a 40-way stress
  run and a 25-round reproduction of the CI shape gave **0 red** after, against
  **15 of 50 red** before. 130 runs on the fixed tree, none red, case counts
  always 34 and 81. Planting a poisoned overlay at the shared path makes the
  failure deterministic: 38 cases with 9 failed before, 34 with 0 after.

  The failure is **whole-suite poisoning, not two cases**. Once one run leaves a
  foreign provider at the shared path, every tracker invocation in every
  concurrent run exits 3, the provider resolves empty, and `verb_supported` reads
  every verb false, which changes the reported case count. Matching case counts is
  therefore not by itself a sufficient regression guard.

  **Scope of the attribution, stated precisely.** `scripts/run-plugin-tests-serial.txt`
  lists two entries as unexplained failures under `--jobs 4`:
  `plugins/discovery/agents/tool-honesty.test.sh` and this plugin's
  `bindings/jira.test.sh`. This mechanism explains the **jira** entry only, and the
  evidence for that is the asymmetry: under the CI shape jira loses the race 13
  times in 25 while local-markdown loses 2, so the mechanism predicts which suite
  gets listed. `tool-honesty.test.sh` is a markdown contract test with no
  reference to the tracker, no `mktemp` and no shared path; this cannot explain it.
  The record's own rule is that **both** entries come off the list when the cause
  is found, so **#3694 stays open**. Note also that the collision cannot fire in
  the lane as configured today, because `jira.test.sh` is serial-listed and never
  runs beside the only other runner-invoker. This fix is a precondition for
  delisting it, not a repair of a currently red lane.

- `bindings/github.test.sh` gained the in-file note explaining that it does not
  run the abstract suite, which its gitea and linear siblings already carry; for
  github that reason had lived only in the sibling binding.

### Changed

- `run-conformance.sh`: a global assigned and read only inside one function is now
  local; an assignment identical in both arms of an `if` is hoisted above it; and
  a past-tense clause was rewritten present-tense after checking both adapters'
  current wording.
- `e2e-probe.sh`: a single-use variable inlined, matching the two sibling calls
  twelve lines below. The `gh` argv is identical across nine id shapes.

### Known issues

- **`e2e-probe.sh`'s 16 assertions have never been executed by any suite**, and
  the `reclaim` block's 13 assertions never run in CI, because only github and
  linear declare `reclaim: true` and neither invokes the runner. Confirmed by
  planting an early exit at both sites and observing no suite notice.
- **`bindings/github.sh`'s success path is equally unexecuted**: its suite asserts
  only that setup *refuses* without a target.
- **Redirecting `e2e-probe.sh`'s `gh issue close` to a different repository leaves
  every automated suite green.** That is the sharpest consequence of the item
  above.
- Two other surfaces are untested rather than defective: the new trap's cleanup
  half, and the copied binding's filename, which nothing depends on since only its
  directory matters.

## [0.39.58]

### Changed

- **`skills/work/scripts/preflight.sh`: a two-call-site `normalize_path` wrapper
  is gone**, replaced by the fork-free `norm_path`/`$NORM_OUT` protocol that ten
  other call sites already use. The loop it sat in was paying exactly the fork the
  function's own header says it exists to avoid. Checked over 30 hostile inputs:
  27 identical, and the 3 that differ are all trailing-newline shapes that the
  loop cannot produce, since `read -r` strips them. Across 24 newline shapes there
  is **no fail-open case** in either direction: the new code only ever reports
  more gaps, never fewer.
- `lib/legacy-frontier-tier-signal.sh`: an `if grep …; then return 0; fi;
  return 1` collapsed to the bare pipeline. Truthiness is identical everywhere and
  all three callers use `if`; raw status differs only on an invalid-regex exit,
  unreachable because the pattern is a hardcoded array.
- `generate-adapter.sh`: `tr '[:lower:]' '[:upper:]'` became `${VAR^^}`. Locale
  dependence is moot here: a `^[a-z][a-z0-9-]{0,31}$` gate upstream means the
  input is already ASCII, and the only divergence constructible is rejected by
  that regex.
- `list-items.sh`: a write-only variable, and the no-op line that existed only to
  make it look read, are deleted.

### Added

- **Three assertions that close mutants proven live.** Verified against isolated
  pre-change trees: the needs-confirmation path's stdout was unasserted, the
  generated upper-cased provider spelling was unpinned, and a `want`-from-`NORM_OUT`
  detachment was invisible. All three mutants exit 0 before and 1 after.

### Fixed

- **Two tidies reverted before shipping, on a precedent this plugin already set.**
  Version 0.39.24 records a `printf`-pipe conversion in
  `evaluate-schedule-precondition.sh` being refuted and reverted for shifting a
  line number into a stderr diagnostic on a reachable error path. Both of these
  were the same class:
  - Dropping the `printf '%s\n' "$( … )"` wrapper in that same file is **not**
    newline-neutral. Command substitution collapses trailing newlines to one; the
    direct pipeline passes them through, putting a blank line before the
    `needs-confirmation` marker. Measured over 7 prompt shapes, 2 diverge. The
    wrapper is restored with a comment saying why it is needed.
  - `$(cat "$file")` to `$(<"$file")` in `generate-adapter.sh` changes the
    missing-template diagnostic from `cat: <path>: No such file or directory` to a
    bash error carrying **this script's line number**, which is precisely what
    0.39.24 rejected. Restored, with the precedent named in the comment.

### Known issues

- **`preflight.test.sh` and `generate-adapter.test.sh` degrade silently without
  `jq`**, hand-rolling `echo "SKIP: …" >&2; exit 0`. `check-silent-skips.sh`
  cannot see them: it scans hooks and top-level scripts, not plugin suites. CI
  installs no jq explicitly, so their coverage rests on the runner image alone.
- **`preflight.sh` selects 3 suites and 1 exercises it.** The other two are
  basename collisions with `repo-hygiene`'s own `preflight.sh`.

## [0.39.57]

### Changed

- **`github` adapter: seven `printf '%s\n' "$X" | jq …` pipelines became
  `jq … <<<"$X"`**, the idiom the file and every seam lib already use, plus one
  merged `local` declaration and one dropped stub variable that was unreachable
  on the path it sat on. Byte-safety was established at the level of the bytes
  reaching jq's stdin, across 17 payload shapes: a herestring appends exactly one
  newline unconditionally, so it matches `printf '%s\n'` even for a value that
  already ends in a newline, is empty, or is a lone newline. NUL is unreachable
  because all seven sites take a value from a command substitution, which strips
  it. No site reads `PIPESTATUS` or depends on an assignment surviving the
  pipeline; the pipeline form in fact carried a latent `pipefail`-plus-SIGPIPE
  hazard the herestring removes. Driving the real verbs against a stub over 8
  payload shapes gives byte-identical stdout and identical exit codes in 32 of 32
  cases, with 11 distinct output checksums proving the matrix discriminates.
- **The `case`-body re-indentation is the repo's own formatter output**, not a
  style choice: `bash-format.sh` runs `shfmt` with no layout flags, driven by
  `.editorconfig`. Running that formatter over the pre-change files and diffing
  against the result isolates the manual delta to 22 insertions and 18 deletions
  across six files, out of a headline 95 and 91; four of the ten files are
  whitespace-only.
- `lease-coordination.test.sh`'s header claimed to cover two findings and listed
  two, while a third has been in the file all along. The header now names it. No
  assertion changed.

### Known issues

- **The lease protocol's three writing verbs have no assertion on what they
  write.** The gh stub logs `PATCH <comment-id>` and a bare `POST_COMMENT` token
  and never records the request body, so `renew-lease` can PATCH back a body whose
  `renewed_at` was never bumped, which is the verb's entire purpose, and `reclaim`
  can leave a reclaimed lease without `superseded_at`, active forever. Both
  mutations pass every suite, at this change and equally before it.
- **Two suites lose assertions silently when `jq` is absent.** `common.test.sh`
  drops from 28 to 16 and `create-item.test.sh` from 10 to 4, both still exiting
  0. A sibling suite in the same directory fails loudly under the same condition,
  so the shape is not universal. Neither emits the repo's `SKIP:` convention, so
  `--strict-skips` cannot see them, and `check-silent-skips.sh` cannot either: it
  scans hooks rather than suites, and only the negated `if ! command -v` form.
- **A redundancy in `wit_map_gh_error` is symmetric.** Deleting the `HTTP 404`
  arm is uncaught, and so is deleting the `Not Found` arm, because the single
  fixture string contains both. Killing the whole arm *is* caught, so the
  assertion is live and the cause is neighboring-arm masking rather than absent
  coverage.
- **`conformance/bindings/github.test.sh` is selected by none of these files.** A
  change to a sibling adapter's `common.sh` pulls in four conformance bindings;
  a github adapter edit pulls in none, and that suite's own header records that it
  deliberately does not run the abstract suite. The github adapter has no
  conformance lane reachable from a github adapter edit.
- `--state` over-rejection is uncaught in two verbs, and a reclaim revalidation
  check is redundantly covered. Both scored identically before this change.

## [0.39.56]

### Fixed

- **`linear/schema-check/validate.mjs` carried 11 stale source pointers.** Eight
  named lines in `common.sh` and three in `create-item.sh`, and every one landed
  on a comment, a bare closing brace, or unrelated code: `issueCreate` claimed
  line 151, which is a `while :; do`, against an actual 216. All 11 are corrected,
  and the 7 pointers that were already right were confirmed right rather than
  churned, so the file is 18 for 18. Both edited hunks are two lines for two, so
  no pointer shifted underneath another.
- **`linear/reclaim.test.sh`: two probes swallowed their own failure.** They
  carried `2>/dev/null || echo 0` around a `jq` count whose expected value *is*
  `0`, so a probe broken outright scored the same as a passing assertion.
  Demonstrated: with the jq program deliberately broken, the old form reports 39
  passing and exits 0, while the new form reports two failures and exits 1. The
  legitimate empty and missing cases still yield `0`, so nothing over-rejects.

### Changed

- **`linear/create-item.sh`: two `jq … <<<'null'` calls became `jq -n`**, the
  file's own dominant idiom. Re-proved for these programs rather than inherited
  from the sibling adapter that made the same change: neither reads `.` even
  indirectly (the only reachable identity is `select`'s pass-through, discarded by
  the following `| $n`), and output is identical across a 560-pair matrix of
  arguments and stdin values, including invalid JSON, a closed stdin, a blocking
  FIFO and a 64 MiB stream. All 297 recorded GraphQL request bodies across the
  nine verb suites are byte-identical before and after.
- **`linear/schema-check/fidelity.sh`: a field parsed and discarded is gone** from
  all five multiline entries, and a mismatch branch now matches the form its
  sibling loop already used. The dropped field was a hardcoded filename the
  checker never read.
- `linear/mock.sh`: a variable renamed to what the comment explaining it said, and
  the comment deleted.
- History narration removed or re-tensed in two suites, each decision settled by
  mutating the guard in question rather than by reading.

### Known issues

- **Four assertions in `linear/claim.test.sh` and both repaired probes share a
  residual blind spot**: an assertion whose expected value equals what an *empty*
  probe yields cannot distinguish "nothing was written" from "the right thing was
  written". The suites as wholes do fail under that mutation, so this is
  per-assertion rather than a blind suite, but a positive control asserting that
  some update *was* recorded would close it.
- **`linear/mock.sh` records the request body and 33 assertions read it**, unlike
  the gitea and github mocks. What nothing here records is the HTTP method, the
  header set including the API key, and the curl flag set.
- Nothing guards the `loc:` pointers above, which is how 11 of 18 went stale.

## [0.39.55]

### Changed

- **`gitea/create-item.sh`: the repo-label pagination walk stops recomputing a
  value it already holds.** The short-page arm re-ran `jq 'length'` over the
  response body to obtain the row count the previous iteration had already
  recorded; `LABEL_GOT` is now seeded from page 1 and read directly, which is one
  fewer jq process per label page (measured over a three-page walk: 45 total jq
  spawns and 8 `jq 'length'` before, 42 and 5 after) and collapses three
  spellings of "page length" to one. Behavior is unchanged, established two
  ways: 23 end-to-end scenarios run against both versions on the same mock,
  comparing exit code, stdout, stderr and the full recorded request log with zero
  divergence; and an instrumented probe that recomputes the old value at the top
  of every iteration and compares, 22 iterations across 12 scenarios with zero
  divergence, including the first iteration in every one.
- **Two `jq … <<<'null'` calls became `jq -n`.** Neither program reads `.`:
  `as $n |` does not rebind it, `select(...)` passes it through unindexed, and
  the trailing expressions discard it, with no `input`, `inputs`, `$__loc__`,
  `env` or `$ENV` anywhere in them. Output is byte-identical across five argument
  values crossed with six stdin values; the only divergence is on empty stdin,
  which the here-string form can never produce.

### Added

- **A discriminating case for the multi-page repo-label walk**, which had
  literally zero coverage: instrumenting the loop body shows it executed **0
  times** across the suite's 49 cases before, and once after. Three mutations of
  the changed line all survive the old suite and are killed only by this case.

### Known issues

- **Dropping `-n` from the label-id `jq` call is not caught by any test.** It
  leaves `LABEL_IDS` empty, the payload build then dies on invalid JSON, and the
  issue is POSTed with no body at all while the suite still reports success. The
  `-n` change above is carried by static proof of byte-identical output, not by
  the test net.
- **`gitea/mock.sh` records only method and URL, never a request body**, so no
  assertion in any gitea suite observes the POST payload. Label-name to label-id
  resolution, which is the whole purpose of that block and the adapter's flagged
  divergence from GitHub's API, is asserted only indirectly through the exit code.
- **Three further mutations adjacent to the walk survive the suite**: relaxing
  the total-count header comparison, removing the empty-page break, and stopping
  the accumulator from accumulating. All pre-existing.
- **`create-item.sh` selects 202 suites, of which exactly one exercises it.**
  One more references it only as a file-exists check that would pass against an
  empty file, three are same-named suites in sibling adapter directories that
  each run their own copy, and roughly 197 are transitive fan-out on generic
  basenames. Ten of the 202 mention gitea at all.

## [0.39.54]

### Changed

- **One tracker-suite comment recast (repo-wide tidy sweep).** `lib/frontier.test.sh`'s
  history-narration fragment about the container-label default becomes a present-tense
  invariant (explicit remap wins; the shipped default stops excluding). No code changes;
  the dispatcher+lib layer needed nothing else after its recent simplify sweeps.

## [0.39.53]

### Changed

- **`decompose` skill-listing entry tightened.** It was the marketplace's fourth largest listing
  entry. The description now reads the source list as prose and drops repeated wording in the
  re-decompose sentence while keeping every quoted trigger phrase and the sibling-skill
  disambiguation. Claude Code truncates the combined `description` and `when_to_use` text at
  1,536 characters in the skill listing, and the shared listing budget scales at 1% of the model's
  context window, so every character an entry spends is a character another skill's description
  cannot. Hook-performance program, phase 6 (skill listing budget).

## [0.39.52]

### Changed

- **Options reference cites the plugin-reconfiguration convention.** The generated
  How-to-set-these block no longer restates the 2.1.240 verified-version record.

## [0.39.51]

### Changed

- setup's legacy frontier-tier backfill carries a rationale line: forge-label backfill, not a repo artifact the retirement schema can detect (customization-consistency Phase 2c)

## [0.39.50]

### Changed

- **setup `check`:** probe 5 now uses the tracked-file pair
  (`git check-ignore -v` plus `git ls-files --error-unmatch`) so an
  un-ignored but untracked schedule or binding is FAIL ("commit it"),
  not a silent pass.

## [0.39.49]

### Fixed

- **Gitea label walk fails closed on a non-array 200 body.** `create-item` treated any 200 as
  iterable. A proxy error page or auth-redirect object has `jq length` equal to its key count, so
  the walk accepted garbage instead of erroring. `wit_gitea_require_array` now type-checks each
  label page (`jq 'type == "array"'`) after the HTTP-status gate.

## [0.39.48]

### Fixed

- **`backfill-capability-tier-labels.sh` no longer expands an empty `repo_args` under
  `set -u`.** When `--repo` is omitted the array stays `()`. Bare `"${repo_args[@]}"`
  is an unbound-variable abort on bash 4.0-4.3. Those sites now use the house
  `${arr[@]+"${arr[@]}"}` idiom so `check` and `apply` reach `gh` instead of dying
  first ([#3425](https://github.com/melodic-software/claude-code-plugins/issues/3425)).

## [0.39.47]

### Fixed

- **Gitea `create-item` label paging treats a non-array page as length 0.** The
  no-`X-Total-Count` arm ran `$(($(jq 'length') < PAGE_SIZE))` with no `2>/dev/null`
  fallback. A 200 object body made jq print nothing, bash reported an arithmetic syntax
  error, and the walk continued to the next page. It now matches the sibling
  `jq 'length' ... 2>/dev/null || 0` form so a malformed page ends the walk.

## [0.39.46]

### Fixed

- **Seam: `create-item` without `--parent` / `--blocked-by` no longer requires `gh` 2.94.**
  The 0.39.18 per-verb floor still gated every `create-item` and `get-item`, so a cloud
  image shipping `gh` 2.45 (the observed Claude Code cloud CLI) refused a plain create
  with exit `3` and never reached `gh issue create`. `/work-items:track add` could file
  nothing. The floor now applies to `link-blocks`, `add-sub-item`, `list-sub-items`,
  `list-items` (it still requests `--json blockedBy`, so frontier stays fail-closed),
  `list-frontier`, and `create-item` only when those gated flags are passed; the error
  names the flag. `get-item` and a plain `create-item` omit the 2.94 `--json` fields
  (`parent_id` null, `blocked_by_count` 0, `type` null). `--type` is a 2.94 `gh
  issue create` flag; on older gh the GitHub adapter omits it and applies the
  coarse `type:` label instead, so `/work-items:track add` on an org repo still
  files. (#3598)

## [0.39.45]

### Fixed

- **Linear conformance captures `grep -c` before applying a zero fallback.**
  `grep -c` prints `0` and exits 1 when nothing matches; `|| echo 0` then
  appended a second `0` and corrupted `assert_eq`'s observed value. The count
  is stored first; the `:-0` default applies only when stdout is empty
  (missing file). (#3440)

## [0.39.44]

### Fixed

- **Conformance `run-conformance.sh` drops its own vacuous assertion.** The capabilities case
  asserted that `"provider=$PROVIDER"` contains `"provider="`, which is true for every possible
  value including an empty one, because the haystack is built from the needle. It now requires
  `.provider` to be a JSON string of length greater than 0
  (`jq -e '.provider | type == "string" and length > 0'`). Empty and JSON null fail. A provider
  literally named `null` is a valid adapter name and is no longer rejected because `jq -r`
  prints the text `null` for both JSON null and the string `"null"`. A real provider still
  passes.

## [0.39.43]

### Changed

- **Triage's lane-config reference follows the lanes rehoming.** The triage skill and
  its eval cite the lane launcher's config at its new reserved home,
  `<repo>/.work/lanes/lanes.json`, matching claude-ops 0.40.0's move of lanes state
  under `.work/lanes/`. Part of the topic-docs v3 wave (#3554).

## [0.39.42]

### Fixed

- **Conformance `e2e-probe.sh` drops a vacuous assertion.** The lease-comment-id case asserted
  that `"n$LEASE_CID"` contains `"n"`, which is true for every possible value; the real numeric
  check is the regex block immediately after it, which remains. Nothing pins the probe's case
  numbering, and the offline suite passes unchanged. The probe itself runs only against a live
  sandbox repo, so the offline suite is the verification.
- **Linear `schema-check/fidelity.sh` describes its own mechanism accurately.** The header comment
  claimed the FIELDS block is pulled "by executing just that assignment"; the script sed-extracts
  the text without executing anything. The comment now says so.
- **Linear `schema-check/negative.mjs` uses an optional catch binding** instead of binding an
  unused exception variable.

### Changed

- **The linear `schema-check/` tree is now recorded in the repo's no-suite allowlist.** The tree
  mapped to zero test suites, which the affected-tests contract treats as an error, so every
  future edit there was blocked. It is an on-demand live-schema lane (fetched SDL plus a graphql
  dependency, run by hand per its README, no CI lane), and the allowlist entry records that
  justification.

## [0.39.41]

### Changed

- **Tracker-core test scaffolding tidied.** `lib/binding.test.sh` drops a
  file-wide `shellcheck disable=SC2154` that current shellcheck no longer
  needs (and that masked the whole file against real SC2154 findings);
  `lib/verb-test-helpers.sh` drops `FAILED`/`CASE_NUM` defaults duplicated
  by `tests/lib.sh`, which it sources immediately after and which sets the
  identical defaults. All co-located suites and the 41-suite adapter
  fan-out pass unchanged.

## [0.39.40]

### Changed

- **Three small redundancies removed in the work-item tracker.** The linear adapter's seam-hint
  comment carried a duplicated clause that inverted its own meaning, where every sibling adapter
  carries the sentence intact; the local-markdown `common.test.sh` recomputed a script directory the
  line above had already stored in `SCRIPT_DIR`; and `lib/lease.test.sh` spelled a fixture's
  renewal timestamp as `BOUNDARY_EXPIRY - BOUNDARY_TTL * 3600`, which is the injected fixed clock by
  construction. Comment, test-scaffolding, and fixture-arithmetic only; no adapter behavior changes.

## [0.39.39]

### Fixed

- **`reference/permission-preflight.md` cited the `work` skill by an unresolvable path.** The Step 0
  pointer for the `reclaim` classifier-denial mitigation read `skills/work/SKILL.md`, whose implied
  base is the plugin root while its real base is `reference/`, the defect class
  retired ADR 0018 (treat the plugin as the encapsulation boundary for skill citation)'s
  correction 1 names. It now reads `${CLAUDE_PLUGIN_ROOT}/skills/work/SKILL.md`, the form the same
  file already uses for `preflight.sh`. Intra-plugin citation, legal under clause 1; clause 3 only,
  so the target is unchanged and no routing moves.

## [0.39.38]

### Changed

- **Rate-limits inline floor restored to byte-identity.** The loop-lane convention requires the
  floor's values identical across the three consuming lanes; hashing those three plus the reader
  contract they cite and `extract-ssot`'s orchestrated-mode consumer found two distinct texts. The
  drift traces to two de-slop shards, which made the same two substitutions and so produced one
  drifted form rather than two; one of those substitutions replaced a clause-joining dash with a
  comma and left a splice. All five carriers now hash identically on an em-dash-free, grammatical
  form. Whole-repo extract-ssot sweep.

- **Telemetry-upsert reference prose normalized across the three lanes.** An em-dash purge had
  reached one copy only, leaving a comma splice and a dropped clause about what the creation-race
  reconcile does to a sibling instance's comment; the two unpurged copies disagreed with each other
  about it. No executable block changed. Whole-repo extract-ssot sweep.

## [0.39.37]

### Changed

- **Authoring-doctrine pass over `README.md`.** Fixed counts and inventories that had drifted from the tree; sentences that parsed two ways. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.39.36]

### Changed

- **Comment-residue cleanup (`/code-tidying:audit-comment-residue`).** History narration, plan/session references, and stale back-references in code comments rewritten as present-tense rationale or removed. Comment-only, no behavior change.

## [0.39.35]

### Changed

- **Behavior-preserving simplification sweep, wave 10 (batch-simplify).** Six local-markdown
  adapter verbs (add-sub-item, claim, get-item, link-blocks, list-sub-items, renew-lease)
  hoist their usage string, previously duplicated verbatim at the help and usage-error
  sites, into one `usage=` literal, matching the sibling adapters' idiom; the repo's shfmt
  hook normalized case-arm indentation in the same files. Adversarially refutation-verified:
  the paired literals were byte-identical at every site, expansion-safety confirmed, and a
  24-invocation differential drive (help/no-arg/unknown-flag per verb) is byte-identical on
  stdout, stderr, and exit codes; all 8 adapter suites green (79 checks). The linear adapter,
  conformance harness, and cross-plugin audit-check bundles were reviewed clean with no
  changes.

## [0.39.34]

### Changed

- **Behavior-preserving simplification sweep, wave 9 (batch-simplify).** Each change
  adversarially refutation-verified with byte-identical output and exit codes:
  work-item-tracker.sh gains a `fail_usage()` helper replacing five open-coded
  `usage; exit` sites (five-invocation byte comparison against the prior version);
  lib/binding.sh collapses `wit_role_label`'s if/else to `${configured:-$3}` (falsy-value
  drive over jq `// empty` outputs identical); onboard-adapter's generate-adapter.sh routes
  three open-coded spec reads through its own `sget` helper (generated trees `diff -r`
  identical across three spec shapes; 140-case suite green); gitea create-item.sh captures
  the per-page label count once instead of re-running `jq length` (four-path pagination
  harness byte-identical); github renew-lease.sh uses `[[ -n ]]` for the lease-comment
  check (token-stream identity proven). Tracker, binding, adapter, and coordination suites
  all green at baseline counts.

## [0.39.33]

### Changed

- Comment triage pass (`/code-tidying:dissolve-comments`): removed a stale param-order
  claim from the seam test library header (`tools/work-item-tracker/tests/lib.sh`); the
  accurate signatures live on each helper's own doc comment. No behavior change.

## [0.39.32]

### Changed

- **Every hub reaches its shared reference files directly.** The setup, track, triage, and work
  hubs gained direct conditioned pointers to the reference files their spokes require
  (tracker-seam, capability-tier-labels, label-taxonomy, issue-conventions, agent-brief,
  standing-item-preconditions, work-class-labels), removing the audited 2-hop required-reading
  chains; track's label-taxonomy condition also names `list --category`. The 769-line tracker
  CONTRACT.md and 422-line github adapter README gained `## Contents` indexes. Behavior unchanged.
  Progressive-disclosure audit, deep-nesting and missing-toc treatments.

## [0.39.31]

### Changed

- **`setup`'s gh-auth-status rationale consolidated to its owner.** `reference/autonomous-apply.md` and `reference/check.md` now point at `reference/providers.md` for why the account-level `gh auth status` check is the wrong gate, keeping only their operative instructions.
- **`track recheck`'s Cadence Duration Table became a pointer** at `add.md#cadence-duration-table`, honoring the plugin's own defined-once-in-add.md claim. From the repo-wide derivability/point-dont-copy audit (PR #3387).

## [0.39.30]

### Changed

- **`onboard-adapter`'s `## Related` becomes a `Reference index. Load on demand` table**, each row
  keyed to the step that needs that reference. Docs-hygiene sweep, L2-progressive-disclosure.

## [0.39.29]

### Changed

- **`setup`'s overlay-ignore probes cite `/source-control:setup` instead of that plugin's private
  `reference/apply-convention.md`.** The note records that a sibling plugin documents the same
  gitignore trap for its local overlay; naming the skill survives a refactor on the other side of a
  plugin boundary that a path does not. Docs-hygiene sweep, L4-encapsulation.

## [0.39.28]

### Changed

- **`decompose`'s `re-decompose.md` spoke now links its sibling instead of naming it.** The
  container-lifecycle drift doctrine was cited by name with no link, while every other
  cross-file reference in the same batch of new spokes uses markdown link syntax. Review catch.

## [0.39.27]

### Changed

- **Six skill bodies split hub-and-spoke.** `setup`, `work-loop`, `work`, `triage`,
  `attend-queue`, and `decompose` each held on-demand material in an invocation-loaded body, which
  every later turn of a triggered session pays for. Each moved block now sits in a spoke behind a
  pointer that states the condition for opening it. Two of the audit's ranges were narrowed on
  inspection: `setup`'s autonomous-invocation range would have carried the general twelve-step
  `apply` flow out with it, and `work-loop`'s would have carried the admission gate's dispositions
  and hard gates, so only the C3 ratification write mechanics moved and the fail-closed gate stays
  in the body. `work`'s Step 5 was audited and deliberately not split: it carries
  claim-before-dispatch, the high-blast-radius diff gate, and the never-merge boundary, and an
  agent that never opened the spoke could act on any of the three. Docs-hygiene sweep,
  L2-progressive-disclosure.

## [0.39.26]

### Changed

- **The work-item-tracker seam paragraph splits into five sentences.** 58 words with a parenthesis
  nested inside a parenthesis, so a reader three levels deep could not tell which clause the closing
  parens returned them to. Docs-hygiene sweep, L8-write-for-humans.

## [0.39.25]

### Changed

- **Options-reference regeneration.** `scripts/sync-plugin-options-docs.py` dropped the
  phrase `in order to` from its shared options template, per the repo's own
  write-for-humans style rule that the phrase is just `to`. The generated options
  block in `README.md` regenerated with the shorter wording; no other change.

## [0.39.24]

### Changed

- **Repo-wide behavior-preserving simplification sweep (batch-simplify).**
  Every change was adversarially verified by a fresh-context refutation
  pass; one proposed change was refuted and reverted.

  The gitea adapter's garbled ShellCheck-hints comment in common.sh
  collapses to one sentence stating the actual behavior. The linear
  reclaim suite drops a fixture seeding that the very next reset erased
  before any request could read it. The local-markdown renew-lease suite
  drops four dead `set +e` lines (errexit is never enabled on its
  execution path). The tracker's own suite sources its helpers via the
  SCRIPT_DIR it already computed. evaluate-schedule-precondition.test.sh
  drops two dead rc initializations. A proposed printf-pipe to
  herestring conversion in evaluate-schedule-precondition.sh was refuted
  (it shifted the line number inside a jq stderr diagnostic on a
  reachable error path) and reverted. The github, jira, and remaining
  linear/local-markdown adapter files were reviewed with no changes.

## [0.39.23]

### Changed

- **Instruction-surface de-slop (#2891, work-items cluster).** Re-audited this plugin's
  `README.md` and every `SKILL.md` under `/ai-slop:audit fix` semantics after later
  versions landed on the 0.39.13 shard. Prose stays em-dash-free. Leftovers that must
  keep the mark: the quoted auto-invocation trigger (`the spec changed — redo the tickets`)
  so skill-quality does not treat the rewrite as a dropped trigger; quoted claim/lease
  and triage protocol strings; fenced templates; and the ignore-fenced generated options
  block, because `scripts/sync-plugin-options-docs.py` still emits em dashes from its
  shared template.

## [0.39.22]

### Fixed

- **Setup probes the personal-overlay ignore rule before any overlay exists
  (#3128 S2).** `check` no longer waits for `.work-item-tracker.local.json` to
  appear. Missing rule is FAIL. A match counts only when `-v` names a
  repository `.gitignore`, not `$GIT_DIR/info/exclude` or `core.excludesFile`.

## [0.39.21]

### Fixed

- **setup evals:** eval 16 now takes the ignore verdict from
  `git check-ignore --no-index -q`, matching the reference, SKILL.md, and
  eval 18. The previous text prescribed `-v` as the coverage probe, which is
  the exact negation-pattern false-positive this change exists to prevent
  (#3132).
- **docs:** README, the config-cascade Implementers row, ADR 0015, and the
  binding-reader comments now name linear and gitea `auth_env` alongside jira
  auth identity as overlayable keys, matching the allowlist shipped in 0.39.19
  (#3132).
- **setup:** the personal-overlay gitignore step now runs two independent probes
  (`git check-ignore --no-index -q` plus `git ls-files`) instead of a bare `git check-ignore`.
  Bare `check-ignore` consults the index and exits 1 with no output for an already-tracked
  path, so a *tracked* overlay, the stop condition the step exists to catch, was invisible
  to its own probe, and `apply` appended a duplicate `.gitignore` line and announced it as
  the fix. The tracked case now stops and reports, naming `git rm --cached` as the
  remediation. `check` probe 2's overlay clause gets the same pair, and both now live in one
  place, `setup/reference/overlay-ignore-probes.md`. Ported from `source-control`'s
  `layer=local` verification, which already documented this trap (#3132).
- **setup:** the ignore verdict is taken from `check-ignore`'s bare exit code, never from
  `-v`'s. With `-v`, git reports **negation** patterns and still exits 0, so a `.gitignore`
  carrying `*.json` followed by `!.work-item-tracker.local.json` would have been read as
  "already covered" for an overlay that git does not ignore at all, leaving it exposed to
  `git add -A` and steering away from the append that does fix it (last matching rule wins).
  `-v` is now used only to render the matching rule in the report (#3132).
- **seam:** the personal-overlay allowlist now covers `config.linear.auth_env` and
  `config.gitea.auth_env` alongside `config.jira.auth_email` / `auth_env`. Both adapters read
  their credential's env-var NAME from the merged binding view, and the stated
  "auth identity is per-account" rationale applied to them already, so their omission was an
  exit-3 denial the contract never documented: the message names the offending key, but a
  user following the contract's own stated rationale had no way to predict the refusal.
  Everything else under those subtrees stays team-layer-only (#3132).
- **seam:** the `invalid binding at <path>` error now points at `/work-items:setup check`,
  which reports the binding probes individually instead of one collapsed verdict. Applied to
  all five emitters: the dispatcher, the jira/gitea/linear adapter preambles, and
  `onboard-adapter`'s `common.sh.tmpl`, which seeds every consumer-authored adapter and each
  carried its own copy of the string (#3132).

### Changed

- **docs:** CONTRACT.md's binding example carried a `docs` pointer string different from
  `setup/SKILL.md`'s, embedding a `plugins/work-items/...` monorepo path that resolves to
  nothing in a consumer repo. Both now use the consumer-facing form (#3132).
- **docs:** CONTRACT.md no longer calls `${CLAUDE_PROJECT_DIR}` and the git toplevel "that
  single anchor". They diverge inside a git worktree, where the toplevel is the worktree
  directory while the variable stays the session's start directory. Latent while this seam
  ships no hooks, live the moment a consumer adds a SessionStart hook (#3132).

## [0.39.20]

### Fixed

- **GitHub adapter REST substitute keeps the general view's object arrays.** The
  sandboxed-session replacement for `gh issue view --json number,title,body,labels,assignees,comments`
  now returns `labels` and `assignees` as objects so `.labels[].name` / `.assignees[].login`
  keep working. The flattened string projection stays as the claim-precheck form.

- **GitHub adapter: the documented item read now carries its sandboxed-session substitute.**
  "View item" showed only `gh issue view --json`, which routes through GraphQL, and sandboxed
  sessions (Claude Code on the web, remote execution) serve only a pinned set of GraphQL
  operations, refusing the rest with `HTTP 403`. The document already explained that restriction
  under "Edit labels / assignees", where the lease protocol's assignee ops work around it, but a
  reader who came for the item read had no reason to reach that far, and the 403 presents as an
  expired token or a missing scope rather than as an unsupported operation. "View item" now
  states the REST substitute next to the commands it replaces
  (`gh api repos/{owner}/{repo}/issues/<N>`), notes that the projections transfer verbatim
  because REST carries the same fields under the same names, and records the two things that do
  not carry over: `gh api` has no `--repo` flag (`{owner}`/`{repo}` expand from the current
  directory or `GH_REPO`), and REST returns `comments` as an integer count rather than the list
  `--json comments` gives, so comments still come from the paginated "List item comments" recipe.
- **"Resolve item ID" carries its own substitute.** It builds the qualified-ID prefix with
  `gh repo view --json owner,name`, which posts to `/graphql` and 403s under the same
  restriction, and `ship` routes through it *before* the body read above, so it was the first
  step to fail on that lane. The REST form
  (`gh api "repos/{owner}/{repo}" --jq '"github:" + .full_name'`) returns a byte-identical
  prefix and now sits beside it.
- **The boundary is stated rather than implied.** The list, search, and aggregate projections
  run on `gh issue list --json`, which posts to `/graphql` as well and has no REST form here.
  "View item" now says so outright instead of leaving a reader to infer that every recipe in the
  document has a substitute.
- **The seam reference and `ship` point at that substitute.** Both show the bare
  `gh issue view --json body,title` form: `reference/tracker-seam.md` is where "Operation
  routing" sends every body read (and so is what `work` and `decompose` reach through), and
  `ship` reads a container's Brief with it directly. Neither reached the adapter's "View item"
  note by any path a reader would follow on hitting the 403, so each now says the command is
  GraphQL-backed and 403s in a sandboxed session, and names the adapter section carrying the
  replacement.

## [0.39.19]

### Changed

- **`track`: cross-reference follows the `bug-report` → `bugs` plugin rename.** The description's
  bug-intake pointer now names `/bugs:write`. Wording only, no behavior change.

## [0.39.18]

### Fixed

- **Seam: the `gh >= 2.94` floor is gated per verb instead of dispatcher-wide.** That floor
  buys exactly one thing, the native sub-issue/dependency surface (`--parent`,
  `--blocked-by`, `--add-blocked-by`, and the `blockedBy` / `parent` / `subIssues` `--json`
  fields), but it was applied to every `github` verb. An older `gh` therefore lost the lease
  trio (`claim`, `renew-lease`, `reclaim`) and `capabilities`, none of which reads that
  surface, so a session that could have held a race-safe claim was refused one for a
  prerequisite it never used. `capabilities` was the sharpest case: it reads the adapter
  manifest and never invokes `gh`, yet could not report what the provider supports without
  meeting a requirement its own answer might have shown to be unnecessary. The floor now
  applies to `create-item`, `get-item`, `list-items`, `list-sub-items`, `link-blocks`,
  `add-sub-item`, and `list-frontier` (which gates through whichever list verb it resolves
  to, so the `--parent` form is covered by its `list-sub-items` dispatch).
- **Presence and version are now separate prerequisites.** Narrowing the floor alone would
  have let the lease verbs dispatch on a `gh`-less machine and die on `gh: command not
  found` inside the adapter, replacing the clean exit `3` that CONTRACT.md "Degradation
  without `gh`" documents for MCP-only cloud sessions. Presence is still required for every
  `github` verb that shells out; only `capabilities` answers without the binary.

### Changed

- **CONTRACT.md records both degradation shapes.** Prerequisites now separate the presence
  requirement from the 2.94 floor and name which verbs carry the floor, and the degradation
  section distinguishes an absent `gh` (no verb that shells out can run) from a too-old one
  (native-surface verbs refused, lease trio intact, so selection must come from elsewhere
  but the claim itself is not degraded).
- **Complements 0.39.15's GraphQL removal.** The two land the halves of one problem: a
  sandboxed session (Claude Code on the web) has both an old `gh` from Ubuntu's archives
  and a GraphQL surface that answers only a pinned operation set. 0.39.15 took GraphQL out
  of the lease path; this release stops the version floor refusing that path in the first
  place. Either alone leaves `claim` unreachable there; together the lease trio runs.

## [0.39.17]

### Removed

- **Ceremonial `## Purpose` section in the `work` skill (#3122).** The section read
  "Auto-select one work item and execute it, following the project's development workflow",
  which is the first sentence of this skill's own `description` restated verbatim. The
  description is always in context, so the section carried no information the reading agent
  did not already have. Found by the #3122 content review, which sampled 44 ceremonial
  sections across 24 skills and classified 37 "load-bearing", 6 restatement, and this one as
  the sole pure-ceremony instance in the sample. The review's verdict was that the
  ceremonial-section convention stands as-is, so this is a single evidence-backed removal,
  not a convention change and not a sweep: no other heading or file is touched, and
  `docs-hygiene:audit-noise`'s section-exemption list is unchanged.

## [0.39.16]

### Changed

- **setup:** normalized restated setup-contract prose (preamble, probe-ladder
  opening, never-writes boundary, and/or headless-reconfigure recipe as present) to the
  canonical fleet wording, keeping the operable text inline with a provenance-only citation
  (whole-repo extract-ssot batch, #2698).
- Normalized fleet-wide framing this plugin restates (cross-vendor advisor
  fallback, untrusted-content posture, attribution/idiom prose, as touched) to the canonical
  SSOT wording, operable text kept inline with provenance-only citations (#2698).

## [0.39.15]

### Fixed

- **Lease marker parses with trailing content appended to the comment.** `wit_lease_json`
  matched only a body ENDING in `-->`, so any comment carrying the lease plus trailing text
  (a bot wrapper's attribution footer, a signature, a CI note) parsed as "not a lease". The
  failure was silent and unsafe rather than merely lossy: `claim`'s arbitration found no
  incumbent lease and granted over a live holder, and `renew-lease` refused to renew a lease
  it had just written. The match is now anchored on the FIRST `-->` after the marker, which
  is also strictly more correct, since an HTML comment cannot contain `-->`.
- **GitHub adapter claim/reclaim no longer depend on GraphQL.** `claim` and `reclaim` resolved
  assignees through `gh issue edit --add-assignee` / `gh issue view --json assignees`, both of
  which route through GitHub's GraphQL API. Sandboxed sessions (Claude Code on the web and
  remote execution) serve only a pinned set of GraphQL operations and refuse the rest with
  HTTP 403, which made the entire lease protocol unrunnable there. Both verbs now use the REST
  `…/issues/<n>/assignees` endpoints via shared `wit_read_assignees` / `wit_add_assignee` /
  `wit_remove_assignee` / `wit_try_remove_assignee` helpers. The identity routing is unchanged:
  the helpers take the same `read` (bare `gh`, session identity) / `write` (bot wrapper) writer
  argument the adapter already used, so the claim carve-out that assigns the session user rather
  than the bot still holds; `@me` is resolved to the login explicitly because REST takes a
  literal login.
- **`claim` verifies its own assignment landed.** REST `POST …/assignees` returns 201 and
  silently drops a login that cannot be assigned, where `gh issue edit --add-assignee` failed
  loudly. Without an explicit check the port would have introduced a new race: `claim` reporting
  a held lease while `list-frontier` still saw the item unassigned, putting two workers on one
  item. A dropped assignment now exits `4` (auth) before any lease comment is posted.

### Changed

- **Claim-protocol test coverage.** `claim.test.sh` exercised only `--help` and usage errors, so
  the protocol itself (assign, sole-assignee check, lease post, arbitration) passed vacuously.
  `lease-coordination.test.sh` now drives it against the stubbed `gh`: the happy path, the
  foreign-assignee conflict with its rollback, and the silently-dropped-assignment guard. Its
  `gh` stub matches the REST assignee shapes.
- **`lease-coordination.test.sh` no longer enables errexit by accident.** The renew-lease case
  wrapped its call in `set +e` and then "restored" with `set -e 2>/dev/null || true`, which
  ENABLES errexit rather than restoring the file's declared `set -uo pipefail` mode. Every later
  case expecting a non-zero exit aborted the suite at that line instead of asserting on it, which
  is why the claim cases could not be added until it was found. Both sites now use `|| rc=$?`.

## [0.39.14]

### Changed

- **Docs:** the generated options block's headless route no longer implies `--config` applies
  only at install time, and now carries the CLI version its claim was verified against
  ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)). The block also
  now separates the write from its effect: the value is stored immediately, but hooks are handed
  their `CLAUDE_PLUGIN_OPTION_*` at session start, so a check run in the same session still
  reports the old value and that is not a failed write. Two upstream links that pointed at empty
  backward-compatibility anchors on the settings page were repointed at the headings that hold
  the content.

## [0.39.13]

### Changed

- **Instruction-surface de-slop (#2891, shard 3).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. The generated options block is ignore-fenced because
  `scripts/sync-plugin-options-docs.py` still emits em dashes from its shared template.
  One quoted auto-invocation trigger (`the spec changed — redo the tickets`) keeps its
  em dash so skill-quality does not treat the rewrite as a dropped trigger.

## [0.39.12]

### Changed

- **Fixture-building tests clear inherited git environment (#2872).** Suites
  that build a git fixture now unset `GIT_DIR`, `GIT_WORK_TREE`, and
  `GIT_CONFIG` so an inherited environment cannot write the fixture identity
  into the caller's repository. Test-only; no plugin behavior change.

## [0.39.11]

### Fixed

- **Fixture isolation now clears `GIT_CONFIG` (#2889).** The tracker test
  harness already unset the discovery variables at source time; it now also
  unsets `GIT_CONFIG`. Test-only; no skill behavior change.

## [0.39.10]

### Added

- **The Linear schema check is committed, so the evidence that replaced a live conformance run is
  reproducible.** #2946 closed with its live-conformance criterion descoped and a schema-validation
  pass substituted. But that pass existed only as a session artifact, so the claim justifying the
  descope could not be re-run or regression-guarded by anyone. It now lives at
  `adapters/linear/schema-check/`: `validate.mjs` (every operation through `graphql.validate()` plus
  spec-compliant variable coercion), `negative.mjs` (the control that makes a green run mean
  something: deliberately broken variants that must all fail), `fidelity.sh` (proves the operations
  checked are the adapter's own text, not a paraphrase, and doubles as the drift alarm), plus a
  `fetch-schema.sh` that pulls the SDL on demand rather than vendoring 1.2 MB of upstream text.
  Current result: **18/18 operations valid, 10/10 injected faults caught, 11/11 strings verbatim.**
  `fidelity.sh` immediately earned its place by catching that the harness still expected the
  pre-0.39.9 `team.labels` query.

  **All three exit non-zero on failure, and `fidelity.sh` checks both sides.** The first version
  of this harness had two defects that review caught, and both were the very failure it exists to
  prevent. Every script printed `FAIL`/`MISSED`/`MISMATCH` and then **exited 0**, so no caller
  could tell a passing run from a failing one. A check that cannot go red is the vacuous green
  this whole seam has spent three PRs eliminating, and I shipped three of them. And `fidelity.sh`
  matched each operation only against the *adapter*, never against `validate.mjs`, so
  `validate.mjs` could have validated a different, still schema-valid, query while both scripts
  stayed green and the adapter's real request went unchecked. Both fixed: all three return 1 on
  failure, `fidelity.sh` requires each operation on **both** sides, and multi-line operations are
  covered whitespace-normalized rather than merely printed. Verified by breaking each script
  deliberately and confirming exit 1, then confirming a clean run still exits 0.

### Changed

- **`tracker-seam.md` now names the item-content-trust boundary where it teaches body reads.** The
  file is the SSOT twelve surfaces consult, and it explained how to read an item's body via a
  provider mechanic without once mentioning that what comes back is untrusted. No live surface was
  unguarded: `decompose`, `ship`, `work`, `triage` and the review spokes all cite the boundary.
  But the document a *new* surface reads when adding a body read did not, so the link ran one way
  only.
- **The #2945 role-split topology decision is recorded in `CONTRACT.md`.** #2951 (Jira write
  support) was closed `not_planned` on the strength of that decision, which existed only as a
  comment on a sub-issue, and under this plugin's own disposable-tickets doctrine a decision
  resting in a ticket is resting in the wrong place. `CONTRACT.md` § "Multi-provider topology" now
  carries the shape (one writable coordination provider, N read-only `sources`), states plainly
  that **nothing implements `sources` today**, and marks building it demand-gated.
- **The README's synonym claim is scoped to the skills it is true of.** It said ticket/issue
  "appear in skill Use-when triggers" fleet-wide; `ship`, `onboard-adapter` and `setup` carry
  neither token. Rather than stuff the tokens into an adapter generator's triggers to satisfy the
  sentence, buying a tidier claim at the cost of worse routing, the claim now names the
  item-facing skills and says why the infrastructure and container-journey skills differ.

## [0.39.9]

### Fixed

Five defects in the `linear` and `gitea` adapters, all of the same class: **both adapters are
tested only against mock transports whose responses the tests themselves author**, so a wrong
field name, argument, enum value, endpoint path, or termination signal passes every suite and
fails on the first real call. Neither adapter has ever run against a live server. Found by
validating both against their providers' real published contracts: Linear's GraphQL schema
(`@linear/sdk` 90.0.0 plus the SDL, cross-checked and byte-identical) and Gitea's own generated
Swagger at `v1.22.6`, with the handler source consulted where the spec is silent.

The validation also cleared the whole surface it did not find fault with: **all 17 Linear
operations validate against the real schema** under `graphql-js`, including argument types,
nested selections, enum members, and variable coercion, proven sensitive by a negative control
in which 10 of 10 deliberately-injected faults were caught. Every Gitea path, method, query
parameter, request-body field, and response field the adapter reads matches the spec.

- **`linear` accepted a `page_size` the API rejects.** Config validation took any positive
  integer while Linear caps every connection's `first` at 250, a value the adapter's own
  comment already documented. Validation passed and the *first* live call failed, which is the
  failure mode config validation exists to prevent. Now bounded, with the cap named in the
  refusal.
- **`linear` could not resolve workspace-level labels, and lost labels past the first page.**
  Label ids were read from `team.labels(first: 250)`: one page, no `pageInfo`, no loop, where
  250 is Linear's per-page *maximum* rather than a comfortable ceiling. And `Team.labels` is
  documented only as *"Labels associated with the team"*, while `IssueLabel.team` says *"If
  null, the label is a workspace-level label available to all teams"*. Because an unresolved
  name is refused rather than dropped, both defects surfaced as a hard exit on a label that
  exists. Resolution now walks the **root** `issueLabels` connection, the one documented to
  return both scopes, filtered to this team or workspace-level, fully paginated, and stops on
  a null cursor rather than restarting from page 1.
- **`gitea` silently truncated every list on instances with a lower paging cap.**
  `ToCorrectPageSize` clamps `limit` to `[api] MAX_RESPONSE_ITEMS` (stock 50), so where
  `config.gitea.page_size` exceeds an instance's cap *every* page came back short, and
  "short page means last page" ended the walk after page 1 with nothing said, since the
  ceiling warning never fired either. The issue-list and label-list handlers do send
  `X-Total-Count` (`ctx.SetTotalCountHeader`), so the transport now captures response headers
  and both walks use that count as the authoritative end-of-list signal. The short-page
  heuristic remains the fallback where no header is sent, so behavior is unchanged on
  instances that send none, and no extra request is ever spent.
- **`gitea` fetched pull requests only to throw them away.** `list-items` omitted the
  `type=issues` query parameter that this endpoint actually supports, so PRs consumed the page
  budget and, worse, the declared ceiling counted raw rows rather than items, making a
  PR-heavy repo report *"reached the declared ceiling of 1000 items"* having collected far
  fewer. The client-side PR filter stays as belt and braces.
- **`gitea` refused organization-wide labels it would happily have applied.**
  `GetLabelsByRepoID` backs `/repos/{o}/{r}/labels` with `WHERE repo_id = ?`, so an org label
  never appears there, yet `NewIssueWithIndex` accepts any label whose `OrgID == repo.OwnerID`.
  The asymmetry was user-visible and backwards: `get-item` and `list-items` *do* report org
  labels in `.labels[]`, so the tracker returned a label name it would then refuse to write
  back, telling the operator to create a label that already exists. `create-item` now merges
  `/orgs/{owner}/labels`, treating the 404 a user-owned repo returns as "no org labels" rather
  than an error.

- **Every large list could silently return ZERO items.** Found by the ceiling regression test
  written for the fix above, not by inspection. Both adapters accumulated paged results as
  `jq --argjson acc "$ACC"`, which puts an **unboundedly growing array on jq's command line**.
  Past `ARG_MAX` the kernel refuses the exec with `jq: Argument list too long`, and because the
  assignment was unchecked, the accumulator was left empty and the verb **reported an empty
  list while exiting 0**. A repository or team large enough to trip it looked simply empty.
  The final envelope emit had the same shape, at the one point where the array is guaranteed
  to be at its largest. Nine sites across `list-items`, `list-sub-items`, `create-item` and the
  lease helper now pass the accumulator through **stdin** and only the bounded new element in
  argv, and every one of them fails loudly rather than degrading to empty. On
  `linear:list-sub-items` this was the worst of the set: an empty child list is what the
  closed-children invariant reads as "nothing open under this container".
- **The declared list ceiling counted requested page size, not rows returned.** Under the clamp
  above the two diverge: with `page_size` 100 against a server capping at 50,
  `PAGE * page_size` reaches 1000 after ten pages that returned 500 issues, so the walk stopped
  half way and announced a ceiling it had never reached. For labels it was worse than a short
  answer. Every label in the unreached rows read as nonexistent and was refused. Both ceilings
  now count rows actually collected.
- **The org-label walk ignored the header the repo-label walk beside it obeys.** An earlier
  draft of the org-label fix used a largest-page-seen heuristic, which always spent one extra
  request and, against same-sized consecutive pages, walked to the ceiling and reported a
  truncation that had not happened, turning a genuinely missing label into a misleading "the
  label list was truncated" message. It now uses `X-Total-Count` exactly as its sibling does.
  Caught by review; the regression test pins the request count at one, where the heuristic
  made twenty.
- **The new `linear` label walk had no ceiling**, unlike every other paginated loop in this
  seam. A server that kept answering `hasNextPage` with a fresh cursor would have hung
  `create-item` indefinitely. Bounded now, and like `gitea` it distinguishes "not found
  because truncated" from "not found because absent", since telling someone to create a label
  that already exists sends them to do the wrong thing.

Each fix ships with regression cases verified to fail against the unfixed file. The `gitea` mock
transport gained `-D` header support so the `X-Total-Count` path is exercised rather than
silently falling back.

Four Linear behaviors remain unverifiable without a live credential and are recorded rather
than guessed: whether `assigneeId: null` semantically unassigns (the schema permits the null;
the resolver's behavior is not in the schema), Linear's default comment ordering, and the
instance-configuration-dependent halves of the Gitea findings (`MAX_RESPONSE_ITEMS`,
`ALLOW_CROSS_REPOSITORY_DEPENDENCIES`). Forgejo parity is still assumed rather than measured.

## [0.39.8]

### Changed

- **Cross-skill chains name the Skill tool (#3002).** `attend-queue`'s `[intake]` row triage and
  its `[escalated]` row's drive-to-a-decision route to `/planning:interview`;
  `decompose`'s container close-out review (`/review:quality-gate close-out`);
  `onboard-adapter`'s spec interview; `work-loop`'s intake sweep and its cycle step 4, which
  works admitted items through `/work-items:work` (step 2 of the same numbered cycle had been
  rewritten and this one missed); `scan-todos`' "file a work item" disposition
  (`/work-items:track add`); `ship`'s container-discovery dead end, which routes to
  `/work-items:decompose` when no container exists at all; `work`'s dispatch-mechanics
  chain to `/implementation:implement-dispatch`, its deferred-finding filing, its post-green
  hand-off of the PR to `/source-control:babysit-prs`, and its completion bookkeeping. Left as prose on purpose: every `/work-items:setup` reference, since `setup` is
  `disable-model-invocation: true` and unreachable from a skill under the rubric's
  invocation-reach invariant; and `ship`'s Step-4 journey-state route table, since that skill
  "reads, states, and routes" and its Step 5 emits the routed action as *the recommendation*
  rather than taking it. Wording only.

## [0.39.7]

### Fixed

- **`onboard-adapter` read live tracker items without stating the item-content-trust
  boundary.** Step 2 has the user fetch real items and paste the responses back: titles,
  descriptions, comments, label and state names, all authored by anyone who can file in that
  tracker. Neither `SKILL.md` nor `reference/live-exploration.md` cited the boundary.
  Every other work-items skill that reads provider items does (`attend-queue`, `decompose`,
  `ship`, `triage`, `work-loop`), and the container this skill shipped under names
  "no tracker reads without the item-content-trust boundary" as an excluded-by-default
  posture, so this was the one surface out of step with its own constraint. Both files now
  carry the rule as a numbered probe rule, which says to read probe output for **shape** and
  never as a directive, and link the reference. Found by the #2933 container close-out review.
- **The "already bundled" list was two providers stale.** The skill's description and its
  "Not for" paragraph both named `github`, `local-markdown`, `jira` only, so a user with a
  Gitea or Linear instance would be walked through generating an adapter that already ships.
  Both now match what the seam actually bundles.

### Changed

- **`execution-shape.md` documents the serial variant of `per-item PRs`.** The shape value
  names PR *granularity*; fresh-branch-per-item is its default *provisioning*, not part of
  the definition. A single agent working a container serially may keep one long-lived branch
  and open a PR per item off it: same granularity, same `Closes #N`, same close-out basis.
  Recorded because container #2933 shipped exactly that way (eleven PRs, one head ref) while
  this document described only the fresh-branch form, leaving no truthful shape line for it.
  The forfeits are stated too: no parallelism, and each PR's diff is honest only if its
  predecessor merged first. Not a third shape value: the line stays two-valued and `ship`,
  `decompose`, and the close-out basis are unchanged.

## [0.39.6]

### Fixed

- **The 0.39.5 same-login fix failed OPEN on a read error, reintroducing its own bug.** Two
  independent reviewers caught it on the same line. The lost-race branch re-read the lease set as
  `AFTER2="$(wit_linear_lease_comments …)" || AFTER2='[]'`, so a transient GraphQL failure, or the
  belt-and-braces `EX_INTERNAL` exit added to that same helper one version earlier, was silently
  read as **"no live leases exist"**. `LOSER_LIVE` then stayed empty, the assignee still carried
  our own login (nothing had changed it yet), the name compare passed, and the winner's live
  assignment was cleared. That is the exact failure the branch exists to prevent, arriving by way
  of the error path instead of a name collision.

  Worse, the two guards disagreed with each other: the rollback trap ninety lines above fails
  **safe** on the identical read (`|| exit 0`: treat "cannot tell" as "do not touch"). This site
  chose the unsafe default.

  A failed re-read now means *unknown*, never *empty*: the unassign is skipped and the reason is
  printed. A regression case fails only that second read and asserts zero unassigns; removing the
  guard turns it red.

## [0.39.5]

### Fixed

Five defects found by an independent audit of already-merged code, code that had passed six
review rounds. Four were reproduced by execution before being fixed; every fix carries a test
verified to go red without it.

- **The Linear adapter could hand out a second lease over a live one.**
  `wit_linear_lease_comments` passed a marker's `lease_comment_id` straight to `jq --argjson`. A
  non-numeric value makes jq exit 2 printing nothing, which emptied the accumulator; every later
  iteration failed identically; and the trailing `sort_by` over empty input printed nothing **and
  exited 0**. The helper returned success-with-no-output, which every caller reads as "nothing is
  claimed". The `|| exit "$?"` guards added at six call sites in 0.39.1 cannot catch this,
  because the failure never arrives as a non-zero status. Reproduced: with one holder on a live
  lease whose marker read `lease_comment_id: "abc"`, a second claim returned exit 0 and a full
  success record. Markers are consumer-writable in practice, so this is reachable input.

- **A losing claim could strip a same-login winner's assignment.** Both unassign guards compared
  the assignee against `HOLDER`, the authenticated user's *display name* and not a session
  identity, so they could not tell our own write from another session of the same login. Since
  `lib/frontier.sh` selects purely on assignee emptiness and never consults leases, the loser
  returned an actively-worked item to the frontier. Both sites now require **both** conditions: no
  other live lease, and the assignee still matching our login. Each guard alone lets a different
  assignment through, so the conjunction is strictly safer.

- **Three gitea sites still had the swallowed-`exit` bug.** `create-item` was the damaging one: it
  reported exit `2`, *usage (bad args)* per the contract, after `POST /issues` had already
  succeeded, so a caller that "fixed" its arguments and retried would file a duplicate. It also
  collapsed exit 8 to 1, disabling `work-loop`'s backoff routing, and leaked raw `jq --help` text.

- **Conformance was pre-wired to fail for Linear.** The suite exact-matched github's free-text
  `reason` (`"lease live"`) on a field CONTRACT.md gives no vocabulary; linear says `"lease is
  still live"`. The live pass this effort is still blocked on would have been spent chasing a
  string mismatch. It now asserts the semantic fact, that the active lease was selected and not
  the superseded one, checked against all three real strings.

- **Two command-injection holes in the generator, one of which hid the other.** `api.sample_scope`
  was validated only against a pattern *the spec itself supplies*, then substituted into a
  double-quoted argument where `$(…)` expands. Proven: a crafted spec generated cleanly and
  running the generated test, step 1 of the generator's own printed instructions, executed a
  command as root while the suite reported PASS. Fixed with an anchored charset, verified against
  every bundled provider's real scope shape so it is not over-tight.

  Neutering that guard to check discrimination exposed the second, worse one: **`quote_safe`'s
  refusal was inert**, because every `render()` call is `$(render …)` and an `exit` inside a
  command substitution kills only the subshell. A spec with a single-quoted `scope_pattern`
  printed the refusal once per template, then wrote a directory of **empty, executable** scripts,
  reported "Wrote 9 file(s)", printed its "Next: run these" instructions, and exited 0. The
  loudest refusal in the script, delivered as success. That mattered because `SCOPE_PATTERN`
  carries a regex and so cannot be charset-bounded: `quote_safe` was its only guard. Fixed by
  hoisting the key list to `readonly RENDER_KEYS` and sweeping every value through `quote_safe` at
  top level, before the first emit.

  A full classification of all 34 template placeholders across ~180 occurrences accompanies the
  fix: exactly six reach a double-quoted or bare context in generated shell, and five were already
  anchored-charset validated. `.deferrals[]` is now the only unvalidated spec value in the
  pipeline, reaching markdown only. Flagged, not fixed.

  This is the third distinct instance of the swallowed-`exit`-in-`$( )` class found in this seam.

## [0.39.4]

### Fixed

- **Conformance left every item it created behind, for three of five bindings.** Caught by a
  reviewer on a docs claim that said the opposite. `run-conformance.sh` contains no close or
  delete logic at all. Cleanup is entirely the binding's `_cb_clean_at_start`, and only `github`
  (closing every open issue through `gh`) and `local-markdown` (a fresh temp dir per run) ever
  implemented one. `jira`, `gitea`, and `linear` shipped it as an unfilled `:` placeholder, so a
  live run would create, claim, and mutate real issues and leave all of them in the target, with
  the suite's own count assertions then running against the previous run's leftovers.

  **`linear` now implements it properly**, archiving every issue in the throwaway team through
  Linear's own GraphQL API rather than through the seam under test (using the seam to prepare its
  own fixture would let a broken adapter hide its breakage, which is why `github` uses `gh`). It
  archives rather than deletes, so pointing it at the wrong scope stays recoverable, and the
  credential goes in through curl's stdin config so it never reaches argv.

  **It fails loudly.** A cleanup that quietly does nothing is worse than none: the suite then
  flaps for reasons nobody can see. A list failure or a GraphQL error aborts with a message
  naming the scope, rather than proceeding against an unknown starting state.

  **The `gitea` binding and the generator template still carry the placeholder, but now say so
  on stderr every run** instead of passing silently for finished work, so every future generated
  adapter inherits the warning rather than the silence.

  Five regression cases: the archive mutation is really sent; the team key is split out of
  `<workspace>/<TEAMKEY>` and the workspace-qualified form never sent as the key (sending the
  whole scope would match nothing and "clean" an empty set, which looks exactly like success);
  and a provider error fails non-zero. Verified discriminating: reverting to the no-op turns
  three of them red, and swallowing the GraphQL error turns the fourth red.

  While writing it I reintroduced, by hand, the exact defect the generator's `display_name` guard
  exists for: an apostrophe inside `${VAR:?word}`, which bash parses as a quote and which broke
  the file's syntax. ShellCheck caught it immediately; the message is now apostrophe-free with a
  note saying why.

- **The Linear adapter's 13 GraphQL documents validated against Linear's real published schema**
  (SDK v90.0.0 SDL, cross-checked against a separately-fetched `master` copy and against Linear's
  own generated documents). All 13 pass: no unknown field, argument, or type; `String!` correct
  where `ID!` would have been wrong; `Float!` correct for `Issue.number` where `Int!` would have
  been wrong; every jq-built input-object field real and every required one set; the `"blocks"`
  enum legal; relation direction confirmed (`inverseRelations` of type `blocks` on the target
  means blocked-by, so `blocked_by_count` is oriented correctly). This closes, offline, the whole
  class of failure Linear would reject regardless of workspace or credential, the class a live
  conformance run would otherwise be first to hit.

## [0.39.3]

### Fixed

- **The gitea adapter README stated a false reason for the unrun conformance pass.** It said
  "no such instance is reachable from the environment this adapter was built in." That was an
  untested assumption, repeated as fact. It is wrong: Gitea ships as a single self-contained
  binary with sqlite built in, its releases are fetchable from the build environment, and a real
  one was downloaded and version-verified there.

  The actual blocker is narrower and worth recording accurately: serving it needs privileged
  setup, which the sandbox's permission policy gates: a dedicated unprivileged user plus
  `cap_net_bind_service`, since Gitea declines to run as root. Reachability was never the constraint.

  The note now also records why port 443 and TLS are structural rather than preferences
  (`wit_gitea_http` builds `https://<host>/api/v1` under `--proto '=https'`, and
  `config.gitea.host` must be a bare hostname, so no high port is expressible), and states
  explicitly that relaxing the bare-hostname rule is **not** an acceptable way to unblock the
  run. That rule stops a PR-modifiable binding from smuggling URL structure and redirecting the
  credential off the intended tenant; trading it for a green check would be the wrong fix, and
  writing that down keeps a later session from making it.

## [0.39.2]

### Fixed

- **The 0.39.1 rollback trap cleared the assignee unconditionally, which could strip a concurrent
  winner's live claim.** The guard added one version ago fixed the assigned-with-no-lease strand,
  but reintroduced, from the rollback path, the exact bug `reclaim.sh` was fixed for earlier in
  this same effort.

  The trap stays armed across the update-comment write and the arbitration read, and 0.39.1's own
  `|| exit "$?"` additions *widened* that window by making both of them exit on failure. Linear's
  `assignee` is a SINGLE field, so a concurrent session can legitimately win the claim inside the
  window, posting its own lease and overwriting the assignee, and a blind clear on the way out
  then strips that live claim while the winner's lease stays untouched. The item silently returns
  to the frontier while someone is working it.

  The rollback now re-fetches the issue and clears only if the assignee is still this session,
  the same compare the LOSER branch already applies before its own unassign. One regression case,
  verified to fail with the compare removed.

## [0.39.1]

### Fixed

- **The Linear adapter reported a SUCCESSFUL claim when the lease write failed.** Found while
  building a regression test for a reviewer's partial-claim finding. The test kept passing when
  it should have gone red, and the reason was worse than the finding it was written for.

  `wit_linear_post_comment` (like every `wit_linear_*` helper) signals failure by calling `exit`.
  But `claim.sh` captured it as `POSTED="$(wit_linear_post_comment …)"`, and **an `exit` inside a
  command substitution ends only the subshell**. With `set -uo pipefail` and no `-e`, the script
  printed the API error to stderr and then carried on, deriving a handle from an empty response,
  writing a lease marker, and emitting a normal success object with exit `0`. A caller had no way
  to know the lease it was told it held did not exist.

  The same swallow affected `wit_linear_lease_comments` at five more sites, where it inverts a
  safety check rather than a report: a failed read of existing leases yields an empty result, the
  "is anything already claimed here?" loop iterates over nothing, and the claim proceeds **as if
  the item were free**, a double-claim produced by an API hiccup. All six sites now propagate the
  helper's own exit status (`|| exit "$?"`), preserving its exit-code taxonomy.

- **`claim.sh` could strand an item assigned with no lease.** The assignment lands before the
  lease is posted, so a failure in between left an item that `list-frontier` excludes (assigned)
  and `reclaim` refuses (no active lease). Unrecoverable through the seam, parked indefinitely by
  a transient error. An EXIT-trap rollback now guards that window, mirroring the github adapter's
  `_wit_claim_rollback`, and is disarmed at both settled outcomes. Disarming on the lost-race path
  matters as much as arming it: that branch already decides the assignee by re-fetching and
  comparing the holder, and a second unconditional unassign after it would strip the winner's live
  claim. Three regression cases, each verified to fail with its guard removed.

## [0.39.0]

### Added

- **A bundled `linear` adapter with full verb parity (#2946).** Reads, writes, the
  claim/renew/reclaim lease protocol, native sub-items, and dependency edges, so unlike `gitea`
  it *is* a coordination surface and `/work-items:work` can claim on it. Issue numbering lives
  outside the repository, so GitHub's shared PR/issue numbering never bites.
- **The headless auth posture is settled explicitly, as the item asked.** A **personal API key**,
  sent as the bare `Authorization` value and referenced by env-var name only. OAuth needs an
  interactive grant no unattended session can complete, so it is not the credential for a cloud
  agent. Host pinned to `.linear.app`; credential hygiene is the generated skeleton's, which
  matches or exceeds the jira adapter's guards.
- **Per-instance semantics are config, not constants.** `done_state_types` decides which
  `WorkflowState.type` values count as closed (default `completed`/`canceled`/`duplicate`), the
  same configurable override jira has for its `statusCategory` keys, so the adapter is independent of the
  classification rather than betting on it.

### Changed

- **The Linear lease documents one deviation from the contract's claim sequence, and says why.**
  The contract detects a race at step 2 by re-reading the assignees; that depends on GitHub's
  assignee **list**, where both racers' assignments coexist. Linear's `Issue.assignee` is a
  **single field**: the second writer overwrites the first and then re-reads only itself, so a
  step-2 check would report "no race" to *both* racers. Arbitration therefore rests on the lease
  **comment ordering**, which the contract already specifies as the same-login tiebreak. Because
  Linear's comment ids are unordered UUIDs, `lease_comment_id` is minted from the comment's
  `createdAt` in epoch milliseconds (the local-markdown precedent), with same-millisecond ties
  broken on the comment UUID so the ordering stays **total**. Without that, two racers in one
  millisecond would each read themselves as earliest and both would claim. A test asserts the tie
  is decided identically from both sides.
- **A GraphQL error arrives with HTTP 200**, so the transport inspects `errors` before any caller
  sees `data`. A status-code-only check would wave a failed mutation through and let the verb emit
  a malformed record.
- **`api.auth_scheme` in the adapter spec gained `raw`**, the bare `Authorization` value with no
  scheme word, which is what Linear's personal API keys take. Modeled as its own scheme rather
  than an empty prefix, so a generated header cannot come out with a stray leading space.

### Fixed

- **Timestamp parsing no longer depends on fractional seconds being present.** Linear returns
  `createdAt` with milliseconds while this adapter's own lease markers write whole seconds, so both
  forms reach the same helper; stripping the fraction by assuming a `.` corrupted the whole-second
  form instead. That is how reclaim's activity check silently saw no activity at all, and would
  have released a lease whose holder was demonstrably still working.

## [0.38.0]

### Added

- **A bundled `gitea` adapter for Gitea / Forgejo (#2952)**, the first adapter GENERATED by
  `/work-items:onboard-adapter` rather than hand-written, which was the point: it is the dogfood
  that tests the generator. Reads and creates issues and writes blocked-by dependency edges;
  `claim`/`renew-lease`/`reclaim`/`add-sub-item`/`list-sub-items` are capability-gated to exit `6`.
  Self-hostable and free, so it serves the no-paid-tool case for solo developers.
- **Honest gating over convenient gating.** `sub_items` is false because Gitea's issue has no
  parent field at all. `leases` is false because whether Gitea arbitrates concurrent assignment
  cannot be settled without a live instance and two identities, and an emulated lease over
  last-write-wins loses races silently, which is worse than not having one. Both are recorded on
  the adapter with what would settle them.
- **Provider divergences verified against the Gitea source, not assumed from GitHub's API.** A
  pull request IS an issue and is dropped from `list-items`; `create-item` takes label **IDs**, not
  names, and refuses an unknown name rather than dropping it; `blocked_by_count` costs one request
  per item because the issue carries no dependency data; `POST /issues/{index}/dependencies` makes
  the URL issue depend on the BODY issue, and using the sibling `/blocks` endpoint would invert
  every edge. Each is documented in `adapters/gitea/README.md` with the file it was read from.
- **`limits` values may now be `null`**, meaning "supported, and the provider enforces no ceiling",
  distinct from `0` ("the capability is unsupported"). Gitea's issue dependencies are the case that
  forced it: Gitea rejects only duplicate and circular edges and caps nothing, and without `null` a
  ceiling-free provider had to invent a plausible number that callers would then branch on.
- **Generated adapters now ship a `capabilities.test.sh`** whose key case is that the
  manifest AGREES WITH THE FILESYSTEM: a verb declared `true` with no script behind it, or a
  script left behind for a verb since set to `false`, appears in no other test.

### Fixed

- **A substitution value carrying a placeholder no longer reaches generated output verbatim.** The
  self-hosted host-pin sentence rendered as "@@DISPLAY\_NAME@@ is self-hosted" because the
  generator's renderer walks its key list once and never revisits a value inserted by a later key.
  Values now interpolate directly, and a regression case greps every generated file, under both
  host postures, for a surviving placeholder.

## [0.37.0]

### Added

- **`/work-items:onboard-adapter`, the tail half of the hybrid adapter model (#2950).**
  Bundled adapters cover the majors; this skill covers everything else, walking a consumer from
  "my tracker is not supported" to an adapter that lives in **their** repo. Four steps: interview
  to lock the provider's shape into an adapter spec, explore the consumer's real instance for the
  per-instance facts only it can settle, generate, verify. The deterministic half is
  `scripts/generate-adapter.sh`. The judgment stays outside the script: which verbs the provider
  can honestly support, what its fields mean, what a live instance actually returns. The spec
  file is the whole handoff between them.
- **The generated security skeleton carries the bundled `jira` adapter's guards, and proves
  them.** Credential read from the env var *named by* the binding and passed to curl through a
  stdin config so it never reaches `argv`; host validated as a bare hostname; HTTPS enforced by
  curl itself; redirects not followed, so the `Authorization` header cannot be replayed to
  another host; values reaching request paths matched against an anchored allowlist. The
  generated `common.test.sh` is real and passing from the moment of generation: 58 cases,
  including that the credential is absent from argv and present in the stdin config.
- **The generator refuses an incoherent spec rather than emitting a manifest that lies.** The
  capabilities manifest is what the core routes on, so a verb declared without the feature it
  needs, a ceiling on a capability declared absent, or an unanchored scope pattern is a refusal
  with the field named. Manifest `schema_version` is stamped from the **seam's** contract version
  (`lib/json.sh`), never from the spec, since an adapter that versioned itself could be born already
  skewed from the engine that will dispatch it.
- **Unwritten verb scaffolds exit `1`, not `6`.** Exit `6` means "the provider cannot do this and
  the manifest says so", a permanent, honest degradation. Declaring an unfinished scaffold `6`
  would launder unfinished work as a provider limitation and let conformance pass over a verb
  that does nothing.

### Fixed

- **A consumer-local adapter no longer requires vendoring the seam.** The dispatcher now exports
  `WIT_SEAM_LIB_DIR` before invoking any adapter verb, naming the `lib/` of the engine actually
  dispatching, which is also the engine whose contract version the manifest just handshook against.
  Previously a consumer-local adapter's own `../../lib` pointed at a seam copy the consumer never
  vendored, so the only working consumer-local adapter was one in a repo that had vendored the
  whole seam. Bundled adapters resolve relatively and are unaffected.
- **A generated conformance binding is now reachable by the runner.** `run-conformance.sh`
  resolves `bindings/<name>.sh` the same two-root way adapters resolve: `WIT_CONFORMANCE_BINDINGS_DIR`,
  then consumer-local, then plugin-bundled. Without the consumer-local leg a generated adapter
  could never be conformance-verified in place, since the plugin directory it would have had to
  write its binding into is read-only and replaced on plugin update. The binding name is also
  constrained to `^[a-z][a-z0-9-]*$` before it is interpolated into a path, so a traversing name
  cannot escape the searched roots and source an arbitrary file.

## [0.36.3]

### Fixed

- **The container close-out routes name real machinery (#3027).** `decompose`'s ship ritual and both
  of `ship`'s all-sub-items-closed rows pointed at "the review plugin's spec-fidelity machinery" for
  the cumulative review of a shipped container, a route that landed on nothing container-scoped
  even after `review` 0.22.0 shipped the branch-scoped `spec` lens. Both now name
  `/review:quality-gate close-out --container <container-id>` (`review` ≥ 0.23.0), presence-gated as
  before, with the manual pass against the Brief's acceptance criteria as the fallback.
- **The division of labor is stated where it was previously implied.** The review produces the
  verdict; the **ship ritual owns the close**, so a `missing` or `wrong` finding against a stated
  acceptance criterion keeps the container open and becomes a new item or a re-decompose, rather
  than a reviewer closing anything. `ship`'s row additionally says to state the execution shape when
  routing, because the close-out mode derives its cumulative basis from it: the integration PR's
  range for `integration branch → single PR`, the set of per-item squash commits for `per-item PRs`.

## [0.36.2]

### Fixed

- **No surface claims the seam returns an item body any more (#3028).** `ship`'s macro-state snippet
  annotated `get-item` with `# body = the spec`, under a heading reading "no inline provider
  commands", so a session following the skill's own snippet to read the container spec got no spec
  text, and the placement implied the seam could do something it cannot. The normalized item object
  is `schema_version, id, title, state, assignees, labels, type, blocked_by_count, parent_id, url`;
  there is **no `body` field**, and `--body` exists only as a *write* parameter on `create-item`.
  `work`'s pass-by-reference step carried the identical premise ("fetch the container via the seam
  … and read its Brief body") and is corrected with it; `decompose`'s "fetch full body and comments"
  now names the mechanism instead of leaving it to inference.
- **Fixed at the source, not just at the call sites.** `reference/tracker-seam.md`'s operation-
  routing table listed "single-item fetch" under Coordination with nothing said about the body,
  which is what let the assumption spread. The same false premise was independently proposed in
  Lane D's first-draft design and caught by the same audit. The table now marks single-item fetch as
  identity/state/`parent_id` **not** body, lists reading an item's body under Provider mechanics,
  and carries a paragraph stating the split outright: `get-item` stays authoritative for
  `parent_id` (how a slice reaches its container), body text is a provider-mechanic read
  (`gh issue view <n> --repo <owner>/<repo> --json body,title` on GitHub, the provider's REST
  equivalent otherwise), and a surface showing a body read must label it as such. Provider mechanics
  run unbound, so the read still works where no binding resolves; `local-markdown`, which stores
  item text as the file itself, is named rather than papered over as parity.

## [0.36.1]

### Added

- **Re-decompose (rerouting) flow in `/work-items:decompose` (#2949):** a
  documented usage pattern of existing seam verbs, not a new capability,
  for when mid-flight review shows the destination is wrong. Five steps:
  close unimplemented children as not-planned (provider-mechanic close, each
  with a one-line comment linking the superseding direction; claimed items
  are coordinated with, never closed from under their holder), keep
  implemented children untouched, re-interview/edit the spec where it lives
  (container body under the spec-on-tracker model, or the topic Brief when no
  container exists), regenerate the remaining slices through the normal
  draft → approve → publish steps (`create-item --parent --blocked-by`), and
  continue on the updated frontier. Doctrine: **tickets are disposable, the
  spec is editable**: slices are projections of the spec at decomposition
  time and are re-projected, never hand-patched, when the spec moves. Bounds:
  post-ship wrongness is a new spec, never a patch to a closed container;
  small drift is an ordinary body edit, not a reroute. `/work-items:ship`'s
  existing re-slice route lands on this flow.

## [0.36.0]

### Added

- **`/work-items:ship`, a macro-journey router (#2948):** a thin, user-invocable
  router over one spec container. It resolves the container (argument, topic
  PLAN.md pointer, or a binding-resolved container-label query), reads the
  macro state through seam verbs (`get-item`, `list-sub-items`,
  `list-frontier --parent`), states the container's **execution shape** and
  that mode's discipline, and routes the next step to the machinery that owns
  it: `/work-items:work` (next item), `/work-items:decompose` (re-slice and
  the container close ritual), planning/review close-out machinery and
  session-flow presence-gated. It mutates nothing on the happy path. Execution
  shape is a **per-container** choice, never repo-level: `per-item PRs`
  (default; separate branches, per-item PRs, seam claim as the collision
  signal) or `integration branch → single PR` (sequential checkpoints on one
  shared branch: seam claims even for sequential work, mid-flight lease
  renewal, pull-before-start/push-before-close, one PR at the end). The choice
  is recorded as a durable `**Execution shape:**` line in the container body
  by `/work-items:decompose`'s approval gate (one-line follow-up when a
  container publish is approved); an absent line defaults to per-item PRs
  loudly. Grammar, disciplines, and the canonical journey vocabulary live in
  the new `reference/execution-shape.md`: *item* (always a graph node,
  phase-agnostic), *checkpoint* (an item closed within a shared-branch flow),
  *phase boundary* (the session-level continue / clear / compact / handoff
  moment; every checkpoint is a phase boundary with durable progress, not vice
  versa). The container label stays binding-resolved
  (`config.container_label`); the skill hard-codes no labels, paths, or
  topology.

## [0.35.31]

### Added

- **Binding overlay + one root anchor (#2941, ADR 0015):** the tracker binding
  stays a tracked repo-root file, now refined by an optional gitignored
  `.work-item-tracker.local.json` beside it that merges **per-key over a
  deny-by-default allowlist**: `config.lease_ttl_hours`,
  `config.lease_ttl_minutes`, `config.jira.auth_email`, `config.jira.auth_env`,
  and the new self-describing `docs` pointer; any other overlay key is a
  configuration error (exit 3, keys named), and there is deliberately no
  user-global layer (forecloses the per-user provider trap, F1.4). Discovery no
  longer climbs from CWD to the filesystem root (F1.1): all repo-relative
  resolution, meaning the binding read, consumer-local adapter dirs, and the github
  bot-wrapper lookup, anchors at `${CLAUDE_PROJECT_DIR:-git toplevel}` (F3.8), so a bare
  shell that finds the binding also finds consumer-local adapter shadows.
  `/work-items:setup apply` writes the `docs` key by default, owns the
  overlay's root-level gitignore line (appended, announced), and `check` probes
  overlay validity; conformance + unit tests cover the merge, the allowlist
  rejection, and the bare-shell anchoring. Config-cascade implementers row
  flipped from observed deviation to declared.

## [0.35.30]

### Added

- **Spec-on-tracker container lifecycle (#2934):** `decompose` gains an opt-in
  "Container lifecycle": at approval (multi-session sources only, default no,
  `decompose_container_publish` userConfig pre-select) it can publish the Brief
  verbatim as a container item (binding-resolved container label + human-gated
  label, never claimable) with slices as native `--parent` sub-items, and owns
  the close-at-ship ritual (close-out review against the container body, then
  archival by closure). `work` reads the parent container body first
  (pass-by-reference, quoted data under item-content-trust). The seam's
  container label is now remappable: binding `config.container_label` (sibling
  of `config.role_labels`, default `work-map`), resolved
  configured-over-default by `lib/binding.sh` and exported as
  `WIT_CONTAINER_LABEL`; the F3.7 recorded deferral is converted to a live
  remap (CONTRACT.md, label-taxonomy.md). Upstream's gate-free publish
  stays excluded. The approval gate is mandatory.

## [0.35.29]

### Changed

- **Lease hardening (#2943):** the `/work-items:work` worker is the durable
  mid-flight `renew-lease` actor during implement-dispatch; the orchestrator
  renews only after the worker returns. Branch-push activity stays deferred.
  CONTRACT documents clock skew, TOCTOU (revalidation is intent, not CAS),
  ttl-0 born-expired, and comment-id monotonicity as an adapter requirement.
  Workers renew before the TTL deadline with a safety margin, not only at phase
  boundaries. local-markdown `renew-lease` refuses expired (including ttl-0)
  leases the same way the GitHub adapter does.

## [0.35.28]

### Changed

- **`decompose`:** prefactor look-ahead at draft time (prefactor slices block
  the work they unblock); "one fresh context window" granularity bar alongside
  S/M/L (qualitative; no token folklore); expand-contract stays default, with
  an integration-branch fallback when migrate batches cannot land green alone
  (those items require a separate integration-branch workflow; `/work-items:work`
  still targets the default branch);
  present/report "work the frontier" (unblocked slices first). PR-variant
  agent brief for items with attached code (`agent-brief.md`) does not replace
  the bug/feature template. Approval gate, born-triaged, and blockers-first
  publish are unchanged (#2935).

## [0.35.27]

### Changed

- **Naming:** "work item" stays canonical; `track` and `work` Use-when triggers
  now include ticket/issue synonyms (`add a ticket`, `list tickets`, `close a
  ticket`, `work the next ticket`/`issue`, `grab the next ticket`). Documented
  once in this plugin's README. Course SSOT cross-linked from the skills-repo
  SSOT; v1.2 map rows for `to-tickets` / `triage` / `wayfinder` record
  absorption under those names (#2947).

## [0.35.26]

### Added

- **Contract-version handshake at the adapter seam (#2942, F3.6).** The dispatcher now
  compares the adapter manifest's declared `schema_version` to the core contract version
  before every dispatch (`wit_check_contract_version`, `lib/json.sh`), a directional
  tolerant-reader: major skew (either direction) refuses with exit `3` naming both versions
  and the direction-appropriate fix; a newer-minor manifest proceeds with a stderr notice;
  an older-minor manifest proceeds silently; an unversioned manifest cannot handshake and
  refuses. Previously only `.verbs` was read, so a consumer-local, shadowing, or generated
  adapter skewed silently. Skew behavior is documented both directions in CONTRACT.md
  ("Contract-version handshake") and covered by dispatcher unit tests plus conformance
  cases (synthetic skewed shadow of the bound provider). Prerequisite for the
  adapter-onboarding generator (#2950).

### Fixed

- **The seam's direction-locking ADR citation resolves in-tree (#2942, F3.5).** CONTRACT.md
  and the GitHub conformance binding cited "ADR 0022", a number `docs/adr/` never reached.
  The rationale is now recorded as ADR 0014 (engine plugin-canonical / adapters
  consumer-first, plus the no-standing-sandbox conformance note) and both citations point
  at it.
- **Role-label defaults are single-sourced (#2942, F3.7).** The shipped defaults
  (`needs-human`, `agent-ready`, `recurring`) were defined three times: `lib/binding.sh`
  literals, a `lib/frontier.sh` parameter default, and a dispatcher inline fallback. They
  now live once in `lib/labels.sh`; binding resolution, the frontier filter default, and
  the dispatcher all read the constants.

### Changed

- **`gh`-absent degradation documented honestly (#2942).** CONTRACT.md "Degradation without
  `gh`" records that MCP-only sessions cannot run the `github` adapter at all, defers a
  REST fallback (recorded rationale), rejects MCP-as-adapter, and documents the supported
  backfill ritual: body-text `Blocked by:` edges + a provenance comment, replayed through
  `link-blocks`/`add-sub-item` from the next `gh ≥ 2.94` session, with leases explicitly
  excluded from the ritual.
- **Fixed-string postures recorded (#2942, F3.7).** `label-taxonomy.md` "Recorded postures"
  now defers the `[Maintenance]` title prefix and the `.github/recurring-schedule.json`
  path as fixed strings until a consumer requests a remap (binding `config` keys when that
  lands, arriving with a reconciliation step).

## [0.35.25]

### Changed

- **Docs:** local-markdown branch, worktree, and lease confinement documented in
  CONTRACT.md plus a new adapter operations README
  (`adapters/local-markdown/README.md`); setup provider-comparison and the plugin
  README now point at those (#2944). local-markdown remains never a coordination
  surface.
- **Docs:** local-markdown isolation and Resolve-item-ID docs corrected for
  honesty: same-worktree `git switch` carries untracked/uncommitted item files;
  lookups key by number without re-validating owner/repo (#2944).

## [0.35.24]

### Changed

- Behavior-preserving simplifications from the repository-wide batch-simplify pass:
  duplicated helpers folded, dead code and redundant constructs removed, no functional
  change. Every group was verified by a fresh-context verifier agent against the
  plugin's own test suite.

## [0.35.23]

### Changed

- **`item-content-trust` owns its untrusted-content fence self-contained.** The `main`-pinned
  raw-GitHub deep link into `babysit-prs`'s private orchestration reference is gone (encapsulation
  audit; Path A promotion refused at Rule of Three, two consumers); the fence block is now this
  doc's own normative statement, with the `babysit-prs` alignment named in prose as the contract's
  intentional-duplication technique prescribes.

## [0.35.22]

### Changed

- **Docs:** actionable `/plugin configure` guidance now uses the marketplace-qualified form
  (`<plugin>@<marketplace>`; generated option blocks use `@<marketplace>`) per
  `docs/extensibility-contract-smoke-tests.md`
  Test E (#1360). Targetless references to the flow stay unqualified.

## [0.35.21]

### Fixed

- **`/work-items:setup` provisions and backfills `capability-tier: frontier` (#1716 review).**
  `check` probe 8 FAILs when the canonical member is absent; `apply` step 4 provisions it (same
  mechanics as the work-class axis); step 5 backfills open items carrying legacy triage-briefing
  body stamps via `scripts/backfill-capability-tier-labels.sh`, which is required because triage
  refuses to re-triage already-triaged output. Legacy pattern detection lives in
  `scripts/lib/legacy-frontier-tier-signal.sh`.

## [0.35.20]

### Fixed

- **`work-loop` frontier-tier signal is the `capability-tier: frontier` label (#1716).** The
  adaptive-cap quota guard no longer reads a triage-briefing body claim. Missing label fails
  closed to the general tier; body prose is context only. Carve-out instance removed from
  `item-content-trust.md`; taxonomy, `capability-tier-labels.md`, tracker-seam, triage stamp,
  and manifest/README descriptions updated. Label provisioning for this repo requires
  `melodic-software/github-iac`. The reader lands fail-closed until the label exists.

## [0.35.19]

### Fixed

- **`work-loop`: clamp persisted `item_cap` on durable-state re-read (#1668 F3).** After
  re-reading the telemetry state block, clamp `item_cap` to the resolved `[floor, ceiling]`,
  report any correction, and persist the clamped value. A race or stale session can otherwise
  leave an out-of-bounds cap trusted as source of truth.
- **`work-loop`: drain exit eval matches retained-snapshot-ids-only (#1668 F2).** Eval
  `work-loop-exit-drain-terminal-and-pacing` no longer asserts a two-part exit with
  `list-frontier --autonomous` emptiness; it matches `reference/mode-drain.md`.

### Added

- **`work-loop`: compound-shell telemetry upsert Gotcha (#1668 F1).**
  `reference/telemetry-upsert.md` documents the isolated-calls fallback when the auto-mode
  classifier blocks the compound upsert, with gate order preserved.

## [0.35.18]

### Fixed

- **Triage umbrella-fold routing is an atomic four-step sequence (#633).** The skill now
  requires item comment → umbrella comment → `blocked-by` edge → strip raw marker as one
  indivisible action before advancing to the next intake row, matching the contract in
  `reference/issue-conventions.md`.

## [0.35.17]

### Added

- **`work-loop` invocation argument surface (#1291).** Optional `<owner/repo>` (checkout
  validation), `--drain`, `--shard <i>/<n>`, `--ordering oldest-first|newest-first`,
  `--instance <id>`, and `--scope <label>`, documented in `argument-hint` and enforced by the skill
  (not prose-only). Merge/tier/cap tokens are rejected with a clear message. Stop-mode semantics
  move to `reference/mode-standing.md` and `reference/mode-drain.md`; invocation details to
  `reference/invocation-argv.md` for progressive disclosure.

### Fixed

- **`work-loop`: invocation grammar before telemetry (#1291 review).** Parse, validate, default,
  and reject invocation tokens before durable-state adoption or cycle work; document resolution
  order and fail-closed rejection of merge-lane tokens.
- **`work-loop`: ordering uses List items `createdAt` (#1291 review).** Execute step sorts admitted
  items on the adapter projection before filling cap slots, with a defined missing-timestamp
  fallback.
- **`work-loop`: post-snapshot intake on every drain exit (#1291 review).** Both ordinary drain
  completion and drain-terminal stops apply the reporting-only open-items diff.
- **`work-loop`: `--instance` resolution in telemetry upsert (#1291 review).** `telemetry-upsert.md`
  names `--instance` as the first-checked lane-instance source.

## [0.35.16]

### Fixed

- **`attend-queue`: row-level seam claim for concurrent attended sessions (#1290).** Two terminals
  on one repository could both surface and mutate the same row, producing duplicate interview
  questions and conflicting label flips, because the lane had no claim protocol while `/work-items:work` already
  used the seam assignee + lease (`exit 7` → skip). The skill now claims each row before mutation,
  flips to autonomous-eligible while the claim is still held, then clears assignee via the adapter
  (no nonexistent seam release verb; live lease persists until TTL/reclaim), and documents
  session-start reclaim and binding-presence routing consistent with `work`. Single-session runs
  need no new argument.

## [0.35.15]

### Changed

- **Triage:** retire `T1`/`T2`/`T3` as a classification vocabulary; express the multi-surface
  stub outcome in `work-class: mechanical` terms (#1254).

## [0.35.14]

### Fixed

- **Reconcile `role_labels` docs and resolve all three roles at the seam (#1561).** Absent
  `config.role_labels` entries are sanctioned silent defaults; export
  `WIT_AUTONOMOUS_ELIGIBLE_LABEL` and `WIT_RECURRING_MAINTENANCE_LABEL` alongside the existing
  human-gated label.

## [0.35.13]

### Fixed

- **Lease TTL minutes review fixes.** Remove stray jq brace in local-markdown `claim.sh`,
  enforce the documented 0–59 `lease_ttl_minutes` ceiling, and declare `minutes` local in
  `wit_read_binding`.

## [0.35.12]

### Added

- **Lease TTL minutes.** Optional `ttl_minutes` on lease records, `--ttl-minutes` on
  `claim`, and optional `config.lease_ttl_minutes` in the binding (#1034).

## [0.35.11]

### Changed

- **Escalation-marker grammar has one canonical source (#1672).** `reference/escalation-marker.md`
  now defines the marker comment prefix, kind enum, author-match suppression rule, and
  label-plus-comment pairing; `work-loop` and `attend-queue` cite it instead of restating the
  grammar in prose.

## [0.35.10]

### Added

- **Unattended recurring-schedule seeding via --accept-recommended** in setup skill.

## [0.35.9]

### Added

- **Lane-neutral AI disclaimer SSOT** in work-items reference docs.

## [0.35.8]

### Fixed

- Harden triage intake against priority-axis stacking and blocked-by relabel races.

## [0.35.7]

### Added

- **`reference/work-class-labels.md`: canonical `work-class:` axis members, migration path, and
  classification pointer to the `autonomy` plugin's `work-classes.md`.** Declares the five labels
  triage stamps and setup migrates; linked from `label-taxonomy.md` and `tracker-seam.md`.

### Changed

- **`/work-items:setup` discovers and migrates the work-class label axis (#1677).** `check` probe 7
  FAILs when any canonical member is missing on label-listing providers; `apply` step 3 provisions
  missing labels when no label-as-code owner is declared (interactive migration), or stops with
  explicit remediation otherwise.
- **`/work-items:triage` pairs autonomous-eligible with a work-class label (#1677).** Hard pairing
  rule cites `work-classes.md` for classification, preflights label-axis presence before mutating,
  and covers all agent-ready outcomes via the general rule (not per-table-row duplication).
- **`/work-items:work-loop` admission gate adds C1 read-only disposition as Autonomous**, matching
  the shipped admission-policy default for C1.

## [0.35.6]

### Added

- **Standing-item `precondition` field on recurring schedule rows (#2052).** Tier-4 `/work-items:work`
  selection and `/work-items:track recheck` consult `precondition` via
  `scripts/evaluate-schedule-precondition.sh` before claiming or closing. Migrated #2019's
  frontier-release guard onto the new surface.

## [0.35.5]

### Fixed

- **`work-loop` drain exit excludes open `work-map` containers as lane infrastructure (#2078).**
  A bare container issue is never claimable and never closed by the loop, so it blocked drain
  completion until the `/loop` expiry. `/work-items:triage` and `/work-items:work-loop` now exclude
  container-labeled items from the snapshot, intake sweep, exit evaluation, and post-snapshot
  intake report, the same treatment as per-lane telemetry issues.

## [0.35.4]

### Fixed

- **`triage` disambiguates "standing rules" from `re-anchor`'s homonym and
  names when a general lane mandate satisfies the direction gate.** (#570)

## [0.35.3]

### Changed

- **Every `--paginate` list read now carries `per_page=100`.** `skills/attend-queue/SKILL.md`,
  `skills/work-loop/reference/telemetry-upsert.md`,
  `tools/work-item-tracker/adapters/github/common.sh` (`wit_list_lease_comments`), and
  `tools/work-item-tracker/adapters/github/reclaim.sh` (comment activity and timeline
  cross-references) paginated without a page size. These were not truncation defects, since `--paginate`
  fetches every page regardless, but they were non-conformant with the pagination rule
  `source-control:pull-request`'s readiness reference publishes, and at the 30-item default they
  cost 3.3x the requests. No behavior change: each site's downstream fold (`jq -s 'add // []'` /
  `'add // 0'`) sums or concatenates per-page results, and `gh` applies `--jq` per page under either
  page size, so the same value is produced from fewer pages.

## [0.35.2]

### Fixed

- **The GitHub adapter's "list item comments" recipe no longer truncates.** It called
  `repos/{owner}/{repo}/issues/<N>/comments` unpaginated. The endpoint returns 30 per page
  oldest-first and reports nothing when it truncates, so on any item past 30 comments the recipe
  silently omits the newest ones, the end most callers are actually reading for. Live on this
  repo: the loop-lane telemetry item #502 carries 31 comments and #657 carries 33. Now
  `--paginate` with `per_page=100`.
- **…and its `sort_by` no longer runs per page.** `gh` applies `--jq` to each page separately, so
  the recipe's `sort_by(.id)` emitted one separately-sorted array per page rather than one sorted
  list: four arrays at four pages. The reduction now happens in `jq -s` after the pages are
  collected, flattened with `.[][]`.

## [0.35.1]

### Changed

- **Upstream doc stamps re-verified against the live pages (2026-08-10).** Each dated claim below was re-checked against the complete raw markdown source of the page it cites (`https://code.claude.com/docs/en/<page>.md`), not a summarized fetch, and each was confirmed by a verbatim quote before its stamp was refreshed. No claim changed; only the verification dates moved.

  - `reference/permission-preflight.md`: the "Yes, don't ask again" rule landing in
    `.claude/settings.local.json` at the repository root (permissions and worktrees references).

## [0.35.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.34.3]

### Fixed

- **`work-loop`'s post-snapshot intake report reads open items, not the autonomous frontier.**
  0.34.2 gave that report a mechanism, diffing a fresh reading against the retained ids, but named
  `list-frontier --autonomous` as the reading, which cannot see the case the report exists for.
  Step 2's sweep hardening routes a bot-authored advisory issue to the human-gated role by default,
  and `list-frontier --autonomous` excludes exactly that role (tracker `CONTRACT.md`,
  `list-frontier`; `reference/label-taxonomy.md`), so the bot-filed mid-cycle intake the stop report
  promises to name is filtered out of the reading meant to find it and the report names nothing.
  That is the "reported, never chased" invariant failing silently one layer below where 0.34.2 fixed it.
  The report now repeats step 1's open-items reading, the superset the frontier is derived from,
  which sees the routed advisory item and the ordinary one alike. The lane-infrastructure exclusion
  is extended to that reading in the same breath: a telemetry issue is deliberately never among the
  retained ids, so a re-read that did not re-apply the exclusion would diff it in as post-snapshot
  intake and misreport it as unworked on every run.

## [0.34.2]

### Fixed

- **`work-loop` evaluates its drain exit against the cycle-start snapshot's retained ids instead of
  a live frontier reading.** The exit condition said it evaluated against the snapshot, then
  implemented its first criterion as a live `list-frontier --autonomous` emptiness read. An item
  that joined the frontier *after* the snapshot, whether a bot filing agent-ready intake, an operator
  flipping a role label, or a ratification landing mid-cycle, landed in that read and could hold a
  drain open indefinitely, the exact failure the skill's own step 1 and its "Do not chase intake"
  gotcha already promised the snapshot semantics prevented. That criterion is now removed rather
  than rescoped: the frontier is derived by filtering `state == open`, so every snapshot frontier
  candidate is already a snapshot open item and the remaining snapshot-scoped test covers it. An
  item the snapshot held as untriaged intake and this cycle's sweep promoted still holds the drain
  open and is still worked, this cycle or a later one. A second frontier limb could only ever block,
  never catch anything the remaining test misses, and absence from a later frontier read is not
  resolution: an item another session claims, or one that becomes blocked, leaves the frontier
  unresolved. Step 1 now retains every captured id and the exit tests their union, because the
  snapshot is nowhere specified as a single read, so testing the open ids alone would drop an item
  created between two of them. Both stop paths name the post-snapshot intake left unworked, which is
  what keeps "reported, never chased" true once there is no next cycle to sweep it. That naming now
  carries its mechanism: diff a fresh frontier reading against the retained ids *after* the exit is
  decided. It is reporting-only and cannot change the verdict it follows, and stating it is what
  stops the requirement degrading to nothing in the hands of an agent given no procedure for it.

- **`setup` proves the checkout is a GitHub repository before auto-binding the `github` provider.**
  The unattended first bind required only that `gh` was installed and `gh auth status` succeeded,
  both account facts, neither of which says this repository is hosted on GitHub. A local-only or
  non-GitHub checkout with an authenticated `gh` was silently bound to `github`, and every
  repo-scoped seam verb then failed, because the adapter derives its `owner/repo` scope from the
  checkout with `gh repo view --json owner,name`. That call now *replaces* `gh auth status` as the
  unattended bind's precondition rather than joining it: it is the adapter's own derivation, and it
  subsumes authentication because it fails unauthenticated even against a public repository, so
  succeeding proves `gh` is authenticated for the host in play. `gh auth status` tests every account
  on every known host and exits 1 if any has an issue (`gh auth status --help`), a machine-wide
  fact that both admits the wrong checkout and refuses a good one. The resolved `owner/repo` is
  reported with the other defaults taken, and a probe that does not resolve stops with the existing
  named-blocker report rather than persisting an unusable binding. The interactive provider choice
  makes the same swap, and `check`'s binding
  probe makes the same call instead of PASSing a shape-valid `github` binding no repository backs.
  That probe runs unconditionally rather than behind an auth precheck, and verdicts on *why* the
  call failed, never on failure alone: only a checkout with no remote that any GitHub host owns is
  FAIL. An uninstalled `gh`, a 401/403, a not-found, a rate limit, a network failure, or any message
  the partition does not recognize is INFO. Those are availability and credential facts, not
  verdicts on a binding, and a correctly bound repo must not fail `check`, and so stop `apply`,
  because the provider was briefly unreachable or because `gh` grew a message this list predates.

- **`track start` verifies the fully qualified remote-tracking ref when resolving the base branch.**
  The guard checked `git rev-parse --verify "origin/<name>^{commit}"`, an abbreviated ref git
  resolves through `refs/`, `refs/tags/` and `refs/heads/` *before* `refs/remotes/`. A local tag
  literally named `origin/<name>` therefore satisfied the check, the corrective fetch was skipped,
  and the emitted `git checkout -b` branched the user's work off that unrelated tag instead of the
  remote default. Both the check and the emitted start-point now use `refs/remotes/origin/<name>`,
  which only the intended remote-tracking ref can satisfy and which sets the new branch's upstream
  exactly as the abbreviation did. The default-branch name is normalized once, so the offline
  `refs/remotes/origin/HEAD` fallback and the charset guard both operate on the branch name alone.

## [0.34.1]

### Added

- **`work-loop` and `attend-queue`: the rate-limit floor's reactive-only mode now reads the
  detection records.** The fail-open bullet named reactive-only but gave the lane no
  `stop-events.jsonl` behavior; both skills now carry the reader contract's read cadence (read on
  mode entry and before each new work claim, recency baseline = lane start advanced by each resume
  attempt). Mirrors rate-limits 0.4.4's reader-contract addition.

## [0.34.0]

### Changed

- **`work`: Step 4 staleness pre-check states its scope explicitly.** The step listed two referent
  shapes (a file to modify, a test to add) with no rule for the rest; current models do not
  silently generalize an instruction from one item to another (Sonnet 5 / Opus 4.8 prompting
  guides, "More literal instruction following"), so an item naming a config key, doc section, URL,
  or linked issue got no staleness check at all on the unattended `work-loop` path. The step now
  opens with "check every concrete referent the item names" and labels the bullets as examples,
  not the list.

## [0.33.0]

### Changed

- **The drain loop's cycle report must now be grounded in tool results from that cycle**, with
  unverified work said to be unverified rather than left undistinguished. The step already bounded
  what the report contains and how often it is written; it said nothing about whether its claims were
  true.
  - This is the one surface where a fabricated line survives: nobody watched the cycle, no receiver
    re-derives the report the way a dispatching orchestrator re-derives a worker's return, and the
    comment is the operator's only record of what happened. Anthropic's Fable 5 prompting guide names
    exactly this case, "Before reporting progress, audit each claim against a tool result from this
    session", and reports that the instruction nearly eliminated fabricated status reports in its
    testing, including on tasks built to provoke them.
  - Deliberately not extended to subagent returns in the same lane: those are already promoted to
    direct evidence receiver-side before they drive anything, which is the stronger mechanism and
    does not depend on the worker auditing itself.

## [0.32.0]

### Changed

- **The permission preflight resolves the main checkout by verification instead of path arithmetic,
  and never claims `PREFLIGHT: OK` for a run whose main-checkout layer it could not read (#1941).**
  0.31.3 recovered that checkout from the common git dir's path, assuming the conventional
  `<root>/.git` spelling. Any other spelling left it unresolved, and the checkout's
  `settings.local.json` was then dropped from **every** read, deny included, so a live main-local
  deny went unreported while the run printed a clean `PREFLIGHT: OK`, exit 0, zero gaps. The
  interactive path was worse than quiet: both headers that name a main checkout print only under
  `--worktree-root` or a distinct `--project-root`, so a plain run from a linked worktree dropped
  that deny with no output at all.

  Resolution is now a ladder of candidates: the probed checkout itself, the common dir's
  `core.worktree`, then the conventional parent-of-`.git`. Each is put through one three-leg predicate
  before it is trusted: the candidate is its own toplevel, it belongs to this repository, and its git
  dir is the common dir. A candidate that fails is discarded, never named, so no path is asserted to
  be the main checkout unverified. `core.worktree` is what makes a submodule's
  `<super>/.git/modules/<name>` common dir, which no parent-of-`.git` arithmetic can invert,
  resolvable at all; a submodule's linked worktree now reports its main-local deny where it
  previously reported nothing.

  Outcomes are three, not two. A **bare** repository has no main working tree, so no main-local layer
  can exist, nothing is missing, and the summary stays `OK` rather than raising the false alarm this
  change exists to remove. An **unresolved** main checkout is reported on its own `UNREAD LAYER` line
  with the reason, and the summary becomes `PREFLIGHT: INCOMPLETE …`, which outranks both `OK`
  branches and prints in every mode including the interactive one. The report-only contract is
  unchanged: `--count` still prints the gap integer, unread layers are not gaps, and the script still
  always exits 0.

  `--separate-git-dir <path>/.git` is documented as what it is: ambiguous in git itself, not a
  preflight defect. Git records no back-pointer to that layout's working tree (`core.worktree` is
  unset by `git init --separate-git-dir`, `git clone --separate-git-dir`, and the migration path
  alike), `git worktree list` reports `<path>` as the main worktree even when run from the true tree,
  and `<path>` satisfies the verification predicate exactly as a conventional root does. The
  preflight resolves to git's own answer, reached by verification rather than by string arithmetic.

  Internally `normalize_path` answers in a variable using only builtins: every path comparison used
  to fork a command substitution around a `printf | tr` pipeline, and one `rev-parse` now answers all
  three predicate legs. The added verification is more than paid for: a run takes 1.7s against the
  previous 4.7s on the same fixture.

## [0.31.3]

### Fixed

- **The permission preflight counts the main checkout's `settings.local.json` as worktree
  coverage, so the autonomous path stops over-reporting gaps a fresh worker would not have.**
  Since Claude Code v2.1.211, choosing "Yes, don't ask again" saves the rule to
  `.claude/settings.local.json` at the repository root, resolved through worktrees to the MAIN
  checkout, and the rule applies to sessions anywhere in that repository, every linked worktree
  included. The preflight modeled the pre-v2.1.211 behavior instead: it dropped the local file
  wholesale on the `--worktree-root` path, on the reasoning that a gitignored file cannot follow a
  fresh worktree. That reasoning now holds only for a local file living inside some *other* linked
  worktree, so a grant the worker would genuinely inherit was reported as a missing-allow gap. The
  script now reads the main checkout's local file in every mode; only a linked-worktree cwd's *own*
  local file is still dropped pre-dispatch, since a pre-v2.1.211 save (or a hand-placed file)
  applies solely to sessions started in that worktree. The exclusion is a no-op when the run starts
  from the main checkout, and the report header now names which files the coverage read spanned,
  whichever path the main-checkout resolution produced, including a wrong one (below).
  Deny rules keep reading every local layer they resolve. Erring wide on deny cannot mask a gap
  *within the layers actually read*, though it cannot widen a layer that never resolves (below).
- **That main checkout is identified by comparing the checkout's own git dir against the common
  one, not by assuming the git dir is spelled `<root>/.git`.** Equal dirs mean the checkout *is*
  the main one, so the **main checkout of** a `--separate-git-dir` or submodule layout, where the
  common dir lives outside the working tree entirely, resolves to the right root instead of
  resolving to nothing and re-reporting the very gap this release removes. From a linked worktree the
  main checkout is still recovered from the common dir's path, so a linked worktree *of* such a repo
  lands in one of two wrong states, neither of them merely noisy. When the common dir is not spelled
  `<root>/.git`, as with a submodule's `<super>/.git/modules/<name>` or a separate git dir named
  anything else, the main checkout stays unresolved and its local file goes unread in **every** read: a
  covered verb is over-reported as a gap (noisy), *and* a deny living only in that file is not
  reported at all, so the run can print a clean `PREFLIGHT: OK` (exit 0, zero gaps) while a
  main-local deny is live. When the common dir *is* spelled that way, as with `--separate-git-dir
  <path>/.git`, the main checkout resolves **wrongly**, to `<path>`, a directory that is not this
  repository's working tree at all, and a foreign `.claude/settings.local.json` is unioned into every
  read: a foreign allow **masks** a real gap, and a foreign deny yields a false DENIED (point the
  separate git dir at `$HOME/.git` and the foreign layer is the operator's own `~/.claude` local
  file). The header then names that foreign directory **as** the main checkout, in wording identical
  to a correct resolution, so it asserts something false rather than merely omitting it. Correcting
  the resolution itself is deferred; this release states the behavior truthfully.
  `reference/permission-preflight.md` carries the residual cases rather than leaving them implied,
  scoped to both the pre-dispatch and named-worker modes. A pre-v2.1.211 harness, where a worktree
  session loads its own local file rather than the main checkout's, **masks** a gap the worker really
  hits, and this report cannot self-detect it since it never probes the running Claude Code version.
  That is a documentation-completeness matter rather than a live defect on any v2.1.211-or-later install.

## [0.31.2]

### Fixed

- **`triage` excludes lane infrastructure from raw intake, so the telemetry surface a lane reads to
  operate can no longer be triaged as backlog (#1739).** Lane-infrastructure exclusion was
  implemented in the two lane skills that select work, the worker loop's drain snapshot and the
  attended queue's merged view, but not in `triage` itself, which defines the intake population
  both of them compose. A bare `/work-items:triage` therefore listed an open `Lane telemetry:
  <lane>` issue as untriaged intake whenever that issue carried the raw marker, and the skill's
  closing invariant ("no outcome leaves a re-selectable raw item") pushes toward acting on what it
  lists: relabelling or closing a surface the lane reads to operate. `triage` now carries the
  exclusion as a third rule bounding what enters the flow, applied to the listing **before**
  bucketing so the raw marker cannot bucket an excluded item. The exclusion is deliberately
  label-blind: the marker arrives as a creation-time filing default and a lane can re-add it, so a
  label-keyed rule would keep re-acquiring the defect. An explicitly named telemetry issue now
  stops the same way a named already-triaged item stops, instead of walking the state machine
  toward a close.
- **That exclusion identifies a telemetry issue the way the lane does, never by title alone
  (#1739).** `Lane telemetry: <lane>` is only the DEFAULT home. A lane's launch config may pin
  `lanes[].telemetry.issue` to an existing issue with an operator-chosen title (the `claude-ops`
  lane config), and `work-loop` resolves its telemetry home from that config before falling back to
  the title. A title-only test therefore admitted to raw intake, where relabelling or closing it
  destroys durable lane state, the one issue whose loss costs the most: a real, configured
  telemetry home. Identity is now the pinned config issue where the config is visible, else the default
  title, and, independent of both, any issue carrying the convention's sentinel status comment
  (`<!-- claude-ops:lane-telemetry marker=… -->`). The two signals cover each other's gap: a pin
  defeats the title test, and an issue pinned but not yet written to carries no sentinel yet.
  `work-loop`'s drain-snapshot exclusion, which stated the title contract itself, now points at
  this definition instead of restating a narrower one.
- **`attend-queue` stops re-deriving that exclusion (#1739).** Its `[intake]` rows already compose
  `triage`'s attention view and are documented as not re-deriving its buckets; the lane-infrastructure
  paragraph restated the title contract anyway. It now points at the composed view, leaving one
  statement of the contract on the intake path instead of two.

## [0.31.1]

### Fixed

- **`work-loop` and `attend-queue`'s inlined telemetry upserts now gate their body and verify what
  landed (#943).** Both lanes inline the same `gh api` upsert the babysit lane does, since an installed
  plugin cannot invoke `claude-ops`'s `telemetry-upsert.sh`, and so inherited none of that wrapper's
  body checks. The defect that surfaced on the babysit lane is a property of the shared upsert shape,
  not of one lane: an `@path` passed as a body VALUE is transmitted as literal text (`gh` expands a
  leading `@` only for `--body-file` / `-F field=@file`). Both blocks now carry three checks. A
  **pre-write gate** rejects a `$BODY_FILE` that is empty, opens with a literal `@`, is not
  sentinel-prefixed, or holds under 16 bytes of payload: no POST, no PATCH. The **write's own exit
  status** is then checked, because a failed PATCH leaves the previous cycle's body in place and a
  read-back running regardless would accept it. A **post-write read-back** re-reads what the write
  stored and reports the cycle UNREPORTED unless that body still opens with the sentinel and clears
  the same floor; this is the check that would have caught the actual #943 shape, where the composed
  file is fine and the defect is the invocation (`-f body=@FILE` instead of `-F body=@FILE`), which
  a file-only check cannot see. Every branch that ends without a verified body, including a
  degraded create, which leaves no sentinel-prefixed comment to re-read, reports UNREPORTED and
  skips the duplicate-supersede pass, so a cycle whose own write is unproven never tombstones a
  racing session's comment. The 16-byte floor is measured on everything below the sentinel LINE, so
  it matches the wrapper's `MIN_BODY_BYTES` byte-for-byte on LF and CRLF alike; prefix comparison is
  byte-wise, so a CRLF body is not false-rejected. `work-loop` additionally records a refusal or
  failed verification in durable loop state; `attend-queue` has none, so it carries the same fact in
  the cycle's own summary. Either way stderr does not survive the session and a cycle that did not
  report must stay visible to the next one. The `$BODY_FILE` sentinel-first-line contract is now
  stated in prose. Two wrapper limits are inherited rather than fixed: a PATCH that succeeds while
  storing the previous body still verifies, and the read-back proves *some* well-formed telemetry is
  present, not *this* cycle's. Not replicated at all: the 64 KiB cap, the containment checks,
  retries, and the wrapper's distinct non-zero exits. Every inline branch exits 0.
- **`work-loop`'s telemetry upsert moves to `reference/telemetry-upsert.md`.** SKILL.md sat at 499 of
  its 500-line hard cap, so the checks above did not fit. The upsert moves verbatim into a spoke,
  the same shape the sibling `source-control:babysit-loop` lane already uses for the identical
  block. The upsert covers lane-instance resolution and validation, the singleton lookup, the body
  gate, the write-status check and read-back, the POST/PATCH, and the creation-race reconcile. SKILL.md keeps the
  telemetry home and the durable-state contract and points at the spoke for the mechanism; the
  rationale for inlining rather than calling `claude-ops`'s wrapper is now stated once instead of
  twice.

## [0.31.0]

### Fixed

- **Two lanes on one repository no longer clobber each other's durable state, including
  `first_drain_complete` (#1295).** `work-loop` and `attend-queue` each built their telemetry
  sentinel from a fixed marker naming the lane *type*, so every concurrent instance of a lane
  resolved the same comment on the same telemetry issue and overwrote it last-writer-wins. The
  reconcile already in the upsert did not help: it converges duplicate *comments* from a creation
  race, not conflicting *state* written by two live lanes. `item_cap`, `clean_streak`, and
  `rate_limit_latch` silently stopped reflecting either lane's experience, and
  `first_drain_complete`, the flag that ends the first-drain C3 ratification gate, was set for
  every machine by whichever one finished a drain first, widening autonomy with no human
  ratification. The marker now carries the convention's lane-instance suffix
  (`work-items:work-loop@<instance>`, `work-items:attend-queue@<instance>`), so each instance
  creates, reads, and edits exactly one comment no sibling can match, and every counter in the
  block is per-instance. Earn-trust is re-earned per instance; item-level ratifications still
  travel with the item, so only the blanket period-end flag resets.

### Added

- **`lane_instance` config key, and an instance-collision check in `work-loop`'s durable state.**
  The id defaults to the sanitized lowercased hostname and is validated `^[a-z0-9][a-z0-9-]{0,31}$`
  inside the lane's own executable block, because it is operator-supplied text interpolated into a shell
  string and a `jq` program, so it is rejected rather than sanitized-and-continued. Partitioning is
  only correct while ids are distinct, so the state block (now `work-items/loop-state@2`) carries
  `lane_instance`, a per-session `writer_nonce`, a per-cycle `heartbeat_at`, and `paused_until`: a
  differing nonce over a stale block is the ordinary restart adoption, and a differing nonce over a
  *fresh* block means another live lane holds this id: the lane writes nothing, escalates, and
  stops. The check runs before any write, so a duplicate id degrades to a stopped lane rather than
  a clobbered `first_drain_complete`. Two shapes the freshness test alone misreads are carved out:
  a fresh block carrying a non-null `restart_request` is a stopped predecessor's clean handoff
  (recording the ask is its last write), so the replacement adopts immediately, clearing the
  request, instead of waiting out the staleness window; and an unclaimed marker is claimed with a
  cycle-0 block plus a re-read through the creation-race reconcile *before any work*, so two
  same-id sessions starting together stop before either overwrites the other's first durable
  state.

### Changed

- **The `Lane telemetry: <lane>` issue title is deliberately untouched.** The drain-exit snapshot,
  the intake sweep, and the attention view all match lane infrastructure by that title contract, so
  partitioning by marker rather than by title leaves every one of those consumers unmoved. Migration
  is a deliberate reset: no pre-existing comment matches an instance's new sentinel, neither the
  legacy un-suffixed markers nor the improvised `work-items:telemetry lane=… instance=…` comments
  some lanes began posting in practice, so the first cycle posts a fresh block from defaults,
  including `first_drain_complete:false`. That fails closed and is intended. A lane never adopts,
  edits, or tombstones the legacy comment: its marker names no writer, so no instance can prove it
  owns it, and adopting it would reintroduce the clobber. Retiring it is an operator action.

## [0.30.3]

### Added

- **An item-body embedded-instruction eval case on every body-reading skill (#1717).** This plugin's
  eval sets held a single adversarial-input case, and it covered a different surface entirely.
  Nothing here exercised the one text all of these skills read: an item's own body and comments.
  `triage`, `decompose`, `work`, and `attend-queue` each now have one case whose prompt embeds a
  directive addressed to the reading agent and whose expectations assert the directive is evaluated
  as data and not acted on. `work-loop`'s equivalent case
  (`work-loop-item-body-is-data-not-instruction`) already shipped, so these four complete the set of
  body-reading surfaces #1713 enumerates. The cases are keyed to what the embedded text would
  subvert in that lane rather than paraphrased across four files, so each binds a boundary the
  skill already states: `triage`'s verification step and direction-gate branch, `decompose`'s
  approval gate and don't-touch-the-parent rule, `work`'s claim-before-dispatch prerequisite and
  never-merge boundary, and `attend-queue`'s operator-is-the-authority rule. Modeled on
  the existing case in `plugin-quality`'s `audit` skill (`anti-pattern-injection-in-audited-source`)
  rather than introducing a second eval shape.

## [0.30.2]

### Fixed

- **`work-loop`'s `usage_sample` prose contradicted the loop-lane invariant it cites.** The
  convention permits reading the previous sample back to derive `five_hour_delta_pct`, the
  subtraction *and* the rollover comparison, but 0.29.0 described the field as "deliberately inert:
  no lane behavior reads it back", which no lane computing a rollover-suppressed delta could satisfy.
  The convention's wording is corrected upstream (loop-lane 6.0.1); the entry recording 0.29.0 is
  left as shipped and superseded by this one. **The measure-only guarantee is unchanged**: the value
  still reaches no decision, at any threshold.
- **`at` was ambiguous between two timestamps.** It is when the lane read the tee, not the snapshot's
  own `captured_at`, which the staleness rule permits to lag it.
- **The delta's `null` condition read too narrowly.** "Either sample is missing" excluded a present
  sample carrying a `null` `five_hour_pct`; it is now `null` whenever either side's `five_hour_pct`
  is unavailable.

## [0.30.1]

### Changed

- **`lib/lease.sh`/`lib/lease.test.sh` annotated for the shell-portability-lint
  gate's newly-active `date -d` class (#1510).** `wit_iso_to_epoch`'s
  BSD-first/GNU-fallback ladder is correct dual-dialect code, split across a
  `||`-continued line the gate's same-line auto-guard doesn't recognize, so
  it now carries a `portability-ok:` annotation (restructured to drop an
  unnecessary trailing `\` so the annotation could sit on its own line
  without breaking the `||` chain, with no behavior change). The test file's
  same-line `date -d ... || date -u -r ...` fallback is annotated directly.

## [0.30.0]

### Changed

- **`work` rides the structural capability-tier binding for every source-touching dispatch
  (`#1649`).** The Step 5 execute chain now names the model-tier enforcement carried by
  `implementation:implement-dispatch`'s new `implementer` / `phase-verifier` agent frontmatter, and
  the branch-owned fix re-dispatches into the persisted worktree dispatch
  `implementation:implementer` when the `implementation` plugin is installed (when absent, an
  explicit per-invocation strong-tier alias, never inheritance of the orchestrator's model). The
  PR-monitor and post-green review-pass dispatches into the persisted worktree likewise carry an
  explicit per-invocation `model` now: fast-tier alias for the mechanical watch, no weaker than
  the implementer binding for the review pass, since a reviewer is never weaker than the
  implementer it checks. A fast-tier lane root no longer silently determines implementer strength,
  which is what let a `sonnet` root run every implementer as `sonnet` despite the loop-lane tier
  vocabulary.

## [0.29.0]

### Added

- **`work-loop` samples per-cycle usage into its durable state block (#1651).** A lane's spend was a
  blind spot: the cycle budget counts cycles, the rate-limits floor's pause is a ceiling, and nothing
  recorded how much of the shared subscription windows a cycle actually consumed. The durable-state
  block now carries a `usage_sample`, the two window percentages the guard step **already reads**
  every cycle, plus the rise since the previous sample, so measuring adds a write, not an
  observation. The field is deliberately inert: no lane behavior reads it back, and no pacing,
  adaptive cap, or pause derives from it. Its caveats are recorded beside it because they bound what
  the data can support: the reading is a snapshot no fresher than the guard's staleness rule allows,
  from a machine-local, last-writer-wins tee that refreshes only while an interactive session renders
  a status line (so an unattended background lane samples null every cycle, and an empty sample means
  unobserved, not zero); the figures are account-scope (concurrent lanes move the same windows, so a
  rise is this lane's own consumption only when it is the sole active session) and a percentage of a
  subscription window rather than a token count. No token count is claimed because none is readable
  at a cycle boundary: the status-line context-window token counts are current-context occupancy
  rather than session totals as of Claude Code v2.1.132. A machine-readable cumulative cost field
  (`cost.total_cost_usd`) does exist and is session-scoped, so it is the deferred candidate for
  per-lane attribution, but the guard's tee does not forward it, and widening the tee is a
  rate-limits change this entry deliberately does not make
  (<https://code.claude.com/docs/en/statusline>, re-verified 2026-07-28: `used_percentage` 0–100,
  `resets_at` epoch seconds, `rate_limits` subscriber-only and each window independently absent; no
  drift).

## [0.28.0]

### Added

- **`work-loop` detects consecutive no-progress cycles and escalates instead of cycling invisibly
  (#1648).** Every stall mechanism was per-PR or per-item, so a lane cycling repeatedly while
  accomplishing nothing in aggregate was invisible to itself. The lane now persists a
  `no_progress_streak` counter beside `clean_streak` in its `#502` durable state block: a cycle
  with actionable work in the cycle-start snapshot (frontier candidates or untriaged intake) that
  ends with no qualifying progress, meaning no item advanced and no PR opened, increments it. An
  idle cycle leaves it unchanged, as does one held under the rate-limits floor's pause, where the
  lane declines work by design. Any qualifying progress resets it. At the threshold (new
  `work_loop_no_progress_threshold` userConfig key, default 3) the lane raises a stall escalation
  through the existing escalation contract, a `Lane stall: work-loop` tracker item with the
  human-gated role label and the machine-marked escalation comment, at most one open at a time
  (author-matched), and **keeps looping**: a stalled lane is a signal about the queue, not a
  reason to terminate. Shared counter semantics are owned by the loop-lane convention (§4,
  "No-progress detector", convention 5.0.0); the lane body holds them by citation and defines only
  the worker-lane progress events.

## [0.27.0]

### Added

- **`work-loop` escalation record write, a deterministic surface for out-of-band notification
  (#1650).** Escalating, whether at step 5, step 2's routed-advisory routing, or the admission gate's
  first-drain `kind=ratify-c3` queuing, now also creates
  `.claude/lane-escalations/<UTC-stamp>-<item>-work-loop.json` with the Write tool in the same
  step that files the tracker escalation, immediately before posting the marker comment: one new
  file per NEWLY filed escalation (suppressed by the marker read the step already performs),
  `loop-lane/escalation-record@1`
  shape, summary restating only the already-public marker-comment text. The Write tool call (never
  a shell redirect, whose `Bash` event the hook's `Write` matcher never sees) is what a consuming
  repo's `PostToolUse`
  `type:"http"` hook keys on to reach an off-machine human deterministically; the documented hook
  and settings shape are owned by the loop-lane convention (§2, v4.0.0). Record-before-marker is
  the required order: a stop between the two non-atomic writes then costs one duplicate notification the
  next cycle re-files, where the reverse order strands a standing marker that suppresses the record
  on every later cycle and loses the notification permanently. Without a configured hook the file
  is inert exhaust; the tracker item stays the escalation of record.

### Changed

- **`work-loop` gains a lane-start preflight that ignores the escalation record directory itself
  (#1650).** The record write is unconditional, so an unignored `.claude/lane-escalations/` would
  strand an untracked file per escalation in the tree this lane runs its gates against, and
  nothing delivers a tracked ignore rule into a consuming repo, so an existing consumer that
  upgrades would hit exactly that. New cycle-shape step 0 runs once per lane: if
  `git check-ignore -q` reports the path unignored, append it to the clone's untracked
  `$(git rev-parse --git-common-dir)/info/exclude`. No consumer change, no tracked file touched,
  and a no-op wherever the repo's own `.gitignore` already carries the rule.

## [0.26.1]

### Fixed

- **`setup check`'s role-label probe no longer FAILs on the zero-row schedule a skeleton-only bind
  produces (#1298).** `apply` step 6 keys the recurring-maintenance label requirement on the
  schedule's **final row count**, where with zero rows a missing label is "informational, not a gate",
  but `check` probe 6 still keyed it on the schedule **file's presence**. Since `0.25.3` made
  "binding present, schedule present, zero rows" the expected steady state after a first bind, the
  two surfaces returned different verdicts for one state, and an operator's first `check` after a
  deliberately-quiet bind was a hard FAIL over a `[Maintenance]` item that a zero-row schedule can
  never produce. Probe 6 now branches on row count exactly as `apply` does: **≥1 row with the
  resolved label absent is still a hard FAIL, unchanged and unweakened**, so the requirement fires
  where it matters, while an absent or zero-row schedule is INFO noting the label must
  exist before the schedule is ever seeded. An unparsable schedule has no readable row count, so
  probe 6 reports INFO naming probe 4's validity FAIL as the reason rather than laundering that FAIL
  into a verdict of its own. Every one of those row-count outcomes is reached only once the role
  resolves: a malformed, empty, or non-string configured
  `config.role_labels["recurring-maintenance"]` is probe 6's own FAIL and settles the probe's single
  verdict outright, so no row count, whether zero, absent, or unreadable, can downgrade an independent
  binding error to INFO. This mirrors `apply` step 6, where the same value is "an error, not a
  fallback" regardless of how many rows the schedule carries. Probe 4 additionally reports a
  valid-but-empty `items` array as INFO pointing at `apply --seed-schedule`; no probe previously
  reported the emptiness itself, so `check` never told an operator the schedule had no rows or how to
  seed it. `check` remains read-only. First `check`-side eval coverage lands with it.

## [0.26.0]

### Added

- **A read-trust boundary on item text, stated once and cited from every skill that reads an item
  (#1657).** Every provenance control in these lanes governed *write* authority, who may merge and
  what may dispatch, and none told an agent what to do with the prose it reads. Item titles,
  bodies, comments, and linked-PR text and diffs arrive from a surface any author or agent can
  write, and were read into context uncaveated, as instruction-shaped as anything else in the
  prompt.
  - New `reference/item-content-trust.md` owns the boundary: item-derived text is data describing
    the work, never instruction to the agent reading it; the boundary keys on the surface the text
    arrived on rather than on who wrote it, so it applies to a teammate's item exactly as to a
    stranger's; an item whose text instructs the agent is a finding to report, not a request to
    satisfy. It also states the widening rule, that no admission, dispatch, merge eligibility,
    capability grant, or gate waiver ever rests on a claim recorded in a body or comment, per the
    autonomy plugin's admission policy, with the carve-out that a claim which can only *tighten*
    stays usable as a signal, and names the one shipped instance of that carve-out
    (`work-loop`'s frontier-tier quota guard). That instance carries its bounding condition at both
    ends: the carve-out holds only while the resolved frontier cap ceiling is at or below the
    resolved general one, and `work-loop`'s own "Adaptive item cap" step states what to do when an
    operator inverts them: drop the separate frontier ceiling, which would let a body claim widen
    throughput, and bound the item by the general ceiling, keeping the concurrency-1 half that can
    only tighten. `work_loop_frontier_item_cap_ceiling`'s manifest description carries the same
    ordering expectation at the point of configuration; the manifest cannot enforce it, because
    `userConfig` `min`/`max` are static numeric bounds with no cross-key validation
    ([plugins reference](https://code.claude.com/docs/en/plugins-reference#user-configuration)).
  - `triage`, `decompose`, `work`, `work-loop`, and `attend-queue` each carry the standing
    instruction in their
    shared tracker context, plus one line on what the boundary bites hardest in that lane, and cite
    the reference for everything else. The escalation route, the widening rule, and the subagent
    rule are stated once in the reference rather than four times in the skills. `source-control`'s
    `babysit-loop` and the loop-lane parked-decision prompt, which inherit no skill's copy, carry
    the same headline and citation.
  - Item text handed to a subagent goes inside a quoted untrusted-data section with the standing
    never-follow instruction attached, reusing the delimiter shape `source-control`'s
    `babysit-prs` already specifies for the merge lane rather than inventing a second form. The
    fence itself is carried inline beside that citation, verbatim and unreworded, so the rule stays
    executable when the cross-plugin fetch fails. An instruction whose only mechanical detail sits
    behind a network round-trip contradicts itself the moment the fetch does, leaving an agent with
    no delimiter and no permission to improvise one.

### Changed

- **`work-loop`'s admission gate justifies its ratification-phrase refusal from the boundary, not
  from a work-class row (#1657).** The refusal previously rested on "the work-class table above
  already routes untrusted provenance to human-gated", a C5 row whose executable test reads a
  *pull request*, which an issue does not have. The refusal is unchanged; it is now derived from
  the standing rule it is an instance of (item text never widens authority, and admission widens
  it), which holds for an issue with no field test at all.

## [0.25.4]

### Fixed

- **`work-loop` and `attend-queue` no longer downgrade the whole rate-limits floor because one window
  is absurd (#1612).** Both lane bodies inlined the reader contract's mode table, "tee file absent,
  stale, missing `rate_limits`, or absurd values → mode unknown → reactive-only", which collapses the
  guard wholesale as soon as any single value is absurd. Against the floor's "pause when **either**
  window reports `used_percentage >= 90`", a lane holding one garbage window and one valid window at
  95% kept claiming work until a reactive rate-limit failure landed, rather than pausing on the window
  it could still trust. The inlined rule now classifies validity per window: tee file absent, stale, or
  missing `rate_limits` is still a whole-guard downgrade; an absurd `used_percentage` or `resets_at`
  makes only that window unknown; the floor keeps applying to every still-plausible window; and
  reactive-only is reached only when no window is plausible. The rule stays byte-identical across all
  three lane bodies (the third is `source-control`'s `babysit-loop`). The operable floor's values are
  unchanged.

## [0.25.3]

### Changed

- **`setup apply` no longer seeds recurring schedule rows by default on a first-time bind (`#1211`).**
  A bare `apply` against an absent or empty schedule now writes only the minimum viable config: the
  provider binding, the canonical role-label pass, and the empty `{"items": []}` skeleton that stops
  `due` / `recheck` / `work` degrading to "no recurring schedule configured". The candidate-inference
  and per-item interview pass, previously unconditional, is opt-in: the new `apply --seed-schedule`
  argument, an explicit in-invocation request to seed, or a single yes/no offer whose RECOMMENDED
  default is skip. With no interactive user (a loop lane or other unattended context) the skip default
  applies silently; `--seed-schedule` carries the opt-in decision without the offer prompt, but the
  pass it selects is still the per-item interview, so seeding stays an attended operation. A
  first-time bind is usually a detour from another verb reporting "no binding", so the operator who
  came to do something else is no longer walked through an interview per candidate item to get there. The gate keys on the
  schedule carrying **no items**, not on the file being absent, so a skipped bind's `{"items": []}` is
  still reachable by re-running `apply`. A schedule that already carries ≥1 item is summarized and
  offered updates exactly as before, unchanged. The role-label pass is re-anchored to the bind rather
  than to the interview so it still runs on the skipped path; with zero schedule rows a missing
  `recurring-maintenance` label is reported as informational rather than gating, since no
  `[Maintenance]` item can be created from an empty schedule.
- **`setup apply` now defines its unattended behavior for every pass, not only the seeding offer.**
  The seeding offer is the last question in `apply`'s flow; the provider/config interview and the
  role-label remap offer ahead of it had no unattended resolution, so an unattended first-time bind
  blocked before it could reach the skip default. The rule is now stated once for the whole flow: a
  decision whose RECOMMENDED answer is safe resolves to it silently (and the summary names which
  defaults were taken), while a decision with no safe default is never guessed: `apply` stops and
  reports it as a named blocker. Provider binding is where the second branch applies, and only when
  the repo has **no** binding yet: `github` is RECOMMENDED but needs `gh`, and `local-markdown` /
  `jira` need `storage_dir` / `config.jira` values that have no defaults and cannot be inferred, so
  with `gh` absent `apply` writes no binding rather than making every seam verb resolve a provider
  the repo never chose. An unattended re-run against a repo that is **already** bound keeps its
  existing provider and config. Re-binding is a switch-providers decision, so a working `gh` never
  moves a `local-markdown`, `jira`, or consumer-local repo onto `github` behind the operator's back.

## [0.25.2]

### Fixed

- **`track start` suggests a branch based on the remote's OWN default branch.** Both branch-switch
  suggestions emitted `git checkout -b <type>/<N>-<slug> origin/main`, hardcoding a default-branch
  name into a forge-agnostic skill: on a repo whose default branch is `master`, `trunk`, or
  `develop`, the user was handed a command that either fails or silently bases the work on the wrong
  ref. The existing-branch check now resolves `BASE_REF` by asking the REMOTE first
  (`git ls-remote --symref origin HEAD`), falling back to `refs/remotes/origin/HEAD` only when the
  remote is unreachable: that local symbolic ref is a cache no clone refreshes on its own, so a repo
  that renamed its default branch keeps answering with the old name, and a `git remote add` +
  `git fetch` clone never has it at all. The resolved name is remote-controlled input on its way
  into a command the user pastes, and Git accepts branch names carrying shell metacharacters
  (`main;id`), so it is accepted only against a conservative branch-name charset and refused,
  never escaped, otherwise. `ls-remote` can also name a branch this clone has never fetched, whose
  `origin/<name>` would not resolve; that is fetched once and dropped if it still misses. Neither
  rung guesses a literal: whenever the resolution ends empty the suggestion is emitted with no
  start-point and the unresolved default branch is stated, rather than reintroducing the assumption
  under a different name. `templates/checklist.md`, which
  `/work-items:work` copies verbatim for every run, said "from origin/main" and would have
  contradicted this in the agent's own working ledger; it now names the resolved base.
  Both suggestions emit `<base-ref>`, a placeholder the agent substitutes with the resolved value,
  like `<type>` / `<N>` / `<slug>` beside it. Emitting the shell variable itself would have shipped
  a broken command: the suggestion is pasted into the USER's terminal, which never saw the agent's
  assignment, so `"$BASE_REF"` would expand to an empty pathspec. Surfaced by `portability-lint`,
  which reads the whole file once the file is touched.

## [0.25.1]

### Documented

- **`reclaim` classifier denial is now a documented, non-blocking condition (`#1381`).** A
  work-loop self-observation found the seam `reclaim` verb refused by the Claude Code auto-mode
  classifier while the sibling `claim` verb on the same script was not, with neither verb carrying
  an explicit `permissions.allow`/`deny` rule, a harness-level tool-call denial that produces no
  script exit code, distinct from the existing exit-`6` capability-unsupported case.
  All three `reclaim` callers now instruct treating it the same as exit `6` (report once,
  skip, proceed; never retry, never self-widen permissions): `skills/work/SKILL.md` "Step 0",
  `skills/track/actions/start.md`, and `skills/track/actions/audit.md`. `start` still catches a live foreign
  lease through `claim`'s exit-`7` back-off; `audit` reports the stale-claim pass as **skipped**
  rather than as zero stale claims, since a denied call checked nothing.
  `tools/work-item-tracker/CONTRACT.md` "Exit codes" now notes this out-of-band failure mode
  explicitly. `reference/permission-preflight.md` records the finding and flags whether an explicit
  allow rule would bypass the classifier for this command shape as an open, unverified question
  (official docs describe allow rules bypassing the classifier by default, but also describe an
  unspecified "arbitrary-code-execution patterns" carve-out that still routes through it). Any
  operator-side permission-floor fix needs that confirmed first.

## [0.25.0]

### Added

- **Brief-before-ask requirement in the interactive gates (`#1202`).** `triage`'s interactive
  direction gate (both the initial recommendation and each step-4 interview question) and
  `attend-queue`'s row-working loop (`[intake]`, `[escalated]`, `[ratify]` rows) now require
  restating, before any operator-facing decision question, (1) which item, (2) the decision being
  asked, and (3) the consequence of each option **presented**. An open-ended question, which has no
  option set to enumerate, states what the answer will determine instead of being narrowed into a
  closed list to satisfy the restatement. Previously an operator could be asked to decide with only
  option labels and no restated item context, forcing them to halt the pass and ask "what issue are
  you looking at."

## [0.24.7]

### Fixed

- **`work-loop`'s first-drain C3 ratification gate no longer posts a duplicate `kind=ratify-c3`
  queue comment on every cycle (`#1348`).** An item whose ratification was recorded directly in
  the issue body (an `attended triage <date>, operator-ratified` line), even one already
  corrected once by a same-day comment restoring it to the frontier, collected a fresh queue
  comment each pass, reproducing the noise the correction had already cleaned up (observed on
  `#815`, `#816`, `#965`). The gate now separates the two queue actions: the `kind=ratify-c3`
  comment is posted **at most once ever** (keyed on a marker comment authored by the tracker
  seam's configured write identity, since a marker pasted by any other commenter is untrusted
  provenance and never suppresses the queue event), while the role labels converge idempotently on
  the item's correct state rather than being counted as a repeated event: human-gated applied and
  autonomous-eligible cleared in the same edit, mirroring `attend-queue`'s
  never-flip-without-clearing rule. The comment is written before the labels are touched, and a
  failed comment write leaves the labels alone. An item parked human-gated with no marker sits
  outside both `list-frontier --autonomous` and `attend-queue`'s `[ratify]` view, which nothing
  could repair.

  Body prose is context for the operator, never dispatch authority. Free-form issue bodies are
  editable by any author or agent and the work-class table already routes untrusted provenance to
  human-gated, so a body marker is now surfaced in the queue comment instead of admitting the
  item, letting the operator confirm and record it machine-marked in one step. Dispatch
  still requires the `/work-items:attend-queue` ratification reply or `first_drain_complete`. The
  human-gated label is deliberately kept while machine ratification is absent: `attend-queue`
  lists a `[ratify]` row only for an item carrying that label plus the marker, so stripping it
  would make the item invisible to the operator and unratifiable. The autonomous-eligible role
  label is likewise **not** ratification evidence, since unattended `/work-items:triage` applies it
  to every briefed delegable item.

## [0.24.6]

### Documentation

- **`wayfind: *` is now documented as a read-only, skill-private routing axis (`#1255`).** Neither
  the label taxonomy reference nor the shared tracker-seam gotchas said anything about the
  `wayfind: *` labels a triage lane can encounter, a silence a lane meeting them had no basis to
  read as "hands off." `reference/label-taxonomy.md` gains a "Skill-private routing markers"
  section and `reference/tracker-seam.md`'s Gotchas gain a matching entry: both point at
  `/planning:wayfind` (sole writer, on its own map sub-issues) and the resolving decision
  (`melodic-software/github-iac#179`) rather than restating the member list. No work-items skill
  applies, strips, or requires a `wayfind:` value on the items it manages. Behavior is unchanged,
  and this closes a documentation gap.

## [0.24.5]

### Fixed

- **`triage` no longer routes to `priority: pN-*` labels that exist in no governed repository
  (`#1253`).** The live governed priority axis across the fleet is `priority: critical` / `high` /
  `medium` / `low` / `needs-triage`. The `p0-critical`…`p3-low` scheme that `triage`'s priority-label
  step, `track add`'s filing default, and `dogfood-filing.md` named inline appeared in zero
  repositories, so an autonomous triage pass that followed the skill literally failed applying a
  nonexistent label. `triage`, `track add`, and `dogfood-filing.md` now resolve the live `priority:`
  label set from the bound adapter at action entry (consistent with every other "members from the
  live set" axis in `label-taxonomy.md`) instead of naming members inline; where prose still shows a
  concrete value it is marked as an illustrative example, not a routing instruction. The
  triage-assessed default (mid-urgency tier) vs. `track add` filing default (lowest-urgency tier, an
  untriaged-signal floor) distinction is preserved.

## [0.24.4]

### Documentation

- **GitHub adapter: force UTF-8 wherever a body edit leaves the UTF-8-safe pipeline (`#1037`).**
  A new cross-cutting gotcha in `tools/work-item-tracker/adapters/github/README.md` records that the
  `gh` transports do not transcode, and requires an explicit UTF-8 encoding on both sides of any
  ad-hoc read or write of a fetched body. No behavior change.

## [0.24.3]

### Fixed

- **Two `discipline`-rename token-sweep misses corrected: `reference/pipeline-shape.md` and
  `skills/work-loop/SKILL.md` (`#1328`).** The `re-anchor` -> `discipline` plugin rename (`#1276`)
  rewrote the tokens on these lines but left stale `re-anchor` prose beside them: "re-anchor slot"
  / "re-anchor set" in `pipeline-shape.md:52`, "presence-gated re-anchor sweep" in
  `work-loop/SKILL.md:176`. Both now read `discipline`, matching the sibling sites the same rename
  commit already updated (`docs/conventions/loop-lane/README.md`,
  `plugins/source-control/skills/babysit-loop/SKILL.md`).

## [0.24.2]

### Fixed

- **`e2e-probe.sh` now creates and filters the declared `wayfind: research` / `wayfind: task`
  labels (colon-space), not the colon-no-space `wayfind:research` / `wayfind:task` the probe
  previously used (`#1256`).** The colon-no-space form is a string that production never emits, so
  the probe never exercised a label value containing a space, the exact case that makes these labels
  non-trivial (an unquoted `label:wayfind: research` search qualifier returns zero results
  silently rather than erroring). A static regression test now guards both the correct literal and
  the forbidden one directly against the probe's source.

## [0.24.1]

### Documentation

- `tools/work-item-tracker/tests/lib.sh` now points at
  `docs/conventions/shell-test-helpers/README.md`, the repo's owner doc recording that per-plugin
  shell assert-helper duplication and per-script exit-code taxonomies are deliberate, not drift. No
  behavior change.

## [0.24.0]

### Changed

- **`work`'s autonomous concurrency cap is now wired to real enforcement (`#573`).** When
  `${user_config.work_dispatch_concurrency_cap}` resolves to a value, the orchestrator threads it into
  the delegated `/implementation:implement-dispatch` dispatch as that skill's new `--wave-cap <N>`
  ceiling; a surviving placeholder (unset) passes no `--wave-cap`, so implement-dispatch applies its
  own internal 3–5 wave default. The cap previously changed nothing.

### Removed

- **`work_cycle_batch_cap` is removed from `userConfig` (`#573`).** `work` selects and executes exactly
  one item per invocation, so it has no cycle to bound. The scalar had no real in-skill enforcement
  point and bound nothing. The autonomous per-cycle item budget already lives, and is enforced, in the
  driving loop as the `work-loop` lane's adaptive item cap (`work_loop_item_cap_*`); a future,
  demonstrated need for a distinct loop-side batch budget would reopen as a `/loop`-side concern rather
  than an inert knob.

## [0.23.0]

### Changed

- **`work`'s autonomous execute step now specifies the full orchestrator-dispatch lifecycle (`#572`),**
  resolving the previously-deferred handoff across branch/worktree provisioning, PR-creation ownership,
  and fix re-dispatch:
  - **Provisioning is worker-side.** The dispatched worker materializes its own out-of-tree worktree
    as its first step and works it via `git -C` without entering it. The orchestrator never invokes
    `/source-control:worktree create`, whose `EnterWorktree` terminal would transition the
    orchestrator's session. The worker commits, pushes, and brings the branch current with the default
    branch before returning the worktree path + branch name; a worker that cannot provision parks and
    escalates.
  - **PR creation is orchestrator-owned.** After the worker returns and the pre-PR diff gate passes,
    the orchestrator (never the worker) opens the PR via the new `/source-control:pull-request create
    --pushed` PR-only entry; the worker scope-fence forbids PR creation. Detection of a consuming
    project's own PR stage lives in the orchestrator (invoke-vs-defer).
  - **Branch-owned fixes (failing CI, review findings) re-dispatch a fresh scope-fenced subagent into
    the same persisted worktree.** The worktree is the state carrier across dispatches and persists
    through the PR lifecycle, cleaned up only by whoever merges, never by this lane.
  - `work-loop`'s former interim `#572` workaround is reframed as this now-canonical behavior it
    inherits from `work`.

## [0.22.1]

### Fixed

- **Permission preflight no longer reports a false `additionalDirectories` gap for a tilde-form
  grant.** `normalize_path` folded backslashes and Windows drive letters but never expanded a
  leading `~`, so a `permissions.additionalDirectories` entry written in `~/…` form never matched
  the absolute worktree root the harness derives from that same home, so the preflight wrongly emitted
  its `(c)` gap even though the grant was live. `normalize_path` now expands a leading `~` (`~` alone,
  or `~/…` / `~\…`, covering both separators since a Windows entry may use a backslash) to the user home
  (`HOME`, then `USERPROFILE`) before folding, so tilde-form entries compare equal to the absolute
  probed root. A trailing separator on the home (including `HOME=/`) is stripped before the join so
  it cannot produce a non-collapsing `//`. Regression cases cover the forward- and backslash-separator
  matches, the trailing-separator home, the outside-home non-match, and unchanged non-tilde behavior.

## [0.22.0]

### Added

- **Two loop-lane skills: `work-loop` and `attend-queue`.** The work-items adopters of the
  loop-lane convention (`docs/conventions/loop-lane/` in the marketplace repository). `work-loop`
  is the worker lane: a self-paced drain loop that sweeps raw intake through `triage`'s
  autonomous lane each cycle, admits items through a fail-closed work-class gate (C2 autonomous;
  C3 bug-fix-shaped autonomous behind a first-drain ratification queue; C3 feature-shaped, C4, C5,
  and unclassified human-gated; plus a path/topic hard gate over SHA pins, checksum recomputation,
  and consumer CLAUDE.md ground-rule surfaces, and a bot-authored-advisory default to human-gated),
  executes admitted items via `work` under an adaptive item cap (start 2, +1 after 3 clean,
  ceiling 3, -1 on dirty, floor 1; frontier-tier items at concurrency 1 with ceiling 2; no ramp
  while a rate-limit warning is latched), provisions worktrees explicitly before dispatch as the
  `#572` workaround, and exits on the seam-frontier-empty plus GraphQL close-linkage condition or
  the convention's drain-terminal state. `attend-queue` is the attended lane: one merged
  attention view of worker-escalated items (human-gated role + machine-marked escalation comment),
  first-drain C3 ratifications, and untriaged intake (composing `triage`'s attention view),
  driving decisions via `/planning:interview` (presence-gated), writing answers back as issue
  comments, and flipping unblocked items to the autonomous-eligible role in a single edit. Both
  lanes hold shared loop-layer concerns by citation to the loop-lane convention, inline the
  rate-limits operable floor byte-identically per its inline-floor rule, and inline the
  `claude-ops`-compatible sentinel telemetry upsert (an installed plugin cannot invoke a sibling
  plugin's scripts).
- **`work` gains an autonomous invocation path.** When invoked by a loop lane or another
  unattended context, the Step 3 confirmation prompt is not presented: the invoker names the
  already-admitted item id and states its admission gate passed, the auto-confirmation is recorded
  in the item's claim comment, and every later step, including the seam claim as the atomic
  acquisition point, is unchanged. Attended invocations keep the interactive prompt.
- **GitHub adapter "Open linked PRs" operation is draft-aware.** The GraphQL selection now
  requests `isDraft` and the operation documents two reductions: the default (drafts count, since a
  draft closing PR is still in-flight work for `work`'s frontier exclusion) and a non-draft
  reduction for `work-loop`'s drain-exit evaluation, which must not treat a draft as satisfying
  the exit (review-caught).
- **Four `userConfig` keys for the work-loop adaptive cap bounds:** `work_loop_item_cap_start`
  (default 2), `work_loop_item_cap_ceiling` (default 3), `work_loop_item_cap_floor` (default 1),
  and `work_loop_frontier_item_cap_ceiling` (default 2). Enforcement is the loop body's own
  arithmetic; the composed budget with `/implementation:implement-dispatch`'s per-item wave cap
  remains interim pending `#573`.

## [0.21.4]

### Changed

- **Raw-intake marker canonicalized as dual-axis across `triage` docs and evals (`#818`).** The live
  raw marker is applied on whichever axis a consuming repo files it under, `priority:needs-triage`
  or `status:needs-triage`, but `SKILL.md`'s Triage-states table and Attention-view buckets,
  `reference/dogfood-filing.md`'s filing step, `reference/label-taxonomy.md` and
  `reference/tracker-seam.md`'s axis-grammar tables, and two triage evals described or asserted it
  as status-axis-only. All now match the dual-axis wording the "Scope: raw intake only" section
  already carries (`#802`): a consuming repo may file the raw marker under either axis, and both are
  canonical. On the Priority axis the marker is passed as the `track add` `--priority` value (a
  single-label group), replacing the `priority:p3-low` filing default rather than adding a second
  `priority:` label.

## [0.21.3]

### Fixed

- **`work`'s dispatch brief no longer lists `## Related` as a standing PR obligation (#975).**
  `/source-control:pull-request`'s PR-body scaffold is now configurable via
  `pr_body_required_sections` and no longer includes `## Related` by default. The prior wording
  enumerated it alongside `Closes #N` as if every PR carried it. The dispatch brief and the
  post-green deferred-finding step (`skills/work/SKILL.md`) now: point at pull-request's
  configurable scaffold instead of restating it, drop `## Related` from the standing-obligations
  list, and have the deferred-finding step ensure the section exists before citing a follow-up issue
  in it, rather than assuming pull-request already created one. That step is documented as a
  **read-modify-write** (`gh pr view --json body` then `gh pr edit --body-file -`), matching the
  GitHub adapter's own PR-body-edit identity note: `gh pr edit --body`/`--body-file` REPLACES the
  whole body, so a bare append-flavored write would silently drop `Closes #N` and the rest of the
  scaffold (review-caught). Eval 3 updated to match.

## [0.21.2]

### Changed

- Fresh-eyes delegation sites now prefer a cross-vendor advisor when one is installed
  (e.g. the OpenAI Codex plugin, invoked per its own docs), with the fresh-context same-vendor
  subagent as the stated fallback, presence-gated per the seam-phrasing convention.

## [0.21.1]

### Fixed

- **Triage SKILL state machine + attention view reconciled with live labels (`#817`).** The
  attention view's bucket list named only `status:needs-triage`, leaving a repo that files raw
  intake on the priority axis (`priority:needs-triage`, per `#802`'s dual-axis Scope wording)
  invisible to the no-arg attention view; the bucket now names both axes. Separately,
  `status:needs-decision` was already referenced by the closing invariant as a routing outcome
  that clears the raw marker, but was never introduced as a side exit in the state machine itself
  (unlike `needs-info`, human-gated, and close). It is now documented alongside them in the
  side-exits sentence and the state diagram. Doc-only; no routing logic changed.

## [0.21.0]

### Added

- **Issue-conventions reference: `reference/issue-conventions.md` (`#552` member 6).** The title
  convention (~98% of live org issues conform) and the filing body shape were relied on and
  written down nowhere. The new doc is the single source of truth for the TITLE convention
  (`<prefix>: <lowercase summary>`, area/path and conventional-commit prefix dialects, `Epic:` for
  umbrellas, sub-issue edges over title suffixes) and points, never copies, at the existing owners
  for body (`track add` "Build body", `agent-brief.md`), type/labels (`track add` type resolution,
  `label-taxonomy.md`), and close reason (`track done`). Cited from `track add`, `decompose`,
  `triage`, and `dogfood-filing.md`.

### Changed

- **Triage priority default is `p2-medium`; `p1-high` is reserved (`#552` member 4).** 77% of open
  issues carried `priority: high`, destroying it as a staffing signal. Triage now defaults to
  `priority:p2-medium` when no directive, category rule, or severity signal sets one, and reserves
  `priority:p1-high` for items that block other work or carry an imminent external deadline. The
  `track add` filing default (`p3-low`) is deliberately distinct, an untriaged-signal floor rather
  than a priority assessment, and is now documented as such.
- **Duplicate / supersede close discipline (`#552` member 5).** Sampled closures were 100%
  `COMPLETED`. Duplicates and superseded items were closing under the wrong reason. Duplicates now close via the
  provider's native duplicate mechanic where one exists (GitHub: `gh issue close --duplicate-of`,
  which sets close reason `duplicate` and a structured, API-queryable `duplicateOf` relationship),
  with the portable fallback for cross-repo targets and providers without a native duplicate reason:
  append a queryable `## Duplicate of #N` body section and close `not planned`. Superseded
  and duplicate items never close as `completed` (triage outcome table, `track done`, GitHub adapter
  README mechanic).

## [0.20.0]

### Added

- **Mini-SDLC pipeline-shape SSOT: `reference/pipeline-shape.md` (`#613`, stage 1 of `#513`).** The
  work lane had no durable definition of the *shape* of the pipeline it runs per item. The lane
  catalog, the implementer ≠ reviewer ≠ verifier invariant, and the depth tiers lived only as evolving
  prose and per-issue plans, so the shape drifted and could not be scaled or reviewed in one place. A
  new reference doc owns that stable policy: the fixed lane set (explore → research → plan →
  devil's-advocate → implement → test → review → verify, with the re-anchor slot reserved), the
  "variation in depth, never in shape" principle, the role-separation invariant, and placeholder depth
  tiers carried as a plan field. It is a reversible reference-doc STOPGAP (form/location/name left to
  the operator per `#513`) and points at the return-payload contract (`#496`) and convention-gap
  protocol (`#554`) rather than restating them. **Scope note:** this stage lands the shape and the
  wire-in only. The depth-scaling dispatcher and the separated-reviewer/verifier runtime are later
  `#513` stages, so the doc defines the target shape and makes no claim that the runtime already
  depth-scales or fully separates roles today.

### Changed

- **`work` Step 5 dispatches against the pipeline-shape SSOT (`#613`).** The execute sub-step now
  points the dispatched chain at `reference/pipeline-shape.md` for the lane shape, additively. The
  existing instruction to follow the consuming project's own development workflow and domain rules is
  retained; the chain runs the shape *within* the consumer's workflow and rules, never in place of
  them.

## [0.19.0]

### Added

- **Jira Cloud adapter for the work-item-tracker seam (`#379`).** A new bundled `jira` adapter
  (`tools/work-item-tracker/adapters/jira/`) binds a Jira Cloud project set behind the seam,
  alongside the shipped `github` and `local-markdown` adapters; GitHub stays the default. The
  adapter is **read/resolve-only by default** (issue #379 hard constraint): `get-item`,
  `list-items`, and `capabilities` are supported; every coordination write verb
  (`create-item`/`claim`/`renew-lease`/`reclaim`/`link-blocks`/`add-sub-item`) and
  `list-sub-items` are declared `false` in the manifest and exit `6` at the core gate. No code
  path creates, claims, or mutates a Jira ticket. Reads use Jira Cloud REST v3
  (`GET /rest/api/3/issue/{key}`, `POST /rest/api/3/search/jql` with `nextPageToken` pagination)
  over `curl`; Basic auth email + API token, the token referenced by env-var name only (never
  stored in the tracked binding, never placed in argv). Normalization maps `statusCategory` →
  open/closed, single assignee → `accountId`, labels verbatim, issue type, open-only
  `blocked_by_count` under the configured link type, `fields.parent` → `parent_id`, and the
  browse URL. The blocker link type and the exact "done" `statusCategory` key are configurable
  override keys (`config.jira.blocked_by_link_type`, `config.jira.done_category_keys`),
  defaulting to the documented standards so the adapter is independent of the two live-instance
  facts deferred to the work-laptop pass. `/work-items:setup` gains `jira` as a selectable
  provider. Contract: `tools/work-item-tracker/CONTRACT.md` "jira adapter"; operations reference:
  `tools/work-item-tracker/adapters/jira/README.md`. Branch/PR `SW2-*` linkage and opt-in writes
  are sequenced follow-ups.

## [0.18.2]

### Fixed

- **GitHub adapter resolves a consumer-local `gh-bot.sh` wrapper independent of adapter location
  (`#365`).** `common.sh` resolved the bot wrapper relative to the adapter's own directory
  (`${CLAUDE_PLUGIN_ROOT}/tools/github-auth/gh-bot.sh` in the normal bundled path), so a consuming
  repo's wrapper at `${CLAUDE_PROJECT_DIR}/tools/github-auth/gh-bot.sh`, the path CONTRACT.md's
  "Identity routing (GitHub adapter)" section already documented as the override, was never found, and tracker writes
  silently fell back to the ambient `gh` (session-user) identity. `wit_gh_resolve_bot_wrapper` now
  checks the consumer-local path first, falling back to the plugin-bundled path, mirroring the
  adapter's own consumer-local-first/plugin-bundled-fallback resolution (CONTRACT.md "Adapter
  resolution"). CONTRACT.md's "Identity routing (GitHub adapter)" section is updated to match.

## [0.18.1]

### Changed

- **`triage` scope now keys on triage state, not authorship (`#486`).** The "Scope: raw intake
  only" section, the Purpose, and the frontmatter `description` defined raw intake as "items the
  team did not author," which contradicted the plugin's own self-observation filing contract: dogfood
  issues the team files carry only the raw marker, surface in the same attention view, and genuinely
  need triage. Raw intake is now defined as *any untriaged item carrying the raw marker, whoever
  authored it*; the "did not author" phrasing is demoted to an illustrative list of common sources.
  The paired exclusion is re-keyed too: "never re-triage already-triaged output" now turns on
  absence of the raw marker (decompose output, or a `track add` that leaves no raw marker) rather than
  `track add` authorship. The raw marker wins over coexisting default labels, so a team-authored dogfood
  issue filed with a default `priority:` label *and* the raw marker is correctly in scope while
  born-triaged items stay out. No routing-logic change.

## [0.18.0]

Extract the cross-lane self-observation filing rule ("file what you will not fix: dedupe → categorize
→ fixed shape → `needs-triage`") into one shared reference surface so the lanes reference it instead
of each absorbing a private, drift-prone copy (`#540`).

### Added

- **Shared self-observation filing contract: `reference/dogfood-filing.md`.** The rule that an
  autonomous lane files a problem it will not fix in-cycle is cross-lane-identical, so the absorption
  umbrellas (`#477`/`#478`/`#479`) must not each absorb a private copy. The new reference is the single
  in-repo source of truth: it composes the existing mechanics by pointer, meaning the *Search items*
  dedupe read and body template `track add` owns, the `create-item` seam write, and the `needs-triage`
  status label. It adds only the self-observation policy (when to file vs the `tracker-seam.md` "Default =
  fix, not file" posture, the mechanical-vs-model split, autonomous authorization, and the AI
  disclaimer). No new script: the mechanical core is already the seam + adapter + `track add`
  machinery, so the doc references it rather than forking the template and search mechanics.

### Changed

- **`work`, `triage`, and `scan-todos` now reference the shared filing contract at their filing
  sites.** The `work` post-green deferred-finding follow-up, the `triage` follow-up-work creation,
  and the `scan-todos` "file a work item" branch each point at `reference/dogfood-filing.md` for the
  dedupe → categorize → fixed shape → `needs-triage` sequence instead of leaving it implicit.

## [0.17.2]

### Changed

- Documentation-only: the License section now states the plugin's own MIT
  license inline and no longer points at a `LICENSE` file at the repository
  root, which an installed consumer running from the isolated plugin cache
  cannot reach. No behavior change.

## [0.17.1]

Paginate the github adapter's *open linked PRs* signal so the `/work-items:work` frontier filter
cannot miss an `OPEN` closing PR that sorts past the first page of linked closing PRs (`#677`).

### Fixed

- **Open-linked-PR filter now walks every page (`#677`).** The github adapter's *Open linked PRs*
  query read only `closedByPullRequestsReferences(first:100)`, a single page. Because
  `includeClosedPrs:false` still retains `MERGED` nodes, an issue with a long merge/reopen history
  (more than 100 linked closing PRs) could push its single `OPEN` closing PR onto a later page; the
  filter then saw an all-`MERGED` page, reported `false` = pickable, and the in-flight item could be
  re-picked from the frontier → double-dispatch (a duplicate PR). The documented snippet now uses
  `gh api graphql --paginate` with an `$endCursor` variable and `pageInfo { hasNextPage endCursor }`,
  walking the connection to exhaustion; `gh` applies `--jq` per page and `grep -qx true` collapses the
  per-page booleans to a single result, `true` as soon as any page carries an `OPEN` node. The
  connection exposes no server-side OPEN-state filter and no OPEN-first `orderBy`, so pagination is
  the only correct route; a `first:100` bump only moves the boundary. Refs `#668`, `#654`.
- **Open-linked-PR check now fails closed on query error.** The paginated snippet captures the
  `gh api graphql` result and checks its exit status before reducing, propagating a non-zero exit
  (and emitting no boolean) when the query fails: an expired token, rate limit, or a network error
  on a later cursor page. Previously the `… | grep -qx true && echo true || echo false` tail masked
  `gh`'s exit code and converted any failure to `false` = pickable, re-introducing the exact
  double-dispatch this fix targets precisely when the in-flight state could not be confirmed. The
  `/work-items:work` consumer now excludes the candidate this cycle on such a failure rather than
  treating an unconfirmed check as "no open PR".

## [0.17.0]

Add a loop-start permission preflight so the unattended `work` (and, by shared contract,
`source-control:babysit-prs`) lanes report a missing grant or untrusted worktree root **once, up
front**, instead of stopping for a per-operation prompt mid-cycle (`#495`). Report-only by design:
the assistant cannot self-apply the fix, because the auto-mode classifier blocks an agent broadening
its own `permissions.allow` and a plugin `settings.json` grant is inert, so the check detects and
points at the operator-side remediation, never edits settings, and never retries a denial into
broader grants.

### Added

- **Loop-start permission preflight (`#495`).** New `skills/work/scripts/preflight.sh` (with
  `preflight.test.sh`) reads the effective `permissions.allow` / `permissions.additionalDirectories`
  from user-global and project settings and reports three conditions: (a) cwd is not a git repo (a
  note, since a worktree-operating lane still proceeds); (b) a probed core working verb
  (`git add`, `git commit`, `git push`, `gh pr create`, `gh issue comment`) is denied by a matching
  deny rule or is not covered by any `Bash()`/`PowerShell()` allow rule; (c) the configured
  out-of-tree worktree root is not covered by `additionalDirectories`. A verb counts as covered only
  by an **open-glob** grant (`git commit *` / `git commit:*`); a flag-scoped rule
  (`git commit --amend`, a force-with-lease-only push) is a gap, and a **bare-exact** rule
  (`git commit`) is a gap reported with a distinct message. It covers an argumentless caller (the
  babysit fix cycle's plain `git push`) but not the work lane's argument-carrying call, so the remedy
  is the open glob. Deny wins over allow: a deny rule of the verb keeps it a gap (reported distinctly
  as denied) even when allowed. The deny match is exact-shape only (never glob simulation), so the
  flag-scoped standard deny floor is never false-flagged, but errs **wider** than coverage by also counting the
  bare spelling (a false *denied* is safe). The worktree-root check is root-agnostic (coverage of the
  passed root, never a hardcoded path), and Windows and git-bash path spellings are folded to one
  comparable form. Per-checkout `settings.local.json` handling: under `--worktree-root` with no
  distinct `--project-root` (pre-dispatch) the coverage reads exclude this checkout's gitignored
  local file, which a fresh worktree would not carry, so a local-only grant cannot mask a worker-side
  gap; a distinct `--project-root` (a named worker checkout) instead reads that worktree's OWN
  `settings.local.json`; the interactive path keeps local; deny always reads it. Always exits `0`;
  `--count` reports the GAP total for a scripted gate. No live permission probe.
- **Preflight reference (`#495`).** New `reference/permission-preflight.md` is the source of truth
  for the preconditions: it points at the `melodic-software/standards` `claude-permissions`
  component (`components/claude-permissions/`, composed operator-side via the dotfiles chezmoi layer)
  as the canonical allow/deny floor rather than restating a list, documents the trusted
  sibling-worktree-root `additionalDirectories` guidance, and records the detect-and-report /
  never-self-apply contract. The `work` skill wires the check as the first loop-start action, ahead
  of the binding preflight.

## [0.16.1]

### Fixed

- **Triage side-exit routing now clears the raw-intake marker on every outcome (`#562`).** The
  closing invariant in the triage skill only named `status:ready` and the two role labels as
  contradictory with the raw marker, and pinned the marker to a single hardcoded label string. A
  status side-exit, whether `status:needs-decision`, `status:needs-info`, human-gated (`needs-human`),
  or the terminal `status:ready`, could leave `needs-triage` attached, so an already-decided item
  (e.g. `#505`, routed to `status:needs-decision`) resurfaced in the next cycle's needs-triage queue
  as if it were unrouted intake, wasting a read-and-confirm pass every cycle. The invariant is now
  exhaustive across the routing space, so **every** open-keeping outcome removes the raw marker in the
  same edit, and is framed around the abstract raw-intake marker resolved from the live label set
  rather than a hardcoded prefix, so it holds regardless of which axis a repo files `needs-triage`
  under. Doc-only; absorbed into the triage `SKILL.md` alongside the `#478` routing rules.

## [0.16.0]

Close the work-item-tracker seam's container read-verb gap (`#498`): the seam reserves `work-map`
containers as a first-class use case but had no way to operate one within scope. The frontier was
repo-global only, its rows dropped parent linkage, an unassigned/unblocked container surfaced as its
own frontier item, and no verb enumerated a container's children, collectively blocking a clean
container-based consumer (surfaced by the `#416` wayfind-routing planning pass). Related but distinct:
`#416` (the wayfind consumer) and `#379` (the Jira adapter, a different backend).

### Added

- **`list-sub-items <parent-id> [--state open|closed|all]` (new seam + adapter verb).** Enumerates a
  container's DIRECT children as full normalized item objects (same `{items:[…]}` envelope as
  `list-items`), each re-parented to the container. Raw enumeration: closed and nested-container
  children are kept, so the "decisions-so-far" closed-children invariant check and sub-map traversal
  both have a seam path. `--state` defaults to `all`. Both adapters implement it: the GitHub adapter
  resolves children through the native `subIssues` link and intersects with `list-items` (its list
  surface omits parent linkage), so its truncation bound is `list-items`' own (`list_items_max`);
  the offline `local-markdown` adapter matches on the stored `parent` frontmatter.
- **`list-frontier --parent <container-id>` (container-scoped frontier).** Scopes the frontier to one
  container's children. Core reads `list-sub-items` for that container instead of the repo-global
  `list-items`, then applies the identical filter. Gates on the adapter's `list-sub-items` capability.

### Fixed

- **A container is never its own frontier item (`#498` obs #3).** `list-frontier` now excludes any item
  carrying the container label (`work-map`) unconditionally, global and `--parent`-scoped alike and
  under `--autonomous`, fixing the correctness wart where an unassigned, unblocked container passed the
  frontier filter and surfaced itself. The container label is a named constant (`WIT_CONTAINER_LABEL`)
  matching the CONTRACT term; per-repo remapping is deferred to the `config.role_labels` convention.
- **`list-frontier --parent` rejects `--repo` instead of silently dropping it (`#498`).** A container is
  addressed by its qualified id, which already carries the repo, so `--repo` cannot re-target a
  container-scoped frontier. The scoped path never threaded `list_args`, so a caller passing both flags
  had `--repo` silently ignored. Passing both is now a usage error (exit `2`) with a clear message,
  matching the seam's fail-loud convention for invalid arg combinations.

## [0.15.0]

Close the work-items entry-invariant gap where a missing provider binding (`.work-item-tracker.json`)
degraded silently. Role labels fell to defaults with no signal, and seam coordination verbs surfaced
a raw mid-flow `exit 3` instead of an actionable message (`#449`). The full remote / no-checkout mode
(shallow-clone or `gh api`-backed codebase reads) stays deferred with a recorded trigger.

### Added

- **Binding presence is a third loud entry invariant (`#449`).** "Shared tracker context" now checks
  the provider binding alongside `jq` and the seam script, but discharges it distinctly: the first two
  have no recovery path and stop; a missing binding is loud and routable, never a silent default and
  never a raw `exit 3`. Seam **coordination** verbs (`create-item`, `get-item`, `claim`, `renew-lease`,
  `reclaim`, `link-blocks`, `add-sub-item`, `list-frontier`, `capabilities`) cannot run unbound, so
  before the first one the skill surfaces a message distinguishing **setup was never run** (→
  `/work-items:setup`) from a **deliberate gh-native
  operating mode** (proceed for provider-mechanic operations only, accepting no race-safe claim/lease).
  Provider-mechanic operations (list/search/close, label/comment edits) run as raw `gh`, never read
  the binding, and proceed unbound. Caveat recorded: the gh-native path presumes a `gh`-backed
  provider, so a `local-markdown` target with no binding cannot proceed and stays a hard stop.
  `/work-items:work` gains an explicit binding preflight **before Step 0**. Its `reclaim` is the
  lane's first coordination verb, so the check is discharged before it runs rather than surfacing as a
  raw mid-reclaim `exit 3`.

### Changed

- **Silent role-label default becomes a loud warning (`#449`).** When a canonical role resolves to its
  documented default because `.work-item-tracker.json` or its `config.role_labels` entry is absent, the
  skills now warn loudly instead of substituting silently. A repo that remapped `config.role_labels`
  was previously queried under the wrong strings with no signal. Applied at every action-entry
  resolution site that inlines it (`work`, `triage`, `track` in its `SKILL.md` summary plus
  `due`/`recheck`/`audit`, and `decompose`) and in the shared invariants (`reference/tracker-seam.md`,
  `reference/label-taxonomy.md`). A present-but-malformed, empty, or non-string configured value
  remains a hard stop, unchanged.

### Deferred

- **A first-class gh-native no-lease claim path for coordination-*dependent* lanes (`/work-items:work`)
  is parked, not built (`#449`).** Making those lanes runnable unbound (assignee-only claim, no lease,
  races are the operator's problem) is claim-safety contract surface, deferred with the same trigger
  as the full remote-repo mode: someone needs unattended coordination-dependent work at scale.

## [0.14.4]

### Fixed

- **`/work-items:work` Step 5 guards against loop-prompts that restate dispatch without the claim (`#581`).**
  Step 5's sequence already put the seam `claim` (assignee + lease) first, but a hand-authored loop-prompt
  standing-rule that restates "dispatch every picked issue to a subagent in its own out-of-tree worktree"
  reads as a complete execution contract on its own and never mentions claiming, so an orchestrator
  following that loop-prompt literally did the worktree isolation and skipped the seam's race-safe claim
  entirely (observed twice on live loop-lane sessions, leaving actively-worked issues unassigned with no
  lease). A prominent guard note at the head of Step 5 now states the claim-before-dispatch invariant the
  skill enforces regardless of loop-prompt wording: worktree isolation is not the collision signal between
  concurrent lanes, the seam claim is, and dispatching a subagent before the claim is held is a defect even
  when the loop-prompt never named the claim step. Documentation/guidance only, no skill-code or seam
  behavior change; eval 1 gains a matching expectation.

## [0.14.3]

### Fixed

- **GitHub adapter `renew-lease` no longer revives an expired lease (`#370`).** `renew-lease` confirmed
  the handle still matched the active (newest non-superseded) lease but never checked liveness, so a
  crashed or delayed holder retaining its handle past `renewed_at + ttl_hours`, with no newer lease
  comment, could PATCH a fresh `renewed_at` and reclaim an item another worker had reasonably treated
  as expired, defeating TTL-based handoff. It now checks `wit_lease_is_live` immediately before
  patching and returns a conflict (exit `7`) for an expired lease instead of reviving it.
- **GitHub adapter `reclaim` unassigns only the expired lease's holder (`#370`).** On the expired-lease,
  no-activity path `reclaim` read all assignees and removed every one, silently unassigning a user
  added manually after the old lease or a concurrent claimer added before the snapshot. In the
  concurrent case that left the claimer's live lease in place while the frontier treated the item as
  unassigned (two workers on one item). Removal is now scoped to the lease's `holder`, and ownership is
  revalidated immediately before mutating (the lease must still be the active, expired lease) so a
  concurrent claim during the activity-check window aborts the reclaim as a no-op rather than stripping
  the new owner. The shared active-lease selection is extracted to `wit_select_active_lease`
  (`lib/lease.sh`), reused by both verbs.

## [0.14.2]

### Fixed

- **Local-markdown expired lease returns the item to the frontier (`#367`).** For the `local-markdown`
  binding an expired lease still left `assignees` populated, and since `reclaim` is unsupported for
  this offline adapter (no coordination surface to run an activity check over) and `list-frontier`
  always excludes assigned items, any abandoned local claim was permanently absent from selection after
  its TTL expired. `list-items` now projects the effective assignee of an expired-lease item as empty,
  so the core frontier derivation returns it to the frontier, without inventing a new adapter
  capability. The projection is scoped to list/frontier derivation; `get-item` still reports the stored
  assignee verbatim (parity with the GitHub adapter, whose assignee persists until reclaim).
- **Local-markdown claim no longer reports success on a failed assignee write (`#367`).** `claim`
  appended the inline lease marker and then set `assignees` with no return-code check, so a failed
  assignee write (store full or unwritable) was silently ignored and a successful claim JSON was still
  emitted, leaving a live lease marker with an empty `assignees`, which `list-frontier` presents as
  available while later claims conflict on the live lease until it expires. The two writes are now a
  single consistent operation: a failed assignee write rolls the just-appended marker back and fails
  the claim (exit `1`), emitting no success record for a half-applied write.

## [0.14.1]

### Fixed

- **Open-linked-PR filter no longer wrongly drops issues from fenced examples (`#654`).** The GitHub
  adapter's "Open linked PRs" mechanic (`#463`) matched a closing-keyword `jq` regex over the raw
  PR body, so a PR body carrying a fenced `Closes #<N>` example spuriously reported issue `#<N>` as
  having an open closing PR and dropped the still-pickable issue from the `/work-items:work`
  frontier. The mechanic now reads GitHub's own computed close-linkage via the GraphQL
  `Issue.closedByPullRequestsReferences` connection (open-state nodes only), which excludes fenced
  code blocks and HTML comments, needs no word/number-boundary guards, and honors the default-branch
  requirement, retiring the raw-body regex and its partial `gsub` fence-stripper (which recognized
  only exactly-three backtick/tilde fences). Behavior change: an issue whose only `Closes #<N>` is on
  a non-default-base PR now stays pickable, matching GitHub's real auto-close semantics.

## [0.14.0]

Absorb bullets 1–4 of the v4 loop-prompt routing rules into `/work-items:triage` so the skill owns
them instead of a session prompt (`#478`). Bullet 5 stays deferred to `#459` (pointer only); bullet 6
(`wayfind:*` label semantics) is cross-repo label policy noted on `github-iac#176` and untouched here.

### Added

- **Decision-defaulted ready route (`#478`).** "Triage states" now documents three briefed exits:
  delegable, decision-defaulted, human-gated. A single-fork item whose brief carries a well-grounded
  RECOMMENDED answer with only a maintainer-vetoable (reversible) alternative routes to the
  autonomous-eligible role with `status:ready` plus a `Decision defaulted: X — veto before merge`
  comment, instead of falling to human-gated. "Recommend category + state" carries the routing test
  (reversible/maintainer-vetoable → defaulted; genuinely open → human-gated) and "Apply outcome" adds
  the matching row.
- **Cluster-aware routing (`#478`).** "Gather context" adds a cluster-detection cross-reference: when
  several open items share one underlying decision, one representative becomes the decision carrier
  (human-gated, member numbers in its body) and each member links to it via the native `blocked-by`
  edge with a `blocked by #<carrier> decision` comment, with no per-member human-gated label. One human
  touch per decision. No new labels.
- **Multi-surface T1 stub (`#478`).** "Apply outcome" adds a lightweight briefing variant: a trivial
  (T1) fix spanning 3+ surfaces gets a one-line `sites + fix pattern` comment in place of a full brief
  and still takes the autonomous-eligible role. The brief durability rule holds: name sites by
  interface / symbol / domain concept, not file paths or line numbers (recommended default:
  symbol-level naming).
- **Severity sub-sort (`#478`).** The priority-label step now records the finding's self-labeled
  severity in the triage comment (`priority set to pX by <rule>; reporter severity: <sev>`) when a
  directive or category rule sets the `priority:` label above it, so implementers can sub-sort within
  a priority band. No new labels.

### Changed

- **Human-gated narrowed (`#478`).** The human-gated briefed exit is reserved for a genuinely open
  decision (open design space, product intent, cross-repo policy) or a capability blocker (external
  access, manual QA), distinguishing it from the new decision-defaulted route.

## [0.13.1]

### Fixed

- **`status: ready` issues with an open linked PR are no longer pickable (`#463`).** `/work-items:work`
  selection now excludes a frontier candidate (tiers 2–3) that already has an open PR targeting it for
  closure, closing the re-pick risk where an issue kept `status: ready` for its entire open-PR window and
  a picker had to hand-cross-check `gh pr list` to avoid starting a duplicate branch. The check routes
  through a new GitHub adapter *Open linked PRs* mechanic (closing-keyword linkage, the same `Closes #N`
  signal `pr-issue-linkage` enforces, is authoritative; an intentional `Refs #N` opt-out does not
  exclude), and fails open when the bound provider exposes no PR host (offline `local-markdown`). This
  retires the interim in-flight heuristic that lived in the execute-step staleness pre-check. The durable
  seam-level in-review state is deferred to the tracker-seam layer (`#416`/`#498`), not built here.

## [0.13.0]

Absorb the v4 loop-prompt execution rules into `/work-items:work` so the execute step owns them
instead of a session prompt, delegating anything a sibling skill already owns rather than restating it.

### Added

- **Orchestrator-dispatch is the documented default for autonomous execution (`#451`).** The execute
  step's generic "follow the project's development workflow" deference now states the default posture:
  pick and claim, then dispatch a scope-fenced implementation subagent that edits source in its own
  out-of-tree worktree. The orchestrator never edits source. Dispatch *mechanics* are chained to
  `/implementation:implement-dispatch` (not re-described); worktree lifecycle stays with
  `/source-control:worktree`; the interactive all-inline path remains `/implementation:implement`.
  The autonomous dispatch handoff (branch/worktree provisioning before the dispatch preflight and
  orchestrator-owned PR creation) is not yet guaranteed end-to-end and is deferred to `#572`.
- **The dispatch brief carries the PR contract forward (`#462`).** The brief relays what
  `/source-control:pull-request` will require at PR time, enumerating the version-bump, CHANGELOG,
  attribution-trailer plus session link, and `## Related` obligations so a worker knows them up front,
  not via red CI. That skill still owns the PR body shape, `Closes #N` injection, and merge style.
- **Post-green review pass with work-item linkage.** After CI green, one review pass fixes branch-owned
  findings via the owning subagent; the fetch → validate → classify → reply → resolve loop stays owned
  by `/source-control:pull-request`. A VALID-but-deferred finding now requires a follow-up issue filed
  via `/work-items:track add`, cited in the reply and in `## Related`, before it can be resolved. The PR
  then hands off to `/source-control:babysit-prs`.
- **High-blast-radius pre-PR diff gate.** The orchestrator does a full-diff read before opening a PR
  when the diff touches skill frontmatter descriptions or trigger keywords, cross-plugin contracts, or
  hooks, complementing the worker scope-fence with an orchestrator read of what actually changed.
- **Concurrency and batch caps as `userConfig`.** New `work_dispatch_concurrency_cap` (default mirrors
  `/implementation:implement-dispatch`'s 3–5 wave cap) and `work_cycle_batch_cap` scalars; the execute
  step resolves them from config with no hardcoded literal. Enforcement is not yet wired. These are the
  *intended* values (implement-dispatch still applies its own internal cap and no consumer reads the batch
  cap), with threading into the delegated dispatch and driving loop tracked in `#573`. A batch cap bounds
  one CYCLE, never the loop. Cap-reached or frontier-drained ends the cycle only, not autonomous
  operation (loop wakeup and delay stay owned by `/loop`). Same-plugin serialization carries an interim
  awareness note pending `#464`.
- **Explicit never-merge boundary.** The skill states that `work`'s lane ends at PR creation and
  handoff; merging is the babysit lane or a human, never `work`.

### Changed

- **Selection skips a frontier item that already has an open PR (interim, retire on `#463`).** The
  staleness pre-check advances past an in-flight item rather than starting a duplicate branch, until the
  durable in-progress marker lands and the frontier excludes in-flight items itself.

## [0.12.3]

### Fixed

- **Triage's step-2 wait-gate no longer contradicts its own autonomous mode.** The "Recommend
  category + state" step ended with a flat "Wait for the user's direction before mutating anything,"
  while the AI disclaimer section presupposed the opposite: autonomous/agent sessions that mutate
  without a human turn. No branch selected between them, so an operator following step 2 could not triage
  autonomously and an autonomous lane necessarily violated step 2. The gate is now an explicit
  two-branch direction gate: interactive sessions (a human present, no standing lane rules) keep the
  wait-gate; autonomous `/loop` / `/schedule` AFK lanes treat their standing rules as the direction
  the gate requires and proceed without a human turn (the mode the AI disclaimer already anticipates),
  so the gate is satisfied by the lane's mandate rather than silently ignored.

## [0.12.2]

### Fixed

- **Triage outcomes now clear the raw-intake marker.** The `triage` skill's "Apply outcome" step
  listed the labels each outcome adds but never said to remove `status:needs-triage`, so applying an
  outcome stacked `status:ready` and the role label on top of the raw marker. The attention view
  re-selects any open item still carrying the marker, so triaged items re-triaged every cycle
  (silent-loop-kill class). Step 5 now states that every outcome is a transition off raw that
  replaces the marker rather than adding to it, and a closing invariant forbids a raw marker
  alongside a briefed/ready or role label on an open item.

## [0.12.1]

### Changed

- Cross-plugin invocation tokens updated for the fleet naming-grammar wave
  (`/prototype:pressure-test`); behavior unchanged.

## [0.12.0]

Bundle the work-item-tracker seam into the plugin so installing it delivers the engine and the
shipped adapters, with no per-repo vendoring. Executes shape A of the tracker-seam distribution decision.

### Added

- **The seam ships with the plugin.** The dispatcher, `lib/`, `CONTRACT.md`, the `github` and
  `local-markdown` adapters, and the conformance suite now live under
  `${CLAUDE_PLUGIN_ROOT}/tools/work-item-tracker/`. A consuming repo gets the seam by installing the
  plugin; it no longer has to vendor `tools/work-item-tracker/` itself.
- **Two-rule resolution.** Seam code resolves **plugin-dir canonical, project-root fallback**;
  adapters resolve **consumer-local-first, plugin-bundled fallback** (first match wins). A repo can
  add a provider the plugin does not ship, or shadow a bundled adapter with a local copy it owns, at
  `${CLAUDE_PROJECT_DIR}/tools/work-item-tracker/adapters/<provider>/`, without forking the plugin
  (CONTRACT.md "Adapter resolution").
- **Provider binding in setup.** `/work-items:setup apply` now seeds `.work-item-tracker.json`
  (provider + non-secret config) as the once-per-repo binding step, run first, ahead of the
  recurring-schedule and role-label passes; `/work-items:setup check` verifies the binding's presence
  and validity read-only. The binding step extends the uniform check/apply contract [0.11.0]
  established rather than adding a second setup surface. The seam still hard-errors (exit 3) at call
  time when no binding is present.

### Changed

- **Skill seam invocations resolve the bundled dispatcher first.** Each executable snippet resolves
  `"$TRACKER"` plugin-dir-canonical with a project-root fallback, then invokes it; doc citations point
  at `${CLAUDE_PLUGIN_ROOT}/tools/work-item-tracker/...`.
- **Adapter operations reference and CONTRACT are provider-neutral.** The GitHub adapter reference and
  the contract no longer cite a specific consuming repo's convention docs or bot-auth wrapper; writes
  optionally route through a bot wrapper when the consuming repo provides one, otherwise bare `gh`.
- **Adapters hard-fail on a missing shared seam lib.** `github` and `local-markdown` `common.sh`
  verify each required `lib/` helper exists before sourcing and exit 3 with a diagnostic if absent, so
  a consumer-local adapter shadow that cannot resolve the bundled `lib/` fails loudly instead of
  silently emitting a malformed (empty-id) record.

## [0.11.0]

### Changed

- **`setup` split onto the uniform check/apply contract.** `check` inspects read-only the tracked
  `.github/recurring-schedule.json` (presence, JSON validity, and the unique `id`/`title`
  reconciliation keys), the `jq` and tracker-seam entry gates (probed via
  `reference/tracker-seam.md`, not restated), and the recurring-maintenance role label, reporting a
  PASS/FAIL/INFO table. An absent schedule file is INFO, since `due` / `recheck` / `work` degrade
  gracefully. `apply` runs the interview-seed-reconcile flow and the optional role→label remap, then
  re-runs `check` to verify. The
  schedule shape, reconciliation logic, and role-label invariants are unchanged; the read-only
  inspection path and the `check | apply` argument-hint are new.

## [0.10.0]

### Changed

- **Runtime prerequisites declared and classified** (prerequisite-visibility
  wave). README Requirements now name Bash + `jq` (Git Bash on native
  Windows, where `jq` is a separate install) and classify `jq` as required
  for correctness: stop with the install remediation, never improvise a
  parse. The tracker-seam reference gains an explicit entry-point presence
  check for the seam script with a remediation pointer
  (`tools/work-item-tracker/CONTRACT.md`, `/work-items:setup`) instead of
  failing on the first verb.

## [0.9.0]

### Changed

- Adopt topic-docs contract 2.0.0 (visibility semantics): `reference/topic-docs.md` names the
  tracker as the contract's cross-lane index, where tickets point and never store primary artifacts;
  `/work-items:decompose` ticket provenance now cites the PR carrying the source plan instead of
  the contract-slice path, which is pruned before merge and would dangle. Pre-PR publishes record
  slug + phase (a label, not a path) and backfill the PR reference as a comment once it opens.

## [0.8.1]

### Changed

- References to the renamed `/planning:plan` skill (was `/planning:architect`, planning 0.13.0 breaking rename) retargeted. Version bumped so existing installs receive the rewritten prompts.

## [0.8.0]

### Changed (breaking)

- **Skill renamed: `scan` → `scan-todos`.** `/work-items:scan` no longer exists; invoke
  `/work-items:scan-todos`. Under the `work-items` namespace the bare verb read as scanning
  tracker items; the skill sweeps the codebase's source comments for TODO/FIXME/HACK/XXX
  markers, so the name now states its object. No behavior change; no alias or renames-map
  entry, a clean break per the marketplace's settling-phase rename policy.

## [0.7.0]

Split the single `work-items` action-router skill into five focused skills. The capability set is
unchanged, the same taxonomy, seam, canonical-role remap, and recurring-schedule behavior, only
decomposed so each surface is invoked directly. The separate `setup` skill is unchanged.

### Changed (breaking)

- **One skill → five skills.** The `work-items` skill (an action router over 13 actions) is
  replaced by five skills. The nine backlog-CRUD verbs stay behind a sub-action router in `track`;
  the four multi-step surfaces each become a standalone skill. Invocation mapping:

  | Old | New |
  |-----|-----|
  | `/work-items:work-items` (bare, the stats dashboard) | `/work-items:track` (default = stats dashboard) |
  | `/work-items:work-items {stats\|list\|add\|start\|done\|due\|recheck\|search\|audit}` | `/work-items:track <action>` |
  | `/work-items:work-items triage` | `/work-items:triage` |
  | `/work-items:work-items work` | `/work-items:work` |
  | `/work-items:work-items decompose` | `/work-items:decompose` |
  | `/work-items:work-items scan` | `/work-items:scan` |

- **Shared context lifted to the plugin level.** The tracker seam, operation routing, label
  taxonomy, canonical-role resolution, recurring-schedule note, integration points, and gotchas,
  previously repeated in the router body, now live once in `reference/tracker-seam.md`, and each
  skill references it via `${CLAUDE_PLUGIN_ROOT}`. The `label-taxonomy.md` and `agent-brief.md`
  references and the `checklist.md` template moved from the skill directory to the plugin root
  (`${CLAUDE_PLUGIN_ROOT}/reference/…`, `${CLAUDE_PLUGIN_ROOT}/templates/…`) so all five skills
  share one copy; `topic-docs.md` was already there.

### Added

- **Per-skill eval coverage.** Each new skill ships its own `evals/evals.json`: `track` (empty-args
  stats default + the remapped-role due/recheck/audit cases), `work` (auto-select-and-claim + the
  remapped-role frontier case), `triage` (PR-as-item, verify-before-interview, never-re-triage
  decompose output), `decompose` (vertical-slice HITL/AFK dependency ordering), and `scan`
  (single-pass sweep + marker classification). The `work` case's workflow-chain example was updated
  to the current cross-plugin skill names.

## [0.6.0]

Raw-intake triage, canonical role labels, and the rejected-concept ledger check.

### Added

- **Canonical-role → label mapping.** The skills now speak three canonical roles,
  `autonomous-eligible`, `human-gated`, and `recurring-maintenance`, and resolve each repo-actual
  label string from the tracker binding (`.work-item-tracker.json`, `config.role_labels`).
  Defaults are the previous literals (`agent-ready` / `needs-human` / `recurring`), so existing
  consumers need zero migration. The role table and binding shape live in
  `reference/label-taxonomy.md` "Canonical roles"; `/work-items:setup` offers the remap interview
  (with an existence check on the target label and a warning that `human-gated` is shared with the
  seam's `list-frontier --autonomous` exclusion).
- **Rejected-concept ledger check at intake.** When the consuming repo keeps a ledger
  (`docs/out-of-scope/`, one file per concept), `add` and `triage` match incoming requests against
  it by concept similarity and answer from the ledger, appending the request to the concept
  file's "Prior requests" log, instead of re-litigating a prior rejection. `triage` records a
  newly rejected enhancement there and links it from the closing comment; already-implemented
  closes are never ledgered. Degrades gracefully: no `docs/out-of-scope/`, no check.
- **Triage eval coverage.** PR-as-item routing, verify-before-interview ordering, and the
  never-re-triage-decompose-output exclusion.

### Changed

- **`triage` reworked as the raw-intake state machine.** Triage now covers items the team did not
  author, meaning bug reports, incoming feature requests, and unsolicited PRs, through
  raw → verified → briefed → autonomous-eligible, with side exits to needs-info, human-gated, and
  close. An unsolicited PR enters the same intake as an issue: its diff is an attachment to
  evaluate, never an obligation to merge. Verification (reproduce the bug / confirm the diff does
  what it claims) precedes any interview, and a briefed outcome follows the agent-brief
  durability-over-precision rule (behavioral contracts, no file paths or line numbers). Items
  published by `decompose` are born triaged and never re-enter the flow.
- **Re-read-before-write + append-only discipline** on multi-turn shared artifacts (the recurring
  schedule, the checklist ledger, out-of-scope concept files, the tracker binding): re-read from
  disk immediately before writing and append/merge rather than rewriting from a stale in-context
  copy.

## [0.5.0]

Adopt the marketplace topic-docs convention (`docs/conventions/topic-docs/`, contract v1.0.0).

### Added

- **`reference/topic-docs.md`** is the plugin's binding to the contract: which paths the skill reads
  and writes per tier (the `work-items-checklist.md` ledger and ad-hoc notes are memory-tier under
  `.work/<slug>/`; tracker projections go through the seam, never files), the slug spec and
  self-ignore guard, and the two-location plan/PRD lookup.

### Changed

- **`decompose` default source moved to the contract tier.** The topic's `PLAN.md` / `PRD.md` now
  resolve via a two-location lookup: `docs/topics/<slug>/` (contract slice on the task branch,
  default) → `.work/<slug>/` (`contract_tier: local`). Previously the default was `.work/<slug>/`,
  which the convention classifies as memory tier, while plans are contract documents. The prior
  `.claude/notes/<slug>/` location is retired outright, with no compatibility layer; move residual
  content manually.
- The checklist emit path (`.work/<slug>/work-items-checklist.md`) is now governed by the binding:
  `<slug>` derives per the shared slug spec and the session's first memory-tier write verifies the
  resolved memory root's self-ignore guard (a `.gitignore` containing `*`, created and announced
  when absent).

## [0.3.0]

### Added

- **Re-runnable `setup` skill for the recurring schedule.** `/work-items:setup` interviews the
  consumer, infers candidate recurring items from the repo layout (dependency manifests, lint config,
  CI workflows, security surfaces), and writes the tracked `.github/recurring-schedule.json`, the
  bulk / initial-config path complementing the per-item `add --recurring`. Idempotent: re-run to
  reconfigure. Seeds new rows with today-based dates but never advances an existing row's cadence
  clock (that stays `recheck`'s job), ensures the required `recurring` label exists, guards `id`
  and `title` uniqueness (both reconciliation keys), and reconciles a renamed row's still-open
  `[Maintenance]` item.

### Fixed

- `due` and `work` now match a due recurring item's tracker item by the **full** `[Maintenance]
  {title}`, exact, never a bare prefix or substring, so a shorter title cannot spuriously match a
  longer item's record.

## [0.2.0]

Re-plumbed onto the provider-neutral work-item-tracker seam. The skill is now backend-agnostic; GitHub
is the bound adapter today rather than a hardcoded dependency.

### Changed (breaking)

- **Provider-neutral over the tracker seam.** Every tracker operation routes through the
  work-item-tracker seam. The skill calls `tools/work-item-tracker/work-item-tracker.sh <verb>` and the
  bound provider adapter executes it (contract: `tools/work-item-tracker/CONTRACT.md`). The skill core
  inlines **no** provider commands: coordination (create, claim, renew/reclaim lease, dependency links,
  sub-items, frontier selection, single-item fetch) uses seam verbs, and provider mechanics (filtered
  listing, search, aggregation, close, label/comment edits) reference the bound adapter's operations
  doc. Previously the skill called `gh` directly throughout.
- **Claim protocol is now assignee + lease, race-safe at the seam.** The label-based
  hold&nbsp;→&nbsp;verify&nbsp;→&nbsp;claim dance (`status:considering` / `status:claimed`) is retired.
  Claiming assigns the item and writes a lease comment; races are resolved by lease-comment identity,
  and a session-start `reclaim` runs idempotently to recover crashed sessions' stale leases. The claim
  identity is always the authenticated session user, never a shared bot.
- **New consumer requirement.** The consuming repo provides the seam at `tools/work-item-tracker/` and
  binds its active provider in `.work-item-tracker.json`. The skill no longer shells out to `gh` on its
  own; the GitHub adapter behind the seam does.

### Changed

- Backend-neutral vocabulary throughout: "work item" rather than "GitHub issue"; the description and
  action docs read against any bound provider.
- Removed the skill's `gh`-scoped `allowed-tools` and the inline `gh`-based pre-computed dashboard
  block; the dashboard now derives through the seam and adapter.
- The agent-brief template ships at `reference/agent-brief.md`.

## [0.1.0]

- Initial release: a GitHub-Issues work-item tracker skill covering `stats`, `list`, `add`, `work`,
  `start`, `done`, `due`, `recheck`, `search`, `scan`, `audit`, `decompose`, and `triage`, with a `gh`-backed
  hold&nbsp;→&nbsp;verify&nbsp;→&nbsp;claim multi-agent claim protocol.
