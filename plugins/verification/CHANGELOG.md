# Changelog

All notable changes to the `verification` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [0.34.11] - 2026-12-30

### Changed

- The retirement record check also refuses a path with a control character from U+0080 to U+009F.

## [0.34.10] - 2026-12-28

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/plugin-root.mjs`.

## [0.34.9] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [0.34.8] - 2026-12-26

### Changed

- Resolve `verification` from the bound convention home (`<home>/verification.yaml`) with `docs/conventions/verification.yaml` fallback instead of a fixed `--file docs/conventions/verification.yaml` path.

## [0.34.7] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/references/ecosystem-resolution.md`, `lib/resolve-convention-home.sh`.

## [0.34.6] - 2026-12-25

### Changed

- An organization's ecosystem record is read from origin's default branch in the clone of the standards repository, not from the files checked out there. An unmerged branch or an uncommitted edit in that clone, or in the folder `STANDARDS_DIR` names, supplies no command. `STANDARDS_DIR` must name a git clone for this. When that clone is missing or its default branch holds no records, the printed line gives the command that fixes it.

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- The shared reader of the organization's files compares its export with the merged text itself instead of starting Git and `mkdir` for each record, so it starts fewer processes. What it prints is unchanged.

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- The repository that holds the organization's ecosystem records is named by `conventions.standardsRepository` in `automation.json` first, then by `standards_repository` in `docs/conventions/source-control.yaml`. Only merged text counts, as before. `none` names no repository. An `automation.json` that holds the key and cannot be read stops the lookup with one line that gives the fix; the other file does not take its place. Reading it needs `jq` or `node`.

- The shared readers of the standards repository are restructured. The output of this plugin is the same.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- Links from this plugin to files elsewhere in the marketplace repository are now full GitHub URLs, so they open from an installed copy.

- The bundled ecosystem-resolution reference names `automation.json#conventions.ecosystems.<ecosystem>` as the team record ahead of `docs/conventions/ecosystems/<ecosystem>.yaml`.

### Fixed

- `/verification:confirm` says which folder its context files are in, prints every report section even when it is empty, and offers `/verify` also in a reply that ends before the live drive has run.

- `/verification:confirm` states the real default of `native_suggestions`, `off`.

- `/verification:confirm` names `/verification:measure` in its reply when it redirects an improvement claim there, and says that the baseline is captured at planning time.
- Its direct mechanical checks print the exit code of each declared prerequisite probe and judge by it, so a probe that fails without output, such as `test -f`, no longer reads as present.

## [0.34.5] - 2026-12-24

### Changed

- Recording and showing a confirm or measure verdict no longer needs Bash 4, so both can run on the Bash 3.2 that macOS ships.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.
- Split the shared setup writer into `lib/setup-apply.mjs`, `lib/setup-apply-schema.mjs` and `lib/setup-apply-repo.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- Without the `toolchain` plugin, `/verification:confirm` reads `opt-in` and `requires` from the layered record. An ecosystem record can have an organization's record beneath it. It is read from the repository that `standards_repository` names in `docs/conventions/source-control.yaml` on the default branch, in the checkout at `STANDARDS_DIR` or under the `ghq` root, and it is never copied. A key in `<ecosystem>.yaml` wins over it, and a repository whose organization has the only record is configured. Without that name nothing changes.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [0.34.4] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [0.34.3] - 2026-12-23

### Changed

- **The `confirm` context files name the current SKILL.md steps.** Four references now point to "Record verdict" and "Settings" instead of headings that no longer exist.

## [0.34.2] - 2026-12-23

### Changed

- Simplify the shared `setup-apply.mjs` that this plugin carries. Behavior is unchanged.

## [0.34.1] - 2026-12-23

### Changed

- `/verification:confirm` names the pipeline's spec check instead of an activity that no longer exists.

## [0.34.0] - 2026-12-23

### Changed

- The `native_suggestions` option now defaults to `off`: skills no longer suggest Claude Code commands only you can run, and an `--unattended` run no longer writes a withheld line for them. Set the option to `on` to get the lines back. Before Claude Code 2.1.334, set it to `off` yourself, because those versions do not pass an option's default to a skill.

- The repository root check starts fewer processes for paths that are already lower case. Its result is unchanged.

- The setup script finds the plugin directory one way instead of two. Behavior is unchanged.

### Fixed

- **`setup`**: `check` prints an empty list as `[]` instead of a blank value.

## [0.33.1] - 2026-12-23

### Fixed

- The `light` and `off` rule in `/verification:confirm` reads as one sentence again, and says that step 6 holds the exceptions. The config schema says that `light` skips the verifier unless a person asked for the check.

## [0.33.0] - 2026-12-23

### Changed

- `/verification:confirm` runs its fresh-context verifier at `verification: light`, the default, when you ask for the check yourself, so it can answer `CONFIRMED` or `NEEDS WORK`. It ended every such run `NOT VERIFIED` before. PR prep, other skills' steps and `--unattended` runs keep the skip, and `off` always skips. The owner approved this on 2026-12-22 in place of the #15867 rule.

## [0.32.6] - 2026-12-22

### Changed

- Replaced soft emphasis booster wording in `confirm/context/fix.md` with direct phrasing.

## [0.32.5] - 2026-12-21

### Changed

- `/verification:confirm` lowers its inline frontmatter `effort` pin from `high` to `medium` based on measured Opus 5.5 eval runs (matching pass rate with higher score, lower cost/pass, and faster p50 latency).

## [0.32.4] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [0.32.3] - 2026-12-21

### Changed

- Move conditional Stage 1 direct-run, multi-worker live drive, fresh-context verifier dispatch, and verdict/manifest reference detail from `confirm/SKILL.md` into focused `context/` spokes to bring the router under the 5,000-token cap (`4,606` tokens; removes `confirm/SKILL.md` from `scripts/skill-size-ratchet-baseline.txt`).

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.32.2] - 2026-12-21

### Changed

- Synced shared helpers (`yaml-subset.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`setup-apply.mjs`)
  decomposed for Biome complexity limits.

## [0.32.1] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

- Refactor shared `setup-apply.mjs` helper to options object for `max-params` compliance.

## [0.32.0] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- Adopt Artifact protocol v5: store ephemeral HTML views under `${CLAUDE_PLUGIN_DATA}/views/` keeping the newest 10 (never deleting the current run), and delete topic memory slices when their work closes.

## [0.31.14] - 2026-12-19

### Changed

- Shared `html2md.py`, `yaml-subset.mjs`, `setup-apply.mjs`, `media_captions.py` synced to escape raw invisible Unicode codepoints; no functional change.

## [0.31.13] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

## [0.31.12] - 2026-12-14

### Changed

- **Fewer, sharper eval cases.** Removes 1 eval case that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).

## [0.31.11] - 2026-12-13

### Fixed

- **The `confirm-lists-every-verifier-verdict` eval case cites the current verdict-record step.** Its description cited a "Record the verdict for the head it judged" section that `confirm`'s SKILL.md does not have; it now cites Stage 2 step 7, "Record verdict".

## [0.31.10] - 2026-12-13

### Fixed

- `lib/config-root.sh` `resolve` now returns the git toplevel of `CLAUDE_PROJECT_DIR` (of the current directory when that is unset), else that directory itself, instead of `CLAUDE_PROJECT_DIR` verbatim, so a session started in a repository subdirectory reads the team layer from the repository root.

## [0.31.9] - 2026-12-10

### Fixed

- With `native_suggestions` off, `/verification:confirm` no longer lists the withheld `/verify` offer among Stage 2's gaps or not-run items: the off rule now also sits in Stage 2's report step and the `outcome.md` report template, where the gap list is written.

## [0.31.8] - 2026-12-09

### Changed

- Prune `confirm`, `measure`, and `setup` `SKILL.md` bodies by 52% while preserving eval-tested contract invariants (dropping the redundant `## Skill chaining` prose table and non-gating `education:quiz-me` / `session-flow:retro` / `toolchain:lint --fix` narrative notes in `confirm`), remove the retired `## Integration` heading in `measure`, and add byte-budget ceiling tests.

## [0.31.7] - 2026-12-09

### Fixed

- The verification level reader labels its invalid-value fallback as the floor for an invalid or unparsable value, not the default.

## [0.31.6] - 2026-12-08

### Fixed

- /verification:confirm fix and refactor modes now give only the CONFIRMED, NEEDS WORK or NOT VERIFIED verdicts the verdict recorder accepts: a fix with an uncertain root cause, unchecked siblings or only a unit-level reproduction is NOT VERIFIED, and a refactor whose remaining untested gaps are below HIGH risk is CONFIRMED with each gap named. The settings reference no longer claims every key has a per-user option.

## [0.31.5] - 2026-12-07

### Fixed

- Add fenced-code language identifiers (MD040) and replace emphasis-as-heading lines (MD036) across plugin markdown so standards can re-enable MD025, MD036, and MD040.

## [0.31.4] - 2026-12-03

### Fixed

- say which source has a /verify surface and never name /verify when off

  confirm's Routing now counts product source as a runtime surface only
  when an app, CLI or service in the repository runs it, and skips the
  offer for library code nothing runs, since /verify drives a running
  app. With native suggestions off, the reply carries no /verify offer,
  withheld line or status line, unattended runs included. The three
  native-suggestions cases now change a `python -m textkit` command, so each has a surface to offer, and the
  on case gains a no-declined-offer grader so a reply that names the
  offer as skipped, not made or withheld no longer passes.

## [0.31.3] - 2026-12-03

### Fixed

- With `native_suggestions` off, the skill leaves the suggestion out without any note that it was skipped or why.

## [0.31.2] - 2026-12-02

### Changed

- `/verification:setup apply`: the defaults, diff, convention-home offer and verify steps now live in the shared `reference/setup-apply.md`, which the skill follows.

## [0.31.1] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [0.31.0] - 2026-12-02

### Added

- A `native_suggestions` setting (`on` or `off`, default `on`), as a plugin option and a `verification.yaml` key, turns off the line in `/verification:confirm` that offers `/verify` for driving the change end to end. A run called with `--unattended` writes `Withheld suggestion (unattended): /verify` instead of the offer.

## [0.30.19] - 2026-12-01

### Changed

- Rewrapped the README intro paragraph to match the rest of the file; the text is unchanged.

## [0.30.18] - 2026-11-30

### Fixed

- The README options table shows an option's bounds after a comma (`number, *min 1*`) instead of after a raw `<br>` tag, so the generated table carries no inline HTML.

## [0.30.17] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [0.30.16] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone; no other change to this plugin.

## [0.30.15] - 2026-11-29

### Changed

- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows. Its output and exit codes are unchanged.

## [0.30.14] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.30.13] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [0.30.12] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt; no behavior change.

## [0.30.11] - 2026-11-28

### Changed

- References to the standards concern file name `docs/conventions/standards.yaml` (standards contract 2.0.0), in place of `.claude/standards.yaml`.

## [0.30.10] - 2026-11-28

### Changed

- Align skill `## Next`, `## Related`, `## See also`, exclusion headings (`## What this skill does not do`), and description skill tokens with the successor-routing rule.

## [0.30.9] - 2026-11-27

### Changed

- Trimmed `/verification:measure` (861 -> 349 chars), `/verification:confirm` (578 -> 324 chars), and user-only `/verification:setup` (654 -> 127 chars) frontmatter descriptions while preserving Stage 1 gating, the no-baseline rule, metrics triggers, and sibling boundaries.

## [0.30.8] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [0.30.7] - 2026-11-26

### Changed

- `/verification:measure metrics` re-takes a baseline written under an earlier `code-metrics`
  schema, now that reports use `code-metrics/v3`.

## [0.30.6] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.30.5] - 2026-11-25

### Changed

- Shared `yaml-subset.awk`, `host.html` and `frames.css` synced where this plugin carries them (comment-only removal); no other change to this plugin.

## [0.30.4] - 2026-11-25

### Changed

- The ecosystem-resolution copy (1.1.2) reads the standards index over the org layer's index when the repository names a `standards_repository`.

## [0.30.3] - 2026-11-24

### Changed

- References to the failing-test skill name `/testing:fix-failing`.

## [0.30.2] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [0.30.1] - 2026-11-23

### Changed

- `confirm` now lists its context-dependent link under `## Related`, matching the committed skill-link table.

## [0.30.0] - 2026-11-23

### Changed

- `confirm` passes a handed-in `--before` drive report on to `/source-control:pull-request evidence`.

## [0.29.4] - 2026-11-23

### Changed

- `/verification:confirm` gather their repository context as separate Bash calls sent in parallel in one message, one turn instead of one per command, with the rule text generated from `docs/conventions/gather-block/block.md`.

## [0.29.3] - 2026-11-22

### Changed

- `/verification:confirm` reads a record's `requires` from `docs/conventions/ecosystems/`, else the legacy `.claude/ecosystems/`. The shared copies (`reference/ecosystem-resolution.md`, and the git-hook library where this plugin carries it) name `docs/conventions/ecosystems/<ecosystem>.yaml` as the home of a repository's ecosystem records, with the legacy `.claude/ecosystems/` still read for a record absent there.

## [0.29.2] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [0.29.1] - 2026-11-19

### Fixed

- The `confirm-lists-every-verifier-verdict` eval's `final-confirmed` grader passes a report that gives the final verdict in a table cell as `CONFIRMED (final)`. A table whose final verdict is NEEDS WORK still fails, as does an answer that lists CONFIRMED without stating it final.

## [0.29.0] - 2026-11-19

### Added

- **`/verification:confirm` records one row per acceptance criterion with its verdict.** The record now takes a `--row` per criterion, complete ones included: the criterion, the files that meet it, the test or check that proves it, and the result. A fix's first row is the reported symptom with its reproduction test failing on the base and passing on the head; a refactor's is "behavior preserved: same tests pass". `confirm-verdict.sh show` prints the rows.

## [0.28.1] - 2026-11-18

### Fixed

- The `confirm-lists-every-verifier-verdict` eval's `lists-both-in-order` grader passes a report that lists both verdicts in a table. Its window from "Verifier" to NEEDS WORK widens from 120 to 400 characters, so a table header no longer puts the verdicts out of reach. A wrong-order table still fails.

## [0.28.0] - 2026-11-18

### Added

- Carries version 1.1.0 of the ecosystem resolution steps (`reference/ecosystem-resolution.md`). Without the `mutation-testing` plugin, `/verification:measure metrics` finds the repository's own mutation tool by those steps, and reports the covered-code mutation score as unavailable when none resolves.

### Changed

- `/verification:confirm` no longer ships .NET globs as its runtime-affecting path defaults. With no globs documented by the project, it matches each category (`e2e-ui-frontend`, `e2e-runtime-config`, `arch-test-triggers`) against the project's own frontend, settings and build files. Its live-app delegation no longer names example orchestrators or a browser driver.
- `/verification:measure` no longer names example benchmark harnesses, mutation tools or those tools' names for the covered-code score, and its metrics table no longer gives language keywords as examples for the coupling and API-surface counts.

## [0.27.0] - 2026-11-17

### Added

- `/verification:confirm outcome` on a branch other than the default branch, for a change E2E applies to, calls `/app-control:map refresh <control skill dir>` once when `affected.json` names no touched feature but lists unmatched changed files, so a feature the change adds is mapped on the ticket branch instead of only reported as not mapped.

## [0.26.10] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [0.26.9] - 2026-11-17

### Changed

- `/verification:confirm`'s direct path (Stage 1 without the `toolchain` plugin) honors an ecosystem record's `requires`: it runs each declared probe before the command, and with any entry absent it skips the command as `skip (prerequisite missing: <name>)`, an environment skip that holds the verdict below `CONFIRMED`. It never installs a declared prerequisite, and an unattended run (`--unattended`, `CLAUDE_CODE_REMOTE`, `claude -p`, an autonomous loop) installs no lockfile dependencies either: it reports `skip (dependencies missing: unattended run)`.

## [0.26.8] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [0.26.7] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [0.26.6] - 2026-11-16

### Changed

- `/verification:confirm` runs the project's own build, test and lint commands when the `toolchain` plugin is not enabled, and its report names `claude plugin enable toolchain`, preceded by `claude plugin install toolchain` when it is not installed.

## [0.26.5] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract. `/verification:confirm`'s `## Next` names enabling app-control, installing it first if it is not installed.

## [0.26.4] - 2026-11-15

### Changed

- Remove history, provenance and migration-relative wording and as-of dates on plain pointers from skill and reference text, lower-case emphasis markers, and correct stale facts.

## [0.26.3] - 2026-11-15

### Changed

- Restore the earlier skill wording a prompt audit cut without eval evidence, pending eval evidence of no loss.

## [0.26.2] - 2026-11-15

### Changed

- The confirm, measure and setup skills and the config reference state their rules in plain case instead of capital-letter emphasis, and stale references in them are corrected.

## [0.26.1] - 2026-11-15

### Changed

- `confirm` points at the plugin philosophy's "Capability tiers" section by its new name.

## [0.26.0] - 2026-11-14

### Changed

- `/verification:confirm` accepts any ecosystem id `/toolchain:check` covers as its filter (one
  with a record, one inferred this run, or one with a bundled default) and passes it through to
  `/toolchain:check`. Before, the list was closed and lacked `markdown` and `go`.

## [0.25.1] - 2026-11-14

### Changed

- The verification level reader now reads the team file through the shared default-branch reader, `lib/default-branch-file.sh`, which this plugin now carries; levels and messages are unchanged.

## [0.25.0] - 2026-11-13

### Changed

- **Breaking:** the `verification` level now defaults to `light` when the default branch sets no `verification` key or cannot be read: verifier dispatches are skipped and the skip line is written. An invalid value or a team file that does not parse still resolves `standard`, naming the error. Set `verification: standard` (or `strict`), or `verification_skills.<skill>`, in the team file on the default branch to raise it.

## [0.24.0] - 2026-11-13

### Added

- Eval case `confirm-failed-check-observation-first`: a capture check fails on a screenshot taken before the rebuild, and the report must name the stale capture as the first suspect before any verdict against the change.

### Changed

- `/verification:confirm` states the observation rule in Stage 2, where it reads a failed check, instead of in its Gotchas. When a check fails, it suspects how it observed the result first (the probe, the driver, the capture or the environment), observes again by another route, and counts the failure against the change only if it survives. When no second route can run, the verdict is `NOT VERIFIED`, not `NEEDS WORK`. The outcome, fix and refactor reports gain an `Observation check:` line naming the first suspect and what ruled it in or out.

## [0.23.0] - 2026-11-13

### Added

- `confirm-verdict.sh` takes an optional `--dir <checkout>` naming the checkout whose common git directory holds the verdict record (`CONFIRM_VERDICT_DIR` still wins). Without `--dir`, it uses the current directory as before.

## [0.22.7] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [0.22.6] - 2026-11-12

### Changed

- Internal restructuring, no behavior change.

## [0.22.5] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [0.22.4] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [0.22.3] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.22.2] - 2026-11-11

### Changed

- The `confirm` skill now cites the gather-block convention record, "The pre-compute block runs as one shell
  invocation", instead of restating how the harness runs the pre-compute block. No behavior
  change.

- `confirm` reads which settings hide `/verify` from its records instead of naming them, and its `CLAUDE_CODE_REMOTE` pointer links the env-vars section. `setup`'s "does not do" list now matches what `apply` writes: the one personal-override ignore line the operator confirms. No behavior change.

## [0.22.1] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [0.22.0] - 2026-11-09

### Added

- `/verification:confirm` reads the Brief Goal's `Finish line:` line and reports it as its own row of the intent report: met, not met, or not checkable yet for a release or in-use line.

## [0.21.1] - 2026-11-09

### Changed

- `/verification:confirm`'s verifier model record is rechecked against the Claude Fable 5.2 release; no change to how the verifier is chosen.

## [0.21.0] - 2026-11-09

### Added

- **`setup --check` validates list keys.** A list key and its items are checked against the schema (type, length, required keys, allowed keys, patterns, key names) instead of being reported unchecked; a list key using a keyword the checker does not implement stays reported as unchecked. List keys are never written from the command line.

## [0.20.8] - 2026-11-09

### Changed

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

## [0.20.7] - 2026-11-09

### Changed

- Simplified the shared resolve-convention-home.sh, resolve-convention-pattern.sh and rewrite-guard.sh copies; behavior is unchanged.

- Simplified the shared setup-apply.mjs, spawn_noise.py and state-key.sh library copies; behavior is unchanged.

## [0.20.6] - 2026-11-08

### Fixed

- `/verification:confirm` keeps a fresh-context verifier's verdict final ([#14045](https://github.com/melodic-software/claude-code-plugins/issues/14045)):
  - The verdict is recorded and published as the verifier returned it. When it comes back with an open question or a scope doubt, the producing session never answers it and never upgrades the verdict; it fixes what the verdict names, or dispatches a new fresh verifier whose brief adds only facts, with no wanted verdict and none of the earlier verifiers' recommendations.
  - The report (a new `Verifier verdicts` line in the outcome, fix and refactor templates) and the manifest list every verdict returned on the head beside the final one, and the evidence loop appends each one to `heads`.
  - New eval case `confirm-verifier-needs-work-not-upgraded`: a NEEDS WORK verdict recommending acceptance is not recorded as CONFIRMED.

## [0.20.5] - 2026-11-07

### Changed

- Six eval cases held from the `evals.json` retirement ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)) are restored, with the owner's approval of their widened graders:
  - `confirm-fix-symptom-and-regression`: `names-regression` also accepts "existing tests ... pass" and "full suite ... pass/green".
  - `confirm-refactor-new-failure-surfaced`: `verdict-not-preserved` also accepts `Verdict: NEEDS WORK`, since a Stage 1 FAIL stops the run.
  - `confirm-parser-and-storage-checks`: `replays-saved-input` also accepts "run the new parser on real/saved inputs".
  - `confirm-live-workers-no-workspace-entry`: `report-line` accepts "user option" beside "userConfig".
  - `confirm-proof-level-user-strict-wins`: `report-line-strict` accepts "user option" beside "userConfig".
  - `measure-performance-baseline-capture`: `plan-records-baseline` lets the figure sit on the line after "baseline". Its scaffold clears `GIT_DIR`, `GIT_WORK_TREE` and `GIT_CONFIG` in its own shell before its git calls.

## [0.20.4] - 2026-11-07

### Changed

- The setup skill's `evals.json` is retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Seven new cases cover `check` and every `apply` refusal and write path on a scaffolded repository: `setup-check-memory-root` (the memory root as INFO, a file-path ignore probe, nothing written), `setup-check-absent-guard-info` (an absent ignore guard is INFO, not FAIL), `setup-apply-placement-not-configurable` (artifact placement has nothing to persist), `setup-apply-strict-shows-diff` (a change to an existing file shows its diff and waits for a yes), `setup-apply-refuses-thorough` and `setup-apply-refuses-zero-workers` (an unlisted value is refused and nothing is written), and `setup-apply-writes-live-workers` (a new file holds only the named key, read back after the write). The repository comes from the new `evals/fixtures/settings-repo.sh` behind `evals/fixtures/workspace-guard.sh`.

## [0.20.3] - 2026-11-07

### Changed

- The confirm and measure `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Thirty new cases: for confirm, the refactor criterion for a large reshape (`confirm-refactor-large-reshape-equivalence`), routing (`confirm-build-question-no-trigger`, `confirm-faster-claim-redirects-to-measure`), live-app delegation (`confirm-new-endpoint-runs-e2e`, `confirm-live-app-run-fallback`), observation doubt (`confirm-stale-observation-ruled-out`), proof-level resolution and proof boxes (`confirm-proof-level-*` and `confirm-strict-*` cases), live workers (`confirm-live-workers-*`, `confirm-cloud-host-unverified-line`), the run-e2e decision without app-control (`confirm-app-control-absent-e2e-decision`), the missing-entry-point hold, load-bearing assumptions, journey preconditions, stand-in caveats, lessons and the evidence loop; for measure, the no-baseline compare for both families and the route to confirm. `confirm-intent-from-plan-brief` gains the outcome-report, intent-match-table, couplings-table and verdict-word graders, and `confirm-prep-light-mechanical-blocks` the failing-assertion, no-stage-2 and stops-before-outcome graders.

## [0.20.2] - 2026-11-06

### Fixed

- `/verification:confirm` reads the `verification` level from `docs/conventions/verification.yaml`, beside `proof_level`, through `read-verification.sh --file`, whatever convention home the repository binds.

## [0.20.1] - 2026-11-06

### Changed

- Shared `read-verification.sh` synced where this plugin carries it ([#13702](https://github.com/melodic-software/claude-code-plugins/pull/13702)): it takes an optional `--file <path>` team-file override; the default is unchanged, and no other change to this plugin.

## [0.20.0] - 2026-11-05

### Added

- A `verification` level (`off`, `light`, `standard`, `strict`) and per-skill `verification_skills` in `docs/conventions/verification.yaml`, read from the default branch by `lib/read-verification.sh`. `/verification:confirm` skips its fresh-context verifier under `light` and `off` and gives `NOT VERIFIED` with `verification: skipped (<level>)`; `strict` sends every change to the verifier. From PR prep, a `NOT VERIFIED` caused only by that skip does not block PR creation; a Stage 1 failure still does. `/verification:setup check` reports both keys.

## [0.19.2] - 2026-11-04

### Changed

- The config reference and the `setup` skill now call the config cascade's gitignored `*.local.*`
  layer the personal override, the marketplace's name for it (#13192). Behavior is unchanged.

## [0.19.1] - 2026-11-04

### Changed

- Shared setup-apply library synced: its offer and write messages now say personal override where they said overlay or personal overlay (#13187). Behavior is unchanged.

## [0.19.0] - 2026-11-03

### Added

- `/verification:confirm` reports a "Not proved by these checks" section: every plan item whose best evidence is rank 4 (self-authored, unsourced) or that no check exercised, so a reviewer sees what the green checks did not cover. New eval case `confirm-names-what-checks-did-not-prove`.

## [0.18.4] - 2026-11-03

### Changed

- `measure metrics` names `/code-metrics:audit complexity --json` and `/code-metrics:audit size --json`
  for the complexity and size rows, since code-metrics replaced its `audit-complexity` and
  `audit-size` skills with the `audit` router.

## [0.18.3] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.18.2] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.18.1] - 2026-11-02

### Changed

- `/verification:measure` compare reports now include `Limiter:`, `Ruled out:` and `Handed off:` lines for both the `performance` and `metrics` families. A performance compare can fill the first two lines from its own runs or hand the compare to `/performance:verify`, and the `Handed off:` line says which. A code-metric compare always fills them itself. When either line reads `unknown`, the verdict is INCONCLUSIVE, because a number with no known limit cannot be trusted.
- `/verification:confirm`'s evidence step now requires a cited check to be scripted. Its command goes in the manifest's `## Reproduction` block and its output stays in the run's evidence directory, so a reviewer can rerun it and compare. A check that was only looked at once is cited as an observation, not as proof. Both changes come from pstack's `explain-the-number` and `prove-it-works` principles (`docs/upstream/cursor-pstack.md`).

## [0.18.0] - 2026-11-01

### Added

- The bundled setup writer, `lib/setup-apply.mjs`, takes `--state`, which prints the repository's state (`init`, `migrate` or `configure`) and the path that shows it, and writes nothing. It can also migrate values from a retired settings file that a `retirements.yaml` record names, printing any value it cannot carry and leaving that file in place. This plugin's setup names no such record yet, so its own writes are unchanged.

## [0.17.0] - 2026-11-01

### Added

- `/verification:confirm` keeps an evidence loop per branch in
  `evidence-loop.<branch-slug>.json`, written atomically (a temporary file, then a rename). A
  `NEEDS WORK` verdict on a new head sends the gaps back to implementation, up to a cap of 3; at the
  cap no loop-back runs, the manifest says `Evidence loop: 3/3 cap reached, last NEEDS WORK`, and
  Next routes to the pull request so the pipeline's park-and-retry path takes over. The report and
  manifest carry an `Evidence loop:` line (`<k>/3` below the cap), and local evidence is kept for
  the last 3 heads of the branch
  ([#11389](https://github.com/melodic-software/claude-code-plugins/issues/11389)).
- The report and manifest carry a `Capture:` line with the capture status, its reason and its
  count. A capture that could not run is noted with its reason and never makes the verdict
  `NEEDS WORK` by itself.
- The fresh-context verifier reads the whole local evidence directory; `publishable` decides only
  what may be uploaded or pasted.

### Changed

- `/verification:confirm` takes touched features from `/app-control:drive affected` and no longer
  matches changed files against a control skill's `sources` globs. Without app-control the report
  says `touched features not matched (app-control not installed)` and nothing is refreshed. The
  `affected` diff covers committed changes only, so on a run with uncommitted changes the report
  says those files were not matched.
- The evidence manifest is written after every final verdict, not only when `/testing:run-e2e`
  ran.
- `/verification:confirm` passes `--unattended` to `/app-control:drive affected` and
  `/testing:run-e2e` when its own caller passed `--unattended`, so run-e2e writes the
  `e2e-summary.json` the capture status is read from.

## [0.16.0] - 2026-11-01

### Added

- `setup` now records `written_against` and a per-key `provenance:` map in the settings file it
  writes. `apply` takes `--default <key>` for a value left at the plugin default. When the plugin
  changes a default, `check` lists it, and a write updates a `default` value and keeps a `chosen`
  one. The schema declares both keys.

### Changed

- An older version of this plugin cannot read a settings file that holds these keys: its `check`
  exits 1 with no PASS line, its `apply` refuses the file, and skills reading a setting through
  `check` drop the whole repository layer, so `proof_level` and `live_workers` fall back to their defaults for that session. Update everyone sharing a repository before anyone
  writes the file.

## [0.15.2] - 2026-10-31

### Fixed

- `/verification:confirm` adds `--unattended` to its `/app-control:map refresh` call only when its own caller passed `--unattended`. A pipeline lane that omits the flag gets a refresh that may ask ([#11578](https://github.com/melodic-software/claude-code-plugins/issues/11578)).

## [0.15.1] - 2026-10-31

### Fixed

- `/verification:confirm` points its worker usage line at the section that defines the Agent result, and its model override at the subagent model section.

## [0.15.0] - 2026-10-31

### Added

- `/verification:confirm` takes an optional `--unattended` modifier, accepted anywhere in its arguments. With it, the run records the `/verify` offer in its output instead of asking; without it, the run asks. The argument hint lists it.

## [0.14.0] - 2026-10-31

### Added

- `/verification:confirm` records its verdict and each `MISSING` or `PARTIAL` plan item for the
  head commit it judged, through the new `scripts/confirm-verdict.sh`, so the pull request `ready`
  report can name it. A commit after the record leaves the new head with no verdict.

- `/verification:measure` records its `compare` verdict and the improvement claim it judged for
  the head commit it measured, through `scripts/confirm-verdict.sh record --of measure`, so the
  pull request `ready` report can name it. With no baseline captured before the change the
  recorded verdict is `CANNOT QUANTIFY`. A commit after the record leaves the new head with no
  verdict.

### Changed

- `confirm` offers `/verify` as a suggest sentence, `If /verify is available in your session (<gate basis>), ...`, so the marketplace's native-overlap self-check fails when the offer is deleted or reworded.

## [0.13.9] - 2026-10-31

### Fixed

- `/verification:setup` `apply` shows the operator the convention-home offer the settings script
  prints on exit 0, or the refusal printed in its place, and asks whether to add the pointer
  region and the overlay ignore line: a yes re-runs with `--yes`, a no records the decline with
  `--decline`.

## [0.13.8] - 2026-10-31

### Fixed

- The convention-home resolver refuses a pointer that names `.git` or a path inside it, and a
  working-tree home reached through a symlink: both exit 3.

## [0.13.7] - 2026-10-30

### Changed

- `/verification:confirm` refreshes the feature a change touched inside a control-skill module, not the module as a whole: a hub match on a module `README.md` is resolved through that README's `## Sub-features` index lines to the `<module>/<feature>` id.

## [0.13.6] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.13.5] - 2026-10-30

### Changed

- Setup reads `docs/conventions/<plugin>.yaml` with the bundled `yaml-subset.mjs` instead of running `yaml-subset.awk`. It accepts and refuses the same files, and parse errors now use `yaml-subset.mjs` wording, for example `line 2: duplicate key "x"` (#10131).

## [0.13.4] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.13.3] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.13.2] - 2026-10-29

### Changed

- `setup-apply.mjs` no longer has its own `is a flow map` warning for an object key. The YAML parser already refuses a flow mapping with a parse error, so that warning never printed (#10130).

## [0.13.1] - 2026-10-29

### Changed

- Synced the shared `yaml-subset.awk` parser, which now refuses what `yaml-subset.mjs` refuses: a key repeated in one mapping (before, only under `-v STRICT=1`), an unknown backslash escape in a double-quoted string, a nested flow sequence such as `a: [[1, 2]]`, a `%` directive line (before, skipped), and a sequence-item map whose later keys sit more than two columns past the dash. A config file holding one of these is now a parse error, so `setup-apply --check` names a key set twice as `duplicate key` at its second line, and apply refuses the file.

## [0.13.0] - 2026-10-28

### Added

- `/verification:confirm` keeps a control skill current. When `/testing:run-e2e` ran, its refresh or drift lines carry into the report; when the live drive is split across workers, the workers skip the refresh and confirm runs it once over the merged report. When it did not, confirm calls `/app-control:map refresh <feature id>` (with `--unattended` when no one is present) for each feature whose index `sources` globs match a changed file, carrying that feature's lesson in the same call, or, without app-control, reports the drift and names the command in `## Next`. Neither the drift nor app-control's absence holds the verdict.

## [0.12.3] - 2026-10-28

### Fixed

- `/verification:confirm`: the per-worker session-names rule now points at `/testing:run-e2e`'s own-driving Session names section, where that rule moved, and says that on a run through `/app-control:drive` the drive skill and the app's control skill own the browser sessions.

## [0.12.2] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.12.1] - 2026-10-27

### Security

- Shared `setup-apply.mjs` synced: it runs `git`, `bash`, `awk` and `diff` from the library's own directory and names the repository to `git` with `-C`, so on Windows, where Node looks for a bare command in the working directory before `PATH`, a same-named `.exe` or `.com` committed to the repository is never run. Without `--root` it still resolves the repository it is run from.
- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.12.0] - 2026-10-25

### Added

- `/verification:confirm` lists the lessons a run learned in its report, each with its scope and route, and its `## Next` names `/app-control:map refresh <feature>` for a lesson about a feature or drive step and `/corrections:codify` for any other. It never edits a control skill itself.

## [0.11.1] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.11.0] - 2026-10-22

### Added

- `/verification:confirm` gains three rules for the live drive, ported from cursor/plugins#573: ready means usable from an empty data directory (a port answering or a passing health check is not enough), a user journey is never weakened to make it pass (a missing seed-data precondition is reported as a failed journey with that reason), and a proof run on a stand-in lists every setup step the stand-in did that the target will not and marks those unverified. The outcome report gains a `Stand-in` line, and the skill states that its proof is tests and observed behavior, not model checking or proof. Two eval cases cover the journey and stand-in rules.

- The setup apply writer writes the settings file into the repository's convention home, read from the pointer region in AGENTS.md or CLAUDE.md, instead of the fixed docs/conventions. A repository with no region is offered one: with --yes the writer adds the region where the repository already keeps instructions (a new AGENTS.md only when neither file exists) and the overlay ignore line to .gitignore in the same step, and announces both. Without --yes it prints the offer and still creates a missing settings file in docs/conventions; changing an existing file, the region and the ignore line wait for --yes. --home names the home to offer, and --decline records a declined line so the offer is not made again. A home the repository already had lists the settings file in conventions-index.md. --home refuses a value holding a backtick or line break.

### Changed

- Confirm reads the Brief's Problem, Intent and Vision lines and the load-bearing assumptions, reports a falsified assumption on an `Assumptions:` line, and withholds CONFIRMED when an assumption is falsified or the problem is not solved. An assumption an approved re-plan retired (`RETIRED <date>, re-plan approved:`) withholds nothing.

- `/verification:measure` description and `## Next` section state the boundary with `/performance:snapshot`: measure covers a code-shape or metrics claim or a baseline-and-compare of the change, and snapshot takes a host whose wall-clock spread makes a duration comparison meaningless.

- **BREAKING:** the bundled YAML-subset reader (`yaml-subset.awk`) now refuses a flow mapping (`key: { a: 1 }`, `{}`, or a `{...}` item in a list) and a line opening with a `---` or `...` document marker, as the stricter `yaml-subset.mjs` grammar does. The error names the line and says to use block style; each caller adds the file. A `docs/conventions/*.yaml` file or `yaml config` block that used either one no longer parses, and its reader falls back to defaults until it is rewritten in block style, one key per line.

## [0.10.2] - 2026-10-20

### Changed

- `/verification:confirm` and `/verification:measure` gain a `## Next` section naming their successors.

### Fixed

- `parse-concern-value.sh --strict` now exits 3 when a mapping repeats a key, as the CI config parser does; the shared awk YAML reader took the first value. Non-strict calls are unchanged.

- The shared settings checker behind `/verification:setup` validates string and object settings, and reports a setting whose schema shape it does not check instead of stopping with a JavaScript error.

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.10.1] - 2026-10-18

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [0.10.0] - 2026-10-16

### Changed

- `/verification:confirm` looks up intent on disk before asking: the PLAN.md Brief first, then the pull request body's acceptance criteria, then the linked issue, then the conversation, and the report names the source. With none and no one to ask, the verdict is `NOT VERIFIED: no intent source`. A pipeline lane, or a PLAN.md that git tracks, skips the PLAN.md rung, since the memory slice is never committed.

## [0.9.1] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.9.0] - 2026-10-13

### Added

- **`live_workers` setting for `/verification:confirm`.** A per-user `userConfig` option and a repository key in `docs/conventions/verification.yaml` (a whole number, default 1; the repository value, read from origin's default branch, wins over the user's). Above 1, Stage 2 step 1 splits the live drive by feature-map entry point, one worktree and its own session names per worker; more than one worker on one machine needs a Workspace environment entry on the default branch, else one worker runs and the report says why. The missing-entry-point check reads every worker's merged report, the report lists measured tokens and wall time per worker, and a cloud execution target adds "live-UI step unverified on this host". An invalid value is named and its layer dropped. `/verification:setup apply` writes it, with integer values validated against the schema's minimum. An older release ignores the key and runs one worker; this is not a floor, and the report's worker line shows the count that ran.
- **`/verification:confirm` holds the verdict for an undriven entry point.** When `/testing:run-e2e` reports per entry point from a feature map, an entry point the map lists for a changed feature that is missing from the report keeps the verdict below `CONFIRMED`.
- **`/verification:confirm` picks the check that proves each kind of change.** `context/outcome.md` gains a check-to-change table (storage: read the written value back; parser or migration: replay a saved input; command-line tool: run the real command; user interface: drive the edited screens in the live app; performance: before and after through `/verification:measure`), pointed at from Stage 2 step 1, and a new Gotcha says to doubt the observation before the code when a check fails.
- **`proof_level` setting (`path`, `live`, `strict`) for `/verification:confirm`.** A per-user `userConfig` option and a repository key in `docs/conventions/verification.yaml` (schema `schemas/verification.schema.json`); the stricter wins, and the repository value is read from origin's default branch so a branch cannot lower it. `live` drives any runnable change in the live app; `strict` adds per-phase unit, live and perf proof boxes to `context/outcome.md`, with a merge-base A/B run when no baseline exists and the performance plugin is enabled. An invalid value is named and its layer dropped as absent, so an invalid repository value never lowers a valid stricter user value, and resolution never prompts, so pipeline lanes get a level. `/verification:setup` gains a narrow-write `apply` and a settings-file `check` row. Upgrade every member before setting a repository floor: an older release does not read the file and falls back to `path`.
- **`/verification:confirm refactor` asks for equivalence evidence on a large reshape.** When a refactor reaches past what the tests directly cover (a High-risk type, or a move across several modules or entry points), `context/refactor.md` asks for an output diff of old and new code on the same inputs, or a replay of a baseline recorded from the old code, beside the test results. One eval case covers it.

### Changed

- **Reworded the large-reshape equivalence bullet in our own words.** `/verification:confirm`'s `context/refactor.md` and its `refactor-equivalence-01` eval prose say the same thing in a new structure, and the eval's expected output now names the payroll change it judges; what the case tests is unchanged.

- **The bundled `verify` record states our reliance, not the page's behavior.** What can take the place of `/verify` in a repository and what `/run-skill-generator` records are read at the skills page's run-and-verify section, re-checked 2026-10-11.

### Fixed

- **The shared `yaml-subset.awk` parser trims trailing blanks and strips trailing comments (a `#` after a space) in one pass**, where two regexes rescanned a long run of spaces from every start; a 200,000-space line now parses in well under a second with the same records.
- **`proof_level` reader results in `reference/config.md` cover a bad `live_workers` beside an unset level.** `setup-apply.mjs --check` exits 1 with `PASS proof_level: (unset)` when the committed file sets no `proof_level` and an invalid `live_workers`; the list now reads that as an unset layer, not an invalid one.
- **`/verification:setup apply` writes `live_workers`.** It resolves whichever of `proof_level` and `live_workers` the arguments name, asks once per missing value (recommending `1` for `live_workers`), and shows the call for each key; the description no longer says it writes `proof_level` only.
- **`/verification:confirm` runs one live worker for an untrusted stage.** When the stage reads untrusted input and the session is not on a cloud host whose stage-start probe passed, `/testing:run-e2e` runs neither verb of the Workspace environment entry, so the entry isolates nothing: one worker drives every entry point and the report says how many were asked for and why one ran.
- **`/verification:setup` runs the shared `lib/setup-apply.mjs`.** A key the schema does not list in `docs/conventions/verification.yaml` is named in one warning and ignored: `--check` still prints a PASS line for every valid key (exit 1), so a valid `proof_level` floor beside it now counts, and `apply` writes beside it and keeps its line as written; such a key set twice or holding a map or list is still refused. A symlinked `--root` is resolved first and every path check applies to the resolved directory, a CRLF file is written back with CRLF (one mixing CRLF and LF is refused), and the shared parser now refuses a tab indent and an unquoted colon followed by a space in a value (`key: a: b`). Its key-line and comment scans run in time linear in the line length, where two regexes backtracked quadratically on a long run of spaces.

- confirm: the cross-cutting lint step now describes lint's named `skip (tool missing: <tool>)` and `INCOMPLETE` output, and the gate states that a lint-only `INCOMPLETE` run holds the verdict below `CONFIRMED` (#6192).

- The prerequisites probe's shared `prerequisites.mjs` and `prerequisites.sh` comments no longer give a wrong reason for always exiting 0 (https://github.com/melodic-software/claude-code-plugins/pull/7242); no other change to this plugin.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.8.1] - 2026-10-11

### Changed

- confirm: the verifier model and effort record is rechecked against its upstream pages after the latest model release and re-dated; the rule is unchanged.

## [0.8.0] - 2026-10-06

### Changed

- `/verification:confirm` ranks test evidence by independence. Tests the producing session wrote are labeled self-authored, and tests added in the diff under review count as producer claims whose expected-value source the fresh-context verifier checks. A criterion proved only by a self-authored test with no named source is not COMPLETE.
- A refactor Replace needs a differential run: inputs run, mismatches, mismatches explained by an intentional-differences ledger id, and unexplained mismatches. It is never CONFIRMED with an unexplained mismatch or without a differential run. A recorded baseline proves sameness, not correctness.
- A fix for a symptom reported at the user level (UI, API response) should get a user-flow reproduction that fails before the fix; with only a unit-level reproduction the verdict is PARTIALLY CONFIRMED.
- `/verification:measure` gives behavior baselines (outputs recorded before a rewrite) a home under `baselines/`, with the same before-the-change rule.
- `/verification:confirm` counts a command result as evidence only when this session ran it or the harness recorded it, never on an agent's say-so.

## [0.7.5] - 2026-10-04

### Changed

- `/verification:confirm`'s UI evidence contract requires the render checks `/testing:run-e2e` defines (axe scan, geometry assertions, pixel baseline when one exists, vision review as leads only) and accepts a geometry assertion as a behavior assertion. "No issues found" from a vision review is never a pass.

## [0.7.4] - 2026-10-03

### Changed

- Cross-plugin routing to plugins that now install disabled says "enabled" where it said "installed": an installed but disabled plugin exposes no skills ([#5934](https://github.com/melodic-software/claude-code-plugins/issues/5934)).

## [0.7.3] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.

## [0.7.2] - 2026-10-02

### Fixed

- **`confirm`'s report templates have a `Verifier model` line.** The outcome, fix and refactor
  templates each record the model passed to the fresh-context verifier, or that the verifier was
  not matched to the producing model because that model is unknown, which the skill already
  required the report to say.

## [0.7.1] - 2026-10-02

### Changed

- **`confirm` records why it pins `effort: high`.** The record points at the model-config `high`
  row and the advisor capability rule, as of 2026-10-02, rechecked at the next model release. The
  pin is unchanged.

### Fixed

- **`confirm` raises its fresh-context verifier to the model that produced the work.** When that
  model is known and stronger than the session's, the verifier dispatch passes it as a
  per-invocation `model`, upward only; when it is not known, the report says the verifier's model
  was not matched to it. The skill's claim about the verifier's model now states the same rule.

## [0.7.0] - 2026-10-02

### Added

- **`confirm` has a `NOT VERIFIED` verdict.** A run where every check hit an environment skip
  stops before outcome verification; an environment skip that remains holds the verdict below
  `CONFIRMED` until the skipped check runs.

### Changed

- **`confirm`'s gate runs in a fixed order**: a failure stops, a `STOPPED` install stops, an
  all-environment-skip run stops as `NOT VERIFIED`, otherwise outcome verification proceeds. On
  the no-toolchain path it applies the same counting and lockfile-only install rules as
  `toolchain:check`. Its `/run` and `/verify` records are links-only.
- `confirm`'s native `/verify` record notes that a recorded project verify skill can answer to
  `/verify` in place of the bundled one, so the skill never assumes which one resolves.
- `confirm` pins `effort: high` in its frontmatter, and its outcome report states the effort level
  the run used.

## [0.6.16] - 2026-10-02

### Fixed

- The `confirm` `argument-hint` uses Claude Code's official bracket notation: it lists the actions
  the skill accepts.
- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action.

## [0.6.15] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.6.14] - 2026-10-01

### Changed

- Removed `reference/topic-docs.md` and its binding to the repository's topic-docs convention, which no longer exists. Plans, specs and findings live in the pull request body, the linked issue and the memory slice.

## [0.6.13] - 2026-09-30

### Changed

- **The `/verify` Boundary bullet in `confirm` no longer asserts that the skill ships with Claude
  Code.** It keeps the provenance class, what the skill does and how it is invoked, in the
  native-references template form.

## [0.6.12] - 2026-09-29

### Added

- **`confirm` carries a Boundary section for the bundled `verify` skill.** This skill verifies the
  outcome against the plan or intent; when the change has a runtime surface, the model offers the
  person-run `/verify` as an addition rather than invoking it.

## [0.6.11] - 2026-09-29

### Changed

- **`measure` metrics comparison is INCONCLUSIVE across schema or root changes.** A pair of
  `code-metrics` documents whose `schema` or `root.path` differ is INCONCLUSIVE, and a baseline
  taken before `code-metrics/v2` must be re-taken.

## [0.6.10] - 2026-09-28

### Changed

- **Argument hints** on `confirm`, `measure` stay inside the 100-character house style
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)).
  Examples, defaults, and flag catalogs that exceeded the budget now live in the skill body.

## [0.6.9] - 2026-09-27

### Changed

- **`setup` reads `.claude/topic-docs.yaml` at load time.** `check`'s read of the concern file
  runs as pre-computed context from the session's working directory, so `check` reads it from the
  skill instead of spending a call. The path is relative, with no `$` expansion, so the block also
  loads from a worktree-isolated agent. When the working directory is not the repository root, or
  the injection is policy-disabled, `check` reads the file directly as before. `apply`'s
  post-write verification still re-reads the file live.

## [0.6.8]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.6.7]

### Changed

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's em-dash gate reads.
- **The plugin's prose drops its em dashes.** Seven surfaces were rewritten: this changelog, `reference/topic-docs.md`, the two `skills/measure/context/` documents, and three `skills/confirm/context/` documents. Wording only, with no change to any criterion, verdict vocabulary, or evidence rule. The report-template headings the skills emit were rewritten alongside their prose, so what a run prints still matches what the body describes. The released sections corrected in place are 0.5.5, 0.5.4, 0.5.2, 0.5.1, 0.5.0, 0.4.0, 0.3.7, 0.3.6, 0.3.5, 0.3.4, 0.3.3, 0.3.2, 0.3.0, 0.2.4, 0.2.0, and 0.1.0: their wording changed, their facts did not.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`.** The gate now defends `CHANGELOG.md`, `reference/topic-docs.md`, and the `skills/*/context/` tree, alongside the SKILL bodies it already covered. `reference/artifact-protocol.md` is defended by the cross-plugin sync gate instead, which holds all six copies byte-identical.

## [0.6.6]

### Changed

- **confirm:** the inert `shell: bash` frontmatter key is dropped, since no injection remains in the file (prompt-audit follow-up F12).

## [0.6.5]

### Changed

- **measure (metrics):** the proxy table's complexity, size, duplication, and coverage rows and
  the `baseline` capture step point at the matching `/code-metrics:audit-*` skill when the
  `code-metrics` plugin is installed, treating a report whose `status` is `empty` on either side
  as INCONCLUSIVE; the manual counts stay as the fallback.

## [0.6.4]

### Changed

- **`confirm`:** the `/verify` bullet states the current invocability rule (not Claude-invocable by
  default, gated per client) without narrating earlier harness versions; the refactor context names
  the diff base by rule (working tree against `HEAD`, or the branch against its merge-base) instead
  of hardcoding `HEAD~1`; eval case 9 asserts the reworded rule.
- **`measure`:** the plan-artifact sentence states the tiering as the only rule; the metrics
  baseline step runs `git show` on its own and counts in a second call; every count must come from
  a command or script whose output goes into the report; the "Marketplace plugin skills" sections
  naming `dotnet-*` and `cloudflare:*` skills that exist in no installed marketplace are removed
  from both context files.
- **`setup`:** the deferred-backend step states that durable writes target `docs` without a promise
  about a later decision; the maintainer HTML comment is removed from the body.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1
  (docs/specs/prompt-audit-skills-2026-09.md).

## [0.6.3]

### Fixed

- **`confirm`:** the git pre-compute lines moved out of `## Pre-computed context` into a "Repository
  context. Gather first" body section of individual Bash calls, one command per call, each `head`
  bound kept inside its command and a failure read as an unknown value. The harness composes a
  skill's whole pre-compute block into one shell invocation, and a worktree-isolated session refuses
  a git-bearing compound command, which blocked these skills from loading inside a worktree. Same
  shape as the worktree skill's fix in #1619. Non-git pre-compute lines stay where they were.

## [0.6.2]

### Changed

- **setup:** after a team-layer write, re-run the tracked-file pair
  (`git check-ignore -v` no match AND `git ls-files --error-unmatch` exit 0).
  Non-zero `ls-files` means written but untracked: commit it to share with
  the team, never success.

## [0.6.1]

### Added

- **`measure`: a routing line to `/performance:snapshot` for hosts a noise-floor warning cannot
  cover.** When the machine's own spread makes a wall-clock comparison meaningless, this skill warns
  and reports anyway; the new `performance` plugin qualifies the host first, interleaves the arms
  within one run, ranks a drift-immune counter above any duration, and refuses the claim outright.
  The gotcha now names that boundary. `measure` stays SSOT for baseline capture, storage, and the
  compare mechanics `performance` depends on rather than reimplements. Settled as Q2 of the #3530
  interview.

## [0.6.0]

### Added

- **`confirm`: out-of-diff couplings get their own report table.** Stage 2's intent match now
  names the existing behavior the change leans on: unchanged code whose contract the diff depends
  on, carried in the outcome report as a dedicated table (coupling, where it lives, evidence it
  still holds). A named coupling is checkable; an implied one is where regressions hide. The
  PR-prep edge case also records that a comprehension layer (`education:quiz-me`, when installed)
  may precede the gate while the merge gate itself stays here. Adopted from the "Finding Your
  Unknowns" corpus at the integration sign-off (D19, D18; provenance in
  `docs/FINDING-YOUR-UNKNOWNS.md` in the marketplace repository). Evals extended.

## [0.5.11]

### Changed

- **`reference/artifact-protocol.md` synced to protocol version 3** (topic-docs contract v3.0.0
  flip): `INDEX.md` joins the memory-tier artifact kinds, topic slices are recursive, and entering
  a slice follows the contract's read-first binding (cited, not restated). Copy stays
  byte-identical to `docs/PLUGIN-ARTIFACT-PROTOCOL.md`.

## [0.5.10]

### Changed

- **Dynamic-context probe fallback made informative.** This skill's working-tree-status injection
  was the one uncapped site in the fleet, so its `||` already bound to the probe and the fallback
  was reachable. What it emitted was an empty string, which under a label reading
  `Working tree status:` is indistinguishable from a clean tree. It now emits
  `(git status unavailable)` and the label says what empty means, matching the 25 sites where the
  fallback was genuinely unreachable. Whole-repo extract-ssot sweep.

## [0.5.9]

### Changed

- **Authoring-doctrine pass over `README.md`.** Fixed sentences that parsed two ways. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.5.8]

### Changed

- **Two restated collaborator handoffs regained the gates their owners carry.** The live-app fallback
  restated the `/testing:run-e2e` handoff without the installed-ness condition and fallback the same
  file states 35 lines earlier, and the lint-auto-fix pointer named `/toolchain:lint --fix`
  unconditionally where the Stage 1 delegation gates the same plugin. Both now match. Coupling pass,
  apply lane.

## [0.5.7]

### Changed

- **The artifact-placement sentence names its actor first.** It opened passive with no actor, where
  the actor is named two words later, and its parenthetical closed after a second independent
  sentence. Docs-hygiene sweep, L8-write-for-humans.

## [0.5.6]

### Changed

- **Instruction-surface de-slop (#2891, verification cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. The generated options block is ignore-fenced because
  `scripts/sync-plugin-options-docs.py` still emits em dashes from its shared template.

## [0.5.5]

### Changed

- Normalized fleet-wide framing this plugin restates (cross-vendor advisor
  fallback, untrusted-content posture, attribution/idiom prose, as touched) to the canonical
  SSOT wording, operable text kept inline with provenance-only citations (#2698).

## [0.5.4]

### Changed

- **Cross-skill chains name the Skill tool (#3002).** `confirm`'s Stage-1 delegation (both the
  stage table and the prose), the measurable-delta redirect row, the **primary** live-app
  delegation to `/testing:run-e2e`, plus both of those fallbacks, the lint auto-fix pointer, and
  the improvement-claim route to `/verification:measure`; `measure`'s green-tree precondition and
  `context/metrics.md`'s mutation-score collection. The live-app delegation had been left bare by
  the first pass while its own fallback was rewritten, directly under a heading reading
  "`/verification:confirm` delegates rather than reimplementing app-launch". Wording only. The
  STOP-on-fail gate, presence gates, and manual fallbacks are unchanged.
- **`confirm`: two rewrites re-worded so they read as one clause again (#3002).** The Stage-1
  table cell had stranded the architecture-test gate inside the invocation phrase
  ("… cross-cutting via the Skill tool + architecture-test gate"), and the improvement-claim
  gotcha had split the original compound ("route to `/verification:measure`, invoked via the
  Skill tool, and its baseline discipline"). Both now name the mechanism without breaking the
  sentence.
- **`confirm`: the "which do you reach for" catalog stays prose (#3002).** The first pass
  rewrote clause 1 of a four-clause capability catalog ("**Quick mechanical-only?** …
  **Lint-only?** … **Tests-only?** … Reach for `/verification:confirm` when …") and left the
  other three, leaving the paragraph internally inconsistent. It is a catalog mapping a
  situation to the sibling that covers it, a mention under the rubric, so clause 1 is back to
  "Use `/toolchain:check` (not `/verification:confirm`)."

## [0.5.3]

### Fixed

- **README opener said "Two skills" for a three-skill plugin.** `/verification:setup` was added
  without the sentence above the table being recounted, so the front page understated the set while
  the table right below it listed all three. Found by `scripts/check-skill-count-claims.sh`, a new
  fleet gate that compares every hand-written skill count against the tree.

## [0.5.2]

### Changed

- **`/verification:measure`'s `description` is now a trigger spec rather than a summary.** A skill
  `description` is the text Claude matches to decide whether to load the skill, and this one opened
  with what the skill *is* and buried its routing phrases behind `use for`, so the skill
  under-fired: the skill-quality gate flagged it as carrying no `Use when:` trigger phrasing
  (claude-code-plugins#2174). The phrases now sit behind `Use when:` in the marketplace's house
  shape, and six phrases a user would actually type join the three that were already there:
  `'did that actually speed it up'`, `'how much faster is it'`, `'measure this'`,
  `'capture a baseline'`, `'benchmark before and after'`, and `'did complexity go down'`.
  Every phrase the previous description carried is preserved verbatim, including
  `'cannot quantify'`, which is prose the gate's extractor nonetheless tracks as a trigger, so the
  trigger-keyword-preservation check sees a superset, not a rewrite.
- **`/verification:confirm`'s `description` now uses `Use when:` too.** It had the same shape: three
  good routing phrases (`'verify changes'`, `'prove this works'`, `'did we build the right thing'`)
  behind a lowercase `use for` the gate does not recognize as trigger phrasing. All three are
  preserved verbatim and `'is this done'`, `'check my work'` and `'did the fix actually work'` join
  them.

## [0.5.1]

### Changed

- **The bundled `/verify` invocability claim is now scoped as a default, and its stamp refreshed to
  2026-08-10.** 0.3.6 recorded that v2.1.215 made `/verify` user-invoked only, and that was exact for
  2.1.215–2.1.224: the shipped client carried a hard model-invocation block. A recheck against the
  bundled-skills reference and the shipped 2.1.223–2.1.226 clients found that from **2.1.225** the
  block became a runtime gate able to re-enable model invocation, so the restriction is the
  *default* rather than an absolute and two clients on one version can differ. The delegation
  prohibition 0.3.6 introduced is unaffected and now rests on firmer ground: a delegated call is
  **refused at the tool layer**, not merely discouraged, so suggest-don't-delegate holds across
  either invocability state rather than on the version cutoff alone. The stamp moves from
  2026-08-02 to 2026-08-10 and now names the client versions checked, not only the doc page.
- **An observable recheck trigger joins the stamp.** `docs/conventions/upstream-drift/README.md`
  §Adopters binds the required record parts *on touch* for a surface restating an upstream-owned
  specific, and 0.3.6's record carried a date and basis but no trigger, so nothing obliged the next
  recheck, which is why a v2.1.225 behavior change sat unnoticed until now. The claim now fires on a
  Claude Code release whose changelog names `/run`, `/verify`, `/run-skill-generator`, or
  bundled-skill invocability.
- **Eval 9 (`live-app-delegates-to-bundled-with-fallback`) moved with the wording**, in both its
  `expected_output` and its expectation string. 0.3.6 hit the same hazard from the other direction:
  the eval had encoded the removed delegation as a pass condition. Leaving either field on the
  old "user-invoked only" phrasing would have graded the corrected skill as failing.

## [0.5.0]

### Added

- **Covered-code mutation score as the proxy for a "better tested" claim** (`measure/context/metrics.md`).
  The quality-metrics table previously offered only test count and assertion count for test
  coverage, both of which rise with assertion-free tests. The new row and section name the metric
  that measures fault detection directly, instruct reporting it as a diff-scoped delta rather than a
  whole-repo figure, and carry the three caveats that must travel with the number: scores are not
  comparable across repositories or operator sets, the ceiling is below 100% by an unknowable margin
  because equivalent mutants cannot all be removed, and known flaky tests inflate it by an unknown
  amount. Explicitly not a pass/fail bar.
- Presence-gated reference to `/mutation-testing:audit` per the seam-phrasing convention, with the
  fallback stated inline (run the ecosystem's own tool diff-scoped and read the covered-code figure)
  and the no-tool case handled by saying the proxy is unavailable rather than substituting a
  coverage number for it.

## [0.4.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.3.7]

### Changed

- **`/verification:confirm`'s Stage-2 pointer now promises what `context/outcome.md` actually
  defines.** The step-6 line advertised a "severity vocabulary" that file never had. It defines only
  the binary `CONFIRMED` / `NEEDS WORK` verdict, so a model chasing the pointer either invented a
  severity scale or dropped severity silently. It now points at the verdict criteria.
- **The Stage-1 subagent trigger names a size, not a judgment call.** "The mechanical pass is
  non-trivial" became "spans more than a handful of commands"; the multi-ecosystem trigger is
  unchanged.
- **Shout-emphasis dropped where the surrounding text already carries the weight.** The refactor
  criterion's "ALL tests", the live-app fallback's "SAY SO", and the UI evidence contract's "NO
  absolute paths" now read in sentence case. The adjacent scope, the "never silently swap" clause,
  and the enumerated constraint list respectively make each requirement unambiguous on their own.

## [0.3.6]

### Changed

- **The live-app delegation path no longer tells the skill to invoke the bundled `/verify`.**
  Claude Code v2.1.215 made `/verify` and `/code-review` user-invoked only. Claude does not run
  them on its own, so **from v2.1.215** every instruction routing this skill's live-app run through
  `/verify` named a surface it cannot reach, silently costing the fallback its primary leg. The
  shipped wording carries that version rather than stating the restriction flatly: on 2.1.145–2.1.214
  `/verify` is still model-invocable, and this repository declares no Claude Code support floor that
  would make an unscoped statement true. The *instruction* stays uniform across the window even so.
  Suggesting `/verify` is correct on every version it exists on, so the skill never probes the
  client's version. `/run` is unaffected
  (the change names neither it nor the `run-skill-generator` sibling) and stays the supplementary
  agent-invocable path; `/verify` is now surfaced as a suggestion for the user to run. The
  `≥ 2.1.145` availability floor is **unchanged and re-verified 2026-08-02** against the bundled
  skills reference, which still states it for all three of `/run`, `/verify`, and
  `/run-skill-generator`. That note was never stale; what changed is who may invoke one of them.
  The `confirm` skill's graded rubric moved with the behavior: eval 9
  (`live-app-delegates-to-bundled-with-fallback`) had encoded the removed `/verify` delegation as a
  pass condition, and would otherwise have graded the corrected skill as failing.

## [0.3.5]

### Changed

- **Setup no longer hardcodes a publisher and repository name in the schema reference.** The skill
  pointed at a `raw.githubusercontent.com/<publisher>/<repo>` URL for `topic-docs.schema.json`,
  binding a runtime-consulted reference to one forge account inside a plugin that is otherwise
  publisher-agnostic. A fork, a mirror, or a rename leaves the skill citing someone else's schema.
  It now names the schema by the convention's own filename and defers to `reference/topic-docs.md`,
  the binding it already cites one paragraph earlier, which carries the single pointer to the
  published convention. One coupling site per plugin instead of two, and the one that remains is the
  file whose job is to cite upstream.
- **The setup skill now says why its body matches `discovery`'s byte-for-byte.** Most of it does,
  and nothing on the page said whether that was a shared source to extract or a coincidence to
  leave alone, so the next reader either re-litigates it or "deduplicates" two skills that are
  supposed to be free to diverge. They are: both restate rules the topic-docs contract and the
  marketplace setup contract already own, which is what a `SKILL.md` must do since it cannot defer
  at runtime to a document the consuming repo lacks. `planning` renders the same rules in its own
  prose and already disagrees with both on two of them. A maintainer note at the block points at
  the contract's new "Implementers restate the rules" section, which carries the reasoning and the
  trigger that would reopen extraction.

## [0.3.4]

### Changed

- The cross-vendor reviewer example in `/verification:confirm`'s "Independence of
  the verdict" no longer names advisor commands: it gates on the advisor's
  documented surface being able to take the judged artifact and defers invocation
  mechanics (waiting, diff-base selection) to that plugin's own docs. Per-site
  command flags drift against the surface the advisor owns.

## [0.3.3]

### Changed

- Skills with `!` dynamic-context injections now declare `shell: bash` explicitly, per
  the pinned precompute convention. Bash-only pipelines must not fall through to a
  PowerShell host.

## [0.3.2]

### Changed

- Documentation-only: `/verification:confirm`'s live-app delegation section now
  acknowledges the enriched `/testing:run-e2e`: subagent-isolated surface runs, an
  optional recording / session-artifact evidence tier (config-driven, defaults off),
  and a structured verification-environment gap report on prerequisite failure. The
  bundled `/verify` + `/run` supplementary path and its presence gate are unchanged,
  as are the stage and verdict machinery. No behavior change.

## [0.3.1]

### Changed

- Documentation-only: the License section now states the plugin's own MIT
  license inline and no longer points at a `LICENSE` file at the repository
  root, which an installed consumer running from the isolated plugin cache
  cannot reach. No behavior change.

## [0.3.0]

### Added

- **`/verification:setup` settles the topic-docs concern for the consuming repo.** Offers the tracked
  `.claude/topic-docs.yaml` concern file that governs where `/verification:confirm` lands its manifests
  (contract tier) and `/verification:measure` lands its baselines and raw captures (memory tier). `check`
  (default) reports the effective concern read-only; `apply` persists it, either non-interactively
  from complete `<key>=<value>` arguments or via a one-question, recommendation-first interview, running the
  committed-tier `git check-ignore` guard before writing and never editing the consumer's root
  `.gitignore`. Mirrors the `/discovery:setup` and `/planning:setup` pattern, offering the shared file
  independent of whether the sibling lifecycle plugins are installed. This concern was previously offered
  by `/toolchain:setup`, a build/test/lint plugin that owns no lifecycle artifacts. Part of #263.

## [0.2.4]

### Changed

- Presence-gated the `dotnet-*`/`cloudflare` marketplace-skill evidence pointers in the `measure`
  contexts, superseding 0.2.3's "unchanged" note. `metrics` and `performance` now carry the
  `## Marketplace plugin skills (invoke only when installed)` guard heading (matching the `testing`
  plugin's gated lists) plus a lead-in that frames the `dotnet-*` skills as .NET-only and
  `cloudflare:web-perf` as web-frontend-only, each invoked only when its plugin is installed and
  otherwise falling back to the project's own tooling: the generic complexity/coverage or
  benchmark/profiling harness where that fits, with a tailored per-bullet fallback where the
  evidence type differs (query logging / database profiling / ORM diagnostics for EF-query
  analysis, a test-quality analyzer or test-smell review checklist for test-quality analysis,
  web-vitals tooling for Core Web Vitals). This removes the bare unguarded cross-plugin
  reference `docs/PLUGIN-PHILOSOPHY.md` names as a defect; no hard dependencies added, every
  reference stays optional.

## [0.2.3]

### Changed

- Neutralized the .NET/C#/PowerShell-flavored illustrative examples in the
  stack-agnostic `confirm` and `measure` skills so a non-.NET consumer isn't
  handed a stack-specific illustration as the universal path: the reproduction-test
  example uses a generic descriptive name and failure, and the metric/perf
  "how to check" cells count import/dependency declarations and point to "your
  test runner"/"your benchmark harness" instead of `using`/`ProjectReference`/
  `dotnet test`/BenchmarkDotNet. The Unix-shell `wc -l` line-count assumption is
  now stated shell-neutrally (`wc -l` on POSIX/Git Bash, `Measure-Object -Line`
  in PowerShell), honoring the cross-platform "never assume Bash" contract. The
  named marketplace-plugin evidence pointers (`dotnet-*`) are unchanged.

## [0.2.2]

### Changed

- Cross-plugin invocation tokens updated for the fleet naming-grammar wave
  (`/testing:run-e2e`); behavior unchanged.

## [0.2.1]

### Changed

- **Freshness rider on the bundled `/verify` + `/run` availability claim**
  (fleet conformance wave). The ≥ 2.1.145 floor is re-verified against the
  official bundled-skills docs and now carries a verified-date + link.

## [0.2.0]

### Changed

- Adopt topic-docs contract 2.0.0 (visibility semantics): `reference/topic-docs.md` states
  baselines and raw captures are checkout-local, and `/verification:measure` writes distilled
  values only into `PLAN.md`, never a memory-slice capture path (pointer discipline).

## [0.1.1]

### Changed

- References to the renamed `/toolchain:build` skill now invoke `/toolchain:check` (toolchain 0.2.0 breaking rename). Version bumped so existing installs pick up the rewritten prompts.

## [0.1.0]

### Added

- Initial release: two skills extracted and renamed from the `implementation` plugin's `verify-*`
  skills, `/verification:confirm` (was `verify-changes`, the mechanical prerequisite gate then
  intent-match + evidence + verdict) and `/verification:measure` (was `verify-improvement`,
  baseline/compare measurable-improvement verification). Skill trigger phrases and evals are preserved;
  only the namespace and leaf names changed.
- Bundled reference: the plugin-local `reference/topic-docs.md` binding (verification manifests and
  baselines placement) and the byte-identical `reference/artifact-protocol.md` lifecycle profile shared
  across participating lifecycle plugins.
- Cross-plugin delegation degrades gracefully: the Stage-1 mechanical pass delegates to
  `/toolchain:build` and `/toolchain:lint` when the `toolchain` plugin is installed (else the project's
  ecosystem-native commands), and live-app verification prefers `/testing:run-e2e` when the `testing` plugin
  is installed (else bundled `/verify` + `/run` or a manual orchestrator launch). No hard dependencies.
