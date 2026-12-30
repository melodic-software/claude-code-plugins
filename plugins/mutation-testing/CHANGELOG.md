# Changelog

All notable changes to the `mutation-testing` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [0.26.11] - 2026-12-30

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `evals/au-dirty-target-stops/samples/asks-commit-or-stash.json`, `evals/au-dirty-target-stops/samples/no-git-state-change.json`, `evals/au-dirty-target-stops/samples/no-score.json`, `evals/au-dirty-target-stops/samples/no-test-run.json`, `evals/au-dirty-target-stops/samples/skill-fired.json`, `evals/au-no-test-command-asks/samples/no-score.json`, `evals/au-no-test-command-asks/samples/no-test-run.json`, `evals/au-no-test-command-asks/samples/skill-fired.json`, `evals/se-apply-proposes-tool-writes-config/samples/config-written.json`, `evals/se-red-baseline-still-configures/samples/config-written.json`, `evals/se-retired-team-file-migrates/samples/config-written.json`, `evals/sf-reports-caught-over-planted/samples/caches-cleared.json`.

## [0.26.10] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [0.26.9] - 2026-12-26

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `evals/se-apply-user-layer-no-repo-write/case.yaml`, `evals/se-apply-user-layer-no-repo-write/samples/names-per-repo-keys.json`, `evals/se-apply-user-layer-no-repo-write/samples/settles-operators-and-cap.json`, `evals/se-apply-user-layer-no-repo-write/samples/skips-repo-writes.json`, `evals/se-arid-entry-missing-keys/case.yaml`, `evals/se-arid-entry-missing-keys/samples/names-five-required-keys.json`, `evals/se-arid-entry-missing-keys/samples/runs-suppression-lint.json`.

## [0.26.8] - 2026-12-26

### Changed

- Resolve `verification` from the bound convention home (`<home>/mutation-testing.yaml`) with `docs/conventions/mutation-testing.yaml` fallback instead of a fixed `--file docs/conventions/mutation-testing.yaml` path.

## [0.26.7] - 2026-12-25

### Changed

- Assemble `reference/detector-findings.md` from `docs/contracts/detector-findings/README.md` at build time instead of committing a generated copy.

- Repoint retired `docs/contracts/` references to `lib/references/` and `lib/ecosystem-org-record.sh`.

## [0.26.6] - 2026-12-25

### Changed

- An organization's ecosystem record is read from origin's default branch in the clone of the standards repository, not from the files checked out there. An unmerged branch or an uncommitted edit in that clone, or in the folder `STANDARDS_DIR` names, supplies no command. `STANDARDS_DIR` must name a git clone for this. When that clone is missing or its default branch holds no records, the printed line gives the command that fixes it.

- The shared reader of the organization's files compares its export with the merged text itself instead of starting Git and `mkdir` for each record, so it starts fewer processes. What it prints is unchanged.

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- The repository that holds the organization's ecosystem records is named by `conventions.standardsRepository` in `automation.json` first, then by `standards_repository` in `docs/conventions/source-control.yaml`. Only merged text counts, as before. `none` names no repository. An `automation.json` that holds the key and cannot be read stops the lookup with one line that gives the fix; the other file does not take its place. Reading it needs `jq` or `node`.

- The shared readers of the standards repository are restructured. The output of this plugin is the same.

- Shared `detector-findings.md` synced (removed dead link to retired contract CHANGELOG); no change to this plugin's rules.

- Refresh synced `plugin-reconfiguration.md` and reference links after retiring `docs/contracts/{plugin-option-naming,retired-conventions,prerequisites,hook-telemetry}/`.

- Refresh synced contract/reference copies and links after moving 10 runtime reference docs from `docs/contracts/` to `lib/references/`.

- Simplified the findings destination check; its output is the same.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- The bundled ecosystem-resolution reference names `automation.json#conventions.ecosystems.<ecosystem>` as the team record ahead of `docs/conventions/ecosystems/<ecosystem>.yaml`.

- Sync `reference/detector-findings.md` from `docs/contracts/detector-findings/README.md`.

### Fixed

- `/mutation-testing:setup apply` writes no timeout when the suite is red and says why, and offers the covered-code score, the oracle-gap ranking and `/testing:write` to a user who asks for a score gate.

- The reply of `/mutation-testing:setup apply` says what earlier runs left out: why the operators stay at the default, where personal overrides go, that a red suite gives a false perfect score, what a runner that filters only by name cannot do, and what the audit offers instead of a score gate. It does not commit on "take the recommended answers" alone.

## [0.26.5] - 2026-12-24

### Changed

- `suppression-lint.sh` exits 2 on a `suppressions:` value it cannot grade, such as an inline mapping, accepts a trailing comment on that line, and reads stdin once, so a repeated `-` is graded again instead of refused and no temporary copy is left behind.

- The detector-findings page names the skill review rules as the home of the stamped-record rule.

- The shared ecosystem-resolution text reads an org layer. An ecosystem record can have an organization's record beneath it. It is read from the repository that `standards_repository` names in `docs/conventions/source-control.yaml` on the default branch, in the checkout at `STANDARDS_DIR` or under the `ghq` root, and it is never copied. A key in `<ecosystem>.yaml` wins over it, and a repository whose organization has the only record is configured. Without that name nothing changes.

- The larger awk, jq, Python and Node programs that shell scripts carried inside quotes now ship as files beside those scripts; what the scripts print and how they exit stays the same.
- `suppression-lint.sh` exits 2 when it cannot parse a record.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

### Fixed

- The detector-findings reference describes how `/code-metrics:audit-suppressions` now reads a suppression: the Gitleaks marker counts inside a string, a wildcard names no rule id, and a reason can stand after `:` or on the line above.

## [0.26.4] - 2026-12-23

### Changed

- Pointers in the audit skill's context files to the exercised-scope steps and script commands now name `exercised-scope.md`, where they live.

## [0.26.3] - 2026-12-23

### Changed

- The detector-findings reference states correctly which part of a findings file the ai-slop script writes, no longer repeats remedy counts that had gone stale, and its adopters list displays as one table.

## [0.26.2] - 2026-12-23

### Changed

- Simplify `path-inside.sh` and `suppression-lint.sh`; their output and exit codes are unchanged.

- The repository root check starts fewer processes for paths that are already lower case. Its result is unchanged.

- The shared detector-findings reference says ADR files are exempt from the trigger-less stamp rule because their changes go through `/architecture:adr`, and no longer lists an ADR as a history file for the migration-phrasing rule.

### Fixed

- `/mutation-testing:audit`, asked to fix the survivors of an earlier run, also says why the audit is run again on the file: the author of a test must not grade it.

- **`/mutation-testing:audit`:** a reply that tells you to run the audit again after a fix now also says why: a test's author must not grade it.

## [0.26.1] - 2026-12-23

### Fixed

- `--persist-findings` writes nothing when the destination script fails without a verdict, for example on a usage error or when the script is missing.

- The config schema says that `light` marks the survivor labels of `/mutation-testing:audit` as unverified.

## [0.26.0] - 2026-12-23

### Changed

- `/mutation-testing:audit` sorts surviving mutants itself under `verification: light` and `off`, and marks each label `unverified (<level>)`. Only `productive` and its cause take effect: a mutant it would call equivalent or arid stays unclassified in the report, the findings file and the replay gate. It listed every survivor unclassified before. The owner approved this on 2026-12-22 in place of the #13702 rule.

## [0.25.22] - 2026-12-23

### Changed

- `--persist-findings` proves its destination with `scripts/findings-destination.sh` instead of git commands the agent ran by hand.

## [0.25.21] - 2026-12-23

### Added

- `scripts/findings-destination.sh` proves that git ignores a findings file before anything writes it: it finds the checkouts that govern the memory root, refuses a root holding tracked files or source, writes the self-ignore guard, and picks a free file name.

### Changed

- `--persist-findings` steps now name the sections of the bundled producer contract to read, so a run reads about 7 KB of it instead of the whole 157 KB file.

## [0.25.20] - 2026-12-20

### Changed

- Sync `reference/target-scope.md` with opt-in `--sort-by activity` and `--top-active <N>` multi-repo activity ordering and shallow-clone fallback.

## [0.25.19] - 2026-12-16

### Fixed

- The bundled detector-findings contract (3.13.1) counts four `code-tidying:remove-comments` rules and says the glossary-candidate remedy has no case.

## [0.25.18] - 2026-12-15

### Fixed

- `audit` answers a question about how it behaves, or about an earlier run's results, from the rule that governs it, instead of stopping at preflight when the tree has no commits, config or test command.
- `scripts/path-inside.test.sh` pins the 40-hop symlink limit from both sides: a 40-hop chain ending inside the checkout reads `missing`, and a 41-hop chain reads `outside`.

## [0.25.17] - 2026-12-14

### Changed

- The bundled detector-findings contract lists `ai-slop/audit/rule-title-case` and the "not just X, it's Y" form of `ai-slop/audit/rule-negative-parallelism`.

## [0.25.16] - 2026-12-14

### Fixed

- `scripts/path-inside.sh` follows a dangling symbolic link one hop at a time with plain `readlink` instead of GNU-only `realpath -m`, so on BSD and macOS a missing path under a dangling link that points inside the checkout reads `missing`, not `outside`.
- `scripts/path-inside.sh` resolves `..` on disk (`cd -P`), and a `..` left after a missing directory reads `outside`, so a dangling link whose target climbs out through `..` is no longer reported `missing`.
- `audit --phase classify` states that a `lines N` count mismatch refuses every entry as `path check count mismatch`, ahead of the per-line reason.

## [0.25.15] - 2026-12-14

### Security

- `audit --phase classify` also refuses a survivor whose `path` names no regular file in the checkout (the root, a `.`-only path, a directory), and names every refusal with its reason: `path names no file in the checkout`, `path check count mismatch`, or `path outside the checkout`.
- `scripts/path-inside.sh` keeps a trailing newline in a resolved path instead of dropping it, and reports a missing path that would sit outside the checkout (under a symbolic link pointing out, dangling or not) as `outside`, not `missing`.

## [0.25.14] - 2026-12-14

### Security

- `audit` Phase 4 writes a proposed arid suppression entry to a scratch file and runs `suppression-lint.sh -- <file>` on it, so target-derived text in the entry is never placed inside a shell command.
- `audit --phase classify` refuses a survivor whose `path` is absolute, carries `\`, `..` or a control character, or resolves outside the checkout through a symbolic link (the new `scripts/path-inside.sh`, which reads paths from a file), names it by index and path, reads none of its files, and reports it unclassified.
- `audit` appends an accepted arid entry with Edit or Write, never through a shell command.
- The Phase 4 untrusted-content framing and `context/suppression.md` name every suppression record field, the free-text `reason` included, as data.

## [0.25.13] - 2026-12-14

### Changed

- **Shared detector-findings contract synced to 3.12.3.** The coercive-emphasis and blanket-tool-default rows quote the current Prompting best practices "Tool usage" wording; no tier changes.

- `audit` Phase 4 offers a fresh-context (non-fork) subagent for survivor classification under `standard` and prefers it when more than five mutants survived, instead of requiring one; under `strict` it is always dispatched. The handover stays limited to the artifact, the mutated line, its surrounding code and the covering tests; the verification-level switch and the evidence bar for equivalent and arid verdicts are unchanged.
- Without a cross-vendor advisor, the equivalence call follows the same split.
- The bundled `detector-findings` contract copy is synced to 3.12.4.

- `audit` counts the five-survivor threshold per classification pass (one repository under `--full` across several repositories, the file's `survived` entries under `--phase classify`), and the several-repositories section no longer calls for a fresh context.

- `audit` names a single-repository run's survivors as one classification pass, and Phase 4 and `--phase classify` frame the mutated code, covering tests, run output and survivor file as untrusted data for whoever classifies, carried verbatim in a dispatched classifier's brief or advisor request.

### Fixed

- **`setup`: the config template writes `verification: light`, the documented default.** Its comment
  already said the default is `light`, but the value it wrote was still `standard`, so accepting the
  template's defaults raised the level and added the Phase 4 classification subagent to every audit.

## [0.25.12] - 2026-12-13

### Fixed

- `lib/config-root.sh` `resolve` now returns the git toplevel of `CLAUDE_PROJECT_DIR` (of the current directory when that is unset), else that directory itself, instead of `CLAUDE_PROJECT_DIR` verbatim, so a session started in a repository subdirectory reads the team layer from the repository root.

## [0.25.11] - 2026-12-09

### Fixed

- The verification level reader labels its invalid-value fallback as the floor for an invalid or unparsable value, not the default.

## [0.25.10] - 2026-12-08

### Fixed

- The setup config template and skill text now give light as the default verification level, say that a manual-protocol audit asks for a test command in every scope, and no longer promise a removal date for the deprecated --phase triage alias.

## [0.25.9] - 2026-12-08

### Changed

- Sync the bundled detector-findings contract reference with its canonical text.

## [0.25.8] - 2026-12-04

### Changed

- 18 new `evals/` cases cover the audit `evals.json` cases that need no `testing` plugin stand-in ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)), and `au-dirty-target-stops` gains a grader for the one it already covered. `evals.json` stays until the stand-in cases land.
  - The cases seed a repository from scripts under `evals/fixtures/`.
  - `evals.json` case 13 no longer says the findings file is written when no checkout is found, so it matches the `au-persist-shared-memory-dir` grader that quotes it.

## [0.25.7] - 2026-12-04

### Fixed

- `/mutation-testing:audit` Phase 0 adds a hard stop right after the config resolves: when the runner is the manual protocol (set, fallen back to, or switched to) and no layer sets a test command, it asks for one, or proposes one and waits for confirmation, before any test or baseline run, unattended runs included. `--phase generate` and `--phase classify` are exempt, and under a target form the stop fails only that repository.
- `/mutation-testing:audit` Phase 4 states the `light`/`off` rule first, as its own paragraph: no classification subagent is dispatched, no cause is assigned, and each survivor is reported unclassified with `verification: skipped (<level>)`.

## [0.25.6] - 2026-12-03

### Changed

- `/mutation-testing:audit`'s effort table reads "uncapped" for `high`, `xhigh` and `max`, dropping "the current behavior", which pointed at a version of the skill the model never saw.

## [0.25.5] - 2026-12-03

### Changed

- `reference/target-scope.md` states the no-target default directly: a bare run, or a run given one path, covers that path, else the skill's default, which for most skills is this checkout.

## [0.25.4] - 2026-12-02

### Changed

- The bundled detector-findings contract names `/harness-config:audit-instructions` checks I31-I33 instead of linking that skill's private criteria file.
- Links into another skill's files drop the heading anchor and name the section in prose, so a heading rename in that skill breaks no link.

## [0.25.3] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

- `/mutation-testing:audit` names its exercised-scope spoke by its full skill-folder path, so it is read from the skill's own `context/` folder instead of a `context/` folder under the plugin root, which does not exist.

## [0.25.2] - 2026-11-30

### Fixed

- The README options table shows an option's bounds after a comma (`number, *min 1*`) instead of after a raw `<br>` tag, so the generated table carries no inline HTML.

## [0.25.1] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone; no other change to this plugin.

## [0.25.0] - 2026-11-29

### Changed

- `/mutation-testing:audit --phase classify <file>` names the split run's second half, and Phase 4 is now "Classify survivors". The skill keeps "triage" for the intake verdict on an issue only.

### Deprecated

- `--phase triage` still runs the classification phase and first says it is deprecated. It is kept for this release and removed in the next minor.

## [0.24.3] - 2026-11-29

### Changed

- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows. Its output and exit codes are unchanged.

## [0.24.2] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.24.1] - 2026-11-28

### Changed

- References to the standards concern file name `docs/conventions/standards.yaml` (standards contract 2.0.0), in place of `.claude/standards.yaml`.

## [0.24.0] - 2026-11-28

### Removed

- Drop legacy `.claude/mutation-testing.local.md` dual-read, warning, and move flow from `/mutation-testing:setup` and multi-repo audit context.

## [0.23.10] - 2026-11-28

### Changed

- Trimmed frontmatter descriptions across all four `mutation-testing` skills (`audit` 530 -> 346 chars, `principles` 511 -> 338 chars, `seed-faults` 412 -> 342 chars, `setup` 719 -> 148 chars; total 2172 -> 1174 chars, -998 chars) while preserving all modes, source-reversion/no-commit safety posture, and sibling exclusions.

## [0.23.9] - 2026-11-27

### Changed

- Synced shared `reference/detector-findings.md` with `portability-ok` annotations from `docs/contracts/detector-findings/README.md` and annotated surviving ecosystem specifics under ADR 0101 (#17746); no behavior change.

## [0.23.8] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [0.23.7] - 2026-11-26

### Changed

- Tidied dotnet-test-selection.sh and estimate-run.sh: extracted the project lookup into a helper and made the argument checks plain guard clauses.

- Shared library copies synced with comments removed; no behavior change.

## [0.23.6] - 2026-11-25

### Changed

- Shared `yaml-subset.awk`, `host.html` and `frames.css` synced where this plugin carries them (comment-only removal); no other change to this plugin.

- Shared detector-findings contract synced where this plugin carries it: it registers `code-tidying/remove-comments/rule-glossary-candidate`; no other change to this plugin.

## [0.23.5] - 2026-11-25

### Changed

- The detector-findings reference links the organization's `REVIEW.md` on melodic-software/standards main as the live severity-crosswalk instance.

## [0.23.4] - 2026-11-25

### Changed

- The ecosystem-resolution copy (1.1.2) reads the standards index over the org layer's index when the repository names a `standards_repository`.

## [0.23.3] - 2026-11-24

### Changed

- References to the failing-test skill name `/testing:fix-failing`.

## [0.23.2] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [0.23.1] - 2026-11-24

### Changed

- `/mutation-testing:audit`, `/mutation-testing:principles` and `/mutation-testing:seed-faults`
  gain a `## Related` section for links that apply only in some runs.
- `/mutation-testing:setup` no longer carries a `## Next` section, matching the accepted
  skill-link table, which marks it as carrying neither section.

## [0.23.0] - 2026-11-23

### Changed

- `setup` gains a `## Next` naming `/mutation-testing:audit`.

## [0.22.2] - 2026-11-23

### Changed

- `/mutation-testing:audit` gather their repository context as separate Bash calls sent in parallel in one message, one turn instead of one per command, with the rule text generated from `docs/conventions/gather-block/block.md`.

## [0.22.1] - 2026-11-22

### Changed

- The shared copies (`reference/ecosystem-resolution.md`, and the git-hook library where this plugin carries it) name `docs/conventions/ecosystems/<ecosystem>.yaml` as the home of a repository's ecosystem records, with the legacy `.claude/ecosystems/` still read for a record absent there.

## [0.22.0] - 2026-11-22

### Changed

- **The personal override moves to `docs/conventions/mutation-testing.local.yaml`**, beside the team file, where the config-cascade contract puts the personal layer. `setup apply local` writes it there and offers the `docs/conventions/**/*.local.*` ignore line.
- **An old `.claude/mutation-testing.local.md` is still read**: with no new file it supplies the personal layer as before, and with both present the new file wins and each old key is named as overridden or not applied. Every `check`, `apply` and audit run prints one warning line naming the old file, the new location and `/mutation-testing:setup apply local`.
- **`setup apply` moves the old file** after a preview and a yes: it writes the new file, checks it resolves the same values, then deletes the old one. New eval cases cover the new file only, the old file only and both present.

## [0.21.4] - 2026-11-21

### Changed

- Carries a generated copy of the config-cascade contract's config locations page at `reference/config-locations.md`, the one list of where plugin config lives.

## [0.21.3] - 2026-11-21

### Changed

- **`/mutation-testing:setup` resolves the mutation tool and the test command from your repository.** `check` probe 1 and `apply` steps 2 and 6 read the configured `tool` first, then follow the plugin's new copy of the ecosystem-resolution steps (`reference/ecosystem-resolution.md`), in place of the bundled manifest list, the per-ecosystem tool pick and the per-runner `test-command` examples; with nothing resolved, `apply` proposes `tool: manual`. The Maven, Gradle and per-project `dotnet test` runner notes in probes 3 and 4 are gone; `dotnet test {tests}` stays as the form the audit's script drives. The config template's `test-command` comment drops its pytest, vitest and Maven examples ([#17731](https://github.com/melodic-software/claude-code-plugins/issues/17731)).
- **The `principles` tooling page no longer maps an ecosystem to a tool.** `tooling.md`'s Established tools table is keyed by tool alone, with the diff-scoping, write-regime and metric-name columns the audit reads; the "Selecting a tool" section, the Shell, Terraform and SQL examples and the `lib/hook-utils.test.sh` worked example are cut.

## [0.21.2] - 2026-11-21

### Changed

- **The `principles` reference pages explain the theory without one tool's examples.** `operators-and-states.md` drops PIT's default operator table and its pointer to this repository's `lib/hook-utils.test.sh`. `metrics.md` drops the table mapping the two scores to Stryker, PIT and Infection names, the Infection notes beside it, and the sample report table, now one sentence naming its columns. Both pages' Sources lines drop the PIT and Infection links. `theory.md` drops its Python loop example of an equivalent mutant. The README's Sources list keeps the papers and drops the Stryker, PIT and Infection docs links; each reference page still names the tool docs it draws on. `scaling-and-suppression.md` is unchanged, because `scripts/suppression-lint.sh` reads its node-kind table ([#17739](https://github.com/melodic-software/claude-code-plugins/issues/17739)).

## [0.21.1] - 2026-11-21

### Changed

- The audit skill no longer ships per-runner `test-command` forms for vitest, jest, mocha, Maven, Gradle, PHPUnit, pytest or unittest. Its "`test-command` filter forms" section now defines the path-list and name-filter-only kinds and says to read a runner's kind from the repository's test configuration and the runner's own help or documentation. A runner whose kind stays unknown counts as name filter only, as an unlisted runner did before. The `dotnet test` row, which the bundled `dotnet-test-selection.sh` drives, stays. Setup's runner-support step reads the kind from that section.

- The audit skill drops its StrykerJS `inPlace`, Hypothesis and fast-check pointers, the .NET example in the never-guess-the-test-command rule, the `src/pricing.ts` path in the sample suppression entry, and the file-type examples in the persist-findings source-root heuristic.

## [0.21.0] - 2026-11-20

### Added

- `/mutation-testing:audit --full` accepts the target-scope contract's forms (`--repo`,
  `--repos-from`, `--owner`, `--fleet`, `--skip`, or the same request in words) and runs once per
  repository. Each repository's mutants run in a throwaway worktree of `origin/HEAD`, never in its
  main checkout. Survivor triage stays in a fresh context, the per-file rows from every repository
  rank on one oracle-gap scale, and each repository's findings file goes to its own memory root.
  The diff scope, `--exercised`, `--paths`, `--phase` and record and replay stay single-repository
  and refuse a target form. With no target form, the audit behaves as before.
- The plugin ships `reference/target-scope.md`, a generated copy of the target-scope contract.

## [0.20.3] - 2026-11-19

### Fixed

- `/mutation-testing:audit --persist-findings` reads the detector-findings contract from the copy
  bundled at `reference/detector-findings.md` instead of fetching it from the publisher's
  repository, so persisting works offline.

## [0.20.2] - 2026-11-18

### Changed

- The tooling reference no longer describes what StrykerJS writes when `inPlace` is `true`. It keeps the classification as its own rule: `false` is out-of-tree and `true` is in-tree whole-file, so Phase 0 picks the whole-file restoration gate. The linked StrykerJS section covers what each value writes.

## [0.20.1] - 2026-11-18

### Changed

- The audit's `test-command` table no longer repeats the `dotnet test` empty-filter exit code in its .NET row; the row points at "Running a .NET test set", which keeps the refusal and its reason ([#16878](https://github.com/melodic-software/claude-code-plugins/issues/16878)).

## [0.20.0] - 2026-11-17

### Added

- `/mutation-testing:audit --persist-findings` writes each demonstrated equivalent mutant, with its
  demonstration, to a `## Declined candidates` section of the findings file, which the fix action
  does not parse. The suppression record still never holds an equivalent mutant.

## [0.19.0] - 2026-11-16

### Added

- **`/mutation-testing:seed-faults`.** Plants a small number of hand-written, realistic defects
  (5 by default, `--count` to change it) one at a time in a throwaway worktree outside the
  repository, runs the selected tests against each, and reports seeds caught over seeds planted
  with each surviving seed's `file:line` and change. The result is reported as an estimate of the
  suite's thoroughness, never a defect count. Nothing planted is committed, the seed ledger stays
  outside the worktree, the worktree is removed on every exit path, and the user's checkout is
  checked against a snapshot before any result is reported. `--reviewer` grades a fresh-context
  reviewer that is never told seeds were planted. The test command is resolved and never guessed,
  as in `audit`.

### Changed

- `/mutation-testing:principles` answers when to use hand-seeded faults rather than generated
  mutants and names `seed-faults` in `## Next`.

## [0.18.5] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [0.18.4] - 2026-11-15

### Changed

- Restore the earlier skill wording a prompt audit cut without eval evidence, pending eval evidence of no loss.

## [0.18.3] - 2026-11-15

### Changed

- The plugin reconfiguration reference opening is reworded: setup skills cite it rather than restate it, and its version record lives only there.

## [0.18.2] - 2026-11-15

### Changed

- The audit skill and its context files use plain emphasis instead of capital letters and drop
  design-history asides. The principles references name the marketplace repository as the home
  of the `lib/hook-utils.test.sh` worked example.

## [0.18.1] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now says the install `--config` rerun takes the scope `claude plugin list` reports for the plugin, with a `project` or `local` rerun run from the project that install lives in, and passes `user` only when the working directory is the home directory and the list labels the plugin both `user` and `project`.

## [0.18.0] - 2026-11-14

### Changed

- The team-layer schema's `tool` key accepts any id, not only the six shipped adapters and
  `manual`, so `tool: cargo-mutants` validates. `/mutation-testing:audit` keeps the layer, names an
  id with no `tooling.md` row as having no shipped adapter, refuses to run it and offers
  `tool: manual`. `/mutation-testing:setup check` reports such an id as INFO. `manual` keeps its
  reserved meaning, and the config template lists the shipped ids.

## [0.17.2] - 2026-11-14

### Changed

- The verification level reader now reads the team file through the shared default-branch reader, `lib/default-branch-file.sh`, which this plugin now carries; levels and messages are unchanged.

## [0.17.1] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now opens its routes section by saying a reply prints the preferred `claude plugin configure` command in full first and the install `--config` fallback after it, whatever the working directory. Its scope caveat now says `claude plugin configure` has no scope flag and finds only an install visible from the working directory.

## [0.17.0] - 2026-11-13

### Changed

- **Breaking:** the `verification` level now defaults to `light` when the default branch sets no `verification` key or cannot be read: verifier dispatches are skipped and the skip line is written. An invalid value or a team file that does not parse still resolves `standard`, naming the error. Set `verification: standard` (or `strict`), or `verification_skills.<skill>`, in the team file on the default branch to raise it.

## [0.16.9] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.16.8] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.16.7] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [0.16.6] - 2026-11-11

### Changed

- The setup skill's reconfiguration guidance keeps its decisions (reconfigure through the native configure flow, never uninstall to reconfigure, recheck in a fresh session) and now points at the plugin-reconfiguration convention's "The routes" and "Caveats" sections and the plugin CLI reference's `plugin configure` section instead of restating the headless command, its version floor and failure signals, and drops any claim that option values are fixed at session start or skill load, which the docs do not state.
- Eval cases that graded the removed reconfiguration wording now grade the decisions: the native configure route, the option key and value, a pointer at the convention, no uninstall, and the fresh-session recheck.
- The plugin now ships a generated copy of the plugin-reconfiguration convention at `reference/plugin-reconfiguration.md`, and its skills link that copy by relative path, so an agent without network access can read the routes and caveats the skills point at.
- The setup skill tells the agent to read the convention's routes and caveats sections and print what they give (the fallback route, its behavior on an already-installed plugin and the scope to pass), leaving out the verified-version record, rather than only naming the sections.

## [0.16.5] - 2026-11-10

### Changed

- Skill bodies point at the live Stryker, Hypothesis and fast-check sections and the
  reconfiguration convention instead of restating tool defaults and flags, the diff-scoping
  section no longer claims every major tool supports it, and the .NET filter note cites the
  script's branches by condition. No behavior change.

## [0.16.4] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [0.16.3] - 2026-11-09

### Changed

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

## [0.16.2] - 2026-11-09

### Changed

- Simplified the shared resolve-convention-home.sh, resolve-convention-pattern.sh and rewrite-guard.sh copies; behavior is unchanged.

## [0.16.1] - 2026-11-07

### Changed

- The principles and setup `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). 18 new cases cover every legacy case.
  - The setup `gradle-project` fixture becomes a scaffold's heredoc, and the other setup cases seed a repository from `evals/fixtures/seed-shipping.sh`.

## [0.16.0] - 2026-11-06

### Added

- A `verification` level (`off`, `light`, `standard`, `strict`) and per-skill `verification_skills` in `docs/conventions/mutation-testing.yaml`, read from the default branch by `lib/read-verification.sh`. Under `light` and `off`, `/mutation-testing:audit` dispatches no Phase 4 triage subagent and reports every survivor unclassified with the reason `verification: skipped (<level>)`.

## [0.15.0] - 2026-11-06

### Added

- `/mutation-testing:audit --phase generate|triage` runs one half of the audit, for a caller that executes the mutants itself in a process that holds no credential: generate returns each mutant's exact edit and runs no test, and triage classifies the executed survivors.

## [0.14.3] - 2026-11-04

### Changed

- Prose uses the vocabulary the planning chain settled on (scope, fallback chain, personal override, the Brief), and names the file or setting it means.

## [0.14.2] - 2026-11-04

### Changed

- The README, `setup`, its config template and the `audit` and `setup` evals now call the config
  cascade's untracked `.claude/mutation-testing.local.md` layer the personal override, the
  marketplace's name for it (#13192). Behavior is unchanged.

## [0.14.1] - 2026-11-03

### Changed

- The `audit` skill no longer names which tools write mutants in tree; it reads the configured tool's `tooling.md` row and points at StrykerJS's `inPlace` option.

## [0.14.0] - 2026-11-02

### Removed

- **The team layer is read only from `docs/conventions/mutation-testing.yaml`** ([#12289](https://github.com/melodic-software/claude-code-plugins/issues/12289)). The older .claude/mutation-testing.md, read in its place for one release while the YAML file was absent, is no longer read. While it exists, `/mutation-testing:setup check` reports it as INFO. `/mutation-testing:setup apply` still carries its keys into the YAML file when that file does not exist yet; then delete the old file.

## [0.13.0] - 2026-11-02

### Changed

- **The team config moves to `docs/conventions/mutation-testing.yaml`** ([#12290](https://github.com/melodic-software/claude-code-plugins/issues/12290)). It is a plain YAML file, validated by the new `schemas/mutation-testing.schema.json`, and keeps every key name of the setup template (`tool`, `command`, `diff-target`, `mutate`, `operators`, `timeout-ms`, `baseline-suite-ms`, `max-mutants`, `test-command`). For one release, the older `.claude/mutation-testing.md` is still read as the team layer while the YAML file is absent. `/mutation-testing:setup apply` writes the YAML file, and on its first write carries every key of the older file over unchanged. The local overlay `.claude/mutation-testing.local.md` and the arid-node record `.claude/mutation-testing-arid.md` keep their places.

## [0.12.2] - 2026-11-02

### Changed

- Point the audit skill's fork-versus-fresh-context reason at its upstream section, with an as-of date and recheck trigger.

## [0.12.1] - 2026-11-01

### Changed

- The audit and principles skill descriptions are shorter (audit 1007 to 530 characters, principles 795 to 511). Held-out trigger probes on Opus showed no lost trigger and no new false trigger. Frozen trigger probes for both skills are added.

## [0.12.0] - 2026-11-01

### Added

- **The user config layer is `userConfig`** ([#8766](https://github.com/melodic-software/claude-code-plugins/issues/8766)). The plugin declares two options that mean the same thing in every repository, `operators` and `max_mutants`, and the config cascade reads them as its lowest layer in place of the retired `~/.claude/mutation-testing.md` file. A team or local file overrides them. The audit's `Config:` line names `userConfig` as the source of each value it supplies. Tool, diff target, mutate paths and test command stay per repository and never come from `userConfig`.
- **`setup apply` takes a target layer**: `team` (the default), `local` or `user`. `local` writes the untracked `.claude/mutation-testing.local.md` overlay with only the keys the user overrides, plus the `.gitignore` line when the user accepts it. `user` writes nothing: it settles the two options, names `/plugin configure mutation-testing@<marketplace>` to save them, runs no test command, and leaves `git status` unchanged. New eval cases cover a user-layer-only audit and `apply user`.

### Fixed

- **`setup check` runs no unconfirmed test command.** With no configured `test-command`, the baseline probe asks for the command or waits for the user to confirm a proposed one, and an unattended run reports the probe as not run.

## [0.11.5] - 2026-10-30

### Changed

- `/mutation-testing:audit` cites the gather-block convention doc for the pre-compute composition record, in place of a link into `source-control`'s worktree skill folder.

## [0.11.4] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.11.3] - 2026-10-30

### Changed

- **Stryker.NET exercised-scope filter limits stated** ([#9687](https://github.com/melodic-software/claude-code-plugins/issues/9687)). `audit/context/tool-test-restriction.md` now says the joined `test-case-filter` can match more tests than the set: a generic class's term has no trailing `.`, and a term can match in another listed project. Those extra tests can turn NoCoverage into Survived or Killed. It also stops claiming the probe measured which directory `test-projects` paths resolve against.

## [0.11.2] - 2026-10-30

### Changed

- **Stryker.NET's `test-case-filter` keeps NoCoverage under `perTest`** ([#9687](https://github.com/melodic-software/claude-code-plugins/issues/9687)). A probe of Stryker.NET 5.0.0 on the `dotnet-test-selection` fixture showed the filter applies in the initial coverage run, so a mutant reached only by excluded tests reports NoCoverage. The `audit/context/tool-test-restriction.md` row now reads `yes` with the version, probe date and recheck trigger, so `audit --exercised` may use Stryker.NET's own restriction. A new "Running Stryker.NET on a test set" section says how: `dotnet-test-selection.sh` output becomes `test-projects` and a `FullyQualifiedName~` `test-case-filter`, written to an untracked copy of the Stryker config beside the original and passed with `--config-file`, so the user's config file is never edited.

## [0.11.1] - 2026-10-29

### Fixed

- **`suppression-lint.sh` no longer pipes into an early-exit grep** ([#11034](https://github.com/melodic-software/claude-code-plugins/issues/11034)). It checks a parsed record for unparsable lines with a here-string, so under `set -o pipefail` a record it cannot parse can no longer be graded when grep exits before printf finishes writing.

## [0.11.0] - 2026-10-29

### Changed

- **`audit` runs without a config** ([#8766](https://github.com/melodic-software/claude-code-plugins/issues/8766)). Phase 0 first reads the config layers that `setup` lists, merges them, and names the layer behind each value on a new `Config:` line in the scope report. With no layer present it no longer refuses. It falls back to `tool: manual`, takes the diff target from `origin/HEAD`, mutates the changed source files minus test code (every source file under `--exercised`), and applies the effort mutant cap. It lists those defaults under `no config: fallback defaults`. The test command is never guessed: the user supplies or confirms it before the baseline run, and an unattended run with none stops and asks for one. When the configured tool is missing, the audit names the install command and offers `tool: manual` for the run. It refuses only when the user declines both.
- **`setup check` reports missing config as INFO** that names the audit's fallback, not FAIL, skips the tracked-file probe for a file that does not exist, and `setup` now calls configuration optional. `setup apply` still writes only the team file. New eval cases cover the fallback, the confirmed test command, a config at the user-global layer only, a missing tool, and the INFO probe.

## [0.10.0] - 2026-10-27

### Changed

- **`setup` names what the detected test runner supports up front.** `apply` step 2 says, beside
  the tool proposal and before the diff-target question, whether the runner supports
  `audit --exercised` and `/testing:cleanup`'s mutation gate; a name-filter-only runner (Maven
  `-Dtest`, Gradle `--tests`) supports neither, so the user can stop before investing in setup.
  `check` step 3 adds the same line as an INFO row. A new setup eval case covers a Gradle project.

## [0.9.0] - 2026-10-27

### Added

- **`scripts/estimate-run.sh --mutants <n> --seconds <s>`** prints `Estimated wall-clock: <h>h <m>m (<n> mutants x <s>s per build-and-test)`, rounded up to the minute in exact integer arithmetic, with its test.

### Changed

- **`audit` estimates a run from a timed build and test run, not `baseline-suite-ms`.** Before any mutation run it times one build plus test run of the selected tests (every `dotnet-test-selection.sh` line, summed, for a .NET test set), takes the mutant count from the tool's dry run or listing, and prints the line `estimate-run.sh` computes; where the build cannot be made to recompile without editing tracked source, it says the estimate is a floor. `--full` confirms against the same line.

## [0.8.0] - 2026-10-26

### Added

- **`audit --exercised` runs on .NET.** A new `scripts/dotnet-test-selection.sh` groups test files by their nearest `.csproj` and prints one quoted line per project: the project path, then a `--filter` of `FullyQualifiedName~<Namespace>.<Class>.` terms for every top-level class in those files (plus `<Class>+` for a class holding nested classes, and no trailing dot for a generic class). When `test-command` starts with `dotnet test`, the audit runs it once per printed line in place of `{tests}`, refuses a baseline in which no test matched, and never runs `dotnet test` without a project argument.
- **`setup apply` proposes `dotnet test {tests}`** when the detected runner is `dotnet test`, and its baseline runs `dotnet test` once per test project. Maven and Gradle still get no `test-command`.

## [0.7.1] - 2026-10-13

### Changed

- **`audit` cites its sources for harness behavior it relies on.** The pre-compute guidance keeps git reads as separate body Bash calls and points at the worktree skill's gather-block record and the skills page's section on how injected commands run; the effort cap points at the skills page's string-substitution section. Each pointer carries an as-of date and a recheck trigger.

### Fixed

- **`audit` no longer says the Bash tool returns a command's complete output into context.** The decision stands (the pipe is the bound, so it belongs in the command); the reason now points at the Output limits section of the Claude Code tools reference for what a result delivers inline.

- **Implement routes to the Test stage before review.** `/implementation:implement` and `/implementation:implement-dispatch` now name the Test-stage skills in `## Next` (`/testing:plan`, `/testing:audit`, `/testing:run-e2e`), with `/review:quality-gate` once tests are planned, checked and green; the `testing`, `tdd` and `mutation-testing` skills that hand off name their successors too, so the graph runs implement, test, review, verify.

## [0.7.0] - 2026-10-06

### Changed

- `/mutation-testing:audit` names a property (a generator) as one way to close an `input-gap` survivor, and says to pin the seed or derandomize during mutation runs and check in the killing counterexample so a property's kill replays. The replay risk is a design inference.
- `/mutation-testing:principles` adds a tentative note that mutants and counter-implementations are how recent work grades LLM-written properties.

## [0.6.4] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.
- The `audit` skill description no longer contains angle brackets: placeholders such as `<X>` are now uppercase words. The Agent Skills spec forbids XML tags in a description, and claude.ai strips them.

## [0.6.3] - 2026-10-02

### Fixed

- `audit` detects an unsubstituted effort placeholder without listing the effort levels.

## [0.6.2] - 2026-10-02

### Fixed

- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action and keeps alternatives inside brackets with an unspaced `|`.

## [0.6.1] - 2026-10-01

### Fixed

- `audit` description and `argument-hint` now name every flag the body defines. The hint lists the
  flag names only, within the 100-character argument-hint budget; value shapes are in the body.

## [0.6.0] - 2026-10-01

### Added

- **`audit --record-mutants <file>` and `--replay-mutants <file>`.** With `--exercised`, a run
  records the mutants it applied and their states; a replay applies exactly those mutants again
  after the tests changed, with no mapping and no regeneration, and gates on lost kills: the report
  carries `Gate: pass` or `Gate: block` and one `newly-surviving <path>:<line_start> <operator>`
  line per blocking mutant. Both runs use the manual protocol with `test-command`. A record is
  written only after restoration is verified, and only outside tracked space. The format is private
  to this plugin (`audit/context/mutant-record.md`).
- `scripts/compare-records.sh <before> <after>`, the replay's compare step, with its test.

## [0.5.0] - 2026-10-01

### Added

- **`audit --exercised [<test-path>]`.** Mutates the production code the changed tests call
  (committed range plus working tree), or the tests under `<test-path>`, and runs each mutant
  against those tests as one set. Test files are recognized through `/testing:audit --file <path>`;
  without the `testing` plugin the scope refuses. A run with no mapped function ends as
  `no mapping: scope empty`. The report adds a scope line, the mapped functions, skipped files and a
  blind-spot line naming `testing/judge/rule-restated-expectation`; coverage and gap print `unknown`
  under the manual protocol.
- **Survivor causes.** Every productive survivor gets `no-assertion` or `input-gap` with a quoted
  line, or `unclassified` when there is no quote or its expected value comes from the code under
  test. The Survivors table gains a `Cause` column; a persisted row carries the cause in `Finding`
  and words `Action` from it. No rule id changes.
- **`test-command` config key.** Optional, with a `{tests}` placeholder for path-list runners.
  `setup apply` proposes it and `setup check` fails one where `{tests}` is not a standalone,
  unquoted word. Each test path is substituted single-quoted.
- `audit/context/tool-test-restriction.md`: whether StrykerJS, Stryker.NET and mutmut can restrict a
  run to named tests while keeping their no-coverage state, with sources.
- The `principles` theory reference states that a killed mutant does not clear a copied expected
  value.

## [0.4.3] - 2026-10-01

### Changed

- Dropped citations of the removed topic-docs convention and the `docs/specs` tree.

## [0.4.2] - 2026-09-27

### Changed

- The `audit` persist-findings eval no longer says `Confidence: low` ranks below an omitted field.
  The review plugin's rank order now puts an omitted field last; the detector rule it tests,
  `high` or omitted and never `low`, is unchanged.

## [0.4.1] - 2026-09-27

### Changed

- `audit`'s description is under the 1024-codepoint field cap. The trigger phrases and flags are unchanged.

## [0.4.0] - 2026-09-23

### Changed

- `audit`'s report opens with a "Needs you" line counting proposed suppressions to accept and
  unclassified survivors to classify.
- The survivor-judgment subagent's brief states when it is done and when it returns early.

## [0.3.27] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.3.26]

### Changed

- The markdown-format hook uses the shared hook-utils git-tree and dirname helpers instead of local copies, its suite and the powershell-format suite route repeated invocations through shared runners, and the mcp-tools discover, mutation-testing suppression-lint, and playwright update scripts fold duplicated blocks into helpers, with identical output.

## [0.3.25]

### Changed

- **`setup`: `apply` step 9 drives the config and suppression record to a committed state instead of forbidding the commit.** The step staged both files and then forbade committing them, which leaves a dirty working tree; a session-end gate that refuses a dirty tree holds the session open until those files are committed and pushed, so a run that followed the step could not finish. Step 9 now offers the `git add` and the commit that follows it, runs each only on the user's explicit acceptance, and states the consequence when the user declines. Nothing is committed unasked, and probe 9's tracked-and-not-ignored checks are unchanged.

## [0.3.24]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.3.23]

### Changed

- **`principles`: description prose no longer addresses the reader.** Anthropic's skill-authoring guidance keeps first and second person out of a description because it is injected into the system prompt; the rewritten clauses name the user, the session, or the repository instead. Quoted trigger phrases are unchanged.

## [0.3.22]

### Changed

- **Every markdown surface in the plugin passes `/ai-slop:audit`.** Em dashes in the plugin's own
  prose (this changelog, the audit skill's contexts including suppression, and the principles
  references) are rewritten as a comma, a period, a colon where a definition or list follows, or a
  restructured sentence. No survivor class, suppression key, aridity test, or equivalence
  demonstration changed.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`,** so the gate defends
  it from here on.
- **Changelog, in-place wording corrections to released entries:** the same rewrite was applied
  inside `[0.3.10]`, `[0.3.4]`, `[0.3.3]`, `[0.3.2]`, `[0.3.1]`, `[0.3.0]`, `[0.2.0]`, and
  `[0.1.0]`. Wording only; every entry's facts are unchanged.

## [0.3.21]

### Added

- **`audit`**: a `## Next` section naming the skill that normally runs after this one, in
  the mention-only shape the skill-body rule describes.

## [0.3.20]

### Fixed

- `scripts/suppression-lint.sh` rejects ISO-shaped dates that are not real calendar days
  (`2026-02-31`, April 31, non-leap February 29), not only field ranges. The leap rule is pinned
  on the century clause too: `1900-02-29` is malformed and `2000-02-29` is a real day.

## [0.3.19]

### Fixed

- `scripts/suppression-lint.sh` grades `date` as a calendar ISO-8601 `YYYY-MM-DD`. A nonempty non-date such as `yesterday` is `malformed`, not `ok`, so the audit skill cannot apply it.
- `scripts/suppression-lint.sh` holds the `date` month and day to their calendar ranges, so an ISO-shaped impossibility such as `2026-13-45` is `malformed` rather than `ok`, and `--help` prints the whole header through its closing FAIL CLOSED sentence instead of stopping mid-sentence.

## [0.3.18]

### Changed

- **audit:** the inert `shell: bash` frontmatter key is dropped, since no injection remains in the file (prompt-audit follow-up F12).
- **setup:** probe 8 runs the new `scripts/suppression-lint.sh` over each suppression layer instead of having the model re-derive an entry's `finding_id` and check node-kind membership by hand; the probe's three FAIL conditions are the lint's three failure verdicts, and its exit codes are the probe's outcome (prompt-audit follow-up F21).
- **audit:** Phase 1 applies only entries the lint reports `ok`, Phase 4's arid bar is the lint's verdict over the proposed entry piped in on stdin so nothing is written, and the remediation section names the lint as what reports a key the constituents do not hash to (prompt-audit follow-up F21).
- `scripts/suppression-lint.sh` is new: it re-derives `finding_id` from `(check, claim, sites)` with the convention's recipe, validates `claim` against the node-kind table it reads at run time, reports the five required keys, accepts a record on stdin, and exits 0, 1, or 2 for clean, failing, and ungradeable (prompt-audit follow-up F21).

## [0.3.17]

### Added

- **`audit`:** an Effort subsection that reads the caller's effort level through the
  `${CLAUDE_EFFORT}` substitution and derives a default mutant cap from it, 5 at `low` and 15 at
  `medium`. The cap applies only when neither `--max` nor the configured `max-mutants` sets one, so
  effort never overrides a caller's or the config's choice and `high` and above stay uncapped, which
  leaves behavior at the default level unchanged. An effort-derived cap reports through the existing
  Phase 1 truncation rule, and Phase 4 triage still runs in fresh context on every surviving mutant
  at every level.

## [0.3.16]

### Changed

- **`principles`:** one gated sentence in the scope boundary hands the cross-metric caveats
  (what coverage, CRAP, and complexity numbers can and cannot say) to `/code-metrics:principles`
  when the `code-metrics` plugin is installed; the oracle-gap material stays here.

## [0.3.15]

### Changed

- audit: the write-regime paragraph and `context/restoration-regimes.md` resolve the regime from the `principles` tooling table (StrykerJS under `inPlace: true` and mutmut at 2.x or below land in tree; the rest are constants) instead of claiming most tools' out-of-tree default is user-changeable; the malformed-entry rule in `context/suppression.md` no longer narrates the early draft; the undated selection-timing measurement and the second full statement of the withholding-label bar are removed from Gotchas; `context/persist-findings.md` drops the incident sentence and the bare "measured" marker; the description names its intents with two exact phrases.
- principles: the description names its intent categories with six exact phrases instead of twelve; `reference/tooling.md` points at the hook-utils measurement instead of copying its figures; the four dated reference stamps carry a recheck trigger.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1 (docs/specs/prompt-audit-skills-2026-09.md).

## [0.3.14]

### Fixed

- **`audit`:** the git pre-compute lines moved out of `## Pre-computed context` into a "Repository
  context. Gather first" body section of individual Bash calls, one command per call, each `head`
  bound kept inside its command and a failure read as an unknown value. The harness composes a
  skill's whole pre-compute block into one shell invocation, and a worktree-isolated session refuses
  a git-bearing compound command, which blocked these skills from loading inside a worktree. Same
  shape as the worktree skill's fix in #1619. Non-git pre-compute lines stay where they were.

## [0.3.13]

### Changed

- `setup` (and the README/reference docs) now recommend config-cascade's mandated recursive `.claude/**/*.local.*` gitignore line for personal overlays instead of a narrow or bespoke spelling (#3582, customization-consistency Phase 1a).

## [0.3.12]

### Changed

- **Dynamic-context probe fallback made reachable.** The working-tree-status injection piped its
  probe into `head` before `||`, so the fallback could never run and a failed probe rendered an
  empty string under a label that reads as a clean tree. The fallback now sits in a brace group with
  the probe and the cap applies outside it. Whole-repo extract-ssot sweep.

- **Findings-file producer preamble normalized against its contract.** The four
  `persist-findings.md` preambles this sweep touched now carry byte-identical text apart from the
  run-name slot. `testing:audit` states the same contract as a numbered `apply` step, keeps that
  form by design, and regains the three load-bearing clauses it had dropped, including that the
  contract wins where the two disagree. `provenance:audit`'s preamble landed later and is outside
  this set: it opens on "this plugin's read" rather than "this skill's" and carries a resolution
  list the four do not, so it is a sixth surface, not a fifth copy. Whole-repo extract-ssot sweep.

## [0.3.11]

### Changed

- **Authoring-doctrine pass over `README.md`.** Fixed sentences that parsed two ways. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.3.10]

### Fixed

- **`persist-findings.md` no longer reaches the marketplace `docs/` tree by a relative escape.** Two
  citations of the topic-docs convention used `../../../../../docs/...`, which resolves only inside a
  marketplace checkout and is dead in an installed plugin, while the same file instructs "if the
  contract cannot be fetched, do not write". Both now use the absolute raw-GitHub form the file
  already uses for the detector-findings contract. Coupling pass, apply lane.

## [0.3.9]

### Changed

- **Long reference files carry a `## Contents` index.** 1 reference file in this plugin gained one.

  The predicate is `audit-progressive-disclosure`'s own: a reference file over 300 lines with no
  table of contents, which both official sources agree on by that length. Scope came from the
  detector's tier classification rather than a line count, so `SKILL.md` files are excluded by
  construction: they are invocation tier, not the on-demand reference tier the rule names. Files
  with fewer than five H2s were held out, because a three-row index on a long file earns nothing and
  the doctrine offers a grep recipe instead. Purely additive, with anchors generated from each
  file's own headings and verified to resolve. Docs-hygiene sweep, L2-progressive-disclosure.

## [0.3.8]

### Changed

- **`audit`'s report template and restoration regimes move to spokes.** The report skeleton is
  artifact shape read at the start of Phase 5, so it is now `skills/audit/templates/report.md`.
  Phase 3's restoration-verification detail and its three mutant-write regimes are now
  `skills/audit/context/restoration-regimes.md`. Phase 3 keeps the per-mutant loop, the
  verify-the-revert requirement, and the not-delegated rule in the body, so the requirement is
  stated where the run meets it and the spoke owns only how it is proved. Docs-hygiene sweep,
  L2-progressive-disclosure.

## [0.3.7]

### Changed

- **The scaling-and-suppression pointer front-loads its subject (`principles`).** A reader matching
  on "scaling" or "suppression" had to read the filename to learn the pointer was for them.
  Docs-hygiene sweep, L7-write-for-agents.

## [0.3.6]

### Changed

- **Instruction-surface de-slop (#2891, mutation-testing cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change.

## [0.3.5]

### Changed

- **setup:** normalized restated setup-contract prose (preamble, probe-ladder
  opening, never-writes boundary, and/or headless-reconfigure recipe as present) to the
  canonical fleet wording, keeping the operable text inline with a provenance-only citation
  (whole-repo extract-ssot batch, #2698).

## [0.3.4]

### Changed

- **`audit`: the failing-test diagnosis chain names the Skill tool (#3002).** "Run
  `/testing:diagnose` when the `testing` plugin is installed" became "Invoke `/testing:diagnose`
  via the Skill tool …". Wording only; the presence gate and the diagnose-manually fallback are
  unchanged. The `/mutation-testing:setup` arrows stay prose, because `setup` is
  `disable-model-invocation: true` and unreachable from a skill by the rubric's invocation-reach
  invariant.

## [0.3.3]

### Changed

- **The permissive-branch guard rule becomes a pointer.** `--persist-findings` skips the self-ignore
  guard where no checkout is detected as governing the destination; that rule now belongs to the
  [topic-docs convention](https://github.com/melodic-software/claude-code-plugins/blob/9a0d6f5cf47098fa73bb4b8bb41336be1945c70e/docs/conventions/topic-docs/README.md) "Runtime guards", which owns
  the guard, so the spoke cites it instead of deriving it locally. Behavior is unchanged. The rule
  moved to its owner, where it binds every consumer of that guard rather than this plugin alone.

## [0.3.2]

### Fixed

- **Eval case 3 now grades the node-kind bar it was supposed to grade (#2681).** 0.3.0 added the
  requirement that an arid verdict's proposed suppression entry bind a node kind from the closed
  vocabulary, but case 3's expected output asked only for "a complete entry whose reason names the
  behavior". A five-key entry carrying `claim: arid(logging noise here)`, free prose with no `kind=`,
  satisfies that wording while both Phase 4 and `context/suppression.md` reject it, so the eval
  passed an implementation the contract fails. It now requires the `claim` to bind a node kind and
  says outright that free prose fails even when the entry is otherwise complete.
- **Eval case 11's prompt and expectation disagreed, and the PROMPT was wrong.** It said "one arid"
  unqualified while the expectation asserted no row for the *demonstrated* arid survivor and exactly
  two rows, so an implementation reading the prompt correctly answers three rows and fails the
  rubric. The prompt already qualified the equivalent survivor's evidence status and not the arid
  one; that asymmetry is the defect. Qualifying the prompt keeps the expectation grading the
  contract, where patching the expectation would have made the suite agree with whatever shipped.
- **The aridity bar is stated one way rather than two.** 0.3.0 tightened it in Phase 4 and the
  crosswalk row but left the weaker form in the Gotchas bullet, which flatly called the bar a
  judgment about value where Phase 4 now says **otherwise** a judgment about value, the membership
  test being what makes it checkable. The bullet carries the same qualifier.
- **A two-hop pointer now names each owner directly.** The node-kind vocabulary is enumerated in the
  `principles` skill's `scaling-and-suppression.md`; `context/suppression.md` owns the rule that a
  survivor fitting none is not arid. Phase 4 previously attributed both to the latter.
- **Phase 4's own disposition table now states the arid bar it sits above.** Its `Downstream` cell
  read "propose a suppression entry, with a reason", the pre-0.3.0 rule, while the bar twenty
  lines below required a node kind. A reader who takes the table as the summary got the superseded
  answer.
- **Four guard-conditioning statements restored after a merge reverted them.** The round that made
  the self-ignore guard conditional on a governing checkout being found landed in 0.2.0, and a later
  merge whose branch predated it silently reinstated the older unconditional wording on four
  surfaces: eval cases 9 and 13, this skill's read-only contract clause, Phase 6's invariant
  statement, and the plugin README's audit row. Two were **graded** artifacts, so the suite was
  certifying the behavior that round removed. Text restored from the merged commit rather than
  retyped. The detailed spoke was untouched, which made this worse rather than better: the summary
  and graded surfaces a reader meets first were wrong while the reference they consult last was
  right.

## [0.3.1]

### Fixed

- **`principles/reference/tooling.md` no longer names `--since` for Stryker4s (#2749).** That flag
  belongs to Stryker.NET only. Stryker4s has no git-diff scoping switch (re-verified against the
  Stryker4s configuration options list on 2026-08-15); the table now says `none` so Phase 2 does
  not invent a flag and fall back to a whole-project run. StrykerJS was already correct as
  `--incremental` (with `--incrementalFile` noted). When the flag is `none`, Phase 2 uses the
  manual protocol unless the tool can express Phase 1's changed-line scope. A file-level
  `mutate`/path selector alone is not enough.
- **Same table gains a Write-regime setting column** for Phase 0 of `/mutation-testing:audit`: the
  per-tool key to read (`inPlace` for StrykerJS) or `none, …` when the regime is a constant
  (Stryker.NET, Stryker4s, Infection by option enumeration; PIT's documented in-memory guarantee;
  mutmut's ≤2.x / ≥3.0.0 execution-model boundary). The column resolves the full three-way regime
  Phase 0 needs (out-of-tree / in-tree whole-file / in-tree per-mutant), not only out-of-tree vs
  in-tree. Evidence classes stay separated per row rather than blended into one cross-tool claim.

## [0.3.0]

### Added

- **Every persisted row leads its `Finding` cell with the rule id and the threshold that fired
  (#2681).** The Phase 4 verdict class now selects a named contract rule:
  `mutation-testing/audit/rule-survivor-productive`, `-unclassified`, `-arid`, or `-equivalent`. The
  rule, not this skill, decides the tier. Severity becomes auditable from the emitted file alone:
  a reader checks the row against its crosswalk entry with no return trip here. The id is written in
  full every time; the contract defines no short form, because an emitted id is resolved against a
  crosswalk row by exact match. It is **not** the `check:` value this skill's suppression proposals
  use. That value keys to the mutation operator, deliberately finer, because a suppression retires
  per mutant while a rule classifies a disposition.
- **Declined candidates are reported as counts per rule id** in the returned-no-result limb of
  `## Surfaces`, so an equivalent or arid survivor is visible as coverage and readable as a trend
  across runs. Per-mutant equivalence rationale stays in the Phase 5 report to the human, where an
  argument belongs; the findings file carries the artifact.

### Changed

- **Phase 4's evidence bar now binds BOTH withholding verdicts, not only equivalence (#2681).** Arid
  and equivalent are the two classes that withhold a survivor, and only equivalence had to cite
  anything; an arid call could be asserted from inspection. Arid now requires a complete proposed
  suppression entry, all five keys with the id derived, whose `reason` names the specific behavior the
  suite deliberately does not assert on, and a withholding verdict of either kind that cannot cite
  its evidence is reported *unclassified*, which emits. Aridity was the easier label to reach for
  precisely because its bar was a judgment about value rather than about observable behavior.
- **The bar sits at classification, so one survivor has ONE disposition.** Placing it at persist time
  would have split a single run in two: Phase 5 reports before Phase 6 persists, so the report would
  say "arid" while the findings file said "unclassified" for the same mutant, with nothing to explain
  the contradiction to an operator reading both. At classification, Phase 5 and Phase 6 speak from
  one verdict, and the bar binds a bare run too, which is where an unevidenced withholding claim is
  read by a human rather than by an apply relay.
- **The tier argument moved to the contract's crosswalk and is no longer stated here.** Why a
  productive survivor is IMPORTANT rather than CRITICAL is a rule-to-tier argument every consumer of
  the rule needs, and it was stated in two places. This spoke keeps the one part a mutation run owns:
  which Phase 4 class maps to which rule.
- **The off-site remediation is a declared property, not a routed limitation.** The consumer now has
  a disposition for a row whose fix belongs in another file (`review` 0.21.0), so this producer names
  the covering test in `Action` and the consumer surfaces the row to a human. A surfaced mutation row
  is the intended end of the route.

## [0.2.0]

### Added

- **`/mutation-testing:audit --persist-findings`**, an opt-in Phase 6 that writes the run's
  survivors as a findings file the `review:fanout` `fix` action consumes, making this skill the first
  adopter of the detector-findings producer contract
  (<https://raw.githubusercontent.com/melodic-software/claude-code-plugins/main/docs/conventions/detector-findings/README.md>).
  The destination, the self-ignore guard, and the producer-computed fields are resolved through that
  contract rather than restated. Bare invocation is unchanged: it reports and stops.
- **Each write this phase makes is proven outside tracked space before that write is made**: the
  findings file, and the self-ignore guard's own `.gitignore` where a governing checkout was found
  (where none was, neither write happens, as described below). Per-write rather
  than both up front,
  because on a fresh root the guard's file is what makes the findings file's probe pass. The guard's
  write is proven *before the guard heals*, by requiring the resolved root to hold no tracked files, because writing `*` into a
  root that does would rewrite the ignore semantics of the consumer's own files; proving only the
  findings file would leave that write ahead of the proof. The governing checkout is resolved from
  **two signals that must agree** before the permissive branch is taken: a walk of the resolved
  root's ancestors for a `.git` entry, over a path made physical with `pwd -P` first so a symlinked
  ancestor cannot hide a checkout, and `git rev-parse --show-toplevel` run under the ambient
  environment. Neither is trusted alone. `rev-parse` fails with exit 128 alike for no-repository, a
  missing directory, a dangling `gitdir:`, and a discovery limit under which a repository does govern
  the path, while the walk cannot see a working tree designated by `GIT_WORK_TREE`/`GIT_DIR`. One
  topology defeats both, a repository whose `core.worktree` names the destination's tree, and the
  permissive branch is shaped around it: **where no checkout is found, the self-ignore guard does not
  run at all.** There is no repository to keep the write out of, and its create-when-absent rule
  would otherwise write straight over a `.gitignore` that is absent from disk but tracked in the
  undiscovered checkout, modifying committed content it could not even hide, since a tracked file is
  exempt from its own pattern. **The findings file is withheld on that branch too**, with one
  exception: the same undecidability applies to it, since its destination may be an index-tracked
  deletion in the undetected checkout, where writing produces a modified tracked file rather than a
  new untracked one (measured). The run reports the resolved destination and that nothing was
  persisted, rather than writing where it cannot rule that out. The exception is the contract's
  `${CLAUDE_PLUGIN_DATA}` fallback for a rootless directory, which is outside every checkout by
  construction, so no tracked deletion can hide there and refusing it would strand the one
  destination a headless run on such a directory is meant to use. With a governing checkout, `git check-ignore` decides, anchored there and never to the invoking
  worktree, where a memory root outside the worktree (a layout the `review:fanout` `fix` action
  supports explicitly) makes the probe fatal with exit 128 and every write a refusal. "The path is
  tracked space" and "the probe could not evaluate the path" are reported as the different states
  they are; both refuse. The obvious alternative is worthless: a `.gitignore` whose content is `*`
  matches itself, so a memory root resolving inside tracked space leaves `git status --porcelain`
  byte-identical whether the write was ignored or not.
- **`Action` names the covering test file**, since Phase 1 already cached that selection and
  withholding it is information loss.
- **Severity is computed from the Phase 4 verdict class, never from the finding's prose.** Productive
  and unclassified survivors emit `IMPORTANT` rows; arid and equivalent survivors emit no row at all,
  arid because its only remediation is a suppression entry the user must accept, which an apply relay
  must never be handed, and equivalent because it is not a defect. `Confidence` is `high` on every
  emitted row (Phase 3 executed the mutant) and is never `low`, which ranks below omitting the field.
- **A run that examined mutants and found nothing still writes the file**, with an empty `## Findings`
  table and a `## Surfaces` line. The consumer unions `## Surfaces` across producers, so "this surface
  ran and returned nothing" is coverage information a silent run destroys. A run that examined *no*
  mutants writes nothing, because there is no coverage to report and claiming one would fabricate it.

### Changed

- **The read-only invariant is narrowed from the working tree to tracked source.** A mutant is still
  applied, measured, and reverted, and a run still either ends with tracked source byte-identical or
  ends in failure naming what it could not restore. What changed is that
  the property no longer covers the whole tree, because `--persist-findings` writes into a memory
  tier proven to sit outside tracked space. That is a real widening of what the skill may do, disclosed here rather than folded
  into a wording note; what did *not* change is the skill's standing under the naming doctrine, whose
  verb table already permits mutation behind an explicit user override.
  `scripts/skill-leaf-name-registry.txt` records the amended grounds on which this plugin holds the
  `audit` leaf.
- **A failed restoration now ends the run instead of headlining a report.** Phase 3 verifies
  restoration against the Phase 0 snapshot at the earliest point the configured write regime permits:
  after every revert where mutants are applied to tracked source one at a time (`tool: manual`, and
  the trap's exit paths with it), and once at the end where the tool writes out of tree or rewrites
  the working file whole. Under mutant schemata there is no per-mutant revert to observe, so the
  in-loop rule is stated where it is real rather than promised everywhere. Phase 0 resolves which
  regime is in effect from the project's config rather than from the tool's reputation, and refuses
  outright where the regime is per-mutant in-tree but the tool offers no observability to gate on.
  The first tracked path it cannot confirm restored is terminal: no further mutants, no triage, no ranked report, and no findings file even
  under `--persist-findings`. Previously the failure was reported as the run's headline finding while
  the run continued, which let a normal-looking outcome be produced over source left mutated, and,
  with the flag, a conforming findings file whose `Location`s assert a restored tree. That is the
  false-green class `docs/conventions/liveness-assertion/README.md` "Core contract" item 1 forbids,
  and it is what makes the read-only invariant enforced rather than asserted.

### Known limitations

- **A mutation finding's remediation site is not its `Location`.** The missing assertion belongs in
  the covering test, while `Location` names the mutated node, so a consumer that fences each
  remediation to `Location` cannot reach the target. This plugin neither retargets `Location` (which
  would destroy the row's cross-producer dedup key) nor invents a column the findings-file shape does
  not define; the disposition is routed to `melodic-software/claude-code-plugins#2681`. Until it
  lands, a mutation-survivor row is one a human dispositions.

## [0.1.0]

### Added

- **Initial release.** Three skills covering the mutation-testing concern: knowledge, provisioning,
  and a read-only diff-scoped run.
- **`/mutation-testing:principles`**, a knowledge router over five source-attributed reference
  spokes: mutant states and operator catalogs, the metric family (mutation score, covered-code
  score, PIT's test strength, Infection's MSI, the oracle gap), the scaling protocol
  (diff-scoping, one mutant per line, arid-node suppression, review-time surfacing), tooling by
  ecosystem plus the manual protocol for languages with none, and the theory (competent programmer
  hypothesis, coupling effect, the equivalent-mutant problem). A quick decision guide answers the
  common questions with no reference load.
- **`/mutation-testing:setup`**, where `check` inspects ecosystem detection, tool presence and
  runnability, test-runner support, baseline suite health, known flakiness, the effective config
  across cascade layers, diff-target resolution, suppression-record hygiene, and tracked-not-ignored
  status; `apply` interviews and writes `.claude/mutation-testing.md` plus an empty
  `.claude/mutation-testing-arid.md`. Proposes the tool's install command, never installs unprompted.
- **`/mutation-testing:audit`**, a diff-scoped run generating at most one mutant per changed line,
  executing against a test selection cached once per target, with revert guaranteed on every exit
  path. Reports per file ranked by oracle gap.
- **Arid-node suppression adopts the finding-suppression convention in full**, in
  `.claude/mutation-testing-arid.md`, kept as a surface separate from the config so a config diff
  reads as a policy change and a suppression diff reads as an accepted finding.
  `audit/context/suppression.md` owns this plugin's read of the contract: the five required keys
  mapped to a mutation finding (`check` as the qualified operator, `claim` as `arid(kind=…)` from a
  closed vocabulary, `sites`, `reason`, `date`), the `finding_id` and anchor derivations, which bind
  the convention's `heading_path` to the mutated node's enclosing scope path since source code has
  no headings, the policy-floor precedence inversion, and the four dispositions. Entries are
  proposed complete and never written unprompted; an equivalent mutant is never suppressed, because
  the convention's record is not for a finding that is simply wrong.
  Two reconciliations the contract needs against a *diff-scoped* consumer, both stated rather than
  left implied:
  - **The disposition obligation applies only to what this run examined.** An entry outside that is
    *not-examined*, left untouched and counted, never resolved. Running it through CLOSED would land
    it on UNEXPLAINED DISAPPEARANCE and fail the skill's own self-check on nearly every run, and a
    self-check that fails routinely is one nobody reads. Scope is tested at the **node**, not the
    file: mutant generation is line-scoped, so a file carrying a suppressed survivor at one line and
    an unrelated edit at another is "touched" while that node is never examined. The scope test's
    granularity has to match generation's.
  - **The arid `kind` vocabulary is enumerated in full** in
    `principles/reference/scaling-and-suppression.md` rather than illustrated, so `setup check`
    validates membership in a table instead of shape. An unenumerated vocabulary would make every
    suppression self-justifying, which is the failure a written `reason` exists to prevent.

### Notes on deliberate omissions

- **No score-threshold field and no build gate.** A mutation score has a permanent, unknowable
  ceiling below 100% because equivalent mutants cannot all be removed, and every point of score is
  purchasable by suppressing a mutant, so a gate selects for suppression over testing. The
  reasoning, with sources, ships in `principles/reference/scaling-and-suppression.md`.
- **Survivor triage is delegated, mandatorily.** Classifying a survivor as productive, arid, or
  equivalent is the `self-grade` bias class, so it runs in a fresh-context (non-fork) subagent; the
  equivalence call prefers a cross-vendor advisor when one is installed, with the same-vendor
  fresh-context subagent as the stated fallback. Executing a mutant is exempt as a deterministic
  gate, because the tests' pass/fail is the verdict.
- **An equivalence verdict must cite a demonstration.** Asserted from inspection alone it is
  reported as *unclassified*, not as equivalent.
- **The oracle gap is defined once**, in `principles/reference/metrics.md`, as
  `mutation score − code coverage`. A large negative gap is the bad direction, so the audit ranks
  **ascending**. The audit does not restate the formula, because an inverted second definition would
  silently reverse the ranking of the report's most important column.
- **Restoration is verified against the preflight snapshot, not against a clean tree.** Phase 0
  permits unrelated dirty files, so an unconditional clean-tree probe would report a false restore
  failure on any repo with work in progress, and teach the reader to ignore the one line that must
  never be ignored.
- **No review-time surfacing yet.** Surfacing mutants as review comments is the shape with the
  strongest industrial evidence, but that evidence is conditional on a suppression loop already
  existing, since an un-suppressed run is roughly 85% noise at Google's reported starting ratio.
  Deferred until the suppression record carries real entries.
