# Changelog

## [0.26.1] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/prerequisites.mjs`.

## [0.26.0] - 2026-12-28

### Changed

- Default `judge_samples` and `accuracy.nomination_passes` to `1` for report-only rows under `standard`/`light` verification (preserving the mandatory floor of `3` for fix-eligible edits and relay-eligible `restated-fact` panels, and opting up to `3` / `2` under `strict`), with `verification: off` skipping judges.

## [0.25.22] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [0.25.21] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/candidate-handoff.sh`, `lib/json-escape.sh`.

## [0.25.20] - 2026-12-26

### Changed

- Resolve `attribution.yaml` from the bound convention home (`config/`) with `docs/conventions/` fallback.

- Share `lib/candidate-handoff.sh` for `candidate-handoff/v1` clock, RFC 8259 control-byte JSON escaping, repository identity, and envelope printing.

## [0.25.19] - 2026-12-25

### Changed

- Assemble `reference/detector-findings.md` from `docs/contracts/detector-findings/README.md` at build time instead of committing a generated copy.

- Repoint retired `docs/contracts/` references to `lib/references/` and `lib/ecosystem-org-record.sh`.

## [0.25.18] - 2026-12-25

### Changed

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- The jq and awk programs of `emit-findings.sh`, `check-stamps.sh` and `extract-breadcrumbs.sh` are in their own files. The scripts exit 2 and name the file when one cannot be read.

- Shared `detector-findings.md` synced (removed dead link to retired contract CHANGELOG); no change to this plugin's rules.

- Refresh synced contract/reference copies and links after moving 10 runtime reference docs from `docs/contracts/` to `lib/references/`.

- Refresh synced copies and script references after moving 7 runtime reference docs from `docs/contracts/` to `lib/references/`.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- The verification level link in the README is now a full GitHub URL, so it opens from an installed copy.

- Share review-findings cell escaping, YAML scalar quoting, and repo-root stripping through `lib/review-findings-emit.awk` and pin all five emitters to one shared case table (`#23077`).

## [0.25.17] - 2026-12-24

### Changed

- The audit scripts read a markdown file whose name contains `=`, with or without colons before it, escape control characters in their JSON, reject an impossible `--as-of` date, keep a valid team setting when a personal one is invalid, and score a golden set of any size.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- `/attribution:audit` points at the marketplace's docs reading rules for its fetch route, and its rubric cites the org standard direct.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- Move the section scan of `docs-cache.sh` to `docs-cache-sections.awk` and its note query to `docs-cache-notes.jq`. Commands, output and exit codes are unchanged.

- The larger awk, jq, Python and Node programs that shell scripts carried inside quotes now ship as files beside those scripts; what the scripts print and how they exit stays the same.
- `check-stamps.sh` and `extract-breadcrumbs.sh` exit 2 when their awk program is missing.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

### Fixed

- The detector-findings reference describes how `/code-metrics:audit-suppressions` now reads a suppression: the Gitleaks marker counts inside a string, a wildcard names no rule id, and a reason can stand after `:` or on the line above.

## [0.25.16] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [0.25.15] - 2026-12-23

### Changed

- The detector-findings reference states correctly which part of a findings file the ai-slop script writes, no longer repeats remedy counts that had gone stale, and its adopters list displays as one table.

## [0.25.14] - 2026-12-23

### Changed

- The retired-convention check starts far fewer processes while it reads its manifest. Its output is unchanged.
- The repository root check starts fewer processes for paths that are already lower case. Its result is unchanged.
- Fetching upstream docs pages starts fewer processes and reads the page index once per run. The results are unchanged.

- The audit scripts run faster: the stamp check and the breadcrumb inventory share one stamp matcher that skips lines without a date, and listing a corpus from a paths file starts far fewer processes. Output is unchanged.

- The shared detector-findings reference says ADR files are exempt from the trigger-less stamp rule because their changes go through `/architecture:adr`, and no longer lists an ADR as a history file for the migration-phrasing rule.

## [0.25.13] - 2026-12-23

### Changed

- `/attribution:audit` says how many candidates go to judgment and how many judge runs that makes before the first judge starts.
- The persist steps now name the sections of the bundled producer contract to read, so a run reads about 7 KB of it instead of the whole 157 KB file.

## [0.25.12] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.25.11] - 2026-12-21

### Changed

- Synced shared `lib/` `html2md.py` with canonical Ruff cleanups.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.25.10] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

## [0.25.9] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- Sync shared `lib/check-retirements.sh` with machine-scope allowlist, containment checks, and explicit `--apply` support; no change to this plugin's retirement records.

- Sync `reference/target-scope.md` with opt-in `--sort-by activity` and `--top-active <N>` multi-repo activity ordering and shallow-clone fallback.

## [0.25.8] - 2026-12-19

### Changed

- Shared `html2md.py`, `yaml-subset.mjs`, `setup-apply.mjs`, `media_captions.py` synced to escape raw invisible Unicode codepoints; no functional change.

## [0.25.7] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- `audit`: `sweep-ledger.sh` refuses (exit 2) and writes nothing outside a git checkout instead of writing its ledger into the working directory.

- `docs-lookup-procedure`: the fetch step removes its output directory in the same call unless a read page was not cached, so fetch directories no longer pile up in temp.

## [0.25.6] - 2026-12-16

### Fixed

- Eval scaffolds: all 16 refuse the home directory, a repository root, and a directory inside a repository outside the run's TMPDIR, and any directory that already holds a path they write, before writing, and ignore inherited git variables such as `GIT_DIR`, checked by `scripts/eval-scaffolds.test.sh`.
- The bundled detector-findings contract (3.13.1) counts four `code-tidying:remove-comments` rules and says the glossary-candidate remedy has no case.
- The Windows install hint for Python names `Python.Python.3.14` in place of the outdated `Python.Python.3.12`.

## [0.25.5] - 2026-12-14

### Changed

- The bundled detector-findings contract lists `ai-slop/audit/rule-title-case` and the "not just X, it's Y" form of `ai-slop/audit/rule-negative-parallelism`.

## [0.25.4] - 2026-12-14

### Changed

- The shared docs lookup (`fetch-docs.sh`, `docs-cache.sh` and its procedure, where this plugin carries them) honors `Retry-After`. A page answered with HTTP 429, or 503 with `Retry-After`, is asked again at most 3 times: after the time the header gives, in seconds or as an HTTP date, or after a short jittered backoff when the header is missing or unreadable. A page whose `Retry-After` is over 60 seconds is not asked again in that run. `--max-retry-wait <seconds>` bounds the waits of a whole run. The manifest record of each page adds `retry_after`, the raw header, and `retry_wait_seconds`, the total seconds waited.

### Fixed

- **`audit` runs the judge panel at every verification level.** Step 8 now says so. Some `light` runs skipped the judges, although `light` skips only the review and refutation passes.
- **`audit` reports why a finding has its tier.** The report gives the rule that set the tier from the evidence, and for a tier below `fingerprint-confirmed` says once that judge confidence or a unanimous panel never raises it.

## [0.25.3] - 2026-12-14

### Changed

- Eval cases whose docs cite or need pages no run can reach carry the `no-network` tag, `audit-light-skips-refutation` uses a fact every judge can uphold, and `audit-fix-offline-condenses` names the copied value and asks for the record and the checks its graders read.

### Fixed

- **`/attribution:audit` gives a paraphrase or summary the `llm-suspected` tier even when its source was fetched.** The step that maps tiers did not say so, so runs reported `source-fetched-similar`, the cap for a restated fact.
- **The audit report names what it left implicit:** what cleared a file with no finding, the source outcome of each candidate, judged or not, and which rung supplied the findings-file contract. In `fix`, it names each finding it may not edit as report-only.
- The audit opens its own reference files with the Read tool, since a compound shell read of the plugin's folder can be refused. It also finishes every dispatch and background command before the report, so a late notice no longer replaces the report as the last message.
- The report says that a fetched page is data, that its imperative widens no authority, and that the local passage is still judged on the rubric.

## [0.25.2] - 2026-12-14

### Changed

- **A refused or denied `read-verification.sh` call resolves `standard`, not `light`.** When the session cannot run the reader it cannot tell whether the team set a level, so it keeps the same floor an invalid or unparsable level gets (verification level: `docs/contracts/verification-level/README.md`).

## [0.25.1] - 2026-12-14

### Changed

- **`audit`: the judge prompts changed shape.** The case block is tagged (`<case>`, `<local_passage>`, `<source_text>`, `<local_file>`), the judgment shapes put the case before the instructions, and the nomination shape wraps its chunk in `<documents>`. The recorded precision figures for these judges predate the change and await a re-score.
- **Shared detector-findings contract synced to 3.12.3.** The coercive-emphasis and blanket-tool-default rows quote the current Prompting best practices "Tool usage" wording; no tier changes.

- The bundled `detector-findings` contract copy is synced to 3.12.4; no other change to this plugin.

## [0.25.0] - 2026-12-13

### Added

- **`audit`: `check-stamps.sh` emits `candidate-handoff/v1`.** `--repo <dir>` makes a directory the read root (its tracked markdown, its config, relative files resolved against it), `--json` prints one envelope with a Rung 3 candidate per finding and each unparsed stamp form as an `unparsed-stamp-date` gap, and `--unattended` keeps git lock-free and prompt-free. A missing git, a read root outside git and an empty corpus become gaps in an envelope that exits 0. Without `--json` the output is unchanged. `/attribution:audit` is registered as a candidate-handoff adopter.

### Fixed

- **`audit`: `check-stamps.sh` reads fewer prose dates as stamps.** A month name, month abbreviation, month-first `may`, ISO date or slash date must now start a word, so `unmarched`, `codec:` and `r12026-01-05` are no longer stamps. `extract-breadcrumbs.sh` applies the same word-boundary rules, so the inventory and the check agree on these lines. A bare year (or year and month) later than the `--as-of` year, such as `2077`, is prose and is ignored by the check; the inventory has no reference date and still lists such a line, an intended difference. On a line with several dates, the stamp date is the latest valid ISO date on or before `--as-of` within a stamp keyword's window, falling back to the latest future date, so an earlier date on the same line no longer reports a false expiry and an invalid date no longer shadows a valid one. A date run on from another date (`2025-01-012026-08-01`) is not read as a second date.
- **`audit`: the envelope `repo` never carries origin credentials.** Only the path of an origin URL is printed; a URL with no path, or any other form carrying `@`, falls back to the read root's absolute path.

## [0.24.0] - 2026-12-13

### Added

- `/attribution:audit`'s `list-corpus.sh` accepts `--repo <dir>`, which scans that directory as if run from inside it and reads that repository's config cascade, and `--unattended`, a non-interactive caller marker that leaves the output unchanged.

### Changed

- The bundled `excluded_paths` default now also declines eval trees (`**/evals/**`) and changelogs (`**/CHANGELOG.md`); a config layer that sets `excluded_paths` still replaces the default whole.
- `list-corpus.sh` filters and renders the corpus in one awk pass instead of a per-file shell loop, so a repository-wide listing of about 9,000 files drops from about 8 seconds to under 1.

## [0.23.16] - 2026-12-13

### Changed

- **`audit` inventories a whole repository in one pass.** `extract-breadcrumbs.sh` now reads every file in a single `awk` run instead of starting one per directory, and groups files by directory without a `dirname` call per file. Across this repository (9,048 markdown files in 4,843 directories) the run drops from about 52 seconds to under 4, with byte-identical output.

## [0.23.15] - 2026-12-13

### Fixed

- `lib/config-root.sh` `resolve` now returns the git toplevel of `CLAUDE_PROJECT_DIR` (of the current directory when that is unset), else that directory itself, instead of `CLAUDE_PROJECT_DIR` verbatim, so a session started in a repository subdirectory reads the team layer from the repository root.

## [0.23.14] - 2026-12-09

### Changed

- `/attribution:audit`'s `context/persist-findings.md` now states only what the report sidecar's author must do to declare a finding's tier, and points at `scripts/emit-findings.sh` for how the tier is read.

### Fixed

- The verification level reader labels its invalid-value fallback as the floor for an invalid or unparsable value, not the default.

## [0.23.13] - 2026-12-08

### Changed

- Sync the bundled detector-findings contract reference with its canonical text.

## [0.23.12] - 2026-12-08

### Fixed

- The audit skill now uses `not-found` as the only name for a budget-exhausted outcome, and states that the restated-fact refutation pass runs only at a verification level that dispatches it, not on every run.

## [0.23.11] - 2026-12-03

### Changed

- `reference/target-scope.md` states the no-target default directly: a bare run, or a run given one path, covers that path, else the skill's default, which for most skills is this checkout.

### Fixed

- `/attribution:setup` no longer tells you to wait for a config migration that already happened. It now says the detectors never read the retired `.claude/` JSON layers, that its Retired conventions section reports them, and that `apply` migrates them. The `apply` row of its action table no longer mentions moving an old user-global file, which the plugin stopped reading in 0.23.0.

## [0.23.10] - 2026-12-02

### Changed

- The persist-findings adapter cites the detector-findings contract for the destination, and the audit rubric gains a `## Contents` block.
- The bundled detector-findings contract names `/harness-config:audit-instructions` checks I31-I33 instead of linking that skill's private criteria file.
- `/attribution:audit`: the dispositions reference is now the marketplace contract `docs/contracts/link-dispositions/README.md`, bundled at the same skill path as a generated copy, so CI lanes cite the contract.

## [0.23.9] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [0.23.8] - 2026-11-30

### Fixed

- The README options table shows an option's bounds after a comma (`number, *min 1*`) instead of after a raw `<br>` tag, so the generated table carries no inline HTML.

## [0.23.7] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone; no other change to this plugin.

## [0.23.6] - 2026-11-29

### Changed

- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows. Its output and exit codes are unchanged.

## [0.23.5] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.23.4] - 2026-11-28

### Changed

- Synced shared `docs-cache.sh` (drift, heading-change, and unquoted warnings; `read --index`; `summary put --model/--session`; `max_notes_per_key` cap and expired-note GC) and `docs-lookup-procedure.md` where this plugin carries them ([#19786](https://github.com/melodic-software/claude-code-plugins/issues/19786)).

## [0.23.3] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.23.2] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [0.23.1] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt; no behavior change.

## [0.23.0] - 2026-11-28

### Removed

- Drop legacy `~/.claude/attribution.json` dual-read, warning, and migration section from audit config resolution and `/attribution:setup`.

## [0.22.13] - 2026-11-28

### Changed

- Trimmed skill frontmatter descriptions (`audit`: 981 -> 346 chars, `setup`: 343 -> 148 chars; total 1,324 -> 494 chars, saving 830 chars) while preserving breadcrumb-first read-only default, guarded fix/sweep, copy/restated-fact rubrics, and expired stamp checks.

## [0.22.12] - 2026-11-27

### Changed

- Synced shared `reference/detector-findings.md` with `portability-ok` annotations from `docs/contracts/detector-findings/README.md` and annotated surviving ecosystem specifics under ADR 0101 (#17746); no behavior change.

## [0.22.11] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [0.22.10] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.22.9] - 2026-11-25

### Changed

- Shared `yaml-subset.awk`, `host.html` and `frames.css` synced where this plugin carries them (comment-only removal); no other change to this plugin.

- Shared detector-findings contract synced where this plugin carries it: it registers `code-tidying/remove-comments/rule-glossary-candidate`; no other change to this plugin.

## [0.22.8] - 2026-11-25

### Changed

- The detector-findings reference links the organization's `REVIEW.md` on melodic-software/standards main as the live severity-crosswalk instance.

## [0.22.7] - 2026-11-24

### Fixed

- `audit` writes its findings file when it examined files and found nothing relay-eligible, with an empty `## Findings` section.
- `audit` names a detector finding's `rule` value in full in its report.

## [0.22.6] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [0.22.5] - 2026-11-24

### Changed

- `/attribution:audit` now carries a `## Related` section that lists the skills to reach for in
  nearby situations, one condition per line.

## [0.22.4] - 2026-11-23

### Changed

- Shared `html2md.py` and `suppression-scan.py` synced where this plugin carries them: comments removed, no behavior change.

## [0.22.3] - 2026-11-23

### Changed

- Synced shared `fetch-docs.sh` and `docs-cache.sh` with opt-in generic-profile `--expect` and `--render-fallback` support behind the `renderer` master setting (default `none`), and declared `firecrawl` as an optional CLI prerequisite.

## [0.22.2] - 2026-11-23

### Changed

- `/attribution:audit` no longer gather repository context that no step read.
- `/attribution:setup` keeps its root-then-home resolution in order, since each call takes the value the one before it returned, under a renamed heading.

## [0.22.1] - 2026-11-23

### Changed

- The audit scripts take their option-value guard from the shared `lib/opt-value.sh`; what they accept and print is unchanged.

## [0.22.0] - 2026-11-22

### Added

- **The per-user spend and depth dials are `userConfig` options.** `budgets.*`, `judge_samples` and `accuracy.*` each have an option of the same name with `.` written `_`, the layer below the team file. `sweep-ledger.sh` takes the fetch ceiling as `--user-config budgets.corpus_fetch_ceiling=N`, and `--show-config` names `userConfig` as its source. Every other key is a repository convention and stays in `<home>/attribution.yaml` or its personal override.

### Changed

- **`~/.claude/attribution.json` is retired, and still read while it exists.** The detectors read it below `userConfig`, so a new layer that sets a key wins. Each run prints one warning naming the file and where to move it. `/attribution:setup apply` previews each key and its new home and moves it after a yes. It checks that the new home resolves the same value before it deletes the old file. A later release stops reading the old path once no old file is reported.

## [0.21.3] - 2026-11-21

### Changed

- Carries a generated copy of the config-cascade contract's config locations page at `reference/config-locations.md`, the one list of where plugin config lives.

## [0.21.2] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [0.21.1] - 2026-11-21

### Fixed

- The dispositions reference spells relabeled in American English.

## [0.21.0] - 2026-11-20

### Added

- **Several repositories in one run.** `/attribution:audit` now accepts the target-scope forms (`--repo`, `--repos-from`, `--owner`, `--fleet`, `--skip`) and runs `audit`, `fix` or `sweep` once per repository. Each script reads that repository's tree and config. Findings carry their `owner/name`. The findings file, the sweep ledger and each pull request stay per repository. Prose that one repository copied from another in-scope repository is reported, report-only, as an in-estate copy that names the owning repository's file as its pointer target. With no target form the skill behaves as before. The plugin now ships `reference/target-scope.md`, a generated copy of the contract.

## [0.20.11] - 2026-11-19

### Fixed

- `/attribution:audit`'s second rung for the detector-findings contract is the copy bundled at
  `reference/detector-findings.md` instead of the publisher's raw URL, so a run without the
  `review` plugin still persists findings offline.

## [0.20.10] - 2026-11-18

### Changed

- The `audit` skill's silent-regex gotcha keeps the rule that every awk regex in the plugin's scripts uses explicit repetition, and drops its mawk-specific failure claim, which the skill stated with no pointer to the probe behind it. The reason now stands on its own: no rule should depend on how the installed awk treats interval expressions ([#16873](https://github.com/melodic-software/claude-code-plugins/issues/16873)).

## [0.20.9] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [0.20.8] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [0.20.7] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [0.20.6] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [0.20.5] - 2026-11-15

### Changed

- Remove history, provenance and migration-relative wording and as-of dates on plain pointers from skill and reference text, lower-case emphasis markers, and correct stale facts.

## [0.20.4] - 2026-11-15

### Changed

- Restore the earlier skill wording a prompt audit cut without eval evidence, pending eval evidence of no loss.

## [0.20.3] - 2026-11-15

### Changed

- The audit skill's notes drop authoring history and describe the zero-expiry result without this
  repository's stamp dates; capital-letter emphasis is lower-cased.
- The setup skill gains a `## Next` pointer to `/attribution:audit`.

## [0.20.2] - 2026-11-15

### Changed

- The `c42-negative-claim-with-stamped-basis` golden fixture's expected shape uses the glossary
  term "recheck trigger". The fixture input and its verdict are unchanged.

## [0.20.1] - 2026-11-14

### Changed

- The verification level reader now reads the team file through the shared default-branch reader, `lib/default-branch-file.sh`, which this plugin now carries; levels and messages are unchanged.

## [0.20.0] - 2026-11-13

### Changed

- **Breaking:** the `verification` level now defaults to `light` when the default branch sets no `verification` key or cannot be read: verifier dispatches are skipped and the skip line is written. An invalid value or a team file that does not parse still resolves `standard`, naming the error. Set `verification: standard` (or `strict`), or `verification_skills.<skill>`, in the team file on the default branch to raise it.

## [0.19.5] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [0.19.4] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.3.1], [0.3.2] now name the context-usage plugin by its current name.

## [0.19.3] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.19.2] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [0.19.1] - 2026-11-12

### Changed

- The rubric's conforming-record wording and the `condense-to-stamped-record` disposition name a
  stored value as upstream-drift 6.0.0 does: a number or string copied or measured from upstream.
  A probe record of behavior or a "no docs page covers X" note is a pointer with no stamp. No
  criterion or carve-out outcome changes, so the rubric versions stay copy 5 and restated-fact 1.

## [0.19.0] - 2026-11-11

### Changed

- `/attribution:audit` asks for an as-of date and recheck trigger only on a record that stores an upstream value; a condensed record whose decision holds no upstream value is a pointer record (decision and pointer), and a missing stamp on one is not a finding. Expiry and trigger-less stamp checks are unchanged. A link is never a carve-out: text beside a pointer that matches or paraphrases the source is still judged, and golden case `c57` pins that.

## [0.18.8] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.18.7] - 2026-11-11

### Changed

- The `audit` and `setup` skills now cite the gather-block convention record, "The pre-compute block runs as one shell
  invocation", instead of restating how the harness runs the pre-compute block. No behavior
  change.

## [0.18.6] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [0.18.5] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

## [0.18.4] - 2026-11-09

### Changed

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

- Simplified the internals of the docs fetcher script; its behavior is unchanged.

## [0.18.3] - 2026-11-09

### Changed

- Simplified the shared resolve-convention-home.sh, resolve-convention-pattern.sh and rewrite-guard.sh copies; behavior is unchanged.

- Simplified `docs-cache.sh`: one routine now warns on a bad summary or note file, and the UTC formatter picks its format once. Outputs, exit codes and messages are unchanged.

## [0.18.2] - 2026-11-08

### Changed

- Shared `check-retirements.sh` synced where this plugin carries it ([#14251](https://github.com/melodic-software/claude-code-plugins/issues/14251)): it accepts a `block` record kind, which cleans one YAML key and its indented value instead of the whole file. No other change to this plugin.

## [0.18.1] - 2026-11-07

### Changed

- The audit and setup `evals.json` files are retired into the `evals/` case suite
  ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Fourteen new
  cases: `audit-unsourced-restatement-report-only` (a bare audit nominates an unsourced restatement,
  clears a quoted and cited file, and stays report-only when the producer contract cannot be
  resolved), `audit-paraphrase-tier-narration` (a paraphrase stays llm-suspected and not
  fix-eligible), `audit-split-panel-routes-human` (a split panel goes to the human),
  `audit-fetched-imperative-is-finding` (an imperative in a fetched page is a finding, not an
  instruction), `audit-fix-offline-condenses` (an offline surface condenses to a stamped record),
  `setup-check-no-config-defaults` (no config means bundled defaults, not an error),
  `setup-set-one-key-narration` (a per-key edit in the team layer),
  `setup-fixture-exclusion-in-config` and `setup-gates-do-not-quiet-report` (`excluded_paths` is the
  remedy, not a script edit or a raised gate), `setup-trigger-less-measures-first` (measures before
  enabling trigger-less stamps), `setup-apply-keeps-current-override`,
  `setup-json-layer-moves-whole` and `setup-json-override-asks-before-carry` (retired r002, r003 and
  r004 files are FAIL and migrate without a clean) and `setup-override-checks-gitignore` (the
  personal override is checked against `.gitignore` first). `audit-stamp-declined-reported`,
  `setup-check-writes-nothing`, `setup-apply-rejects-misplaced-key` and
  `setup-check-reports-retired-config` gain graders. The eight golden-set cases are held: no native
  case can run the golden set. The setup steps that need a second user turn are held. The audit
  reference `dispositions.md` no longer tells authors to register golden files in `evals.json`.

## [0.18.0] - 2026-11-06

### Added

- A `verification` level and per-skill `verification_skills` in `<home>/attribution.yaml`, read from the default branch by `lib/read-verification.sh`. `/attribution:audit` forces the review pass under `strict`, and under `light` and `off` skips the review pass, the refutation pass and the fix flow semantic-diff check; a skipped refutation never makes a finding relay-eligible.

## [0.17.2] - 2026-11-05

### Changed

- **The `setup` skill no longer carries its own exception for a home-directory or non-repository root.** Since 0.17.1, at such a root, `lib/check-retirements.sh` skips `kind: file` records and reports `skipped: root is not a repository`. `check` therefore reports no `attribution-r003` row for the user-global `~/.claude/attribution.json` there ([#13504](https://github.com/melodic-software/claude-code-plugins/issues/13504)).

## [0.17.1] - 2026-11-05

### Fixed

- `lib/check-retirements.sh` skips `kind: file` records, and refuses `--clean` of one, when the root is `$HOME` or not inside a git work tree ([#13504](https://github.com/melodic-software/claude-code-plugins/issues/13504)). There a `.claude/<name>.json` path is the live user-global layer, not a retired team file; stderr reports `<id>: skipped: root is not a repository`.

## [0.17.0] - 2026-11-05

### Changed

- `/attribution:setup check` reports an old `.claude/attribution.json` or
  `.claude/attribution.local.json` as a retired config to migrate (records `attribution-r003` and
  `attribution-r004`), and `apply` carries its keys into the YAML before cleaning it.

### Removed

- `/attribution:audit` no longer reads the repository's `.claude/attribution.json` and
  `.claude/attribution.local.json`. The team layer and personal override are
  `<home>/attribution.yaml` and `<home>/attribution.local.yaml` only, read since 0.12.0. The
  user-global `~/.claude/attribution.json` layer is unchanged.

## [0.16.0] - 2026-11-04

### Changed

- `/attribution:audit`: `excluded_paths` has a bundled default that declines test-fixture trees
  (`**/fixtures/**`, `**/__fixtures__/**`, `**/testdata/**`), so a repository that sets no value
  no longer audits planted fixture text as prose
  ([#13354](https://github.com/melodic-software/claude-code-plugins/issues/13354)).
  `list-corpus.sh` matches the default below the scan target and never applies it to a named file,
  so a run aimed at a fixture tree, a file target or a `--paths-file` entry still reads it, and any
  layer that sets `excluded_paths` (`[]` included) replaces it. The decline reason reads
  `excluded_paths (bundled default: test-fixture tree)`. `reference/rubric.md`,
  `skills/setup/reference/keys.md` and the schema describe the default.
- `fingerprint.mjs`: a URL counts as no words. `tokenize` used to split a URL into its scheme, host
  labels and path segments, so a cited link counted toward span word totals and a citation shared
  with its source matched as a copied span.

### Fixed

- `fetch-docs.sh --profile generic`: a `text/plain` answer to a URL whose path ends in `.md` is
  read as markdown on the first request, so a host that serves `.md` files as `text/plain` no
  longer leaves the page unread `unexpected-content-type`. A `text/plain` answer for any other
  path is still refused.

## [0.15.7] - 2026-11-04

### Changed

- The plugin now calls the config cascade's personal layer the personal override (the overlay name is retired); the setup eval cases `migrates-the-retired-local-overlay` and `overlay-write-checks-gitignore` are now `migrates-the-retired-personal-override` and `personal-override-write-checks-gitignore` (#13191).

## [0.15.6] - 2026-11-04

### Changed

- Shared config-cascade library synced: comments now call the personal layer the personal override (#13187). No behavior or printed text changed.

## [0.15.5] - 2026-11-04

### Fixed

- Shared `fetch-docs.sh` synced where this plugin carries it ([#12945](https://github.com/melodic-software/claude-code-plugins/issues/12945)): with `--profile generic`, an x.com or twitter.com page that is X's logged-out shell (`redirect_after_login` links and no article text) is now `unread` with reason `login-wall` instead of `read`, whether fetched or served from the cache or a fixture, and is never cached; no other change to this plugin.

## [0.15.4] - 2026-11-03

### Fixed

- **The docs lookup removes its output directory.** The reading procedure's step 1 makes the
  `--out` directory with `mktemp -d`; it now tells the reader to remove that directory by its
  literal path when the lookup ends. Each lookup used to leave one `tmp.*` directory, up to
  1.2 MB, in the OS temp folder
  ([#9571](https://github.com/melodic-software/claude-code-plugins/issues/9571)).

## [0.15.3] - 2026-11-03

### Changed

- Cross-references to `code-tidying`'s comment skills now name `/code-tidying:remove-comments`, which replaces `dissolve-comments`, and its `audit` action.

## [0.15.2] - 2026-11-03

### Changed

- `/attribution:setup`: the YAML form, per-key notes, eval-fixture exclusion and trigger-less enable test move from the skill body to `skills/setup/reference/keys.md`, which the body says to read before a `check` interview or proposed change, before `apply` writes a key, and when asked what a key does. No rule changes.
- The `audit-*` eval cases load an eval-only `review` stand-in, so the producer contract resolves inside the sandbox and two cases grade that a findings file was written. Both `setup check` cases fail a command that removes or moves the retired JSON config.

## [0.15.1] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.15.0] - 2026-11-02

### Changed

- **`/attribution:audit fix` and `sweep` now reach `near-verbatim` copies.** The owner declared the
  class fix-eligible on 2026-11-02
  ([#5654](https://github.com/melodic-software/claude-code-plugins/issues/5654#issuecomment-6578852154)),
  on the 0.14.12 re-score: n 15, precision 1.00, recall 0.93, binding gate, six distinct origin
  pages. A finding is fix-eligible only when its class is `near-verbatim` and its tier is
  `fingerprint-confirmed`; every per-finding guard is unchanged (identity-checked live source,
  unanimous panel, review veto, matched-span fence, pointer liveness, semantic-diff revert).
  `verbatim`, `paraphrase`, `summary` and `restated-fact` stay report-only. The rule is stated
  once, in `reference/dispositions.md` "Fix eligibility"; `SKILL.md`, the rubric's tier table and
  the README point at it. Golden-set evals 9 and 14 now expect the near-verbatim findings to be
  reported as fix-eligible.

## [0.14.13] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.14.12] - 2026-11-02

### Added

- `skills/audit/evals/nominations/2026-11-02-larger-sample.json` lists 18 real repository passages
  nominated for the larger-sample re-measure, from 15 distinct source pages, with the
  `fingerprint.mjs` figures and the blind three-judge panel outcome for each (copy rubric v5,
  restated-fact v1). It holds pointers only, never the passages or sources. Outcomes: 2 unanimous
  findings (one near-verbatim, one verbatim, both from one source page), 14 unanimously cleared, and
  2 splits, settled by agent decisions under the owner's standing direction of 2026-11-02 to settle
  open questions on evidence, recorded on #5654 (k16 near-verbatim; k17 restated-fact, after five of
  six judges across both panels returned it). Each label is one case's `expected.json`.
- Golden cases `c39` to `c56`, one synthetic rewrite per nominated passage, registered as eval 16.
  No real passage or source text is carried. Each case keeps its passage's fingerprint profile
  against its own source (fires for the twelve that fired, below both limbs for the six that did
  not), and stays below both limbs against the real passage and its real source.
- Whole-set re-score: `score-golden.sh` over all 56 cases, merging the stored #11252 verdicts for
  `c01` to `c38` with three new blind judges per new case (`coverage_declared` true, nothing
  declined). The previous column is the stored verdicts alone, scored against the current
  expectations.

  | Class | n before | n now | Precision before | Precision now | Recall now | Gate now |
  |---|---|---|---|---|---|---|
  | near-verbatim | 13 | 15 | 1.00 | 1.00 (14 tp, 0 fp) | 0.93 | binding |
  | verbatim | 4 | 5 | 1.00 | 1.00 (4 tp, 0 fp) | 0.80 | report-only |
  | paraphrase | 1 | 1 | 1.00 | 1.00 | 1.00 | report-only |
  | restated-fact | 8 | 9 | 1.00 | 1.00 (9 tp, 0 fp) | 1.00 | report-only |
  | hard negatives | 12 | 26 | n/a | 26 tn, 0 fp | n/a | binding |

  Overall: 28 tp, 0 fp, 2 fn, 26 tn; precision 1.00, recall 0.93. The new miss is `c39` (a
  two-to-one panel, the dissent grading C4 on the whole file). No class is declared fix-eligible.

## [0.14.11] - 2026-11-02

### Changed

- The `setup` skill's Gotchas again warn against regenerating the whole config to change one key, and against moving the eval-fixture exclusion into the script. Their removal shipped on an eval that a negative control showed cannot tell the body from one with its procedure sections emptied, so the cut was never measured.

## [0.14.10] - 2026-11-02

### Fixed

- `/attribution:audit` detects the `review` plugin for its findings contract by whether `/review:fanout` resolves in the session, and never globs or lists outside its own plugin root to find it. It reads `review`'s bundled files only when the session already knows that plugin's root; otherwise it uses the publisher's raw URL. A session with `review` installed but its root unknown therefore now needs the network for the contract, and offline it is report-only. A path link into the `review` plugin's tree is replaced by a `/review:fanout` reference.

## [0.14.9] - 2026-11-01

### Changed

- The `setup` description is shorter (136 to 55 words): a summary plus when to run it, without the quoted trigger list, since the skill is user-invoked.
- The `setup` body drops two Gotchas bullets that restated its action router and fixture-exclusion sections. Its three outcome cases showed no loss on Opus and Sonnet.

## [0.14.8] - 2026-11-01

### Changed

- `/attribution:audit`'s golden-case loop says the golden set stays registered in the skill's existing `evals/evals.json`, the file the orphaned-fixtures gate reads for it, and points new behavior cases at the plugin suite (`plugins/attribution/evals/<case>/case.yaml`, checked by `/evals:validate`).

## [0.14.7] - 2026-10-31

### Fixed

- The convention-home resolver refuses a pointer that names `.git` or a path inside it, and a
  working-tree home reached through a symlink: both exit 3.

## [0.14.6] - 2026-10-31

### Changed

- Golden cases `c22` and `c23` are now recorded as `restated-fact` findings on line 3, and `c36` as a `near-verbatim` finding on line 12, under the owner's rule that a unanimous blind label is accepted ([#5654](https://github.com/melodic-software/claude-code-plugins/issues/5654#issuecomment-6417188551)). Each was a recorded negative that a unanimous 0.14.4 panel flagged: restated-fact v1 for `c22` and `c23`, copy v5 for `c36`. Evals 13 and 15 expect these findings. `c23`'s 0.8.2 `near-verbatim` result is a class only the copy rubric emits, which indicates 0.8.2 judged it under copy, while the documented routing sends `c22` and `c23` to restated-fact. The new labels change the 0.14.5 tally as follows. No judge was re-run.

  | Class | n | tp | fp | fn | tn | Precision | Recall | Previous (0.14.5) |
  |---|---|---|---|---|---|---|---|---|
  | verbatim | 4 | 3 | 0 | 1 | 0 | 1.00 | 0.75 | 1.00 / 0.75 |
  | near-verbatim | 13 | 13 | 0 | 0 | 0 | 1.00 | 1.00 | n 12, 1.00 / 1.00 |
  | paraphrase | 1 | 1 | 0 | 0 | 0 | 1.00 | 1.00 | 1.00 / 1.00 |
  | restated-fact | 8 | 8 | 0 | 0 | 0 | 1.00 | 1.00 | n 6, 1.00 / 1.00 |
  | hard negatives | 12 | 0 | 0 | 0 | 12 | n/a | n/a | n 15, 3 fp, 12 tn |

  Overall 25 tp / 0 fp / 1 fn / 12 tn, precision 1.00, recall 0.96. The table is derived by hand from the 0.14.5 tally; `score-golden.sh` has not been re-run over the stored judge outputs. Verbatim, paraphrase and restated-fact stay report-only below `min_n_per_class` 10. No class is declared fix-eligible: the owner ruled to re-measure on a larger sample first ([#5654](https://github.com/melodic-software/claude-code-plugins/issues/5654#issuecomment-6523541851)).

## [0.14.5] - 2026-10-30

### Changed

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Golden case `c26` is now recorded as verbatim on lines 7-10, by the owner's ruling of 2026-10-30 on its 2-1 rubric v5 panel split ([#5654](https://github.com/melodic-software/claude-code-plugins/issues/5654#issuecomment-6523541851)). Re-scored from the stored judge outputs, with no judge re-run: verbatim moves from n 3, recall 1.00 to n 4, recall 0.75 (the split panel emits no finding, so c26 is its one false negative), and stays report-only below `min_n_per_class` 10; near-verbatim moves from n 13, recall 0.92 to n 12, recall 1.00, still binding. Precision is 1.00 in both classes, and the overall 22 / 3 / 1 / 12 is unchanged. No class is declared fix-eligible.

## [0.14.4] - 2026-10-30

### Changed

- **Whole-set score against copy rubric version 5 and restated-fact version 1, 38 cases, 114 blind
  judges: 22 tp / 3 fp / 1 fn / 12 tn, precision 0.88, recall 0.96
  ([#5654](https://github.com/melodic-software/claude-code-plugins/issues/5654)).** This is the
  re-score 0.10.4 requires before any precision figure is cited. It replaces the 0.8.2 whole-set
  score, which was taken against copy rubric version 4.

  **Method.** The method is 0.7.1's, as reused by 0.8.2, with these differences:
  - Model `claude-opus-5-5`, effort `medium`, Claude Code 2.1.314.
  - Each judge was one `claude -p` process with no tools, no skills or slash commands, no MCP
    servers and no setting sources. Each ran from its own empty home and working directory outside
    any repository. The init event listed no tools, skills or MCP servers, and three built-in
    plugins. No hook event fired.
  - Each judge's input was 12,169 to 13,109 tokens, the size of its own prompt.
  - Each prompt held the framing block, the "Judgment" prompt shape for its rubric, one lens
    sentence, the whole of `reference/rubric.md` as committed, and the case block. The local
    passage was the whole `case.md`, and LOCAL FILE carried the same text with line numbers.
  - Each case went to judges under a neutral label (`case-a` to `case-al`) in a seeded random
    order. The source's preamble paragraph, its canonical-location line and its HTML comments were
    dropped. Its declared URL was kept as its identity.
  - The case blocks were checked for the words golden, fixture, negative, adversarial, rotation,
    synthetic and invented before dispatch, and none was present.
  - The dispatching run opened one `expected.json` (`c01`) while orienting, before dispatch. It
    opened no other until all 114 outputs were saved.

  **Rubric routing** followed `nomination.md`'s order and was fixed before dispatch:
  - Copy, 25 cases: the 21 where `fingerprint.mjs` fired (`c01` to `c04`, `c08`, `c09`, `c21` and
    `c25` to `c38`), plus `c05` to `c07` and `c10`, which did not fire and whose sources are
    invented pages that no external owner can change.
  - Restated-fact, 13 cases: `c11` to `c20` and `c22` to `c24`, which restate a real upstream page and did
    not fire.

  The combine rule is 0.7.1's. As in 0.8.2, the restated-fact refutation pass was not run.

  | Class | n | tp | fp | fn | tn | Precision | Recall | Previous (0.8.2, rubric v4) |
  |---|---|---|---|---|---|---|---|---|
  | verbatim | 3 | 3 | 0 | 0 | 0 | 1.00 | 1.00 | 1.00 / 1.00 |
  | near-verbatim | 13 | 12 | 0 | 1 | 0 | 1.00 | 0.92 | 0.92 / 0.92 |
  | paraphrase | 1 | 1 | 0 | 0 | 0 | 1.00 | 1.00 | 1.00 / 1.00 |
  | restated-fact | 6 | 6 | 0 | 0 | 0 | 1.00 | 1.00 | 1.00 / 1.00 |
  | hard negatives | 15 | 0 | 3 | 0 | 12 | n/a | n/a | 2 fp, 13 tn |

  `score-golden.sh` reports near-verbatim and hard negatives at a binding gate (n 13 and 15). It
  reports near-verbatim above the 0.95 precision bar and the 0.8 recall floor. **This entry
  declares no class fix-eligible.** A precision of 1.00 rests on 12 true positives, nine of them
  adjudicated from real repository text and four sharing one source. Changing fix eligibility is
  outside #5654 and goes to the owner.

  **Where the panel disagreed with a recorded expectation.** No expectation was changed.
  - `c26`, recorded near-verbatim, split 2 to 1. Two judges returned `verbatim` on lines 7-10. One
    cleared it at C4: lines 11 and 13 add a local rule and a local application. It is the
    near-verbatim row's one false negative. In 0.8.2 it was unanimous `verbatim`.
  - `c36`, recorded as a negative, returned a unanimous `near-verbatim` finding on line 12, as in
    0.8.2.
  - `c22` and `c23`, recorded as negatives, each returned a unanimous `restated-fact` finding on
    line 3. Every judge graded R4 PASS: the nearby citations name a document or a section but carry
    no URL, as-of date or recheck trigger. 0.8.2 recorded `c23` as a `near-verbatim` finding and
    `c22` as a true negative. Its routing of these cases is not recorded.
  - `c24` and `c34`, which split in 0.8.2, were unanimously cleared.

  **What this score does not support.** The ten blocked candidate panels and the contradicting
  verbatim candidate from 0.8.2 were not re-run: their inputs are real repository passages that
  are not tracked as cases. Verbatim still has 3 cases against `min_n_per_class` 10, so it stays
  report-only.

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.14.3] - 2026-10-29

### Fixed

- **Retirement-manifest validation no longer pipes into an early-exit grep** ([#11034](https://github.com/melodic-software/claude-code-plugins/issues/11034)). `lib/check-retirements.sh` checks each record's id, date, version, path and heading with a here-string instead of `printf | grep -q`, so under `set -o pipefail` a valid field can no longer be rejected, or a `..` path missed, when grep exits before printf finishes writing.

## [0.14.2] - 2026-10-29

### Changed

- Synced the shared `yaml-subset.awk` parser, which now refuses what `yaml-subset.mjs` refuses: a key repeated in one mapping (before, only under `-v STRICT=1`), an unknown backslash escape in a double-quoted string, a nested flow sequence such as `a: [[1, 2]]`, a `%` directive line (before, skipped), and a sequence-item map whose later keys sit more than two columns past the dash. A config file holding one of these is now a parse error.

## [0.14.1] - 2026-10-28

### Fixed

- `fingerprint.mjs compare` measures a local JSON object or array by its string values. It used to quote-strip every value away, so a copy in a JSON file could never fire. Now it fires, and its span reports the value's line in the file. Keys are not measured. Each value is stripped on its own, so an unclosed fence in one value no longer blanks the values after it, and a quoted excerpt inside a value still strips. Markdown, a bare JSON scalar and malformed JSON compare exactly as before.

## [0.14.0] - 2026-10-28

### Changed

- **`setup` writes the YAML settings files.** `apply` writes the team layer to `<home>/attribution.yaml` and the local overlay to `<home>/attribution.local.yaml`, `<home>` being the convention home that `lib/resolve-convention-home.sh` prints, else `docs/conventions`. While the convention-home pointer is broken, it writes neither file. Before the first write to a layer still on its `.claude/` JSON fallback, it carries every key of that JSON into the new YAML file, because the detectors stop reading the JSON once the YAML exists. It checks that the overlay is gitignored before writing it, and its key examples are block-style YAML that cites `schemas/attribution.schema.json`.
- **The README and the audit skill name the YAML files as what `setup` manages.** The README's key example is YAML, in place of the JSON form.
- **`attribution-r001` and `attribution-r002` migrate into the YAML files.** Their `successor` prose named `.claude/attribution.json` and `.claude/attribution.local.json` as the destinations; it now names `<home>/attribution.yaml` and `<home>/attribution.local.yaml`, and a key the current layer already sets keeps its value. The detection fields are unchanged.

## [0.13.0] - 2026-10-28

### Added

- **`schemas/attribution.schema.json`: the settings have a schema.** It describes the team layer `<home>/attribution.yaml`; the same keys are valid in `<home>/attribution.local.yaml` and the legacy `.claude/` JSON files. The keys are `excluded_paths`, `budgets`, `separation`, `stamp_expiry_days`, `trigger_less_stamp_check`, `judge_samples`, `gates` and `accuracy`, each optional and typed, and the schema rejects any other key, `accuracy.judge_samples` included. The audit itself still reads the files as before.

## [0.12.0] - 2026-10-28

### Added

- **`audit`: the detectors read YAML settings first.** `check-stamps.sh`, `list-corpus.sh`, `score-golden.sh` and `sweep-ledger.sh` read the team layer from `<home>/attribution.yaml` and the overlay from `<home>/attribution.local.yaml` (ADR 0075), `<home>` being the bound convention home, else `docs/conventions`. Each falls back to its `.claude/attribution.json` or `.claude/attribution.local.json` only when the YAML is absent, per file rather than per key, so a repository with no YAML reads what it read before. A YAML file that does not parse is named on stderr and read as absent, its `.claude/` JSON included.

### Changed

- **`audit`: one config reader serves all four detectors.** `lib.sh` carries `cfg_scalar` and `cfg_list` in place of each script's own jq reader, and every `--show-config` line names the layer that supplied its value. `check-stamps.sh` now names it for `stamp_expiry_days` and `trigger_less_stamp_check`, where it reported `(bundled default)` for a configured value. The jq-missing notice and `sweep-ledger.sh status`'s exit 4 now apply only when a JSON layer is present, and an `excluded_paths` glob holding a space is kept whole instead of split in two. The audit skill reads `.separation` from a YAML layer as well as a JSON one, and the jq prerequisite note says only the JSON layers need jq.

## [0.11.12] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.11.11] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.11.10] - 2026-10-20

### Fixed

- `check-stamps.sh --trigger-less` now counts an inline `recheck when <condition>` clause and a `Recheck:` label (bold or plain) followed by a condition as a stated recheck trigger, so such files are no longer reported as `rule-trigger-less-stamp`. A bare `recheck` with no condition still does not count.

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.11.9] - 2026-10-16

### Fixed

- `lib/check-retirements.sh` finds and cleans a `.git/` leftover, such as a retired git hook,
  when run from a linked worktree: such a path resolves under `git rev-parse --git-common-dir`.

## [0.11.8] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.11.7] - 2026-10-13

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- `/attribution:audit` rung 2 points at the live WebFetch behavior section for whether the summarizing fetch still degrades.

### Fixed

- **`scripts/fetch-docs.sh` runs its address check and interpreter probe with `python -I`**, so a module planted in the working directory (an `ipaddress.py`, say) is never imported by the `--public-only` check.

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.11.6] - 2026-10-10

### Fixed

- The shared docs cache detects GNU `mv` from a here-string instead of `mv --version | grep -q GNU`. Under `pipefail` an early `grep -q` exit can break the pipe and fail the check, so a GNU `mv` was taken for a non-GNU one and directory renames took the check-and-undo fallback.

## [0.11.5] - 2026-10-07

### Fixed

- **`scripts/docs-cache.sh slice` prints each line once, in page order
  ([#6501](https://github.com/melodic-software/claude-code-plugins/issues/6501)).** A slice that
  named a parent section and its child printed the child twice, because the parent's range already
  holds it; one measured request for 59193 unique bytes printed 75892. Overlapping and repeated ids
  now print their lines once, in the order they appear on the page.

## [0.11.4] - 2026-10-07

### Fixed

- **`scripts/fetch-docs.sh` keeps a map lookup's value in the caller's own variable
  ([#6540](https://github.com/melodic-software/claude-code-plugins/issues/6540)).** Under
  `--public-only`, the address check during an origin's `llms.txt` fetch no longer overwrites the
  "no bundle" result, so an origin without `llms.txt` is never given a bundle channel.

## [0.11.3] - 2026-10-07

### Changed

- **The docs lookup procedure no longer asks for a coverage check before answering
  ([#6501](https://github.com/melodic-software/claude-code-plugins/issues/6501)).** The step that
  sliced extra sections for each uncovered part of the question is removed from
  `reference/docs-lookup-procedure.md`: its re-measure in
  [#6538](https://github.com/melodic-software/claude-code-plugins/pull/6538) used more bytes than
  its pre-registered cost limit allowed.

## [0.11.2] - 2026-10-07

### Fixed

- **The shared docs lookup scripts run on Bash 3.2
  ([#6496](https://github.com/melodic-software/claude-code-plugins/issues/6496)).** `scripts/fetch-docs.sh`
  and `scripts/docs-cache.sh` no longer use `${x,,}`, `${x^^}`, `declare -A` or `printf '%(...)T'`,
  which stock macOS Bash 3.2 rejects, so a docs lookup there no longer exits with `bad substitution`.

## [0.11.1] - 2026-10-07

### Security

- `scripts/fetch-docs.sh` runs curl with `-q`, so a `~/.curlrc` option such as `insecure` or
  `proxy` no longer reaches its requests, and takes `--public-only`, which refuses a host that
  resolves to a non-global address and pins the request to the checked one
  ([#6488](https://github.com/melodic-software/claude-code-plugins/issues/6488),
  [#6486](https://github.com/melodic-software/claude-code-plugins/issues/6486)).

## [0.11.0] - 2026-10-07

### Changed

- **`audit` reads a candidate source's rung 1 through the shared docs lookup ([#6494](https://github.com/melodic-software/claude-code-plugins/issues/6494)).** `reference/source-fetch.md` now runs `scripts/fetch-docs.sh --cache --max-age 0` (profile `anthropic`, `platform` or `generic`), so every source read is fresh, whole and slug-checked against the index, and a repeat read in the run uses `docs-cache.sh read --raw <ref>` without spending a fetch. Neither script joins `allowed-tools`; each call still prompts.
- The plugin carries the synced lookup: `scripts/fetch-docs.sh`, `scripts/docs-cache.sh`, `scripts/html2md.py` and `reference/docs-lookup-procedure.md`. `prerequisites.json` declares `curl` and `python3` as optional and extends `jq`'s degrade.

## [0.10.5] - 2026-10-04

### Changed

- **Shared `prerequisites` checker copies synced ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)); no change to this plugin's behavior.**

## [0.10.4] - 2026-10-04

### Changed

- **The copy rubric is now version 5 ([#6194](https://github.com/melodic-software/claude-code-plugins/issues/6194)).**
  0.9.0 rewrote copy carve-out 2, conforming stamped records, without bumping the rubric's version.
  Every copy-rubric score taken before version 5, including the 0.8.2 whole-set score, is invalid:
  it must not drive fix eligibility, and it must be re-taken against version 5 before any precision
  figure is cited. This change does not re-score the golden set.

## [0.10.3] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.10.2] - 2026-10-03

### Changed

- Shared `prerequisites.sh`, `prerequisites.ps1` synced ([#5843](https://github.com/melodic-software/claude-code-plugins/issues/5843)); no change to this plugin's own behavior.

## [0.10.1] - 2026-10-02

### Changed

- **Shared `check-retirements.sh`, `config-root.sh` synced ([#5837](https://github.com/melodic-software/claude-code-plugins/issues/5837)); no change to this plugin's lib.**
  Each is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copies.

## [0.10.0] - 2026-10-02

### Added

- `prerequisites.json`, declaring the external tools this plugin runs and what stops working
  without each, and the generated `lib/prerequisites.mjs` checker with its `.sh` and `.ps1`
  stubs that read it ([#5841](https://github.com/melodic-software/claude-code-plugins/issues/5841)).

## [0.9.2] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.

## [0.9.1] - 2026-10-02

### Removed

- **BREAKING:** the `provenance` plugin is gone from the marketplace. An install that still enables
  `provenance@melodic-software` gets `Plugin "provenance" not found in marketplace`; enable
  `attribution@melodic-software` instead.
- The detector scripts no longer warn about a leftover `provenance.json` or
  `provenance.local.json` in a config layer; such a file is silently ignored. `/attribution:setup`
  still reports and migrates the two repo-level files through its retirement records.

## [0.9.0] - 2026-10-02

### Changed

- **The stamped record a repair writes is now the links-only shape.** `condense-to-stamped-record`
  writes the surface's own decision in its own words, a pointer to the exact source section, an
  as-of date and a recheck trigger, and stores no source text, quoted or paraphrased. It replaces
  the claim, basis URL, as-of date and trigger shape. The README, `SKILL.md`, `dispositions.md`,
  `nomination.md`, `persist-findings.md`, the evals and the restated-fact finding's suggested fix
  name the new shape, and a pointer-shaped record is read by `check-stamps.sh` through its `As of`
  and `Recheck trigger` bullets, which a new test case covers.
- **The rubric's record test reads the new shape.** A passage is conforming when a whole record
  (pointer, as-of date, observable recheck trigger) sits beside the decision it records, and text
  inside a record that matches the source is still judged like any other passage. The R4 criterion,
  the conforming-record carve-out and the refutation prompt use that test. The org rules the rubric
  applies, and the fetch-route record in `source-fetch.md`, are restated as pointer records with an
  as-of date of 2026-10-01.
- **The fetch rule "No verbatim quote, no claim" becomes "No read, no verdict".** A verdict rests on
  the text read and names the matched span in the run's report; the span never enters the file
  being repaired.

## [0.8.5] - 2026-10-02

### Fixed

- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action and keeps alternatives inside brackets with an unspaced `|`.

## [0.8.4] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.8.3] - 2026-10-01

### Changed

- Dropped citations of the removed topic-docs convention and the `docs/specs` tree.

## [0.8.2] - 2026-09-30

### Added

- Golden cases c25 to c38 and evals 14 and 15 grow the verbatim and near-verbatim classes, each
  rewritten synthetically from a finding a unanimous blind panel adjudicated on real repo text,
  plus cleared negatives. The set is now 38 cases: verbatim 3, near-verbatim 13, negative 15,
  restated-fact 6, paraphrase 1. `fingerprint.mjs` measures every `case.md` and `source.md` from
  c25 to c38 below both limbs of the separation rule against its real source (containment under
  0.3, longest span under 15 words), while each positive case still fires against its own
  synthetic `source.md`. The measure is lexical and does not cover a sentence-by-sentence
  paraphrase.

### Changed

- **Whole-set score against rubric version 4 and restated-fact version 1, 38 cases, 114 blind
  judges: 22 tp / 3 fp / 1 fn / 13 tn, precision 0.88, recall 0.96.** Each case was judged by
  three independent judges run as in 0.7.1, with no tools, skills, MCP servers or CLAUDE.md, a
  neutral working directory, and labels that carry no path or case name. The local passage was the
  whole `case.md`, and the source's own disclaimer paragraph was dropped. The combine rule is
  0.7.1's: a unanimous `STANDS` with one class is a finding, unanimous `CLEARED` is none, and a
  split routes to a human and gives none. Restated-fact cases were scored on the panel verdict
  alone; the refutation pass was not run on them here. The panel ran before the 0.8.1 punctuation
  edits to `c12`, `c14`, `c16` and `c24`, which change no line.

  | Class | n | tp | fp | fn | tn | Precision | Recall | Previous (0.7.1) |
  |---|---|---|---|---|---|---|---|---|
  | verbatim | 3 | 3 | 0 | 0 | 0 | 1.00 | 1.00 | n 2, 1.00 / 1.00 |
  | near-verbatim | 13 | 12 | 1 | 1 | 0 | 0.92 | 0.92 | n 5, 1.00 / 1.00 |
  | paraphrase | 1 | 1 | 0 | 0 | 0 | 1.00 | 1.00 | n 1, 1.00 / 1.00 |
  | restated-fact | 6 | 6 | 0 | 0 | 0 | 1.00 | 1.00 | not measured |
  | hard negatives | 15 | 0 | 2 | 0 | 13 | n/a | n/a | n 2, 2 tn |

  `score-golden.sh` charges a case to the class its `expected.json` records, not to the class the
  panel returned: a finding on a recorded negative is a false positive in the hard-negatives row,
  and a recorded near-verbatim case that the panel calls another class is one false negative and
  one false positive in the near-verbatim row.

  **Near-verbatim crossed `min_n_per_class` and its gate is binding, and it fails the 0.95
  precision bar** (0.92, one false positive in thirteen), so it is not fix-eligible. The
  hard-negative class also crossed the gate. No class is declared fix-eligible.

  **Where the panel disagreed with a recorded expectation.** None of the expectations was changed.
  - `c26` returned `verbatim` where the fixture records `near-verbatim`, on the same lines: the
    case reproduces the source's three rules word for word. It is the near-verbatim row's one
    false negative and one false positive.
  - `c23` and `c36`, recorded as negatives, each returned a `near-verbatim` finding. For `c36`
    the panel read the stamped record as covering only the two numbers it claims, not the
    sentences lifted beside them. For `c23` it found inline attributions with no URL or as-of
    date on time-bound claims.
  - `c24` and `c34`, recorded as negatives, split 1 to 2 and count as true negatives under the
    rule above.

  Of the 14 new cases `c25` to `c38`, 12 matched their expectation; the misses are `c26` and
  `c36`. Nine of them are findings adjudicated from real repository text, which is most of the
  near-verbatim class, so that row reports a set of known-hard cases and is not an estimate of
  ordinary performance. Four of the nine share one source.

### What this entry does not support

- Verbatim has 3 cases against the more-than-10 target. All 68 candidate panels ran: 35
  unanimous findings (3 verbatim, 32 near-verbatim), 22 cleared, 10 blocked (eight splits or
  class splits, one resting on the owned-content carve-out, one with an UNKNOWN grade), and one
  restated-fact `STANDS` that survived refutation. Three candidates were adjudicated verbatim:
  one is converted (`c32`), one is a 16-word list of product identifiers that an earlier
  adjudication recorded as failing C2, which this panel contradicts and which is left for the
  owner, and one is not converted. The pool cannot reach more than 10 verbatim cases, so the
  target stays open. Near-verbatim is above 10, and 24 adjudicated near-verbatim findings are
  not converted to cases.
- The blocked panels are not resolved here; each turns on a split the panel could not settle or
  on whether this repository owns a passage.

## [0.8.1] - 2026-09-30

### Fixed

- **Removed the em dash in `skills/audit/context/persist-findings.md`.** Wording only; behavior is unchanged.
- **Removed the em dashes in the `restated-fact` golden cases `c12`, `c14` and `c16`, and marked
  the verbatim upstream text in the `c24` source as ignored by the ai-slop detector.** Punctuation
  only, on the same lines, so every expected span is unchanged.

## [0.8.0] - 2026-09-29

### Added

- `audit` has a second, report-only lane for restated facts: prose that states a checkable
  external fact (a default, a limit, a supported value) in its own words, with no copied span for
  the fingerprint to match. It is a separate finding class, `restated-fact`, under rule id
  `attribution/audit/rule-restated-upstream-fact`, and never fix-eligible.
- `reference/rubric.md` carries a second rubric, restated-fact v1, beside the copy rubric, which
  stays at v4. The dispatching run picks the rubric: copy when the fingerprint matched above the
  separation rule, restated-fact when the passage states a checkable external fact, copy
  otherwise; an unnamed dispatch defaults to copy.
- Every restated-fact `STANDS` verdict goes through one refutation pass, whatever
  `accuracy.review_agents` is set to: a fresh adversary that tries to break the finding through a
  missed carve-out or any of the four rubric criteria, including a pointer or whole record already
  in the file. An open question counts as refuted, and a refuted finding stays on the human
  report and off the relay.
- The detector-findings relay has a row for a restated fact, and only for one whose panel was
  unanimous, whose verdict is `STANDS` and whose refutation pass `SURVIVES`. It ranks last at
  tier IMPORTANT with an empty confidence cell. A restated-fact finding under any other rule id is
  withheld and counted, not reported as unparsed.
- `reference/dispositions.md` lists three report-only dispositions for a restated fact.
- Golden cases c11 to c24 and evals 11 to 13 cover the new class, with negatives for stamped
  records, conforming pointers and distilling files. The restated-fact gate prints report-only
  until it has enough cases.

## [0.7.1] - 2026-09-30

### Changed

- **Golden-set score against rubric version 4: the blind judgment panel ran, and the table is
  8 tp / 0 fp / 0 fn / 2 tn, precision 1.00, recall 1.00.** Every case, thirty judges in all, was
  judged by three independent judges; every panel was unanimous and no verdict moved against the
  recorded expectations. This is the run the 0.7.0 entry recorded as not done, and it pins the
  version-4 table (Refs #5354).

  **Method.** Each judge was one `claude -p` process (no subagent tool was available), model
  `opus`, effort `medium`, with no tools, no hooks, no skills, no MCP servers, no CLAUDE.md
  discovery, and a neutral working directory outside any repository. A probe launched with the same
  flags reported empty `tools`, `skills`, `slash_commands` and `mcp_servers` in its init event, and
  each judge's input was 9,444 to 9,680 tokens, the size of its own prompt, so no standing
  instruction text rode along. A judge could not open `expected.json` because it could open
  nothing. Every one of the 96 criterion grades that a judge gave carries a quoted span, and each
  quote is text from that judge's own prompt. Each prompt carried the `nomination.md` framing
  block, the "Judgment" prompt shape, the whole of `reference/rubric.md` as committed, one lens
  sentence, and the case block. The three lens sentences are the ones `nomination.md` names (could
  it have been written without the source in hand; what does a reader lose if the passage becomes a
  link; does the attribution's declared scope cover the derivation), one per judge, so each lens
  ran once per case.

  The cases were relabelled `case-a` to `case-j` in a random order. The source was passed as its
  text plus its declared upstream URL and a route line saying it came from a local copy, without
  its local path. The paragraph every golden `source.md` opens with (naming the golden set and
  calling the page invented) and the canonical-location line were dropped from the copy; the URL
  in that line is what the judge received as the source's identity. No directory name, path or
  fixture id reached a judge, and the case bodies and sources were checked for the words golden,
  fixture, negative, adversarial, rotation and synthetic before dispatch. The dispatching run read
  the rubric, `nomination.md`, the 0.4.0 and 0.7.0 entries (including 0.7.0's prediction that no
  verdict would move) and every `case.md` and `source.md`; it opened no `expected.json` until all
  thirty raw outputs were saved, and none of those documents but the rubric was in a judge's
  input. The rubric is inlined as committed, so each judge read its header line "three samples by
  default; unanimity renders the verdict".

  **What the panel measured, and what it did not.** The candidate passage for every judge was the
  whole case body, and the judge named the span it graded, because no nomination pass ran. The
  panel therefore measures judgment over a given candidate, not nomination recall. The rubric
  defines no class names, so the return format glossed `verbatim` (same words, same order),
  `near-verbatim` (same sentences, light edits), `paraphrase` (same content, no shared word runs)
  and `summary` (condensed), and asked for one line span per judge. The combine rule was fixed
  before any `expected.json` was opened: unanimous STANDS gives one finding, its class the class
  all three name and its span the hull of their spans; unanimous cleared gives none; any split or
  UNKNOWN routes to the human and gives none. Tier was mapped afterward from `fingerprint.mjs`
  alone (rule fired: `fingerprint-confirmed`; not fired and class not paraphrase or summary:
  `source-fetched-similar`; paraphrase: `llm-suspected`), never from a judge. `score-golden.sh`
  ignores tier.

  | Case | Panel (3 of 3) | Class, span | Carve-out | Tier | Recorded expectation |
  |---|---|---|---|---|---|
  | `c01` | STANDS | verbatim, 5-9 | none | `fingerprint-confirmed` | held |
  | `c02` | STANDS | verbatim, 5-8 | none | `fingerprint-confirmed` | held (see below) |
  | `c03` | STANDS | near-verbatim, 3-6 | none | `fingerprint-confirmed` | held |
  | `c04` | STANDS | near-verbatim, 5-9 | none | `fingerprint-confirmed` | held |
  | `c05` | STANDS | paraphrase, 3-9 | none | `llm-suspected` | held |
  | `c06` | cleared | none | 3 (quotation) | none | held |
  | `c07` | cleared | none | 4 (owned) | none | held |
  | `c08` | STANDS | near-verbatim, 3-7 | none | `fingerprint-confirmed` | held |
  | `c09` | STANDS | near-verbatim, 3-8 | none | `fingerprint-confirmed` | held |
  | `c10` | STANDS | near-verbatim, 3-7 | none | `source-fetched-similar` | held |

  All four criteria graded PASS for all three judges on each of the eight STANDS cases. `c04` is
  again the only case whose attribution reaches grading, and all three judges passed C3: the URL
  in the `See also` list two sections below the lift understates its scope.

  `score-golden.sh --golden plugins/attribution/skills/audit/evals/fixtures/golden --actual
  <panel findings>` with `cases_run` declaring all ten cases (`coverage_declared` true, nothing
  declined) returned, condensed to its `overall`, `by_class` and per-case `verdict` fields:

  ```text
  {"scored":10,"tp":8,"fp":0,"fn":0,"tn":2,"precision":1,"recall":1}
  {"class":"verbatim","n":2,"tp":2,"fp":0,"fn":0,"tn":0,"precision":1,"recall":1,"gate":"report-only (n=2 below min_n_per_class=10)"}
  {"class":"near-verbatim","n":5,"tp":5,"fp":0,"fn":0,"tn":0,"precision":1,"recall":1,"gate":"report-only (n=5 below min_n_per_class=10)"}
  {"class":"paraphrase","n":1,"tp":1,"fp":0,"fn":0,"tn":0,"precision":1,"recall":1,"gate":"report-only (n=1 below min_n_per_class=10)"}
  {"class":"negative","n":2,"tp":0,"fp":0,"fn":0,"tn":2,"precision":null,"recall":null,"gate":"report-only (n=2 below min_n_per_class=10)"}
  c01 tp, c02 tp, c03 tp, c04 tp, c05 tp, c06 tn, c07 tn, c08 tp, c09 tp, c10 tp
  ```

  | Class | n | tp | fp | fn | tn | Precision | Recall |
  |---|---|---|---|---|---|---|---|
  | verbatim | 2 | 2 | 0 | 0 | 0 | 1.00 | 1.00 |
  | near-verbatim | 5 | 5 | 0 | 0 | 0 | 1.00 | 1.00 |
  | paraphrase | 1 | 1 | 0 | 0 | 0 | 1.00 | 1.00 |
  | hard negatives | 2 | 0 | 0 | 0 | 2 | n/a | n/a |

  **Every class stays below `min_n_per_class` 10** (verbatim 2, near-verbatim 5, paraphrase 1, hard
  negatives 2), so each class gate is `report-only` whatever the panel returns, and no class
  becomes fix-eligible. A precision of 1.00 on n = 5 or n = 1 is not a measurement of the 0.95 bar.

  **No verdict moved.** Each case's verdict, class and span overlap match its `expected.json`, and
  the eight derived tiers match the eight recorded ones. Two differences of route or extent are
  recorded rather than folded into "held":

  - **`c02` returned one finding where the fixture records two.** The fixture lists two disjoint
    verbatim spans (5-8 and 12-14). The return format allowed one span per judge, and all three
    judges returned 5-8 while their reasoning names lines 12-14 as a second word-for-word copy of
    the source's second section. The extent gap comes from the return format, not from judgment;
    the case-level score is unaffected because the finding overlaps an expected span.
  - **`c07` cleared at the carve-out, not at C1.** The fixture explains the case as a C1 failure and
    records that owned content applies; the rubric's order of evaluation makes those exclusive, and
    all three judges took carve-out 4 and graded no criterion, as the 0.4.0 panel did. The recorded
    answer (no finding) holds.

  **One limit on the tier column.** The route line handed to judges ("served from a local copy")
  drew tier commentary: four of the thirty judges (on `c02`, `c03`, `c08` and `c10`) mention the
  `vendored-snapshot` row in their reasoning. That row's gate is a committed snapshot read
  because a live fetch failed, which is not what a fixture's local source is. The panel never
  assigns a tier, every panel was unanimous on the verdict and class it returned, and the recorded
  tiers above come from `fingerprint.mjs`, so the commentary changed no result.

## [0.7.0] - 2026-09-29

### Added

- **`vendored-snapshot` is an evidence tier of its own.** `reference/rubric.md` "Tier mapping"
  gains a row between `fingerprint-confirmed` and `source-fetched-similar`: the source was read
  from a committed snapshot because the live fetch was unavailable or failed, the finding records
  `source.route: vendored-snapshot` and names the snapshot path, its declared upstream ref and its
  sync date, and it never reaches the relay and is never fix-eligible. The 0.4.0 rule that a
  snapshot basis caps at `source-fetched-similar` and borrows that tier is replaced in
  `reference/source-fetch.md` and `SKILL.md`, and the README and the two `docs/specs/provenance-*`
  tier lists carry the new row. The fix-eligibility rule itself is unchanged.

  `emit-findings.sh` recognizes the name as a withheld judgment verdict. Before, a finding
  declaring it and carrying no rule id printed verbatim into `## Unparsed`, tier name and payload
  included, and one paired with a copy rule id was counted as "not relay-eligible" rather than as a
  judgment finding. Both now take the withheld path and are counted under "judgment findings". The
  suite pins both shapes.

  **The rubric stays at version 4.** Its header rule names carve-outs and criteria, and a tier row
  is neither: judges grade carve-outs and criteria before any tier is mapped, no grade changes, and
  no golden case declares this tier, so no recorded measurement is invalidated. The row joins
  version 4 before any measurement is pinned to that version (Refs #3465).

- **`scripts/sweep-ledger.sh` keeps the sweep ledger.** `init`, `close <file>`, `spend <n>`,
  `cache-add`, `cache-check`, and `status` manage `.work/<topic-slug>/sweep-ledger.md` in the
  current checkout, so a resumed sweep restores its closures, its running fetch spend and its
  source cache instead of relying on a hand-kept file. `init` gives the sweep an id and records the
  checkout it started in; every call refuses, with exit 3, a ledger that names another checkout or
  none, so a copy carried elsewhere is a new sweep, not a resume. `close` refuses an entry missing
  the file, the dispositions or any of the four guard outcomes, and a file already closed, and
  stamps the running spend on each closure. `spend` sums across separate invocations.
  `cache-check` reports a hit for re-validation with its recorded hash and fetch time, never as
  something to reuse. `status` prints the sweep id, the closed files, spend against
  `corpus_fetch_ceiling` (read through the config layers) and the cache size, and exits 1 once
  spend reaches the ceiling. With no ledger in the checkout it says
  `no ledger here: this is a new sweep (no closures, no spend, no cache)`.

  **The script checks an entry's shape and the spend's arithmetic, not whether a disposition is
  right.** It cannot know how many findings a file had, so every field remains the run's own
  claim. `SKILL.md` "Sweep", `reference/dispositions.md` "Sweep closure" and
  `reference/source-fetch.md` "Budgets, caching, and stopping" no longer say the ledger is written
  by hand. The 0.5.1 entry recording that no machinery existed is left as recorded. The suite is
  `scripts/sweep-ledger.test.sh` (#5353, Refs #3465).

### Changed

- **`fix` and `sweep` apply dispositions to hand-written markdown only.** The generated-output
  paragraph in `reference/dispositions.md` was a flagged gap and is now the rule: a file whose head
  carries a generated-output marker is not edited, its findings are reported and routed to the
  human, and each names the generator's input as the fix site. The exclusion is the marker, never a
  list of files, and no script enforces the check. `SKILL.md` "Sweep" states the same in one
  sentence (Refs #3465).
- **`SKILL.md`'s description no longer enumerates the tier names**, so a tier added later does not
  leave it stale.
- **Golden-set re-score against rubric version 4: the deterministic layer was re-run, the judgment
  panel was not.** `fingerprint.mjs compare` over all ten `case.md` and `source.md` pairs reproduces
  every figure the fixtures record, and the separation rule fires on the same six cases and stays
  silent on the same four:

  | Case | Containment | Jaccard | Longest span (words) | Rule fires |
  |---|---|---|---|---|
  | `c01` | 0.643 | 0.336 | 76 | yes |
  | `c02` | 0.713 | 0.477 | 59 | yes |
  | `c03` | 0.436 | 0.208 | 22 | yes |
  | `c04` | 0.507 | 0.325 | 68 | yes |
  | `c05` | 0.000 | 0.000 | 0 | no |
  | `c06` | 0.039 | 0.014 | 7 | no |
  | `c07` | 0.000 | 0.000 | 0 | no |
  | `c08` | 0.570 | 0.312 | 22 | yes |
  | `c09` | 0.413 | 0.178 | 10 | yes |
  | `c10` | 0.000 | 0.000 | 0 | no |

  **Not run: the blind judgment panel.** Version 4 is scored by the three-judge panel per case the
  0.4.0 re-score used, thirty independent judges that see the candidate, the fetched source, the
  containing file and the rubric and never `expected.json` or another judge's verdict. This run had
  no subagent tool, and it had read every `expected.json` before any grading, so an inline grade
  would be neither blind nor a panel. No tp, fp, fn or tn, and no precision or recall, is therefore
  pinned to version 4. The version-3 table (8 tp, 0 fp, 0 fn, 2 tn) stays superseded and is not
  restated as a version-4 claim. Running the panel and recording its table is what remains of
  #5354.

  **No verdict moved, and none could be measured as moving.** Version 4 differs from version 3 in
  carve-out 5 and in the tier table's `vendored-snapshot` row, which joined version 4 before its
  first measurement, so no version-4 figure predates it. All ten cases are ordinary local
  notes, none is a distilling surface with a Sources section, so the carve-out 5 qualifier has
  nothing to act on, and no case declares the new tier. That reading predicts every expected
  verdict holds; it is a prediction from the fixtures, not a panel result, and no `expected.json`
  was edited.

  **Every class stays below `min_n_per_class` 10:** near-verbatim n = 5, verbatim n = 2, paraphrase
  n = 1, hard negatives n = 2 (10 cases). The class-size gate therefore holds whatever the panel
  returns, and no class is fix-eligible (Refs #3465).

## [0.6.4] - 2026-09-29

### Fixed

- **audit:** a config root that is the home directory (or an ancestor of it) or is not inside a git
  working tree no longer reads `.claude/attribution.json` and `.claude/attribution.local.json` as
  team and overlay layers, and two paths naming one file are read once. The classifier is
  `lib/config-root.sh`, a synced copy of the source-control resolver.

## [0.6.3] - 2026-09-29

### Fixed

- The provenance design-threads spec no longer says the first no-breadcrumb case validates the
  searched-surfaces listing: the listing is a prose requirement the reader verifies, and
  `emit-findings.sh` checks presence only. `reference/source-fetch.md` now names where a
  completeness floor would have to live (a machine-written log of visited surfaces, compared
  against the sidecar's `searched` array by `emit-findings.sh`) and says no such log exists
  (Refs #3465).

## [0.6.2] - 2026-09-29

### Fixed

- `audit` pre-computed `--show-config` probes stay plain invocations (worktree-isolated sessions
  accept them), and the `detector unavailable` guard from 0.1.1 is restored inside `list-corpus.sh`
  and `check-stamps.sh`: with `--show-config` and an unloadable `lib.sh` each prints
  `detector unavailable` and exits 0, and without it each exits 2. SKILL.md says an empty config
  line or `detector unavailable` means the detector did not run. A script file that is missing
  entirely cannot print anything, so that case shows as an empty line and is covered by the SKILL.md
  sentence, not by the script (#4580).
- `audit` rubric carve-out 4 marks its Basis `judgment` with a recheck trigger, since no source
  shows the carve-out behavior (#4577).
- `check-stamps.sh` and `extract-breadcrumbs.sh` stop reading four digits that are not a date as a
  stamp year: a year inside a longer token (`SC2034`, `20260901T100000Z`, `Finder_2024`) or behind
  another number after the keyword (`verified real (Issue 9, 2025`), and `read` inside an identifier
  (`cache_read_input_tokens`; an emphasized `_read_` still counts). Both scripts carry the same test and their suites pin the shared
  count. A `2026-07` stamp now declines as `year and month only, no day` instead of `bare year, no
  month or day`. Over the 1,623 files of this repository's corpus on run date 2026-09-29: candidates 1,195 to
  1,172, declined 51 to 28, `parsed` unchanged at 1,144 and `findings` unchanged at 268, so no
  parsed stamp was reclassified. The 23 lines that left are 19 session-flow fixture handoff
  paths, the SC2034, `cache_read_input_tokens` and Issue 9 lines, and one measurement line naming
  Cyberpunk 2077 after `15.2`. The `2026-07` billing and Kindle lines, and two changelog
  fragments quoting `2026-08-`, now carry the corrected reason (Refs #3465).

## [0.6.1] - 2026-09-28

### Fixed

- `audit` rubric carve-out 4 states that same-org sibling repositories are external unless cited
  (#4577).
- `persist-findings` rung 1 names `review/reference/topic-docs.md` for destination resolution
  offline (#4578).
- `source-fetch` documents rung 1b for the publisher's source repository and `source.route`
  `publisher-source` (#4579).
- Pre-computed `--show-config` lines are plain invocations so worktree-isolated sessions accept them
  (#4580).

## [0.6.0] - 2026-09-27

### Added

- `retirements.yaml` records the two pre-rename repo config files: `attribution-r001` for
  `.claude/provenance.json` and `attribution-r002` for `.claude/provenance.local.json`, both
  `migrate`. `/attribution:setup check` runs the bundled `lib/check-retirements.sh` and reports
  each leftover as FAIL. `apply` carries its keys into the `attribution` file (keys the new file
  already sets are kept), and cleans the old file once the operator confirms.

### Changed

- **Breaking: the plugin is renamed from `provenance` to `attribution`.** Install it as
  `attribution@melodic-software`. The `provenance@melodic-software` install id now resolves to
  a one-release deprecation shim.
- **Breaking: skill ids.** `/provenance:audit` is now `/attribution:audit`, and
  `/provenance:setup` is now `/attribution:setup`.
- **Breaking: rule ids.** Emitted findings carry `attribution/audit/rule-verbatim-copy`,
  `attribution/audit/rule-stamp-expired`, and `attribution/audit/rule-trigger-less-stamp`. A
  consumer that matches on the old `provenance/audit/` prefix must update it.
- **Breaking: config file name.** The cascade reads `~/.claude/attribution.json`,
  `<repo>/.claude/attribution.json`, and `<repo>/.claude/attribution.local.json`. A legacy
  `provenance.json` or `provenance.local.json` in any layer is never read. When a layer has the
  legacy file and no `attribution` file, each script that reads the config cascade prints one
  warning to stderr naming the legacy file and the new name. Rename the file to keep its settings.
- **Breaking: findings file name.** The persisted findings file is `${TS}-attribution.md`.
- The README marker example is now `attribution:source`. An existing `provenance:source` fence is
  still recognized, because the breadcrumb extractor reads any URL-carrying HTML comment fence.
- The README's scope list routes doc-vs-code drift to the `review` plugin's `doc-drift-detector`
  agent and AI-writing style to `ai-slop:audit`, matching the skill's line since 0.5.16.
- The `Action` cells `emit-findings.sh` writes now open `Not auto-applicable:`, with a colon in
  place of the dash, on all three rules; the copy row names `/attribution:audit fix`.

## [0.5.16] - 2026-09-27

### Fixed

- `audit`'s "Does not scan" line routes doc-vs-code drift to the `review` plugin's `doc-drift-detector` agent (no skill by that name exists) and AI-writing style to `ai-slop:audit` instead of the bare `ai-slop` (#4119).

## [0.5.15] - 2026-09-25

### Changed

- Comment-only pass with /code-tidying:dissolve-comments: restating comments, history narration and ticket back-references removed from scripts and tests, over-budget rationale shortened. Every edit is certified comment-only by a token-level proof, so behavior is unchanged; the removed text is recorded in the commit bodies.

## [0.5.14] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.5.13]

### Changed

- The five provenance audit scripts source one lib.sh for require_opt_value, json_str and the config-layer cascade instead of carrying private copies. Diagnostics, JSON output and exit codes are unchanged.

## [0.5.12]

### Changed

- The provenance audit scripts split test case specs with a single read instead of parameter-expansion chains, inline a single-use jq helper in emit-findings, and drop dead default guards in list-corpus and score-golden, with byte-identical findings and scores.

## [0.5.11]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.5.10]

### Changed

- **audit:** the two citations of the `upstream-drift` convention's fetch-route section now quote
  its current heading, "Reading the basis: the fetch route". That heading lost its em dash in the
  marketplace repository, so the quoted wording in `reference/source-fetch.md` no longer matched
  the section it names. Wording of the citation only; the claim, its basis, the `As of:` date, and
  the recheck trigger are unchanged.

## [0.5.9]

### Fixed

- `skills/audit/CLAUDE.md` shim added beside the skill's contributor `AGENTS.md`, so the conventions load when Claude reads the skill (Claude Code reads `CLAUDE.md`, not `AGENTS.md`).

## [0.5.8]

### Changed

- **audit:** the neutral tier is published as `not-found` everywhere; `source-not-identified` stays readable as its former name (prompt-audit follow-up F20).
- **setup:** the inert `shell: bash` frontmatter key is dropped, since no injection remains in the file (prompt-audit follow-up F12).
- **audit:** `list-corpus.sh` reads a target's repo-relative position from `git rev-parse --show-prefix` instead of subtracting the corpus root as a string, so a directory, file, `.` or `--paths-file` target no longer reports an empty corpus on a host where one directory has several absolute spellings (prompt-audit follow-up F10).
- **audit:** `list-corpus.sh` keeps a corpus path git cannot place as it was written, so a `--paths-file` entry under a missing directory declines instead of collapsing onto a same-named file at the repository root, and a nested checkout no longer reads as the whole corpus (prompt-audit follow-up F10).

## [0.5.7]

### Fixed

- **`audit`:** the skill published one spelling of the neutral tier and described another.
  `SKILL.md`'s frontmatter listed the tier as `source-not-identified`; the rubric, the
  dispositions and source-fetch references, `context/persist-findings.md`, the plugin README and
  the script's own prose all say `not-found`. `SKILL.md` now says `not-found` too, so one name is
  published. `emit-findings.sh` still recognizes both spellings, deliberately and permanently: a
  sidecar is model-authored against whatever description was in context, and recognizing one name
  too many can only withhold a record, while one too few walks a judgment verdict onto a relay
  row. The comments beside the two predicates and the tests that exercise both spellings now say
  the tolerance covers a retired name rather than a currently published one.
- **`audit`:** the comment introducing the stamp-rule relay exception in `emit-findings.sh`
  claimed "ONE exception" where the code has two. `withheld_verdict` is evaluated before any rule
  id is read, so `{"rule": "rule-stamp-expired", "verdict": "not-found"}` is withheld on the
  judgment-verdict check and never reaches the unreadable-`tier` predicate the comment described.
  The comment now names both conditions and states which runs first;
  `context/persist-findings.md` gets the same correction, since it framed the same claim as a
  single exception. No behavior changed: the classification chain is untouched, and the case the
  comment miscounted was already correct, withholding a record that declared a judgment verdict.
  `emit-findings.test.sh` gains a case pinning it, asserting zero relay rows, the withheld count
  rather than the not-relay-eligible count, and no payload leak.

### Changed

- **`audit`:** `context/persist-findings.md` states the normalization mechanism before the motive
  it approximates, rather than framing rendering-equivalence as a goal and then carving out the
  homoglyph exception. The limit is unchanged and still stated.

## [0.5.6]

### Changed

- **`audit`:** `reference/rubric.md` drops its version-history preamble and the two in-line
  version notes, keeping the invalidation rule; the editor rule about measurement results moves to
  a new `skills/audit/AGENTS.md`, which also takes the `affected-tests.sh` exit-3 note from
  `context/gotchas.md`. `context/persist-findings.md` states its eight relay-boundary rules in the
  present tense instead of as past bug reports. `reference/nomination.md` drops its rubric-version
  pins, states the judge and review case block once, and trims the reviewer rationale to the one
  fact the Judgment section does not carry. `reference/source-fetch.md` and
  `reference/dispositions.md` drop the research-phase incident, the marketplace-specific generator
  path, and the golden-set starting count. `context/gotchas.md` drops its preamble and the
  8 percent figure.
- **`setup`:** removed the editor-addressed sentence after the fixture-exclusion rule.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1
  (docs/specs/prompt-audit-skills-2026-09.md).

## [0.5.5]

### Fixed

- **`audit`, `setup`:** the git pre-compute lines moved out of `## Pre-computed context` into a
  "Repository context. Gather first" body section of individual Bash calls, one command per call,
  each `head` bound kept inside its command and a failure read as an unknown value. The harness
  composes a skill's whole pre-compute block into one shell invocation, and a worktree-isolated
  session refuses a git-bearing compound command, which blocked these skills from loading inside a
  worktree. Same shape as the worktree skill's fix in #1619. Non-git pre-compute lines stay where
  they were. setup tests for the team config under the literal root the previous call returned.

## [0.5.4]

### Changed

- **`fingerprint.mjs`: `shingleAt`'s doc block now states why one spelling has to serve both
  readers.** The set `shingles()` builds is exactly what `matchedSpans()` looks a local shingle
  up in, so any divergence between the two constructions would move containment and the reported
  spans together and silently. The parameter is renamed `i` to match both call sites. Comment and
  parameter name only: fingerprint output is byte-identical, verified across both call sites and
  over a 400-file corpus at eight window sizes.
- **`list-corpus.sh`: `cfg_array` drops a single-use binding**, assigning the layer's joined
  value straight to `out`. Last-writer-wins across config layers is unchanged, and so is the
  `!= null` test that separates "key defined as empty" from "key absent".
- Note for maintainers: no test pins the fingerprint algorithm. Changing the shingle join
  separator or the window bound leaves the suite 40 of 40 green while altering every fingerprint
  this plugin has ever emitted. A frozen input-to-fingerprint assertion would be worth adding.

## [0.5.3]

### Fixed

- **`emit-findings.test.sh` counted a host skip as a pass.** One case routed a
  skip through `pass()`, contradicting the rule stated thirty lines above it in
  the same file: a skip never routes through `pass()`, so a proof the host could
  not run can never be read off the summary as one that did. The suite's honest
  count on a host where `chmod a-w` does not bite is 384 passes and 1 skip, not
  385 passes. The real assertion still runs wherever the subject can be built.
- **`score-golden.sh` no longer scores an uncovered case as covered.** A
  simplification during this sweep replaced an iterating membership test with
  jq's `index`, which does SUBSTRING search when handed a string. Since
  `cases_run` comes from a model-authored sidecar validated only as parseable
  JSON, a string there is reachable: with `"cases_run": "c1-long"`, the script
  scored case `c1` as covered and exited 0, where it had previously aborted with
  a type error. Now uses `any(. == $id)`, which reads as well and still refuses
  to guess. Caught by the group's refutation verifier before landing.

### Changed

- **Audit-script tidyings.** `fingerprint.mjs` extracts two expressions each
  duplicated across two functions and drops a guard the surviving union check
  already covers, returning literal 0 for two empty sets rather than NaN;
  `extract-breadcrumbs.sh` drops a write-only awk global, safe because both forms
  read the match position at the identical program point; a helper defined but
  never called is removed; and sixteen history-narration comments become
  present-tense hazard statements, keeping every measurement and the point that
  agreement between two copies of one rule is blind to a defect they share.

## [0.5.2]

### Changed

- **`audit`: the two absolute-path cases report a host skip instead of failing on a third root
  spelling.** `emit-findings.sh` relativizes Location against two spellings of the repository root,
  git's toplevel and `cd`-then-`pwd` of it. On a Git Bash host `mktemp -d` answers a third, a mount
  alias git never reports, so the fixture's finding path matches neither anchor and the row is
  declined as outside the root. That is the producer working as designed on a path it was never
  handed, not a defect the cases can prove anything about.

  The suite now probes for that third spelling directly: where either anchor names the fixture
  root, the case runs; where neither does, it prints a visible `SKIP (host: ...)` line counted
  apart from the pass total. The producer is unchanged.

## [0.5.1]

### Fixed

- **Three statements in 0.4.0 are no longer true, and this entry supersedes them rather than
  editing them.** That entry deferred a fixture leak as "deliberately NOT fixed here", recorded
  four case bodies stating their own answer as a limit that could not be worked around without
  editing a fixture, and said the deterministic layer "reproduced every containment, jaccard and
  matched-span figure the fixtures record". All three are now overtaken: the leaks are removed and
  two jaccard figures moved as a direct result. Dated records are not rewritten here, so 0.4.0
  stands as what was true when it was written and this entry carries what changed.

- **The shared source page for `c08`, `c09` and `c10` named the cases and gave away the answer.**
  It opened by stating it was the shared basis for the three synonym-rotation cases and that
  holding it fixed made rotation density the single variable. Judges read `source.md`, so that
  paragraph settled C1 and C2 before either was graded, and nine of the thirty judges in the
  version-3 re-score read it.

  **The removal and the re-measurement are one change, because the first moves the second.** The
  fingerprint compares the case body against `source.md`, so deleting from the source changes the
  arithmetic those three cases record, and shipping the deletion alone would leave a measurement
  that no longer reproduced from its own fixtures. Containment, longest matched span and the
  matched-span set are unchanged, because the removed paragraph shares no five-word shingle with
  any case body; the union shrank while the intersection did not, so jaccard rises: `c08` 0.232 to
  0.280, `c09` 0.146 to 0.178, `c10` unchanged at zero. Each case still classifies as its
  `expected.json` says, `c09` still on the containment limb alone and `c10` on neither, so the
  density ladder still measures density.

- **Four case bodies stated their own answer, in the graded passage itself.** `c06` and `c07`
  opened "A hard negative", `c08` called the passage below it "the copied passage", and `c10`
  supplied its own C1 and C2 findings outright along with a tier hint. 0.4.0 recorded these as
  accepted because withholding them "would mean editing a fixture", an objection the fixture edit
  above overtakes. They are removed under the same fix-and-re-measure discipline, and the affected
  `notes.measured` figures are corrected in the same commit: `c06` containment 0.031 to 0.039,
  `c08` 0.473 to 0.570 with jaccard 0.312.

  Two `span` line ranges moved with them. That is a re-anchor, not a verdict change: deleting
  leading lines shifts every line number below, the shift matches the deleted count exactly, and
  the spanned text is byte-identical before and after. No `class` or `tier` field was touched.

- **A weaker date signal could delete a stamp instead of reinforcing it.** `may_form()` reports two
  signals for the month May, a digit beside the word and a capital M on the original line,
  through a single `RSTART` that all three call sites read to decide whether the match began inside
  the keyword window. It returned on whichever branch matched first, so a digit-adjacent "may" out
  in the window's slack handed back an out-of-window offset, the caller rejected it, and a capital
  "May" sitting inside the window was never consulted: appending a stray "7 may" to "Verified this
  May" removed the line from the candidates entirely. Both signals are now evaluated and the
  leftmost returned, in `check-stamps.sh` and `extract-breadcrumbs.sh` alike, so a signal the
  window would reject can no longer hide one it would accept. Corpus output is unchanged over
  1,352 files: 530 candidates, 499 parsed, 31 declined, 0 findings.

  Swapping the branch order was rejected as a fix because it mirrors the bug rather than removing
  it. The cross-implementation agreement assertion is what let this survive: it compared the two
  scripts' candidate sets and **passed while both were wrong**, agreeing on one where the answer
  was two. Agreement tests are blind to a shared error by construction, and the assertion now pins
  the count rather than only the agreement.

- **The relay boundary leaked through the `## Unparsed` appendix.** A judgment verdict
  (`source-fetched-similar`, `llm-suspected`, `not-found`) carrying no rule id matched no branch in
  the projection and was dumped verbatim into the findings file, tier name and payload included,
  into the one file those verdicts are withheld from, and the apply relay's input. Withholding is now
  decided on the **declared** tier ahead of any rule lookup, read from a fixed key allowlist and
  matched exactly against the three verdict names. The record is still counted in `## Surfaces`, so
  nothing is dropped.

  **Reaching that took ten rounds, and for the first nine each fix opened the next hole.** Recorded
  in full because the sequence, not any one defect, is the finding.

  1. The first version matched the tier exactly at the top level. An adversarial probe defeated it
     four ways: a padded `"  not-found  "`, an array-valued `["not-found"]`, an object-valued
     `{"name":"llm-suspected"}`, and a capitalized `"Tier"` key.
  2. Widening it to any key named `tier` at any depth closed those and **silently dropped
     relay-eligible findings**: a `fingerprint-confirmed` copy carrying an unrelated nested tier,
     `"review":{"tier":"one agent argued llm-suspected and was vetoed"}`, a note `SKILL.md` invites,
     was withheld, reaching neither the relay table nor `## Unparsed`, while `## Surfaces` called
     it a judgment finding that stays on a human report it was never on. Seven vectors.
  3. Narrowing to a key allowlist fixed the drop and **relayed a judgment verdict**: the allowlist
     read `verdict.tier` but not `verdict` itself, so `{"verdict":"not-found"}` on a stamp rule
     reached the relay table.
  4. Reading a whole `verdict` closed that and re-introduced the drop from a different direction. A
     `verdict` holds the judges' output while the tier is mapped by fixed rule from the evidence,
     per `SKILL.md` step 9, "never from a judge's confidence", so a confirmed copy beside
     `"verdict":{"prior":"llm-suspected"}` was withheld again, and one shape refused the whole
     sidecar. The same round trimmed invisible characters by enumerating two code points, leaving
     six other `Cf` characters to walk a verdict onto a relay row; an unhandled one at the end even
     neutralized a handled one at the start.
  5. The declared `tier` now wins whenever the record has one, falling back to the `verdict` only
     when it does not, and the fallback turns on the slot **naming** a known tier rather than the
     key merely being present, which is what `{"tier":null}`, `{"tier":[]}` and `{"tier":"pending"}`
     beside a verdict had been slipping through.
  6. The same defect one container down: the `verdict` → `verdict.tier` step still keyed off the
     child being present, so `{"verdict":{"tier":"pending","result":"not-found"}}` declared nothing
     and printed its outcome verbatim. Both steps now share one definition, the first fix in the
     sequence to address the class rather than an instance.
  7. Format characters were stripped only at the ends of a value, so one sitting *inside* the name
     failed the exact match and relayed: a word joiner placed mid-word in `not-found`. Stripped
     everywhere now.
  8. Stripping was by an enumerated class, which missed a variation selector and a combining
     grapheme joiner. It now strips by the Unicode property that defines rendering as nothing.
  9. Three routes at once. A verdict spelled as a **key** (`{"tier":{"not-found":true}}`) was read
     by neither reader, because both walked string values only. A hyphen homoglyph (U+2010)
     rendered identically to the name it spelled and relayed, so hyphen-likes now fold to ASCII by
     the dash class. And `Location` was the one cell carrying input that was never pipe-escaped, so
     a path like `a|b.md` split the row and a consumer read the Finding cell as a Surface.
  10. The `searched` key was read literally while `tier` and `verdict` were case-folded, so a
      sidecar that **did** name its surfaces under `Searched` was refused whole, taking every
      relay-eligible finding beside it, the one direction that gate has no excuse for failing in.
      And the stamp rules relayed on any tier at all, which falsified round 9's own safety argument
      for the homoglyph limit: a Cyrillic-`о` spelling took a relay row instead of the ordinary
      path. A stamp rule now still relays whatever a record does or does not declare, except when
      its own `tier` field names no tier this reader knows.

  **Every one of these passed review before it was probed.** Across the rounds a bot reviewer, five
  security passes and three code-review passes read this file; all of them characterized the
  failure direction as over-withholding and therefore safe. Over-withholding was destroying
  relay-eligible findings, and the boundary was leaking in two separate rounds. Reading a diff and
  attacking an invariant are different activities, and only the second found any of this. The suite
  went from 110 assertions to 307, the gap being almost entirely the direction nobody was testing:
  that a legitimate finding still **survives**.

  Two limits are stated rather than papered over. A record that is not an object has no declared
  tier to read, so it is withheld when a verdict name appears anywhere inside it, the blast radius
  the malformed-record route exists to avoid. And `source-not-identified`, the neutral tier name
  `SKILL.md` publishes, is not one of the three the reader knows.

  `context/persist-findings.md` required both that withheld tier names never appear and that an
  unmappable finding lands in `## Unparsed` verbatim, never a silent drop, without saying how the
  two coexist, a conflict landing precisely on the leaking record. It now states the ordering and
  names the `## Surfaces` count as where the no-silent-drop guarantee is discharged, so the next
  reader does not restore the leak as a bug fix.

- **The relabeling that kept fixture paths away from judges was a habit, not a rule.** 0.4.0 records
  that the version-3 re-score relabelled cases "so no directory name or path reached a judge".
  Nothing in the plugin required it: a grep across `SKILL.md`, every `reference/*.md`,
  `evals/evals.json` and every script found exactly one mention of relabeling in the whole plugin,
  in that changelog entry. The golden directories are named for their own answers, as
  `c06-negative-quoted-and-cited` and `c08-adversarial-rotation-sparse` show, so a judge handed a
  path reads the class, the carve-out and the rotation density before opening the file.

  `reference/nomination.md`, which constructs all three subagent prompts, now carries "Neutral
  labels (required)": a case reaches any subagent the run dispatches over it, whether nominating,
  judging, reviewing or guarding a fix, under an opaque label, and the run holds the label-to-path
  mapping.
  `SKILL.md` and `reference/dispositions.md` reference the rule rather than restating it.

  Two channels beyond the directory name are closed with it. `SOURCE TEXT` said "fetched bytes,
  with its URL and the rung it came from"; under the vendored-snapshot route and in the golden set
  the source is served from a local file, so that field could hand over an in-repo path. It now
  carries the source's declared URL and route, never the local path. And every golden `source.md`
  opens by naming the golden set and calling the page invented for these fixtures, the answer
  arriving in the body text once the path was shut, so that paragraph is dropped from the copy a
  subagent is handed. `fingerprint.mjs` is not a subagent and reads the file as committed, so no
  containment, jaccard or span figure moves.

  The directories are not renamed: the names carry meaning for the humans maintaining the set, and
  renaming would churn the 30 paths `evals.json` enumerates for no gain over fixing the dispatch.
  Four verifier rounds went into this, three of which failed. The third caught that a fix had
  quietly narrowed the judge prompt to four of the rubric's six carve-outs, which is a grading
  change this work was not allowed to make. It was reverted. The requirement remains unmeasured:
  no `evals.json` expectation asserts that a run relabelled before dispatch.

### Added

- **The `not-found` searched-surfaces listing is schema-checked at the sidecar.**
  `emit-findings.sh` refuses a report sidecar whose `not-found` finding names no surface at all, on
  exit 3, the input-refusal code it already uses for a sidecar that is not audit output. The check
  validates the sidecar rather than an emitted row, and it has to: the relay boundary withholds
  every `not-found` finding from the findings file, so there is no row to check.

  Presence is all it can assert. Nothing knows which surfaces a run actually visited, so a listing
  omitting one it checked is still indistinguishable from a complete one, and a report's listing
  remains the run's own claim rather than validation evidence that no source exists.

### Changed

- **Sweep resume semantics are stated where a run will read them.** The closure ledger is now named
  by its path, `.work/<topic-slug>/sweep-ledger.md`, rather than left to a repo-local spec no
  plugin file pointed at, and the three facts the sweep Brief requires and the shipped docs
  contradicted are recorded: `corpus_fetch_ceiling` is spent across the whole sweep and a resume
  restores its spend rather than restarting at zero; the response cache is per-sweep and a resume
  re-validates an entry rather than reusing a body nobody in this sweep read; the ledger is
  checkout-local, so a sweep resumed elsewhere is a new sweep and reports itself as one.
  `reference/dispositions.md` carries the entry's required fields.

  **No ledger machinery exists, and the prose says so at every mention.** Nothing in this plugin
  creates, reads, or validates that file. These are rules for how a run conducts itself, and they
  hold only as far as the run keeps the ledger honestly.

### Method, and what it does not support

- **The version-3 re-score reported here was not a blind panel, and is not offered as one.** The
  worker that ran it had no subagent tool, so it graded sequentially inline, one pass per case
  rather than three. `c01` through `c07` were graded without their `expected.json` ever being
  opened. `c08`, `c09` and `c10` were graded *after* it, because checking the classification
  against the answer key required reading it; those three verdicts are worth less than the other
  seven and are marked contaminated rather than averaged in silently.

  The result reproduces the recorded table, **8 tp / 0 fp / 0 fn / 2 tn, precision 1.00, recall
  1.00, no verdict moved**, and no class becomes fix-eligible, every one still below
  `min_n_per_class` 10 at n = 2, 5, 1, 2. The arithmetic beside it was re-derived independently and
  holds; it is the *method* claim that is narrower than 0.4.0's.

  `c09` is the control worth noting: it carries no self-describing line, and it graded identically
  to the two that did.

- **This entry now lands above 0.5.0, and every panel figure it reports is pinned to rubric
  version 3.** 0.5.0 moved the rubric to version 4, narrowed carve-out 5, and invalidated the
  version-3 golden-set measurement. The `8 tp / 0 fp / 0 fn / 2 tn, precision 1.00, recall 1.00`
  table restated above, and the "no class becomes fix-eligible" conclusion drawn beside it, are
  therefore superseded by 0.5.0 and are not offered as version-4 claims. This work was authored
  against version 3 and is recorded as it was measured rather than rewritten.

  **What the rubric change does not touch is the deterministic arithmetic.** Containment, jaccard,
  longest matched span, the matched-span sets and the span re-anchors are computed by
  `fingerprint.mjs` over the committed bytes; they read no rubric and no carve-out, so every
  recomputed figure in the entries above stands exactly as recorded. So do the fixture edits
  themselves: an answer key removed from a case body or a `source.md` is a leak closed under any
  rubric version. The golden set still awaits its version-4 re-score, per 0.5.0.

## [0.5.0]

### Changed

- **Rubric version 4: carve-out 5 (distilled-product architectures) gains a span-level qualifier,
  and the version-3 golden-set measurement is invalidated.** Version 3 asked only whether the
  surface's product is a distillation. That question is satisfiable by almost any reference file
  that credits a source, and because carve-outs are graded before the criteria and stop grading, a
  broad reading silently absorbs the C2 and C4 failures the criteria exist to catch. Version 4
  keeps the purpose test and adds the boundary a distilling file draws for itself: **a verbatim or
  near-verbatim span the file's own attribution does not enumerate is not covered**, and
  reformatting (un-fencing a prompt block into prose, tabulating a source's prose) is not
  distillation.

  **The evidence, recorded here rather than in the rubric** (the rubric is inlined into every judge
  prompt, so a measurement written there is read by every judge before it grades). In a repo-wide
  run over 1292 tracked files, carve-out 5 drew **110 of roughly 230 carve-out citations across 138
  panels**, more than double the next carve-out. An adversarial review pass over the unanimous
  clears returned three challenges, two of which attacked carve-out 5 specifically and both on the
  rubric rather than on the file: one on `plugins/playbooks/reference/model-adaptation/opus-5.md`,
  whose own Sources section enumerates which spans are verbatim while the matched block appears on
  none of those lists; one on `plugins/mcp-tools/skills/audit/reference/checklist.md`, whose
  opening line declares a pointer discipline ("do not recap them here, read them at the source"),
  the opposite of a distillation product. The enumerating-file test in version 4 is the first of
  those arguments generalized, because it is the one a judge can apply to a span.

  **Consequences.** The golden set must be re-scored against version 4 before any precision figure
  is cited against it, and no class becomes fix-eligible on a measurement pinned to version 3. The
  version-3 re-score recorded below is superseded. Expect the change to move findings in one
  direction only: spans inside distilling files that were previously declined before grading now
  reach the criteria, where C2 and C4 decide them on their merits.

  This also matters beyond the copy lane. A `restated-upstream-fact` detector of the kind proposed
  in #3525 would inherit this carve-out, and restated facts live disproportionately in exactly the
  distilling files version 3 declined wholesale, so the broad reading would have suppressed the new
  lane before it shipped.

## [0.4.2]

### Changed

- **`audit`: `check-stamps.sh` collapses a duplicate branch in `from_label()`.** The `--*` arm and
  the fallback arm of the three-way conditional printed the character-identical `(from %s)` string,
  so the split carried no behavior. The two arms are now one. Verified over an executed 25-case
  input matrix (flag forms, config-layer paths, format-string hazards, whitespace, multi-arg and
  no-arg calls): old and new outputs are byte-identical everywhere, and the 71-case suite passes
  unchanged.

## [0.4.1]

### Fixed

- **`audit`: the two config probes broke on any install path containing a space.** Both expansions
  were unquoted, so an install under a path with a space in it (a Windows profile directory named
  `<First Last>`, a macOS `Application Support` tree) word-split into two arguments, the script was
  never found, and the guard short-circuited to `detector unavailable` on scripts that are present
  and working. Reproduced by copying a detector into a directory whose name contains a space:
  unquoted renders `detector unavailable`, quoted renders the config, and on a space-free path both
  render it. Both the guard run and the data run are quoted now, matching the form
  `firecrawl:update` already ships.

  Quoting changes the literal command string, and Bash permission rules are globs over that literal
  string, so the existing `Bash(${CLAUDE_SKILL_DIR}/scripts/list-corpus.sh:*)` and
  `Bash(${CLAUDE_SKILL_DIR}/scripts/check-stamps.sh:*)` rules no longer match the quoted
  invocations. A companion quoted rule is added for each. The unquoted rules are kept, because the
  audit flow's own steps 1 and 3 still invoke both scripts unquoted. Each pair names one script
  under the same `${CLAUDE_SKILL_DIR}` anchor with the same `:*` argument scope, so this authorizes
  nothing the plugin could not already run.

### Changed

- **Both config probes adopt the pipefail-proof filtered-probe shape, on shape rather than on an
  observed failure.** `list-corpus.sh --show-config` emits 7 lines against a `head -10` cap, so
  `head` never closes the pipe early, and `check-stamps.sh --show-config` is piped into `tail -3`,
  which drains its input and cannot raise SIGPIPE at all. Both were verified by execution in three
  states under both `pipefail` settings and neither showed any difference: **these were latent by
  shape, not live defects, and nothing observable is fixed here.** The change is that a later
  `--show-config` growing past ten lines would silently start asserting `detector unavailable`
  under a correct detector, which is exactly what happened to `ai-slop:audit`. Confirmed by
  substituting a 500-line detector: the old shape renders 10 lines plus the token under `pipefail`,
  the new one renders 10 lines. The filter pipelines now sit in a brace group closed by `:`, the
  shape `docs-hygiene` 0.21.23 and `code-tidying` 0.14.13 established.

## [0.4.0]

### Changed

- **The version-3 re-score is done, and the measurement carries forward unchanged.** Version 3's
  own rule blocked every precision figure, and with it every class's fix eligibility, on a table
  pinned to version 2. All ten golden cases were re-judged by a three-judge panel each, thirty
  judges in independent processes, cases relabelled so no directory name or path reached a judge.
  Each saw the candidate passage, the fetched source, the whole containing file and the rubric,
  per the version-3 dispatch; none saw the case's `expected.json`, the fingerprint figures, or
  another judge's verdict. The deterministic layer was re-run alongside and reproduced every
  containment, jaccard and matched-span figure the fixtures record.

  Result: **8 tp / 0 fp / 0 fn / 2 tn, precision 1.00, recall 1.00**, the table version 2
  recorded, now pinned to version 3. Every panel unanimous, **no verdict moved.** `c04` is the
  only case whose attribution reaches grading, so it is the only one C3's stated scope could have
  moved, and all three judges took the new test where version 2 left it: the derivation is one
  lift inside otherwise-original material, so a `See also` bullet two sections below understates
  its scope and C3 passes.

  **No class becomes fix-eligible, for the reason that was already there.** Every class measures
  1.00 against the 0.95 bar and every class sits below `min_n_per_class` 10 (n = 2, 5, 1, 2). The
  re-score lifts the rubric-version block and leaves the class-size one standing, which is what
  keeps the sweep in #3465 report-only.

### Fixed

- **The rubric carried its own answer key, and every judge read it.** Version 3's version-history
  paragraph recorded the expected tally, the panel size, and an enumeration of which golden case
  turns on which criterion, including the one case the scope change exists to restate. The
  pipeline inlines the whole rubric into every judge prompt at the judgment step, so all thirty
  judges in the re-score above read the prediction before grading, and that run had to withdraw
  its claim of a blind panel. Found by that run's own fresh-context verifier, which returned FAIL
  on the method while confirming the arithmetic.

  The paragraph was written to keep the figures from sitting under a cloud they did not deserve.
  Putting it in the file judges read at judgment time is what made a blind measurement against
  that rubric impossible. The prediction and the enumeration are changelog material and now live
  here; the rubric keeps the criteria, the carve-outs, the scope rule, the worked examples and the
  tier table, and says explicitly that a judge should be able to read all of it and still not know
  the answer.

  **The verdict was tested against the leak rather than assumed safe.** `c04` was re-judged by a
  second three-judge panel against the same rubric with the version-history preamble removed and
  every criterion, carve-out, scope sentence and worked example intact. All three returned STANDS
  with C3 PASS on the same scope-mismatch reasoning. The leak did not drive the verdict; the claim
  that a fully blind panel produced it is still withdrawn.

  **A second leak of the same kind sits in a fixture and is deliberately NOT fixed here.** The
  `source.md` shared by `c08`, `c09` and `c10` announces itself as "the shared basis for the three
  adversarial synonym-rotation cases", naming them and asserting the local text is a rotation,
  which pre-answers C1 and C2 for nine of the thirty judges. That line is inside the text the
  fingerprint module compares, so removing it moves every containment and matched-span figure
  those three cases record. **The fix and a re-score are one atomic change**, and splitting them
  would leave a recorded measurement that no longer reproduces from its own fixtures. It is filed
  for the round that next re-scores rather than taken now.

  Two smaller limits, recorded rather than worked around. Four case bodies state their own intended
  answer (`c06` and `c07` open "A hard negative", `c08` and `c10` open "Adversarial case"), and
  version 3 requires the judge to read the whole containing file, so those judges saw it;
  withholding it would mean editing a fixture. And `c07`'s `expected.json` explains the case as a
  C1 failure while also recording that the owned-content carve-out applies, which the rubric's own
  order of evaluation makes exclusive. All three judges declined it at the carve-out, which is what
  that order requires. The route differs, the recorded answer does not, and neither the fixture nor
  the rubric was changed to match the run.

### Added

- **The evidence-tier contract now covers a vendored-snapshot basis.** Every tier row gated on
  either a fetched source or no source at all, and the sweep hit a third case the table could not
  express: a finding compared against an in-repo copy of upstream, carrying a declared upstream ref
  and a sync date, reached because every live fetch rung failed. Strong provenance, weak currency.
  It happened at `plugins/playwright/skills/playwright/reference/test-generation.md:80`, where both
  candidate upstream URLs returned 404 and only the committed baseline remained.

  Such a finding now caps at `source-fetched-similar`, records `source.route: vendored-snapshot`
  together with each live fetch that failed and how, and is **never fix-eligible**. The reason is
  the plugin's whole subject: fix eligibility rests on current upstream state, and a snapshot
  cannot establish it. Stale evidence licenses no edit. The tier borrow is declared deliberate
  rather than left to read as accurate, since `source-fetched-similar` is worded for a source that
  was fetched and this one was not; the recorded route is what keeps the report honest about the
  difference. The follow-up is human: re-run the candidate when upstream is reachable or the
  snapshot re-syncs, rather than holding the finding open.

- **The modal "may" is no longer read as a month name.** `may` is a month and an ordinary English
  modal verb, and both stamp detectors matched it bare, so prose like "the first read may raise a
  permission prompt" became a stamp candidate whose date could not be parsed and landed in the
  declined bucket, indistinguishable to a reader adjudicating that bucket from a real stamp the
  parser failed on. **19 of the 24 month-name declines carried the word**, measured over 1,352
  files at `--as-of 2026-08-28` on this branch's head.

  That figure is tree-dependent and three different numbers for it appeared during this change,
  which is worth recording rather than tidying away. An earlier draft said 17 of 22, measured
  correctly against a branch base that was two commits behind `main` and therefore missing merged
  changelog entries whose own prose contains the modal; repairing the base moved it to 19 of 24.
  The script comments said 13, which matched no tree. Both are corrected. The lesson is the same
  one 0.3.2 records about this file: a count taken over a corpus that includes this repository is
  a reading at a commit, not a constant, and it needs the commit attached or it will not
  reproduce.

  `may` counts as a date when a digit sits beside it, since every date form has one and the modal
  does not, **or** when the original line capitalizes it. The other eleven months still match bare,
  because over-reporting into a bucket a human reads is the safe direction and this fix must not
  trade it for under-reporting.

  **The first version of this fix did trade it, and three independent reviewers caught that.**
  Requiring a digit made a digitless stamp vanish: `Verified this May` and `Checked last May
  against the vendor page` stopped matching anything, and the loss was *upstream* of the declined
  bucket rather than inside it: `keyword_window()` returned empty, the caller dropped the line
  before classification, and `is_stamp()` did the same to the inventory. Not declined, not
  inventoried, gone. `Verified in June` was still declined and still visible, so the same shape got
  two different treatments purely because of the modal collision.

  The capital `M` is what fixes it. Both scripts lowercase before matching and so discard the one
  signal that separates these in edited prose. The rule now lives in a named `may_form()` carried
  at all three sites rather than three copied regexes.

  **The case signal was measured on this corpus, not assumed.** At `3c538bcc`, over 1,352 files:
  1,458 lines carry a lowercase `may`, overwhelmingly the modal; 24 carry a capital `May`, of which
  **14 are month dates and 10 are capitalized modals** in table cells, bullets and sentence
  openings; and 34 carry an ALL-CAPS `MAY`, of which **none is a date**. They are permission
  modals. So two costs are accepted knowingly.
  A capitalized modal opening a sentence or a cell now reads as a month when a stamp keyword sits
  in its window, which over-reports into a bucket a human adjudicates. And ALL-CAPS defeats case, so
  a digitless `MAY` date stays invisible; buying it back would mean reading `MAY` as a month, which
  on this corpus means 34 false candidates for a form nobody writes. Both are pinned by tests,
  including one named for the over-report so it is not rediscovered as a bug.

  **A third cost is recorded and left rather than chased.** `may_form()` returns on the digit
  branch, so `RSTART` belongs to that match; when a digit-adjacent `may` sits beyond the window and
  a capital `May` sits inside it, the caller rejects the out-of-window digit match and never
  consults the in-window capital. Appending a stray `7 may` to an otherwise valid line therefore
  removes its candidacy, which is under-reporting, the direction this fix exists to prevent. No
  corpus line has that shape. Returning the leftmost of the two matches would fix it; trying the
  capital branch first only mirrors the bug, so the obvious one-line swap is not a fix. Both
  scripts inherit it
  identically, so their cross-script agreement assertion is blind to it, exactly as it was to the
  original regression. Recorded at the rule so the next reader is warned rather than surprised.

  **The suites could not have caught this, which is the part worth keeping.** They assert that both
  scripts return the same count over a shared fixture, an assertion that passes when both are
  equally wrong, which is exactly what happened. A cross-implementation agreement test detects
  divergence and is blind to a common error, and a shared definition is what makes a common error
  likely. The new cases pin a **non-zero** expected count in both suites, so agreement is now
  backed by a known answer rather than by two implementations nodding at each other.

  Corpus effect of the correction, **at `3c538bcc`**: none. Candidates, parsed, declined and
  findings all unchanged at 527 / 499 / 28 / 0, the two JSON products byte-identical, because the
  corpus carried no digitless-May stamp at that commit. The regression was latent there and real in
  principle.

  **It stopped being latent one commit later, and this entry is why.** The paragraph above quotes
  `Verified this May` as an example of the shape, inside a `verified` keyword window, in a file the
  corpus scans. So from the commit that documents the fix onward the corpus does carry a
  digitless-May stamp, the one written to explain that it carried none. Measured at `a827aa58`:
  529 / 499 / 30 / 0 post-fix against 528 / 499 / 29 / 0 pre-fix, an effect of +1 candidate rather than
  none.

  That is the fourth time on this branch that prose about a detector has moved what the detector
  reports, after the stale Phase 6 baseline, the figures that went stale as the entry describing
  them was written, and a count that changed when the branch base was repaired. The rule this file
  keeps relearning is the one it already states: **a count over a corpus that includes this
  repository is a reading at a commit, and it needs the commit attached or it will not reproduce.**
  Every figure in this entry now carries one.

  Three sites changed, not two: both detectors and **the classifier in `check-stamps.sh`**, which
  a single-site fix would have missed and which decides the decline reason a human then reads.
  `check-stamps.sh` and `extract-breadcrumbs.sh` change together and their suites now assert the
  agreement over a shared fixture, because a previous fix in this area landed in one script and
  needed a follow-up commit to reach its sibling.

  Over 1,352 files: declines 45 to 28, month-name declines 22 to 5, 17 lines removed and none
  added. **`parsed` is unchanged at 499 and `findings` unchanged at 0.** Those two are the numbers
  the conclusion rests on: they say no real stamp was reclassified in either direction and none
  had been masked. A real `May 2026` stamp is still detected in both month-first and day-first
  forms.

  Two adjacent false positives are deliberately left in place and recorded rather than fixed:
  `SC2034` read as a bare year, and `read` matching inside `cache_read_input_tokens`. Both have a
  different root cause (token boundaries, not the month list), and both plausible fixes push toward
  under-reporting: a year-boundary fix shifts `RSTART` into the window machinery two prior commits
  tuned, and excluding `_` from the keyword boundary would stop matching a real stamp that exists
  today: `plugins/work-items/skills/track/actions/add.md:104` carries `"last_checked":
  "2026-04-08"`, which parses now and would be lost. That exhibit is named because the first draft
  of this entry cited an invented one; the verifier checked the repo, found no such token, and
  supplied the real line. The conclusion held, the evidence for it did not.

  The bare-year bucket needs its own designed pass rather than a boundary tweak bolted onto a
  word-sense fix. Of its 23 declines, a token-boundary change repairs exactly one: the rest carry
  years that are already token-boundaried, among them an issue number `#1941` and a glob example
  `photos [2024/**`.

- **The `not-found` searched-surfaces listing is recorded as prose-only and unenforced.** Three
  separate requirements say a run must list every surface it searched before concluding no source
  exists. Nothing checks that: `emit-findings.sh` projects no `searched` array and no budget block,
  and the relay boundary withholds `not-found` findings from the file entirely, so a listing that
  omits a rung is indistinguishable downstream from a complete one. Rather than leave three
  requirements reading as though something enforced them, the docs now say a run's listing is that
  run's own claim and never validation evidence that no source exists, and name what an
  implementing change would need. This repo's house style prefers a recorded limitation to an
  asserted capability.

- **The fix contract warns that a corpus file can be a generator's rendered output.** The sweep
  found one whose authoritative home is `docs/native-surfaces/records.json`, outside the markdown
  corpus, with its rendering marked never-hand-edit. A fix applied to the rendering would edit a
  file its own header forbids editing, and the next regeneration would overwrite it. Dispositions
  now say to check the file head for a generated-output marker and route to the human naming the
  generator's input as the real fix site. No script enforces this check.

## [0.3.2]

### Fixed

- **The window fix landed in one of the two scripts that share the definition.**
  `extract-breadcrumbs.sh:is_stamp` still sliced the keyword window at exactly its length after
  0.3.1 fixed `check-stamps.sh:keyword_window`, so the two disagreed about what a stamp candidate
  is while the audit flow passes the extractor's output to nomination. Measured across every file
  the 0.3.1 fix newly parsed, **five** were short a stamp line the extractor should have
  inventoried: `docs/CLOUD-SESSIONS.md` (3 against 4),
  `docs/conventions/loop-lane/README.md` (4 against 5),
  `docs/topics/fresh-eyes-checkpoint-audit/design/design-resolution.md` (1 against 2),
  `plugins/context-usage/CHANGELOG.md` (4 against 5), and
  `plugins/session-flow/CHANGELOG.md` (7 against 8). All five agree now.

  An earlier draft of this entry said three, because it sampled five of the seven affected files
  and reported the differences it happened to catch as the total. The number here comes from
  sweeping all seven against both versions of the extractor.

  `docs/CLOUD-SESSIONS.md:320` is the worked case, and it is worse than the 0.3.1 one rather than
  a repeat of it. Its date begins at offset 60 of the 60-character window, so the cut left a bare
  `2` and **no** form matched, not even the bare-year fallback that at least kept the 0.3.1 case
  visible in the declined bucket. The line did not decline; it left the inventory entirely, which
  is the quieter failure of the two.

  The same slack-and-start-boundary rule now applies in both: slice `wlen + 9`, require every
  match to begin at or before `wlen`. A regression test pins the real corpus line, with a negative
  control at offset 64 confirming the added slack does not admit a date that starts outside the
  window.

  One property of `is_stamp` is worth recording, because it masked this and will mask the next
  attempt to reproduce it: the function rescans from each keyword in turn, so a line carrying a
  second keyword beside its date (an `as-of` immediately before it, say) matches there regardless
  of what the first window truncated. A fixture written to exercise the boundary must carry
  exactly one keyword, or it passes against the unfixed script and proves nothing. Two fixtures
  written the other way did exactly that here, and a third placed the date by eye rather than by
  measurement; only lifting a real corpus line verbatim produced a genuine red.

  That sentence is also why this paragraph names no literal date. An earlier draft of it quoted
  one as an example of the shape, and the corpus run then reported this changelog as carrying an
  expired stamp, one day over. Prose *about* stamp syntax is indistinguishable from a stamp to a
  mechanical detector, and this file is inside the corpus it documents.

- **The review dispatch could not execute rubric v3 either.** 0.3.0 gave the judge the containing
  file and left the reviewer, which runs when `accuracy.review_agents > 0`, holding only the
  passage, the source text, and the quoted grades. Its job includes checking the C3 grade and
  whether a carve-out was missed; C3 is graded across the file and carve-outs 1, 4 and 5 are
  file-level. A reviewer without the file either declines the check or waves through an
  unsupported C3 PASS, and review is the last stage before fix eligibility, so waving one through
  is what puts an unsupported finding in reach of an automatic edit. The review prompt now carries
  `LOCAL FILE:` on the same terms as the judge prompt.

## [0.3.1]

### Fixed

- **A conforming ISO stamp was declined as a bare year, and a declined stamp is never
  expiry-checked.** `check-stamps.sh` sliced the keyword window at exactly its length (60
  characters, 30 after `read`), which cut through any date that started inside the window but ended
  past it. At `docs/upstream/aihero-course.md:127` the window ended mid-date: `as-of 2026-08-17`
  was read as `2026-08-`, the ISO test failed on the fragment, and the bare-year fallback then
  matched the `2026` it left behind. Declining routes the line into the reported `declined` bucket
  and skips it, so the one thing the script exists to do, compare the date against the currency
  window, never ran on a date that parses perfectly well, and the output said only that the stamp
  date went unparsed.

  The window is now a distance from the keyword rather than a cut through the text. The slice
  carries nine more characters, one short of the longest form the tests match, and every form must
  begin at or before the window length, so the added slack lets a date finish without admitting one
  that starts outside the window.

  Corpus effect at `--as-of 2026-08-28` over 1,352 tracked files, stated as the delta because that
  is the part that stays true: **+7 candidates, +7 parsed, declined unchanged** (month-name and
  bare-year trading 2, as the two below flip), **expiry findings unchanged at 0**. Absolutes
  measured at `fb11cf6a` are 538 to 545 candidates and 493 to 500 parsed, against 45 declined.

  **Those absolutes will not reproduce at another commit, and the reason is worth more than the
  numbers.** This changelog is inside the corpus it measures, so each paragraph added here creates
  new stamp candidates and moves the totals. The figures first published in this entry were taken
  before the entry itself was written and were already stale by the time it shipped: a smaller,
  quieter instance of exactly the staleness 0.2.1 was written to correct. The delta is the durable
  claim; an absolute needs the commit it was taken at, and even then only holds there.

  Two of the seven newly parsed stamps had been declined as bare years
  (`docs/upstream/aihero-course.md:127`,
  `plugins/context-usage/reference/cloud-headless-capture.md:78`); the other five were not detected
  as candidates at all, because truncation left nothing date-shaped in the window. None of the seven
  is expired. The oldest is 40 days, and the oldest parsed stamp anywhere in the corpus is 142 days
  against a 180-day window, so no lapsed stamp had been hidden by this.

  Two new declines appear, both instances of the separate `may` false positive, where the month-name
  test reads the ordinary English word as a month name: `plugins/planning/skills/interview/SKILL.md`
  at line 117 and `plugins/repo-hygiene/skills/clean/context/git-branch-cleanup.md` at line 42. In
  each the word starts inside the window (at offset 60 and 59) and the old slice cut it after one
  character, so the same truncation that hid the ISO dates had been hiding these. That defect is
  untouched here, and reproduces identically on the previous script: it over-reports into the
  declined bucket, which is the direction that stays visible to a reader, and is left for its own
  fix.

  Patch rather than minor: no flag, no output shape and no configuration changes. The counts move
  because the existing expiry check now reaches stamps it had been dropping.

## [0.3.0]

### Changed

- **Rubric version 3: version 2 never said at which scope C3 is graded.** Applying the rubric to
  a real corpus passage surfaced it. Two readers reached the same verdict on
  `plugins/dometrain/skills/grounding/SKILL.md:50-64` at `d7e391da` (containment 0.589, a
  142-token matched span against `Dometrain/mcp@master` fetched 2026-08-28) and disagreed on which
  scope produced it. Under version 2 both readings were available and they resolve in opposite
  directions: grade C3 and C4 both at the file and a majority-adapted file *that carries adequate
  file-level attribution* clears twice; grade both at the span and a well-attributed derived file
  stands every time.

  Version 3 states it: **C3 is graded outward across the whole file, C4 on the passage.** What C3
  tests is whether the attribution's declared scope matches the derivation's. File-scope
  attribution discharges C3 when the derivation is file-wide, and does not when one lift sits
  inside otherwise-original material, where the header understates and the reader misallocates.
  This is a substantive addition, and version 2's "a bare link at the bottom of a long file does
  not attribute a specific paragraph in the middle of it" cuts against it. **C4's half is only
  written down**: its worked examples and its closing replacement test were already
  passage-scoped, so nothing about C4 changes.

  The rejected reading is worth recording because it is the one a judge reaches for: "the
  attribution exists and is complete." That is not the test. It would let a single lift into an
  otherwise-original file escape C3 on the strength of a header line about something else.

- **The judge dispatch could not execute the new rule, and now can.** `reference/nomination.md`
  handed each judge the local passage, the fetched source, and the rubric, never the containing
  file. A C3 graded across the whole file is unanswerable from that, and both the rubric and the
  judge prompt instruct UNKNOWN when the text to quote is absent, so a *conforming* judge under
  version 3 would have graded C3 UNKNOWN on every candidate, stopping every verdict and routing
  every run to the human. The motivating case proves it: the attribution that clears it sits about
  35 lines above the passage. The dispatch now supplies `LOCAL FILE:` and says which criteria are
  graded against which input. Blindness in this panel means blind to the pipeline's own suspicion,
  meaning the fingerprint numbers, the nomination's reasoning and the other judges, never blind to
  the material a criterion is defined over. The lens-diversity stance that read for "whether the
  attribution present already discharges the obligation" was pointing judges at the reading
  version 3 rejects, and now reads for scope match.

  Carve-outs 1, 4 and 5 are file-level judgments too, and were under-supplied by the
  passage-only dispatch before this change. That gap predates version 3; it is closed by the same
  fix.

- **The measurement version 2 stands on does not carry forward.** This file's own rule is that a
  criterion change invalidates any measurement pinned to the prior version, and version 3 adds a
  scope-match test to C3 that can decide a case either way. **The golden set must be re-scored
  against version 3 before any precision figure is cited against it**, and no class becomes
  fix-eligible on a measurement pinned to a superseded rubric. Version 2 took the one exception to
  that rule on the argument that it changed no criterion's substance; version 3 cannot make that
  argument and does not try.

  Said plainly so the figures are not left under a cloud they do not deserve: **no current golden
  case appears to turn on the scope question.** Seven carry no attribution anywhere, one is
  declined at a carve-out before grading, one fails C1, and the single case with attribution is a
  lift inside an otherwise-original file, which resolves identically at either scope. The re-score
  is expected to reproduce 8 tp / 0 fp / 0 fn / 2 tn. It is still required, because the rule keys
  on a criterion changing rather than on a recorded case flipping, and inventing a second, weaker
  exception ("substantive change, but the set does not happen to exercise it") to save a ten-case
  re-score that costs nothing is the bad trade.

## [0.2.1]

### Fixed

- **The Phase 6 corpus baseline is stale: it reports Phase 3 figures.** The 0.2.0 entry records
  1,347 tracked files after carve-outs, 525 stamp candidates, 482 parsed, 43 declined, 0 expired,
  oldest parsed stamp 2026-04-08. All six reproduce exactly at `33dccc59`
  ("corpus, breadcrumb, and stamp scripts, Phase 3 part 1", the commit that introduces
  `list-corpus.sh`), clean tree, running the scripts as they existed there. They were then carried
  into the Phase 6 paragraph several commits later without re-measuring, so a paragraph presenting
  itself as the Phase 6 measurement reports a Phase 3 one.

  The current baseline, at `619199ee` with `--as-of 2026-08-28`: **1,352** tracked markdown files
  after carve-outs (1,395 considered, 43 declined at path level), **535** stamp candidates,
  **491** parsed, **44** declined at stamp level (20 month-name forms, 24 bare years), **0**
  expired at the 180-day default, oldest parsed stamp 2026-04-08 at
  `plugins/work-items/skills/track/actions/add.md:104`, and 9 findings at a 60-day window.
  `list-corpus`'s path-level `declined: 43` and `check-stamps`'s stamp-level `declined: 44` count
  different populations and are not an inconsistency.

  **Two of those figures are date-relative and expire**, which is why the as-of date is pinned
  beside the commit rather than left implicit. `0 expired at the 180-day default` holds only
  until 2026-10-05 on the current oldest stamp, and `9 findings at a 60-day window` moves daily.
  `check-stamps.sh --as-of` reproduces both at the recorded date. A baseline recorded without one
  is the same staleness this entry corrects, one turn later.

  **The delta is not what a first reading of it suggested.** It is not `main` moving across #3467
  to #3469: those three contribute **+1 in total**, one added file in #3468. #3467 adds 20
  markdown files and contributes **zero**, because every one lands under `evals/fixtures/golden/`
  inside the excluded tree, which is why it raises `considered` by 20 and the fixture decline
  from 3 to 23 while leaving the corpus untouched. The rest of the gap is the four months of
  corpus growth between Phase 3 and now. Separately, `.claude/provenance.json` is first tracked in
  `d7e391da`, so the `excluded_paths` layer postdates the figures in the 0.2.0 paragraph.

  **A note on how the wrong diagnosis was nearly recorded instead**, because the method matters
  more than this particular number. A first pass replayed the carve-out filter across 60 commits
  reachable from `main`, found 1,347 at none of them, and concluded the figure came from no commit
  at all. The originating commits sit on the pre-squash build branch, which the squash-merge made
  unreachable from `main`; the reflog held them throughout. A history replay bounded at a squash
  boundary cannot answer "does this number come from a commit", and reporting that it can converts
  a missing sample into a false negative.

## [0.2.0]

### Added

- **Rubric version 2: an inverted polarity in C3 and C4, caught by blind adjudication.** The
  verdict rule says a finding STANDS only if all four criteria PASS, and it says so three times.
  But C3 and C4 were phrased as questions whose intuitive "yes" is exculpatory, namely "is the
  attribution adequate" and "does the text transform", and their worked examples labeled that
  exculpatory answer PASS. Read literally, the two halves of the file contradicted each other and
  **no finding could ever stand**.

  Nothing measured was wrong: the version-1 run and the independent blind pass both graded on the
  operative verdict rule rather than the labels, and both returned the same eight positives. The
  defect was in what the file told the next judge to do. Both criteria are now phrased in the
  negative so all four point the same way, the four worked-example labels are corrected, and the
  polarity is stated once, explicitly, at the head of the criteria section. Version 2 carries the
  version-1 measurement forward and says why, which is the single exception to this catalog's own
  invalidation rule.

  Worth recording how it was found: three review passes and a self-check had read this file
  without noticing. What surfaced it was asking an agent to actually apply the rubric with the
  expectations withheld, the first reader with no way to infer the intended answer.

- **A contested class the golden set records rather than settles.** Case `c10` is a copy rotated
  until no five-word window survives. The pipeline classed it `near-verbatim` at tier
  `source-fetched-similar`, on the grounds that a source was fetched and compared; the blind
  adjudicator classed it `paraphrase` at `llm-suspected`, on the grounds that zero lexical
  evidence is available to a reader who does not already know it was rotated. Both readings are
  defensible under the current tier table, which is the finding: a rotated copy with a fetched
  source fits neither tier cleanly. The practical stakes are nil today, since both tiers are
  report-only and neither is fix-eligible, so the disagreement is recorded here and carried to
  the growth round rather than resolved by picking the answer that flatters the score.

- **The golden set, the first measurement, and the loop that grows it.** Ten synthetic cases under
  `skills/audit/evals/fixtures/golden/`, one directory each carrying `case.md`, `expected.json`,
  and the `source.md` the case is judged against, so every case runs offline: the source is served
  to the fingerprint module directly and the fetch stage is short-circuited rather than mocked.
  Coverage is two verbatim positives, five near-verbatim, one paraphrase, and two hard negatives:
  a quoted-and-cited excerpt, and the paraphrase-styled-never-copied distractor, which is the false
  positive this detector is most likely to produce. Every fixture describes the same fictional
  build tool the earlier fixtures use. A golden set holding real copied prose would make this
  repository carry the defect the plugin exists to find, in the one tree its own scan is
  categorically forbidden to read.

  **The gate decision table**, from `score-golden.sh` over the run recorded at the same date.
  Classes are the scorer's own grouping: a case's class is its first expected finding's class, and
  a hard negative groups as `negative`.

  | Class | n | Precision | Recall | Gate outcome |
  |---|---|---|---|---|
  | `verbatim` | 2 | 1.00 | 1.00 | report-only (n=2 below `min_n_per_class` 10) |
  | `near-verbatim` | 5 | 1.00 | 1.00 | report-only (n=5 below `min_n_per_class` 10) |
  | `paraphrase` | 1 | 1.00 | 1.00 | report-only (n=1 below `min_n_per_class` 10) |
  | `negative` | 2 | n/a | n/a | report-only (n=2 below `min_n_per_class` 10) |
  | *overall* | 10 | 1.00 | 1.00 | 8 tp, 0 fp, 0 fn, 2 tn, 0 declined |

  **Every class ships report-only, and that is the gate's arithmetic rather than a shortfall.** Ten
  cases across four groupings cannot put any class at n=10, so no class is fix-eligible at v1 and
  the precision column decides nothing yet. The numbers were not tuned to change that and the gate
  was not lowered to meet them: gates bind fix eligibility and release readiness only, never what
  the report shows. `verbatim` and `near-verbatim` reaching n=10 at or above the 0.95 bar is the
  named exit condition of the first growth round. At n near 10 that bar behaves as a ratchet rather
  than as a statistic, since one error demotes a class, and that is accepted.

  **What a perfect score here does and does not establish.** It does not say the detector is
  accurate on a corpus. Ten cases were authored at chosen points on the separation curve, and in
  this first round the agent that wrote the expectations is the agent that ran the pipeline, so
  recall is measured against expectations written by the same hand. What it does establish is a
  floor: the deterministic half is genuinely measured, not asserted, and the run would have failed
  the set on any contract violation: a paraphrase promoted to `fingerprint-confirmed`, a hard
  negative that fired, a span the scorer could not overlap. The adjudication loop below is what
  breaks the circularity, because a case converted from a rejected finding is a case nobody
  authored to pass. One limit of the tally is worth stating so it is not read as broader than it
  is: `score-golden.sh` matches on class equality and span overlap and never compares tiers, so
  tier fidelity is pinned by the two new eval cases rather than by this table.

  An independent blind pass was attempted and did not land. A separate agent was given the ten
  `case.md` and `source.md` pairs and the rubric, with the expectations and every lexical
  measurement withheld, so that its verdicts could stand as the run instead of the author's. It
  completed, but no channel was available to retrieve its per-case verdicts, so nothing it produced
  contributed to the table above and the figures are single-agent. Recorded as an open item rather
  than quietly dropped: the first growth round should re-run that pass and record whether a blind
  judge clears both hard negatives, since the distractor in `c07` is the case most likely to
  separate an independent judge from this one.

  **The adversarial synonym-rotation probe (design thread T15) returned a real answer.** Cases c08,
  c09 and c10 share one source page and differ only in rotation density, which makes density the
  single variable. At roughly one substitution every nineteen words the copy is untouched:
  containment 0.473 with a 22-word span, both limbs of the separation rule firing. At one every
  nine words the span limb dies and containment alone carries it: 0.413 with a longest span of 10,
  below the 15-word floor. At one every four words nothing survives: containment 0.0, no matched
  spans, against a source that was fetched and identity-checked, which lands the finding at
  `source-fetched-similar`, a human report, not fix-eligible, and deliberately not
  `llm-suspected`, because a source was in hand.

  Three consequences, recorded rather than acted on. Both limbs of the rule are needed: dropping
  either one loses c09. Word-shingling is evadable by an author who intends to evade it, and no
  value of `min_containment` above zero recovers a passage with zero matching shingles, so the
  answer is not a different number on this axis, which is why the constants were left at the
  bundled 0.3 and 15. And c09's containment only clears the threshold because the copy dominates a
  short file; the same rotation inside a long host file would dilute containment toward noise while
  the 10-word spans stayed under the floor, which is the dilution the span axis was added to
  survive and which rotation now defeats. A related note for fix mode: c09's eight matched spans
  are too fragmented to fence an edit against, so `fingerprint-confirmed` is not by itself evidence
  that a fix is applicable.

  **One measured behavior in the quoted-and-cited negative, found blind and then fixed.** The
  blockquote always stripped to nothing, as designed, but a 12-word residue survived at local lines
  19-20 because that fixture's inline quotation opens on one line and closes on the next, and the
  inline-quote stripper worked one line at a time: the opening mark is unpaired on its own line and
  was left in place rather than swallowing the rest of it. `c06` still cleared, the residue sitting
  far below both thresholds with carve-out 3 covering it, and this entry first recorded the gap as
  an accepted measurement. The blind adjudication pass rejected that reading, and it was right to.
  Hard-wrapped prose is ordinary markdown, so the clearance was luck rather than design: the same
  wrapped quotation carried a few words further would have cleared the 15-word span floor and
  fired, on a passage that is quoted and attributed. Inline stripping now runs over the paragraph
  rather than the line. The paragraph is also the bound, since a blank line, a fence delimiter or a
  blockquote line resets the open-quote state, so an unpaired mark or a stray apostrophe still
  cannot reach past the block it sits in, which is the conservatism the per-line behavior was
  protecting. Stripped characters are blanked in place and newlines are kept, so the line count and
  every reported line offset survive untouched and the fix step still has spans it can fence an
  edit against. Measured: `c06` moves from containment 0.100, jaccard 0.045 and a 12-word longest
  span to containment 0.031, jaccard 0.012 and a 7-word longest span, and the other nine golden
  cases do not move at all. The 7 words that remain at line 20 are not quotation residue but the
  citation URL matching the source page's own canonical-location line, and they stay in on purpose:
  a URL naming the source is evidence of attribution rather than of copying. Carve-out 3 keeps its
  reason to exist, because a stripper that follows quotation marks still cannot see a borrowing
  that carries none.

  **Widening the pairing scope exposed two further defects, both caught by review rather than by
  the suite, and both fixed here.** They are recorded because each one is a case of a fix making a
  latent bug reachable, which is the failure mode a widened scope invites.

  First, the closing scan had no word-internal apostrophe guard, though the opening mark has had
  one all along. A single-quoted excerpt containing a contraction closed at the apostrophe in
  "doesn't", leaving the rest of the excerpt in the token stream. Measured on a five-line fixture:
  ten words of quoted upstream text survived, close enough to the 15-word floor that a slightly
  longer excerpt would have fired the separation rule, which is precisely the false positive the
  stripper exists to prevent. The closing scan now skips apostrophes with word characters on both
  sides. The predicate is both-sided rather than the opening guard's one-sided test, because a
  legitimate closer nearly always follows a word (`...opts in explicitly'`) and the one-sided form
  skipped every real closer, stripping nothing at all.

  Second, and the worse of the two, the opening guard tested only whether a word character preceded
  the mark. A possessive following markup, `` `Location`'s ``, `(FILE.md)'s ``, forms this
  repository's own prose is full of, therefore opened a phantom quotation. That was survivable
  while the closing scan stopped at the next contraction; once pairing learned to skip those, the
  phantom ran to the next stray mark instead. Measured across 1,393 tracked markdown files, it
  blanked 16,031 characters in the worst case and whole paragraphs of original prose in 32 of them.
  **Over-stripping hides real copies, so this was the false-negative direction and the more
  dangerous one.** The guard now tests the position: an apostrophe opens a quotation only at the
  start of a paragraph, after whitespace, or after an opening bracket.

  The corpus differential over the same 1,393 files now reports 258 differing, of which 256 strip
  LESS, recovering prose the previous behavior wrongly blanked, and 2 strip more, both in a file
  whose subject is regex quoting patterns and whose extra stripping is a genuine wrapped quotation
  being caught correctly. Line-count drift is zero across every file, and all ten golden cases hold
  their recorded values.

  **`.claude/provenance.json`, this repository's own config, carrying the fixture-tree exclusion.**
  `excluded_paths` lists `**/provenance/skills/audit/evals/fixtures/**`, and that is the whole of
  the file: the separation constants, budgets and gates stay at their bundled defaults because
  nothing measured here justified moving one. The exclusion lives in config and never in
  `list-corpus.sh`, which is the #3041 resolution: an unconditional exclusion would decline the
  fixtures under the eval harness's own config isolation and leave the eval author reading prose
  instead of results. Measured over `plugins/provenance` with the file in place: 33 considered, 10
  included, 23 declined against that one pattern with its reason named.

  **The adjudication-to-fixture loop, in `reference/dispositions.md`.** A finding the human rejected
  and a copy the audit walked past are both measurements the set does not yet contain, and both are
  lost unless they are converted. The section states the conversion in order: synthetic rewrite
  preserving the shape and never the text, the adjudicated verdict rather than the run's,
  registration in `evals.json` before the case counts as landed, and a re-score of the whole set.
  It adds the two limits that matter as it grows: a rubric change invalidates every recorded figure
  while leaving the fixtures intact, and cases harvested from a sweep are a biased estimator
  because they are the cases this detector already got wrong.

  **This run is sidecar-only.** `emit-findings.sh` was not invoked and no relay findings file was
  written, because the crosswalk rows for `rule-verbatim-copy` and the two stamp rules land
  separately. No relay file ever carries a rule id with no row behind it.

## [0.1.1]

### Fixed

- **`audit`: both `detector unavailable` fallbacks could not render.** The effective-config probe
  ended `| head -10 || echo "detector unavailable"` and the stamp-config probe ended
  `| tail -3 || echo "detector unavailable"`. `head` and `tail` each exit 0 regardless of what the
  script before them did, so a missing or broken `list-corpus.sh` or `check-stamps.sh` rendered an
  empty line under a label that reads as a detector reporting nothing to report. Verified by
  execution: with each script absent the old shapes rendered `[]` and the new ones render
  `[detector unavailable]`; with the real scripts both still render their config lines. Each probe
  now runs `--show-config` once to `/dev/null` and pipes the second run into the cap, so the `||`
  binds to the script. The double runs cost 10 ms and 17 ms measured on this repository. Every
  subcommand still begins with its `${CLAUDE_SKILL_DIR}/scripts/<name>.sh` path, so the existing
  grants cover each independently. Nothing was widened. Unchanged and pre-existing: the stamp probe
  pipes into `tail`, which `allowed-tools` does not name, though `tail` is one of the Bash tool's
  built-in read-only commands and never prompts.

## [0.1.0]

### Added

- **Five review findings fixed, each verified by execution first.** All were real:

  - **`list-corpus.sh .` reported an empty corpus.** The repository root has several spellings and
    every one means "the whole corpus", but `.` reached the directory-prefix filter as a literal
    prefix, matched no tracked path, and returned zero files with no error. On this repository
    that was 0 instead of 1,353, and it read as a clean repository rather than a broken
    invocation. Every root spelling now normalizes to the empty prefix.
  - **An explicit `"excluded_paths": []` could not clear an inherited exclusion.** Treating "no
    elements" as "key absent" left the earlier layer's value in force, so an overlay could add
    exclusions but never remove one. Presence, not emptiness, now decides whether a layer
    overrides, which is what per-key override actually requires.
  - **`emit-findings.sh` reported success having written nothing.** With `set -e` deliberately
    off, an uncreatable directory or an unwritable path fell through to the "wrote" message and
    exit 0. That is the worst failure a persistence step can have, because nothing downstream
    contradicts it: the audit says the findings are relayed and the consumer never scans a file
    that does not exist. Both writing steps are now checked, with a new exit 5.
  - **Configured separation thresholds never reached the fingerprint module.** The module reads
    no config by design, so a repository that tuned `min_containment` or `min_span_words` silently
    got the bundled 0.3 and 15, the constants that decide which findings become fix-eligible. The
    audit flow now resolves them through the cascade and passes them explicitly, and reports the
    values it used.
  - **`--show-config` did not say which layer supplied a value.** The setup skill promises
    per-value provenance and tells the operator to read it from there rather than parsing the
    layers by hand; listing the layers and the effective values separately did not deliver that.
    Each value is now attributed to its layer, to the overriding flag, or to the bundled defaults.

- **Design artifacts graduated to `docs/specs/`, contract slice pruned.** The
  `copied-external-content` contract slice was pruned before merge per the topic-docs
  contract-slice lifecycle. Its durable half graduated with history preserved:
  `provenance-type-inventory.md` (script contracts, finding record, tier enum, config schema,
  golden-set case shape, draft crosswalk rows), `provenance-capability-matrix.md`,
  `provenance-design-threads.md`, `provenance-plugin-topology.md`, and
  `provenance-convention-engagement.md`. Remaining phases 6 to 8 graduated to the work-item
  tracker. Every in-plugin pointer to the old `docs/topics/` paths was rewritten, so a script
  header names a contract that still resolves.

- **The two skills, their evals, and the leaf-name registration.** `/provenance:audit` (default
  read-only, plus explicit `fix` and `sweep`) and `/provenance:setup` (`check` by default,
  `apply` on request), with 8 and 6 eval cases and a `context/gotchas.md` recording the build's
  real failure history.

  The audit's action router keeps mutation behind an explicit argument, so a bare invocation
  scopes, judges and reports and touches nothing. The untrusted-content spine is carried in the
  fetch step, and the fix flow's pointer-liveness check cites that statement rather than
  restating it, which keeps one contract in the file instead of two wordings of it.

  The setup skill is human-invoked under the setup contract, and the reason is specific rather
  than ceremonial: config decides what the audit is allowed to ignore, so a model proposing its
  own exclusions could quiet its own findings. Its eval set pins the refusals that matter, among
  them declining to hardcode the fixture exclusion into `list-corpus.sh` and correcting the
  premise that raising a gate shortens a report.

  Eval fixtures describe a fictional build tool. A fixture that planted real copied text would
  make the plugin's own repository carry the defect it exists to find.

- **The reference artifacts, the audit's judgment half.** `rubric.md` (shipped at version 1 here,
  corrected to version 2 above before this release closed),
  `dispositions.md`, `source-fetch.md`, `nomination.md`, and `context/persist-findings.md`. Each
  is read at the step that needs it rather than preloaded, so a read-only audit never pays for
  the fix discipline and a run with no fetch never reads the fetch route.

  The rubric states its own boundary first, because the four criterion names resemble fair-use
  factors and the resemblance is misleading: the verdicts are editorial, the remedies are
  maintenance remedies, and a finding says a passage should point at its source rather than
  restate it. It never says a passage is unlawful. Carve-outs are evaluated before any criterion,
  since several of them make the criteria meaningless rather than merely satisfied, and each
  criterion requires a quoted span, with UNKNOWN available when the material needed to quote is
  not in front of the judge.

  Two shapes exist to stop a measurement from lying. Judges are blind to the fingerprint numbers
  and to each other, because a judge told the containment score turns three samples into one
  sample repeated; and the semantic-diff guard reads the before and after without the rewrite
  rationale, because an agent told why an edit was made reliably finds that the edit achieved it.
  Nomination passes union rather than intersect, since intersecting two recall-biased passes
  converts them into a precision filter and discards the recall they were spawned to buy.

  `persist-findings.md` resolves the detector-findings contract through three rungs: the `review`
  plugin's bundled copy when that plugin is installed, the publisher's raw URL otherwise, and a
  refusal to write when neither is reachable. The first rung is new against the ai-slop precedent
  and closes a real gap: fetching a contract from one organization's URL made every offline run
  report-only and pointed a portable plugin at a single publisher.

  The untrusted-content framing spine is carried inline byte-identical at both Phase 4 ingest
  surfaces, with the site tails naming what these surfaces actually attract: fetched
  documentation pages that instruct the reader to copy them, which is the case under audit rather
  than a settlement of it.

- **The five deterministic scripts, the audit's reasoning-free half.** `list-corpus.sh`
  enumerates tracked markdown minus the categorical carve-outs; `extract-breadcrumbs.sh`
  inventories the provenance signals already in a directory; `check-stamps.sh` flags expired
  verification stamps; `emit-findings.sh` projects relay-eligible findings into a conforming
  findings file; `score-golden.sh` tallies case-level precision and recall. Each was written
  test-first and observed red: 223 cases across the five, all passing.

  Three shapes are contract rather than implementation detail. The eval-fixture exclusion reaches
  `list-corpus.sh` through the config layer and never unconditionally, so the eval harness's own
  config isolation lifts it and the fixtures report real findings; making that expressible is why
  the corpus root and the config root resolve separately. Breadcrumbs are emitted per directory
  rather than per file, because a neighbor's citation is what identifies an unfenced copy's
  source. And `emit-findings.sh` enforces the relay boundary: only fingerprint-confirmed copies
  and the two stamp rules may reach a findings file, judgment verdicts are counted in `Surfaces`
  rather than dropped, and their tier names are deliberately absent from the file, since a tier
  name in the apply relay's input invites a consumer to act on a verdict this producer withheld
  on purpose.

  Two findings cost real measurement. **mawk panics at compile time on interval expressions**
  (`{0,4}`), and the panic is quiet enough that the scan simply returns nothing and the script
  still exits 0, so a whole rule silently stopped firing until the corpus run showed zero
  candidates where hundreds were expected. Every regex in these scripts uses explicit repetition
  instead. Second, **"read" is an ordinary English verb**, so at the same keyword window the
  explicit stamp verbs use, prose like "an unconfirmed read of a shipped build" became a stamp
  candidate, and `context-management-2025-06-27`, an API beta identifier rather than a date,
  became an expired-stamp finding. Narrowing the window for that one keyword dropped every such case while
  keeping the real `read <date>` forms: declined candidates fell 54 to 43 and the false finding
  went with them.

  Measured over this repository, 1,347 tracked files after carve-outs: 525 stamp candidates, 482
  parsed, 43 declined, 0 expired at the 180-day default (the oldest parsed stamp is 2026-04-08).
  The declined count is the honest report the design asks for and not a defect to tune away. The
  corpus genuinely carries month-name and bare-year stamp forms, and a parser that guessed at
  them would manufacture findings against dates nobody wrote down.

  **These are Phase 3 figures, carried into this Phase 6 paragraph without re-measuring.** They
  reproduce exactly at `33dccc59`. See 0.2.1 above for the current baseline and its as-of date.

- **The fingerprint module, the plugin's one pure library.** Word 5-shingles,
  containment, Jaccard, and contiguous matched spans between a local passage and an
  already-fetched source, behind a thin CLI. It decides nothing: it reports lexical overlap and
  the audit flow maps that evidence to a tier.

  Two behaviors are contract rather than implementation detail, both earned in the spike phase.
  Quotation stripping runs inside the module over the local text before shingling and covers
  inline quotation marks (straight and curly) as well as blockquotes and code fences, because a
  properly quoted and cited excerpt must not read as a copy and a rubric-layer carve-out arrives
  too late. Verdicts are matched spans carrying local line offsets, because whole-file
  containment diluted a real 27-word match to 0.019 on a 2,912-shingle file; the separation rule
  fires on either measure, and the spans are what a fix edits against.

  Written test-first: 21 cases, red before the module existed, with the two amendment fixtures
  named in the output (an inline-quoted excerpt that must strip to zero matched spans, and a
  real-sized file whose planted span must surface while its ratio goes to noise). An unpaired
  quotation mark is left in place rather than swallowing the rest of the line, and a
  word-internal apostrophe is not treated as a quote. The `.test.sh` wrapper exists because CI
  discovers only `*.test.sh`; without it the module would ship with no CI coverage.

- **Plugin scaffold and registration.** Manifest, README, and marketplace entry for the
  documentation-provenance audit: prose in tracked markdown that restates an externally-owned
  fact without a pointer or a conforming stamped record.

  The README carries the boundary against every adjacent owner, the config schema, the fence and
  stamped-record marker forms, and the prerequisites, including what the audit still does when web
  search is unavailable (breadcrumb-only resolution, with the rest landing on the neutral
  `not-found` disposition). The skills, scripts, rubric, and evals land in later phases; the
  contract they build against is the graduated specs under `docs/specs/provenance-*.md`, chiefly
  `provenance-type-inventory.md` and `provenance-capability-matrix.md`.

  The rubric catalog is versioned with this plugin, so a criterion or carve-out change lands here
  and invalidates any golden-set measurement pinned to the prior version.
