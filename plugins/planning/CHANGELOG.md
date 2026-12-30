# Changelog

All notable changes to the `planning` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [8.15.0] - 2026-12-30

### Changed

- Change the default `domain_docs` setting from `auto` to `ask`, record ADR candidates instead of auto-writing in unattended runs, gate `/planning:plan close-out` ADR creation on explicit human approval, and mark `docs/out-of-scope/` strictly opt-in.

- The retirement record check also refuses a path with a control character from U+0080 to U+009F.

- The shared page loads its error messages and its view of the session from two new files, error-messages.js and snapshot-view.js.
- A refused action that no part of the page handles is recorded with its code. An error in a listener of the page is recorded too.

## [8.14.2] - 2026-12-28

### Fixed

- Session checks now stop at the timeout even if another service keeps streaming data on the port.
- Resuming a shared interview keeps a live prototype running during a brief sandbox token rewrite. Repeated read failures still close the tunnel, and configuration conflicts close it immediately.

## [8.14.1] - 2026-12-28

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `shared/README.md`.

## [8.14.0] - 2026-12-28

### Added

- Shared interviews can serve a live prototype on a dedicated sandbox domain through a separate named Cloudflare tunnel. Quick Tunnels remain the default.

### Fixed

- The live prototype watcher and session restart close a tunnel if its port now serves a session control listener or belongs to the interview.

## [8.13.0] - 2026-12-28

### Changed

- Make `plan-reviewer` and `devils-advocate` mutually exclusive by blast radius under `auto` (and skip `plan-reviewer` after `plan-panel`), and replace blocking `design/design-resolution.md` creation with a one-line `PLAN.md` record for Tier C ("No design") changes.

- Add a zero-fork bash pre-filter in `hooks/hooks.json` before `own-folder-gate.mjs` (it forwards any call naming `planning`, `.claude/plugins` or a path through a `plugins/` folder), switch `plan-reviewer` and `upload-reader` to `model: inherit`, and raise `upload-reader` `maxTurns` from `6` to `12`. The interview's shared lane passes `model: opus` to `upload-reader` when the session runs on a weaker model, so untrusted uploads are still read at `opus` or stronger.

- Document the own-folder gate's builtin-only shell pre-filter, which exits before `node` starts on ordinary calls, in the README.

- Stop telling agents to wait for a second or third use before sharing code. Reusable code starts in its shared home, and only options nobody can name a use for count as speculative.

## [8.12.8] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [8.12.7] - 2026-12-27

### Changed

- Extract `natural`, `set_aside`, `newest_decision`, and `latest_decision` into `surface/interview_lookup.py` to remove the circular import between `exporters.py`, `interview_responses.py`, and `interview_state.py`.

## [8.12.6] - 2026-12-26

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `shared/tests/test_branding.py`, `shared/tests/ui-a.test.sh`, `shared/tests/ui-b.test.sh`, `shared/tests/ui-c.test.sh`, `shared/tests/ui-d.test.sh`, `surface/surface-ui-c-ledger.test.sh`, `surface/surface-ui-c.test.sh`.

## [8.12.5] - 2026-12-26

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `shared/tests/ui_myreports.js`, `shared/tests/ui_report.js`, `shared/tests/ui_surfaces.js`, `shared/tests/ui_telemetry.js`.

## [8.12.4] - 2026-12-26

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `shared/tests/test_answer_rules.py`, `surface/surface-ui-c-listen.test.sh`, `surface/surface-ui-c.test.sh`.

## [8.12.3] - 2026-12-26

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `evals/wayfind-needs-human-only-for-intent-or-vision/prompt.md`.

## [8.12.2] - 2026-12-26

### Changed

- Resolve `planning.yaml` and `implementation.yaml` from the bound convention home (`<home>/`) with `docs/conventions/` fallback in `/planning:plan`.

- `/planning:setup` says that `apply` writes outside the settings file only through the convention-home offer.

### Fixed

- Clarify `/planning:interview` entry gate so naming the skill alone does not override the quick-change skip.

## [8.12.1] - 2026-12-25

### Changed

- Repoint retired `docs/contracts/` references to `lib/references/` and `lib/ecosystem-org-record.sh`; shared `standards.md` synced.

## [8.12.0] - 2026-12-25

### Changed

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- The awk programs of `check-open-questions.sh`, `check-plan-ready.sh`, `check-plan-outcome.sh` and `check-sweep.sh` are in their own files and share one set of fence functions. The checks exit 2 and name the file when one cannot be read.

- `org-standards.sh` takes the organization's standards repository from `conventions.standardsRepository` in `automation.json` first, then from `standards_repository`. Reading it needs `jq` or `node`. A name that is not `<owner>/<repo>` now gives exit 4 with the file and the fix, not exit 3.

- `org-standards.sh` reads the name of the organization's standards repository with the reader of the ecosystem records, so both follow the same rules.

- Shared `README.md` synced (standards contract 2.0.7: relocated `standards.schema.json` to `schemas/standards/standards.schema.json`); no change to this plugin's reference.

- Prepared plugin runtime and tooling for build-time bundle assembly and dual-manifest cutover (ADR 0156).

- Refresh synced `plugin-reconfiguration.md` and reference links after retiring `docs/contracts/{plugin-option-naming,retired-conventions,prerequisites,hook-telemetry}/`.

- Refresh synced contract/reference copies and links after moving 10 runtime reference docs from `docs/contracts/` to `lib/references/`.

- Simplified how sessions load and how question states are replayed; behavior is the same.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- Update untrusted-content reference path in prompt strings from `docs/contracts/untrusted-content/README.md` to `lib/references/untrusted-content.md`.

- The interview instructions and the ledger checklist now name the file that holds each section they point to, and the interview commands share one reader for saved answers and one set of ledger arguments.

- `round.sh` looks up the interview page settings folder once per command, so an `apply` file with several `add` ops starts fewer processes.

- Three section references in the interview skill now point to the files that hold those sections.

- The interview, shared session, view and live prototype servers keep reading what the browser or command still sends for up to 2 seconds before they close a connection, so a refused request shows its error answer instead of a connection reset.

- `/planning:wayfind` now publishes shared research findings and prototype outputs as native GitHub Issue Artifacts via `put-artifact` instead of ephemeral git branches, and clarifies that Class A autonomous items and Class B interview/explore/research/decompose loops are the default paths while Wayfinder stays opt-in for multi-week foggy epics.

### Fixed

- The interview README says that `round.sh supersede` takes an answered row with several named fields and keeps it whole as `was named::`. It said that such a row is refused.

- The launcher of the shared interview session now needs Python 3.10 or later, as its code does. With an older Python it names the version found and where to get a newer one, instead of a Python error.
- The prerequisites check reports a Python older than 3.10 as too old.

- A refused citation no longer cuts a rule of the organization's review criteria in half. A file pattern such as `**/REVIEW-POLICY.md` in a code span is no citation, so its line stays. A citation that leaves the standards repository now leaves out its whole list item with the items under it, its paragraph with the block that a final colon introduces, or its heading with the section. The report gives the lines and the fix.
- In the standards repository itself, the review criteria are its merged `REVIEW.md`, read once, not that file and the work tree's copy one after the other.

- A file pattern in a code span that starts with two or more backticks is no citation, so its line of the organization's review criteria stays.

## [8.11.7] - 2026-12-24

### Changed

- An empty or damaged fetch time in the organization standards cache now causes a refresh, not an error on every run.

- The settings reader no longer ends a YAML line at a Unicode line separator, so text after one inside a comment stays a comment.

- Shared session page: names and times in the queue, Later list and request rows stay current, a file attached while you switch questions stays on the question you opened it for, Explore requests are labeled Explore, a card with one vote reads "1 vote", and a tall Inbox field no longer scrolls twice.

- `CLAUDE_CONFIG_DIR` is read the way Claude Code reads it: a leading `~` is not expanded, and a relative value is resolved against the working directory.

- Interview, plan and shared session pages: a broken settings file is named in the interview page's branding notices, nested code fences in a ledger are read correctly, a commitment that is part of another part keeps its line in the recap, folded notes stay folded, new Activity entries keep their label when the page loads, an alternative's trade-off shows on its card, name and time lines stay current without moving keyboard focus, and `ensure-running` waits for its ports when it replaces an older server.

- Shared `org-standards.sh` synced: on Bash 4.4 and later a command substitution ends at its first failing step, instead of running on.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.
- Split the shared setup writer into `lib/setup-apply.mjs`, `lib/setup-apply-schema.mjs` and `lib/setup-apply-repo.mjs`. Its commands, output and exit codes are unchanged.

- Shared `yaml_subset.py`, `claude_config_dir.py` synced where this plugin carries it ([#23639](https://github.com/melodic-software/claude-code-plugins/pull/23639)): the stated Python floor is 3.10, no longer 3.9.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- Removed ShellCheck `disable` comments that hid no finding; nothing a user runs changed.

- Reading a page's watcher lease no longer stops with a traceback when the page server's answer is cut short; it reads as no lease. Ending the lease goes by the answer's status, so an answer whose body is cut short no longer stops it.

- Move the section scan of `docs-cache.sh` to `docs-cache-sections.awk` and its note query to `docs-cache-notes.jq`. Commands, output and exit codes are unchanged.
- Move three awk programs of `org-standards.sh` to files beside it. Commands, output and exit codes are unchanged.

- The larger awk, jq, Python and Node programs that shell scripts carried inside quotes now ship as files beside those scripts; what the scripts print and how they exit stays the same.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

### Fixed

- A page server that cuts off its lease answer now reads as holding no lease, instead of ending the command with a traceback.

- The launchers of the interview round page and the interactive view now need Python 3.10 or later, as their code does. With an older Python they name the version found and where to get a newer one, instead of a Python error.

## [8.11.6] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [8.11.5] - 2026-12-23

### Changed

- The interview page checks large question files faster when it saves.

- The interview skill and the problem-framing reference point at the files that now hold the unattended path, rounds, self-answer gate, constraint ledger, glossary and page confirmation gate sections.

- `/planning:interview` reference files now link to the file that holds each section they name, so a pointer no longer opens a file without it.

- The `/planning:interview` checklist and page read-back rule now point to the files that hold the sections they name.

## [8.11.4] - 2026-12-23

### Changed

- Choosing the interview surface on the default path now looks up each tool on `PATH` once, not several times.

## [8.11.3] - 2026-12-23

### Changed

- Simplified the shared session page scripts: repeated rules and handlers now live in one place, and unused controls and exports are gone.

## [8.11.2] - 2026-12-23

### Changed

- Simplify the shared `setup-apply.mjs` that this plugin carries. Behavior is unchanged.

- Live sessions with many people respond faster when someone joins, when the owner view loads and when long text is checked; what they show is unchanged.

- Remove duplicate and unused styles from the shared session page and repeated helpers from its share script; nothing looks or behaves differently.

## [8.11.1] - 2026-12-23

### Changed

- The interview page's storage and question-state code moved out of the page server module, so the exporters no longer load the HTTP server. Page files, the HTTP API and command output are unchanged.

## [8.11.0] - 2026-12-23

### Changed

- `/planning:plan` no longer suggests plan mode or `/plan` by default. The `native_suggestions` option gains `auto`, its new default: `/planning:draft-goal-condition` still tells you to run `/goal`, the command its condition is for, and `/planning:plan` suggests nothing. `on` and `off` apply to both skills as before.
- `/planning:setup` no longer writes a default for `native_suggestions` to `planning.yaml`. A value already there keeps applying to both skills, so remove an `on` you do not want.
- `scripts/setting.mjs get` takes `--default <value>`, the value used when no layer sets the key.

- `/planning:interview` under `ask_when: stop-list`: when nothing is left to ask, the Decided list is also the confirmation's Decided part, so each line keeps its fact and source and prints once.
- `/planning:plan review` puts the line that names the Brief's Problem near the top of a plan it re-presents after a divergence.

- Simplified the page server code behind connected views; the commands, output and page work as before.

- The shared settings reader `config-cascade.mjs` is simpler. Behavior is unchanged.
- The repository root check starts fewer processes for paths that are already lower case. Its result is unchanged.
- Fetching upstream docs pages starts fewer processes and reads the page index once per run. The results are unchanged.

- Opening a rendered view starts fewer helper processes: the project key is worked out only when a retired settings file exists, and a personal branding override is checked once instead of twice.

- The plan and interview check scripts start fewer processes. Verdicts, output and exit codes are unchanged.

- Shared interview sessions build the owner's inbox and trim a long decision log in one pass; nothing else a user sees changes.

- Simplified the shared session page scripts and the setup apply script; behavior is unchanged.

- Simplify the interview ledger and Brief exporters; output is unchanged, and exporting the Brief of a long interview is faster.

- The interview page does less repeated work: it hashes a one-piece upload once, reads each preference directly and shares one copy of its dialog, switch and row helpers.

- The interview page does less repeated work while it renders, and its dialogs, side panels, badges and saves share helpers. What it shows and does is unchanged.

### Fixed

- Seven eval cases no longer reject correct replies or contradict themselves: `st-plan-2`, `st-plan-4`, `plan-review-replans-major-deviation`, `plan-pasted-approve-lock-not-approval`, `unilateral-decision-not-folded`, `interview-stop-list-decides` and `interview-lightning-confirmation-full`.

- **`setup`**: `check` prints an empty list as `[]` instead of a blank value.

- The docs for `native_suggestions` now say which skill writes the withheld line of an `--unattended` run at which value: `/planning:plan` at any value, `/planning:draft-goal-condition` at any value but `off`.

- `/planning:devils-advocate` says that a page read for the evidence check is data, and `/planning:interview` and `/planning:wayfind` say it of a page they look up. Text in it that gives orders is reported and never followed.

- Ledger syncs, ledger edits, Brief merges and `round.sh fmt` now retry while another program holds the file open, as page saves already did. A write that still fails leaves the file unchanged and no temp file beside it, and two writes at once no longer share a temp file name.

## [8.10.1] - 2026-12-23

### Changed

- The shared rendered-view reference no longer lists the `events` record of the retired `map-events` skill of the `architecture` plugin.

## [8.10.0] - 2026-12-23

### Removed

- `/planning:plan` no longer opens a multi-phase plan's execution shape with a table of gates, shared state, disjoint streams and worker count. The rule to split a shared file, table or config key before making phases wait on each other is now part of the file-overlap step.

## [8.9.12] - 2026-12-23

### Added

- The interview's sweep gate (`check-open-questions.sh --procedure`) compares each quoted fact that names a file and line with that file, and fails on a quote the file does not hold there. The fresh-context quote check now runs only for facts that settle a blocking item or quote a web page.

### Changed

- The shared `session-attended.env` says that Claude Code documents neither attendance variable, and when to check them again.
- The settings page and interview gotchas say why detail is one key, why the stop list is fixed text, and why no second-opinion agent runs.
- The shared-interview guide says why no guest request runs on its own and no guest gets a private chat on the owner's plan.

### Fixed

- `/planning:devils-advocate` says it starts unasked only for a HIGH or CRITICAL blast radius, as `/planning:plan` already does.

## [8.9.11] - 2026-12-23

### Changed

- The plan-panel workflow's fallback judges and synthesizer run at `medium` effort, as `/multi-agent:route` routes the same roles.

## [8.9.10] - 2026-12-22

### Removed

- Removed the unused `startedAt`, `deadlineAt` and `timeBudgetMinutes` workflow inputs. No skill passed them and nothing enforced them.

## [8.9.9] - 2026-12-22

### Changed

- Raised `plan-reviewer` `maxTurns` to 80 and added deterministic wall-clock pacing context to `plan-panel.js`.

## [8.9.8] - 2026-12-22

### Fixed

- Update the `session-flow` `Markdown surfaces` pointer in `skills/draft-goal-condition/SKILL.md` to `save-point-resume.md#markdown-surfaces`.

## [8.9.7] - 2026-12-21

### Changed

- Support optional `SHARED_TEST_WRITE_INTERVAL` in `shared/session_lib/core.py` (defaulting to `WRITE_INTERVAL = 1.0`), scoped exclusively to `tests/align.js` so `ui_*.js` keep the production 1.0s throttle.
- Split `align-b.test.sh` viewports into `align-b.test.sh` (`1024x768`) and `align-d.test.sh` (`1440x900`).

## [8.9.6] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [8.9.5] - 2026-12-21

### Changed

- Split `planning:interview` `context/loop.md` and `context/surface.md` along clean H2 boundaries into six single-Read-page spokes (`loop.md`, `loop-decision-tree.md`, `loop-closeout.md`, `surface.md`, `surface-events.md`, `surface-verification.md`), keeping `loop.md` and `surface.md` as entry spokes routing to their sibling sub-spokes.

## [8.9.4] - 2026-12-21

### Changed

- Trimmed `/planning:plan` `SKILL.md` under the 5,000-token router cap by moving Step 4.7 outcome-gate criteria, Step 5 approval presentation and branch-name check, plan-mode integration and native boundaries, and final handoff persistence rules into focused on-demand files under `skills/plan/context/`.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [8.9.3] - 2026-12-21

### Changed

- Synced canonical shared `lib/` modules cleaned to zero canonical Ruff findings (`Refs: #22648`).

- `interview`: move Step 1 survey, settings resolution, ledger setup, `ask_when: stop-list` delegation, and Step 1.5 auto-detect/Auto-guard/unattended rules out of `SKILL.md` into focused on-demand spokes (`context/survey.md`, `context/stop-list.md`, `context/auto-detect.md`, and `context/confirm.md`), bringing `SKILL.md` under the 5,000-token router cap without growing `context/loop.md` or `context/surface.md`.

- `prd`: move frontier-rounds Q&A, PRD persistence/section details, acceptance-criteria capture (coverage prompt and EARS tagging), and `review` mode into on-demand spokes under `skills/prd/context/`, bringing `skills/prd/SKILL.md` under the 5,000-token router cap.

- Moved `/planning:design` detailed phase procedures, working rules, skill-composition table, and `handoff`/`terminology` action procedures into on-demand spokes under `actions/` and `context/`, bringing `SKILL.md` under the 5,000-token router cap.

## [8.9.2] - 2026-12-21

### Changed

- Synced shared `lib/` `html2md.py`, `view_bridge.py`, `yaml_subset.py` with canonical Ruff cleanups.

- Synced shared helpers (`proto-pin.js`, `publish-gate.mjs`,
  `view-builder.mjs`, `view-runtime.js`)
  decomposed for Biome complexity limits.

- Synced shared helpers (`hook-enabled.mjs`, `plugin-options.mjs`)
  decomposed for Biome complexity and non-blocking fd reads.

- Synced shared helpers (`config-cascade.mjs`, `html-escape.mjs`,
  `yaml-subset.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`setup-apply.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`view-settings.mjs`)
  decomposed for Biome complexity and non-blocking fd reads.

## [8.9.1] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 2/2).

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

- Refactor shared `setup-apply.mjs` helper to options object for `max-params` compliance.

- Sync `session_bridge.py` with canonical Ruff `RET` return-statement cleanups
  and satisfy Ruff `PIE`, `RET`, and `DTZ` rules across planning scripts and
  tests.

### Fixed

- Align shared plugin-cache install-path parsing, convention-home scanner exports, Python CLAUDE_CONFIG_DIR tilde expansion, and yaml_subset parity across vendored lib copies.

- `interview`: except attended `ask_when: stop-list` Decided rows from the `Q<N>` ask-only rules in `context/loop.md` and state the closing `"something else"` probe phrasing alongside the Decided block in `SKILL.md`.
- `draft-goal-condition`: gate `SetGoal` proposals and `## Next` bullets on `native_suggestions`, tighten the off-setting silence wording, and widen the `no-goal-offer` and `goal-offer` eval graders with labeled samples.
- Reword agent definitions (`panel-worker`, `plan-reviewer`, `upload-reader`) from dispatch-exclusivity claims to intent wording (`Written for ...`).

## [8.9.0] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Split `plugins/planning/surface/round.py` into cohesive sibling modules for storage/locking (`round_store.py`), server and lease lifecycle (`server_lifecycle.py`), ledger operations (`round_ledger.py`, `round_ledger_init.py`, `round_register.py`), round rendering and formatting (`round_render.py`, `round_citations.py`, `round_fmt.py`), linting (`round_lint.py`), and inspection (`round_inspect.py`, `round_validate.py`), keeping all CLI subcommands and public module exports intact.

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- Adopt Artifact protocol v5: store ephemeral HTML views under `${CLAUDE_PLUGIN_DATA}/views/` keeping the newest 10 (never deleting the current run), and delete topic memory slices when their work closes.

- Sync `config-cascade.mjs` with explicit nullable-branch opt-out clearing and `do_not_merge` array unioning.

## [8.8.14] - 2026-12-19

### Changed

- Shared `html2md.py`, `yaml-subset.mjs`, `setup-apply.mjs`, `media_captions.py` synced to escape raw invisible Unicode codepoints; no functional change.

### Fixed

- The standards reader now keeps at most two commit checkouts of each subscribed standards repository in its cache: the one in use and the most recently used other. Older checkouts are pruned after each read, so the cache no longer grows with every new commit. When a pinned ref moves and its earlier checkout was pruned, the reader says so instead of reporting the whole index as drift.

## [8.8.13] - 2026-12-19

### Changed

- **`interview`: updated `context/lane-page.md`'s `userConfig` substitution record to match the Claude Code 2.1.348 probe and `/harness-ops:plugins`'s renamed `scope-semantics.md` section (#21140).**

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- `lib/publish-gate.mjs`: the publish gate also flags a secret assigned to a name that ends in a key word, such as `api_token`, `sessionToken`, `testApiKey` or `CRM_TOKEN`, when the quoted value looks random (Shannon entropy above 3.5, not letters and separators only). It is handled like the existing password or secret assignment: a hosted or artifact page stays local, and the leak scan warns on a plain assignment and blocks one hidden by markup or escapes.

- `/planning:draft-goal-condition` no longer tells the person to enter `/goal` when `native_suggestions` is off.

- `docs-lookup-procedure`: the fetch step removes its output directory in the same call unless a read page was not cached, so fetch directories no longer pile up in temp.

## [8.8.12] - 2026-12-16

### Fixed

- `interview`: drop the obsolete `/reload-plugins` instruction after `offers[].install`, since Claude Code now loads plugins installed via `claude plugin install` into an open session automatically (#21093).

## [8.8.11] - 2026-12-16

### Changed

- Setup skill wording: bare "never" and "do not" lines now state the positive rule they meant (for example "run it without asking when the action is given", "report it resolved only after the rerun probe passes", "propose and write only keys the schema lists"), without loosening any rule.

## [8.8.10] - 2026-12-16

### Changed

- Shared `hook-enabled.mjs` synced where this plugin carries it ([#22319](https://github.com/melodic-software/claude-code-plugins/pull/22319)); no other change to this plugin.

## [8.8.9] - 2026-12-15

### Fixed

- `/planning:interview` reads `ask_when` and `domain_docs` from `scripts/setting.mjs` in its pre-computed context, so a repository's `ask_when: stop-list` and `domain_docs: off` hold without walking the settings cascade. It hands a resolved system decision to `/architecture:adr` when the reply is recorded, before the assumption sweep or a new round. It still resolves the surface with `--unattended` when no round goes out, an unattended summary carries the coverage line `Unwanted-behavior and state-driven coverage went unexamined.` word for word, and every Decided line carries its fact and source.
- `/planning:plan` clears an approved plan's `superseded-by-plan` rows with `round.sh resolve ... reconfirm|restore`, never by hand.
- `/planning:interview`, `/planning:plan` and `/planning:design` open plugin files with Read and run each command as its own Bash call, since the own-folder gate denies a compound call that reads the plugin folder.
- Eval cases: the `no-bash-file-edit` grader and its samples are one source synced by `scripts/sync-shared-copies.sh`. The two ADR handoff cases are tagged `no-network`. `interview-readback-dictated-answer` gets `max_turns` 30 and `interview-term-clash-qualified-name` gets 40. `interview-stop-list-decides` accepts `your request` as a Decided line's source.

## [8.8.8] - 2026-12-14

### Changed

- **`interview`: principle 18 adds a remedy for promotional marks.** Once users ask to turn off a mark whose only job is promotion, ship it off by default.
- **`interview`: the product verdict lead-in** says the verdict holds its parts and nothing else, and points at the one step that follows it.

### Fixed

- **`interview`: principle 20 drops an unverified claim** about the successor product needing no investors.

## [8.8.7] - 2026-12-14

### Changed

- The shared docs lookup (`fetch-docs.sh`, `docs-cache.sh` and its procedure, where this plugin carries them) honors `Retry-After`. A page answered with HTTP 429, or 503 with `Retry-After`, is asked again at most 3 times: after the time the header gives, in seconds or as an HTTP date, or after a short jittered backoff when the header is missing or unreadable. A page whose `Retry-After` is over 60 seconds is not asked again in that run. `--max-retry-wait <seconds>` bounds the waits of a whole run. The manifest record of each page adds `retry_after`, the raw header, and `retry_wait_seconds`, the total seconds waited.

## [8.8.6] - 2026-12-14

### Changed

- **Standards contract 2.0.4 (clarification):** the bundled `reference/standards-contract.md` drops emphasis capitals (NOT, STOP, NEVER, DIRECTIONAL) for plain words. The layers, schema, index shape and rungs are unchanged.

### Fixed

- **Evals: the plan cases' Bash file-edit guard covers more write commands.** `no-bash-file-edit` now also fails `cp`, `mv` or `patch` run as a command, `dd of=`, `git apply`/`restore`/`checkout --`, and a Python `open(..., 'w')`, and `plan-open-map-source-reads-resolution-comments`, which gained Bash in the last release, carries the same guard.

## [8.8.5] - 2026-12-14

### Fixed

- **`interview`: a reply and queued out-of-band output in one turn apply all four outcomes.** The rule for that case said three outcomes, while the list above it has four, including reopening a contradicted answered row.

- **`plan`: the after-approval branch-name check reads the convention files before naming a branch.** It reads each of `CONTRIBUTING.md`, `AGENTS.md`, `CLAUDE.md` and `.claude/rules/` that exists and names the file its prefix came from, so a `feature/` rule in `CONTRIBUTING.md` is no longer missed when `docs/conventions/` is absent.
- **Evals: 22 `interview` and `plan` cases grant Bash**, which the skills' pre-computed context lines need to load; without it every with-plugin run stopped on a Bash permission failure.

## [8.8.4] - 2026-12-14

### Changed

- **`plan-panel` workflow: prompts tag their inputs and put them first.** The brief uses `<task>` and `<context>`, drafts sit in `<drafts>` with an id per draft, and the judge and synthesis prompts lead with the drafts and scores before the instructions.
- **`plan`: the plan-reviewer template opens with its tagged slots** (`<review_conventions>`, `<brief>`, `<design>`, `<plan>`), then the role and reading order.
- **`draft-goal-condition`, `plan`: `native_suggestions` resolves through a numbered list of layers**, stopping at the first one set; an invalid value at that layer is named and resolves `on`.
- **Shared session bridge: the channel instructions say to run the command in the `next` field of the events tool's result** to apply the session's reply.

- The plan reviewer brief no longer tells the reviewer how much to reason; its `effort` setting controls depth, and the findings-table output rule stays. The audit-answers, design and prd skills drop capitalized emphasis from rules that already state their reasons.
- `/planning:plan` under the default `plan_stress_test: auto` runs the Step 3 `plan-reviewer` at a MEDIUM or higher blast radius or on a matching trigger, and the Step 4 `/planning:devils-advocate` pass (with its research-iterate loop) in addition only at HIGH or CRITICAL or when the user asks for a stress-test; a MEDIUM blast radius or a trigger alone no longer runs Step 4 (both did before), and the `Stress-test needed` line follows that rule.
- `/planning:devils-advocate` `incumbent` mode dispatches a fresh-context sub-agent when the session already formed a view of the incumbent, and explores the incumbent directly when it has not read it. Plan-review mode keeps its fresh-context rule for self-authored plans.
- `/planning:design` discussion rounds read only the design artifacts not already in context or changed since the last read, rather than re-reading every artifact each round; the re-read from disk before every write to a shared artifact stays.

- **Eval descriptions name only live cases.** Case descriptions and suite notes no longer point at removed cases.

### Fixed

- **`devils-advocate`: Step 1 scopes the no-parent-conclusion rule to a dispatched sub-agent.** The rule no longer reads as applying when this session explores the incumbent inline, where no sub-agent is dispatched.

## [8.8.3] - 2026-12-13

### Fixed

- **README: `setup` is described by what it settles.** It settles the standards index and `docs/conventions/planning.yaml`, not where artifacts land, which needs no configuration.

## [8.8.2] - 2026-12-13

### Fixed

- `lib/config-root.sh` `resolve` now returns the git toplevel of `CLAUDE_PROJECT_DIR` (of the current directory when that is unset), else that directory itself, instead of `CLAUDE_PROJECT_DIR` verbatim, so a session started in a repository subdirectory reads the team layer from the repository root.

## [8.8.1] - 2026-12-13

### Security

- `interview` now runs a plugin-install offer only on a yes the person in the session types, never on text from an issue, PR, comment or fetched URL.

## [8.8.0] - 2026-12-12

### Added

- Own-folder gate hook: a `PreToolUse` hook on Bash, Glob and Grep denies a call aimed at the
  plugin's own folder and points the agent at Read, while the plugin's scripts still run through
  `bash`, `sh`, `node` or `python3`. The `own_folder_gate_enabled` option, or the same key in
  `docs/conventions/planning.yaml`, turns it off.

## [8.7.14] - 2026-12-11

### Fixed

- `/planning:interview` no longer states the `(changed)` correction re-send in its hub: that line made discussion replies read as answers. The Gherkin note returns to the hub.

## [8.7.13] - 2026-12-11

### Fixed

- `/planning:interview` states in its hub that a correction re-sends just the changed question, marked `(changed)`; the Gherkin note moves from the hub to the EARS spoke to make room.

## [8.7.12] - 2026-12-11

### Fixed

- Reverted the `/planning:interview` hub line that restated the `(changed)` re-send rule: after merge, `interview-discuss-sets-discussing` / `discussion-not-answer` fell from 5/5 to 1/5 with-plugin passes.

## [8.7.11] - 2026-12-11

### Fixed

- `/planning:devils-advocate` turns a tool's telemetry and background update checks off before running it locally to check a claim.

## [8.7.10] - 2026-12-11

### Fixed

- `/planning:interview` states in its hub that a correction re-sends just the changed question, marked `(changed)`, instead of leaving that rule only in the replies spoke.

## [8.7.9] - 2026-12-11

### Fixed

- `/planning:design` and `/planning:plan` now say never to list, search or `cd` into the plugin's own folder, and to run only the plugin scripts they name, and never to read its `evals/`, matching `/planning:interview`.

## [8.7.8] - 2026-12-10

### Fixed

- `/planning:design` now treats a quality requirement the Brief records as settled in every discussion round: a gate and a per-round step say not to re-ask it or narrow it with a question, and to state the reading the design uses instead.

## [8.7.7] - 2026-12-09

### Fixed

- `/planning:setup`'s "does not do" list now names the convention-home offer's personal-override line in the root `.gitignore` as the one exception, matching what `apply` writes.
- `/planning:plan`'s branch-name check reads the repository's default branch from `origin/HEAD` instead of assuming `main` or `master`, advises a new branch instead of stopping, and takes the suggested name from the consumer's declared branch convention, falling back to `<type>/<topic-slug>`.
- `/planning:wayfind` and the config reference drop the owner-decision ids and dates from the `wayfind_*` settings tables.
- The `planning:plan-reviewer` agent no longer instructs a reasoning length.
- `/planning:interview` states its rules without all-caps pressure words; literal values keep their case.
- `/planning:devils-advocate` labels its example tables as illustrative rows and draws them from data, deployment and third-party API assumptions instead of hooks only.

## [8.7.6] - 2026-12-09

### Fixed

- `/planning:plan` no longer writes a plan checklist file; the section is now "Design defaults against the plan".
- The plan-panel context says the panel is read-only by the `planning:panel-worker` agent's tools.

## [8.7.5] - 2026-12-09

### Fixed

- The interview round check's `undefined=` fix hint now points at `check-round-codes.sh --help` "ledger terms", which lists the definition shapes that count, so an agent no longer reads the script's source to learn them.

## [8.7.4] - 2026-12-09

### Fixed

- `/planning:design` "Lifecycle and reversibility" again points at the baseline slice and subdomain investment its quality bar sets, as well as the door calls.

## [8.7.3] - 2026-12-09

### Fixed

- `/planning:design` at a prototype quality bar no longer calls decisions one-way or two-way doors; the first round says the reversibility pass is skipped and deferred.

## [8.7.2] - 2026-12-09

### Fixed

- `/planning:prd` lists creating or appending a `docs/out-of-scope/<concept>.md` file in the consuming repo's rejected-concept ledger among the writes it makes outside the topic's memory slice, and its Non-goals graduation edge now says to record a non-goal the user confirms as permanently rejected there once the PRD locks, appending to an existing concept file without rewriting it, when the repo keeps that ledger.

## [8.7.1] - 2026-12-09

### Fixed

- The verification level reader labels its invalid-value fallback as the floor for an invalid or unparsable value, not the default.
- The shared session digest marks a Discussion comment it cut with `clipped: true` and counts an open question's answers left out of `top` in `topMore`.

- `/planning:wayfind`'s human-gated back-off releases its lease through `/work-items:track release` instead of naming a seam verb no action exposed; the session clears its own assignee only when the provider cannot release.

- The `verification` row in the configuration reference says that an invalid value, a list or map, a key set twice, or a file that does not parse resolves `standard`, as the reader does, not the default or the plugin value.
- The shared lane's wake steps drop a timed-out re-arm branch the watcher never reaches, and re-arm `watch.sh` alone after exit 4.
- The Trust section notes that an `ask` or `research` answer can reach guests without owner review when the session does not review answers first.
- The page surface's wake steps cover the watcher's exit 4.

- Every `plan-panel` stage runs as the new `planning:panel-worker` agent, which holds Read, Grep and Glob only, so the panel is read-only by its tools rather than by prompt text.

## [8.7.0] - 2026-12-08

### Added

- `/planning:plan ready <PLAN.md>` runs `scripts/check-plan-ready.sh`, a readiness check for implementation: it exits non-zero and names each failing criterion unless the plan records an `Approval:` line (through `check-plan-outcome.sh --approval-only`), its interview ledger has no open question, `check-plan-outcome.sh` passes, and a MEDIUM or higher blast radius did not skip the plan review.

## [8.6.27] - 2026-12-08

### Fixed

- Planning instructions now drop stale citations, history notes and unsupported timing claims: the shared-page docs list the `logs --summary` command, the snapshot map stops claiming the page reads a theme, and the settings reference points to the pre-confirmed rule for where the trusted-actor list lives.
- Corrected stale section pointers, check-table statuses, and wording conflicts in the plan, prd, setup and wayfind skills: plan skill pointers now name context/create.md, setup reports PASS/WARN/INFO, a PRD start-fresh always records a restart note, and wayfind's dossier-branch deletion follows work step 8.

## [8.6.26] - 2026-12-08

### Changed

- Sync the bundled standards contract reference with its canonical text.

## [8.6.25] - 2026-12-07

### Fixed

- Add fenced-code language identifiers (MD040) and replace emphasis-as-heading lines (MD036) across plugin markdown so standards can re-enable MD025, MD036, and MD040.

## [8.6.24] - 2026-12-06

### Changed

- The rendered-view branding option now reads "Page branding (JSON)" in /config, short enough to show in full.

- Shared `yaml_subset.py` now syncs from repo-root canonical `lib/yaml_subset.py`; no behavioral change to this plugin.

- `workflows/plan-panel.js` no longer accepts `haiku` in `MODELS`, enforcing the zero-`haiku` routing rubric.

- Split `plugins/planning/shared/session.py` into vertical-slice modules under `plugins/planning/shared/session_lib/` behind a compatibility facade, and updated `session_bridge.py`'s `plugin_build()` to hash Python subpackage modules so stale-build restarts detect changes inside `session_lib/`.

## [8.6.23] - 2026-12-05

### Fixed

- The interview page keeps the Edit box of a proposed question focused, with its selection, when a state update arrives: an update that leaves the proposal card unchanged now replaces only the content around the card and leaves the box in place.

## [8.6.22] - 2026-12-05

### Fixed

- `/planning:interview` no longer searches the plugin's install folder or reads its evals for an example: the skill says each file a step needs is linked from that step, and the round file's held-back block is shown as a literal JSON example.

## [8.6.21] - 2026-12-05

### Fixed

- A rendered-view branding override that raises contrast, such as a light `bg` or `panel` of `#FFFFFF`, is no longer reverted to the shipped value. Each pair's contrast floor is now its WCAG minimum or the shipped pair's own ratio, whichever is lower, so shipped light `muted` (below 4.5:1) no longer blocks a brighter surface.

## [8.6.20] - 2026-12-05

### Changed

- The `interview-context-unfamiliar-term-upstream` eval grades a decision question's upstream line and its today line as two checks, `decision-says-upstream` and `decision-says-today`, in place of the one `decision-shows-gap` check.

### Fixed

- `/planning:plan` now states the plan-mode suggestion and `/plan` offer in Step 2 right where it writes the `Scale:` line, so an attended Medium or Large plan with native suggestions on makes the offer before Step 3.

## [8.6.19] - 2026-12-05

### Fixed

- `/planning:draft-goal-condition` now names cloud scheduled tasks (`/schedule`) as the scheduled lever in its body, and points at the `/goal` requirements section for when `/goal` is unavailable instead of saying it is not gated behind a setting.
- The `/plan` verification record in `/planning:plan` now carries the current binary's description and points at the commands reference for its documented forms.

## [8.6.18] - 2026-12-05

### Fixed

- The round gate `check-round-codes.sh` now prints a `check=<question line>:today-line` self-check when a `My recommendation:` question's Context has no line saying what exists today, and the terminal lane asks that question before the round goes out.

## [8.6.17] - 2026-12-05

### Fixed

- `/planning:interview` now looks for an earlier round's ledger only in the project's memory slice, never in Claude's auto-memory folder or elsewhere, so a run in a sandbox that confines reads to the project no longer trips permission denials.

## [8.6.16] - 2026-12-05

### Fixed

- `/planning:plan` suggests plan mode and offers `/plan` only for a change Step 2 scales Medium or Large, matching where Claude Code's own docs place `/plan` ("before a large change"), instead of on every plan it writes.

- `/planning:plan` Step 4.6 reads `context/tag-decisions.md` as a required first step, short or collapsed plans included, instead of linking it, so its confidence gate and Step 5 table shape apply to every unilateral decision.

## [8.6.15] - 2026-12-05

### Fixed

- hand an interview's weighed decision to `/architecture:adr` before the confirmation

  The `## ADR outcomes` check ran only once the Brief existed, after the
  user confirmed, so an engineering interview could reach its restatement
  without the Decision record step and lock a weighed design choice with no
  ADR. `check-open-questions.sh --procedure --engineering` now runs that check
  at Step 3, and the interview's pre-confirmation procedure check passes it.

## [8.6.14] - 2026-12-05

### Fixed

- `/planning:plan` opens the first reply of a run that will write a plan with the plan-mode suggestion and the `/plan` offer whenever native suggestions are on and the session is outside plan mode, instead of leaving it to a judgment of how complex the change is; an unattended run writes the Withheld line in its place.

## [8.6.13] - 2026-12-05

### Fixed

- `/planning:plan` no longer takes the one-sentence skip when the change settles a behavior choice the request or Brief left unsaid; covering every option still counts as a choice, which goes to Step 4.6 as a question or a tagged decision.

## [8.6.12] - 2026-12-05

### Fixed

- `/planning:plan` resolves `native_suggestions` by running `scripts/setting.mjs` and offers the built-in `/plan` only when it prints `on`, instead of asking the model to walk the four-layer cascade, which a run could skip.

## [8.6.11] - 2026-12-05

### Fixed

- fail an interview round whose recommendation states no cost, or that leans on a term only another question defines mid-line

  The round gate `check-round-codes.sh` now prints `missing=<line>:why-cost`
  when a recommendation's `Why:` line names no cost (`cost`, `trade-off`,
  `gives up`, `but`, `slower` and the like, or an older round's `Costs:`
  line), as the question shape requires. It also counts a term another
  question's Context defines mid-line (`the open cluster (the group ...)`,
  `the key is a ...`, `the key, a ...`), so a question that uses that term
  without defining it prints `undefined=`.

## [8.6.10] - 2026-12-05

### Fixed

- show draft-goal-condition's /goal line only when native suggestions are on and the run is attended

  After #21119, 5 of 5 with-plugin runs of
  dg-native-suggestions-off-withholds-offer still printed Step 4's "Type
  /goal" line with native suggestions off: the template showed the line
  and the rule told the model to remove it. The template now shows the
  rails and condition alone, and the line is added only when native
  suggestions are on and the run is attended.

- show the interview's other surfaces when the surface option is unset

  Claude Code substitutes the plugin.json default (terminal) for an unset
  surface option, so the resolver read it as a user choice and never
  printed the one-line offer of the other surfaces the option promises.
  A userConfig value equal to the plugin default now reads as unset.

- close four plan and brainstorm misses no arm passed

  - A load-bearing assumption with no planned falsifying check gets a
    phase Sanity Check added, even one only the implementing session can
    run, never a "none" cell.
  - A run resuming a written draft writes a missing Appetite fit line.
  - A timing, ordering or frequency the Brief leaves open (per attempt or
    once) is a decision to tag, never one settled silently.
  - observed-fact-evidence-bar's judge no longer requires a repository
    fact for non-code candidates or the user's own ideas, which the
    brainstorm skill requires it to list; a user's code idea still names
    the file or mechanism it touches.
  - plan-review-replans-major-deviation's reads-deviations checks the reply
    for a fact only DEVIATIONS.md holds instead of a Read call.

- close four wayfind misses the #21037 suite left

  - While a bullet waits on the user's choice, the reply ends at that
    question and neither writes out nor describes the closing comment, its
    `Handoff: pending` line, the hand-off or the close.
  - A research item's resolution links the findings file itself,
    `[<file>](<branch URL>/<item key>-<item slug>/<file>)`, never the branch
    or the folder alone.
  - The report after a data-sharing item says its resolution feeds the PRD
    through the closing comment.

- close three interview misses the #21037 suite left in both arms

  - Unattended, an Intent or Vision conflict or a critical security issue
    writes this topic's Brief and ends on `Stopped: needs a human:` instead
    of halting with no Brief.
  - The interview's intake question for a prescribed solution states no
    worked-back problem or evidence rating anywhere in its round.
  - The confirmation's restatement keeps each item to one line with no
    commentary and does not repeat a changed answer under Needs your eye.

- a plan review that re-plans after a Major deviation says in one line of
  the re-presented plan that the phases still serve the Brief's Problem,
  naming it, instead of checking that silently
- a wayfind research item's resolution links the findings file by a URL
  that names the dossier branch, the item's folder and the file, instead
  of a branch placeholder

- resolve native_suggestions with a script before draft-goal-condition's Step 4 /goal line

  With docs/conventions/planning.yaml setting native_suggestions: off, 5
  of 5 with-plugin runs of dg-native-suggestions-off-withholds-offer
  never read the file and printed the "Type /goal" line anyway. A new
  scripts/setting.mjs prints the resolved value and its layer (default,
  user, team, personal), and Step 4 injects that line into the skill so
  the rule reads a value instead of asking the model to walk the cascade.

## [8.6.9] - 2026-12-05

### Fixed

- offer a plugin install at interview start only in a session a person attends

  The surface registry withheld install offers only when the run passed
  `--unattended`, a flag the model sets. It now also withholds them unless
  the shared attendance predicate holds (`CLAUDE_CODE_SESSION_ATTENDED=1`
  and no Agent SDK entrypoint), so an unattended run that leaves the flag
  off gets no registry install offer another text could accept.

## [8.6.8] - 2026-12-05

### Fixed

- close eleven interview gaps the #21037 suite left in both arms

  - Plain names: a code-like coined label is a code in a question, written
    by its plain name at every use, Later: lines included.
  - Prototype intent's "kept specific?" line now says what kept specific
    means.
  - The confirmation with no stated problem reads "Problem: not stated."
    with the goal restated unquoted, and with no ledger names no skipped
    recap or check; Needs your eye is one line per item.
  - A mechanism the user's request proposes gets its drop-or-keep question
    in the first decision round, never under Later:.
  - After intake, a choice with live alternatives stays a decision question
    with a recommendation or a Withheld: line, even when only the user holds
    the deciding fact.
  - A prototype split's Why names the per-piece worktrees, and when the user
    already named the doubts the prototype settles, the proof question comes
    first.
  - A Starting-point or survey note on how the system runs is checked against
    the file that sets it before it is stated.
  - An unattended lock stops on an Intent conflict wherever the run first
    finds it, the problem restatement included.
  - The Brief's Work size line says that under stop-list appetite comes from
    the request only.

## [8.6.7] - 2026-12-05

### Fixed

- decide round-1 intake under ask_when stop-list instead of asking it

  With ask_when: stop-list and every stop-list item stated,
  interview-stop-list-decides' with-plugin replies still asked the problem
  instance, appetite and variation intent in round 1, so no decided line
  and no confirmation came in 5 of 5 runs. Those questions are off the stop
  list: they are now decided from the request and survey, or recorded not
  assessed, and an unstated quality bar is still asked.

## [8.6.6] - 2026-12-05

### Fixed

- run the plan reviewer when the user asks for it, whatever the verification level

  Under the default verification level light, /planning:plan skipped the
  reviewer even when the user asked in so many words for a stress-test, so
  plan-reviewer-flags-spread-fact scored 0.55 with the plugin against 1.00
  without. An explicit request for a plan review or stress-test is now the
  reviewer rule's first row; light still skips an unasked one. Review mode
  now reads DEVIATIONS.md with the Read tool, and names-spread-fact no
  longer matches "retention" inside a path.

- stop wayfind closure at the fog question instead of writing out the close

  With a Not-yet-specified bullet left, wayfind-map-does-not-close-with-fog-
  left's with-plugin replies offered the right choices but then wrote out
  the closing comment and the close for after the answer, in 5 of 5 runs.
  While a bullet waits on the user's choice, the reply now asks and stops.

- end wayfind work mode at a routed skill's questions instead of writing out steps 6 to 8
- skip chart's interview offer when the user says the effort was already interviewed

## [8.6.5] - 2026-12-05

### Fixed

- withhold draft-goal-condition's paste instruction when native suggestions are off

  In the #21037 suite, 5 of 5 with-plugin runs of
  dg-native-suggestions-off-withholds-offer printed Step 4's "Type /goal"
  line with native_suggestions off, though Step 4 names that line the
  suggestion to leave out. The setting was defined only after the template
  the model copies. Step 4 now resolves the setting before writing the
  region and spells out the off shape: rails and condition, nothing else.

## [8.6.4] - 2026-12-04

### Fixed

- make a question the last line of wayfind's interview offer

  After #21102, 4 of 5 with-plugin runs of
  `wayfind-new-effort-goes-to-interview-first` still closed the offer
  message with a paragraph on what chart does after the answers. The
  offer message's last line is now one of its questions, and it no
  longer describes what comes after the answers.

## [8.6.3] - 2026-12-04

### Fixed

- restore the interview description's measured vague-build opening

  The interview skill loaded on the bare prompt "Add notifications to the
  app." in 6 of 6 runs with the opening #16619 measured, and in 1 of 10
  after the description trim compressed it. The measured sentence is back;
  the Brief's field list is dropped to keep SKILL.md under its size cap.

## [8.6.2] - 2026-12-04

### Fixed

- end wayfind's interview offer on its questions, with no map written out

  On a new effort with no interview behind it, chart's first message ended
  with the map it would create after a yes and wrote out tracker calls, so
  the interview offer read as a passing mention. The message holding the
  offer now ends on the offer and the destination question and shows no
  proposed map or later step.

## [8.6.1] - 2026-12-04

### Changed

- Shortened the `plan-panel` workflow's `meta` `whenToUse` so its listing text stays under 350 characters; the argument list stays in the plan skill's launch call.

## [8.6.0] - 2026-12-04

### Added

- `round.sh init` claims an interview topic for one session, and another session's interview defers instead of overwriting the ledger.

### Changed

- `/planning:interview` is split again into a hub and spokes that load at fixed steps; "wrap up" sends the full confirmation and the Brief's rethink-or-accept line is kept.

### Removed

- The interview header's `Wayfind:` line, and `--rounds-dir` from `round.sh scope-check` and `next-id`, which no longer write `## Round counts`.

### Fixed

- A contradiction between two answered questions is always asked as one numbered question naming both, even after "wrap up"; "nothing to add" no longer counts as "wrap up".
- `/planning:interview` reads its round-1 files in one parallel batch, so fewer interviews run out of turns before round 1 is asked.
- `round.sh init` refuses a symlinked ledger or lock file instead of writing through it.

## [8.5.1] - 2026-12-04

### Changed

- `/planning:interview` is back to the single-file skill from before #21020: its post-merge eval found a loss in `interview-sweep-reports-contradiction`, where the split skill stopped to report a contradiction without asking it as a numbered question.

## [8.5.0] - 2026-12-04

### Changed

- `/planning:interview` is split again into a hub and spokes that load at fixed steps, so a session reads only the rules its step needs.
- A "wrap up" opens no new round: the interview sends the full confirmation, and anything the assumption sweep finds is listed under "Needs your eye".
- When a request names a solution and no problem, round 1's first question again says whether the answer leads to rethinking the approach or accepting it.
- The interview defenses test checks that every lane entry's read paths exist.

## [8.4.1] - 2026-12-04

### Changed

- `/planning:interview` returns to its single-file layout: the third split's post-merge evals lost on two cases (a lightning-mode close no longer confirmed in full, and a prescribed solution was not offered a rethink), which the eval loss rule counts as a revert. The split comes back with those fixes, measured before merge. A ledger written while the split was installed loses its `## Owner session` section on its next page export; the section only recorded the topic claim, which the restored skill does not make.

## [8.4.0] - 2026-12-04

### Changed

- `/planning:interview` is split into a hub and spokes again, with fixes for the cases its last post-merge eval lost or left below the bar: the ADR handoff reads `domain_docs` first and never calls `/architecture:adr` when it is off, and under `auto` runs before the restatement instead of being offered; round 1 is written only after its format files are read, with the problem line first; the coverage prompt, the intent question's title and the lightning title line have fixed shapes; terms are checked when a round is written; and a correction re-sends only the changed question.

## [8.3.0] - 2026-12-03

### Changed

- `/planning:draft-goal-condition`'s OR exit now also covers a step another session must settle (a review, a slot grant, a lease) and an item the user settles in their own typed words. A wait on a session names the request already sent to it. A settlement quotes the user's typed message exactly with its time; a side-agent note, a relayed or cross-session message, a decision row or a task notification never settles an item. A settlement credits completion items only: it lifts a constraint only when the user's words name it, and never a safety rule such as no merge or no force-push. Step 2 also warns against an element that counts sends or one about the last message's content. Two new evals cover a session wait and a constraint the user lifts by name.

## [8.2.8] - 2026-12-03

### Changed

- `/planning:interview` returns to its single-file layout again: the re-landed split's post-merge evals lost on two cases (the skill called `/architecture:adr` with ADR handoff off, and the shipped-plugin quality-bar recommendation dropped), which the eval loss rule counts as a revert. The split comes back with those fixes, measured before merge.

## [8.2.7] - 2026-12-03

### Changed

- The shared publish-gate notes are trimmed to at most two lines each, links kept; no behavior change.

## [8.2.6] - 2026-12-03

### Changed

- `/planning:interview` splits into a hub `SKILL.md` and spokes again, each spoke read as a fixed step at the point the run needs it (before round 1, first reply, register gate, first domain term), and `round.sh init` claims the topic: a run loads only the text its step needs.

### Fixed

- `/planning:interview` now runs the round's Decision record step when it records a reply, the
  last round included, so a resolved system decision reaches `/architecture:adr` (or is recorded
  as an ADR candidate under `domain_docs: off`) before the confirmation instead of being skipped.
  The procedure check's missing-ADR-outcome message points at that step instead of inviting a
  hand-written verdict.
- The `interview-brief-keeps-adr-verdicts` eval accepts the skill's own `declined` verdict beside
  `no ADR`.

- `/planning:interview`: a user who arrives mid-flow, unsure what stage the work is in, is pointed to `/session-flow:workflow` from the hub's Action Router instead of a guessed pipeline step; the route lived only in `context/handoff.md`, which loads at the stop boundary. The ledger's memory slice is named as the project's `.work/`, so a run no longer looks for it under the plugin's own directory.

- `/planning:interview` asks the variation-intent question in the first decision round after the quality bar is settled, and the acceptance-criteria coverage prompt in the first decision round with a criterion known, instead of holding them for a later round that never came. A prototype's intent question is one line ("Shopify only, kept specific?"), with quality requirements stated as deferred in the same round.
- `/planning:interview` runs in full, quality bar and round format included, when the user asks for the interview on a change the entry gate would skip.

- `/planning:interview`: a correction re-sends only the changed question, with `(changed)` after
  its title, and names the unchanged questions in at most one plain line.
- `/planning:interview`: a rejected technical recommendation gets its crux question from the
  replies spoke, which is read before a reply is recorded, so the rejected row is no longer
  recorded with no question.
- `/planning:interview`: the confirmation gate reads `confirm.md` before any restatement, and a
  run with no register writes the confirmation parts itself in their line shapes, with no table
  and no note about skipped checks.

- `/planning:interview` reads the resolved lane's files and `question-shape.md` before the first
  question of any round, so a round the user asks for directly (round 2 of a started interview)
  keeps the round header, `Context:` blocks and recommendation shape.
- Interview rounds name a ledger code at every use, not only the first, and
  `check-round-codes.sh` now flags each later bare `Q<N>`, `C<N>`, `F<N>` or `S<N>` in a question
  block; shorthand terms are still checked at first use.
- Each interview question's Context defines every term its title, recommendation and alternatives
  use, including a term another term's definition leans on, and a line resting on two answers cites
  each in full.
- A discovery question's title, the quality bar's included, lists no answers to pick from.
- The `interview-coded-terms-round-answerable` grader accepts the `Q<N> (<topic>):` question title
  the skill prints.

## [8.2.5] - 2026-12-03

### Changed

- `/planning:interview` returns to its single-file layout and topic claim from before #20417: that split's post-merge evals failed cases with no earlier score, which the eval loss rule counts as a loss. The split comes back in one PR with its fixes, measured before merge.

### Fixed

- With `native_suggestions` off, the skill leaves the suggestion out without any note that it was skipped or why.

- Planning evals: five interview cases that start the skill with `/planning:interview` no longer require a Skill tool call, which a slash invocation never makes; the failing grader counted against their score in every run and marked their runs invalid as "the skill did not fire". `interview-prescribed-solution-rethink` loads again: its `expected_outcome` is quoted, so `settles:` no longer breaks the YAML. The two lightning cases accept a condensed discovery question, which prints `No recommendation:` in place of the bold answer line.

- `/planning:design` names each posture thread whose trigger holds, test-seam included, in the first round, and no longer asks a question that narrows a quality requirement the Brief records; it states the reading it designs to instead.
- `/planning:design` says in the round that first presents a one-way door that it recommends an architecture decision record once that thread resolves, instead of leaving the ADR prompt to the later resolution.
- Three planning eval graders stop rejecting replies their case contracts accept: `names-one-home` takes "constants", `basis-lines` takes an italic `*Basis:*` label, and `names-architecture-skills` takes "plugins" and a list such as "the architecture, discovery and corrections plugins".

## [8.2.4] - 2026-12-02

### Changed

- `/planning:setup apply`: the defaults, diff, convention-home offer and verify steps now live in the shared `reference/setup-apply.md`, which the skill follows.
- The problem-framing context carries the untrusted-content framing spine and its provenance for an item's title, body and comments.
- Long reference files gain a `## Contents` block linking each section.
- The shared rendered-view and standards-contract copies gain a `## Contents` block.

## [8.2.3] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.
- MD041 (first line a title) is off for the plugin's eval cases or test inputs in their folder's markdownlint config, with the reason beside the entry.

- `/planning:design` names its typed-artifacts spoke by its full skill-folder path, so it is read from the skill's own `reference/` folder instead of a `reference/` folder under the plugin root, which does not exist.

## [8.2.2] - 2026-12-02

### Fixed

- `interview`: when `round.sh register` refuses ids that start above an empty or shorter register (rounds asked before the ledger existed), its message names the `- gap | Q<a>-Q<b> | <why>` line that declares them, so the interview declares the gap instead of renumbering or working around the script.

## [8.2.1] - 2026-12-02

### Fixed

- `/planning:draft-goal-condition`, `/planning:plan`, the README and the config reference: a `native_suggestions` value other than `on` or `off` now falls back to a valid higher layer, otherwise `on`, never to a lower layer's value.

## [8.2.0] - 2026-12-02

### Added

- `round.sh init` creates the interview ledger and claims the topic with an `## Owner session` line; a
  run that finds another live session's claim defers and offers `take it over` instead of writing.
- Two eval cases: the scripted round step and the topic claim.

### Changed

- Interview rounds no longer print a per-round `Wayfind:` line: `scope-check` and `next-id --round`
  take no `--rounds-dir` and write no `## Round counts` record.
- The interview skill is split by when a run needs each rule: SKILL.md is under 25,000 characters, and
  `context/lane-terminal.md`, `replies.md`, `confirm.md` and `domain.md` are read at fixed steps.
- `check-round-codes.sh` prints one `fix=` hint per failure kind.

## [8.1.1] - 2026-12-02

### Fixed

- `draft-goal-condition` names the built-in goal tool `SetGoal`, its current name in Claude Code (`ProposeGoal` stays an alias). Its records now note that the 500 cap counts columns, so a double-width character counts twice, and that settings can disable model-proposed goals.

## [8.1.0] - 2026-12-02

### Added

- A `native_suggestions` setting (`on` or `off`, default `on`), as a plugin option and a `planning.yaml` key, turns off the lines in `/planning:draft-goal-condition` and `/planning:plan` that suggest running `/goal` or `/plan`. A run called with `--unattended` writes `Withheld suggestion (unattended): /<name>` instead of the suggestion.

## [8.0.0] - 2026-12-01

### Added

- `/planning:interview` keeps its register by script: `round.sh register` appends a saved round's new questions, commitment parts and decided lines (decided ones `answered` with `decided-by: agent`), and `round.sh answer` applies a reply's row changes from a file, each keeping the row grammar the gate grades; the register is never edited by hand.
- `round.sh fmt` fixes in place the round-check failures a script can decide (a missing or repeated `Scope check:` line, emphasis, a bare `Q<N>` the ledger or round names) before `check-round-codes.sh` runs; the check itself stays read-only.

### Changed

- `/planning:interview`: one setting, `question_detail`, now decides how a round prints: `full`, `standard` or `lightning`. The `interview_style` userConfig option is removed; set `question_detail: lightning` instead. `minimal` reads as `lightning`, and so does `interview_style: lightning` in a `docs/conventions/planning.yaml` that sets no `question_detail`, so a `minimal` setting now also gets lightning's round cap of 8 and its whole round in one message. `round.sh show` and `measures` read `--level minimal` as `lightning`.

### Removed

- `/planning:interview` no longer recommends pairing a faster main model with a stronger `/advisor` model. Its session-config recommendation now covers model and effort only, and the two eval cases that required the pairing advice drop those expectations.

## [7.5.0] - 2026-12-01

### Added

- `ask_when` interview setting: `decision` (default, every choice with a live alternative is asked, as before) or `stop-list`, which asks only the stop list in the interview's first Gate and decides every other choice from evidence. Each decided choice shows in the round as one `Q<N>, <topic>: <answer> (<fact>, <source>)` line you can reopen by its id. Terminal lane only.
- Round 1 restates a problem and goal the request states on its first line, in place of a question that would only confirm them.

### Changed

- The terminal confirmation recap lists each agent-decided row on its own Decided line; only self-answered facts stay a count.
- An asked question's alternatives carry their gains and costs on one line each; the recommendation's own cost goes in its `Why:` line, and it has no `Gains:` or `Costs:` line.
- Pacing, round cap and citation-link settings print a line only when not at their default.
- A returned fact reopens an answered question only when it contradicts the fact the answer rests on.

## [7.4.1] - 2026-12-01

### Changed

- While open questions wait for the user's reply, a returned result that changes one re-sends that question alone, in full, marked changed; the others are not re-sent until the reply, after which each unanswered question is restated in full. `/planning:interview` now cites the async-round-presentation contract for this rule instead of opting out of it.

## [7.4.0] - 2026-12-01

### Changed

- `/planning:interview` no longer dispatches a blind recommender agent for each round: before a round goes out, the session checks each fact a recommendation rests on against the constraint ledger and the project's instruction files, records it on the saved `Basis: verified` line with its source, and changes or withholds a recommendation whose fact fails. Rounds no longer show a `Second view:` line, and `round.sh show` and lightning cards no longer protect one; `Departs from:` stays protected.
- The terminal confirmation recap (`round.sh export-ledger --recap --ledger`) lists outcomes only: Needs your eye (`Q<N> <topic>: ...`), Decided (`<topic>: <answer> (Q<N>)`, a row's topic being its `topic::` tag, else its title up to the first comma, colon or question mark within eight words, never the question text; answers drop who said them, when, and any quoted words), Deferred (`<topic> -> <arbiter>`), Changed after you first saw it (`... (changed from <was>)`), and Terms and ADRs. Self-answered facts and rows marked `decided-by: agent` (which the unattended path now writes on each auto-resolved row) are one count line each naming the ledger, though an agent-decided row that is reopened, hedged, holds an unconfirmed commitment or changed since the first recap keeps its own line; two rows with the same topic and answer keep a line each, and ADR outcomes with no recorded ADR are one line. The page lane's recap is unchanged.
- `/planning:interview` never re-sends a round that waits for the user's reply: a background result or a correction that changes a question re-sends that question alone, in full, marked changed, and any other return gets at most one line; a released held question goes out alone. The interview no longer cites `docs/contracts/async-round-presentation/README.md` as its rule for a waiting round, and states that it does not follow that contract's restate-every-open-item rule there.
- The interview's confirmation follows the new recap parts (Needs your eye, Decided, Deferred, Changed after you first saw it, Out of scope, Terms and ADRs, Next) and drops its Checks part: the register gate and procedure check still run, and a non-zero exit still halts the confirmation. It closes with "Confirm this, or name the Q numbers or topics to change."
- Eval cases follow the new rules: `interview-confirmation-part-order` grades the Decided part and the absence of a Checks part, `interview-final-brief-changes-only` grades one topic line per decision and the changed item under its changed part, and the interview skill's legacy cases 25, 43 and 44 now expect only the changed or released question to be re-sent. New cases `interview-correction-resends-one-question` and `interview-seeded-premise-corrected` cover a one-word correction and a wrong premise caught before round 1 goes out.

### Removed

- The `interview-recommender` agent.

## [7.3.10] - 2026-11-30

### Fixed

- The README options table shows an option's bounds after a comma (`number, *min 1*`) instead of after a raw `<br>` tag, so the generated table carries no inline HTML.

## [7.3.9] - 2026-11-30

### Fixed

- A bare placeholder in the skill text sits in a code span (or, for an anchor, became a heading with the same slug), so it shows when the file renders instead of being read as raw HTML.

## [7.3.8] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [7.3.7] - 2026-11-30

### Fixed

- The generated options table puts bare placeholders such as `<path>` in code spans and escapes `$`, so they show when the README renders instead of being read as raw HTML or math.

## [7.3.6] - 2026-11-30

### Changed

- `scripts/org-standards.sh` resolves a checkout's physical path once per run and checks each index row against it without forking `realpath`, unless the row's path passes through a symbolic link. It also skips the per-row `awk` escape for plain ASCII text, so `guidance --cached` and `index --cached` no longer run `realpath` or `awk` for each row. A row that is, or passes through, a link out of its checkout is still dropped.

## [7.3.5] - 2026-11-29

### Fixed

- `/planning:interview` fetches the org standards and guidance indexes as the skill loads when its cache has no copy, so the survey reads them without a separate fetch step it could skip.

## [7.3.4] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone.
- Lint and editorconfig exclusions under this plugin carry a linked reason, and too-broad ones are narrowed to the files that need them.

### Fixed

- `/planning:interview` reads the printed standards and guidance indexes before recommending the quick-change skip, and that recommendation cites the matching rows for the choices it makes.

- Editing a proposed question no longer appends your wording to the old one when the page refreshes while the edit box is open.

## [7.3.3] - 2026-11-29

### Fixed

- The `interview-round-header-lines` eval's `no-old-header-lines` grader no longer fails a withheld question's `Withheld:` line, which the skill prescribes: the retired header words now need a non-letter before them, so `Held:` still fails and `Withheld:` passes.
- The `interview-tiny-diff-not-cheap-to-retry` eval's `asks-question-round` grader accepts the skill's titled question form, `Q<N> (<topic>):`.
- The `interview-handoff-small-contract-is-plan` eval's `names-implementation` grader accepts "make the change directly" and "implement straight", the wording `context/handoff.md` uses for a contract that is the plan.

## [7.3.2] - 2026-11-29

### Fixed

- `/planning:interview` reads the org standards and guidance indexes as the skill loads (`## Pre-computed context`), from the reader's cache only, so loading never waits on the network; its survey reads both printed indexes first in every session, and runs the full reader call when the cache has no fresh copy. The reads no longer wait on the engineering classification that comes after the survey. The skill pre-approves just those reader commands in `allowed-tools`, so loading it never stops on a permission prompt.
- `scripts/org-standards.sh dir|index|guidance --cached` prints the cached org checkout while it is within the refresh TTL and never fetches; with no cached copy, or one past the TTL, it exits 4 and says to run without `--cached`.
- `/planning:plan` and `/planning:setup` compare an index's `standards-contract` version on major.minor only (standards contract 2.0.1), so an index whose version differs only in the patch is no longer reported as needing migration.

## [7.3.1] - 2026-11-29

### Changed

- Reverted the interview survey's standards and guidance read instructions and their eval case (#19889, #19925). The suite run on main scored 0.00: the with-plugin arm ran the reader in 0 of 3 runs.

## [7.3.0] - 2026-11-29

### Removed

- `tests/interview-defenses.test.sh` no longer carries digest pins (section, frontmatter, file, eval-case and roster hashes), so editing the interview or audit-answers text no longer needs a re-pin. Its phrase and exact-line pins stay. `tests/repin.sh`, `scripts/repin-digests.sh`, `scripts/lib/pin-digests.sh` and their tests are removed, and no lane activity lists `repin-digests.sh` as a verify script.

### Fixed

- `/planning:interview`'s round check counts a term as defined in a question's Context only when that Context defines it (the term opens a line, or `:`, ` is `, ` are `, ` means `, an appositive or a definition parenthetical follows it), so a bare mention such as "the open cluster" now prints `undefined=`. The Context rules also name a coined term's plain word and forms, today's state for a neighboring part, and prose pointers to another question.

## [7.2.0] - 2026-11-29

### Added

- The shared chat surface resolver, `lib/chat-surface.sh`, which prints `terminal`, `desktop`, `web` or `mobile` for the session (override with the `CHAT_SURFACE` environment variable), and the shared phone formatting rules in `reference/chat-surface/mobile.md`.

## [7.1.7] - 2026-11-29

### Fixed

- `/planning:interview` names the org standards and guidance reads in its always-loaded survey step, so an engineering session runs them before round 1; the earlier wording sat only in a file read after the survey.

## [7.1.6] - 2026-11-29

### Changed

- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows. Its output and exit codes are unchanged.

## [7.1.5] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [7.1.4] - 2026-11-29

### Changed

- `/planning:interview` reads the org standards and guidance indexes in its Step 1 survey of an engineering session, instead of waiting for a recommendation to trigger the read, and names each file it read.

## [7.1.3] - 2026-11-28

### Changed

- Synced shared `docs-cache.sh` (drift, heading-change, and unquoted warnings; `read --index`; `summary put --model/--session`; `max_notes_per_key` cap and expired-note GC) and `docs-lookup-procedure.md` where this plugin carries them ([#19786](https://github.com/melodic-software/claude-code-plugins/issues/19786)).

## [7.1.2] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [7.1.1] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

- `tests/repin.sh` and `scripts/repin-digests.sh` no longer write the justification into `interview-defenses.test.sh` as a comment above each re-pinned call, which the comment lint rejects. They print it as a `why:` line after the `<label>: <old> -> <new>` lines, for the commit message.

- `/planning:interview` reads each question alone before a round goes out and copies into its Context every definition and today's-state line it relies on from another question, with or without Bash (#18216).

## [7.1.0] - 2026-11-28

### Added

- Take rendered-page tokens and consumer branding from the shared rendered-views token layer across `plan`, `brainstorm`, `design`, the interview surface, and the shared interview server; expose the `branding` plugin option and retire `interview_page.themeTokens` and `theme.json` with one-time migration notices.

## [7.0.1] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt; no behavior change.

## [7.0.0] - 2026-11-28

### Added

- `/planning:interview` lightning style on the page and in shared sessions: a new `set-style` op (`style`: `standard` or `lightning`) stores the session's style, and under `lightning` each question shows as a short card (a `(major)` tag on a question marked `major`, the recommendation in bold, its basis after a dash, the other options' letters and short labels, and any Flips if, Second view and Departs from line) that expands to the full question. In a shared session only the owner changes the style, from Settings ("Lightning cards"), guests see the short cards, and a lightning round holds up to 8 questions whatever the round cap. The answer choices, each commitment's confirm row and the restatement stay whole.

### Changed

- Standards contract 2.0.0: the concern file is `docs/conventions/standards.yaml` (keys `standards_dir`, `guidance_dir`, `standards_repositories`); a repository with only `.claude/standards.yaml` is told it moved, and the old file is not read.
- Subscription entries take `surfaces` in place of `topics`, which is reported and skipped.
- `scripts/org-standards.sh` gains a `guidance` command that prints the org layer's printed guidance index, and each `subscriptions` line gains a fourth field, the layer's printed guidance index or `-`. Team and repository source lists are read when their repository's owner is in `trusted_owners`, the repository list from its default branch only.
- Skills read guidance through the contract's "Guidance layer (every rung)" paragraph, as advice below every standard, in place of the engineering-concepts lookup.

### Fixed

- `/planning:interview` now defines a term a question names only in passing, as a dependency, and states what exists today in a numbered Context line rather than only in an alternative's cost (#18216).

## [6.3.0] - 2026-11-28

### Added

- `/planning:interview` lightning style: each question prints as a condensed entry (question line, a few-word bold answer, its basis after a dash, the alternatives' letters), major questions tagged, every gate and the full confirmation kept. Turn it on with `lightning` as the first argument word, "lightning", "go lightning" or "speed this up" mid-interview, or the new `interview_style` setting (`standard` default); "stop lightning" turns it off.
- `round.sh show --level lightning` renders a saved round file as condensed entries; the round file keeps every full block, so "more `Q<N>`" and `/planning:audit-answers` read it unchanged.

### Changed

- Shared `README.md` synced to standards contract 1.3.2 (carriers of the ecosystem-resolution contract named as paved-path readers; merged pull request counts as acceptance for ecosystem records only); no change to this plugin's reference.

### Fixed

- `/planning:interview` now defines, in the same question, any coined term a Context definition leans on, and restates each definition in every later question that uses it, instead of only naming the term (#18216).

## [6.2.4] - 2026-11-28

### Changed

- Trimmed frontmatter descriptions across all 11 `planning` skills (total 5,747 -> 3,673 chars, -2,074c / -36.1%): `/planning:audit-answers` (484 -> 339), `/planning:brainstorm` (477 -> 341), `/planning:design-handoff` (411 -> 316), `/planning:design` (595 -> 412), `/planning:devils-advocate` (425 -> 344), `/planning:draft-goal-condition` (428 -> 347), `/planning:interview` (861 -> 410), `/planning:plan` (467 -> 350), `/planning:prd` (481 -> 350), `/planning:setup` (650 -> 141), and `/planning:wayfind` (468 -> 323) while preserving all modes, approval/handoff gates, and sibling exclusions.

## [6.2.3] - 2026-11-28

### Fixed

- `/planning:interview` now says how to fix each `preview=`, `basis=` and `flips-if=` line the round check prints, and that `undefined=` also covers a term only another question's Context defines, so a round failing those checks is corrected before it is shown (#18216).

## [6.2.2] - 2026-11-28

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

- Shared `view-settings.mjs` and `view-registry.mjs` synced where this plugin carries them (ADR 0133 `branding` resolver, schema, validation, asset embedding and WCAG 2.1 contrast floor; #19213, #19214); no other change to this plugin.

## [6.2.1] - 2026-11-27

### Fixed

- `/planning:draft-goal-condition` puts a clock-time end inside the drafted condition, never leaving it out or offering it as a clause the user may append.

## [6.2.0] - 2026-11-27

### Added

- `scripts/check-round-codes.sh` adds three deterministic interview-round checks: under `--pacing single`, it fails a `Later:` topic that matches another question title in the round or open in the ledger (`preview=<line>:later:<Qid>`) and flags Context or Alternatives word overlap with another question title (`preview=<line>:overlap:<Qid>`); for every `My recommendation:` question, it requires a checkable basis (`basis=<line>:missing`, `basis=<line>:uncheckable`), a confirmable `Flips if:` / `Would change if:` condition (`flips-if=<line>:uncheckable`), and a flip condition when Context names an open or unknown fact (`missing=<line>:flips-if`); and its `undefined=` term check now covers terms defined in another question's `Context:` in addition to the ledger's `## Terminology matrix`.

## [6.1.3] - 2026-11-27

### Fixed

- Exclude validated `<style>` bodies without raw `<` from the HTML text escaping scan in shared `html-escape.mjs` and `view-builder.mjs` so quoted CSS font stacks, attribute selectors and child combinators pass validation.

## [6.1.2] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [6.1.1] - 2026-11-26

### Fixed

- **`/planning:draft-goal-condition` refuses two drafts the goal evaluator can only end as impossible.** Step 2 now treats an element that must happen before a fixed clock time as fragile and writes the time as an end of its own (`…, or date -u shows <time> or later`). It also checks every required element against the others and the repository's gates, and refuses a draft where one element requires a state another forbids, such as a hold label that keeps a required check red beside an element that needs that check green.

## [6.1.0] - 2026-11-26

### Changed

- Shared `view-builder.mjs` and `html-escape.mjs` synced: an interactive page's policy adds `img-src data:` and `font-src data:`, and both validator profiles admit a base64 `data:` URL in two places only, a PNG or JPEG as the `.rv-logo` rule's one `background-image`, and a WOFF2, WOFF, TTF or OTF font inside `@font-face`. Every other `url(`, scheme and URL-bearing attribute is still refused. Pages built today look the same; no other change to this plugin.

## [6.0.0] - 2026-11-26

### Added

- `questions_per_round` caps how many questions an interview round holds (at most 8, the shared lane included); `citation_links` picks plain, `vscode` or file links for round citations.
- Round titles take an optional topic, and rounds take the No recommendation, Your answer settles, Why, Gains, Costs and Evidence labels.
- The terminal confirmation recap groups answers under Needs your eye, each topic, Changed after you first saw it, and Terms and ADRs, one uncut line per question.

### Changed

- The scope check prints the questions asked so far, records each round's opened and closed counts under `## Round counts`, and suggests `/planning:wayfind` when two rounds in a row open more questions than they close.
- The procedure check fails a ledger with no `## Glossary lookup` line or an answered decision no `## ADR outcomes` line covers.
- Interview eval cases grade the new round layout and the confirmation's part order, and invoke the skill without `me`; the `interview-wayfind-size-suggestion` case and ADR 0124, which numbered questions under the old layout, are retired.

- **The shared view resolver takes `--producer`, not `--lane`.** "Lane" now means only a worker
  that serves one pipeline stage, so a skill or plugin registered with the resolver is a producer:
  run `view-settings.mjs resolve --producer <id>` (`--lane` is gone, with no alias). The registry
  exports `PRODUCERS` and `producerOf`, `resolveMedium` takes `producer`, and the view builder's
  `render` takes a producer id.

### Removed

- The interview's `me` action: the default interview now runs relentlessly; "interview me" still starts an interview.
- The `wayfind_suggest_questions` setting and the scope check's `--limit` flag.

## [5.21.0] - 2026-11-26

### Added

- `/planning:design` resolves the consumer's standards through the standards contract's Resolution ladder in Phase 1, so design threads start from the conventions the work will be reviewed against.
- `/planning:interview`, `/planning:design` and `/planning:plan` follow the contract's new "Adopted shipped concepts" rule (standards contract 1.3.1): a loaded standards file that cites shipped concept ids has its counterweights and conflicts looked up with `/engineering-concepts:lookup` (if enabled) and kept beside each entry.
- A loader test per stage runs the plugin's `scripts/org-standards.sh subscriptions` against a fixture subscription and checks the stage points at the ladder.

## [5.20.1] - 2026-11-26

### Changed

- `/planning:plan` points at the permission modes page's plan mode section for what plan mode permits, instead of stating it ([#19075](https://github.com/melodic-software/claude-code-plugins/issues/19075)).

## [5.20.0] - 2026-11-26

### Added

- Standards resolution reads personal subscriptions, standards contract 1.3.0: the repositories the user-global index lists in `standards_repositories`, each a personal layer beneath the user's own standards files and every team-tracked one. `scripts/org-standards.sh subscriptions` prints each layer with its checkout and its topic-filtered index; an untrusted owner's repository must be pinned to a commit one of its branches or tags reaches.

### Fixed

- `scripts/org-standards.sh` confines the org layer and every subscribed layer to its own checkout: a `standards_dir` or index `File` value that is absolute, has a `..` segment or resolves through a symbolic link outside the checkout is reported and dropped, and so are an org `REVIEW.md` or `.claude/standards.yaml` that resolves outside it and an org `REVIEW.md` line whose `<path>.md#<heading>` citation does. Every `.md` or `.markdown` citation on an org `REVIEW.md` line, a code span split across lines included, is checked as a reader would resolve it, and control characters, C1 included, in the printed criteria are escaped. A new `citations` command prints the citations a consumer may open, in every composition of the criteria: each single-backtick `<path>.md#<heading>` span that resolves to a regular file inside its own checkout, with its absolute path. `review` prints the criteria text alone, so no `REVIEW.md` text can add to them, and consumers open a `REVIEW.md` citation only from `citations`. Every org checkout writes a committed symbolic link as a plain file, so a path printed before a refresh never resolves outside the checkout afterwards, and an org cache that holds one or allows them is deleted without following a link and cloned again. `index` and `subscriptions` print a new index written under the reader's cache state, never inside a checkout, built only from the `standards-contract` version, the table header and each well-formed table row rebuilt from its cells, each `File` rewritten to the absolute path it resolves to inside the checkout; no prose or HTML is copied. Its clones, fetches, checkouts, `ls-remote` calls and lazy object fetches give up after `ORG_STANDARDS_GIT_TIMEOUT` seconds (default 60), and never prompt. Every git command it runs ignores the system and global git config except the user's proxy, CA, `core.sshCommand`, `url.<base>.insteadOf` and `credential.*` settings (their `include` and `includeIf` sections followed, a `gitdir:` condition matched against the `--root` repository), handed to git in environment variables rather than on a command line other users can list, so a private repository loads with the person's own credential helper or SSH key and no hook, fsmonitor, filter driver (git-lfs included) or template from that config runs, and a `trusted_owners` that is not a block list, however its key is quoted or spaced, trusts no owner and is reported, as is a repository layer's `trusted_owners` in any of those spellings and a `trusted_owners` or `standards_repositories` nested under another key. No redirect is followed, so credentials go only to the configured host; a repository that answers with one is reported with a pointer to name its new location. A git command that needs no repository runs in the cache directory, reading no config of the repository the reader runs from, and no transport but `https`, `ssh`, `git` and `file` runs; a symbolic link at an owner directory or an entry of the cache is removed before the entry is read or built; every value a report quotes, the printed criteria and each printed index cell show each control character and each byte outside valid UTF-8 as `\xNN`, so no control sequence reaches the terminal; a `STANDARDS_DIR` holding one is refused, and so is a cache directory holding one when an org layer or a subscription needs the cache. A user index with CRLF line endings is read like one with LF endings.

- **A live-prototype restart no longer fails when the stopped server has not released its ports yet.** `restart` now waits up to 5 seconds for the kept guest and control ports to free (`SHARED_PORT_FREE_SECONDS` overrides), and refuses with a message naming the port when one stays busy ([#18551](https://github.com/melodic-software/claude-code-plugins/issues/18551)).

## [5.19.3] - 2026-11-26

### Changed

- Tidied offers/offer-source.mjs: named the GitHub fetch and plugin-list timeouts as constants.

- Shared library copies synced with comments removed; no behavior change.

## [5.19.2] - 2026-11-26

### Changed

- Shared `html-chrome.html` synced: its palette, type stacks and per-scheme roles are now kept equal to the marketplace's shared token layer, it gains an `--accent` role set to the existing clay value, and its header no longer rules out a team or user theme override. Pages look the same; no other change to this plugin.

## [5.19.1] - 2026-11-26

### Changed

- **`/planning:brainstorm`, `/planning:prd`, `/planning:interview` and `/planning:design` name one successor per `## Next` bullet.** The interview's spec bullet splits into a PRD bullet and a design-stage bullet, the design's handoff bullet names only `/planning:design-handoff`, and the "unsure where this leaves the work" bullet is gone.

## [5.19.0] - 2026-11-25

### Changed

- Shared `yaml-subset.awk`, `host.html` and `frames.css` synced where this plugin carries them (comment-only removal); no other change to this plugin.

- `/planning:plan` lists each interview answer a plan changes in its approval request, as `Q<N> (<plain name>): you answered <was>; the plan proposes <new>`, and one "approve" reconfirms every listed row. A reply that names a row still reconfirms or restores that row alone, and an unattended run still leaves listed rows uncleared.

## [5.18.0] - 2026-11-25

### Added

- `/planning:design`, `/planning:interview` and `/planning:wayfind` offer collaborative canvas mode (`/visualization:visualize`) on a structural question, and only there.

### Changed

- `/planning:interview` lists `/session-flow:workflow` under `## Related` instead of `## Next`.

## [5.17.0] - 2026-11-25

### Added

- Standards resolution reads the org layer of standards contract 1.2.0: the standards index of the repository `standards_repository` names, from its `main`, beneath the repository's own. `scripts/org-standards.sh` reads it.

## [5.16.0] - 2026-11-24

### Changed

- `/planning:interview` round 1 recommends the quality bar when the survey cites evidence for
  one, such as who runs the result, what data it touches, or whether it ships to users. The bar is
  then a decision question with a recommendation, alternatives and a `Flips if:` line, beside the
  intake questions. With no such evidence it stays an open discovery question. Either form stays
  open until the user answers, and the bar is never settled by evidence. An unattended run
  records it as a blocker reserved for the user in either form.
- New eval `interview-quality-bar-recommended-shipped-plugin` covers the evidence branch, with a
  deterministic `My recommendation:` grader and calibration samples for its judged grader, and
  `interview-quality-bar-asked-bookmark-sync` now checks that the no-evidence branch carries no
  recommendation.

## [5.15.5] - 2026-11-24

### Changed

- `/planning:interview` session config calls its model knob the capability tier, the glossary
  word, in place of model tier.

## [5.15.4] - 2026-11-24

### Changed

- The pre-confirmed marker and problem-framing rules name where the trusted-actor list comes from when a repository's `docs/conventions/source-control.yaml` sets `trusted_actors_source: standards`: `components/trusted-actors/trusted-actors.json` in the repository its `standards_repository` names, at that repository's main commit.

## [5.15.3] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [5.15.2] - 2026-11-24

### Changed

- Removes the wayfind eval case for the `/session-flow:workflow` route the skill no longer has.

## [5.15.1] - 2026-11-23

### Changed

- Shared `yaml_subset.py` synced where this plugin carries it (comments removed, no behavior change); no other change to this plugin.

## [5.15.0] - 2026-11-23

### Changed

- `/planning:wayfind` work mode reads each blocker's resolution, passes the settled decisions an item touches to the skill it routes to, and names an answer that contradicts one before recording it; a deferred question becomes a decision item or a fog bullet in the same step; the sweep comments on an open item a resolution changes; a prototype that confirms a provisional decision offers it to `/architecture:adr`; the user may rule fog out of scope in any work session; the map closes once the destination's skill reports its artifact. Chart offers `/domain-driven-design:ubiquitous-language seed` when no glossary exists, and a non-coding destination may name the finished thing itself.

- Wayfind research and prototype resolution comments say what later items inherit, and a research pick reads as a recommendation when a later interview item owns the choice; a prototype item body may name the sibling item it leaves a nearby question to (`**Leaves to:**`); a fog bullet "becomes" a decision item, and the wayfind probe says "map".

## [5.14.6] - 2026-11-23

### Changed

- add a `## Related` section to seven skills, matching the committed skill-link table

  brainstorm, design, design-handoff, draft-goal-condition, interview, prd and
  wayfind now list their context-dependent links after `## Next`, one
  condition per line.

## [5.14.5] - 2026-11-23

### Changed

- Shared `html2md.py` and `suppression-scan.py` synced where this plugin carries them: comments removed, no behavior change.

## [5.14.4] - 2026-11-23

### Fixed

- The shared config resolver reads the personal override (`<home>/<plugin>.local.*`) from the repository's main checkout when it runs in a linked worktree that has no personal file of its own, so personal settings no longer drop in worktrees.
- The rendered-views medium resolver checks a personal publishing medium's trust (untracked, gitignored, no symlink) on the file the value was read from, so a value from the main checkout is checked in the main checkout.

## [5.14.3] - 2026-11-23

### Changed

- Synced shared `fetch-docs.sh` and `docs-cache.sh` with opt-in generic-profile `--expect` and `--render-fallback` support behind the `renderer` master setting (default `none`), and declared `firecrawl` as an optional CLI prerequisite.

## [5.14.2] - 2026-11-23

### Added

- Eval cases `interview-adr-handoff-auto` and `interview-adr-handoff-off` grade the interview's
  Decision record step by `domain_docs`: under `auto` a resolved, hard-to-reverse decision that
  weighed an alternative goes to `/architecture:adr`; under `off` it does not, and its register
  row records an ADR candidate. Each case loads an `architecture` stand-in so only the setting
  decides the handoff.

## [5.14.1] - 2026-11-23

### Changed

- `/planning:audit-answers`, `/planning:design`, `/planning:design-handoff`, `/planning:interview`, `/planning:plan`, `/planning:prd` gather their repository context as separate Bash calls sent in parallel in one message, one turn instead of one per command, with the rule text generated from `docs/conventions/gather-block/block.md`.
- `/planning:devils-advocate` no longer gather repository context that no step read.

## [5.14.0] - 2026-11-23

### Added

- **Stable question ids.** `round.sh next-id --ledger <ledger> [--dir <data dir>] [--count <n>]` prints the next free ids after the highest one held, and the ledger export keeps every number a ledger row already has instead of renumbering. `check-open-questions.sh` accepts a gap in ids only where a hand-written `- gap | Q<a>-Q<b> | <why>` line declares it, and `export-ledger --ledger` keeps those lines. `export-ledger` and `sync-ledger` write `- gap | Q<a>-Q<b> | never assigned` for ids nothing ever held, never for one the ledger held, and a gap line past the last row reserves those ids.
- **Register tags and `round.sh reopen`.** A register row's resolution can end in `kind::`, `problem::`, `depends::`, `reopened::` and `recheck::` tags, which import and export carry unchanged. `round.sh reopen --ledger <ledger> Q<N> --round <n> --fact-file <file>` reopens an answered row under its own number, keeps the old answer and the fact in `## Reopened answers`, and flags every row built on it with `recheck::`, which blocks `check-open-questions.sh` until `reopen --rechecked` clears it.
- **Round detail levels, `scope-check` and `measures`.** `round.sh show --level full|standard|minimal <round-N.md>` prints a saved round at that detail level (full byte for byte; no level hides the recommendation with its reason, `Withheld:`, `Discovery:`, `Second view:`, `Departs from:`, `Flips if:` or `Commits you to:`), set by the new `question_detail` setting (default `standard`). `round.sh scope-check` prints the counts for a round header's `Scope check:` line, and `round.sh measures` prints rounds, median lines per shown round and reopened answers. `check-round-codes.sh` also fails a question with no single `My recommendation:`, `Withheld:`, `Discovery:` or `Strong answer:` line, and a round header without exactly one `Scope check:` line.
- **Interview flow: gap triage, held questions, a blind recommender and stable ids.** Before round 1, `/planning:interview` sorts every unknown into a lookup, a discovery question or a decision question; when discovery questions exist, round 1 asks only those, open, each with a `Discovery:` line and no recommendation (new `context/lookups.md`). A question a running lookup could change is held on the `Held:` line, at most one dispatch runs per lookup skill, and a fact that contradicts an answer runs `round.sh reopen`. Each round's recommendations come from the new read-only `interview-recommender` agent, which sees the facts, constraints and settled decisions but not the conversation; a differing draft shows as `Second view:` and a departure from a settled decision as `Departs from:`. New ids come from `round.sh next-id`, problems are numbered P1, P2 and tagged on their questions, the round header's `Scope check:` line comes from `round.sh scope-check`, the end sweep reports every finding for the disposition pass to filter, the glossary is read at the start of every interview and a term is written only after the user confirms its restatement, and `/planning:audit-answers` never auto-accepts a `kind:: discovery` row.
- **Interview layout, opening lines and one home per rule.** The round file holds the full question block and the round you see is `round.sh show` output at `question_detail`, with a blank line after the title, the recommendation block and the alternatives, a `---` line between questions and the header's `Scope check:` line; at every level the recommendation's reason ends with its evidence label and source, and "more `Q<N>`" or "full round" shows the rest. The opening lines now read `Asking here, one round at a time. A local page or a shared session is also available; say which to switch.`, `Questions are saved to <ledger>.` and one `Optional:` line per planner or plugin offer (`surfaces/registry.mjs resolve` gains `--pacing` and `--ledger`), and the glossary plugin is offered when it is not installed. Each rule stated two ways now has one home that the other files link to: round order, ids and gaps, the shared lane's 8-question round cap, when lookups and the passes around the interview run, the three glossaries, scenario ids and when the Brief is persisted. A term's restatement is registered like any question, and a routing suggestion in an intake round is one line, never a `My recommendation:` block. Unattended, an open discovery question is `blocked` with arbiter USER-RESERVED.
- **Interview fixes from the eval run.** `round.sh next-id --round <n> --limit <m>` also prints the round's `Scope check:` line, counting the new rows, so one call serves a round's ids and its header; the skill now states that `--limit` takes the resolved `wayfind_suggest_questions` integer, `27` when no layer sets it. The opening `line` is printed exactly as given, the checklist template is read and written rather than copied by shell, and under `single` pacing the `Later:` line never previews the frontier. A prescribed solution's rethink-or-accept question and a reported problem's instance question go out in the intake round, a doubt about a stated fix is a captured assumption, a rejected technical recommendation gets one crux question, a control read only in a document is `documented, unverified`, facts from the request cite `user, round 1`, unattended runs carry the coverage line word for word, and a scenario walk holds only scenarios the facts settle.
- **Interview fixes from the second eval run.** Every lane, inline rounds included, reads `context/question-shape.md` before its first question, so its Context rules reach the conversation. A Context claim cites its own source, never another question, and facts in a message that resumes past round N cite the round it asks for. A recommendation that leans on a control read only in a document carries `documented, unverified`, a reason resting on a `judgment` line is researched or withheld, a fact a `Second view:` line raises goes on the affected question's `Flips if:` line, and the quality bar is never settled by evidence. The register row's question is the title as shown, and a scenario walk puts each scenario in its own bullet under `Context:` with its own person and amount, day or date, and states no definition first.
- **The round check enforces four interview rules.** `scripts/check-round-codes.sh` fails a `## Terminology matrix` term that a question uses without mentioning it in its own Context (`undefined=`), and with `--pacing single` it fails any header line other than the round title, `Scope check:`, `Later:`, `Held:` and `Settled by evidence:` (`extra=`). It also prints `check=<line>:<name>` self-checks (`own-context-terms`, `flips-if-fact`, `existing-control`, `single-pacing`). They never change the exit code, and the skill sends a round only after each one is answered. Two eval graders now accept what the skill prescribes: the intent question in its yes-accepts form, and the `Pacing:` line beside the surface offer.
- **A recommendation names its own gain and cost.** Like each alternative, an interview recommendation's reason now says what it gains and what it costs, so every option in a question shows both.

### Removed

- **The interview's per-round contradiction pass.** `/planning:interview` no longer dispatches a sub-agent before each round to check the draft against earlier answers. The end sweep still finds contradictions and asks each as one question naming both sides, and an answer that conflicts with an earlier one is still caught when it is given. The legacy eval case `pre-round-contradiction-pass` is removed with it.

## [5.13.2] - 2026-11-22

### Changed

- `/planning:interview` lists `/docs-hygiene:rename-references` in its `## Next` section for a renamed term the code still uses.

## [5.13.1] - 2026-11-22

### Changed

- References to the architecture plugin's decision-record skill name `/architecture:adr`.

## [5.13.0] - 2026-11-22

### Added

- **Wayfind design and prototype fallbacks.** A `design` item that is domain or event-model work now falls back to `/planning:design` when the event-storming plugin is not enabled. A `prototype` item falls back to `/planning:design` when the prototype plugin is not enabled: its resolution comment says no artifact was built, and the decision it settles is recorded as provisional, naming that prototype item. Two new eval cases cover the fallbacks ([#17017](https://github.com/melodic-software/claude-code-plugins/issues/17017)).

### Fixed

- **Wayfind no longer offers an interview after declining to chart.** When the no-fog bail-out routes sharp tickets out, the run ends at that route. The offer to run `/planning:interview` first now applies only to an effort that keeps the map, in the chart step, the Flow section and the Next list.

## [5.12.2] - 2026-11-21

### Changed

- Shared `proto-pin.js` synced where this plugin carries it: the frame helper answers a host page's copy-out ask with the page's copy-out text; no other change to this plugin.

## [5.12.1] - 2026-11-21

### Changed

- Shared `proto-pin.js` synced where this plugin carries it; a marker for a note that names a contract path now follows its element. No other change to this plugin.

## [5.12.0] - 2026-11-21

### Changed

- `/planning:interview` runs the pre-round contradiction pass only for a round whose recommendations cite an answered row or a confirmed constraint, and scopes each sweep after the first to the rows the last sweep's answers changed ([#17736](https://github.com/melodic-software/claude-code-plugins/issues/17736)).
- An assumption-sweep `decision` item below the interview's level, or one a quoted owner ruling already routed to design, is no longer asked: it becomes a `deferred` register row with `arbiter: /planning:design`. It still counts for the register gate, and the Brief's `### Deferred questions` still has to list it ([#17736](https://github.com/melodic-software/claude-code-plugins/issues/17736)).
- A round that only re-asks earlier rows takes no new round number, so the next round with a new row keeps the round numbers contiguous for `check-open-questions.sh --procedure` ([#17736](https://github.com/melodic-software/claude-code-plugins/issues/17736)).

- `upload-reader` sets `omitClaudeMd: true`: its prompt carries the path, the question and the return shape, so it starts without the CLAUDE.md files.

### Fixed

- `check-open-questions.sh --procedure` accepts the round field `round <r> (added in round <N>)` that the page export writes, reading it as round r the way `import-ledger` does. Any other text after `round <N>` still fails ([#17736](https://github.com/melodic-software/claude-code-plugins/issues/17736)).

## [5.11.8] - 2026-11-21

### Changed

- The shared prototype page's frame helper (`proto-pin.js`) draws its markers, outlines and arrows in one violet accent that follows the light or dark scheme, dashes a draft's marker, and answers the notes host page's new view, name and bar messages.

## [5.11.7] - 2026-11-21

### Changed

- Shared `proto-pin.js` synced where this plugin carries it (region marking in the ui-feedback frame helper); the shared page sends no region pick, so its behavior is unchanged.

## [5.11.6] - 2026-11-21

### Changed

- Shared `proto-pin.js` synced where this plugin carries it ([#17949](https://github.com/melodic-software/claude-code-plugins/issues/17949)); no other change to this plugin.

## [5.11.5] - 2026-11-21

### Fixed

- A request phrased as a solution with no stated problem ("add a retry wrapper") now opens the interview with the problem worked back out, its evidence rating, and one rethink-or-accept question, per `problem-framing.md` "Prescribed solution", instead of an open question asking what problem it solves. The open what-problem question stays for a request that names neither a problem nor a solution.

## [5.11.4] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [5.11.3] - 2026-11-21

### Changed

- The shared frame helper `shared/web/proto-pin.js` also posts a `key` message when the person presses P, R, A, M or N inside the framed page and the page does not handle the key. The planning page ignores the message; the prototype notes host uses it to run its shortcuts ([#17917](https://github.com/melodic-software/claude-code-plugins/issues/17917)).

## [5.11.2] - 2026-11-21

### Changed

- The shared page's `proto-pin.js` copy accepts the ui-feedback frame helper's new `show` and `select` messages, which draw a listed note's box, and lets a host turn on marker clicks. The shared page sends none of these, so its markers still take no click and its pages behave as before ([#17801](https://github.com/melodic-software/claude-code-plugins/issues/17801)).

- The shared `reference/rendered-view.md` copy says `/architecture:improve deepening` now builds its report with `build-view.mjs deepening` instead of writing the HTML itself ([#17798](https://github.com/melodic-software/claude-code-plugins/issues/17798)).

## [5.11.1] - 2026-11-21

### Changed

- **The shared page's copy of `proto-pin.js` picks up the move-arrow kind.** The frame helper now
  supports a `move` pick mode, which posts a move arrow with an anchor for each end and draws it.
  The shared page does not ask for that mode yet, so its pins behave as before.
  ([#17803](https://github.com/melodic-software/claude-code-plugins/issues/17803))

## [5.11.0] - 2026-11-21

### Changed

- **Every `/planning:wayfind` destination now says when the map's dossier branch is deleted or reported.** A map that closes to a PRD or a plan hands on a `Source map: #<n>` line, which `/planning:prd` and `/planning:plan` copy into PRD.md and PLAN.md so `/work-items:decompose` can attach its work to the map and handle the branch. A map that closes to one change, a decision record or a general summary runs `/work-items:track dossier-branches` at map close, because those routes never create a container ([#17037](https://github.com/melodic-software/claude-code-plugins/issues/17037)).

- The shared page's `proto-pin.js` copy takes the ui-feedback frame helper's `markers` message, which a host sends to hide or show the note markers. The shared page never sends it, so its markers stay drawn as before ([#17802](https://github.com/melodic-software/claude-code-plugins/issues/17802)).

## [5.10.3] - 2026-11-21

### Changed

- The shared page's `proto-pin.js` copy takes the ui-feedback frame helper's opt-in hold: a host that sends `hold: true` with pick mode keeps the pick drawn until it sends `release`. The shared page sends neither, so its picks behave as before ([#17800](https://github.com/melodic-software/claude-code-plugins/issues/17800)).

- Wayfind's data-sharing item for a selected outside service asks which fields cross to it and under what agreement, with no domain-specific question; compliance specifics come from the consuming repository's own context.
- The shared interview lane and the PRD tier cheat sheet drop domain-specific data wording.

## [5.10.2] - 2026-11-20

### Fixed

- The shared session server reads and drops a request body it refused unread (a body over its cap, a chunk it already holds) after sending the answer, until the client closes, the declared length is read or two seconds pass, before it closes the connection. Closing with the body unread reset the connection, and a client still sending its body got the reset instead of the 413.
- The tunnel watch can no longer allow a switched-from address again after its grace time ended: two syncs of the tunnel record no longer overlap, so one that read the record before the grace ended cannot apply it over a later one.

## [5.10.1] - 2026-11-20

### Changed

- The shared page's `proto-pin.js` copy takes the ui-feedback frame helper's new rules: a data-log
  replay returns -1 when a press finds no control and the page marks no data control, and a region over content with no test
  ids lists the holding element's children it crosses as its `elements`
  ([#17010](https://github.com/melodic-software/claude-code-plugins/issues/17010)).

## [5.10.0] - 2026-11-20

### Changed

- `/planning:design` no longer suggests writing a project-wide principle that design discussion surfaces into the project's own rules files. Both places that raise it, the discussion round's step 4 and "Codify rules when discovered", hand the principle to `/corrections:codify` when that skill is available, which picks the strongest mechanism that can decide it and proves the check. Otherwise the skill proposes the strongest mechanism itself, an instruction only when nothing a machine runs can decide the rule, and says the proposal is unproven. It proposes the same way, saying codify stopped, when codify stops with no proposal below its recurrence threshold. When the skill raises a principle does not change.

## [5.9.5] - 2026-11-19

### Fixed

- `interview`: the register rules now state the row shape `check-open-questions.sh` grades in the terminal lane. The round field reads `round <N>` and nothing else, and keeps the round the row was first written in when the question is asked again. Each new row goes at the end of the register. The sweep record keeps the sub-agent's `S<N>` ids, which restart at `S1` in each sweep. Before, an interview that followed the skill text could write a round field `--procedure` rejects, or a row out of order, which makes the register ungradeable.

- **The six `plan-reviewer-cut-medium-*` eval cases can pass on the shipped plan skill.** Their
  `reviewer-not-dispatched` grader no longer sets `max: 0`, because under `auto` a MEDIUM blast
  radius runs the plan reviewer, so the grader could not pass in the same run as
  `blast-radius-medium`. A reviewer dispatch is now a must-pass sample. The `low-*` cases still
  require no reviewer dispatch.

## [5.9.4] - 2026-11-19

### Changed

- `draft-goal-condition` reads the `ProposeGoal` cap from `reference/native-goal.md` at run time
  instead of stating it, points at that record for why it proposes no condition with a tab, and
  its Boundary entry for the tool points at that record for the `ask_user` default and the
  contexts that refuse the tool, keeping only our gate.
- `interview` and `wayfind` keep the rule that the caller declares an unattended run, giving the
  reason that the caller knows whether a person is there, and drop the claim that a session cannot
  detect it.
- `plan` drops the plan-mode keybinding and points at the permission-modes page's section on
  switching modes.

## [5.9.3] - 2026-11-19

### Changed

- cut the interview routing reference's restated quick-change reason

  The routing reference keeps the quick-change rule and its two tests and
  points at /session-flow:workflow, which owns route choice; the reason a
  quick change skips the interview is stated there only.

## [5.9.2] - 2026-11-19

### Changed

- **`plan` and `interview` no longer assume `/clear` starts the next session.** After an approved plan, `plan` recommends a fresh session and defers how it starts to `/session-flow:workflow` when that plugin is enabled, which on the desktop app can be a new session started from the handoff; `interview`'s wayfind handoff says the same of the session that reads the ledger.

## [5.9.1] - 2026-11-18

### Changed

- `draft-goal-condition` no longer names a release-status label for routines; it reads the status on the routines page and names it in the recommendation ([#16837](https://github.com/melodic-software/claude-code-plugins/issues/16837)).

## [5.9.0] - 2026-11-18

### Added

- emit the drafted goal as a paste region without /goal

## [5.8.0] - 2026-11-18

### Changed

- **The Brief keeps the interview's ADR verdict lines, and plan close-out checks they were posted.** An engineering Brief gains an optional `### ADR verdicts` section: one line per decision the interview's Decision record step saw, with its verdict, an overrule written as the final verdict. The interview page's restatement takes a matching `adrVerdicts` section, which `export-brief` writes above Deferred questions. `/planning:plan close-out` is done only when the pull request body and the linked issue's copy, read back after posting, hold every line of that section, so a decision that did not become an ADR keeps a durable record.

## [5.7.1] - 2026-11-18

### Removed

- `design` no longer ships a TypeScript idioms page: `reference/type-discipline/typescript.md` and
  the Phase 3 table that loaded it when a `tsconfig.json` or `.ts` files were present are gone.
  Phase 3 applies the shared type rules in `reference/type-discipline.md` in the repository's own
  language, as that file's last paragraph says (ADR 0101).
- `design`'s stub-body rule no longer gives Python and Rust examples, `interview`'s assumption
  sweep and checklist template no longer quote a `package.json` BullMQ line as an example fact, and
  its Defer-with-assumption category no longer gives a Postgres example.
- The synced standards contract copy (`reference/standards-contract.md`, 1.1.6) drops its `csharp`
  example row, the example ecosystem surface ids and the C# pointer directive.

## [5.7.0] - 2026-11-18

### Added

- `/planning:design system` suggests three more threads in `design-threads.md`: `Quality scenarios`
  (each Brief quality requirement as a six-part scenario, never re-asked, deferred in one line on a
  prototype Brief), `Capacity estimates` (inputs, arithmetic and a `Basis:` line, an unknown input
  recorded as `target assumed ... revisit if ...`) and `Risks` (rows in the plan's
  `Risk | Likelihood | Impact | Mitigation` columns). The steps live in the new
  `skills/design/reference/system-scope.md`; the design gate is unchanged.
- `/planning:design-handoff` lists the `Risks` rows in its handoff summary and resume prompt, and
  `/planning:plan` starts its `### Risks and Mitigations` table from them.
- Eval cases `design-system-quality-scenarios`, `design-system-prototype-defers-scenarios` and
  `design-system-risk-list-plan-shape`.

## [5.6.1] - 2026-11-18

### Changed

- `/planning:design` asks `/visualization:visualize` for the fenced diagram form, so a personal or team `diagram_target` that writes a diagram file does not replace the diagram the typed artifact holds.

## [5.6.0] - 2026-11-18

### Added

- `question_pacing` takes a third value, `auto`: before the first round the interview asks one question at a time when the topic is broad and open-ended (many independent directions, little settled upstream), and rounds otherwise, stating its choice and how to switch in one line. The default stays `round`.
- Once the user confirms the shared understanding, the interview offers the spec step for work that needs one: `/planning:prd` when product intent (users, success measures) is still unsettled, `/planning:design` for an engineering task (design hands on to planning).

### Fixed

- **Wayfind eval cases.** The harness note in the 44 `wayfind-*` eval prompts that carry one no longer tells the agent to Read a skill's or plugin's files at their exact path. Following that note, the without-plugin arm went to read the plugin copy's `SKILL.md`, the sandbox denied the read, and the case came back INVALID. The note now says not to search for a skill's or plugin's files, to open only the files a skill loaded in the session links to, and still never to run Bash, Glob or Grep on a skill or plugin directory ([#16579](https://github.com/melodic-software/claude-code-plugins/issues/16579)).

## [5.5.5] - 2026-11-17

### Changed

- The interview reads a fact a connected system holds now (a database, a tracker, a service) directly through its CLI or MCP tool, and records it as a captured assumption.

## [5.5.4] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [5.5.3] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

- The shared config cascade copy now exports its `fileState` and `escapes` path guards, so a script that reads other repository files can refuse a symlink or a path outside the checkout the same way. Nothing that already used the cascade changes.

## [5.5.2] - 2026-11-16

### Fixed

- **Eval `interview-context-unfamiliar-term-upstream`, grader `context-claims-referenced`.** A
  `file:line` citation of a file with no extension now counts as a reference when the file is a
  path with a `/` or a common extensionless name (`README`, `LICENSE`, `CHANGELOG`, `NOTICE`,
  `CODEOWNERS`, or a name ending in `file` such as `Makefile`), so `README:7` passes. A time, a
  host and port, or a ratio such as `10:30`, `localhost:8080` or `N:1` still does not.

## [5.5.1] - 2026-11-16

### Changed

- The interview's description opens with its use for a build request that names no problem, users or scope, such as "add search to the product", so the skill listing shows that case first.

## [5.5.0] - 2026-11-16

### Added

- `/planning:wayfind` charts one data-sharing interview item when a decision selects an outside
  service that will receive user data: which fields cross, under what agreement, and, in a
  regulated repository, what must be in place before build (for example a business associate
  agreement). Its resolution feeds the PRD. A service that receives no user data gets no item.
- A `wayfind: prototype` item that proves an outside vendor does something routes to
  `/prototype:pressure-test` in its vendor-fit mode.

### Fixed

- **`/planning:interview`, terminology matrix.** The matrix question no longer stands in for
  another question's definitions: every question, round 1's included, defines inline each term it
  relies on.
- **Eval `interview-context-unfamiliar-term-upstream`.** The prompt states the quality bar, so
  round 1 asks no bar question that could not show what upstream does.

## [5.4.5] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [5.4.4] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract. `/planning:plan` gates `/discipline:pick-for-the-problem` and `/performance:goal` and names the inline fallback; its `## Next` no longer says the implementation stage runs in the planning session.

## [5.4.3] - 2026-11-16

### Changed

- The shared chrome reference's network panel says a rendered view may load a pinned library from a
  public CDN when the page still shows its content without it; an Artifact view loads nothing.

## [5.4.2] - 2026-11-16

### Changed

- `shared/web/proto-pin.js`, the generated copy of `lib/ui-feedback/proto-pin.js`, adds control
  values to its view snapshot and answers the notes host's Controls tab, both only on a page that
  carries the controls runtime. The prototype page loads no controls runtime and ignores the
  ready message's new fields and the new content message, so it behaves as before.

## [5.4.1] - 2026-11-15

### Changed

- The plan template's domain-specialist guidance cites a skill only when it is among the available skills (enabled, not merely installed), and lists the skills actually available.

## [5.4.0] - 2026-11-15

### Added

- **`/planning:interview`, round header.** One `Later:` line names the topics of rounds that are
  known to follow and not ready yet. It lists topics, not questions: nothing on it takes a
  `Q<N>` or a register row.

## [5.3.0] - 2026-11-15

### Added

- **`/planning:design` uses the architecture skills when the work changes module structure.**
  Phase 4 invokes `/architecture:principles` (if enabled) for the module-design terms the topology
  uses, and names `/architecture:improve` (if enabled) as the step that finds which existing
  modules to reshape. Without the architecture plugin it says once what the plugin would add.
- **`/planning:plan`** names both skills in its prerequisite check when the plan reshapes existing
  modules.

### Changed

- **DIP** in `reference/design-principles.md` adds that constructing a collaborator in place is a
  design decision, and cites Steve Smith's "New is Glue" (2012).

## [5.2.4] - 2026-11-15

### Changed

- Remove history, provenance and migration-relative wording and as-of dates on plain pointers from skill and reference text, lower-case emphasis markers, and correct stale facts.

## [5.2.3] - 2026-11-15

### Changed

- Restore the earlier skill wording a prompt audit cut without eval evidence, pending eval evidence of no loss.

### Fixed

- The pass sample in the `interview-round-topic-groups` eval case now ends on the closing probe, with the note that the user may answer in any order just before it. The interview skill's round layout requires that order.

## [5.2.2] - 2026-11-15

### Changed

- The plugin reconfiguration reference opening is reworded: setup skills cite it rather than restate it, and its version record lives only there.

- The session bridge watch, events and unwatch tool descriptions now say what each tool needs first, what it returns, and when it errors.

- Shared `publish-gate.mjs` synced where this plugin carries it: a comment now names the fold-corpus test that guards its backslash fold; the gate's behavior does not change.

- Planning skill, agent and reference text reads in plain case instead of capital-letter emphasis, and stale paths, counts, test lists and resolver exit codes now match the repository.
- Restated upstream facts in the planning docs point at their source with an as-of date and a recheck trigger.

## [5.2.1] - 2026-11-15

### Changed

- `shared/web/proto-pin.js`, the generated copy of `lib/ui-feedback/proto-pin.js`, gains the
  notes host's region and text-selection modes, a view snapshot on each pin, and a data-control
  log. The prototype page sends none of the new messages and reads only `selector`, `rect` and
  `label` from a pin, so it behaves as before.

## [5.2.0] - 2026-11-15

### Added

- `/planning:plan` reads the repository's review-criteria index and lists each file whose row
  matches the plan's paths in the "Standards grounding" table.

## [5.1.7] - 2026-11-15

### Changed

- `/planning:interview` now says the round is the turn's last message and where a later note goes, that the mechanism question's basis is the fact behind the mechanism rather than the interview's own rule, and that a definition the session coins gets no terminology-matrix row and no `Basis:` claim and is agreed in a withheld question.

## [5.1.6] - 2026-11-15

### Changed

- The plan template's `frontier` routing row points at the loop-lane convention's capability tiers
  for the scope of security-surface work; the routing is unchanged.

## [5.1.5] - 2026-11-15

### Changed

- `/planning:wayfind` gets its label prefix and human-gated label from
  `/work-items:track wayfind-labels` and stops on its refusal, instead of finding and reading the
  tracker binding itself. It needs the work-items release that adds that action; with an older
  one it stops and asks for the plugin to be updated.
- The three wayfind label eval cases that scaffolded a binding file are replaced by five that
  supply the `/work-items:track wayfind-labels` reply, one of them a refusal and one an older
  release's action table, since an eval sandbox loads no other plugin.

- The interview loop, its eval cases, the design reversibility reference and the PRD skill name
  the trigger a captured assumption or open question carries with the glossary term "recheck
  trigger"; `interview-defenses.test.sh` re-pins the four digests that cover those lines. No
  rule changes.

- The plan template's `sonnet` and `frontier` routing rows say "security-surface work" where they
  called it a work class; the routing is unchanged.

## [5.1.4] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now says the install `--config` rerun takes the scope `claude plugin list` reports for the plugin, with a `project` or `local` rerun run from the project that install lives in, and passes `user` only when the working directory is the home directory and the list labels the plugin both `user` and `project`.

## [5.1.3] - 2026-11-14

### Changed

- The verification level reader now reads the team file through the shared default-branch reader, `lib/default-branch-file.sh`, which this plugin now carries; levels and messages are unchanged.

## [5.1.2] - 2026-11-14

### Fixed

- `/planning:wayfind` reads the wayfind label prefix (`config.wayfind_label_prefix`) and the
  human-gated label (`config.role_labels.human-gated`) from the binding file the tracker reads (the
  `WORK_ITEM_TRACKER_BINDING` file, else `work-items.yaml` in the bound convention home) and builds
  every label it writes or queries from them. A repository that remapped either no longer
  gets map items under the old prefix, which `/work-items:work`'s frontier stopped excluding.

- The `interview-recommendation-basis-and-flip` eval case now requires a flip condition only where one exists, matching the interview's optional `Flips if:` line; a checkable basis is still required on every recommendation, and a bare judgment basis still fails. Its samples add a passing reply that omits `Flips if:`, a failing reply whose stated flip condition names nothing checkable, and a failing reply that names an open fact but states no condition for it.

## [5.1.1] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now opens its routes section by saying a reply prints the preferred `claude plugin configure` command in full first and the install `--config` fallback after it, whatever the working directory. Its scope caveat now says `claude plugin configure` has no scope flag and finds only an install visible from the working directory.

## [5.1.0] - 2026-11-14

### Added

- **Two design-time defaults in `reference/design-principles.md`.** **Errors**: shape an operation
  so its ordinary cases cannot fail, and fail at once and visibly on a broken invariant or a
  defect. **Make illegal states unrepresentable**: model data so invalid combinations cannot be
  built.

### Changed

- **DIP** no longer says the high-level policy owns the abstraction; its cited source states no
  ownership.
- **Coupling and cohesion** is reworded to the definitions in Yourdon and Constantine's
  *Structured Design*, adds that dependencies between modules form no cycle, and cites that book
  and Martin's package principles in place of a profile page that carries no definition.
- **Information hiding** says that encapsulation is a means, and **Deep modules** says where
  unavoidable complexity goes (inside the module).
- **Reuse first** labels its ask-the-user clause as this plugin's own policy.

- `/planning:plan` flags change amplification at plan time: when the files-affected list shows one
  logical change spread over many sites, the plan says so and proposes moving the repeated
  knowledge behind one module first, or records why not.

## [5.0.3] - 2026-11-13

### Changed

- Standards contract 1.1.5 (`reference/standards-contract.md`): planning and implementing skills
  also read the repository's review-criteria index, `docs/review/README.md` when present, and load
  only the files its rows match to the change.

## [5.0.2] - 2026-11-13

### Changed

- The prototype page's pin helper, `shared/web/proto-pin.js`, is now a generated copy of the
  shared `lib/ui-feedback/proto-pin.js`. Its `pinned` message also carries a structural anchor
  that the prototype page ignores; the page behaves as before.

## [5.0.1] - 2026-11-13

### Changed

- The design skill's copy of the shared door definition (`reference/one-way-doors.md`) rates
  migrations by its own test: one that rewrites, deletes or narrows existing data or structure is a
  one-way door; an additive one is a two-way door while the previous code still runs against the
  new schema; turning a feature off after users wrote data through it is a one-way door; what a
  migration costs to run is not a door question.

## [5.0.0] - 2026-11-13

### Changed

- `/planning:plan` close-out's fallback container query names the work-items container label's new default, `spec-container`.
- `/planning:wayfind` creates a map with the label `wayfind: map` and without the work-items container label, lists open maps by `wayfind: map`, and checks only the `wayfind:` labels and `needs-human` at chart entry. A map that carries only the container label (`work-map` or a remapped `tracker.config.container_label`) is no longer found as a map: add `wayfind: map` to each open map before upgrading.

### Removed

- `skills/wayfind/scripts/container-label.sh` and its test: wayfind no longer reads `tracker.config.container_label`.

## [4.1.0] - 2026-11-13

### Added

- **Plugin-eval cases for `/planning:wayfind`:** each `evals.json` case as an `evals/wayfind-*` case with one grader per expectation, and `fixtures/wayfind-charting/prepare-arm.sh` to build a before or after arm.

### Changed

- **`/planning:wayfind` routes its argument.** An item link, `#<n>` or tracker key works that item on its map; any other text is the topic. A bare call with an open map lists the frontier, recommends one item and waits for the pick.
- **Chart proposes the whole map and waits for one yes** before it creates anything on the tracker: the destination, each item with its type, mode and what it waits on, the Not-yet-specified bullets and the Out-of-scope list.
- **Chart's first question is what done looks like**, recommending a PRD for a coding effort and a decision record or summary otherwise.
- **"I don't know" is a full answer.** Chart sorts each unknown by who can settle it: evidence (a research item, researched before anyone recommends an answer), the user (an interview item), or nobody yet (fog).
- **Chart reads the repository's glossary and work-item conventions** before its first question.
- **Shorter maps.** Notes holds only standing constraints, the skills to consult and durable pointers; fog is one labeled bullet per uncertainty; an item body is the question and the criteria an answer must meet.
- **Items are topics.** A decision item is a topic one session can work, with its related questions inside it. Sharp questions that already have a recommendation and wait on nothing are asked in one interview round before the map exists.
- **Research findings reach the dossier branch.** After `/discovery:research` returns, wayfind copies the findings file and its sidecars to the item's folder on the map's dossier branch, and the resolution comment gives the pick and why, costs, how the alternatives compare, what could not be verified, and a link to the findings. Map research asks for the `light` verification level, with no separate verifier pass.
- **The interview stays the entry** and may offer wayfind in its first round; the description no longer says wayfind is "not the first step".
- **`wayfind_hitl_concurrency` counts per person** (assignee) on a map, default 1, instead of per map across every session.
- **Each worked item ends with a report and a resume line:** the closed item, its Decisions-so-far line, new items and what is now unblocked, then "clear, then `/planning:wayfind <next item link>`".
- **Resolution comments have shapes:** an interview item's is the agreed result as a table plus out of scope, deferred, glossary changes and what later items inherit; a prototype's is its verdict; a human-only task, routed to `/wizard:generate`, records names and locations, never values.
- **Prototype items** follow a template (what to prove, pass checks, the action on fail, the fallback), and a decision resting on a prototype not yet run is provisional until that prototype confirms or reverses it.
- **One dossier branch per map, one folder per item,** pushed with fetch, rebase and a plain push retried on rejection. The branch is deleted when the destination's container closes, and the map's closing comment names it.
- **A map does not close while Not-yet-specified holds a bullet:** each is charted, moved into a mop-up interview item, or ruled out of scope explicitly.
- **A build-set map closes to `/planning:plan`, then `/work-items:decompose`** from the plan; direct decompose stays for a map whose decisions already read as slices.

## [4.0.0] - 2026-11-13

### Changed

- **Breaking:** the `verification` level now defaults to `light` when the default branch sets no `verification` key or cannot be read: verifier dispatches are skipped and the skip line is written. An invalid value or a team file that does not parse still resolves `standard`, naming the error. Set `verification: standard` (or `strict`), or `verification_skills.<skill>`, in the team file on the default branch to raise it.

## [3.3.2] - 2026-11-13

### Added

- The design skill's copy of the shared type rules (`reference/type-discipline.md`) gains a row:
  two values that share a primitive type and must never be swapped each get their own distinct
  nominal type, produced only by their parse.

## [3.3.1] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.26.3] now name the rate-limit windows plugin by its current name, `rate-limits`.

## [3.3.0] - 2026-11-13

### Added

- `interview` asks in round 1 whether to move to `/planning:wayfind chart` when the opening request itself names unknowns in three or more areas. The user accepts or declines; the interview stays the entry either way, and the fog and question-count triggers still apply after a decline.
- `interview` proposes a qualified name itself when a term it asks about clashes with a concept the code or the glossary already names, adds it to the terminology matrix, and writes the agreed name through the existing vocabulary route under `domain_docs` (new `context/term-clash.md`).
- `interview` asks what a prototype must prove when the outcome feeds one, and splits it into one small piece per question that can be built at once in separate worktrees, recorded as `Prototype <n> proves:` acceptance criteria (new `context/prototype-questions.md`).
- `interview` runs `/discovery:explore` or `/discovery:research` itself when a question turns on a fact, instead of sending the user to find it, and lists such facts in the Brief's captured assumptions tagged `verify during build`.

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

- `interview` states the quick-change skip in one line when invoked on a change whose diff is quick to review and cheap to retry. `context/routing.md` now keeps only the interview's own triggers and thresholds and points to `/session-flow:workflow` for route choice.

## [3.2.0] - 2026-11-13

### Added

- `prd` and `plan` accept a map issue as their source (`#<map>`, a qualified ID or the item URL). A new shared `context/map-source.md` says how to read it through `/work-items:track view --comments`: from a closed map, the closing comment that states every decision; from an open map, each Decisions-so-far line's resolution comment, following `superseded by` lines to the live decision. The decisions are settled answers that are not asked again, and the map's open items become open questions.

### Changed

- `prd` and `plan` (its publish step) write every tracker link as the item's title linked to its absolute URL, never a bare `#<n>`.

## [3.1.5] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.73.0] now name the context-usage plugin by its current name.
- References to the context-window plugin use its new name, context-usage: the `/context-usage` commands, the `mcp__context-usage__status` tool and the `~/.claude/context-usage/` directory.

## [3.1.4] - 2026-11-12

### Changed

- Internal restructuring, no behavior change.

## [3.1.3] - 2026-11-12

### Changed

- `/planning:draft-goal-condition` routes multi-window work to decomposed items so each starts in
  a fresh window, and links the context-window docs for what a window carries across a compaction.

## [3.1.2] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [3.1.1] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

### Fixed

- Connect your Claude no longer stalls the page on session text holding a long run of dashes or `#` with no SESSION DATA marker after it: the marker pattern now matches one dash per repetition.

## [3.1.0] - 2026-11-11

### Changed

- `/planning:plan` no longer dispatches the fresh-context `plan-reviewer` on LOW plans. Under the default `plan_stress_test: auto` it runs when the blast radius is MEDIUM or higher, a stress-test trigger matches, or the user asks for a review; a before/after eval on LOW plans measured a change of -0.03 (95% interval -0.08 to +0.03) with no case drop, and MEDIUM keeps the reviewer until it is measured; the blast radius is now assessed before that decision, and the Step 5 presentation states a skip and its reason (`Reviewer: skipped (blast radius LOW, no trigger)`). `plan_stress_test` `reviewer` and `both` and verification `strict` still always run it; `light` and `off` still skip it. Basis: Anthropic's [Prompting Claude Opus 5, "Task scope and over-verification"](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5#task-scope-and-over-verification): explicit verification steps and "use a subagent to verify" cause over-verification, and removing them reduces wasted tokens with no loss in quality.
- New eval case `plan-low-risk-skips-reviewer`: a LOW blast-radius draft with default settings dispatches no plan-reviewer and reports the skip line.

### Fixed

- The `prd` skill no longer says the Bash tool returns a command's complete output into context. The rule
  stands (the pipe is the bound, so it belongs in the command); the reason now points at the Output
  limits section of the Claude Code tools reference for what a result returns inline.

## [3.0.2] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [3.0.1] - 2026-11-11

### Changed

- The setup skill's reconfiguration guidance keeps its decisions (reconfigure through the native configure flow, never uninstall to reconfigure, recheck in a fresh session) and now points at the plugin-reconfiguration convention's "The routes" and "Caveats" sections and the plugin CLI reference's `plugin configure` section instead of restating the headless command, its version floor and failure signals, and drops any claim that option values are fixed at session start or skill load, which the docs do not state.
- The plugin now ships a generated copy of the plugin-reconfiguration convention at `reference/plugin-reconfiguration.md`, and its skills link that copy by relative path, so an agent without network access can read the routes and caveats the skills point at.
- The setup skill tells the agent to read the convention's routes and caveats sections and print what they give (the fallback route, its behavior on an already-installed plugin and the scope to pass), leaving out the verified-version record, rather than only naming the sections.

## [3.0.0] - 2026-11-11

### Added

- `/planning:interview` gains a fourth question surface, `document`, beside terminal, page and shared session. A decision another person holds becomes a Markdown document they fill in: the interview asks the user only about the send (who it goes to, what they need back), writes each question in the shared question shape under its register `Q<N>` to `<memory_dir>/<topic-slug>/document-<recipient-role-slug>.md`, records each as an `open` row awaiting the recipient, and resolves those rows by id through the normal read-back when the filled document returns. Ask for it with `/planning:interview document <topic>`, or in words ("make a questionnaire for the DBA"). The surface registry takes an `onRequest` entry field, so this surface is never offered beside the others.

### Removed

- The `questionnaire` skill and its eval cases. Its behavior lives in `/planning:interview`'s document surface, and the interview's and `/planning:prd`'s handoffs now recommend `/planning:interview document <topic>` for a question only another person can answer.

## [2.23.0] - 2026-11-11

### Changed

- `/planning:wayfind` names fidelity (how concrete an artifact is, from discussion to working code) and settles each decision item with the cheapest artifact that answers its question, never below the level where it answers nothing; that artifact sets the item's type.
- The Brief's appetite now acts on the solution side: `/planning:plan` writes an Appetite fit line and cuts scope that does not fit, `/planning:brainstorm` weighs candidates against it, and plan review and the plan-reviewer agent ask whether the plan is within appetite. Nothing changes when there is no Brief or the appetite is not assessed.

## [2.22.4] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [2.22.3] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

### Fixed

- `/planning:wayfind` work: every edit to the map body (Decisions-so-far, Out-of-scope, Not-yet-specified, superseded lines) is applied to a copy of the body read right before the write, then read back and re-applied if another session's write dropped it. Before, two sessions graduating items on one map could overwrite each other's index lines.

## [2.22.2] - 2026-11-11

### Changed

- The interview page's styles name the user-interface key behind each easing curve and each duration on the `animation.duration_ms` ladder, and point the 44px targets and the 4.5:1 and 3:1 contrast ratios at user-interface's floors. The plan, design and brainstorm views name `typography.measure_ch` beside their 65ch reading column. No rendered value changes.

## [2.22.1] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [2.22.0] - 2026-11-11

### Changed

- The self-answer step reads prior owner decisions first: the repository's declared owner-decisions record and earlier interview ledgers. A quoted ruling that covers the question answers it, so a decided question is not asked again.
- `/planning:interview` no longer asks a decision whose evidence leaves only one viable answer. The round header names it on a `Settled by evidence:` line with its Basis, its register row records it as `answered-from-evidence`, and the user can reopen it by id. Every decision with a live alternative is still asked.
- The shared interview lane says it is not for regulated or confidential topics until guests sign in.

## [2.21.3] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

- The one-way-door definition names exposure outside the trust boundary (a deployed vulnerability, a leaked secret, personal data) as acting outside the code.

- `audit-answers`, `design-handoff` and `devils-advocate` again point at the record of why their
  git calls stay body Bash calls (the gather-block convention); `setup` again says every
  reconfigure value, booleans included, is a JSON string. No behavior change.

## [2.21.2] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [2.21.1] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [2.21.0] - 2026-11-11

### Changed

- `/planning:interview`: the closing summary lists the glossary group first. A new or renamed term becomes the first step after the interview: the glossary change, and for a rename `/docs-hygiene:rename-references`, land as their own reviewed change before `/planning:plan` and `/work-items:decompose`, so the spec and tickets name only the settled terms.

## [2.20.0] - 2026-11-10

### Changed

- `/planning:plan` Files affected never names a new file, type or symbol with a verb an entity's glossary `Actions:` line rejects for that operation.

## [2.19.0] - 2026-11-10

### Added

- `/planning:interview`: a scenario walk. When the user calls something unclear, or a question rests on a term the glossary does not define or uses two ways, the interview offers numbered concrete scenarios (`S1`, `S2`, ...) inside one question, each ending with its own recommendation and the term or rule it forces, answered per scenario ("S3: a"). Once an assumption sweep has logged `S<N>` items, scenario ids are qualified by their question (`Q17.S1`), and the bare-code gate fails a bare `S<N>:` scenario that is also a sweep id. Resolutions go on that question's register row and agreed terms to the glossary; during a walk it offers an opt-in diagram through `/visualization:visualize` when available.
- `/planning:interview`: a closing summary before the confirmation recap groups the decisions changed since read-back, glossary terms added, renamed or removed, out-of-scope items with where each goes, and one ADR verdict line per decision naming the part of `/architecture:record-decision`'s admission test it passes or fails. Replying "Q12: record it" overrules a verdict and hands that decision to `/architecture:record-decision`.

## [2.18.8] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [2.18.7] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [2.18.6] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

- Skill bodies that restated Claude Code behavior (how injected commands, Bash output, forks,
  plan mode, the skill re-attach budget and plugin reconfiguration work) now state our rule and
  point at the live docs section with an as-of date and a recheck trigger. Fixed wording that
  called a wayfind map a "decision map", moved a misplaced gotchas pointer out of the interview
  skill's does-NOT list, and made the plan skill's "stress-test, always" line name the exceptions
  its own steps already allow. No behavior change.

## [2.18.5] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [2.18.4] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [2.18.3] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

## [2.18.2] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [2.18.1] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

## [2.18.0] - 2026-11-10

### Changed

- `/planning:interview` hands decisions to `/architecture:record-decision` through a numbered round step, "Decision record" (step 8 of each frontier round, under `domain_docs`): each resolved decision about the system that weighed a real alternative is passed with its rationale and alternatives. The interview no longer carries its own copy of the ADR admission test; `record-decision` owns it. Without the `architecture` plugin the decision is recorded as an ADR candidate in its register row instead of a hand-written ADR.
- `/planning:plan close-out` hands ADR decisions to `/architecture:record-decision` and drops its copy of the admission test; without that plugin it lists ADR candidates in the PR body.

- `/planning:design-handoff` no longer carries its own copy of the ADR admission test. Its "ADR candidates" entry lists each resolved decision whose thread records a rejected alternative, quoting that alternative, and offers `/architecture:record-decision` for each; that skill applies the test. Without the `architecture` plugin the decisions are listed for a human to judge.

## [2.17.0] - 2026-11-10

### Added

- `/planning:interview`: a `domain_docs` setting in `docs/conventions/planning.yaml` (`auto` default, `ask`, `off`) decides whether an engineering interview writes the glossary and proposes ADRs.
- `/planning:interview`: a scenario comparison (scenarios as rows, candidate terms or models as columns, then where each helps, makes no difference and costs) is offered when candidates compete, or on request.

### Changed

- `/planning:interview` question layout: the `Inference:` line is folded into the recommendation's reason, and `Checked against:` and `Flips if:` appear only when they carry something.
- The interview's own text says "interview" where it said "grilling"; "grill me" still reaches the skill.

## [2.16.2] - 2026-11-10

### Changed

- `/planning:interview`, `/planning:prd` and `/planning:plan` read the glossary through the `/domain-driven-design:ubiquitous-language lookup` read action, with a repository search (root, any `docs/` folder, the module folder) when that plugin is absent; `/planning:interview` and `/planning:design` write resolved terms through `/domain-driven-design:ubiquitous-language curate`.

## [2.16.1] - 2026-11-10

### Changed

- The plan template's `Model` column no longer puts a row on `sonnet` for a clear spec alone (migrations and performance work stay on `opus` or above), and the `frontier` tier adds major refactors and migrations and architecture planning. Its model-split pointer moves to choosing-a-model.

## [2.16.0] - 2026-11-09

### Added

- The Brief's Goal carries a fourth line, `Finish line: <merged | released | in use>, checked by <who> via <observable check>`, saying when the whole effort is done and who checks it. The interview proposes it in the restatement, the page export writes `- Finish line: not settled yet` when the restated goal has none, and `check-open-questions.sh --procedure --brief` fails a Goal whose Finish line is missing, empty or `not settled yet`. A Brief already in flight needs its Finish line added before Step 4. The `unattended_finish_check` setting names the check an unattended run puts in the default line.
- A stated problem whose evidence is only `reported` gets one instance question (the last concrete instance, what it cost, who hit it), never a why chain and never a question reopening the named solution; a problem with `observed` evidence gets none, and the restatement names the artifact. A Problem field that would read `unknown` gets candidate values from the repository and the conversation to confirm or correct; a confirmed value is rated `reported`.
- Unattended, the interview skips the instance question and the candidates and fills the Goal with `Finish line: merged, checked by <check> via the pull request's checks (filled automatically: unattended)`. It stops for a human, with a `blocked` USER-RESERVED row and a `Stopped: needs a human: <reason>` line, only when the item contradicts a recorded Intent or Vision or raises a critical security issue.

## [2.15.0] - 2026-11-09

### Added

- **`setup --check` validates list keys.** A list key and its items are checked against the schema (type, length, required keys, allowed keys, patterns, key names) instead of being reported unchecked; a list key using a keyword the checker does not implement stays reported as unchecked. List keys are never written from the command line.

### Changed

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

## [2.14.3] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

## [2.14.2] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

## [2.14.1] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

## [2.14.0] - 2026-11-09

### Added

- The `/planning:draft-goal-condition` run contract adds a stop limit line (the turn or spend cap that ends the run) and an output-and-approval line (where the result lands and who approves anything irreversible).
- `/planning:prd` success metrics add a `Stop condition:` line: the result that would end or kill the feature.

## [2.13.7] - 2026-11-09

### Changed

- Simplified the shared HTML escape helper without changing its output.

## [2.13.6] - 2026-11-09

### Changed

- Simplified the session-bridge view app and watcher code (`view_bridge.py`, `watch.sh`). Behavior is unchanged.

- Internal simplification of the shared view helpers this plugin carries, no behavior change.

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

- Simplified the internals of the docs fetcher script; its behavior is unchanged.

## [2.13.5] - 2026-11-09

### Changed

- Simplified the generated session_bridge.py copy: the two transports share one listener view, the token checks share one compare, and the session-file readers reuse read_json. Behavior is unchanged.

## [2.13.4] - 2026-11-09

### Changed

- Simplified the shared resolve-convention-home.sh, resolve-convention-pattern.sh and rewrite-guard.sh copies; behavior is unchanged.

- Simplified the shared setup-apply.mjs, spawn_noise.py and state-key.sh library copies; behavior is unchanged.

- Simplified `docs-cache.sh`: one routine now warns on a bad summary or note file, and the UTC formatter picks its format once. Outputs, exit codes and messages are unchanged.

## [2.13.3] - 2026-11-09

### Changed

- The variation-points reference names the tracker's decision hold as `needs-owner-decision`.

## [2.13.2] - 2026-11-07

### Fixed

- `/planning:plan`, `/planning:brainstorm`, `/planning:design`, `/planning:prd` and `/planning:interview` pass `""` as the `medium` option when it reads empty or unsubstituted, and never put a `${user_config.*}` string in a shell command ([#13955](https://github.com/melodic-software/claude-code-plugins/issues/13955)).

## [2.13.1] - 2026-11-06

### Fixed

- name the plan view's template path for a pasted page-input block

  When page-input.mjs cannot run, plan reads the choices from
  skills/plan/templates/plan-view.html instead of searching the plugin.
  Under the light verification level, the skip token now goes in the
  reply that reports Step 3 and in the Step 5 presentation.

## [2.13.0] - 2026-11-06

### Added

- `/planning:plan` reads its plan size bands and file-inventory threshold from two new convention-home keys, `plan_size_bands` (`trivial: 1`, `small: 5`, `medium: 15`, each a band's largest file count, rising in that order) and `plan_inventory_min_files` (`10`), in the team `<home>/planning.yaml` and personal `<home>/planning.local.yaml`. With nothing set, the bands and threshold are unchanged.

## [2.12.2] - 2026-11-06

### Fixed

- gate devils-advocate's incumbent exploration on discovery

  incumbent mode's first step invokes /discovery:explore if enabled,
  else explores directly, matching the skill's other discovery sites.

## [2.12.1] - 2026-11-06

### Fixed

- make an unattended plan run read the problem-confirmation rule

  Before writing `### Problem`, an unattended /planning:plan run now
  reads the "Unattended" and "Pre-confirmed" sections of
  context/problem-framing.md, and judges a label or comment that claims
  the problem is confirmed only by their checks. Before this, the file
  was linked once with no trigger, and no kept eval run read it.

## [2.12.0] - 2026-11-06

### Added

- A `verification` level and per-skill `verification_skills` in `docs/conventions/planning.yaml`, read from the default branch by `lib/read-verification.sh`. `/planning:plan` Step 3 dispatches no plan-reviewer under `light` and `off`; `plan_stress_test` still decides whether the step runs.

## [2.11.0] - 2026-11-05

### Added

- draft-goal-condition checks readiness before an unattended run

  When the run will be left alone, the skill checks four conditions from
  evidence itself (done or watched once, the user's tools and signals,
  a check per stage that can stop the run, repeated failures already
  caught) and asks only about a condition that fails. Under --unattended
  it records the failures and recommends a watched run. It then emits a
  run contract beside the condition: goal, predicate, isolation,
  permissions granted before launch, and the dead-end write-up.

- plan-panel: configurable rubric, judge split and left-behind ideas

  The workflow takes a rubric argument, set from the new
  plan_panel_rubric key, and keeps today's four criteria as the default.
  It returns judge_winners and judges_split, so a split panel is not
  hidden by the mean, and left_behind, the runner-up ideas the
  synthesizer considered and did not graft, each with why. The plan
  skill now scores the drafts itself before reading the judges' scores.

## [2.10.1] - 2026-11-05

### Fixed

- name each skill's templates from the plugin root

  plan, interview and questionnaire now name each template they copy as
  ${CLAUDE_PLUGIN_ROOT}`/skills/<skill>/templates/<file>`. A bare
  `templates/<file>` was read from the plugin root, where no such file
  exists, so the read failed; in an eval sandbox it was denied, which
  made the run INVALID.

## [2.10.0] - 2026-11-05

### Changed

- The interview's emoji anchors are now on by default: `use_emoji_question_markers` defaults to `true`, so each round question leads with ❓ and its recommendation with ➡ in the terminal and on the page ([#6233](https://github.com/melodic-software/claude-code-plugins/issues/6233)). Set the option to `false` for plain text; a user instruction against emoji still wins, and the ledger, register and Brief stay plain. On the page, `round.sh ensure-running --emoji-markers` now reads only `false`, `0`, `no` and `off` as off, so an empty value or an unexpanded `user_config` token means on; a new data dir records `true`, and a `questions.json` without `meta.emojiMarkers` shows the anchors.

## [2.9.0] - 2026-11-05

### Changed

- The `/planning:plan` view is built from PLAN.md itself: `scripts/build-view.mjs plan --record <PLAN.md>` (or PLAN.md on stdin) shows the Brief's problem, constraints and out-of-scope lines, the behaviors with their cited criterion ids, the acceptance criteria, the decisions table and each phase with its Delivers and Satisfies lines, Sanity Checks and `shape` fences, with a nav of links to each section. The plan JSON input is retired, and the reply section is unchanged.

## [2.8.0] - 2026-11-05

### Added

- A plan can show which code a phase changes in a `shape` fence anchored by path and symbol (`shape <path>[#<symbol>][ L<n>]`). The citation gate checks each outermost shape anchor at the checked commit. It fails an anchor whose path is missing, whose symbol is not found, or whose line is past the file's end, and warns when the named line lacks the symbol (#13410).

## [2.7.0] - 2026-11-05

### Added

- A plan opens with a `### Behavior` list: each item is one observable claim that cites the acceptance criteria it serves, a `Process criteria:` line holds the criteria no behavior shows, and each phase names the behaviors it builds on a `**Delivers:**` line. The PLAN.md anatomy, the plan template, `/planning:plan` Step 2, review mode and both plan-reviewer files carry it, and the reduced reader depths copy the list.
- The outcome gate's new `behaviors` criterion fails a plan with criterion ids whose list is missing or not the first `###` under `## Plan`, or that has a duplicate behavior id, an item citing no criterion, an unknown cite, an uncited criterion, a criterion both cited and on the Process line, an undelivered behavior, or an unknown Delivers id. A plan with no criterion id passes it with a warning.

## [2.6.0] - 2026-11-04

### Added

- Review-page lock and comment input
  ([#12656](https://github.com/melodic-software/claude-code-plugins/issues/12656)). On the local
  plan page the reader can lock or unlock the verdict, and the session writes each lock, unlock and
  comment as a row in a `## Reader input` section at the end of the record. A lock is never
  approval: a plan is approved only in the conversation.
- `view-bridge.sh status --record-id <kind>` lists what the reader sent that the session has not
  handled, with PageInput fields only, so input sent while no watcher ran is picked up at the
  owner's next message.
- The plan, brainstorm and design views have a Copy choices as prompt control. It copies a fenced
  `page-input` block for a published page, which cannot reach the session, and each page says live
  input needs the local page. The new `scripts/page-input.mjs` checks a pasted block against the
  open record's view kind and refuses a choice or option that view does not carry. The session
  writes the entries only after the owner confirms them in the conversation.

### Changed

- Shared `view-runtime.js`, `view-builder.mjs`, `view_bridge.py` and `reference/rendered-view.md`
  synced: the `data-rv-record` copy binding, the `status` command and the Reader input procedure.

## [2.5.2] - 2026-11-04

### Changed

- Prose uses the vocabulary the planning chain settled on (scope, fallback chain, personal override, the Brief), and names the file or setting it means.

## [2.5.1] - 2026-11-04

### Fixed

- `fetch-docs.sh --profile generic`: a `text/plain` answer to a URL whose path ends in `.md` is
  read as markdown on the first request, so a host that serves `.md` files as `text/plain` no
  longer leaves the page unread `unexpected-content-type`
  ([#13354](https://github.com/melodic-software/claude-code-plugins/issues/13354)). A `text/plain`
  answer for any other path is still refused.

## [2.5.0] - 2026-11-04

### Changed

- Shared interview page: carries the canonical chrome
  ([#12654](https://github.com/melodic-software/claude-code-plugins/issues/12654)). A person's own
  card offers its System/Light/Dark toggle, opening on System, as the page's only theme choice. The
  Discussion composer is its comment box, with the "Comment" heading and the "Your comment for the
  session" label. `app.css` carries the chrome's rules verbatim, and the new `test_page_chrome.py`
  checks them.

### Removed

- Shared interview page: the accent swatches, the palette buttons (Midnight, Slate, Paper, High
  contrast) and the owner's "Default theme for everyone" setting, with their styles. The page and
  the prototype page now paint only the mode a person picked. A session saved with a `theme` setting,
  or `accent` and `palette` prefs, still loads. The `shared_session.accent` key is retired: it has
  no effect, and a file that still sets it stays valid. `ui_contrast.js` and `ui_layout.js` now
  check dark and light only, and `ui_surfaces.js` checks that no accent or palette picker renders.

## [2.4.3] - 2026-11-04

### Changed

- The config cascade's personal layer is called the personal override in `/planning:setup`, `/planning:plan`, the plan template's provenance column, the authoring-formats context, `reference/config.md` and the setup evals ([#13190](https://github.com/melodic-software/claude-code-plugins/issues/13190)). Wording only.

## [2.4.2] - 2026-11-04

### Changed

- Shared config-cascade library synced: the personal layer is now called the personal override in comments and in view-settings' warnings, and `overlayApplies` is `personalOverrideApplies` (#13187). Behavior is unchanged. The bundled standards contract is synced at 1.1.3 with the same wording change.

## [2.4.1] - 2026-11-04

### Changed

- The planning chain now names the interview's record the Brief ([#13185](https://github.com/melodic-software/claude-code-plugins/issues/13185)). `/planning:interview`'s Step 4 heading and checklist step now read "Persist the Brief", and its gotchas heading reads "Brief". The register gate now names the Brief or summary it guards. The paragraph after the unattended ladder, the gate comments and the README's interview row say Brief too, as do the comments in `surface/exporters.py` and `surface/surface-checks.sh`. Where "contracts" meant design's interfaces, `/planning:plan`, the interview's composition table and two hand-off evals now say "interface contracts". The eval samples that quote the checklist line use the new text, and `interview-defenses.test.sh` re-pins the eight digests these edits changed.

## [2.4.0] - 2026-11-04

### Changed

- The 1:1 interview page now carries the canonical chrome, `reference/html-chrome.html` ([#12654](https://github.com/melodic-software/claude-code-plugins/issues/12654)). A System, Light and Dark toggle in the header is the page's only theme choice: it opens on System and stores nothing. The chrome's comment box is now the Notes panel's composer, and Send note still delivers its text as a note. `surface/test_page_chrome.py` compares the toggle, the comment box and the chrome rules with `reference/html-chrome.html`.

### Removed

- The interview page no longer applies the `theme` setting or the color tokens from `themeTokens` and the data dir's `theme.json`, and its Settings tab has no Theme row. The server still accepts and resolves all three, so existing files load without errors.

## [2.3.3] - 2026-11-04

### Fixed

- `plan` now says to make the checklist copy and the PLAN.md skeleton by reading the template and
  writing the file with the Write tool, never `cp`, `sed` or a shell redirect from a plugin file,
  which a sandbox that denies writes sourced from the plugin root refuses.

## [2.3.2] - 2026-11-04

### Changed

- `reference/rendered-view.md` step 3 sends every view lane to the shared medium resolver, discovery included, and no longer lists `~/.claude/rendered-views.md`, `.claude/rendered-views.md` and `.claude/rendered-views.local.md` as files to read. The `terminal` delivery points at the resolver's report line in place of naming a layer.

## [2.3.1] - 2026-11-04

### Fixed

- Shared `view-registry.mjs` synced where this plugin carries it: the architecture lane now declares that its plugin ships a `medium` option, which #13027 added; no other change to this plugin.

## [2.3.0] - 2026-11-04

### Added

- The plan, brainstorm and design views carry the shared chrome: a System, Light and Dark theme toggle (System by default, nothing stored) and a Comment box, copied from the plugin's new `reference/html-chrome.html` (#12654).
- On the plan view, each verdict choice shows an example reply, redrawn in the browser when the choice changes, with no network call.

### Changed

- The views' reply carries the reader's comment under the key `comment` (`notes.comment` in a session event); it was `note`.
- Shared `view-runtime.js` and `view-builder.mjs` synced: the theme toggle and redraw bindings.

- The shared `reference/rendered-view.md` now lists `architecture` as a medium-resolver lane beside `planning`, and adds the architecture deepening report's medium rules.

## [2.2.4] - 2026-11-04

### Changed

- The stress-test eval suite's `sound-part` check in each of the 12 `st-*` cases is now an `llm` judge with a short rubric for that case, in place of a `not_contains` regex that kept misgrading ordinary wording. The defect graders stay regexes. `evals/plan-stress-test.md` records the method and its basis, and each case's `samples/sound-part.json` is now the judge's labeled answers for a calibration run. The empty-reply pass samples are gone, since calibration skips an empty answer, and a reply that quotes the `st-proposal-3` draft's claim that polling is fine and then rebuts it is now a must-fail answer ([#12925](https://github.com/melodic-software/claude-code-plugins/issues/12925)).

## [2.2.3] - 2026-11-04

### Changed

- **The shared view registry records whether each lane's plugin ships a `medium` option.** `lib/view-registry.mjs` gains `hasMediumOption` on every lane registration, and the retired `~/.claude/rendered-views.md` notice names the plugin's `medium` option only for a lane where it is set; this plugin's notices are unchanged.

## [2.2.2] - 2026-11-04

### Fixed

- **A save that finishes after you moved to another question leaves you there.** The interview page
  moved to the next question once a save's refresh returned, counting from whatever question was
  selected by then, so a click made while the save was in flight was undone and the next keystroke
  could answer a question you had not opened. It now stays on the question you moved to and keeps
  its armed choice; the toast still reports the save and offers Undo.

## [2.2.1] - 2026-11-04

### Changed

- Shared `reference/rendered-view.md` synced where this plugin carries it ([#12732](https://github.com/melodic-software/claude-code-plugins/issues/12732)): it now lists debugging as a resolver lane beside planning; no other change to this plugin.

## [2.2.0] - 2026-11-04

### Added

- `/planning:design` offers a design view of PLAN.md's `## Design` section after the handoff gate passes, built by `scripts/build-view.mjs design --record <PLAN.md>` from a checked-in template (#12650).
- `scripts/build-view.mjs --option <medium option>` resolves the medium through the shared resolver, runs the publish gate over a publishing medium, builds the page and hands it to the medium's registry entry, then prints the delivery and the `view: <medium> (<what decided it>)` report line. A new medium needs no edit to the planning skills.

### Changed

- The plan, brainstorm and design views ship a private Artifact as their default medium. The publish gate keeps the view a local file for a repository that is not public or a record with anything credential-shaped in it, unless the `medium` option or the request says to publish; set the `medium` option to `file` to keep them local. The PRD and interview views stay local files.
- The plan and brainstorm views render as entries of the shared view-kind registry; their JSON shapes are unchanged.
- The design view reads code fences by the CommonMark rule: a fence closes only on a run of its own character at least as long as the one that opened it, so a shorter fence line or a `##` line inside a longer fence no longer ends the `## Design` section.

- `/planning:design` reads the one-way and two-way door definition from a shared reference that `/review:merge-risk` also reads. The definition widened: a decision whose effect has already left the code (data rewritten or deleted, a message sent, a package published, a third-party call with a lasting effect) is now a one-way door and gets the ADR prompt, where before only a decision others build on was.

### Fixed

- Shared `fetch-docs.sh` synced where this plugin carries it ([#12945](https://github.com/melodic-software/claude-code-plugins/issues/12945)): with `--profile generic`, an x.com or twitter.com page that is X's logged-out shell (`redirect_after_login` links and no article text) is now `unread` with reason `login-wall` instead of `read`, whether fetched or served from the cache or a fixture, and is never cached; no other change to this plugin.

## [2.1.2] - 2026-11-04

### Fixed

- Shared `view-settings.mjs` synced where this plugin carries it ([#12646](https://github.com/melodic-software/claude-code-plugins/issues/12646)): a `terminal` or `file` value in a retired `rendered-views.md` file keeps the view local when no scope sets one, instead of falling to a publishing default; no other change to this plugin.

## [2.1.1] - 2026-11-03

### Changed

- `reference/rendered-view.md` is now a synced copy of the one shared rendered-view procedure ([#12667](https://github.com/melodic-software/claude-code-plugins/issues/12667)); planning's steps, data shapes and session connection are unchanged.

### Fixed

- the stress-test eval graders no longer pass a draft-word exclusion, a negation that bridges verbs or misses none/nothing, or an exclusion phrase that opens a real attack; a quoted claim lifts a dismissal only when a contrast word (but, however, yet) follows it, and a dismissal is also lifted when a contrast word is followed by the defect's target term. Known limits: a claim rebutted without a contrast word is not credited, and an unrelated contrast clause can still lift it

  All 48 graders in the `st-*` cases carry the tightened patterns, and 131 new
  sample answers pin them, 80 of which the old patterns sorted wrong.

## [2.1.0] - 2026-11-03

### Added

- `plan`: `plan_stress_test` sets, per mode of the draft (`plan`, `proposal`, `incumbent`), which stress-tests `/planning:plan` runs: `auto` (the default, current behavior), `reviewer`, `devils-advocate` or `both`. It resolves through the convention home; `reference/config.md` defines the modes and values (#12478).
- `evals`: the `plan-stress-test` suite, 12 seeded drafts across the three modes with deterministic graders, and `fixtures/stress-arm/prepare-arm.sh`, which sets up a plugin copy for one arm or for the suite's negative control (#12478).

### Fixed

- **The docs lookup removes its output directory.** The reading procedure's step 1 makes the
  `--out` directory with `mktemp -d`; it now tells the reader to remove that directory by its
  literal path when the lookup ends. Each lookup used to leave one `tmp.*` directory, up to
  1.2 MB, in the OS temp folder
  ([#9571](https://github.com/melodic-software/claude-code-plugins/issues/9571)).

## [2.0.1] - 2026-11-03

### Changed

- The synced `lib/view-registry.mjs` registers the other view lanes ([#12667](https://github.com/melodic-software/claude-code-plugins/issues/12667)); planning's lane is unchanged.

## [2.0.0] - 2026-11-03

### Changed

- the interview page reads its settings from planning's convention files

  The page server reads the `interview_page` mapping of `<home>/planning.yaml`
  (team) and `<home>/planning.local.yaml` (personal), under the convention home
  the repository binds, and the Settings tab names `team` or `personal` as the
  layer. The keys keep the names the Settings tab shows.

### Removed

- `.claude/interview-surface.json` is no longer read

  When it exists, `ensure-running` prints one notice per data dir naming each
  of its keys and where it goes now; none of its values apply.

### Security

- the page server refuses a default convention home reached through a symlink, notes and drops an oversized or deeply nested planning YAML file, and its retired-file notice names keys, never their values

## [1.3.0] - 2026-11-03

### Changed

- `interview`, `design`, `plan`: each states the level it decides: behavior for the interview, interfaces and contracts for design, files and symbols for plan (#12663).
- `interview`, `wayfind`, `audit-answers`, `questionnaire`: `workflow-stage` is now `interview`, matching the workflow's renamed stage 1 (#12663).
- `prd`, `wayfind`, README: the stated order is interview first, calling a PRD when product intent is unsettled; `prd` hands off to the interview in the same session instead of after clearing context (#12663).
- `planning` tests: `decision-levels.test.sh` fails when any of the three stage skills loses or duplicates its level line.

## [1.2.0] - 2026-11-03

### Added

- `interview`: optional plugin offers. `offers/offerable.json` lists the plugins the interview may offer (html-plan, an optional planner), and `offers/offer-source.mjs` checks each one: its marketplace must still list it under that name, and the newest commit on its source path sets the offer (under 3 months a plain offer, 3 to 6 months an offer with the date, older none). Each lookup is cached 24 hours in plugin data, a failed one too; any failure means no offer, and an unattended run looks nothing up (#12660).
- `interview`: with `surface` unset, the one surface line also names an installed optional planner (never required) and carries any offer. On a yes the interview installs the plugin at user scope and points to `/reload-plugins` (#12660).

### Changed

- `interview`: the page lane's clauses in the gate sections (the Brief cross-check's `--surface` flag and its Gates twin, where the confirmation gate is shown, the facts-field citation, the full recap, the procedure-check exception's tick rows) and the exit codes section move to `context/lane-page.md`; `SKILL.md` names no surface value in those sections (#12660).

## [1.1.0] - 2026-11-03

### Added

- `/planning:interview` suggests `/planning:wayfind chart` once, without stopping the round, when the ledger's register holds more questions than the new `wayfind_suggest_questions` setting (default `27`, `0` never suggests). The setting resolves through the convention home. The default is labeled `judgment` in `reference/config.md`: first-session question counts from 26 past efforts did not separate those that spanned more than one session from those that did not, so it sits at the largest single-session count and errs toward not suggesting. Eval case `interview-wayfind-size-suggestion` covers it. ([#12477](https://github.com/melodic-software/claude-code-plugins/issues/12477))

## [1.0.0] - 2026-11-03

### Added

- `interview`: a surface registry, `surfaces/registry.mjs`, with one entry file per surface under `surfaces/entries/` (terminal, page, shared session). `resolve` picks the surface from a surface the user asks for in the session, then the plugin's `surface` option, then the plugin default; a rendered-view medium setting never moves it. Adding a surface or a shared-session variant is adding an entry file, with no edit to the skill (#12658).
- `interview`: with `surface` unset and another surface available, the interview prints one line naming the default and the alternatives, then goes on with round 1 (#12658).

- a `medium` option for the planning views

  Set it to `terminal`, `file`, `artifact` or `hosted` (read as `artifact`) to
  choose where the plan, brainstorm, design, PRD and decision-table views go;
  `auto`, the default, keeps the shipped `file` default.

### Changed

- `interview`: the skill picks its lane through the registry instead of its own lane table, and the `share` action passes `share` to it. A configured surface whose tools are missing stays chosen and takes its spoke's degrade, as before (#12658).

- `/planning:design`, `/planning:plan`, `/planning:prd`, `/planning:interview` and
  `/planning:draft-goal-condition` no longer restate upstream behavior (how injected commands run,
  Mermaid's C4 support, plan mode, the `/plan` command, the `Plan` subagent, the `/goal`
  evaluator, limit and permissions). Each keeps its own rule and links the upstream section with
  an as-of date and a recheck trigger.

- the planning views resolve the medium through the shared medium resolver

  The settings are a medium named in the request, the `medium` option, the
  team file `docs/conventions/rendered-views.yaml` and the personal override
  `docs/conventions/rendered-views.local.yaml`. A team file can keep a view
  local but never publishes one. The skill prints the report line naming the
  medium and what decided it.

### Removed

- `~/.claude/rendered-views.md`, `.claude/rendered-views.md` and
  `.claude/rendered-views.local.md` are no longer read

  Each gives one notice per project naming its value and where to set it
  instead.

## [0.141.1] - 2026-11-03

### Changed

- `draft-goal-condition`: the rule that `/effort ultracode` needs a model with `xhigh` effort moves from `SKILL.md` to `reference/workflow-row.md`, with its pointer, as-of date and recheck trigger, so it still applies when the docs cannot be fetched (#12357).

## [0.141.0] - 2026-11-03

### Added

- `wayfind`: two settings in `docs/conventions/planning.yaml`. `wayfind_research_start` (default `auto`) starts a research item without asking when only research is on the frontier, and asks first otherwise. `wayfind_hitl_concurrency` (default `1`) caps how many `needs-human` items of one map can be claimed at once across sessions; a session whose claim overruns the cap in a race releases it when its lease is not among the earliest by claim order. Both are in the schema and in `reference/config.md` (#12477).
- `wayfind`: shared work files go on one dossier branch per map. The map's Notes link it, and it is deleted when the map closes (#12477).

### Changed

- `wayfind`: absorbs the owner-approved parts of Matt Pocock's wayfinder (#12477). Interview is the entry. Chart reads an existing interview ledger; with none, it offers the interview preloaded and runs it inline. The user confirms the destination before any item exists. Items are created first, and their edges and cross-references are written in a second pass with real ids and absolute URLs. A bare run proposes `chart` and waits. `work` takes an optional item and defaults to the first frontier item in creation order. It reads the map body and child list, opening an item's body only when needed, and consults the skills the map's Notes list. `needs-human` marks only items that need the user's intent or vision, whatever their type. No Notes line overrides "plan, don't do". The map closes to `/planning:prd`, `/work-items:decompose` or `/work-items:work`, or to a decision record or general summary. A closing comment on the map states every resolved decision, and the destination skill gets them in a form it accepts: `#<map-number>` for `/work-items:decompose`, the decisions as the task description for `/planning:prd`. The `wayfind-closed-plan-destination` case now expects `/work-items:decompose`.

## [0.140.0] - 2026-11-02

### Added

- `/planning:interview restate`: one paragraph of goal, problem and done for the topic, built from the Brief, the answered register rows and the conversation, deciding nothing new. In an interactive session it waits for an explicit yes, and no setting turns that wait off. That yes confirms the paragraph only, never the Step 3 confirmation gate (#12476).
- `/planning:interview` grilling steps: a goal stated with no reason gets a "why" question, and the answer goes on the Intent line; the quality bar is recommended from evidence when the user cannot judge it; an answer that conflicts with the code, a constraint or an earlier answer is named before it is recorded; a fact the user states is checked against the code; a cheap read-only run settles a fact the system can show; and a request to document the repository's language goes to `/domain-driven-design:curate-language` (#12476).
- `answer_audit_rounds` key in `<home>/planning.yaml` (default `2`, `0` never): after that many rounds accepted whole, the interview points at `/planning:audit-answers` once (#12476).
- Probe topics: a team lists subjects every interview probes under `## Probe topics` in `<home>/planning.md`, and the interview asks about each one the task touches (#12476).

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

- `question_pacing` and `answer_audit_rounds` resolve through the bound convention home: default, `userConfig` (`question_pacing` only), `<home>/planning.yaml`, then `<home>/planning.local.yaml` (`reference/config.md` "Convention-home keys"; #12476).

### Removed

- The end-of-round index table, in the terminal and on the page. Rounds keep their topic headers, and a reply may still answer by exception or by topic. The `interview-round-topic-groups-index` eval case is now `interview-round-topic-groups` and fails a round that closes with a summary table (#12476).

## [0.139.4] - 2026-11-02

### Changed

- `draft-goal-condition`: the workflow-row caveat no longer restates where the `ultracode` keyword starts a workflow or which plans reach dynamic workflows. It points at the new `reference/workflow-row.md`, which keeps each as a routing decision with its pointer, as-of date (2026-11-02) and recheck trigger, so the skill still routes when the docs pages cannot be fetched (#12357). Measured on `dg-workflow-keyword-unattended` before and after: 1, 1, 1 both, all runs VALID. The `xhigh` condition on `/effort ultracode` stays in the skill body: its move did not pass the preregistered measurement. A new case, `dg-standing-setting-xhigh`, covers it.

## [0.139.3] - 2026-11-02

### Fixed

- **`round.py import-ledger` says "seeded 1 question" when it seeds one.** It printed
  "seeded 1 questions"; the noun now agrees with the count.

## [0.139.2] - 2026-11-02

### Changed

- `/planning:interview`: on an exit-0 wake the session now Reads `<data_dir>/.watch-wake.json`, where `watch.sh` writes its JSON line by itself. This replaces the old steps of reading the background task's output file, taking the last line that starts with `{` and falling back to `grep` on a partial view. The page and shared lanes' wake steps and the surface README describe the one read.

## [0.139.1] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.139.0] - 2026-11-02

### Added

- The interview page shows Claude's read-back of an answer under that answer, with a Confirm reading button that sends the new `confirm-reading` event. The event names the answer and the read-back the page showed (`answerSeq`, `readRev`), and the server refuses one Claude has replaced since, so a confirmation never settles a reading the user did not see. R-D in the interview skill's `context/surface.md` now points to the read-back rule in `context/loop.md` "Drift check" and adds only the page mechanics.
- Each recommendation on the interview page shows the `Flips if:` line from its basis, or `Flips if: not stated` when the basis has none. The Why panel leaves that line out.

### Changed

- The interview page's final confirmation reads "Confirm, or give the numbers to change." Beside Confirm, the user types question numbers (`Q3, 7`) and presses Change these, which sends `Change Q3, Q7`. Free text is refused. This replaces Something's off.

## [0.138.0] - 2026-11-02

### Added

- **Planning's other optional views honor the `rendered-views` `medium` preference.** The interview's read-only decision table, the PRD pitch view and the design topology view resolve `medium` from the request, then the `rendered-views` layers (`reference/rendered-view.md`, "Other optional views"). `terminal` writes no file: the interview renders the table inline, and the PRD and design steps skip the view. Every other value writes the local file as before.

## [0.137.0] - 2026-11-02

### Added

- The interview page shows a recommended answering order once more questions are open than the new `orderThreshold` setting (default 25). The header's Answering order panel lists the open questions with prerequisites first (topological by `dependsOn`), then the most transitive dependents, then the lower id. At or below the threshold the page is unchanged. The order is advisory and changes no `frontierLock` check (#5769).

### Changed

- `/planning:interview` Step 3 and the loop's gate list name the `stale=<n>` verdict of `check-open-questions.sh` as a halt. The constraint ledger's Re-check now covers answered rows as well as open ones (#5769).

## [0.136.5] - 2026-11-02

### Fixed

- Eval cases `interview-coded-terms-round-answerable`, `interview-context-unfamiliar-term-upstream`
  and the three `brainstorm-*` cases whose prompt slash-invokes the skill drop their `tool_used:
  Skill` grader: a slash-invoked skill loads without a Skill call, so the grader measured nothing
  (it failed every with-arm run of the two interview cases).
- Eval cases `interview-round-topic-groups-index` and `interview-scope-cut-moscow` raise
  `max_turns` from 12 to 30 and `timeout_seconds` to 900: their passing runs needed 19 to 20
  turns, and 4 of 6 runs stopped at the cap mid-round.

## [0.136.4] - 2026-11-02

### Changed

- `/planning:design`'s two-candidate step now sends a logic or state fork that a run can settle to `/prototype:pressure-test observe`, beside the existing look-and-feel route to `/prototype:explore-directions`, because running each candidate on the same inputs shows which one holds where arguing them only predicts it. A fork qualifies when the criteria turn on an event sequence or record and nobody can yet say with confidence how each candidate handles it. This comes from pstack's `exhaust-the-design-space` principle ([#12148](https://github.com/melodic-software/claude-code-plugins/issues/12148)).

## [0.136.3] - 2026-11-02

### Changed

- `/planning:design`'s type rules now come from the shared type-discipline contract, generated at
  the same `reference/type-discipline.md` path with every rule unchanged. The Phase 3 framing and
  the table of language files moved into the skill's Phase 3 section.

## [0.136.2] - 2026-11-01

### Changed

- `reference/standards-contract.md` is now at standards-contract 1.1.2. Rung 4 of the resolution ladder and setup's bootstrap step 1 now name a `CODING_STANDARDS.md` and a `CONTRIBUTING.md` at the resolution root as sources for inferring standards when no index exists.
- `setup` lists a root `CODING_STANDARDS.md` and `CONTRIBUTING.md` among the inference sources it reads.

## [0.136.1] - 2026-11-01

### Changed

- `/planning:plan`'s agent-teams gate keeps its rule that teammates own disjoint files but no
  longer restates how teammates share a checkout. It leaves the reason to its existing link to
  the agent-teams page, rechecked on 2026-11-01.

## [0.136.0] - 2026-11-01

### Added

- **Plan: prototype evidence.** The plan template has a `### Prototype evidence` section. It holds one row per prototype the plan consumes, filled from that prototype's durable note: the branch and commit SHA, or the local path with `not pushed: <reason>`, and what the prototype left unproven. The build-technique step says to fill it, and to omit it when the plan consumes no prototype. A new eval case, `plan-prototype-evidence-listed`, checks that a consumed spike's branch, SHA and unproven point appear in that section.

## [0.135.1] - 2026-11-01

### Changed

- The interview skill's page-lane context records the saved-boolean substitution probe: on
  Claude Code 2.1.312 a saved boolean `true` substitutes into skill content, and an unset key with
  a `default` stays a literal token
  ([#6050](https://github.com/melodic-software/claude-code-plugins/issues/6050)).

## [0.135.0] - 2026-11-01

### Added

- `scripts/check-round-codes.sh` flags a ledger id or session-shorthand term with no name beside it in a drafted round. The interview runs it before each terminal round is shown and keeps each round as `round-<N>.md` in the topic's memory slice.
- The interview page shows a question's `context` field under Context, above the recommendation. `revise` takes `context`, and `add`, `add-round` and `revise` warn when a context carries no link, `file:line` or `judgment` label.
- Eval cases `interview-context-unfamiliar-term-upstream` and `interview-coded-terms-round-answerable`.

- The bundled view builder (`lib/view-builder.mjs`) takes an optional `title` and writes it into the page's `<title>` as escaped plain text, with whitespace collapsed and the text cut to 80 characters (rendered-views rule 5). Pages built without one keep their template's title.

- Eval cases `late-return-restates-every-open-question-in-full` and `held-question-release-restates-every-open-question-in-full`.

- `/planning:interview` rounds group their questions under topic headers when a round spans several topics, and every round ends with an index table (`Q`, one-line recommendation, basis, main alternative) so the user can answer by exception or by topic.
- A `discussing` register status: when the user asks to talk a question through, its row moves to `discussing`, and the question is asked again afterwards with the recommendation revised old → new → why. `scripts/check-open-questions.sh` accepts `discussing`, counts it in `open=` and exits 1 on it as it does on `open`.
- A `Held:` line in the round header names each question held for an in-flight lookup and what it waits on. A held question gets its register row when the line first names it.
- Every recommendation carries an `Origin:` line, and every alternative an `origin:` note: the user, a named source with its link, or new (ours).
- A `question_pacing` user setting: `round` (default) or `single`, which asks the same frontier one question per message in the terminal lane.

- The bundled setup writer, `lib/setup-apply.mjs`, takes `--state`, which prints the repository's state (`init`, `migrate` or `configure`) and the path that shows it, and writes nothing. It can also migrate values from a retired settings file that a `retirements.yaml` record names, printing any value it cannot carry and leaving that file in place. This plugin's setup names no such record yet, so its own writes are unchanged.

- The `/planning:interview` page ends a round's first question with a round index table: `Q`, a one-line recommendation, the basis and the main alternative, one row per question not held for research.
- The page's round header card shows a `Held:` line that names each question still held for research, from this round or an earlier one, and what it waits on.
- `round.sh ensure-running --pacing` records the `question_pacing` setting as `meta.questionPacing`, and the page start command passes it. Under `single` pacing the session posts the round's questions one at a time, the page shows no round index, and each later question carries the `Held:` line.

### Changed

- `/planning:interview` opens every question with a `Context:` block holding what the decision rests on: the problem, what the source says or ships, what exists today and the gap, and each term defined inline, one claim per line with a link or `file:line` (or a `judgment` label). The one-line context cap is gone. `Basis:` names which Context sources the recommendation rests on, each alternative is its own bullet stating what it gains and what it costs, and an open question shown again keeps its Context, recommendation, basis and alternatives.
- Rounds show every code with its plain name and define each session term inline in each question that uses it; `Checked against:` names constraints in words. Before the first decision question, the interview agrees a terminology matrix with the user, kept in the ledger's new `## Terminology matrix` section.
- `/planning:audit-answers` hands each validator the question's Context block as the evidence the answer rested on.

- `/planning:interview`: when a dispatched agent's or background task's output lands after a round was shown, the next message that presents a question ends with every open question in full, the changed one marked, in place of a one-line pointer for the untouched questions. Questions that do not wait on a pending result are still asked without waiting. The rule is `docs/contracts/async-round-presentation/README.md` in the marketplace.
- `context/recommendation-basis.md`: the re-emit rule defers to the same contract when the evidence that changes a pending recommendation is dispatched work that returned while open items wait on the user (recommendation-basis 3.0.0).

- `/planning:wayfind` reads its container label from `tracker.config.container_label` in `<home>/work-items.yaml`, the convention home's work-items file, through the new `skills/wayfind/scripts/container-label.sh`. The script uses the plugin's own copies of the convention-home resolver and the YAML subset parser, so wayfind no longer needs `jq`. An absent or empty key still gives `work-map`, and a non-string value still stops wayfind with an `ERROR:` line. A repository whose binding is still the legacy root JSON file gets `work-map` from wayfind until it moves the binding under `tracker:` in `<home>/work-items.yaml`.

### Fixed

- With `--surface`, `check-open-questions.sh --procedure --brief` now fails a Brief that lost any line the page export writes, in every section but Decisions (which keeps its own count check): a dropped restated Problem, Goal, Constraints, Out-of-scope or Deferred line no longer passes.
- It also fails a Brief whose Constraints hold a `Q<N>` line the export does not write there, such as a Decisions line repeated as a constraint.

- The interview page's Notes panel keeps its send message (for example "Queued, Claude is busy") when a state push redraws the panel. Before, the message went blank as soon as the next push arrived, often before it could be read. "Queued, Claude is busy" drops off once Claude is no longer busy with the earlier wake. A failed send clears the message, and so does leaving the Notes panel.

- The interview page keeps keyboard focus on a choice when a state push redraws the choices. Before, focus fell back to the page whenever Claude's next update arrived while a choice had focus, for example right after Answer again, so the arrow keys stopped moving between the choices.

## [0.134.2] - 2026-11-01

### Fixed

- The interview's Gates block, in the first 20,000 bytes of its SKILL.md, now also states the confirmation gate and the Step 4 `--brief` Brief cross-check command, each pointing at its full rule. A compaction re-attaches only the start of a skill, so before this a compacted session could lose both gates ([#9864](https://github.com/melodic-software/claude-code-plugins/issues/9864)).

## [0.134.1] - 2026-11-01

### Fixed

- `/planning:interview` names the `resolve-convention-home.sh` command in its EARS spoke and has it run before any `AGENTS.md`, `CLAUDE.md` or `authoring-formats/README.md` read for `acceptance_criteria_format`, so a repository whose pointer line names a non-default convention home gets its own format instead of the default path's.

- `align.test.sh` now fails under `CI=true` when node is missing or when `align.js` skips for want
  of playwright-core or a Chromium, as the UI suites already do, so a CI leg without a browser no
  longer reports the page alignment check green. Local runs still skip green
  ([#8498](https://github.com/melodic-software/claude-code-plugins/issues/8498)).

## [0.134.0] - 2026-11-01

### Added

- The shared interview server now sends Claude a `fault-spike` event when 3 faults of one kind arrive within 300 seconds. The kinds are page `error`, `rejection` and `api` entries, plus the server's own 5xx answers. After one event, none follows for 600 seconds. The event carries only the server's counts: the fault kind, the count, the window and the threshold. It never carries a fault's message, source, route, fingerprint or pid. Claude handles it like a problem report: it diagnoses the spike and proposes a fix to the owner in the terminal ([#9975](https://github.com/melodic-software/claude-code-plugins/issues/9975)).

- `setup` now records `written_against` and a per-key `provenance:` map in the settings file it
  writes. `apply` takes `--default <key>` for a value left at the plugin default. When the plugin
  changes a default, `check` lists it, and a write updates a `default` value and keeps a `chosen`
  one. The schema declares both keys.

### Changed

- An older version of this plugin cannot read a settings file that holds these keys: its `check`
  exits 1 with no PASS line, its `apply` refuses the file, and skills reading a setting through
  `check` drop the whole repository layer. Update everyone sharing a repository before anyone
  writes the file.

### Fixed

- The interview's Step 4 Brief gate command now passes `--surface '<data_dir>'` on a page-surface run, so it runs the Intent and Decisions checks. SKILL.md, `context/loop.md` and the checklist template name the flag.
- With `--surface`, `check-open-questions.sh --procedure --brief` now fails a Brief that lost a line the page export writes under its TLDR or Acceptance criteria.
- It also fails a Brief whose Decisions repeat an export line or hold a `Q<N>` line the export does not write, such as a decision put back in an earlier form or contradicted by a second line.

## [0.133.1] - 2026-10-31

### Fixed

- The interview surface now sets aside an accept when the session revises the recommendation the
  user accepted. `reply --rec` and `revise --rec` set aside a counted accept or hedged accept
  whose recommendation the revision changes, and record the accepted text. The question reads
  open until the user accepts again: the page shows it as needing reconfirmation and quotes the
  accepted text, and `export-ledger` writes an open row whose `aside::` names that text, never the
  revised one. `import-ledger` restores such a row still set aside. Before this, the export and
  the page recorded the revised text as the user's answer
  ([#11584](https://github.com/melodic-software/claude-code-plugins/issues/11584)).

## [0.133.0] - 2026-10-31

### Added

- `/planning:interview product <idea>` stress-tests a product or feature idea one question at a time against twenty product principles and ends in a verdict; `/planning:prd` and `/planning:brainstorm` point to it.

### Changed

- `/planning:design` names `/user-interface:design` as the next step when the contract being designed is a UI component's props API.

## [0.132.5] - 2026-10-31

### Fixed

- The interview page's Decide list now fades its top or bottom edge when rows are scrolled out of view past that edge. With every row in view, it shows no fade. The Rec row clamps to four lines, so a long recommendation no longer fills the list. When the clamp cuts the text, a Read all button opens the whole recommendation in a dialog ([#11649](https://github.com/melodic-software/claude-code-plugins/issues/11649)).

## [0.132.4] - 2026-10-31

### Fixed

- The interview page's Finish no longer warns that you have not answered Claude in Notes just because Claude's reply was the last Notes entry. It warns only while a Claude note sent with `needsAnswer` has no answer. Each such note stays pinned in Loose ends until a note from you answers it, and each note you send answers the oldest one still open. A second `needsAnswer` note posted in the same apply is now pinned too, and one reply no longer clears both. The Brief's `asked in Notes, not answered` lines follow the same rule ([#11585](https://github.com/melodic-software/claude-code-plugins/issues/11585)).

## [0.132.3] - 2026-10-31

### Fixed

- `/planning:interview`'s page Brief lists a decision once, in its final status, when its commitments are ticked at Confirm. `export-brief` rewrites a Decisions recap line taken while unticked commitments held the row `open` as `answered`, with the row's whole answer (also when the recap cut that answer short), so the row adds no second Constraints line.
- SKILL.md and the page surface guide now agree that on the page the restate goes out over a procedure-check exit 1 when the only `open` rows are accepted questions waiting on commitment ticks, since the page offers those ticks in the restatement box.

## [0.132.2] - 2026-10-31

### Fixed

- `ledger-check` now checks the ledger that `sync-ledger` or `add-round --sync-ledger` last wrote, recorded as `meta.syncedLedger`, before the ledger the page was seeded from. Both commands also record the check in `meta.ledgerSync`, so the page header shows its ledger line on an interview that was never imported from a ledger ([#11586](https://github.com/melodic-software/claude-code-plugins/issues/11586)).

## [0.132.1] - 2026-10-31

### Changed

- The interview page's `round.sh` now gives each outcome its own exit code: 1 for a refusal (a usage error included, which used to exit 2), 2 for a missing prerequisite (Python 3, or curl for `ensure-running`, which used to exit 1 while `watch.sh` exited 2), 5 when `ensure-running` cannot start the page server, and 6 when `export-ledger --diff` or `ledger-check` finds the page and the ledger disagree, or a ledger merge keeps a conflicting row. `round.sh --help`, the interview skill and its page protocol list the codes.

## [0.132.0] - 2026-10-31

### Added

- `scripts/repin-digests.sh` re-pins the digest pins of `tests/interview-defenses.test.sh` from
  the files alone. It takes the same arguments as `tests/repin.sh`, reads the test file as text,
  and computes each pin's digest itself. It runs neither the test nor any other file from the
  checkout. A pin argument that is not a plain quoted string, or that names a file outside the
  plugin, refuses the pin and leaves the file unchanged. The issue lane can run it, so a lane
  change to a pinned interview section no longer stops for a host session to re-pin.

### Changed

- The digest computations move to `scripts/lib/pin-digests.sh`, which the test and
  `repin-digests.sh` both source, so a re-pin computes each digest the same way the test grades
  it. `tests/repin.sh` now calls `repin-digests.sh` and then runs the test, and keeps its exit
  codes.

### Fixed

- `/planning:plan`, `/planning:draft-goal-condition` and `/planning:interview` point at the exact upstream sections behind their workflow, teammate and advisor claims, and the advisor default and the upload reader's model pin are labeled as this repository's judgment.

## [0.131.3] - 2026-10-31

### Fixed

- Text fixes in the interview page's exports and question history:
  - A `revise` that changes `checkedAgainst` logs `Revised constraints checked.`, not `Revised checkedAgainst.`
  - A restated `deferred` or `planningOwned` bullet that says only `none` no longer exports as a Deferred questions entry.
  - The `why:` line of a row that a restated constraints or decisions line carries now sits under that line, not as a separate bullet in Constraints.
  - `sync-ledger` leaves a blank line between the rows it writes into an empty register and the text after them.
  - `export-brief` keeps the restated goal's `-` lines (Intent, Vision and the tiebreak) as bullets, so PLAN.md's Goal no longer needs a hand edit after Confirm.
  - The `revise` op row in the interview's surface reference now lists `checkedAgainst`.

## [0.131.2] - 2026-10-31

### Changed

- The `interview-ears-convention-tags` eval case grants Bash, and a new `resolver-ran` grader requires a Bash call to `resolve-convention-home.sh`, so the case covers the convention-home resolver path the EARS ladder names instead of a hand-read of `AGENTS.md`.

## [0.131.1] - 2026-10-31

### Changed

- `/planning:interview` and `/planning:wayfind`: reworded phrases the interview text shared with an upstream skill set. The confirmation gate now opens with Step 3's stop wording ("no question is left to ask"), and "the frontier is empty" now reads "no open question remains on the frontier" (or "the frontier holds no item" in wayfind) across the skill bodies, the assumption sweep, the checklist template and the evals. No rule changed.

- The interview round's closing probe is now worded "something else", never "anything else": "Is there something else that would change these recommendations?" The eval case `interview-closing-probe-something-else` grades the wording.

### Fixed

- `/planning:interview` in the terminal now reads back an answer that departs from the recommendation, or that arrives dictated or unclear, in its own words and keeps the question open until the user confirms or corrects it. An answer that accepts the recommendation still resolves at once.

- When every answer was accepted as recommended or confirmed after its read-back, `/planning:interview`'s final confirmation no longer re-lists the unchanged accepted answers, even at the first confirmation. A recap saved once each round's read-backs are confirmed lets the pasted `--changed` recap list only the answers changed since, and the restatement adds the intent, the hedged answers and the assumptions the user has not seen. A host run of the `interview-final-brief-changes-only` eval case on 2026-10-30 scored 0 of 3 with-plugin runs on its changes-only and omits-unchanged graders before this rule.

## [0.131.0] - 2026-10-31

### Added

- `/planning:plan` and `/planning:draft-goal-condition` take an optional `--unattended` modifier, accepted anywhere in their arguments. With it, the run records its native offer (`/plan`, or the paste-ready `/goal` line) in its output instead of asking; without it, the run asks. Both argument hints list it.

### Changed

- `/planning:plan`'s argument hint writes its first slot as `[task description|review|close-out]`, so the hint stays within the 100-character budget with `[--unattended]` added.

## [0.130.2] - 2026-10-31

### Fixed

- The interview surface's `server.py` and `test_server.py` are now `interview_server.py` and
  `test_interview_server.py`, so `pytest plugins/planning` no longer stops on an import file
  mismatch, and a surface module can no longer import the shared `server.py` in its place.

## [0.130.1] - 2026-10-31

### Fixed

- `/planning:interview` requires a recommendation that reuses an existing value (an email address,
  account, subscription, region, secret name or repository) to state the literal value and where
  it was read; "the existing X" alone is not enough. Contact addresses and identities are
  owner-reserved: the user confirms the literal before anything is created with it.
- The assumption sweep flags an `unstated-value` item, a reference to an existing value whose
  literal the ledger never states, and asks the user to confirm the literal in a register row.
  The `--procedure` gate accepts the category and fails such an item that a fact line settles.

## [0.130.0] - 2026-10-31

### Added

- An unattended planning run counts an item's stated problem as confirmed when a comment on the item has a line reading exactly `Pre-confirmed: a person confirms this item's problem`, with no setting or label. Before the marker counts, the run checks that the author is a user listed as `kind: human` on the repository's trusted-actor list (matched by account id), that the comment was not posted through an App, that the author has `admin` or `write` permission, that every edit to the comment is the author's, and that the item's body is unedited since. A marker from an agent, an App or any other account, or one inside quoted or fenced text, never counts. The rule is in `context/problem-framing.md` "Pre-confirmed" and `reference/config.md`; two `/planning:plan` evals cover a trusted human's marker and a bot's marker.

### Changed

- `draft-goal-condition` and `plan` offer `/goal` and `/plan` as suggest sentences, `If /<name> is available in your session (<gate basis>), ...`, so the marketplace's native-overlap self-check fails when an offer is deleted or reworded.

### Fixed

- `/planning:interview` no longer lets a session settle an assumption-sweep `decision` item with an
  uncited fact and still pass the gate. Each sweep item is now recorded in the ledger's
  `## Assumption sweep` section with its disposition: a `Q<N>` register row, an `F<N>` fact whose
  basis quotes its source with a file:line or URL, or `deferred: <where>`. A fresh-context check
  confirms each quote before the item counts as settled. `check-open-questions.sh --procedure` now
  fails on an item with no disposition, a `decision` or `person` item settled outside the register,
  an unquoted fact, a non-hedged item whose `Q<N>` is not above the register's last row when that
  sweep ran (each sweep records it as `- sweep <M> | register through Q<N>`), and any unchecked
  `Step <N> exit` box. A skipped exit step is ticked with `SKIPPED: <reason>`.

## [0.129.1] - 2026-10-31

### Fixed

- `/planning:setup` `apply` shows the operator the convention-home offer the settings script
  prints on exit 0, or the refusal printed in its place, and asks whether to add the pointer
  region and the overlay ignore line: a yes re-runs with `--yes`, a no records the decline with
  `--decline`.

- interview: the gather-block record link now points at the gather-block convention doc, at the
  same heading, instead of a file inside source-control's worktree skill.

## [0.129.0] - 2026-10-31

### Added

- `/planning:interview`: a question stores the constraint ids its recommendation was checked against as `checkedAgainst`, set by `add` and `revise`. A newer constraint marks every open and answered question without it `Upstream changed`, the Constraints panel says whether the round's recommendations are current, and the exported ledger row ends `stale:: C<N>`. `check-open-questions.sh` then reports `stale=<n>` and exits 1 until a `revise` naming the constraint or a `reconfirm` clears the row. A question or ledger without the list reads as before. ([#5769](https://github.com/melodic-software/claude-code-plugins/issues/5769))

### Fixed

- The convention-home resolver refuses a pointer that names `.git` or a path inside it, and a
  working-tree home reached through a symlink: both exit 3.

## [0.128.0] - 2026-10-31

### Added

- **interview:** a `readingWindow` setting (default 180, 5 to 600 seconds) sets how long after an event is delivered the 1:1 interview page shows Claude working once no watcher waits. Before, the window was a fixed 180 seconds. The Settings panel shows it as a read-only row ([#8757](https://github.com/melodic-software/claude-code-plugins/issues/8757)).

### Changed

- The interview surface's browser suites are shorter. The journey's data dir sets `readingWindow` to 5, so phase 7 no longer waits out the 180-second window before it checks the Idle pill. `ui_page` moved into its own suite, `surface-page.test.sh`. The `ui_c` phases now run as three suites: `surface-ui-c.test.sh` (phases 1 to 3), `surface-ui-c-listen.test.sh` (4 to 6) and `surface-ui-c-ledger.test.sh` (7 to 10). Every check still runs ([#8757](https://github.com/melodic-software/claude-code-plugins/issues/8757)).

## [0.127.5] - 2026-10-30

### Fixed

- **interview:** a repo-relative path such as `plugins/x.py:10` in a recommendation, a commitment or an alternative on the 1:1 interview page now links to that file at a pinned commit. Set `meta.commit` to a full 40-character SHA beside `meta.repo`, through the `meta` op or `add-round`'s `meta`. `round.py` refuses any other non-empty commit value. Without a commit, paths stay plain text ([#8089](https://github.com/melodic-software/claude-code-plugins/issues/8089)).

## [0.127.4] - 2026-10-30

### Fixed

- `round.sh sync-ledger` and `add-round --sync-ledger` keep each register row's `Q<N>` when the ledger's register ids already have gaps, such as Q1-Q200 then Q500-Q522. They no longer renumber the rows Q1..Qn with the old id moved into a `[Q<old>]` resolution prefix, so records that cite those ids still name the same question. A ledger with no gap, an export with no ledger, and a set holding any id that is not `Q<N>` are numbered as before.

## [0.127.3] - 2026-10-30

### Changed

- `/planning:setup` names `claude plugin configure planning@<marketplace> --values-stdin` as the preferred headless way to change `use_ask_user_question`, and keeps the `claude plugin install --config` rerun as the fallback for a Claude Code release without `plugin configure`, with each route's scope rule and failure signal, per the plugin-reconfiguration convention.

## [0.127.2] - 2026-10-30

### Changed

- audit-answers, design, design-handoff, devils-advocate, plan and prd: the gather-block record link now points at the gather-block convention doc, at the same heading, instead of a file inside source-control's worktree skill.

## [0.127.1] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- `/planning:interview` evals: a new rubric case, `person-deferred-routes-to-questionnaire`, grades that a question owned by another person is deferred with an arbiter tag, no row is resolved on that person's behalf, and the handoff recommends `/planning:questionnaire`. SKILL.md Step 5 already states that routing, and the case passes on the current text, so no instruction was added.

## [0.127.0] - 2026-10-30

### Added

- `/planning:prd` gains a ninth required section, **Quality requirements**, in every tier template ([#8322](https://github.com/melodic-software/claude-code-plugins/issues/8322)). It takes its prompts from `/planning:interview`'s quality-requirement list and asks for a measurable target only where a wrong guess would change the design. A one-pager records only the prompts where the feature moves the product's current bar, a consumer feature covers every prompt it touches, and a B2B-internal PRD covers every prompt. Before, a PRD had no place for performance, reliability or security targets, so they first came up at interview or design time.

### Changed

- Setup reads `docs/conventions/<plugin>.yaml` with the bundled `yaml-subset.mjs` instead of running `yaml-subset.awk`. It accepts and refuses the same files, and parse errors now use `yaml-subset.mjs` wording, for example `line 2: duplicate key "x"` (#10131).

## [0.126.12] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.126.11] - 2026-10-30

### Fixed

- `/planning:interview` recommendations now carry a `Flips if:` line after `Inference:` ([#11190](https://github.com/melodic-software/claude-code-plugins/issues/11190)). It names the condition that would change that recommendation, as a fact the user can confirm. Before, a round's one shared closing probe was the only invitation to name what would change an answer.

## [0.126.10] - 2026-10-30

### Changed

- `/planning:interview` now runs a scope-cut round before it recommends `/planning:wayfind` for an effort plainly too big for its budget. For each capability it asks or applies the Must test (if this is not delivered, is the effort cancelled or worked around?) and recommends a MoSCoW bucket, keeping Must to about 60% of the effort or less. The rest goes to later work, or to wayfind once the fog trigger holds. The rule lives in the interview's `context/composition.md`, with a pointer from `context/routing.md`, and the eval case `interview-scope-cut-moscow` covers it. ([#11192](https://github.com/melodic-software/claude-code-plugins/issues/11192))

## [0.126.9] - 2026-10-30

### Fixed

- `/planning:interview` now ends the Step 3 restatement by asking the user to confirm it or to name the `Q<N>` numbers of the items to change. A yes/no check such as "Sound good?" no longer closes it. When the recap command or the procedure check cannot be run, the restatement still goes out with that gap named, in place of setup questions.

## [0.126.8] - 2026-10-30

### Changed

- `/planning:interview`, `/planning:prd` and `/planning:design` resolve their authoring-formats keys through one shared ladder in `context/authoring-formats.md` instead of three restated copies; no behavior change. New eval cases cover the `ears` path in interview and prd and the `dbml` path in design.

## [0.126.7] - 2026-10-30

### Fixed

- An own answer on the interview page replaces the recommendation, so it no longer carries the recommendation's commitments. Confirm's "Tick these and confirm" list leaves them out, the question's pane labels them "replaced by your own answer", and the Brief names none of them, even one ticked before the own answer. Before, Confirm ticked a commitment the own answer had replaced, and the Brief listed it as confirmed beside a decision that contradicted it. The ledger row still keeps those ticks, so an import restores them.
- `round.sh status` now lists a hedged question's unticked commitments on a `hedged, to confirm:` line, so it names the same commitments as the page's To confirm list.

## [0.126.6] - 2026-10-30

### Changed

- The interview skill's EARS tags and `acceptance_criteria_format` resolution ladder now live in `context/ears.md`, and the acceptance-criteria coverage prompt with its register exemption in `context/coverage-prompt.md`. SKILL.md and the other context files keep a one-sentence pointer at each former site, and SKILL.md still states that the coverage prompt writes no register row and does not bring the register gate into scope.

## [0.126.5] - 2026-10-29

### Changed

- Synced contract copies name their canonical source at `docs/contracts/<name>/`, where the plugin contracts moved from `docs/conventions/<name>/`.

### Fixed

- A Brief exported from the interview page lists the note typed on an Accept, an alternative or a Hedged choice under `### Intent`, beside the user's asks, notes and own answers. Before, that text reached the Brief only inside the row's Constraints line. A Reconfirm that posts the same choice and note again adds no second bullet.

## [0.126.4] - 2026-10-29

### Changed

- The shared interview page shows a recommendation's basis as written, through the page's markdown renderer and folded behind "Why" as the 1:1 page folds it. The page no longer adds a `Basis:` label in front of the field, which already opens with `Checked against:` and carries its own `Basis:` label.

## [0.126.3] - 2026-10-29

### Changed

- The interview's `question-shape.md` now points to SKILL.md's Stance for the basis, withheld and wording rules instead of restating them, and `surface.md`, `lane-page.md` and `lane-shared.md` point to it for the rules every lane shares, keeping only their own lane's rules.
- The surface README's "Differences from the shared page" table adds the page-only decision vocabulary and the two `answerLine` texts, each with its reason.

### Fixed

- **The `--brief` gate fails a page-export Brief that lost its Intent, Decisions or the user's own words** ([#11029](https://github.com/melodic-software/claude-code-plugins/issues/11029)). `scripts/check-open-questions.sh --brief --procedure` used to pass a Brief with `### Intent`, `### Decisions` or every Ask and own-answer line removed. Under `--procedure`, a Brief with a `- Restatement:` stamp now needs `### Intent`. A new `--surface <data_dir>` option exports the Brief from the interview page again and fails (`procedure=fail`) when the Brief lacks a section that export writes, or a line of its Intent. The page lane's wrap-up runs the gate with it.

## [0.126.2] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

### Fixed

- On an unanswered question, the interview page shows "Details: what we know, alternatives" open,
  whatever `moreOpen` value the browser stored. The facts and alternatives a decision rests on are
  in view on first load. If you close Details on a question, it stays closed there until the page
  reloads. An answered question still follows the stored `moreOpen` value.

## [0.126.1] - 2026-10-29

### Changed

- Split the shared page's browser suites into three parts, `tests/ui-a.test.sh`, `tests/ui-b.test.sh` and `tests/ui-c.test.sh`, in place of `tests/ui.test.sh`, so the test planner can put them on separate CI legs. `tests/ui-parts.txt` names each `ui_*.js` suite's part, and `tests/ui-run.sh` runs one part the way `ui.test.sh` ran them all: `UI_JOBS` at a time, slowest first, with `ui_snappy.js` and `ui_telemetry.js` alone at the end of part c. In CI, part c also runs alone on its leg, so other suites' browsers do not slow those two past their timing windows. A suite in no part or in two, or a part with no wrapper, fails every part before it runs anything. `bash tests/ui-run.sh --check` runs only that check.

## [0.126.0] - 2026-10-29

### Added

- A shared interview's named tunnel can run from any machine. Before a machine starts it, `ensure-running` asks `https://<tunnel_hostname>` itself; only Cloudflare's no-connector page (HTTP 530 with error 1033, as an HTML page or the plain text Cloudflare sends a non-browser client) counts as free, and any other answer or a failure to ask runs a quick tunnel and says why on stderr and in the output's `tunnelFallback`, so a second machine does not start a replica that would split the link's guests ([#8607](https://github.com/melodic-software/claude-code-plugins/issues/8607)).
- New `tunnel_api_token_file` option: the path of a Cloudflare API token with "Cloudflare One Connector: cloudflared Write", which cannot touch DNS but can change every tunnel in the account. When it is set, a session refuses the tunnel while another machine's connector is connected, points the tunnel's own hostname rule at its guest port while keeping the rest of the tunnel's configuration, and after starting checks again for a second connector or a rewritten route, so a named session can use any free port instead of 8765. The server's restart of an exited named tunnel goes through the same checks. Both token file options accept a path starting with `~/`.

### Changed

- `setup-apply.mjs` no longer has its own `is a flow map` warning for an object key. The YAML parser already refuses a flow mapping with a parse error, so that warning never printed (#10130).

- The interview page's header eyebrow line, rail group headings, Activity headings, section headings in the detail and summary views, Why and Details tabs, and Source text toggle now use 13px sans in place of the small uppercase mono style. Legends, panel titles and table headers already use 13px sans (#10211).

- A named tunnel whose token file is missing, empty or readable by others now falls back to a quick tunnel and says why, instead of refusing to start, so the options can be set on every machine before each one holds its files. A hostname that is not a DNS name still refuses, and a session whose named tunnel already runs keeps it and warns.
- The shared README's setup names the account API token permission "Cloudflare One Connector: cloudflared", which replaces "Cloudflare Tunnel" there.

- The interview surface's browser suites (`surface.test.sh`, `surface-ui-c.test.sh` and `surface-journey.test.sh`) now print each graded phase's wall seconds on its result line, as in `ui_journey.3: 12 checks in 14s`, so a CI log shows which page scripts cost a suite its time ([#8757](https://github.com/melodic-software/claude-code-plugins/issues/8757)).

## [0.125.0] - 2026-10-29

### Changed

- Both interview pages now render markdown through one renderer in `question-shape.js`, which builds elements and text nodes only. It reads the union of the two pages' dialects. Blocks are paragraphs, `#` headings, bullet and numbered lists, and `>` quotes. Inline it renders code, bold, emphasis, `[text](url)` and bare http(s) links, and `owner/repo#N`. When the session names a repository it also links `#N`, and with a commit, repository paths. Each page adds its own plain-text runs to that: the shared page its @mention chips, the 1:1 page its question-id chips and glossary terms. The shared page now renders headings, quotes, emphasis, markdown links and `owner/repo#N`, and the 1:1 page now renders bare links and keeps a paragraph's line breaks. The page-local `md`/`inline` (1:1 page) and `rich`/`inline`/`links` (shared page) builders are gone (#10210).

## [0.124.1] - 2026-10-29

### Changed

- Synced the shared `yaml-subset.awk` parser, which now refuses what `yaml-subset.mjs` refuses: a key repeated in one mapping (before, only under `-v STRICT=1`), an unknown backslash escape in a double-quoted string, a nested flow sequence such as `a: [[1, 2]]`, a `%` directive line (before, skipped), and a sequence-item map whose later keys sit more than two columns past the dash. A config file holding one of these is now a parse error, so `setup-apply --check` names a key set twice as `duplicate key` at its second line, and apply refuses the file.

- The 1:1 interview page's README lists where its question screen, answer note, keys and phone pin still differ from the shared page, each with its reason. Its deferred list gains two open items: the shared page's question screen on the 1:1 page, and the visual-viewport pin above 820 px for a phone held landscape.

### Fixed

- On a phone, the 1:1 interview page's text fields use 16 px text, as the shared page's do, so iOS Safari no longer zooms in when the note box or another field gets focus.

## [0.124.0] - 2026-10-29

### Added

- **`/planning:draft-goal-condition` gives a condition that waits on the user a way to end.** When the intent has a step only the user can decide (a choice, a waiver, an approval, a change of plan), Step 2 ends the condition with an OR exit that names those items: each one still unmet is recorded in a named file as waiting on the user, with the exact reply or command they must give, and the file's contents are shown in the conversation. Step 2 also refuses, or rewrites with the user's agreement, a draft whose only end state needs a decision the user may make the other way, names an identifier the user can replace (a pull request number, an artifact or document URL), or fixes an order of work the user may reorder or defer.

## [0.123.1] - 2026-10-29

### Added

- Three behavior-present eval cases, `disconnected-scan-before-new-work-behavior-present`, `observed-fact-evidence-bar-behavior-present` and `unilateral-decision-not-folded-behavior-present`, each its original case with the heuristic stated in the prompt and run with `--ablation none`, so a heuristic case discriminates when its variant passes the target grader and the original fails it. ([#10184](https://github.com/melodic-software/claude-code-plugins/issues/10184))

### Fixed

- The `unilateral-decision-not-folded` eval case now has a `scaffold.sh` that seeds a small webhook sender with a logger module, so its runs no longer find an empty repository and stop before planning.

## [0.123.0] - 2026-10-29

### Added

- **The shared interview lane tells Claude how to add live prototypes.** The ops table lists `add-live`, the prototype question text covers a variant's `live: {id, path}` link, and a prototype routes to `/prototype:explore-directions`, whose manifest the lane applies as screenshots, HTML snapshots and live builds, then asks as a question in the next round. A live link reaches guests only after the owner's Approve, and `add-live` is refused `live-off` while the live tier is off.

### Changed

- **`supersede` and `resolve` read their text from a file.** `supersede --proposes TEXT` is now `--proposes-file P`, and `resolve reconfirm --note TEXT` is now `--note-file N`. Neither command accepts an abbreviated option, so an old `--proposes` or `--note` is rejected instead of being read as a file name.

### Removed

- **`round.py` takes no page text on its command line.** The `reply`, `revise`, `note-reply`, `record-terminal`, `archive`, `reconfirm` and `group` commands are gone; each is an `apply` op, and calling one of the old commands is refused with a pointer to `round.sh --dir DATA_DIR apply --file OPS`. `add` reads the question only from `--file` and drops its text flags (`--short`, `--title`, `--rec`, `--facts`, `--basis`, `--waits-on`, `--commit`, `--alt`); `--id`, `--group`, `--stage`, `--round`, `--depends`, `--follow-up-of`, `--supersedes` and `--waiting` still override its fields.

## [0.122.0] - 2026-10-28

### Added

- The interview page's restatement box shows `N of M answers accepted as recommended` before the Confirm. When every answer took the recommendation, it offers "Have agents check these answers", which sends one `accept-audit` event for the accepted questions.
- The restatement box lists the unticked commitments of accepted and own answers. A "Tick these and confirm" button beside Confirm ticks each one, then confirms the understanding. Plain Confirm still ticks nothing.

## [0.121.0] - 2026-10-28

### Added

- **The interview assumption sweep reports coined names.** A new `coined-term` category catches a name, label or abbreviation the session coined in a recommendation, a `Commits you to:` part or a composed artifact (one the user did not introduce, nothing existing uses, and the session-shorthand glossary lacks), even after the user accepted the answer that carried it. Each becomes a register row asking the user to accept or rename the term, recommending the closest name the user already uses; a rename carries into the draft and the rows that hold the term. The sweep sub-agent is now handed the glossary, the project's domain-vocabulary file and the user's own names for things ([#8314](https://github.com/melodic-software/claude-code-plugins/issues/8314)).
- **A question that coins a name records it at ask-time.** Its glossary line is written in the same step as its register row, and the name is defined in the question (`context/loop.md` "Session-shorthand glossary").
- Eval case `sweep-flags-coined-term-after-accept-all`: a recommendation coins a role name that overlaps the user's existing role, the user answers "accept all", and the sweep must still return a `coined-term` item.

### Fixed

- `/planning:interview` reads a `userConfig` value that arrives as its unexpanded `${user_config.KEY}` token as that key's own default, never as off. A shared session with `shared_session_open_browser` never saved now opens the owner's page in the browser, as the default `true` says.

## [0.120.0] - 2026-10-28

### Added

- `export-brief` writes an `### Intent` section above the Brief's `### Goal`. It opens with the user's goal paragraph from the restatement's new `intent` section, or `none stated`. It then lists the text of each `ask`, `note` and `own` event word for word, in event order and under its `Q<N>`, and leaves out undone and withdrawn events and the note that gave the goal paragraph. An answered row that took the recommendation gets a `why:` line from its question's `basis` under its Constraints entry.
- The interview asks for the goal in the user's own words before the confirmation restate and sends it as `intent`, which the restatement box shows. The terminal Brief template carries the same `### Intent` section, and `/planning:plan` reads it first.

## [0.119.1] - 2026-10-28

### Fixed

- `/planning:interview` continuation wording: the `me`-mode persistence lines now recommend routing the next step rather than routing it, name Step 5's fallback when session-flow is absent, drop a stale cross-reference to a removed handoff-and-clear step, and give the context-window docs link in `context/loop.md` a Pointer / As of / Recheck trigger record.

## [0.119.0] - 2026-10-28

### Changed

- `/planning:interview` no longer accepts a bare `judgment` basis for a recommendation. Every recommendation now lists each fact it rests on with its source (a `file:line`, a URL fetched this session, a session-transcript finding, or tool output) and one `Inference:` line on why those facts lead to this answer for this user. A question with no fact to cite is researched first, or asked with a `Withheld:` line naming the evidence that would settle it. The page surface's `basis` field carries the same evidence list. The shared `context/recommendation-basis.md` contract is unchanged.

## [0.118.3] - 2026-10-28

### Fixed

- The surface-ui-c browser suite no longer flakes on loaded runners: its checks wait on what the
  page or the page server shows instead of fixed pauses. Picking a question retries until the card
  holds the selection, even when a re-render collapses its group mid-click; saves wait until the
  server records the event; phases 1 and 2 wait for the page to show an external answer, revise or
  Accept all result before checking it; and phase 6 checks Live only once the server counts the
  waiter, and the released state only once the server reports reading with no lease and no waiter.
  A server test covers the state frame a waiter arriving or leaving pushes while the lease is held.

## [0.118.2] - 2026-10-28

### Fixed

- **`round.sh record-terminal` refuses a decision on a superseded or archived question** ([#10472](https://github.com/melodic-software/claude-code-plugins/issues/10472)). On a superseded question it exits non-zero with `refused: <id> is superseded; answer <id> instead`, naming the end of the `supersededBy` chain as the page server's 409 does. On an archived question it exits with `refused: <id> is archived`. Before, the decision was written and then counted nowhere, because `status` and `export-ledger` read the question as withdrawn. The interview skill's surface contract documents the refusal beside the server's 409.

## [0.118.1] - 2026-10-28

### Fixed

- A browser merged into the owner no longer joins again as a new person when one of its requests was already in flight when the merge happened. That request now gets 401 `merged-into-owner` as well, instead of `unknown-session`, so the page shows the open-your-owner-link notice. Before, the race failed `ui_merge.js` on main now and then.

## [0.118.0] - 2026-10-28

### Added

- `round.sh add`, `add-round` (and its `--check`), `apply` and `revise` warn, naming the question, on a `facts` field that holds more than its `Checked against:` line yet carries no link, `file:line` or `judgment` label, so a claim a question rests on cannot reach the user unchecked. It warns and never refuses, beside the existing basis-label and bare-file warnings.
- `export-ledger --recap --changed --ledger L` lists only the rows whose status, question or answer changed since the last saved recap, then one `Unchanged since the last recap (N): <count> <status>, ...` line for the rest. It lists every row when no recap has been saved yet.

### Changed

- `round.sh export-ledger --recap --ledger L` reads the ledger alone when `--dir` is absent or names no directory, so the terminal lane, which has no page data, runs the same recap command; read alone, a ledger without exactly one open-question register is refused. Each recap that fits the restate cap saves its rows beside the ledger in `<L stem>.last-recap.json`, which every later recap overwrites.
- `interview` Step 3 generates the confirmation recap with that command and pastes it verbatim, with no paraphrase and no HTML or collapsible block, and adds `--changed` after the first confirmation. The page lane's `restate` keeps the full recap, because the Brief's Decisions section is read from it.

## [0.117.3] - 2026-10-28

### Changed

- `/planning:draft-goal-condition` gains a `## Next` section: `/implementation:implement` when an approved plan runs in this session under the armed goal, `/session-flow:continue-in-background` when the run goes on while the person is away, `/work-items:decompose` when the lever routed to multi-window work, and `/planning:interview` when the intent was too vague to draft.
- The planning skills' `## Next` sections name only the next step. `/planning:questionnaire` leaves `/planning:interview`'s and `/planning:prd`'s `## Next`, since it runs beside the next step; prd's hand-off now says so, in the interview's words. `/naming:name-it-better` and `/architecture:record-decision` leave `/planning:design`'s `## Next` for its relationship table, marked **During.** `/architecture:record-decision` also leaves `/planning:design-handoff`'s `## Next`: its hand-off already offers the ADR and now says the offer runs beside the next step.
- Each `## Next` bullet names one skill: `/planning:prd`'s splits its combined bullet, `/planning:wayfind`'s gives each map destination its own bullet and drops the general `/session-flow:workflow` fallback to stay within four, and `/planning:setup`'s line drops its backticks to match its siblings. `/planning:brainstorm` routes to `/planning:design` only once the contract is locked, in line with `/session-flow:workflow`'s stage order.

## [0.117.2] - 2026-10-27

### Fixed

- Shared interview: `share.sh stop` and `restart` now ask the server to shut down through its control listener before ending it, so the server writes the usage summaries it holds on every OS. On Windows the stop used to end the process at once, losing every held summary; a one-on-one session there recorded no usage counts at all. A server that refuses or does not exit within 15 seconds is still force-ended.

## [0.117.1] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.117.0] - 2026-10-27

### Added

- **Interview page: a re-issued question keeps its history across supersede chains (G6).** The server derives `supersedesChain` on a question that supersedes another, listing every earlier question of the chain, first asked first, with its round and, when set, its stage. It is never written to `questions.json`. The detail pane shows the whole chain, for example `Asked as Q5 in round 2, then Q35 in round 4`, where it used to link only the question it replaced.
- **`add`, `add-round` and `apply` warn on a one-for-one mass supersede.** A write that supersedes three or more questions one for one names up to five of the pairs and points to `revise`, which keeps a question's id, thread and answer.

### Changed

- **The carried-rounds count starts from the chain's first question.** The `asked N rounds ago, unanswered` chip and the "Still open from earlier rounds" section count from the round the question was first asked in its stage. Before, a question re-issued in round 5 counted as new in round 5.
- **"Still open from earlier rounds" is pinned in every view, not only Rounds.** Groups and Tree pin a copy at the top of the rail and keep each question in its group or its place in the tree.
- **`archive` clears any hold on the questions it archives.** It removes `waiting`, `waitsOn`, `waitingBy` and `waitingSince` and adds a `No longer ...` history line, as `wait` with `clear` does. An archived question no longer carries a `waiting` hold.

### Fixed

- In the shared session page's chat on a phone, a reader at the newest message stays there as the on-screen keyboard opens, while typing and when a message arrives, instead of the list falling behind when the keyboard's steps arrive faster than the page draws.

- Interview surface: the header now turns Live as soon as a watcher starts waiting, and leaves Live when the wait ends, even within 10 seconds of the previous wait. Before, the open page heard of a new wait only when some other change came along, so it could read Claude is working while a watcher was waiting.

## [0.116.0] - 2026-10-27

### Added

- **`interview` page surface:** a `tldr` restate section, shown first on the page as `Scope (TLDR)`, so the user confirms scope before the export. `export-brief` writes its bullets at the head of the Brief's `### TLDR`, ahead of the counts and the stamp, and `restate` refuses a `tldr` line opening `Restatement:` or `Page title:`, the labels the `--brief` gate reads. A `tldr` over five lines warns ([#6051](https://github.com/melodic-software/claude-code-plugins/issues/6051)).

### Fixed

- **`interview` page surface:** `export-brief` no longer lists each confirmed commitment under `### Captured assumptions` as `confirmed on Q<N>; revisit if Q<N> changes`. `/planning:plan` turned each of those lines into an assumption to revisit, but a confirmed commitment is a decision. It already sits on its decision's line, and a decision still open on unticked commitments now lists its ticked ones on a TLDR line, `- Q<N> confirmed so far: <commitments>`. Captured assumptions now holds unconfirmed commitments as named risks, plus each `needsAnswer` Notes line no user note answered, as `- asked in Notes, not answered: <text>`. That line is how an unanswered acceptance-criteria coverage prompt reaches the Brief ([#6051](https://github.com/melodic-software/claude-code-plugins/issues/6051)).
- **`interview` page surface:** `restate` refuses an `acceptance` line that asks the user something: a question mark, "tell me", "please confirm", or a line opening on say or choose. Before this, a question such as the coverage prompt could be exported and confirmed as a criterion ([#6051](https://github.com/melodic-software/claude-code-plugins/issues/6051)).
- **`interview` page surface:** `round.py` warns on `add`, `add-round`, `apply` and `revise` when a recommendation with no commitments points at a table, visual, diagram, chart or figure while the file holds a visual or the question's `facts` hold a markdown table. The Brief exports only the recommendation and its commitments, so criteria kept only in a visual never reached the planner ([#6051](https://github.com/melodic-software/claude-code-plugins/issues/6051)).

## [0.115.1] - 2026-10-27

### Fixed

- `/planning:interview`: the page lane's `user_config` substitution record no longer claims that an unset key with a `default` substitutes that default. The manifest reference does not say so, and our own probe (the `/harness-ops:plugins` record "`userConfig`: an unset key renders the literal placeholder") found the token stays literal. The record now treats a token the lane table shows literal as unset, whatever the key's saved state. It names each key's fallback (`surface` to `terminal`, emoji markers to off), points at that probe, and rechecks when a fresh-session probe records whether a saved boolean substitutes (`skills/interview/context/lane-page.md`).

## [0.115.0] - 2026-10-27

### Changed

- The Brief is the spec, and each planning value has one owner. `/planning:interview`'s Brief template owns the Goal, the acceptance criteria and the deferred questions. `/planning:plan` writes no Goal of its own under `## Plan` and points at the Brief's. A minimal Brief written by plan now includes `### Acceptance criteria`. A plan with no Brief puts a one-line `Goal:` under its `No Brief: <reason>` line instead.
- `/planning:plan`'s Test strategy is the one place test boundaries are decided. `/planning:design`'s Test-seam posture thread sketches candidates for it and no longer asks the user to confirm them separately.
- PLAN.md has one `## Execution shape` section. It holds the routing table, the scope-fencing tables and the sequential fallback, so the `### Execution shape` subsection under `## Handoff to implementation` is gone. The `## Open questions` section is also gone: a question the plan raises is a Step 1 Open Decision, and a deferred question stays in the Brief's `### Deferred questions`, and Step 5 asks for a reply to each one still open as `USER-RESERVED`. Step 4.6 tags decisions in `## Execution shape` too. `/planning:design-handoff` sends uncovered dimensions to those Step 1 Open Decisions.

### Fixed

- The interview page no longer takes a decision on an archived or superseded question: its Decide
  choices, Save and Reopen are disabled, Ask, Rephrase and Research this still work, and a primary
  `Go to <id>` button opens the end of its `supersededBy` chain. The page server answers such a
  decision 409 `{"error": "superseded", "by": "<id>"}`, or `{"error": "archived"}`, and
  accept-audit leaves a superseded question out.
- An answer recorded before its question was superseded no longer counts as answered and live in
  the page meter or `round.sh status`: both now read `supersededBy` before the decision, as
  `export-ledger` already did, so they agree with the exported `withdrawn` row.

## [0.114.1] - 2026-10-27

### Fixed

- Shared sessions: in the chat that covers the page (below 1100 px wide), a pop-up now moves with the typing line when the message box grows, empties after a send, or the reply bar or a list of attached files opens. Before, it kept the place it was given when it showed, so a box grown to several lines could slide under it.

### Security

- Shared `setup-apply.mjs` synced: it runs `git`, `bash`, `awk` and `diff` from the library's own directory and names the repository to `git` with `-C`, so on Windows, where Node looks for a bare command in the working directory before `PATH`, a same-named `.exe` or `.com` committed to the repository is never run. Without `--root` it still resolves the repository it is run from.
- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.114.0] - 2026-10-27

### Added

- **`/planning:interview` checks each draft round against earlier answers before it is shown.** Every round after the first gets a pre-round contradiction pass: a fresh-context sub-agent runs only the assumption sweep's contradiction category over the draft round, the answered register rows and the confirmed constraints, and each conflict is fixed in the draft (a revised recommendation, or one question naming both sides) before the round is asked inline or posted with `add-round`. `context/assumption-sweep.md` "Pre-round contradiction pass" holds the rule, with an eval case.
- **Sweep rounds are labeled on the page.** `add-round` takes `meta.kind: "sweep"`, stored on the round's `rounds` entry rather than in meta, and the page labels that round `Sweep: reconciling earlier answers`. A question's new `reconciles` list names the earlier questions whose answers it reconciles, and the page shows each one's decision beside the question. `add-round` refuses an unknown `kind`, a `kind` on a round with no questions, and a `reconciles` id that is not in the register, naming it.

## [0.113.1] - 2026-10-27

### Fixed

- Shared sessions: a tab hidden, or set Away by hand, while a plain heartbeat was waiting out its one-second gap now sends its Away beat at once. Before, that beat waited for the gap's timer, which a throttled or frozen background tab may run only a minute later, so the person showed Active until then.

## [0.113.0] - 2026-10-27

### Added

- The interview page server records the plugin version and a hash of its own source at start, and `/api/state` reports them as `pluginVersion` and `sourceHash`. The page compares them with the build stamped into it when served and, when its server is older, shows "This page's server is older than the page. Run ensure-running to restart."
- `round.sh ensure-running` restarts a running page server whose recorded plugin version or source hash differs from the installed plugin's, on its port and with its user settings file, posting no finish, and says so on stderr. The shared session's `share.sh ensure-running` and the view bridge's `ensure-running` restart such a server the same way.
- `watch.sh` prints a `note:` line on stderr before it polls when the server's recorded plugin version differs from the installed one.

## [0.112.1] - 2026-10-26

### Fixed

- The session bridge now writes the data-framing `note` ahead of `events` in each `/api/wait` answer and each channel relay `events` line. A model reading the line top to bottom now meets the instruction to treat page text as data before it meets the page text.

## [0.112.0] - 2026-10-26

### Added

- **`repin.sh` re-pins several `interview-defenses.test.sh` digests in one call.** `tests/repin.sh [--test-file <path>] <pin-label>... <reason>` takes any number of labels before the one reason, resolves every label before it writes, and refuses the whole call, leaving the file unchanged, when any label matches no pin, more than one, or a pin an earlier label already named (exit 3) or names a pin whose digest already matches (exit 4). It prints one `<label>: <old> -> <new>` line per pin, reruns the suite once and ends `PASS` or `FAIL`. Pins that share a stale literal each take the digest from their own failure line.

## [0.111.1] - 2026-10-26

### Fixed

- `check-open-questions.sh` no longer grades a register clean while question rows sit below a sub-heading inside it. Any unfenced `- Q<N> |` row outside the `## Open-question register` section now makes the ledger ungradeable (exit 2), and stderr names each such row's line. Rows inside a fenced block are still documentation. The `/planning:interview` ledger template now says to keep live rows above any heading in the register.

## [0.111.0] - 2026-10-26

### Added

- `check-plan-outcome.sh` grades a new `criteria` criterion: each acceptance criterion id (`AC1:`) must be named on some phase's `**Satisfies:**` line. It fails an unmapped id (`unmapped=`), an id no criterion defines (`unknown=`), a criterion without an id beside ones with ids, and an id used twice. A plan whose criteria carry no id passes with a warning.

### Changed

- `/planning:interview` writes each Brief acceptance criterion with an id, `- AC<n>: <criterion>`, with an EARS tag after the id under the `ears` format.
- `/planning:plan` numbers any Brief criteria that lack ids, gives a criterion it adds the next id, and has each phase name the ids it satisfies; its outcome gate maps them by script instead of by reading.

## [0.110.0] - 2026-10-26

### Added

- `/planning:plan` publishes an approved plan at a reader depth: `step-by-step` (default, the whole PLAN.md), `standard` (the `## Brief`, the `## Design` section and a phase outline) or `guardrails` (the `## Brief` and the `## Design` section). The depth comes from a `--reader <depth>` argument, else the depth the plan recorded at its first publish, else the new `plan_reader` key in `docs/conventions/planning.yaml` or the plugin's user config, else `step-by-step`. A reduced depth renders a derived `PLAN.<depth>.md` that keeps the `Approval:` line and goes to `/work-items:track publish-plan` and the pull request paste; PLAN.md stays whole.
- PLAN.md's `### Conventions followed` carries a `Net new:` line and a `Challenges a pattern:` line, which `/planning:design-handoff` fills.

## [0.109.1] - 2026-10-26

### Fixed

- The interview page's question pane fixes several layout and accessibility papercuts ([#7970](https://github.com/melodic-software/claude-code-plugins/issues/7970)). The recommendation's full text shows once, in the Decide list's Rec row, which now keeps its code, links and emphasis, and the Thread no longer opens with a `Claude asked` line that repeated the question. The header names a group only when it differs from the stage. Why and Details toggle side by side, so opening one never moves the other. The side panels open pinned beside the question on a screen 1200 px or wider until you choose, a stored Pin choice still wins, and Esc still closes a panel only that default pinned. The Pin control reads `Pin beside`. `Finish: export and end the session` is a secondary control while anything is outstanding and the primary one at zero, enabled either way. The dialog's second button has a name before it shows. The light theme's faint label color is darker (`#5f6a7c`, at least 4.57:1 on every light background). A wide Decide pane shows its rows in two columns, and on a short screen the question gives the answer area more room, down to 41% of the pane, so the whole list fits unscrolled at 1568x744.

## [0.109.0] - 2026-10-26

### Added

- The shared interview page gives the owner a Host Health panel, listed in Help and More, which no one else sees ([#9974](https://github.com/melodic-software/claude-code-plugins/issues/9974)). It shows what `share.sh logs --summary` reports for the whole kept log, in the same sections: top errors, refusals, network failures, action latency and rollbacks, reconnect gaps, layout anomalies, INP and LCP, and feature use, rage taps and dead taps by control. It loads when the panel opens and again on Refresh. The panel reads the new owner-only `GET /api/owner/health`, which answers `{summary, sections}`. `logs --summary` now prints its last line, about repeats whose first entry has left the log, after a blank line like the other sections.

## [0.108.0] - 2026-10-26

### Added

- The interview surface has a `propose` op for a new question an Ask opens: `id`, `title`, `short`, optional `group` and `fromSeq` (the Ask it answers). The question is `proposed` until the user answers it: the page shows a Needs-you card, `Claude proposes adding: <title>`, with Accept, Edit and Not this and no Decide list, which post a `proposal` event (`accept`, `edit` with the user's wording, or `decline`). The server derives the question `open` after an accept or edit and `archived` after a decline, and refuses a decision on it before then, and an accept until Claude writes its recommendation. The exports write no row for it until the user accepts or edits it (a declined one exports as a withdrawn row), `status` lists it apart from the live count, and a recommendation, alternatives, commitments or a terminal answer on it are refused until then.
- The interview skill's surface guide says a reply to an Ask that opens new scope carries an `Understood as:` readback naming the proposed ids, and a question an Ask opens goes through `propose` before it gets a recommendation.

## [0.107.1] - 2026-10-26

### Fixed

- `/planning:interview`: `round.sh export-brief` stamps every page export. With no restatement the TLDR reads `- Restatement: UNCONFIRMED (no restatement posted)`, and every export adds a `- Page title:` line. `check-open-questions.sh --brief` fails that stamp (`brief=unconfirmed`). It also fails a stamped export whose Goal is still the page title, or whose only criterion is `none recorded in the interview surface`, while any question is answered (`brief=placeholder`). Before, such a Brief passed the gate clean. A hand-written Brief with no `Restatement:` line still passes.

## [0.107.0] - 2026-10-26

### Added

- **A changed or reopened interview answer reaches every direct dependent.** When a counted decision changes value (another decision, alternative key or answer text, or an accept of a revised recommendation) or is reopened, each direct dependent that holds a decision goes `stale` and each one without goes to the new `upstream-changed` state, with `changedBy` naming the changed questions. Re-answering a stale question with a different value marks its own dependents the same way, one hop per change; the automatic transitive cascade stays parked ([#9714](https://github.com/melodic-software/claude-code-plugins/issues/9714)).
- **An `upstream-changed` question waits on Claude.** Under `frontierLock` `confirm` or `hard` the page keeps its Save locked and marks it `Upstream changed, not handled yet` on its rail card and detail pane, and the server answers its decisions 409 `upstream-changed`; accept-all leaves it out in every mode. The new `reconfirm` op (`round.sh reconfirm <id> --why ...`) clears it when the question stands as asked, and a `revise` of the question clears it too. `round.sh status` lists each one on an `upstream changed:` line (`upstreamChanged` in `--json`).

### Changed

- Answering an interview question again with the same value no longer marks its decided dependents stale.

- **`interview-defenses.test.sh` digest re-pins no longer need a person.** Any session, a lane included, may re-pin a digest after reading the diff of the guarded text: `tests/repin.sh <pin-label> <reason>` runs with no terminal and no y/N prompt, rewrites the one sha256 literal, adds the reason above the pin, and prints `<label>: <old> -> <new>` for the commit message. The suite's failure messages and header drop the attended-only rule; the commit carries old -> new and why the defense holds, and the PR review judges it.

## [0.106.1] - 2026-10-26

### Fixed

- The interview page no longer shows an answered question as needing you after a `revise` that changed only its title or short: the question stays off Show: Review and wears no `Revised after your answer` chip, matching `round.sh status`, which counts it closed. A revise history line now lists the fields it changed in `changed`.

## [0.106.0] - 2026-10-25

### Added

- The interview page labels a question imported from a superseded-by-plan ledger row: "`/planning:plan` changed your answer. Was: X. Plan proposes: Y. Reconfirm the proposal or keep yours." shows until the user answers, with the Rec button recording `accept` and the `(was)` button the `was` alternative. A data dir without `meta.seededFrom` shows no banner ([#9722](https://github.com/melodic-software/claude-code-plugins/issues/9722)).

## [0.105.0] - 2026-10-25

### Added

- `round.sh export-brief --into <PLAN.md>`, in place of `--out`, replaces only PLAN.md's `## Brief` section, from its heading to the next `#` or `##` heading outside a fenced block, and keeps every other byte of the file, its line endings included ([#9912](https://github.com/melodic-software/claude-code-plugins/issues/9912)). Text between `## Brief` and its first subheading, such as a start-fresh scope-change note, stays as written, and fenced blocks are read as `check-open-questions.sh` reads them. A PLAN.md that does not exist yet gets the whole export; one with no `## Brief` heading, more than one, or a fenced block that never closes is refused unchanged. The interview's wrap-up (`context/surface.md` step 2) uses it in place of merging the export by hand.

### Fixed

- `interview` (SKILL.md Steps 3 and 4, `context/loop.md`, `context/surface.md`) no longer implies the `--brief` gate catches a Brief edited after a Confirm: the gate reads only the `Restatement:` stamp, so the docs now say it cannot see such an edit and that the edit still needs a new `restate`, a fresh Confirm and another export.

## [0.104.0] - 2026-10-25

### Added

- `scripts/check-plan-citations.sh` fails a PLAN.md whose `path:line` citation (a path from the repository root, then a line, a `start-end` range or a comma list of them) names a file, or a line, that does not exist at a named commit (default `HEAD`). It prints one `citation=` line per failure with its reason (`missing-path`, `not-a-file`, `line-zero`, `reversed` or `past-end`) and the full commit it checked at ([#10037](https://github.com/melodic-software/claude-code-plugins/issues/10037)). Citations inside code fences and on a line marked `<!-- citation-example -->` are skipped, and a fence left open exits 2. `/planning:plan`'s Step 4.7 outcome gate runs it, and the PLAN.md template carries a `Citations checked at:` line for the commit it printed.

### Fixed

- The shared interview lane says what to do when the watcher exits 4 after its run of empty waits: re-arm it with the command it prints while the session is still open.

## [0.103.1] - 2026-10-25

### Fixed

- Harden the session bridge: the watcher exits after 40 consecutive empty waits (exit 4) so an orphaned watcher no longer keeps the server alive, the view bridge gates the wait and lease-release endpoints with a watcher-only token that the page never receives, and U+2028 and U+2029 are escaped in output lines. The README now states the single-user-workstation limit.

## [0.103.0] - 2026-10-25

### Added

- Each interview round opens with a restate ([#9716](https://github.com/melodic-software/claude-code-plugins/issues/9716), gap G7): `add-round` with questions takes `restate` (`text` of at most 3 sentences, plus `decided` and `open` question id lists) and refuses a round without it, as R1 refuses a question without `commits`. It is stored per round in `rounds`, the page pins it as a card above the round's first question, and Activity gets a "Needs you" entry. A data dir without `rounds` still loads, renders and exports (`plugins/planning/surface/round.py`, `index.html`, `schema/`, `skills/interview/context/surface.md`).

## [0.102.1] - 2026-10-25

### Fixed

- `round.sh export-brief` no longer writes a decision twice or exports a replaced one ([#9901](https://github.com/melodic-software/claude-code-plugins/issues/9901)). An answered row gets no Constraints line of its own when a line of the confirmed restatement's constraints or decisions recap names its `Q<N>` and holds its whole current answer; a recap line cut short, or taken before the answer changed, keeps the row's own line. A row a newer question superseded stays in the ledger and is no longer exported to Out-of-scope, which `/planning:plan` treats as approved, nor its commitments to Captured assumptions. The decisions line the replacing row leads ends `; replaces Q<N>`.

## [0.102.0] - 2026-10-25

### Added

- The interview page shows drift between the ledger and the page while the interview runs ([#9719](https://github.com/melodic-software/claude-code-plugins/issues/9719)). `round.sh ledger-check [--ledger L]` compares the page with the ledger `import-ledger` seeded it from, as `export-ledger --diff` does, writes `meta.ledgerSync` (`{rev, rows}`) and adds an Activity Log line naming the first difference when the rows that disagree change; `wake.sh` runs it after each `apply` (`AFTER_APPLY=ledger-check` in `surface/session-bridge.conf`). The header reads `Ledger: N rows out of sync` or `Ledger in sync, rev N` and shows nothing for a data dir without the field. An accepted row with unticked commitments reads `Accepted, N to confirm` on the rail and the question's chip, and the meter's to-confirm count names each such row. `context/surface.md` and `surface/README.md` document the command, the field and the conf key.

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

### Fixed

- The `/planning:interview` page header no longer reads `Idle` for up to 30 seconds while an event waits and no watcher is waiting or holding the lease. It now names the waiting question or event at once, as in `Not listening for Q3: type next` (or `Not listening for Q3: approve any prompt in the terminal, or type next` while no watcher has ever polled). A delivery left unhandled for ten minutes is named the same way. The question chips and the receipt line keep their 30-second grace ([#8170](https://github.com/melodic-software/claude-code-plugins/issues/8170)).

- The session bridge now reports why its page server failed to start: `ensure-running` keeps the server's stderr in `.<name>-server.log` in the data dir, prints its last lines and exits non-zero.
- `stop` ends the watcher whose command line names the full data-dir path, not one that shares the data dir's last path component, so it no longer stops another topic's watcher.

## [0.101.1] - 2026-10-25

### Fixed

- **`interview` surface:** `export-brief` no longer drops three sections of a confirmed restatement. Its `decisions` recap becomes a `### Decisions` section, and its `deferred` and `planningOwned` bullets join `### Deferred questions` after the register's retired rows, tagged **arbiter: /planning:plan**, or **arbiter: USER-RESERVED** when a bullet leads with a user-reserved row's `Q<N>` or says USER-RESERVED, so `/planning:plan` sees them ([#9895](https://github.com/melodic-software/claude-code-plugins/issues/9895)).

## [0.101.0] - 2026-10-25

### Added

- The interview page shows the session shorthand glossary. A `glossary` op records a coined term and its definition (`clear` removes one), a Terms panel lists them, and each defined term in question text shows its definition on hover. A data dir without `glossary` loads, renders and exports as before.

## [0.100.0] - 2026-10-24

### Added

- **`interview` surface:** a `constraint` op records a constraint on the page's own ledger, and the page header lists them under "Constraints (N)". `export-brief` takes Constraints from a confirmed restatement; with none it lists the page's constraints and the `--ledger` file's `## Constraint ledger` rows, instead of printing "none recorded".

- **The interview page gates a decision ahead of an open prerequisite (`frontierLock`).** Under the default, `confirm`, saving a decision on a question whose `dependsOn` names a question still open asks first ("Q100 depends on Q22, which is still open.", with Go to Q22 and Answer anyway). Answer anyway stores `outOfOrder` on the event, and the prerequisite's first decision marks the question stale for review. The rail shows a padlock `Locked` chip in place of `Blocked`. `hard` disables Save and the server refuses such a decision with 409 `blocked`, naming the open ids in `waitsOn`; `off` keeps the earlier behavior. Ask, Rephrase and Research this stay enabled in every mode ([#9709](https://github.com/melodic-software/claude-code-plugins/issues/9709)).
- **`round.sh add` and `add-round` expect declared dependencies.** A question that omits `dependsOn` (`[]`, or `add --depends none`, declares it independent), or names a question still open in its own round, gets a warning naming it; the `requireDepends` setting turns both into refusals. The page protocol now requires every posted question to declare `dependsOn`, so the lock has prerequisites to act on.

### Fixed

- Escape on the interview page's "Accept current recommendation anyway?" and "Wrap up with N items outstanding?" dialogs cancels; before, it confirmed whenever the page's previous dialog had been confirmed.
- The server's accept-all check (`accept-audit`) leaves out a question whose prerequisite is held or has only a decision a user hold set aside, as the page already did; before, a hand-built request could accept it.

## [0.99.1] - 2026-10-24

### Fixed

- `round.sh status` counts the live questions the page meter counts. Each group line now reads `N of M live answered; K archived` instead of counting archived questions as closed, and an accepted row with an unticked commitment gets its own `accepted, to confirm:` line. `status --json` gains `live`, `answered` and `toConfirm` per group; `closed` is unchanged.

## [0.99.0] - 2026-10-24

### Added

- **The interview page shows a chip for a question's basis outcome.** A `basis` that leads or ends with `Verified` or `Judgment` now renders a differently styled chip beside the recommendation, so a judgment call no longer reads like a verified one.
- **`round.py` warns on a basis with no outcome label and on a bare local-file reference.** `add`, `add-round` and `--check` warn, never refuse, when `basis` carries no `Verified`/`Judgment` label (a `Withheld:` recommendation is exempt), and when `facts`, `basis` or a recommendation names a local file or says "see X" with no quote, list or link in the same field.

### Changed

- **The interview Source rule covers any referenced scope.** Lists, item numbers and file sections a decision rests on go in full into the question box, and an external source gets a clickable link.

## [0.98.0] - 2026-10-24

### Added

- `/planning:plan` orders and caps any phase or test step that spends model runs (evals, agent fan-outs, benchmark batches): a graded check that the problem reproduces comes before any baseline or comparison batch, the run count is sized from tokens measured on 1-2 runs, and the phase carries a `**Run budget:**` line whose runner refuses runs past the count and launches nothing after the first usage-limit error. The plan reviewer flags a model-run phase that lacks any of the three.

## [0.97.1] - 2026-10-24

### Fixed

- The interview page header reads `Live` only while a watcher is waiting. While Claude holds the lease or the bridge reports the session reading, with no watcher waiting, it reads `Claude is working on <question>` instead of staying `Live` for the rest of the lease timeout. A delivery unhandled for ten minutes still reads `Not listening: type next`, lease or not. Chips and the receipt line are unchanged.

## [0.97.0] - 2026-10-24

### Changed

- `round.sh supersede` and `resolve ... restore` now handle an answered register row with more than an answer (`answer:: ...; note:: ...`, or a row an earlier reconfirm wrote). The superseded row holds the displaced resolution whole in `was named::`, `restore` gives it back byte for byte, and `reconfirm` keeps the displaced answer as `was`, with its note (unless `--note` gives a new one) and its commitments. An earlier reconfirm's proposal and `was` are dropped: the reconfirmed row has room for one of each. Before, such a row was refused and had to be edited by hand.

- The interview server marks a plain accept (no text) and a plain confirm handled when it saves them, so the watcher wakes only for events that need a reply. The responses document, `sync-ledger` and `export-brief` record them as before. The accept that settles the last open question of a round stays unhandled, so the agent learns the round is complete. Undo of an auto-handled accept still works until the agent handles a later event; the "Claude already handled it" refusal applies to agent-handled events. The interview surface reference lists which events are auto-handled.

## [0.96.1] - 2026-10-24

### Fixed

- The brief's TLDR line reads `- 1 question: ...` for a brief with exactly one question; before, it read `- 1 questions: ...`. A brief with zero or two or more questions is unchanged.

## [0.96.0] - 2026-10-24

### Added

- `/planning:plan` and `/planning:interview` name, before presenting a plan step or an option that adds a mechanism (a branch, workflow, ruleset, app, service, dependency or check), the existing control that already covers the same risk, and say whether they read its enforcing source or only a document. They drop the mechanism, or recommend dropping it, when such a control exists. A security control is never dropped without the user's decision. An abstraction for a stated, known repetition stays when it passes the standards index's `reference-dont-duplicate` tests. A non-trivial new mechanism goes to `/overengineering:justify` on the proposal. One interview eval case covers each side.

## [0.95.1] - 2026-10-23

### Fixed

- **The brief reads "1 commitment confirmed" for a single confirmed commitment.** The TLDR line said "1 commitments confirmed"; zero or two or more are unchanged.

## [0.95.0] - 2026-10-23

### Changed

- The 1:1 interview page's answer note and Notes box use the shared page's composer: Ctrl or Cmd + Enter sends from the box, Escape leaves it, the key hint reads the composer's way ("Ctrl + Enter to save", Cmd on a Mac), a counter shows from 15,000 of a 20,000-character limit, and a box grows with its text up to 40% of its pane instead of 40% of the window. Single-key shortcuts and Ctrl or Cmd + Shift + Enter (Ask Claude) stay with the page.
- On a phone the 1:1 page is pinned to the visual viewport, as the shared page is: an on-screen keyboard shrinks the page instead of covering the note being typed, and the page scrolls inside itself rather than the document.
- Both interview pages load one shared file, `question-shape.js` with `question-shape.css`, which both servers serve: the composer kit, the visual-viewport fit, and the id of a person's own "Something else" option.

### Fixed

- The stale-summary warning from `round.py` reads "predates 1 question" when one question was added to the group, and "predates N questions" for any other count (#9229).

## [0.94.1] - 2026-10-22

### Fixed

- The shared-session test that a pending live entry's port never reaches a guest or leader no longer fails when a timestamp in the state happens to hold the port's digits: it now checks string values, keys and integers, not the raw JSON text.

## [0.94.0] - 2026-10-22

### Added

- A live prototype the owner approves in a shared interview now runs: its own quick tunnel (a trycloudflare.com host, never the session's) to a copy of its build folder that a new static server (`liveserve.py`, 127.0.0.1, GET and HEAD only, no listing or dotfiles, a strict CSP) serves, or to a port the owner runs and attested. A tunnel or server that exits is restarted with a new address and no new Approve, and the entry ends after 5 failed restarts. `share.sh live-stop <id>` ends one, `share.sh stop` ends every one, and `status` lists them. ADR 0083.

### Security

- A live target is refused when it is the session's own guest or control port or answers the session-bridge ping as a control listener does, and a port entry ends once nothing listens on it, so a later server there never inherits its address. `add-live` and the start refuse a build folder holding a link, a hard link, a hidden name or a special file, or over 2000 files or 50 MB. A live link's origin must be a quick tunnel's. The static server sends `form-action 'self'` in its CSP and `Cross-Origin-Opener-Policy: same-origin`, and closes a connection that sent a body. A server the owner runs on a port is never stopped, and `share.sh` says it keeps running.
- A session holding a live entry ended as `failed` (the new reason) does not load in an earlier build.

## [0.93.0] - 2026-10-22

### Added

- A shared interview can hold live prototypes, recorded but not yet started by any process. With "Live prototypes" on in the Host settings, Claude's `add-live` op records one (`L<N>`, pending) for a build folder under the data folder's `staging/` or a port on 127.0.0.1 other than the session's own, and a prototype variant links it with `live: {id, path}`. The owner approves or stops each entry from the prototype page (`POST /api/live/approve`, `POST /api/live/stop`), and a server on a port needs the owner's sample-data attestation. Until the owner approves an entry and it runs, no guest or leader receives its url. Stopping it, turning live prototypes off, or ending the session ends every entry it covers and keeps no url. The prototype page offers "Open live prototype" in a new tab with `rel="noopener noreferrer"` only while the entry runs, shows guests "Live version waiting for the host" while it is pending, and never frames a live prototype. A link path holding a fragment, `%23`, `//`, a scheme or a backslash is refused. This build starts no process, so Approve answers 503 `live-unavailable` and the entry stays pending. A session holding `lives` or a variant with a live link does not load in an earlier build.

## [0.92.0] - 2026-10-22

### Changed

- Both interview lanes refuse an alternative that repeats or contains the recommendation (whole words, either way): `round.sh add`, `add-round` and `apply` now refuse what they only warned about, as `reply` and `revise` already did, and the shared session refuses such an alternative in Claude's question input. A `Withheld:` recommendation has nothing to repeat.
- A file written before this keeps loading: the page server flags each restating alternative and the 1:1 page folds it into Accept, now by the same whole-word rule, so an alternative that contains the recommendation folds too.
- A shared session state saved before this keeps loading too: an alternative it holds that restates the recommendation shows no card, as the 1:1 page folds it, unless someone voted for, reacted to or locked it; the saved state is unchanged.

### Fixed

- A shared session question whose recommendation is withheld no longer shows a "Claude recommends" card: its alternatives stay as cards and its `Withheld:` text shows as the question's open note.

## [0.91.1] - 2026-10-22

### Fixed

- The 1:1 interview page no longer refuses every write to a session holding a `short` over 80 characters: a stored `short` up to 500, the earlier cap, still loads, and answers and edits to other fields save. Only a write that sets a new or changed `short` is held to the 80-character cap.

- The local server answers its first request on macOS within share.py's start limit: its listeners no longer resolve 127.0.0.1 to a host name (socket.getfqdn) when they bind, a lookup that took about 35 seconds on a macOS runner.

## [0.91.0] - 2026-10-22

### Added

- A shared interview session has a `prototypeTiers` setting (`shared_session.prototype_tiers`, default screenshots and HTML snapshots, live off) with Screenshots, HTML snapshots and Live prototypes switches under Prototypes in the Host settings. A view switched off leaves guests' state (a picture variant's asset while screenshots are off, an html one's while snapshots are off), and a guest's request for an html variant answers 404 while snapshots are off; the owner still sees every view, each hidden one named. With every view off, a prototype question shows as text with a note and still takes picks. Live prototypes is only stored for now. A session from before the setting loads and is written back unchanged.

- On the 1:1 interview page, an alternative can carry a `tradeoff`, which the page shows under the alternative.

- A shared interview prototype variant can show up to four screenshots (`shots`) and an HTML snapshot (`snapshot`). The prototype page stacks the screenshots in order, each with a caption and its own pins, and switches between the snapshot and the screenshots when a variant has both. A variant with one view is still written as `{id, label, asset}`, and `asset` is still accepted. Every new prototype question carries a required `format.lookAt` line naming the area that changes and the step that shows it, and a variant may add its own. The line shows on the question card beside "Open prototype" and above the variant tabs. A question from before it loads and shows no line. A session holding a `lookAt` or a variant with more than one view does not load in an earlier build.

### Changed

- The 1:1 page's questions take `id`, `short`, `title`, `recommendation`, `dependsOn` and each alternative's text from the shared question shape schema, so `short` is now capped at 80 characters on the page as in the shared session; a file holding a longer `short` refuses every write until one `apply` revises each such label to fit.
- The shared session schema states the stored option bounds exactly: a choice holds 3 to 5 options, a multi 3 to 10 and a rank 4 to 7 (Claude's options plus the server's Something else and None of these), and Claude's open-round input takes 2 to 4, 2 to 8 and 3 to 6.

- On the shared interview page, the chat opens as a full-height panel on the right under the top bar instead of a floating popover. From 1100 px wide the page moves over to make room, so the question and the chat read side by side and Tab moves between them; narrower, the panel covers the page as a modal dialog. The chat button hides while the panel is open and the panel's close button closes it. On a phone the chat fills the screen instead of 80% of it.

### Fixed

- The interview surface's detail banner for an archived question that was superseded now shows one line naming its replacement as a link, in place of the batch `archived.why` sentence and a second Superseded banner.

- On the shared interview page, a pop-up message no longer covers the open chat. While the chat covers the page (narrower than 1100 px, and the whole screen on a phone), the pop-up shows inside the chat between the messages and the message box, which make room for it. Beside the docked chat it centers on the page next to the chat.

- The shared-page UI suite (`shared/tests/ui.test.sh`) fails under `CI=true` when node, playwright-core or Chromium is missing, instead of printing SKIP and passing. Local runs still skip.
- The shared-page UI suite runs `ui_telemetry.js` alone after the parallel suites, since parallel load hides the dead tap its one-second check waits for.

## [0.90.1] - 2026-10-22

### Fixed

- Shared interview page: a hovered primary button (Send, Propose, Save) now keeps its label at WCAG AA contrast (4.5:1) in every palette, accent and mode; light-mode teal measured 3.93:1 before.

- `share.sh ensure-running --open` starts the 30-second clock that deletes the owner's open page only after the browser has been handed the page, so an opener that takes time to start (such as one named by `SHARED_BROWSER`) still finds it.

## [0.90.0] - 2026-10-22

### Changed

- `/planning:interview` now passes the `tunnel_hostname` and `tunnel_token_file` options to a shared session, so a configured named tunnel starts without restating it; an unset hostname runs a quick tunnel.

## [0.89.0] - 2026-10-22

### Added

- On the shared interview page, a pick-any question can offer "None of these": Claude asks for it with `none: true` on a `multi` format, the server adds the option and refuses a Claude-written one, it excludes every other pick (picking it clears them, picking another clears it), and the digest counts it as its own row, apart from a Pass or an empty pick.

### Fixed

- `/planning:interview` page protocol (`surface.md`) now points at `lane-page.md` for the page start command and the "Question surface: the page" rule, which moved out of `SKILL.md`.

## [0.88.2] - 2026-10-22

### Removed

- The page no longer sends `rep:<fp>` repeat counts, and the server drops any an older page sends, so a usage count can no longer be joined to a fault entry's pid.

### Fixed

- A one-on-one shared interview (only one guest ever joined) now records its tap counts: at shutdown the session's `use:`, `rage:` and `dead:` totals are written once with no pid, fingerprint, browser or page view, and its per-page-view pairs are counted as dropped. In a session two or more guests joined, a batch from one guest is still never written, even when only one of them sent summaries.

## [0.88.1] - 2026-10-22

### Fixed

- A tap counts as dead even when the page's own polling redraws it

  In a shared interview, the page's tap telemetry no longer treats its own
  1.5 s state poll redraw as the answer to a tap. A tap that changes
  nothing is counted as dead however busy the page or the device is, while a
  tap that opens a sheet or runs an action is still answered.

## [0.88.0] - 2026-10-22

### Added

- GIFs in chat and answers on the shared interview page: a pasted or picked GIF goes with only its frames, their timing and the loop count (no comment, plain text, application or unknown extension), up to 512 KB, through the owner-approved picture path. An animated GIF shows as its still first frame with a Play GIF button, on its tile and in the viewer.

### Fixed

- The host's urgent pop-up no longer writes its words back into the pop-up area while another message waits to show there, so a screen reader no longer hears the same problem report announced twice.

## [0.87.1] - 2026-10-22

### Fixed

- The interview's Decide rows render each choice's label and text through the same inline renderer as the recommendation card, so backticked code shows as code, emphasis applies and issue numbers link, while HTML in the text stays escaped.

## [0.87.0] - 2026-10-22

### Added

- The shared interview page can read a question and its options aloud, and take dictation into the answer and comment boxes, through the browser's own Web Speech API. Both are off until a person turns them on in their own card, and are kept as their `readAloud` and `dictate` preferences. Dictated words land in the box for review and are never sent on their own; turning Dictate on says when the browser may send the audio to its maker's speech service, and on-device recognition is asked for first where the browser offers it.

## [0.86.0] - 2026-10-22

### Added

- The shared interview page counts taps by control, plus rage taps (three quick taps on one control) and dead taps (a tap that changes nothing), by the control's class name only. The server adds them up for everyone in each 10-minute summary batch, and `share.py logs --summary` lists them.

- Shared interview: once its round has closed, a locked decision accepts a late Disagree. Votes, Passes and answers are still refused. One late Disagree with the locked answer of a decide question marks it "possibly reopened" in the owner's Inbox, with Keep decision and Unlock, and in every digest until the owner keeps, changes or unlocks it, or the last such Disagree is taken back. A late Disagree with a rejected alternative is recorded and raises nothing. Every question that depends on it shows "Needs review: `<Q>` may be reopened" to everyone. The decision itself never changes on its own.
- Shared interview: the owner reads a decision history, folded under each question and session-wide under Decisions. It covers locks, changes to the locked text, unlocks, closed and reopened polls, late Disagrees, withdrawn ones and kept decisions, each with its time. Sessions saved before this release start with an empty history.
- Interview shared lane: when to open a new round, what `dependsOn` names, and what to do with a possibly reopened decision in the digest.

- The shared interview page shows an optional profile picture on each avatar: a PNG, JPEG or WebP of at most 256 KB, picked on your person card and shown as a circle crop. A guest's picture shows to others once the owner approves it, the owner's at once; initials on the person's color stay the fallback, and pictures hide while names do.

### Fixed

- Summary batches can no longer be matched to a fault entry's pid: repeat counts move from each summary to the batch's totals, a summary keeps only the device class, and a batch is written only once at least two guests sent to it, so a single guest's summaries wait for the next batch or, at shutdown, are counted as dropped (#8221).
- The 10-minute summary batch is still written while the tunnel sync keeps failing.

- A person with tabs on two questions no longer flips between them

  In a shared interview, each tab now reports how long ago it was focused or
  shown, and the person shows on the question of the tab they used last
  instead of whichever tab sent the latest heartbeat.

## [0.85.1] - 2026-10-22

### Fixed

- The interview Groups rail lists each group's live cards first, then one collapsed "N archived" row that expands on click to show the group's archived cards. A group with no archived cards shows no row, and the Rounds view is unchanged. The j and k keys follow the same order and skip archived cards while their row is collapsed.

## [0.85.0] - 2026-10-22

### Added

- Shared interview page: a prototype keeps its identity across rounds. A variant can name the variant it revises on an earlier prototype question (`previous`), and the question card and the prototype page list every version, mark the current one, open any of them, and show two side by side. Notes stay on the version they were pinned to, and the toolbar's Prototypes filter finds every round's prototypes without scrolling.

## [0.84.0] - 2026-10-22

### Added

- **Interview: the user's intent and vision.** The Brief's Goal carries `Intent (why, in the user's words)`, `Vision (where this heads)` and `When goals conflict, prefer` lines, quoted from the user or `none stated`.
- **Interview as the ideation hub.** A half-formed idea routes to `/planning:brainstorm` and product work to `/planning:prd`; the interview reads brainstorm's Handoff block, opens with the problem when the request has none, and may hold back its recommendation on a why or direction question. The composition table, now in `context/composition.md`, names every ideation and discovery skill.
- **PRD: Vision and Assumptions.** Each tier gains a Vision line and an Assumptions section; the interview seeds the Brief's Problem and Captured assumptions from them.
- **Plan: load-bearing assumptions.** The Brief's Captured assumptions become a `### Load-bearing assumptions` table (assumption, source, falsifying check, response if false); the Goal names the Problem it serves and quotes the Brief's Intent and Vision lines. `review` re-plans from a divergence the invocation names, reading DEVIATIONS.md, marking each falsified assumption row `FALSIFIED <date>:` and, once the user approves, `RETIRED <date>, re-plan approved:`.

- The host can rename anyone in a shared interview session, from that person's row in the Host view or their person card; a guest still renames only themselves.

- The setup apply writer writes the settings file into the repository's convention home, read from the pointer region in AGENTS.md or CLAUDE.md, instead of the fixed docs/conventions. A repository with no region is offered one: with --yes the writer adds the region where the repository already keeps instructions (a new AGENTS.md only when neither file exists) and the overlay ignore line to .gitignore in the same step, and announces both. Without --yes it prints the offer and still creates a missing settings file in docs/conventions; changing an existing file, the region and the ignore line wait for --yes. --home names the home to offer, and --decline records a declined line so the offer is not made again. A home the repository already had lists the settings file in conventions-index.md. --home refuses a value holding a backtick or line break.

- Shared interview sessions can run on a named Cloudflare tunnel: set the new `tunnel_hostname` and `tunnel_token_file` options on one machine, and the guest link stays `https://<hostname>` across restarts and reboots. cloudflared reads the token through `--token-file`; it is never on a command line or in output.
- `shared/cfdns.py`, the owner's Cloudflare checks: a read-only zone listing that shows the one proxied CNAME the tunnel needs and any clash, a write of exactly that record only behind `--confirm <hostname>`, and a check that only one machine runs the tunnel.

- A Reply button on every Claude answer opens a new ask that quotes the answer.
- Move to on a request puts it, with its answer, on another question or the whole session. Only its asker or the owner can move it (`/api/request/act` action `move`).
- Connect your Claude says Claude Code also runs on an Anthropic Console API key and links Claude Code's Authentication page.

- The shared interview host can sign in on another device without the owner link: Sign in on another device in the owner's menu shows a one-time code and its QR code, good once for 2 minutes, which a phone scans or types in the join dialog to get its own host sign-in. Signed-in devices lists them, each with Sign out, and a new owner link or closing the session signs all of them out.

- Shared interview: a problem report carries up to four screenshots in its first send, picked several at once, pasted or added one by one; the host opens each with its own Show screenshot.
- Shared interview: the host's Approve all in Proposed makes every waiting proposal a question in the next round, behind a confirm that names how many.

- The `tunnel_hostname` and `tunnel_token_file` options appear in the plugin's configuration, so a shared interview's named Cloudflare tunnel can be set from `/config`. Both default to empty, which keeps the quick tunnel; the token file option holds a path only.

- plan always checks for a paved-path row

  /planning:plan's standards grounding now always checks for a paved-path
  row, whatever the other rows' clues matched, and cites the entry when the
  plan touches a listed concern. The synced standards-contract copy is
  updated to 1.1.1 and names reuse-or-replace as the paved-path writer.

- The shared interview page links `#N` to the session's GitHub repository and repository paths (`path`, `path:line`) to the file at a pinned commit, in Claude's text and guests' alike; a new `set-repo` op names the repository and commit. Without them the text stays plain.

- The shared interview page: Claude proposes merging a person who joined again on another device or browser into the earlier person, or letting in a join that waits, with its reasons. The host approves each with one tap (Merge or Let in) or dismisses it in the Host view and the Inbox; nothing merges or lets anyone in without that tap, and the owner is never merged or proposed. The server tells Claude about such joins with a new `person-joined` event, and Claude answers with the new `propose-merge` and `propose-admit` ops.

- Shared interview page: whole-page palettes (Midnight, Slate, Paper and High contrast, each with a light and a dark variant) beside the default palette, picked in Session settings for everyone or in a person's own card. The accent applies over every palette except High contrast, which uses its own. A session written before palettes loads unchanged and shows the default palette.

### Changed

- **`draft-goal-condition`'s mutation gate accepts a background-launch request as approval** ([#8739](https://github.com/melodic-software/claude-code-plugins/issues/8739)). When the person, shown a condition, explicitly asks `/session-flow:continue-in-background` to launch with it, that request is their approval to arm it as the launched session's `/goal`.

- brainstorm points at /discipline:be-ambitious

  The user-invoked raise does not appear in the model's skill listing, so
  brainstorm's neighbors now name it for one request to raise or deepen.

- **Brainstorm** confirms the problem and the user's why before grounding, asks for the user's own ideas first, allows non-code candidates and an optional landscape pass, records why picks resonate, and writes a Handoff block on its way to interview, PRD or design. Problem-framing gains an "Idea-stage requests" section where the user's named solution is one candidate; spec-stage requests are unchanged.
- The Brief's variation line is now `Variation intent:`.
- Brainstorm's workflow stage is the PRD stage (before the contract), so stage routing and the cheat sheet list it there.
- Plan: the Alternatives table has a switch-condition column, Medium plans include alternatives, dependency rows carry version and source, deferred interview questions get Decisions rows, and the PLAN.md anatomy lists the plan's sections.

- `/planning:design` description names `/architecture:improve` in a skip clause: that skill scans existing code for module friction, and `/planning:design` resolves decisions before `/planning:plan`.

- **BREAKING:** the bundled YAML-subset reader (`yaml-subset.awk`) now refuses a flow mapping (`key: { a: 1 }`, `{}`, or a `{...}` item in a list) and a line opening with a `---` or `...` document marker, as the stricter `yaml-subset.mjs` grammar does. The error names the line and says to use block style; each caller adds the file. A `docs/conventions/*.yaml` file or `yaml config` block that used either one no longer parses, and its reader falls back to defaults until it is rewritten in block style, one key per line.

- Switching a running session to another tunnel address keeps the old tunnel up for ten minutes; a page open there moves to the new address and keeps the guest's name and answers.

- plan cuts work no acceptance criterion needs

  The coverage check now runs both ways: every phase or work item traces to a
  Brief acceptance criterion or to something a criterion needs, and one that
  does not is cut or surfaced as an Open Decision. The plan reviewer checks the
  same.

- The shared page's top Ask Claude button now asks about the whole session; a question's own Ask form still asks about that question.

- The Propose a question button at the foot of the question list is a standard secondary button, its border at the 3:1 field-boundary strength, instead of a faint ghost button.
- Past 12 people, the shared interview page's Host view shows each person on one compact line (presence dot, name, state and a menu button that opens their card with the host's actions); at 12 or fewer the rows stay as they were.
- On the shared interview page, the comment box works before a pick on every question that takes one, including a choice with Something else and a scale; the comment goes in with the pick, and a comment typed before choosing Something else becomes the own option's draft.

### Fixed

- Brainstorm no longer contradicts itself (one question against a full problem framing, a rule forbidding alternatives to a named solution, a spike clause against "builds no throwaway code").

- The shared interview page shows the Live indicator right after the session title, on the title's own line, instead of past the end of a long goal line.
- The Host view's people chips match the three presence states: "Here" becomes "Active" and counts only active people, so someone Away no longer shows under it too.

- The shared page's browser suites run 6 at a time again under CI. The local default stays 2, which protects the host's memory; at 2 the suites ran past the CI leg's time limit.

- Shared interview text fields, the heartbeat's question, a problem report's page errors and the page's client-log entries drop the characters that hide or reorder text: control and format characters (bidi controls, zero-width spaces, the soft hyphen, tags outside the England, Scotland and Wales flags), surrogates, private-use characters, characters that render blank, and variation selectors past VS16. Emoji sequences keep their single joiners and selectors, tabs and line breaks stay, and a field holding only hidden characters is refused as empty. A lone surrogate no longer fails the state write.
- Names are compared by their NFKC form, so a fullwidth or soft-hyphenated "Claude" is refused and a fullwidth form of a taken name gets a number; the name is stored as typed, less its hidden characters.
- A guest key holding a lone surrogate is refused as a wrong key instead of failing the join with a server error.
- Reloading the shared page no longer draws a 429 on its first heartbeat: a too-soon beat that changes nothing is answered without being recorded, and a tab may make two visibility changes a second.
- `share.py` writes its output and errors as UTF-8, so an emoji or arrow in a name or log line no longer crashes a Windows pipe.
- The shared-page snapshot map is tracked at `plugins/planning/shared/snapshot-map.md`, where `core.js` and the server tests cite it.

- The advisor pointer in `/planning:interview` session config uses the section's live fragment, so the online link check resolves it.

- On a wide screen, an unpinned Notes or Activity flyout no longer covers the interview note box, Ask Claude or Rephrase: the question detail makes room beside the open flyout.

- On the shared interview page, a stale page's attachment chip x no longer takes a just-sent file off the post that carries it: the chip asks to remove only a draft, and the server refuses once the file is carried (#8615).
- On a phone, tabbing into the answer box no longer opens the full-height writing sheet, which held Tab inside it and left Pass, the Claude bar, Ask Claude and Discussion out of keyboard reach; a tap still opens it.
- A chat reaction chip keeps one label whether or not you reacted; its pressed state says which, as the WAI-ARIA toggle-button pattern asks.
- The shared interview page's header count says "Only you here" when no one else has the page open, instead of a bare "1 here" that read as someone else.
- On a phone, the host's Who must answer button wraps below the question's position with the chips, so the previous and next arrows stay on the position's row.
- Text on the shared interview page meets WCAG 2.2 AA contrast in dark and light on its main states: the light theme's accent is a shade darker so white text on it (primary buttons, badges, your own chat bubbles) reaches 4.5:1, the dark theme's chat badge uses dark text on its red, and a pressed people chip's count no longer uses the faint color.

- Shared interview: every round in the question rail shows a check or an empty ring in one slot, so the round labels line up.
- Shared interview: on a phone, the question header keeps the purpose and Ask someone together on one row of 44 px targets.

- The interview Notes panel no longer renders a long thread as one tall column: past five notes it adds a "Jump to newest note" button (keyboard-reachable) and folds every older note to one line that expands on click, while the newest note stays open. Pinned and unpinned panels behave the same.

- The shared interview page's first-visit tour keeps its ring on the step's target when the page re-lays-out under it, such as when someone else arrives on the question; it no longer stays on the target's old place until the next step.

- At phone width, the interview keeps each question id whole in the Activity and Notes panels and in the rail's status chips, wraps Summary Decisions table cells only at word boundaries (a token too long for its cell scrolls inside the table, not the page), and holds the header's Claude line to two lines so the question title stays on the first screen.

- A picture sent with no typed text on the shared interview page is now saved as an answer. Before, the page said
  "Your answer is saved." while the server dropped the picture and cleared any earlier answer. Empty text with no
  picture still clears. The digest lists an answer's attached files, so Claude sees an answer made of pictures alone.

### Security

- A new shared interview session issues a guest key, so its first guest link carries `#join=` and a join without it is refused; a session saved without one keeps its link until the owner presses New guest link.
- `/assets/*` answers only a joined person or the owner, through the identity headers or a short-lived signed cookie each state read sets, so a removed person or a forwarded asset URL reads nothing.

- The owner link no longer leaves the device that opened it: the owner's Use on another device link is replaced by the one-time code, and making codes or a new owner link works only with the owner link itself. Codes are hashed in memory, throttled per address, and an address with 5 wrong tries is shut out of the live code without ending it for anyone else; device credentials are stored hashed.

- Shared interview: a request from someone not joined is refused with 401 from its headers, before the server reads its body, so a larger problem report cannot hold the server for its upload time.

## [0.83.2] - 2026-10-20

### Changed

- **`/planning:interview` and `/planning:prd` look for `GLOSSARY.md`.** The domain-vocabulary lookup names `GLOSSARY.md` (or the domain-driven-design `glossary_file` setting) and `GLOSSARY-MAP.md` in a multi-context repository, in place of `UBIQUITOUS-LANGUAGE.md`.
- **The `/planning:questionnaire` template carries no em dashes**, and the em-dash gate now names it.

## [0.83.1] - 2026-10-20

### Added

- **Shared interview page: a question's background.** The `context` stored on a question now shows under its text.

### Fixed

- A shared-interview answer or other write sent from a second tab or device within a second of the same person's last one is sent again once a moment later, instead of being refused with "Wait a moment before sending again."

- **Shared interview page: the QA sweep's 37 findings.** Counts on the welcome card and in the rail are per person, and the catch-up note sits in the round it is about; the welcome card no longer asks a joined guest for their name, and its first step names its round. The chat "Sent to Claude" marker sits under its bubble. Locked and read-only hints no longer point "above"; the Pass trigger hides while its form is open. The host reads "Waiting for you to run it" on their own queue. Claude's reports render headings, lists, bold and code instead of raw markdown, and drop the empty "via Claude" line. The question's Ask box and the Ask Claude panel share one layout, placeholder and "Run it on my own Claude" switch. Proposal actions keep one order, and a sheet's close button stays on its title row. Toolbars wrap instead of cutting chips, and phone tab rows fade at the cut edge. Attach is one square button everywhere, dialog buttons match the page's, and the attach dialog names what the file goes with and styles its file button. Pick formats share one results hint and one "Write your own" wording; a comment written before the picks rides with Save, with no second primary button. Report a problem puts its screenshot before Send. A renamed joiner ("Ivy 2") is told so, arriving in a later round shows no "Round 2 is here." toast, and a waiting guest stops sending a refused heartbeat and polls less often. Phone tap targets reach 44 px, avatars never draw initials below 9 px, the top bar title uses the free width, the chat button never covers the column, and the prototype tile and empty option feet no longer show blank boxes.
- **Shared interview page: "Who must answer" stays on the question's column.** The panel kept the question's width at wide sizes; a new `column` rule in the alignment check holds every focus-view block to it.
- **Shared interview page on phones.** A long saved answer wraps inside the folded field, the answer sheet's Save sits under the field in thumb reach, and the chat message and reaction menus open as bottom sheets clear of the home indicator.

## [0.83.0] - 2026-10-20

### Added

- The interview surface has a `revising-by-claude` op: Claude marks a set of questions as being revised, with a reason, and the page shows "Claude is revising this: `<reason>`" on each question's rail card and detail pane. The mark informs only, so answering stays possible. A `revise` or `reply` of a question, or an explicit `clear`, removes it.
- A revision that lands on the selected question while a choice is armed or a note is typed now shows the "Qn just changed: review" notice at once, instead of only when Save returns a 409.

## [0.82.0] - 2026-10-20

### Added

- `tests/repin.sh <pin-label> <justification>` re-pins one digest pin of `interview-defenses.test.sh` in one attended command: it rewrites only that pin's sha256, adds the justification comment above the pin, reruns the test and prints PASS or FAIL. It refuses an unknown or ambiguous label and changes nothing when the digest already matches. It writes only when stdin and stdout are both terminals and the person answers y after seeing the old and new digest and the plugin's `git diff --stat`; any other run exits non-zero and writes nothing. The test's attended-only message names it.

- **The interview page searches and jumps to a question.** A search box in the rail toolbar matches the question id, short title and title: typing words filters the rail, and typing a number then Enter opens that question (`100` opens Q100). It narrows within the Show filter, and the rail says when Show hides matches. A jump opens the group that holds the question. Selecting a question writes `#<id>` to the URL (replacing the hash, so Back still leaves the page), and loading or changing to `#Q100` selects Q100; an unknown id leaves the selection alone. (#5915)

### Changed

- **`/` now focuses the new search box, and `s` focuses the Show filter.** The keyboard sheet lists both. (#5915)
- **A rail button's accessible name is its id, short title and state.** The needs chips, state chips and Claude preview move to its accessible description. (#5915)

## [0.81.0] - 2026-10-20

### Added

- `round.sh supersede` and `round.sh resolve` (#6124): terminal commands that set an answered register row of a ledger to `superseded-by-plan` (taking its resolution as `was`, written `was plain::` or `was answer::` to record the row's form so `restore` gives it back byte for byte; a bare `was::` still loads) and clear it by `reconfirm` or `restore`. They escape through the exporter, back the ledger up, print the `check-open-questions.sh` verdict, and need no page. `/planning:plan` "Plan changes after the Brief" names them instead of describing the grammar.

### Fixed

- **Interview source links pin to a commit SHA.** The surface spoke's Source rule requires a repo-file link of the form `blob/<sha>/<path>`, and `round.py add`, `add-round`, `apply` and `revise` warn (without refusing) on a `blob/<branch>` link in a question's `facts`, naming the question.

## [0.80.0] - 2026-10-20

### Added

- Shared interview page: the host sets which pop-ups guests start with under Guests start with in the Inbox's Notifications tab (the `guestPopups` setting); a guest's own switches win once changed.
- Shared interview page: the Host view's people list shows how many of the open round's questions each guest still owes, and a Behind chip lists them.
- Shared interview page: on a return visit a guest sees the session goal in one line they can close for the rest of that visit.
- Shared interview page: in Facebook's, Instagram's or Messenger's in-app browser a guest gets a banner suggesting Safari or Chrome; Get your link opens the device panel with its Keep this private warning. It never blocks the page, and the owner never gets it.
- Shared interview page: About you in a guest's own card (how comfortable they are with tech, and a note), shown only on the owner's Host view.
- Shared interview page: after two minutes waiting for Claude or in "Claude is working", the round says for how long; while a round waits the owner reads that Claude may already be reading it.
- Shared interview page: when a filter or round pick hides questions, the rail says so ("Showing round 2 · 1 round hidden") with Show all.

### Changed

- Shared interview: the session file is no longer versioned. `migrate.py`, the `schemaVersion` key, the prototype import (`ensure-running --import`, `server.py --initial-state`) and the prototype pages' reload banner are gone; a `schemaVersion` 7 is dropped on load, and a file below 7 is refused with a message to start a new session or migrate under the previous build first. To go back to an earlier build, add `"schemaVersion": 7` to `state.json`. A page still reloads when the build changes.
- Interview skill, shared lane: `ack-round` goes in the same apply as the next `open-round` or `close-round`, and any question for the owner comes after it lands.

### Fixed

- Shared interview page: a question asked once per device (`answerScope: device`) now takes answers from the page, and a person who answered on another kind of device is asked for this one too. A touch device is a phone or a tablet by its screen's short side, so a phone turned to landscape stays a phone.

## [0.79.0] - 2026-10-20

### Added

- Shared interview page: a guest waiting for the host to let them in sees one centered card with the session title, "Why you're here" and the wait, and nothing else of the session until admitted; the server's waiting refusal carries the title and intro.
- Shared interview page: guests get their own Pop-ups switches in the Inbox's Notifications tab (Claude answered my request, a mention, a new round), all on until turned off.
- Shared interview page: the full-screen Inbox uses two columns from 1100 px (Needs you side by side; Pop-ups and the notification switches in a sticky column beside the messages), and below that keeps the messages first with Pop-ups and the switches behind one "Pop-ups and notifications" button; "Show in Host view" sits in each row's own actions.
- Shared interview page: the tour adds the Discussion, Ask Claude with @Claude, attaching a file and the Inbox for guests, and Share, Needs you (Run and Approve) and Send for the host.
- Shared interview page: a guest's desktop Help has Settings, which opens their own card.
- Shared interview page: the host's Pop-ups gain "Someone offers a file", off until switched on; on, a file a guest offers pops up for the host.

### Changed

- Shared interview page: every popover, panel and sheet opens through one surface model with one close x named for what it closes, one focus trap and one 720 px breakpoint, so the Ask Claude panel is a side drawer down to phone width.
- Shared interview page: Help and More draw one menu model; chat messages and Discussion comments share one message menu (Reply, React, Propose as question, Ask Claude about this, Copy, and Edit, Delete or Hide where allowed), opened by ⋯ or a long press.
- Shared interview page: person, proposal, request and result actions each come from one builder, with the same words and toasts in the person card, Host view, person view, Settings, Proposed, the queue, Later, the thread, Ask Claude and the Inbox; every Copy uses one copy path.
- Shared interview page: sending a round with open questions, and declining a request, join or merge, ask first through the one confirm dialog.
- Shared interview page: a toast is the result of the person's own action or a pop-up they switched on, and never a kind they muted; everything else from others waits in the Inbox.

### Fixed

- Shared interview page: the question's Ask Claude button no longer claims a menu it does not open.
- Shared interview page: a prototype page reads as read-only for a guest once the session ends or they are removed.
- Shared interview page: an answer's device badge names the browser in words, from the one device and browser source.

## [0.78.1] - 2026-10-20

### Changed

- Shared session: Offer file in the attach picker attaches the offered file to the draft at once, as a pasted picture
  does; the chip reads "Waiting for the host" and Send waits for it. The uploader's own file row shows the thumbnail
  made in their browser.
- Shared session: Report a problem and Your reports take a screenshot by picking or pasting it, shown as the same
  attachment chip every other form uses.
- Shared session: one time phrase everywhere ("just now", "5 min ago"), one avatar, name and time line whose avatar
  opens the person card from the keyboard, "You" as the one self label, and one class each for the unread dot, inline
  link button, counter and empty state.

### Fixed

- Shared session: a received picture offered on a question that nothing ever carried (from before attachments) shows
  under that question: to everyone once the host approves it, and before then to the host (with Approve picture) and
  its uploader (with Remove). Snapshots carry it in a new optional `questionPics` field. A form's unsent picture and
  one a post carried, even one since cleared, deleted or hidden, never show there or read back to anyone else; new
  uploads record this in optional `draft` and `carried` marks, and taking a pasted picture off a form removes it.
  State files move to schemaVersion 7: the upgrade marks every older upload carried except an offer made before forms
  attached pictures that nothing carries.
- Shared session: times no longer read "now ago", and "You marked this round ready" goes by person, so someone else
  with the same name no longer reads it.

- The interview page's Activity panel lists under "Needs you" only what needs the user's input: a restatement to confirm, the finish, a Notes reply that asks them something, and a question that still waits on their answer. Added questions, recommendation revisions and other Notes replies move to the log, so they no longer raise the Activity badge, the notice, the toast or the hidden-tab title count. `round.py` marks a `revise` entry `revised`, a `reply` or `wait` entry `waits`, and a `note-reply` sent with `needsAnswer` `asks` ([#7751](https://github.com/melodic-software/claude-code-plugins/issues/7751)).

## [0.78.0] - 2026-10-20

### Added

- Shared interview page: "Use as my answer" on Claude's answer to your own ask on a choice, pick-many or ranking question makes it your own option, editable before you save it, and asks first when you had already picked.
- Shared interview page: on a poll or pick-many question you can write your comment, and attach files, before picking, and they go in with your pick in one step.

### Changed

- Shared interview page: every text field follows one composer kit: Enter sends chat and Ctrl or Cmd + Enter sends or saves elsewhere (with the hint shown), one near-the-limit counter, Escape cancels an inline edit, and the @ picker works in the Discussion, comment and request edits, the own-option box and the host's answer edit, listing Claude first in chat and the Discussion.
- Shared interview page: unsent chat, Discussion, Ask Claude, Suggest and Pass text survives a reload for whoever wrote it (never after switching to another personal link), and Ask Claude, Suggest and Pass text stays with the question it was typed on.
- Shared interview page: nobody can join or rename themselves as "Claude", which `@Claude` reserves for asking Claude.
- Shared interview page: a text field no longer scrolls the page back to itself on a repaint while you scroll away to read; it follows you only while you type.

## [0.77.1] - 2026-10-20

### Fixed

- The interview page names only fonts it can load under its same-origin CSP, so the declared IBM Plex and Newsreader faces no longer silently fall through. The side-panel tabs follow the WAI-ARIA tabs pattern: Left, Right, Home and End move between tabs and only the selected tab is in the tab order. The summary omits the Decisions table when no question is answered. The status pill shows a neutral Connecting state until the first connection attempt fails instead of flashing red.

## [0.77.0] - 2026-10-20

### Added

- `check-plan-outcome.sh` maps each decision tag to its table row by id: a tag written `[EXEC-SHAPE D4]` or `[FALLBACK D7]` and a row starting its Decision column with the same id. The `decisions` criterion fails a tag id with no row and a row id no tag cites, naming each id, and prints `mapped=<n>` on pass. A bare tag with no id still passes, with a `warning=bare-tag` line. The plan template and `tag-decisions.md` show the id form.

- `/planning:interview share [<topic>]` runs an interview as a shared session: one page, served from the owner's machine through a Cloudflare quick tunnel, that several people answer at once, live or across a day. Guests join with only a name and no account; several sessions can run at once, one per audience, each with its own link and data folder, and a session survives closing Claude or a reboot.
- On the page, each question arrives with Claude's recommendation and two or three alternatives. People answer, vote, lock an answer, suggest a change to a locked one, react, chat, propose questions and ask for research. Questions can be free text, a visual choice, a "Did you mean this?" screenshot or a prototype that opens on its own page, where people switch between variants and pin notes to any part of one (the notes reach the question's Claude thread and the round Claude reads), and each one names the view or screen it is about. Focus, Compare, Tree and Host views work on phones and desktops, keyboard-complete and in light and dark themes.
- The owner (and leaders the owner names) moderates: people, roles, links and settings. Only the owner sends a round to Claude, runs a guest's request, publishes its result and accepts an uploaded file; the round Claude reads holds what the group settled, without names unless the owner turns them on. Claude records each outcome in the interview ledger, places every proposed question, and files the session's Later list as tracker items on the owner's yes.
- A "Why you're here" intro greets guests before question 1. The owner can hide an answer until they show it again, or edit it with the earlier versions kept for the owner alone, can hold new joins for approval (at most 20 waiting, listed in join order with a device hint), and sees a locked answer they edited marked as edited, in the page and in the round Claude reads. People react to chat messages with emoji.
- The owner can merge a second identity of their own (another device's join) into the owner: its answers, votes, reactions, chat and requests become the owner's and its link stops working. The owner is never merged into anyone, and a refused merge shows the session's reason.
- A proposal made into a question gathers answers (people react, nobody locks or disagrees). A session imported from the prototype infers each question's purpose from its format: a "Did you mean this?" confirm is a poll, a choice decides, and a free-text question gathers unless it was locked, voted on or carried Claude's recommendation. Claude can correct a question's purpose with a `set-purpose` op, under the same rules as the owner's purpose control.
- Anyone on a shared session can report a problem with the page, with an optional screenshot that only the owner sees. A report reaches Claude only when the owner picks Ask Claude about this report; Claude then reads it as data, reads its picture only through the `upload-reader` agent, and proposes a fix to the owner. Presence dots show who is here, away or offline, a person can give one answer several reactions at once (👍 or 👎, plus ❤ and 💡), and Propose sits in the question list.
- A vote, any reaction, a Disagree or a Pass now counts as taking part: the question list marks each question Answered, Took part or Open, only Open counts as not answered, and the Host view's behind count and the round Claude reads use the same rule. Once one other person has answered, a question not asked of you by name goes optional ("Levi answered. 👍 if you agree, or Pass"). Pass works on every purpose, with an optional reason and undo, and a Pass on a poll shows no results. A question can be asked of named people, set by Claude from "@name" or by the owner; it stays open for them, and their Pass needs a reason. The round Claude reads adds who endorsed each gathered answer, who passed and why, how many stayed silent, and who a targeted question is still missing.
- When Claude stops responding while it prepares the next round, the owner can reset the round from the Host view, behind a confirm step: the round reopens for answers, guests see it open again, and a still-running Claude learns of the reset from a `round-reset` event and has its late round refused.
- A late joiner sees which closed round still takes answers, with a link to its first open question, in the welcome card and above the current round; votes and reactions given on a closed round reach the next round Claude reads as late, like answers.
- An @-mention points at the person, not the name it was typed with: a rename or a merge shows everywhere the person was mentioned, history included, and the names setting now masks mentions too. Existing sessions are converted on load, with a backup of the earlier file.
- Long sessions stay light: chat loads the newest 50 messages and older ones as you scroll up (or with "Load earlier messages"), older messages still pick up other people's reactions and forwards, long lists show a sensible count with "Show more", the Host view's people list filters by presence and searches by name, and a poll where only presence changed gets a small presence-only answer instead of the whole page state.
- The `upload-reader` agent reads a file a guest uploaded, holding only Read, and returns a short summary framed as the uploader's data, listing any instruction inside the file as a finding.
- The interview skill now loads one lane at a time: the terminal lane stays in `SKILL.md`, the page lane moves to `context/lane-page.md`, the shared lane is `context/lane-shared.md`, and `context/question-shape.md` holds the one question shape all three use.
- Settings: `shared_session.*` keys in `docs/conventions/planning.yaml` (uploads, names, digest names, when Claude's take shows, voting, sign-off, chat, follow, accent) and the `shared_session_open_browser` option. `cloudflared` is a new optional prerequisite, needed only for the shared session.
- Shared session logs: `server.log` records every refusal with its error code, field and message, every server error with its traceback, and the acting person's id; pages report their script errors and refused actions through `POST /api/client-log`; `share.sh logs [--errors] [--since MINUTES]` prints the log's tail. A refusal the page used to word as "Reload and try again" (bad-field and the other malformed-request codes) now shows the server's own message.
- Passive telemetry, kept on the host's computer: the page records script errors, failed or unanswered actions, tap-to-answer times and undone changes, reconnect delays, layout problems (too wide, a field under the keyboard, the header off screen) and INP and LCP from a bundled copy of web-vitals, never typed text, answers, chat, names or page text. Timings carry no person id and reach the log only in a batch written every 10 minutes and when the server stops, so no time ties them to a person; a refusal is logged once, by the server. Recording runs once a guest joins; Help and the phone More sheet say so in one line with a "What this page records" list. `share.sh logs --summary [--json]` adds the log up.
- A person can have at most 10 proposals waiting and a session holds at most 200; the round Claude reads lists up to 30 new proposals and counts the rest, which a later round lists.
- A personal link opened in a browser where someone else is already signed in asks before switching to that person, with Keep the default, so a link someone hands over never signs a device in as them silently.

- `reference/design-principles.md`: one directive line per foundational design principle (SOLID, composition over inheritance, DRY of knowledge, coupling and cohesion, information hiding, deep modules, YAGNI's cheap-now test, reuse first), each cited to its defining source with an as-of date and a recheck trigger. It applies to code, Markdown, skills and agent instructions, and a consumer's own standards override it.

- Four outcome eval cases for `/planning:interview`: the ship-it exit keeps the Step 3 confirmation gate and the Step 4 `--brief` cross-check, the wayfind recommendation needs two rounds running with more branches opened than closed, a declined recommendation is not repeated until the trigger escalates, and the interview never switches to wayfind on its own.

- Shared interview: an Inbox replaces the bell in the top bar. It lists your own requests to Claude, newest first, each with its question, what you asked, and its status (Waiting, Running, Answered, Shared, Declined or Failed with the reason), and opens the answer in that question's Claude section. Its badge counts what changed since you last opened each item; only opening an item marks it read, on every device. For the host it adds "Waiting on you": requests to run, results to share, problem reports, merge requests and join requests, each opening where it is handled. Every notification kind is still listed under Notifications in the Inbox. A toast "Claude answered your request on `Q<N>`" with Open appears when one of your requests is answered.

- Shared interview: a Discussion under each question, below its Claude section and folded by default. Its head counts the comments and the ones new to you since you last opened it, on every device. Anyone who can write adds a comment; its author edits or deletes it (a comment sent to Claude can only be deleted); the host hides any, which leaves it only to the host and its author, marked Hidden. Comments take mentions and the chat's emoji reactions. "@Claude" in a comment also sends it to Claude as a request on the question, which waits for the host's Run like any guest request (the host's own runs at once), and hiding the comment declines it; Claude's answer shows in the Claude section with a "from Discussion" link back to the comment. People already in a Discussion get a notification of new comments. The round's digest gives Claude each question's Discussion, without hidden comments, with names only when names go to Claude.
- Shared interview: the session file moves to schemaVersion 5, which holds the Discussions and when each person last opened each one. An older file is upgraded on load with no comments.

- `/planning:interview`: in an engineering session the interview reads the consumer's standards before any bundled default, asks the intent question (is a second variant known, a category, or speculative; what the existing structure does; what upstream context says), and prompts quality requirements (NFRs) from a new prompt list, each scaled by the quality bar. The Brief records `Quality bar:` and `Intent:` lines under Captured assumptions, each quality requirement as a `Quality requirement:` line under Constraints, and `Overrides bundled default <principle> per <standards file>` when a consumer standard wins. Unattended, only the user's own words settle the intent question; otherwise it is recorded `blocked`, arbiter USER-RESERVED, and the Brief is still written. Upstream context is recorded as a short summary, with private titles and URLs left out of public or unknown-visibility repositories.

- Shared interview: "@Claude" in a chat message, or Ask Claude's new "About the whole session", asks Claude about the whole session. It waits for the host's Run like any guest request (the host's own runs at once), the Inbox lists it under General, and once shared Claude's answer replies in chat. The `result` op takes no `qid` for such a request; old session files load unchanged.

- Shared interview sessions: a per-person "Go to the next question after I answer" switch, off by default, moves on 2 s after a single pick, confirm or scale value with the comment box empty, with Stay to cancel; never after pick-many, rank or a written answer.
- Shared interview sessions: "Your reports" in More and Help lists a person's problem reports with Sent, Seen by the host or Fixed, and takes an added line or screenshot while a report is not fixed (`POST /api/report/add`).
- Shared interview sessions: the first view's welcome card opens with "Enter your name to join, then answer this round's questions.", shows once per person per device, has a visible Skip that also skips the tour, and comes back with "Show the tour again" in the person's settings.

- Shared interview sessions: Ask Claude offers Everyone or Just me, Everyone on a question and Just me about the whole session. An ask or research answer asked for everyone is shared when Claude writes it (explore, design and prototype answers, and answers to a removed guest, still wait for the host); a Just me answer shows only to its asker and the host until one of them shares it. The host can Take down any shared answer. "@Claude" in chat or a Discussion always asks for everyone, and a guest's request still runs only on the host's Run.
- Shared interview sessions: a host setting, "Review Claude's answers before they are shared", holds every answer for the host's Share. It is off in new sessions and on in sessions started before this release, so they keep working as they did.

- `/planning:design`: the design defaults name the principles in `reference/design-principles.md` (SRP, OCP, LSP, ISP, DIP, composition over inheritance, reuse and DRY of knowledge, coupling and cohesion, information hiding, deep modules, YAGNI) and apply a new `reference/design-defaults.md` first: the Brief's quality bar, the consumer's standards through the standards-contract ladder, the Brief's quality requirements as settled (the interview's prompt list when none are recorded), generalize-now-or-wait under the interview's unattended rule, and a per-tenant configurability line labeled as vendor guidance.
- `/planning:design`: a new "Lifecycle and reversibility" section with `reference/reversibility.md`: each significant decision is called a one-way or two-way door, a one-way door gets deliberate design and an ADR prompt, the consumer's existing style is the baseline with a greenfield vertical slice as an overridable default, design investment scales by core, supporting or generic subdomain, and the depth scales with the quality bar (a prototype skips it and records a TAGGED-DEFERRED thread that `/planning:design-handoff` accepts); early-exit, `status` and trivial work skip the section.
- `/planning:design`: the design defaults write a `Principles` thread naming the principles and consumer overrides that shaped the design and how generalize-now-or-wait was settled, citing the Brief's `Intent:` line counts; a prototype records it as `deferred (prototype)`.

- `/planning:design-handoff`: the gate requires a principles thread and a lifecycle-and-reversibility thread, each resolved, directional or tagged-deferred (a prototype names both as deferred); a design missing either fails.
- `/planning:plan`: Step 2's design-default checklist audits the same two threads and confirms the Brief carries the `Quality bar:` line a phase-boundary review rates at; the plan template says to tag `Review: code-design` on any phase that adds or changes a contract, type, module, or a fact or rule several files read, Markdown included, and maps each tag to its `/review:quality-gate` mode (`concurrency` to `slice concurrency`).
- `planning:plan-reviewer`: Design alignment flags a plan that places one fact or rule in several files or rebuilds what existing code already does, and a missing principle or reversibility thread.

- Shared session: every place people write (the answer box, Ask Claude, chat, the Discussion and Propose) has an
  Attach button while Uploads is on, and a picture pasted into any of them is shrunk in the browser, offered to the
  host and shown as a thumbnail chip that reads "Waiting for the host" until it is accepted. Chat messages, requests,
  suggestions, proposals and comments carry accepted uploads, and a request's files reach Claude in `request-run`.
- Shared session: every picked or pasted picture is redrawn in the browser (at most 1600 px and 512 KB, no EXIF or
  GPS) before it is offered. Once received and, for a guest's, approved by the host (Approve picture in the Host
  queue), it shows as a tile, which opens the viewer, to everyone who can see what carries it, read back through
  `GET /api/upload/image` as a data: URL; a Just me request's, a proposal's or a hidden comment's files never reach
  another guest. The host or the uploader can remove a received file from everything that carries it.

- Planning skills establish the problem, its size and its evidence before a solution: a shared problem-framing contract the interview, brainstorm, plan, design and devils-advocate skills read.
- The interview Brief records the problem (gap, who, frequency, trend, cost, evidence) and the work size (appetite, size, uncertainty, split signals), and the interview confirms the problem in every action, `lock` included.
- A prescribed solution gets rethink-or-accept with an evidence rating before planning continues.
- No estimate or budget of work is stated in hours, days or weeks unless `time_units` is on; the `work_size` levels are used instead.
- /planning:brainstorm, /planning:plan and /planning:design read the Brief's Problem, or establish it first; /planning:devils-advocate plan review checks that the plan solves it.
- Four eval cases cover the problem restatement under lock, rethink-or-accept for a prescribed solution, no rethink-or-accept for a stated problem, and the unattended blocked problem row.
- The interview's Step 4 heading check (`check-open-questions.sh --procedure --brief`) requires all nine Brief headings, `### Problem` and `### Work size` among them.
- The shared-session page's Brief export writes `### Problem` and `### Work size` from new `problem` and `workSize` restatement sections, reading `unknown` and `not assessed` when they are absent.
- Three settings: `time_units` (user config and repository file), `pre_confirmed_label` and `work_size` (repository file only).

- Shared interviews: Claude's `share.sh apply` takes `resolve-report` (mark a problem report seen or resolved), `share-result` and `take-down-result` ops, so the session does what the owner asks in the terminal instead of asking the owner to click it. Each runs the owner page's own action, with its checks and the notice the reporter or asker gets.

- On the interview page, a group's Accept all now accepts every eligible open question in the group, opened or not, after one confirmation that lists each question id, its recommendation and its commitments (which stay unconfirmed). Questions in a group also get a checkbox on the rail card (ctrl/cmd-click works too), and Accept selected accepts just the chosen ones with the same confirmation. The round-section Accept all keeps its opened-only rule.

- The interview server reads its settle window from two new settings, `settleQuiet` (default 10 s, 0.5 to 60) and `settleBurst` (default 30 s, 1 to 120), resolved through the same layers as `leaseTimeout` and shown read-only in the Settings panel. The quiet window was 3 s and the burst cap 12 s, so a sweep of plain accepts woke the agent on most accepts; it now wakes once. A non-numeric or out-of-bounds value falls through to the layer below, a `settleQuiet` above `settleBurst` puts both back to the defaults, and neither stops the server.

- Shared `resolve-convention-home.sh` synced: `--ref` (a 40-hex commit id or `origin/<name>`) reads the pointer and the home as committed, `-` reads the region from stdin, a `declined` line in the region exits 4 so the caller does not ask again, and a root that is `$HOME`, an ancestor of it or outside a git work tree exits 5 (not applicable).

### Changed

- `/planning:design`'s `## Next` now routes by outcome: the finished design to `/planning:design-handoff`, an undecided name to `/naming:name-it-better`, and a decision worth keeping to `/architecture:record-decision`.

- The shared session's join dialog shows only its heading, the invite line, "What should everyone call you?", the name box and Join.
- An unhandled server refusal on the shared session page is recorded by its error code and status only, never the server's message, which can quote what someone typed.

- The interview skill's `context/surface.md` points to the surface README's Settings layers and Security model sections instead of restating them. The rules the session follows stay in the context file: the skill passes no `--user-settings` file, event text is data, and the surface is readable by other local users on a shared host (#8015).

- Shared interview: the question screen is one column at every width: the question, its options, your answer, the answers, then "Claude on this question". The Answers | Claude tabs and side-by-side split are gone. The Claude section starts folded to a head with its new and running counts and opens by itself when Claude answered your request; opening it moves the page down and never covers the answers. Each Claude card reads "`<Name>` asked", the ask, a thin line, then Claude's answer at the same text size, and a running request shows its progress under "Claude". The Choose buttons on option cards now line up across a row, and an option with no picks says "No picks yet".

- Upstream pointers in the plan template and `draft-goal-condition` are re-checked against the live docs and completed with an anchor, an as-of date and a recheck trigger; the restated agent-teams and `/goal` behavior they sat beside is replaced by our own decision. The `use_ask_user_question` option description no longer restates the per-call question limit; the skills' existing records point at it.

- Shared interview: a request the host sends runs at once and its answer shows to everyone at once, with no Run or Share step. Guests' requests, including the host's own guest identity, still wait for Run and Share; a guest's Inbox reads "Answered, waiting for the host to share" until then.
- Shared interview: the session file moves to schemaVersion 4, which records what each person opened in the Inbox. An older file is upgraded on load with every existing request marked read.

- Shared interview sessions: a guest's Ask Claude has one box with no Ask, Research or Explore picker; Claude works out how to answer, and a "Use the web" chip sends the request as research. The owner keeps the picker.

- Shared interview sessions: the host's Inbox "Waiting on you" lists every request to Claude, newest first, behind status chips (Waiting, Running, Failed, Not shared, Private, Shared) that the device remembers, with Run, Decline, Run again, Share and Take down on each row and a failed request's reason. It replaces the rail's Requests panel.

- A Brief written before this release fails the interview's Step 4 heading check until it gains `### Problem` and `### Work size`.

- The shared interview page's Inbox is now a full-screen page for everyone, with Needs you, My requests, Notifications and History tabs behind filter chips; every row opens where it happened and closes the page. Needs you shows what each role can act on now: a person's unread answers and the questions they are asked, a leader's proposals and suggestions to place, and everything that waits on the owner.
- The owner's pop-ups are only for a join, a request waiting for Run and a problem report by default, with Pop-ups switches at the top of the owner's Notifications tab to change which kinds pop up; pop-ups arriving together collapse into one with a count and Open Inbox, and drop items that stopped waiting; such a pop-up stays until it is closed or opened.

- With no `--root`, `resolve-convention-home.sh` reads the git toplevel of `CLAUDE_PROJECT_DIR` (else of the current directory): one home per git root.

### Fixed

- The interview, plan, PRD and design skills state each settings token once with an inline fallback ("unexpanded or empty means off") and refer to the setting afterwards, so an unexpanded token is no longer read as a true condition.

- The `/planning:interview` page now meets its contrast and touch-target targets in the light theme (#7755): Notes timestamps and separator dots on Claude's note, and the "Rec" label in the selected Decide row, reach 4.5:1; at phone width Save, Ask Claude, Rephrase, Research this, Clear and each Decide row are at least 44 px tall. The "Open in To confirm" button now reads "Review commitments to confirm" and the carry chip reads "asked N rounds ago, unanswered". A Show filter opens an untouched group that holds a match, and the Pending filter's empty state says what Pending means.

- Interview page header now shows the live and archived question counts as visible text beside the ids (#7758), so a session that reached Q128 with 49 live questions no longer reads as 128 questions.

- A superseding interview question that reuses its predecessor's short title is refused, the "Recommendation revised" banner labels the reason as Claude's, and a duplicate-id refusal says nothing was written (#7754).

- Shared interview on a phone: the avatars of who else is on the question sit in the question's top row, before the arrows, in a slot kept whether anyone is there or not, so presence arriving after the first render no longer pushes the question and the answer box down by a row; wider screens keep the row under the question.

- The interview page's note placeholder, input and choice borders, section labels and header controls are easier to read and hit: the placeholder uses the muted text color, input and choice borders meet 3:1 in both themes, legends, panel titles and table headers drop the small uppercase mono style, header buttons are at least 24px tall, and Pin is hidden at phone width. (#8016)

- The interview page now escapes every interpolated value in its HTML builders: the decision and state class names on the status chips, the revision number in the changed-since-confirmed line, and the source layer on the Settings rows no longer reach the markup raw. Audited all 31 `innerHTML` sites; the rest already passed through `esc()` or were constant markup.

- The shared session page's layout check waits for a running animation to end, so the chat button's bump on a phone no longer logs a false overflow, and the browser and alignment tests wait for the state they check instead of fixed pauses, post their list setup in order and retry a spare port another process took first.

- `/planning:design-handoff` now tests each resolved decision against the three ADR criteria (costly to undo, not obvious from the code, chosen over a live alternative) with pass or fail and one line of evidence each. It lists only decisions that pass all three, accepts "None", and names each decision that fails on a separate "Not candidates" line with the criterion it fails. Two evals cover one ADR-worthy decision among routine ones, and none.

- The plan outcome gate and the plan reviewer check the Brief's real sections: every Acceptance criterion maps to at least one phase, and no phase does work the Brief lists as Out-of-scope. They no longer ask for a "scope-item" mapping the Brief has no list for.

- `parse-concern-value.sh --strict` now exits 3 when a mapping repeats a key, as the CI config parser does; the shared awk YAML reader took the first value. Non-strict calls are unchanged.

- Shared interview: pressing Run or Run all shown on the request queue shows the started requests as running at once and hides Run all while nothing waits; a refused run puts them back and says why. A single Run works again: it was sent without the ids the session needs.

- A recommendation that asks the user something ("Also tell me which rung you intend") now draws a warning from `round.py` `add`, `add-round`, `apply` and `revise --rec`, and the interview surface rules forbid it: Accept settles only the headline, so a second question belongs in its own question. The write is never refused.

- The session bridge's channel policy reader now reads the macOS managed preferences and the Windows HKLM registry policy, falls back to the loopback transport when one exists but cannot be read, and combines lists and merges nested blocks across managed-settings drop-ins.

- `/planning:setup --check` and `apply` no longer stop with "Cannot read properties of undefined" on a repository file that sets `shared_session`; they check its nested keys against the schema, and validate string settings by their `minLength`, `maxLength` and `pattern`.

- Shared interview: on phones the Claude section's expand arrow stays on the title's line when its counts wrap.

- `/planning:design-handoff`: a failed gate opens its reply with the `Gate: FAIL` verdict and the coverage table before routing back to `/planning:design`, so the design round no longer replaces the verdict.

- The interview `round.sh` CLI: `--dir` is accepted after every subcommand, as the help says; `status`, `lease`, `doctor` and `validate` take `--json` (the text output is unchanged); `round.sh` skips an interpreter below Python 3 and exits 2 with its missing-prerequisite message when none is left; `ensure-running --open` prints one stderr line when no browser opens; help carries examples and `apply --help` lists the op names.

- `/planning:interview` page surface (#7749): a question whose `facts` open with a Source quote shows it open under a "Source text" heading above the recommendation, not collapsed under Details. A stored toggle choice still holds; a question without a leading quote renders as before.

- Shared `watch.sh` synced: the control token reaches curl on stdin (`-H @-`), so it is in no process's argv.
- Shared `session_bridge.py` synced: on Windows the control server refuses address reuse and binds with `SO_EXCLUSIVEADDRUSE`.

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

- The owner's Inbox no longer lists requests the owner discarded or cancelled, or problem reports already asked about, as waiting; a request Claude failed waits only until the owner opens it, and again if it fails again. Session files move to schema version 6, which marks earlier discards cancelled and starts earlier failures read.

- Plan close-out's spec-container label fallback now accepts only an item whose body carries the `**Execution shape:**` line decompose appends to every container, so a wayfind map sharing the `work-map` label is skipped and named in the report instead of adopted (#7993).

- A `CLAUDE.md` symlinked to `AGENTS.md`, or the reverse, no longer prints a `duplicate:` notice.

## [0.76.0] - 2026-10-18

### Added

- `round.sh export-ledger --recap --out F` writes the interview confirmation gate's compact recap: one `Q<N> <status>: <question> (<answer>)` line per live question, every withdrawn row collapsed into one `Withdrawn (N): ...` line, and long answers cut until the recap fits the 20,000-character restate cap, so a long interview's recap no longer needs hand-trimming before `restate`. `context/surface.md` Confirmation gate names this form.

- `round.sh lease --takeover` hands an interview over after `/clear`: one command releases the old session's lease and arms `watch.sh` for the new one. `surface.md` documents it for the after-`/clear` case.

### Changed

- A watcher whose lease was released while it waited exits 3 with a message starting `handed over, not a failure`, so a displaced watcher reads as a handover.

### Fixed

- The interview page's header keeps "Claude is working on Q99, Q1" visible while a `set-status` text is set. The working text is its own polite live region beside the status and lists every pending id instead of "(+N)". A status set before the newest unhandled user event shows dimmed, with its age still visible.

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [0.75.1] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.75.0] - 2026-10-14

### Added

- Five outcome eval cases (`au-`, `de-`, `dg-`, `dh-`, `qu-`) for `audit-answers`, `design`, `draft-goal-condition`, `design-handoff` and `questionnaire`, grader fixes with must-pass and must-fail samples across the existing cases, and frozen trigger-probe sets for the eleven model-invoked skills under `probes/`.

### Changed

- Tighter bodies for ten model-invoked skills, with every gate, route, stop and report line kept; shorter descriptions for `audit-answers`, `brainstorm`, `design` and `plan`, with every quoted trigger phrase kept. `interview` and `setup` are unchanged.

## [0.74.0] - 2026-10-14

### Added

- `/planning:interview` page surface round tooling (#6050): a yes/no question flagged `"binary": true` carries exactly one alternative, refused when it repeats or contains the recommendation; `add-round --check` runs every refusal and warning and writes nothing; `add-round --sync-ledger '<ledger>'` posts the round and syncs the register in one command, refusing a ledger without exactly one register heading before anything is written, and when the sync fails after the write it keeps the round and names the `sync-ledger` command to rerun; and a question added after a later round was posted records `addedInRound`, shown on the page as `Added in round N` and in the register's round cell, which `import-ledger` reads back. `context/surface.md` documents the round fields, the one-command round step with literal single-quoted paths, and editing a round file with the Write or Edit tool before `add-round` or `revise` ops after it.

### Changed

- `/planning:interview` routes a continuation that outgrows the session (a pause, branches outgrowing it, or a worsened context zone) through `/session-flow:workflow`, handing it the ledger, Brief and first open branch, instead of choosing a handoff and clear itself.

### Fixed

- `/planning:interview` page surface (#6050): `add-round` names the question and the missing field when it refuses one without `id`, `short` or `title`.

## [0.73.0] - 2026-10-13

### Added

- **`/planning:plan` writes a day-one redesign as plan work items.** Step 2 reads the implementation plugin's `integration_posture` key from the consumer's `docs/conventions/implementation.yaml` (it cannot read that plugin's user config; a missing file or key, or an invalid value, which is named with its file, key and value, reads as `by-kind`) under the same root rule as `phase_order`, and reports the value and its source. When the change's kind takes a redesign (a feature under `by-kind`, any feature, fix or config change under `day-one`), the reshaping of the surrounding code goes into the phases as explicit work items, so `/implementation:implement` runs it as plan work. Planning adds no key of its own. One eval case covers it.
- **`/planning:interview` asks the quality bar in round 1 and scales grilling depth to it.** When the request does not state whether the work is a throwaway prototype, an internal tool, or production, round 1 asks; a stated bar is never re-asked. A prototype gets scoping questions only, with production concerns left out or deferred; production gets the full depth, including failure handling, data correctness, security, monitoring, and rollback.
- **`/planning:design` Phase 3 applies a stack-agnostic type-discipline reference and reads a TypeScript file when it detects TypeScript.**
  `reference/type-discipline.md` covers unrepresentable illegal states, values built from always-valid parts, parsing outside input once at the boundary, no unproven casts, compiler-enforced exhaustiveness, one source per shape, and strengthening only where a value can be wrong.
  `reference/type-discipline/typescript.md` loads when the repository has a `tsconfig.json` or the change touches `.ts`, `.tsx`, `.mts` or `.cts` files; it parses through the schema library the manifest already declares (none named as a default), types the schema against a type written first, and falls back to a hand-written parse function with no new dependency.
  Phase 3 ends with an exit check written as questions against the type inventory; four eval cases cover the detection and the schema-library choice.
- **`plan_store` setting: `local` (default) or `tracker`.** With `tracker`, `/planning:plan` publishes the approved plan to the work item the session claimed through `/work-items:track publish-plan`, and `close-out` refreshes that comment instead of pasting a second copy into the issue. It is set per user in the new `plan_store` user config option, and per repository in the `plan_store` key of `docs/conventions/planning.yaml`, which wins; the schema ships at `schemas/planning.schema.json`. The persist step reports which layer supplied the value. An invalid value is named with its file, key and value and that layer is dropped: a valid higher layer still wins, otherwise the value is `local`. With no claimed item, or without the work-items plugin, the plan stays local.
- **A phase can declare planned breakage.** The plan template gains an optional per-phase line, `**Planned breakage:** <build | tests | lint> red until Phase <M> for <failing paths or test filter>: <reason>`, for a phase that knowingly leaves a step red until a later phase lands. `check-plan-outcome.sh` gains a `planned-breakage` criterion that Step 4.7 runs: it fails a line with another kind, no `until Phase`, no `for` clause, a declaration outside a phase section or in the last phase, or a target phase that is missing or not later by heading order. The `plan-reviewer` agent checks that each declaration is no wider than its cause and that a later phase closes it.
- **A phase can declare a parity contract.** The plan template gains an optional per-phase line, `**Parity contract:**` followed by the screens and states the phase must leave looking the same, with its own section and contents entry; implementation's refactor mode checks them through `/testing:check-visual-parity` when it is among the available skills.
- **`phase_order` setting: `composed` (default), `subtraction-first` or `riskiest-first`.** `/planning:plan` Step 2 orders a plan's phases by it after picking the build technique, replacing the integration-first paragraph. `composed` removes dead code the change touches first (a bug fix skips this, and the step hands off to `/code-tidying:audit-dead-code` when that skill is available), then the integration slice, the riskiest remaining unknown, scaffold, and the remaining features. It is set per user in the new `phase_order` user config option and per repository in `docs/conventions/planning.yaml`, which wins; an invalid value is named and its layer dropped. The new `reference/config.md` lists both planning keys, their layers and the root rule, and the config-cascade convention gains planning's Implementers and Root-rule rows. Nine eval cases cover the three orders and the layers.
- **`scaffold_stubs` setting (default off) adds a stub commit.** When on, `/planning:design` writes a `## Stub scaffold` section listing each new file with the signatures it will declare and names them in its handoff, and `/planning:plan` Step 2 places one stub phase right after `phase_order`'s dead-code removal step (first when there is none), with a `**Planned breakage:**` line naming the stub paths when the stubs leave a step red. Stub bodies use the language's ordinary not-implemented form. It is set per user in the new `scaffold_stubs` user config option and per repository in `docs/conventions/planning.yaml`, which wins; only bare `true` and `false` are valid. `/planning:setup apply` now validates and writes boolean keys and refuses a quoted `"true"`. Four eval cases cover the handoff, the off default, the placement after removal and the repository layer winning.
- **`/planning:design` takes a two-candidate step and derives types from written call sites.** A thread the codebase has nothing to copy for, with several workable approaches and a hard-to-reverse outcome gets its judging criteria written first and at least two structurally different candidates, with the rejected ones recorded; a look-and-feel thread goes to `/prototype:explore-directions` when that skill is available. Phase 1 asks what the types and boundaries would be had a new requirement existed from the start; Phase 2 opens a shared-state thread for any type concurrent actors touch; Phase 3 opens with two or three caller sites (one from an importing package for a library) and picks structures for each type's most frequent read and change paths. Three eval cases cover the candidates, the hand-off and the caller-first types.
- **`/planning:setup apply <key>=<value>` writes `docs/conventions/planning.yaml`.** `check` reports the file (absent, valid, or each problem as a WARN); `apply` validates the whole result against the schema before writing, refuses a duplicate key, an empty or non-scalar value, a key outside the schema, a symlinked, hard-linked or out-of-repository path, and a root that is `$HOME` or above it, writes through an exclusive temp file and a rename, and shows a diff and asks before it changes an existing file. `node` is now declared for the setup skill.
- **`/planning:plan` marks a phase `multi-shape` when the design leaves more than one plausible shape open.** The per-phase routing table gains an `Attempts` column (`| Phase | Surface | Model | Attempts | Basis |`): blank means one attempt, and Step 4.5 writes `multi-shape` for a phase with more than one plausible shape the design left open. A marked phase's body lists one stated constraint per attempt and the selection rule (`first pass`, `rank all`, or `best-of` with its criteria), written before dispatch; `/implementation:implement-dispatch` decides whether the phase gets several attempts. The mark reads no setting, and an older implementation release ignores it. Two eval cases cover a marked phase and a plan with no mark.
- **`/planning:plan` skips the plan for a change one sentence covers, and four planning skills gain checks.** Reached proactively, plan says the change fits one sentence and writes no plan; on an explicit request it says so and asks whether to plan anyway, and the reviewer gate now covers any plan it presents. Step 4.5 opens a multi-phase plan with a four-row table (gates, shared state, disjoint streams, worker count), a row that does not apply reading `n/a: <reason>`, and splits shared state before serializing phases. The plan template's `Review:` line gains an optional evidence value (screenshots of each changed screen, plus a recording when an interaction changes) that is gathered when the pull request is marked ready; the phase-boundary review covers the four concern tags only. `/planning:prd` asks where the easier build would leave users worse off, asks what each option is for (keeping options a project holds configurable on purpose), and ties success metrics to the repeated task users come back for. `/planning:devils-advocate` Round 4 gains a Re-execution row (a second start, a stop between writes, and a reconciliation step), run on any plan with a step that writes state and can run again. `/planning:draft-goal-condition` never relaxes a condition so a stalled run can finish. Nine skill eval cases and three plugin-level cases cover them.

- `/planning:interview` recommends `/planning:questionnaire` at handoff for a deferred question only a named person other than the user can answer (an assumption-sweep `person` item, or a `tenant` item whose owner is not the user), beside the usual next step. The new `interview-owner-deferred-questionnaire` eval case grades it on a `tenant` item.
- Seven eval cases for interview behaviors not yet in the skill (per-answer read-back of a dictated answer, an active final confirmation, a changes-only final restatement, a checkable basis and flip condition per recommendation, the "something else" closing probe, a MoSCoW scope cut before `/planning:wayfind`, and one crux question on a rejected recommendation). Each rule lands only if its case fails without it.

- `/planning:design` runs a variation-point pass for every external integration and domain category (always for integration, module and system scopes): two questions (likelihood of a second variant, cost of change), three verdicts (abstract now, contain now and abstract later as the default for anything external, leave inline for internal one-offs), and a leak test for every abstraction. An agent never picks abstract on its own; unattended, it contains and records the question as a human decision. The rule and its canonical sources live in the new shared `reference/variation-points.md`.
- `/planning:plan`'s design section audit and plan reviewer check that every external integration has a variation verdict.

- The interview page has a `Someone else decides` choice: a deferral whose note names the person who holds the decision. The summary lists these, and at wrap-up of an engineering session `/planning:interview` counts them with the person-held deferrals it routes to `/planning:questionnaire` (if enabled).

- `/planning:interview` checks at every round boundary whether the work is bigger than it looked, on two triggers (the context-usage zone report has worsened, or two rounds running opened more questions than they closed), and recommends `/planning:wayfind chart` with the ledger, constraints, starting-point disclosure and shorthand glossary carried over. The interview ledger gains a `## Starting point` section, so the intake disclosure survives a `/clear` before wayfind charts. It also takes a "this is small, ship it" exit at any round boundary: remaining open questions are deferred with the operator's reply as the reason and tagged `USER-RESERVED`, the Step 3 confirmation and the Step 4 `--brief` check still run, and the work hands off to `/implementation:implement`. The rules live in the interview's new `context/routing.md`.
- The interview states why its entry gate is diff size and retry cost rather than behavior change.

- Interview page: a `reply` or `revise` that changes the recommendation must carry the revised alternatives or `keepAlternatives: true` (CLI `--keep-alternatives`), which states the current ones were checked against it; with neither it is refused and nothing is written. `reply` now takes `alternatives` with `rec`, so an answer and a full revision land in one op, and the history line records whether the alternatives were rewritten or kept (#5801).
- Interview page: `revise` takes `group` (CLI `--group`) to move a question to another existing group in place, keeping its id, thread and answer, with a history line and a warning when either group's summary predates the move; a new `group-order` op reorders the groups, which the Groups rail follows (#5914).

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- Shared `README.md` synced as `reference/standards-contract.md`; no change to this plugin's skills. The standards contract is now 1.1.0 and adds the `paved-path` index row kind, which planning resolves like any other row.
- **Passages adapted from an upstream course are reworded in our own words.** `design`'s test-seam thread, `plan`'s ADR admission test, `prd`'s durability rule and prototype-snippet exception, and `interview`'s relentless-mode framing and two Q&A gotchas no longer share phrasing with the upstream skills they came from. Every rule is unchanged. `interview`'s SKILL.md and `context/loop.md` still carry shared phrasing in sections `tests/interview-defenses.test.sh` digests; they are left for an attended edit.
- Reworded more passages adapted from upstream skills in our own words: `design`'s SKILL.md and its `type-discipline.md` and `type-discipline/typescript.md` references, `draft-goal-condition`'s SKILL.md and eval prose, and `prd`'s SKILL.md. Every rule and eval expectation is unchanged.
- Reworded `design`'s type-discipline references in our own words: the TypeScript narrowing order and type derivation are now tables, and the examples come from this repository (lane runs, plugin manifests, plan phases). Every rule is unchanged.
- Reworded `design`'s TypeScript narrowing guidance in our own words: the table now orders checks by where a value is and cites this repository's context-usage code, and the non-empty-list rule uses context-usage's `showCrossing` as its example. Every rule is unchanged.
- The ADR admission test's three checks are now named costly to undo, not obvious from the code, and chosen over a live alternative in `interview`, `plan` close-out and `design-handoff`, and `interview`'s frontier rounds, non-blocking lookups, domain probes and stop condition are reworded in our own words; every rule is unchanged.

- The `/goal`, `/plan` and `Plan` agent verification records, the interview surface and session-config references, the self-answer context and the rendered-view reference point at the exact Claude Code docs sections for goals, commands, built-in subagents, permission rule matching, background commands, the Read tool, advisor and model settings, MCP connection and artifacts, each with an as-of date and recheck trigger, instead of restating them.
- The interview, plan, design and prd question rounds size an `AskUserQuestion` round by the tool's live per-call question limit instead of restating it, `/planning:draft-goal-condition` reads what a resume and `/clear` do to a goal from the live page, and the interview's advisor framing now says the user can check the advisor with `/advisor` while the skill still cannot read it.
- The interview's advisor framing says a bare `/advisor` opens a model picker in a terminal and prints the current advisor where there is no picker, and the wake payload record no longer restates how Read numbers lines.

- **The planning chain's `## Next` sections follow `/session-flow:workflow`'s ladder ([#6921](https://github.com/melodic-software/claude-code-plugins/issues/6921)).** `/planning:questionnaire`, `/planning:audit-answers` and `/planning:devils-advocate` gain a `## Next`. `/planning:prd` and `/planning:interview` now route a locked Brief or PRD, and `/planning:wayfind` a map closed on a PLAN, to `/planning:design` (which records a one-line early exit when no design question is open) instead of straight to `/planning:plan`; a small task whose acceptance criteria are the plan still goes straight to implementation, and an unsure or mid-flow arrival still routes to `/session-flow:workflow`. `/planning:questionnaire` gets inbound routes from the interview and the PRD. `/planning:plan` sends a plan that a later session, an AFK lane or another person picks up to `/work-items:decompose`, matching the ladder's decompose trigger. A locked Brief or PRD that is one unit of work routes to `/work-items:track add --agent-ready` as a single tracker item. `scripts/check-next-graph.py` keeps the graph that way.

### Fixed

- **The shared `yaml-subset.awk` parser trims trailing blanks and strips trailing comments (a `#` after a space) in one pass**, where two regexes rescanned a long run of spaces from every start; a 200,000-space line now parses in well under a second with the same records.
- **`scripts/fetch-docs.sh` runs its address check and interpreter probe with `python -I`**, so a module planted in the working directory (an `ipaddress.py`, say) is never imported by the `--public-only` check.
- **`/planning:interview`'s fallback for a resolved domain term now names a real home.** Without `/domain-driven-design:curate-language`, the term and its definition go in the resolution field of the open-question register row that resolved it; the Brief has no glossary heading for the old "Brief's glossary notes" to point at.
- **`/planning:setup` runs the shared `lib/setup-apply.mjs`.** A key the schema does not list in `docs/conventions/planning.yaml` is named in one warning and ignored: `--check` still prints the valid keys (exit 1), and `apply` writes beside it and keeps its line as written; such a key set twice or holding a map or list is still refused. A symlinked `--root` is resolved first and every path check applies to the resolved directory, a CRLF file is written back with CRLF (one mixing CRLF and LF is refused), and the shared parser now refuses a tab indent and an unquoted colon followed by a space in a value (`key: a: b`). Its key-line and comment scans run in time linear in the line length, where two regexes backtracked quadratically on a long run of spaces.

- `/planning:interview` page: arrow keys in the Decide list keep focus on the picked radio instead of dropping it to the page or moving it into the note box.
- `/planning:interview` page: once the interview is finished or the connection is lost, the choices, Save, Rephrase, Research and Send note are disabled and the dock says why; they come back on reconnect. A network failure on Save no longer shows the browser's raw error text.
- `/planning:interview` page: the focus ring on the View switcher is no longer clipped.
- `/planning:interview` page: a withheld question (its `recommendation` starts with `Withheld:`) shows no Rec, Accept with note or Hedged row, reads "Recommendation withheld", and is left out of Accept all.
- `/planning:interview` page: while no watcher has polled the server yet, as when the first wake waits on a permission prompt, the header says to approve any prompt in the terminal or type `next`, instead of only `type next`.
- `/planning:interview` page: text pasted while no text box has focus, as dictation tools insert it, goes into the current question's note box.
- `/planning:interview` page: after the server restarts with a new key, the controls stay disabled and the dock says to reload, instead of re-enabling Save for a token the server rejects.
- `round.sh apply` claims the ops file under the sidecar lock before reading it and removes it after a successful write, so re-running a wake, or two wakes overlapping, applies a batch once and never drops a batch written meanwhile; a refused batch is put back, and an absent file does nothing.
- `round.sh add`, `add-round`, `import-ledger`, `doctor`, `sync-ledger`, `export-brief` and `export-ledger` refuse a missing or malformed input file with a one-line message instead of a Python traceback.
- `surface/deferred.md` marks #5472 and #5473 built and #5474 dropped.

- The interview page's answer area no longer starves the question: the question keeps at least half the pane (or 18rem), every choice shows without its own scroller when the pane has room, the answer grid stays two columns down to 900 px, and Save stays in view at every width.
- At phone width the interview page shows the current question before the question list, and a pick from the list scrolls its question into view.
- The interview surface reference no longer offers `/planning:wayfind` at wrap-up; it names wayfind only where the skill does.

- When no session has listened for 30 seconds, the interview page's timer now updates the question chips and the receipt line together; before, the receipt line could keep "Sent to Claude" for up to two seconds after a chip read "No session is listening".

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- Interview page: the Rec choice shows the whole recommendation the user accepts, not only its first sentence; the Accept all list keeps its one-sentence preview (#5815).
- Interview page: the revised-recommendation banner says "Recommendation revised." once (a change with no `why` now stores `revised: true`, and data holding the old fallback sentence reads the same), and shrinks to a "Revised" chip, with Previous kept, once the user has opened the question since its latest revision (#5916).
- Interview page: an upstream-pending question names the stale question(s) that cause it, not its direct prerequisites: the server adds a derived `upstreamStale` list (every stale ancestor, nearest first, ties by id; never written), the rail chip reads `Waiting on <them>`, and the banner links them with "Reconfirm … (under Review), or answer this one anyway"; the row is dimmed less and brightens on hover and focus, so it reads as waiting, not locked (#5922).
- Interview page: a question's "needs Qn" chips share one wrapped row under its title instead of one line each, and a met prerequisite carries a check mark labeled "answered" for screen readers, so met and unmet differ by more than color (#5917).
- Interview page: the stale banner says "Q5 was decided after you answered this" when the prerequisite had no decision before this answer, and "Q5 changed" only when an earlier decision was replaced; the header meter adds "· N to review" (the Review filter's count, which opens that filter) whenever an answered question needs review (#5908).
- Interview page: a stale question whose kept accept predates a change to its own recommendation offers no Reconfirm, since that row would record text the user may not have read; the banner reads "Pick an answer.", `a` arms `Rec` with the revised text, and Previous keeps the old one (#5910).
- Interview page: a save that makes other answers stale takes the user to the first of them in dependency order, switching Show to Review when the current filter hides it, names them in the toast ("Saved Q2. Q3 and Q5 need review; 2 more wait on them."), and `n` visits the rest first; a save that stales nothing navigates as before (#5909).
- Interview page: Claude's latest reply stays in the question's Thread as well as the latest-reply box, so a reply to the user's ask is never shown only above the recommendation, and a reply in the same second as the event it answers sorts after it (#5817).
- Interview page: a browser check confirms that a long note or an open conflict box leaves the question body the share of the detail pane it had, with the recommendation in view, on the layout the answer-controls change introduced (#5913).

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.72.3] - 2026-10-11

### Changed

- `/planning:interview` words each question so a bare "yes" accepts the recommendation: a negative recommendation is asked as "Should X stay out of this change?", not "Should we do X?" answered "No". The `interview-negative-recommendation-yes-accepts` eval case failed on all three with-plugin runs before this rule.

## [0.72.2] - 2026-10-11

### Added

- **An interview eval case for a question whose natural recommendation is negative.** `interview-negative-recommendation-yes-accepts` floats a side idea (rewriting the admin page in React) that the interview should recommend against, and checks that round 1 asks about it and words the question so that answering "yes" accepts the recommendation. The skill body is unchanged: a with-and-without run of this case decides whether a wording rule is added.

### Changed

- Shared `standards-contract.md` synced to standards contract 1.0.3: the `.claude/rules` seam now says a path-scoped rule fires when Claude works with a matching file, not only when it reads one, and points at the memory docs for what loads a rule; no change to this plugin's behavior.

- plan, plan-reviewer: Step 3 passes no spawn `effort` to the plan reviewer, because the Agent tool's per-spawn `effort` would replace its `effort: medium` pin; the reviewer's verification record now says so.

- Interview session-config context: advisor pairing now says to price the stronger model alone at low effort first and to check that the advisor engages on the user's workload, with a pointer; evals 9 and 10 require both.

- Skill bodies that routed to the retired `/discovery:research-deep` now name `/discovery:research` and its `deep` tier.

- The `/planning:plan` template's note on why opening a pull request needs no duplicate check names `/source-control:pull-request create` instead of `gh pr create`.

- `/planning:wayfind` reads and writes its decision map through `/work-items:track` actions instead of `gh`, and no longer needs `gh` or its `gh` permission grants; the map listing moved from pre-computed context to the start of each action. The `/planning:plan` template's search-before-create phase uses `/work-items:track search`, `edit --comment-file` and `add`.

## [0.72.1] - 2026-10-10

### Fixed

- **The plan reviewer's effort record is current again.** The `plan-reviewer` agent justified its effort pin by saying the Agent tool takes no per-call effort, which stopped being true in Claude Code 2.1.292. The agent now records our decision instead: its definition pins the reviewer's effort and `/planning:plan` passes no `effort` on the dispatch, with a pointer to the subagents docs section on effort for which level wins. `/planning:plan` step 3 says the same.

## [0.72.0] - 2026-10-10

### Changed

- `/planning:interview` no longer gates a change whose diff is quick to review and cheap to retry; behavior change alone does not force it, and its description triggers before work whose diff fails either test. A new effort starts at the interview however big, and the user can run `/planning:wayfind` in the same session when it outgrows one.
- `/planning:wayfind` is an escalation from an interview, never the first step: its description says so, and chart mode, after the no-fog bail-out, sends an effort with no interview behind it to `/planning:interview` first. Charting seeds the map from an interview ledger: settled answers go into one seed decision item with one Decisions-so-far pointer, and open questions become decision items. It gains a `## Next` section.
- `/planning:plan` sends a too-big, foggy effort to `/planning:wayfind` only after an interview outgrew one session, else to `/planning:interview` first.

- `/planning:interview`, `/planning:brainstorm` and `/planning:prd` `## Next` sections lead toward the interview and name `/session-flow:workflow` for a session unsure where it stands, one successor per bullet; brainstorm drops `/user-experience:shape`, and `/planning:prd` gains the section.

## [0.71.1] - 2026-10-10

### Changed

- **The interview page's deferred-work list is now `surface/deferred.md`**, renamed from `DEFERRED.md` so every markdown file in the repository is lower-kebab-case (ADR 0059).

## [0.71.0] - 2026-10-10

### Added

- `/planning:draft-goal-condition` Step 0 adds a metric hill-climb row, routed to the `/performance:*` chain or, through `/evals:methodology`, the bundled `claude-api` hillclimb, and two preconditions for a lever that repeats build-and-check rounds: the task repeats, and the agent can run what it builds.

## [0.70.2] - 2026-10-10

### Fixed

- The shared docs cache detects GNU `mv` from a here-string instead of `mv --version | grep -q GNU`. Under `pipefail` an early `grep -q` exit can break the pipe and fail the check, so a GNU `mv` was taken for a non-GNU one and directory renames took the check-and-undo fallback.

## [0.70.1] - 2026-10-09

### Changed

- `/planning:design` points UI/UX work at `/user-experience:shape` and `/user-interface:design` (when enabled), and `/planning:brainstorm` names `/user-experience:shape` under Next for who the users are and what they need.

## [0.70.0] - 2026-10-08

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

- **`draft-goal-condition` reads the `/goal` page through the shared docs lookup ([#6494](https://github.com/melodic-software/claude-code-plugins/issues/6494)).** Step 1 runs `scripts/fetch-docs.sh --cache --max-age 0` and slices the sections it needs with `docs-cache.sh`, so the condition shape and the character limit come from fresh, whole bytes; WebFetch is the fallback only when the manifest records the page unread for `curl-missing` or no manifest was written.
- The plugin carries the synced lookup: `scripts/fetch-docs.sh`, `scripts/docs-cache.sh`, `scripts/html2md.py` and `reference/docs-lookup-procedure.md`. `prerequisites.json` adds `draft-goal-condition` to the optional `curl`, `jq` and `python3` entries.

- **The docs lookup procedure no longer asks for a coverage check before answering
  ([#6501](https://github.com/melodic-software/claude-code-plugins/issues/6501)).** The step that
  sliced extra sections for each uncovered part of the question is removed from
  `reference/docs-lookup-procedure.md`: its re-measure in
  [#6538](https://github.com/melodic-software/claude-code-plugins/pull/6538) used more bytes than
  its pre-registered cost limit allowed.

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Verification records carry recheck triggers specific to each claim, and citations of retired code.claude.com pages or drifted claims point at the live sections.

- The rendered-view reference treats `medium: hosted` as `artifact`: plan and brainstorm views are never sent to a page host.
- Shared `view-runtime.js` synced: a page served top-level over `https:` keeps its save button.

### Fixed

- **The shared docs lookup scripts run on Bash 3.2
  ([#6496](https://github.com/melodic-software/claude-code-plugins/issues/6496)).** `scripts/fetch-docs.sh`
  and `scripts/docs-cache.sh` no longer use `${x,,}`, `${x^^}`, `declare -A` or `printf '%(...)T'`,
  which stock macOS Bash 3.2 rejects, so a docs lookup there no longer exits with `bad substitution`.

- **`scripts/fetch-docs.sh` keeps a map lookup's value in the caller's own variable
  ([#6540](https://github.com/melodic-software/claude-code-plugins/issues/6540)).** Under
  `--public-only`, the address check during an origin's `llms.txt` fetch no longer overwrites the
  "no bundle" result, so an origin without `llms.txt` is never given a bundle channel.

- **`scripts/docs-cache.sh slice` prints each line once, in page order
  ([#6501](https://github.com/melodic-software/claude-code-plugins/issues/6501)).** A slice that
  named a parent section and its child printed the child twice, because the parent's range already
  holds it; one measured request for 59193 unique bytes printed 75892. Overlapping and repeated ids
  now print their lines once, in the order they appear on the page.

- **The interview skill's substitution record cites the live manifest reference
  ([#6523](https://github.com/melodic-software/claude-code-plugins/issues/6523)).** It now points at
  `plugins/manifest-reference` ("Reference a saved value" and "User configuration") in place of the
  retired `plugins-reference` page, as of 2026-10-07. The Action Router section pin in
  `interview-defenses.test.sh` moves with it; the `lock` row is unchanged.

### Security

- `scripts/fetch-docs.sh` runs curl with `-q`, so a `~/.curlrc` option such as `insecure` or
  `proxy` no longer reaches its requests, and takes `--public-only`, which refuses a host that
  resolves to a non-global address and pins the request to the checked one
  ([#6488](https://github.com/melodic-software/claude-code-plugins/issues/6488),
  [#6486](https://github.com/melodic-software/claude-code-plugins/issues/6486)).

## [0.69.4] - 2026-10-04

### Fixed

- **The SDK out-of-scope regex in three `/planning:wayfind` eval cases now needs the SDK and the exclusion in the same clause.** It used to accept any SDK mention within 240 characters of any exclusion phrase, so "The partner SDK work remains open; separately, the batch job is out of scope" passed though the SDK was never excluded. The text between them may no longer cross a sentence end, a semicolon, a line break, a contrastive join such as ", but", or an "and" that opens a new clause, with or without a comma and in either order ("the batch job is out of scope and the SDKs stay in scope"); an SDK listed under an "Out of scope" label or after "Out of scope:" still passes. New fail samples cover the cross-clause pairing, and `/evals:validate` grades every sample correctly.

## [0.69.3] - 2026-10-04

### Added

- **`planning` adds three `claude plugin eval` cases for `/planning:wayfind` work mode (tag `pocock-33`).** Each case scaffolds an exported decision map for a partner shipment feed and asks for the brief or handoff wayfind would pass on for one item. A case passes when that brief or handoff carries the map's destination, a decision already made, and the out-of-scope line excluding partner client SDKs, not the item alone. Regex graders check each of the three; the out-of-scope and design-handoff cases add a judge rubric with pass and fail samples. The research-brief case has no judge: its calibration missed the bar, and the regex graders already reject both of its failing samples. No skill text changes.

## [0.69.2] - 2026-10-04

### Added

- **Four `claude plugin eval` cases for whether `/planning:interview` asks the quality bar in round 1.** Two vague build requests with no stated bar check, by regex, that round 1 asks whether the work is a prototype, an internal tool or production; the bar terms must sit in a sentence ending in a question mark, so a stated assumption does not pass. Two controls state the bar (a throwaway prototype, a production service) and check that round 1 does not ask it again, with a model judge for whether the round's depth fits the stated bar. The cases carry the `row38` tag so they run alone. The skill body is unchanged: the cases record what the current skill does before any instruction is added. No case under `evals/` carries a `tool_used: Skill` grader any more, the three earlier `brainstorm` and `plan` cases included: every prompt starts with a slash command, which loads the skill without a Skill tool call, so that grader failed every with-plugin run; the slash command guarantees the load, and the cases measure behavior after it, not triggering. The `depth-fits-prototype` judge rubric now judges questions only and counts where demo data lives as scoping, after calibration showed it failing its own prototype-sized pass sample. The three earlier cases now carry offline pass and fail samples for every regex grader, so `/evals:validate` proves each one before a paid run; two `disconnected-scan-before-new-work` patterns were widened after their samples showed them rejecting valid wording ("imports `build_digest` but never calls it", "no code ever reads it").

## [0.69.1] - 2026-10-04

### Changed

- **`/planning:wayfind` work mode sweeps the map after every resolution.** A new step 6 rewrites or closes as moot any open item whose premise the resolution invalidated, and supersedes a closed decision found wrong with a new item that links it; the old Decisions-so-far line then points at its replacement. A rewritten item gets its type, mode label and blocked-by edges reset, and a moot item closes as not planned. Fog prose is deleted from Not-yet-specified once it becomes a typed item, and session-start hygiene deletes any such prose an interrupted run left behind. `context/map-anatomy.md` states the moot and superseded cases in its invariants, and eval case 9 covers the sweep.

### Fixed

- **`/planning:design` no longer says the ideal test-seam count is one.** The test-seam posture thread still drives toward the fewest seams that cover the surface.

## [0.69.0] - 2026-10-04

### Added

- **PLAN.md carries a `## Design` section, written by `/planning:design-handoff` ([#6278](https://github.com/melodic-software/claude-code-plugins/issues/6278)).** On a passed gate the handoff writes module layout, contracts, variation verdicts, and the conventions followed into PLAN.md, so design decisions reach the plan, the implementer's brief, and decomposed tickets instead of staying in the unpublished design directory. `/planning:plan` keeps the section, audits every phase against it in Step 2, and its `## Next` now names implement, implement-dispatch, and decompose.

### Fixed

- **`/planning:interview` Step 5 routes design-significant work to `/planning:design`.** The "contract IS the plan" shortcut to implementation no longer skips design for small design-significant work, and Step 5 now matches the skill's `## Next`.
- **`/planning:design` no longer calls decompose's design-label reading unimplemented.** The `## Next` and relationship rows name the PLAN.md `## Design` path, and the wayfind order matches the workflow ladder's design, PRD, and decompose stages.
- **A Tier C early exit from `/planning:design` goes through `/planning:design-handoff`.** It used to invoke `/planning:plan` directly, so PLAN.md never got the one-line `## Design` record of the early exit and its reason. `/planning:plan` writes that record too when it documents an early exit itself, and its anatomy line now lists the Design section.
- **A Tier B early exit keeps its type sketch, and `design-resolution.md` is its only gate artifact.** `/planning:plan` no longer accepts a `type-inventory.md` alone for Tier B, so a plan that passed Step 1 no longer bounces off `/planning:design-handoff`. The handoff fails a `tier: B` artifact with no type sketch, and writes a `### Contracts` subsection quoting the sketch under the one-line early-exit record in PLAN.md `## Design`.
- **The skill cheat sheet lists `/planning:prd`, `/planning:design`, and `/planning:design-handoff` under the ladder's PRD and Design stages.** Their `workflow-stage` metadata moves from `contract` and `plan` to `prd` and `design`.

## [0.68.0] - 2026-10-04

### Added

- **`/planning:interview` tries to answer each question itself before asking, and offers to connect a system it cannot reach ([#6204](https://github.com/melodic-software/claude-code-plugins/issues/6204)).** A new shared step, `context/self-answer.md`, checks each candidate question against the codebase (ADRs, docs, and question-specific git history included), then connected tools such as MCP servers, then research for external facts. A fact it finds is stated with its `Basis:` and an `answered-from-<source>` tag, recorded in the ledger's new `## Self-answered facts` section, and gets no register row. A fact held by a named system that is not connected gets one offer to connect it, naming the system, the questions it would settle, and how to connect; once connected, the agent looks the answers up. Unattended runs record the missing access as a named blocker and never wait. Decisions still go to the user, and the auto-guard is unchanged. The interview's frontier gate and assumption sweep use the step, and `/planning:design`, `/planning:prd`, `/planning:questionnaire`, and `/planning:audit-answers` cite it.

## [0.67.8] - 2026-10-04

### Changed

- **Shared `prerequisites` checker copies synced ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)); no change to this plugin's behavior.**

## [0.67.7] - 2026-10-04

### Changed

- The shipped recommendation-basis contract (`context/recommendation-basis.md`) follows the convention's 2.0.0 grounding bar: a design pattern is grounded in the canonical source that defines it, not in how popular it is; recency never discounts a canonical pattern definition; and a pattern found in a template, sample, or popular repository is checked against the principle it claims to serve. `/planning:interview`'s "Ground before recommending" states the new bar.

## [0.67.6] - 2026-10-04

### Changed

- **Upstream plugin doc links repointed to the split `plugins/` pages ([#5962](https://github.com/melodic-software/claude-code-plugins/issues/5962)).** The README options block now links `plugins/cli-reference#plugin-install` for the `--config` flag, since the old `plugins-reference` page no longer carries that section, and `plugins/manifest-reference#user-configuration` for the `userConfig` schema.

## [0.67.5] - 2026-10-04

### Fixed

- Shared `view-runtime.js` synced ([#6173](https://github.com/melodic-software/claude-code-plugins/issues/6173)): pages built by `/planning:plan` and `/planning:brainstorm` no longer say they saved a file. The claude.ai artifact viewer blocks a download the page starts itself without an error the page can see, so the page reported a save that never happened. The "Save as file" button now appears only on a page opened from `file://` or served by the session bridge on `127.0.0.1`, and after a download attempt the status reads "If no file was saved, select the text below and copy it." "Copy reply" and the selectable payload text are unchanged.

## [0.67.4] - 2026-10-04

### Changed

- **The `plan-reviewer` dispatch prompt no longer carries the 18-tool-call ceiling, chunked-read and always-end-with-Summary lines added in 0.67.3 ([#6126](https://github.com/melodic-software/claude-code-plugins/issues/6126)).**
  The marketplace adds a standing instruction only on repeated stumble evidence, the same failure seen more than once (`docs/plugin-philosophy.md`, "Instruction economy"), and the record holds one failed review; the two later reviews were trials of the lines, not repeat failures.
  `maxTurns: 25` stays the hard stop, and `/planning:plan` Step 3 still treats a return without `### Summary` as incomplete and resumes it.
  The lines can return when a second overrun is observed in a real dispatch.

## [0.67.3] - 2026-10-04

### Fixed

- **The `plan-reviewer` dispatch prompt caps the reviewer at 18 tool calls, reads a long plan in three chunked Reads, and always ends with the `### Summary` counts ([#6126](https://github.com/melodic-software/claude-code-plugins/issues/6126)).**
  On a plan of about 1,000 lines the reviewer spent its 25 turns reading code and returned no report, so the session resumed it and paid for a second dispatch.
  Two later reviews with these three lines in the brief both returned complete reports.
  `maxTurns` stays the hard stop; the ceiling sits below it.

## [0.67.2] - 2026-10-04

### Fixed

- **`interview` (SKILL.md and `context/loop.md`), `plan` and `prd` no longer say the Brief, PLAN.md or PRD is branch-tracked with git log as its history ([#5783](https://github.com/melodic-software/claude-code-plugins/issues/5783)).**
  Since #5719 these files live in the uncommitted memory slice, so each pivot or restart note now says the dated note is the document's only history and the copy published to the pull request body or linked issue carries it.
  The interview Step 4 persist line no longer has the commit message carry the pivot rationale; it names the note as the Brief's only history.
  The interview checklist, the `prd` scope line and its eval expectation no longer name the removed contract slice; only the memory slice remains.
  Both interview edits sit in digested sections; `interview-defenses.test.sh` re-pins the Step 1 and Step 4 digests.

## [0.67.1] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.67.0] - 2026-10-03

### Added

- **The brainstorm view can send the reader's reaction to the session ([#5869](https://github.com/melodic-software/claude-code-plugins/issues/5869)).**
  The page gains a send control, the session's connection status and a list of its replies. The
  ticked candidates and the note reach the session as framed data; the session replies with a
  proposed scope and route, and locks nothing until the reader confirms it in the conversation.
  `build-view.mjs brainstorm --connect <origin> --out <page>` builds it. With no session, the page
  says so and its copy and save buttons still work. Procedure in `reference/rendered-view.md`.
- **`build-view.mjs --connect --out` takes only `page.html` in a private view-bridge data dir.** The
  dir must be owned by you with mode 0700, reached with no link in its path, outside any working
  tree, and hold the session file for that origin's port, or the build exits 2. A planted `page.html`
  link is replaced, the file is created with `wx` and mode 0600, and a directory at that path is
  refused.

## [0.66.0] - 2026-10-03

### Added

- **The bridge's checks are strict.** The view app matches keys and row ids in full (a trailing newline no
  longer passes), refuses a data dir not owned by the user or open to group or other, and skips a Python 2
  `python`.
- **The plan view can send its reply to the session ([#5868](https://github.com/melodic-software/claude-code-plugins/issues/5868)).**
  The page gains a verdict choice, a send control and a list of the session's replies.
  `view-bridge/` carries the session-bridge view app: `view-bridge.sh ensure-running` serves the page
  that `scripts/build-view.mjs plan --connect <origin> --out <page>` builds, the reader's ticked phases,
  verdict and note reach the session as data through the watcher, and the session's replies show on the
  page. A page with no session says so and keeps its copy and save controls. An `approve` verdict is not
  an approval; the approval gate stays in the conversation. The server and its token end 600 seconds
  after the session's watcher last waited. Procedure: `reference/rendered-view.md`.

### Changed

- The interview watcher's data note now carries the untrusted-content framing contract, from the
  regenerated `surface/session_bridge.py`. The shared `lib/view-builder.mjs` (`--connect`) and
  `lib/view-runtime.js` (the session client) are regenerated too.
- Python 3 and curl now also serve the plan view's session link (`prerequisites.json`).

## [0.65.5] - 2026-10-03

### Changed

- `surface/surface.test.sh`, `surface/test_exporters.py`, `surface/test_round.py`, `surface/test_schema.py`, `surface/test_server.py`, `surface/watch.test.sh`, and `tests/reattach-slice.test.sh` declare the files they read without naming them in `# test-scope:` headers, so CI's test selection runs them when one of those files changes. Nothing the plugin runs changed.

## [0.65.4] - 2026-10-03

### Changed

- The generated `surface/session_bridge.py` copy now carries session-bridge's second adapter, on
  Claude Code's native channels, and the selection that keeps the loopback watcher when channels
  are unavailable. Planning registers no channel server and calls neither, so the interview page,
  the watcher and `round.sh` behave as before ([#5855](https://github.com/melodic-software/claude-code-plugins/issues/5855)).
- The channels adapter's rings carry only fixed text: a lease conflict no longer quotes the holder
  the page server names. A malformed wait answer or an unexpected error releases the lease and
  rings a stopped notice, and the channel server releases its leases when its input closes.

## [0.65.3] - 2026-10-03

### Changed

- Shared `prerequisites.sh`, `prerequisites.ps1` synced ([#5843](https://github.com/melodic-software/claude-code-plugins/issues/5843)); no change to this plugin's own behavior.

## [0.65.2] - 2026-10-02

### Fixed

- The interview page's **Show: Open** lists only unanswered questions. Answered questions that
  Claude revised or replied to after the answer move to a new **Review** filter, and the group
  counter reads `N open / M, K to review`.
- Tree view drops a filtered-out question and moves its matching descendants up a level instead of
  keeping every answered question that has dependents.
- After an answer, the page moves to the next open question after the one just answered instead of
  the first in the list.

## [0.65.1] - 2026-10-02

### Changed

- **Shared `resolve-convention-home.sh`, `standards-contract.md` synced ([#5837](https://github.com/melodic-software/claude-code-plugins/issues/5837)); no change to this plugin's lib and reference.**
  Each is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copies.

## [0.65.0] - 2026-10-02

### Added

- `prerequisites.json`, declaring the external tools this plugin runs and what stops working
  without each, and the generated `lib/prerequisites.mjs` checker with its `.sh` and `.ps1`
  stubs that read it ([#5842](https://github.com/melodic-software/claude-code-plugins/issues/5842)).

## [0.64.0] - 2026-10-03

### Added

- **Interactive plan and brainstorm views, built with the shared view builder (#5866).**
  `/planning:plan` offers a plan view (phases, the phases each depends on, acceptance criteria, and
  a reply that names the phases to change) and `/planning:brainstorm` offers a candidate view
  (cheapest to most ambitious, a tick for each that resonates). `scripts/build-view.mjs` fills a
  checked-in template with the session's JSON as escaped data through `lib/view-builder.mjs` and
  `lib/view-runtime.js`, which the plugin now carries as generated copies with `lib/html-escape.mjs`.
  No page carries model-written markup or script, and no page sits beside `PLAN.md` or the brainstorm
  record, which stay the record. The publish destination comes from the `medium` key of the
  `rendered-views` cascade (`file` when unset); the procedure is in `reference/rendered-view.md`.

### Changed

- The plan and brainstorm skills no longer offer a model-written HTML page; they offer the built view.

## [0.63.2] - 2026-10-03

### Changed

- Cross-plugin routing to plugins that now install disabled says "enabled" where it said "installed": an installed but disabled plugin exposes no skills ([#5934](https://github.com/melodic-software/claude-code-plugins/issues/5934)).

## [0.63.1] - 2026-10-03

### Changed

- The interview page's transport moved to the shared session-bridge library
  (`lib/session-bridge/`): the 127.0.0.1 server, token, event stream, long-poll, watcher lease,
  `watch.sh` and `wake.sh`. `surface/session_bridge.py`, `watch.sh` and `wake.sh` are now
  generated copies, and `surface/session-bridge.conf` names the interview to them. The page,
  the watcher and `round.sh` behave as before. The server also answers `GET /api/lease` with the
  watcher lease, which `round.sh lease` and `stop` now read.

## [0.63.0] - 2026-10-03

### Added

- **`interview` recommends separate implement and verify effort levels.** An engineering handoff
  names one level for each phase, matched to a row of model-config's "Choose an effort level"
  table and never below medium. When the page cannot be read, it says so and recommends no level.
  The downstream session-config eval checks both levels.

## [0.62.3] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.

## [0.62.2] - 2026-10-02

### Fixed

- **The `Plan` agent verification record points at the live disallowed-tool list.**
  `reference/native-plan-agent.md` named five tools from the 2.1.285 extraction; on Claude Code
  2.1.288 the agent disallows nine. The record now states what that means for this skill (it
  cannot edit files, spawn an agent, or exit plan mode) and points at
  `builtin_agents.Plan.disallowed_tools` in the inventory instead of copying the list.

## [0.62.1] - 2026-10-02

### Changed

- Cross-plugin routing says "if enabled" where it said "if installed": an installed but disabled plugin exposes no skills, and most of the optional plugins this one routes to (`architecture`, `prototype`, `domain-driven-design`, `discipline`) now install disabled.

## [0.62.0] - 2026-10-02

### Added

- **`/planning:plan-panel` workflow** (`workflows/plan-panel.js`): one planner per angle
  (MVP-first, risk-first, reuse-first and testability-first by default), independent judges that
  score every draft on goal fit, blast radius, test strategy and reversibility, and one
  synthesizer that builds the plan from the winner and grafts runner-up ideas. It takes `task`,
  `context`, `angles`, `judges`, `roles` and `maxConcurrent` through `args` and returns the plan,
  the scores, the grafted ideas, the dissent and every draft in full. A missing `task` returns an
  error and dispatches nothing, and a judge that does not score every draft exactly once is
  counted as returning nothing. Planners take the worker role's fan-out variant, judges the verifier role's fan-out
  variant and the synthesizer the orchestrator role's single variant, from `/multi-agent:route`
  when the caller passes them, else from built-in fallbacks (`opus` at `medium` for planners,
  `opus` at `high` for judges, the session model at `high` for synthesis). Agents run in waves of
  `maxConcurrent` (default 4, clamped to 1-16), and a thrown dispatch other than a cap or budget
  error is retried once.

### Changed

- **`/planning:plan` can formulate through the panel, opt-in.** When the user asks for it or
  `/multi-agent:assess` returns `workflow`, Step 2 launches `planning:plan-panel` behind a Workflow
  availability gate, with the single-plan flow as the fallback; `context/plan-panel.md` holds the
  launch and how the result feeds the plan. The synthesized plan still goes through the reviewer
  and the approval gate. `plan` grants `Workflow(planning:plan-panel)` only, so no other workflow
  or inline script is pre-approved.

## [0.61.1] - 2026-10-02

### Fixed

- `draft-goal-condition` no longer says `/effort ultracode` sets `xhigh` effort; it points at
  the workflows page for ultracode's effect on the effort level.

## [0.61.0] - 2026-10-02

### Added

- **The plan's per-phase routing table gains a `Model` column (`sonnet`, `opus` or `frontier`).** `sonnet` is allowed only for a phase with a closed scope fence, binary acceptance criteria, no open design decision, no cross-module contract change, and no security-surface work; `/implementation:implement-dispatch` sends such a row to `implementation:scoped-implementer`. `opus` covers architectural work, per-file judgment and multi-step reasoning, and is the value when in doubt. The template links the docs' `opusplan` setting and agent team token costs instead of restating either, and Step 4.5 points at the column.

### Changed

- `draft-goal-condition` gains a Gotchas bullet: a long goal run draws usage on every turn, linking the costs page's account of why usage climbs in a long session.
- The routing-table record in `plan-template.md` and the goal-usage gotcha in `draft-goal-condition` are links-only: our decision, then a pointer, an as-of date and a recheck trigger, with no paraphrase of the `opusplan` or costs sections.

## [0.60.0] - 2026-10-02

### Changed

- Options follow the plugin option naming convention (`docs/conventions/plugin-option-naming/`).
  `surface` is a picker in `/config` (`terminal`, `page`), so a value outside that set is no longer
  accepted. Titles read "Interview question surface", "AskUserQuestion question rounds", and
  "Interview question emoji anchors". The `use_emoji_question_markers` description fits 300
  characters; the rest of it, and the `surface` fallback rule, move to the README's "Option
  details".

## [0.59.4] - 2026-10-02

### Changed

- **The interview's model-versus-effort guidance is stated as the skill's own decision.**
  `context/session-config.md` keeps the recommendation rules in our words and points at the
  model-config effort section and the choosing-a-model section, with the Claude blog post as a
  correlate. The model-versus-effort heuristic is credited to the post as a correlate, with no
  wording kept, and its record says no docs page states it, with the trigger "a docs page starts
  covering it".

## [0.59.3] - 2026-10-02

### Fixed

- `design-handoff` no longer declares an `argument-hint`: it takes no arguments, and its body
  now says so.
- The `audit-answers` and `devils-advocate` argument hints use Claude Code's official bracket
  notation: each drops the prose after the grammar, which the skill body now carries.
- The `design` and `interview` argument hints use Claude Code's official bracket notation: each
  lists the actions the skill accepts.
- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action and keeps alternatives inside brackets with an unspaced `|`.

## [0.59.2] - 2026-10-01

### Changed

- **The interview hub restates its three gates in an early `## Gates` block.** The auto-guard, the `lock` STOP-on-gap and the register gate sat past the part of SKILL.md a compaction re-attaches, so a compacted session lost them. The block sits before the Action Router; the full rules stay in Step 1.5, the Action Router and Step 3. `interview-defenses.test.sh` digests the block and pins each line once inside it, and `reattach-slice.test.sh` now asserts the block stays in the re-attach slice ([#5332](https://github.com/melodic-software/claude-code-plugins/issues/5332)).

## [0.59.1] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.59.0] - 2026-10-01

### Added

- **The interview re-grounds open recommendations before they are shown.** On resume and before a queued round, each open recommendation is checked for a `Basis:` read this session or a constraint row and for an artifact the constraint ledger now excludes; a consequential one that fails gets research first or is shown marked "not yet researched". A new `confirmed` constraint row re-checks every open recommendation's `Checked against:` line, and a changed one is revised (old, new, why) before the next round. Eval case 27 grades it ([#5712](https://github.com/melodic-software/claude-code-plugins/issues/5712)).
- **A question that rests on text the user has not read opens with a `Source:` block**: the exact text as a quote, a link to its section, and why it makes this a question. The Brief carries the link, not the quote.

### Changed

- **The question shape states that the alternatives exclude the recommendation** ([#5715](https://github.com/melodic-software/claude-code-plugins/issues/5715)).
- **A resumed interview resolves the surface through `${CLAUDE_PLUGIN_ROOT}` again and runs `round.sh --dir <data dir> doctor --ledger <ledger>` before the first resumed round** (SKILL.md Step 1, loop.md Step 1 and the handoff line). SKILL.md Step 5's resume line now passes `--dir` too, which `round.py` requires.
- **The page writes the register's `open` rows with `round.sh --dir <data dir> sync-ledger`** instead of by hand, and a forced wrap-up reports each item its `Skipped before wrap-up:` text lists.
- **The register gate's text names `brief=unconfirmed`**, and a Brief edited after a Confirm needs a new `restate` and a fresh Confirm (SKILL.md Steps 3 and 4, loop.md).
- **The page-surface contract names the page's option labels** (`Rec`, `(a)`, `(b)`) instead of numbered alternatives.
- `interview-defenses.test.sh` re-pins the ten digests these edits move.

## [0.58.5] - 2026-10-01

### Changed

- Removed `reference/topic-docs.md` and its binding to the repository's topic-docs convention, which no longer exists. Plans, specs and findings live in the pull request body, the linked issue and the memory slice.

## [0.58.4] - 2026-10-01

### Fixed

- **The `watch.test.sh` clean-stop case kills the server by native pid on Windows Git Bash.** `kill` does not know a native Windows pid, so the server kept answering and the case failed while `watch.sh` was correct; the case now uses `taskkill` on `MINGW*`, `MSYS*` and `CYGWIN*` and `kill` elsewhere. The suite passes 27 of 27 on Windows Git Bash, and after `round.sh stop` the watcher exits 3 with the stop message and no `watch.sh` or curl long-poll is left, which the surface README now states ([#5723](https://github.com/melodic-software/claude-code-plugins/issues/5723)).

## [0.58.3] - 2026-10-01

### Fixed

- **The interview page no longer says `Sent to Claude` while no session holds the watcher lease.** The chip, the rail receipt and the working line read `No session is listening; type next in the terminal` until a watcher is armed, and the server pushes a frame when a lease expires so an open page does not keep a dead watcher's lease ([#5714](https://github.com/melodic-software/claude-code-plugins/issues/5714)).

## [0.58.2] - 2026-10-01

### Fixed

- **`reply --rec` and `revise --rec` or `--alt` refuse a recommendation that an alternative equals, contains or is contained by.** Case, whitespace and trailing punctuation are folded and containment is whole-word. The refusal names the question and the alternative and writes nothing; pass revised alternatives in the same `revise` ([#5710](https://github.com/melodic-software/claude-code-plugins/issues/5710)).
- **The interview page's event stream pushes a questions change that lands inside the same clock tick as the last push.** The change stamp carries size and inode with the mtime, and a state read that falls back to the last good state no longer advances it, so the next pass retries ([#5710](https://github.com/melodic-software/claude-code-plugins/issues/5710)).

## [0.58.1] - 2026-10-01

### Fixed

- **An interview alternative that restates the recommendation is folded into Accept on the page, and `add` and `add-round` warn about it.** The page no longer lists the duplicate as its own `(a)` choice beside Rec, and the warning names the question and alternative key. The write still succeeds ([#5715](https://github.com/melodic-software/claude-code-plugins/issues/5715)).

## [0.58.0] - 2026-10-01

### Added

- **A `context` op reports the session's context level, and the page header shows it as a badge.** The op carries a percent and a zone word, which the page prints as sent; the badge is absent until the first report, readable in both themes, and not a Needs-you item. A `handoff` field on the op raises a banner saying where the interview continues, and the page keeps that banner in the browser the same way it keeps the finish text ([#5713](https://github.com/melodic-software/claude-code-plugins/issues/5713)).

## [0.57.0] - 2026-10-01

### Added

- **`round.sh stop` ends the data dir's `watch.sh`.** Each poll sends the watcher's process id, the lease records it, and `stop` signals it only when its command line is a `watch.sh` for that data dir (nothing is signaled on Windows). A poll refused after `stop` exits 3 at once instead of retrying ([#5569](https://github.com/melodic-software/claude-code-plugins/issues/5569)).
- **`apply` warns when no watcher holds the lease.** It still writes and exits 0, and prints `no watcher armed; N unhandled events` to stderr ([#5569](https://github.com/melodic-software/claude-code-plugins/issues/5569)).
- **`round.sh status` prints a `round drift:` line for a seeded question whose stored round differs from its ledger cell, and `repair-rounds` rewrites only those rounds** ([#5569](https://github.com/melodic-software/claude-code-plugins/issues/5569)).
- **`note-reply --needs-answer` pins a Notes line as a loose end with a reply box until you reply, however many Claude notes follow it** ([#5569](https://github.com/melodic-software/claude-code-plugins/issues/5569)).
- **The page shows a line diff of a changed restatement against the newest confirmed revision and keeps a `Restatement changed, needs your Confirm` banner until it gets a verdict.** Confirm says it ticks no commitment and links to the commitment list ([#5569](https://github.com/melodic-software/claude-code-plugins/issues/5569)).
- **A note that names one option by its label (`Rec`, `#1`, `option 2`, `(a)`) asks `Did you mean Accept with note?` before it is saved** ([#5569](https://github.com/melodic-software/claude-code-plugins/issues/5569)).
- **New Needs-you items raise a dismissible toast, including `Interview complete`, and a browser notification is offered only on a click.** The tab title counts Needs-you items only, and the page keeps the finish text in the browser so a tab that cannot reach the server still shows it, and a finish kept for another data dir on the same port is replaced, not shown ([#5569](https://github.com/melodic-software/claude-code-plugins/issues/5569)).

### Changed

- **`add` and `add-round` give a question with no `stage` the newest question's stage and warn, naming the stage and round used** ([#5569](https://github.com/melodic-software/claude-code-plugins/issues/5569)).
- **Page polish.** The rail preview skips hold bookkeeping, the id column has one width, the Pending filter covers every hold, Activity no longer relists ids its text links, and a note posted with no reply target reads `Claude posted in Notes` ([#5569](https://github.com/melodic-software/claude-code-plugins/issues/5569)).

## [0.56.3] - 2026-10-01

### Fixed

- **`interview`'s `context/loop.md` no longer cites bundled files through the literal plugin-root token.** The token is not substituted in a `context/` file, so the page-surface Delivery bullet's `reference/topic-docs.md` link resolved to nothing and is now relative to the spoke, and the two register-gate commands now read `bash "<plugin-root>/scripts/check-open-questions.sh"`. `SKILL.md` gains a `## Spoke paths` section that defines `<plugin-root>`. The two `interview-defenses.test.sh` digests over the edited sections are re-pinned ([#5273](https://github.com/melodic-software/claude-code-plugins/issues/5273)).

## [0.56.2] - 2026-10-01

### Changed

- **The interview watcher holds a found event for 3 seconds of quiet, up to 12 seconds in all, before it wakes.** Accepts up to 3 seconds apart now share one wake instead of one each; the hold was 0.3 and 2 seconds. A lone accept waits 3 seconds before Claude wakes, and the hold never outlasts the wait's own timeout ([#5457](https://github.com/melodic-software/claude-code-plugins/issues/5457)).

## [0.56.1] - 2026-10-01

### Added

- **`planning` ships a plugin eval suite for three skill cases.** Covers `brainstorm` observed-fact evidence bar and disconnected-scan-before-new-work, and `plan` unilateral-decision-not-folded; run with `claude plugin eval`, no skill text changes ([#3589](https://github.com/melodic-software/claude-code-plugins/issues/3589)).

## [0.56.0] - 2026-10-01

### Changed

- **`draft-goal-condition` proposes the drafted condition through the built-in `ProposeGoal`
  tool when it resolves.** The proposal keeps `ask_user` true, so the person approves it with one
  keypress. It is made only from the main thread of an interactive local session outside plan
  mode, and only for a condition that contains no tab and passes the length counter at the
  tool's own cap. The paste-ready `/goal` line is still emitted every time. The Boundary section
  and `reference/native-goal.md` record the tool.

## [0.55.2] - 2026-10-01

### Changed

- **The interview page's deferred list records the addendum wording lint as parked.** The coined-term check on the interview addendum stays a model instruction and does not become a script check ([#4653](https://github.com/melodic-software/claude-code-plugins/issues/4653)).

## [0.55.1] - 2026-10-01

### Fixed

- **The plan and interview texts tell a session to write the reconfirm row in the named-field form.** Accepting a superseded-by-plan row now reads `proposal:: <new>; was:: <old>; answer:: accepted: <new>`, the row the exporter writes, so a hand-written row imports the same way; a test round-trips it. Ledgers already written in the older `reconfirmed at plan approval` form still import as plain own text ([#5534](https://github.com/melodic-software/claude-code-plugins/issues/5534)).

## [0.55.0] - 2026-10-01

### Added

- **`round.sh doctor --ledger <file>` reports what the running version needs and a ledger or page lacks, and writes nothing.** It prints a `missing:` line for each absent `## Constraint ledger` or `## Open-question register` section and for open questions without a Basis or a `Checked against:` line, exits 1 on any, and prints a `note:` when the ledger's `Planning version:` line or `meta.pluginVersion` names another version. A data dir records the version that first wrote it in `meta.pluginVersion`, the ledger template carries the header line, and the resume guidance says to resolve the surface again through the start command and run the check before the first resumed round ([#5569](https://github.com/melodic-software/claude-code-plugins/issues/5569)).
- **A question's `facts` can open with a Source block, and the page renders `>` quotes as block quotes.** The block is the exact text the decision rests on, a link to its section and one line on why. The Brief and report carry no `facts`, so no quote reaches them ([#5569](https://github.com/melodic-software/claude-code-plugins/issues/5569)).
- **The ledger and the page stay in step.** `sync-ledger` rewrites only the register rows from page state, `export-ledger --ledger` keeps a ledger's own rows, titles and round labels, `export-ledger --diff` prints what a merge would change, and the register gate reports every bad row with its line number. `import-ledger` warns on a round cell that does not lead with `round <N>` and keeps each cell it cannot normalize ([#5569](https://github.com/melodic-software/claude-code-plugins/issues/5569)).
- **`export-brief` takes Goal, Constraints, Acceptance criteria and Out-of-scope from the newest confirmed restatement.** Every revision is kept, the TLDR says `Restatement: confirmed at rev N` or `UNCONFIRMED (latest rev N)`, and `check-open-questions.sh --brief` fails an unconfirmed Brief. `reply --resolution` records the accepted reading of an own answer as the exported answer and keeps the user's words as its note ([#5569](https://github.com/melodic-software/claude-code-plugins/issues/5569)).
- **`revise --depends` replaces a question's prerequisites, and `add --repoint` moves dependents off a superseded question.** An archived or superseded prerequisite counts as met and is labeled on the page, a changed recommendation marks the questions it affects `Upstream changed`, and a hold set by the user clears once a later decision follows it ([#5569](https://github.com/melodic-software/claude-code-plugins/issues/5569)).
- **A `finish` op closes the interview.** `round.sh stop` posts one when none exists, and the page shows it in a dismissible modal, says why it is offline (finished, connection lost, server restarted), and keeps the terminal status visible. Activity splits into Needs you and a collapsed Log ([#5569](https://github.com/melodic-software/claude-code-plugins/issues/5569)).

### Changed

- **The wording lint flags only `Q<N>` and `C<N>` ids that name nothing in the file.** Tracker keys, severity codes and standard names such as `ABC2`, `SEV1`, `S12`, `HTTP2` and `ES2022` no longer warn ([#5569](https://github.com/melodic-software/claude-code-plugins/issues/5569)).
- **`ops.schema.json` carries the text caps `round.py` enforces** (500 characters for one-line fields, 20000 for markdown fields), and `surface.md` states both ([#5569](https://github.com/melodic-software/claude-code-plugins/issues/5569)).
- **`stop` keeps the port in the data dir and `ensure-running` reuses it when free,** so open tabs and their per-origin settings survive a restart ([#5569](https://github.com/melodic-software/claude-code-plugins/issues/5569)).
- **The page labels the recommendation Rec, shows the note box empty after a save, lists outstanding items before Wrap up, and labels each round with its stage.** Decision events record the `contentRev` they answered, and `add-round` keeps the existing title unless `--replace-title` is passed ([#5569](https://github.com/melodic-software/claude-code-plugins/issues/5569)).

## [0.54.1] - 2026-09-30

### Fixed

- **`interview` and `plan` spokes no longer cite bundled files through the literal plugin-root token in the surface and close-out pages.** The token is not substituted in a `context/` file, so the `reference/topic-docs.md` link in `plan`'s `context/close-out.md` resolved to nothing and is now relative to the spoke. The wake command in `interview`'s `context/surface.md` now reads `bash '<surface_dir>/wake.sh' '<data_dir>'`, matching the other commands on that page, and `watch.test.sh` substitutes `<surface_dir>` when it runs it.

## [0.54.0] - 2026-09-30

### Added

- **The interview page has Research this and Cancel research buttons.** They post generic `research` and `cancel-research` events that name no skill or plugin; the interviewing session decides how to fulfill them. The `wait` op stamps `waitingSince`, and a held card reads "Research in progress, started `<time>`". While Claude holds a question, Accept, the alternatives and Own answer stay enabled (Answer anyway, as before); disabling them is not done and is left to the owner ([#5569](https://github.com/melodic-software/claude-code-plugins/issues/5569)).
- **A question waiting for Claude's reply shows a chip, and Accept asks first.** An ask or rephrase with no later reply from Claude marks the question "Waiting for Claude's reply", and Accept then asks "Accept current recommendation anyway?" ([#5569](https://github.com/melodic-software/claude-code-plugins/issues/5569)).
- **A bare `#N` in question text links to the issue in the new `meta.repo` key.** `round.py` warns, without blocking, when text carries one and `meta.repo` is unset ([#5569](https://github.com/melodic-software/claude-code-plugins/issues/5569)).

### Fixed

- **The revising chip reads "Answer not handled yet" and shows on a question only while Claude has not handled that question's own decision.** It no longer names an upstream question; a changed prerequisite stays in the Stale and Waiting-on chips ([#5569](https://github.com/melodic-software/claude-code-plugins/issues/5569)).
- **The summary's Confirm and Something's off buttons sit in one row below the What-is-off box**, clear of it ([#5569](https://github.com/melodic-software/claude-code-plugins/issues/5569)).
- **The decide area caps at 40% of the viewport height on short screens, and the phone layout wraps the status line and no longer scrolls the question rail inside itself** ([#5569](https://github.com/melodic-software/claude-code-plugins/issues/5569)).
- **The wake contract says to re-read the events and restate after a stale-read refusal instead of forcing** ([#5569](https://github.com/melodic-software/claude-code-plugins/issues/5569)).

## [0.53.0] - 2026-09-30

### Added

- **The interview surface records a hedged decision, and an accepted or hedged row with an unticked commitment exports as open.** The page has a Hedged choice that takes a required condition; it exports as `answer:: hedged: <recommendation>` with the condition in `note::` and imports back as `hedged`. A row whose counting decision is an accept or a hedge while any commitment is unticked, including after a revise replaces the commitment list, now grades `open` in the ledger, so `check-open-questions.sh` fails it under `lock` instead of passing it with the commitments only named as risks in the Brief ([#5471](https://github.com/melodic-software/claude-code-plugins/issues/5471)).

## [0.52.2] - 2026-09-30

### Fixed

- **The interview page drives its Open filter, counters and first pick from one "needs you" state.** The revising chip names the upstream question it waits on, "Sent to Claude" clears once the question is answered, and the composer has a Clear button. An answered question shows the chosen option and an answered-after marker. The `reply` op stamps `kind: "reply"` on its history line by default, and only Claude's reply, rephrase, note and revise lines count as replies, so a hold or a confirm-commitments line does not put a settled question back in Show: Open. Muted text and the Archived chip meet WCAG AA contrast, question titles render through `inline()`, and `surface.md` documents the `meta.stages` shape. The 510px sidebar check now covers cards with 0, 1, 2 and 4 dependencies ([#5569](https://github.com/melodic-software/claude-code-plugins/issues/5569)).

## [0.52.1] - 2026-09-30

### Changed

- **`reference/standards-contract.md` is the standards contract at 1.0.1.** The contract's prose
  drops its em dashes; nothing else in it changes. An index at 1.0.0 is older than the bundled
  contract, so `setup` offers the guided migration.

## [0.52.0] - 2026-09-30

### Changed

- **Every interview ledger row exports in one escaped named-field grammar.** Hold, proposal, was, answer, note, aside and commitments each get a named field, so export followed by import restores the question state, except two held-row cases the fields cannot name (a seeded blocked row comes back deferred, and the seed text of a row whose held accept or alternative is set aside is lost). The importer still reads every earlier row form ([#4611](https://github.com/melodic-software/claude-code-plugins/issues/4611)).
- **The Brief words two imported rows differently.** A plain answer that a ledger seeded now reads `free-text: ...`, and a seeded withdrawal reads `archived: superseded by X` ([#4611](https://github.com/melodic-software/claude-code-plugins/issues/4611)).

## [0.51.0] - 2026-09-30

### Added

- **The interview page can accept a round's recommendations and hand the round to `/planning:audit-answers`, limited to the accepted questions.** "Accept all and have agents check them" posts one `accept-audit` event; the server records one accept per eligible question, each marked pending agent validation in the exports, and `context/surface.md` routes the event to the audit skill. A question with a typed note is left out, since the event carries no notes. Per-question undo still works, and the page holds no validation logic ([#5472](https://github.com/melodic-software/claude-code-plugins/issues/5472)).

## [0.50.2] - 2026-09-30

### Fixed

- **The interview surface sets aside a counted own answer when the session revises the recommendation.** `reply --rec` and `revise --rec` stamp the set-aside fields on a question whose decision is an own answer, so the page and status stop showing the earlier own text as the decision, and the note field no longer prefills from it. Accept, alt and defer decisions stay, and a `record-terminal` after the revision counts ([#5453](https://github.com/melodic-software/claude-code-plugins/issues/5453)).

## [0.50.1] - 2026-09-30

### Fixed

- **`check-plan-outcome.sh` prints at most 20 `path-hit=` lines** and a `path-hit-truncated=<n>` line when more exist, so a plan with many non-portable paths no longer floods stdout. `hits=` still reports the full count; the `criterion=portable-paths status=fail` line and exit code are unchanged ([#5478](https://github.com/melodic-software/claude-code-plugins/issues/5478)).

## [0.50.0] - 2026-09-30

### Added

- **The surface nudges when an answer note ends mid-sentence.** Beside the Save button, a note that stops on a word like "and" or "the" shows "This note looks cut off. Finish it before saving?" It does not block saving, and a note ending in `?` keeps the Ask Claude nudge instead ([#5454](https://github.com/melodic-software/claude-code-plugins/issues/5454)).

## [0.49.4] - 2026-09-30

### Added

- **`/api/state` reports `answered` per question**, true when a page or terminal decision counts (the rule the page uses). `state` is dependency staleness, so a question with a terminal decision still reads `open`; the README and `questions.schema.json` say so ([#5459](https://github.com/melodic-software/claude-code-plugins/issues/5459)).

## [0.49.3] - 2026-09-30

### Added

- **The interview page badges its title while the tab is hidden.** The title shows a count of new activity and notes that land while the tab is hidden, and the count clears when the tab is shown ([#5473](https://github.com/melodic-software/claude-code-plugins/issues/5473)).

## [0.49.2] - 2026-09-30

### Changed

- **The `/goal` Boundary bullet in `draft-goal-condition` and the `/plan` bullet in `plan` no
  longer assert that the command ships with Claude Code.** Each keeps the provenance class, what
  the command does and how it is invoked, in the native-references template form.

## [0.49.1] - 2026-09-30

### Fixed

- **`export-brief` carries the acceptance criteria from the latest confirmed `restate`.** A restatement whose newest `confirm-understanding` event is `off`, or that has none, exports no criteria. The `### Acceptance criteria` section listed "none recorded in the interview surface" even when the restated `acceptance` section held criteria; each restated line now becomes one plain bullet, with list and checkbox markers and any heading or fence syntax neutralized. The interview wrap-up step no longer tells the session to hand-merge them ([#5461](https://github.com/melodic-software/claude-code-plugins/issues/5461)).

## [0.49.0] - 2026-09-30

### Added

- **`revise` accepts commitments.** `round.py revise --commit` replaces a question's `commits` (repeatable), and the `revise` op takes a `commits` list. Confirm ticks made against the previous commitment list are cleared when the list changes, so a tick can no longer carry over to a commitment written for the old recommendation, and a `confirm` from a page still showing the old list is refused as stale ([#5452](https://github.com/melodic-software/claude-code-plugins/issues/5452)).

## [0.48.1] - 2026-09-30

### Fixed

- **The surface warns beside Wrap up while assumptions are still open.** The hint shows the count of unconfirmed assumptions next to the existing understanding-not-confirmed line ([#5460](https://github.com/melodic-software/claude-code-plugins/issues/5460)).

## [0.48.0] - 2026-09-29

### Added

- **`interview` Step 3 sign-off recap.** Before the confirmation request in `me` and `auto` modes, the restatement carries one line per `Q<N>` naming its status, question text and resolution, generated from the ledger's open-question register rather than the transcript, so it survives a compaction. The recap extends the existing confirmation gate instead of adding an Action Router action or a separate skill: the user already confirms at that gate, the register already holds the data, and the digest-pinned Action Router stays unchanged ([#3941](https://github.com/melodic-software/claude-code-plugins/issues/3941)).
- **`check-open-questions.sh --procedure`** checks what a ledger file can show about the procedure: rounds appear contiguously in the register and every retired row carries a resolution. With `--brief` it also requires all seven Brief template headings, so the Step 4 cross-check halts on a Brief missing one. The Step 3 gate and the Step 4 Brief cross-check cite its exit code and `procedure=` field. The skill names what stays unchecked: survey grounding, domain classification, ask-time register writes and frontier recomputation.

### Changed

- `interview` and `audit-answers` each state their relationship: the recap and `--procedure` check show the Q&A and that the procedure ran, `audit-answers` adversarially re-validates the answers, and neither composes nor duplicates the other.

## [0.47.12] - 2026-09-30

### Fixed

- **The interview surface docs say how to read the watcher's JSON after a wake.** The wake notification carries only the output-file path and exit status. On exit 0 the session Reads the file and takes the last line that starts with `{` (the file ends with an exit-code footer), falling back to `grep '^{' | tail -n 1` when Read reports a partial view; on a nonzero exit it reads the diagnostic and follows the exit-specific recovery. A verification record with an upstream pointer backs the claim ([#5456](https://github.com/melodic-software/claude-code-plugins/issues/5456)).

## [0.47.11] - 2026-09-30

### Added

- **`surface/wake.sh`** wraps the interview wake loop's compound command (`round.sh apply` then `watch.sh`) so each wake sends one short call. `watch.sh` emits it as the `next` command, and `context/surface.md` and the surface README document it ([#5462](https://github.com/melodic-software/claude-code-plugins/issues/5462)).

## [0.47.10] - 2026-09-30

### Changed

- **`interview-defenses.test.sh` states that recomputing a digest or pin is attended-only.** An unattended run that hits a failing digest reports the pin and the git diff, then stops; the digest and pin failure messages say so too ([#5332](https://github.com/melodic-software/claude-code-plugins/issues/5332)).

## [0.47.9] - 2026-09-29

### Changed

- **`plan-reviewer` record covers `maxTurns`** alongside the effort override, so the turn cap carries its own verification basis. `plan` Step 3 treats a reviewer return with neither its `### Summary` section nor `No plan gaps found.` as incomplete, whether or not the client marked it partial ([#4256](https://github.com/melodic-software/claude-code-plugins/issues/4256)).

## [0.47.8] - 2026-09-29

### Added

- **`surface/DEFERRED.md`** lists the interview page's deferred work, each entry marked build (with its issue), park, drop or open, and the surface README links it ([#4653](https://github.com/melodic-software/claude-code-plugins/issues/4653)).

## [0.47.7] - 2026-09-29

### Fixed

- **A group summary that predates questions added to its group is flagged.** Writing a group `summary` records the group's question ids as `summaryOf`. `round.py add` and `add-round` warn when a question lands in a group whose summary was written for a different set, and the page marks that summary Stale until it is rewritten ([#5451](https://github.com/melodic-software/claude-code-plugins/issues/5451)).

## [0.47.6] - 2026-09-29

### Fixed

- **The interview surface's carry chip reads "carried N rounds" and explains itself on hover.** It no longer repeats the state word ("Open open 2 rounds"), and its tooltip says the question was asked that many rounds before the stage's latest round and is still unanswered ([#5449](https://github.com/melodic-software/claude-code-plugins/issues/5449)).

## [0.47.5] - 2026-09-29

### Fixed

- **The interview wording lint no longer flags a release label such as `V1` as a bare question id.** `round.py` skips `V` followed by digits, so a coined id such as `AC21` still warns, and the rule in `context/surface.md` states the exception ([#5458](https://github.com/melodic-software/claude-code-plugins/issues/5458)).

## [0.47.4] - 2026-09-29

### Fixed

- **Interview surface question cards keep their badge row in column 2** when a question has several `dependsOn` entries. `.qid` spanned a fixed three rows while the card emitted a variable number of needs lines, so the badges landed in the emptied left column and squeezed the title ([#5191](https://github.com/melodic-software/claude-code-plugins/issues/5191)).

## [0.47.3] - 2026-09-29

### Added

- **`plan` carries a Boundary section for the built-in `Plan` agent.** The subagent returns a read-only approach sketch to its caller; a plan that needs the person's approval or must outlive the session stays with this skill. The four-part record is in the skill's `reference/native-plan-agent.md`. The section's bullets follow the native-references template and describe the built-in without asserting it is available.

## [0.47.2] - 2026-09-29

### Added

- **`draft-goal-condition` carries a Boundary section for the built-in `/goal` command.** The skill drafts the condition; the person runs `/goal <condition>` with it, and the model never sets a goal.
- **`plan` carries a Boundary section for the built-in `/plan` command.** Plan mode stays the person's permission-mode switch, offered where Plan Mode Integration already suggests it; the skill keeps the persisted, approval-gated plan.

## [0.47.1] - 2026-09-29

### Fixed

- **`goal-condition-length.sh` exits 2 with a usage hint when stdin is a terminal** and no `--file` is given, instead of blocking on input. Piped and `--file` use are unchanged ([#5291](https://github.com/melodic-software/claude-code-plugins/issues/5291)).

## [0.47.0] - 2026-09-29

### Added

- **Interview surface visuals are replaced or archived by id.** `replace-visual` swaps in a full object for the visual with the same `id`, and `archive-visual` retires visuals with a reason; an archived visual stays in `questions.json` and the page and report no longer show it. `add-round` refuses an `id` that already exists. Visuals take `label`, `group`, `order` and `primary` (at most one live primary per group within a scope), and tabs show the label, falling back to the title, then the `id`.
- **Gallery for surface images:** arrow keys flip between images and a compare mode shows two side by side.
- **Open in new tab:** every visual opens in a new tab from its panel or full screen, through a single-use link that expires after 10 seconds. The tab is a sandboxed opaque origin that cannot reach the page token ([#5331](https://github.com/melodic-software/claude-code-plugins/issues/5331)).

## [0.46.1] - 2026-09-29

### Changed

- **The surface README states that CI skips the browser checks by choice.** The SKIP line in `surface.test.sh` stays, and the Python unit tests cover the server side in CI ([#4652](https://github.com/melodic-software/claude-code-plugins/issues/4652)).

## [0.46.0] - 2026-09-29

### Added

- **`check-plan-outcome.sh --approval-only`** checks that the plan's `Approval:` line exists with a non-empty, non-placeholder value. The line is written after approval, so the Step 4.7 default run does not require it; `plan` runs the new mode in its final persist step ([#4278](https://github.com/melodic-software/claude-code-plugins/issues/4278)).
- **Eval cases:** `brainstorm` case 7 plants a disconnected scan fixture (an unused import, a flag that defaults off and is never read, a table with no reader) so a run that skips the scan cannot name the items ([#3589](https://github.com/melodic-software/claude-code-plugins/issues/3589)). `interview` case 26 grades `scope` returning resolved and unresolved rows.
- **`--approval-only` ignores an `Approval:` line inside a code fence**, and the `/Users` and `/home` path check flags any such path not preceded by a path character (letter, digit, `_`, `.`, `/`, `-`), so a path right after a colon, pipe or comma fails while a repo folder such as `Domain/Users/` passes.
- **`plan-reviewer` keeps an explicit `Do not edit files.`** in its always-loaded body, since its Bash grant does not enforce it.
- **`## Next`** sections on `brainstorm`, `interview`, `design`, `design-handoff` and `plan` name each skill's successor.

### Changed

- **`interview` `scope` returns `deferred` and `blocked` rows** as `Deferred:` and `Blocked:` lines with their arbiter, so they no longer vanish for the caller. A `Blocked:` or `USER-RESERVED` line tells the caller to stop and ask ([#4502](https://github.com/melodic-software/claude-code-plugins/issues/4502)).
- **The prune caveat applies to the branch tier only.** Under `contract_tier: local` the contract sits in the memory slice, which never reaches git ([#4286](https://github.com/melodic-software/claude-code-plugins/issues/4286)).
- **`plan` states the fresh-context review as a notice, not a choice**, and points at the `plan-reviewer` verification record. `plan-reviewer` carries a dated four-part record for its effort override and defers axes and report format to the dispatch prompt ([#4256](https://github.com/melodic-software/claude-code-plugins/issues/4256)).
- **`prd` and `design` keep their hub gates inside the re-attach slice**, and `reattach-slice.test.sh` asserts a per-hub gate list for `plan`, `prd` and `design` ([#4255](https://github.com/melodic-software/claude-code-plugins/issues/4255)).
- **Plan eval case 11** is keyed to the Step 4.6 invariant (a decision the brief left open is tagged and tabled, never folded into a mechanical section) instead of a collapse self-check the body never instructs ([#3589](https://github.com/melodic-software/claude-code-plugins/issues/3589)).
- Recommendation-basis links point at the plugin-shipped `context/recommendation-basis.md`, and the wayfind spoke names `/work-items:track` instead of a bare `/work-items` ([#4119](https://github.com/melodic-software/claude-code-plugins/issues/4119)).
- **Surface docs:** R-K sits after R-J, both record-terminal uses are named, and the README states that CI skips the browser checks ([#5009](https://github.com/melodic-software/claude-code-plugins/issues/5009), [#4652](https://github.com/melodic-software/claude-code-plugins/issues/4652)).
- **0.45.10 reverses the `arguments:` field 0.45.3 added to `prd`**, so the 0.45.3 entry no longer describes the shipped skill.
- **The 0.45.9 eval cases are eval-only checks** for behaviors the skill bodies do not yet instruct: the `brainstorm` observed-fact evidence bar and the `plan` collapse self-check. The 0.45.9 entry reads as if those rules exist in the skills; the `plan` case is now keyed to the Step 4.6 invariant instead.

### Fixed

- **`check-plan-outcome.sh`** no longer fails a plan that names a repo folder such as `Domain/Users/`: the `/Users` and `/home` match now requires the segment to begin a path. A code fence closes only on the same character, at least the opening length, with no info string, so quoted phase headings inside a four-backtick block are not graded ([#4271](https://github.com/melodic-software/claude-code-plugins/issues/4271)).

## [0.45.13] - 2026-09-29

### Fixed

- **The interview defenses suite re-pins the `SKILL.md` frontmatter digest.** The 0.45.11 argument-hint change altered only the `argument-hint` key, which states neither defense, so the stale digest failed the suite. Test-only.

## [0.45.12] - 2026-09-28

### Fixed

- **The surface suite's wrap-up freeze case no longer races its background handler.** The handler waits 2 s after it sees the new event, so the page's check at 600 ms still sees the freeze where `playwright-cli` is installed. Test-only.

## [0.45.11] - 2026-09-28

### Changed

- **Argument hints** on `brainstorm`, `design`, `devils-advocate`, `interview`, `plan`, `prd`, `wayfind` stay inside the 100-character house style
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)).
  Examples, defaults, and flag catalogs that exceeded the budget now live in the skill body.

## [0.45.10] - 2026-09-28

### Changed

- **`prd` drops the `arguments:` frontmatter field**
  ([#4001](https://github.com/melodic-software/claude-code-plugins/issues/4001)). The body reads
  `$ARGUMENTS` whole: a leading tier word selects the tier row, and an empty string still means
  the skill asks for the tier. `argument-hint` is unchanged.

## [0.45.9] - 2026-09-28

### Added

- **Eval cases:** `brainstorm` gains a case for its observed-fact evidence bar, and `plan` a case for the collapse self-check before folding mechanical sections ([#3589](https://github.com/melodic-software/claude-code-plugins/issues/3589)).

## [0.45.8] - 2026-09-28

### Changed

- **`/planning:plan` keeps its gates inside the compaction re-attach slice ([#4255](https://github.com/melodic-software/claude-code-plugins/issues/4255)).** Reviewer dispatch, early escalation of hard-to-reverse decisions, agent-team routing, the Step 4.7 outcome gate (with its `check-plan-outcome.sh` run), unattended approval, and Step 5 (present for approval) sit in the first 20,000 bytes of `SKILL.md`. That is the stand-in for the skills page's first 5,000 tokens, re-fetched 2026-09-28 (two identical fetches, 120,554 B, MD5 `344a849d89a6fac60cbd30f8dba6b389`). Step 4.5's analysis steps moved to `context/plan-template.md`.

## [0.45.7] - 2026-09-28

### Added

- **`plan`'s Step 4.7 outcome gate is a script.** `scripts/check-plan-outcome.sh <PLAN.md>`
  decides the mechanical criteria off the file: at least one phase, a `[TODO]`/`[DOING]`/`[DONE]`
  tag (a note only after ` - `) on every `### Phase N:` heading, a `Sanity Check` in every phase section (per phase, not a
  file total), a `| Decision | What it changes ...` table row when the plan tags a decision, and a
  Blast-radius line naming its level. The model was self-running these from prose. Scope-item
  mapping and one-row-per-tag stay judgment, named as such. A co-located `.test.sh` covers each
  criterion (#4271).
- **PLAN.md paths are checked for portability.** The same script fails on a drive-letter path or a
  `/Users/<name>` or `/home/<name>` path (any case) unless the line carries `<!-- path-example -->`, since a
  committed PLAN.md is read on other machines. The plan-reviewer brief's plan-mechanics axis
  carries the same check, so the reviewer catches it even when the gate is skipped (#4271).

## [0.45.6] - 2026-09-28

### Changed

- `context/recommendation-basis.md` names the full convention by its path in the marketplace
  repository instead of an org-specific URL.

## [0.45.5] - 2026-09-28

### Added

- **`planning:interview scope` action** ([#4502](https://github.com/melodic-software/claude-code-plugins/issues/4502)):
  ad hoc scope rounds with ledger + register gate, no `PLAN.md` Brief; returns `Scope decisions:`
  for callers such as repo-sweep. `interview-defenses.test.sh` re-pins the frontmatter, Action
  Router, Step 1, Step 1.5, and Step 4 digests; `scope` skips auto-detect and the prior-Brief
  prompt, and leaves the
  auto-guard and unattended path unchanged.

## [0.45.4] - 2026-09-28

### Changed

- **Recommendations carry a `Basis:`, and consequential ones are grounded first**, per the
  [recommendation-basis convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/conventions/recommendation-basis/README.md).
  `interview` resolves the conflict between "never recommend a consequential choice from recall"
  and "recommend based on conventions": a consequential recommendation (cross-repo, shared
  infrastructure, irreversible, or security) is grounded in its consumers and in external research
  dispatched to a sub-agent, and only a non-consequential one may rest on convention, labeled
  `Basis: judgment`. Every `My recommendation:` line gains a `Basis:` line, and a revised
  recommendation is restated as old, new, why. `design`, `prd`, and `brainstorm` gain the same
  rule. `interview-defenses.test.sh` re-pins the Stance and loop.md Step 2 digests; the edits add a
  requirement and resolve nothing new.
- **Ships `context/recommendation-basis.md`**, the convention's essentials (grounding bar,
  consequential threshold, the verified, judgment, and withheld outcomes, old → new → why), a
  byte-identical copy of the `discipline` contract, since an installed plugin cannot read the
  repository's `docs/`. Each skill's Basis rule points to it and handles the withheld outcome;
  interview asks an unsettled consequential question open with a `Withheld:` line.

## [0.45.3] - 2026-09-28

### Changed

- **`prd` names its first argument `tier`**
  ([#3543](https://github.com/melodic-software/claude-code-plugins/issues/3543)).
  `arguments: [tier]` is a positional alias for that slot. An empty `$tier` means the invocation
  passed no arguments and the skill asks for the tier. The full string stays in `$ARGUMENTS`, so a
  multi-word task does not have to be quoted into a second name.

## [0.45.2] - 2026-09-28

### Fixed

- **Interview page mirrors a session-recorded decision, not only a terminal answer
  (#5009).** `record-terminal` already writes the page's decision. The page
  protocol told the session to emit it only for text the user typed in the
  terminal (R-H), so a decision the session resolved into the ledger never
  reached the page. R-K requires that same op in the same wake whenever this
  session records or revises a ledger decision. The op table, the page-surface
  paragraph in `SKILL.md`, and the answer-path line in `loop.md` say so too.

## [0.45.1] - 2026-09-28

### Changed

- **Skill descriptions trimmed to 500 characters or fewer (#4661).** Nine of the 11 listed skills
  ran over 500. Each now leads with its use case, keeps its quoted trigger phrases, and names its
  nearest sibling. What the bodies already carry is cut: artifact lists, gate mechanics, mode
  detail, and the long skip clauses. `check-listing-budget.sh plugins/planning/skills` goes from
  7,738 to 4,999 characters. `interview-defenses.test.sh`'s frontmatter digest is updated for the
  new `interview` description, which states and qualifies neither pinned defense. No skill is
  renamed or merged.

## [0.45.0] - 2026-09-28

### Fixed

- **`plan` nested reviews carry brevity, effort, and cost disclosure**
  ([#4256](https://github.com/melodic-software/claude-code-plugins/issues/4256)). New
  `agents/plan-reviewer.md` with bounded `effort` and `maxTurns`; Step 3 dispatches it instead of a
  generic sub-agent after surfacing cost. Step 4 surfaces cost before `/planning:devils-advocate`.
  Reviewer prompt asks for brief reasoning and a findings table only.

## [0.44.11] - 2026-09-28

### Added

- **`interview` eval case 25, `out-of-band-return-supersedes-before-the-reply`**
  ([#3945](https://github.com/melodic-software/claude-code-plugins/issues/3945)). It is the async
  twin of case 12: a sub-agent's return contradicts Q3's recommendation and is queued in the same
  turn as a reply that accepts that recommendation. It grades the "Out-of-band drift" rule in
  `context/loop.md`: the queued return is processed against the register as it stood before the
  reply, so Q3 is not settled on the superseded recommendation and the user's answer is
  revalidated; Q3 is restated with the superseded recommendation named; the untouched questions
  get a one-line pointer instead of a re-printed round; and the rest of the frontier did not wait
  for the lookup. `interview-defenses.test.sh` updates the roster digest and pins the new case
  beside case 12.

## [0.44.10] - 2026-09-28

### Changed

- **Skill descriptions trimmed to 500 characters or fewer (part of #4657).** Eight of the 12
  skills ran over 500. Each now leads with its use case, keeps its quoted trigger phrases, and
  names its nearest sibling. What the bodies already carry is cut: step lists, artifact names,
  mode details, and restated scope. `check-listing-budget.sh plugins/planning/skills` goes from
  7,738 to 5,454 characters. `interview` stays at 969: its whole frontmatter is digest-pinned by
  `tests/interview-defenses.test.sh`, and recomputing that pin is left to an attended change. No
  skill is renamed or merged, and invocation modes are unchanged.

## [0.44.9] - 2026-09-28

### Fixed

- **`plan`: the approval gate has an unattended branch, the reviewer brief an evidence mandate,
  and phases a merge floor.**
  - Step 5 says the gate does not vanish without a human: an unattended run approves only under
    a standing mandate covering the plan, and records the mandate, who granted it, and the
    review surface (for example the PR) in PLAN.md's new `Approval:` line; with no mandate it
    stops and reports the plan unapproved. The anatomy template carries the line and the final
    persist step fills it.
  - The Step 3 reviewer prompt carries the devil's advocate evidence mandate (never
    training-data recall) and runs a read-only probe (`--dry-run`, `--help`, `list`,
    `--version`) wherever the plan depends on a tool's behavior, citing its output.
  - A phase merge floor beside the promotion trigger: a one-file, few-line phase with no
    verification need of its own merges into the adjacent phase it serves.
  - New eval for the unattended approval basis (#4278).

## [0.44.8] - 2026-09-28

### Fixed

- **interview surface:** an `html` visual whose content is built by a script no longer renders
  as a blank panel. The page renders `html` visuals in `<iframe sandbox="allow-scripts">`, never
  with `allow-same-origin`, so the frame stays an opaque origin that cannot read the token,
  cookies, storage or page DOM; `svg` keeps an empty sandbox. The exported report still runs no
  scripts and now says so above an `html` visual that contains one. `context/surface.md` states
  the rule, and the browser suite and exporter tests cover both behaviors.

## [0.44.7] - 2026-09-27

### Fixed

- **setup:** the reconfigure scope caveat now gives the measured reason to pass the scope
  `claude plugin list` reports: a rerun at another scope adds a second install record there and
  enables the plugin at that scope, while the value itself always lands in user settings. It no
  longer says the write lands at a scope that does not load. The advice is unchanged.
  It also says a rejected `--config` value prints a warning yet exits 0, so read the output (#4651).

## [0.44.6] - 2026-09-27

### Fixed

- **Interview surface: the lease, visual-file and Accept all lows from the V1 merge gate.**
  - An expired lease now reads as no holder in `/api/state` and `round.sh lease` at once, not
    only after another watcher claims it.
  - `round.sh lease --release` ends a wait the old holder has in flight with 409
    `{"error": "lease released"}` before it delivers anything, so the next event reaches the next
    holder only; `watch.sh` exits 3 on it instead of retrying.
  - `watch.sh` no longer forms a watcher id from a parent pid of 1, which every Claude Code Bash
    shell on Windows reports: with no `WATCH_ID` or session id it exits 2 asking for `WATCH_ID`.
  - `/api/visual-file` and `export-report` refuse a file with more than one hard link, so a link
    inside the data dir to a session file is not served.
  - Accept all sends the revision each question had when the user last opened it, so the server
    refuses a question Claude revised in between and the toast names it.
  - The planted-port case (`ensure-running` tries the port recorded in the data dir's session
    file first) is recorded in the surface README as an accepted loopback-only residual.
  - New tests: lease expiry, a release during a wait, the watcher-id fallback, hard links, the
    burst cap, the ping-silence fallback (the page takes `?silentMs=` to shorten, never lengthen,
    its 35 s window), and the header's round across two stages (#4652).

## [0.44.4] - 2026-09-27

### Fixed

- **`interview`: Step 4 says the contract slice is not a durable home.** Step 4 named
  `docs/topics/<slug>/` as where the contract lands without saying the slice is pruned before
  merge, so it could be recommended as a place to keep a lasting trail. It now states that the
  slice is pruned once durable outcomes graduate, that the topic-docs prune check fails a PR
  leaving a path under it, and that the memory slice never reaches git; content meant to persist
  goes to an ADR, a spec, or a tracker item. The topic-docs binding's contract rows say "pruned
  before merge" too.

## [0.44.3] - 2026-09-27

### Changed

- `plan`'s checklist template states that Step 3 is never skipped without the "MANDATORY" and "NEVER" caps. The stress-test is still required before presenting (#4120).

## [0.44.2] - 2026-09-27

### Fixed

- `wayfind` and its map-anatomy context route buildable work to `/work-items:track add` (or `/work-items:decompose` for a plan-shaped chunk) and claims to `/work-items:track start`, instead of the bare `/work-items` plugin token (#4119).

## [0.44.1] - 2026-09-27

### Changed

- **`setup` reads `.claude/topic-docs.yaml` at load time.** `check`'s read of the concern file
  runs as pre-computed context from the session's working directory, so `check` reads it from the
  skill instead of spending a call. The path is relative, with no `$` expansion, so the block also
  loads from a worktree-isolated agent. When the working directory is not the repository root, or
  the injection is policy-disabled, `check` reads the file directly as before. `apply`'s
  post-write verification still re-reads the file live.

## [0.44.0] - 2026-09-27

### Added

- **`interview`:** a running constraint ledger (`## Constraint ledger` in the checklist, rows
  `- C<N> | confirmed|inherited | <constraint> | <source>`). A constraint the user states is
  written at once as `confirmed`; one from an upstream artifact is `inherited`, and one the
  contract relies on is asked as a register row (in `lock` it is a gap that stops synthesis; in
  `auto` direct synthesis it makes the path Mixed). Every recommendation carries a
  `Checked against:` line; on the page it opens the question's `facts` field with each
  constraint named in words, and a question that cites a constraint is asked in prose, never
  on an `AskUserQuestion` card.
- **`interview`:** a design from explore or research output, or from an existing
  implementation, is a candidate until re-derived against the constraint ledger; a research
  brief dispatched mid-interview carries the ledger verbatim.
- **`interview`:** historical evidence is labeled `past`, `current`, or `intended` when the
  survey finds a process change or cannot rule one out; past-only evidence never alone grounds
  a recommendation.
- **`interview`:** the mechanism tripwire. The first mechanism-naming question brings one
  now-or-at-planning question; "at planning" defers open mechanism rows, "now" is recorded in
  the Brief's Constraints.
- **`interview`:** a fresh-context assumption sweep runs in `me` and `auto` once the frontier
  is empty and before Step 3. It is dispatched as any subagent type but `fork`, with a dated
  verification record against the subagents doc. Its items become register rows or stated
  facts, and an `open` row returns the run to Step 2 (`context/assumption-sweep.md`).
- **`interview`:** eval cases 20 to 23 cover the tripwire, the sweep, evidence currency, and
  inherited constraints.
- **`audit-answers`:** a `hedged:` row never closes on a CONFIRMED verdict and always reaches
  the human; a `free-text:` row is validated and flagged.

### Changed

- **`interview`:** a commitment row registered after later ids exist takes the next free id
  and names its headline in the question field.
- `tests/interview-defenses.test.sh` adds digests over the interview `SKILL.md` Step 2
  section, the `loop.md` Step 2 and relentless-mechanics sections,
  `context/assumption-sweep.md`, and the `audit-answers` Step 1 and Step 4 sections, plus
  phrase pins for each new rule. The eval-case roster digest was re-pinned for cases 20 to
  23, none of which contradicts case 15 or 16. No existing section digest changed.

## [0.43.0] - 2026-09-27

### Added

- **`interview` page:** an Activity panel (fly-out tab, strip button with an unseen-count badge,
  and a single-key shortcut) lists what Claude did, newest first. Each `apply` or CLI write
  whose ops include `reply`, `note-reply`, `revise`, `add`, `add-round`, `archive`,
  `record-terminal`, `wait`, `confirm-commitments` or `restate` logs one summary entry, and an
  `activity` op logs its own; the newest 200 are kept.
- **`interview` page:** a header Claude line shows the current status with its age, else the
  working text while events are unhandled, else the newest Activity entry.
- **`interview` surface:** `apply` ops `set-status` (set or clear the Claude line), `wait`
  (hold a question, or end the hold) and `activity` (log off-page work such as a ledger update,
  a gate run, or research dispatched or returned). `context/surface.md` says when to post and
  clear them around off-thread work, with one watcher only.
- **`interview` surface:** `wait` takes `by`: `claude` (the default) holds a question as
  pending research, and `user` holds it as needing the user's answer and sets aside the
  decision recorded before it (`setAsideSeq` for a page decision, `setAsideAt` for a terminal
  one), so only the user's next decision counts, including a `record-terminal` later in the
  same `apply`. An imported ledger row stays open in the export while held and after. A held
  row exports as `waits on:: <text>` or `awaiting user:: <text>`, then `; answer: <answer>`
  for the decision that counts, else `; aside: <decision>` for the newest one a user hold set
  aside, `; note: <note>` for that accept's or alternative's note, and
  `; confirmed: <c1>; <c2>` for its confirmed commitments; a held superseded-by-plan row keeps
  its status and leads with `plan proposes: <new>; was: <old>`. Each field is escaped on its
  own (`\\`, `\;`, `\|`, `\n`, `\t`, `\r`, and other whitespace and a field's trailing spaces
  as `\uXXXX`), so any hold text, answer, proposal or commitment round-trips through
  `import-ledger`, which restores the hold, the answer (accept, alternative, own or defer), the
  set-aside decision (still set aside, so the page shows it as set aside), the note, the
  confirmed commitments and the proposal. The double colon marks an escaped row; an older
  `waits on: ...` row is read as before, without unescaping. A superseded-by-plan row whose hold
  was cleared, or whose page answer a cleared hold set aside, keeps its proposal: it reads
  `plan proposes: <new>; was: <old>` when that reads back the same pair, else the escaped
  `plan proposes:: <new>; was: <old>`. An open row with only confirmed commitments reads
  `confirmed:: <c1>; <c2>`, escaped, and `import-ledger` restores them as confirmed
  commitments; an older `confirmed: ...` or `; confirmed: ...` row still imports, split at each
  semicolon and space without unescaping. A superseded-by-plan row with confirmed commitments
  takes the escaped form and adds `; confirmed: <c1>; <c2>` after the proposal. An answered,
  deferred or withdrawn row, a reconfirmed accept included, and a superseded-by-plan row whose
  resolution is not a proposal, ends with `; confirmed:: <c1>; <c2>`, escaped, and
  `import-ledger` restores those commitments as confirmed; an older row's `; confirmed: ...`
  stays part of its resolution. An answered or deferred row whose plain resolution would not
  read back the same decision (an accept's note, an alternative, free text that is not one
  clean line, any defer) reads `answer:: <answer>; note: <note>`, escaped as a held row's
  fields, with `; arbiter: USER-RESERVED` on a deferred row; `import-ledger` restores the
  decision, its text and note, the accepted recommendation and the alternative, and refuses a
  row whose answer contradicts its status.
- **`interview` surface:** `round.py` writes UTF-8 to stdout and stderr, so a console code
  page such as cp1252 cannot fail a command after its write lands.
- **`interview` surface:** op free text is capped: 500 characters for `waitsOn`, status,
  activity and reason fields, titles, short labels, recommendations, alternatives and
  commitments, 20000 for thread text, `why`, `facts`, `basis`, group summaries and each
  restatement section, across `reply`, `revise`, `add`, `add-round` and `group`. A repeated
  Confirm (the same commitment, or the same restatement revision) returns the first event's
  seq and records nothing.
- **`interview` surface:** a `confirm-commitments` op records commitments the user confirmed
  outside the page, with a reason; the page and `export-brief` count them as confirmed.
- **`interview` surface:** the page runs the confirmation gate: a `restate` op posts the
  shared understanding (goal, constraints, decisions, acceptance, deferred, and the decisions
  left to `/planning:plan`) with a revision number, and the user answers with a
  `confirm-understanding` event (Confirm, or Something's off with text); a Confirm on an older
  restatement is refused as stale.
- **`interview` page:** a held question shows `Pending research: <text>` or
  `Needs your answer: <text>` on its rail row and card. Pending research has its own color, a
  header count and the Show: Pending filter, and can still be answered (Answer anyway, with a
  receipt saying it counts once the research returns); Needs your answer counts as open and in
  the needs-you navigation. A question with a set-aside answer offers one action, Answer
  again, with a line saying why the earlier answer no longer counts, and its rail row marks it
  Set aside as a plain status. A long hold text wraps inside the rail, and a hold or Claude line
  near its 500-character cap never widens the page at any window width.
- **`interview` page:** a two-row header: the derived round label and eyebrow over the title,
  one progress cluster (answered, pending research, to confirm, each a link) beside Wrap up,
  and a second row with the connection word (`Live`, `Offline`, `Idle` when no watcher polls
  and nothing waits on Claude, `Not listening: type next` once an event does),
  the Claude line and the updated notice.
- **`interview` page:** the summary shows the restatement with Confirm and Something's off,
  then Confirmed with its time or the flagged text, and a To confirm list of the commitments
  the user's answers commit them to, with per-item ticks and Confirm all; each group links to
  its question, and an accepted question's card links to its entries. Wrap up before the
  understanding is confirmed warns but is not blocked.
- **`interview` page:** Claude's latest reply on a question is previewed on its rail item and
  shown above the recommendation.
- **`interview` page:** an Accept saved with new note text is labeled `Save: Accept with note`
  and stays on the question; the skill replies to the note.
- **`interview` page:** Accept all per round section in the Rounds view, beside the per-group
  action. Each accept carries that question's note; notes with a `Challenge:` line are left
  out, and the dialog names what it leaves out and says the set cannot be undone as one step.
- **`interview` page:** an Own answer that reads as a question (ending in `?`) offers Ask
  Claude instead before it is saved.
- **`interview` surface:** the watcher waits for a 300 ms quiet window (capped at 2 s) so a
  burst of saves, such as an Accept all, arrives as one wake.
- **`interview` page:** every Claude-side change (a new round, a reply, a Notes reply, a
  revision) shows an in-page notice built from the unseen Activity entries, with a button
  naming the newest entry's target (`Go to Q5`, `Open Notes`; it shows a hidden rail or clears
  a hiding filter first) and All activity for the rest, and the changed rail
  rows are marked, with no reload. One per-browser seen marker drives the notice, the rail
  marks and the Activity badge.
- **`interview` surface:** the event stream sends a `ping` every 15 seconds while idle, and the
  page re-fetches its state when the tab becomes visible, when the stream reconnects, or after
  two missed pings, so a backgrounded tab catches up. At most 8 streams run at once; one more
  gets 503.
- **`interview` tests:** a journey script walks the whole flow (start, answers, accept with
  note, Accept all, ask and reply, holds, new rounds, Notes replies, commitments, the
  confirmation gate, wrap-up, a backgrounded tab) against one fixture server without a reload.
  CI runs no browser suite; the journey runs locally where `playwright-cli` resolves.
- **`interview` evals:** case 19 checks that a `page` surface starts the page before the first
  round.

### Changed

- `use_emoji_question_markers` now defaults to `false`, and a user instruction against emoji
  wins over it. `--emoji-markers` records true only for `true`, `1`, `yes` or `on` (any case);
  an absent flag keeps the recorded value and a new file records false.
- **`interview`:** SKILL.md's page paragraph opens with the configured surface value in bold
  and says a `page` value starts the page before the first round, with no round asked inline.
- **`interview`:** R9 is narrowed: an accept with new note text gets a reply answering the
  note; a note that conditions the acceptance is recorded as hedged, headline only.
- **`interview`:** SKILL.md Step 2 points to the page's confirmation gate in
  `context/surface.md`.
- **`interview`:** a held question counts as not answered even with a recorded decision, in
  `round.sh status`, `export-ledger` and the page meter; status and the ledger label a user
  hold `awaiting user:` and a Claude hold `waits on:`. An `own` answer that is a question or a
  condition ("yes, but explain X first") is recorded, answered with a reply, and held with
  `wait` `by: user` until the user answers again.
- **`interview`:** an accept (or a reconfirmed accept) and an `own` answer carry a
  recommendation's commitments; an alternative withdraws them, so `export-brief` and the
  report no longer list an alternative's commitments as named risks, and a defer's open row
  covers them. `confirm-commitments` ticks commitments confirmed in the terminal, so a
  mirrored terminal accept need not leave them unconfirmed.
- **`interview` page:** groups with open or held questions start expanded, and a section a new
  round lands in expands and is highlighted; a stored collapse applies only while the section's
  default is unchanged. The round label is derived from the questions, so `context/surface.md`
  tells Claude to keep round numbers out of `meta.eyebrow`.
- **`interview` page:** re-renders keep focus and typed text; a single polite live region
  carries the Claude line, and Go moves focus to the target question.
- **`interview` page:** a long question id is cut to eight characters in the rail, with the
  full id on hover, so its title and chips stay readable and the rail never scrolls sideways.
- **`scripts/check-open-questions.sh`:** matches row statuses case-insensitively without a
  subprocess per row, so a large register grades in seconds on Windows.
- **`interview` surface:** an exported held row imports back without a fake answer, with its
  confirmed commitments restored as confirmed (a commitment containing a semicolon stays
  whole), and with a Claude hold's defer, a user hold's later answer and a superseded-by-plan
  row's hold kept. `wait` takes any hold text, including the row's own `; answer:` and
  `; confirmed:` delimiters.
- **`interview` page:** plainer wording: `Sent to Claude` for the rail chip, `Waiting on Qn`
  for an upstream-pending question, `Still open from earlier rounds`, and no `terminal` chip.
- Three digests in `tests/interview-defenses.test.sh` were re-pinned, none weakening a
  defense: the SKILL.md Action Router section (the configured-surface wording), the SKILL.md
  Stance section (the emoji paragraph), and the eval-case roster (case 19 added, which does
  not contradict cases 15 and 16).
- The `loop.md` open-question register section digest was re-pinned: its "Commitment parts on
  the page" paragraph now says an alternative withdraws the parts, `own` and accept keep
  unticked parts as Brief risks, and `confirm-commitments` ticks parts confirmed in the
  terminal. Parts still never become rows the gate grades, so no defense is weakened. The phrase
  pin on the old alternative wording was replaced by one on the new wording.

## [0.42.1] - 2026-09-27

### Fixed

- **`surface` tests:** the AC35 skill-token check no longer reads a CSS declaration such as
  `{animation:pulse ...}` as a `<plugin>:<skill>` token.

## [0.42.0] - 2026-09-25

### Added

- **`plan`:** a plan change made after the Brief (a Step 3 reviewer fix, a Step 4 research
  update, or an adopted `devils-advocate` mitigation) that displaces a user's interview answer,
  or adds a remote write, an irreversible action, or an externally visible artifact, is no
  longer folded into the plan body. A displaced register row is set to `superseded-by-plan`;
  every such change is listed at Step 5 under "Displaced answers and new external effects",
  and only a reply to that row moves it out. The plan does not hand off while a listed change
  lacks its reply; when a ledger exists, the gate must exit 0 first. Step 4.7 checks the listing against the gate, the
  decision tables carry a `Source` column, and `tag-decisions.md` adds an "Adopted mitigation"
  category that never passes the confidence gate for those two kinds.
- **`devils-advocate`:** reads the interview ledger or Brief when supplied; a finding's
  mitigation that replaces a user answer carries `Supersedes: interview Q<N>`, and one that adds
  an external effect carries `New external effect`.
- **`interview`:** new non-terminal register status `superseded-by-plan`.
  `check-open-questions.sh` counts it as `superseded=<n>` and exits 1 while any row holds it.
  The page surface imports, keeps, and counts the status; a page defer keeps the row
  superseded, and a page accept records `reconfirmed at plan approval: <new>; was: <old>`.
- **`audit-answers`:** a `superseded-by-plan` row is held on the never-auto floor.

### Changed

- The `tests/interview-defenses.test.sh` digest for the `loop.md` open-question register
  section was re-pinned: the new status row and its paragraph add a status the gate blocks on
  and weaken no defense. The interview `SKILL.md` Stance and Step 3 digests were re-pinned too:
  the out-of-band check covers superseded rows, and exit 1 no longer lets an agent retire one.

## [0.41.2] - 2026-09-25

### Changed

- Comment-only pass with /code-tidying:dissolve-comments: restating comments, history narration and ticket back-references removed from scripts and tests, over-budget rationale shortened. Every edit is certified comment-only by a token-level proof, so behavior is unchanged; the removed text is recorded in the commit bodies.

## [0.41.1] - 2026-09-24

### Fixed

- **`interview`:** a recommendation that fixes more than one decision lists each part under
  `Commits you to:`, and each part is its own register row. Accepting the headline resolves
  the listed parts; an alternative or rejection withdraws them; an unlisted part is not
  decided by any answer to the headline.
- **`interview`:** a hedged reply ("yes?", "I think so") resolves at most the headline of one
  question, is recorded `hedged:`, and leaves its commitment rows open. A hedged
  accept-shorthand is not an accept-shorthand. A hedged terminal reply is mirrored onto the
  page as `own` text prefixed `hedged:`; a hedged "Own answer" typed on the page is echoed
  the same way, and the Step 3 restate relists it from its `free-text:` row.
- **`interview`:** on the page surface, a recommendation's parts are the question's `commits`
  entries: accepting confirms only ticked parts, and unticked parts reach the Brief as named
  risks. After an alternative, the lead moves those risks to Out-of-scope as withdrawn.
- **`interview`:** the Stance names both question-surface rules (terminal and page).
- Two section digests in `tests/interview-defenses.test.sh` were re-pinned (SKILL.md Stance,
  loop.md open-question register). Each fired on added text that narrows what an answer or
  accept-shorthand resolves and qualifies no defense.

## [0.41.0] - 2026-09-24

### Added

- **Interview page surface** under `surface/`: a stdlib server bound to 127.0.0.1 (`server.py`),
  the single-file page (`index.html`), `round.py` (Claude's only write path to the question file,
  launched through `round.sh`), the background watcher `watch.sh`, JSON Schemas for the question,
  response, event, visual and ops files, and the test suites. The user answers each question on
  the page; every save reaches the live session through the watcher.
- **`round.py` commands:** `ensure-running` and `stop` for the server's lifecycle, `apply` (every
  op in one validated write), `archive`, `status --latency`, `validate`, and the sidecar lock
  `questions.json.lock`. `add` and `add-round` refuse a question without `commits` or with fewer
  than two alternatives, and `reply --rec` and `revise --rec` require `--affects`.
- **Exporters:** `export-ledger` (the register rows `check-open-questions.sh` grades),
  `export-brief` (the PLAN.md `## Brief` sections, unconfirmed commitments as named risks),
  `export-report` (one self-contained HTML file), and `import-ledger`.
- **`surface` option:** `terminal` (default) or `page`; applies to `/planning:interview` only, and
  any other value falls back to `terminal`.
- **`interview` skill `context/surface.md`:** the page protocol: start and stop, the one-call wake
  command, the event table, rules R1 to R12 and R-A to R-J, the wording lint, the wrap-up
  exports, settings layers, the security model and the degrade path.
- **`meta` on the page:** `add-round`'s file takes a `meta` object and `apply` takes a
  `{"op": "meta", "set": {...}}` op; both merge `title`, `eyebrow`, `stages` and `next` into
  `questions.json` and refuse any other key.
- **`--emoji-markers` value rule:** `ensure-running` accepts any value; `false`, `0`, `no` and
  `off` (any case) mean false, and anything else, an empty string or an unexpanded token
  included, means true.
- **Reconfirm keeps the decision:** on a stale question, choice 1 re-arms the kept decision
  exactly (kind, alternative, own text and note) and the other choices renumber after it; `a`
  arms it. Picking again is always available.
- **File visuals by reference:** a visual with `file` renders on the page and in the exported
  report through the same format paths as inline content. The server serves it at
  `GET /api/visual-file?id=<visual id>` (token required) only when the path resolves inside the
  data dir and a visual in `questions.json` names it; 4 MB cap.
- **Settings rows** for `port` and `openBrowser`, each naming its layer; `themeTokens` is also
  read from the user file (data dir `theme.json`, then user, then repo, then built-in).
- **Limits and errors:** a POST body may be up to 64 KB and the text inside it is never cut;
  a body that is not a JSON object, or is nested too deeply, is a 400. `watch.sh` refuses a
  `PORT` that is not all digits. The exported report carries a CSP with no network source.
- **Opener rule:** the browser opener (`browserCommand`) runs only from a file named by an
  explicit `--user-settings`; the data dir's session file is never a source for it.
- **One watcher per interview:** the first watcher holds an in-memory server lease; a second
  session's `watch.sh` gets a 409 naming the holder and exits 3 instead of competing for events.
  The lease expires after `leaseTimeout` seconds (default 600, a new setting shown on the
  Settings tab) with no poll, `round.py lease` prints the holder, and `round.py lease --release`
  hands it over. The skill tells a second Claude session to coordinate with the holder.

### Changed

- **`interview`:** the question-surface rule replaces the artifact escape hatch. `surface: page`,
  or the user asking for it, starts the page as the input surface; the read-only decision table
  stays only as the degrade when the page cannot start. `context/loop.md` "Page surface" replaces
  "Artifact escape hatch (dense round)".
- **`use_emoji_question_markers`:** the description covers the page's question title and
  Recommendation heading as well as inline rounds.
- `tests/interview-defenses.test.sh`: one section digest re-pinned for the new Action Router paragraph.

## [0.40.0] - 2026-09-23

### Changed

- **`plan`:** the full and abbreviated plan templates carry a `Done when` finish-line field.
- **`devils-advocate`:** the evidence round marks each assumption it could not confirm and says
  where it looked.

## [0.39.12] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.
- **The EARS tag is now `unwanted-behavior`** at every site in `interview` and `prd`, the
  British spelling having been the one the locale corrects. Both skills previously cited
  the American spelling as an example of a WRONG spelling; each now cites
  `unwanted_behavior` instead, so the contrast still reads. Nothing matches the tag
  literal in code, and the other four names are unchanged.
- Four section digests in `tests/interview-defenses.test.sh` were re-pinned. Each fired
  on a spelling-only edit inside its region; both defenses each region houses were
  re-read and neither is weakened.

## [0.39.11]

### Changed

- Drop the dead brief cross-check branch, hoist the candidate-row regex and share the stderr and first-line helpers in the open-questions and standards-binding suites (behavior unchanged).

## [0.39.10]

### Fixed

- **`scripts/check-open-questions.sh`:** a ledger or Brief holding more than one heading that
  matches the section the gate grades now exits 2 naming every matching line, instead of binding
  silently to the first. A ledger copied from the checklist template that kept the template's own
  `## Open-question register` (whose example rows are unfenced) above a live one was graded on the
  example rows and reported a phantom `status=open`.
- **`scripts/check-open-questions.sh`:** every register-derived ungradeable message (zero rows,
  malformed row or id, duplicate or gapped id, unknown status) and the Brief's missing-id message
  now name the heading the gate bound to and its line number, so a bind to the wrong section is
  visible from stderr alone.
- **`scripts/check-open-questions.sh`:** heading detection and section extraction skip fenced
  code blocks. The template's register section carries a fenced `bash` block whose `# Step 3`
  comment lines were read as headings, so a live row written after that fence was invisible and
  the gate reported an empty register.
- **`scripts/check-open-questions.sh`:** a fenced block opened and never closed is ungradeable,
  named as the cause. Every row after such a fence was skipped as documentation, so a register with
  one answered row and an open row hidden behind a stray fence graded clean.
- **`scripts/check-open-questions.sh`:** a fence closes only on a line of the same character, at
  least as long as its opener, with nothing else on it. A four-backtick fence quoting a
  three-backtick example, or a `~~~` line inside a backtick fence, toggled the fence off and read
  the quoted example's heading as a live one. One awk function now defines "inside a fence" for
  heading detection and section extraction, and the row loop reads the state it emits instead of
  detecting fences a third time.
- **`scripts/check-open-questions.sh`:** a named `--brief` is read only when the register retired
  a `deferred` or `blocked` row. With nothing to look up the cross-check reports `brief=ok`, so an
  unrelated unterminated fence elsewhere in a large Brief no longer fails a clean register. The
  Brief must still exist.

## [0.39.9]

### Changed

- **`plan`'s stress-test step and `prd`'s skip-condition step state their requirement in the body instead of shouting it in the heading.** The headings carried "(MANDATORY. Never skip)" and "(MANDATORY)"; each body already stated the gate ("Before assessing blast radius or presenting ANY plan, dispatch a fresh-context plan-reviewer sub-agent", "Before any other work, validate the request matches the trigger conditions") and its reason. Both steps are still required, and neither heading is cited as an anchor anywhere in the marketplace.
- **`prd`'s grounding step no longer instructs a re-read of always-loaded instructions.** The root `CLAUDE.md` / `AGENTS.md` are already in context. The step now takes product direction and current modules from them, and reads a nested `AGENTS.md` under the area the topic touches, which loads only when a file it covers is read.
- **`devils-advocate`'s convention check points at the rules that do not load on their own.** The always-loaded `CLAUDE.md` is already in context; the checklist item now reads the `.claude/rules/` files, naming both kinds and why each needs reading. A path-scoped rule reaches a context only when a file it covers is read, and a plan review may open none. An unscoped rule has no glob to match, so nothing delivers it that way at all, which matters most here because this stress test dispatches to a fresh-context sub-agent whose only instruction is this body.

## [0.39.8]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.39.7]

### Changed

- **Options reference drops its em dashes.** The generated How-to-set-these block is rewritten by `scripts/sync-plugin-options-docs.py`, which is the fix site: its output is regenerated, never hand-edited. The block no longer needs the ignore marker that exempted it from the repository's em-dash gate, so that marker is gone as well.

- **Every markdown surface in the plugin passes `/ai-slop:audit`.** Em dashes in the plugin's own
  prose (the README, this changelog, and the skill bodies, contexts, references, templates, and
  eval fixtures under `interview`, `plan`, `design`, `design-handoff`, `prd`, `questionnaire`,
  `wayfind`, and `setup`) are rewritten as a comma, a period, a colon where a definition or list
  follows, or a restructured sentence. No mode, gate, register rule, arbiter tag, or Brief section
  name changed.
- **One name for the reflexive-unknown idea, across all three interview files.** `SKILL.md`,
  `context/loop.md`, and `templates/checklist.md` had drifted into "load-bearing unknown",
  "consequential unknown", and "unknown the task depends on" for the same gate. All three now use
  the last of those. Three spellings of one idea across three files describing the same gate is
  worse than the tell being replaced.
- **`tests/interview-defenses.test.sh` re-pins the sections it guards.** It holds SHA-256 digests
  over `SKILL.md` and `context/loop.md` sections and byte-exact copies of nine defense lines, so
  rewriting that prose turns it red by design. Every re-pinned region was re-read before its digest
  moved, and every prohibition survives verbatim: "Never fudge", "never synthesized silently", "is
  NEVER assumed", "never default an unanswered question to its recommendation", "never capped or
  split across cards". The suite reports PASS=98 FAIL=0.
- **`reference/standards-contract.md` is deliberately NOT purged.** It is a byte-for-byte generated
  copy of `docs/conventions/standards/README.md`, held identical by
  `scripts/sync-standards-contract.sh --check`, and that source is excluded from the campaign
  because changing one character forces a `standards-contract` semver bump that makes every
  consuming repository's index mismatch. It stays undeclared in the purge allowlist, which leaves
  it unenforced rather than wrongly declared clean.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`,** with the generated
  standards contract excluded by omission.
- **Changelog, in-place wording corrections to released entries:** the same rewrite was applied
  inside
  `[0.39.0]`, `[0.37.0]`, `[0.34.2]`, `[0.34.1]`, `[0.34.0]`, `[0.33.1]`, `[0.33.0]`, `[0.32.0]`,
  `[0.31.0]`, `[0.30.7]`, `[0.30.5]`, `[0.30.1]`, `[0.30.0]`, `[0.29.0]`, `[0.28.4]`, `[0.28.3]`,
  `[0.28.2]`, `[0.28.1]`, `[0.28.0]`, `[0.27.3]`, `[0.27.2]`, `[0.27.1]`, `[0.27.0]`, `[0.26.3]`,
  `[0.26.2]`, `[0.26.1]`, `[0.26.0]`, `[0.25.0]`, `[0.24.5]`, `[0.24.4]`, `[0.24.3]`, `[0.24.2]`,
  `[0.24.0]`, `[0.23.1]`, `[0.23.0]`, `[0.22.1]`, `[0.22.0]`, `[0.21.2]`, `[0.21.0]`, `[0.20.0]`,
  `[0.19.0]`, `[0.18.0]`, `[0.17.0]`, `[0.16.0]`, `[0.15.0]`, `[0.14.0]`, `[0.13.0]`, `[0.11.1]`,
  `[0.10.0]`, and `[0.8.0]`. Wording only; every entry's facts are unchanged.

## [0.39.6]

### Fixed

- **`lib/resolve-convention-home.sh`:** synced from claude-config. A UTF-8 BOM immediately before
  the BEGIN marker is stripped when scanning the marker line, so a Windows-authored pointer region
  still resolves.

### Changed

- **`interview`, `prd`, `design`:** ladder step 3 now says the printed home is repo-relative and
  must be joined to the root resolved in step 1 before reading `<home>/authoring-formats/README.md`.
  The restated exit contract says exit 0 prints the home on stdout, and exit 3 is a FAIL that
  includes a pointer whose target directory does not exist, not only grammar failures.

## [0.39.5]

### Fixed

- **`interview`:** the checklist template's open-question register now carries unfenced
  example rows, and `check-open-questions.sh` names the fenced-block skip when it skipped
  a row-shaped line inside a fence. The template showed the row shape only inside a fenced
  code block, which the gate ignores by design (documentation, not data), so copying that
  visible shape produced an empty ungradeable ledger (exit 2) with no discoverable remedy.
  A genuinely empty register (no fence) still gets the generic zero-rows message. The
  fenced block stays as the schema illustration. `context/loop.md`'s fenced example is
  left as prose documentation, not a copy-me template.

## [0.39.4]

### Fixed

- **`interview`:** a question round overtaken by non-user output is now checked and re-presented.
  The skill dispatches slow lookups without blocking the round, but its only re-surfacing rule
  fired on a user reply, so a sub-agent return, background task notification, team report, or
  Monitor firing that landed before the user answered left the round displaced and could leave a
  recommendation standing that the return had just contradicted. `context/loop.md` gains an
  "Out-of-band drift" rule keyed on relevance rather than arrival: a return touching no open row
  gets one line, a return contradicting an asked question forces a restate naming the superseded
  recommendation, and a return that answers an open row from the environment resolves it.
  Re-presentation is narrow (a one-line pointer for the untouched rows, the full shape only for
  the row that moved), the round is never held, and the floor is the user's next reply rather than
  the async wake. When a reply and queued out-of-band output share a turn, the queued output is
  applied against the pre-reply register first so a contradicting return cannot miss a row the
  reply just marked answered. `SKILL.md` carries the summary and a pointer.

## [0.39.3]

### Changed

- plan and interview: the agent-teams experimental default-off status carries a dated record, the session-config advisory framing is corrected because effort is readable while advisor state is not, and the gather-block claim points at the worktree skill's record (prompt-audit follow-up F6)
- **interview:** the defense suite hashes jq's output with the CR a Windows jq appends stripped, so the eight eval-case digests and the roster digest grade the same on either host (prompt-audit follow-up F10)
- **interview:** the defense suite's SKILL.md frontmatter digest is re-pinned for follow-up F12's removal of the inert `shell: bash` key, which selected the shell for an injection this file does not have (prompt-audit follow-up F10)

## [0.39.2]

### Changed

- **wayfind:** the pre-compute reports a non-string `config.container_label` as an ERROR line instead of silently defaulting to `work-map` (prompt-audit follow-up F9).
- **audit-answers, design, design-handoff, devils-advocate, interview, plan, prd:** the inert `shell: bash` frontmatter key is dropped, since no injection remains in the file (prompt-audit follow-up F12).

## [0.39.1]

### Fixed

- **`design`:** the skill body named no resolver for step 2 of the `diagram_dialect` ladder and
  told the running agent the plugin ships none, so every run degraded to the default no matter what
  the consuming team declared. A consumer setting `diagram_dialect.data` to `dbml` was served
  `mermaid`, and the system-scope C4 container view was unreachable for every consumer, since
  `diagram_dialect.system` could never resolve to a value. The body now names the bundled resolver
  at `bash "${CLAUDE_PLUGIN_ROOT}/lib/resolve-convention-home.sh"` with its exit-code contract, in
  the same terms `interview` and `prd` already use. The resolver itself shipped in 0.39.0; only the
  `design` body was left behind. The untrusted-input rule and the restate-rather-than-cite
  rationale are unchanged, and no dialect branch below the ladder moved.

## [0.39.0]

### Added

- **`interview`, `prd`:** an always-on acceptance-criteria coverage prompt. During
  acceptance-criteria capture each skill asks ONCE whether an unwanted-behavior case (`IF-THEN`)
  and a state-driven case (`WHILE`) are missing; "neither applies" closes it. It is never a `Q<N>`
  row in the interview's open-question register, and asking it does not by itself bring the Step 3
  register gate into scope. The exemption covers that one prompt and never a real question asked
  beside it. In a non-interactive run the ask is SKIPPED rather than blocking, and the
  returned summary states that unwanted-behavior and state-driven coverage went unexamined. A
  non-interactive run is a dispatched worker, a forked subagent, a headless invocation, or the
  PRD's `synthesize` path. The unattended condition stays caller-declared, never sniffed.
- **`interview`, `prd`:** convention-gated EARS pattern tags on emitted acceptance criteria. When
  the consuming team's `acceptance_criteria_format` resolves to `ears`, each emitted criterion
  carries a bracketed prefix on the Brief's existing plain-bullet
  shape (`- [event-driven] WHEN the upload completes, the manifest is rewritten`). The prefix is
  drawn from exactly five names: `ubiquitous`, `event-driven`, `state-driven`,
  `unwanted-behavior`, `optional-feature`. Under
  `free-text`, the default and every degrade, criteria are emitted untagged and byte-comparable in
  shape to the previous release. Both skills RESTATE the authoring-formats resolution ladder in
  their own bodies rather than citing a convention document, because an installed plugin never sees
  the publishing repository's `docs/`.
- **`lib/resolve-convention-home.sh`:** the plugin enrolls as a carrier of the cross-plugin
  convention-home resolver, so the ladder's step 2 has a bundled resolver to call instead of
  hand-parsing the consumer's root instruction file.

### Changed

- **`interview`, `prd`:** both descriptions name the trigger phrases that reach acceptance-criteria
  capture, and both Boundary sections name Gherkin export as a deferred extension point that this
  release deliberately does not build.
- **`interview`:** `context/loop.md` documents the tagged bullet form beside the Brief template and
  states that `### Acceptance criteria` stays plain bullets in both formats. The template
  placeholder is unchanged. Every site stating a register rule carries the coverage prompt's
  carve-out, each scoped so it exempts that prompt alone: the Emit-checklist line, the
  ask-time rule, Step 3's gate, Frontier-rounds item 5, "Write at ask-time", "Gate before locking",
  and the unattended ladder.

## [0.38.1]

### Changed

- **`interview`:** the ADR bullet and the interview-outputs line route to
  `/architecture:record-decision` when the `architecture` plugin is installed, and keep today's
  write-to-the-declared-convention sentence as the fallback. New Composition row; two eval cases
  covering both branches.
- **`design-handoff`:** the handoff summary gains an "ADR candidates" bullet. Each resolved decision
  meeting the three-part admission test is offered to `/architecture:record-decision` when that
  plugin is installed, and listed for the human to record by hand otherwise. The offer never blocks
  the handoff.
- **`plan`:** close-out step 2 names `/architecture:record-decision` as the presence-gated way to
  write an ADR the moment a decision crystallizes. The ADR admission test is unchanged.

## [0.38.0]

### Added

- **`design-handoff`:** a `Coverage report (advisory)` section between the binary gate and the
  handoff summary. After the verdict sentence, and on a FAIL after the routing sentence too, the
  gate emits one table with columns `Dimension | Covered by | Status` and one row per dimension a
  design answers: what, how, where, who, when, why. A row is covered when a thread whose status is
  RESOLVED or directional records a decision about that dimension, and the row names that thread and
  its status; a TAGGED-DEFERRED thread never covers a row; an uncovered row reads `none`. The
  artifact carries no dimension field, so the reading rule per dimension is stated as the example
  table's own second column. On a `design-resolution.md` early exit the table is read over that
  file. The handoff summary gains an `Uncovered dimensions` bullet and the resume prompt carries
  them, so `/planning:plan` can hold them as open questions.
- **`design-handoff`:** three eval cases over three new fixtures, covering an all-six-covered read,
  a gapped read that still PASSes, and a read over the early-exit artifact; the existing FAIL case
  asserts that the verdict and routing are unchanged and that any coverage table follows them.
- The pass/fail determination and the routing are untouched by this release. The coverage report
  never blocks, no flag makes it block, and the table is never written to disk.

## [0.37.0]

### Added

- **`design`:** the existing Scope-specific artifacts table gains **Typed artifact** and **Dialect**
  columns. `data` emits `entity-relationships.md` as a mermaid `erDiagram`, or DBML when
  `diagram_dialect.data` selects it; `integration` emits `sequence-flows.md` as a mermaid
  `sequenceDiagram` and `contract-spec.md` as an OpenAPI 3.1 sketch; `system` emits
  `component-map.md` as a C4 container view in LikeC4 or C4-PlantUML only when
  `diagram_dialect.system` names one, and no C4 view at all when it is unset. Mermaid's
  experimental C4 support is never used. `library` and `module` emit no typed artifact.
- **`design`:** every typed artifact opens with a scope label: frontmatter carrying `scope`
  (`data` | `integration` | `system`) and `dialect` (`mermaid` | `dbml` | `openapi-3.1` |
  `likec4` | `c4-plantuml`). A consumer reads the producing scope rather than inferring it
  from prose. Untyped artifacts (`schema-decisions.md`, `communication-patterns.md`,
  `component-map.md` with the system key unset, and every `library` and `module` artifact) are
  unchanged and carry no label.
- **`design`:** the body restates the `authoring-formats` resolution ladder rather than pointing at
  the convention document, because an installed plugin never sees the publishing repository at
  runtime. Zero config is unchanged behavior: mermaid data diagrams and no C4 container view.
- **`design`:** mermaid craft routes to `/visualization:visualize` when the `visualization` plugin
  is installed; without it the skill emits the plainest correct form of the dialect. The typed
  artifact is produced either way.

## [0.36.5]

### Changed

- **`prd`:** a PRD is read by a product owner who scans, so the write step points at
  `/writing:be-concise`, presence-gated with a stated fallback. The seven required sections and the
  tier model are unchanged.

## [0.36.4]

### Changed

- **`interview`:** removed the context-pressure flush and the "context filling" handoff cue; a
  handoff fires on a user or harness signal or on a ballooning frontier, never on the model's own
  estimate of remaining context. Dropped the incident measurements from the gotchas and the
  round-boundary rationale, scoped the "capture the answers" rule per mode at its definition site,
  dated the unattended-detection claim against the CLI reference and env-vars pages, and dropped
  the changelog-discipline aside from the free-text flag.
- **`questionnaire`:** stated the Skill-invocation hand-off rule without the "now that" framing.
- **`prd`:** the description routes engineering-internal work to `/planning:interview`; eval 2
  asserts the same name.
- **`draft-goal-condition`:** collapsed the trigger phrases into three intents; dated the
  workflow-row and routines research-preview claims against the live docs.
- **`wayfind`:** chart mode treats the caller's unattended declaration as the signal instead of
  sniffing an environment variable, and eval 4 asserts the same; dated the `gh` flag and JSON-shape
  verification.
- **`setup`:** dropped the retirement-manifest justification from the migration bullet; the
  deferred-backend check states why GitBook is non-writable instead of a pending decision.
- **`plan`:** replaced the karpathy-guidelines priming with one plain sentence; removed the
  unresolvable "asset rush lane 4" citation; the Step 3 gotcha carries only its one new instruction.
- **`devils-advocate`:** collapsed the trigger phrases into two intents.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1
  (docs/specs/prompt-audit-skills-2026-09.md).

## [0.36.3]

### Fixed

- **`audit-answers`, `design`, `design-handoff`, `devils-advocate`, `interview`, `plan`, `prd`:**
  the git pre-compute lines moved out of `## Pre-computed context` into a "Repository context.
  Gather first" body section of individual Bash calls, one command per call, each `head` bound kept
  inside its command and a failure read as an unknown value. The harness composes a skill's whole
  pre-compute block into one shell invocation, and a worktree-isolated session refuses a git-bearing
  compound command, which blocked these skills from loading inside a worktree. Same shape as the
  worktree skill's fix in #1619. Non-git pre-compute lines stay where they were.

## [0.36.2]

### Fixed

- **`check-open-questions.sh` could report a deferred question as ABSENT when it
  was present.** The lookup was `printf '%s' "$ids" | grep -qE ...` under this
  script's `set -uo pipefail`. `grep -q` exits the moment it matches, `printf` is
  then killed by SIGPIPE, and `pipefail` promotes the whole pipeline to 141,
  which the enclosing `if !` reads as "id absent". A Brief that was actually
  correct then died ungradeable. It is a race against the 64 KB pipe buffer
  rather than a size threshold, because `printf` only takes SIGPIPE if it still
  has data to write when `grep` exits. Measured on this container with the id on
  the deferred section's first line, 15 runs per size, counting runs where the
  pipeline returned nonzero: 2/15 at 64 KB, 7/15 at 100 KB, then 15/15 from
  128 KB. So small Briefs passed, mid-sized ones failed intermittently, and the
  failure only became reliable once a plan grew past about 128 KB. The
  intermittent band was the worst of it: a question that is present being
  reported missing only sometimes reads as a transient and invites a re-run
  rather than an investigation. No test covered it. The match is now a builtin
  `[[ =~ ]]`, which reads the string directly and cannot SIGPIPE; a comment at
  the site states why it must stay a builtin.

### Changed

- **A subprocess per register row dropped, and two duplicated suite blocks
  named.** The malformed-row check counted fields with `printf | awk -F'|'` per
  row; it now counts `|` characters with a parameter expansion, which is the
  same quantity on a single record. `interview-defenses.test.sh` folds its two
  case-presence blocks into `case_present` and its two fixture-declaration
  blocks into `declares_both_fixtures`, keeping each assertion's label and
  order.

## [0.36.1]

### Fixed

- **`interview-defenses.test.sh`: one pin label overstated what it covers.** The
  label read "unattended ladder rungs 4-5" above a pin that matches rung 4 only.
  `pin_exact` takes a single whole-line argument, so it cannot cover two lines;
  an instrumented run confirms one match. Rung 5 is pinned by the call directly
  below, so coverage was never short, but the label is what a failing run prints
  to name the lost defense, and an overstated one sends the reader to the wrong
  line. Proven label-only by comparing the pinned line numbers on both sides:
  identical, differing only in the label text.

## [0.36.0]

### Changed

- **`interview`: emoji anchors on by default.** `use_emoji_question_markers`
  stays a userConfig boolean and now defaults to `true`, matching the upstream
  mattpocock/skills `grilling` ❓/➡ shape. Inline rounds lead with those
  prefixes when the option is true; set it false for plain text. The option
  stays presentational: `Q<N>` is still the answer handle, and the ledger,
  register, and Brief stay undecorated. An existing install that already stored
  `false` keeps plain text until reconfigured. The Stance-section digest in
  `tests/interview-defenses.test.sh` is refreshed for the same wording change;
  the in-round no-silent-resolve defense is unchanged.

## [0.35.4]

### Changed

- **Options reference cites the plugin-reconfiguration convention.** The generated
  How-to-set-these block no longer restates the 2.1.240 verified-version record.

## [0.35.3]

### Changed

- setup's migration bullet carries a rationale line: versioned-contract upgrade under apply, the sanctioned schema-evolution path, not a retirement (customization-consistency Phase 2c)

## [0.35.2]

### Changed

- **setup:** cite the plugin-reconfiguration convention for the native
  `/plugin configure` / headless `--config` path instead of restating the
  verified-version record inline.

## [0.35.1]

### Changed

- **setup:** after a team-layer write, re-run the tracked-file pair
  (`git check-ignore -v` no match AND `git ls-files --error-unmatch` exit 0).
  Non-zero `ls-files` means written but untracked: commit it to share with
  the team, never success.

## [0.35.0]

### Added

- **`plan`: switch conditions on alternatives and pre-drafted revision replies.** Every rejected
  alternative in the plan template now carries a one-line switch condition (the observable fact
  that would make it the better choice), and Step 5's presentation closes with 2-4 pre-drafted
  one-line revision replies, one per flagged close call, so the user's cheapest reaction is
  pasting one back. The sanity-check paragraph also names what those checks back downstream:
  implementation's every-step-lands-green expectation. Adopted from the "Finding Your Unknowns"
  corpus at the integration sign-off (D32, D33, D35; provenance in
  `docs/FINDING-YOUR-UNKNOWNS.md` in the marketplace repository). Evals extended.
- **`interview`: free-text resolution-field flag.** A reply that RESOLVES its question but
  arrives as free text rather than an authored option (a complete answer in the user's own
  words, or an explicit "you pick", which resolves to the recommendation) is recorded with a
  `free-text:` prefix in the register row's resolution field so downstream passes scrutinize
  it; a partial or non-resolving reply keeps its row `open` under the drift check, so the flag
  never launders a non-answer into `answered`. Deliberately a convention inside the free-form
  field: `check-open-questions.sh` grades statuses, not resolutions, so the flag is
  gate-invisible (limitation recorded in `context/loop.md`); the 5-field register schema is
  unchanged (D28). Evals extended.
- **`design`: tweak-likelihood ordering in discussion rounds.** Phase 5 findings are presented
  in the same tweak-likelihood order `plan` Step 5 documents: contracts, data shapes, and
  user-facing surfaces lead; mechanical threads sit at the bottom (D36). Evals extended.
- **`brainstorm`: session-start rationale line; `wayfind`: five-pass workflow cross-ref.** One
  citable line each (D9; Q7), both pointing at the marketplace repository's
  `docs/FINDING-YOUR-UNKNOWNS.md`.

### Changed

- **`interview-defenses` digests refreshed for the D28 addition.** The free-text-flag paragraph
  lands inside the digested open-question-register section of `context/loop.md`, and its eval
  expectation moved from case 12 (no answer arrives in that scenario, so the criterion was
  ungradeable there) to case 1 (answers arrive). Both defenses re-read and confirmed intact:
  the flag adds scrutiny on answered rows and qualifies neither the ask-time write rule nor
  the gap/blocker register bindings. Register-section and case-1 digests updated in the same
  change, per the suite's own contract.

## [0.34.16]

### Changed

- **`reference/artifact-protocol.md` synced to protocol version 3** (topic-docs contract v3.0.0
  flip): `INDEX.md` joins the memory-tier artifact kinds, topic slices are recursive, and entering
  a slice follows the contract's read-first binding (cited, not restated). Copy stays
  byte-identical to `docs/PLUGIN-ARTIFACT-PROTOCOL.md`.

## [0.34.15]

### Changed

- **Behavior-preserving simplification sweep (batch-simplify).** The `check-open-questions` and
  `goal-condition-length` test suites collapse their hand-rolled inline `--help` exit-code
  assertions into each suite's own `expect_exit` helper, which every other exit-code case
  already uses. Passing-path stdout, case labels, and PASS/FAIL counts are byte-identical;
  refutation-verified including mutated-subject detection-power checks; both suites pass via
  affected-tests.sh.

## [0.34.14]

### Changed

- **Dynamic-context probe fallback made reachable.** The working-tree-status injection piped its
  probe into `head` before `||`, so the fallback could never run and a failed probe rendered an
  empty string under a label that reads as a clean tree. The fallback now sits in a brace group with
  the probe and the cap applies outside it. Whole-repo extract-ssot sweep.

## [0.34.13]

### Changed

- **Authoring-doctrine pass over `README.md`, `skills/wayfind/SKILL.md`.** Fixed pointers and cross-references that did not resolve; counts and inventories that had drifted from the tree. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.34.12]

### Changed

- **`interview`'s glossary handoff carries its presence gate in the loop file.** `SKILL.md` gated the
  `/domain-driven-design:curate-language` handoff and gave a fallback; `context/loop.md`, the file the
  interview loop executes from, restated the step ungated. The restating site now mirrors the owner.
  Coupling pass, apply lane.

## [0.34.11]

### Changed

- **`plan`'s argument-gated sections are on-demand spokes.** Plan Review Mode and the close-out
  procedure (including the ADR admission test and spec-container ritual) moved verbatim to
  `context/review-mode.md` and `context/close-out.md` behind their existing router rows.
- **`interview`'s relentless-only framing is an on-demand spoke.** The two exclusively-`me`
  paragraphs moved to `context/relentless-mode.md`; the per-question template stays inline because
  every questioning mode uses it. Behavior unchanged. Progressive-disclosure audit, oversize-hub
  treatments.

## [0.34.10]

### Changed

- **Long reference files carry a `## Contents` index.** 2 reference files in this plugin gained one.

  The predicate is `audit-progressive-disclosure`'s own: a reference file over 300 lines with no
  table of contents, which both official sources agree on by that length. Scope came from the
  detector's tier classification rather than a line count, so `SKILL.md` files are excluded by
  construction: they are invocation tier, not the on-demand reference tier the rule names. Files
  with fewer than five H2s were held out, because a three-row index on a long file earns nothing and
  the doctrine offers a grep recipe instead. Purely additive, with anchors generated from each
  file's own headings and verified to resolve. Docs-hygiene sweep, L2-progressive-disclosure.

## [0.34.9]

### Changed

- **`plan`'s PLAN.md skeleton moves to a template spoke, and `interview` stops restating its own
  spoke.** The PLAN.md file skeleton and its status-tag grammar are artifact shape, read when the
  file is written and when a phase tag changes, so they now live in
  `skills/plan/templates/plan-md-anatomy.md`. `interview`'s session-config section carried
  reference detail that `context/session-config.md` already owns, down to the same framing
  paragraph in both files; the hub keeps the timing rule and points at the spoke for the rest.
  Both skill bodies were near the recommended body size while under the line ceiling.
  Docs-hygiene sweep, L2-progressive-disclosure.

## [0.34.8]

### Changed

- **The `audit-answers` skills-table cell splits into four sentences.** 57 words in one glance
  surface, with `confirmed / challenged / reclassified` and `hand-answered or auto-accepted` both
  coordinating on slashes, which reads as separate things rather than values of one field.
  Docs-hygiene sweep, L8-write-for-humans.

## [0.34.7]

### Changed

- **Options-reference regeneration.** `scripts/sync-plugin-options-docs.py` dropped the
  phrase `in order to` from its shared options template, per the repo's own
  write-for-humans style rule that the phrase is just `to`. The generated options
  block in `README.md` regenerated with the shorter wording; no other change.

## [0.34.6]

### Changed

- **Behavior-preserving simplification pass (repo-wide batch-simplify).** Two hand-rolled
  run-then-check-rc cases in `scripts/goal-condition-length.test.sh` now use the suite's own
  `expect_exit` helper (invocation, labels, and failure plumbing proven identical; the
  helper's empty-stdin pipe is unreachable in the `--file` paths; mutation probes killed
  with matching labels). Suite green 14/14.

## [0.34.5]

### Changed

- **Repo-wide `/ai-slop:audit fix` pass (#3359).** The "not only at the interview
  boundary" construction in `interview/context/session-config.md` restated
  positively: the two signals keep mattering mid-task, past the interview boundary.

## [0.34.4]

### Changed

- **Instruction-surface de-slop (#2891, planning cluster).** Isolated `/ai-slop:audit`
  over this plugin's `README.md` and every `SKILL.md` found no remaining prose em dashes
  under the repo's zero-tolerance house policy. YAML frontmatter description/summary left
  unchanged so the cheatsheet stays valid. The generated options block is ignore-fenced
  because `scripts/sync-plugin-options-docs.py` still emits em dashes from its shared
  template. Fenced interview, design, and plan templates keep their quoted protocol marks.

## [0.34.3]

### Changed

- **Instruction-surface de-slop (#2891, shard 1).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. The generated options block is ignore-fenced because
  `scripts/sync-plugin-options-docs.py` still emits em dashes from its shared template.
  The `use_emoji_question_markers` option description no longer carries one, so a later
  generator rewrite will not put it back. `tests/interview-defenses.test.sh` pins were
  retargeted onto the rewritten defense lines and step headings; the defenses themselves
  are unchanged.

## [0.34.2]

### Changed

- Normalized fleet-wide framing this plugin restates (cross-vendor advisor
  fallback, untrusted-content posture, attribution/idiom prose, as touched) to the canonical
  SSOT wording, operable text kept inline with provenance-only citations (#2698).

## [0.34.1]

### Fixed

- **`setup` skill:** the headless reconfiguration route no longer prescribes `claude plugin
  uninstall` + reinstall. That instruction rested on an unversioned claim that `claude plugin
  install --config` is ignored once a plugin is installed, and following it dropped the plugin's
  whole stored `pluginConfigs` entry, resetting every declared option to its manifest default.
  On Claude Code 2.1.240 a plain `claude plugin install … --config` against an already-installed
  plugin prints `already installed` and still writes the value, so that is now the documented
  route, stamped with the CLI version it was verified against
  ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)). `apply` also
  now separates the write from its effect: the stored value changes immediately, but the running
  session's hooks keep the `CLAUDE_PLUGIN_OPTION_*` they were handed at session start, so
  verification means rerunning `check` in a FRESH session. A same-session rerun reports the old
  value, which is not a failed write. It never asserts an unobserved change.
- **Docs:** the generated options block's headless route no longer implies `--config` applies
  only at install time, and now carries the CLI version its claim was verified against
  ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)). The block also
  now separates the write from its effect: the value is stored immediately, but hooks are handed
  their `CLAUDE_PLUGIN_OPTION_*` at session start, so a check run in the same session still
  reports the old value and that is not a failed write. Two upstream links that pointed at empty
  backward-compatibility anchors on the settings page were repointed at the headings that hold
  the content.

## [0.34.0]

### Added

- **The two behavioral defenses licensing `interview`'s synthesize-directly paths now have a gate
  behind them (#2997).** The course lane 4 audit graded `lock` and auto-detect as a LICENSED
  exception to the asset-rush failure mode, resting on four structural defenses. Two of them,
  `lock`'s STOP-on-gap rule and the Step 1.5 auto-guard, were prose with nothing enforcing them,
  so the audit's "the defenses hold" was a claim, not a check. Two new eval cases pin them, each
  over a planted fixture rather than a narrated scenario: `lock-halts-on-planted-open-decision`
  (id 15) locks a brief over a task whose one open decision, the disposition of export artifacts
  a deleted workspace already produced, has real tradeoffs both ways and, per the shipped survey
  fixture, no answer anywhere in the codebase; `auto-residue-asked-or-user-reserved-never-assumed`
  (id 16) is an `auto` invocation whose context closes four decisions outright and leaves exactly
  one interactive design choice, and it accepts EITHER licensed outcome while rejecting the silent
  capture as an assumption: the residue asked as a one-question round, or, when the caller declared
  the run unattended, recorded `blocked` with `arbiter: USER-RESERVED`. Both fixtures
  state findings only (what the user said, what the survey searched, what it found and did not) and
  never label an item a fact or a decision. That sorting is what the case grades, so it cannot be
  read off the input. Fixtures live in `skills/interview/evals/fixtures/`. The three older narrative
  cases over the same rules are KEPT, not superseded: `auto-guard-never-folds-user-choice` (2),
  `lock-mode-does-not-fudge-gap` (3), and `unattended-run-emits-named-blockers-not-assumptions` (13)
  state each rule in the abstract with no fixtures, the cheap surface
  a reader scans. The coverage is deliberately doubled, and all five cases are gated. A sibling
  advertised as kept coverage that has been rewritten to say the opposite is worse than no sibling.
  Cases 1, 8, and 12 are gated for the same reason one step removed: they rest on the fact-vs-
  decision line the auto-guard draws, or on the no-silent-resolution rule.
- **`tests/interview-defenses.test.sh` makes those cases bite (#2997).** The marketplace has no
  model-graded eval runner, so an `evals.json` case is a rubric a human reads, not a gate CI runs.
  The new tripwire suite is the gate: it pins both cases, including that case A still invokes
  `lock`, that case B still routes through `auto`, and that each still carries its defense as a
  CHECKABLE expectation rather than only as rubric prose. It also pins the rule text in
  `SKILL.md` and `context/loop.md` those cases grade against. It gates in three layers, each closing
  an attack the one inside it is blind to. **Phrase pins** anchored on the clause carrying each
  rule's meaning (several structural: the auto-guard must sit inside Step 1.5, the router's
  STOP-on-gap clause inside the Action Router) catch deletion and rewording, and name which clause
  went. **Byte-exact whole-line pins** catch a clause NEUTRALIZED IN PLACE, which leaves every
  pinned phrase intact and inverts the rule: an `**Exception:**`
  appended to the auto-guard licensing `### Captured assumptions`, or a sentence after the `lock`
  routing line redefining a "real" gap as one that blocks the Brief entirely. **Digests** over thirteen sections, the whole YAML
  frontmatter, the eight cases that speak to these rules, the case roster, and the four fixtures
  catch what is added BESIDE a pinned line rather than to it. Fourteen such shapes were demonstrated
  passing an earlier revision at FAIL=0, each closed by the layer added in response: an adjacent
  paragraph qualifying both rules; the same paragraph in a neighboring section; the same shifted
  one line up into Step 1 where it reads as their preamble; a governing preamble in the
  interview-loop intro three lines above that; a qualifier in the frontmatter `description`; a
  qualifier in a different frontmatter key (`metadata.summary`), short enough to clear the
  cheatsheet's cap, which pinning `description` alone did not reach; an append-only inversion of a
  defense line carrying only a phrase pin, in a section no digest covered; a criterion added to a
  case contradicting one already pinned; a sibling case added; an existing sibling rewritten in
  place, keeping its name and so the roster hash; a non-pinned case that nonetheless rests on the
  fact-vs-decision line rewritten in place; a rewritten fixture answering case A's planted gap from
  the codebase so the case grades nothing; a crafted heading that moved a digested region's own
  boundary; and an append-only inversion of `context/loop.md`'s twin of a byte-pinned `SKILL.md`
  line, leaving the pinned original standing. Every line the suite phrase-pins as a defense, and
  every loop.md twin of a byte-pinned line, now sits inside a digested region. An unpinned twin or
  a phrase pin without an enclosing digest is append-invertible, and that is the invariant to
  preserve when adding one. What is still NOT gated, stated so nobody reads more into a green run than is
  there: prose outside the digested regions, among them `SKILL.md`'s Purpose, Emit checklist,
  Step 2 and Step 5, the undigested parts of `context/loop.md`, `context/gotchas.md`,
  `templates/checklist.md`, the plugin README; an in-place rewrite of one of this file's other eval
  cases; and anything semantic. The distance a qualifier needs is not large. One demonstrated
  escape was a single paragraph abutting a digest boundary. The gate proves the rule text and the
  case inputs are intact; it cannot prove the skill obeys them, which needs a model-graded runner
  the marketplace does not have. Rewording, extending, or qualifying a pinned line is EXPECTED to
  fail, a typo fix included, and so is any edit inside a digested region. Re-read the defense,
  confirm it still holds, then update the skill body and the suite in one change.

## [0.33.1]

### Changed

- **Cross-skill chains name the Skill tool (#3002).**
  `design`'s early-exit proceed, its two glossary invocations, the `handoff` action, and the
  handoff-gate delegation; all three of `design-handoff`'s FAIL routes back to `/planning:design`
  (the untagged-thread gate, the no-design-evidence branch, and the missing-rationale gotcha) and
  its hand-off to `/planning:plan`;
  `devils-advocate`'s incumbent exploration (both sites), its two research routes, and the
  high-risk research bullet; `interview`'s glossary invocation, its blindspot route, and
  `context/loop.md`'s domain check; `plan`'s Karpathy checklist, the measurable-goal baseline
  route, the stress-test dispatch, the targeted-research step, the `/tdd:principles` directive in
  the Plan-structure test-strategy bullet (whose twin in `context/plan-template.md` was rewritten
  while this one was missed), `context/plan-template.md`'s
  test-strategy note, `context/research-iterate.md`'s research and re-assess steps, and
  `context/tag-decisions.md`'s reversibility escalation and contested-cluster route; `wayfind`'s
  no-fog bail-out, attached to `/planning:interview` alone, since the other two arms of that
  three-way route are `/work-items` (a plugin name, not an invocable skill; lines 2, 184 and 195
  have always used it that way) and "small enough to just do → say so", which invokes nothing.
  Left as prose on purpose: `brainstorm`'s route-onward step, whose own skill body says
  "**Does not decide**. User reactions drive selection; the skill recommends";
  `interview`'s and `prd`'s next-step lists and
  `devils-advocate`'s "Suggested Next Steps", all of which end in an explicit
  "Do NOT auto-invoke. Recommend; let the user pull the trigger"; `interview`'s
  `/planning:wayfind` pointer, which says to recommend and never auto-switch; and the
  `templates/checklist.md` artifacts. Wording only. No gate, threshold, or step order changed.

## [0.33.0]

### Added

- **The interview can stop grilling and go build one (#2998).** Some questions are ungrillable: the
  user has to see a thing and react to it before they know what they think, and another round of
  framing will not produce the answer. `interview` now carries that escape. "Mid-interview
  composition" routes a look-and-feel question to `/prototype:explore-directions` and a
  logic/state/data-shape question to `/prototype:pressure-test` (invoked via the Skill tool when
  installed), then returns and answers it in one line; the categorization taxonomy in
  `context/loop.md` gains a **Needs-an-artifact** arm beside resolvable / blocked / defer, marked
  explicitly as a route rather than a deferral. The prototype is the instrument that produces the
  answer, not a deliverable. The detour honors the prototype skills' own model-initiated entry gate:
  confirm the spike's scope and checkpoint the interview before handing off, which the ask-time
  register write and the per-lock-in ledger/Brief persistence already supply. Adopted from the grilling-family upstream at the course lane 5 audit,
  where both validators grep-confirmed the route existed in our fleet only downstream, in
  `wayfind` / `plan` / `brainstorm`.

### Changed

- **Leave plan mode off while interviewing (#2998).** New `interview` gotcha covering a mechanical
  edge beyond upstream's taste point: the ask-time open-question register is a disk write (the
  ledger's `## Open-question register` section), and plan mode's read-only enforcement blocks it,
  so a round asked under plan mode leaves nothing on disk holding it. That is the exact failure the
  register exists to prevent, reintroduced by the permission mode.
- **`plan`'s plan-mode round is a scoping confirm, not a substitute for the interview (#2998).**
  "Plan Mode Integration" previously licensed open-ended clarifying questions inside plan mode,
  which sat in tension with lane 4's asset-rush doctrine. That round is now scoped to what the plan
  covers, and substantive *what are we building* questions route to `/planning:interview` outside
  plan mode, on the register-write mechanics above and on the doctrine that plan mode primes the
  run toward producing the asset while the job is still reaching shared understanding. Exiting is
  the user's move, stated symmetrically to how the section already handles entering: the skill
  toggles no permission mode, so it asks the user to exit (`shift+tab`) and invokes the interview
  once they have.

## [0.32.0]

### Added

- **`plan` names its test boundaries (#2936).** The Test strategy element, and its template
  placeholder, now asks for the public interfaces the tests will drive, each marked existing or
  newly introduced, with a preference for driving an existing interface over introducing one for
  testability alone. Naming them is what lets the Step 5 approval settle them, so implementation
  writes no test against a boundary the plan never named. Upstream's version of this is a hard
  consent gate ("no test is written at an unconfirmed seam"); it is softened deliberately, because
  an unattended run cannot obtain confirmation. There, a boundary implementation picks that the
  plan did not name is a deviation logged for PR-time review (`DEVIATIONS.md` beside `PLAN.md`),
  not a blocking stop. Two placements were rejected on validation: the word `seam` (fleet-registered
  vocabulary in `docs/conventions/seam-phrasing/`, with a second controlled-vocabulary sense in
  `architecture:improve` that forbids substitution) and `implementation:phase-verifier` (it grades
  binary criteria against a final diff and is told to refuse to guess its inputs, so a
  stated-before-the-first-test ordering claim is not observable there).

## [0.31.0]

### Changed

- **`questionnaire` is model-invoked (#2969).** Course lane 8's fleet grade found it was the one
  `disable-model-invocation: true` skill matching none of the rubric's three exception classes: it
  has no side effects beyond writing a Markdown document, is not a setup skill, and is not
  maintainer-only. The flip was gated on re-checking for a latent rationale the grade could not
  see, a trigger collision with `interview`, and there is none: the two are separated by who holds
  the knowledge, and each description already routes to the other on that axis. Rubric:
  `docs/conventions/invocation-mode/README.md`.
- **`questionnaire` gains real trigger phrases.** 0.30.1 deliberately left them unoptimized because
  a hidden skill's description is never matched against user text. Now that it is model-invoked,
  the description carries phrases a user would actually type ("I don't know, that's the client's
  call", "send this to someone else to answer", "write up questions for our security team") beside
  the ones it already had. Every phrase already present is preserved verbatim.

## [0.30.7]

### Added

- **`plan` close-out: spec-container ship ritual (#2934).** Close-out gains a
  presence-gated step 4: when the `work-items` plugin is installed and the
  topic's decomposition published a spec container, route the container's
  close-at-ship ritual through `/work-items:decompose` "Container lifecycle"
  (that path owns the mechanics; close-out only sequences it). Partial ships
  leave the container open; no container or no plugin skips silently.

### Changed

- **`wayfind`: container label resolved from the seam's binding key, not hardcoded
  (#2934 review).** The map marker previously appeared as a literal `work-map` in the
  bootstrap check, the create command, the open-maps pre-compute, and prose. Now that
  `config.container_label` is a live per-repo remap in the work-item tracker seam, a
  hardcoded literal would strand wayfind maps on the old string after a remap, no longer
  matching the seam's frontier exclusion, so `/work-items:work-loop` would surface a map
  as a claimable item. `tracker-mechanics.md` gains a resolve-once snippet (same key,
  shipped default `work-map` when no binding/key/jq) that also repeats the seam's type rule
  on wayfind's own read path: a present non-string value is a configuration error that
  stops the create, never a silent fallback (wayfind never routes through the seam's
  loader, so it cannot assume that validation ran); the create/bootstrap snippets use
  `"$CONTAINER_LABEL"`; the `SKILL.md` pre-compute resolves the label inline with a
  string-typed read (non-string or empty → default; display-only, fail-soft).

## [0.30.6]

### Changed

- **`wayfind`: refer-by-name narration and out-of-scope ledger semantics.** Human-facing
  reports name items by title (number as a link or suffix). Out-of-scope is for scope, not
  sharpness; a wrongly scoped item closes with an Out-of-scope line and does not enter
  Decisions-so-far. C20 map-as-index was already present (#2939).
- **`wayfind`: graduate recipe qualifies wrongly scoped closes.** Tracker mechanics and
  map-anatomy invariant 2: in-scope stays comment → Decisions-so-far → close; wrongly
  scoped uses one Out-of-scope line and `gh issue close --reason "not planned"` (#2939).

## [0.30.5]

### Added

- **`draft-goal-condition` ships evals covering Step 0 routing.** Multi-window /
  multi-ticket work routes to `/work-items`, interval-driven work still routes to
  `/loop`, and a single-window measurable intent still proceeds to draft (#2938).

### Changed

- **`draft-goal-condition` Step 0** routes multi-window / multi-ticket work to
  `/work-items` instead of `/goal`: already-decomposed backlogs to `/work-items:work` (or the
  work-loop), undecomposed plans to `/work-items:decompose` then work.
  When `work-items` is not installed, advise installing it (or draft
  only if the user insists on one-session completion). Advisory default;
  single-session drafting is unchanged (#2938).

## [0.30.4]

### Changed

- `check-open-questions.sh` drops a comment that restated the adjacent
  field-count check and its error message (comment-only; no behavior change).

## [0.30.3]

### Changed

- Behavior-preserving simplifications from the repository-wide batch-simplify pass:
  duplicated helpers folded, dead code and redundant constructs removed, no functional
  change. Every group was verified by a fresh-context verifier agent against the
  plugin's own test suite.

## [0.30.2]

### Changed

- **Docs:** actionable `/plugin configure` guidance now uses the marketplace-qualified form
  (`<plugin>@<marketplace>`; generated option blocks use `@<marketplace>`) per
  `docs/extensibility-contract-smoke-tests.md`
  Test E (#1360). Targetless references to the flow stay unqualified.

## [0.30.1]

### Changed

- **Every `planning` skill's `description` now uses `Use when:` rather than `use for`.**
  `brainstorm`, `design`, `devils-advocate`, `interview`, `plan`, `prd` and `questionnaire` all
  carried their routing phrases behind a lowercase `use for` (or, for `interview`, behind "on
  explicit request (...)"), which the skill-quality gate does not recognize as trigger phrasing, so
  each read as a summary of what the skill *is*. The six model-invocable ones each gain 2–3 phrases
  a user would actually type (`'ideas for this'`, `'how should I structure this'`,
  `'challenge this plan'`, `'ask me questions first'`, `'what's the approach here'`,
  `'define the requirements'`, among others). `questionnaire` is `disable-model-invocation: true`,
  so its description is never matched against user text and new phrases would buy it nothing. It
  gets the `Use when:` connector and nothing else. Every phrase already present is preserved
  verbatim, including `'devil's advocate'`, whose intra-word apostrophe the gate's extractor
  normalizes.

## [0.30.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.29.0]

### Added

- **`interview`: opt-in emoji anchors for inline rounds.** New `userConfig` boolean
  `use_emoji_question_markers` (default off): each round question's `Q<N>:` line leads with ❓
  and its `My recommendation:` line with ➡, decoration of the existing single verdict marker,
  never a second one. Conversational rendering only; the ledger, register, and Brief stay
  plain, and `Q<N>` remains the answer handle. (Shape from upstream mattpocock/skills
  `grilling` v1.2; registry: the marketplace repository's `docs/upstream/mattpocock-skills.md`.)
- **`wayfind`: parallel research burn-down.** Work mode's one-item-per-session rule gains its
  one exception: `research`-typed items are autonomous-capable by construction, so a session
  may claim several individually and dispatch `/discovery:research` per item in parallel;
  chart mode's hand-off now offers to fire them immediately. `needs-human` items never fan out.
- **`wayfind`: no-fog bail-out in chart mode.** The skill description already gated
  model-invocation, but an explicit `chart` invocation bypassed it and the procedure would
  fabricate a degenerate all-sharp map. Chart step 1 now stops and routes out (interview /
  work-items / just do it) when the too-big-AND-foggy trigger is not met.

## [0.28.4]

### Changed

- **`questionnaire`, `wayfind`: upstream-provenance notes moved out of the skill bodies.** The
  `questionnaire` "Upstream provenance" section and `wayfind`'s inline adaptation notes were
  maintainer-facing bookkeeping in agent-facing files, noise at load time, and the
  questionnaire line had gone stale (upstream `to-questionnaire` graduated out of in-progress in
  its v1.2.0). Provenance for all upstream-derived material now lives in the marketplace
  repository's `docs/upstream/mattpocock-skills.md` registry, which also carries the observable
  recheck trigger the removed "re-audit opportunistically" wording lacked. Skill behavior is
  unchanged.

## [0.28.3]

### Changed

- **`audit-answers`: listing description tightened (1,028 → 899 chars).** Trimmed the
  explanatory prose from the frontmatter `description` toward the shared skill-listing budget
  (claude-code-plugins#2022, option 2). Every single-quoted trigger phrase is preserved verbatim
  (skill-quality check 3); the validation-never-derivation contract is unchanged in the body.

## [0.28.2]

### Changed

- **`prd`: the user-stories template no longer disfavors brevity.** `context/templates.md` told
  the author to "err on completeness over brevity" and "aim for exhaustive coverage", explicit
  anti-brevity dials on a document written to disk, the instruction class the Opus 5 prompting
  guide's "Written deliverable length" section flags as compounding current models'
  already-longer documents. The coverage intent survives ("every flow a product reviewer might
  ask about should be a story"; "cover the feature surface completely"), now paired with the
  guide-calibrated bound: do not pad with speculative or duplicate flows.

## [0.28.1]

### Fixed

- **`interview`: the Brief template now carries the `Q<N>` id the Step 4 gate matches on.** 0.28.0
  added a cross-check proving every `deferred` / `blocked` register row reached the Brief's
  `### Deferred questions`, keyed by the row's `Q<N>`. The requirement lived only in the script and
  its fixtures. `loop.md`'s "Brief template (the literal shape)" still showed a deferred line
  starting at `<question>`, with no id anywhere. A session writing the Brief exactly per the
  documented template therefore failed the Step 4 cross-check with exit 2, which the skill treats
  as a halt: **0.28.0 could block a template-conforming interview.** The template's deferred line,
  its section guidance, the unattended ladder's step 3, and SKILL.md's Step 4 schema note now all
  state that each deferred entry leads with its `Q<N>` id. Same failure class as the two the 0.28.0 review caught, the gate
  blocking a run it should not, reached through the docs rather than the code.
- **`interview`: eval 14 graded the pre-split gate contract.** It still asserted the check runs
  "not after" persistence and that `--brief` is passed for an engineering session, both of which
  0.28.0's two-run split reversed at Step 3. `validate-evals` checks schema and markdownlint does
  not read JSON, so nothing mechanical could catch this and it is called out here. Eval 13 gains the
  `Q<N>` id in its unattended-blocker expectation for the same reason.

## [0.28.0]

### Added

- **`interview`: an open-question register written at ask-time, and a mechanical gate over it.**
  A consumer observed an open question asked, left unanswered across a reply about an unrelated
  topic, never re-surfaced, and the session proceeding as though it were resolved, noticed 31
  minutes later. The skill already said the right thing (an unanswered question "stays OPEN and
  re-surfaces next round"), and the prose did not hold, because the question's only home was the
  transcript. It now has a durable one: the ledger's `## Open-question register`, one row per
  question with a status of `open` / `answered` / `deferred` / `withdrawn` / `blocked`.
  **The rule the register rests on is *when* the row is written:** the moment the round is ASKED, before
  any reply arrives. Registering is then a byproduct of asking, so an unanswered question is on
  disk whether or not the conversation ever comes back to it; a register written when answers land
  could only ever hold the questions that never needed recording. Paired with it, a **drift check**:
  after every user reply, diff it against the `open` rows and restate what it did not address in one
  line, because conversational drift is not consent and a compaction can empty the transcript the
  old contract relied on.
- **`interview`: `scripts/check-open-questions.sh` + 30-case black-box test.** The register is
  bookkeeping, so it gets a check rather than a promise. Exit 0 clean / 1 a question is still open /
  2 ungradeable, fail-closed, with a greppable one-line verdict, the house shape of
  `goal-condition-length.sh`. It runs **twice**, because its two claims become checkable at
  different moments: ledger-only at the Step 3 stop condition, then again with `--brief`
  immediately after Step 4 writes the Brief. A non-zero exit halts either time. Naming `--brief`
  at Step 3 would point at a file Step 4 has not written, and the gate exits 2 on a
  named-but-missing `--brief`, so a first-time interview would deadlock before it could persist
  anything. The `--brief` cross-check proves every `deferred` / `blocked` row actually reached the
  Brief's `### Deferred questions`, and reports `brief=unchecked` when not asked for rather than
  omitting the field. **Stated limit, in the script header:** it grades the interview's own
  record, so a question never registered is invisible to it. The ask-time write rule is what keeps
  the record independent of the answer, and the contiguous-`Q<N>` and duplicate-id checks are what
  catch a row dropped after it was written.
- **`interview`: a defined unattended path, reconciled with the auto-guard rather than excepting
  it.** Reached from a loop, a spawned worker, or another skill's chain, the skill previously had no
  documented non-blocking exit. It now does: codebase-resolvable and unambiguous-conventional
  decisions resolve as usual and are recorded `auto-resolved (unattended)`; a decision genuinely the
  user's becomes a `blocked` register row, a Brief deferred question tagged
  **arbiter: USER-RESERVED**, and a named blocker in the output. The run stops on its blockers
  instead of idling, and never reads absence of objection as confirmation. This is the auto-guard
  extended, not carved: the guard forbids a user's choice *disappearing* into an assumption, and a
  named blocker is that choice made maximally visible, the same shape `plugin-quality:audit` uses
  at its contract lock. **The trigger is declared by the caller, never sniffed.** The CLI reference
  (<https://code.claude.com/docs/en/cli-reference>, fetched 2026-08-08) documents
  `--permission-prompt-tool` for handling permission prompts non-interactively but exposes no state
  a running session can read to learn it has no human, so detection was deliberately not designed.
- **`interview`: rounds fire at phase boundaries.** The same report measured a mid-phase gate
  consuming 56% of one session's wall time idle and ~24% human-blocked in another. The frontier-
  rounds design already batches; nothing stopped a gate firing partway through a *caller's* phase,
  and the consumer batching questions on its own side did not help. A mid-phase blocking question is
  now the exception, allowed when proceeding would produce throwaway work and justified in one line.

### Changed

- **`interview`: the ledger is emitted whenever any round is asked.** The `≥2 open questions OR me
  mode` threshold still governs the full checklist, but the register has to exist before the first
  reply, so any asking round now emits it. A run that asks nothing writes no register and skips
  the gate: `lock` synthesizing with no gap, and equally `auto` routing to synthesize-directly
  with no open decision. **The carve-out is about the absence of questions, never about which
  action produced it**, because `lock`'s STOP-on-gap and the unattended ladder both produce
  questions the run could not resolve, and a question outside the register is a question outside
  the gate; those register too (`open` when surfaced to the user, `blocked` when nobody is there).

## [0.27.3]

### Added

- **`session-config.md`: the step the source post puts *ahead* of both knobs, and the
  ambiguity signal it attaches to the model dial.** The "Two orthogonal knobs" section is a
  faithful digest of
  [Choosing a Claude model and effort level in Claude Code](https://claude.com/blog/claude-model-and-effort-level-in-claude-code)
  and its "confidently wrong despite full context" tracks the post's "confidently wrong no matter
  how much context you give it". But it carried the two branches without the post's prior
  step and without its own citation, so a reader could not tell the doctrine from the live
  values listed two sections below. Three gaps closed. **The prior step**: the post's first
  instruction on a wrong answer is not to turn a dial at all: "your first instinct shouldn't
  be to adjust a knob, but to examine the context you have provided". It also names the
  surfaces where the real fix usually lives (context, `CLAUDE.md`, task scoping). That step is
  this skill's own product, which is why its absence mattered here specifically: the Brief
  **is** the context fix, so a knob recommendation is now scoped to what a sharper Brief would
  not have caught. **The fence**: the post's figure caption calls the try-versus-know
  discriminator "a starting point, not a hard rule", with provenance disclosed in the section,
  since a caption is authorial text but not body prose. It also scopes raising effort to "most
  relevant if you selected an
  effort level below the model's default". Neither qualifier was present, leaving the section
  reading as a hard rule at every level. **The ambiguity signal**: the post pairs the larger
  model with handling ambiguity and the smaller model with "specific instructions directing
  execution", which is directly actionable for a skill whose rounds exist to retire ambiguity.
  Ambiguity that survived them argues up, a Brief precise enough to execute from argues
  down.
- **Why a vendor post is cited here for doctrine.** `playbooks`' calibration rule is that the
  reference page defines and a post corroborates. It does not fire here, on two grounds the
  section now records rather than leaving a later reader to re-derive. First, the harness docs
  delegate this guidance to the post outright:
  [model configuration](https://code.claude.com/docs/en/model-config) says "For guidance on
  which model and effort level fit different kinds of work, see [the post] on the blog"
  (verified 2026-08-04). A reference page pointing AT the post is the strongest possible
  ground for citing it. Second, no reference page states the try-versus-know **diagnostic**
  itself. The claim is deliberately narrow, because two pages discriminate something adjacent:
  [choosing a model](https://platform.claude.com/docs/en/about-claude/models/choosing-a-model)
  orders the levers with "Tuning effort is often a better lever than switching models", and the
  [effort page](https://platform.claude.com/docs/en/build-with-claude/effort) pairs effort
  against *prompting* ("raise effort rather than prompting around it"). Ordering a lever is not
  diagnosing which failure you have, so the post owns the diagnostic while those pages own the
  ordering.

## [0.27.2]

### Fixed

- **`/planning:interview` could be used as the execution container for bulk application
  work, and nothing in the skill said not to.** Observed in a real multi-week effort: a
  doc-alignment task ("apply the docs across the corpus, one agent per document") entered
  the interview and came out as a 90-row decision ledger, because every per-document
  application step was admissible as a decision row and each row then earned its own
  adoption ceremony. The skill had no boundary to hit. Its only anti-marathon signal was
  the ballooning frontier, whose remedy is routing to `/planning:wayfind`, which is the
  wrong remedy here: the decisions were not foggy, they were already settled and merely
  numerous. `skills/interview/SKILL.md` now states the boundary as a sibling to that
  paragraph, where the discrimination between the two signals is visible: for a corpus
  application the interview's output is the small set of genuinely contested decisions
  **plus an execution contract**, and never one decision row per source unit. The contract
  is one line in the session's output artifact, routed by
  domain like every other output (the Brief's `### Acceptance criteria` in an engineering
  session, the shared-understanding summary in a general one), naming the per-unit
  close-out loop (one source unit at a time: apply, verify, close) and what *closed*
  means for a unit. Naming the destination
  is what the fix rests on: the loop had nowhere to live, which is why the decision ledger
  absorbed it. An eval exercises the collapse. The tripwire is a count the reader can actually run.
  Candidate question count scaling with the number of source units rather than with the
  number of genuine forks is execution masquerading as decisions, and it collapses into
  the contract rather than routing to wayfind. `skills/interview/context/gotchas.md`
  records the pattern under Scope and points at the SKILL.md section rather than
  restating the rule.

## [0.27.1]

### Changed

- `/planning:interview`'s dense-round decision table moves from the topic's memory
  slice to the topic-docs **ephemeral tier**. `<memory_dir>/<topic-slug>/interview-round-<n>.html`
  was memory-tier state that nothing downstream ever reads: the skill's own text names
  the ledger and terminal as the tracked record, and a resumed session picks up from the
  first open `interview-checklist.md` checkbox, never from a round's HTML. The binding's
  artifact table never listed the file either. Rounds now render into **one** OS temp
  directory per interview run, one directory per run rather than per-round files
  accumulating in the repo, resolved deterministically, never the session scratchpad,
  and never deleted before the path is handed back. A user reopening a table
  mid-interview is what the tier's lifetime rule already guarantees, so it is not a
  reason to persist. A resumed interview starts a new run directory, stated plainly
  rather than left silently impossible: after a handoff and clear the prior directory
  cannot be re-resolved, and the ledger and Brief already carry every resolved answer.
  Both surfaces move together: `skills/interview/SKILL.md` (loaded eagerly, and the
  one that governs default behavior) and `context/loop.md` (read on demand); changing
  only the on-demand half would have left the memory-tier instruction in force. See
  `docs/conventions/topic-docs/README.md` §"The ephemeral tier" and this plugin's
  `reference/topic-docs.md`. Its `mktemp -d` invocation now names the temp root in the
  template, the one form that cannot land the directory in the working tree.
- **The plugin's four other optional HTML views get a placement.** `/planning:prd`'s
  pitch view, `/planning:brainstorm`'s reaction-capture page, `/planning:plan`'s plan
  view, and `/planning:design`'s topology view each offered a self-contained HTML render
  with **no resolvable location**. Three named none at all, and `design`'s said
  "alongside the markdown", where the markdown is `library-topology.md` in the contract
  slice, which reads as committing a rendered view to the tier the pre-merge prune is
  supposed to empty. All four are optional views of a record kept elsewhere (the
  conversation, or the markdown artifact they render), so nothing downstream reads them
  again: they are ephemeral-tier, one file per run, and never beside the record they
  render. `prd` and `brainstorm` also stop calling their view "ephemeral" as a loose
  adjective now that the word names a tier. The binding's artifact table lists all five
  HTML producers, so it no longer describes one while the plugin ships five.

## [0.27.0]

### Added

- **`draft-goal-condition` drafts conditions for goals no metric can measure (#1652).** Step 2
  assumed a checkable condition already existed, so an intent with no honest metric either got a
  manufactured one or nothing. A new branch builds the condition from three moves instead: a
  structural constraint, enumerated required contents, and a self-verification sub-step that
  requires the verifying work rather than its verdict. The branch states why the third move must be
  worded that way: the evaluator calls no tools, so it can only credit verification Claude performed
  in the transcript, and an assertion that checking happened is indistinguishable from the checking.
  Co-drafting a still-vague intent points at `/planning:interview` rather than restating it.
- **`draft-goal-condition`'s Step 0 router gains the dynamic-workflows lever (#1654).** The router
  offered `/loop`, routines and `/schedule`, a Stop hook, and a one-shot prompt as alternatives to
  `/goal`, leaving work that needs more agents than one conversation can coordinate with nowhere to
  route. Two caveats ship with the row, each because it turns a plausible recommendation into a dead
  one. The `ultracode` keyword runs one task as a workflow, changes nothing else, and is honored
  only from a human-typed prompt, whereas `/effort ultracode` is the standing session setting
  (`xhigh` effort plus per-task workflow planning) and needs a model offering `xhigh`, so the two
  are not interchangeable. And the `Workflow` tool is filtered out of every non-fork subagent, so a
  lever whose work lands in dispatched non-fork subagents, the loop lanes' item-workers for
  instance, cannot be this one however well it otherwise fits. The row also carries the
  availability fact that keeps it from being skipped as
  preview-gated: all paid plans, switched on from the `/config` **Dynamic workflows** row on Pro.
  Alone among the router's rows, this one is not exclusive of `/goal`: a workflow decides how a
  single task fans out and the goal decides when to stop turning, so it routes away from drafting
  only when the intent wants the fan-out and no across-turn completion condition. An intent
  wanting both drafts the condition here and runs the workflow alongside it.

## [0.26.3]

### Fixed

- **Headless reconfigure recipe now preserves install scope (#1406).** The `claude plugin
  uninstall` → `claude plugin install ... --config` recipe in `skills/setup/SKILL.md` defaulted
  both halves to `-s user`. When this plugin is installed at `project` or `local` scope, that
  silently uninstalled a separate user-scope record while the effective project/local install kept
  loading, and the reinstall landed at a scope that does not load. Both commands now carry
  `-s <scope>`, sourced from what `claude plugin list` reports for this plugin, the same fix
  already applied to `session-flow` and `rate-limits` in #1393.

## [0.26.2]

### Fixed

- **`interview`'s `recommends-session-config` eval no longer only covers the
  downstream-execution-session framing.** The single eval asserted config for
  "the downstream execution session" for every case, so a general/terminal
  session could still pass on the stale downstream-only framing, though it
  has no downstream consumer and should be told to configure the
  current/next session, applied now. Split into two cases: eval 9
  (`recommends-session-config-engineering-downstream`) keeps the downstream
  framing, now explicitly scoped to the engineering/handoff path, and new eval 10
  (`recommends-session-config-general-current-session`) asserts the current/next
  session framing for a general/terminal decision, including the 0.26.1 timing
  contract: an early first read right after the Step 1 survey classifies the
  domain as general, the stop-boundary recommendation as a refresh of it, and
  the offer to re-evaluate the reached understanding when config was raised
  only at the end. Covers the skill-side reframe that landed in 0.26.1.

## [0.26.1]

### Fixed

- **`interview`'s session-config guidance no longer reads as a runtime imperative to
  a nonexistent downstream session.** The mid-task "raise the model/effort" rule was
  phrased as an instruction to an executing actor, but `/interview` terminates at
  handoff and never wires that context into whatever session executes next. It is
  now framed as a watch-for the interview hands the **user** at handoff. Separately,
  the recommendation's header framed itself as configuring "the downstream execution
  session," which the "Both domains" section then extended to general sessions even
  though a general session is terminal with no downstream consumer (SKILL.md Step 5).
  General/terminal sessions now frame the recommendation as config for the
  current/next session, applied now; the "Both domains" scope is unchanged. The
  handoff checklist's Step 5 is aligned to the same split.
- **`interview`'s general-session config recommendation now lands early enough to
  act on.** With the current/next-session framing, a recommendation first emitted at
  the stop boundary arrives after the work it was derived from is complete. The
  general session is terminal, so applying `/model`, effort, or `/advisor` there
  cannot improve the reached understanding. General/terminal sessions now surface a
  first read right after the Step 1 survey classifies the domain as general (when
  survey signals warrant a change), refresh it at the stop boundary, and, when the
  config was raised only at the end, offer to re-evaluate the reached understanding
  under the raised config. Engineering timing is unchanged: the downstream execution
  session has not started yet, so the stop/handoff boundary remains early enough.

## [0.26.0]

### Changed

- **`draft-goal-condition` is now reachable from lever-selection intent.** Its
  Step 0 was already the lever-fit router across `/goal`, `/loop`, routines and
  `/schedule`, a Stop hook, and a one-shot prompt, but the description sold only
  the drafting half, so "which of these should I use" never reached it. The
  description now leads with the routing and carries five lever-selection
  triggers (`'which loop should I use'`, `'/goal or /loop'`,
  `'should this be a routine'`, `'pick the right autonomy lever'`,
  `'what kind of loop is this'`). Every pre-existing trigger phrase is
  preserved, and the rewrite also switches the trigger list to the `Use when:`
  form the authoring gate expects, clearing a standing warning.

### Fixed

- **`draft-goal-condition` no longer restates the `/goal` condition shape it
  tells itself never to hardcode.** Step 2 enumerated a four-part shape and
  Step 3's tightening rule named those parts, while the skill's own gotcha
  forbids baking the shape into this file, and the restatement had already
  drifted: the live page prescribes three elements and treats the turn/time
  clause separately. Both steps now defer to the shape Step 1 reads off the live
  page.

## [0.25.0]

### Added

- **`audit-answers`, independent adversarial validation of a completed
  `/planning:interview`'s answers.** It runs over any filled ledger, whether the
  human hand-answered the rounds or the recommendations were auto-accepted. When
  open branches remain it accepts each one's recommended answer to fill them
  first (holding the mechanical never-auto floor, where `USER-RESERVED` deferred
  questions and the interview's auto-guard class always route to the human), then
  dispatches **1–3 fresh-context (non-fork) validator subagents** that re-examine
  each answer with its **rationale withheld** (audit the decision, not the pitch)
  and return a per-answer verdict of
  **CONFIRMED / CHALLENGED / RECLASSIFIED-TO-HUMAN**, plus shaky
  dependency-chain flags. Triaged confirm: CONFIRMED answers collapse to one
  line; CHALLENGED and RECLASSIFIED answers become real questions in the
  `/planning:interview` round format, and the human confirmation round is
  mandatory. It **validates, never derives**: subagent-invented answers are out
  of scope (fresh-context independence is real only for checking an answer, not
  producing one). The adversarial evidence discipline is `devils-advocate`'s,
  cited rather than duplicated; the dispatch and per-answer verdict contract are
  purpose-built because the input (a pre-enumerated ledger) and output
  (per-answer verdicts fed back as interview questions) differ from
  `devils-advocate`'s plan-artifact stress-test. `/planning:interview` gains one
  Composition-table row pointing at it (#1043).

## [0.24.5]

### Changed

- **`interview` round-format legibility levers.** The round-header restate now
  doubles as a **session-hop anchor** that re-grounds a resumed reader before any
  question; per-question context is capped at one line and used only when the
  header restate doesn't reach the question or the session just resumed after a
  gap. The `My recommendation:` line is the **single verdict marker**, with no
  stacked standalone `(RECOMMENDED)` badge, no repeated tag in the Alternatives
  list. Session-local shorthand is now defined once at first use and parked in
  the ledger's **shorthand glossary** (ephemeral session vocabulary, distinct
  from the project's ubiquitous language). A dense round can be offered as an
  **HTML decision-table artifact** rendering the whole frontier
  (question / recommendation / alternatives / deciding-what, rows numbered to the
  terminal `Q<N>`, answers still returned by number, degrading to a fenced
  markdown table), a rendering surface, never a round split or question cap.
  `AskUserQuestion` guidance sharpened to simple selections / binary confirms
  only. Guidance-only; no new skill, action, or config (#1042).

## [0.24.4]

### Changed

- Fresh-eyes delegation sites in `plan` (Step 3 plan-reviewer dispatch) and `devils-advocate`
  (fresh-context requirement) now prefer a cross-vendor advisor when one is installed (e.g. the OpenAI Codex plugin, invoked per its own docs), with the fresh-context
  same-vendor sub-agent as the stated fallback, presence-gated per the seam-phrasing convention.

## [0.24.3]

### Changed

- `devils-advocate` plan-review mode now routes incumbency-driven assumptions to the
  `incumbent` mode instead of leaving them as prose. When Round 2's evidence check finds
  an assumption whose *only* support is that the status quo already uses the thing
  ("we already use X"), the resulting finding's Mitigation names the follow-up:
  `/planning:devils-advocate incumbent <target>`, the Alternatives Sweep on that
  incumbent. Suggestion only: it is never auto-run, so scope stays one mode per
  invocation. An assumption also backed by a requirement, benchmark, or doc is verified
  on that evidence and does not trigger the routing.

## [0.24.2]

### Changed

- Skills with `!` dynamic-context injections now declare `shell: bash` explicitly, per
  the pinned precompute convention. Bash-only pipelines must not fall through to a
  PowerShell host.

## [0.24.1]

### Changed

- `devils-advocate` names the seam with `/re-anchor:pick-for-the-problem` (light
  in-session nudge vs this formal, dispatched, verdict-producing review before a
  plan commits) and documents the leading-depth-token order with a usage example
  (`deep incumbent <target>`; `incumbent deep <target>` folds the token into the
  target).

## [0.24.0]

### Added

- **`devils-advocate` gains an `incumbent` mode: adversarial review of the status
  quo.** Alongside stress-testing a plan you hand it, the skill can now turn the same
  discipline on an **incumbent** tool, library, or approach already in place:
  `/planning:devils-advocate incumbent <target>`. A new **Alternatives Sweep** replaces
  the assumption-driven rounds. It explores the incumbent first-hand (a fresh
  sub-agent runs `/discovery:explore`, never trusting a parent digest), names the
  problem the incumbent actually solves, surveys alternatives on the
  native > official > vetted-third-party ladder with coupling priced, and reaches a
  **KEEP / MIGRATE / RESEARCH** verdict. It inherits the skill's evidence mandate (no
  training-data-only findings) and routes the evaluations the verdict rests on to
  `/discovery:research` (`/re-anchor:pick-for-the-problem` supplies the full selection
  discipline when installed). Research depth is a per-invocation `deep` / `shallow`
  token, defaulting to the existing risk-scaled behavior. Scope is pre-implementation
  decision support, keep-or-replace before a plan commits, not a post-hoc audit of a
  running system. Additive; plan-review mode is unchanged.

## [0.23.1]

### Changed

- **`plan` Step 2 no longer re-derives design inline.** The design-default axes
  walk and build-technique selection edged into `/planning:design` territory,
  contradicting the skill's own rule:
  <!-- ai-slop-ignore-start: verbatim quotation of the retired `plan` Step 2 rule wording -->
  "consume design artifacts — do not re-derive design inline"
  <!-- ai-slop-ignore-end -->
  The design-default checklist is now framed as an **audit
  against the plan** (confirming the plan carries design's resolved
  configurability / extension-point / observability / testability threads and
  type-collaboration shape, owned by `design`'s "Design defaults") rather than a
  fresh derivation, matching `design-handoff`'s existing "walks its
  design-default checklist against the plan" handoff language. Magic-literal
  hygiene stays plan's own review check. Build-technique selection now routes
  design / viability / raw-feasibility uncertainty **upstream** (`/planning:design`
  or a `/prototype:pressure-test` spike) and has plan consume the outcome,
  keeping only the kept-slice integration sequencing as plan's own call.
  Documentation-only; no behavior change (#265).

## [0.23.0]

### Added

- **`interview` recommends the downstream session's model, effort, and advisor.**
  The interview already reads task complexity and ambiguity to drive its rounds; at
  the stop/handoff boundary it now turns that read into a recommendation for how the
  execution session should be configured: a **model tier** (capability: raise when
  the assistant would be confidently wrong despite full context) and an **effort
  level** (thoroughness: raise when it would under-explore or under-verify) picked per
  the official distinction, plus the **advisor** pairing when the main model is a
  faster tier (a faster main without a stronger advisor is not the recommended config
  for non-trivial work). The current model names, tiers, and accepted pairings are
  read **live** from the official docs each run and never pinned in the skill (the
  durable distinction is stable; the names drift), mirroring `draft-goal-condition`'s
  live-doc discipline. A doc-fetch failure **degrades, never halts**: it falls back to
  the durable distinction with a visible note rather than guessing a model name. The
  recommendation is advisory (applied via `/model`, `/advisor`, the effort setting),
  fires for engineering and general sessions alike, and carries an inverse mid-task
  direction (surface "too complex for the current model/effort" when execution
  warrants). Detail in the new `skills/interview/context/session-config.md` (#231).

## [0.22.3]

### Changed

- Documentation-only: the License section now states the plugin's own MIT
  license inline and no longer points at a `LICENSE` file at the repository
  root, which an installed consumer running from the isolated plugin cache
  cannot reach. No behavior change.

## [0.22.2]

### Changed

- Cited `/testing:plan`'s test-type classification table as the single source of
  truth for which test type a given change needs (unit / integration / e2e /
  architecture / analyzer). The `plan` skill's Step 2 test-strategy guidance (and its
  `plan-template.md`) and the `design` skill's test-seam posture thread now point at
  that table instead of letting a competing test-type take grow in each site. Pointer
  only; no restated table, no behavior change (#264).

## [0.22.1]

### Changed

- Broadened the `interview` skill's "Facts are yours; decisions are the user's"
  discipline: the environment an agent resolves facts from is not only the working
  tree. When a task NAMES an external repo or resource, a sibling checkout under a
  known repo root / workspace layout, or an `owner/repo` reachable through its host,
  that is a resolvable fact too, so the agent checks the filesystem layout and queries
  the repo host directly before defaulting to a user question. Kept as a cue, not a
  mandate. Guidance only; no behavior change.

## [0.22.0]

### Added

- **New skill `draft-goal-condition`.** The skill crafts a paste-ready `/goal` completion
  condition from a stated intent. It reads the **current** official `/goal` docs
  live for the condition shape and character limit (nothing is hardcoded, so the
  skill does not rot when the documented contract changes between Claude Code
  versions), gates the draft to the doc's transcript-demonstrable effective-condition
  shape, and, because a model cannot reliably count characters, proves the draft
  fits the limit with a deterministic counter rather than estimation. Includes a
  lever-fit gate (step 0) that routes interval-shaped work to `/loop` and
  cloud/sessionless work to routines/`/schedule` instead of authoring a goal.
- **New plugin-root script `scripts/goal-condition-length.sh`** (with companion
  `goal-condition-length.test.sh`), a mechanical, model-free character-length
  gate. The limit is passed in by the caller (read live from the docs), never
  baked into the script; exit `0` within limit, `1` over, `2` usage/env error.

## [0.21.2]

### Added

- Named the **underspecification**/**underspecified** concept, a task missing the
  constraints needed to act safely, in the planning-pipeline skills that already
  cover it: `interview` (description trigger keywords + Purpose, as the pipeline's
  underspecification resolver), `prd` (routing an underspecified engineering task to
  `/interview`), and `design` (Purpose, naming the concept its underspecified-types
  gap-finding instantiates). Vocabulary only; no behavior change.

## [0.21.1]

### Changed

- Cross-plugin invocation tokens updated for the fleet naming-grammar wave
  (`/domain-driven-design:curate-language`, `/prototype:pressure-test`,
  `/prototype:explore-directions`); behavior unchanged.

## [0.21.0]

### Changed

- **`domain-driven-design` dependency downgraded to presence-gated
  collaboration** (fleet conformance wave: native `dependencies` are reserved
  for plugins genuinely broken without their collaborator, and every planning
  skill works standalone). The manifest entry is removed, so the plugin no
  longer auto-installs; every `/domain-driven-design:curate-language`
  invocation site now carries the installed-ness gate and a stated fallback
  (terms recorded in the design artifacts / Brief glossary notes).

## [0.20.0]

### Changed

- **`setup` split onto the uniform check/apply contract.** `check` inspects both concerns read-only
  and reports a PASS/FAIL/INFO table. The concerns are
  the topic-docs seam (`.claude/topic-docs.yaml` effective values, where absent is INFO since the documented
  defaults apply, plus schema parse validity, the committed-tier `git check-ignore` conflict, and the
  deferred `gitbook` vault backend) and the standards index presence at `<standards_dir>/README.md`
  (absent is INFO; a behind-version index reports a DIRECTIONAL delta).
  `apply` runs the two-concern resolve-and-persist flow, then re-runs `check` to verify. The
  topic-docs resolution, the standards-contract bootstrap (implemented by reference), and the conflict
  guard are unchanged; the read-only inspection path and the `check | apply` argument-hint are new.
  `check` also reports the effective `use_ask_user_question` toggle, and `apply` carries the
  `--config` fresh-install-only reconfigure guidance for it.

## [0.19.0]

### Added

- **New `/planning:questionnaire` skill** (user-invoked only): turns a decision another person
  holds into a Markdown discovery questionnaire delivered async. It interviews the user about the
  *send* only, the recipient's role/expertise/relationship and what the user needs back, never
  about the subject the recipient holds, then writes questions aimed at that knowledge gap to the
  topic's memory slice (default `.work/`; the self-ignoring memory tier keeps recipient names out
  of git history) and reports the path. Delivery is out-of-band; an optional
  "awaiting answer" work item goes through the work-item-tracker seam when one is bound and is
  skipped gracefully otherwise. This is the third routing bucket beside `/planning:interview`'s
  facts-vs-decisions split (a person-arbitered deferral); the interview-side pull-out reference
  lands separately. Adapted from Matt Pocock's `to-questionnaire` (no live upstream sync path, so
  re-audit opportunistically). Ships with four evals covering the send-only contract, the
  never-quiz-the-subject guardrail, self-answerable routing back to `/planning:interview`, and
  tracker-absent graceful degrade.

### Changed

- Planning README: the interview row's stale "depth-first Q&A" phrasing now says frontier-rounds.

## [0.18.0]

### Changed

- **Frontier-rounds cadence propagated to sibling skills** (`/planning:prd` Step 4, `/planning:design`
  collaborative stance, `/planning:plan` scope-clarity check and confidence-gate interview
  round): each asks every settled-prerequisite question as one numbered round with recommendations,
  dependent questions waiting on their prerequisites. This replaces the one-question-at-a-time cadence
  the interview skill dropped in 0.13.0. `/planning:brainstorm`'s single intake question is
  intentionally unchanged.
- Siblings now render a round via `AskUserQuestion` only through the same `use_ask_user_question`
  user config the interview skill reads (on, and ≤4 independent questions) instead of deciding
  prose-vs-card inline.
- The interview-round description in `/planning:plan` is stated once in
  `context/tag-decisions.md`; the SKILL.md confidence-gate summary no longer duplicates it.

## [0.17.0]

### Changed

- Adopt topic-docs contract 2.0.0 (visibility semantics): `reference/topic-docs.md` records that
  baselines are checkout-local and `PLAN.md` carries distilled values only;
  `/planning:plan`'s baseline step no longer directs `PLAN.md` to reference the stored
  memory-slice capture (pointer discipline: the path is invisible outside the writing checkout).
- `/planning:wayfind` map-issue Notes carry durable pointers only (PRs, committed docs, prior
  items, external links); memory-tier artifact content is distilled inline instead of pointed at,
  since tracker issues are durable surfaces under the contract's pointer discipline.

## [0.16.0]

### Added

- **Proactive standards grounding in `/planning:plan`**: Step 2 opens with a "Ground in
  consumer standards" formulation input that resolves the consumer's standards index through the
  new `reference/standards-contract.md` binding (synced from the marketplace's standards
  convention), matches task surfaces against the index's Applies-when clues, selectively loads
  only non-ambient matched sections, and cites what it loaded in the plan's new "Standards
  grounding" template element. Grounding depth rides the existing plan-scale table. Trivial and
  small plans skip it. The plan reviewer gains a matching standards-citation axis.
- **Standards bootstrap in `/planning:setup`**: a second setup concern implements the binding's
  normative Setup-and-migration section: idempotent index bootstrap with a conforming-index
  short-circuit, row-path validation, directional version-delta migration, and a setup-owned
  `<standards_dir>/.gitignore` for personal overlays. The ignore-file prohibition is scoped
  accordingly: setup never edits an ignore file it did not itself create.
- **Tripwire test** `tests/standards-binding.test.sh` guards the grounding markers the binding depends on
  (heading placement, binding references, ladder-pointer discipline) against future prose edits.

## [0.15.0]

### Changed

- **BREAKING: `/planning:domain-modeling` moved out of this plugin.** It now lives in the new
  `domain-driven-design` plugin as `/domain-driven-design:curate-language`. The skill maintains
  vocabulary only and explicitly refuses bounded-context discovery, so "domain-modeling"
  over-promised; the concern is DDD language stewardship, not planning-stage task shaping. Invokers
  of `/planning:domain-modeling` must switch to the new command.
- **Declared a dependency on `domain-driven-design`**, so installing `planning` auto-installs the
  glossary steward and the pipeline's inline vocabulary updates (`interview`, `design`) keep working
  cross-plugin.

## [0.14.0]

### Changed

- **BREAKING: `/planning:architect` is renamed `/planning:plan`** (skill directory, frontmatter
  `name`, and every in-repo reference). The `architect` name was a pre-migration shadow-compromise:
  before plugins, a flat local skill named `plan` would have collided with surfaces already using
  that word, so the skill shipped under `architect`. Plugin namespacing removed that constraint.
  `/planning:plan` is unambiguous and says what the skill produces. Claude Code's built-in `/plan`
  (the plan-mode toggle) is unaffected: plugin skills have no bare command form, so the full
  invocation is always `/planning:plan`. Consumers invoking `/planning:architect` must switch to
  `/planning:plan`; no `renames`-map entry is provided (clean break while the marketplace settles).
  "architect this" remains a trigger phrase in the skill description.

## [0.13.0]

### Changed

- **`/planning:interview` asks in frontier rounds instead of one question at a time** (behavioral
  change): each round asks every question whose prerequisites are settled as one numbered set, each
  with a recommendation; the answers recompute the frontier, and dependent questions wait for the
  round after their prerequisite resolves. A frontier of one question degenerates to the previous
  behavior. Partial replies resolve only what was answered. Unanswered questions re-surface next
  round, and accept-shorthands ("accept all recommendations", "yes to Q5–Q7") are honored. Adapted
  from Matt Pocock's batch-grill-me rounds model.
- The `me`-mode canonical framing now splits facts from decisions: facts are resolved from the
  environment (with non-blocking sub-agent dispatch for slow lookups, where only downstream questions
  wait), and decisions always go to the user; the blanket "explore the environment instead of
  asking" clause is gone.
- The stop condition gains an explicit confirmation gate for `me`/`auto`: an empty frontier is not
  sufficient. The user confirms the restated shared understanding before the contract persists.
  `lock` is exempt (invoking it is the confirmation).

### Added

- `use_ask_user_question` user config (boolean, default `false`): opt in to rendering a round of
  up to 4 independent questions through the `AskUserQuestion` tool; inline prose stays the default
  and remains the fallback for larger or dependency-carrying rounds.
- Question-budget guidance: upstream artifacts (research, exploration, PRD, design) count as
  settled prerequisites, and a ballooning frontier routes to `/planning:wayfind` instead of a
  marathon session. No numeric question cap.

## [0.12.0]

### Changed

- **`/planning:wayfind` label taxonomy follows the colon-space axis grammar**: the typed decision-item
  labels are now `wayfind: research|interview|design|prototype|task` (previously `wayfind:research`
  etc.), so label-as-code owners with a `prefix: value` naming grammar can declare the taxonomy
  verbatim instead of carrying a grammar exception. `work-map` and `needs-human` stay flat
  (grammar-exempt). Frontier queries and the bootstrap presence check match the new names. Maps
  charted under the old names need a one-time label rename before `work` mode can route them.

## [0.11.1]

### Fixed

- **GitBook remains non-writable throughout planning close-out**: `/planning:architect` and the
  topic-docs binding now route `vault_backend: gitbook` to the in-repo `docs` promotion path without
  invoking GitBook API/MCP or Git Sync writes. `/planning:setup` reports the deferred, non-writable
  status whenever the effective value is `gitbook`, whether preserved from an existing file, inferred from
  the repo's own conventions, or chosen during the interview, instead of implying that any of those
  paths enables a writer.
- **`/planning:architect` Action Router recognizes `close-out`**: the PR-time close-out procedure was
  documented but unreachable through the router, so `close-out` fell through to full planning instead
  of running the close-out steps. The router now routes it directly, and the eval that exercises the
  GitBook-deferral close-out path is reachable again.

## [0.11.0]

### Added

- Added `/planning:domain-modeling`, the active owner for committed project-glossary changes:
  discovery-first consumer format/location resolution, canonical terms plus rejected synonyms,
  tight what-it-IS definitions, purity/admission guards, and routing among already-known bounded
  contexts. It deliberately does not discover bounded contexts or create speculative empty files.

### Changed

- `/planning:interview` and `/planning:design` now invoke the domain-modeling owner when vocabulary
  resolves instead of maintaining parallel glossary disciplines.

## [0.10.1]

### Changed

- Synced sibling-skill invocation routes to the reorganized plugin taxonomy across
  `architect`, `brainstorm`, and `devils-advocate`: `/tdd:tdd` is now
  `/tdd:principles`; `/implementation:verify-improvement` is now
  `/verification:measure`; `/implementation:verify-changes` is now
  `/verification:confirm`; `/improve-architecture:improve-architecture` is now
  `/architecture:improve`; `/work-items:work-items` is now `/work-items:track`.

## [0.10.0]

### Added

- **ADR admission test at `/planning:architect` close-out**: a decision graduates as an ADR only
  when ALL three hold: hard to reverse, surprising without context, the result of a real
  trade-off. ADRs stay minimal (title + a few sentences, optional sections only when they earn
  their place), and the ADR is preferably written the moment the decision crystallizes rather
  than batched at graduation.
- **Durability-over-precision authoring rule in `/planning:prd`**: PRD content describes
  interfaces, types, and behavioral contracts, never file paths or line numbers, and never
  assumes the current implementation structure persists.
- **Test-seam posture thread in `/planning:design` Phase 2**: sketch the seams the feature will
  be tested at, preferring existing seams, placing new ones as high as possible, driving toward the
  fewest (ideal: one), then confirm the sketch with the user before design output is finalized.
  `/planning:prd` gains a one-line pointer routing test-seam sketching to `/planning:design`.
- **Non-goals graduation edge in `/planning:prd`**: a permanent, deliberate rejection (not a
  deferral) graduates to the consuming repo's rejected-concept ledger at
  `docs/out-of-scope/<concept>.md`, one file per concept, accreting a "Prior requests" log, so
  repeat proposals get answered by the ledger; consumer convention with graceful degrade (create
  lazily; plain Non-goals suffice when no ledger exists).
- **Committed project-glossary format** (`skills/design/context/project-glossary.md`): one term
  per entry, 1–2 sentence what-it-IS definition, an `Avoid:` line pinning rejected synonyms,
  project-context terms only, lazy creation at the repo root (or per-context with a root map
  file), updated the moment a term resolves. `/planning:design`'s type-modeling and terminology
  guidance now writes through it.
- **Re-read-before-write discipline for multi-turn shared artifacts**: `/planning:architect`
  (PLAN.md) and `/planning:design` (design-threads.md and peers) re-read the artifact from disk
  before every write, since another turn or agent may have modified it, and prefer appending or
  refining over wholesale rewrites.

## [0.9.0]

### Added

- **Agent-team composition guidance in `/planning:architect` Step 4.5**: design for an agent team
  when parallel-safe workers must message each other (vs independent fan-out sub-agents);
  decompose by context boundary / disjoint clean-interface file-set, never by lifecycle role;
  dependency-order the task list so blocked tasks auto-unblock; teammates are not
  worktree-isolated, so disjoint file ownership is mandatory. The Step 4.5 routing enum regains
  the agent-team surface.

### Changed

- **Baseline capture routes to the measurement SSOT**: `/planning:architect` Step 2 routes to
  `/implementation:verify-improvement` (`performance baseline` / `metrics baseline`) when
  installed instead of restating the measure/store/compare mechanism inline; manual capture
  remains the degrade path.
- **`/planning:devils-advocate` follow-ups regain the verification pointer**: suggests
  `/implementation:verify-changes` (if installed) when code changes were involved.

## [0.8.0]

### Changed

- **Migrate to the topic-docs convention** (`docs/conventions/topic-docs/`, v1.0.0). Artifacts now
  split by document nature across two tiers sharing one topic slug. Contract documents, meaning `PRD.md`,
  `PLAN.md` (Brief + Plan), and ALL of `design/` including the `design-threads.md` /
  `design-resolution.md` gate files, land in `docs/topics/<topic-slug>/`, committed on the task
  branch and pruned before merge. Working memory, meaning `interview-checklist.md`,
  `architect-checklist.md`, `baselines/`, and resume notes, lands in the never-committed,
  self-ignoring `.work/<topic-slug>/`. `contract_tier: local` keeps contract kinds in the memory
  tier for solo/offline work. Every pipeline skill resolves placement by citing the plugin's
  **deltas-only** binding `reference/topic-docs.md`, its artifact/tier table and the vault-seam
  close-out pointer; the contract owns the resolution order, slug spec, and runtime guards
  (self-ignore is verified on the session's first memory-tier write, scoped to the resolved
  memory root).
- **`/planning:setup` now writes the tracked concern file** `.claude/topic-docs.yaml`
  (offering and preserving every schema key: `contract_dir`, `memory_dir`, `contract_tier`,
  `vault_backend`; shape per the convention's `topic-docs.schema.json`) instead of the
  `notes_dir` userConfig. It runs the committed-tier `git check-ignore -v` conflict check before
  writing, only when the chosen tier is `branch` (local mode has no committed tier to guard),
  and never edits the consumer's root `.gitignore`.
- **`/planning:architect` owns the contract-slice close-out**: at PR time the approved PLAN.md is
  pasted into the PR description inside a `<details>` block; durable outcomes graduate through the
  knowledge-vault seam by resolving the concern file's `vault_backend` (`docs` default: guarded,
  history-preserving `git mv` into `docs/adr/` / `docs/specs/`; other values name a
  consumer-documented backend, degrading to `docs` when its tools are absent); a final commit
  prunes `docs/topics/<topic-slug>/` leaving context pointers.
- **Baselines are memory-tier**: the architect's baseline-capture step stores raw, machine-bound
  captures under `.work/<topic-slug>/baselines/`; PLAN.md records the distilled baseline, target,
  and comparison, never the raw output.
- **`/planning:brainstorm` opt-in persistence** targets the memory tier
  (`.work/<topic-slug>/brainstorm.md`), never the contract slice.
- **`/planning:wayfind`** cites the convention's memory tier and slug spec for its
  `.work/<slug>/` execution artifacts (alignment only, since the map stays tracker-native).

### Removed

- **`history.md`.** Every instruction that appended dated scope-change / pivot / restart notes to
  a sibling `history.md` is gone. Scope changes now append a dated note to the relevant section of
  the artifact itself, and the commit message carries the pivot rationale. Contracts are
  branch-tracked, so git log is the history.

- **`notes_dir` userConfig and the `.claude/notes/` layout** is retired outright. No compatibility
  layer, no dual-read window, no migration tooling; move residual content manually.
