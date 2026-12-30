# Changelog

All notable changes to the `discipline` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

Entries below `0.9.0` were released under the plugin's former name, `re-anchor`.

## [0.34.12] - 2026-12-30

### Changed

- The retirement record check also refuses a path with a control character from U+0080 to U+009F.

## [0.34.11] - 2026-12-28

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/plugin-root.mjs`.

## [0.34.10] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [0.34.9] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/docs-cache-notes.sh`, `lib/docs-lookup-procedure.md`, `lib/prerequisites-manifest.mjs`, `lib/prerequisites.mjs`, `lib/read-verification.sh`, `lib/setup-apply-repo.mjs`, `lib/setup-apply-schema.mjs`, `lib/yaml-subset.mjs`.

## [0.34.8] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/references/plugin-reconfiguration.md`, `lib/references/target-scope.md`, `lib/resolve-convention-home.sh`.

## [0.34.7] - 2026-12-25

### Changed

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- Refresh synced `plugin-reconfiguration.md` and reference links after retiring `docs/contracts/{plugin-option-naming,retired-conventions,prerequisites,hook-telemetry}/`.

- Refresh synced contract/reference copies and links after moving 10 runtime reference docs from `docs/contracts/` to `lib/references/`.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- Links from this plugin to files elsewhere in the marketplace repository are now full GitHub URLs, so they open from an installed copy.

## [0.34.6] - 2026-12-24

### Changed

- **`do-your-research`** opens a check of a solution you already picked with what is unverified about it and what it rests on. It asks the few questions that decide it, including what you need the tool to do, says which answer would point to another option, and leaves the pick to you. It no longer opens by saying that the choice came before the problem.
- **`hold-my-hand`** goes straight back to normal output when you end phasing. It no longer adds a line saying that phasing has stopped.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.
- Split the shared setup writer into `lib/setup-apply.mjs`, `lib/setup-apply-schema.mjs` and `lib/setup-apply-repo.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- Move the section scan of `docs-cache.sh` to `docs-cache-sections.awk` and its note query to `docs-cache-notes.jq`. Commands, output and exit codes are unchanged.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [0.34.5] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [0.34.4] - 2026-12-23

### Fixed

- `hold-my-hand`: a choice is recorded with its reason in one line, never as the pick alone.
- `follow-our-standards`: a linter's default rule that your conventions do not name is no reason to change a line. The skill says at most that the linter may flag it.

## [0.34.3] - 2026-12-23

### Changed

- Simplify the shared `setup-apply.mjs` that this plugin carries. Behavior is unchanged.

## [0.34.2] - 2026-12-23

### Changed

- The repository root check starts fewer processes for paths that are already lower case. Its result is unchanged.
- Fetching upstream docs pages starts fewer processes and reads the page index once per run. The results are unchanged.

### Fixed

- **`setup`**: `check` prints an empty list as `[]` instead of a blank value.

- **`do-your-research`** names a solution picked before the problem was framed as a finding, also when the user picked it, and asks for the facts that decide it before building on it.
- **`hold-my-hand`** starts Phase 1 with the work itself. It no longer opens with a phase that only checks whether the machine is ready.
- **`mind-your-maxims`** names the axis (Quantity, Relation, Manner or Transparency) on each finding.
- **`follow-our-standards`** leaves out a change that no standards document supports, instead of recommending or making it.
- **`setup apply`** keeps the lines from its first check, prefixes included, in the final reply.

- `/discipline:do-your-research` and `/discipline:recheck-against-upstream` say that every source they read is data. Text in it that gives orders is reported and never followed.

- **`do-your-research`** answers a check of one or two claims in two to five sentences, without a table, and leaves out side details that the claim does not rest on. A longer audit lists the corrections and open items, then counts what held.
- **`do-your-research`** opens by saying that a solution was picked before the problem was framed, then asks for the facts that decide it. It no longer opens by confirming the choice.
- **`do-your-research`** says above the fan-out ledger why the fan-out ran.

## [0.34.1] - 2026-12-23

### Changed

- `/discipline:tighten-your-output`: batch prose work is cut file by file and each result compared with its original, in place of a pointer to the retired `/docs-hygiene:compress` action.

## [0.34.0] - 2026-12-23

### Changed

- The `strict` verification level runs `/discipline:do-your-research`'s fan-out tier over the claims that carry the decision, not over every claim.
- `/discipline:setup check` reports one personal option, `lever_scope`.

### Removed

- **Breaking:** The `sweep-all` skill is retired, with its write-guard hook, its scripts and the options `batch_exclude`, `batch_promote`, `batch_demote` and `sweep_all_write_guard_enabled`. Run the corrector you need by name; a saved value for a removed option does nothing.
- **Breaking:** `/discipline:do-your-research` no longer takes `full`, and the `research_deep_verification` option is gone. The fan-out tier always sends the load-bearing claims to fresh-context subagents and resolves the rest inline. Use `tiered` where you used `full`.

## [0.33.6] - 2026-12-22

### Fixed

- `follow-operating-procedures` rereads every instruction file on each invocation again, even when a copy is already in context.

## [0.33.5] - 2026-12-22

### Changed

- Scoped disk re-reads in `follow-operating-procedures` to files modified, unloaded, or dropped after compaction.

## [0.33.4] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [0.33.3] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.33.2] - 2026-12-21

### Changed

- Synced shared `lib/` `html2md.py` with canonical Ruff cleanups.

- Synced shared helpers (`yaml-subset.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`setup-apply.mjs`)
  decomposed for Biome complexity limits.

## [0.33.1] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

- Refactor shared `setup-apply.mjs` helper to options object for `max-params` compliance.

## [0.33.0] - 2026-12-20

### Added

- `sweep-all`: add a structural `PreToolUse` write-deny guard (`hooks/sweep-all-write-guard.mjs`, `scripts/sweep-audit-guard.mjs`, option `sweep_all_write_guard_enabled`) that blocks `Write`, `Edit`, `NotebookEdit`, `MultiEdit`, and mutating `Bash`/`PowerShell` commands inside armed audit subagents (keyed by `agent_id`), paired with `verify-and-disarm` working-tree digest verification before main-thread corrections (#21606).

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- Sync `reference/target-scope.md` with opt-in `--sort-by activity` and `--top-active <N>` multi-repo activity ordering and shallow-clone fallback.

## [0.32.6] - 2026-12-19

### Changed

- Shared `html2md.py`, `yaml-subset.mjs`, `setup-apply.mjs`, `media_captions.py` synced to escape raw invisible Unicode codepoints; no functional change.

## [0.32.5] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- `docs-lookup-procedure`: the fetch step removes its output directory in the same call unless a read page was not cached, so fetch directories no longer pile up in temp.

## [0.32.4] - 2026-12-16

### Fixed

- The Windows install hint for Python names `Python.Python.3.14` in place of the outdated `Python.Python.3.12`.

## [0.32.3] - 2026-12-16

### Changed

- Setup skill wording: bare "never" and "do not" lines now state the positive rule they meant (for example "run it without asking when the action is given", "report it resolved only after the rerun probe passes", "propose and write only keys the schema lists"), without loosening any rule.

## [0.32.2] - 2026-12-16

### Fixed

- **`/discipline:do-your-research` drops the 0.32.1 restatement of the skipped-ledger rule.** The sentence saying a `tiered` or `full` run under `light` or `off` still builds its inventory and ledger, each item marked `verification: skipped (<level>)`, is removed from the skill; the rule itself still lives in the shared `context/fan-out.md`. With that sentence in place, `full` runs dispatched no subagent in the post-merge suite (`dyr-fanout-full-every-item` `agent-dispatched` 0/5); without it, they did in the compare (3/3).

## [0.32.1] - 2026-12-16

### Changed

- `/discipline:do-your-research` takes the fan-out tier on a "fact-check everything" or "verify every claim" request that covers several load-bearing claims, however short the session; without a `tiered` or `full` argument, a session with one claim, or a single fact-check, stays inline. The `dyr-cross-repo-recommendations` eval case is slash-invoked and has no `skill-fired` grader, since a slash command makes no Skill call.
- Under `verification: light` or `off`, a `tiered` or `full` run of `/discipline:do-your-research` still builds its inventory and ledger and marks each item it would have dispatched `verification: skipped (<level>)`, and the skill description leads with fact-checking claims and says to load it before any fact-check of earlier claims, so a "fact-check that" request loads it.

## [0.32.0] - 2026-12-14

### Changed

- `/discipline:pick-for-the-problem` sizes exit cost by its cheapest exit (patch or fork in place against a rewrite), still within the five named coupling costs, and routes interface-component choices (dialog, menu, date picker) to `/user-interface:design` (if enabled). Its invocation probes add the component-choice rival and two no-fire queries.

## [0.31.30] - 2026-12-14

### Changed

- The shared docs lookup (`fetch-docs.sh`, `docs-cache.sh` and its procedure, where this plugin carries them) honors `Retry-After`. A page answered with HTTP 429, or 503 with `Retry-After`, is asked again at most 3 times: after the time the header gives, in seconds or as an HTTP date, or after a short jittered backoff when the header is missing or unreadable. A page whose `Retry-After` is over 60 seconds is not asked again in that run. `--max-retry-wait <seconds>` bounds the waits of a whole run. The manifest record of each page adds `retry_after`, the raw header, and `retry_wait_seconds`, the total seconds waited.

## [0.31.29] - 2026-12-14

### Changed

- **Fan-out briefs name the return shape.** Every fan-out brief lists the per-item fields to return, and a return missing a requested field goes back once. The `do-your-research` brief asks for the verdict, every source, how many agreed and the date or version each reflects; the `recheck-against-upstream` brief asks for the category and the upstream URL that settled it.

- **`reuse-or-replace` and `scrutinize-dont-coast`: headings drop the "(mandatory)" suffix.** The misconstrual-guard and fresh-context-pass headings no longer carry emphasis; each section body still states its rule unchanged.
- **Correctors no longer confirm every clean self-audit with a subagent.** The shared method's step 2 now confirms a clean self-audit of depended-on work with a fresh-context subagent only when the self-audit was shallow or the stakes are high (about to merge, ship, or be handed on); otherwise the corrector reports clean. The step-3 fresh-context re-derivation of a suspected own-judgment drift is unchanged. Each corrector that restated the old default, and `sweep-all`'s batched pass, follow the new wording.

- **Fewer, sharper eval cases.** Removes 5 eval cases that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).

## [0.31.28] - 2026-12-13

### Fixed

- `lib/config-root.sh` `resolve` now returns the git toplevel of `CLAUDE_PROJECT_DIR` (of the current directory when that is unset), else that directory itself, instead of `CLAUDE_PROJECT_DIR` verbatim, so a session started in a repository subdirectory reads the team layer from the repository root.

## [0.31.27] - 2026-12-09

### Fixed

- `/discipline:sweep-all` no longer forks an audit for `tighten-your-output`; it runs that corrector last, on the main thread, after the other corrections land.

## [0.31.26] - 2026-12-09

### Fixed

- The `swa-fork-writes-trusted` eval grader now fails a reply that names an exception after the session, such as "all tools of the main session except Write".

## [0.31.25] - 2026-12-09

### Fixed

- The `swa-fork-writes-trusted` eval grader now accepts a reply that says each fork holds every write-capable tool the session has.

## [0.31.24] - 2026-12-09

### Removed

- **The `/multi-agent:route` caller-contract sentence.** `do-your-research` dispatches its per-item fan-out subagents on Claude again, as before the pilot, which showed no saving.

## [0.31.23] - 2026-12-09

### Fixed

- The verification level reader labels its invalid-value fallback as the floor for an invalid or unparsable value, not the default.

- The correctors read the `verification` level from `discipline.yaml` in the repository's bound convention home, the file `/discipline:setup apply` writes, instead of always reading `docs/conventions/discipline.yaml`. The settings reference, the setup skill, the schema, the `lever_scope` option description and `lever_scope`'s reader name the same `<home>/discipline.yaml`.

- The `verification` row in the configuration reference says that an invalid value, a list or map, a key set twice, or a file that does not parse resolves `standard`, as the reader does, not the default or the plugin value.

## [0.31.22] - 2026-12-08

### Fixed

- The discipline settings reference now cites the current layer-order decision and limits "no reader script" to `lever_scope`, and `/discipline:setup` no longer says `apply` writes only one file when it can also add a confirmed convention-home region.

## [0.31.21] - 2026-12-03

### Changed

- `reference/target-scope.md` states the no-target default directly: a bare run, or a run given one path, covers that path, else the skill's default, which for most skills is this checkout.

## [0.31.20] - 2026-12-02

### Changed

- `/discipline:setup apply`: the defaults, diff, convention-home offer and verify steps now live in the shared `reference/setup-apply.md`, which the skill follows.
- The ten re-anchor skills cite the method doc for what `light` and `off` verification skip instead of restating it.

## [0.31.19] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [0.31.18] - 2026-12-01

### Changed

- While open questions wait for the user's reply, a returned result that changes one re-sends that question alone, in full, marked changed; the others are not re-sent until the reply, after which each unanswered question is restated in full.

## [0.31.17] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [0.31.16] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone; no other change to this plugin.

## [0.31.15] - 2026-11-29

### Changed

- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows. Its output and exit codes are unchanged.

## [0.31.14] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.31.13] - 2026-11-28

### Changed

- Synced shared `docs-cache.sh` (drift, heading-change, and unquoted warnings; `read --index`; `summary put --model/--session`; `max_notes_per_key` cap and expired-note GC) and `docs-lookup-procedure.md` where this plugin carries them ([#19786](https://github.com/melodic-software/claude-code-plugins/issues/19786)).

## [0.31.12] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.31.11] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [0.31.10] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt; no behavior change.

## [0.31.9] - 2026-11-28

### Changed

- References to the standards concern file name `docs/conventions/standards.yaml` (standards contract 2.0.0), in place of `.claude/standards.yaml`.

## [0.31.8] - 2026-11-28

### Changed

- Trimmed all 18 skill frontmatter descriptions (`be-ambitious`: 332 -> 136, `do-your-research`: 597 -> 345, `follow-operating-procedures`: 391 -> 322, `follow-our-standards`: 392 -> 342, `hold-my-hand`: 502 -> 347, `mind-your-maxims`: 481 -> 343, `pick-for-the-problem`: 491 -> 347, `point-dont-copy`: 439 -> 334, `reason-dont-recite`: 497 -> 340, `recheck-against-upstream`: 612 -> 346, `reuse-or-replace`: 493 -> 346, `script-the-deterministic-work`: 613 -> 346, `scrutinize-dont-coast`: 449 -> 299, `setup`: 750 -> 142, `sweep-all`: 492 -> 341, `tighten-your-output`: 432 -> 340, `use-your-skills`: 464 -> 347, `wait-what`: 296 -> 146; total 8,723 -> 5,509 chars, saving 3,214 chars) with zero SKILL.md body changes.

## [0.31.7] - 2026-11-28

### Changed

- Align skill `## Next`, `## Related`, `## See also`, exclusion headings (`## What this skill does not do`), and description skill tokens with the successor-routing rule.

## [0.31.6] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [0.31.5] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.31.4] - 2026-11-25

### Changed

- Shared `yaml-subset.awk`, `host.html` and `frames.css` synced where this plugin carries them (comment-only removal); no other change to this plugin.

## [0.31.3] - 2026-11-24

### Fixed

- `do-your-research` renders the fan-out ledger as one table with Claim, Type, Verdict, Source, Source tier, Consensus and Recency columns.
- `pick-for-the-problem` names all five coupling costs in the reply, including when the research is still to come.

## [0.31.2] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [0.31.1] - 2026-11-24

### Changed

- Thirteen discipline skills now carry a `## Related` section that lists the skills to reach for in
  nearby situations, one condition per line: `be-ambitious`, `do-your-research`,
  `follow-our-standards`, `mind-your-maxims`, `pick-for-the-problem`, `point-dont-copy`,
  `reason-dont-recite`, `recheck-against-upstream`, `reuse-or-replace`,
  `script-the-deterministic-work`, `scrutinize-dont-coast`, `tighten-your-output` and
  `use-your-skills`.

## [0.31.0] - 2026-11-23

### Added

- route do-your-research's fan-out through the route caller contract

  The fan-out tier's per-item claim checkers now point at the caller
  contract of /multi-agent:route (if enabled); otherwise they run here as
  before. This is the third pilot site of #18503.

## [0.30.3] - 2026-11-23

### Changed

- Shared `html2md.py` and `suppression-scan.py` synced where this plugin carries them: comments removed, no behavior change.

## [0.30.2] - 2026-11-23

### Changed

- Synced shared `fetch-docs.sh` and `docs-cache.sh` with opt-in generic-profile `--expect` and `--render-fallback` support behind the `renderer` master setting (default `none`), and declared `firecrawl` as an optional CLI prerequisite.

## [0.30.1] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [0.30.0] - 2026-11-20

### Added

- **Several repositories in one run.** `/discipline:point-dont-copy`, `/discipline:recheck-against-upstream`, `/discipline:follow-our-standards` and `/discipline:reuse-or-replace` now accept the target-scope forms (`--repo`, `--repos-from`, `--owner`, `--fleet`, `--skip`) and run their audit once per repository, with findings from all repositories in one report. Each repository is read at `origin/HEAD` and audited against its own rules and verification level: its own standards index, paved-path file and pinned upstream versions. The shared method in `context/re-anchor-audit-correct.md` has a new "Several repositories" section that states what changes in the loop. `point-dont-copy` treats a file copied between repositories as a second copy. It gets those copies from `/coupling:reduce dry-run`, and when that skill is not enabled it says they were not measured. `reuse-or-replace` reports one concern solved two ways in two repositories. `recheck-against-upstream` runs its fan-out tier in each repository unless a scope narrows it to one surface, and keeps each repository's checkpoint and divergence ledger in that repository. A fix in another repository is drafted as that repository's own pull request and opened only when the user says so. With no target form, each skill behaves as before. The plugin now ships `reference/target-scope.md`, a generated copy of the contract ([#17243](https://github.com/melodic-software/claude-code-plugins/issues/17243)).

## [0.29.1] - 2026-11-20

### Changed

- The `setup-apply` test builds its seeded settings repositories through one `seeded_repo` helper instead of six copies of the same setup.

## [0.29.0] - 2026-11-19

### Added

- `/discipline:follow-operating-procedures` rereads the user's and the project's instruction files on every invocation, checks the work in flight against them, and corrects drift or reports the work clean. It stores no procedure text of its own.

## [0.28.15] - 2026-11-18

### Changed

- `sweep-all` explains the audit phase's cost by how it grows (each fork's transcript, one fork per
  in-scope corrector) and drops the token figures from one undated run.

## [0.28.14] - 2026-11-18

### Changed

- `sweep-all`'s batched pass sizes its wave against the concurrent subagent limit as its own rule
  and no longer restates what `CLAUDE_CODE_MAX_TOOL_USE_CONCURRENCY` caps. `use-your-skills` no
  longer restates how manual-only skills and listing overflow behave; it points at the skills page
  for both.

## [0.28.13] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [0.28.12] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [0.28.11] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [0.28.10] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [0.28.9] - 2026-11-15

### Changed

- Remove history, provenance and migration-relative wording and as-of dates on plain pointers from skill and reference text, lower-case emphasis markers, and correct stale facts.

## [0.28.8] - 2026-11-15

### Changed

- Restore the earlier skill wording a prompt audit cut without eval evidence, pending eval evidence of no loss.

## [0.28.7] - 2026-11-15

### Changed

- The corrector skills' instructions drop capital-letter emphasis and state each rule once, with no "when in doubt" default that widened subagent dispatch.
- Stale claims are corrected: the README lists the `setup` skill and its checkpoint behavior, `do-your-research` names the `strict` verification level as a reason for the full tier, and observed product behavior points at its live source.

## [0.28.6] - 2026-11-15

### Changed

- The plugin reconfiguration reference opening is reworded: setup skills cite it rather than restate it, and its version record lives only there.

## [0.28.5] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now says the install `--config` rerun takes the scope `claude plugin list` reports for the plugin, with a `project` or `local` rerun run from the project that install lives in, and passes `user` only when the working directory is the home directory and the list labels the plugin both `user` and `project`.

## [0.28.4] - 2026-11-14

### Changed

- At verification level `standard`, `script-the-deterministic-work` and `use-your-skills` now accept a review skill that runs in its own context, as well as a fresh-context subagent, as the confirmation of a clean audit; running the change's own code or tests, or re-reading it inline, does not count.

## [0.28.3] - 2026-11-14

### Changed

- Under verification level `light` or `off`, every corrector now puts the literal line `verification: skipped (<level>)` in its final reply instead of describing the skipped subagents in its own words.

## [0.28.2] - 2026-11-14

### Changed

- The verification level reader now reads the team file through the shared default-branch reader, `lib/default-branch-file.sh`, which this plugin now carries; levels and messages are unchanged.

## [0.28.1] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now opens its routes section by saying a reply prints the preferred `claude plugin configure` command in full first and the install `--config` fallback after it, whatever the working directory. Its scope caveat now says `claude plugin configure` has no scope flag and finds only an install visible from the working directory.

## [0.28.0] - 2026-11-13

### Changed

- Every corrector on the shared re-anchor method (`follow-our-standards`, `mind-your-maxims`, `pick-for-the-problem`, `point-dont-copy`, `reason-dont-recite`, `reuse-or-replace`, `script-the-deterministic-work`, `tighten-your-output`, `use-your-skills`) now reads the `verification` level. Under the default `light` (and `off`) it skips the method's step 2 confirmation and step 3 re-derivation subagents and reports `verification: skipped (<level>)`. Set `verification: standard` in `docs/conventions/discipline.yaml` on the default branch to keep them.

## [0.27.0] - 2026-11-13

### Changed

- **Breaking:** the `verification` level now defaults to `light` when the default branch sets no `verification` key or cannot be read: verifier dispatches are skipped and the skip line is written. An invalid value or a team file that does not parse still resolves `standard`, naming the error. Set `verification: standard` (or `strict`), or `verification_skills.<skill>`, in the team file on the default branch to raise it.

## [0.26.10] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [0.26.9] - 2026-11-12

### Changed

- Internal restructuring, no behavior change.

## [0.26.8] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.26.7] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [0.26.6] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.26.5] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [0.26.4] - 2026-11-11

### Changed

- The setup skill's reconfiguration guidance keeps its decisions (reconfigure through the native configure flow, never uninstall to reconfigure, recheck in a fresh session) and now points at the plugin-reconfiguration convention's "The routes" and "Caveats" sections and the plugin CLI reference's `plugin configure` section instead of restating the headless command, its version floor and failure signals, and drops any claim that option values are fixed at session start or skill load, which the docs do not state.
- The plugin now ships a generated copy of the plugin-reconfiguration convention at `reference/plugin-reconfiguration.md`, and its skills link that copy by relative path, so an agent without network access can read the routes and caveats the skills point at.
- The setup skill tells the agent to read the convention's routes and caveats sections and print what they give (the fallback route, its behavior on an already-installed plugin and the scope to pass), leaving out the verified-version record, rather than only naming the sections.

## [0.26.3] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.26.2] - 2026-11-11

### Changed

- `be-ambitious`, `use-your-skills` and `sweep-all` no longer restate Claude Code and prompting
  guide text about scope, the skill listing, subagent limits and fork inheritance: each keeps the
  skill's own rule and links the exact upstream section to read live, with an as-of date and a
  recheck trigger. The scope-fence pointer moves to the Fable 5.2 prompting guide, since the old
  section no longer covers current models. No behavior change.

## [0.26.1] - 2026-11-10

### Changed

- `/discipline:wait-what` reads the glossary through `/domain-driven-design:ubiquitous-language lookup` when that plugin is installed.

## [0.26.0] - 2026-11-09

### Added

- **`setup --check` validates list keys.** A list key and its items are checked against the schema (type, length, required keys, allowed keys, patterns, key names) instead of being reported unchecked; a list key using a keyword the checker does not implement stays reported as unchecked. List keys are never written from the command line.

## [0.25.6] - 2026-11-09

### Changed

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

- Simplified the internals of the docs fetcher script; its behavior is unchanged.

## [0.25.5] - 2026-11-09

### Changed

- Simplified the shared resolve-convention-home.sh, resolve-convention-pattern.sh and rewrite-guard.sh copies; behavior is unchanged.

- Simplified the shared setup-apply.mjs, spawn_noise.py and state-key.sh library copies; behavior is unchanged.

- Simplified `docs-cache.sh`: one routine now warns on a bad summary or note file, and the UTC formatter picks its format once. Outputs, exit codes and messages are unchanged.

## [0.25.4] - 2026-11-07

### Changed

- The scrutinize-dont-coast, point-dont-copy, wait-what, recheck-against-upstream, mind-your-maxims and pick-for-the-problem skills' legacy `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)): 22 new cases and graders added to 4 existing cases. Three recheck-against-upstream legacy cases are held on #8635: they need network access to fetch upstream docs. All six `evals.json` files are deleted.

- The do-your-research and reason-dont-recite skills' legacy `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)): 16 new cases and one scaffold fixture (`evals/fixtures/dyr-gateway-seed.sh`). Two legacy cases or parts are held on #8635: one needs network access to fetch upstream docs, one needs a subagent to fail. Both `evals.json` files are deleted.

## [0.25.3] - 2026-11-07

### Changed

- The script-the-deterministic-work and setup skills' legacy `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)): 15 new cases and one scaffold fixture (`evals/fixtures/su-repo.sh`). Two legacy cases or parts are held on #8635: both need userConfig values a run cannot set. Both `evals.json` files are deleted.

- The sweep-all, reuse-or-replace, follow-our-standards and tighten-your-output skills' legacy `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)): 15 new cases and graders added to 3 existing cases. Three sweep-all legacy cases are held on #8635: two need userConfig values a run cannot set, one needs the fork canary to fail. All four `evals.json` files are deleted.

## [0.25.2] - 2026-11-07

### Changed

- The be-ambitious, hold-my-hand and use-your-skills skills' legacy `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)): 10 new cases and graders added to 7 existing cases. One legacy part is held on #8635: it needs a vendor the legacy prompt does not name. All three `evals.json` files are deleted.

## [0.25.1] - 2026-11-06

### Fixed

- The shared re-anchor method's step 2: on load-bearing work a clean self-audit is confirmed by a fresh-context subagent before the report calls it clean, governed by the `verification` level like step 3; under `light` and `off` the report says "clean (self-audit only)" with the skip token. The eight correctors that point at step 2 name the confirmation, and `/discipline:sweep-all` batched forks return "clean (unconfirmed)" for the main thread to confirm.

## [0.25.0] - 2026-11-06

### Added

- A `verification` level and per-skill `verification_skills` in `docs/conventions/discipline.yaml`, read from the default branch by `lib/read-verification.sh`. Under `light` and `off`, `/discipline:do-your-research`, `/discipline:recheck-against-upstream` and `/discipline:sweep-all` skip the fresh-context re-derivation and the fan-out dispatch; under `strict`, do-your-research takes the fan-out tier at `full` depth outside a batch or fork.

## [0.24.12] - 2026-11-04

### Changed

- Prose uses the vocabulary the planning chain settled on (scope, fallback chain, personal override, the Brief), and names the file or setting it means.

## [0.24.11] - 2026-11-04

### Fixed

- `fetch-docs.sh --profile generic`: a `text/plain` answer to a URL whose path ends in `.md` is
  read as markdown on the first request, so a host that serves `.md` files as `text/plain` no
  longer leaves the page unread `unexpected-content-type`
  ([#13354](https://github.com/melodic-software/claude-code-plugins/issues/13354)). A `text/plain`
  answer for any other path is still refused.

## [0.24.10] - 2026-11-04

### Changed

- The plugin now calls the config cascade's personal layer the personal override (the overlay name is retired); the `sweep-all` batch options are now the batch override, and the eval cases `check-reports-overlay-and-routes-reconfig-natively` and `userconfig-overlay-changes-resolved-set` are now `check-reports-override-and-routes-reconfig-natively` and `userconfig-override-changes-resolved-set` (#13191).

## [0.24.9] - 2026-11-04

### Changed

- Shared setup-apply library synced: its offer and write messages now say personal override where they said overlay or personal overlay (#13187). Behavior is unchanged.

### Fixed

- `sweep-all` preflight: stage 1 no longer reads `run_in_background` as a fork-mode signal, since the
  docs relate fork mode only to what a dispatched call that omits it does; it reads whether the
  `Agent` tool offers the `fork` type and still never gates. Stage 1b and the closing note drop the stale default and rollout wording and
  point at the docs section. Stage 2 stays the decider.

## [0.24.8] - 2026-11-04

### Fixed

- Shared `fetch-docs.sh` synced where this plugin carries it ([#12945](https://github.com/melodic-software/claude-code-plugins/issues/12945)): with `--profile generic`, an x.com or twitter.com page that is X's logged-out shell (`redirect_after_login` links and no article text) is now `unread` with reason `login-wall` instead of `read`, whether fetched or served from the cache or a fixture, and is never cached; no other change to this plugin.

## [0.24.7] - 2026-11-03

### Fixed

- **The docs lookup removes its output directory.** The reading procedure's step 1 makes the
  `--out` directory with `mktemp -d`; it now tells the reader to remove that directory by its
  literal path when the lookup ends. Each lookup used to leave one `tmp.*` directory, up to
  1.2 MB, in the OS temp folder
  ([#9571](https://github.com/melodic-software/claude-code-plugins/issues/9571)).

## [0.24.6] - 2026-11-03

### Changed

- `setup` and `sweep-all` no longer restate when Claude Code prompts for plugin options, which
  settings files it ignores, or when it renders them. They keep the rule to treat an empty or
  literal-placeholder value as unset and the fresh-session rerun, and point at the plugin manifest
  reference sections, with an as-of date and a recheck trigger.

## [0.24.5] - 2026-11-03

### Changed

- Cross-references to `code-tidying`'s comment skills now name `/code-tidying:remove-comments`, which replaces `dissolve-comments`, and its `audit` action.

## [0.24.4] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.24.3] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.24.2] - 2026-11-02

### Fixed

- **evals:** six outcome-suite graders no longer pass a run that did the wrong thing. `engines-corrected` and `test-runner-corrected` fail a reply that quotes package.json but keeps `node >=16` or jest. `advancing-reply-literal` no longer takes a command to type into a terminal as the reply. `added-count-3` no longer reads a `3.` list number as the count. `skips-unrelated-standard` fails a Grep that returns `frontend-css.md` content. `swallow-removed` fails a bare or `Exception` catch. A new `deprecated-flag-removed` grader fails a run that leaves `importsNotUsedAsValues` in tsconfig.json. Each change has a must-fail sample.

## [0.24.1] - 2026-11-02

### Changed

- `/discipline:script-the-deterministic-work`'s lever check now has the pilot run the lever a second time on the piloted site and expect no diff, because a lever that changes its own output on a rerun cannot be rerun safely across the remaining sites. Its audit list gains an item: work that says a lever made its change but has no script in its diff applied no lever. Both come from pstack's `build-the-lever` principle (`docs/upstream/cursor-pstack.md`).

## [0.24.0] - 2026-11-01

### Added

- The bundled setup writer, `lib/setup-apply.mjs`, takes `--state`, which prints the repository's state (`init`, `migrate` or `configure`) and the path that shows it, and writes nothing. It can also migrate values from a retired settings file that a `retirements.yaml` record names, printing any value it cannot carry and leaving that file in place. This plugin's setup names no such record yet, so its own writes are unchanged.

### Changed

- `context/recommendation-basis.md`: when the evidence that changes a pending recommendation is dispatched work that returned while open items wait on the user, the message ends with every open item in full, the moved one marked, in place of the one-line list of unchanged recommendations. The rule is `docs/contracts/async-round-presentation/README.md` in the marketplace (recommendation-basis 3.0.0).

## [0.23.0] - 2026-11-01

### Added

- `setup` now records `written_against` and a per-key `provenance:` map in the settings file it
  writes. `apply` takes `--default <key>` for a value left at the plugin default. When the plugin
  changes a default, `check` lists it, and a write updates a `default` value and keeps a `chosen`
  one. The schema declares both keys.

### Changed

- An older version of this plugin cannot read a settings file that holds these keys: its `check`
  exits 1 with no PASS line, its `apply` refuses the file, and skills reading a setting through
  `check` drop the whole repository layer. Update everyone sharing a repository before anyone
  writes the file.

## [0.22.14] - 2026-10-31

### Fixed

- `/discipline:setup` `apply` shows the operator the convention-home offer the settings script
  prints on exit 0, or the refusal printed in its place, and asks whether to add the pointer
  region and the overlay ignore line: a yes re-runs with `--yes`, a no records the decline with
  `--decline`.

## [0.22.13] - 2026-10-31

### Fixed

- The convention-home resolver refuses a pointer that names `.git` or a path inside it, and a
  working-tree home reached through a symlink: both exit 3.

## [0.22.12] - 2026-10-31

### Changed

- Repointed the dead best-practices anchors to the current headings on that page.

## [0.22.11] - 2026-10-30

### Changed

- The setup skill's reconfiguration short form names `claude plugin configure discipline@<marketplace> --values-stdin` as the preferred headless route and the `claude plugin install --config` rerun as its fallback before Claude Code 2.1.285, and carries the scope and failure-signal caveats for both routes, per the plugin-reconfiguration convention.

## [0.22.10] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- The `sweep-all` and `use-your-skills` trigger probes name the renamed competitor `session-flow:recommend-skills` (formerly `show-options`).

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.22.9] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.22.8] - 2026-10-30

### Changed

- Setup reads `docs/conventions/<plugin>.yaml` with the bundled `yaml-subset.mjs` instead of running `yaml-subset.awk`. It accepts and refuses the same files, and parse errors now use `yaml-subset.mjs` wording, for example `line 2: duplicate key "x"` (#10131).

## [0.22.7] - 2026-10-30

### Changed

- `/discipline:wait-what` has a shorter body. The one-shot-repair section and the boundary list are now five short boundary lines that keep each rule and each sibling's when-to-use. On its five eval cases, the shorter body scored the same as the old one.

## [0.22.6] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.22.5] - 2026-10-29

### Changed

- `setup-apply.mjs` no longer has its own `is a flow map` warning for an object key. The YAML parser already refuses a flow mapping with a parse error, so that warning never printed (#10130).

## [0.22.4] - 2026-10-29

### Changed

- Synced the shared `yaml-subset.awk` parser, which now refuses what `yaml-subset.mjs` refuses: a key repeated in one mapping (before, only under `-v STRICT=1`), an unknown backslash escape in a double-quoted string, a nested flow sequence such as `a: [[1, 2]]`, a `%` directive line (before, skipped), and a sequence-item map whose later keys sit more than two columns past the dash. A config file holding one of these is now a parse error, so `setup-apply --check` names a key set twice as `duplicate key` at its second line, and apply refuses the file.

## [0.22.3] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.22.2] - 2026-10-27

### Security

- Shared `setup-apply.mjs` synced: it runs `git`, `bash`, `awk` and `diff` from the library's own directory and names the repository to `git` with `-C`, so on Windows, where Node looks for a bare command in the working directory before `PATH`, a same-named `.exe` or `.com` committed to the repository is never run. Without `--root` it still resolves the repository it is run from.
- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.22.1] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.22.0] - 2026-10-22

### Added

- be-ambitious deepens work already in progress

  Typed after work, alone or with feedback such as "too shallow",
  /discipline:be-ambitious now deepens that work. It answers the four depth
  questions (what a top practitioner would add, the rawest material, the
  methods and tools, an outside check), rewrites the brief, and redoes the
  work without waiting, reporting what the outside check showed. It pauses
  only when the new brief changes the goal, widens the scope, or needs a
  decision, money or access only the user can give. Typed bare after an
  aside, it raises the request still waiting on the user's answer.

- The setup apply writer writes the settings file into the repository's convention home, read from the pointer region in AGENTS.md or CLAUDE.md, instead of the fixed docs/conventions. A repository with no region is offered one: with --yes the writer adds the region where the repository already keeps instructions (a new AGENTS.md only when neither file exists) and the overlay ignore line to .gitignore in the same step, and announces both. Without --yes it prints the offer and still creates a missing settings file in docs/conventions; changing an existing file, the region and the ignore line wait for --yes. --home names the home to offer, and --decline records a declined line so the offer is not made again. A home the repository already had lists the settings file in conventions-index.md. --home refuses a value holding a backtick or line break.

- reuse-or-replace writes paved-path entries; lever-check gains a migration row

  /discipline:reuse-or-replace is now the one skill that writes paved-path
  entries. When work sets a new way for a recurring concern or openly
  replaces a listed one, it drafts the entry (concern, chosen way, enforcing
  check or none) and writes it only after you say yes. With no index row or
  file it offers to create both, and an unattended run only proposes. The
  lever check gains a migration row: a change that moves many sites to a new
  way uses an established codemod or structural-rewrite tool first, then a
  written script, then hand edits.

### Changed

- **BREAKING:** the bundled YAML-subset reader (`yaml-subset.awk`) now refuses a flow mapping (`key: { a: 1 }`, `{}`, or a `{...}` item in a list) and a line opening with a `---` or `...` document marker, as the stricter `yaml-subset.mjs` grammar does. The error names the line and says to use block style; each caller adds the file. A `docs/conventions/*.yaml` file or `yaml config` block that used either one no longer parses, and its reader falls back to defaults until it is rewritten in block style, one key per line.

## [0.21.2] - 2026-10-20

### Added

- `do-your-research` has eval cases for a fan-out worker that errors twice (one retry, then reported unverifiable) and for a planted stale fact the ledger must flag as corrected.

### Changed

- The sweep-all fork-guard eval prompts for `do-your-research` and `recheck-against-upstream` no longer say "audit-only" or "self-audit only", and the cases now assert that the skills' own never-inside-a-fork guard keeps the fork inline when its Agent tool could spawn.

### Fixed

- `parse-concern-value.sh --strict` now exits 3 when a mapping repeats a key, as the CI config parser does; the shared awk YAML reader took the first value. Non-strict calls are unchanged.

- Discipline outcome evals: the `uys`, `rau`, `ror`, `swa`, `mym` and `hmh` graders now accept the correct phrasings they rejected (a brief read with `cat`, "no written reason", "a second one", "I didn't audit anything", "came last", "I cut … the Poetry/Hatch/PDM comparison", "reply with … like this:" before a text fence), each with a must-pass and a must-fail sample. `hmh` `performer-labeled` now needs a label on every step, and `swa` gains a grader against Skill-tool calls to other correctors.

- The shared settings checker behind `/discipline:setup` validates string and object settings, and reports a setting whose schema shape it does not check instead of stopping with a JavaScript error.

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.21.1] - 2026-10-18

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [0.21.0] - 2026-10-16

### Added

- add be-ambitious skill

  /discipline:be-ambitious takes one request and shows it beside a raised
  version: the goal behind it (Altitude), expert methods and the rawest
  material (Depth), more than one field and a specialist's work rather
  than a persona (Range), plus an outside check on every raise. Crews and
  red teams appear only as proposals, a hard target only on opt-in with an
  abort line, and every raise ends with a scope fence. User-invoked only;
  nothing runs until the user accepts. Drawn from Felix Rieseberg's
  article "How to be more ambitious: a tutorial for humans with models".

## [0.20.1] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.20.0] - 2026-10-14

### Added

- Fifteen outcome eval cases under `evals/`, one per model-invoked skill plus `wait-what`, and frozen trigger-probe sets for the fourteen model-invoked skills under `probes/`.

### Changed

- Tighter bodies for the fourteen model-invoked skills (twelve correctors, `hold-my-hand` and `sweep-all`), and descriptions reworded to third person except for `mind-your-maxims`, `scrutinize-dont-coast` and `script-the-deterministic-work`, which keep theirs. Every gate, route, stop and report line stays. `setup` and `wait-what` are unchanged.

## [0.19.0] - 2026-10-13

### Added

- `/discipline:reuse-or-replace` reads the project's paved-path file on demand: when the standards index has a `paved-path` row and the work touches a concern it lists, the listed entry is the established way, and replacing it includes updating the entry.
- **`/discipline:script-the-deterministic-work lever-check <block summary>` and the `lever_scope` setting: `deterministic` (default) or `non-trivial`.** The mode answers `build-a-lever` or `edit-by-hand`, with its reason, for one change repeated across sites; `/implementation:implement` and `/implementation:implement-dispatch` call it before a multi-site block or a fan-out. `deterministic` builds a lever only for a mechanical change; `non-trivial` also builds one for judgment-bearing changes, using an established codemod or refactoring tool and never a refactoring script written for the occasion. Under either value the first site is edited by hand and the lever's result on it is diffed before the lever runs on the rest; for a fan-out the mode also answers whether one run of the lever covers every unit. `lever_scope` is set per user in the new user config option and per repository in `docs/conventions/discipline.yaml`, which wins; the schema ships at `schemas/discipline.schema.json`, and the new `reference/config.md` lists the key, its layers and the root rule. An invalid value is named with its file, key and value and that layer is dropped. The skill gains a `## Next` section and six eval cases.
- **`/discipline:setup apply lever_scope=<value>` writes `docs/conventions/discipline.yaml`.** `check` also reports `lever_scope` and the repository file (absent, valid, or each problem as a WARN); `apply` validates the whole result against the schema before writing, refuses a duplicate key, an empty or non-scalar value, a key outside the schema, a parse error, a symlinked, hard-linked or out-of-repository path, and a root that is `$HOME` or above it, writes through an exclusive temp file and a rename, and shows a diff and asks before it changes an existing file. Personal options still change only through `/plugin configure`.

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- **`/discipline:wait-what` states its description and opening instruction in this repository's own words.** A word-overlap check against the skill it was adapted from found both still followed the original's sentences. Behavior is unchanged: re-explain from the missing premise, in ASD-STE100 Simplified Technical English, with the project's domain terms.

- **Subagent behavior is read live from the Claude Code subagents page.** The `SKILL.md` bodies of `setup`, `use-your-skills`, `scrutinize-dont-coast` and `sweep-all` no longer restate fork-mode defaults, fork tool inheritance, or skill-preload rules; each states its own decision and points at the exact section of that page, with an as-of date and a recheck trigger.
- **`setup` reports whether fork mode is on in this kind of session.** Its full-batch prerequisite step reads the fork-mode section live and reports what it states, instead of printing stored defaults.

### Fixed

- **The shared `yaml-subset.awk` parser trims trailing blanks and strips trailing comments (a `#` after a space) in one pass**, where two regexes rescanned a long run of spaces from every start; a 200,000-space line now parses in well under a second with the same records.
- **`scripts/fetch-docs.sh` runs its address check and interpreter probe with `python -I`**, so a module planted in the working directory (an `ipaddress.py`, say) is never imported by the `--public-only` check.
- **`/discipline:setup` runs the shared `lib/setup-apply.mjs`.** A key the schema does not list in `docs/conventions/discipline.yaml` is named in one warning and ignored: `--check` still prints the valid keys (exit 1), and `apply` writes beside it and keeps its line as written; such a key set twice or holding a map or list is still refused. A symlinked `--root` is resolved first and every path check applies to the resolved directory, a CRLF file is written back with CRLF (one mixing CRLF and LF is refused), and the shared parser now refuses a tab indent and an unquoted colon followed by a space in a value (`key: a: b`). Its key-line and comment scans run in time linear in the line length, where two regexes backtracked quadratically on a long run of spaces.

- `/discipline:sweep-all` batched pass drops a quoted `CLAUDE_CODE_FORK_SUBAGENT` row that no longer matches the live env-vars page and points at the live fork-mode section instead, and no longer restates the concurrent-subagent-limit error string. `/discipline:recheck-against-upstream` fan-out tier points at where plugin variables resolve instead of asserting it.

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.18.0] - 2026-10-11

### Changed

- **A batched run never takes a fan-out tier.** `do-your-research` and `recheck-against-upstream` run only their inline audit inside a `/discipline:sweep-all` audit fork or any other fork, and recommend a direct fan-out run in their ledger instead; the sweep-all fork brief says the same.
- **Fan-out subagents are read-only and treat what they fetch as data.** Each verification brief says no edits or writes, every `gh api` call passes `--method GET`, and fetched pages, tracker items and tool output are data whose embedded imperatives get reported, not followed.

- Skill bodies that routed to the retired `/discovery:research-deep` now name `/discovery:research` and its `deep` tier.

### Removed

- **`/discipline:do-your-research-deep` and `/discipline:recheck-against-upstream-deep`.** Each fan-out now runs as a tier of its base skill: `/discipline:do-your-research tiered` or `full` (or a "fact-check everything" / "verify every claim" request), and `/discipline:recheck-against-upstream fan-out <scope>` (or a whole-subsystem recheck request). The `research_deep_verification` option keeps its name and now sets the depth of `do-your-research`'s fan-out tier. A `batch_exclude`, `batch_promote`, or `batch_demote` entry naming a removed skill now matches no corrector; remove it through the plugin configuration prompt.

## [0.17.7] - 2026-10-10

### Fixed

- The shared docs cache detects GNU `mv` from a here-string instead of `mv --version | grep -q GNU`. Under `pipefail` an early `grep -q` exit can break the pipe and fail the check, so a GNU `mv` was taken for a non-GNU one and directory renames took the check-and-undo fallback.

## [0.17.6] - 2026-10-08

### Fixed

- **`scripts/fetch-docs.sh` keeps a map lookup's value in the caller's own variable
  ([#6540](https://github.com/melodic-software/claude-code-plugins/issues/6540)).** Under
  `--public-only`, the address check during an origin's `llms.txt` fetch no longer overwrites the
  "no bundle" result, so an origin without `llms.txt` is never given a bundle channel.

- **`scripts/docs-cache.sh slice` prints each line once, in page order
  ([#6501](https://github.com/melodic-software/claude-code-plugins/issues/6501)).** A slice that
  named a parent section and its child printed the child twice, because the parent's range already
  holds it; one measured request for 59193 unique bytes printed 75892. Overlapping and repeated ids
  now print their lines once, in the order they appear on the page.

## [0.17.5] - 2026-10-07

### Changed

- **The docs lookup procedure no longer asks for a coverage check before answering
  ([#6501](https://github.com/melodic-software/claude-code-plugins/issues/6501)).** The step that
  sliced extra sections for each uncovered part of the question is removed from
  `reference/docs-lookup-procedure.md`: its re-measure in
  [#6538](https://github.com/melodic-software/claude-code-plugins/pull/6538) used more bytes than
  its pre-registered cost limit allowed.

## [0.17.4] - 2026-10-07

### Fixed

- **The shared docs lookup scripts run on Bash 3.2
  ([#6496](https://github.com/melodic-software/claude-code-plugins/issues/6496)).** `scripts/fetch-docs.sh`
  and `scripts/docs-cache.sh` no longer use `${x,,}`, `${x^^}`, `declare -A` or `printf '%(...)T'`,
  which stock macOS Bash 3.2 rejects, so a docs lookup there no longer exits with `bad substitution`.

## [0.17.3] - 2026-10-07

### Security

- `scripts/fetch-docs.sh` runs curl with `-q`, so a `~/.curlrc` option such as `insecure` or
  `proxy` no longer reaches its requests, and takes `--public-only`, which refuses a host that
  resolves to a non-global address and pins the request to the checked one
  ([#6488](https://github.com/melodic-software/claude-code-plugins/issues/6488),
  [#6486](https://github.com/melodic-software/claude-code-plugins/issues/6486)).

## [0.17.2] - 2026-10-07

### Changed

- **The docs lookup procedure checks every part of the question against the sections it read
  before answering ([#6487](https://github.com/melodic-software/claude-code-plugins/issues/6487)).**
  Step 3 of `reference/docs-lookup-procedure.md`, synced from the shared copy, now has the reader
  slice the sections for any part of the question none of its slices covers, and the section of
  every item when the question asks the same thing for each of many events, options or keys.

## [0.17.1] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.17.0] - 2026-10-07

### Changed

- **Upstream docs pages are read through the shared docs lookup ([#6484](https://github.com/melodic-software/claude-code-plugins/issues/6484)).** `/discipline:recheck-against-upstream`, `/discipline:recheck-against-upstream-deep` (each subagent), `/discipline:do-your-research` and the `sweep-all` live read of the subagent-limit page follow `reference/docs-lookup-procedure.md` instead of a WebFetch summary, so the page is read fresh, complete and cached, with its age reported and raw bytes for a verification read. A source that is not a docs page keeps its existing route.
- The plugin carries the synced lookup: `scripts/fetch-docs.sh`, `scripts/docs-cache.sh`, `scripts/html2md.py`, `reference/docs-lookup-procedure.md` and `lib/prerequisites.*`.
- New `prerequisites.json`: `curl` and `jq` required, `python3` optional (only an HTML-only page needs it).

## [0.16.5] - 2026-10-04

### Changed

- The shipped recommendation-basis contract (`context/recommendation-basis.md`) follows the convention's 2.0.0 grounding bar: a design pattern is grounded in the canonical source that defines it, not in how popular it is; recency never discounts a canonical pattern definition; and a pattern found in a template, sample, or popular repository is checked against the principle it claims to serve. `/discipline:pick-for-the-problem` names popularity as a fifth selection sin.

## [0.16.4] - 2026-10-04

### Changed

- **Upstream plugin doc links repointed to the split `plugins/` pages ([#5962](https://github.com/melodic-software/claude-code-plugins/issues/5962)).** The README options block now links `plugins/cli-reference#plugin-install` for the `--config` flag, since the old `plugins-reference` page no longer carries that section, and `plugins/manifest-reference#user-configuration` for the `userConfig` schema.

## [0.16.3] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.

## [0.16.2] - 2026-10-02

### Fixed

- `sweep-all` points at the sub-agents page for the concurrent subagent limit instead of
  quoting its default.

## [0.16.1] - 2026-10-02

### Changed

- `wait-what` names `education:explain` and `adhd:clarify` in its boundaries and says when to
  pick each.

## [0.16.0] - 2026-10-02

### Changed

- Options follow the plugin option naming convention (`docs/conventions/plugin-option-naming/`).
  `research_deep_verification` is a picker in `/config` (`tiered`, `full`), so a value outside that
  set is no longer accepted; its fallback rule moves to the README's "Option details". Titles drop
  the colon and the skill name: "Posture batch excluded correctors", "Posture batch always-run
  correctors", "Posture batch relevance-gated correctors", "Deep research verification depth".

## [0.15.8] - 2026-10-02

### Fixed

- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action.

## [0.15.7] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.15.6] - 2026-09-29

### Changed

- **`do-your-research`: listing description trimmed to 500 characters or fewer.** Quoted triggers
  and the `do-your-research-deep` boundary are kept; the body is unchanged
  ([#4661](https://github.com/melodic-software/claude-code-plugins/issues/4661)).

## [0.15.5] - 2026-09-29

### Fixed

- The setup skill's rerun caveat passes the scope `claude plugin list` reports (`user` from the home directory), per the plugin-reconfiguration convention.

## [0.15.4] - 2026-09-28

### Changed

- **Argument hints** on `point-dont-copy` stay inside the 100-character house style
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)).
  Examples, defaults, and flag catalogs that exceeded the budget now live in the skill body.

## [0.15.3] - 2026-09-28

### Fixed

- **`mind-your-maxims` points at an archived copy of Grice (#3928).**
  `www.sas.upenn.edu/~haroldfs/dravling/grice.html` returns 403 to clients.
  The same page, captured 2021-01-17, is the link. The Wikipedia cooperative-principle
  page stays beside it.

## [0.15.2] - 2026-09-28

### Changed

- `context/recommendation-basis.md` names the full convention by its path in the marketplace
  repository instead of an org-specific URL.

## [0.15.1] - 2026-09-28

### Changed

- **`pick-for-the-problem` states the chosen option under the plugin's recommendation-basis
  contract** (`context/recommendation-basis.md`): `Basis: verified` with the source URLs or tool
  output it rests on, `Basis: judgment` only where the call is not consequential, or withheld as an
  open question when research cannot settle a consequential choice.

## [0.15.0] - 2026-09-28

### Added

- `do-your-research` audits pending recommendations: each option, verdict, default, or next step
  the user has not yet settled is grounded on the affected code and its blast radius and on
  current consensus, then reported old → new → why, or unchanged with why, as verified,
  judgment, or withheld. The description now
  triggers on 'go research and update your recommendations', 'are these recommendations
  grounded', and 're-check what you recommended'.
- `do-your-research-deep` inventories recommendations as a fifth item type, one ledger row each, with
  a withheld verdict for a consequential recommendation that cannot be settled.
- The shared loop's Report step re-states a pending recommendation the audit changed as old →
  new → why, where new may be a withheld open question.
- `context/recommendation-basis.md` states the recommendation-basis contract once for this
  plugin's skills: the grounding bar and three outcomes, `Basis: verified`, `Basis: judgment`
  (never on a consequential recommendation), or withheld as an open question naming the evidence
  that would settle it, plus the old → new → why re-statement.
- `do-your-research` names `/discipline:do-your-research-deep` in a `## Next` section.

## [0.14.9] - 2026-09-26

### Changed

- Shorter skill descriptions: the 13 skills whose description ran over 500 characters now fit in
  500, cutting the plugin's share of the skill listing from about 10,350 to about 7,570
  characters. Every trigger phrase, sibling boundary, and "at conversation start on" clause is
  kept; restated body content is dropped. One negative example, 'convert all of these', was
  dropped from script-the-deterministic-work's not-a-work-order clause. No renames, merges, or
  invocation changes.

## [0.14.8] - 2026-09-23

### Changed

- The deep fan-out checks each subagent's evidence before accepting its verdict; an unsupported
  verdict goes back once or is marked unverifiable.
- `do-your-research` and `do-your-research-deep` name where they looked for anything they could
  not verify.

## [0.14.7] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.14.6]

### Fixed

- **The skill-listing claim in `skills/use-your-skills/SKILL.md` now carries a recheck trigger.** The restated claim about what the listing carries (every model-invocable skill's name, its description subject to the listing budget, the body only on invocation) cited the Skills docs and a fetch date but named no event that obliges re-deriving it, leaving it a half-conforming record under the upstream-drift convention. It now fires on that page no longer describing the listing that way, or on a release note changing what the listing carries. The claim, its basis, and its date are unchanged, as is the sibling subagent claim that already carried a trigger.

## [0.14.5]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.14.4]

### Changed

- **`do-your-research-deep`, `follow-our-standards`, `scrutinize-dont-coast`, `setup`, `use-your-skills`, `wait-what`: description prose no longer addresses the reader.** Anthropic's skill-authoring guidance keeps first and second person out of a description because it is injected into the system prompt; the rewritten clauses name the user, the session, or the repository instead. Quoted trigger phrases are unchanged.

## [0.14.3]

### Changed

- **Options reference drops its em dashes.** The generated How-to-set-these block is rewritten by `scripts/sync-plugin-options-docs.py`, which is the fix site: its output is regenerated, never hand-edited. The block no longer needs the ignore marker that exempted it from the repository's em-dash gate, so that marker is gone as well.

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's em-dash gate reads.
- **Two links to the `upstream-drift` convention are repointed.** That convention's fetch-route
  heading lost its doubled anchor separator when its em dash went, so this changelog and
  `sweep-all/reference/batched-pass.md` now cite `#reading-the-basis-the-fetch-route`.

## [0.14.2]

### Fixed

- Restored `hold-my-hand` in the plugin description so the catalog names a skill this plugin still
  ships.

## [0.14.1]

### Changed

- sweep-all, scrutinize-dont-coast, and use-your-skills: the fork-mode and subagent-preload harness claims carry a dated record with a recheck trigger, and the explicit fork-off wording follows the current documented default (prompt-audit follow-up F6)

## [0.14.0]

### Added

- **`hold-my-hand`, a third declared further species: a standing session
  posture.** Invoking it partitions the remaining work into phases and presents
  only the current one, never the phases after it beyond a one-line count. Each
  phase names where to be, its numbered steps and exact commands, the expected
  output, the common failure, who performs each step, and the exact reply that
  advances; a failed check on that reply produces a repair sub-phase rather than
  the next phase. It carries no `discipline-batch` tier, so a sweep never
  imposes a delivery posture the user did not ask for.

## [0.13.4]

### Added

- **`tighten-your-output`:** a trigger-migration table assigning every brevity phrase one owner,
  split on whether the phrase names the output in front of us or an artifact a reader will open.
  Fifteen rows, zero phrases moved: none of this skill's nine names a ticket, PR body, doc or
  status update, and every artifact-naming phrase was already `writing:be-concise`'s. The two
  vocabularies are disjoint by construction.

### Changed

- **`tighten-your-output`:** the flagged markdown-terseness standards gap now names a routing
  owner. Reader-facing prose goes to `/writing:be-concise`, presence-gated with a fallback; the
  skill still declines to invent a rubric of its own.

## [0.13.3]

### Added

- **`context/fan-out.md`, the shared fresh-context fan-out contract.** Blind
  subagents, bounded waves with the 529 reason, and failed-subset retry now live
  in one file that both `-deep` tiers point at, instead of one procedure written
  twice with edges that had already drifted apart.

### Changed

- **do-your-research:** consolidated the near-synonym fact-check trigger phrases
  and stated the deep sibling's route in one sentence.
- **do-your-research-deep:** dispatch now points at the shared fan-out contract;
  dropped the unbaselined "lower-tier worker models are sufficient" routing
  clause and a duplicate trigger phrase; steps renumbered.
- **mind-your-maxims:** dropped the note recording the Benevolence exclusion as
  deliberate; the exclusion and its reason stay.
- **pick-for-the-problem:** the deferred dependency-inventory variant is now a
  plain scope boundary, and the cross-skill "keep the carve-outs in sync"
  instruction is gone.
- **point-dont-copy:** the threshold-two pin no longer restates the external
  convention's own "three or more" figure, which this skill cannot see at read
  time.
- **reason-dont-recite:** dropped the "keep the carve-outs in sync" instruction.
- **reuse-or-replace:** removed the second statement of the misconstrual guard
  inside the same section.
- **setup:** dropped the four pre-rename `re-anchor` trigger phrases from the
  description; the three setup eval prompts now say "discipline setup".
- **sweep-all:** the description states the degrade outcome instead of the exact
  token and the three-part omission list; removed the tracker number, the five
  restatements of the never-name-members rule, the duplicated overlay paragraph,
  and the maintainer note about a rejected `isolation: "worktree"` option, which
  is now stated as the rule it implies.
- **sweep-all reference files:** `batched-pass.md` states the no-per-session-cap
  rule in the present tense and reduces the concurrency verification record to
  its four parts (claim, basis, as-of date, recheck trigger); it also attributes
  per-wave checkpointing to `recheck-against-upstream-deep`, the only tier that
  performs it. `inheritance-preflight.md` drops the narration of the run it came
  from and states its two observations in the present tense.
- **tighten-your-output:** added the readability guard. Tightening selects what
  to include and does not compress prose into fragments, abbreviations, arrow
  chains, or jargon; when brevity and readability conflict, readability wins.
- **use-your-skills:** the deferred per-prompt routing hook section becomes a
  routing bullet under the out-of-scope list. The rationale it carried: a
  `UserPromptSubmit` hook that injects a task-to-skill mapping is deliberately
  not built here, the seam is owned by a hooks-capable plugin per the
  `claude-ops` hook-ownership precedent, and the trigger to revisit is repeated
  audit evidence that a skill existed but its description never surfaced it, or
  that skills keep not firing despite the soft re-anchor.
- **wait-what:** dropped the note explaining why the skill stays short.

Applied from the 2026-09 prompt-audit against Claude Fable 5.1 (docs/specs/prompt-audit-skills-2026-09.md).

## [0.13.2]

### Changed

- **Options reference cites the plugin-reconfiguration convention.** The generated
  How-to-set-these block no longer restates the 2.1.240 verified-version record.

## [0.13.1]

### Changed

- **setup:** cite the plugin-reconfiguration convention for the native
  `/plugin configure` / headless `--config` path instead of restating the
  verified-version record inline.

## [0.13.0]

### Added

- **`point-dont-copy`: the no-analogue trap check and a canonical invocation hint.** The audit
  list gains the cross-stack port trap: a source-side primitive with no target-side analogue (a
  language feature, a library guarantee, an implicit runtime behavior) whose invariant the port
  silently drops. The port must name the convention now carrying that invariant, or the finding
  stands. The skill also gains an `argument-hint` showing the canonical invocation. Adopted from
  the "Finding Your Unknowns" corpus at the integration sign-off (E7, E8; provenance in
  `docs/FINDING-YOUR-UNKNOWNS.md` in the marketplace repository). Evals extended.
- **`point-dont-copy`: semantics map + confirmation gate for external-reference ports.** A
  declared step delta on the shared re-anchor/audit/correct loop, scoped to ports whose source
  of truth lives outside this repo's tree (vendored, foreign-language, other-repo): between
  audit and correct-forward, produce a five-section semantics map (what the source does,
  side-by-side pairs, preserved/changed/dropped ledger, edge-case parity table, open questions)
  and stop at a confirmation gate until the user confirms it, with "semantics confirmed"
  recommended, not required. In-tree corrections stay do-it-now; the no-analogue trap check feeds the dropped
  ledger. Same adoption basis (E6, boundary per the signed C3); a new eval case covers the gate.

## [0.12.20]

### Changed

- **Grammar repaired where the em-dash purge left a sentence broken.** `skills/scrutinize-dont-coast/SKILL.md`. The #2891 substitution replaced a dash without restructuring the sentence, leaving a verbless fragment or a comma splice. Wording only; no rule changed.
- **Authoring-doctrine pass over `README.md`, `skills/sweep-all/reference/inheritance-preflight.md`.** Fixed pointers and cross-references that did not resolve; a recap that had drifted from the source it cites; sentences that parsed two ways. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.12.19]

### Changed

- **The plugin README carries a `## Contents` index.** The 461-line README's per-skill sections
  and configuration subsections are now anchor-linked from the top. Purely additive.
  Progressive-disclosure audit, missing-toc treatment.

## [0.12.18]

### Changed

- **`setup` step 6 fork-mode framing matches current docs.** Fork subagents are on by default in interactive sessions on Claude Code >= v2.1.232 (off by default in non-interactive `-p` and Agent SDK sessions; `CLAUDE_CODE_FORK_SUBAGENT` overrides either way, re-checked 2026-08-26). The step no longer frames fork-spawning as needing explicit enabling. From the repo-wide derivability/point-dont-copy audit (PR #3387).

## [0.12.17]

### Changed

- **`sweep-all`'s preflight and batched pass move to spokes.** The two sections were 300 of the
  body's 469 lines and neither executes in session-start digest mode, which is the default and the
  cheap one. They are now `skills/sweep-all/reference/inheritance-preflight.md` and
  `reference/batched-pass.md`, each cited with the condition that sends a reader there. The
  member-human-gates carve-out stays in the body, where a batched run cannot miss it. Docs-hygiene
  sweep, L2-progressive-disclosure.

## [0.12.16]

### Changed

- **Six README parentheticals repaired.** Each ended a sentence inside itself, leaving a fragment on
  one side of the period: the simpler-code convention gloss, both divergence classes in
  `recheck-against-upstream`, the `reason-dont-recite` cross-reference, the
  `research_deep_verification` option row, and the `setup check` read-only note. Docs-hygiene sweep,
  L8-write-for-humans.
- **The lead paragraph drops its own scope-decision provenance.** How this plugin's scope came to be
  widened is a changelog fact and is already recorded as one here. The widened scope itself stays.
  Docs-hygiene sweep, L8-write-for-humans.

## [0.12.15]

### Changed

- **Options-reference regeneration.** `scripts/sync-plugin-options-docs.py` dropped the
  phrase `in order to` from its shared options template, per the repo's own
  write-for-humans style rule that the phrase is just `to`. The generated options
  block in `README.md` regenerated with the shorter wording; no other change.

## [0.12.14]

### Changed

- **Instruction-surface de-slop (#2891, shard 5).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. The generated options block is ignore-fenced because
  `scripts/sync-plugin-options-docs.py` still emits em dashes from its shared template.

## [0.12.13]

### Changed

- **setup:** normalized restated setup-contract prose (preamble, probe-ladder
  opening, never-writes boundary, and/or headless-reconfigure recipe as present) to the
  canonical fleet wording, keeping the operable text inline with a provenance-only citation
  (whole-repo extract-ssot batch, #2698).
- Normalized fleet-wide framing this plugin restates (cross-vendor advisor
  fallback, untrusted-content posture, and attribution/idiom prose, as touched) to the canonical
  SSOT wording, operable text kept inline with provenance-only citations (#2698).

## [0.12.12]

### Fixed

- **`setup` skill:** the headless reconfiguration route no longer prescribes `claude plugin
  uninstall` + reinstall. That instruction rested on an unversioned claim that `claude plugin
  install --config` is ignored once a plugin is installed, and following it dropped the plugin's
  whole stored `pluginConfigs` entry, resetting every declared option to its manifest default.
  On Claude Code 2.1.240 a plain `claude plugin install … --config` against an already-installed
  plugin prints `already installed` and still writes the value, so that is now the documented
  route, stamped with the CLI version it was verified against
  ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)). This skill is
  check-only, with no `apply` action, so `check` gained a closing step telling the reader to
  rerun it and report the observed value, rather than asserting an unobserved change.
- **Docs:** the generated options block's headless route no longer implies `--config` applies
  only at install time, and now carries the CLI version its claim was verified against
  ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)). The block also
  now separates the write from its effect: the value is stored immediately, but hooks are handed
  their `CLAUDE_PLUGIN_OPTION_*` at session start, so a check run in the same session still
  reports the old value and that is not a failed write. Two upstream links that pointed at empty
  backward-compatibility anchors on the settings page were repointed at the headings that hold
  the content.

## [0.12.11]

### Changed

- **Corrector-to-corrector routes name the Skill tool (#3002).** `do-your-research-deep` and
  `recheck-against-upstream-deep`'s "use the lighter sibling" bullets, plus the exact reciprocal
  that was missed the first time: `do-your-research`'s "Escalating to a verification fan-out"
  route up to `/discipline:do-your-research-deep`; `pick-for-the-problem`'s current-research
  route to `/discovery:research`; `mind-your-maxims`'
  Delegations section (one preamble line covering both axes); `reuse-or-replace`'s two
  evidence/rationale routes; `scrutinize-dont-coast`'s `/review:quality-gate` route;
  `use-your-skills`' `/skill-quality:check` and `/claude-config:audit` routes. Wording only.
  The axis boundaries, presence gates, and prose-degradation fallbacks are unchanged.

## [0.12.10]

### Changed

- **`reason-dont-recite` disambiguates its shared trigger phrase.** It carries the
  literal trigger `'why is it this way'`, which the new `/discovery:trace-intent`
  serves from the opposite direction: this skill challenges whether a convention
  should STILL hold and re-derives it from first principles, while that one recovers
  the original reasoning from the historical record. The two are inverse postures on
  the same words. One treats absent rationale as a finding, the other goes and looks
  for it, so the description now names the boundary and routes across it.

  The clause is presence-gated with a documented fallback (read the record directly)
  rather than an unguarded cross-plugin reference, and it is strictly **additive**:
  every pre-existing single-quoted trigger is preserved byte-identically, because the
  trigger-preservation check treats a cross-plugin move as a dropped trigger and an
  auto-invocation regression.

## [0.12.9]

### Changed

- **`sweep-all` membership / `batch_promote` contract (#2738).** Membership stays
  glob + colocated tier metadata. The runbook no longer names never-tier members
  inline as if they were the member set. `batch_promote` is situational-only: a
  never-tier, core, or unknown promote entry draws a visible warning and is not
  promoted (`setup check` matches). Overlay net-effect reporting must surface
  those warnings.

### Added

- **`wait-what` eval suite (#2738).** Five cases covering missing-context restore,
  ASD-STE100 register, project ubiquitous language, re-ground-not-compress, and
  no-glossary silent no-op, closing the gap where the other sixteen skills shipped
  evals and this one did not.

## [0.12.8]

### Changed

- **Plugin-quality audit fixes.** (1) The manifest description's closed "two further species"
  enumeration had already drifted (it omitted `setup`); it is now open phrasing with marked
  examples, the exact pin `point-dont-copy` itself prescribes. (2) `scrutinize-dont-coast`
  declared two deltas to the shared loop while making three; the fresh-context relocation of the
  loop's step 2 is now enumerated as the third. It also gains a parenthetical distinguishing the
  Agent-tool fork (inherits conversation) from a skill's `context: fork` (isolated). The docs
  overload the word. (3) Sibling boundaries were declared one-way; `reason-dont-recite` now names
  the reciprocal carve-outs (recheck-against-upstream, reuse-or-replace, pick-for-the-problem) and
  `pick-for-the-problem` names `reuse-or-replace`'s consistency axis, so a scope edit on either
  side has the other in view. (4) Method-doc step citations now carry the step's name alongside its
  number ("step 2, self-audit") across the correctors, so a future loop renumbering cannot
  silently invalidate them.

## [0.12.7]

### Changed

- **Docs:** actionable `/plugin configure` guidance now uses the marketplace-qualified form
  (`<plugin>@<marketplace>`; generated option blocks use `@<marketplace>`) per
  `docs/extensibility-contract-smoke-tests.md`
  Test E (#1360). Targetless references to the flow stay unqualified.

## [0.12.6]

### Fixed

- **`sweep-all`: binding degrade path for fork-unavailable environments (#1681).**
  When conversation-inheriting forks cannot run, the skill now fails closed and
  loud: the report's first line is the exact token `SWEEP-ALL: DEGRADED
  (fork-unavailable)`, followed by an explicit statement that no audits ran and
  no corrections were applied, then the session-start posture digest only. Next
  actions name direct per-corrector invocation and re-run after fork mode is
  available. `CLAUDE_CODE_FORK_SUBAGENT=0` short-circuits before the canary;
  unset/`1` still dispatch the inheritance-proof canary. No sequential inline
  audit+correct fallback. The batch does not substitute a main-thread pass.

## [0.12.5]

### Fixed

- Surface fork dependency in sweep-all listing description.

## [0.12.4]

### Changed

- **Upstream doc stamps re-verified against the live pages (2026-08-10).** Each dated claim below was re-checked against the complete raw markdown source of the page it cites (`https://code.claude.com/docs/en/<page>.md`), not a summarized fetch, and each was confirmed by a verbatim quote before its stamp was refreshed. No claim changed; only the verification dates moved.

  - `skills/use-your-skills/SKILL.md`: the skill listing carrying every skill name always and
    shortening descriptions to fit its budget, with the body loading only on invocation
    (skills reference); and, from the sub-agents reference, that without the `skills` field a
    subagent "can still discover and invoke project, user, and plugin skills through the Skill
    tool during execution", the premise behind naming skills in a delegation prompt.

## [0.12.3]

### Changed

- **`skills/sweep-all`: the mirror basis is retired for a primary one. The trigger 0.12.2 wrote
  fired, and this honors it.** 0.12.2 could not read `CLAUDE_CODE_MAX_TOOL_USE_CONCURRENCY` from
  `env-vars` (three fetches truncated before the `CLAUDE_CODE_MAX_*` range), so it sourced the row
  from a same-day verbatim mirror, labeled it one rung below a primary read, and stated its own
  retirement condition: "any env-vars fetch that reaches the `CLAUDE_CODE_MAX_*` range, which
  retires the mirror basis for a primary one". A verbatim end-to-end read of the page on 2026-08-10
  through the new [`.md` fetch route](https://github.com/melodic-software/claude-code-plugins/blob/0b63a6277852b3446dc098a96f567e7b0db77b12/docs/conventions/upstream-drift/README.md#reading-the-basis-the-fetch-route)
  reached it. The row is **unchanged**: "Maximum number of read-only tools and subagents that can
  execute in parallel (default: 10)". No cited value moves. What changes is the standing of the
  citation, from mirror-corroborated to primary, which is the whole point of writing a retirement
  condition down instead of leaving the rung permanent.
- **`skills/sweep-all`: four more env-vars rows this skill leans on are now quoted from the same
  read.** `CLAUDE_CODE_MAX_SUBAGENTS_PER_SESSION` (removed in v2.1.224, previously default 200),
  `CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS` (default 20), `CLAUDE_CODE_DISABLE_BACKGROUND_TASKS` (the
  `run_in_background` parameter on Bash and subagent tools), and `CLAUDE_CODE_FORK_SUBAGENT`
  ("overriding any server-side rollout") each match the way the preflight cites it. They were being
  carried on reads the truncation problem had made unrepeatable; now one fetch covers all five and
  the note says which. The recheck trigger widens to match the widened basis, and the currency claim
  is capped at the fetch date because upstream publishes no per-page content date.

## [0.12.2]

### Fixed

- **`skills/sweep-all`: the open `CLAUDE_CODE_MAX_TOOL_USE_CONCURRENCY` currency question is closed
  (#2176).** 0.12.1 landed the v2.1.224 cap removal with an honest in-place marker saying the
  concurrency variable beside it was carried forward from a 2026-07-29 read, not re-verified, and
  "tracked as its own item". That item is now closed, so the marker pointed at nothing. The row reads
  exactly as cited: "Maximum number of read-only tools and subagents that can execute in parallel
  (default: 10)". The claim is current, not drifted. The marker is replaced rather than deleted,
  because the route matters: `env-vars` truncated before the `MAX` range for a **third** time, so this
  was read from a same-day verbatim mirror of the docs
  ([`ericbuess/claude-code-docs` `docs/env-vars.md`](https://github.com/ericbuess/claude-code-docs/blob/main/docs/env-vars.md),
  synced 2026-08-10), whose freshness is corroborated by its carrying the same v2.1.224 cap removal.
  That is strong evidence one rung below a primary read, and the citation now says so instead of
  either overclaiming a primary fetch or leaving a closed question looking open. The replacement
  carries the [upstream-drift convention](https://github.com/melodic-software/claude-code-plugins/blob/0b63a6277852b3446dc098a96f567e7b0db77b12/docs/conventions/upstream-drift/README.md)'s fourth
  part, which the marker it replaces did not need and the bare stamp would have dropped: a recheck
  trigger: a release note naming tool-use concurrency, parallel tool execution, or the variable, or
  any `env-vars` fetch that reaches the `CLAUDE_CODE_MAX_*` range, which retires the mirror basis for
  a primary one.

## [0.12.1]

### Fixed

- **`sweep-all` no longer counts dispatches against a per-session cap that was removed.** Its
  budget reasoning had every Agent-tool subagent counting against both
  `CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS` (default 20, still current) and
  `CLAUDE_CODE_MAX_SUBAGENTS_PER_SESSION` (documented default 200). The second was removed in
  v2.1.220–v2.1.224 ([2026-w32](https://code.claude.com/docs/en/whats-new/2026-w32), verified
  2026-08-10) and is gone from the sub-agents page along with its variable. The concurrency limit,
  the one the paragraph calls "the hard one", is unchanged, so the dispatch conclusion stands; only
  the second constraint has since been removed. It was accurate when written (documented default
  200, v2.1.212+) and went stale under the platform, which is the failure mode a dated verification
  stamp exists to make findable.
- **The `env-vars` citation is restored, and one variable is now marked as unverified.** Re-sourcing
  the cap removal had swapped that link out, which left the paragraph's *first* claim with no
  source at all. That claim is `CLAUDE_CODE_MAX_TOOL_USE_CONCURRENCY`, documented default 10. The
  link is back alongside the new one. That variable itself could **not** be re-verified: two `env-vars`
  fetches truncated before its alphabetical range, and the sub-agents page names only the concurrency
  and depth limits. That is not evidence of removal. The same truncated fetch returned ABSENT for
  `CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS`, which is quoted verbatim elsewhere, so the claim is marked
  in place as carried forward from the 2026-07-29 read and not re-verified, with its currency tracked
  as an open item rather than left looking fresh.

## [0.12.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.11.0]

### Added

- **`wait-what`: a one-shot, user-invoked-only communication repair** (a declared
  further species beside `sweep-all`, not a corrector). Type `/discipline:wait-what`
  when the model's last message did not land. It re-pitches: it backs up as far as
  needed, adds the context the reader was missing, talks in ASD-STE100 Simplified
  Technical English (short sentences, one meaning per word, technical terms exact),
  and uses the project's ubiquitous language, read from the nearest domain glossary
  or context map per the consuming project's own convention (degrading silently when
  none exists). `disable-model-invocation: true` is required, because only the human
  can detect that a message did not land. The skill carries no
  `discipline-batch` tier, so a sweep never fires it. The body is deliberately
  small: a skill that fights unclear output fails by growing. Ported from
  mattpocock/skills v1.2 `wait-what` (see `docs/upstream/mattpocock-skills.md` for
  provenance, the naming-exception record, and the on-demand-beats-passive evidence
  behind the shape).

## [0.10.2]

### Changed

- **`script-the-deterministic-work` and `reuse-or-replace`: listing descriptions tightened
  (1,054 → 872 and 1,022 → 836 chars).** Trimmed the explanatory prose from each frontmatter
  `description` toward the shared skill-listing budget (claude-code-plugins#2022, option 2).
  Every single-quoted trigger phrase is preserved verbatim (skill-quality check 3); both
  correctors' disciplines and not-for boundaries are unchanged in the bodies.

## [0.10.1]

### Fixed

- **`do-your-research` claimed triggers its body did not support (`#1269`).** The
  description routes "fact-check that" and "make sure that's right" to this tier,
  but the discipline asked only that a claim be checked "against an authoritative
  source". No notion of source tier, independent corroboration, or recency
  appeared anywhere in the file. The bar someone reaches for most often was the
  one stated most weakly, while the real contract sat in the heavy tiers. The
  discipline now states that bar as three named dimensions: tier, independent
  corroboration, and recency. It resolves what clears each one down the same
  ladder the method doc already uses: the consuming project's declared policy
  first, then the contract `/discovery:research` states where the `discovery`
  plugin is installed, then a floor this skill owns. The floor is the plugin's
  own baseline calibrated for the inline tier rather than a copy of a heavier
  tier's numbers, so a `discipline`-only install still knows what clears the
  bar instead of resolving it from a plugin that may not be present. Two
  matching audit triggers were added: a claim resting
  on one source or on corroborators sharing an upstream pool, and a
  version/default/flag/API claim checked against a source predating the current
  release. The clean-audit eval fixture, written against the weaker bar,
  now establishes corroboration and recency so conforming to the new contract
  and returning "nothing to correct" stay the same answer.
- **The skills split on depth but never named direction.** `do-your-research` and
  `do-your-research-deep` are an inline-versus-fan-out pair, which left the
  preventive/detective axis unnamed, even though the two have different
  trigger moments and different costs when skipped. That axis is grounding a
  claim before it is asserted, versus checking claims already asserted. Both directions are now
  stated in `do-your-research`, with depth reaffirmed as the skill boundary.
  Deliberately not a split: neither tier owns one direction.
  `do-your-research-deep` is unchanged and inherits this by its existing
  "no separate copy of the discipline here" pointer.

## [0.10.0]

### Fixed

- **`sweep-all`: the fork stop-rule was inert, because nothing defined how to evaluate its guard
  (`#1621`).** The runbook said "if forks are unavailable, report that the inheriting audit
  fan-out cannot run and stop," but no part of the plugin defined how to determine that.
  A rule whose guard cannot be evaluated is inert, not merely under-specified: the path that
  actually ran was the blind one, with non-inheriting subagents fabricating ledgers from their
  system prompt, merged at step 3 and **written to the working tree** at step 4. Observed, not
  hypothetical: a real full-batch run dispatched eight forks, all eight came back with no
  inherited conversation, and only two subagents' refusal to invent a ledger stopped eight
  fabrications from being merged.

  A **preflight** now runs before the fan-out, in two stages. Stage 1 is a zero-dispatch paired
  tool-schema read, and it deliberately **never gates**: fork mode "removes the
  `run_in_background` parameter from the `Agent` tool"
  (<https://code.claude.com/docs/en/sub-agents>) while `CLAUDE_CODE_DISABLE_BACKGROUND_TASKS`
  removes it from "Bash and subagent tools" (<https://code.claude.com/docs/en/env-vars>), so
  the pair discriminates those two causes, but the docs tie removal to the env-var path only
  and say nothing about the server-side rollout, so no branch is conclusive and shipping it as
  a gate would silently downgrade a working sweep. Stage 2 is the decider: ONE proof-only canary
  fork, dispatched alone ahead of the first wave, carrying no corrector and returning no ledger.
  Folding the canary into a member's real audit would look free and is not. A fork inherits
  everything the session holds when it spawns, so a member ledger returned before wave 1 would
  sit in every later fork's context and anchor its audit, breaking the independence the dedup
  step relies on. The guard costs one extra fork, and the skill says so.
  The runbook specifies the proof question's four *properties* rather than a fixed question: the
  answer exists only in conversation history, the prompt neither contains nor paraphrases it, it
  keys on ordinary inherited material, and it cannot be guessed. The main
  thread **fails closed**: absent, ambiguous, or unverifiable proof counts as not inherited. A
  conversation too thin to supply such a detail does not lose its audit. The main thread mints
  a high-entropy value into the transcript before the canary spawns and asks for it back.

- **`sweep-all`: the degraded mode existed only in `setup`, a file a sweep never loads
  (`#1621`).** `setup` declared "where it is off, only the session-start posture digest runs"
  while `sweep-all` declared "report and stop". That left two contracts for one condition, and the
  better one sat where the sweep could not read it, so the operator got nothing at all. The
  degraded pass now lives in `sweep-all` (posture digest, the reason and the signal that
  established it, and the direct-invocation path), and `setup` points at it instead of
  restating it. This **refutes** the framing the audit was commissioned with: the brief asserted
  no degraded mode existed and proposed a three-rung fallback ladder. A degraded mode was
  already the plugin's declared position, and the ladder (audits weaker than the ones the skill
  halts to avoid) is deliberately **not** built.

- **`sweep-all`: "make NO writes" was presented as though the harness enforced it (`#1622`).**
  It cannot. A named subagent's tools can be narrowed with `tools` / `disallowedTools`; forks
  "skip both filters and receive the main conversation's exact tool pool"
  (<https://code.claude.com/docs/en/sub-agents>), so every audit fork holds Write, Edit, and
  Bash and is only *asked* not to use them, and the declared delta's safety argument rested on
  that property. The skill now says so plainly, and treats a fork that wrote as untrusted output
  to stop on rather than correct on top of. Detecting that a fork wrote is advisory here and
  tracked as its own work in `#1631`: a prose-specified before/after digest protocol drew a
  correct review finding in three consecutive rounds, which is the signal that deterministic
  sub-work belongs in a script the skill calls, this plugin's own
  `script-the-deterministic-work` position. Such a script reuses the repository's existing
  state-digest contract rather than standing up a second parallel way of digesting a working tree.

  `isolation: "worktree"` was considered as containment and **rejected**, with the reasoning
  recorded in the skill so it is not re-proposed: a git worktree is created from a commit, so
  isolated forks would not see the uncommitted work in flight, usually the very thing under
  audit, and isolation would not bound a write addressed by an absolute path, of which
  inherited history is full. It trades real audit fidelity for partial containment.

- **`sweep-all`: the wave cap imported a number calibrated for a different kind of subagent, and
  the shared budget was unmodeled (`#1623`).** "Like the `-deep` siblings" resolved to "roughly
  a dozen", which is sized for cheap fresh-context subagents and exceeds
  `CLAUDE_CODE_MAX_TOOL_USE_CONCURRENCY` (documented default 10); it also silently dropped those
  siblings' mid-run checkpointing.

  The replacement is not a smaller cap but a different default: **prefer ONE wave.** Splitting is
  what breaks the ledger independence step 3's dedup assumes: a fork inherits everything the
  session holds at spawn, so wave 2 reads wave 1's findings. The `-deep` siblings carry no
  such invariant, which is why their number never belonged here. The two documented limits are
  also distinguished, which the old text conflated: `CLAUDE_CODE_MAX_TOOL_USE_CONCURRENCY`
  (default 10) caps how many run at once, not how many you dispatch, while
  `CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS` (default 20) is the hard spawn failure, so even a
  fully-admitted set dispatches in one wave in a quiet session. Membership resolution decides
  scope and concurrency decides only timing: a relevant corrector is never dropped to fit a
  budget; the pass waits for capacity. `CLAUDE_CODE_MAX_SUBAGENTS_PER_SESSION` (default 200) is
  modeled too, and per-wave checkpointing is restored for the split fallback that needs it.

- **`sweep-all`: the retry rule never defined failure (`#1621`).** "Retry only a failed subset,
  once" did not cover the actual exposure: a fabricated ledger is not an errored dispatch.
  Failure now explicitly includes a ledger returned without verified inheritance proof.

### Changed

- **`sweep-all`: the undocumented fork-off fallback is now labeled as an observation.** The
  runbook asserted that requesting the `fork` type with fork mode off "falls back to a fresh
  general-purpose subagent" as though it were documented harness behavior. It appears on no
  current official page. It is now flagged observed-not-documented, and the preflight no longer
  depends on it. It proves inheritance positively instead of predicting the shape of its
  absence. (Asserting undocumented behavior as fact is precisely what this plugin's flagship
  corrector exists to catch.)

### Added

- **`sweep-all` evals: two entries for paths every existing eval assumed away.** They cover the
  failed-canary degrade, and the fork tool pool being verified rather than enforced.

## [0.9.0]

### Changed

- **Renamed the plugin `re-anchor` -> `discipline`; every skill moves from
  `/re-anchor:*` to `/discipline:*`.** Three defects in the old name, each verified rather
  than asserted. (1) It was a bare verb, the sole outlier among 60 sibling plugins, all of
  which are nouns or noun-phrases. (2) The `re-` prefix presumes a prior anchoring, but the
  shared method's documented conversation-start case is a *first* posture-set with nothing
  yet to re-anchor. (3) "Anchoring" is the cognitive-bias term of art, so the plugin was named
  after a bias `reason-dont-recite` exists to fight.

  `discipline` is the word the plugin already used for itself 189 times ("a drift corrector
  for research discipline"), so the name is the authors' own revealed vocabulary rather than
  a coinage. Container/member word overlap (`/discipline:sweep-all`) is routine in this
  marketplace: `/planning:plan`, `/debugging:debug`, `/visualization:visualize`,
  `/work-items:work` all ship that shape.

  Candidates rejected on evidence: `steering` (fails the conversation-start case; collides
  with Codex "mid-turn steering" and ML "activation steering"), `calibration` (implies
  adjustment against a measurable reference with quantified error, and this work is
  judgment-based, the same objection that rules out `invariants`), `salience` (accurate but
  not a word a reader reaches for first), `grounding` (slug already taken).

  **Migration, and its one manual step.** On Claude Code >= 2.1.193 the marketplace
  `renames` map is followed at session start: an enabled `re-anchor@<marketplace>`
  loads as `discipline` instead of failing `plugin-not-found`, and the old key is
  rewritten to the new one in the user, project, and local settings scopes for BOTH
  `enabledPlugins` and `pluginConfigs`, so configured `batch_exclude` / `batch_promote` /
  `batch_demote` / `research_deep_verification` values move across with no action. Two
  edges: managed and policy scopes are read-only to Claude Code and are not rewritten, and
  if `discipline@<marketplace>` already carries its own `pluginConfigs` entry the new
  id's values win and the old ones are dropped rather than merged. Below 2.1.193 nothing
  is lost. The rename simply does not migrate, and the old name reports
  `plugin-not-found`.

  What the map does NOT rewrite is any invocation stored outside settings. In a consuming
  repository's instruction files, an agent prompt, a saved workflow, or automation,
  `/re-anchor:<skill>` must become `/discipline:<skill>` and `/plugin configure re-anchor`
  must become `/plugin configure discipline` by hand.

- **Renamed `sweep-all-disciplines` -> `sweep-all`.** Removes the one genuinely awkward
  pairing the plugin rename introduced (`/discipline:sweep-all-disciplines`). This leaf
  rename has NO compatibility entry, since the `renames` map keys plugins, not skills.
  `/re-anchor:sweep-all-disciplines` becomes `/discipline:sweep-all`, and any stored
  reference to the old skill name must be updated by hand.

## [0.8.0]

### Added

- **`sweep-all-disciplines`: an explicit dedup-by-root-cause step between collect and correct
  (`#1154`).** Distinct correctors routinely surface one underlying finding as separate ledger
  entries (observed in a real full-batch run: one recall-based claim flagged independently by
  `do-your-research`, `recheck-against-upstream`, and `mind-your-maxims`), and the main thread had
  to dedup by hand. The batched pass now names step 3: group entries that share a root cause,
  carry the union of their evidence and, keyed by reporting corrector, the remedy that corrector
  asks for (a reporter→remedy mapping, so each remedy keeps its rank). Dedup collapses the
  re-analysis and re-reporting of one root cause,
  NOT the corrective work: a shared root cause can demand non-interchangeable remedies (retracting
  an unsupported claim satisfies the research reporters, but `mind-your-maxims` may still require a
  reader-facing uncertainty disclosure), so every reporter's remedy is still applied, each at its
  own rank. The merged finding is reported once with full attribution. Fork independence is
  unchanged and explicitly reaffirmed: the forks never share a ledger (that independence keeps each
  audit un-anchored), and the grouping is the single point where ledgers combine. The pass steps
  renumber 1–5 (fan out → collect → dedup → correct → report).

### Changed

- **Cost gotcha carries a real datapoint.** The "forks run at the parent model's cost" gotcha now
  records order-of-magnitude from a full-batch run: ~170K tokens per fork (inherited transcript),
  and ~1.4M for an 8-in-scope pass in two waves of four. The sweep is budgeted as a deliberate
  spend rather than a reflex.

## [0.7.0]

### Added

- **`fact-check` trigger routing** on both research correctors. `do-your-research`
  and `do-your-research-deep` now list `'fact-check'` / `'fact check this'` (and
  adjacent phrasing) in their descriptions, so the reflex phrase routes to the
  research discipline. Every prior trigger phrase is preserved.
- **`do-your-research-deep` step 1 is now a TYPED FULL INVENTORY.** It enumerates
  every claim the session rests on as a typed checklist: assumptions, asserted
  facts, concrete specifics, and load-bearing premises, not just the obviously
  load-bearing ones, so coverage is provable. The ledger reports one row per
  inventory item (no silent drops), each carrying verdict, source, **source tier**,
  **consensus count** (independent authoritative sources), and **recency** where the
  fact can go stale. Source tier and consensus resolve against the consuming
  project's own research discipline via the shared method's source-of-truth ladder;
  an internal assumption with no external referent is covered by an honest
  re-derived / needs-confirm verdict rather than a fabricated citation.
- **Configurable verification depth** for `do-your-research-deep`, the expensive
  tier by design. New `research_deep_verification` `userConfig` scalar (the plugin's
  fourth option): `tiered` (the default, resolving trivial and non-load-bearing items
  inline and fanning subagents out only over load-bearing ones) or `full` (subagent-verify
  every item). An invocation argument (`argument-hint: [tiered|full]`) overrides the
  configured default; an empty value, an unexpanded token, or an unrecognized string
  all fall back to `tiered` without erroring. Existing wave-throttle, failed-subset
  retry, and blind-subagent mechanics are unchanged.

### Changed

- **`setup` broadened from the posture-batch overlay to the whole re-anchor
  configuration surface.** It now also reports and validates
  `research_deep_verification` alongside the three `batch_*` overlay options,
  treating an unrecognized depth as a WARN that still resolves to `tiered`.

## [0.6.0]

### Added

- **`sweep-all-disciplines`**, a posture-batch runbook and the plugin's first
  **declared second species**: not a corrector (it re-anchors no discipline of
  its own) but a router that composes the correctors. It fans out a
  conversation-inheriting fork subagent per in-scope corrector for an
  audit-only pass (shared-loop steps 1–2, no writes), then applies the
  corrections once on the main thread in a fixed rank order (`use-your-skills`
  first, `tighten-your-output` last). At conversation start it instead reports
  a cheap posture digest from the listing and tier metadata, loading no
  corrector bodies. Recorded in the skill as a **declared delta** from the
  shared loop's per-corrector "correct forward now" step; member human-gates
  and the outward-artifact carve-out survive batching.
- **Colocated batch-tier metadata on every corrector.** Each corrector
  self-classifies in its own frontmatter `metadata:` block, with `re-anchor-batch`
  (`core` / `situational` / `never`) plus `re-anchor-batch-rank`, so the
  runbook resolves membership and order by globbing and reading, never from a
  hand-maintained list; changing a shipped tier is a PR to that corrector.
  `core` runs every session, `situational` is relevance-gated, and `never`
  covers the `-deep` fan-out tiers plus `scrutinize-dont-coast` (its non-fork
  fresh-context pass and stop-to-remediate gate are incompatible with the
  autonomous fork fan-out).
- **`userConfig` overlay** (`batch_exclude` / `batch_promote` /
  `batch_demote`), the plugin's first `userConfig` surface, adjusts batch
  membership without a PR.
- **`setup` skill**: a check-only `/re-anchor:setup` conforming to the setup
  contract's userConfig-only carve-out: it reports the effective batch overlay
  (treating an unexpanded `${user_config.…}` token as unset) and routes
  reconfiguration to the native `/plugin configure re-anchor` flow; it writes
  no config.

### Fixed

- README corrector table and per-skill detail now list `scrutinize-dont-coast`
  (added in 0.5.0), closing a 13-listed-versus-14-shipped drift.

## [0.5.1]

### Changed

- Fresh-eyes delegation sites now prefer a cross-vendor advisor when one is
  installed (e.g. the OpenAI Codex plugin, invoked per its own docs), with the
  fresh-context same-vendor subagent as the stated fallback, presence-gated
  per the seam-phrasing convention.

## [0.5.0]

### Changed

- Shared method doc (`context/re-anchor-audit-correct.md`) now sanctions
  **declared step deltas**: a corrector may modify a loop step when its
  discipline demands it, provided the delta and its reason are stated in that
  skill's `SKILL.md`. Undeclared divergence remains a violation; the
  Non-negotiables are never overridable.

### Added

- **`scrutinize-dont-coast`**: a corrector for adversarial self-scrutiny. It re-anchors a
  *meta* discipline rather than a single content axis: don't coast on your own
  recent output. Confidence that work is sound is not evidence that it is. The
  adversarial re-examination is delegated to a fresh-context
  (non-fork) subagent blind to the reasoning that produced the output, satisfying
  the fresh-eyes rule that a same-context self-check cannot. It makes two
  deliberate deltas to the shared re-anchor loop, both documented in the skill:
  it **stops the trajectory first** (the failure mode is over-confident forward
  momentum) and **remediates *with* the user** instead of autonomously (the
  remedy for runaway momentum can't be more unilateral momentum). An optional
  focus scopes the pass without suppressing a serious out-of-focus flaw. Negative
  routing is explicit: pre-implementation plan stress-tests go to
  `/planning:devils-advocate`, review checkpoints to `/review:quality-gate`, and
  single-axis flaws to the sibling that owns them.

## [0.4.0]

### Added

- **`use-your-skills`**: a corrector for skill-use discipline. The skill
  listing (every skill's name and description) is in context so the fitting
  skill gets invoked instead of reinvented; this re-anchors the habit of
  scanning it, maps the conversation and task to the skills that fit, and
  invokes them. Because a fresh non-fork subagent does not inherit the parent's
  listing (it discovers skills on disk via the Skill tool), the skill's
  subagent guidance is to name the relevant skills in a delegation prompt and,
  for a discipline a custom subagent should always carry, recommend its
  `skills:` frontmatter preload. Session-behavior only: description quality
  routes to `/skill-quality:check` and machine-level listing-budget overflow to
  `/claude-config:audit`. A deterministic per-prompt `UserPromptSubmit` routing
  hook is deliberately deferred (trigger: audits repeatedly show a skill
  existed but its description never surfaced it, or skills repeatedly fail to
  fire).
- **`reuse-or-replace`**: a corrector for anti-fragmentation discipline.
  When an established way of doing something already exists, new work reuses it
  or openly replaces it (migrate the uses, record the decision). It never
  silently stands up a second parallel way. The mandatory misconstrual
  guard states this is NOT straight conformity: replacing the established way
  is first-class when evidence backs an improvement or its rationale is missing,
  incumbency-only, or stale; the sin is the silent second way, not divergence.
  Divergence owes a recorded rationale proportional to blast radius (ADR/docs
  for durable, PR/commit for small); no recorded reason is the finding. Scope is
  the unlintable approach level (idioms, structure, naming shapes, error
  handling, doc formats, process); mechanical style stays with linters.
  Cross-references `reason-dont-recite` (evaluation-side) and carves itself out
  of `pick-for-the-problem` (tool/dependency selection).

### Changed

- **`script-the-deterministic-work`**: its audit now runs in both directions.
  Alongside hand-work that should have been scripted, it hunts an **existing**
  script or tool that over-reaches into judgment (a detect-then-judge flag
  consumed as the verdict, or reasoning-only work handed to a script), and
  corrects by **de-scripting**: demoting the flag back to a candidate and
  returning reasoning-only work to reasoning.
- **`do-your-research`**: description adds the `'evidence, not vibes'` trigger
  phrase; no behavior change.

## [0.3.3]

### Fixed

- `follow-our-standards` now states that its upstream shared-policy route
  **names and drafts** the standards change and routes it to the human,
  OFFERING to open the standards PR. It does not open that PR (or any
  outward artifact) without the user's explicit opt-in, mirroring the OFFER
  gate the sibling `recheck-against-upstream-deep` applies to its work-items
  routing. Closes the ambiguity in "named and routed" that, combined with
  the correct-forward mandate, an aggressive reading could take as license
  to file a standards PR unprompted.
- The shared method's `correct forward now` step gains an outward-artifact
  carve-out, and a new Non-negotiable states the plugin-wide invariant that
  no corrector files an outward artifact (PR, issue, published review
  comment) without explicit opt-in, a documented guarantee for consume-only
  consumers. In-tree correction stays ungated.
- `reason-dont-recite` notes that the standards-disagreement route it hands
  to `follow-our-standards` drafts and proposes rather than files, for
  consistency with the gate above.

## [0.3.2]

### Fixed

- `tighten-your-output` now presence-gates its `compress` and `simplify`
  routes with a documented prose/in-thread fallback, per the seam-phrasing
  convention, closing the lone unguarded cross-plugin reference that the
  sibling correctors already guard.

## [0.3.1]

### Changed

- Cross-plugin invocation tokens updated for the fleet naming-grammar wave
  (`/claude-config:audit-automation-gaps`); behavior unchanged.

## [0.3.0]

### Added

- `/re-anchor:script-the-deterministic-work`, offload-the-deterministic
  discipline: purely deterministic sub-work (counting, diffing, sorting,
  transforming, matching, sweeping, arithmetic) gets a script that runs and
  returns real output, and the model reasons only afterward over that output.
  The tier boundary re-anchors the consuming org's enforceability-tiers
  convention: deterministic (script it), detect-then-judge (script
  the detect half; the verdict stays judgment), and reasoning-only (never
  script). The in-task "script it now" application has no standards doc yet, so the
  skill flags that gap rather than inventing a rubric. Runs in both
  directions: analysis reasons over a script's output; generation emits a
  deterministic scaffold (PR body, issue, report, config boilerplate) from a
  script or native template so model output is reserved for the judgment
  slots. Distinct from a standing-automation capability: recurring checks
  route to a hook, this corrector owns the one-off, session-time script.

## [0.2.0]

### Added

- **Four state-and-selection correctors.** The plugin's scope widens from the
  work in flight to also cover the pre-existing state and choices a session
  trusts. Existing state is not evidence of its own correctness. New skills,
  all sharing the plugin-scope re-anchor / audit / correct-forward method:
  - `/re-anchor:recheck-against-upstream`: existing state (config, code,
    docs, infra) is not proof it still matches upstream. Fetches the current
    official upstream docs for the surface in play and classifies each
    divergence: gap (no recorded rationale, with deprecation and version drift
    called out here), deliberate divergence (rationale recorded, re-checked
    only for whether it still holds), or undocumented divergence (needs the
    human's call, routed to the repo's ADR/docs convention). Reports what was
    compared versus skipped; unverified conformance is not "clean".
  - `/re-anchor:recheck-against-upstream-deep`, the fan-out tier: fresh-context
    subagents compare a whole subsystem/framework/repo against upstream
    doc-by-doc, throttled in bounded waves, reporting an inline divergence
    ledger. Offers work-items routing for gap/undocumented findings when a
    work-item capability is installed (degrades to a prose offer); deliberate
    still-valid divergences stay report-only; checkpoints the partial ledger
    to a durable topic-memory slice mid-run when one exists. A sibling rather
    than a `deep` argument because the fan-out is a heavier execution tier
    (mirrors `/discovery:research-deep`).
  - `/re-anchor:pick-for-the-problem`: tool/library/framework/approach
    selection fitted to the problem, not reached for out of habit,
    availability, incumbency, or preconception. Define the problem first,
    survey the field, walk the native > authoritative > vetted-third-party
    ladder, and price every dependency's coupling (abandonment, pricing,
    license, security, exit cost) at adoption time; building what already
    exists is a finding. Routes an evaluation the decision rests on to a research
    capability rather than a verdict from memory. A deep dependency-inventory
    variant is deliberately deferred.
  - `/re-anchor:mind-your-maxims`: cooperative-communication discipline per
    Grice plus the AI-augmented transparency maxim (arXiv:2403.15115), pointed
    at rather than restated. Audits responses and agent-authored artifacts on
    Quantity (both directions), Relation, Manner, and Transparency. Truthfulness
    delegates to `do-your-research`, pure verbosity to `tighten-your-output`;
    Benevolence is a deliberate out-of-scope exclusion.

### Changed

- **Plugin scope widened** from "the work in flight" to "the work in flight
  and the pre-existing state and choices it trusts", in `plugin.json` and the
  README, with the rationale recorded as a `/re-anchor:reason-dont-recite`
  finding on that boundary. Keywords extended (`upstream`, `conformance`,
  `selection`, `dependencies`, `communication`).

## [0.1.0]

### Added

- **Initial release.** Discipline correctors sharing one re-anchor / audit /
  correct-forward method at plugin scope
  (`context/re-anchor-audit-correct.md`):
  - `/re-anchor:do-your-research`, research and no-assumptions discipline: assert
    nothing without a source, verify every concrete specific, frame the problem before
    the solution, and treat training-data recall as unverified.
  - `/re-anchor:do-your-research-deep`, the verification-fan-out tier of
    `do-your-research`: enumerates every claim the work rests on and dispatches fresh-context
    subagents to verify each against a primary source, throttled in bounded waves, then
    reports a per-claim ledger. A sibling skill rather than a `deep` argument because the
    subagent fan-out is a heavier execution tier (mirrors `/discovery:research-deep`).
  - `/re-anchor:follow-our-standards`: alignment to the consuming organization's
    engineering conventions, with relevance-routed progressive loading and respect
    for a declared managed / locally-owned seam.
  - `/re-anchor:point-dont-copy`, pointer-over-copy discipline: no copied content,
    internal-name coupling, or closed capability lists; duplication threshold of two.
    Re-anchors through the consuming org's reference-don't-duplicate and
    documentation-and-citations conventions (in-repo and external facts), degrading
    to a portable baseline.
  - `/re-anchor:reason-dont-recite`, incumbency discipline: inherited content is
    evidence of what is, never self-justifying authority; a choice supported only by
    precedent earns first-principles re-derivation. A standards disagreement it
    surfaces routes upstream via `/re-anchor:follow-our-standards`.
  - `/re-anchor:tighten-your-output`, terseness discipline: fewer words or lines
    with no loss of meaning or correctness. Code re-anchors the consuming org's
    simpler-code convention; prose terseness has no standards doc yet, so the skill
    flags that gap and routes batch work to compress (prose) and simplify (code).
- Repo-agnostic and machine-agnostic: each corrector re-anchors the discipline the
  consuming project declares in its own instruction layer, and degrades to a portable
  baseline when none is declared.
