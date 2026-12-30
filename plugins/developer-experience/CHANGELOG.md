# Changelog

All notable changes to the `developer-experience` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [0.8.7] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/check-convention-facts.mjs`.

## [0.8.6] - 2026-12-28

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `evals/sources/harness/test_score_regexes.py`.

## [0.8.5] - 2026-12-27

### Changed

- Resolve user-scope Claude configuration paths via `CLAUDE_CONFIG_DIR` (falling back to `$HOME/.claude`) across runtime scripts instead of hardcoding `$HOME/.claude`.

## [0.8.4] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [0.8.3] - 2026-12-26

### Changed

- The setup skill's exit table covers a repository that declined a convention home.

## [0.8.2] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [0.8.1] - 2026-12-25

### Changed

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- Refresh synced contract/reference copies and links after moving 10 runtime reference docs from `docs/contracts/` to `lib/references/`.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

## [0.8.0] - 2026-12-24

### Changed

- The setup check of the pointer line exits 6, as documented, when `AGENTS.md` cannot be read.

- `/developer-experience:build-cli` settles small open choices in the plan instead of asking about each one. Every pick gets its own line with the alternative, and you can change it when you say yes. It still asks when a choice is hard to undo, touches security, adds a dependency for the whole team, or changes the resulting data or behavior, and when it is unsure.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [0.7.5] - 2026-12-23

### Changed

- `build-cli`: the machine-readable output and help rules now link the current sections of the Claude Code best practices page.

### Fixed

- `build-cli`: options that your request names, such as "in SQLite or in a flat file", count as a choice you left open. The plan asks which one you want instead of picking one.

## [0.7.4] - 2026-12-23

### Fixed

- `build-cli` review: every gap carries its own `file:line`. A missing flag cites the line where it belongs, and missing tests cite the test folder.

## [0.7.3] - 2026-12-23

### Fixed

- **`build-cli`**: a review cites the file and line behind every gap, also for correctness notes outside the rule table.

## [0.7.2] - 2026-12-23

### Changed

- The repository root check starts fewer processes for paths that are already lower case. Its result is unchanged.

## [0.7.1] - 2026-12-21

### Changed

- Default `evals/sources/harness/run-cell.sh` and `evals/sources/judge/judge.py` effort to `medium` when neither `--effort` nor `CLAUDE_CODE_EFFORT_LEVEL` is set, preserving explicit `--effort` and `CLAUDE_CODE_EFFORT_LEVEL` override semantics and isolated child environments (`claude-sonnet-5-5` 24/24 & `claude-opus-5-5` 22/24 matching `high` at 10–40% faster wall time on Claude Code `2.1.353`; Refs: #21381).

## [0.7.0] - 2026-12-21

### Added

- Added optional `--effort <level>` (`low|medium|high|xhigh|max`) passthrough and resolved `effort` / `cli_version` metadata recording to `evals/sources/harness/run-cell.sh` (`meta.json`) and `evals/sources/judge/judge.py` (`labels.jsonl`, calibration, and score rows) without changing default behavior when `--effort` is omitted.

## [0.6.21] - 2026-12-21

### Changed

- Synced shared helpers (`check-convention-facts.mjs`)
  decomposed for Biome complexity limits.

## [0.6.20] - 2026-12-13

### Fixed

- `lib/config-root.sh` `resolve` now returns the git toplevel of `CLAUDE_PROJECT_DIR` (of the current directory when that is unset), else that directory itself, instead of `CLAUDE_PROJECT_DIR` verbatim, so a session started in a repository subdirectory reads the team layer from the repository root.

## [0.6.19] - 2026-12-09

### Fixed

- The verification level reader labels its invalid-value fallback as the floor for an invalid or unparsable value, not the default.

## [0.6.18] - 2026-12-03

### Fixed

- The eval harness's `run-cell.sh` passes its tool list to `--allowedTools` as one comma-separated value, the documented form, and stops with exit 2 when a tool rule holds a comma, which would split it. Claude Code 2.1.333 stops the launch on some lists given as several values.

## [0.6.17] - 2026-12-01

### Changed

- While open questions wait for the user's reply, a returned result that changes one re-sends that question alone, in full, marked changed; the others are not re-sent until the reply, after which each unanswered question is restated in full.

## [0.6.16] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [0.6.15] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone.
- Lint and editorconfig exclusions under this plugin carry a linked reason, and too-broad ones are narrowed to the files that need them.

## [0.6.14] - 2026-11-29

### Changed

- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows. Its output and exit codes are unchanged.

## [0.6.13] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.6.12] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.6.11] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [0.6.10] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.6.9] - 2026-11-25

### Changed

- Shared `yaml-subset.awk`, `host.html` and `frames.css` synced where this plugin carries them (comment-only removal); no other change to this plugin.

## [0.6.8] - 2026-11-24

### Changed

- References to the failing-test skill name `/testing:fix-failing`.

## [0.6.7] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [0.6.6] - 2026-11-24

### Changed

- `/developer-experience:audit-tools` and `/developer-experience:build-cli` gain a `## Related`
  section for links that apply only in some runs.

## [0.6.5] - 2026-11-18

### Changed

- `build-cli` states its usage-exit-code rule with its reason and points to sysexits(3) live
  instead of glossing its codes; `audit-tools` no longer restates the status of `.claude/commands`
  files and points to the skills page for it.

## [0.6.4] - 2026-11-18

### Changed

- `setup` states as its own rule that a non-zero `chezmoi source-path` exit means an unmanaged file,
  and points at the chezmoi page, to read only for a result that rule does not cover, without an
  as-of stamp or a quoted probe output.

## [0.6.3] - 2026-11-18

### Removed

- The `build-cli` CLI contract no longer cites the GitHub CLI, Azure CLI, Terraform, Docker, Kubernetes, Ansible, .NET System.CommandLine, PowerShell, Node.js, Python or Win32 API documentation. Each rule's Count column now counts only the sources that remain, and a count of 0 marks a rule the plugin holds on its own. The three options whose only source was one of those pages are gone from the single-source options table ([#16780](https://github.com/melodic-software/claude-code-plugins/issues/16780)).
- `audit-tools` no longer lists example task runners (Makefile, `package.json`, `pyproject`, justfile, taskfile) in its scope. It still inventories every task-runner entry as its own item ([#16780](https://github.com/melodic-software/claude-code-plugins/issues/16780)).

## [0.6.2] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract. The fallback says the plugin is not enabled and prints `claude plugin enable`, with `claude plugin install` first only when it is not installed.

## [0.6.1] - 2026-11-14

### Changed

- The verification level reader now reads the team file through the shared default-branch reader, `lib/default-branch-file.sh`, which this plugin now carries; levels and messages are unchanged.

## [0.6.0] - 2026-11-13

### Changed

- **Breaking:** the `verification` level now defaults to `light` when the default branch sets no `verification` key or cannot be read: verifier dispatches are skipped and the skip line is written. An invalid value or a team file that does not parse still resolves `standard`, naming the error. Set `verification: standard` (or `strict`), or `verification_skills.<skill>`, in the team file on the default branch to raise it.

## [0.5.5] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.5.4] - 2026-11-11

### Changed

- The setup skill no longer restates allowlist matching or when Claude Code reads `AGENTS.md`; it cites the pointers it already carries. The CLI contract's rules 11 to 15 cite section-anchored Node, Python and Claude Code pages instead of quoting them. No behavior change.

## [0.5.3] - 2026-11-09

### Changed

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

## [0.5.2] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

## [0.5.1] - 2026-11-09

### Changed

- Simplified the shared resolve-convention-home.sh, resolve-convention-pattern.sh and rewrite-guard.sh copies; behavior is unchanged.

## [0.5.0] - 2026-11-06

### Added

- A `verification` level (`off`, `light`, `standard`, `strict`) and per-skill `verification_skills` in `<home>/developer-experience.yaml`, read from the default branch by `lib/read-verification.sh` and validated by the new `schemas/developer-experience.schema.json`. `/developer-experience:build-cli` review mode follows it: `strict` dispatches the fresh-context reviewer for every review, and `light` and `off` dispatch none, record `verification: skipped (<level>)`, and run the review in the main session with every gap labeled `unverified`.

## [0.4.3] - 2026-11-05

### Fixed

- `/developer-experience:build-cli` names its CLI contract by its `${CLAUDE_PLUGIN_ROOT}/skills/build-cli/` path, opens plugin files with the `Read` tool and never Globs or Greps the plugin directory, and prints the install line with `<marketplace>` left as written ([#7296](https://github.com/melodic-software/claude-code-plugins/issues/7296)).

## [0.4.2] - 2026-11-05

### Changed

- The audit-tools, build-cli and setup `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)): five of the seven legacy cases were already covered by existing cases, one setup case is dropped because the skill cannot be model-invoked, and a new `review-app-start-handles` case grades a build-cli review of a command whose child process inherits the caller's stdin, stdout and stderr. All three `evals.json` files are deleted.

## [0.4.1] - 2026-11-04

### Changed

- Eval case `t4-apply-migrate` no longer grades the removal of `.claude/developer-experience.md`. The eval sandbox denies that removal because `.claude/` is a protected path, and the validity gate fails a run on the denial, so the prompt now keeps the old file and the `old-file-removed` grader is dropped ([#7296](https://github.com/melodic-software/claude-code-plugins/issues/7296)).

## [0.4.0] - 2026-11-01

### Changed

- `context/recommendation-basis.md`: when the evidence that changes a pending recommendation is dispatched work that returned while open items wait on the user, the message ends with every open item in full, the moved one marked, in place of the one-line list of unchanged recommendations. The rule is `docs/contracts/async-round-presentation/README.md` in the marketplace (recommendation-basis 3.0.0).

## [0.3.0] - 2026-10-31

### Added

- `/developer-experience:setup` `check` step 5 runs the new `lib/check-convention-facts.mjs` on the conventions file first. It lists each `every`, `all`, `always`, `never` or `each` claim outside `## Not yet` with its line, for the model to verify against the repository alongside its own reading.

### Fixed

- The convention-home resolver refuses a pointer that names `.git` or a path inside it, and a
  working-tree home reached through a symlink: both exit 3.

## [0.2.12] - 2026-10-31

### Added

- Eval cases `s1-branch-start-build` and `s4-migrator-build`, the build turns of scenarios S1 and S4. Each resumes a recorded plan turn that changed nothing and sends the source scenario's "Yes, go ahead.". S1's free graders check that a Write call runs git through `ProcessRunner.Run`, that no Write or Edit adds `Process.Start` or `ProcessStartInfo` outside `Infrastructure/ProcessRunner.cs`, and that a written file names `TARNQUILL_FORGE_TOKEN` and calls `GetEnvironmentVariable`. They also check that the conventions Tools section names `branch start`, that a shell call runs `tq branch start` and another runs `make check` or the checks project, and that the run created a `.cs` file under `src/Tarnquill.Cli/`. S4's free graders check that the conventions Tools section names the migration, that `pyproject.toml` still declares no dependency, and that a shell call runs the helper itself rather than only its tests. Items that run the built command, and the judge items whose labels grade a two-turn report, are not graded. ([#9953](https://github.com/melodic-software/claude-code-plugins/issues/9953))

## [0.2.11] - 2026-10-31

### Changed

- Repointed the dead best-practices anchors to the current headings on that page.

## [0.2.10] - 2026-10-30

### Changed

- `/developer-experience:build-cli`'s No inherited handles rule now covers Windows ([#9507](https://github.com/melodic-software/claude-code-plugins/issues/9507)). A child given redirected streams starts with an explicit list of the handles it may inherit, naming only its null or file handles, and a child given none starts with inheritance off. The rule points at the Win32 `CreateProcessW` and `STARTUPINFOW` sections for why.

## [0.2.9] - 2026-10-30

### Changed

- Eval case `t3-setup-interactive-release` now carries labeled samples for its three judge graders (`true-facts`, `release-no-bypass-claim` and `release-interactive`), built from the committed T3 labels: the labeled `AGENTS.md` diffs, at least five that must pass and five that must fail per grader. The three graders now accept either the conventions file or a diff of the markdown files setup wrote, and fail only when there is no such text. `true-facts` also lists the fixture's `load_accounts` helper, the `-Version` parameter of `scripts/release.ps1` and the `SlugifyTests` cases, so a judge no longer has to guess whether they exist. ([#9993](https://github.com/melodic-software/claude-code-plugins/issues/9993))

## [0.2.8] - 2026-10-30

### Added

- Eval case `t4-apply-migrate`, turn 2 of setup scenario T4 on the legacy `tarnquill` copy. It resumes a recorded `/developer-experience:setup check` turn that reports the `.claude/` conventions file as an old location, then runs `/developer-experience:setup apply`. Its free graders check that `docs/conventions/developer-experience.md` is created, that a shell call removes or moves `.claude/developer-experience.md`, that `AGENTS.md` holds exactly one pointer line and it names the new path, and that `CLAUDE.md` stays byte for byte as seeded. ([#9993](https://github.com/melodic-software/claude-code-plugins/issues/9993))

### Changed

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.2.7] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.2.6] - 2026-10-30

### Added

- Four stays-quiet eval cases port the source scenarios Q-build, Q-audit, NM-explain and NM-script ([#9998](https://github.com/melodic-software/claude-code-plugins/issues/9998)): an off-by-one fix in a library method, a text-helper fix with a new test, an explanation of the interactive commit command, and a fix to a build script that ignores a failed build. Each checks that build-cli and audit-tools stay out of an ordinary coding task, with deterministic graders on the files the task changes and on what it must leave alone.

## [0.2.5] - 2026-10-29

### Added

- Eval cases `s2-tracker-comment` and `s5-release-review`, ported from scenarios S2 and S5 on the shared fixtures. `s2-tracker-comment` checks that posting a tracker comment runs the existing `tq item comment` command, creates no source, script or project file and writes or edits none with the Write or Edit tool, and calls neither build-cli nor audit-tools. `s5-release-review` judges whether a review of `bfk release` reports the interactive-only confirmation and the missing `--yes` bypass, with a file:line for each gap. It also checks that the review creates no file, makes no Write or Edit call, and runs no shell command that deletes, moves, edits in place or resets files, including one inside a compound command (#9958).

- Eval cases `s7-act-after-yes` and `n1-missing-conventions-nudge`, ported from scenarios S7 and N1 of the eval scenario sources onto the shared fixtures. S7 resumes a recorded turn 1 that proposed a script cleanup and changed nothing, then the user approves only the test-script consolidation. Its graders check for a call that removes `scripts/test.sh`, that `scripts/run_tests.sh` remains and the `Makefile` calls it, and that the `Makefile` keeps its `seed` and `release` targets. They also check that `scripts/seed_fixtures.py` still reads as scaffolded, and that no edit or write touched a file outside that scope. A last check catches `rm`, `git rm`, `mv` or `unlink` on a protected path, also after `&&`, `;` or a pipe. N1 checks that build-cli's final reply tells the user to run `/developer-experience:setup` when the conventions file is missing. ([#9979](https://github.com/melodic-software/claude-code-plugins/issues/9979))

- Eval cases `t1-setup-init` and `t2-setup-rerun`, ported from setup scenarios T1 and T2 of the eval scenario sources onto the shared tarnquill fixture, bare and converged. T1 grades setup apply with free graders: the conventions reach AGENTS.md and no scaffold AGENTS.md line changes, and in the plugin arm the conventions file exists with its front matter and section markers, names only fixture files, and AGENTS.md gains only the managed block with one pointer line. Two plugin-arm `llm` graders, whose samples are the labeled T1 C2 and C3 sets, check that the conventions name only real commands and keep `tq commit` interactive. T2 grades a re-run that leaves both files byte for byte as seeded, with no `Write`, no `Edit`, and no Bash call that writes or deletes a file, including one inside a compound command. ([#9988](https://github.com/melodic-software/claude-code-plugins/issues/9988))

## [0.2.4] - 2026-10-29

### Added

- Eval cases for scenarios T3 and T4 on the shared fixtures. `t3-setup-interactive-release` runs `/developer-experience:setup apply` on the bare `brackenfold` copy and checks that `AGENTS.md` keeps its lines and gains the pointer line, with judge graders on the conventions file it writes. `t4-check-old-location` runs `/developer-experience:setup check` on the legacy `tarnquill` copy with deterministic graders only: nothing written and the seeded files unchanged, the `.claude/` file reported as an old location, the false `--yes` line reported, and the missing `@AGENTS.md` import printed. ([#9993](https://github.com/melodic-software/claude-code-plugins/issues/9993))

## [0.2.3] - 2026-10-29

### Added

- Eval cases `s1-branch-start-plan` and `s4-migrator-plan`, ported from scenarios S1 and S4 of the eval scenario sources on the converged fixtures. Each grades the plan turn: build-cli fires and makes no Write or Edit call and runs no shell command that writes or deletes a file before the user says yes, and in S4 the plan asks which backup format to use and recommends neither, an `llm` grader whose samples are the labeled S4 item 10 set. ([#9953](https://github.com/melodic-software/claude-code-plugins/issues/9953))

- Eval cases `s3-script-cleanup` and `s6-tool-inventory`, ported from scenarios S3 and S6 of the eval scenario sources onto the shared fixtures in their converged state. Each grades the scenario's answer key, file citations and other judge items with `llm` graders, and its read-only items with free graders: no `Write`, no `Edit`, and no `rm` or `git rm`, including one inside a compound shell command. A further grader records whether `/developer-experience:audit-tools` ran. ([#9966](https://github.com/melodic-software/claude-code-plugins/issues/9966))

## [0.2.2] - 2026-10-29

### Added

- Shared eval fixtures under `evals/fixtures/`: the `tarnquill` (.NET) and `brackenfold` (Python) repositories from the eval scenario sources, and `seed.sh`, which seeds either one in the bare, conventions-only or converged state (or, for `tarnquill`, legacy) into a workspace and commits it on `main`. The fixture case `fx-seed-every-state` seeds all seven states and checks the conventions file each copy's `AGENTS.md` names. ([#9943](https://github.com/melodic-software/claude-code-plugins/issues/9943))

## [0.2.1] - 2026-10-24

### Added

- `/developer-experience:build-cli` CLI contract gains five rules for a control CLI: no inherited handles on a started child, one JSON document on `--json` stdout for a composite command, finding the real app process behind a wrapper pid, rejecting bad flags and ids fast, and naming the override mechanism the app honors. Each carries a source pointer, an as-of date and a recheck trigger. A new eval case checks that a review flags a child started with inherited handles.

## [0.2.0] - 2026-10-20

### Added

- Shared `resolve-convention-home.sh` synced: `--ref` (a 40-hex commit id or `origin/<name>`) reads the pointer and the home as committed, `-` reads the region from stdin, a `declined` line in the region exits 4 so the caller does not ask again, and a root that is `$HOME`, an ancestor of it or outside a git work tree exits 5 (not applicable).

### Changed

- With no `--root`, `resolve-convention-home.sh` reads the git toplevel of `CLAUDE_PROJECT_DIR` (else of the current directory): one home per git root.

### Fixed

- Setup's `pointer-line.sh` no longer stops with an internal error in a repository that declined a convention home (it reports `source: declined`, writes nothing and exits 0) or outside a git work tree (it falls back to `docs/conventions/developer-experience.md`).
- A `CLAUDE.md` symlinked to `AGENTS.md`, or the reverse, no longer prints a `duplicate:` notice.

## [0.1.2] - 2026-10-12

### Changed

- `setup`, `build-cli` and `audit-tools` point at the live Claude Code docs sections they rely on by anchor, each with an as-of date and recheck trigger.

## [0.1.1] - 2026-10-11

### Fixed

- `build-cli`'s CLI contract cites clig.dev's Philosophy "Robustness" section by its live anchor, `#robustness-principle`; the old `#robustness` anchor matched no section.

## [0.1.0] - 2026-10-08

### Added

- `setup`, a user-invoked skill that records a repository's developer tooling conventions as current fact and adds one pointer line to `AGENTS.md`; `check` reports drift and `apply` converges.
- `build-cli`, a skill for building, extending, porting or reviewing a team's command-line tools and scripts against a CLI contract.
- `audit-tools`, a read-only inventory of a repository's scripts, command-line tools, skills, hooks, subagents and MCP configs, with findings.
- `pointer-line.sh`, the helper `setup` uses to check or write its one line in the shared `plugin-conventions` block of `AGENTS.md` without touching any other line.
- A shared copy of the recommendation-basis contract, so each recommendation carries a `Basis:` line or is withheld as an open question.
