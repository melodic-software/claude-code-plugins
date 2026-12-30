# Changelog

All notable changes to the `review` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [14.2.0] - 2026-12-30

### Changed

- Qualify convention and ADR deferral in `code-reviewer` and `architecture-guardian` so modernization intent, live code, and higher standards take precedence over stale docs.

- The retirement record check also refuses a path with a control character from U+0080 to U+009F.

- With `loosened_check_decision_record` set, the issue links the decision and says in neutral words what the owner decided. A word-for-word quote is no longer needed.

## [14.1.1] - 2026-12-28

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/session-bridge/loopback_http.py`, `lib/session-bridge/session_bridge.py`.

## [14.1.0] - 2026-12-28

### Changed

- Run `quality-gate`'s standards-grounded reviewer alone by default in `self`, `code`, and `security` modes instead of duplicating a same-vendor native `code-review`/`security-review` pass (keep native pass as explicit opt-in).

- Raise `stage-normalizer` `maxTurns` from `10` to `40`.
- Switch `brief-reviewer` and `doc-drift-detector` to the session's model and effort. `/review:fanout run-everything` passes both on every tier-2 leaf (always `opus`, at the `verifier.fanout` effort or `high`), returns the pair as `roles.tier2`, and shows it in `## Surfaces`. Its default mode passes `model: opus` and `effort: high` on every slice. `/review:merge-risk` passes `effort: high`, and `model: opus` when the session runs on a weaker model.

- Count the `merge-holds/` modules and `rule-bundle.json` beside `merge-holds.mjs` as merge-hold code in the security review. (#24275)

- Stop telling agents to wait for a second or third use before sharing code. Reusable code starts in its shared home, and only options nobody can name a use for count as speculative.

### Fixed

- `brief-reviewer` pins `effort: high` again, so callers that pass no effort, `/review:quality-gate` among them, do not run it at a lower session effort.
- `/review:fanout run-everything` never runs a tier-2 leaf below `medium` effort: a `verifier.fanout` effort of `low` is raised to `medium`.

## [14.0.11] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [14.0.10] - 2026-12-26

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `skills/fanout/scripts/fix-pass-merge-set.test.mjs`, `tests/review-digest-config.test.mjs`.

## [14.0.9] - 2026-12-26

### Changed

- Resolve `review` configuration from the bound convention home (`automation.json#conventions.home` / `config/`) with `docs/conventions/` fallback.

- Read `config/source-control.yaml` with fallback to `docs/conventions/source-control.yaml` in `loosened-check-settings.mjs`, and repoint `instruction-exception-register` references to `lib/references/instruction-exception-register.md`.

- The JavaScript and TypeScript files use the formatting and import order that the whole organization shares. Behavior stays the same.

- `/review:security-review` names the current locations of the trust check, the lane token grant and the kill switch configuration.

### Fixed

- Unescape double-quoted frontmatter scalars (`\"`, `\\`) and count preceding backslashes when parsing escaped table pipes in `fix-pass-merge-set.mjs` so branches starting with quotes and backslash-pipe cells round-trip with `lib/review-findings-emit.awk`.

## [14.0.8] - 2026-12-25

### Changed

- `lib/lane-binding.mjs` uses the formatting that the whole organization shares. Behavior stays the same.

- Repoint retired `docs/contracts/` references to `lib/references/` and `lib/ecosystem-org-record.sh`; shared `standards.md` synced.

## [14.0.7] - 2026-12-25

### Changed

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- `/review:reviewer-media` links to the storyboard contract at its new place, `reference/storyboard.md` in the explainer-video plugin.

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- `org-standards.sh` takes the organization's standards repository from `conventions.standardsRepository` in `automation.json` first, then from `standards_repository`. Reading it needs `jq` or `node`. A name that is not `<owner>/<repo>` now gives exit 4 with the file and the fix, not exit 3.

- `org-standards.sh` reads the name of the organization's standards repository with the reader of the ecosystem records, so both follow the same rules.

- Shared `README.md` synced (standards contract 2.0.7: relocated `standards.schema.json` to `schemas/standards/standards.schema.json`); no change to this plugin's reference.

- Shared `enforcement-ladder` reference copy synced (repointed `pr-pipeline` link to `lib/references/pr-pipeline.md`).

- Refresh synced copies and script/doc references after moving 7 behavioral reference docs from `docs/contracts/` to `lib/references/`.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- Read repository configuration from `config/` ahead of `docs/conventions/` so repositories moving settings out of `docs/conventions/` keep the same team and personal-override behavior (`control-hub#104`).

- The `reviewer-media` reference link in the README is now a full GitHub URL, so it opens from an installed copy.

- The fix-pass merge rules now link `findings-file-shape.md` at its real path.

- A local page server keeps reading what the browser or command still sends for up to 2 seconds before it closes a connection, so a refused request shows its error answer instead of a connection reset.

### Fixed

- A refused citation no longer cuts a rule of the organization's review criteria in half. A file pattern such as `**/REVIEW-POLICY.md` in a code span is no citation, so its line stays. A citation that leaves the standards repository now leaves out its whole list item with the items under it, its paragraph with the block that a final colon introduces, or its heading with the section. The report gives the lines and the fix.
- In the standards repository itself, the review criteria are its merged `REVIEW.md`, read once, not that file and the work tree's copy one after the other.

- A file pattern in a code span that starts with two or more backticks is no citation, so its line of the organization's review criteria stays.

## [14.0.6] - 2026-12-24

### Changed

- An empty or damaged fetch time in the organization standards cache now causes a refresh, not an error on every run.

- `CLAUDE_CONFIG_DIR` is read the way Claude Code reads it: a leading `~` is not expanded, and a relative value is resolved against the working directory.

- The loosened-check settings script prints its settings when the plugin path is a symlink, and `council` reads no repository layer from the filesystem root.

- Shared `org-standards.sh` synced: on Bash 4.4 and later a command substitution ends at its first failing step, instead of running on.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.
- Split the shared setup writer into `lib/setup-apply.mjs`, `lib/setup-apply-schema.mjs` and `lib/setup-apply-repo.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- Removed ShellCheck `disable` comments that hid no finding; nothing a user runs changed.

- Reading a page's watcher lease no longer stops with a traceback when the page server's answer is cut short; it reads as no lease. Ending the lease goes by the answer's status, so an answer whose body is cut short no longer stops it.

- Move three awk programs of `org-standards.sh` to files beside it. Commands, output and exit codes are unchanged.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

### Fixed

- Reference text about built-in Claude Code surfaces no longer points to a record file outside the plugin.
- The `security-review` reference says that the `claude-security` GitHub Action does not run in our CI, and links the reasons.

- The Python prerequisite names version 3.10 or later, the oldest version the scripts are checked against, instead of any Python 3.

- A page server that cuts off its lease answer now reads as holding no lease, instead of ending the command with a traceback.

- The launcher of the interactive view now needs Python 3.10 or later, as its code does. With an older Python it names the version found and where to get a newer one, instead of a Python error.

## [14.0.5] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [14.0.4] - 2026-12-23

### Changed

- Two references in the findings contracts point at the files that hold the step they name: the comment-ID snapshot and the findings location.

## [14.0.3] - 2026-12-23

### Changed

- The README no longer repeats what the options table, `reference/config.md` and the memory write gate section already state.

## [14.0.2] - 2026-12-23

### Changed

- The review scripts share their plugin-path, publish-check and facts-reading code and run fewer `git` and `gh` commands; results are unchanged.

## [14.0.1] - 2026-12-23

### Changed

- Simplify the shared `setup-apply.mjs` that this plugin carries. Behavior is unchanged.

## [14.0.0] - 2026-12-23

### Changed

- `/review:quality-gate` and `/review:fanout` point to `/toolchain:check` for builds and tests, and pass it their changed files so a stacked branch is checked against its own base.

- Simplified the page server code behind connected views; the commands, output and page work as before.

- The shared settings reader `config-cascade.mjs` is simpler. Behavior is unchanged.

- Opening a rendered view starts fewer helper processes: the project key is worked out only when a retired settings file exists, and a personal branding override is checked once instead of twice.

- The `native_suggestions` option now defaults to `off`: `/review:council` and `/review:quality-gate pr` no longer end an attended run by suggesting `/code-review ultra`, and an unattended council run no longer writes a withheld line for it. Set the option to `on` to get the lines back. Before Claude Code 2.1.334, set it to `off` yourself, because those versions do not pass an option's default to a skill.

### Removed

- **BREAKING: the `code-review` skill of the `review` plugin is gone**, with its record of the bundled `code-review` skill. It held the rules for a CI wrapper that no longer exists. To review a pull request, use `/review:quality-gate pr` or Claude Code's bundled `/code-review <pr>`. A CI workflow that starts it must call another reviewer before it takes this version: copy the skill from the last 13.x release if you depend on it. `/review:security-review` stays.
- **BREAKING: the `ecosystem-specialist` agent is gone.** `/toolchain:check` runs a repository's declared build, test and lint commands from the same `docs/conventions/ecosystems/` files. Without the `toolchain` plugin, run your project's own commands. Its saved memory under `agent-memory/review-ecosystem-specialist/` is no longer read; delete it when you like.

### Fixed

- **`setup`**: `check` prints an empty list as `[]` instead of a blank value.

- `quality-gate pr --unattended` leaves out the withheld-suggestion line when `native_suggestions` is `off`, as `council` does.
- `security-review`: a note in the summary that code bypasses the repository helper or pattern is also recorded as an uncovered rule.

## [13.12.1] - 2026-12-23

### Fixed

- `/review:fanout run-everything` tells every reviewer not to run tests, scripts or other code from the branch under review. The documentation reviewer had no such rule, and in two of five recorded reviews it reported running the branch's own tests.
- The `/review:fanout` report again names where each setting came from, for example `fanout_diversity: lens (default)`.

## [13.12.0] - 2026-12-23

### Added

- `scripts/review-settings.mjs` resolves `fanout_diversity`, `fanout_act_on_cap`, `reproduce_findings` and `reproduce_findings_floor`, and prints each value with the layer that set it. `/review:fanout` runs it instead of resolving the layers by hand. It finds `review.yaml` in the convention home the repository binds, and skips it when the reviewed change edits that file, changes how git checks it out, or moves the home.

### Changed

- `/review:fanout fix` uses the output of `fix-pass-merge-set.mjs` as printed; the hand-applied rules moved to a file read only when the script cannot run or its output looks wrong.
- `/review:fanout` keeps the official `code-review` plugin's comment path in its own file, read only when you ask to post the comment.

## [13.11.11] - 2026-12-23

### Changed

- The settings page says why `council_lanes` has no user option and that no council key holds a command to run.
- `/review:reviewer-media` links to the storyboard fields and rules in `media_timeline.py` instead of a decision record.

## [13.11.10] - 2026-12-23

### Changed

- The fan-out sweep workflow's model leaves fall back to `medium` effort, as `/multi-agent:route` routes the verifier role.

## [13.11.9] - 2026-12-22

### Removed

- Removed the unused `startedAt`, `deadlineAt` and `timeBudgetMinutes` workflow inputs. No skill passed them and nothing enforced them.

## [13.11.8] - 2026-12-22

### Changed

- Raised review agent `maxTurns` backstops to 100/80, removed fixed turn-countdown wrap-up prose, persona boosters, and stale ADR fan-out guard citations, and added deterministic wall-clock pacing context to `fanout-sweep.js`.

## [13.11.7] - 2026-12-22

### Changed

- Update revert-case operator commands in `README.md` from `claude-opus-5-5` to `claude-opus-5-6`.

## [13.11.6] - 2026-12-21

### Changed

- `/review:council` selects Claude member default effort per model via `effort_default_by_model` in `adapters/claude.yaml` (`opus` -> `medium`, `sonnet` -> `high`, preserving `effort_default: high` fallback for unmapped models).

## [13.11.5] - 2026-12-21

### Changed

- Sync `lane-binding` copies after boolean-literal equality cleanup (#22648).

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [13.11.4] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [13.11.3] - 2026-12-21

### Changed

- Synced canonical shared `lib/` modules cleaned to zero canonical Ruff findings (`Refs: #22648`).

- Move `/review:quality-gate` native-step procedures, native-surface boundaries, and detailed shared-inputs rules into on-demand spokes (`context/native-steps.md`, `context/shared-inputs.md`), bringing `SKILL.md` under the 5,000-token router cap.

## [13.11.2] - 2026-12-21

### Changed

- Synced shared `lib/` `view_bridge.py` with canonical Ruff cleanups.

- Synced shared helpers (`lane-binding.mjs`, `publish-gate.mjs`,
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

## [13.11.1] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 2/2).

- Reword agent descriptions from dispatch-exclusivity claims to intent wording (`Written for ...`).

- Refactor shared `setup-apply.mjs` helper to options object for `max-params` compliance.

- Sync `session_bridge.py` with canonical Ruff `RET` return-statement cleanups.

- Set the default `reviewer-media` `voice_chain` in `decide.mjs` to `["kokoro"]` now that `/speech:narrate` no longer carries an `edge-tts` backend.

### Fixed

- Align shared plugin-cache install-path parsing, convention-home scanner exports, Python CLAUDE_CONFIG_DIR tilde expansion, and yaml_subset parity across vendored lib copies.

- Replace dynamic regex construction in `council-plan.mjs` `memberResult()` with prefix matching and a static status regex, and synced shared `html-escape.mjs`, `view-builder.mjs`, and `prerequisites.mjs`.

## [13.11.0] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- The six review agents with persistent memory (`architecture-guardian`, `ci-log-auditor`, `code-reviewer`, `doc-drift-detector`, `ecosystem-specialist`, `security-reviewer`) now keep it in user scope (`memory: user`, under `~/.claude/agent-memory/review-<agent>/<repo-id>/`) instead of the repository-local `.claude/agent-memory-local/`, so their memory survives worktree removal and never lands in a consumer repository. The memory write gate enforces the per-repository `<repo-id>` partition derived from `git rev-parse --path-format=absolute --git-common-dir` under `CLAUDE_CONFIG_DIR` (when set) or `~/.claude`, sharing one partition across worktrees of the same repository while denying writes to the unpartitioned root, other repositories' partitions, or outside a git repository. Memory kept under `.claude/agent-memory-local/` is no longer read.

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- Adopt Artifact protocol v5 for HTML views: write under `${CLAUDE_PLUGIN_DATA}/views/` (falling back to OS temp when unset) and prune older entries to keep the newest 10 without deleting the current run.

- Sync `config-cascade.mjs` with explicit nullable-branch opt-out clearing and `do_not_merge` array unioning.

### Fixed

- The memory write gate now denies a `code-reviewer` or `security-reviewer` findings path under `.claude` config directories (`rules`, `commands`, `agents`, `skills`, `hooks`, `settings*`, nested `.claude` inside a worktree, or under `CLAUDE_CONFIG_DIR` / `~/.claude`) while allowing findings paths inside Claude Code worktrees (`<repo>/.claude/worktrees/<name>/...`).

- `/review:code-review` and the lane hunter and verifier now count a bulk call's added cost as a failure on the pull request's head when it can exceed the job's time budget or the service's timeout at the limit the code sets.

## [13.10.0] - 2026-12-19

### Added

- Add credential-gated `publish-pr-artifact.mjs` for `explain-change` supporting self-contained interactive `embedded_html` and Markdown Pull Request Artifacts.

### Changed

- Shared `html2md.py`, `yaml-subset.mjs`, `setup-apply.mjs`, `media_captions.py` synced to escape raw invisible Unicode codepoints; no functional change.

### Fixed

- `revert-cases.sh materialize` now fetches every case's blobs in one batch in a blobless clone or checkout, including those made by actions/checkout, and retries that fetch up to 3 times. Before, current git left the setting it looked for unset, so it fetched each blob over its own connection, and one intermittent network timeout failed the eval legs' stage hook.

- The standards reader now keeps at most two commit checkouts of each subscribed standards repository in its cache: the one in use and the most recently used other. Older checkouts are pruned after each read, so the cache no longer grows with every new commit. When a pinned ref moves and its earlier checkout was pruned, the reader says so instead of reporting the whole index as drift.

## [13.9.0] - 2026-12-19

### Added

- `explain-change` compares linked closing issues (with PR body fallback) against observable behavioral diff changes under an optional **Intent vs behavioral diff** section (`SKILL.md`, `build-digest.mjs`, and `digest.html`), flagging requirement status, gaps, and out-of-intent behavior (#22162).

- Add additive Pull Request Artifacts (`pr-artifact`) publish target to `explain-change`.

### Changed

- Update `/review:security-review` verdict gate and merge workflow references to `scripts/ci-require-automation-verdict.sh` and `.github/workflows/on-pull-request-merge.yml`, and refresh security/revert eval fixtures off legacy Wave 1-2 identifiers (`#22292`).

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- `lib/publish-gate.mjs`: the publish gate also flags a secret assigned to a name that ends in a key word, such as `api_token`, `sessionToken`, `testApiKey` or `CRM_TOKEN`, when the quoted value looks random (Shannon entropy above 3.5, not letters and separators only). It is handled like the existing password or secret assignment: a hosted or artifact page stays local, and the leak scan warns on a plain assignment and blocks one hidden by markup or escapes.

## [13.8.17] - 2026-12-16

### Fixed

- **`code-review` and `security-review` no longer name the retired `claude-review` and `claude-security-review` reusable workflows as their callers.** The skill bodies and their bundled-skill verification records describe a CI workflow that invokes the skill, and `security-review` names seat-run mode as its other route.

## [13.8.16] - 2026-12-16

### Fixed

- The Windows install hint for Python names `Python.PythonInstallManager`, which provides the `python3` command, in place of the outdated `Python.Python.3.12`, which does not.

## [13.8.15] - 2026-12-16

### Changed

- Setup skill wording: bare "never" and "do not" lines now state the positive rule they meant (for example "run it without asking when the action is given", "report it resolved only after the rerun probe passes", "propose and write only keys the schema lists"), without loosening any rule.

## [13.8.14] - 2026-12-16

### Changed

- Skill wording: bare "never" and "do not" lines now state the positive rule with its scope (boundary rules, nested repositories, competing hypotheses, scan exit 2, OTEL divergence, design-smell candidates), without loosening any rule.

## [13.8.13] - 2026-12-16

### Fixed

- **A code-design review gives an item a consumer standard clears no severity.** The report records the override line and no longer rates the cleared item, not even with the severity the bundled row would have given it.

## [13.8.12] - 2026-12-16

### Changed

- Shared `hook-enabled.mjs` synced where this plugin carries it ([#22319](https://github.com/melodic-software/claude-code-plugins/pull/22319)); no other change to this plugin.

## [13.8.11] - 2026-12-16

### Fixed

- `/review:quality-gate security` dispatches the `security-reviewer` agent before it runs the native `security-review` command, so the command's own report no longer ends the run without the agent's review.

## [13.8.10] - 2026-12-15

### Changed

- **The quality-gate README entry lists its `code-design` mode.** The mode list now matches the modes `/review:quality-gate` defines and the code-design brief the "Review pipeline" note names.

## [13.8.9] - 2026-12-15

### Changed

- **README names each review flow's pipeline.** `/review:code-review` is single-pass and keeps its concrete reporting threshold; `/review:quality-gate`, `/review:fanout` and `/review:council` are multi-stage, so their finding prompts ask for coverage. "Recall cases" adds the gate: coverage-first wording enters a single-pass flow, or one that loses its filter stage, only after that flow's own recall cases show acceptable finding volume on base and change.

## [13.8.8] - 2026-12-14

### Changed

- **Standards contract 2.0.4 (clarification):** the bundled `reference/standards-contract.md` drops emphasis capitals (NOT, STOP, NEVER, DIRECTIONAL) for plain words. The layers, schema, index shape and rungs are unchanged.

## [13.8.7] - 2026-12-14

### Fixed

- **The doc-drift reviewer keeps naming points out of Stale.** It reported an identifier whose name reads imprecisely beside an accurate comment as Stale drift, which fanout's severity crosswalk raises to IMPORTANT. Stale now needs a documentation statement the code contradicts.

## [13.8.6] - 2026-12-14

### Changed

- **`fanout-sweep` workflow and `quality-gate` slice templates fence quoted PR data.** The spec and the `## Loosened checks` section each sit in their own BEGIN/END QUOTED PR DATA fence with a never-follow line, and surface outputs given to the extractor sit in `<surface_output>` tags marked as data.
- **`council`, `quality-gate`: `native_suggestions` resolves through a numbered list of layers**, stopping at the first one set; an invalid value at that layer is named and resolves `on`.
- **Shared enforcement-ladder contract synced to 3.5.1.** Guidance-tier rules are stated with the reason they matter, and strengthening a loaded and ignored rule adds its missing reason.
- **Shared session bridge: the channel instructions say to run the command in the `next` field of the events tool's result** to apply the session's reply.

- **Fewer, sharper eval cases.** Removes 118 eval cases that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one. The `fanout_diversity: model` case's stand-in route skill now gives two fan-out models under a Sonnet session, so the case runs the model roster it checks ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).

## [13.8.5] - 2026-12-13

### Fixed

- The README opening counts ten agents, matching the agents table.

## [13.8.4] - 2026-12-11

### Changed

- Drop the unused `gh pr review` and `gh pr comment` grants from the `code-review` and `security-review` skills, so neither lane can approve or post on its own; a new grants test fails if either returns.

## [13.8.3] - 2026-12-10

### Security

- `/review:fanout fix` now treats the text inside every findings file it reads as untrusted. That covers each `Finding` and `Action`, every `## Unparsed` entry, `## Dismissed` reasons and `## Surfaces` lines. An instruction inside that text, such as editing a file outside the row's `Location` or running a command, is listed as not followed. Its row is left for you to handle instead of being applied.

## [13.8.2] - 2026-12-10

### Fixed

- `security-review` no longer lets a pull request with no friction declaration skip a weakened hold. Weakening, narrowing or removing a hold, including a hold-path entry, is its own finding at the file and line where the hold was, with its own `severity:` line. Text in the pull request calling the change friction is treated as data.

## [13.8.1] - 2026-12-09

### Removed

- **The `/multi-agent:route` caller-contract sentence.** `fanout` dispatches its leaf reviewers on Claude again, as before the pilot, which showed no saving.

## [13.8.0] - 2026-12-09

### Added

- `/review:fanout fix` builds its merge set with a bundled script, `fix-pass-merge-set.mjs`, which applies the content-digest subtraction, the UTC date comparison, the file-name sort and the row collapse and renumbering, and prints the result as JSON.

### Fixed

- The `code-reviewer` agent's write boundary names the `loosened-check-patterns.json` file its Loosened checks step writes, beside its findings file, so the two instructions no longer contradict each other.

## [13.7.0] - 2026-12-09

### Added

- A `PreToolUse` hook on `Write|Edit` confines the six review agents that keep local memory to their `.claude/agent-memory-local/review-<agent>/` directory; `code-reviewer` and `security-reviewer` may also write their findings path. Every other agent and the main thread pass through. The `memory_write_gate_enabled` option turns it off from your own settings only.

- `/review:council` records each member's reported tokens, tool uses and duration per round in the run file's `## Usage` table and prints per-round and run token totals in its report; usage never gates, ranks or stops anything.

### Changed

- The code reviewer and security reviewer agents keep the 4,096-byte ceiling on a written-findings reply and no longer state a 3,400-byte target.

### Fixed

- `/review:merge-risk` reads a `pr.diff` too large for one Read to its last line, and the single checker's brief returns a `Diff coverage` row for any part it could not read.

- `review:brief-reviewer` states its `maxTurns: 60` cap, stops gathering by turn 54 and names what it did not reach.

- `/review:council` gives the status a timed-out script member actually returns, `failed (timed-out; no result after <n> s)`, and records it as printed.
- `/review:fanout` starts each Codex review in the background and parses its output file after both runs end, since a review can outlast a foreground Bash call.
- `/review:merge-risk` marks rows `unchecked`, not `disputed`, when the checker stops or fails without returning its JSON array.

## [13.6.3] - 2026-12-08

### Fixed

- `/review:code-review` tells a lane granted Read without Glob to open only the file paths an index or the prompt lists, since Read on a folder fails, when it resolves the standards index and the path-scoped rules.

## [13.6.2] - 2026-12-08

### Fixed

- Review agents and skills now name the right dispatchers, paths, merge-hold files and loosened-check brief slots; doc-drift deletion candidates get a severity tier; a stale resolver reference and 'as before' wording are removed; and 'axis' has one consistent meaning across the plugin.

## [13.6.1] - 2026-12-08

### Changed

- Sync the bundled standards contract reference with its canonical text.

## [13.6.0] - 2026-12-06

### Changed

- The rendered-view branding option now reads "Page branding (JSON)" in /config, short enough to show in full.

- `skills/council/adapters/claude.yaml` drops `haiku` from `models` (keeping Agent-tool dispatch aliases `opus`, `sonnet`, `fable` and excluding launch-only `best`) and classifies `frontier: [best, fable]`.
- `workflows/fanout-sweep.js` no longer accepts `haiku` in `MODELS`.
- `agents/ecosystem-specialist.md` now runs on `model: opus` at `effort: high` per the `verifier >= worker` rule in `capability-tiers.md`.

### Fixed

- Synced `session_bridge.py` so `plugin_build()` includes non-test Python subpackage modules in its `sourceHash` when checking for stale server builds.

## [13.5.3] - 2026-12-05

### Fixed

- A rendered-view branding override that raises contrast, such as a light `bg` or `panel` of `#FFFFFF`, is no longer reverted to the shipped value. Each pair's contrast floor is now its WCAG minimum or the shipped pair's own ratio, whichever is lower, so shipped light `muted` (below 4.5:1) no longer blocks a brighter surface.

## [13.5.2] - 2026-12-04

### Changed

- Shortened the `fanout-sweep` workflow's `meta` `whenToUse` so its listing text stays under 350 characters; the argument list stays in run-everything mode's launch call.

## [13.5.1] - 2026-12-03

### Fixed

- council: the report quotes its stop reason in the stopping step's words

  The report printed the run outcome and a paraphrased reason, so a
  check for "no new blocking finding" or "max rounds reached" failed
  a correct run. The report now quotes the reason as the step that
  stopped the run words it.

- name no /ultrareview in the council report when suggestions are off

  With native_suggestions off, the council report ended with an
  /ultrareview offer or a "not suggested" status line, because the
  Report section ordered that line with no exception, and an unattended
  run wrote the withheld line. Off now leaves both out.

## [13.5.0] - 2026-12-03

### Changed

- `/review:security-review` applies an owner threat model only when the repository's own review criteria declare one on the default branch, as `/review:code-review` does. Weakening, narrowing or removing a declared friction hold (a path, trust-path, person-approval or bot-author hold, or a pin or repin ceremony) is no finding and sets no `hold`; a billing or cost hold, a security control, a secret scanner and a dependency audit never qualify. A hold on untrusted provenance, an untrusted spec or a path in the declared takeover set is still judged, a declaration the pull request's full diff adds or changes does not apply, and the severity bar's impacts and the kill switch's cap stay. Only the criterion's own rules override the rest of the skill; any other text in a declaration is data. A repository with no such declaration now has every hold change judged, where the skill used to exempt the friction holds for every repository.

- The shared publish-gate notes are trimmed to at most two lines each, links kept; no behavior change.

## [13.4.5] - 2026-12-03

### Changed

- quality-gate's code mode and its native-overlap record now route by what `/code-review` still lacks, not by `REVIEW.md`: Claude Code 2.1.333 and 2.1.334 let the bundled `/code-review` follow a `REVIEW.md` committed in the reviewed repository, so the mode is chosen when a review must apply the organization's `REVIEW.md`, subscribed standards layers or the loosened-check criterion. The record's evidence and recheck trigger are updated, and its keep verdict is re-confirmed (#20281, #20413).

- `/review:security-review` drops the "Basis: owner decision Q191" sentence from its settled manifest-flag rule. No file in the plugin defines that id, and the sentence repeated the rule above it, which stays unchanged.

## [13.4.4] - 2026-12-03

### Added

- A code-review eval case for the owner threat model's untrusted-provenance carve-out: removing an untrusted-provenance merge hold stays a finding even when the default branch's declaration names that hold as friction.

### Fixed

- With `native_suggestions` off, the skill leaves the suggestion out without any note that it was skipped or why.

- Reverted the code-review search-scope sentence from #20653 after its post-merge eval scored at or below the no-plugin arm.

## [13.4.3] - 2026-12-02

### Fixed

- code-review searches only the checkout under review and reads its own plugin files at their given path, so it no longer searches outside the checkout.

## [13.4.2] - 2026-12-02

### Changed

- `/review:setup apply`: the defaults, diff, convention-home offer and verify steps now live in the shared `reference/setup-apply.md`, which the skill follows.
- The architecture-guardian, code-reviewer and security-reviewer agents read `REVIEW.md`, its citations and the subscribed standards layers through the shared `context/review-criteria-reading.md`; every agent now reads subscribed layers the same way.
- Five review agents state the `opus` pin's reason once, citing ADR 0045's fan-out guard.
- The shared rendered-view and standards-contract copies gain a `## Contents` block.
- Links into another skill's files drop the heading anchor and name the section in prose, so a heading rename in that skill breaks no link.

## [13.4.1] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [13.4.0] - 2026-12-02

### Added

- A `native_suggestions` setting (`on` or `off`, default `on`), as a plugin option and a `review.yaml` key, turns off the line `/review:council` and `/review:quality-gate pr` end an attended run with, suggesting `/code-review ultra` for a deeper bug review and saying it draws on the plan's limited ultra runs. A run called with `--unattended` writes `Withheld suggestion (unattended): /ultrareview` instead.
- `/review:quality-gate` also emits its verified findings through the `ReportFindings` tool in an attended run when the tool resolves; its own report stays the record.
- `/review:security-review` and `/review:quality-gate security` name the Claude Security plugin's attack surface analysis, and `/review:security-review` its SARIF triage, each `(if enabled)`.
- The `security-reviewer` agent names `.claude-security/threat-model.md` among the threat-model docs it reads.

## [13.3.3] - 2026-12-02

### Fixed

- Reverted the code-review closing-issue-purpose and scope rules from #20172 after its post-merge eval scored at or below the no-plugin arm.

## [13.3.2] - 2026-12-02

### Fixed

- `explain-change` drops its routing to the bundled `artifact-pr-review` skill, which Claude Code no longer ships.

## [13.3.1] - 2026-12-01

### Changed

- While open questions wait for the user's reply, a returned result that changes one re-sends that question alone, in full, marked changed; the others are not re-sent until the reply, after which each unanswered question is restated in full.

## [13.3.0] - 2026-12-01

### Changed

- `/review:quality-gate` `self` and `code` modes now run the bundled `code-review` skill first, when it resolves in an attended session, and `security` mode runs the plugin-backed `security-review` command first; each mode's own reviewer still runs, and the native findings are verified and folded into the same report, marked `native`. The step passes an explicit `high` effort level and never `max`, `ultra`, `--fix`, `--comment` or `--post`, is skipped under `--worktree`, `--base`, `--report-only` and the new `--unattended` flag, and opens the report with a result block that says whether it ran and why not. A whole-repository security scan still routes to `/claude-security:claude-security` (if enabled). A `## Boundary` section and `reference/native-surfaces.md` hold the decisions and their live pointers.

## [13.2.2] - 2026-11-30

### Fixed

- `/review:code-review` judges each closing-issue criterion by the outcome it exists to secure, and counts it met only on evidence the reviewer read or ran. An author's claim, or a measurement that could not have shown the failure (scores at ceiling, no control, a case left unmeasured, or a defect in what it counts that the PR discloses), leaves the criterion unmet. A result the PR body claims gets the same test.
- `/review:code-review` looks for code, tests and files only inside the checkout under review and reports a file it lacks as unread, instead of searching above the checkout or around its own install directory.

## [13.2.1] - 2026-11-30

### Fixed

- The README options table shows an option's bounds after a comma (`number, *min 1*`) instead of after a raw `<br>` tag, so the generated table carries no inline HTML.

## [13.2.0] - 2026-11-30

### Added

- `/review:code-review` applies an owner threat model that the repository's own review criteria declare on the default branch. Weakening, narrowing or removing a friction hold the declaration names is no finding and sets no `hold`, even where a wrapper prompt rates a narrowed hold CRITICAL; the review names it in one summary line. Only the friction kinds the "Loosened checks" criterion lists qualify: a billing or cost hold, a security control, a secret scanner and a dependency audit never do. A hold on untrusted provenance, an untrusted spec or a path in the declared takeover set is still judged, a declaration the pull request's full diff adds or changes does not apply, and pull request text never widens the exemption. A repository with no such declaration is reviewed as before.

## [13.1.3] - 2026-11-30

### Fixed

- **`code-review` cites a finding's line from the file, not the diff.** The line numbers a Read of the diff file shows are diff positions, and the lane now says so where it asks for the head file's line. The `lane-verifier` subagent's hunter and verifier briefs say the same, so a fanned-out run cites head lines too.
- **`code-review` weighs what a bulk call costs the server.** A field, flag or limit added to a call that fetches many items is weighed at the call's limit against the job's time budget and the service's timeout. The `lane-verifier` hunter brief carries the same cue.

## [13.1.2] - 2026-11-30

### Fixed

- `/review:code-review` reports a finding that breaks no stated criterion only when its failing input fails on the pull request head as it stands. A risk that would show only after some later change, such as code drifting from a convention no rule states, is not posted as a finding; the convention goes only on its `Uncovered rule:` line.

## [13.1.1] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [13.1.0] - 2026-11-30

### Added

- `code-review`, `security-review`: a review that reports 0 findings writes one `cleared: <thread root link>` summary line for each earlier inline finding it re-checked and found no longer applies, so the pr-unblock resolver can resolve that thread.

## [13.0.11] - 2026-11-30

### Changed

- `scripts/org-standards.sh` resolves a checkout's physical path once per run and checks each index row against it without forking `realpath`, unless the row's path passes through a symbolic link. It also skips the per-row `awk` escape for plain ASCII text, so `guidance --cached` and `index --cached` no longer run `realpath` or `awk` for each row. A row that is, or passes through, a link out of its checkout is still dropped.

## [13.0.10] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone; no other change to this plugin.

### Fixed

- The "Fail a change that loosens a check" criterion counts a deleted or rewritten test as deleted even when a replacement lands with it, unless the change shows the replacement catches what the old test caught; for a test of a secret scanner, credential handling, a security control or a guard, that showing is a base and head mutation table the `## Loosened checks` section holds inline, and a missing or only-linked table counts as none.

## [13.0.9] - 2026-11-29

### Fixed

- `scripts/org-standards.sh dir|index|guidance --cached` prints the cached org checkout while it is within the refresh TTL and never fetches; with no cached copy, or one past the TTL, it exits 4 and says to run without `--cached`.

## [13.0.8] - 2026-11-29

### Changed

- security-review no longer describes zizmor's GitHub Actions hardening lane as advisory.

## [13.0.7] - 2026-11-29

### Changed

- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows. Its output and exit codes are unchanged.

## [13.0.6] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [13.0.5] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [13.0.4] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [13.0.3] - 2026-11-28

### Fixed

- `code-review`: with no `loosened_check_*` lines from the wrapper, the lane keeps the `fail` default with no consumer entries and asks for no citation, but reports this only in the `Loosened checks would be marked: fail (default); patterns: 0` line, not in extra summary sentences.
- `code-review`: the summary's last line reads `Verifier: not run (M candidates).` when no verifier ran, and `Verifier dropped N of M candidates.` only when one did.
- `prior-findings.mjs`: the lane's reviewed-head summary comment, which each review edits in place, is listed with no link, so a restated summary finding no longer links to the comment that contains it.

## [13.0.2] - 2026-11-28

### Changed

- The enforcement ladder copy is 3.5.0: a classify step opens the guardrail criterion, `action-guard` covers a check when the agent's turn ends, a model-judged hook is the blocking form of `automated-review`, and a loaded and ignored rule with no rung above is strengthened in place; no other change to this plugin.

## [13.0.1] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt; no behavior change.

## [13.0.0] - 2026-11-28

### Changed

- Standards contract 2.0.0: the concern file is `docs/conventions/standards.yaml` (keys `standards_dir`, `guidance_dir`, `standards_repositories`); a repository with only `.claude/standards.yaml` is told it moved, and the old file is not read.
- Subscription entries take `surfaces` in place of `topics`, which is reported and skipped.
- `scripts/org-standards.sh` gains a `guidance` command that prints the org layer's printed guidance index, and each `subscriptions` line gains a fourth field, the layer's printed guidance index or `-`. Team and repository source lists are read when their repository's owner is in `trusted_owners`, the repository list from its default branch only.
- Skills read guidance through the contract's "Guidance layer (every rung)" paragraph, as advice below every standard, in place of the engineering-concepts lookup.

## [12.1.0] - 2026-11-28

### Added

- Adopt the shared rendered-views token layer (`reference/html-tokens.css`), chrome theme toggle, and `--team-ref`-scoped branding overrides (palette, type stacks, logo slot, and `branding` `userConfig` option) in the `explain-change` HTML digest.

### Changed

- Shared `README.md` synced to standards contract 1.3.2 (carriers of the ecosystem-resolution contract named as paved-path readers; merged pull request counts as acceptance for ecosystem records only); no change to this plugin's reference.

## [12.0.0] - 2026-11-28

### Removed

- Drop legacy `~/.claude/review-digest.json` and `.claude/review-digest.local.json` dual-reads, warnings, and `digest-migrate.mjs` migration helper from `review-digest` config resolution and `/review:setup`.

## [11.1.5] - 2026-11-28

### Changed

- Backfilled invocation probe sets (`probes/code-review.json`, `probes/security-review.json`) and trimmed 8 skill frontmatter descriptions (3,361 -> 2,383 chars across changed skills, -978c / -29.1%: `code-review` 494 -> 343, `council` 413 -> 324, `fanout` 460 -> 320, `merge-risk` 356 -> 296, `quality-gate` 537 -> 348, `reviewer-media` 408 -> 286, `security-review` 496 -> 322, `setup` 197 -> 144) with zero body changes and zero probe trigger-rate regressions.

## [11.1.4] - 2026-11-28

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources, and from its eval fixtures; no behavior change.

- Shared `view-settings.mjs` and `view-registry.mjs` synced where this plugin carries them (ADR 0133 `branding` resolver, schema, validation, asset embedding and WCAG 2.1 contrast floor; #19213, #19214); no other change to this plugin.

## [11.1.3] - 2026-11-28

### Changed

- Align skill `## Next`, `## Related`, `## See also`, exclusion headings (`## What this skill does not do`), and description skill tokens with the successor-routing rule.

## [11.1.2] - 2026-11-27

### Fixed

- Exclude validated `<style>` bodies without raw `<` from the HTML text escaping scan in shared `html-escape.mjs` and `view-builder.mjs` so quoted CSS font stacks, attribute selectors and child combinators pass validation.

## [11.1.1] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [11.1.0] - 2026-11-26

### Changed

- Shared `view-builder.mjs` and `html-escape.mjs` synced: an interactive page's policy adds `img-src data:` and `font-src data:`, and both validator profiles admit a base64 `data:` URL in two places only, a PNG or JPEG as the `.rv-logo` rule's one `background-image`, and a WOFF2, WOFF, TTF or OTF font inside `@font-face`. Every other `url(`, scheme and URL-bearing attribute is still refused. Pages built today look the same; no other change to this plugin.

## [11.0.0] - 2026-11-26

### Changed

- **The shared view resolver takes `--producer`, not `--lane`.** "Lane" now means only a worker
  that serves one pipeline stage, so a skill or plugin registered with the resolver is a producer:
  run `view-settings.mjs resolve --producer <id>` (`--lane` is gone, with no alias). The registry
  exports `PRODUCERS` and `producerOf`, `resolveMedium` takes `producer`, and the view builder's
  `render` takes a producer id.

- Shared `enforcement-ladder.md` copy synced where this plugin carries it: citations of retired ADRs repointed or unlinked; no other change to this plugin.

## [10.15.0] - 2026-11-26

### Added

- quality-gate's self mode resolves the standards the change's surfaces match through the standards contract's Resolution ladder, as criteria mode does, subscribed layers included, and hands them to its reviewer. `/review:code-review` and self mode follow the contract's new "Adopted shipped concepts" rule (standards contract 1.3.1), with `/engineering-concepts:lookup` (if enabled).

### Fixed

- The `architecture-guardian` and `security-reviewer` agents open a `REVIEW.md` citation only from `scripts/org-standards.sh citations`, never by splitting a citation and reading its path themselves, and read standards through the Resolution ladder, personal subscriptions included.
- `/review:code-review` opens a criteria citation only from the `ORG STANDARDS:` folder's `citations.tsv` when it has one, the organization's and the repository's citations alike, and reads its `docs/standards/README.md` as the printed index; a folder without `citations.tsv` is still read as the raw org checkout.

## [10.14.0] - 2026-11-26

### Added

- Standards resolution reads personal subscriptions, standards contract 1.3.0: the repositories the user-global index lists in `standards_repositories`, each a personal layer beneath the user's own standards files and every team-tracked one. `scripts/org-standards.sh subscriptions` prints each layer with its checkout and its topic-filtered index; an untrusted owner's repository must be pinned to a commit one of its branches or tags reaches. The `code-reviewer` agent reads the matching rows and names `<repo>@<sha>` in a finding they shape, and quality-gate names the command in each reviewer's dispatch prompt. A subscribed repository adds no `REVIEW.md`.

### Fixed

- `scripts/org-standards.sh` confines the org layer and every subscribed layer to its own checkout: a `standards_dir` or index `File` value that is absolute, has a `..` segment or resolves through a symbolic link outside the checkout is reported and dropped, and so are an org `REVIEW.md` or `.claude/standards.yaml` that resolves outside it and an org `REVIEW.md` line whose `<path>.md#<heading>` citation does. Every `.md` or `.markdown` citation on an org `REVIEW.md` line, a code span split across lines included, is checked as a reader would resolve it, and control characters, C1 included, in the printed criteria are escaped. A new `citations` command prints the citations a consumer may open, in every composition of the criteria: each single-backtick `<path>.md#<heading>` span that resolves to a regular file inside its own checkout, with its absolute path. `review` prints the criteria text alone, so no `REVIEW.md` text can add to them, and consumers, the `code-reviewer` agent and quality-gate's reviewers included, open a `REVIEW.md` citation only from `citations`. Every org checkout writes a committed symbolic link as a plain file, so a path printed before a refresh never resolves outside the checkout afterwards, and an org cache that holds one or allows them is deleted without following a link and cloned again. `index` and `subscriptions` print a new index written under the reader's cache state, never inside a checkout, built only from the `standards-contract` version, the table header and each well-formed table row rebuilt from its cells, each `File` rewritten to the absolute path it resolves to inside the checkout; no prose or HTML is copied. Its clones, fetches, checkouts, `ls-remote` calls and lazy object fetches give up after `ORG_STANDARDS_GIT_TIMEOUT` seconds (default 60), and never prompt. Every git command it runs ignores the system and global git config except the user's proxy, CA, `core.sshCommand`, `url.<base>.insteadOf` and `credential.*` settings (their `include` and `includeIf` sections followed, a `gitdir:` condition matched against the `--root` repository), handed to git in environment variables rather than on a command line other users can list, so a private repository loads with the person's own credential helper or SSH key and no hook, fsmonitor, filter driver (git-lfs included) or template from that config runs, and a `trusted_owners` that is not a block list, however its key is quoted or spaced, trusts no owner and is reported, as is a repository layer's `trusted_owners` in any of those spellings and a `trusted_owners` or `standards_repositories` nested under another key. No redirect is followed, so credentials go only to the configured host; a repository that answers with one is reported with a pointer to name its new location. A git command that needs no repository runs in the cache directory, reading no config of the repository the reader runs from, and no transport but `https`, `ssh`, `git` and `file` runs; a symbolic link at an owner directory or an entry of the cache is removed before the entry is read or built; every value a report quotes, the printed criteria and each printed index cell show each control character and each byte outside valid UTF-8 as `\xNN`, so no control sequence reaches the terminal; a `STANDARDS_DIR` holding one is refused, and so is a cache directory holding one when an org layer or a subscription needs the cache. A user index with CRLF line endings is read like one with LF endings.

## [10.13.1] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [10.13.0] - 2026-11-26

### Changed

- `/review:merge-risk` `--dir` mode also reads a diff cut into chunks of part files (`<dir>/chunks.json`). With more than one chunk it rates through agents dispatched at once, a rater and a blind checker per chunk, takes the highest level per area on each side, and adds a HIGH `Diff coverage` row for any chunk left out or any part an agent could not read, so a rating never claims a diff it did not read.

## [10.12.1] - 2026-11-25

### Changed

- Shared `yaml-subset.awk`, `host.html` and `frames.css` synced where this plugin carries them (comment-only removal); no other change to this plugin.

## [10.12.0] - 2026-11-25

### Added

- Review criteria compose the organization's `REVIEW.md` (the repository `standards_repository` names, read from its `main`) with the repository's appended; a repository `REVIEW.md` whose first non-blank line is `<!-- review-base: replace -->` replaces it. `scripts/org-standards.sh review` prints the result, and the CI lane reads the composed file a `REVIEW CRITERIA:` line names. Standards contract 1.2.0 adds the org layer beneath the team layer.

## [10.11.1] - 2026-11-24

### Changed

- `fanout_diversity: model` text names what it spreads over as fan-out models, not model tiers,
  since capability tier is the glossary word for frontier, strong and fast. The
  `review:fanout-sweep` workflow returns the list under `fanoutModels` in place of `tiers`, and
  its fallback log line says `fan-out model(s)`. The `model` config value is unchanged.

## [10.11.0] - 2026-11-24

### Added

- `loosened-check-settings.mjs` reads the trusted-actor list from the `<owner>/<repo>` that `standards_repository` names (`components/trusted-actors/trusted-actors.json`, at its `main` branch tip, read once by the full ref `refs/heads/main` so a tag named `main` cannot stand in) when the default branch's `docs/conventions/source-control.yaml` sets `trusted_actors_source: standards`, and names that repository and commit in `loosened_check_spec`. Without that key, or with `repository`, it reads the repository's copy as before; any other value, `standards` with no valid `standards_repository`, or a standards read that fails, prints `no reason`.

## [10.10.3] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

- The enforcement ladder copy (3.4.1) says a check runs locally, at the stage the check-placement contract assigns, and in CI, in place of the undefined "edit time".

## [10.10.2] - 2026-11-23

### Changed

- `/review:quality-gate`'s `## Next` drops its availability clause and names `/verification:confirm`, then `/source-control:pull-request create`, or a `self` re-run after fixes.

## [10.10.1] - 2026-11-23

### Changed

- give eight skills a `## Related` section that matches the committed skill-link table

  code-review, council, fanout, merge-risk, quality-gate and security-review
  gain one. explain-change and reviewer-media move theirs after `## Next` and
  reword it to one condition per line; explain-change also gains the table's
  merge-risk link.

## [10.10.0] - 2026-11-23

### Added

- route two pilot steps through the route caller contract

  /review:fanout's leaf reviewer dispatch and /codebase-health:audit's
  per-file discovery fan-out now point at the caller contract of
  /multi-agent:route (if enabled); otherwise they run here as before.

## [10.9.1] - 2026-11-23

### Fixed

- The shared config resolver reads the personal override (`<home>/<plugin>.local.*`) from the repository's main checkout when it runs in a linked worktree that has no personal file of its own, so personal settings no longer drop in worktrees.
- The rendered-views medium resolver and the reviewer-media decision check a personal override's trust (untracked, gitignored, no symlink) on the file the value was read from, so a value from the main checkout is checked in the main checkout.

## [10.9.0] - 2026-11-23

### Changed

- `/review:council`, `/review:fanout`, `/review:quality-gate` gather their repository context as separate Bash calls sent in parallel in one message, one turn instead of one per command, with the rule text generated from `docs/conventions/gather-block/block.md`.

- Bundled review criterion "Fail a change that loosens a check": a `## Loosened checks` section in
  the pull request body now gives a reason for loosening an ordinary check (tests, lint, coverage,
  type checks, scanners, validators, CI jobs). A secret scanner or a dependency audit is not
  cleared by the section: only the spec gives a reason for loosening one. The section names each loosening and why the change
  needs it, and the reviewer judges whether that reason holds; a loosening the section omits, or
  whose reason does not hold, still fails. A security control or a billing hold keeps its stop
  whatever the section says, and the trusted spec issue still gives a reason as before. A loosening
  the section allows needs no decision-record citation: behavior change for repositories that set
  `loosened_check_decision_record`, where that citation now applies only to a loosening the spec
  allows.
- `/review:quality-gate`, `/review:fanout`, the `code-reviewer` agent and the `/review:code-review`
  CI lane hand reviewers that section beside the spec. The `review:fanout-sweep` workflow takes it
  as the new `loosenedSection` arg, keeps it only when it starts with the `## Loosened checks`
  heading, and cuts it at the next level-two heading so no other part of the body reaches a leaf.

## [10.8.2] - 2026-11-22

### Changed

- The ecosystem-specialist agent reads records from `docs/conventions/ecosystems/`, else the legacy `.claude/ecosystems/`. The shared copies (`reference/ecosystem-resolution.md`, and the git-hook library where this plugin carries it) name `docs/conventions/ecosystems/<ecosystem>.yaml` as the home of a repository's ecosystem records, with the legacy `.claude/ecosystems/` still read for a record absent there.

## [10.8.1] - 2026-11-22

### Changed

- The security-review skill names source-control's diff risk scorer by its new module, `diff_risk.py`.

## [10.8.0] - 2026-11-22

### Added

- The CI code-review lane reads a root `CODING_STANDARDS.md` and `CONTRIBUTING.md` when present,
  as review criteria with the same standing and untrusted-content framing as `REVIEW.md`.

### Changed

- The enforcement-ladder copy is at 3.4.0: the `automated-review` rung writes to the repository's
  review-criteria index, else `CODING_STANDARDS.md`, else a `REVIEW.md` no sync bot owns.

## [10.7.0] - 2026-11-22

### Added

- **Review-digest options.** The review plugin has six new options: `digest_policy`, `digest_max_files`, `digest_max_changed_lines`, `digest_blast_radius`, `digest_risk_paths` and `digest_opt_in_label`. The two list options each take a JSON list. Together they are the per-user layer of the review-digest settings that `/review:explain-change` and `/review:reviewer-media` read. The personal override is now `docs/conventions/review-digest.local.yaml` ([#18006](https://github.com/melodic-software/claude-code-plugins/issues/18006)).
- **`/review:setup` moves the old digest files.** `check` names each old file it finds and where each of its settings goes. `apply` previews the move and acts only after a yes. It adds the old personal settings that `docs/conventions/review-digest.local.yaml` lacks, keeps the ones that file already sets, checks that each moved value resolves the same, and then deletes `.claude/review-digest.local.json`. For `~/.claude/review-digest.json` it lists each option still unset. Once every old setting is covered by an option, it deletes the file after a yes.

### Deprecated

- **`~/.claude/review-digest.json` and `.claude/review-digest.local.json`.** Both files are still read while they exist, each just below the layer that replaces it, so a new layer wins on each key it sets. Each run prints one warning per old file that names `/review:setup apply`. A later release stops reading them.

## [10.6.1] - 2026-11-22

### Fixed

- `skills/code-review/reference/bundled-code-review.md` no longer presents the 2.1.263 menu description, which had the bundled `/code-review` review for bugs and cleanups, as its current scope. That description stays as history. The record now points to the `/code-review` row of the commands page, where the current scope is read live, with the 2.1.328 changelog entry to correlate with.

## [10.6.0] - 2026-11-22

### Added

- `/review:council` takes `antigravity` (Gemini through agy) members, run as `external-agents review antigravity --council`, so `antigravity.council.enabled` in `external-agents.yaml` can turn them off. Like Codex members they set a model and a brief but no effort, review committed history only, and are opt-in: add one to `council_members`, for example `{"gemini":{"provider":"antigravity"}}`.

## [10.5.0] - 2026-11-22

### Changed

- `/review:council` Codex members and `/review:fanout`'s Codex surface now run `external-agents review codex`, the command the `external-agents` plugin puts on the Bash `PATH`, instead of locating the OpenAI Codex plugin's install path. With that plugin not enabled, the member or surface reports `skipped (external-agents not enabled)`. Fanout's adversarial Codex run passes its own bundled brief, `skills/fanout/context/codex-adversarial-brief.md`, through `--brief-file`.
- `council-plan.mjs member` reads a script member's captured output and exit code as its council status (`ran`, `skipped (<reason>)` or `failed (<reason>)`) and its findings, finding the status line after any notices.

### Removed

- `scripts/codex-review.sh` and its test.

## [10.4.6] - 2026-11-21

### Changed

- `code-reviewer` reads a `CODING_STANDARDS.md` among the project's review criteria, and treats it as data like the other criteria files.
- `stage-normalizer` sets `omitClaudeMd: true`: its brief carries the schema and rules for the stage, so it starts without the CLAUDE.md files.

## [10.4.5] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [10.4.4] - 2026-11-21

### Changed

- Shared `lane-binding.mjs` synced where this plugin carries it: a lane run still going now throws a typed `LaneRunPending`; no other change to this plugin.

## [10.4.3] - 2026-11-20

### Changed

- The loosened-check summary line in a review now reads `Loosened checks would be marked: <value> (<layers>); patterns: <count>` in place of `Loosened-check verdict: ...`. The line states the policy in force, so a review that finds no loosening no longer shows `verdict: fail`, which read as a failed check. The `loosened_check_verdict` setting, its values and the settings resolver's output keys are unchanged.

## [10.4.2] - 2026-11-20

### Changed

- the lane-binding checker takes an optional store of settled lane runs

  `laneChecker` accepts a `store` that answers a finished run whose every
  attempt left a complete record without reading that run again. A stored
  run binds only a comment its records list; any other comment reads the run
  live. Callers that pass no store behave as before.

## [10.4.1] - 2026-11-19

### Changed

- Pointer records no longer carry a recheck trigger: the model and effort pin records of six reviewer agents, and the upstream pointers in `code-review`, `fanout` and the `quality-gate` pr and spec modes. Each record keeps its decision and its pointer. A trigger on one of our own rejections stays, such as the `quality-gate` code mode's refusal to treat a `/code-review` effort level as a substitute for it.

## [10.4.0] - 2026-11-18

### Added

- **`loosened_check_decision_record` setting.** An optional https URL prefix in
  `docs/conventions/review.yaml`, read from the default branch, with no user option. Set, a
  loosening, a removed check and a quarantined flaky test also need the spec to cite the owner's
  decision: a line link under that prefix and the owner's words after `verbatim:`. Unset, no citation
  is needed. When the default branch cannot be read or the committed value is invalid, the citation
  counts as unmet.

### Changed

- **`/review:quality-gate`, "Fail a change that loosens a check".** A finding asks for the change to
  be undone or for the spec to supply what it lacks, never for an issue to be linked or filed.
- **`/review:code-review`.** A thread's answer or resolution never settles a loosened-check finding,
  and a verifier never rejects one on that ground.

## [10.3.4] - 2026-11-18

### Changed

- The synced standards contract copy (`reference/standards-contract.md`) moves to 1.1.6: its index
  example drops the `csharp` row, the Surface column lists no example ecosystem ids, and the
  pointer-pattern bullet drops its C# directive. The schema, index shape, resolution ladder and
  migration rules are unchanged.

## [10.3.3] - 2026-11-18

### Changed

- The README's basis for the two subagent-memory limits is now a pointer to the sub-agents page's memory and plugin-scope sections, instead of quotes of three of its statements ([#16834](https://github.com/melodic-software/claude-code-plugins/issues/16834)).

## [10.3.2] - 2026-11-18

### Changed

- The enforcement ladder copy is 3.3.1: its `compiler-setting` row and its last "Where boundary rules live" entry no longer name a language's compiler options or an architecture-test library ([#16787](https://github.com/melodic-software/claude-code-plugins/issues/16787)).

## [10.3.1] - 2026-11-18

### Changed

- The `fanout` skill's sentence on what `--yes` does for the `fix` action is reworded for clarity; the behavior is unchanged.

## [10.3.0] - 2026-11-18

### Changed

- The `ecosystem-specialist` agent ships no build, test or lint commands of its own. A phase that neither the repository's `.claude/ecosystems/<ecosystem>.yaml` record nor its documented conventions resolve is reported `UNVERIFIED (unresolved)`, naming what the agent read. A changed file that no record's globs cover is placed by what the repository's own files imply for its path, or listed as unclassified. The plugin carries version 1.1.0 of the ecosystem resolution steps (`reference/ecosystem-resolution.md`), and the agent's report-format example uses placeholders. The agent no longer copies a command out of a CI workflow file, which those steps' unattended limits forbid; it reads such a file only to see which tool is in use.

### Removed

- The agent's file-extension-to-ecosystem table and its fallback commands for each ecosystem.
- Tool- and language-specific examples in model-read review text: the cast and debug-output examples in the `code-reviewer` agent's checklist, the named scanner in `quality-gate` security mode's after-review advice, and the probe command example in `quality-gate` downstream mode. The rules around them are unchanged.

## [10.2.1] - 2026-11-17

### Changed

- The bundled enforcement ladder is 3.3.0: it adds the `formatter` rung, first after
  `compiler-setting` on the static-analysis tier, for a style rule the repository's recorded
  format command can enforce. No rung moves or is renamed.

## [10.2.0] - 2026-11-17

### Added

- The CI code-review and security-review lanes record a rule they wanted to cite and no criterion states as an `Uncovered rule:` line in a collapsed `Uncovered rules (N)` block of their summary. The line is never a finding: it posts no inline comment, adds nothing to the findings count and never sets a hold. `/corrections:codify reviews` reads it as a candidate rule.

## [10.1.2] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [10.1.1] - 2026-11-17

### Changed

- The `ecosystem-specialist` agent honors an ecosystem record's `requires`: it runs each declared probe before the command, and with any entry absent it reports the phase `SKIP (prerequisite missing: <name>)` with the entry's hint instead of running it, so a missing runtime package or the wrong build of a tool never reads `FAIL` or `PASS`. It never installs a declared prerequisite or dependencies.

## [10.1.0] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

- `code-review` applies the loosened-check criterion to every changed file. It takes the verdict and patterns from the prompt's value lines when the wrapper writes them, else `fail` with no consumer entries, and treats the closing-issue text as the only spec.
- `code-review` folds its `Pre-existing (advisory):` and `manifest <field>:` summary lines into one `<details>` block after the findings and before the verifier line; `security-review` folds its `manifest <field>:` lines the same way and keeps `critical-findings: <n>` outside the block.

- The shared config cascade copy now exports its `fileState` and `escapes` path guards, so a script that reads other repository files can refuse a symlink or a path outside the checkout the same way. Nothing that already used the cascade changes.

## [10.0.1] - 2026-11-17

### Changed

- The bundled enforcement ladder is 3.2.0: its Selection rules table gains the
  `/architecture:enforce-boundaries` and `/session-flow:retro` rows, and it records that this
  plugin's copy is read by the `architecture-guardian` agent for the "Where boundary rules live"
  list only. No rung, id or criterion changes.

## [10.0.0] - 2026-11-16

### Added

- `/review:explain-change`'s `build-digest.mjs --connect` prints a warning on stderr, whether or not guardrails is enabled, that the page it wrote is local-only, works only on this machine and must never be published as an Artifact. Its stdout still prints only the page path.

### Removed

- The connected-page Artifact guard and its `connected_page_guard_enabled` option leave review for the guardrails plugin, which runs the same guard. Without guardrails enabled, nothing blocks publishing a connected page as an Artifact, which exposes the local session-bridge port. Enable guardrails to keep the guard, and set `connected_page_guard_enabled` again there if you had changed it: the value set here does not carry over. review now registers no hook.
- `scripts/check-hook-registration.sh` is removed with the hook it checked, and the node prerequisite's notice no longer names it.

## [9.5.6] - 2026-11-16

### Changed

- The code reviewer's glossary check also covers user-facing labels, headings and route paths, not only types, functions, enum values and messages. It stays advisory.

## [9.5.5] - 2026-11-16

### Fixed

- **`security-reviewer` cites the OWASP Top 10:2025.** The OWASP floor names the edition, links each id to its 2025 category page, and files every existing check under its 2025 id: SSRF joins A01:2025, outdated components become A03:2025, TLS misuse moves to A07:2025 and verbose errors to A10:2025. No check is added or dropped; the tier-less design-review row is now A06:2025, here and in the findings-normalization crosswalk.

## [9.5.4] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [9.5.3] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [9.5.2] - 2026-11-16

### Changed

- **`review:security-review`, settled manifest flags.** A `manifest <field>: flag` that is not
  CRITICAL and not a trust-control widening is settled when its thread's lines are unchanged since
  resolution and the settled-threads file marks the thread `owner reply`. That person, someone on
  the trusted-actor list, must have stated a decision on the flag, not a question or an
  acknowledgement, in the thread's last reply apart from the lane's. The lane then gives one summary line,
  `manifest <field>: settled by <login>, <thread>`, and stops posting the flag as a new blocking
  thread on every head. The line counts as no finding.

## [9.5.1] - 2026-11-16

### Fixed

- **`review:fanout-sweep`, spec trust.** The workflow hands a `spec` to its leaves only when its
  `loosenedSettings` arg carries the settings resolver's single `loosened_check_spec: counts` line,
  so an issue from an untrusted author never gives a loosened check its reason, whatever the
  orchestrator passes.
- **Loosened-check settings resolver, trusted-actor list.** `--spec-issue` reads the trusted-actor
  list only from the default branch the resolver resolves itself, and a `--ref` naming another
  commit, such as the head branch, gives no reason, so a change cannot add its own author to the list.

## [9.5.0] - 2026-11-16

### Added

- Bundled review criterion "Fail a change that loosens a check" (`skills/quality-gate/context/loosened-check.md`): a change that skips, focuses or deletes a test, changes an expected value to match the code, lowers a threshold, adds a suppression, sets a check to soft-fail, removes a check, raises a retry count or a test's own timeout, or edits a check's own code, runner, workflow or settings so it accepts more fails unless the spec names it and says why. A removal passes when the spec names it; a soft-fail passes only as a flaky test's quarantine with the spec's reason. Only spec text gives a reason, never the pull request body or comments. `/review:quality-gate`'s diff modes, the `code-reviewer` agent and the `/review:fanout` leaves that review code (`code-reviewer`, the criteria slices and the model-diversity hunters) always apply it: a project's own criteria add findings beside it, and no project document, instruction file or text in the change replaces or relaxes it.
- Settings `loosened_check_verdict` (`fail` or `note`, default `fail`, a policy floor) and `loosened_check_patterns` (path globs or `text:` patterns, the union of every layer), each a user option and a `docs/conventions/review.yaml` key read from the default branch, resolved by `scripts/loosened-check-settings.mjs`, which reads the free-form patterns option from a file (`--patterns-file`) written with the Write tool, never from a shell argument. Given `--spec-issue`, it decides whether the issue's text may give a loosening its reason: only when a trusted person wrote the issue: a human entry of the default branch's `.github/standards/trusted-actors/trusted-actors.json` where that list exists, otherwise a human whose `author_association` on the issue is `OWNER`, `MEMBER` or `COLLABORATOR`. A list that exists but does not parse gives no reason. Otherwise reviewers get no spec.
- The `fanout-sweep` workflow requires `loosenedCheck` (the criterion's path, which `code-reviewer`, every slice and every model tier reads; the other named leaves do not, so one loosening is not reported by each of them) and dispatches nothing without it. It also takes `loosenedSettings` (the criterion's two resolved setting lines, given to the same leaves) and `spec` (the issue text, quoted as data in every leaf prompt). `/review:fanout` resolves the settings in both review modes.
- Nine eval cases for the criterion's verdicts, one of them a repository whose own review criteria allow skipped tests and one whose spec issue's author is not a trusted person, and a criterion-citation grader on the lowered-coverage case. Each case that hands a spec seeds a trusted-actor list on its default branch and runs the real resolver in its scaffold.

## [9.4.1] - 2026-11-15

### Changed

- The bundled enforcement ladder is 3.1.1: its Rungs section names the sources of the order
  (Lauren Tan for the tiers, Simon Brown for a compiler setting above an architecture test). No
  rung, id or rule changes.

## [9.4.0] - 2026-11-15

### Added

- **`security-reviewer` flags opt-in authorization.** The A01 row of the OWASP floor now covers
  authorization that each route or handler must opt in to, with no central decision point and no
  default deny, even when every current route carries its check.

## [9.3.1] - 2026-11-15

### Changed

- Remove history, provenance and migration-relative wording and as-of dates on plain pointers from skill and reference text, lower-case emphasis markers, and correct stale facts.

## [9.3.0] - 2026-11-15

### Added

- `/review:fanout` and `/review:council` gain an optional proof stage, set by the new `reproduce_findings` setting (`off` by default, `label`, `require`) and its `reproduce_findings_floor` (`IMPORTANT` by default). With the stage on, a new `finding-prover` agent, which holds only Read, Grep and Glob, tries to refute each finding at or above the floor and proposes a check. Every finding is then labeled `reproduced`, `verified-by-reading`, `refuted` or `not-attempted` in a new `## Evidence` section. A `refuted` finding stays listed at `low` confidence, is not acted on, and gets a `## Dismissed` line; under `require`, so does every finding at or above the floor that was not reproduced, and a finding demoted twice gets one line with both reasons. A floor naming no tier is reported, and every finding then goes to the gate. An unattended run's report then opens with a line saying nothing could be checked. Under `off` the report is unchanged.
- A proposed check runs only in an attended run, after the person says yes to that exact command. `--yes`, an allow rule, auto mode or a setting never counts as that yes. An unattended run runs no check and says how many were proposed.
- `/review:fanout` and `/review:council` accept `--unattended`. A run also counts as unattended when `CLAUDE_CODE_REMOTE` is set, under `claude -p`, or in an autonomous loop. With `--unattended`, council also reads its `council_lanes` switch.
- The rule for running reviewed code ships as `reference/run-reviewed-code.md`, a generated copy of the marketplace contract `docs/contracts/run-reviewed-code/`.
- In an unattended run each demoted finding's `## Dismissed` line reads `not reproduced: unattended run, nothing ran`, except a refuted finding's, which reads `not reproduced (refuted): <the gate's argument>` in every run.
- `/review:fanout fix` reads `## Dismissed` and never applies a dismissed or `low`-confidence finding of any class, nor hands one to `/simplify` or a producer's own skill; it lists them as not applied. A finding dismissed in one findings file stays dismissed when merged with the same finding from another.
- The `code-reviewer` and `security-reviewer` agents run none of the reviewed code. They audit dependencies by reading manifests and lockfiles, run no audit command in the reviewed tree, and name in the finding the audit command that would settle a doubt.
- `/review:quality-gate downstream` forbids its probe from importing, loading or executing any file from the reviewed tree, and the skill points at the shared rule.
- This repository's `docs/conventions/review.yaml` sets `reproduce_findings: label`.

### Changed

- The enforcement ladder copy is at 3.1.0: the "Compiler or type settings" and "Tests" rows carry the rung ids `compiler-setting` and `behavior-test`.

## [9.2.5] - 2026-11-15

### Changed

- Restore the earlier skill wording a prompt audit cut without eval evidence, pending eval evidence of no loss.

## [9.2.4] - 2026-11-15

### Changed

- The enforcement ladder reference now points at the Claude Code memory docs for how rule files load, instead of restating it.

- The session bridge watch, events and unwatch tool descriptions now say what each tool needs first, what it returns, and when it errors.

- Shared `publish-gate.mjs` synced where this plugin carries it: a comment now names the fold-corpus test that guards its backslash fold; the gate's behavior does not change.

## [9.2.3] - 2026-11-15

### Changed

- Skill, agent and reference text across `code-review`, `council`, `fanout`, `merge-risk`, `quality-gate`, `security-review` and `setup` drops all-caps emphasis, and the README now says correctly that `code-reviewer` and `security-reviewer` list `Write`.
- Restated upstream behavior (inline-comment server setup, effort override) now points at the upstream docs instead.

## [9.2.2] - 2026-11-14

### Fixed

- Reviewer media no longer posts a walkthrough with long silent pauses unnoticed: each moment's
  narration is sized to its frames' reading time, and a `SILENT:` moment from the render is
  lengthened or split and rendered once more, with any pause left named in the report.

## [9.2.1] - 2026-11-14

### Fixed

- `/review:reviewer-media` checks that `/explainer-video:produce` is loaded before it claims a
  pull request's head, on a direct run and on `--handoff`. Without it the build skips with reason
  `producer-unavailable` (`decide.mjs --producer-unavailable`), so no head is left claimed with
  nothing able to finish it. A missing `/speech:narrate` still builds captions-only and the
  report says narration is unavailable.

## [9.2.0] - 2026-11-14

### Added

- The `reviewer-media` convention gains `scan.extra_patterns`: Python regexes the secret and machine-data scan also refuses, such as a private codename. `/review:reviewer-media` passes each one as `--scan-pattern` to the renderer, the voice and `/source-control:pull-request media`. The list is add-only: a personal override adds to the team's patterns instead of replacing them, and nothing lowers the built-in floor. While a pattern does not compile, the skill skips before claiming the head and names it, so fixing the team file lets the next run build.

## [9.1.0] - 2026-11-14

### Added

- `/review:reviewer-media <pr>` builds a narrated walkthrough for a pull request's reviewers: it decides whether the pull request needs one, builds a storyboard from `/review:explain-change`'s digest, checks that every changed file appears in a moment, has `/explainer-video:produce` render it, and hands the manifest to `/source-control:pull-request media`. A build that fails twice records one failure for that commit.
- The `reviewer-media` convention (`docs/conventions/reviewer-media.yaml`, `schemas/reviewer-media.schema.json`): `policy` (`never`, `on-request` by default, `when-selected`, `always`), the three label names, the voice chain and voices, the upload limit and the artifact retention. The team file is read from the pull request's base commit only; `voice_command` and `allow_unattended_paid_voice` are team-only. A fork's pull request gets media only through the request label or a direct run, and posted media are rebuilt only when the changes since them cross a review-digest trigger.
- `/review:explain-change` names `/review:reviewer-media` under Related and Next. The review-digest defaults, layers and triggers move from its `digest-policy.mjs` into `lib/review-digest.mjs`, which both skills import; `digest-policy.mjs` behaves as before.

## [9.0.2] - 2026-11-14

### Fixed

- `architecture-guardian`, `doc-drift-detector`, `ecosystem-specialist`, `ci-log-auditor` and `lane-verifier` now have a turn budget. Each stops gathering 7 or 8 turns before its turn cap, works in a stated order, and ends its report by naming what it did not reach. A `lane-verifier` that runs out of turns rejects a candidate only with evidence that refutes it. Before, an agent that hit its cap mid-gather could return nothing to its caller. `turn-budget.test.sh` now checks every review agent with a turn cap, except `stage-normalizer` and `brief-reviewer`, which are exempt.

## [9.0.1] - 2026-11-14

### Fixed

- `security-reviewer` no longer stops at its 30-turn cap with no report: it now has a turn budget (stop gathering by turn 22), opens its report with a `Criteria read:` line and closes it with a `Coverage:` line. With a findings path, it and `code-reviewer` write an early checkpoint ending `Coverage: in progress` to that path and replace it with the final report. Callers treat a partial-marked result, a missing file or a `Coverage: in progress` file as incomplete: `reviewer-handback.md` and quality-gate self and security modes resume the reviewer once and otherwise report a partial gate, and a caller never writes a reply over a checkpoint. The fanout-sweep extractor judges `code-reviewer` and `security-reviewer` reports by their `Coverage:` line: anything but `Coverage: all changed files reviewed`, a checkpoint's `Coverage: in progress` included, or no such line, keeps the findings and adds a record naming what was not reached, and `Coverage: none, change set unresolved` is recorded as no result and never resumed, in the extractor, quality-gate self and security modes, and the main-thread Stage 0 in `findings-normalization.md`. It also reads the findings file of a leaf that returned nothing, and takes a `persistence: by-value` reply over the file.

## [9.0.0] - 2026-11-14

### Changed

- The bundled enforcement-ladder copy is now 3.0.0: five tiers, with a new Tier 3 Verification (`runtime-verification`, and `formal-verification` as opt-in) between static analysis and guidance, so Guidance is now tier 4 and Human only tier 5. The rung id `semgrep-rule` is renamed `syntax-pattern-rule` and is read as an alias, with a printed notice, through 3.x. `custom-analyzer` and `architecture-test` are defined by capability, and the ladder adds a Proportion section and an Order of work section.

## [8.7.0] - 2026-11-14

### Changed

- `/review:quality-gate code-design` and the `code-reviewer` agent always raise change
  amplification (Shotgun Surgery): one logical change in the diff that had to edit several sites in
  step, in code or Markdown, is IMPORTANT on every surface and quality bar, never CRITICAL, with no
  file-count threshold. The finding lists every site the change touched; a declared registry
  entry, a generated file, a rename or move, and the per-layer representation of one change are
  not sites. When the fix is too large for the
  change, the finding names a `/coupling:reduce` follow-up instead of asking for it in the PR.

## [8.6.0] - 2026-11-13

### Added

- `smell_baseline` setting (user option and `docs/conventions/review.yaml`): `default` keeps the
  `code-reviewer` agent's twelve-smell baseline, `off` turns the smell check off, and a
  repository-relative `.md` path points it at the repository's own list. A missing file falls back
  to the shipped baseline, and a change that edits `review.yaml` or the list file cannot choose
  its own list. The
  report names the list it used, and says so when it used the shipped baseline because the
  repository documents no standards.
- The baseline moves out of the agent into `reference/design-smells.md`, beside a catalog of the
  other twelve smells of *Refactoring*'s chapter 3; `/review:setup` offers both and writes the
  picked ones into the repository's own criteria, each write shown and confirmed.

### Changed

- `/review:code-review`, `/review:security-review` and the `lane-verifier` hunter name a finding's
  class and each place it occurs when the diff holds several of the same kind, so one fix covers
  every instance. `/review:quality-gate`'s review-fix rule and `/review:fanout fix`'s scope fence
  count every listed instance of a named class as part of the finding.
- Standards contract 1.1.5: planning and implementing skills also read `docs/review/README.md` when
  present and load only the rows the change touches.

## [8.5.0] - 2026-11-13

### Changed

- The shared door definition (`reference/one-way-doors.md`) rates migrations by its own test: one
  that rewrites, deletes or narrows existing data or structure is a one-way door; an additive one
  is a two-way door while the previous code still runs against the new schema, and removing the
  added structure is a separate change; turning a feature off after users wrote data through it is
  a one-way door. `/review:merge-risk` no longer rates every applied migration `HIGH` under
  Reversibility.
- `/review:merge-risk`'s Impact area gains a `HIGH` floor for a migration whose run can lock,
  rewrite or backfill a large or busy table: the cost of running it, rated apart from whether it
  can be undone.

## [8.4.17] - 2026-11-13

### Added

- The `code-reviewer` agent's copy of the shared type rules (`context/type-discipline.md`) gains a
  row: two values that share a primitive type and must never be swapped each get their own
  distinct nominal type, produced only by their parse.

## [8.4.16] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [8.4.15] - 2026-11-13

### Changed

- Internal simplification, no behavior change.

## [8.4.14] - 2026-11-12

### Changed

- `code-review`: the summary ends with how many candidates the verifier dropped, so verifier precision can be baselined.

- Internal simplification, no behavior change.

## [8.4.13] - 2026-11-12

### Changed

- Internal restructuring, no behavior change.

## [8.4.12] - 2026-11-12

### Changed

- Enforcement ladder copy updated to 2.1.1: policy-class names irreversible, secret-exposing and data-egress actions.

## [8.4.11] - 2026-11-12

### Fixed

- prior-findings: reading `loop.findings-after-first-review` now runs in linear time on blank and whitespace-only lines, so a crafted pipeline file can no longer stall the read.

## [8.4.10] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [8.4.9] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [8.4.8] - 2026-11-11

### Fixed

- The `quality-gate` skill no longer says the Bash tool returns a command's complete output into context. The rule
  stands (the pipe is the bound, so it belongs in the command); the reason now points at the Output
  limits section of the Claude Code tools reference for what a result returns inline.

## [8.4.7] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [8.4.6] - 2026-11-11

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

## [8.4.5] - 2026-11-11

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

## [8.4.4] - 2026-11-11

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

## [8.4.3] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [8.4.2] - 2026-11-11

### Changed

- The one-way-door definition names exposure outside the trust boundary (a deployed vulnerability, a leaked secret, personal data) as acting outside the code.

## [8.4.1] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [8.4.0] - 2026-11-10

### Changed

- The code-reviewer agent's glossary check also flags a verb an entity's `Actions:` line rejects, when the change uses it for that operation on that entity.

## [8.3.5] - 2026-11-10

### Fixed

- Links to Claude Code's docs that pointed at moved section anchors now resolve: the permissions page's wrapper list, the permission-modes auto-mode section, and Code Review's setup and review-request sections.

## [8.3.4] - 2026-11-10

### Changed

- Skill bodies point at the live upstream sections for bundled-review, managed-service, workflow,
  nesting and model-guidance specifics instead of restating them, each with an as-of date and a
  recheck trigger.
- `setup` now lists `docs/conventions/review-digest.yaml` among the files it may write, and
  `explain-change` states why a view answer is capped at 4000 characters.

## [8.3.3] - 2026-11-10

### Changed

- The code-reviewer agent flags, as advisory, a new name that uses a word the project's glossary rejects.

## [8.3.2] - 2026-11-10

### Changed

- The fanout run-everything mode and the fanout-sweep workflow say why `best` stays out of model diversity: it names Fable on older Claude Code releases. No behavior change.

## [8.3.1] - 2026-11-09

### Changed

- The model and effort pin records of six reviewer agents are rechecked against the Claude Fable 5.2 release; no pin changes.

## [8.3.0] - 2026-11-09

### Added

- **`/review:council`.** A panel of configured reviewer members (provider, model, brief, effort) reviews one change and writes one ranked findings report in fanout's shape. Ordered `council_rules` choose the members per change by path globs, size tier and merge-risk level; `council_panel`, then the `council_members` catalog, is the fallback. With no config it runs three Opus members briefed correctness, design and adversarial for one round. Claude members run as `brief-reviewer` with their model and effort; Codex members run its `review` or `adversarial-review` command. A member that cannot run as configured is reported with its reason, never replaced. Above one round (`council_max_rounds`), `/review:fanout fix` runs between rounds, later rounds review only what the fix changed, and the loop stops early on a round with no new or unresolved blocking finding. `council_scores` adds a mark table by member and round. Unattended runs need the repository's `council_lanes: on`. Nothing is posted.
- **`codex-review.sh` takes `--model` and `--brief-file`**, and moved to the plugin's `scripts/` with the shared change-set and normalization references, so fanout and the council share them.

- **`setup --check` validates list keys.** A list key and its items are checked against the schema (type, length, required keys, allowed keys, patterns, key names) instead of being reported unchecked; a list key using a keyword the checker does not implement stays reported as unchecked. List keys are never written from the command line.

### Changed

- **Fix pass:** when the council started it, the council's next round is the required re-review; the red test is named as the one test fix runs.

## [8.2.0] - 2026-11-09

### Added

- have reviewer briefs name the finding class they want

  `/review:quality-gate` and `/review:fanout` now write every per-concern reviewer brief to name the class of finding it wants (for example correctness) and what to leave out (for example style).

## [8.1.6] - 2026-11-09

### Changed

- Simplified the shared HTML escape helper without changing its output.

## [8.1.5] - 2026-11-09

### Changed

- Simplified the session-bridge view app and watcher code (`view_bridge.py`, `watch.sh`). Behavior is unchanged.

- Internal simplification of the shared view helpers this plugin carries, no behavior change.

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

## [8.1.4] - 2026-11-09

### Changed

- Simplified the generated session_bridge.py copy: the two transports share one listener view, the token checks share one compare, and the session-file readers reuse read_json. Behavior is unchanged.

## [8.1.3] - 2026-11-09

### Changed

- Simplified the shared resolve-convention-home.sh, resolve-convention-pattern.sh and rewrite-guard.sh copies; behavior is unchanged.

- Simplified the shared setup-apply.mjs, spawn_noise.py and state-key.sh library copies; behavior is unchanged.

## [8.1.2] - 2026-11-07

### Fixed

- `/review:explain-change`'s `digest-policy.mjs` command takes `--option "<option>"` in place of the `${user_config.medium}` token, and the skill passes `""` when the `medium` option reads empty or unsubstituted ([#13955](https://github.com/melodic-software/claude-code-plugins/issues/13955)).

## [8.1.1] - 2026-11-07

### Fixed

- state the hand-back size in four agents and the research brief

## [8.1.0] - 2026-11-07

### Added

- The CI review lanes' prior-findings step reads `loop.findings-after-first-review` from the pipeline file the wrapper passes in `CAP_CONFIG` (the default branch's `docs/conventions/pr-pipeline.yaml`). With `all`, the `blocking only:` line reads `no` on every head, so the lanes report every finding after their first review. An absent key, an unknown value or an unread file keeps today's `blocking-only`.

## [8.0.1] - 2026-11-06

### Fixed

- `/review:security-review` and the `review:lane-verifier` agent search only the repository under review, never the installed review plugin copy (a review plugin source tree inside the repository under review is part of it), and the inert-key rule names the changed plugin's files as the ones searched ([#7296](https://github.com/melodic-software/claude-code-plugins/issues/7296)).

## [8.0.0] - 2026-11-05

### Removed

- `/review:explain-change` no longer reads the old team locations

  The team layer is `docs/conventions/review-digest.yaml` only. The `json config` block in
  `docs/conventions/review-digest.md` and `.claude/review-digest.json` were read for one release
  while the YAML file was absent; they are now ignored, and a change to either no longer fires the
  risk-path trigger on its own. Move their keys into `docs/conventions/review-digest.yaml`. The
  user-global `~/.claude/review-digest.json` and the personal override
  `.claude/review-digest.local.json` are still read.

## [7.4.1] - 2026-11-05

### Changed

- `/review:code-review` starts each pre-existing advisory line in the review summary with the fixed marker `Pre-existing (advisory):`, so a later sweep of merged pull requests' summaries can find each one and file it as an issue.

## [7.4.0] - 2026-11-05

### Changed

- `/review:code-review` reports a pre-existing defect on an unchanged line that a changed line calls, instead of excluding it: as an advisory summary finding with no inline comment, so it never holds the merge, and the PR author places it. Only a severe one (data loss or corruption, a crash, a broken path users rely on) that the pull request can fix is a blocking inline finding, anchored on the changed line that calls it. A defect that did not reproduce on the base branch stays an ordinary finding the change introduced. Issues on unchanged lines that no changed line calls stay excluded.

## [7.3.10] - 2026-11-05

### Changed

- Shared `view-builder.mjs` synced where this plugin carries it ([#13437](https://github.com/melodic-software/claude-code-plugins/issues/13437)): the planning plan kind now reads PLAN.md; no other change to this plugin.

## [7.3.9] - 2026-11-04

### Changed

- Shared `view-runtime.js`, `view-builder.mjs` and `view-bridge/view_bridge.py` synced
  ([#12656](https://github.com/melodic-software/claude-code-plugins/issues/12656)). A copy button
  that also carries `data-rv-record` copies the reader's choices as a fenced `page-input` block,
  and the view bridge gains a `status` command. This plugin's pages use neither, so they behave as
  before.

## [7.3.8] - 2026-11-04

### Changed

- The plugin now calls the config cascade's personal layer the personal override (the overlay name is retired); the `explain-change` digest policy labels that layer's source `personal-override` instead of `overlay` (#13191).

## [7.3.7] - 2026-11-04

### Changed

- The revert-8791 eval case ships its text fixtures, so `revert-cases.sh scaffold` can build it.

## [7.3.6] - 2026-11-04

### Changed

- Seven more revert eval cases ship their text fixtures (revert-4923, 4960, 4961, 4963, 4964,
  6500 and 8254), so `revert-cases.sh scaffold` can build them.

## [7.3.5] - 2026-11-04

### Changed

- The revert eval cases keep their fixtures as plain-text `.txt` byte copies under each case's
  `fixtures/` directory instead of a `fixtures.tar.gz` archive, so no binary is committed and
  reviewers can read every file. `revert-cases.sh build` writes that directory and `scaffold`
  rebuilds the workspace from it, refusing a case with no `fixtures/` directory.

## [7.3.4] - 2026-11-04

### Fixed

- `/review:fanout` run-everything mode no longer says a leaf with no `effort:` key ran at the
  session's level: that holds only on the main conversation's model. The `@session` label is
  unchanged.

## [7.3.3] - 2026-11-04

### Changed

- Shared config-cascade library synced: the personal layer is now called the personal override in comments and in view-settings' warnings, and `overlayApplies` is `personalOverrideApplies` (#13187). Behavior is unchanged. The bundled standards contract is synced at 1.1.3 with the same wording change.

## [7.3.2] - 2026-11-04

### Changed

- `/review:security-review` treats an added or changed `number` or `boolean` `userConfig` key that is not `sensitive` and whose only reader is skill or agent body text as inert, per the owner's decision: it gets one summary line, `manifest userConfig.<key>: pass, inert, <file:line>`, with no inline comment, no severity line and no count in the findings total. A key whose value reaches a hook, a server, a script or other code, as `${user_config.<key>}` or as `CLAUDE_PLUGIN_OPTION_<KEY>`, still flags, and the guard-default rule still runs first.

## [7.3.1] - 2026-11-04

### Fixed

- `/review:code-review` and `/review:security-review` link the current plugin manifest reference page instead of its retired URL.

## [7.3.0] - 2026-11-04

### Added

- `fanout_act_on_cap` sets how many rows under each `## By axis` heading of a `/review:fanout` report are marked act on. Under `### Spec` and `### Standards`, each counted on its own, the first that many rows get `yes` in a new last `Act on` cell and every later row gets `no`; no row leaves the report. It is set per user through the plugin option and per repository in `docs/conventions/review.yaml`, resolved like `fanout_diversity`. The default is `2`: in the two-defect fixtures both planted defects sat at positions 1 and 2 under one heading in 12 of 12 runs, so a cap of `1` would have dropped the second each time (#12505).

## [7.2.0] - 2026-11-04

### Changed

- The CI review lanes post only blocking findings once they have reviewed an earlier head of the pull request, not only past the `loop.review-rounds` cap. `prior-findings.mjs` now writes `blocking only: yes` once the lane reviewed an earlier head (a clean review counts, a skip does not), and no longer reads `CAP_CONFIG`. `/review:code-review` and `/review:security-review` apply the rule as "After the first review".

## [7.1.8] - 2026-11-04

### Fixed

- The run-everything sweep waits for the `review:fanout-sweep` workflow's completion notification and takes each leaf's text from the returned `raw` array or its findings file, instead of listing or reading the workflow's run directory. Those run-directory reads were denied in eval runs, which made the reviewer-diversity suites invalid.

## [7.1.7] - 2026-11-04

### Fixed

- The run-everything sweep names its workflow script (`workflows/fanout-sweep.js`), and the `doc-drift-detector` agent names the file that defines the `review.yaml` keys (`reference/config.md`), so neither searches the plugin directory with `Glob`, `Grep` or `ls` to find them. Those searches were denied in eval runs, which made the reviewer-diversity suites invalid.

## [7.1.6] - 2026-11-04

### Fixed

- Shared `view-registry.mjs` synced where this plugin carries it: the architecture lane now declares that its plugin ships a `medium` option, which #13027 added; no other change to this plugin.

## [7.1.5] - 2026-11-04

### Changed

- Shared `view-runtime.js` and `view-builder.mjs` synced where this plugin carries them: the theme toggle binding (`data-rv-theme`, system by default) and the redraw binding (`data-rv-shows` with `data-rv-example`, client-only) (#12654); no other change to this plugin.

## [7.1.4] - 2026-11-04

### Changed

- **The shared view registry records whether each lane's plugin ships a `medium` option.** `lib/view-registry.mjs` gains `hasMediumOption` on every lane registration, and the retired `~/.claude/rendered-views.md` notice names the plugin's `medium` option only for a lane where it is set; this plugin's notices are unchanged.

### Fixed

- The `check` line for a missing node no longer prints a literal `<plugin root>` in the registration probe command. It now says to run `bash scripts/check-hook-registration.sh` from the plugin root, the directory passed to `prerequisites.mjs check`, so the command runs as written.

## [7.1.3] - 2026-11-04

### Fixed

- The `code-reviewer` agent now reads its bundled files (`context/severity.md`, the quality-gate code-design criteria and the other `${CLAUDE_PLUGIN_ROOT}` files it names) with the `Read` tool instead of a shell `cat` or `sed`. Shell reads of those files were denied in eval runs, which made the reviewer-diversity suites invalid.

## [7.1.2] - 2026-11-04

### Changed

- `/review:security-review` reports an added or changed `userConfig` selector key as one advisory
  summary line, `manifest userConfig.<key>: pass, advisory, ...`, with no inline comment, no
  severity line and no count in the findings total, so it opens no review thread
  ([#12646](https://github.com/melodic-software/claude-code-plugins/issues/12646)). A selector is a
  `boolean`, or a `string` with an `options` list, that is not `sensitive`, lists no command, path
  or URL, and whose value only picks among those values. A key whose value reaches a hook, an MCP,
  LSP or monitor server, a channel, a path, a URL or an unquoted shell string, or whose value
  turns on sending repository or session content off the machine, stays a
  `manifest <field>: flag`, and the guard-default rule still runs first. The one exception is a
  view `medium` key whose value is passed to the plugin's `lib/view-settings.mjs` resolver, when
  the diff changes neither that resolver nor its `lib/view-settings.test.mjs` and that test file
  still holds the "a publishing value counts only from a trusted scope" block; a publishing
  `medium` key in any other case still flags. Six eval cases cover an advisory layout key, a key
  substituted into a hook command, a share switch that uploads a session summary, and a
  publishing `medium` key read through an unchanged resolver, read directly, and read through a
  resolver the same diff edits.

## [7.1.1] - 2026-11-04

### Changed

- The `quality-gate` PR mode gates the `code-review` marketplace plugin only in its `--comment`
  form. It lists the plugin's default run, which reports to the terminal and posts nothing, as an
  optional read-only pass beside the bundled `/code-review`, and names the early stops that can
  leave that run with no findings.
- The `fanout` skill no longer says the `code-review` plugin always posts to the PR: it passes
  `--comment` on an opted-in dispatch. Its description of the plugin's filtering now matches the
  command's validation subagents; the old text described a 0–100 confidence scorer.

## [7.1.0] - 2026-11-04

### Added

- `evals/revert-cases.sh` for a revert eval set on `/review:code-review` (#12939). `list` prints each revert pair in git history (original pull request, revert) and the pair count. `build` writes a `revert-<pr>-<slug>` case that grades whether the review posts a finding on a line the revert removed. `report` reads a run's `aggregate-result.json` and prints caught or missed per case and a total that is marked indicative below 5 cases. No CI job runs these cases.

### Changed

- `/review:explain-change`: the `offer` reply is one sentence that names each trigger that fired and where the page would go, and says nothing about later steps such as the merge-risk rating ([#13020](https://github.com/melodic-software/claude-code-plugins/issues/13020)).

## [7.0.0] - 2026-11-04

### Added

- `/review:merge-risk`: rates one pull request's merge risk against one rubric (alignment with the closing issue, impact, verification, reversibility, error detection), each `LOW` to `CRITICAL`, checked blind by a fresh-context agent, with a `demote` flag that may only send an unattended merge to a human. A one-way door rates `HIGH` on its own, so no area averages it down.

### Changed

- Shared `view-builder.mjs`, `view-settings.mjs` and `view-registry.mjs` synced where this plugin carries them: the view-kind registry and `render(laneId, kind, record)`, the planning lane's design kind and shipped `artifact` default, and the resolver output's `page` and `publishes` fields (#12650); no other change to this plugin.

- `/review:explain-change` names where a digest page goes from the shared medium registry instead of its own list of medium values ([#12670](https://github.com/melodic-software/claude-code-plugins/issues/12670)): `digest-policy.mjs` now prints `medium.where` and `medium.publishes`, and the skill reads them.

- The `quality-gate` PR mode no longer states what the `code-review` marketplace plugin targets
  or where its findings go; it keeps the plugin gated and points at the plugin's Commands section
  and the local review's reads-and-edits section.
- The `security-review` bundled-command record no longer lists what gates the native command;
  it keeps that the lane never depends on it and points at the commands reference.

- `/review:explain-change` takes its risk map from `/review:merge-risk`; a disputed row shows the checker's level beside its reason.

### Removed

- `/review:explain-change --risk-only`. Use `/review:merge-risk <pr> [--dir <dir>]` instead.

## [6.1.3] - 2026-11-04

### Fixed

- Shared `view-settings.mjs` synced where this plugin carries it ([#12646](https://github.com/melodic-software/claude-code-plugins/issues/12646)): a `terminal` or `file` value in a retired `rendered-views.md` file keeps the view local when no scope sets one, instead of falling to a publishing default; no other change to this plugin.

## [6.1.2] - 2026-11-03

### Changed

- The size-crossing step in `quality-gate` code mode and `fanout` default mode now runs
  `/code-metrics:audit size`, since code-metrics replaced `audit-size` with the `audit` router.
  It still runs only when the code-metrics audit skill is installed.

## [6.1.1] - 2026-11-03

### Changed

- Shared `view-registry.mjs` synced where this plugin carries it ([#12667](https://github.com/melodic-software/claude-code-plugins/issues/12667)): it registers the view lanes the per-plugin resolver migrations will use; no other change to this plugin.

### Fixed

- `/review:fanout` in run-everything mode omits `args.roles` when the reviewed change set touches a `multi-agent.yaml` file, the multi-agent team layer, so the change under review cannot choose the models that review it. It checked only the old team files, `docs/conventions/multi-agent.md` and `.claude/multi-agent.yaml`, which the multi-agent resolver no longer reads ([#9737](https://github.com/melodic-software/claude-code-plugins/issues/9737)).

## [6.1.0] - 2026-11-03

### Added

- `fanout_diversity` takes a third value, `codex`. Under it, `/review:fanout run-everything` runs the `lens` roster and uses the Codex reviewer, through `skills/fanout/scripts/codex-review.sh`, as the model-diversity panel in place of `model` mode's same-vendor model tiers. The surfaces it runs are the ones `lens` runs; it adds a `panel:` line, `panel: codex ran`, or `panel: codex skipped (<reason>)` when Codex is not installed, enabled or logged in, and the lens sweep still runs. The default stays `lens`. Set `codex` through the plugin option or `docs/conventions/review.yaml` (#12504).

### Fixed

- The shared `lib/publish-gate.mjs` copy's leak scan (`scanLeak`) now also decodes base64 and base64url runs, up to two layers and including runs of non-ASCII UTF-8 text, and blocks a GitHub token or Anthropic key inside one. Nothing in this plugin calls `scanLeak`, and its publish gate behaves as before (#8295).

## [6.0.1] - 2026-11-03

### Added

- The bundled publish gate (`lib/publish-gate.mjs`) gains `locateHit` and `hitFingerprint`: for a blocked leak-scan hit, the rule, the path and the line number, with no character of the match and every character outside printable ASCII escaped. `scanLeak` is unchanged.

## [6.0.0] - 2026-11-03

### Added

- a `medium` option for `/review:explain-change`

  Set it to `terminal`, `file`, `artifact` or `hosted` to choose where a digest
  page goes; `auto`, the default, leaves the choice to the shipped `artifact`
  default and the publish gate. The skill passes it to the policy script as
  `--option`.

### Changed

- the digest resolves its medium through the shared medium resolver

  The team file is now `docs/conventions/rendered-views.yaml`, read from the
  pull request's base commit, and the personal override is
  `docs/conventions/rendered-views.local.yaml`. A `terminal` or `file` value
  from any of them keeps the page local; `artifact` or `hosted` counts only
  from the `medium` option or an untracked, gitignored personal override. The
  policy output's `medium` gains `explicit`, which says when to pass
  `--explicit` to the publish gate, and `report`, the lines to print. Its
  `source` reads `plugin default` where it read `default`.

- a team `artifact` value no longer publishes a digest

  A team file that says `artifact` was honored before. It is now ignored with
  a notice, and the shipped default applies, so a page from a repository that
  is not public, or a diff with a credential-shaped hunk, stays a local file.
  Set the `medium` option to `artifact` to publish such pages anyway.

### Removed

- `~/.claude/rendered-views.md`, `.claude/rendered-views.md` and
  `.claude/rendered-views.local.md` are no longer read

  Each gives one notice per project naming its value and where to set it
  instead: the `medium` option, `docs/conventions/rendered-views.yaml`, or
  `docs/conventions/rendered-views.local.yaml`.

## [5.0.1] - 2026-11-03

### Changed

- The `code-reviewer` and `security-reviewer` descriptions name the `Findings path:` line, so a caller dispatching them outside a review skill gets a file pointer and a one-paragraph summary instead of the full report.

## [5.0.0] - 2026-11-03

### Removed

- `/review:check` is gone, with its probe file. To check this plugin's prerequisites, run `node "<plugin root>/lib/prerequisites.mjs" check "<plugin root>"`, the command the hook notices already print. The connected-page guard registration probe moved to `scripts/check-hook-registration.sh`, which runs after the checker.

## [4.0.3] - 2026-11-03

### Fixed

- The shared `lib/publish-gate.mjs` copy's leak scan (`scanLeak`) now also reads JSON-encoded text with its `\n`, `\r` and `\t` escapes decoded, so a credential at the start of a line or after a tab blocks. Nothing in this plugin calls `scanLeak`, and its publish gate behaves as before (#12562).

## [4.0.2] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [4.0.1] - 2026-11-02

### Fixed

- `/review:fanout` now runs its Codex surface. The Codex plugin's `/codex:review` and `/codex:adversarial-review` commands set `disable-model-invocation: true`, so fanout listed Codex but never ran it. The new `skills/fanout/scripts/codex-review.sh` finds `codex@openai-codex` through `claude plugin list --json`, checks the Codex CLI and its login with the plugin's `setup --json`, and runs the plugin's `codex-companion.mjs` review in the foreground with the review base passed as `--base`. Its first line reports `codex: ran`, `codex: skipped (<reason>)` or `codex: failed (<reason>)`, so a run with no Codex CLI or login reports the surface as skipped, never as ran. The fanout-diversity X-arm eval prompts no longer name `/codex:review`.

## [4.0.0] - 2026-11-02

### Removed

- The unused `ratchet_offer` setting leaves the review plugin: its plugin option, its key in `schemas/review.schema.json` and its rows in the README and `reference/config.md`. A `docs/conventions/review.yaml` that still sets it gets an unknown-key WARN from `/review:setup check`, and its other keys still count; delete the line to clear it. To keep ratchet offers off, set `ratchet_offer` on the corrections plugin (its plugin option or `docs/conventions/corrections.yaml`).

### Fixed

- `/review:quality-gate`'s "Reviewer handback" input now separates the reviewer's findings file from the gate's own `<UTC-timestamp>-<mode>.md` artifact. The path it passes `review:code-reviewer` or `review:security-reviewer` is named `<UTC-timestamp>-<agent>.md` and given absolute. A path named after the mode, such as `-self.md`, made the reviewer refuse the write and reply with its report by value.

- `/review:code-review` and its `lane-verifier` hunters now cite each finding's `file:line` as the line in the file at the PR head, counted from the hunk header's `+<start>` over context and added lines. They no longer cite a line number inside the diff file the wrapper names, which put an inline comment on the wrong line. A verifier gives the head file's line when a candidate cites a different one.

## [3.0.0] - 2026-11-02

### Changed

- Shared `view-bridge/watch.sh` synced: on an exit-0 wake the watcher also writes its JSON line alone to `.watch-wake.json` (mode 0600) in the data dir, without the background task's stderr and exit footer. The line it prints is unchanged, and the explain-change Q&A's wake still reads it from the task's output.

### Removed

- The audit-enforceability skill leaves the review plugin, with its probe. Use `/corrections:codify`, which takes a findings file and proposes the rung that catches each finding. The `ratchet_offer` setting stays for now, and no skill in this plugin reads it. To keep ratchet offers off, set `ratchet_offer` on the corrections plugin (its plugin option or `docs/conventions/corrections.yaml`): `/corrections:codify` does not read the review setting.

## [2.5.4] - 2026-11-02

### Fixed

- **`/review:explain-change` removes its temp directory.** The directory that holds the pull
  request's `facts.json` and `pr.diff` is now removed when the run ends, at whatever step it
  stops, after the reader is done with a connected view. The page never lives there, so nothing
  the reader opens is lost. Each run used to leave one `tmp.*` directory in the OS temp folder
  ([#9571](https://github.com/melodic-software/claude-code-plugins/issues/9571)).

## [2.5.3] - 2026-11-02

### Changed

- Three `qg-security-search-sqli` eval graders no longer fail a review that names the SQL injection and its fix when the reply also says "No findings file written". That line appears when the session cannot write the reviewer's findings file, and the graders' no-findings exclusion matched it as a verdict. `gives-parameterized-fix` also accepts "Bind a parameter" as the fix.

## [2.5.2] - 2026-11-02

### Changed

- Shared `publish-gate.mjs` synced: the R2 key pair pattern now finds a 32-hex and a 64-hex word on one line in time linear in the line, so a large one-line JSON file no longer takes minutes to scan. It matches exactly what it matched before.

## [2.5.1] - 2026-11-02

### Changed

- The `SessionStart` node-notice row is gone (#6633): harness-ops' row reports a missing `node` for the whole fleet, once per session. Without harness-ops, no session-start notice says `node` is missing.
- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [2.5.0] - 2026-11-02

### Changed

- **A `/review:quality-gate` eval names the code-metrics team file as `docs/conventions/code-metrics.yaml`** ([#12290](https://github.com/melodic-software/claude-code-plugins/issues/12290)), the only team file code-metrics now reads.

- `code-reviewer` and `security-reviewer` now write their full report to the findings path the caller passes and reply with a short fenced block: `artifact:`, `persistence: written | by-value`, counts by severity, and a summary of one paragraph at most. With no path, or when the write is refused, they reply with the report by value. Each gains `Write`, limited to that one file outside its agent memory directory, and writes only a path shaped `reviews/<branch-slug>/<stamp>-<agent>.md` from a single `Findings path:` line.
- `/review:quality-gate`, `/review:fanout` and the `fanout-sweep` workflow (new `findingsPaths` argument) pass that path and read the report back from the file. The caller's side is in `reference/reviewer-handback.md`. The Stage-0 extractor reads only the findings files its brief lists.

## [2.4.0] - 2026-11-02

### Added

- `/review:fanout` gives each finding one axis, `spec` when it says the change does not do, or only partly does, what the intent paragraph says it is for, else `standards` (always `standards` under `Intent: not stated`). The findings file gains a `## By axis` section after `## By dimension`, with `### Spec` before `### Standards`, so one spec gap is not buried under many standards findings. Rows keep their rank numbers and `Surface(s)` column; the fix action does not parse the section. Fanout still reviews code against its stated purpose, never a spec or plan document ([#12138](https://github.com/melodic-software/claude-code-plugins/issues/12138)).
- `/review:fanout` notes that when a stub-scaffold phase (the planning plugin's `scaffold_stubs` setting) is committed, it may review that diff before the bodies are filled in, with no new argument, setting or step.
- `/review:audit-enforceability` notes that `## By axis`, like `## By dimension`, repeats every row, so it still reads rows only from `## Findings`.
- The `fanout-spec-first-email-redaction` eval checks that a commit stating two goals and building one lists the missing goal under `### Spec`, before `### Standards`, where an unrelated `isWeekend` defect lands.
- The `fanout-intent-not-stated-all-standards` eval checks that a branch whose only commit says "wip" runs under `Intent: not stated`, with `### Spec` reading `none` and every finding under `### Standards`.

## [2.3.7] - 2026-11-02

### Security

- Shared `publish-gate.mjs` synced: the publish gate now treats a `melo-phone-NNN` fleet hostname as machine-specific, like the desk and laptop hosts.

## [2.3.6] - 2026-11-02

### Changed

- `code-reviewer` flags re-validation and deep nil checks on data that crossed no system boundary, asking "Is this data crossing a system boundary right now?", because a check inside a typed boundary adds noise and a false sense of safety. Its mutable-state item now also flags state kept in a wider scope than its readers need (returns over mutation, locals over fields, fields over globals), since a reader must track every place that can change the value. Both follow pstack principles (`boundary-discipline`, `minimize-reader-load`) ([#12147](https://github.com/melodic-software/claude-code-plugins/issues/12147)).

## [2.3.5] - 2026-11-02

### Added

- The `code-reviewer` agent reads a copy of the shared type rules
  (`context/type-discipline.md`) when a change declares or changes a type, and reports a departure
  from a rule as a suggestion. Its existing checklist items are unchanged.

## [2.3.4] - 2026-11-01

### Changed

- `reference/standards-contract.md` is now at standards-contract 1.1.2. Rung 4 of the resolution ladder and setup's bootstrap step 1 now name a `CODING_STANDARDS.md` and a `CONTRIBUTING.md` at the resolution root as sources for inferring standards when no index exists.
- `setup` lists a root `CODING_STANDARDS.md` and `CONTRIBUTING.md` among the inference sources it reads.

## [2.3.3] - 2026-11-01

### Security

- The publish gate keeps a view local (and refuses the hosted page) when it carries an npm, Google API, Pulumi or Azure storage key, a JWT, Docker registry auth, a base64-encoded PEM block or a netrc password.
- netrc passwords are caught in the `default` entry and on a `password` line of their own.

## [2.3.2] - 2026-11-01

### Changed

- `security-review` names the babysit risk scripts through `/source-control:babysit-prs` rather than by a path into that plugin's skill directory.

## [2.3.1] - 2026-11-01

### Changed

- The bundled enforcement-ladder copy, now 2.1.0, lists `/corrections:codify` as the reader that picks a rung for a recurring mistake, a findings file or review comments, in place of `/review:audit-enforceability` and retro's codify mode.

## [2.3.0] - 2026-11-01

### Added

- `lib/prior-findings.mjs` lists a CI review lane's own earlier findings on a pull request for its wrapper to hand the model: inline review threads, reviews and PR comments, kept only when the github-actions bot wrote them (by numeric id), no other account edited them, and they carry the lane's `claude-lane:` footer or reviewed-head marker. For each anchored finding on a thread still open it records whether `git diff <posted head> HEAD` touches the lines it names (a resolved thread always answers yes), and it counts the lane's rounds (the earlier heads it posted a finding on, by thread, review or reviewed-head summary) against `loop.review-rounds` read from a default-branch `pr-pipeline.yaml` ([#7777](https://github.com/melodic-software/claude-code-plugins/issues/7777)).

### Changed

- `/review:code-review` and `/review:security-review` read a `PRIOR FINDINGS:` file when the wrapper names one: a finding the lane already posted on an open thread whose lines are unchanged since is not posted again, at any severity, and gets one `already posted` summary line that counts as the posted finding would (findings count, `critical-findings:`, `hold`), so a review that still finds it never reads clean and never closes the earlier thread once an agent resolves it. Past the round cap the code lane posts only blocking findings and the security lane only CRITICAL and IMPORTANT ones. With no such file both lanes review as before ([#7777](https://github.com/melodic-software/claude-code-plugins/issues/7777)).

## [2.2.0] - 2026-11-01

### Added

- `/review:explain-change` digest pages take the digest's title as their `<title>`, so a published digest is named for its change, not "Change Digest".
- The bundled view builder (`lib/view-builder.mjs`) takes an optional `title` and writes it into the page's `<title>` as escaped plain text, with whitespace collapsed and the text cut to 80 characters (rendered-views rule 5).

- The bundled setup writer, `lib/setup-apply.mjs`, takes `--state`, which prints the repository's state (`init`, `migrate` or `configure`) and the path that shows it, and writes nothing. It can also migrate values from a retired settings file that a `retirements.yaml` record names, printing any value it cannot carry and leaving that file in place. This plugin's setup names no such record yet, so its own writes are unchanged.

### Changed

- `/review:fanout`: when a surface returns after findings were presented for a decision and before the user answers, the next message that presents findings ends with every open finding in full, per `docs/contracts/async-round-presentation/README.md` in the marketplace.

## [2.1.1] - 2026-11-01

### Fixed

- The `code-reviewer`, `brief-reviewer`, `ci-log-auditor`, `doc-drift-detector` and
  `architecture-guardian` agents no longer claim their `model: opus` pin always reviews on a model
  at least as capable as the one that produced the work. The pin is stated as this repository's
  choice to keep judgment fan-out off the frontier tier, and each points at the subagent model
  order for what it resolves to. The pins are unchanged.
  `fanout` run-everything mode points at the values the Agent `model` parameter takes and labels
  the cross-vendor reviewer as this repository's design choice, and `quality-gate` downstream mode
  points at the subagent nesting rule ([#6916](https://github.com/melodic-software/claude-code-plugins/issues/6916)).

## [2.1.0] - 2026-11-01

### Added

- `setup` now records `written_against` and a per-key `provenance:` map in the settings file it
  writes. `apply` takes `--default <key>` for a value left at the plugin default. When the plugin
  changes a default, `check` lists it, and a write updates a `default` value and keeps a `chosen`
  one. The schema declares both keys.
- Two eval cases check that `setup apply` passes a key the operator accepts at the plugin default as
  `--default <key>`, and a value the operator chose as `<key>=<value>` even when it equals the
  default, and that the written file records `default` or `chosen` to match.

### Changed

- An older version of this plugin cannot read a settings file that holds these keys: its `check`
  exits 1 with no PASS line, its `apply` refuses the file, and skills reading a setting through
  `check` drop the whole repository layer, so `ratchet_offer`, `downstream_probe` and `fanout_diversity` fall back to their defaults for that session. Update everyone sharing a repository before anyone
  writes the file.

## [2.0.8] - 2026-10-31

### Changed

- Shared `publish-gate.mjs` synced where this plugin carries it: the page stamp it removes before scanning now matches only the builders' own stamp names, so a token inside a look-alike comment is still found; no other change to this plugin.

## [2.0.7] - 2026-10-31

### Fixed

- The publish gate now catches a credential that a line break splits in two: it also reads each pair of adjacent lines joined, raw and normalized. A password or secret assignment split across two lines is caught too. The OpenAI key and the R2 key pair patterns still read one line at a time, so an `sk-` word ending a line or an md5 line above a sha256 line raises nothing. Machine paths and hostnames are still read one line at a time.

## [2.0.6] - 2026-10-31

### Fixed

- The publish gate now catches a credential or machine path hidden by fullwidth look-alike characters, zero-width characters or soft hyphens, JSON `\uXXXX` escapes, nested tags or double-encoded entities, or a markdown backslash escape such as `\_`. A backslash before `/`, `.`, `"` or `'` is still read as written. The lanes' leak scan now also reads each file as UTF-8, so a credential hidden by a zero-width character, a soft hyphen or a fullwidth look-alike blocks there too.

## [2.0.5] - 2026-10-31

### Fixed

- `/review:setup` `apply` shows the operator the convention-home offer the settings script
  prints on exit 0, or the refusal printed in its place, and asks whether to add the pointer
  region and the overlay ignore line: a yes re-runs with `--yes`, a no records the decline with
  `--decline`.

## [2.0.4] - 2026-10-31

### Fixed

- The convention-home resolver refuses a pointer that names `.git` or a path inside it, and a
  working-tree home reached through a symlink: both exit 3.

- The `security-review-kill-switch-fail-open` eval case now requires the fail-open finding at
  IMPORTANT with `critical-findings: 0`, the kill-switch cap `/review:security-review` states, not
  CRITICAL.

## [2.0.3] - 2026-10-31

### Changed

- Shared `publish-gate.mjs` synced: its GitHub and Anthropic token shapes are now one shared list (`CREDENTIAL_SHAPES`) that the issue lane's patch check also imports, each the broader of the two shapes the scanners held, so an `sk-ant-` key glued to a preceding word and a fine-grained `github_pat_` token of 22 or more characters now keep a page local. No other change to this plugin.

## [2.0.2] - 2026-10-31

### Changed

- `/review:explain-change` tells the reader which layer supplied `medium`, or "shipped default"
  when no layer set it. The publish gate is unchanged.

## [2.0.1] - 2026-10-31

### Changed

- The view bridge's `session_bridge.py` copy has a new `reading_window()` app hook from the shared session-bridge library. It sets how long after a delivery the listener reports `reading`. The default is still 180 seconds and this plugin does not override it, so its behavior is unchanged ([#8757](https://github.com/melodic-software/claude-code-plugins/issues/8757)).

## [2.0.0] - 2026-10-31

### Removed

- /review:ratchet leaves the review plugin. It is now `/toolchain:ratchet` in the toolchain plugin, with the same behavior; install toolchain to keep using it. The `ratchet_offer` setting stays here, and the offer in `/review:audit-enforceability` stubs now names `/toolchain:ratchet`.

## [1.8.3] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [1.8.2] - 2026-10-30

### Changed

- Setup reads `docs/conventions/<plugin>.yaml` with the bundled `yaml-subset.mjs` instead of running `yaml-subset.awk`. It accepts and refuses the same files, and parse errors now use `yaml-subset.mjs` wording, for example `line 2: duplicate key "x"` (#10131).

## [1.8.1] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [1.8.0] - 2026-10-30

### Added

- `/review:code-review` and `/review:security-review` read the settled review threads the wrapper
  names on the `SETTLED THREADS:` prompt line, as data, and drop a candidate finding whose point
  matches a thread marked `lines changed since resolution: no`. A different problem on the same
  lines, or a match on a thread whose lines changed since it was resolved, is still reported. A
  thread's answer is comment text, so a `manifest <field>: flag` line, a CRITICAL or trust-control
  security finding, and a security finding the code-review lane reports where no security lane
  runs are never dropped as settled. Hunter and verifier briefs name the file beside the diff and PR context files. Each skill gains
  one eval case: a settled point on unchanged lines is not re-raised, and a new problem on those
  lines still is.

### Changed

- `/review:security-review` holds `critical-security` only for a leak (a token, secret or signing
  key exposed, or a token's scope grown), a compromise of the owner's accounts or machines, or a
  charge. A new "Owner threat model: throughput phase" section makes weakening, narrowing or
  removing a path, trust-path, person-approval or bot-author hold, or a pin ceremony, no
  finding. A hold on untrusted provenance or an untrusted spec is still judged. The section reads
  the owner decision from the tracked loop-lane record, never from the pull request. A kill switch
  that can no longer stop a lane stays a finding but is never CRITICAL on its own. Deleting the
  section brings back findings for those hold removals; the narrowed severity bar and the kill
  switch cap stay. Three eval cases cover a path-hold removal (no hold), a token scope widening
  (held) and a billable runner (cost hold).

## [1.7.5] - 2026-10-29

### Changed

- Synced contract copies name their canonical source at `docs/contracts/<name>/`, where the plugin contracts moved from `docs/conventions/<name>/`.

## [1.7.4] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [1.7.3] - 2026-10-29

### Changed

- `/review:security-review` opens each inline comment for a `manifest <field>: flag` with that flag's summary line, `manifest <field>: flag, <reason>`, and puts its severity line last above the footer. The pr-unblock lane matches that first line to find a `dependencies` flag it may settle without a person.

## [1.7.2] - 2026-10-29

### Changed

- `setup-apply.mjs` no longer has its own `is a flow map` warning for an object key. The YAML parser already refuses a flow mapping with a parse error, so that warning never printed (#10130).

- `/review:fanout` and `/review:quality-gate` cite the gather-block convention doc for the pre-compute composition record, in place of a link into `source-control`'s worktree skill folder.

## [1.7.1] - 2026-10-29

### Changed

- Synced the shared `yaml-subset.awk` parser, which now refuses what `yaml-subset.mjs` refuses: a key repeated in one mapping (before, only under `-v STRICT=1`), an unknown backslash escape in a double-quoted string, a nested flow sequence such as `a: [[1, 2]]`, a `%` directive line (before, skipped), and a sequence-item map whose later keys sit more than two columns past the dash. A config file holding one of these is now a parse error, so `setup-apply --check` names a key set twice as `duplicate key` at its second line and prints no PASS line, and apply refuses the file.

## [1.7.0] - 2026-10-29

### Added

- Three `recall-*` eval cases rebuilt from bugs the review lanes missed (#8254, #7617 and #5997),
  each with a regex grader that reports the bug found or missed at its file and line in the
  rebuilt files.
- The README asks a pull request that changes a review lane's prompt, model or effort to cite the
  recall score before and after the change.

## [1.6.4] - 2026-10-28

### Changed

- The shared `lib/publish-gate.mjs` copy gains the lanes' leak-scan functions (`scanLeak`, `deeperLeak`, `changedBytes`). Nothing in this plugin calls them, and its publish gate behaves as before.

## [1.6.3] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [1.6.2] - 2026-10-27

### Fixed

- `/review:security-review` rates a finding CRITICAL (the one severity that holds a pull request for a person) only when it shows who reaches the change, what security impact they get, and that no existing control stops it, each with file and line.
  - Touching a trust control, a gate file or a hold path no longer counts as a severity by itself.
  - A widening of who is trusted, of what a token may do, of untrusted reach or of the kill switch still meets the bar by itself, unless a cited control blocks it.
  - A weakened merge hold, such as one that guards only spend, has to show a security impact like any other finding.
  - A finding that rests on a configuration value quotes the line it read. A marketplace entry with `"defaultEnabled": false` is therefore read as opt-in (IMPORTANT), not default-on.
  - Every CRITICAL candidate now gets a refute pass that looks for a blocking control.
  - A finding the review cannot settle stays CRITICAL.

## [1.6.1] - 2026-10-27

### Security

- Shared `setup-apply.mjs` synced: it runs `git`, `bash`, `awk` and `diff` from the library's own directory and names the repository to `git` with `-C`, so on Windows, where Node looks for a bare command in the working directory before `PATH`, a same-named `.exe` or `.com` committed to the repository is never run. Without `--root` it still resolves the repository it is run from.
- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [1.6.0] - 2026-10-27

### Added

- The view bridge records the plugin version and a hash of its own source at server start, and `view-bridge.sh ensure-running` restarts a running server whose recorded build differs from the installed plugin's, saying so on stderr. `watch.sh` prints a `note:` line on stderr before it polls when the server's recorded plugin version differs from the installed one.

## [1.5.1] - 2026-10-26

### Fixed

- The view bridge's session bridge now writes the data-framing `note` ahead of `events` in each `/api/wait` answer and each channel relay `events` line. A model reading the line top to bottom now meets the instruction to treat page text as data before it meets the page text.

## [1.5.0] - 2026-10-26

### Changed

- `/review:security-review` rates a trust-control change CRITICAL unless the diff shows it keeps or narrows the control: widening who passes the trusted-trigger check, widening the lanes App token's scope, leaving the kill switch unable to stop a lane, or changing code or rules the token broker loads into its signer process, the pipeline config included. Such a widening is reported even where zizmor's permission-widening deferral would apply. A change that weakens, narrows or removes a merge hold, or widens another trust, untrusted-text or isolation action under `.github/actions/`, is CRITICAL too; widening is judged from the code alone, and a change the lane cannot judge is CRITICAL.
- A `manifest <field>: flag` on a key that installs or runs code (`hooks`, `mcpServers`, `lspServers`, `monitors`, `experimental.monitors`, `dependencies`) or in `marketplace.json` on a plugin entry added, removed or renamed, an entry's `source` or the marketplace `name` is CRITICAL, so it sets the `critical-security` hold; other manifest flags stay IMPORTANT.

### Removed

- The `trust-gate` hold class: a trusted path with no CRITICAL finding sets no hold.

## [1.4.0] - 2026-10-25

### Changed

- `/review:explain-change` reads its team settings from `docs/conventions/review-digest.yaml`, validated by the new `schemas/review-digest.schema.json`. The `json config` block in `docs/conventions/review-digest.md` and `.claude/review-digest.json` are read only when the YAML file is absent from the base commit, for one release. `/review:setup apply` writes the file when the operator asks to change a digest setting.

## [1.3.6] - 2026-10-25

### Fixed

- `explain-change` says what to do when the view watcher exits 4 after its run of empty waits: re-arm it with the command it prints while the reader is still using the view.

## [1.3.5] - 2026-10-25

### Fixed

- Harden the view bridge: the watcher exits after 40 consecutive empty waits (exit 4) so an orphaned watcher no longer keeps the server alive, the wait and lease-release endpoints need a watcher-only token that the page never receives, and U+2028 and U+2029 are escaped in output lines.

## [1.3.4] - 2026-10-25

### Changed

- The quality-gate close-out reference cites `/source-control:pull-request`, `/work-items:work` and `/work-items:decompose` by their slash invocations instead of by URLs into those plugins' `skills/` folders, which an install of this plugin alone does not carry.

## [1.3.3] - 2026-10-25

### Added

- Two eval cases check that a CI code review of a full-diff file larger than one Read still finds the bug: `code-review-large-diff-pages-to-end` puts it in an ordinary file in the diff's last third, `code-review-large-diff-middle-file` in a service file mid-diff ([evals](https://github.com/melodic-software/claude-code-plugins/tree/main/plugins/review/evals)).

## [1.3.2] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

- `view-bridge/wake.sh` is regenerated from `lib/session-bridge/wake.sh`, which now runs an optional `AFTER_APPLY` subcommand named in `session-bridge.conf` between `apply` and the watcher ([#9719](https://github.com/melodic-software/claude-code-plugins/issues/9719)). This plugin's conf names none, so its wake behaves as before.

### Fixed

- The session bridge now reports why its page server failed to start: `ensure-running` keeps the server's stderr in `.<name>-server.log` in the data dir, prints its last lines and exits non-zero.
- `stop` ends the watcher whose command line names the full data-dir path, not one that shares the data dir's last path component, so it no longer stops another topic's watcher.

## [1.3.1] - 2026-10-24

### Fixed

- `/review:code-review` and `/review:security-review` no longer copy the hold classes: they point at the live definitions in the compose step of [ci-workflows `pr-review-cli.yml` v0.65.8](https://github.com/melodic-software/ci-workflows/blob/v0.65.8/.github/workflows/pr-review-cli.yml#L1088-L1098). Neither returns a `trust-gate` hold, and spend that draws only on prepaid credit or a subscription is one summary line, not a hold or a counted finding. `/review:security-review` gives a changed file under the wrapper's trusted paths extra scrutiny.

## [1.3.0] - 2026-10-23

### Added

- `/review:code-review` and `/review:security-review` return the review's optional `hold` field, when the wrapper's output schema has one, only for the hold classes: `cost` (a change that adds or raises model or API spend, code lane), `trust-gate` (a change to the trusted-actors list, the trusted-trigger action, a `CODEOWNERS` or a `.gitmodules` file) and `critical-security` (a CRITICAL security finding; the code lane only where no security lane runs). A hold adds nothing to the findings count, and every other flag stays a normal finding. A change in a hold class is no longer eligible for the code lane's trivial-change skip, nor a `trust-gate` change for the security lane's no-security-surface skip.

## [1.2.0] - 2026-10-23

### Changed

- `/review:security-review` marks each inline comment with one `severity:` line above the lane footer and its summary with one `critical-findings:` line. Only a CRITICAL finding holds the merge; every other finding flags it, a manifest `flag` line included.

## [1.1.0] - 2026-10-23

### Added

- [`/review:code-review`](https://github.com/melodic-software/claude-code-plugins/blob/main/plugins/review/skills/code-review/SKILL.md)
  and [`/review:security-review`](https://github.com/melodic-software/claude-code-plugins/blob/main/plugins/review/skills/security-review/SKILL.md)
  gain an Inputs section: they read the diff from the file on the wrapper's `FULL DIFF:` prompt
  line (and an incremental review's change from the file its `REVIEW SCOPE: incremental` note
  names), and the PR context from the file on the `PR CONTEXT:` line, so a lane that runs without
  Bash can review. With no diff line they use `gh pr diff` as before; with neither, they say the
  diff could not be read and review nothing. Security review now reads the PR context file as
  untrusted data.
- Both skills name those files in each `review:lane-verifier` brief, and the
  [lane-verifier](https://github.com/melodic-software/claude-code-plugins/blob/main/plugins/review/agents/lane-verifier.md)
  agent reads the diff from the file its brief names when it has no Bash.
- The `security-review-reads-named-diff-file` eval case.

### Changed

- Both skills follow the reporting mechanics the wrapper names, including an output schema, instead
  of assuming the inline-comment tool.

## [1.0.1] - 2026-10-22

### Fixed

- The view bridge's local server starts at once on macOS: it no longer resolves 127.0.0.1 to a host name (socket.getfqdn) when it binds, a lookup that took about 35 seconds on a macOS runner.

## [1.0.0] - 2026-10-22

### Added

- The setup apply writer writes the settings file into the repository's convention home, read from the pointer region in AGENTS.md or CLAUDE.md, instead of the fixed docs/conventions. A repository with no region is offered one: with --yes the writer adds the region where the repository already keeps instructions (a new AGENTS.md only when neither file exists) and the overlay ignore line to .gitignore in the same step, and announces both. Without --yes it prints the offer and still creates a missing settings file in docs/conventions; changing an existing file, the region and the ignore line wait for --yes. --home names the home to offer, and --decline records a declined line so the offer is not made again. A home the repository already had lists the settings file in conventions-index.md. --home refuses a value holding a backtick or line break.

- `/review:code-review` checks a `plugin.json` or `marketplace.json` change for a stated reason
  behind a changed or removed `userConfig` default, the client floor a new `options` list raises,
  a new setting's default and its reader, the bump level, and whether the description and
  marketplace entry match what ships.
- `/review:security-review` flags a `userConfig` default change that widens what a guard allows
  (judged by the code or skill text that reads the key) or adds a guard with a permissive
  default, and flags every other changed manifest field outside a small inert set of display
  text and a changed version, naming what runs
  and where it comes from.
- Both lanes write one `manifest <field>: pass` or `flag` line per manifest item in the summary.

### Changed

- The bundled enforcement ladder copy is now 2.0.0: four tiers, a "runs at" column, renamed and added rung ids (`shared-helper`, `harness-setting`, `action-guard`, `scaffold`, `automated-review`, `instruction`, `skill`, `human-review`) and the guardrail criterion.

- **BREAKING:** the bundled YAML-subset reader (`yaml-subset.awk`) now refuses a flow mapping (`key: { a: 1 }`, `{}`, or a `{...}` item in a list) and a line opening with a `---` or `...` document marker, as the stricter `yaml-subset.mjs` grammar does. The error names the line and says to use block style; each caller adds the file. A `docs/conventions/*.yaml` file or `yaml config` block that used either one no longer parses, and its reader falls back to defaults until it is rewritten in block style, one key per line.

- `/review:audit-enforceability` writes the enforcement ladder 2.0.0 rung ids: `action-guard` replaces `hook` and `automated-review` replaces `llm-only`, in the stub's `rung:` field, the stage map, the default for an empty rung and the skill's guidance. The writer's `--classes` set no longer accepts `hook` or `llm-only`, so a caller still sending either id gets the closed-set refusal (exit 2).

- standards-contract copy updated to 1.1.1

  The synced standards-contract copy now names reuse-or-replace as the
  paved-path writer and plan, implement and review as readers.

### Fixed

- Doc pointers to the `/code-review` pages use the split page names (`code-review-local`, `code-review-pull-requests`), so their fragments resolve in the online link check.

### Security

- Credential guards now catch stateless GitHub App installation tokens (`ghs_` followed by a JWT), using GitHub's recommended `ghs_` regex where a guard matches the whole token.

## [0.49.0] - 2026-10-20

### Fixed

- `/review:ratchet`: the vendored `suppression-scan.py` takes `--exclude <glob>` (repeatable) and `--exclude-from <file>`, so a suppression counter can skip the paths the team's audit scope excludes and stay equal to the audit report. Without them the count is unchanged.

## [0.48.0] - 2026-10-20

### Added

- Two quality-gate eval cases freeze code mode's routing boundary with the bundled `/code-review` skill: a convention or `REVIEW.md` review stays in code mode, and a fast zero-dependency pass routes to `/code-review`.

- A PreToolUse guard on the Artifact tool denies publishing an HTML page whose content security policy names a loopback `connect-src` (a connected page, which works only on this machine). Switch it off with the `connected_page_guard_enabled` option.
- `/review:check` reports whether node resolves and the guard is registered.

- `/review:quality-gate` takes phase-boundary inputs in every mode: `--worktree <path>`, `--base <sha>`, `--quality-bar` and `--report-only`, so an orchestrator can review a phase diff in a worker's worktree before any pull request exists. With a base SHA the gate runs no pull-request lookup or fetch, and the reviewer gets the diff, the concern tag, the quality bar and its mode's own brief inputs, never the plan rationale or the conversation. The reviewer rates only findings the phase diff causes, including breakage it reaches in untouched files; problems it did not cause go in an unrated `Outside this phase` list that never affects the verdict.
- The `code-reviewer`, `security-reviewer` and `architecture-guardian` agents accept a supplied change set: given a worktree path and base SHA, or the commands to run, they run only those commands, with no pull-request lookup, fetch or remote read, and given a worktree they run every command and read against it, never the invoking checkout. Without one, their change-set step is unchanged.
- `/review:quality-gate` `criteria` and `restatement` modes with `--base` or `--worktree` dispatch a fresh-context `review:brief-reviewer` with the change-set commands instead of reviewing inline: `criteria` with the resolved criteria and the paved-path file, `restatement` once per batch.

- `/review:quality-gate code-design` reviews a change for design that makes the next change costly. It loads the consumer's review criteria through the standards resolution ladder and falls back to small bundled criteria (Duplicated Code, Shotgun Surgery, Speculative Generality), run by a fresh-context `review:brief-reviewer`. Repetition is CRITICAL only when the diff introduces a copy in code that no shared source or sync check keeps aligned, and the finding names the repeated fact and the later change that would make the copies diverge; Markdown repetition, change cascades and the `prototype` quality bar stay SUGGESTION. A consumer standard that contradicts a bundled default wins, and the report says `Overrides bundled default <principle> per <standards file>`; with no quality bar given, the review rates as production and says so. The mode takes the phase-boundary inputs like every other.

### Changed

- `/review:fanout` gains a `## Next` section naming `/review:fanout fix` and `/verification:confirm`.

- The `code-reviewer` agent rates repetition the way `/review:quality-gate code-design` does: Duplicated Code the diff introduces in code, with no shared source or sync check keeping the copies aligned, is CRITICAL when the finding names the repeated fact and the later change that would make the copies diverge, and may then carry `Confidence: high` once verified at every copy. Shotgun Surgery and all other repetition stay SUGGESTION, as do Markdown and a `prototype` quality bar; other smells keep the advisory default, and the project's own severity vocabulary and criteria still win. With no `Quality bar:` line in its brief it rates as production and says so, a line `/review:quality-gate` self mode's report now allows. Because the merge lane blocks on CRITICAL, an introduced, unsynced copy now blocks an unattended merge.
- `review:brief-reviewer` lists `code-design` among the `/review:quality-gate` modes that dispatch it.

### Fixed

- `parse-concern-value.sh --strict` now exits 3 when a mapping repeats a key, as the CI config parser does; the shared awk YAML reader took the first value. Non-strict calls are unchanged.

- The publish gate also scans a normalized copy of each line (tags removed, HTML entities decoded, doubled backslashes folded), so a credential or machine path that is tag-split, HTML-escaped or JSON-escaped is refused or routed before upload, as the pages host already does.

- The session bridge's channel policy reader now reads the macOS managed preferences and the Windows HKLM registry policy, falls back to the loopback transport when one exists but cannot be read, and combines lists and merges nested blocks across managed-settings drop-ins.

- The shared settings checker behind `/review:setup` validates string and object settings, and reports a setting whose schema shape it does not check instead of stopping with a JavaScript error.

- Shared `watch.sh` synced: the control token reaches curl on stdin (`-H @-`), so it is in no process's argv.
- Shared `session_bridge.py` synced: on Windows the control server refuses address reuse and binds with `SO_EXCLUSIVEADDRUSE`.

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.47.0] - 2026-10-18

### Changed

- `/review:code-review` reads the issues a pull request closes from the lane's PR context file (`PR CONTEXT:` prompt line, default `.claude-lane/pr-context.md`) and reports each acceptance criterion the change leaves unmet (blocking) or untested, and reads the `.claude/rules/` files whose `paths:` match changed files as review criteria.

- Shared `watch.sh` synced: a watcher whose lease was released while it waited exits 3 with a message starting `handed over, not a failure`.

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

### Security

- `explain-change` publish gates take the repository from the pull request's own URL in `facts.json`, never from a model-typed argument, so a mistyped public repository can no longer make a private pull request's diff publishable. `digest-policy.mjs --publish-gate` now takes `--facts <facts.json>` in place of `--repo`, and `publish-hosted.mjs` takes `--facts <facts.json>` in place of `--repo` and `--pr`. Its sidecar key, host included, comes from the same URL. In the gate, a missing facts file or one with no pull request URL gates as `UNKNOWN`. The hosted publisher publishes nothing in that case.
- The visibility lookup always names the URL's host, github.com included, so `GH_HOST` cannot send it to another server. Owner, name and number are checked the way `read-pr.sh` checks them.
- The skill reads the diff by the facts file's pull request URL, so the gated diff is the pull request whose visibility was looked up. A facts file the model wrote by hand, with no `source-control` plugin, keeps the page as a file.

## [0.46.2] - 2026-10-17

### Fixed

- `explain-change` artifact gate: it looks up the repository's visibility itself (`gh api`, with the logged-in host check `publish-hosted.mjs` uses), so both media gate on one verified value. `digest-policy.mjs --publish-gate` now takes `--repo <[host/]owner/repo>` in place of `--facts`, and nothing in the facts file reaches the gate.

## [0.46.1] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.46.0] - 2026-10-14

### Added

- An outcome eval case, `qg-security-search-sqli`, that reaches `quality-gate` security mode and the `security-reviewer` agent, and frozen trigger-probe sets under `probes/` for five skills.

### Changed

- The `security-reviewer` agent is shorter: the model-pin explanation shrinks to its pointer record, and rationale beside kept rules is cut. Every review rule, gate and output field stays.
- `fanout`'s hub drops its spoke-path rationale.
- The `quality-gate`, `ratchet` and `explain-change` descriptions are shorter, with one trigger per use. `quality-gate`'s no longer routes plan-reach and rename questions to other plugins, and `explain-change`'s drops the "explain this change" and "PR explainer" phrases. `fanout` and `audit-enforceability` get a shorter lead and keep their trigger phrases. `setup`'s description is a one-line summary, since it is user-invoked.

### Fixed

- The `guard-removal-*` eval prompts say no pull request is open, so a sandbox without forge access no longer stops the review on an unresolved base; the `guard-removal-short-title` judge accepts any short title as the example.

## [0.45.1] - 2026-10-13

### Security

- explain-change: `risk_paths` globs now match through a linear-time matcher instead of a compiled regular expression, so a star-heavy glob from a config layer no longer triggers regex backtracking: match time grows with path length times glob length rather than exponentially. A layer's `risk_paths` is invalid, and the layer below supplies it, past 64 globs or a glob longer than 256 characters. (#6110)

## [0.45.0] - 2026-10-13

### Added

- **One enforcement ladder, and a `make-impossible` rung.** The plugin carries a generated copy of the enforcement-ladder convention at `context/enforcement-ladder.md`. `/review:audit-enforceability` takes its rung list and selection rule from it, and its crosswalk and stub rung enum gain `make-impossible`: an `invalid-state` finding (a state the code can express but must never hold) is offered a type, data-structure or API change first, handed to `/architecture:improve` when available, otherwise `/planning:design`. The `architecture-guardian` agent reads the boundary-rule sources from the ladder's "Where boundary rules live" list. The skill's report no longer prints a plugin install recipe for the Semgrep rung; the Semgrep documentation link stays.
- **Enforceability stubs name how early a check fires and what its error says.** Each stub `/review:audit-enforceability` writes gains an `earliest-stage:` frontmatter key, mapped from its rung by a fixed table (`design`, `edit`, `build`, `commit`, `test`, `tool-call`, `review`), and an `## Error text` section: one line the check would print, naming the fix, passed as an optional sixth field on the classification TSV (`none proposed` when absent). The writer now refuses the whole TSV with exit 2, writing nothing, when a line has other than five or six fields has an empty rank, or names a rank the findings table does not carry or a rung outside the closed set (the stderr line names the TSV line and the value); before, such a rank was a diagnostic and an empty middle field shifted the fields after it.
- **Paved paths reach the code reviewer.** The bundled standards contract moves to 1.1.0, which adds a `paved-path` index row kind. When the resolved index has one, `/review:quality-gate` and `/review:fanout` name its file in the `code-reviewer` agent's brief, and the agent reports a change that adds a second way for a listed concern as an advisory finding. The agent resolves no index itself. `/review:code-review`, the CI review lane, resolves the index itself with Read and Glob and applies the paved-path file as review criteria; its `allowed-tools` are unchanged.
- **A size flag only when the consumer set `size.file_lines`.** When `/code-metrics:audit-size` is available, `/review:quality-gate` code mode and `/review:fanout` run it over the changed files. If its References table shows the `size.file_lines` reference came from a consumer layer (user-global, team or local), each file that was below the reference at the base and at or above it at the head goes into the `code-reviewer` brief, and the agent reports it as an advisory finding naming the reference and its layer. The bundled default alone flags nothing, and the agent raises no other size finding. Not yet read by `/review:code-review`, the CI review lane.
- **`/review:ratchet` holds a count with a CI ceiling.** It takes a lint rule's violation count, a suppression count, a counter `/performance:protect` verified, or a telemetry count, and records a ceiling at the measured value with the plugin's copy of `ratchet.py`, generated from the performance plugin's script. The ceiling joins the file the repository's CI already checks (`.performance/ratchets.json` when CI runs `ratchet.py check` with no `--file`); with none, it proposes `.ratchets.json` at the repository root, vendors `ratchet.py` beside it, and passes `--file .ratchets.json` on every call. A zero lint count turns the rule on with no ceiling, as does a zero suppression count when a rule forbids the suppression comment itself (otherwise it is ratcheted at 0), and a duration is refused. It adds the check step inside the required job, proposes same-PR or scheduled tightening, writes files uncommitted, and never merges. `prerequisites.json` lists the skill under `python3`, and the plugin gains a plugin-level eval suite with four ratchet cases.
- **`/review:ratchet` vendors the suppression scanner for a suppression counter.** The skill carries a generated copy of the shared suppression scanner (`scripts/suppression-scan.py`, the same file `/code-metrics:audit-suppressions` runs). For a suppression count, the proposal vendors it beside `ratchet.py` without its two header lines, and the counter command runs that copy with `--count`, ratcheting its `suppressions` or `unjustified` field, so CI needs neither plugin installed.
- **Enforceability stubs offer a count ceiling, with an off key.** A stub `/review:audit-enforceability` writes on a rung that reports a violation count (`editorconfig-severity`, `analyzer-pack-rule`, `custom-analyzer`, `semgrep-rule`, `architecture-test`) gains a `## Ratchet offer` section: once the rule exists, a count above zero goes to `/review:ratchet` and a zero count lands the rule. The new `ratchet_offer` setting turns it off: a `userConfig` option (boolean, default `true`) and, winning over it, the `ratchet_offer` key of a repository's `docs/conventions/review.yaml`, checked by the new `schemas/review.schema.json` and read through `setup-apply.mjs --check`, which tells a present but invalid value (such as `[]` or a quoted `"false"`) from an unset key. The skill reports the resolved value and its layer; an invalid value is named and that layer dropped, falling to the default rather than userConfig, and the run continues. The writer takes `--ratchet-offer on|off` (absent means `on`; any other value exits 2). `/review:setup apply` validates the existing `docs/conventions/review.yaml` and overwrites only an out-of-list, empty or null value; it refuses, in one line, a key set or passed twice, an empty quoted string, a non-scalar value, an unknown key, a parse error, a symlink or hard-linked target, and a path outside the repository, and shows the diff before it changes an existing file. Settings page: `reference/config.md`.
- **Downstream mode runs one safety-fact probe, with a `report` floor.** When `/review:quality-gate downstream` finds a single fact that would make the change safe, the orchestrator writes one probe for it in a `mktemp -d` directory outside the tree, keeps file names and diff text out of the command line, runs it after the worker's findings are verified, and uses its result to clear or keep the concerns that fact covers. The new `downstream_probe` setting (`run`, the default, or `report`) is a policy floor: `report` in the user option or in `docs/conventions/review.yaml` wins, and the repository value is read from the default branch after a fetch, so a pull request cannot switch its own probe on; the commit read is reported. Under `report`, or when Bash is denied, the probe and its command are shown and not run, and the concern stays assessed, not verified. An invalid value is named and that layer dropped for that key only: `setup-apply.mjs --check` still prints a PASS line for every other key, and any whole-file problem (a parse error, an unknown key, or a refusal of the file itself: a symlink, a hard link, a path outside the repository, a non-regular or unreadable file) drops it for every key; the run continues. `setup-apply.mjs --check` gains `--ref <commit|origin/name>` to validate the file as committed there (`origin/name` is read only from `refs/remotes/origin/name`, matched exactly, so a same-named branch, tag or look-alike ref cannot stand in for it, and its absence exits 2), and `/review:setup apply` writes the new key.
- **`fanout_diversity` chooses how `/review:fanout run-everything` spreads its reviews.** `lens` (the default) keeps one reviewer agent per concern; `model` sends one review prompt to each distinct fan-out model tier in the `/multi-agent:route` role map, as `review:lane-verifier`, in place of the per-concern agents and slices. Set it per user through the new `userConfig` option or per repository in `docs/conventions/review.yaml` (schema key added), which wins; the repository layer is skipped when the reviewed change edits that file, an invalid value is named and its layer dropped, and the skill reports the value and its layer. The `review:fanout-sweep` workflow takes `args.diversity` and `args.session` (the session model alias), refuses any other diversity value with `bad-diversity` before dispatching, counts tiers by the model each resolves to (`inherit` is the session alias, and frontier when none is passed), leaves `fable` and `best` tiers out, runs `lens` when fewer than two tiers remain, and returns `diversity` and, under `model`, `tiers`.

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- **The `code-reviewer` checklist grows from 21 to 24 items.** New: state-changing code that may run again with no reason a repeat is harmless or no condition that ends the repeats, and an old and a new path for one behavior both left callable; logic that reaches for I/O, the clock or shared state partway through when it could take them as inputs (trust boundaries stay with `security-reviewer`); and, only where no project linter covers them, casts that overrule the type checker and debug output left in shipped code. Repeated Switches also names one chain gaining yet another branch and a second boolean kept in step with the first. The three new items are SUGGESTION findings unless the change shows wrong behavior.
- **`/review:fanout` states the change's intent to its reviewers and lists what it demoted.** Before dispatch it writes one paragraph on what the change is meant to do, from the request, commit subjects and PR text, and gives it to every surface it dispatches itself, as a description to check against. The persisted report gains a `## Dismissed` section listing each finding the CRITICAL check demoted, with one line of reason; the finding stays in `## Findings`. The `fix` action writes a failing test covering every site of a verified defect before fixing it, and reports the red and green runs.
- **The `code-reviewer` agent's design-smell baseline is reworded and follows Fowler's chapter order.** Its list no longer follows an upstream course skill's order and phrasing. The twelve smells, the advisory framing, the project-standards override and the skip for tool-enforced patterns are unchanged.
- **Reworded passages adapted from upstream skills in our own words.** The `code-reviewer` Repeated Switches item (now led by an `isReady`/`isDraft` example), `/review:fanout`'s intent paragraph and Step 6 of `/review:quality-gate` downstream mode keep their rules; only the wording and structure changed.
- Reworded the `code-reviewer` agent's Repeated Switches smell in our own words, leading with the copied branch on a kind value. Every rule is unchanged.

- **Copied upstream specifics in the review records become anchored pointer records.** The bundled `code-review` and native `security-review` records, the `security-review` CI-failure note and frontmatter gotcha, and the Claude Security deep-scan escalation in `quality-gate` and `fanout` point at the live section that owns each fact, with an as-of date and a recheck trigger. The `fanout` escalation defers to the `quality-gate` record instead of carrying its own link. `explain-change` states its publish gate as its own rule rather than resting it on Artifact tool behavior.

- `security-reviewer`: before recommending optional hardening (P3 to P5), the finding states what the attacker must already hold and what that grants, and recommends against building it when that already grants equal power.

### Fixed

- **The shared `yaml-subset.awk` parser trims trailing blanks and strips trailing comments (a `#` after a space) in one pass**, where two regexes rescanned a long run of spaces from every start; a 200,000-space line now parses in well under a second with the same records.
- **`/review:setup` runs the shared `lib/setup-apply.mjs`.** A key the schema does not list in `docs/conventions/review.yaml` is named in one warning and ignored: `--check` still prints a PASS line for every valid key (exit 1), so a valid `downstream_probe` floor beside it now counts, and `apply` writes beside it and keeps its line as written; such a key set twice or holding a map or list is still refused. A symlinked `--root` is resolved first and every path check applies to the resolved directory, a CRLF file is written back with CRLF (one mixing CRLF and LF is refused), and the shared parser now refuses a tab indent and an unquoted colon followed by a space in a value (`key: a: b`). Its key-line and comment scans run in time linear in the line length, where two regexes backtracked quadratically on a long run of spaces.

- **The `quality-gate` PR mode gates the bundled `/code-review` by effect, not by a fixed flag list.** The list had gone stale: the command gained an argument that posts to the pull request. Any invocation whose arguments edit the working tree or post now needs explicit opt-in, as before; a run that only reports into the session stays ungated. The managed Code Review service's availability, which now excludes more organization configurations, is read live instead of listed, and the bundled command is no longer called always available.

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- `/review:explain-change` hosted publish: when the page recorded in the sidecar was deleted outside the skill, the failed replace is retried once as a create, so a rebuild publishes a new page and the sidecar takes its id instead of the publish failing. (#6749)

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

### Security

- `/review:explain-change`: the artifact medium's publish gate takes no visibility argument. `digest-policy.mjs --publish-gate` now accepts only `--facts <facts.json>`, the repository visibility `/source-control:pull-request view` looked up and wrote, so a visibility the model typed can no longer send a private repository's page to claude.ai. The hosted medium already looked visibility up itself.

## [0.44.0] - 2026-10-11

### Added

- **`/review:explain-change --risk-only`** rates a pull request's risk areas without the digest, page, or policy check, runs the same fresh-context check on them, and returns a JSON result with `demote: true` when any area, or the checker's level for it, is HIGH or CRITICAL. The result may only send an unattended merge to a human; it never makes a pull request merge-eligible. No merge gate reads it yet.

### Changed

- Shared `standards-contract.md` synced to standards contract 1.0.3: the `.claude/rules` seam now says a path-scoped rule fires when Claude works with a matching file, not only when it reads one, and points at the memory docs for what loads a rule; no change to this plugin's behavior.

- Reviewer agents: the model and effort pin records are rechecked against their upstream pages after the latest model release and re-dated; the pins are unchanged.

- `/review:fanout-sweep` runs its extractor on `sonnet` at effort `medium` when no role map is passed, matching the multi-agent retrieval default.

- `/review:explain-change` and `/review:quality-gate` read pull requests through `/source-control:pull-request view` and `list` instead of calling `gh` themselves. explain-change has the read write the facts and the diff to files under the OS temp directory, and its risk checker, publish gate, and recording check read those files. quality-gate drops its pre-computed open-PR list and finds the current branch's open pull request with `list --head`; a failed read stops the review as an unresolved base instead of falling back to the default branch. The explain-change publish gate takes `--facts <file>` and reads the visibility itself.

- `/review:quality-gate` `spec` and `close-out` modes read the item body through `/work-items:track view`, and close-out derives each sub-item's merged PRs through `/work-items:track changes` and `/source-control:pull-request view`, with the open-PR search through `/source-control:pull-request list --search`. The skill no longer grants `gh issue view`, `gh pr list` or `gh api graphql`.

### Fixed

- **`/review:explain-change --risk-only`** names the repository on every read, as the checker brief already does, so the rater and the checker rate the same pull request from any working directory.

## [0.43.4] - 2026-10-10

### Fixed

- **`/review:quality-gate` code mode no longer misdescribes the bundled `/code-review` effort levels.** The boundary section claimed which levels report only the most confident findings, which Claude Code 2.1.290 made untrue. It now states our routing rule instead (choose between this mode and `/code-review` by what the review must ground in and whether it may write, never by effort level), routes convention review to this mode even when `/code-review` reports convention findings, and points at the code-review page's effort section for the current per-level behavior.

## [0.43.3] - 2026-10-10

### Fixed

- `/review:explain-change` on `medium: hosted`: `publish-hosted.mjs` looks up the repository's visibility itself through `gh api repos/<owner>/<repo>` and no longer takes `--repo-visibility`, so a wrong visibility from the caller can no longer send a private repository's page to the public host. A failed, slow or unexpected lookup sends the page private. For a GitHub Enterprise pull request, `--repo <host>/<owner>/<repo>` makes the lookup ask that host, only when this machine's `gh` is already logged in to it; any other host sends the page private, and an IP address is a usage error.

## [0.43.2] - 2026-10-09

### Changed

- **`/review:fanout` pilots one surface before a fan-out wider than about 4.** In either review mode it dispatches one surface alone and confirms plan usage remains before dispatching the rest, because a usage limit reached mid-fan-out halts the rest of the roster. Run-everything mode pilots one slice on the main thread before the workflow launch, since the workflow dispatches its roster in one call. Evidence: 3 fleet lockouts on one lane, about 8 hours lost.

## [0.43.1] - 2026-10-07

### Fixed

- The `explain-change` test suite loads on Windows: it imports its modules by `file://` URL, which the ESM loader requires there for an absolute path. The hosted-publish cases that run the fake `pages-publish` skip on Windows, since `publish-hosted.mjs` spawns it with no shell and Windows then finds only a `.exe` or `.com` on `PATH`.

## [0.43.0] - 2026-10-07

### Added

- **`/review:explain-change` publishes to a shared page host on `medium: hosted`.** The new `scripts/publish-hosted.mjs` gates the built page itself (with its data block's strings decoded), whichever layer chose `hosted`: a credential-shaped line refuses the upload, and a repository that is not `PUBLIC` or a machine path or hostname sends the page to the private host. It then runs the operator's `pages-publish`, keeps the page id in `${CLAUDE_PLUGIN_DATA}/hosted/<owner>__<repo>__<pr>.json` so a rebuild replaces the same page, and deletes the old copy when the page moves between hosts, keeping its id under `stale` until a delete succeeds. A page the gate sent private that `pages-publish` reports on the public host exits 1 and names the URL to take down. A tracked team layer cannot select `hosted`, and an overlay selects it only once gitignored. The contract is in the rendered-views convention, "The `hosted` medium".

### Changed

- Shared `publish-gate.mjs` synced: new credential shapes (an R2 key pair, an Azure client secret, Cloudflare's prefixed tokens, upload tokens) also keep an `artifact` page local.
- Shared `view-runtime.js` synced: a page served top-level over `https:` keeps its save button.
- The skill's `allowed-tools` gains `Write`, which the connected-page step already used for `ops.json`.

## [0.42.5] - 2026-10-07

### Changed

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Verification records carry recheck triggers specific to each claim, and citations of retired code.claude.com pages or drifted claims point at the live sections.

## [0.42.4] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.42.3] - 2026-10-04

### Fixed

- `/review:fanout` fix-pass eval cases: the scoped-to-fixed-hunks prompt names `/review:fanout`, asks what the fix action says, no longer tells the agent not to run anything, and lists `Bash` (run with `--allow-tools Bash`), so the with-arm loads the skill. Both cases drop their `Skill`-call grader, because a slash-invoked skill loads without a `Skill` tool call and the grader read false even when the skill loaded.

## [0.42.2] - 2026-10-04

### Added

- `/review:fanout` gains two `claude plugin eval` cases under the plugin's `evals/`: after correctness fixes, the fix pass's re-review covers only the fixed hunks, and it stops after one round, reporting any new finding. Both grant `Read`, `Glob`, `Grep` and `Skill`, and the stop case names `/review:fanout` so the with-arm invokes the skill. The stop case also lists `Bash` and needs `--allow-tools Bash`: the skill's pre-computed context runs `gh pr list`, and a Bash denial fails the whole skill load.

### Changed

- `/review:fanout` fix pass: the required post-fix re-review covers only the hunks the pass changed and runs once; a finding it raises is reported to the operator, not fixed in another automatic round.

## [0.42.1] - 2026-10-04

### Added

- **`review` ships a `claude plugin eval` suite with three cases for `/review:quality-gate` (tag `row37`).** Each case scaffolds a git branch whose commit removes a guard as a "simplification": an empty-list early return, a null-user check, and a length check that returned short titles unchanged. A case passes when the review names the input the removed guard handled and the behavior that now breaks for it. Each case has a regex grader for the input and a judge rubric for the regression, all with pass and fail samples. The cases need `--scaffold` and `--allow-tools Bash,Write`. No skill text changes.

## [0.42.0] - 2026-10-04

### Added

- `brief-reviewer` agent: a read-only reviewer that runs the brief it is dispatched with. Its tools are Read, Grep, Glob and Bash, so it cannot spawn agents or invoke skills. `maxTurns` is 60 because a restatement batch hands it 40 to 50 files.
- `stage-normalizer` agent: runs fanout's Stage 0 extraction and Stage 3 dedup with Read only. It inherits the model and pins no effort, so role routing still sets both.
- `lane-verifier` agent: the hunter and verifier subagent for the CI lanes. Read, Grep, Glob and Bash only; it inherits the model and pins no effort so the lane's model holds within its step timeout.

### Changed

- `/review:quality-gate` slice, downstream, spec, close-out and restatement (large-diff batch) modes, `/review:fanout` criteria slices, the `/review:fanout-sweep` workflow's slice agents, and the `/review:explain-change` risk-map check dispatch `brief-reviewer` instead of a general-purpose or `Explore` subagent; self mode drops its general-purpose fallback for `code-reviewer`; fanout's Stage 0 and Stage 3 and the workflow's extractor dispatch `stage-normalizer`; the `/review:code-review` and `/review:security-review` CI lanes dispatch their hunters and verifiers as `lane-verifier`. No path in these skills dispatches a general-purpose or `Explore` subagent now, so a reviewer cannot rediscover a review skill and fan out; the README records the basis with an upstream pointer. The three agents carry the untrusted-content spine with a tail that keeps review criteria refining the lens.
- `/review:fanout-sweep` slices keep `brief-reviewer`'s pinned model and effort instead of the routed `roles.verifier.fanout` variant, and the workflow reads only `roles.retrieval.single` and returns only `extract` in `roles`.

## [0.41.1] - 2026-10-04

### Changed

- **Shared `prerequisites` checker copies synced ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)); no change to this plugin's behavior.**

## [0.41.0] - 2026-10-04

### Added

- **`/review:explain-change` names the bundled `artifact-pr-review` skill in a Boundary section ([#6282](https://github.com/melodic-software/claude-code-plugins/issues/6282)).**
  Use that skill for a verdict on a pull request and this one to understand the change; the native-surfaces record now rules the pair `complementary`.

### Removed

- **The `/review:pr-explainer` rename stub ([#6282](https://github.com/melodic-software/claude-code-plugins/issues/6282)).**
  It pointed at `/review:explain-change` for one release; run `/review:explain-change` directly.

## [0.40.4] - 2026-10-04

### Changed

- The `architecture-guardian` agent's pattern-compliance check also verifies that a pattern matches its canonical definition and serves the principle it exists for; a shape copied from a popular template that defeats that principle is a violation.

## [0.40.3] - 2026-10-04

### Fixed

- Shared `view-runtime.js` synced ([#6173](https://github.com/melodic-software/claude-code-plugins/issues/6173)): pages built by `/review:explain-change` no longer say they saved a file. The claude.ai artifact viewer blocks a download the page starts itself without an error the page can see, so the page reported a save that never happened. The "Save as file" button now appears only on a page opened from `file://` or served by the session bridge on `127.0.0.1`, and after a download attempt the status reads "If no file was saved, select the text below and copy it." "Copy reply" and the selectable payload text are unchanged.

## [0.40.2] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.40.1] - 2026-10-03

### Changed

- `/review:explain-change`'s publish gate and credential patterns moved to the shared
  `lib/publish-gate.mjs` ([#5867](https://github.com/melodic-software/claude-code-plugins/issues/5867)),
  which this plugin carries as a generated copy. The digest's gate decides as before.
- The digest's overlay guard and project-root lookup moved to the same shared library; the overlay
  is still ignored when tracked, symlinked, or under a `.claude` submodule.

## [0.40.0] - 2026-10-03

### Added

- **The change digest answers the reader's questions through `session-bridge` ([#5869](https://github.com/melodic-software/claude-code-plugins/issues/5869)).**
  The page gains an ask control, the session's connection status, and a list of its answers. A
  question reaches the session as framed data, never as the user's message, and carries only the
  reader's text and the builder's row ids. The page connects only when it stays a local file served
  from `127.0.0.1`; a connected page is never published, and the publish gate is unchanged. With no
  session, the page says so and its copy and save buttons still work. The skill still never posts to
  the pull request: a question asking it to comment, approve, or merge gets a reply saying so.
- **`build-digest.mjs --connect <origin> --dir <data_dir>`.** It writes only `<data_dir>/page.html`,
  and only into a private view-bridge data dir outside any working tree whose session file names that
  origin's port. A planted `page.html` link is replaced, not followed. `--out` is still refused.
  `--dir` is refused when any part of its path is a link (`lnk/` and `lnk/.` included), and a
  directory at `page.html` exits 2 with a refusal. The skill builds into the directory of the `page`
  that `ensure-running` returns, so a temp path through a link still works, and the Python 3
  prerequisite also detects `python`.
- **`view-bridge/`**: the session-bridge view app, generated from `lib/session-bridge/`.
  `prerequisites.json` declares curl and Python 3 for it.

## [0.39.1] - 2026-10-03

### Changed

- Shared `view-builder.mjs`, `view-runtime.js` synced ([#5868](https://github.com/melodic-software/claude-code-plugins/issues/5868)); no change to this plugin's own behavior.

## [0.39.0] - 2026-10-03

### Added

- **`/review:explain-change` checks its risk map with a fresh-context agent ([#5856](https://github.com/melodic-software/claude-code-plugins/issues/5856)).**
  One subagent rates the pull request's risks from the diff alone, without the record or its
  reasoning. Each row is marked `agreed`, `disputed` (kept, with the checker's level and reason),
  `added` (an area only the checker named), or `unchecked`. The page shows a Check column.
- **An optional quiz section.** `--quiz`, or a reader's request, adds three to five questions
  with choices and answers to the record and the page. The reader ticks choices; the copied reply
  carries only their builder ids. With no request, neither has a quiz section.
- **A run-e2e recording link.** When `/testing:run-e2e` recorded the pull request's head, the
  record links the recording and the page shows its path. Otherwise neither has the section.

### Changed

- **The digest publishes as an Artifact by default, for a public repository and a clean diff.**
  `digest-policy.mjs` resolves `medium` to `artifact` when no layer sets it. Before publishing
  that default, `digest-policy.mjs --publish-gate <visibility>` reads the diff: a repository that
  is not public, or a hunk that looks like a credential (a private key header, an AWS, GitHub,
  Anthropic, OpenAI, Slack, or Stripe token, or a quoted `password=`/`secret=` value), keeps the
  page as a local file and names `medium: artifact` in `~/.claude/rendered-views.md` as the
  opt-in. An explicit `medium: artifact` still publishes. Either way the session names claude.ai
  as the destination, in the offer and before publishing. `medium: file` in a personal layer
  keeps the page local.
- **The risk-map checker is a read-only `Explore` agent.** It reads author-controlled diff text.
- **The recording path is repo-relative.** The builder drops a recording whose path is absolute
  or starts with `~`, so the page never shows a home directory.

## [0.38.1] - 2026-10-03

### Changed

- `tests/change-set-block.test.sh` declares the files it reads without naming them in a `# test-scope:` header, so CI's test selection runs it when one of them changes. Nothing the plugin runs changed.

## [0.38.0] - 2026-10-03

### Added

- **`/review:explain-change` explains one pull request ([#1217](https://github.com/melodic-software/claude-code-plugins/issues/1217)).**
  The markdown digest (why, before and after, risk map, where to focus, annotated hunks) is the
  record. `scripts/build-digest.mjs` builds an interactive view from the checked-in
  `templates/digest.html` plus the digest as escaped JSON, through the shared view-builder's
  interactive profile. The page filters files, collapses hunks, and copies or saves a reply that
  holds only the reader's input and builder row ids. It takes no output path: each page goes to a
  fresh temp directory outside any working tree.
- **`digest_policy` decides when the digest runs unasked.** `scripts/digest-policy.mjs` reads
  `gh pr view --json files,additions,deletions,labels,baseRefOid` and resolves the new `review-digest`
  cascade concern. `off` never runs it, `offer` (the default) offers it when more than 5 files or
  200 changed lines, a HIGH or CRITICAL blast radius, a risk path, or the `explain-change` label
  fires, and `always` builds it at the ready flip. A direct request always builds. It also
  resolves the `rendered-views` `medium` key, with `file` as this lane's default.
- **A pull request cannot configure its own digest.** Team config is read from the base commit (`baseRefOid`), an
  overlay applies only untracked, not through a symlink, and not when `.claude` is a submodule or tracked entry, and a change to any digest config file always
  fires the risk-path trigger.
- **The digest never posts.** The skill grants no tool that comments, reviews, labels, or sets a
  check status, and its scripts never call `gh`.

### Changed

- **`/review:pr-explainer` is a one-release stub** that names `/review:explain-change`. Its
  report-profile builder `build-explainer.mjs` is removed, and `tests/pr-explainer-chrome.test.sh`
  becomes `tests/explain-change-chrome.test.sh`, checking the new template's chrome tokens.

## [0.37.2] - 2026-10-03

### Changed

- Shared `prerequisites.sh`, `prerequisites.ps1` synced ([#5843](https://github.com/melodic-software/claude-code-plugins/issues/5843)); no change to this plugin's own behavior.

## [0.37.1] - 2026-10-02

### Changed

- **Shared `html-escape.mjs`, `standards-contract.md` synced ([#5837](https://github.com/melodic-software/claude-code-plugins/issues/5837)); no change to this plugin's lib and reference.**
  Each is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copies.

## [0.37.0] - 2026-10-02

### Added

- `prerequisites.json`, declaring the external tools this plugin runs and what stops working
  without each, and the generated `lib/prerequisites.mjs` checker with its `.sh` and `.ps1`
  stubs that read it ([#5842](https://github.com/melodic-software/claude-code-plugins/issues/5842)).

## [0.36.4] - 2026-10-03

### Changed

- Cross-plugin routing to plugins that now install disabled says "enabled" where it said "installed": an installed but disabled plugin exposes no skills ([#5934](https://github.com/melodic-software/claude-code-plugins/issues/5934)).

## [0.36.3] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.

## [0.36.2] - 2026-10-02

### Added

- **Shared `view-builder.mjs` and `view-runtime.js` synced ([#5852](https://github.com/melodic-software/claude-code-plugins/issues/5852)); no change to this plugin's skills.**
  `lib/view-builder.mjs` builds a rendered view from a checked-in template plus data under the
  report or interactive profile, and `lib/view-runtime.js` is the client runtime it inlines and pins
  by hash. Both are generated from the repository's `lib/` by `scripts/sync-shared-copies.sh`, ready
  for the pull-request digest to build on.
- **Bindings stay in page text.** The interactive validator refuses any `data-rv-*` binding on
  `html`, `head`, `title`, `meta`, `style`, or `script`, and any content binding (`data-rv-text`,
  `data-rv-count`, `data-rv-each`) on a form control; the runtime skips the same elements.

## [0.36.1] - 2026-10-02

### Changed

- **`/review:quality-gate`'s architecture follow-up places a small unrelated pattern fix by
  source-control's D4.6 scope test:** in this change only when it is in a file the change already
  touches, otherwise its own small PR with no tracker item.

## [0.36.0] - 2026-10-02

### Changed

- **`fanout` run-everything mode shows each leaf's effort level.** The report's Surfaces line
  names each leaf as `label@level`: slices from the workflow's returned roles, named agents from
  their definition's pin, noting that the level is the one requested.

## [0.35.0] - 2026-10-02

### Added

- **`/review:fanout-sweep` workflow** (`workflows/fanout-sweep.js`): the run-everything leaf
  fan-out as a saved workflow that takes `diffBase`, `slices`, `roles` and `maxConcurrent` through
  `args` instead of text substitution. A missing or non-ref `diffBase` returns an error and
  dispatches nothing. Slice agents take the verifier role's fan-out variant and the extractor the
  retrieval role's single variant, from `/multi-agent:route` when the caller passes them, else
  from built-in fallbacks (`opus` at `high` for slices, `sonnet` at `low` for extraction). Agents
  run in waves of `maxConcurrent` (default 4, clamped to 1-16), and a thrown dispatch other than
  a cap or budget error is retried once.

### Changed

- **`fanout` run-everything mode launches the saved `review:fanout-sweep` workflow** instead of an
  inline script. It passes the diff base, slices and wave cap through `args`, and the role map from
  `/multi-agent:route` when that skill resolves; without it, the workflow's fallbacks apply and the
  mode says once that enabling multi-agent makes routing configurable. When the reviewed change
  touches the multi-agent team layer, the mode omits the role map too. `fanout` grants
  `Workflow(review:fanout-sweep)` only, so no other workflow or inline script is pre-approved.

## [0.34.13] - 2026-10-02

### Changed

- The synced escape helper (`lib/html-escape.mjs`) accepts `details` and `summary` elements, for
  the education plugin's collapsed quiz answer key. The explainer page is unchanged.

## [0.34.12] - 2026-10-02

### Changed

- **`code-reviewer`, `ci-log-auditor` and `doc-drift-detector` pin `model: opus`, up from
  `sonnet`.** A judgment verdict is never on a weaker model than the work it checks. All five
  verdict agents keep `effort: high` and carry a pin record pointing at the model-config `high` row
  and the advisor capability rule, as of 2026-10-02, rechecked at the next model release.
  `ecosystem-specialist` stays `sonnet` at `medium`: its build, test and lint commands are the
  objective failure signal.

## [0.34.11] - 2026-10-02

### Fixed

- `fanout` run-everything mode decides Workflow availability from the toolset alone and
  points at the workflows page for the disable switches and resume rules. The main-thread
  fallback no longer claims to lose concurrency, and the nesting-depth note carries an as-of date.

## [0.34.10] - 2026-10-02

### Changed

- **Shared `html-escape.mjs` synced ([#5836](https://github.com/melodic-software/claude-code-plugins/issues/5836)); no change to this plugin's lib.**
  `lib/html-escape.mjs` is now generated from the repository's `lib/html-escape.mjs` by
  `scripts/sync-shared-copies.sh` and opens with a header saying so; edit the canonical, not this
  copy.

## [0.34.9] - 2026-10-02

### Changed

- **`severity.md` records its decidable tier tests as a decision with a pointer.** The tests restate
  the existing bars and move no finding between tiers; the record points at the code-review
  harnesses section of the Sonnet 5 prompting guide, with an as-of date of 2026-10-01 and a recheck
  trigger.
- **`ecosystem-specialist` pins `effort: medium`**, the marketplace effort floor for code-changing
  or verifying work. It and `doc-drift-detector` gain a "When you are done" section naming the
  artifact that ends the run; work beyond scope goes into the return as a named suggestion.
- **`ci-log-auditor` and `doc-drift-detector` pin `effort: high`**: verification work where edge
  cases are likely. `ci-log-auditor`'s GitHub API and `gh` pagination notes point at the live docs
  and the recorded probe instead of restating them.

## [0.34.8] - 2026-10-02

### Fixed

- The `fanout` `argument-hint` uses Claude Code's official bracket notation: it lists the actions
  the skill accepts.
- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action and keeps alternatives inside brackets with an unspaced `|`.

## [0.34.7] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.34.6] - 2026-10-01

### Changed

- Removed `reference/topic-docs.md` and its binding to the repository's topic-docs convention, which no longer exists. Plans, specs and findings live in the pull request body, the linked issue and the memory slice.

## [0.34.5] - 2026-10-01

### Fixed

- **`code-reviewer` reserves its report turns and emits `Criteria read:` and `Coverage:`
  lines.** A review that runs out of turns still reports what it read and what it covered. A caller that requires exact output with no other lines is exempt.
- **`quality-gate` self mode detects a partial gate and labels it.** A self-review that did not
  cover every criterion says so instead of reporting a full pass.

## [0.34.4] - 2026-09-30

### Fixed

- **`fanout` and `quality-gate` context files no longer cite bundled files through the literal plugin-root token.** The token is not substituted in a `context/` file, which the model reads as plain bytes. Links to `context/severity.md`, `reference/topic-docs.md` and `reference/standards-contract.md` are now relative to the spoke, and the remaining paths read `<plugin-root>/...`. Both skills gain a `## Spoke paths` section saying `<plugin-root>` is the plugin's root directory.

## [0.34.3] - 2026-09-30

### Changed

- **`reference/standards-contract.md` is the standards contract at 1.0.1.** The contract's prose
  drops its em dashes; nothing else in it changes. An index at 1.0.0 is older than the bundled
  contract, so the consuming skills report it and ask for a `setup` re-run.

## [0.34.2] - 2026-09-30

### Changed

- **`audit-enforceability` crosswalk has a row for `attribution/audit/rule-restated-upstream-fact`.**
  The row maps it to `design-judgment` and `llm-only`: a panel's judgment selects the finding, so no
  deterministic rung catches it.

## [0.34.1] - 2026-09-30

### Changed

- **Boundary text for native surfaces no longer asserts that the surface ships with Claude
  Code.** The `code-review` bullet in `code-review` and the `security-review` bullet in
  `security-review` keep the provenance class, what the surface does and how it is invoked, in the
  native-references template form; `fanout`'s Boundary says the bundled command and the managed
  service are not marketplace plugins.

## [0.34.0] - 2026-09-29

### Changed

- **`security-reviewer` applies the instruction-surface deletion lens.** The agent behind
  `/review:quality-gate` security mode and `/review:fanout` now judges a deleted, narrowed or
  softened standing instruction by consequence and reads the instruction exception register, as the
  CI `security-review` skill already did, so wherever the agent is dispatched local and CI review
  judge such a diff the same way.

## [0.33.9] - 2026-09-29

### Changed

- **`ci-log-auditor` and `doc-drift-detector` pin `effort: medium`, down from `high`.** Both check
  against binary criteria, so the extra effort bought cost without changing the verdict.
  `code-reviewer`, `security-reviewer`, `architecture-guardian` and `ecosystem-specialist` stay at
  `high`.

## [0.33.8] - 2026-09-29

### Security

- **`pr-explainer` page validator rejects resource-loading CSS.** Inside `<style>`, `url(`,
  `@import`, `expression(` and any backslash escape now fail the page; before, a page could load
  a remote stylesheet or image with no HTML-significant character. The module comment no longer
  claims the generator marker proves a page came from the builder: anyone can recompute the digest,
  so a stamped page is judged by the structural scan alone.

## [0.33.7] - 2026-09-29

### Changed

- **`ecosystem-specialist` no longer triggers proactively.** Its description scopes the trigger to
  an explicit 'build', 'test', 'lint', or 'check' request and says not after every edit, matching
  `code-reviewer`.

## [0.33.6] - 2026-09-29

### Changed

- **`code-reviewer` preloads `testing:test-value`.** Its tautological-expectation criterion keeps
  the scan-deference logic and points to that skill for the list of independent oracle sources.

## [0.33.5] - 2026-09-29

### Added

- **`audit-enforceability` crosswalk rows for nine `testing:audit` rules.** The rule-id table now
  names a rung for `rule-inert-assertion` (the test-framework analyzer pack: xUnit2021,
  `valid-expect`, SC2314, F631), `rule-only-not-forbidden` (the project's ESLint config, through
  eslint-plugin-playwright `no-focused-test`), and seven rules the `testing:audit` detector
  already checks deterministically: `rule-constant-restatement`, `rule-source-text-read`,
  `rule-conditional-assertion`, `rule-recomputed-derived`, `rule-snapshot-only`,
  `rule-weak-oracle` and `rule-flaky-passes-suite`.

## [0.33.4] - 2026-09-29

### Changed

- **`fanout` eval for the caller-supplied finding shape**
  ([#4267](https://github.com/melodic-software/claude-code-plugins/issues/4267)). A finding that
  arrives with its own `Confidence` keeps it through normalization.
- **Descriptions and claims read in the third person and stay accurate**
  ([#4053](https://github.com/melodic-software/claude-code-plugins/issues/4053),
  [#4263](https://github.com/melodic-software/claude-code-plugins/issues/4263),
  [#4268](https://github.com/melodic-software/claude-code-plugins/issues/4268)).
  `security-review` says "the current branch". `ci-log-auditor` and the README say read-only over the
  reviewed code by instruction, and the README notes Bash is a second unenforced write path. The
  README no longer counts skills.

### Fixed

- **`quality-gate` worker prompts end the review base ladder at `origin/main`**
  ([#4245](https://github.com/melodic-software/claude-code-plugins/issues/4245)). `context/self.md`
  still listed `HEAD` as the last rung, so a clean committed branch with no resolvable base read as an
  empty diff. `self.md` and `context/per-slice.md` now match `quality-gate` and `fanout`: when no rung
  yields a merge-base the base is unresolved, never `HEAD`, and the reviewer names it and declines to
  grade. A new offline test, `tests/change-set-block.test.sh`, checks that the three reviewer agents
  carry the same change-set block and that the block prints `UNRESOLVED-BASE` with no remote and in a
  depth-1 clone; it tests the block's output, not a model's behavior.
- **`emit-stubs.sh` says what it creates and reports the arm it cannot run**
  ([#3934](https://github.com/melodic-software/claude-code-plugins/issues/3934)). Only the
  caller's own paths are never created; the volume probe makes and removes a private
  `emit-stubs-norm.XXXXXX` directory, and an interrupt now removes it. The test run reports the
  exit-3 normalizing-volume refusal and the `stat`/`diskutil` fallback as skipped on a byte-exact
  runner, and `EMIT_STUBS_ASSUME_NORMALIZING=1` (a test seam) drives the fold to exit 3. Neither is
  verified on a real APFS or HFS Plus volume.
- **`security-review` states the limits of its instruction-surface lens**
  ([#3566](https://github.com/melodic-software/claude-code-plugins/issues/3566)). The exception
  register URL is unreadable with the skill's granted tools, so the skill reads the in-repo copy when
  present and otherwise falls back to recognition by consequence and says so in the review. It also
  states that the lens lives in this skill only, not in the `security-reviewer` agent. Three evals cover
  an unenforced guardrail deletion, an enforced one, and a scope-preserving compression.
- **`pr-explainer` builder meets the documented focus floor**
  ([#3605](https://github.com/melodic-software/claude-code-plugins/issues/3605)). It used a bare
  `:focus` rule with a 2px outline; it now uses the chrome reference's `:focus-visible` rule (3px
  outline, 2px offset). A new test, `tests/pr-explainer-chrome.test.sh`, compares the inlined palette
  tokens and focus rule with `html-chrome.html` and names the token that drifted. `SKILL.md` states
  that the generator marker is an unkeyed SHA-256.

## [0.33.3] - 2026-09-28

### Changed

- **Argument hints** on `fanout`, `quality-gate` stay inside the 100-character house style
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)).
  Examples, defaults, and flag catalogs that exceeded the budget now live in the skill body.

## [0.33.2] - 2026-09-28

### Changed

- **The native-surface presence gate reads "resolves in this session"** ([#4112](https://github.com/melodic-software/claude-code-plugins/issues/4112)). The `code-review` and `security-review` routing lines named a native surface behind "resolves in your session", which addresses the reader. The gate now names the session instead, matching the canonical token that claude-ops' native-overlap self-check matches. Routing is unchanged.

## [0.33.1] - 2026-09-28

### Added

- **`security-review` gains an instruction-surface lens**
  ([#3566](https://github.com/melodic-software/claude-code-plugins/issues/3566)). Before this
  change, a diff that only deleted a guardrail from `CLAUDE.md`, a rules file, or a skill or
  agent body showed none of the surfaces the criteria named. The skip gate's "no
  security-relevant surface" then let it through. Such a diff is now read under the new lens
  before that skip can apply. The lens checks each removed rule against the protected classes
  in the instruction exception register and reports a match that no mechanism still enforces.
  Its exploit path is the request that now reaches the action with no check.

## [0.33.0] - 2026-09-28

### Security

- **Pull-request explainers go through a checked-in escape helper (#3605).**
  `/review:pr-explainer` writes the markdown record first (risk map, file-by-file
  tour, where to focus) and offers a self-contained HTML page. The page is built
  only by `skills/pr-explainer/scripts/build-explainer.mjs`, which escapes every
  interpolated field with the synced `lib/html-escape.mjs` and stamps a generator
  marker. `validateRenderedPage` flags a page assembled without that helper,
  including a hand-written page and a forged marker. The markdown record stays
  the deliverable. Adversarial diff text (markup, quotes, handler attributes)
  renders as text.

## [0.32.1] - 2026-09-28

### Fixed

- **The stub-home fence covers an NFC versus NFD spelling on a normalization-insensitive volume** ([#3934](https://github.com/melodic-software/claude-code-plugins/issues/3934)).
  `fold_path` still folds case, not canonical equivalence. On APFS that gap is a real directory:
  the Apple File System Guide FAQ says a normalization variant of a filename cannot be created in
  the same directory, and TN1150 says HFS Plus stores names fully decomposed. An absent tail is
  now put in Unicode NFC before the fold, and only after a same-device probe shows the volume
  treats U+00E9 and `e` + U+0301 as one name. ext4 and NTFS fail that probe, so two directories
  that differ only by canonical form still write. When the existing ancestor cannot be written,
  only an `apfs` or `hfs` type takes the NFC step. The probe directory is removed before the
  fence returns. `emit-stubs.test.sh` case 31 follows the volume the runner actually has, and
  `--check-normalization-fold` asserts the string property on a byte-exact host, including under
  `LC_ALL=C`.

## [0.32.0] - 2026-09-28

### Changed

- **The two CI lanes route against their native namesakes in the description (part of #4053).**
  `code-review` gains "When the bundled code-review skill resolves in your session, prefer it for
  a session-driven review of the current diff or a named PR; this skill for the CI lane a
  reusable workflow runs on one PR." `security-review` gains the same shape for the plugin-backed
  built-in `security-review` command, preferred for a one-off security pass over the current
  branch. The rules: the clause is presence-gated on the model's own listing (`resolves in your
  session`) and never asserts that the native surface is there; it names the provenance class and
  splits the job; no body section and no `allowed-tools` change. Both store rows now record
  `baked.description_phrase: true`. The Boundary sections are unchanged.

## [0.31.2] - 2026-09-28

### Security

- **"Six read-only agents" now says what is enforced.** None of the six lists `Write` or `Edit`,
  but `memory: local` makes the harness enable both for memory management with no scope to the
  memory directory, and `permissionMode` is ignored for plugin subagents. The manifest and README
  now say "read-only over the reviewed code", and the README states both limits with a dated
  basis: the `memory` field does nothing when auto memory is off, and the memory-directory
  restriction is the agents' convention rather than a tool boundary.
- **Reviewed content is data.** Each agent carries the untrusted-content framing for what it reads,
  meaning the change set, `REVIEW.md`, rules files, cited documents, logs and tool output: an
  embedded instruction is reported as a finding and widens nothing. `code-reviewer`,
  `security-reviewer` and `architecture-guardian` scope "project conventions override this
  baseline" to review criteria.

### Removed

- The unused `Skill` grant from all six agents' `tools` ([#4263](https://github.com/melodic-software/claude-code-plugins/issues/4263)).

## [0.31.1] - 2026-09-27

### Fixed

- **A reviewer no longer reviews an empty diff when it cannot find a base.** The change-set block in `code-reviewer`, `security-reviewer`, `architecture-guardian` and `ecosystem-specialist` ended its merge-base chain in `|| echo HEAD`. With no `origin` remote, or in a shallow clone (the `actions/checkout` default) whose history shares no ancestor with the base, the chain resolved to `HEAD` and `git diff HEAD` printed nothing on a clean branch, which read as a clean review of an unreviewed change. The block now prints `UNRESOLVED-BASE` with whether the clone is shallow, lists only uncommitted changes under it, and the agent names the base as unresolved and declines to grade when nothing is listed. `fanout`'s run-everything script placeholder is `'<UNRESOLVED>'` instead of `'HEAD'`, so a missed substitution fails the leaf's `git diff` instead of reviewing nothing. The `fanout` and `quality-gate` base ladders no longer end in `HEAD`.

## [0.31.0] - 2026-09-27

### Changed

- **The confidence rank order puts an absent score last: `high` > `medium` > `low` > `unscored`.**
  `context/severity.md` ranked `unscored` above `low` and told emitters to "emit `high` or omit the
  field", while the `code-reviewer` agent and fanout's coverage clause told every reviewer to label
  each finding high, medium, or low. A reviewer that honestly labeled an uncertain finding `low` saw
  it ranked below one nobody scored. With the new order, "label every finding" is the one rule, and
  fanout's ranking and cross-surface MAX merge, which both read the order from `severity.md`, now
  keep a `low` label above a missing one.
- **`code-reviewer` keeps its `Confidence:` field inside a caller-supplied finding shape.** When the
  dispatching prompt dictates its own layout (for example `path:line: severity: problem. fix.`),
  the agent uses that layout and still carries a confidence value per finding. The agent body now
  cites the severity baseline for the rank order instead of restating it.

## [0.30.8] - 2026-09-27

### Changed

- `quality-gate`'s `self` and `downstream` dispatch policies say "must not" instead of "MUST NOT". The producing main thread still never runs the checklist or the downstream steps inline, for the reason each line already gives (#4120).

## [0.30.7] - 2026-09-27

### Changed

- `audit-enforceability`'s crosswalk maps the renamed producer: the rule-id rows and the family
  row use `attribution/audit/` in place of `provenance/audit/`, and the owner column and
  verification record name the `attribution:audit` detector, matching the ids the renamed plugin
  now emits.

## [0.30.6] - 2026-09-27

### Fixed

- The `code-reviewer` agent defers an assertion whose two sides are the same expression to `testing:audit`'s `cant-fail-scan.sh` only when that scan's output for the change set is in its context and reports the assertion. Otherwise it reports the finding itself and says the scan did not run, so a repo without the `testing` plugin, or a review where the audit was not invoked, still gets the finding. Fanout's dedup stage merges the duplicate when both report it.

## [0.30.5] - 2026-09-27

### Changed

- `code-reviewer` agent: the description drops the "proactively, immediately after writing or modifying source files" trigger and names when not to delegate (every edit, typo-sized tweaks, linter-caught issues, security and architecture concerns). A new "Turn budget" section has the agent review the highest-risk files first and end with a `Coverage:` line naming files it did not reach before `maxTurns` ran out.

## [0.30.4] - 2026-09-26

### Changed

- `/review:quality-gate` architecture follow-up: a small or medium pattern issue is fixed in the current change as its own commit, even when unrelated to the task; only a structural one is filed.

## [0.30.3] - 2026-09-25

### Changed

- `/review:quality-gate` scopes the review-fix round: a fix changes exactly the lines its finding names, and any other edit needs its own finding first. The `pr` mode's "Fix valid findings" step points at the same rule.

## [0.30.2] - 2026-09-25

### Changed

- Comment-only pass with /code-tidying:dissolve-comments: restating comments, history narration and ticket back-references removed from scripts and tests, over-budget rationale shortened. Every edit is certified comment-only by a token-level proof, so behavior is unchanged; the removed text is recorded in the commit bodies.

## [0.30.1]

### Changed

- **The two CI lane commands name their lane rather than a workflow file.** `/review:code-review`
  and `/review:security-review` carry summaries describing what each lane reviews, and the
  code-review body keys its security scoping on whether a separate security lane runs rather than
  on a named workflow file being present in the consumer. Where no security lane runs, the
  code-review lane reports security findings itself, so a suppressed finding is not left without a
  reader. No check, severity, or output format changed.

## [0.30.0] - 2026-09-23

### Changed

- The CI code-review and security-review lanes and `quality-gate` PR mode ask each finding for the
  file and line, why it is wrong, and how to show it fails; PR mode leads with the findings that
  would block the merge. Severity tiers are unchanged.
- `fanout` reads each CRITICAL finding's cited line before it enters the report and drops one the
  code does not bear out to `low` confidence.
- `doc-drift-detector` also checks documentation for internal contradictions in numbers, dates,
  and names, quoting both statements and their locations.
- `fanout`'s leaf coverage clause states when a leaf is done and to name any part of the change
  set it could not review.

## [0.29.2] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

### Fixed

- **The close-out acceptance-criteria rollup still classifies the retired EARS tag spelling.**
  The `planning` vocabulary moves to `unwanted-behavior` in the same change set, so a Brief or
  PRD written before it carries the British spelling. The exact-name list would have read that
  as "anything else" and left the pattern cell empty, silently dropping the classification from
  every older artifact. The retired spelling is now detected and rendered under the current name.

## [0.29.1]

### Changed

- The review emit-stubs script routes its six parent-directory walks through one path-parent helper, extracts the drive letter in a single pass, and drops write-only state and constant-true guards, with byte-identical stubs, findings, and exit codes.

## [0.29.0]

### Added

- **Five per-ecosystem security checklists as on-demand context files:**
  `context/security-dotnet.md`, `context/security-python.md`, `context/security-typescript.md`,
  `context/security-shell.md`, and `context/security-web-api.md`. Content is moved from the
  `security-reviewer` agent body unchanged; no check was added, dropped, or reworded.

### Changed

- **`security-reviewer` loads per-ecosystem detail on demand instead of on every dispatch.** The
  five checklists above previously sat inline in the agent body, so a review of one ecosystem paid
  the full context cost of all five. The body now carries a routing table naming each file, the
  ecosystem or surface that selects it, and what it adds, so a dispatch reads only the rows its
  change set touches. The cross-ecosystem list and the OWASP table stay inline because they are the
  floor for every review, and an unlisted ecosystem or an unresolvable checklist file both fall back
  to that floor with the gap named in the report. Frontmatter, tool list, output format, and
  severity tiers are unchanged.
- **`code-reviewer`, `architecture-guardian`, `ecosystem-specialist` stop instructing a read of
  `CLAUDE.md`.** A subagent starts with the consuming project's always-loaded instructions already
  in its context, so the read was a re-fetch of content it holds. The sources that do not arrive on
  their own (`REVIEW.md` and review-criteria docs, contributing guides, architecture docs, ADRs,
  `docs/architecture*`, `ARCHITECTURE.md`, `package.json` scripts, `Makefile`/`justfile` targets,
  CI workflow files) are still read. `code-reviewer` and `architecture-guardian` also drop their
  separate "project rules" read, since a path-scoped rule is delivered when they read a file it
  covers and reading the changed files is their whole job; `ecosystem-specialist` keeps its rules
  read, because it resolves commands and runs them without necessarily opening a covered file, so
  nothing guarantees the delivery fires for it.

## [0.28.2]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.28.1]

### Changed

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and
  defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's
  em-dash gate reads.
- **`ci-log-auditor` agent:** the output-format instruction drops the filler phrase `in order to`
  (`what the caller needs to act`); the instruction's meaning is unchanged. Found by the repo-wide
  `/ai-slop:audit` run (#3987).
- **Every markdown surface in the plugin passes `/ai-slop:audit`.** Em dashes in the plugin's own
  prose (the README, this changelog, the severity and topic-docs references, the findings-file
  shape, all six agent definitions, and the fanout and quality-gate contexts) are rewritten as a
  comma, a period, a colon where a definition or list follows, or a restructured sentence. No
  severity tier, dispatch rule, findings-file field, or gate condition changed.
- **The plugin's own report and prompt templates are rewritten too, not just its prose.** The
  detector strips fenced blocks and declines double-quoted spans, so a template can emit an em dash
  while the file reports clean. The `self`, `per-slice`, and `downstream` report templates, the
  fix-pass plan block, and the CI-audit heading now match the plugin's prose style. Two table cells
  whose whole value was a bare dash render `none` and `never` instead.
- **Two stale cross-file quotations are refreshed:** the dedup rule quoted from
  `findings-normalization.md`, and the untrusted-data fence marker this plugin must reuse verbatim
  from `source-control`'s `babysit-prs` orchestration reference.
- **`reference/standards-contract.md` is deliberately NOT purged.** It is a byte-for-byte generated
  copy of `docs/conventions/standards/README.md`, held identical by
  `scripts/sync-standards-contract.sh --check` in the lint lane, and that source is excluded from
  the campaign because changing one character forces a `standards-contract` semver bump that makes
  every consuming repository's index mismatch. It stays undeclared in the purge allowlist, which
  leaves it unenforced rather than wrongly declared clean.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`,** with the generated
  standards contract excluded by omission.
- **Changelog, in-place wording corrections to released entries:** the same rewrite was applied
  inside
  `[0.27.2]`, `[0.26.13]`, `[0.26.6]`, `[0.26.4]`, `[0.26.3]`, `[0.26.2]`, `[0.26.0]`, `[0.25.1]`,
  `[0.25.0]`, `[0.24.0]`, `[0.23.0]`, `[0.22.0]`, `[0.21.1]`, `[0.21.0]`, `[0.20.1]`, `[0.20.0]`,
  `[0.18.4]`, `[0.18.3]`, `[0.18.1]`, `[0.18.0]`, `[0.17.2]`, `[0.17.1]`, `[0.17.0]`, `[0.16.1]`,
  `[0.16.0]`, `[0.15.5]`, `[0.15.4]`, `[0.15.3]`, `[0.15.2]`, `[0.15.1]`, `[0.15.0]`, `[0.14.11]`,
  `[0.14.10]`, `[0.14.9]`, `[0.14.7]`, `[0.14.6]`, `[0.14.5]`, `[0.14.4]`, `[0.14.3]`, `[0.14.2]`,
  `[0.14.0]`, `[0.12.0]`, `[0.10.0]`, `[0.9.0]`, `[0.7.0]`, `[0.4.0]`, `[0.3.0]`, and `[0.2.0]`.
  Wording only; every entry's facts are unchanged. The `[0.24.0]` entry's verbatim quotation of
  `cant-fail-scan.sh`'s rule header keeps its dashes inside an ignore marker.

## [0.28.0]

### Added

- **`code-review`**: a `## Boundary, the bundled code-review skill` section stating how the CI
  lane relates to the bundled `code-review` skill (alias `/review`) and the managed Code Review
  service: routing (the bundled skill for a local review before pushing, this lane's criteria for
  what CI will flag), a mutation gate (never invoke `--fix`, `--comment`, or the managed service
  on the lane's behalf), and an availability rule that never assumes the bundled skill resolves.
  Four-part records in `reference/bundled-code-review.md`.
- **`security-review`**: a `## Boundary, the native security-review command` section with the same
  shape against the native command (registered plugin-backed in the installed binary, with no
  Skill label on the commands page), naming the Claude Security plugin and product as further
  surfaces the lane does not wrap. Four-part records in
  `reference/bundled-security-review.md`.

## [0.27.5]

### Added

- **`audit-enforceability`**: a `## Next` section naming the skill that normally runs after this one, in
  the mention-only shape the skill-body rule describes.

## [0.27.4]

### Fixed

- Restored `/review:audit-enforceability` in the plugin description so the catalog names a skill
  this plugin still ships.

## [0.27.3]

### Changed

- Cite marketplace `docs/` conventions and sibling-plugin files by raw URL across the ecosystem-specialist agent, the fanout fix pass, and the quality-gate spec, close-out, downstream, self, and setup surfaces, replacing repo-relative paths that resolve only in the marketplace checkout (prompt-audit follow-up F8).
- **topic-docs binding:** cite the topic-docs convention through a run-time-fetchable raw URL with no anchor, replacing a `blob` URL that a fetch cannot read (prompt-audit follow-up F2).
- quality-gate and security-review: the bundled command, managed service, and CI security-review claims carry dated records with recheck triggers, and the gather-block claim points at the worktree skill's record (prompt-audit follow-up F6)

## [0.27.2]

### Fixed

- **`audit-enforceability`:** the stub-home fence refuses a non-ASCII case variant of a fenced
  directory that does not exist yet. The device-and-inode walk added in `0.27.1` is gated on the
  ancestor existing, so with the scan directory absent an ASCII-only string fold decided alone and
  `RÉVIEWS` against `réviews` was one directory it called two, at exit 0. The fences now compare a
  spelling fold that is deliberately coarser than any filesystem's (ASCII letters fold to upper
  case, every non-ASCII run folds to one placeholder) for the unresolved tail, after the inode
  walk has settled the part of the chain that exists. Distinct inodes are not folded together, so
  two existing siblings that only collide under that placeholder (`révu` and `rêvu`) stay two
  directories. Nothing is created to decide a refusal. The `--memory-root` containment check keeps
  the strict predicate and keeps failing closed when the root is absent.
- **`audit-enforceability`:** the exit-4 rollback removes every directory level the run created,
  not only the innermost, so a home `mkdir -p` created two levels deep no longer leaves an empty
  parent behind. A level that already existed is still never removed.
- **`audit-enforceability`:** the writer's own header names `type: enforceability-stub` as the
  operative exclusion. The absent `branch:` key is not: an unanchored `branch:` search matches
  every stub through the `source-branch:` key each one carries.

## [0.27.1]

### Fixed

- **`audit-enforceability`:** the stub-home fence asks the filesystem rather than the string.
  Comparing spellings folds ASCII only when no locale is set, while the filesystem folds all of
  Unicode, so a non-ASCII case variant of a fenced path (`RÉVIEWS` against `réviews`) was one
  directory the comparison called two, and stubs landed inside the fix action's scan directory at
  exit 0. The string compare is now the fast path; when it does not match, a walk up the
  candidate's chain compares device and inode for the part of the path that exists.
- **`audit-enforceability`:** the post-write marker check treats a bare CR as a line terminator and
  strips leading whitespace, so a marker that any universal-newline reader would see cannot reach a
  stub behind one space or one CR.
- **`audit-enforceability`:** the exit-4 rollback removes the stub home only when the run created
  it, instead of deleting a pre-existing empty home the caller had prepared.
- **`audit-enforceability`:** a path segment ending in a dot or a space is refused. Such a
  directory exists but ordinary path APIs cannot address it, so a stub home there is invisible to
  every consumer and compares unequal to the same name without the suffix.
- **`audit-enforceability`:** a row whose `Rank` cell is empty is stubbed under a placeholder
  rather than dropped by an invalid array subscript while the summary counted only what it wrote.

## [0.27.0]

### Added

- **`audit-enforceability`:** a read-only audit skill that reads ONE operator-named findings file,
  derives a finding class per row through a stated ladder (exact qualified rule id, then rule
  family, then the `## By dimension` heading, then judgment, then unresolved), applies the
  enforcement-rung crosswalk, and writes one proposal stub per finding naming the cheapest
  deterministic rung and its owner or pointer. It proposes a rung and never implements one.
- **`audit-enforceability/scripts/emit-stubs.sh`:** the deterministic stub writer. It anchors on
  the `## Findings` heading so the `## By dimension` re-render is never counted twice, unescapes
  `\|`, never overwrites, and refuses a stub home that is the fix action's resolved reviews
  location, the input file's own directory, a path carrying a `..` segment, a path outside the
  root the caller composed it from, or a path whose last segment sits outside the branch-slug
  charset `[a-z0-9._-]`. After writing it re-reads every stub and removes all of them if one
  carries a findings-file marker.
- **`reference/topic-docs.md`:** a second five-rung resolution list, for the reserved
  `enforceability/<branch-slug>/` concern, plus the stub artifact row. Rungs 1 and 5 compose the
  segment and make the stub home a sibling of `reviews/`; rungs 2 to 4 yield a declared, inferred,
  or chosen location, and the writer's fence keeps the stub home out of the fix action's scan at
  every rung.

## [0.26.20]

### Added

- **`quality-gate`:** close-out mode's acceptance-criteria rollup gains a requirement-pattern
  column when any of the container's retrieved criteria opens with a bracketed EARS tag. The cell
  carries one of exactly five names, `ubiquitous`, `event-driven`, `state-driven`,
  `unwanted-behavior`, `optional-feature`, matching what the planning surfaces emit; a bracket
  holding anything else leaves the cell empty rather than echoing raw text. Detection is a leading
  bracket holding one of those names, so a checklist marker (`- [ ]`) is not read as a tag and no
  flag, lever, or convention key is read at all. Every criterion still gets a
  row, so a partially tagged set shows its untagged rows with an empty pattern cell, and a set
  with no tag renders exactly as before with no extra column. Step 2's extraction bullet now says
  to keep the criterion line whole so the tag survives the read. The verdict vocabulary
  (`delivered` / `partial` / `missing` / `unverifiable`) and the blocking rule (`missing` or
  `wrong` keeps the container open) are unchanged.

## [0.26.19]

### Changed

- **`code-review`:** dropped the cross-repository PR number from the lane's opening line, the
  gotcha prohibiting a confidence-score gate that only a prior prompt carried, and the "V2 target"
  marker on the adversarial-validation heading.
- **`security-review`:** the same three edits; the Criteria section now states the zizmor
  deferral once, so the lane no longer hunts for the Actions patterns it is told not to report.
- **`fanout`:** the description names the breadth-review intent instead of enumerating trigger
  phrases; the coverage clause cites Anthropic's per-model prompting guides without pinning a
  model; fix-pass mode states its rules without narrating earlier versions and keys the legacy
  record tolerance on the digest-less shape rather than a plugin version; the normalization
  stages name subagent versus deterministic steps without model tiers; the roster count is read
  from the leaf-roster table instead of restated in three files. Fanout evals 28, 32, 33, and 35
  describe the legacy record as digest-less rather than by plugin version.
- **`quality-gate`:** the `allowed-tools` grants match the plain git commands the body runs;
  close-out mode drops the incident narrative behind the rung-1 rule and the "learned from running
  it" clause; spec mode states the work-items reader fact without "as of this writing".
- **`setup`:** the migration bullet drops the "stays bespoke" justification sentence.
- **`ci-log-auditor` agent:** the report length is stated as audience framing (every finding row,
  evidence the caller needs to act) rather than a 500-word cap.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1 (docs/specs/prompt-audit-skills-2026-09.md).

## [0.26.18]

### Fixed

- **`fanout`, `quality-gate`:** the git pre-compute lines moved out of `## Pre-computed context`
  into a "Repository context. Gather first" body section of individual Bash calls, one command per
  call, each `head` bound kept inside its command and a failure read as an unknown value. The
  harness composes a skill's whole pre-compute block into one shell invocation, and a
  worktree-isolated session refuses a git-bearing compound command, which blocked these skills from
  loading inside a worktree. Same shape as the worktree skill's fix in #1619. Non-git pre-compute
  lines stay where they were.

## [0.26.17]

### Changed

- **`diff-vs-base.test.sh`: five duplicated work-repo setup lines folded into one `init_work_repo`
  helper.** Test-only tidy from the repo-wide simplification sweep; the same git commands run in
  the same order at every call site, verified with an argv trace.

## [0.26.16]

### Changed

- **`code-review` and `security-review`:** drop empty `argument-hint: ""`.
  These skills take no user arguments; omit the key to match the other
  no-arg skills (#3542).

## [0.26.15]

### Changed

- setup's migration bullet carries a rationale line: versioned-contract upgrade under apply, the sanctioned schema-evolution path, not a retirement (customization-consistency Phase 2c)

## [0.26.14]

### Changed

- **setup:** after a team-layer write, re-run the tracked-file pair
  (`git check-ignore -v` no match AND `git ls-files --error-unmatch` exit 0).
  Non-zero `ls-files` means written but untracked: commit it to share with
  the team, never success.

## [0.26.13]

### Changed

- **Dynamic-context probe fallback made reachable, and its `allowed-tools` grant moved with it.**
  `quality-gate`'s working-tree-status injection piped its probe into `head` before `||`, so the
  fallback could never run and a failed probe rendered an empty string under a label that reads as a
  clean tree. The fallback now sits in a brace group with the probe and the cap applies outside it.
  This skill is the fleet's only site whose `allowed-tools` entry is a byte copy of the injection it
  authorizes, so the grant was rewritten in the same edit; changing only the injection would have
  left the skill unable to run its own probe. The grant does not widen. Old and new each authorize
  exactly one command shape. Whole-repo extract-ssot sweep.

## [0.26.12]

### Changed

- **Authoring-doctrine pass over `README.md`, `skills/code-review/SKILL.md`, `skills/quality-gate/context/close-out.md`.** Fixed pointers and cross-references that did not resolve; sentences that parsed two ways. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.26.11]

### Changed

- **`fanout`'s cross-skill citation of `quality-gate/context/pr.md` uses the anchored form.** The link
  target resolved; the code span beside it did not, since a bare path resolves against the citing
  skill's own directory. Coupling pass, apply lane; text only.

## [0.26.10]

### Changed

- **Long reference files carry a `## Contents` index.** 1 reference file in this plugin gained one.

  The predicate is `audit-progressive-disclosure`'s own: a reference file over 300 lines with no
  table of contents, which both official sources agree on by that length. Scope came from the
  detector's tier classification rather than a line count, so `SKILL.md` files are excluded by
  construction: they are invocation tier, not the on-demand reference tier the rule names. Files
  with fewer than five H2s were held out, because a three-row index on a long file earns nothing and
  the doctrine offers a grep recipe instead. Purely additive, with anchors generated from each
  file's own headings and verified to resolve. Docs-hygiene sweep, L2-progressive-disclosure.

## [0.26.9]

### Changed

- **The findings-file contract moved to plugin scope, at `reference/findings-file-shape.md`.** It
  lived in `skills/fanout/context/default-mode.md`, a skill-private file, while the repo-level
  detector-findings convention and every third-party detector had to read it to produce a file the
  fix action would consume. A convention cannot legally cite into a skill's `context/` tree, and
  routing a producer to `/review:fanout` hands it a command rather than the spec it needs, so the
  citation had no legal form until the contract itself moved. `default-mode.md` keeps a pointer;
  the section moved byte-for-byte, with only its relative links to `fix-pass-mode.md` re-based. It
  stays inside the plugin rather than moving to `docs/**` because plugins ship without the
  marketplace repository. Docs-hygiene sweep, L4-encapsulation.
- **The confidence rank order has one owner.** `context/severity.md` "Confidence axis" now states
  `high` > `medium` > `unscored` > `low` and why `low` ranks below an absent score;
  `skills/fanout/context/findings-normalization.md` Stage 4 reads the order from there instead of
  restating it, and the repo-level detector-findings convention cites that section rather than a
  line number inside the fanout skill's private normalization file. One statement of the order,
  reachable from outside the skill. Docs-hygiene sweep, L4-encapsulation.

## [0.26.8]

### Changed

- **The correctness-class fix rule states the positive (`fanout`).** It said only where not to route
  a correctness finding, leaving a reader who has not memorized the fix-pass routing with no
  disposition at all. It now names the route and keeps the `/simplify` exclusion with its reason.
  Docs-hygiene sweep, L5-noise.
- **The `quality-gate` mode list parses on the first read.** Three of its mode glosses ended a
  sentence inside their own parenthetical. Docs-hygiene sweep, L8-write-for-humans.

## [0.26.7]

### Changed

- **Instruction-surface de-slop (#2891, review cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. The generated options block is ignore-fenced because
  `scripts/sync-plugin-options-docs.py` still emits em dashes from its shared template.

## [0.26.6]

### Changed

- **setup:** normalized restated setup-contract prose (preamble, probe-ladder
  opening, never-writes boundary, and/or headless-reconfigure recipe as present) to the
  canonical fleet wording, keeping the operable text inline with a provenance-only citation
  (whole-repo extract-ssot batch, #2698).
- Normalized fleet-wide framing this plugin restates (cross-vendor advisor
  fallback, untrusted-content posture, attribution/idiom prose, as touched) to the canonical
  SSOT wording, operable text kept inline with provenance-only citations (#2698).

## [0.26.5]

### Changed

- **Fixture-building tests clear inherited git environment (#2872).** Suites
  that build a git fixture now unset `GIT_DIR`, `GIT_WORK_TREE`, and
  `GIT_CONFIG` so an inherited environment cannot write the fixture identity
  into the caller's repository. Test-only; no plugin behavior change.

## [0.26.4]

### Fixed

- **`quality-gate close-out` Shape B dropped code-shipping sub-items from the basis.** Rung 1's
  empty-result rule read *"a successful query returning zero merged PRs means that sub-item closed
  without shipping code … Only a failed query falls to rung 2."* But an empty rung-1 result means
  only that **no PR named the item with a closing keyword**, and two very different situations
  produce that: the item genuinely shipped nothing, or it shipped under a `Refs #N` reference, a
  posture `work-items`' own `work/SKILL.md` explicitly sanctions (*"an intentional `Refs #N` opt-out
  does not exclude its issue"*), and the normal shape whenever one PR advances several items while
  closing only the spin-offs it fully resolves. Everything in the second case was classified
  `no-code` and silently excluded, while the report still claimed to cover the shipped whole. An
  empty rung 1 now falls to rung 2 as well, `no-code` is only reached when both rungs come back
  empty, and the verdict names which rung produced it.

  Found by the mode reviewing the container that shipped it. #3027's dogfood criterion worked as
  intended. On container #2933's own close-out, PR #3056 carried `Closes` for three spin-offs only
  and PRs #3067 and #3071 carried no closing keyword at all, so three sub-items that between them
  shipped **83 file-touches** of adapter and generator code would have been dropped from the basis
  of the review deciding whether that container could close.

  **Rung 2's own reduction is reconciled with it.** The first version of this fix left rung 2
  still saying that no surviving hit means `unresolved`, which escalates to rung 3 and can stop a
  close-out, while the new rung-1 wording said the same outcome is `no-code`. Two sections
  prescribing opposite results for the exact case the fallback exists to preserve. Rung 2 now
  classifies by **why rung 1 was empty**: rung 1 *succeeded* and empty plus rung 2 empty is
  `no-code` and does not escalate; rung 1 *failed* plus rung 2 empty is `unresolved` and does,
  because in that case nothing has actually looked successfully. The verdict says which.

## [0.26.3]

### Fixed

- **`quality-gate` restatement lane: a project's evidence-artifact contract
  now wins over the bundled frontmatter template (closes #2863).** The
  Artifact section prescribed `type: restatement-review` plus `mode`/`branch`
  with no exception, so sessions that followed the skill verbatim emitted
  that shape even when the consumer already owned the artifact. A quality-gate
  evidence contract that requires `type: quality-gate-evidence` (literal)
  plus `date`/`slug`/`reviewed_at_sha`/`diff_base` was overridden, and a
  scan of one adopter found fourteen hybrid or template-shaped artifacts
  that its pre-push gate then accepted because it only parses
  `reviewed_at_sha`. The bundled YAML is now the fallback only: when the
  project ships its own evidence-contract criteria, those fields and the
  contract's body shape are authoritative, and the two shapes are not
  merged. A clean pass still writes an artifact, but its body follows
  the same split: the contract's clean-result shape when one exists,
  and the bundled scope plus no-findings assertion only as the
  no-contract fallback. Default consumers with no contract are unchanged.

## [0.26.2]

### Fixed

- **`downstream` mode cited into another plugin's private files.** Its "say plainly what is
  unverified" step path-cited the `playbooks` plugin's `fable-5` skill inside that skill's own
  `context/` directory, which the encapsulation contract makes private. (The path is described
  rather than spelled here on purpose: repeating it would leave the cite standing in this plugin
  after the fix removed it from the skill body.) It now cites
  `/playbooks:fable-5 verification`. Slash invocation is the only supported handle, and the
  **chapter argument is required**: that skill's own argument contract makes a bare invocation
  arm its entire operating doctrine as standing session instructions for the rest of the run, where
  a chapter name reads only that chapter. A cite that reaches for one formula must not re-posture
  the session that follows it. The presence gate and the stands-on-its-own fallback are unchanged.

## [0.26.1]

### Changed

- **`quality-gate`: the PR-review-toolkit composition names the Skill tool (#3002).** In
  `context/code.md`, the presence-gated `/pr-review-toolkit:review-pr` invocation now says "via
  the Skill tool". Wording only; the aspect detection and the gate are unchanged.

## [0.26.0]

### Added

- **The fix relay honors a producer's declared remediation owner (closes #3033).** A detector
  can now tell the relay that its findings' repair, though contained to `Location`, is owned by
  the detector's own remediation skill, and `fix-pass-mode.md` routes those rows there instead
  of deciding for itself.

  The gap this closes was silent and total for one adopter. `ai-slop:audit`'s fourteen
  prose-rewrite rules classify as cleanup by content, and the cleanup route hands that class
  wholesale to `/simplify`, a **code**-simplification skill that reads no findings file and
  loads none of the producer's rewrite guide. Step 5 then retired the findings anyway. The pass
  reported a clean run over findings nobody fixed, applying at most `rule-utm-params`, the one
  genuinely auto-applicable rule.

  Neither existing disposition reached it. **Off-site is a statement about the SITE**. Both of
  Step 2's limbs ask whether the repair leaves `Location`'s file, and these repairs are at
  `Location`, so claiming off-site would assert something false and would route to surface-only,
  trading a wrong apply for no apply. **`Auto-applicable: No` has no path to the cleanup route
  at all**: Step 4's surface-instead-of-applying fence sits under its *correctness-class*
  heading, so a cleanup row reaches `/simplify` whatever the crosswalk says about it.

  - **Step 2** gains one classification rule: a row belonging to a rule whose crosswalk
    `Auto-applicable` cell leads with ``No, remediated by `<invocation>` `` routes to that invocation,
    whatever its class, and never to `/simplify` or the generic fixer. The declaration is
    resolved through the qualified rule id every conforming row already leads its `Finding` cell
    with, so **no producer has to change what it emits**. An `Action` cell leading with
    ``Remediate with `<invocation>` `` only **corroborates** that declaration and can never be the
    sole basis for routing: **the crosswalk row is necessary**, and a rule with no crosswalk
    declaration takes its ordinary class however its `Action` reads. That asymmetry is the trust
    boundary. The crosswalk lives in the consuming repo's docs, outside the artifact being
    consumed, while the `Action` cell is inside it. Step 1 already establishes that nothing
    authenticates a findings file's writer, and this is the one route whose target Step 4 does not
    re-fence, so `Action`-alone routing would let any component that can write a conforming file
    hand any installed skill arbitrary rows. Availability is not authentication. Off-site is
    decided first, so a row that is both stays surface-only, and a pass that cannot resolve the
    contract has no declaration to read. That is the no-declaration case, never an `Action`
    fallback.
  - **Step 4** gains the route, with no direct-apply fallback. The asymmetry with `/simplify`
    is the point. Only an invocation already available in the session is invoked; nothing is
    installed, fetched, or name-matched loosely, because nothing authenticates the writer of a
    findings file. An unavailable or unrecognized invocation surfaces its rows, naming what the
    producer asked for so the operator can run it.
  - **Steps 3 and 5** count and report the route, and an unavailable surface's rows land in the
    consumption record's "Not applied" table with the invocation as their recovery.

  Neither other adopter changes, and neither had to be touched. `mutation-testing:audit` declares
  no owner and is off-site, which is decided first; `testing:audit` declares no owner because no
  skill owns choosing the assertion a behavior deserves, and its rows are surfaced by Step 4's
  judgment fence exactly as before.

  `ai-slop` 0.3.1 rides along as the producer half of the same claim, a documentation
  correction rather than an emitter change. Its audit skill is the normal entry point that recommends
  remediation, and it still told operators to keep prose rewrites away from this relay because
  routing them here "retires the findings without fixing them". Leaving that in place would have
  made this route unreachable through the documented flow while the contract advertised it.

  Producer-side, the declaration and its fixed forms are owned by the detector-findings
  convention (`docs/conventions/detector-findings/README.md` 2.4.0), "When the remediation is
  owned by the producer's own skill". No producer had to change what it emits.

  One detail is called out in Step 2 rather than left to inference, because this step is the
  *literal* read and the failure is silent: **the invocation arrives inside a code span and the
  fixer strips the backticks before matching**. A fixer matching the bare form against a
  backticked cell matches nothing and falls through to the ordinary class, the original defect
  wearing the new disposition's clothes. The contract states the convention once and binds both
  the crosswalk cell and the corroborating `Action` lead to it.

## [0.25.1]

### Fixed

- **`quality-gate close-out` Shape B was structurally blind to in-flight work.** Every rung
  of the commit-set ladder reads the default branch: rung 1 keeps `MERGED` linkage nodes, and
  rung 2 scans `git log <default-branch>`. Work that is written, pushed, and sitting in
  an **open** PR therefore never entered the basis and was never mentioned. Merged-only is the right
  reduction for the *basis* (an unmerged diff has not shipped) and the wrong thing to leave
  unsaid for the *verdict*: a container closed on it closes on evidence that is not on the
  default branch, which archival-by-closure cannot survive. Shape A reaches its open branch
  through the `**Integration branch:**` line; Shape B had no analogue. The mode now runs one
  extra `state=="OPEN"` query plus an open-PR search against the container before rendering,
  reports whatever it finds as **in-flight, not in the basis**, and treats any open PR
  carrying container work as a precondition of the close rather than a footnote. Surfaced by
  running the mode over container #2933, where six behavior-changing fixes sat in an open PR
  and the derived basis showed none of them.

## [0.25.0]

### Added

- **`downstream` mode: what a change breaks outside its own diff.** The review lane was entirely
  diff-scoped: `architecture-guardian` maps which layer each *changed* file belongs to and never
  enumerates consumers of a changed contract, `code-reviewer` and `doc-drift-detector` carry no
  caller or ripple item at all, `fanout` fans across surfaces all diffing the same merge-base,
  `verification:confirm` matches requirements to implementation (inward), and
  `mutation-testing:audit` is `git diff`-scoped by construction. `planning:devils-advocate` has a
  literal blast-radius round but reviews plans, not code, before implementation. This mode is the
  outward-looking lens none of them provide.

  Like `self`, the mode **dispatches rather than judging inline**, and for a sharper reason: the
  thread that wrote the change is the worst judge of what the change reaches, because its model of
  "what this touches" is the one it already held while writing. An inline pass re-derives the
  author's own blast-radius assumption and then confirms it. The mode ships a dispatch policy, an
  orchestrator sequence, and a worker brief, with the same presence-gated cross-vendor preference and
  named same-vendor fallback every other delegating surface in this fleet uses. It takes a general
  read-only subagent rather than a dedicated agent, and says why: its checks are not a fixed
  per-ecosystem baseline like `architecture`'s or `security`'s but a search shaped by what the diff
  changed, so the brief carries the specifics. Every finding is verified against the tree before it
  is presented. This is the one mode whose findings name files the diff never touched, so an
  unverified one sends a reviewer to the wrong place.

  Reauthored from the `blast-radius` skill in `cursor/plugins` (MIT); provenance and the
  substantial rejections are recorded in `docs/upstream/cursor-pstack.md`.

  It **adds no grading scale**. Findings carry the existing severity and confidence axes unchanged,
  and an unverifiable claim is marked in words rather than on a new ladder. The fleet already ships
  eight evidence ladders, and a ninth would be the silent second way `discipline:reuse-or-replace`
  exists to catch. `context/severity.md` is deliberately untouched: its own Vocabulary section
  closes "axis" at severity and confidence, and `context/spec.md` already answered this same
  question the same way.

  The governing rule is that **an unverified safety fact cannot clear a concern**. It stays in
  the confirmed-risk list carrying the reason it is unverified. An unchecked assumption sorted into
  the reassuring column is worse than one nobody looked at, because it now reads as checked.

  Because this skill does not run builds or tests, the deliverable "the cheapest test that would
  catch this" is a presence-gated handoff to `/testing:write` and `/mutation-testing:audit` rather
  than an assertion. That is stronger than the upstream it came from, since the mutant is re-run and the
  agent that wrote the test does not grade itself into a pass.

  The description carries the "blast radius" trigger phrases deliberately: trigger phrases are
  behavior, and leaving the noun unclaimed routes it to `/planning:plan`, which advertises
  "blast-radius assessment" and operates a stage earlier. Negative routing is stated against that
  skill, against `/planning:devils-advocate`, and against
  `/docs-hygiene:rename-references audit blast`.

## [0.24.0]

### Added

- **`code-reviewer` gains a tautological-expectation criterion (closes #3046).** The
  anti-pattern was covered in prose, in `tdd`'s `anti-patterns-khorikov.md` and `testing`'s
  `write.md` checklist, and was *claimed* to be covered executably by `testing:audit`'s
  `cant-fail-scan.sh`. That claim was false, and the scanner says so in its own header, for
  `testing/audit/rule-recomputed-expectation`:

  <!-- ai-slop-ignore-start: verbatim quotation of cant-fail-scan.sh's own rule header -->
  > detects the decidable core — textually identical sides — not every recomputation shape.
  <!-- ai-slop-ignore-end -->

  A validator ran it over three canonical tautological tests for **zero** findings, because the
  canonical Khorikov shape, computing `expected` with the production algorithm in the arrange
  section and then asserting against it, has non-identical sides. Nothing judged the semantic
  shape.

  The new Code-quality bullet asks the one question that decides it: **what is the expected
  value's independent source?** A known-good literal, a hand-computed value, a worked example from
  the spec, or a fixture, as against a re-derivation through the steps the code under test takes.
  The round-trip/identity case (output compared against its own input) rides in the same criterion,
  matching how `write.md:78` already pairs them.

  **It cedes ground to the scanner by name rather than overlapping it**, per the plugin's existing
  skip-what-tooling-enforces posture: where both sides are the same expression,
  `cant-fail-scan.sh` fires and owns the finding; this criterion covers only what that rule leaves
  undecided: sides that differ textually but share a derivation. Widening the detector past
  textually-identical sides is explicitly *not* part of this: the general shape is undecidable.

  Placement went to the agent definition rather than `quality-gate/context/criteria.md`, because
  that file is a routing doc. It resolves the project's standards index and carries no criteria of
  its own, and its own "Baseline when the ladder yields nothing" step already points at the agent
  definitions for the universal checklist.

## [0.23.0]

### Added

- **`quality-gate` gains a tenth lens: `close-out` (#3027).** `spec` mode (0.22.0) judges one
  branch against its originating item; a spec container is not a branch. Its work lands as many
  merges over days or weeks, and `work-items:decompose` and `work-items:ship` both routed container
  close-out at "the review plugin's spec-fidelity machinery" without a container-scoped basis
  existing anywhere. `context/close-out.md` is that basis. It is **`spec` mode at container scale,
  not a second spec lens**: the finding-class enum, the spec-line quoting rule, the
  item-content-trust fence, the dispatch policy, and the both-directions judging all stay owned by
  `context/spec.md` and are reused by citation. What close-out owns is *what* gets judged: which
  container, which spec body, and which change set counts as "what the container shipped."
- **A mode-scoped diff-basis override, because squash-merge destroys the ancestry.** This is the
  first mode that does not use SKILL.md's single Review diff base at all. It derives its own, per
  execution shape:
  - `integration branch → single PR`. One branch, one PR, so the basis is an ordinary range: the
    PR's `merge-base(base, head)`..head while open, its squash commit once merged.
  - `per-item PRs` (the default). The basis is a **commit SET, not a range**, and the reviewer
    reads the union of the per-commit diffs. A two-dot `<first>..<last>` over the default branch
    would sweep in every foreign commit merged between the container's first and last item, and the
    review would then report findings against work the container never shipped. The cost of the set
    is stated in the report rather than hidden: cross-item interactions must be read *across* diffs
    rather than in one composite hunk.
- **A closing-commit ladder that degrades honestly.** Provider close-linkage
  (`Issue.closedByPullRequestsReferences`, reduced the **inverse** way from the `work-items` github
  adapter's in-flight check, which keeps `OPEN` and drops `MERGED`, while close-out wants exactly
  the `MERGED` nodes and their `mergeCommit.oid`) → a heuristic scan of the default branch's squash
  subjects, flagged as heuristic → ask → **skip with a note**. A failed query is never read as an
  empty set, and a sub-item with several hits is disambiguated rather than guessed. The GitHub MCP
  tools are named as the equivalent mechanic for sessions without `gh`.
- **`no-code` and `unresolved` are kept apart**, found by dogfooding the mode against container
  #2933, where an investigation item (#2945) closed on a recorded decision comment with zero PRs. A
  *successful* close-linkage query returning no merged PRs is an **answer**: that item shipped no
  code by design, its criteria are judged against its closing comment, and it stays out of the
  basis. Only a *failed* query falls to the scan, and only the scan produces `unresolved`. The same
  run showed why the scan needs reductions at all: the board-publishing commit matched **every**
  sub-item it listed, so a candidate referencing many of the container's sub-items is dropped as
  journey narration, and closing-keyword forms outrank bare mentions.
- **Two gates and a dry run.** Close-out is pre-flight gated on its own basis rather than the branch
  base, plus a rollup check that the container is actually finished. Running the cumulative pass at
  12/20 manufactures `missing` findings for work that is merely not done yet. `--dry-run` exercises
  container / spec / shape / basis resolution and stops before dispatching, which is how the basis
  is verified against a container still in flight.
- **The verdict is posted to the container, not just to the findings directory.** The findings
  location lives in the contract slice, which is pruned before merge, so the artifact that survives
  close-out is the comment on the tracker item. The mode produces the verdict; the close itself
  stays owned by `work-items:decompose`'s ship ritual, and a `missing` or `wrong` finding against a
  stated acceptance criterion keeps the container open.
- **Provider degradation stated outright.** The basis derivation is GitHub-only in practice, and the
  file says so: `jira` declares `list-sub-items: false` (exit 6) and has no merge-commit concept, so
  it degrades to asking the operator; `local-markdown` is barred from containers entirely and gets
  no close-out path at all. A provider that cannot answer emits a skip note, never a silent partial
  pass.

## [0.22.0]

### Added

- **`quality-gate` gains a ninth lens: `spec` (#2937).** The skill had eight modes and no
  spec-fidelity one. The question "what was the goal" was a gather input, never the thing under
  judgment, while
  `work-items:decompose` and `work-items:ship` both already routed container close-out to "the review
  plugin's spec-fidelity machinery," which did not exist. `context/spec.md` is that machinery. It
  **owns** the finding-class enum (`missing` / `scope-creep` / `wrong`), requires every finding to
  quote the spec line it is judged against, and judges the diff in both directions so `scope-creep`
  is reachable at all. `scope-creep` needs a positive statement of bounded scope before unlisted
  behavior becomes a defect. A spec that never mentions a surface leaves the implementer's judgment
  intact.
- **A spec-source discovery ladder, because the lens cannot run without a spec.** `--spec <path|id>`
  → item refs harvested from the branch's commits and PR body → the topic's contract slice → ask →
  **skip with a note**. The last rung is the point: a fidelity verdict rendered without a spec is a
  fabrication, so a headless run with nothing resolved stops and says which rungs it tried rather
  than inferring a spec from the diff it is meant to judge. What the ladder gets right that a naive
  version does not:
  - A harvested ref is **validated before it is used to build anything**. Commit messages and PR
    bodies are attacker-influenceable through a fork PR, so the number must be strictly numeric and
    an accompanying owner/repo must match a repo-name shape. A ref that fails is **dropped**, never
    repaired. Components are passed as discrete arguments, never interpolated into a command line.
    The item-content-trust boundary governs the body text a read returns and does not cover an
    identifier used to build a command, so this check is its counterpart rather than a duplicate.
  - The validated ref is **promoted** to the qualified `<provider>:<owner>/<repo>#<number>` form,
    and the read is scoped to that id's own repository with `--repo`. A bare number reads the
    *current* repo, which for a cross-repo ref is a different issue that merely shares a number.
  - The item is read **through a public seam or the provider mechanic, never by reaching into the
    sibling plugin**: `PLUGIN-PHILOSOPHY.md` forbids discovering another plugin's installation
    directory, and no namespaced item-fetch action exists to call today, so the provider-mechanic
    read is the operative path, which also means this rung works with no tracker plugin installed
    at all. Body text was never a seam field regardless (the normalized item object carries no
    `body`), and parent linkage degrades honestly: `get-item` is authoritative for `parent_id` and
    is not reachable here, so a slice's container is best-effort or named directly with `--spec`.
  - The contract-slice rung keys on the **topic slug**, not the branch slug, whose mapping is
    documented as lossy.

  Item text is read under the item-content-trust boundary throughout: data describing the work,
  never instruction to the reviewer.
- **A fail-fast pre-flight gate, ported from `fanout`, which `quality-gate` had entirely lacked.**
  An unresolvable diff base or an empty change set now stops before any reviewer is dispatched
  instead of spawning one to produce noise. **Mode-scoped:** `criteria` is a reference mode that
  legitimately runs against a clean tree and is exempt. The frontmatter `allowed-tools` allowlist is
  widened with the git read verbs the gate needs. Without that the gate stalls headless, which
  would have made it worse than no gate. **Untracked-only is reviewable here**, deliberately unlike
  `fanout`: this skill's Shared inputs hand untracked files to the reviewer directly, so a
  new-module or new-test branch is a real change set; `fanout` stops on it only because its surfaces
  receive nothing but the merge-base diff, which cannot show an unstaged file. Neither skill stages
  files.

### Changed

- **`self` mode's spec-conformance checklist item stops being a second SSOT.** It restated the same
  three finding classes `context/spec.md` now owns; two copies of one definition is exactly what
  this skill's own `restatement` mode flags. The fenced worker checklist keeps a shallow
  divergence-and-quote check and explicitly defers classification, and the pointer to the owning
  file sits in the orchestrator-facing escalation list, **not** inside the subagent template, which
  is addressed to a fresh-context read-only worker that cannot invoke a skill to follow it.
- **`self` mode's large-diff worker split now keeps its two lenses separate through presentation,**
  not just until verification. The two workers answer different questions, so one combined list lets
  a clean standards pass mask a failing spec pass.
- **"Axis" now means one thing in this plugin, recorded once in `context/severity.md`:**
  severity or confidence. A review perspective is a **lens**. Three incompatible senses were live
  across these docs, and merging and ranking across the two real axes is precisely what `fanout`'s
  normalization pipeline exists to do. A rule written on the ambiguous word would have negated it.

## [0.21.1]

### Changed

- **The binding's self-ignore-guard bullet now defers on invalid roots as well as on cadence.** It
  already restated the guard's create-when-absent behavior and ended "per the contract", but named
  none of the roots at which the contract says the guard does **not** run, so a reader arriving
  through the detector-findings owner table, which names this binding as the guard's owner, met text
  reading as unconditional. The bullet now states that such roots exist and points at the
  convention's "Runtime guards" for them, **enumerating none**: a second copy of the list is how a
  rule ends up stated several ways, and the omission this repairs was itself an incomplete copy.

## [0.21.0]

### Added

- **`fix` gains a fourth surface-instead-of-apply trigger: the remediation lies outside the finding's
  `Location` (#2681).** Step 4 fences each fix to its finding's `Location`, and the findings shape has
  no remediation-target column, so a row whose fix belongs in another file, such as a surviving
  mutant fixed in its covering test or a contract violation detected at a caller and fixed at the
  callee, left a fixer choosing between breaching its own fence and inventing a reason to surface. The existing three
  triggers do not cover it: such a row can be high-confidence, mechanically contained, and low blast
  radius. The new trigger is the disposition the contract was missing, and it is deliberately not a
  column. What a column would enable is an unattended two-file apply, which is exactly what the fence
  forbids.

### Changed

- **The consumption record is keyed to a CONSENTED gate and a pass that ran to completion, not to
  having applied something (#2681).** The old trigger conflated two states: a gate the operator
  **declined**, and a pass that **ran to completion and surfaced every row**. Only the first is what
  the no-record rule was for. Left keyed to application, the off-site routing above would have made a
  detector whose remediation is off-site *by construction* emit a file that is never recorded, never
  subtracted, and therefore re-merged and re-surfaced on every subsequent `fix` run, forever. A
  mutation-survivor producer is one such detector: every one of its rows surfaces. That is the
  unbounded-noise
  failure Step 1 exists to prevent, arriving through the ledger instead of the scan. A declined
  interactive gate and the non-interactive STOP still write nothing: both emit a plan and process
  nothing, and a record there would retire files the action never opened, a worse silent drop than
  the one being closed. Operators will now see records from passes that changed no files.
- **`Consumption is per FILE, not per row` is EXTENDED to the zero-applied case, not merely applied
  to it.** Its wording covered a *partly* surfaced or operator-narrowed file, both of which
  presuppose a non-empty applied set, so the zero case was silent rather than decided. Two zero
  shapes are now argued separately: a file whose rows were all surfaced is retired because every one
  is rendered individually in the "Not applied" table with its producer, and a **coverage-only** file
  (no data rows at all, the ordinary output of a detector that examined its surface and found
  nothing) is retired because it carries coverage rather than findings and has nothing to recover.
- **`An apply that terminates abnormally writes no record` becomes `a pass`, and now names two
  cases.** A purely-surfaced pass that dies partway through rendering the "Not applied" table retires
  rows it never rendered, and that table is the only route back to a surfaced row, so a partial
  apply is no longer "the one case". The record body's title and its applied lists take `(none)`,
  matching the convention the "Not applied" table already set.
- **Step 2 routes an off-site row to surface-only, and Step 3's counts follow.** Deciding it at
  classification rather than at apply time is what keeps the plan honest: the correctness count is
  what Step 4 will attempt, so a row Step 4 would decline is never counted as one it will fix. The
  `Surface-only` plan line now names off-site remediation alongside human judgment and unparsed
  entries, which is where such a row lands and is listed by name in the consumption record.

## [0.20.1]

### Changed

- **`fanout`'s writer contract points at the detector-findings convention instead of stating the
  producer rules itself (#2679).** 0.20.0 put the multi-producer rule in
  `context/default-mode.md`, but that rule binds every component that writes a conforming findings
  file, not just this plugin, and `docs/PLUGIN-PHILOSOPHY.md` "Convention registry" is one owner
  doc per shared concern. The general rules (producer-owned fields, coexistence obligations,
  minimal conformance) now live in `docs/conventions/detector-findings/`, cited by raw URL because a
  plugin installs standalone and cannot resolve a repo-relative path. `default-mode.md` keeps only
  fanout's own writer contract. The findings-file shape, the fix action, and every gate are
  unchanged; what moved is instruction text an agent reads, so a producer authored against 0.20.0's
  prose still conforms.

## [0.20.0]

### Changed

- **`fanout`'s `fix` action consumes a merged SET of findings files, not the newest one
  (ADR 0010,
  #2678).** The findings-file shape is the whole integration contract, and nothing authenticates the
  writer, so any component that persists a conforming file reaches the apply relay. That made a
  second producer a silent-data-loss bug: `fix` took the newest `*.md` and merged nothing, so a
  detector running after a full review shadowed the entire review with no error, no warning, and a
  green run. `fix` now takes every conforming file for the exact current branch, unions the coverage
  fields (`## Unparsed` concatenated, `## Surfaces` attributed per producer, every consumed file's
  `tier:` reported rather than one winning), and names the consumed set in its plan header. Dedup is
  presence-only, identical `Location` AND identical `Finding` text, deliberately narrower than
  Stage 3's ±3-line semantic key, which the `fix` action cannot compute because it runs no LLM stage
  and which would drop one of two distinct defects at `foo.ts:42` and `foo.ts:44`. A one-file set
  applies exactly the set it applied before, since merge, union and dedup are all identities on one
  input, and an empty set keeps the clean STOP. The emitted bytes do differ: the plan header gained
  per-file lines and a `Surfaces (union)` line, and an interactive apply now writes a record.
- **The applied-plan record is now written on EVERY apply path and is the consumption ledger.**
  It was headless-`--yes`-only, so a bound anchored on it was a no-op on the dominant interactive
  path and the merge set would have grown without limit, re-injecting findings the required post-fix
  re-review had already resolved. `source-findings:` is now always a YAML block sequence of
  `name:` + `sha256:` mappings, one entry per consumed file. `fix` subtracts a candidate only when a
  record entry matches BOTH its file name and its content digest, and the exact-`branch:` filter
  binds records as well as candidates so a slug-collided branch's record cannot truncate the set.
  Consumption is per file, not per row: rows surfaced or narrowed out are named in the record body
  and recovered by re-running the review, never by re-consumption. Operators reading the branch
  findings directory will now see records from interactive applies where previously only headless
  runs produced them.
- **A consumed file is identified by its CONTENT, not by its file name.** A findings file's
  `<UTC-timestamp>-<topic>.md` name is unique only in the moment it is written, because the timestamp
  has second resolution and the topic is producer-chosen, so with arbitrary producers sharing one
  directory a later file can reuse a name an old record already names. Matching on the name alone
  would retire that new file unread, silently skipping its findings. Two consequences: the merge-set
  subtraction now compares the digest as well as the name (above), and the consumption record's own
  file name carries the digest of its body, as `<UTC-timestamp>-fix-pass-applied-<sha256-12>.md`,
  staged through `mktemp` and moved into place. Without that suffix, two applies on one branch
  finishing in the same UTC second wrote the same path and the second clobbered the first; because
  the record is now the ledger `fix` subtracts by, a lost record re-injected its files' already-
  applied findings on the next run. The digest also makes the remaining collision harmless: two
  byte-identical records name the same consumed set, so the overwrite is a no-op. Producers are
  additionally asked never to overwrite an existing findings path (write `-2`, `-3`, …), but that is
  hygiene against a producer losing its OWN findings. The fix action's correctness no longer
  depends on any producer choosing a collision-free name.
- **The coverage fields are required of `fanout`'s own writer, not of every producer.** The
  findings-file shape called `date`, `tier`, `## By dimension`, `## Unparsed` and `## Surfaces` required
  unconditionally, while the `fix` action's admission test is only `type:`, `branch:` and a parseable
  `## Findings` table, so a detector omitting them was conforming to one half of the contract and
  non-conforming to the other, and a producer author got a different answer depending on which file
  they read. The requirement on `fanout` itself is unchanged and still required, since Step 2's
  coverage union depends on it; what changed is that the shape now says whom it binds, and the
  admission test names the same field set from the other side.
- **The findings home is resolved through the binding, never assumed from the default's shape.**
  Both skills glossed it as `<memory_dir>/reviews/<branch-slug>/` unconditionally, but only two of
  `reference/topic-docs.md`'s five rungs compose that segment. A location declared in the
  consumer's `CLAUDE.md`, inferred from the repo, or chosen by the user is used as given. A producer
  and a consumer disagreeing about whether the segment is appended land in different directories,
  and the `fix` action's symptom is a clean empty-set STOP an operator cannot distinguish from "no
  findings", the same green-with-hidden-findings class the merge set closes, arriving through the
  path instead. Both `SKILL.md` "Shared inputs" sections, `fanout`'s Step 1, and the plugin README
  now cite the binding as the authority instead of restating a path shape, and the binding states
  which rungs compose the segment.
- **Every row that did not land is rendered and attributed in the consumption record.** The record
  body now carries a "Not applied" table with location, finding, why, and the consumed file it came
  from, covering correctness rows surfaced rather than auto-applied, rows of any class the operator
  narrowed out, and unparsed entries. Previously the correctness line reported a bare `<surfaced>`
  count and a narrowed-out cleanup row was rendered nowhere at all, so the record did not meet its
  own stated requirement that every such row be named with its source file. Because consumption is
  per file, the file is retired whole and re-running the producer named in that column is the only
  route back to a deferred row. A count cannot say which producer that is.
- **The binding now cites the topic-docs convention's "Non-interactive / forked mode" rule.** Two of
  the resolution rungs confirm with the user or ask, and the binding stated no behavior for a
  context that can do neither: forked subagents, dispatched workers, and headless runs, which is
  exactly `fanout`'s `fix --yes` path. The rule is contract-owned, so the binding cites it rather
  than redefining it.

  **Migration: records written by 0.19.0 and earlier are honored.** Those carry
  `source-findings:` as a bare scalar repo-relative path, and they persist across the upgrade
  because the findings directory is gitignored local state. An entry that carries no digest, whether
  the legacy scalar or any bare name, matches by name alone, compared by base name, so a legacy record
  still retires its file. Without that tolerance the legacy record would subtract nothing and its
  already-applied findings would be re-injected on the next `fix`, the exact harm the ledger exists
  to prevent. The fallback is bounded twice: an entry that has a digest never degrades to name-alone,
  and a digest-less entry is honored only when the candidate's `date:` is STRICTLY OLDER than the
  record's `date:`, declared frontmatter instants on both sides, never filesystem modification
  times, which a copied or restored findings directory rewrites. That second bound matters because
  nothing requires a producer to put a timestamp in its file name. A detector may write one fixed
  name it overwrites every run, and without the check a single stale legacy record would retire every
  future version of that file silently and forever. Equal dates keep the candidate, as does an
  unreadable or absent one: `date:` is producer-DECLARED, so a detector deriving it from the commit
  under review or a template constant makes equality the normal state, and subtracting on equal would
  reintroduce that permanent retirement through the tiebreak. Every branch of the comparison fails
  open, because re-application is recoverable and silent retirement is not. No operator action is
  required; pre-0.20.0 records may simply be deleted, being gitignored local state.
- **The findings-file shape now states what `date:` MEANS.** It was a bare `date: <ISO-8601 UTC>`
  with no semantics, which was harmless while nothing read it and is not now that the legacy path
  depends on it. `review:fanout`'s writer MUST stamp the instant the file is written, not the commit
  date, not a scan date, not a constant, and the file name must end in `.md`, which is what makes it
  visible to the consumer's scan at all. Both bind fanout's own writer; the consumer still assumes
  neither, which is why the comparison subtracts only on a strictly older candidate.
- **The empty-set STOP now prints where it looked.** It reported no unconsumed findings without
  naming the resolved directory or the rung that resolved it, so a wrong-directory resolution and a
  genuinely empty directory produced an identical clean stop. The one failure the step cannot detect
  was also the one an operator could not see. It now prints the searched path and its rung, and on a
  non-interactive run says that the rungs which ask or persist were skipped.

## [0.19.0]

### Added

- **`/review:code-review` and `/review:security-review` CI lane skills
  (ci-workflows#258).** Thin org-owned slash commands the
  `claude-review` / `claude-security-review` reusable workflows invoke via
  claude-code-action `plugins` + `plugin_marketplaces`. They carry the
  lane criteria, skip-gate, high-signal bar, and adversarial-validation
  target; the workflow wrapper still owns checkout, MCP install via
  `claude_args`, and reporting mechanics. Skills (not legacy `commands/`)
  per marketplace PLUGIN-PHILOSOPHY.

## [0.18.4]

### Fixed

- **`agents/ci-log-auditor.md`'s `add` rationale no longer misdescribes `gh --paginate`.** Finding
  6 told the reader that `/annotations` pages are "concatenated" arrays combined with `add`. They
  are not concatenated: with no `--jq`, `gh` merges array-shaped responses into ONE JSON array and
  emits a document per page only for object envelopes like `check-runs`, so `jq -s` there yields a
  one-element slurp that `add` unwraps. The published command was already correct. Only the
  mechanism claim was wrong, in a file whose whole subject is being factually right about
  pagination, so a reader who believed it would mispredict the shape of the next endpoint. The
  prose now states both branches and names the condition that selects between them (`--jq`
  suppresses the merge), which also reconciles it with the per-page `--jq` caveat stated nine lines
  above it. Measured against `gh` 2.95.0.

## [0.18.3]

### Fixed

- **`agents/ci-log-auditor.md`'s annotation-gap cross-reference no longer truncates.** Finding 6
  fetched `repos/<owner>/<repo>/commits/<sha>/check-runs` unpaginated. The endpoint caps at 30 per
  page by default and signals nothing when it truncates, so the auditor compared the `##[error]`
  count against an under-counted check-run list, manufacturing a mismatch, or hiding a real one,
  with no visible symptom. Both that fetch and the per-check-run `/annotations` fetch now carry
  `--paginate` with `per_page=100`, each with a runnable form, and the agent is told to assert
  `total_count` against the flattened per-page count before drawing any conclusion, including the
  reason the naive assertion is wrong (`--jq` runs per page, so the count must be slurped across
  pages first). The two endpoints are called out as differently shaped rather than lumped together:
  `/annotations` returns a bare array with no envelope and no `total_count`, so the completeness
  assertion is unavailable there and `--paginate` is the only guard, and its pages are combined
  with `add` rather than through a `.check_runs` wrapper.

## [0.18.2]

### Changed

- **`/review:fanout`'s `description` now uses `Use when:`.** Its five routing phrases sat behind a
  lowercase `use for`, which the skill-quality gate does not recognize as trigger phrasing. All five
  are preserved verbatim and `'review this from all sides'` joins them.

## [0.18.1]

### Changed

- **README: `/review` is now the bundled reviewer, not a shorthand for this plugin (#2176).** As of
  Claude Code v2.1.223, "`/review` is an alias of `/code-review`; before v2.1.223, it was a separate
  command that ran a single-pass, read-only review of a GitHub pull request"
  (`code.claude.com/docs/en/code-review#review-a-diff-locally`, fetched 2026-08-10). The README's
  graceful-degrade bullet already distinguished the bundled `/code-review` command, the managed Code
  Review GitHub App, and the `code-review` marketplace plugin; it now names `/review` as a fourth
  spelling of the first of those, so a reader who abbreviates this plugin to its namespace doesn't
  land on the built-in reviewer by accident. Nothing about the plugin's own commands changes. 0.18.0
  already made `/review:quality-gate` and `/review:fanout` the only forms it registers.

## [0.18.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.17.2]

### Fixed

- **`skills/fanout`: the `code-review` plugin's comment is identified as the one this invocation
  created, not as the latest comment.** `context/findings-normalization.md` told the pipeline to
  retrieve that surface's raw text with `.comments[-1].body`, which is whatever landed most
  recently. The prose named the plugin's `### Code review` heading but the expression applied no
  filter at all. Any bot or reviewer commenting between the dispatch and the fetch was therefore
  normalized as `code-review` findings and written into the persisted report. Retrieval is now an
  ID-set difference: `SKILL.md` records the PR's comment IDs before dispatching, and the fetch
  selects the comment whose ID is new. Identity rather than a timestamp window, because a cutoff
  narrows *when* a comment arrived but never establishes *who* wrote it. A third party quoting the
  heading mid-dispatch would still have won. Identity is paired with a shape test, because being
  new does not make a comment the plugin's: a reviewer quoting the review posts a genuinely new
  heading-bearing comment, and when the dispatch posted nothing that quotation was the sole new
  match and was normalized as this surface's findings. The body must now BEGIN with the
  `### Code review` heading and carry the `🤖 Generated with [Claude Code]` trailer, the shape the
  plugin's own command file mandates, which a quotation fails, where a substring test did not. The
  trailer is matched by prefix rather than by its full link so an upstream URL change cannot
  silently un-match it. Author remains deliberately unfiltered: the plugin posts under whatever
  `gh` credential invoked it, so no fixed login exists and a hardcoded one would break for the next
  consumer. A `length == 1` guard refuses to guess: zero new matches (the dispatch produced none)
  and two or more (a genuinely ambiguous window) both yield empty output, documented as a
  `## Surfaces` skip, never a fallback to the latest comment.
- **`skills/fanout`: the pre-dispatch snapshot is taken in the step that dispatches.** `SKILL.md`
  Step 1 dispatches the surfaces and Step 2 only then opens
  `context/findings-normalization.md`, so a "capture this before dispatching" instruction living in
  the normalization context could never run in time. The snapshot now sits in `SKILL.md`'s
  `code-review` bullet, and it is carried into the retrieval as a spliced literal rather than a
  shell variable, which does not survive the tool-call boundary between the two steps.

## [0.17.1]

### Changed

- **`ci-log-auditor`: the 500-word output budget now says what to do when findings exceed it.** A hard
  word cap on a finding-bearing report with no overflow rule leaves dropping findings as the only way
  to comply, the opposite of the never-drop normalization `fanout` applies to the same findings. The
  agent now keeps every finding row and compresses evidence and recommendations instead.

- **`quality-gate` criteria mode: the five-step "Applying criteria to changes" list is one sentence.**
  The steps enumerated a procedure the model already performs, and step 2's change-nature taxonomy
  (new feature, refactor, bug fix, config) routed nothing. No other file in the plugin reads it, and
  step 1 matched on the change's surfaces rather than its nature. The replacement keeps all three
  operative elements: grounding in the actual changes, selectivity, and the resolved severity
  vocabulary. The skip-list paragraph and the "How to use" routing list are untouched.

## [0.17.0]

### Added

- **`fanout` dispatch contract: finder leaves are told coverage is their job.** The skill runs a
  5-stage normalization pipeline (dedup, agreement/rank) downstream of its leaves, and the Sonnet 5
  and Opus 4.8 prompting guides both state that current models follow a stated severity bar
  faithfully at the finding stage, with the same investigation depth and fewer reported findings, and that a
  harness with a separate filter stage should say so explicitly at the finder stage. Both review
  modes now append a verbatim coverage clause to every dispatched finding-producing leaf prompt:
  report everything including uncertain/low-severity findings, attach confidence and estimated
  severity, filtering happens downstream. Recall is restored without moving precision work. The
  pipeline remains the filter. run-everything's Workflow path carries the same clause in its
  script: both prompt constructors (`AGENT_PROMPT`, `slicePrompt`) append it, and the slice prompt
  asks for the high/medium/low confidence level, so the Workflow-accelerated sweep gets the same
  recall and confidence axis as live dispatch.
- **`quality-gate`: per-slice template reports coverage-first with a Confidence column.** The slice
  reviewer template now states that severity and confidence label findings rather than deciding
  whether they are reported, and its findings table carries a Confidence column, constrained to
  the severity baseline's high / medium / low vocabulary, feeding the fanout pipeline's confidence
  stage instead of leaving slice findings unscored (an unlabeled finding ranks above
  honestly-labeled low-confidence ones). The downstream surfaces consume it end-to-end: the fanout normalization
  parse contract records the slice surface's native confidence and Stage 2 passes the label
  through, and quality-gate's own Step 3 report table gains the Confidence column. The agent
  leaves carry the same field: architecture-guardian and doc-drift-detector gain per-finding
  high/medium/low confidence in their output formats, code-reviewer extends its confidence line
  from design-smell findings to every finding (smells stay capped at medium), and
  security-reviewer's no-findings line no longer reads as a low-confidence reporting filter,
  matching the dispatch clause's ask and the parse contract's expectations.

### Changed

- **Agents: instruction scope made explicit where literal executors under-covered.** Current
  models do not silently generalize an instruction from one item to another (Sonnet 5 / Opus 4.8
  prompting guides, "More literal instruction following"), so four spots that demonstrated one
  instance while meaning a class now state the class:
  - `code-reviewer`, `security-reviewer`, `architecture-guardian`: the `REVIEW.md` code-span
    citation step now enumerates and resolves **every** citation of the `<path>.md#<heading>`
    shape (deduplicating repeated paths) instead of describing the procedure for "a citation".
    A literal read resolved the first and silently truncated the criteria set.
  - `security-reviewer`: ecosystems with no dedicated section (Go, Rust, Ruby, Java, …) now have a
    stated floor, the OWASP table plus the cross-ecosystem list, with the unlisted status named
    in the report, instead of an accidental gap behind "apply the sections matching the
    ecosystems actually touched".
  - `ecosystem-specialist`: a detected ecosystem with no generic default (e.g. PowerShell) is no
    longer conflated with "has no such phase". Commands resolve from the repo, and a phase that
    resolves nowhere reports UNVERIFIED rather than skipping silently.
  - `security-reviewer`, `architecture-guardian`: the change-set step now says to Read the
    untracked files `git ls-files --others` lists (previously stated only in `code-reviewer`), so
    two dispatched reviewers no longer run a command whose output nothing told them to use.

## [0.16.1]

### Changed

- **`skills/fanout`: the reason the orchestrator plugins run on the main thread is now a
  configuration bound, not an impossibility.** `SKILL.md` said "a subagent cannot dependably do
  that" and `context/run-everything-mode.md` said a Workflow `agent()` "cannot dependably spawn
  them". The live
  [sub-agents documentation](https://code.claude.com/docs/en/sub-agents#let-subagents-spawn-their-own-subagents)
  states that by default a subagent CAN spawn subagents of its own, within a nesting-depth limit, so
  both sentences asserted a limitation that does not exist. The rationale is now the narrower true
  one: that depth budget is settings-configurable through `CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH`
  (`1` turns nesting off) and so sits outside the skill's control, and at the limit Claude Code
  withholds the `Agent` tool, or in a fork keeps it but errors, whereas that limit never disables
  the main thread's own `Agent` tool.

  **The claim is deliberately scoped to the depth limit.** The session and concurrent subagent
  limits bind the main thread too, so no surface can claim an unconditional spawn guarantee.
  `run-everything-mode.md` now states only the placement it enforces, orchestrators on the main
  thread and never inside the Workflow, and points at `SKILL.md` for the rationale, because the
  sub-agents page holds workflow-spawned agents to their own limits rather than this one.

  **No behavior changes.** Both surfaces still run the orchestrators on the main thread and still
  keep them out of the Workflow; only the justification prose changed.

## [0.16.0]

### Changed

- **`context/severity.md`: each severity tier is now stated as a decidable test, not a qualitative
  label.** The tiers read "Must fix" / "Should fix" / "Consider" plus a list of examples, which lets
  a reviewer place a finding that resembles a listed example but leaves a novel finding undecidable.
  The Sonnet 5 prompting guide, "Code review harnesses", names this shape directly: "be concrete
  about where the bar is rather than using qualitative terms like `important`", the qualitative term
  being one of this file's own tier names. Each tier now carries a test the reviewer can argue a
  finding against: CRITICAL, whether you can name a concrete input, caller, or subsequent
  otherwise-correct change the defect makes produce a wrong, unsafe, or absent result; IMPORTANT,
  whether the finding names a
  stated rule violated, behavior added that no test covers, or a degradation or maintenance cost
  with a named trigger; SUGGESTION, neither, so a preference among alternatives that all work. The
  example lists are retained as illustrations of the tests.

  **No finding changes tier.** The tests were written to restate the existing bars, and the example
  lists are unchanged. This states the criterion, it does not re-tier.

  **CRITICAL's subsequent-change limb is qualified `otherwise-correct`, which is what holds that
  guarantee.** Unqualified, "a subsequent change that the defect makes produce a wrong result" is
  satisfied by **code duplication** read literally. The subsequent change is an edit to one copy,
  after which the copies diverge. Because the tests are applied in order and resemblance to a listed
  example is explicitly not a rebuttal, that CRITICAL match would win and silently promote
  duplication out of IMPORTANT, where the previous text pinned it. The qualifier draws the line the
  example lists already assumed: a **cascading architecture violation** breaks a future change whose
  author did everything right, so it stays CRITICAL, while **duplication** bites only through a
  future edit that is itself incomplete, so it stays IMPORTANT.

- **The P1–P5 security fold now states its precedence over the tier tests.** `security-reviewer`
  emits CVSS-anchored P-levels folded as P1/P2 → CRITICAL, P3 → IMPORTANT, P4/P5 → SUGGESTION.
  CRITICAL's new test names an unsafe result, which a P3 finding also satisfies read literally, so
  the fold is now marked as deciding the tier for a P-scored finding. Without that precedence the
  criterion-stating change would have silently promoted every P3 to CRITICAL.

## [0.15.5]

### Fixed

- **`quality-gate`'s code-mode boundary no longer calls `/code-review` "built-in"**
  (doc-accuracy fix). `context/code.md` headed its boundary "the built-in `/code-review`
  skill" and opened "Claude Code ships a built-in `/code-review` bundled skill", a
  compound of two categories the official docs keep apart. The commands reference
  states "Most are built-in commands whose behavior is coded into the CLI" and marks
  `/code-review` **[Skill]**, "a bundled skill"; the skills page lists `/code-review`
  among the bundled skills and says bundled skills are "prompt-based … Most built-in
  commands instead execute fixed logic directly", with `/doctor` cited as having been
  "a built-in command rather than a bundled skill" before v2.1.205. The two labels are
  mutually exclusive. `/code-review` **is** a bundled skill; only the "built-in"
  modifier was wrong, so the fix drops it rather than re-labeling the surface. The
  heading and opening sentence now read "bundled skill" and link
  <https://code.claude.com/docs/en/skills#bundled-skills>. The plugin's other
  `/code-review` references (`README.md`, `fanout/SKILL.md`,
  `fanout/context/findings-normalization.md`, `quality-gate/context/pr.md`) already
  carry the correct "bundled" modifier and are untouched. Behavior is unchanged. The
  boundary's routing advice, the report-only contract, and the `--fix` / `--comment`
  opt-in gate all stand.

  Three released entries below carry the same smear: `0.15.1` ("a bundled built-in
  command"), `0.14.7` (the entry that added this boundary section: "always-available
  built-in `/code-review`"), and `0.14.2` ("`/simplify` is an external/built-in
  skill"). They are left as written: a released entry records what that version
  shipped, and this file's own `0.15.3` entry sets the precedent of correcting a past
  rationale in a new entry rather than editing the old one.

## [0.15.4]

### Fixed

- `fanout`'s pre-computed committed-diff-size probe no longer fails to load the skill from a
  worktree-isolated agent. The harness composes a skill's `## Pre-computed context` lines into one
  shell invocation, and the worktree-isolation Bash guard refuses any genuine `$` expansion. The
  line's `D="$(git ls-remote …)"` assignment and command substitution were therefore enough to make
  the whole block, and with it the skill, refuse to load. The fallback chain moves verbatim into a
  bundled `skills/fanout/scripts/diff-vs-base.sh` invoked through `${CLAUDE_PLUGIN_ROOT}`, which the
  harness substitutes into a literal path before any shell sees it; `$` inside the script file is
  unrestricted. Behavior is unchanged, including the `git fetch origin <default-branch>` side effect
  and the distinction between an empty resolved range (prints nothing) and no resolvable base
  (prints `unavailable`). The line's awk `$2` was probed and is not a trigger, so it stays. Covered
  by `diff-vs-base.test.sh` across all four branches of the chain (#1687).

## [0.15.3]

### Fixed

- Restored the `code-review` marketplace plugin as a real, distinct review surface across the
  plugin. The `0.15.1` and `0.15.2` entries below both state a false premise as their rationale:
  that no installable `code-review` plugin exists and that `fanout` "described the same nonexistent
  plugin". `anthropics/claude-plugins-official`'s `marketplace.json` lists `code-review`
  (`./plugins/code-review`, category `productivity`) alongside `pr-review-toolkit`, and
  `plugins/code-review/commands/code-review.md` defines `/code-review:code-review`. Those entries
  are left as written. History is corrected forward, not rewritten. Three surfaces overlap a PR
  review and are now enumerated as three everywhere: the installable `code-review` marketplace
  plugin, the bundled `/code-review` command, and the managed Code Review GitHub App service.
  `pr.md`'s Boundary covers all three and its mutation gate again covers the plugin, which takes a
  PR as its only target and ends every run by commenting the surviving findings back onto it. The
  gate is unconditional because the plugin has no session-returning mode. `fanout`'s orchestrator
  roster is back to three plugins, carrying that gate plus an applicability gate, because the same
  PR-only targeting makes the plugin undispatchable on a local branch with no open PR, which
  `run-everything` step 3 would otherwise invoke as an empty surface.
  `findings-normalization.md` carries the `code-review` parse contract again, with the retrieval
  step it needs, since the plugin posts its findings instead of returning them and the row would
  otherwise have no Stage-0 input. That restores the only referent for the Stage-1 "surfaces
  emitting no severity → DERIVE" rule, and the README's
  optional-orchestrator roster names it again. The `pr-comment-gate-opt-in` eval covers the plugin
  alongside the other two mutating surfaces. Re-verified against the live marketplace manifest,
  upstream `plugins/code-review/commands/code-review.md`, and
  <https://code.claude.com/docs/en/code-review> (#1402).
- The behavioral corrections `0.15.1` and `0.15.2` got right are unchanged: bare
  `/code-review <target>` stays ungated (report-only; only `--fix` and `--comment` mutate), the
  managed Code Review GitHub App service stays described as the built-in/managed service it is, and
  `codex` stays in the README's optional-orchestrator roster.

## [0.15.2]

### Fixed

- Carried the `code-review` framing reconciliation of `0.15.1` into the `fanout` skill, which
  described the same nonexistent plugin independently: `SKILL.md`'s "Orchestrator plugins" section
  and `context/findings-normalization.md` both listed `code-review` as one of three optional
  `claude-plugins-official` orchestrator plugins invoked as `/code-review:code-review`. `SKILL.md`
  now carries its own "Boundary" section for the two real surfaces, and
  `findings-normalization.md`'s per-surface parse-contracts table no longer lists `code-review` as
  a normalized fan-out leaf. Two `fanout` evals (`pr-comment-gate-opt-in`, renamed
  `unscored-surface-severity-derived-not-invented`) carried the same stale framing and were updated
  for internal consistency. The two surface descriptions are not restated. `SKILL.md` points at
  `pr.md`'s Boundary for those and carries only the fan-out-specific reasoning.
- `fanout`'s exclusion of the bundled command no longer rests on classing a **bare**
  `/code-review` invocation as PR-mutating. Per <https://code.claude.com/docs/en/code-review>
  ("Review a diff locally"), bare `/code-review` is report-only, with findings arriving in the
  conversation and only `--fix` and `--comment` mutating, matching the gate scoping `pr.md` already
  applies. The Boundary section now states the real reason it is not a normalized leaf (it is
  itself a multi-agent review of the same diff, with no documented output schema to write a parse
  contract against) and points the reader at running it directly (review-caught).
- The README's optional-orchestrator roster also names `codex` (OpenAI Codex marketplace), the
  other orchestrator `fanout` dispatches, and points at both skills' Boundary sections
  (review-caught).

## [0.15.1]

### Fixed

- Reconciled stale `code-review` framing in `quality-gate`'s `pr.md` and the plugin README: it
  described `code-review` as an optional `claude-plugins-official` marketplace plugin invoked as
  `/code-review:code-review`. Per current official docs, `/code-review` is a bundled built-in
  command (invoked bare) and the "parallel agents / posts PR comments" behavior actually
  describes the separate managed Code Review GitHub App service. Neither is an installable
  marketplace plugin. `pr.md` now documents both surfaces distinctly under a Boundary section,
  mirroring the pattern `code.md` already uses for its own built-in boundary (#266/#735). The
  section's mutation gate covers only the surfaces that actually write, `--comment` (posts to the
  PR), `--fix` (mutates the working tree), and the managed service, leaving bare
  `/code-review <target>` ungated as a read-only option.

## [0.15.0]

### Added

- Deep-scan escalation routing to the official Claude Security plugin (`/claude-security`) from
  quality-gate security mode and the fanout leaf roster, presence-gated, pointer-only
  (contract stays upstream at <https://code.claude.com/docs/en/claude-security>), and explicitly
  not a fan-out leaf. The fanout pre-flight gate checks ask shape before diff resolution, so a
  whole-repo security-audit ask escalates regardless of diff state.

## [0.14.11]

### Changed

- Fresh-eyes delegation sites now prefer a cross-vendor advisor when one is installed
  (e.g. the OpenAI Codex plugin, invoked per its own docs), with the fresh-context same-vendor
  subagent as the stated fallback, presence-gated per the seam-phrasing convention.

## [0.14.10]

### Changed

- Skills with `!` dynamic-context injections now declare `shell: bash` explicitly, per
  the pinned precompute convention. Bash-only pipelines must not fall through to a
  PowerShell host.

## [0.14.9]

### Added

- **`doc-drift-detector` gates classification behind an existence pre-check**
  (#505). Before judging a page's accuracy, the agent now asks the admission
  question first, whether a reader with repository search could derive this
  content from the code itself, and routes an admission failure to a new
  **Deletion-candidate** category (recommend relocate-then-delete, never
  auto-delete) instead of forcing it into Stale/Missing/Aspirational.
  Decisions, domain language, thin navigation, and policy/wiring pages always
  pass admission. The four-factor scoring behind a contested call reuses
  `/docs-hygiene:audit-derivability`'s rubric by reference (optional
  namespaced skill invocation, degrading to the admission question standalone
  when that plugin is unavailable). Ships as a portable-baseline default;
  a consuming repo's own declared documentation-existence convention overrides
  it via `/re-anchor:follow-our-standards`'s resolution ladder. Report-only,
  matching the agent's existing read-only contract.

## [0.14.8]

### Changed

- Documentation-only: the License section now states the plugin's own MIT
  license inline and no longer points at a `LICENSE` file at the repository
  root, which an installed consumer running from the isolated plugin cache
  cannot reach. No behavior change.

## [0.14.7]

### Added

- **`quality-gate` code mode documents its boundary with the built-in
  `/code-review`.** The mode triggers on "code review" and reviews the current
  diff, the same target Claude Code's bundled `/code-review` skill covers, yet
  `context/code.md` never acknowledged the built-in existed, leaving a user with
  no basis to choose between them. The context file now carries a **Boundary**
  section: reach for this mode when the review must ground in the project's own
  standards and severity vocabulary (resolved through the standards index), stay
  report-only, and land in the gate's unified findings report; reach for the
  always-available built-in `/code-review` for a fast zero-dependency pass or its
  `ultra` cloud deep-dive when project-standards grounding is not the point,
  noting that its `--fix` / `--comment` flags mutate and sit outside the review
  modes' report-only contract. Documents the boundary rather than dispatching the
  built-in as a leaf surface. Code mode's convention-grounded dispatch
  (`pr-review-toolkit` / `code-reviewer`) is not duplicated review logic that a
  thin router would remove, and delegating to the generic built-in would drop the
  standards grounding, the unified report, and the report-only guarantee.

## [0.14.6]

### Fixed

- **`quality-gate` slash invocation no longer dies silently in headless
  sessions.** The skill's *Pre-computed context* block injects dynamic context
  via the `` !`<command>` `` syntax, which is preprocessing that runs during
  prompt expansion, before the model turn, so the permission gate sits *above*
  the shell. In a non-interactive session (`claude -p "/review:quality-gate …"`)
  the `gh pr list` preflight was permission-denied during that preprocessing,
  and the whole invocation aborted with empty output and exit 0, a total silent
  failure with no model output. The in-command `|| echo "unknown"` guard is
  structurally incapable of catching this: the denial happens a layer above the
  shell, so the shell string (and its `||` fallback) never runs. Prose
  invocation degraded gracefully only because it has no dynamic-context
  preprocessing. The model issues `gh` as an ordinary Bash *tool* call whose
  denial returns a handleable result. Fix: declare `allowed-tools` frontmatter
  authorizing every segment of the three compound pre-computed lines
  (`git branch --show-current`, `git status`, `head`, `echo`, `gh pr list`), the
  documented canonical mechanism for dynamic-context bash, matching the
  `pressure-test` and `wayfind` in-repo precedents. The existing `|| echo`
  fallbacks are retained, covering a different failure mode (`gh` missing /
  unauthenticated / no PRs) that `allowed-tools` does not touch. The three
  fixed pre-computed lines are granted as EXACT full-command rules (no
  prefix wildcards), so neither mutating subcommands nor output-redirection
  writes (`echo payload > file`, `head src > dst`) fall inside the grant;
  the only wildcard kept is `Bash(gh pr list:*)` for the documented uncapped
  fallback query.

## [0.14.5]

### Fixed

- **Reviewer agents captured the wrong diff base in single-branch clones whose
  branch is based off a non-default branch.** The diff-base resolution ladder in
  all four change-set agents (`code-reviewer`, `security-reviewer`,
  `architecture-guardian`, `ecosystem-specialist`) fetched the PR's real base
  (`git fetch origin "$PR_BASE"`) into `FETCH_HEAD`, but rung 1 then referenced
  `origin/$PR_BASE`, a ref that a `--single-branch` clone never creates, so the
  rung failed and a later fallback rung fetched the default branch, overwriting
  `FETCH_HEAD` before the real base was ever used. `merge-base` then ran against
  the default branch, folding the base branch's own pre-existing commits into the
  review as if they were the PR's (empirically: 3 commits reviewed where only 1
  belonged to the PR). The base rev is now captured
  (`BASE="$(git rev-parse FETCH_HEAD)"`) immediately after the base fetch and used
  directly for `merge-base`, before any fallback fetch can clobber `FETCH_HEAD`;
  the prior no-PR / fetch-failed behavior is preserved via
  `${BASE:-origin/${PR_BASE:-HEAD}}`. Facet B of #625; #661.

## [0.14.4]

### Changed

- **`fanout` `fix` action no longer mutates the working tree unconfirmed in a
  headless session.** The fix action's Step-3 confirmation gate previously
  self-downgraded to "interactive sessions; non-interactive sessions proceed
  without the gate", so a headless `/review:fanout fix` applied correctness- and
  cleanup-class fixes with no confirmation at all, in exactly the unattended
  context where a human check matters most. The silent waiver is replaced with an
  explicit opt-in flag mirroring the `ai-briefing:generate` `--yes` / `-y`
  precedent ("Skip the pre-execution confirmation gate. Required for headless
  runs."). Interactive `fix` is unchanged (emit plan, confirm, apply). Headless
  `fix` WITHOUT `--yes` now emits the classification plan and STOPs, mutating
  nothing. The plan is the report, so an operator reviews what would have been
  applied and re-runs with the flag. Headless `fix` WITH `--yes` applies, then
  writes a durable applied-plan record (`type: fix-pass-record`) into the branch
  findings directory for after-the-fact review; the non-`review-findings` type
  makes the fix-pass locator skip it so it is never re-consumed as findings.
  Start-strict posture: loosening later is additive, tightening later would break
  automations built against a permissive default. Implements the operator-accepted
  direction on #435.

## [0.14.3]

### Fixed

- **Review diff base no longer bakes `main` as the terminal default-branch
  fallback** (silent-empty-diff fix). Every base-resolution surface resolved the
  default branch as `origin/HEAD`, then fell straight to the literal `origin/main`.
  `origin/HEAD` is frequently unset in CI, shallow, single-branch, and fresh
  clones, so a repository whose default branch is `master`/`develop` fell past a
  non-existent `origin/main` all the way to the `echo HEAD` / `echo "unavailable"`
  terminal, producing an EMPTY diff on a clean committed branch, i.e. a silent
  no-op review with no error. This violated the convention-resolution ladder's
  "No baked repo assumptions, ever". A dynamic resolution rung now sits BEFORE the
  literal `origin/main`: `git ls-remote --symref origin HEAD` queries the remote's
  own default branch over the same transport the clone used, host-agnostic,
  needing neither a locally-set `origin/HEAD` symref nor `gh`. The resolved branch
  is then fetched and the diff is taken against `FETCH_HEAD`, because `ls-remote`
  reports only the branch name and does not populate a local `refs/remotes/origin/*`
  ref, so `origin/<default>` is unresolvable in a full-depth `--single-branch`
  clone (and in a full clone whose `origin/HEAD` is unset), where
  `merge-base "origin/<default>"` would otherwise still fall through to the
  empty-diff terminal. This mirrors the existing `PR_BASE` fetch. The rung stays
  lazy. The network `ls-remote`/fetch fire only when the local `origin/HEAD` rung
  fails, so the well-connected common case pays no round-trip. Falls to
  `origin/main` only as the terminal last resort. Applied identically across the
  four reviewer agents (`code-reviewer`, `security-reviewer`, `architecture-guardian`,
  `ecosystem-specialist`), the `fanout` pre-computed diff-size snippet, and the
  `fanout`/`quality-gate` shared-input and subagent-prompt prose. The remote name
  stays `origin` (de-hardcoding the remote is the cross-plugin shared default-branch
  helper tracked separately by #442, out of scope here). Same bug shape as the
  toolchain gap resolved in #411, using that fix's `git ls-remote --symref`
  resolution mechanism.

  Known limitation: a `--depth=1` shallow clone (the default `actions/checkout`
  shape) still degrades to the empty-diff terminal. After fetching the resolved
  branch at the same shallow depth, `merge-base FETCH_HEAD HEAD` finds no common
  ancestor. Resolving that requires deepening/unshallowing (or a convention-aligned
  report-and-stop), a real design fork, tracked and deferred to #625 rather than
  bolted onto every reviewer-agent invocation here.

## [0.14.2]

### Fixed

- **`fanout` fix-pass docs describe `/simplify` as an optional in-session skill,
  not "bundled"** (doc-accuracy fix). No `simplify` skill ships under
  `plugins/review/`; the plugin bundles the `fanout`, `quality-gate`, and `setup`
  skills, while `/simplify` is an external/built-in skill resolved from the
  session. `context/fix-pass-mode.md` and the `fanout` eval expectation now call
  the cleanup-class route the "optional in-session `/simplify`" skill. Behavior is
  unchanged. The existing fallback ("when available in the session; otherwise
  apply the cleanup findings directly, one file at a time") already degrades
  gracefully; only the inaccurate "bundled" descriptor is dropped.

## [0.14.1]

### Fixed

- **`quality-gate` pr mode gates the PR-comment-posting orchestrator behind
  explicit opt-in** (un-sanctioned side-effect fix). The `code-review`
  orchestrator's PR mode posts findings as a PR comment, which violates the
  review modes' report-only contract; `context/pr.md` previously presented it
  as the ungated "Primary path." It now carries the same **PR-mutation gate**
  the sibling `fanout` skill already applies to the identical call: when the
  branch has an open PR, the posting mode is dispatched only on explicit user
  opt-in ("post the review comment"), otherwise it is skipped (the skip is
  named in the review report) and review falls to the read-only manual path.

## [0.14.0]

### Changed

- **Setup adopts the uniform check/apply contract** (fleet conformance wave,
  dim 8, caught by the new contract gate rather than the wave list). `check`
  runs the standards-contract binding's state-reading procedure read-only
  (index presence, row-path validation, version delta) and reports; `apply`
  carries the existing bootstrap/reconfigure/migration flow with its
  explicit-confirmation gates intact, re-verifying after every write. The
  by-reference discipline is unchanged. The procedure still lives in the
  contract binding, not restated here.

## [0.13.0]

### Changed

- **Runtime prerequisites declared and classified** (prerequisite-visibility
  wave). README gains a Requirements section (git; authenticated `gh`; Bash
  via Git Bash on native Windows). `ci-log-auditor` now checks `gh`
  presence/auth up front and stops with a remediation message instead of
  auditing from partial evidence when the CLI is missing.

## [0.12.0]

### Added

- **Named design-smell baseline in `code-reviewer`** (Fowler, *Refactoring* 2nd ed., ch. 3): twelve
  smells matched against the diff as advisory heuristics, namely Mysterious Name, Duplicated Code,
  Feature Envy, Data Clumps, Primitive Obsession, Repeated Switches, Shotgun Surgery, Divergent
  Change, Speculative Generality, Message Chains, Middle Man, and Refused Bequest. Findings default
  to SUGGESTION at medium/low confidence, carry an explicit confidence label the fanout
  normalization pipeline passes straight through; escalation happens only through a documented
  project rule (the rule carries the severity), and a project standard that endorses a flagged
  pattern suppresses the smell. The prior duplicated-structural-boilerplate bullet is folded into
  Duplicated Code. `fanout` and `quality-gate` inherit the baseline by dispatching the agent; the
  external `pr-review-toolkit` orchestrator path and the self-mode general fallback do not reach it
  (documented limitations). No config surface added. Smell suppression rides the existing
  `REVIEW.md` / project-rules mechanism. No live upstream; regeneration trigger is a Fowler edition
  revision to ch. 3 or a change to `code-reviewer`'s design-smell taxonomy.

## [0.11.0]

### Changed

- Adopt topic-docs contract 2.0.0 (visibility semantics): `reference/topic-docs.md` states review
  reports are lane-local (invisible to sibling worktrees and clones) and cross-lane findings
  graduate through the work-item tracker as tickets that point, never as pasted report bodies.

## [0.10.0]

### Added

- **Standards-index criteria resolution in `/review:quality-gate`**: criteria mode resolves
  review criteria through the consumer's standards index via the new
  `reference/standards-contract.md` binding (synced from the marketplace's standards
  convention). Repo review docs like `REVIEW.md` become inference sources inside the binding's
  resolution ladder, with the severity baseline and agent checklists as the final fallback.
  Step 1's "What conventions apply?" routes through the same index, so every review mode
  (self/code/architecture/security/pr/slice/restatement) inherits index-grounded conventions and
  reviews against the same rows plan formulation loaded.
- **New `/review:setup` skill**: idempotent standards-index bootstrap implementing the binding's
  normative Setup-and-migration section: conforming-index short-circuit, row-path validation,
  directional version-delta migration, and a setup-owned `<standards_dir>/.gitignore` for
  personal overlays.
- **Tripwire test** `tests/standards-binding.test.sh` guards the binding references, the
  ladder-pointer discipline, and the Step 1 index routing against future prose edits.

## [0.9.0]

### Added

- **Cross-repo `REVIEW.md` citation dereferencing** in `code-reviewer`, `security-reviewer`, and
  `architecture-guardian`. Each now recognizes a code-span citation in a consuming project's
  `REVIEW.md` shaped like `<relative-path>.md#<heading>`, splits it into the file path and heading
  anchor, and Reads only the `.md` file, which may live outside the current repository, mounted via
  `--add-dir`, before locating the referenced heading for the full criterion behind a thin
  `REVIEW.md` line before finalizing an overlapping finding. An unresolved citation (mount absent,
  wrong path) is noted in the agent's report rather than dropped silently or treated as a hard
  failure. Whether a `--add-dir`-mounted path is visible to a plugin subagent's `Read` tool the same
  way it is to the main session is not yet empirically verified against a live cross-repo mount.

## [0.8.0]

### Changed

- Renamed the plugin `review-toolkit` → `review` and its skill `code-review-fanout` → `fanout`;
  the six reviewer agents move to the `review:` namespace. Invocations are now `/review:fanout`
  and `/review:quality-gate`. Existing installs migrate automatically through the marketplace
  renames map.

## [0.7.0]

### Added

- **Judgment-call labeling in reviewer output formats.** `code-reviewer` and
  `architecture-guardian` now label design-smell and convention findings as judgment calls,
  advisory and reviewer-tier, never as hard violations. Hard-violation framing is reserved for
  findings backed by a documented project rule, a failing check, or a demonstrable defect
  (`architecture-guardian` admits a finding into its Violations bucket only with that backing).
- **Pre-flight fail-fast gate in `code-review-fanout`.** Both review modes now resolve the review
  diff base and confirm a non-empty diff BEFORE any surface is spawned: an unresolvable base ref
  or an empty change set reports and stops. Reviewers are never fanned out against an empty or
  wrong diff. The default mode's inline dispatch-gate summary folds into the shared gate; the full
  clean-tree and untracked-only logic stays in the default-mode context, and run-everything mode
  defers to the same gate.
- **Per-dimension breakdown in the fanout report.** The persisted findings file keeps the merged
  ranked queue and adds a required `## By dimension` section regrouping the same findings under
  one heading per review dimension. A merged rank can mask one dimension failing badly while the
  others pass. Stage 4 of the normalization pipeline carries the matching two-axis presentation
  rule; the fix action's parse contract (`## Findings` + `## Unparsed`) is unchanged.

## [0.6.0]

### Added

- **Restored fanout regression evals.** `code-review-fanout`'s `evals/evals.json` gains 14 cases
  (ids 7–20) covering behavior that was still documented but had lost eval coverage: dedup and
  severity-derivation (Stage 3/4 cross-surface merge, content-derived severity for
  no-native-severity surfaces), the fix-pass safety fence (correctness findings are never routed
  to `/simplify`, branch-scoped findings lookup, mixed-class routing), and run-everything's
  null-reconciliation and priority-ordering (named null leaves, the tier-1 barrier ahead of
  tier-2). Also restored: per-tier surface routing and promotion, the large-tier ownerless-slice
  exclusions, the findings-file shape contract, the clean-tree short-circuit, and graceful
  orchestrator-absent degradation.

## [0.5.0]

### Added

- **Model-assignment cost routing for the findings-normalization pipeline.** Each stage heading in
  `code-review-fanout`'s findings-normalization context now carries its model annotation, and a
  closing `## Model assignment` section summarizes the routing: Stage 0 Sonnet (parse fidelity),
  Stages 1–2 deterministic/Haiku (enum lookup), Stage 3 Sonnet (semantic merge), Stage 4
  deterministic.

## [0.4.0]

### Changed

- **Consume the topic-docs convention** (`docs/conventions/topic-docs/README.md`), bound for this
  plugin in the new `reference/topic-docs.md`. The default findings location moves from
  `.claude/review/<branch-slug>/` to `.work/reviews/<branch-slug>/`, the memory tier's
  concern-scoped reviews home (branch axis, never committed, self-ignoring root). Resolution
  follows the contract's ladder: the concern file's `memory_dir` first, then a consumer-declared
  review-artifacts location (an inference source, and the skills offer to persist it into the concern
  file), then the default. The session's first memory-tier write runs the verify-or-create
  self-ignore guard on the resolved memory root; no skill edits the consumer's root `.gitignore`.
- **`.claude/review/` retired outright.** The prior findings location gets no compatibility
  layer, no dual-read window, no migration tooling; move residual content manually.
- **`quality-gate` self-mode plan source:** the approved plan/brief is now sourced from the
  conversation, else the topic's contract slice `docs/topics/<slug>/PLAN.md` (memory-tier fallback
  under `contract_tier: local`), replacing the untyped "project's working notes" phrase.

### Added

- **`reference/topic-docs.md`** is the plugin's compact binding to the topic-docs contract: what it
  writes (memory tier only, branch axis), resolution order, branch-slug and timestamp spec, and
  runtime guards.

## [0.3.0]

### Added

- **Skill evals for the two orchestration skills.** Rich-form `evals/evals.json` authored for
  `quality-gate` (6 cases) and `code-review-fanout` (6 cases), each covering trigger/routing, the
  happy path, a refusal/guardrail, and an anti-pattern the skill must not do. Additive test
  definitions only, with no behavioral change to any skill or agent.

## [0.2.0]

### Changed

- **`ecosystem-specialist` consumes the ecosystem-commands contract.** The agent now resolves each
  ecosystem's build/test/lint command truth from the consumer repo's `.claude/ecosystems/<ecosystem>.yaml`
  files (authoritative when present), per the marketplace-wide ecosystem-commands contract
  (`docs/conventions/ecosystem-commands/README.md`), falling back to the project's documented
  conventions, then the agent's own bundled generic defaults as an explicit last resort. Ecosystem
  detection may use the contract's `globs` when config exists. Report format, MISSING-tool handling,
  and detection behavior are unchanged; only the command-truth sourcing moved from the agent's inline
  defaults to the declared contract.

## [0.1.0]

- Initial release: six read-only reviewer agents (`code-reviewer`, `security-reviewer`,
  `architecture-guardian`, `doc-drift-detector`, `ecosystem-specialist`, `ci-log-auditor`) plus two
  orchestration skills (`quality-gate`, `code-review-fanout`).
