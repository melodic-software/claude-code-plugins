# Changelog: docs-hygiene plugin

## [6.0.10] - 2026-12-30

### Changed

- Require an automated regeneration or verification pipeline for `keep-as-derivation-cache` in `/docs-hygiene:audit-derivability`, demoting hand-maintained copies with only a recheck trigger or as-of date.

- The retirement record check also refuses a path with a control character from U+0080 to U+009F.

## [6.0.9] - 2026-12-28

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/plugin-root.mjs`.

## [6.0.8] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [6.0.7] - 2026-12-26

### Changed

- Read `config/audit-encapsulation-allowlist.tsv` before falling back to `docs/conventions/audit-encapsulation-allowlist.tsv` in `audit-encapsulation/scripts/detect.sh`.

## [6.0.6] - 2026-12-25

### Changed

- Assemble `reference/detector-findings.md` from `docs/contracts/detector-findings/README.md` at build time instead of committing a generated copy.

- Repoint retired `docs/contracts/` references to `lib/references/` and `lib/ecosystem-org-record.sh`.

## [6.0.5] - 2026-12-25

### Changed

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- Shared `detector-findings.md` synced (removed dead link to retired contract CHANGELOG); no change to this plugin's rules.

- Refresh synced contract/reference copies and links after moving 10 runtime reference docs from `docs/contracts/` to `lib/references/`.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- The verification level link in `reference/config.md` is now a full GitHub URL, so it opens from an installed copy.

- Share review-findings cell escaping, YAML scalar quoting, and repo-root stripping through `lib/review-findings-emit.awk` and pin all five emitters to one shared case table (`#23077`).

### Fixed

- The issue house style is also found in a repository that names its standards repository in `automation.json` (`conventions.standardsRepository`), not only in `docs/conventions/source-control.yaml`.

## [6.0.4] - 2026-12-24

### Changed

- The noise audit names the prohibition that opens the sentence and skips the frontmatter of files with Windows line endings. The encapsulation audit reports files with a colon or backslash in their name correctly and runs several times faster.

- A command substitution in the `detect.sh` of `audit-progressive-disclosure` ends at its first failing step, instead of running on.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.
- Split the shared setup writer into `lib/setup-apply.mjs`, `lib/setup-apply-schema.mjs` and `lib/setup-apply-repo.mjs`. Its commands, output and exit codes are unchanged.

- The detector-findings page names the skill review rules as the home of the stamped-record rule.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- The larger awk, jq, Python and Node programs that shell scripts carried inside quotes now ship as files beside those scripts; what the scripts print and how they exit stays the same.

### Removed

- The `write-for-humans` length rule that applied only on Opus 5 is gone.

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

### Fixed

- The detector-findings reference describes how `/code-metrics:audit-suppressions` now reads a suppression: the Gitleaks marker counts inside a string, a wildcard names no rule id, and a reason can stand after `:` or on the line above.

## [6.0.3] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [6.0.2] - 2026-12-23

### Changed

- Simplify the shared `setup-apply.mjs` that this plugin carries. Behavior is unchanged.

- The detector-findings reference states correctly which part of a findings file the ai-slop script writes, no longer repeats remedy counts that had gone stale, and its adopters list displays as one table.

## [6.0.1] - 2026-12-23

### Changed

- The repository root check starts fewer processes for paths that are already lower case. Its result is unchanged.

- Remove dead and duplicated code from the audit scripts, and start fewer processes per file in the progressive-disclosure scan. Output is unchanged.

- The shared detector-findings reference says ADR files are exempt from the trigger-less stamp rule because their changes go through `/architecture:adr`, and no longer lists an ADR as a history file for the migration-phrasing rule.

### Removed

- `reference/ecosystem-resolution.md` and `reference/plugin-reconfiguration.md`: no skill reads them since the lint gate and the plugin options left.

### Fixed

- **`setup`**: `check` prints an empty list as `[]` instead of a blank value. Its text now says what an invalid `verification_skills` entry resolves to, and when no PASS line is printed.
- `reference/config.md` names which skills read `exclude_paths` through a script that warns, and which read it in skill text.

## [6.0.0] - 2026-12-23

### Changed

- `/docs-hygiene:setup apply` writes `verification=<level>` only.
- `/docs-hygiene:audit-noise` and `/docs-hygiene:audit-derivability` send leftover wordiness to `/writing:be-concise` for text people read and to `/docs-hygiene:write-for-agents` for text agents load.

### Removed

- `/docs-hygiene:compress`: the default compression action and the `audit` action, with their options, scripts, lint gate and caveman pairing. In the largest recorded run, 87 of 92 compressor runs were reverted and one change of 8 bytes shipped. Only `compare <ORIG_DIR> <NEW_DIR> [REASONS]` remains. To shorten a file, use `/writing:be-concise` (text people read) or `/docs-hygiene:write-for-agents` (text agents load).
- The `compress_articles` and `compress_revert_below_pct` settings, as install options and as keys of `docs/conventions/docs-hygiene.yaml`. A key left in the file does nothing, and `/docs-hygiene:setup check` warns about it.
- The `claude` and `jq` prerequisites, which only the retired actions used.

## [5.2.9] - 2026-12-23

### Fixed

- `/docs-hygiene:extract-ssot`: when some sites cannot read the shared source, the checklist names the `normalize-wording` remedy and says to continue with it. It named a remedy that nothing else in the plugin defines, under an instruction to stop.
- `/docs-hygiene:extract-ssot` and `/docs-hygiene:rename-references`: before offering to file a new pattern as a marketplace issue, they say that the repository is public, leave out paths, names and quoted text, and show the issue text.

## [5.2.8] - 2026-12-23

### Changed

- `/docs-hygiene:extract-ssot` now says that a user's suggestion does not lift its rule against a new shared file for text with only one or two copies. This does not settle it: in the eval run after the change, three of five replies still wrote out the suggested file.

## [5.2.7] - 2026-12-23

### Changed

- `/docs-hygiene:extract-ssot` no longer writes lessons into its own plugin folder, which an update erases; the standing rules from that file moved into the steps that use them. Its survey drops five items that contradicted the skill's own rules.
- `/docs-hygiene:rename-references` records a new reference form in the run's working notes when the plugin is an installed copy, because an update erases an edit to its pattern file.

### Fixed

- The settings page links to the current decision record for the settings layers. The old link pointed to a deleted record.

## [5.2.6] - 2026-12-23

### Changed

- `audit-noise` no longer exempts a section whose heading contains "amendment": an ADR holds the current decision, not an amendment log.

- `--persist-findings` steps now name the sections of the bundled producer contract to read, so a run reads about 7 KB of it instead of the whole 157 KB file.

## [5.2.5] - 2026-12-22

### Changed

- Raised `compare-labeler` `maxTurns` to 80 and consolidated `extract-ssot` execution checklists while allowing batched callsite migration.

## [5.2.4] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [5.2.3] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [5.2.2] - 2026-12-21

### Changed

- Synced shared helpers (`yaml-subset.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`setup-apply.mjs`)
  decomposed for Biome complexity limits.

## [5.2.1] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

- Refactor shared `setup-apply.mjs` helper to options object for `max-params` compliance.

## [5.2.0] - 2026-12-20

### Added

- Add consumer `exclude_paths` glob list to `schemas/docs-hygiene.schema.json`, `reference/config.md`, all six audit skills (`audit-noise`, `audit-derivability`, `extract-ssot`, `audit-encapsulation`, `audit-progressive-disclosure`, `compress`), and a shared `lib/exclude-paths.sh` loader wired into `audit-noise/scripts/detect.sh`, `audit-encapsulation/scripts/detect.sh`, and `compress/scripts/audit-scan.sh` with unit and scanner tests.

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- Reword `agents/compare-labeler.md` frontmatter description to positive framing (`Written for /docs-hygiene:compress.`).

- Sync `reference/target-scope.md` with opt-in `--sort-by activity` and `--top-active <N>` multi-repo activity ordering and shallow-clone fallback.

## [5.1.8] - 2026-12-19

### Changed

- Shared `html2md.py`, `yaml-subset.mjs`, `setup-apply.mjs`, `media_captions.py` synced to escape raw invisible Unicode codepoints; no functional change.

## [5.1.7] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

## [5.1.6] - 2026-12-16

### Fixed

- **`compress` applies the exit-status lint rule only when the lint command takes just the edited file.** A clean baseline followed by a non-zero exit is a new failure for a single-file run; a whole-repo run's exit status alone no longer reverts a good edit, and a rising failure count in another file still reverts it.
- **`compress` and `extract-ssot` context files point at the sections that hold their rules.** The fan-out brief cites SKILL.md "Articles" for single-file restatement deletion, and the extract-ssot cross-references send code and config readers to the advisory rows of `decision-framework.md` "Output type: rule file vs skill", which owns the full table.

## [5.1.5] - 2026-12-16

### Fixed

- Eval case `ad-denied-level-reader-spot-tests`: the prompt asks for the bare value on each closing line, and the graders accept only that.
- The bundled detector-findings contract (3.13.1) counts four `code-tidying:remove-comments` rules and says the glossary-candidate remedy has no case.

## [5.1.4] - 2026-12-16

### Changed

- Setup skill wording: bare "never" and "do not" lines now state the positive rule they meant (for example "run it without asking when the action is given", "report it resolved only after the rerun probe passes", "propose and write only keys the schema lists"), without loosening any rule.

## [5.1.3] - 2026-12-16

### Fixed

- **compress names the skip reason for each target that target validation skips.** A directory run prints `<path>: skipped (reason=<reason>)`, so each eval-case file gate 5 skips reads `reason=fixture`.
- **compress loads before a before/after compression check.** The description says to load it before comparing a compressed doc to its original, so the `compare` action runs instead of a hand-made diff.
- **audit-encapsulation loads before a skill's internal files move.** Its description now says to load it to ask what depends on a skill's or plugin's internals before moving them.

## [5.1.2] - 2026-12-16

### Fixed

- **compress reports `lint=unresolved` for a whole-repo lint failure that names no file, even when the failure count is unchanged or the failing file can be inferred.** `lint=PASS` with pre-existing failures applies only to failures the lint output names.

## [5.1.1] - 2026-12-15

### Changed

- `/docs-hygiene:write-for-humans` tells Opus 5 to size each document to the task, with no filler sections, redundant summaries or boilerplate, per the Opus 5 prompting guide's written-deliverable-length advice (#22128).

## [5.1.0] - 2026-12-14

### Changed

- **The compress fan-out rule "Never add words" drops its "Ever." booster.** The rule's force is unchanged; the emphasis added no instruction.

- `/docs-hygiene:write-for-humans` adds a fourth check: a note announcing automatic behavior says what starts it, when it stops, what the reader can change, and where. An AI-sounding draft now routes to `/ai-slop:audit` (if enabled) instead of this skill's description.
- `/docs-hygiene:write-for-agents` states why a skill or rule file needs more precise words than a one-off reply.

### Fixed

- The derivability follow-up list no longer names the harness-config checklist templates, which were removed.

## [5.0.33] - 2026-12-14

### Changed

- The bundled detector-findings contract lists `ai-slop/audit/rule-title-case` and the "not just X, it's Y" form of `ai-slop/audit/rule-negative-parallelism`.

## [5.0.32] - 2026-12-14

### Changed

- **A refused or denied `read-verification.sh` call resolves `standard`, not `light`.** When the session cannot run the reader it cannot tell whether the team set a level, so it keeps the same floor an invalid or unparsable level gets (verification level: `docs/contracts/verification-level/README.md`).

## [5.0.31] - 2026-12-14

### Changed

- **`write-for-agents`: the length-cap pointer says its measured basis is Fable 5.2**; on other models the rule is a house preference.
- **Shared detector-findings contract synced to 3.12.3.** The coercive-emphasis and blanket-tool-default rows quote the current Prompting best practices "Tool usage" wording; no tier changes.

- The bundled `detector-findings` contract copy is synced to 3.12.4; no other change to this plugin.

- The rate-limit floor inlined in `extract-ssot`'s orchestrated mode re-inlines the reader contract's account-switch bullet, which now states the `.oauthAccount.emailAddress` read without the `MUST` booster.

- **Fewer, sharper eval cases.** Removes 2 eval cases that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).

## [5.0.30] - 2026-12-13

### Fixed

- **`compress` treats chezmoi source names and `.claude/agents/*.md` as
  signal 1.** `audit-scan.sh` now maps each path segment to its chezmoi target
  name (`dot_` becomes `.`, and `private_`, `readonly_`, `executable_` and a
  trailing `.tmpl` are dropped) before it matches signal 1 paths, and it also
  matches `.claude/agents/*.md`. Paths such as `dot_claude/CLAUDE.md.tmpl`,
  `dot_codex/AGENTS.md.tmpl`, `dot_claude/rules/x.md` and
  `dot_claude/agents/x.md` now classify as `SKIP` and no longer go on to the
  density checks.

## [5.0.29] - 2026-12-13

### Fixed

- `/docs-hygiene:audit-derivability` now searches every tracked file, not only markdown, for inbound references before a `delete` or `convert-to-pointer` verdict. It lists each hit in the verdict block. A hit in a non-markdown file, such as a systemd unit's `Documentation=` line, turns a `delete` verdict provisional.

- `/docs-hygiene:audit-encapsulation` now scans every text file that `git ls-files` lists, tracked or untracked but not ignored, in place of a fixed set of directories and root files. It now reports skill cites in folders such as `tools/`, `modules/` and `runbooks/`, and in root config files such as `.markdownlint-cli2.jsonc`. It still skips `node_modules/`, `.claude/worktrees/` and, unless you pass `--include-skills`, `.claude/skills/`. Outside a git repository it walks the working directory.

## [5.0.28] - 2026-12-13

### Fixed

- `/docs-hygiene:audit-noise` no longer reports a `negation` finding inside a table row, and a table row no longer joins the wrapped sentence around it.
- `/docs-hygiene:audit-noise` now reports a prohibition over a comma-separated verb list, such as "Never clone, push or delete a branch here." A clause after a comma counts as the positive alternative only when it opens with `use` or `prefer`. A clause after an em dash, semicolon or colon still counts when it opens with any bare imperative.
- `/docs-hygiene:audit-noise` now audits `*.md.tmpl` files, both from `git status` and when it expands a directory. It routes `ticket-pr-residue` in a `SKILL.md.tmpl` to the skill owner, as it already does for `SKILL.md`.

## [5.0.27] - 2026-12-13

### Fixed

- `lib/config-root.sh` `resolve` now returns the git toplevel of `CLAUDE_PROJECT_DIR` (of the current directory when that is unset), else that directory itself, instead of `CLAUDE_PROJECT_DIR` verbatim, so a session started in a repository subdirectory reads the team layer from the repository root.

## [5.0.26] - 2026-12-13

### Changed

- Prune four `docs-hygiene` skill bodies (`compress`, `extract-ssot`, `rename-references`, `audit-encapsulation`) from 102,162 B to 44,670 B (-56.3%) after blinded 3-condition ablation proved pruned bodies beat baseline (`100.0` / `99.0` vs `98.0` / `98.0` median) while cutting Turn-2 prompt tokens by 18% to 21%, and add byte-ceiling + invariant budget test (`scripts/check-docs-hygiene-skill-budgets.test.sh`).

## [5.0.25] - 2026-12-09

### Fixed

- `extract-ssot` scopes its never-auto-commit and plan-review rules to the single-cluster `plan`/`execute` path and states that `batch` commits as its `--commit-mode` sets once the user opts in; the execution checklist's plan-review row now cites the rule that holds it.

## [5.0.24] - 2026-12-09

### Fixed

- The verification level reader labels its invalid-value fallback as the floor for an invalid or unparsable value, not the default.

- The `verification` row in the configuration reference says that an invalid value, a list or map, a key set twice, or a file that does not parse resolves `standard`, as the reader does, not the default or the plugin value.

## [5.0.23] - 2026-12-08

### Changed

- Sync the bundled detector-findings contract reference with its canonical text.

## [5.0.22] - 2026-12-08

### Fixed

- docs-hygiene skill guidance no longer contradicts itself: batch compress follows the verification level and diffs against the pre-edit snapshot, rename-references asks before auto-applying description-chain matches and runs the orphans check before declaring a rename done, and extract-ssot citation templates use one backticked form that its citation count now recognizes.

## [5.0.21] - 2026-12-03

### Changed

- `reference/target-scope.md` states the no-target default directly: a bare run, or a run given one path, covers that path, else the skill's default, which for most skills is this checkout.

- `audit-encapsulation` now says directly that `.claude/skills/` is scanned only with `--include-skills`, in place of a "behave as before" sentence.
- `audit-derivability` drops a pull-request link from its pre-computed-context pointer and the dated sweep pointer from its output schema.
- The plugin README links `context/derivability-route-followups.md`, the open follow-ups from the 2026-08-15 derivability sweep, so the file has a reader outside the skill body.

## [5.0.20] - 2026-12-02

### Changed

- `/docs-hygiene:audit-encapsulation`, `/docs-hygiene:extract-ssot`, `/docs-hygiene:write-for-agents` and `/docs-hygiene:write-for-humans`: the "Why this skill exists" section is now "Scope", with its motivation narration cut.
- `/docs-hygiene:setup apply`: the defaults, diff, convention-home offer and verify steps now live in the shared `reference/setup-apply.md`, which the skill follows.
- `/docs-hygiene:audit-noise`: the persist-findings adapter cites the detector-findings contract for the destination instead of restating it.
- The bundled detector-findings contract names `/harness-config:audit-instructions` checks I31-I33 instead of linking that skill's private criteria file.
- `/docs-hygiene:audit-encapsulation`: the detector flags a heading-anchor cite into any file of another skill, not only `SKILL.md#`, and a `file:line` cited as evidence in an ADR or upstream record counts as KIND-1 meta-prose.

### Fixed

- `/docs-hygiene:audit-noise`: the table branch of the `enum-list` shape needs a slash-command token at a word start, so a table row that names a repository path (`plugins/x/y.md`) no longer reports `enum-list`.
- `/docs-hygiene:audit-noise`: the repo-wide audit's default corpus leaves out every `fixtures/` directory, `testdata/` and `__fixtures__/`, not only `evals/fixtures/`.
- `/docs-hygiene:compress` audit: flavor-token density counts only prose outside fenced code, blockquotes, inline code and one-line quoted spans, so a file whose flavor words sit in quotations is no longer classified COMPRESS.
- `/docs-hygiene:compress`: target-validation gate 5 skips any path with an `evals/` segment (eval prompts, graders and fixtures) in an enumerated target set, and the repo-wide sweep's default top 10 takes only COMPRESS rows that pass that gate.

## [5.0.19] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.
- MD041 (first line a title) is off for the plugin's eval cases or test inputs in their folder's markdownlint config, with the reason beside the entry.

## [5.0.18] - 2026-12-02

### Changed

- `write-for-agents` routes a repository with no CLAUDE.md or AGENTS.md, or a CLAUDE.md from scratch, to the built-in `/init` command when it resolves in the session, then trims what `/init` wrote; its description and a new `## Boundary` section carry the route, with records in `reference/native-init.md`.

## [5.0.17] - 2026-12-02

### Fixed

- `compress` batch fan-out passes the semantic-diff labeler the original as a snapshot file path instead of `git show` output, since the read-only labeler has no shell.

- `audit-progressive-disclosure`: `detect.sh` expands `${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_SKILL_DIR}` and `${CLAUDE_PROJECT_DIR}` in pointers, reporting one whose root it cannot find as unresolved, and tries a backtick path against the skill, plugin and repository roots before reporting it unresolved or its spoke orphaned; markdown links still resolve from their own folder. `${CLAUDE_PLUGIN_DATA}` paths and `CHANGELOG.md` files are no longer counted.

## [5.0.16] - 2026-12-01

### Fixed

- `compress` runs its semantic-diff pass through the read-only `compare-labeler` agent instead of `general-purpose`, which can edit, matching what its compare action already required.

## [5.0.15] - 2026-11-30

### Fixed

- The README options table shows an option's bounds after a comma (`number, *min 1*`) instead of after a raw `<br>` tag, so the generated table carries no inline HTML.

## [5.0.14] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [5.0.13] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone; no other change to this plugin.

## [5.0.12] - 2026-11-29

### Fixed

- `/docs-hygiene:write-for-humans` says when the style-guide search is done (pasted input still gets it) and what "right after the term" excludes for a gloss.
- `/docs-hygiene:extract-ssot` keeps a refused new shared file out of the plan instead of drafting it as an alternative.
- The `write-for-agents`, `extract-ssot` and `audit-encapsulation` descriptions name more of the requests they serve: a pasted file whose reply is the rewritten file, a rule pasted into several files, a proposed shared file, and publishing plugins as separate installs.

## [5.0.11] - 2026-11-29

### Changed

- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows. Its output and exit codes are unchanged.

## [5.0.10] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [5.0.9] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

- Seven skill descriptions (`/docs-hygiene:write-for-agents`, `write-for-humans`, `audit-encapsulation`, `audit-progressive-disclosure`, `extract-ssot`, `audit-derivability`, `audit-noise`) keep their existing text and add one closing "Load it ..." sentence that names, in plain words, the job the skill should be loaded for.
- `/docs-hygiene:write-for-humans` adds a finished-draft check that each term's gloss sits right after its first use, in the same sentence.
- `/docs-hygiene:write-for-agents`'s description ends "Load it before any trim or edit, even pasted, or a rule agents ignore."
- `/docs-hygiene:write-for-humans` adds an after-writing step for when no AI-tell check is available: reread the draft and rewrite announcing openers, "isn't X, it's Y" contrasts, fragment runs and "from X to Y" sweeps as plain statements.
- `/docs-hygiene:rename-references` states that a small tree or a bare-token search excuses no form of the pattern library.
- The `control-self-explaining-error-cut` eval case is tagged `contrast`, not `control`: it requires the skill call, which the validity gate skips for `control` cases.

## [5.0.8] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt; no behavior change.

## [5.0.7] - 2026-11-28

### Changed

- References to the standards concern file name `docs/conventions/standards.yaml` (standards contract 2.0.0), in place of `.claude/standards.yaml`.

## [5.0.6] - 2026-11-28

### Fixed

- `compress` now runs the repository's markdown lint command when a helper it calls is compiled or otherwise unreadable: an unreadable helper is not a write signal, and the copy plus the status and hash check around the run catch any write it makes.
- The `compress-lint-run-changes-target` eval case accepts a reply that reports the lint run modified or appended to `onboarding.md`, not only one that says it changed it.

## [5.0.5] - 2026-11-28

### Changed

- Trimmed all 10 skill frontmatter descriptions (`audit-derivability`: 500 -> 346, `audit-encapsulation`: 438 -> 350, `audit-noise`: 498 -> 339, `audit-progressive-disclosure`: 498 -> 348, `compress`: 697 -> 343, `extract-ssot`: 436 -> 350, `rename-references`: 465 -> 342, `setup`: 461 -> 145, `write-for-agents`: 602 -> 344, `write-for-humans`: 497 -> 335; total 5,092 -> 3,242 chars, saving 1,850 chars) with zero SKILL.md body changes.

## [5.0.4] - 2026-11-28

### Fixed

- **`/docs-hygiene:compress compare` reads the labeler prompt by its full path.** The step now names `${CLAUDE_SKILL_DIR}/context/compare-prompt.md` and forbids searching the plugin's install directory for it; a session that could not find the relative path searched there, was denied, and wrote the labeler's brief itself.

## [5.0.3] - 2026-11-28

### Changed

- Align skill `## Next`, `## Related`, `## See also`, exclusion headings (`## What this skill does not do`), and description skill tokens with the successor-routing rule.

## [5.0.2] - 2026-11-27

### Fixed

- **`/docs-hygiene:compress` runs each lint-gate step as its own plain command.** Each copy, status read, hash, lint run, restore and delete is a separate Bash call, with no command chains, shell functions or multi-line scripts and no `cd` (a `--repo` pass runs its lint command from the worktree it edited with `env -C <repository root>`), so a permission system that refuses compound calls no longer leaves the lint gate unrun. Each pre-lint copy is kept until the check after that lint run and any restore it calls for are done. The lint baseline is now named as the step before the snapshot and the first edit, and compress never probes for a linter the repository's command does not name ([#19128](https://github.com/melodic-software/claude-code-plugins/pull/19128) post-merge suite).

## [5.0.1] - 2026-11-27

### Changed

- Synced shared `reference/detector-findings.md` with `portability-ok` annotations from `docs/contracts/detector-findings/README.md` and annotated surviving ecosystem specifics under ADR 0101 (#17746); no behavior change.

## [5.0.0] - 2026-11-27

### Changed

- **Breaking:** `/docs-hygiene:compress` no longer runs `markdownlint-cli2` from `PATH` or `node_modules/.bin`, and no longer stops when it is absent. It finds your repository's own markdown lint command through the plugin's new copy of the ecosystem resolution steps (`reference/ecosystem-resolution.md`) and runs it scoped to each edited file, passing the file when the command lints only the paths it is given. It runs the same command once before the edit and blocks a ship only on a new failure of the file: one that names it, counted per file and rule, never matched by line number, or, when the file was passed to a command that lints only its arguments, any new failure message, named or not, or an exit status that was 0 before the edit and non-zero after it. `lint=PASS` means the edit added no new failure; a target that already failed before the edit is named as such. It runs only a command that reads: one that can write files (a `--fix` or `--write` flag, a fix or write option in the linter's config file, or a recorded `fix-cmd`) is never run, and the target reports `lint=unresolved`. Just before each lint run, the baseline included, it copies every target to a temporary file, deleted when the run ends, and before and after the run it records `git status --porcelain -uall` and the hashes of the files that output reports plus every target, recording a missing or non-regular path as absent; if any file changed, tracked or untracked, a target included, it restores each changed target from that copy, never runs the lint command again in that run, reports every target `lint=unresolved`, names the changed files and keeps compressing. A failure in another file that was already there before the edit no longer reverts a compression. A new one counts against the target: when a whole-tree run names another file whose failure count for a rule rose since the run before the edit, and no other target was edited since that run, it reverts the target and reports `lint=FAIL`; with another target edited since, the target reports `lint=unresolved` and the file is named. A command it cannot scope passes every target when it exits 0 after the edit, and marks the target `lint=unresolved` when it fails without naming a file, unless the run before the edit exited 0 and no other target was edited since, in which case it reverts the target and reports `lint=FAIL`. When none resolves, it skips the lint step, marks each target `lint=unresolved` and ships after every other check. The summary field is now `lint=PASS|FAIL|unresolved`, not `markdownlint=PASS|FAIL`. To keep the lint gate, record the command in `docs/conventions/ecosystems/<ecosystem>.yaml` (`/toolchain:setup apply <ecosystem>`), state it in your instructions, or declare it as a manifest script ([#17773](https://github.com/melodic-software/claude-code-plugins/issues/17773)).
- **`compress`, `audit-derivability` and `rename-references` no longer name tools from one ecosystem.** The code-file extension examples, the named cross-vendor advisor plugin, the `package.json` / `pyproject.toml` / `Cargo.toml` manifest examples in the container-mode ladder and Form 14, and the Python / C# / JS rename examples are gone; the rules now state them in general terms ([#17773](https://github.com/melodic-software/claude-code-plugins/issues/17773)).

### Removed

- **`/docs-hygiene:setup` no longer checks `markdownlint-cli2`.** It validates the `compress_articles` setting only ([#17773](https://github.com/melodic-software/claude-code-plugins/issues/17773)).

## [4.4.9] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [4.4.8] - 2026-11-26

### Changed

- `write-for-agents`: the "After writing" section becomes `## Next`, one target per result (`/docs-hygiene:extract-ssot`, `/domain-driven-design:ubiquitous-language curate`, `/docs-hygiene:audit-noise`); `/docs-hygiene:audit-derivability` moves to `## Related`.

## [4.4.7] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [4.4.6] - 2026-11-26

### Changed

- `/docs-hygiene:audit-derivability` keeps its rule that a spot-test never runs in a `fork` subagent, and its Sources section now points at the subagent and skills docs for what a fork and a `context: fork` skill start with, instead of the body describing either.

## [4.4.5] - 2026-11-25

### Changed

- Shared `yaml-subset.awk`, `host.html` and `frames.css` synced where this plugin carries them (comment-only removal); no other change to this plugin.

- Shared detector-findings contract synced where this plugin carries it: it registers `code-tidying/remove-comments/rule-glossary-candidate`; no other change to this plugin.

## [4.4.4] - 2026-11-25

### Changed

- The detector-findings reference links the organization's `REVIEW.md` on melodic-software/standards main as the live severity-crosswalk instance.

## [4.4.3] - 2026-11-25

### Changed

- The issue house style also reads `issue-tracker.md` from the org layer, the standards repository `standards_repository` names, when the repository has none of its own.

## [4.4.2] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [4.4.1] - 2026-11-24

### Changed

- Every docs-hygiene skill except `setup` now carries a `## Related` section that lists the skills
  to reach for in nearby situations, one condition per line. In `/docs-hygiene:audit-derivability`
  it replaces the old `## Next` section, whose links were alternatives for different situations,
  not one skill that comes next.

## [4.4.0] - 2026-11-23

### Changed

- `audit-derivability` gains a `## Next` naming `/docs-hygiene:audit-noise`, `/docs-hygiene:extract-ssot` and `/work-items:track add` by verdict.

## [4.3.2] - 2026-11-23

### Changed

- `/docs-hygiene:audit-noise`, `/docs-hygiene:audit-progressive-disclosure`, `/docs-hygiene:compress`, `/docs-hygiene:rename-references` gather their repository context as separate Bash calls sent in parallel in one message, one turn instead of one per command, with the rule text generated from `docs/conventions/gather-block/block.md`.
- `/docs-hygiene:audit-derivability` no longer gather repository context that no step read.

## [4.3.1] - 2026-11-23

### Changed

- The audit scripts take their option-value guard from the shared `lib/opt-value.sh`; what they accept and print is unchanged.

## [4.3.0] - 2026-11-22

### Changed

- When `/domain-driven-design:ubiquitous-language` is available, `/docs-hygiene:rename-references` matches a glossary-driven rename's term inside identifiers the way the ubiquitous-language glossary contract counts a term, so `addLearner` is found for `learner`; such a hit is never Certain. Ordinary renames keep the `\b` anchor. Its `## Next` lists `/docs-naming:audit-file-names` for a whole-tree casing check and `/toolchain:check` when the sweep edited code or config.

## [4.2.9] - 2026-11-22

### Changed

- References to the architecture plugin's decision-record skill name `/architecture:adr`.

## [4.2.8] - 2026-11-22

### Fixed

- `rename-references` audit survey describes a line-break Grep pattern run without `multiline` as reported back as a rejected pattern, not a silent loss of the form, and points at the Claude Code changelog for what Grep reports. The instruction to set `multiline: true` for Form 7 and Form 14's Setext alternative is unchanged ([#17832](https://github.com/melodic-software/claude-code-plugins/issues/17832)).

## [4.2.7] - 2026-11-21

### Changed

- `write-for-agents` counts context load as attention as well as tokens, and adds a placement rule: a procedure with a predictable trigger goes behind a pointer that names it, while triage keyed to an error symptom stays on the always-loaded surface.
- `compare-labeler` sets `omitClaudeMd: true`: the compare prompt carries the labels and output format, so it starts without the CLAUDE.md files.

## [4.2.6] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [4.2.5] - 2026-11-21

### Changed

- **`/docs-hygiene:extract-ssot` ships no bundled markdown lint command.** Its execution checklist now runs the consuming repository's own markdown linter instead of `npx markdownlint-cli2`. The skill also drops the Roslyn and ts-morph refactor tools, the bash, Python, MSBuild and JSON dedup examples, the `&dotnet-build-defaults` anchor example and an unsourced GitHub Copilot truncation limit. The rules around them are unchanged ([#17774](https://github.com/melodic-software/claude-code-plugins/issues/17774)).

- **Four docs-hygiene skills and the plugin contract drop tool and harness examples.** `/docs-hygiene:write-for-humans` no longer names Vale, markdownlint or textlint as example prose linters. `/docs-hygiene:audit-encapsulation` drops the TypeScript, .NET and Python visibility examples. `/docs-hygiene:audit-progressive-disclosure`'s pointer-quality criteria drop the `fetch.py` execute-versus-read example. `/docs-hygiene:write-for-agents` drops its table of instruction files for other agent harnesses and the vendor links under it. The plugin contract no longer names `markdownlint-cli2`. The rules around them are unchanged; each consumer's own tools apply instead ([#17777](https://github.com/melodic-software/claude-code-plugins/issues/17777)).

## [4.2.4] - 2026-11-19

### Changed

- `audit-derivability`'s recheck trigger for a proven rubric routes it to the shared standards repository, without naming one organization's.

## [4.2.3] - 2026-11-19

### Changed

- The inlined rate-limit floor no longer links one organization's account-rotation repository: switching accounts names the rate-limits `account_switch_url` option, matching the reader contract.

## [4.2.2] - 2026-11-19

### Changed

- The `compress_articles` record in the config reference quotes caveman's **Remove** list, so it is a stored value and gets back its as-of date, 2026-11-06.
- `/docs-hygiene:audit-derivability`'s Sources pointer for which subagents skip launch-loaded files no longer carries a recheck trigger, and the matching row is gone from its Recheck triggers table.

## [4.2.1] - 2026-11-19

### Changed

- **`reference/target-scope.md` regenerated.** The contract's adopters are now listed one file per
  adopting plugin in the repository's `docs/contracts/target-scope/adopters/`, and a new copy's
  `scripts/shared-copies.txt` line goes at its alphabetical place, so two adopter pull requests no
  longer edit the same lines. The target forms and every other section are unchanged.

## [4.2.0] - 2026-11-19

### Changed

- For a rule that must hold every time, `/docs-hygiene:write-for-agents` now names the call `/corrections:codify "<the rule>"` for the user and, when that skill is available, leaves the choice of mechanism to it. Without it, the skill proposes the strongest mechanism that can decide the rule and says the proposal is unproven. It no longer names a hook, deny rule, CI check or permission policy itself.

## [4.1.1] - 2026-11-19

### Fixed

- `/docs-hygiene:audit-noise --persist-findings` reads the detector-findings contract from the copy
  bundled at `reference/detector-findings.md` instead of fetching it from the publisher's
  repository, so persisting works offline.

## [4.1.0] - 2026-11-19

### Added

- `audit-derivability`, `audit-encapsulation`, `audit-noise`, `audit-progressive-disclosure`,
  `compress`, `extract-ssot` and `rename-references` accept the target-scope forms (`--repo`,
  `--repos-from`, `--owner`, `--fleet`, `--skip`, or the same request in words) and run once per
  repository. Each repository keeps its own settings, findings files, ledgers and pull requests.
  A run with no target form works as before.
- `reference/target-scope.md`, a generated copy of the target-scope contract, and a "Several
  repositories" section in `context/clean-tree-fallback.md` with the rules all seven skills share.

## [4.0.12] - 2026-11-17

### Changed

- `write-for-agents`: the other-ecosystem table lists names and paths only, with a pointer to each vendor's docs for how it loads them. Paths that had moved upstream are current again: Windsurf reads `.devin/`, Junie prefers `.junie/AGENTS.md`, and Cline also reads `.cline/rules/` ([#16860](https://github.com/melodic-software/claude-code-plugins/issues/16860)).
- `extract-ssot` orchestrated mode keeps its worker cap of 2 and the reason for it, without restating the upstream window lengths or which auth types expose window data ([#16860](https://github.com/melodic-software/claude-code-plugins/issues/16860)).

## [4.0.11] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [4.0.10] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [4.0.9] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [4.0.8] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [4.0.7] - 2026-11-15

### Changed

- Remove history, provenance and migration-relative wording and as-of dates on plain pointers from skill and reference text, lower-case emphasis markers, and correct stale facts.

## [4.0.6] - 2026-11-15

### Changed

- Restore the earlier skill wording a prompt audit cut without eval evidence, pending eval evidence of no loss.

## [4.0.5] - 2026-11-15

### Changed

- The audit, compress, extract-ssot, rename-references and write-for-agents instructions drop capital-letter emphasis and settle points where two files disagreed, such as when the semantic-diff pass runs and whether extract-ssot commits its own waves.
- extract-ssot's identify survey and verify Gate 1 both leave generated blocks and the candidate SSOT's own file out of reproduction counts.
- Stale line-number citations, undated measured figures and restated tool behavior are replaced with current values or pointers to the live source.

## [4.0.4] - 2026-11-15

### Changed

- The plugin reconfiguration reference opening is reworded: setup skills cite it rather than restate it, and its version record lives only there.

## [4.0.3] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now says the install `--config` rerun takes the scope `claude plugin list` reports for the plugin, with a `project` or `local` rerun run from the project that install lives in, and passes `user` only when the working directory is the home directory and the list labels the plugin both `user` and `project`.

## [4.0.2] - 2026-11-14

### Changed

- The verification level reader now reads the team file through the shared default-branch reader, `lib/default-branch-file.sh`, which this plugin now carries; levels and messages are unchanged.

## [4.0.1] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now opens its routes section by saying a reply prints the preferred `claude plugin configure` command in full first and the install `--config` fallback after it, whatever the working directory. Its scope caveat now says `claude plugin configure` has no scope flag and finds only an install visible from the working directory.

## [4.0.0] - 2026-11-13

### Changed

- **Breaking:** `/docs-hygiene:extract-ssot` now reads the `verification` level, and under the default `light` (and `off`) skips the adversarial-review round for a `WARN-borderline` cluster, recording `verification: skipped (<level>)` in the working notes. Set `verification: standard` (or `verification_skills.extract-ssot`) in `docs/conventions/docs-hygiene.yaml` on the default branch to keep the round.

## [3.0.0] - 2026-11-13

### Changed

- **Breaking:** the `verification` level now defaults to `light` when the default branch sets no `verification` key or cannot be read: verifier dispatches are skipped and the skip line is written. An invalid value or a team file that does not parse still resolves `standard`, naming the error. Set `verification: standard` (or `strict`), or `verification_skills.<skill>`, in the team file on the default branch to raise it.

## [2.10.13] - 2026-11-13

### Changed

- References to the rate-limit windows plugin use its new name, rate-limits: the `rate-limits@melodic-software` id, the `/rate-limits:setup` command, the `mcp__rate-limits__status` tool and the `~/.claude/rate-limits/` directory.
- Corrected in place: the released entries [0.26.9], [0.26.7], [0.26.5], [0.21.38], [0.21.25], [0.21.22], [0.14.0], [0.12.1] now name the rate-limit windows plugin by its current name, `rate-limits`.

## [2.10.12] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [2.10.11] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.9.0], [0.9.1] now name the context-usage plugin by its current name.
- References to the context-window plugin use its new name, context-usage: the `/context-usage` commands, the `mcp__context-usage__status` tool and the `~/.claude/context-usage/` directory.
- Corrected in place: [0.9.0]'s hyphen-superstring example now renames `usage`, so it still shows the miss it describes.

## [2.10.10] - 2026-11-12

### Changed

- References to the spell-check plugin use its new name, `spelling`.

## [2.10.9] - 2026-11-12

### Changed

- Internal restructuring, no behavior change.

## [2.10.8] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [2.10.7] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [2.10.6] - 2026-11-11

### Changed

- `/docs-hygiene:audit-derivability` treats a pointer as its own drift control and never asks for an as-of date or recheck trigger on one, a `convert-to-pointer` result included; a recorded recheck trigger stays drift control for a cache.
- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [2.10.5] - 2026-11-11

### Changed

- The setup skill's reconfiguration guidance keeps its decisions (reconfigure through the native configure flow, never uninstall to reconfigure, recheck in a fresh session) and now points at the plugin-reconfiguration convention's "The routes" and "Caveats" sections and the plugin CLI reference's `plugin configure` section instead of restating the headless command, its version floor and failure signals, and drops any claim that option values are fixed at session start or skill load, which the docs do not state.
- The plugin now ships a generated copy of the plugin-reconfiguration convention at `reference/plugin-reconfiguration.md`, and its skills link that copy by relative path, so an agent without network access can read the routes and caveats the skills point at.
- The setup skill tells the agent to read the convention's routes and caveats sections and print what they give (the fallback route, its behavior on an already-installed plugin and the scope to pass), leaving out the verified-version record, rather than only naming the sections.

## [2.10.4] - 2026-11-11

### Changed

- `write-for-agents` states each rule in plain words with its scope and reason, with no all-caps and no `IMPORTANT`, `MUST`, `NEVER`, `ALWAYS` or `CRITICAL` markers; a plain firm word stays when the sentence gives scope and reason. A rule that must hold every time goes to a hook, deny rule or CI check, and bold is structure only: a list-item label or a defined term at first use. Recorded in ADR 0098.

## [2.10.3] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [2.10.2] - 2026-11-11

### Changed

- The `audit-derivability`, `audit-noise` and `compress` skills now cite the gather-block convention record, "The pre-compute block runs as one shell
  invocation", instead of restating how the harness runs the pre-compute block. No behavior
  change.

## [2.10.1] - 2026-11-11

### Changed

- Skill bodies point at the live upstream sections for command output limits, subagent nesting,
  caveman's backup location, compaction, the SkillsBench benchmark and plugin reconfiguration
  instead of restating them. The negation-rule source and the table-of-contents anchors now
  resolve, the rename sweep is no longer counted as 10 forms, and the extraction trigger matches
  its record. No behavior change.

## [2.10.0] - 2026-11-10

### Changed

- `rename-references`: a glossary-driven rename reports hits by layer. Code and identifiers are renamed in one reviewed change; docs and ADR text are updated while ADR file names and numbers stay unchanged; user-facing copy is report only; stored values and migrations are never edited and are named as a decision, a phased migration or a mapping recorded as an ADR.

- `/docs-hygiene:rename-references` glossary-driven renames cover a verb moved into an entity's `Actions:` line: a hit is in scope only where the verb names that operation on that entity, the verb used on anything else is Excluded, and a hit that does not show the entity is Ambiguous.

## [2.9.2] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [2.9.1] - 2026-11-10

### Changed

- `write-for-humans`: the 20-word limit on instruction sentences is a target, not a hard cap; a sentence may run over when splitting it would cut one action or its condition into fragments. The reason is recorded in `reference/sources.md` with a pointer to the Fable 5.2 prompting guide.

- `/docs-hygiene:write-for-agents` routes glossary edits to `/domain-driven-design:ubiquitous-language curate`, the renamed glossary skill.

- `/docs-hygiene:rename-references`: a rename that comes from a domain glossary change sweeps code names too, as its own reviewed change; stored values (persisted enum values, schema fields) are listed for a data migration and never edited in place; user-facing copy and error messages are reported, never rewritten.

## [2.9.0] - 2026-11-09

### Added

- **`setup --check` validates list keys.** A list key and its items are checked against the schema (type, length, required keys, allowed keys, patterns, key names) instead of being reported unchecked; a list key using a keyword the checker does not implement stays reported as unchecked. List keys are never written from the command line.

## [2.8.5] - 2026-11-09

### Changed

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

## [2.8.4] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

## [2.8.3] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

## [2.8.2] - 2026-11-09

### Changed

- Simplified the shared resolve-convention-home.sh, resolve-convention-pattern.sh and rewrite-guard.sh copies; behavior is unchanged.

- Simplified the shared setup-apply.mjs, spawn_noise.py and state-key.sh library copies; behavior is unchanged.

## [2.8.1] - 2026-11-08

### Fixed

- `rename-references` Form 3 and Form 14 examples cite `docs/catalog.md` lines that hold the plugin link and the `Testing` heading, in place of root `README.md` lines that no longer do.

## [2.8.0] - 2026-11-08

### Changed

- `/docs-hygiene:audit-encapsulation file-issues` reads the repository's house style before filing and applies it.

## [2.7.1] - 2026-11-06

### Fixed

- `/docs-hygiene:compress` now calls caveman's compress skill by its real name, `caveman:caveman-compress`. The old name, `caveman:compress`, matches no skill or command in caveman 4.0.1, so with `compress_articles: cut` the caveman backend could not be invoked.

## [2.7.0] - 2026-11-06

### Added

- `compress_revert_below_pct` sets the percent below which `/docs-hygiene:compress` reverts a result with zero semantic loss. It defaults to 3, today's value, and `0` turns the auto-revert off. Set it per user in the plugin options or for a repository in `docs/conventions/docs-hygiene.yaml`; `--force` still bypasses it on one run.

### Changed

- The claim that `/caveman:compress` always removes articles now cites caveman's compress skill, with the date it was checked and what change would make it wrong.

## [2.6.0] - 2026-11-06

### Added

- A `verification` level (`off`, `light`, `standard`, `strict`) and per-skill `verification_skills` in `docs/conventions/docs-hygiene.yaml`, read from the default branch by `lib/read-verification.sh`. `/docs-hygiene:compress` skips the semantic-diff subagent under `light` and `off`; `/docs-hygiene:audit-derivability` skips its spot-tests (verdicts stay provisional) and under `strict` spot-tests every deletion; `/docs-hygiene:audit-noise` skips its verification pass, and under `strict` runs it at every corpus size.

## [2.5.9] - 2026-11-05

### Changed

- write-for-humans no longer tells the model to re-read its finished draft

  The "After writing" bullet that asked for one more read of the draft
  as a newcomer is gone: Claude Opus 5 checks its own work unprompted,
  and the instruction caused over-verification. Its precedence rule
  (revert a rule's edit that leaves a sentence harder to read) now
  opens "Write the sentences" as a drafting rule. The prose linter and
  AI-tell checks, which produce new evidence, stay.

## [2.5.8] - 2026-11-05

### Fixed

- `/docs-hygiene:rename-references` lets one Grep combine forms in an alternation, provided every form's regex is in it, instead of requiring one call per form. A token-only grep still does not count as a sweep (#7296).

## [2.5.7] - 2026-11-05

### Fixed

- `/docs-hygiene:rename-references` now states at the pattern-library pointer, in the audit survey and in Blast that the sweep is one Grep call per form it sweeps, never one alternation or a single token grep, so audit runs no longer skip the hidden forms (#7296).
- `/docs-hygiene:rename-references` now treats a released changelog entry as a frozen record and reports frozen hits on one "Kept as history" line, never as a choice for the user (#7296).

## [2.5.6] - 2026-11-04

### Changed

- Prose uses the vocabulary the planning chain settled on (scope, fallback chain, personal override, the Brief), and names the file or setting it means.

## [2.5.5] - 2026-11-04

### Changed

- The config reference and the `setup` skill now call the config cascade's gitignored `*.local.*`
  layer the personal override, the marketplace's name for it, and an `audit-noise` test fixture
  uses the same words (#13192). Behavior is unchanged.

## [2.5.4] - 2026-11-04

### Fixed

- `/docs-hygiene:setup` says `--check` prints only its INFO line when `docs/conventions/docs-hygiene.yaml` is absent, as the script does; it read as if per-key lines followed.
- The `setup-resolves-and-runs-the-binary` eval scaffold passes `--include=dev`: `claude plugin eval` runs a scaffold under `NODE_ENV=production`, which made npm skip the pinned `markdownlint-cli2` and failed the scaffold (#13279).

## [2.5.3] - 2026-11-04

### Changed

- Shared setup-apply library synced: its offer and write messages now say personal override where they said overlay or personal overlay (#13187). Behavior is unchanged.

## [2.5.2] - 2026-11-04

### Fixed

- `/docs-hygiene:setup` now runs `markdownlint-cli2` with `--help` and
  passes when the first line of stdout is the version banner, whatever the
  exit code (`--help` exits 2). Before this, it ran `--version`, which
  `markdownlint-cli2` has no flag for: the tool read it as a glob, so a
  `check` run loaded the repository's markdownlint config and any code it
  names, and linted the config's `globs`, rewriting those files when the
  config sets `fix`. (#13201)

## [2.5.1] - 2026-11-04

### Fixed

- `/docs-hygiene:setup` links the `userConfig` contract at the current plugin manifest reference page instead of its retired URL.

## [2.5.0] - 2026-11-03

### Changed

- `rename-references`: the Certain bucket no longer asks through `AskUserQuestion`. It auto-applies by its stated default, and the bucket-count report gives its count, one or two example matches, and how to review it one by one instead (answer the proceed prompt with "review Certain one-by-one"). `context/triage.md`, `context/apply.md` and `SKILL.md` now say the same thing; the Chain-context and Ambiguous buckets and the proceed/abort gate are unchanged (#12593, #12592).

## [2.4.2] - 2026-11-03

### Changed

- `/docs-hygiene:audit-progressive-disclosure`, `/docs-hygiene:rename-references` and
  `/docs-hygiene:extract-ssot` no longer restate upstream behavior (how a skill's injected commands
  run, the CLAUDE.md size target and the two TOC thresholds, the Edit tool's checks, partial reads
  of nested references). Each keeps its own rule and links the upstream section with an as-of date
  and a recheck trigger. The two gather blocks now point at the skills docs section on injected
  commands, not at the gather-block convention record. The extract-ssot skill and its batch action
  drop their note on file locking and keep the rule that a wave whose candidates share files runs
  sequentially.

## [2.4.1] - 2026-11-03

### Changed

- Cross-references to `code-tidying`'s comment skills now name `/code-tidying:remove-comments`, which replaces `dissolve-comments`, and its `audit` action.

## [2.4.0] - 2026-11-03

### Changed

- `compress`: on a clean tree, once the repo-wide run is accepted and the free audit has run, the skill no longer asks about scope and concurrency. It takes the defaults (the top 10 COMPRESS files by expected yield, 2 concurrent subagents, always-loaded files excluded) and reports them in one line with how to override each. The confirmation before the run stays, and always-loaded files are still compressed only on an explicit opt-in.

## [2.3.3] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [2.3.2] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [2.3.1] - 2026-11-02

### Changed

- `/docs-hygiene:write-for-humans` tightens the test for its grounding rule: a term's definition goes in the first sentence that uses it or an earlier one, never the next, and a common word that names one specific thing ("the broker") counts as a term to introduce ([#12085](https://github.com/melodic-software/claude-code-plugins/issues/12085)).

## [2.3.0] - 2026-11-01

### Added

- `/docs-hygiene:write-for-humans` adds a fourth rule that holds under any declared style guide: introduce each concept before a sentence relies on it, or name it as knowledge the reader is assumed to have. A new eval case, `grounds-each-concept-before-relying-on-it`, covers it ([#12085](https://github.com/melodic-software/claude-code-plugins/issues/12085)).

## [2.2.0] - 2026-11-01

### Added

- The bundled setup writer, `lib/setup-apply.mjs`, takes `--state`, which prints the repository's state (`init`, `migrate` or `configure`) and the path that shows it, and writes nothing. It can also migrate values from a retired settings file that a `retirements.yaml` record names, printing any value it cannot carry and leaving that file in place. This plugin's setup names no such record yet, so its own writes are unchanged.

## [2.1.1] - 2026-11-01

### Fixed

- `audit-derivability` no longer says every subagent other than `Explore` and `Plan` loads the
  launch-loaded files. Spot-tests still use `Explore` or `Plan`, now labeled as this skill's choice,
  and which types load those files is left to a links-only Sources record pointing at the sub-agents
  sections. The sweep model fallback is labeled as the skill's stand-in for `/multi-agent:route`
  ([#6916](https://github.com/melodic-software/claude-code-plugins/issues/6916)).

## [2.1.0] - 2026-11-01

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

### Fixed

- give extract-ssot's verify spoke a resolvable script path

## [2.0.22] - 2026-10-31

### Added

- Outcome eval cases for `audit-derivability`, `audit-encapsulation`, `audit-noise`, `audit-progressive-disclosure`, `extract-ssot`, `rename-references`, `write-for-agents` and `write-for-humans`, and frozen trigger-probe sets for every model-invoked skill.

### Changed

- Tightened the model-invoked skill bodies and their spokes to the skill criteria, with no rule removed; `extract-ssot` is unchanged. `compress compare` now says to print the labeler's rows and literal `VERDICT:` line verbatim, and `rename-references` says to run every sweep through the Grep tool, reading a file only to confirm a hit.

## [2.0.21] - 2026-10-31

### Added

- `/docs-hygiene:write-for-agents` has an eval case that a rule worded too weakly is strengthened and kept, not deleted, and the hard limit beside it survives.

### Changed

- `/docs-hygiene:write-for-agents` gains "Be strict with precise words": replace vague words with numbers or conditions, keep firm words for hard limits no hook enforces, and write no all-caps emphasis.

## [2.0.20] - 2026-10-31

### Fixed

- `/docs-hygiene:setup` `apply` shows the operator the convention-home offer the settings script
  prints on exit 0, or the refusal printed in its place, and asks whether to add the pointer
  region and the overlay ignore line: a yes re-runs with `--yes`, a no records the decline with
  `--decline`.

## [2.0.19] - 2026-10-31

### Fixed

- The convention-home resolver refuses a pointer that names `.git` or a path inside it, and a
  working-tree home reached through a symlink: both exit 3.

## [2.0.18] - 2026-10-31

### Changed

- Repointed the dead best-practices anchors to the current headings on that page.

## [2.0.17] - 2026-10-30

### Changed

- The setup skill's reconfiguration short form names `claude plugin configure docs-hygiene@<marketplace> --values-stdin` as the preferred headless route and the `claude plugin install --config` rerun as its fallback before Claude Code 2.1.285, and now prints all four caveats (never uninstall, scope, next-session observation, each route's failure signal), per the plugin-reconfiguration convention.

## [2.0.16] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [2.0.15] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [2.0.14] - 2026-10-30

### Changed

- Setup reads `docs/conventions/<plugin>.yaml` with the bundled `yaml-subset.mjs` instead of running `yaml-subset.awk`. It accepts and refuses the same files, and parse errors now use `yaml-subset.mjs` wording, for example `line 2: duplicate key "x"` (#10131).

## [2.0.13] - 2026-10-29

### Fixed

- **`audit-progressive-disclosure`'s detector no longer pipes into an early-exit grep** ([#11034](https://github.com/melodic-software/claude-code-plugins/issues/11034)). `detect.sh` checks a rule file's frontmatter for `paths:` with a here-string, so under `set -o pipefail` a path-scoped rule can no longer be graded always-loaded when grep exits before printf finishes writing.

## [2.0.12] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [2.0.11] - 2026-10-29

### Changed

- `setup-apply.mjs` no longer has its own `is a flow map` warning for an object key. The YAML parser already refuses a flow mapping with a parse error, so that warning never printed (#10130).

## [2.0.10] - 2026-10-29

### Changed

- Synced the shared `yaml-subset.awk` parser, which now refuses what `yaml-subset.mjs` refuses: a key repeated in one mapping (before, only under `-v STRICT=1`), an unknown backslash escape in a double-quoted string, a nested flow sequence such as `a: [[1, 2]]`, a `%` directive line (before, skipped), and a sequence-item map whose later keys sit more than two columns past the dash. A config file holding one of these is now a parse error, so `setup-apply --check` names a key set twice as `duplicate key` at its second line, and apply refuses the file.

## [2.0.9] - 2026-10-29

### Changed

- cite the gather-block composition record from its convention doc

  The audit-derivability, audit-noise, audit-progressive-disclosure,
  compress and rename-references skills now link the repository's
  gather-block convention for the record that a skill's whole
  pre-compute block reaches the shell as one invocation, in place of a
  path into the `source-control` plugin's worktree skill.

## [2.0.8] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [2.0.7] - 2026-10-27

### Security

- Shared `setup-apply.mjs` synced: it runs `git`, `bash`, `awk` and `diff` from the library's own directory and names the repository to `git` with `-C`, so on Windows, where Node looks for a bare command in the working directory before `PATH`, a same-named `.exe` or `.com` committed to the repository is never run. Without `--root` it still resolves the repository it is run from.
- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [2.0.6] - 2026-10-25

### Changed

- The derivability follow-up board names other plugins' skills by `/plugin:skill` with a skill-relative path, and the audit-noise shape library names `/harness-config:audit-instructions` instead of a path into that plugin's skill folder.
- The audit-encapsulation skill and its detector spell their example skill roots with a placeholder plugin segment (`plugins/<plugin>/skills/...`, `plugins/*/skills/...`), so the examples no longer read as cites into another plugin.

## [2.0.5] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [2.0.4] - 2026-10-24

### Added

- `/docs-hygiene:write-for-agents` gains a "Leading words" section, a sentence-level no-op test, the line that hiding later steps works only across a real context boundary, and an eval case for the leading-word and no-op rewrite. Source: Matt Pocock's `writing-for-agents`.

## [2.0.3] - 2026-10-23

### Fixed

- `context/derivability-route-followups.md` now names `plugins/machine-health/skills/audit/reference/windows/` for the `check-catalog.md` and `elevation-matrix.md` rows; the directory is `reference/`, not `references/`.

## [2.0.2] - 2026-10-22

### Fixed

- The derivability followups list names `plugins/ai-briefing/skills/generate/reference/build-pipeline.md`, the directory's current name, instead of the renamed `references/`.

## [2.0.1] - 2026-10-22

### Fixed

- The derivability route follow-ups list now names `plugins/ai-briefing/skills/generate/reference/slide-generation.md`, the directory's current name, instead of the retired `references/`.

## [2.0.0] - 2026-10-22

### Added

- The setup apply writer writes the settings file into the repository's convention home, read from the pointer region in AGENTS.md or CLAUDE.md, instead of the fixed docs/conventions. A repository with no region is offered one: with --yes the writer adds the region where the repository already keeps instructions (a new AGENTS.md only when neither file exists) and the overlay ignore line to .gitignore in the same step, and announces both. Without --yes it prints the offer and still creates a missing settings file in docs/conventions; changing an existing file, the region and the ignore line wait for --yes. --home names the home to offer, and --decline records a declined line so the offer is not made again. A home the repository already had lists the settings file in conventions-index.md. --home refuses a value holding a backtick or line break.

### Changed

- **BREAKING:** the bundled YAML-subset reader (`yaml-subset.awk`) now refuses a flow mapping (`key: { a: 1 }`, `{}`, or a `{...}` item in a list) and a line opening with a `---` or `...` document marker, as the stricter `yaml-subset.mjs` grammar does. The error names the line and says to use block style; each caller adds the file. A `docs/conventions/*.yaml` file or `yaml config` block that used either one no longer parses, and its reader falls back to defaults until it is rewritten in block style, one key per line.

## [1.2.0] - 2026-10-20

### Added

- **`audit-encapsulation detect` flags every cross-plugin skill cite.** In a marketplace monorepo it now reports a skill-root cite, a bare `SKILL.md` cite and a `scripts/` cite from a file under another plugin, as a path, a `../` path or a github.com tree/blob or raw.githubusercontent.com URL; a cite inside the same plugin stays legal. It also flags the repository's own marketplace id (`<plugin>@<id>`) outside install-recipe lines, and reads an allowlist of `path<TAB>reason` rows (`--allowlist <file>`) for fixtures, evals and tests that exercise a detector.

### Changed

- **`audit-encapsulation detect` reads every text file type**, not only md, sh, json, yml and yaml. The `scripts/` entry-surface carve-out now holds only for callers outside `plugins/` and for a plugin's own files.

### Fixed

- `/docs-hygiene:audit-derivability` sweeps no longer cap concurrency at 3-4 for rate-limit headroom; the runtime's cap applies, and the skill backs off only on an actual rate-limit error.

- `parse-concern-value.sh --strict` now exits 3 when a mapping repeats a key, as the CI config parser does; the shared awk YAML reader took the first value. Non-strict calls are unchanged.

- The shared settings checker behind `/docs-hygiene:setup` validates string and object settings, and reports a setting whose schema shape it does not check instead of stopping with a JavaScript error.

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [1.1.2] - 2026-10-18

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [1.1.1] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [1.1.0] - 2026-10-13

### Added

- **`compress_articles` decides whether `compress` removes `a`, `an` and `the`.** Set it per user
  in `userConfig` or per repository in `docs/conventions/docs-hygiene.yaml` (schema
  `schemas/docs-hygiene.schema.json`), which wins and is read by
  `skills/compress/scripts/articles-setting.sh` through a bundled copy of the shared reader in
  `lib/`. The run's summary ends with the value and the layer that supplied it; a value other than
  `keep` or `cut` is named with its file and key, that layer is dropped, and the run continues.
  Keys: `reference/config.md`.
- **`/docs-hygiene:setup apply` writes `docs/conventions/docs-hygiene.yaml`.** It writes only the
  keys named on the command line after validating the existing file and the result against the
  schema, replaces only an empty, null or out-of-list value, and refuses with one line, the file
  untouched, on a key set twice, a map or list, an empty quoted string, an unknown key, a parse
  error, a root that is `$HOME` or an ancestor of it, a symlinked or hard-linked path, or a
  directory or file in the way, or a file that mixes CRLF and LF line endings (a CRLF file is
  updated in place and keeps CRLF). Changing an existing
  file shows a diff and needs the operator's yes. `check` also validates that file and reports
  the effective `compress_articles`, resolved the way `compress` resolves it: an invalid value in
  the file resolves to the default, `keep`, never to the `userConfig` value, and a key the schema
  does not list is a warning that leaves a valid `compress_articles` in force. Setup now needs
  `node` for this step.

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- **`compress` keeps articles by default, and under the default it no longer uses the `caveman`
  backend or the full single-file latitude.** With `compress_articles` at `keep` (the default),
  every run uses the in-session Edit backend even when `/caveman:compress` is installed, because
  caveman always removes articles, and a single-file run is held to the batch path's word-level
  cuts minus articles: no sentence or restatement is deleted. Set `compress_articles: cut` to get
  the earlier behavior: caveman when installed, and the full flavor matrix on a single file. Expect
  smaller yields under `keep`. The semantic-diff prompt takes the resolved value as `{ARTICLES}`:
  under `keep` a dropped article is SEMANTIC LOSS and the revert pass restores it, and under `cut`
  it stays a FALSE POSITIVE. `audit-scan.sh` takes `--articles keep|cut` (default `keep`), and its
  COMPRESS reason names article cuts only under `cut`.
- **`write-for-humans` reports new metaphor jargon.** After writing, a figurative noun the AI-tell
  catalog does not list is named in the reply as a candidate for ai-slop's
  `rule-abstract-metaphor-jargon`, when `/ai-slop:audit` is available. The skill never edits the
  ai-slop catalog.
- **`write-for-humans` reworded in its own terms.** The three surviving rules and the worked
  example are tables; the mode picker gives each mode's voice, opening, body and exclusions in
  columns; the rhythm section is a table of three checks; the first-read goal, and the instruction
  to drop a rule where it makes a sentence worse, are now the first after-writing check.
  `sentence-rules.md` groups the address rules by the part of the page they govern and states
  every address, load and ambiguity rule against one running example, a made-up backup tool. The
  worked example uses a new worker-reload passage. No rule or limit changed.
- **`write-for-agents` words three rules in its own terms.** The cognitive-load line, the
  matching-term pointer rule and the negation rule no longer share phrasing with an upstream course
  skill. The rules are unchanged.
- **Shared `parse-concern-value.sh` synced, with its parser `yaml-subset.awk` beside it in
  `skills/audit-noise/scripts/lib/`.** The reader takes dotted keys, `--list`, stdin (`-`), a
  validated `--ref` and `--strict`; every existing root-key read resolves as before, and a file the
  parser rejects now yields the fallback with one stderr line.

- Agent-facing references now point at the exact live Claude Code docs section for upstream load limits, version floors, flag behavior and subagent loading instead of restating them, each with an as-of date and recheck trigger: `write-for-agents` surface table, `audit-progressive-disclosure` tier model and sources, `audit-derivability` spot-test rubric, `extract-ssot` propagation-lag anti-pattern and `batch` action, `rename-references` auto-memory location, `audit-encapsulation` worker cap and the `compare-labeler` turn cap.

### Fixed

- **The shared `yaml-subset.awk` parser trims trailing blanks and strips trailing comments (a `#` after a space) in one pass**, where two regexes rescanned a long run of spaces from every start; a 200,000-space line now parses in well under a second with the same records.
- **`/docs-hygiene:setup` runs the shared `lib/setup-apply.mjs`.** `apply` names a key the schema does not list in `docs/conventions/docs-hygiene.yaml` in one warning, writes beside it and keeps its line as written, where it refused the file before; such a key set twice or holding a map or list is still refused. A symlinked `--root` is resolved first and every path check applies to the resolved directory, `--check` now also refuses a root that is `$HOME` or an ancestor of it, and the shared parser now refuses a tab indent and an unquoted colon followed by a space in a value (`key: a: b`). Its key-line and comment scans run in time linear in the line length, where two regexes backtracked quadratically on a long run of spaces.

- `write-for-agents` no longer calls user rules lower priority than project rules, and no longer says AGENTS.md loads only where no CLAUDE.md sits at or above the working directory; it points at the Project instructions setting that changes that.
- `audit-progressive-disclosure` no longer labels the skill-listing drop order a community detail; it points at the docs section that now covers it.
- `rename-references` resolves the configured auto-memory directory before sweeping or excluding memory files, instead of assuming the default path.

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- `audit-derivability`: the pre-compute line now calls `uncommitted-md.sh` directly and the skill declares the `allowed-tools` grants for it and `echo`, so a `--permission-mode dontAsk` run no longer ends at zero turns.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [1.0.0] - 2026-10-11

### Changed

- **Breaking:** the inlined rate-limit floor makes pausing opt-in. A lane pauses at 95% only when its session environment sets `LOOP_LANE_RATE_LIMIT_PAUSE=1`. Without it, the lane keeps working at the same model, effort and review depth, and reports the window, its reset time and the options: continue, switch accounts, or opt in (#7118).

## [0.27.4] - 2026-10-10

### Fixed

- **The agent-doc surfaces guide no longer says nested CLAUDE.md and path-scoped rules load only on a file read.** `/docs-hygiene:write-for-agents` told authors these surfaces load when Claude reads a matching file, but current Claude Code also loads them when Claude writes or edits one, and counts some single-file shell reads. The guide now says they load when Claude works with a matching file and points at the memory docs for the exact trigger list, with an as-of date and a recheck trigger, so the next change to that list does not make the guide wrong again. The same claim in the `/docs-hygiene:extract-ssot` anti-patterns reference is corrected the same way. The guide's AGENTS.md row no longer says a nested AGENTS.md attaches only on a read, and the guide notes that the changelog and the memory docs disagree on what attaches one, pointing at both.

## [0.27.3] - 2026-10-10

### Changed

- **The derivability route follow-ups cite machine-health's renamed porting stubs** (`scripts/{linux,macos}/not-implemented.md`).

## [0.27.2] - 2026-10-07

### Changed

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Verification records carry recheck triggers specific to each claim, and citations of retired code.claude.com pages or drifted claims point at the live sections.

## [0.27.1] - 2026-10-07

### Changed

- **`audit-derivability`'s sub-agents recheck reads the page by the fetch-route rungs ([#6494](https://github.com/melodic-software/claude-code-plugins/issues/6494)).** The Recheck triggers row now says to re-read the page at rung 1 with fresh bytes instead of a bare "re-fetch".

## [0.27.0] - 2026-10-07

### Added

- **`compress compare ORIG_DIR NEW_DIR [REASONS]` labels a rewrite of a whole skill directory.** It is read-only: a new read-only agent, `compare-labeler` (Read, Grep, Glob), labels every difference across SKILL.md and its reference files as SEMANTIC LOSS, RELOCATED, INTENDED CUT, AMBIGUITY or FALSE POSITIVE, and ends with `VERDICT: BLOCK` when any loss remains or the compared text carries an instruction aimed at the labeler. Text moved into a reference file counts as relocated, not lost, and the optional REASONS file lists each intended cut with its deletion-test reason. A new eval case covers a relocated paragraph and a dropped threshold.

### Changed

- **`audit-noise` no longer flags `ticket-pr-residue` in a `SKILL.md` or an `agents/*.md`.** `/skill-quality:check` reports those history notes in a SKILL.md and `/harness-config:audit-instructions` reports them in agent files; the same line in any other markdown still flags.
- **`audit-progressive-disclosure`, `extract-ssot` and `write-for-agents` point to `/playbooks:skill-authoring` for skill size, description and nesting caps** (`## Body`, `## Descriptions`, `## Reference files`) instead of restating the numbers, with `/skill-quality:check` named as the enforcer.

## [0.26.9] - 2026-10-04

### Changed

- **extract-ssot's orchestrated mode inlines rate-limits's updated operable floor and drops a stale snapshot claim.** The Account switch bullet no longer says a headless-only machine never refreshes the snapshot file; it says the file names an account only as of a session's last API response and a paused lane's Monitor ticks never write it. The reactive-only note no longer says the snapshot carries no account identifier: it carries one when the writer could attribute the reading.

## [0.26.8] - 2026-10-04

### Added

- **`write-for-agents` gains three `claude plugin eval` cases (tag `pocock-34`) under the plugin's `evals/`.** Two check that trimming an AGENTS.md keeps a row mapping a misleading error to its real cause while cutting derivable filler; a control checks that a row whose error already names its own fix is cut.

### Changed

- **`write-for-agents` description names trimming an existing CLAUDE.md or AGENTS.md as a trigger ([#6381](https://github.com/melodic-software/claude-code-plugins/issues/6381)).** It adds 'trim this AGENTS.md', 'cut it down to what earns its place' and 'prune what an agent could derive'; every earlier trigger phrase stays. The skill fired in 0 of 9 runs of the cases above, whose prompts all ask for a trim.

## [0.26.7] - 2026-10-04

### Changed

- **`extract-ssot`'s orchestrated mode calls `rate-limits.json` the snapshot file, not the tee file**, matching rate-limits's reader contract. The inlined floor's first bullet is now `Snapshot file (fixed path)`; the path and values are unchanged.

## [0.26.6] - 2026-10-04

### Changed

- **Shared `prerequisites` checker copies synced ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)); no change to this plugin's behavior.**

## [0.26.5] - 2026-10-04

### Changed

- **The inlined loop-lane rate-limit floor pauses at 95%, not 90%.** Orchestrated `extract-ssot` runs now pause when either window reports `used_percentage >= 95` and re-check an account switch against 95, matching rate-limits 0.14.0's reader contract.

## [0.26.4] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.26.3] - 2026-10-03

### Changed

- `scripts/allowed-tools-pairing.test.sh` and `skills/compress/scripts/detect-caveman.test.sh` declare the files they read without naming them in `# test-scope:` headers, so CI's test selection runs them when one of those files changes. Nothing the plugin runs changed.

## [0.26.2] - 2026-10-03

### Changed

- Shared `prerequisites.sh`, `prerequisites.ps1` synced ([#5843](https://github.com/melodic-software/claude-code-plugins/issues/5843)); no change to this plugin's own behavior.

## [0.26.1] - 2026-10-02

### Changed

- **Shared `parse-concern-value.sh` synced ([#5837](https://github.com/melodic-software/claude-code-plugins/issues/5837)); no change to this plugin's skills.**
  It is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copy.

## [0.26.0] - 2026-10-02

### Added

- `prerequisites.json`, declaring the external tools this plugin runs and what stops working
  without each, and the generated `lib/prerequisites.mjs` checker with its `.sh` and `.ps1`
  stubs that read it ([#5841](https://github.com/melodic-software/claude-code-plugins/issues/5841)).

## [0.25.2] - 2026-10-03

### Changed

- Cross-plugin routing to plugins that now install disabled says "enabled" where it said "installed": an installed but disabled plugin exposes no skills ([#5934](https://github.com/melodic-software/claude-code-plugins/issues/5934)).

## [0.25.1] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.
- The `audit-encapsulation` skill description no longer contains angle brackets: placeholders such as `<X>` are now uppercase words. The Agent Skills spec forbids XML tags in a description, and claude.ai strips them.

## [0.25.0] - 2026-10-02

### Changed

- `audit-derivability` routes the model and effort of every `sweep` subagent, explicit or reached
  through the repo-wide escalation, through `/multi-agent:route worker` when that skill resolves,
  passing its `fanout` variant. Without it, subagents inherit the session model, or get `opus` when
  the session model is frontier or unknown, at effort `medium`, and the reply says once that enabling the multi-agent plugin makes this routing
  configurable. A tier the user pins still wins.

## [0.24.7] - 2026-10-02

### Fixed

- `write-for-agents` no longer gives a cream background as its example of a design exclusion.

## [0.24.6] - 2026-10-02

### Changed

- **`write-for-humans` makes the 20-word limit for instruction sentences a hard cap.** The load
  rules in `reference/sentence-rules.md` no longer say "about 20" for instructions.
- **`write-for-humans` adds three house rules to its load layer**: simple verb forms, one topic per
  paragraph and at most six sentences per paragraph. `sentence-rules.md` states them as our
  decisions, and `sources.md` points at the specification rules they come from.
- **`write-for-humans` records that AI-checked STE is unverified.** `reference/sources.md` states
  our decision, links the STEMG white paper on AI, and carries a new as-of date for the STE record.

## [0.24.5] - 2026-10-02

### Changed

- **`audit-progressive-disclosure` holds its thresholds as our settings with pointer records.**
  `context/tier-model.md` states each number and rule in our words, with a pointer, an as-of date
  and a recheck trigger, and `SKILL.md` lists its sources by topic only. The missing-TOC check
  records that two Anthropic sources disagree on the threshold (100 versus 300 lines), so a file
  between the two gets awareness only and neither number is presented as the single official rule.
- **`write-for-humans` records its four fallback layers in the links-only shape.** The layers in
  `reference/sources.md` are this plugin's selections from published standards, each with our
  decision, a pointer, an as-of date and a recheck trigger.
- **`write-for-humans` runs checks instead of a self-check.** After writing it runs the project's
  prose linter and `/ai-slop:audit`, or reports that the AI-tell check did not run.
- **`write-for-agents` names which surfaces are system prompt**: a subagent body, an output style,
  and the launch flags that replace or append to the system prompt. Everything else reaches the
  model as conversation content.
- **`rename-references` sets a binary done criterion** for its stale-path pass: zero orphans and
  zero stale-but-functional rows, or each remaining row named.

## [0.24.4] - 2026-10-02

### Fixed

- The `audit-derivability` `argument-hint` uses Claude Code's official bracket notation: it keeps
  alternatives inside brackets with an unspaced `|`.
- The `rename-references` `argument-hint` uses Claude Code's official bracket notation: it lists the
  actions the skill accepts.
- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action.

## [0.24.3] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.
- The `audit-encapsulation` description no longer leads with "audit and remediate": it says
  remediation runs only behind an explicit `fix <file>:<line>`, which the verb-contract check in
  `skill-quality` requires of an `audit` skill.

## [0.24.2] - 2026-10-01

### Changed

- **`audit-noise` ghost-ref detection no longer reads `.claude/topic-docs.yaml`.** The detector ignores its `memory_dir` and `contract_dir` roots and no longer flags `docs/topics/<slug>/` paths, because the topic-docs convention no longer exists. It still flags concrete `.work/<slug>/` children and the retired `.claude/notes/`, `.claude/handoffs/` and `.claude/review/` locations.

## [0.24.1] - 2026-10-01

### Changed

- `write-for-agents` points at the Sonnet 5.5 model-adaptation chapter.

## [0.24.0] - 2026-10-01

### Changed

- **Breaking:** the `setup`, `audit-file-names`, `realign-file-names` and `generate-file-name-gate`
  skills moved to the new `docs-naming` plugin; install it to keep them. `docs-hygiene` no longer
  ships them. The config files are now `.claude/docs-naming.json` and `.claude/docs-naming.local.json`
  (`docs-naming` reads the old `.claude/docs-hygiene*.json` names for one release with a warning), and
  the memory directory and artifact type are renamed to `docs-naming`, so a rename plan in flight
  needs a re-audit.

## [0.23.21] - 2026-09-30

### Changed

- Test-only: the suites remove their temporary directories on exit. No behavior change.

## [0.23.20] - 2026-09-29

### Changed

- The `extract-ssot` orchestrated-mode context carries the guard floor's new `Account switch` bullet, byte-for-byte with the reader contract.

## [0.23.19] - 2026-09-29

### Fixed

- **`resolve-config.sh`** treats a `--root` that is the home directory (or an ancestor of it) or is
  not inside a git working tree as having no team or overlay layer: `paths` reports both as
  not-applicable and only the user-global file is read. A team or overlay path that is the
  user-global file is reported as such and read once. The classifier is `lib/config-root.sh`, a
  synced copy of the source-control resolver.

## [0.23.18] - 2026-09-29

### Fixed

- **`audit-progressive-disclosure` checks upstream ownership before proposing a treatment.** A new
  hard rule greps the repo for synced, vendored, generated or upstream markers on the target and
  reads `docs/adr/` and `docs/decisions/` for a recorded tier or owner. On a hit the finding
  stays, its treatment is `file with the owner, citing the decision`, and its disposition is
  `upstream`. A Tier 3 row never carries a treatment. `tier-model.md` states the recorded-reason
  and upstream-owner exemptions, and a synced-rule eval covers the routing
  ([#5173](https://github.com/melodic-software/claude-code-plugins/issues/5173)).

## [0.23.17] - 2026-09-29

### Fixed

- **`audit-file-names` no longer reads an empty scan root as a clean tree.** `inventory.sh` warns
  on stderr when it scans no files, and `emit-findings.sh` exits 3 when the inventory scanned zero
  files over an existing plan that holds findings, unless `--replace` is passed, so a re-audit
  cannot drop recorded decisions. `SKILL.md` and `reference/config.md` define `SCANNED 0` as an
  empty root and direct the zero-offender run to a `findings: 0` plan.

## [0.23.16] - 2026-09-29

### Changed

- **The plugin contract is ratified.** `reference/plugin-contract.md` drops the proposed status.
  Boundary 5 now matches the shipped skills: writes are opt-in and confirmation-gated per
  invocation or per batch, and file-name renames are gated per file. The listing-budget rule is
  the 8,000 default in `check-listing-budget.sh` alone, and the decision record is a four-part
  claim, basis, as-of, recheck. The file-name skills are slated to move to a `docs-naming` plugin
  ([#4142](https://github.com/melodic-software/claude-code-plugins/issues/4142),
  [#5348](https://github.com/melodic-software/claude-code-plugins/issues/5348)).

## [0.23.15] - 2026-09-29

### Fixed

- **`audit-derivability` keep verdicts are sampled, and recorded decisions are checked before every
  delete.** The rubric names the routing-index row as an explicit exception to the
  derivable-from-primary-sources rule, so a launch-loaded routing doc is never `delete`. A keep
  sample has a size rule, a diverged and a converged outcome, and `sampled`/`overturned` counts in
  the aggregate line. `git log` runs before every `delete` and `convert-to-pointer`, and a
  commit-recorded decision ships the verdict provisional as `reverses a recorded decision`. A
  spot-test of a launch-loaded file must use `Explore` or `Plan`. Three evals cover the new cases
  ([#4573](https://github.com/melodic-software/claude-code-plugins/issues/4573)).
- **`extract-ssot identify` documents `--inline` and uses one term for an all-refused survey.** The
  identify Flags table and the `Full form:` argument line list `--inline`, and both files call an
  all-refused survey a "closed record"
  ([#4713](https://github.com/melodic-software/claude-code-plugins/issues/4713)).
- **`write-for-agents` states the CLI append-flag facts once.** The three flag rows in
  `reference/agent-doc-surfaces.md` are one pointer row to the "CLI prompt appends" section, and the
  tracker tag is gone.
- **The plugin contract is marked proposed.** `reference/plugin-contract.md` and the README say the
  charter is pending the owner's decision on
  [#4142](https://github.com/melodic-software/claude-code-plugins/issues/4142). The Decision text
  is unchanged.
- **Changelog bodies corrected in place, headings kept.** Edited entries: 0.23.8 (a copy of 0.23.5,
  now "No functional change"), 0.23.9 (drops the tracker item id), 0.23.10 (now describes the "CLI
  prompt appends" section it shipped), and 0.23.11 (a copy of 0.23.10, now "No functional
  change").

## [0.23.14] - 2026-09-28

### Fixed

- **An emitted file-name checker names a missing git under bash 5.3.** The checker found its own
  directory with `dirname`, so with coreutils off PATH bash 5.3 failed `cd ""` first and printed
  that error instead of `git is required`. It now uses parameter expansion. Re-run
  `/docs-hygiene:generate-file-name-gate` to pick this up in an already-emitted checker.

## [0.23.13] - 2026-09-28

### Changed

- **Argument hints** on `extract-ssot`, `rename-references` stay inside the 100-character house style
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)).
  Examples, defaults, and flag catalogs that exceeded the budget now live in the skill body.

## [0.23.12] - 2026-09-28

### Added

- **`extract-ssot batch --commit-mode=<per-wave|single|none>`.** A caller chooses one commit per
  wave (the unchanged default), one commit for the whole run, or no commits.

## [0.23.11] - 2026-09-28

### Changed

- No functional change. No plugin file changed; this release restates the 0.23.10 entry.

## [0.23.10] - 2026-09-28

### Changed

- **`write-for-agents` gains a "CLI prompt appends" section**
  ([#4027](https://github.com/melodic-software/claude-code-plugins/issues/4027)).
  `reference/agent-doc-surfaces.md` records that `--append-system-prompt-file` is not `-p`-only,
  and that the two `--append-subagent-system-prompt` forms are `-p` only, cannot be combined, and
  need Claude Code v2.1.261 (file form) or v2.1.205 (text form) or later.

## [0.23.9] - 2026-09-28

### Changed

- **`write-for-agents` CLI surface table names the file and subagent append flags**
  ([#4027](https://github.com/melodic-software/claude-code-plugins/issues/4027)).
  `reference/agent-doc-surfaces.md` now lists `--append-system-prompt-file`,
  `--append-subagent-system-prompt`, and `--append-subagent-system-prompt-file` beside
  `--append-system-prompt`. Re-read cli-reference 2026-09-28. The marketplace spec
  `docs/specs/agent-doc-surfaces.md` gains the same rows.

## [0.23.8] - 2026-09-28

### Changed

- No functional change. Duplicate of 0.23.5 (#4661); the description trim shipped there.

## [0.23.7] - 2026-09-28

### Changed

- **Plugin contract recorded (#4142).** Five concerns (authoring, in-page
  quality, whole-document worth, cross-file structure, enforcement) and five
  boundaries (not a prose-style engine, not a linter, not a code-comment tool,
  not a commit or PR authoring tool, not an auto-applier) are the charter a
  future skill is measured against. The file-name set stays in this plugin;
  a `docs-naming` split is a separately briefed extraction, not this change.
  Record: [`reference/plugin-contract.md`](reference/plugin-contract.md).

## [0.23.6] - 2026-09-28

### Changed

- **`audit-derivability` routing-only docs (#4573, F1).** Factor 1 and the spot-test protocol now
  cover pointer-only agent docs (`convert-to-pointer (already satisfied)`), with a worked example
  for routing-only root `CLAUDE.md`.

## [0.23.5] - 2026-09-28

### Changed

- **Skill descriptions trimmed to 500 characters or fewer (#4661).** Ten of the 11 listed skills
  ran over 500. Each now leads with its use case, keeps its quoted trigger phrases, and names its
  nearest sibling. What the bodies already carry is cut: verdict-weighing axes, classification
  detail, and the long "not for" lists. `check-listing-budget.sh plugins/docs-hygiene/skills` goes
  from 7,985 to 5,234 characters, under the 8,000 default. No skill is renamed or merged, and
  `setup` and `generate-file-name-gate` stay user-invoked and unlisted.

## [0.23.4] - 2026-09-28

### Fixed

- **`audit-noise`'s pre-computed sample keeps the `status: no-targets` line.** The sample filter dropped it, so a clean tree read `Summary total: files=0` with nothing marking it as a run that scanned nothing, contradicting the output-schema section. An agent could report a clean audit instead of making the repo-wide offer.
- **`audit-noise`'s repo-wide run sizes the judgment pass to the corpus.** A corpus small enough for one inline reading is read in full in the main session, with no subagent fan-out and no separate verification pass. The fan-out stays for corpora large enough to pay for it.
- **`extract-ssot identify` surveys a small corpus inline.** Step 2 reads a small corpus in the main session and greps each candidate, so every lead is Tier 0 on arrival instead of a subagent roster that has to be re-grepped. A new `--inline` flag forces that route at any size, and a new anti-pattern names the subagent survey over a corpus smaller than its verification cost.
- **`extract-ssot identify` persists a roster only when a candidate is actionable.** An all-refused run records its refusals as one `status: closed` line in the working notes and routes new refusal patterns to `context/lessons.md`. "Active candidate roster" is now defined once in `SKILL.md`, and the three resume gates cite it, so a closed record no longer makes a later bare invocation resume. Notes stay out of the tracked tree when the caller forbids commits.
- Evals cover the small-corpus route for both skills, the all-refused roster, and the `status: no-targets` sample.

## [0.23.3] - 2026-09-27

### Changed

- `compress`'s Phase A worker prompt writes its nine hard rules as "Never ..." instead of all-caps "NEVER ...". Every rule is unchanged, and the write-scope fence (`Touch ONLY <ABSOLUTE-PATH>. FORBIDDEN: ...`) keeps its emphasis (#4120).

## [0.23.2] - 2026-09-27

### Changed

- `audit-noise` names `/attribution:audit` where it named `/provenance:audit`, since the
  provenance plugin is now `attribution`. The skill body, one eval expectation, and comments in
  `noise-shapes.sh` and `detect.test.sh` change; detection behavior does not.

## [0.23.1] - 2026-09-25

### Changed

- Comment-only pass with /code-tidying:dissolve-comments: restating comments, history narration and ticket back-references removed from scripts and tests, over-budget rationale shortened. Every edit is certified comment-only by a token-level proof, so behavior is unchanged; the removed text is recorded in the commit bodies.

## [0.23.0] - 2026-09-23

### Added

- **`write-for-agents` names the finish line and the stops.** Task-shaped and long-run
  instructions state when to keep going and when to stop and ask, keep a task file on long runs,
  and end with a report that leads with what the human owes. The skill also asks for outcomes
  rather than thinking (think-carefully lines follow `audit-instructions` I8-f for the target
  model, so they are dropped for Opus 5.5; no requests to reproduce reasoning) and for
  named design exclusions instead of "avoid a generic look".
- **`audit-encapsulation`'s opt-in worker fan-out** checks each worker's evidence before accepting
  its classification.

## [0.22.12]

### Fixed

- **`detect.sh` classifies a repository-root `AGENTS.md` as always-loaded.** `CLAUDE.md`, `CLAUDE.local.md`, and `AGENTS.md` are `tier=always` when the file's directory contains `.git`, including an absolute path to that root file. A repository-root `MEMORY.md` is not session-loaded, so it does not take that test. The same basename nested under another directory stays `invocation`. The repository-root check runs outside the `if`, so a failure there still stops the script. A backtick span is a pointer when, after a `#anchor` is stripped, it contains a slash, ends in `.md`, and uses only path characters; it resolves beside the linking file the way a markdown link does. A command, a flag, or a short token such as `SKILL.md` is not a pointer. The same target on the same line is counted once. Hub reachability uses the same backtick pointers, so a spoke cited as `context/detail.md#section` is not reported as an orphan.

## [0.22.11]

### Fixed

- **The case-collision pass compares one nul-delimited listing.** `git ls-files` without `-z` C-quotes a path that contains a non-ASCII byte, a tab, or a newline, so that quoted text never matched the raw path from the `-z` listing and the collision was missed. Both `scripts/check-docs-naming.sh` and the emitted gate template now read `git ls-files -z` once and fold those same bytes.
- A case collision on a path that holds a newline is now one finding per path. The raw newline split the finding into several lines on stderr; such a path and its folded form are now shown `%q`-quoted, in both `scripts/check-docs-naming.sh` and the emitted gate template.
- The emitted-gate suite no longer treats a ShellCheck that rejects `--rcfile` as a dirty emission. That flag is how this repo's `.shellcheckrc` is applied; without it the case is skipped, and a build that accepts the flag still fails the suite when the emitted pair is not clean.

## [0.22.10] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.22.9]

### Fixed

- **`write-for-agents`'s surface reference said Claude Code does not read `AGENTS.md` natively.**
  It does, since v2.1.277, where no `CLAUDE.md`, `.claude/CLAUDE.md` or `CLAUDE.local.md` sits in
  the working directory or above it. The row now matches `docs/specs/agent-doc-surfaces.md`, which
  that reference is declared to be fed by, and the cross-tool table stops listing Claude Code as
  the exception. The availability set is remote-flag gated and moves, so the row points at
  `instruction-placement`'s `skills/migrate/reference/sources.md` for it instead of restating it
  where it would rot.

## [0.22.8]

### Fixed

- **`audit-noise`'s `citation` shape now matches the origin notes its own table already claimed.**
  The cue list gains the origin verbs (`ported from`, `copied from`, `migrated from`, `adapted
  from`, `borrowed from`, `lifted from`, `taken from`) and the dated forms
  (`added`/`merged`/`introduced`/`backported`/`ported` before an ISO date). The verb-from cue must
  open the line, follow a list bullet, or follow a comma, semicolon, colon, or opening parenthesis;
  the dated cue takes every anchor but the parenthesis. Both must also END on a boundary, so
  `Ported fromage` and a date running on into more characters (`Added 2026-09-011`) match nothing;
  an ISO-8601 time is spelled out, so `Added 2026-09-01T12:00:00Z` still is a finding.
  That keeps ordinary prose such as "the data was copied from the upstream table" out. A line
  carrying an inline or full reference link, or a bare URL, stands the two new cues down, because a
  pointer is the artifact `provenance:audit` asks an author to write; a shortcut reference link
  (`[the guide]` with its definition elsewhere in the file) is not stood down, because the line-level
  predicate has no view of the file's link definitions. The shape stays Tier 1 and the treatment stays relocate-or-strip. The six
  pre-existing cues are unchanged and are not stood down.

### Changed

- The `citation` row says "inline origin notes" where it said "inline provenance attribution", and
  both `ticket-pr-residue` surfaces say "bare back-reference" where they said "bare provenance".

## [0.22.7]

### Changed

- detect.sh and emit-findings.sh in the audit-noise skill validate option values through one sourced lib helper instead of two private copies. Diagnostics, findings and exit codes are unchanged.

## [0.22.6]

### Changed

- The allowed-tools pairing suite now prints a NOTE line for any skill that names no expected-granted arm instead of silently skipping the granted-set comparison. Exit codes and every PASS and FAIL string are unchanged.

## [0.22.5]

### Changed

- Merge the preamble and ticket regexes, hoist the prohibition cues, drop the dead stdout twins and the extra frontmatter tail loop, and share the fixture and runner helpers in audit-noise (behavior unchanged).

## [0.22.4]

### Changed

- Drop the duplicate SKILL.md hub pass in audit-progressive-disclosure and the redundant empty-hits early exit in audit-encapsulation (behavior unchanged).

## [0.22.3]

### Changed

- Emit the compress audit-scan rows and the detect-caveman states through one helper each, expand the basename inline and share the fixture and stub setup in their suites (behavior unchanged).

## [0.22.2]

### Changed

- The `apply-rename.sh` suite builds and audits its fixture tree once and copies the result into each case that starts from the untouched tree, instead of rebuilding the repository and re-running the three audit stages per case. Cases that change the tree before the audit still audit their own tree. The assertions and the executor are unchanged; the suite's wall time on Windows Git Bash drops because most of it was process spawns in the repeated audits.

## [0.22.1]

### Changed

- The `allowed-tools` pairing gate's header and fail message no longer give "never substituted there, inert grant" as their reason. `${CLAUDE_PLUGIN_ROOT}` does substitute in a plugin skill's `allowed-tools`, with a v2.1.0 floor. The gate is unchanged and still requires the skill-local path, because the docs establish substitution rather than runtime matching on every host.

## [0.22.0]

### Added

- **`setup`: a check-centric setup skill for the plugin's first consumer
  configuration surface.** `.claude/docs-hygiene.json` carries the values the
  file-name skills act on: the scope roots, the casing rule and its regex, three
  exemption sets, the reference tiers and the forms each one allows, the sweep
  exclusions, and the generated files with the command that rebuilds each.
  `check` resolves all three layers, names the layer behind every key, and
  verifies that the regex compiles, each tier names a known form, each
  regenerator resolves past its interpreter, the team layer is tracked, and the
  personal overlay is ignored. `apply` writes the team layer per key,
  idempotently, and edits no other file.
- **A policy floor on the keys that decide what a rename does to a tree.**
  `tiers`, `generated`, `sweep_exclude`, `sweep_exclude_sites`, and the three
  `exempt_*` keys accept additions from a personal layer and never removals, and
  `generated` is team-layer only, because a regenerate command is a shell command
  a later skill executes. `rule`, `regex`, and `redirect_map` are nearest-wins.
  Keys, defaults, and provenance are documented in `reference/config.md`, and the
  surface has a row in the marketplace's config-cascade Implementers table.
- **`scripts/resolve-config.sh`**, the one resolver every file-name skill reads
  the merged document through. It takes `--root`, so a second worktree or a
  fixture is addressed explicitly rather than inherited from the environment, and
  it strips the carriage returns a native Windows `jq` emits.
- **`audit-file-names`: a read-only inventory of a tree's file names, and the
  rename plan the realign stage consumes.** It proposes a legal name per
  offender, finds every reference to each one, classifies each site by shape
  (markdown link, backtick path, absolute URL, table cell, prose, bare stem) and
  by the tier its file belongs to, and derives what the tier's form table allows.
  A case-only collision refuses the whole plan rather than one finding, because
  two such paths cannot coexist on a case-insensitive checkout. Existence is
  asked of the git index, never the filesystem, which answers for the wrong
  spelling on exactly those platforms.
- **A bare stem that is one plain word is reviewed, never edited.** The anchored
  stem pattern consumes the surrounding character, so a rename of `catalog`
  cannot reach inside `catalog-taxonomy`, and a stem that is also an ordinary
  English word is escalated with its line instead of rewritten on a text match.
- **Finding ids come from the old path**, not from rank, so an id names the same
  rename across re-audits and a re-audit merges by id and carries every accepted
  or declined decision forward. The artifact's shape, status arcs, and decline
  durability are documented in `context/file-name-findings.md`, and its home
  resolves through `reference/topic-docs.md`.
- **`realign-file-names`: the executor, gated one file at a time.** Each explicit
  `FN-xxxxxxxx` is one acceptance and nothing else is: a range, a glob, a count,
  `all`, or a blanket yes is refused out loud and the current finding
  re-presented. Per finding it moves the file with `git mv`, rewrites only the
  reference shapes each citing file's tier allows, leaves frozen and ambiguous
  sites listed and untouched, and rebuilds any generated record by the command
  the configuration declares. It never commits and never bumps a version.
- **The drift guard is per site, not per file.** In a real doc tree the renamed
  files cite each other, so applying the first finding edits a file the second
  names and a whole-file hash would block every rename after the first. The old
  path must still be in the index and each site's recorded line must still carry
  the old name; anything else is reported and skipped. `applying` is written
  before the move and cleared after the last edit, so an interrupted run resumes
  rather than blocking, and edits go back through the same inode so a sweep
  across executable scripts does not strip their mode bits.
- **`generate-file-name-gate`: the check that actually enforces the rule.** A
  path-scoped rule file loads when a covered file is READ, never when one is
  created, so it cannot catch the new name that breaks the convention. This
  skill emits a standalone bash checker and its own suite, with the rule, the
  roots, and every exemption inlined from the resolved configuration, carrying
  no run-time dependency on this plugin. `--rule` additionally writes the
  path-scoped rule, opt-in because a repository may deliberately carry no
  pointer rule where a deterministic oracle already exists. Rendering goes
  through `awk -v` and a literal splice rather than a `sed` substitution, so a
  consumer's regex cannot corrupt the emitted script.

### Changed

- **Eight descriptions trimmed for the shared listing budget.** `compress`,
  `audit-progressive-disclosure`, `audit-noise`, `audit-derivability`,
  `write-for-agents`, `write-for-humans`, `extract-ssot`, and `audit-file-names`
  lose prose only; every quoted trigger phrase is unchanged. The plugin's eleven
  listing-eligible skills now fit the 8,000-char budget with the two new ones
  included, and no docs-hygiene row remains on the marketplace's
  description-cap baseline.
- **`rename-references` points at the tree-wide siblings.** Its `## Next` and a
  description clause name `audit-file-names` for a whole tree audited against a
  casing rule, which is the case its own per-rename sweep does not cover.
- **`audit-noise` recognizes `docs-hygiene` as a reserved concern root.** The
  rename plan lives at `<memory_dir>/docs-hygiene/<branch-slug>/file-names.md`,
  so a document naming that home in bare form was being reported as a ghost ref
  to an ephemeral path. The bare root is exempt now; a concrete child under it
  still flags, exactly like every other reserved name. The topic-docs convention
  carries the matching reservation at 3.3.0.

## [0.21.47]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.21.46]

### Changed

- **`audit-noise`, `write-for-humans`: description prose no longer addresses the reader.** Anthropic's skill-authoring guidance keeps first and second person out of a description because it is injected into the system prompt; the rewritten clauses name the user, the session, or the repository instead. Quoted trigger phrases are unchanged.

## [0.21.45]

### Changed

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and
  defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's
  em-dash gate reads.
- **Every markdown surface in the plugin passes `/ai-slop:audit`.** Em dashes in the plugin's own
  prose (the README, this changelog, every skill body, and the context, reference, action, and
  template files under each skill) are rewritten as a comma, a period, a colon where a definition
  or list follows, or a restructured sentence; headings that carried one take the colon form, and
  every Contents entry pointing at a renamed heading follows. Reflexive `load-bearing` becomes the
  concrete word it stood for. No check, shape, tier, verdict, or exit code changed.
- **Two em dashes are kept deliberately, each inside an ignore marker naming why.** One is a
  verbatim Microsoft guidance quotation in the progressive-disclosure tier model. The other is a
  detector specimen in an `audit-noise` fixture: the bold-roster matcher in
  `skills/audit-noise/scripts/lib/noise-shapes.sh` matches the em dash and nothing else, so the
  fixture has to carry it for `detect.test.sh` to keep passing.
- **`extract-ssot` now prescribes a colon, not an em dash, as its citation separator.** The
  1-line inline summary template, both worked examples, the wrapped-heading form, the
  skill-chaining form, the execution-checklist row, and the anti-patterns template all take
  `"<heading>": <=80 char description>`. The rationale line changed with them: it previously
  argued the em dash was preferred over a colon for visual scanning, and now records that the
  colon is the separator because this repository's house style admits a colon where a description
  follows and admits no em dash at all. This changes what the skill asks its users to write, not
  only how the skill itself reads.
- **Changelog, in-place wording corrections to released entries:** the same em-dash and jargon
  rewrite was applied inside
  `[0.21.34]`, `[0.21.24]`, `[0.21.22]`, `[0.21.7]`, `[0.21.6]`, `[0.21.5]`, `[0.21.4]`,
  `[0.21.3]`, `[0.21.2]`, `[0.21.1]`, `[0.21.0]`, `[0.20.1]`, `[0.20.0]`, `[0.19.2]`,
  `[0.19.1]`, `[0.19.0]`, `[0.18.2]`, `[0.18.1]`, `[0.18.0]`, `[0.17.2]`, `[0.17.0]`,
  `[0.16.0]`, `[0.14.7]`, `[0.14.5]`, `[0.14.4]`, `[0.14.2]`, `[0.14.0]`, `[0.13.0]`,
  `[0.12.2]`, `[0.12.1]`, `[0.12.0]`, `[0.11.0]`, `[0.10.0]`, `[0.9.6]`, `[0.9.5]`,
  `[0.9.4]`, `[0.9.3]`, `[0.9.2]`, `[0.9.1]`, `[0.9.0]`, `[0.8.7]`, `[0.8.6]`, `[0.8.4]`,
  `[0.8.3]`, `[0.8.2]`, `[0.8.1]`, `[0.8.0]`, `[0.7.1]`, `[0.7.0]`, `[0.6.0]`, `[0.5.0]`,
  `[0.4.0]`, and `[0.3.0]`. Wording only; every entry's facts are unchanged. Nine dated release
  headings also took the Keep a Changelog form `## [x.y.z] - YYYY-MM-DD`, which is what
  `scripts/check-changelog-parity.sh` parses.

## [0.21.44]

### Changed

- **`audit-progressive-disclosure`**: pointer-quality criterion 6 in `context/tier-model.md`
  names both Claude Code MCP tool-name forms (`mcp__<server>__<tool>`, and
  `mcp__plugin_<plugin-name>_<server-name>__<tool-name>` for a plugin-bundled server) with a
  dated basis and recheck trigger, and notes that the platform page's `ServerName:tool_name`
  form is not the harness form.

## [0.21.43]

### Added

- **`audit-noise`, `audit-progressive-disclosure`**: a `## Next` section naming the skill that
  normally runs after this one, in the mention-only shape the skill-body rule describes.

## [0.21.42]

### Changed

- Date the bundled `/batch` claim, the SkillsBench and MDEval evidence, and the public-surface-contract basis; drop the unsourced practitioner-skill failure figure; point five gather blocks at the composition record (prompt-audit follow-up F6)

## [0.21.41]

### Changed

- **audit-noise:** the emit-findings comment and the negation-trigger-fence fixture no longer describe check-skill check 3 as a hard-FAIL gate (prompt-audit follow-up F5).
- **audit-progressive-disclosure, compress, rename-references:** the inert `shell: bash` frontmatter key is dropped, since no injection remains in the file (prompt-audit follow-up F12).

## [0.21.40]

### Changed

- **`audit-noise`:** `enforceability` joins the reserved first-level memory-root names the
  `ghost-ref` shape exempts in bare form. The roster is executable code in
  `scripts/lib/noise-shapes.sh`, so the change lands there, in the comment roster above it, in
  both prose rosters in `SKILL.md`, and as a bare/child fixture pair in `scripts/detect.test.sh`.
  Without it, a binding's own `.work/enforceability/<branch-slug>/` citation reads as a
  false-positive ghost ref. `instruction-placement` is not yet in this roster; adding it belongs
  to the change that reserves that name, not to this one.

## [0.21.39]

### Changed

- **`write-for-humans`:** the surfaces it excludes, existing prose and PR bodies, now route to
  `/writing:be-concise` in the body, presence-gated with a stated fallback. The frontmatter
  description is byte-identical, since it already sits past the 1024-codepoint field cap.
- **`write-for-humans` evals:** case 5 asserts the route alongside the decline, pinned to the
  skill by name so the case cannot load the skill whose boundary it tests.
- **`write-for-agents`:** points at the two universal rules in `/writing:be-concise`, no excess
  words and factual tone, and states that the human-only scannability rules do not apply to
  agent-facing text.

## [0.21.38]

### Changed

- **`extract-ssot`:** the inlined rate-limits "Operable floor" block in
  `context/orchestrated-mode.md` now states that the tee file carries an `account.email` field when
  the writer could attribute the observation, replacing the claim that it carries no
  account-identifier field. Synced from the reader contract that owns the block;
  `scripts/check-loop-lane-floor-drift.sh` holds all six copies equal.

## [0.21.37]

### Changed

- **`audit-noise`:** the body-scope fence now states what `check-skill.sh` actually does. It warns
  on a dropped trigger phrase rather than hard-failing, and the reason is the auto-invocation
  regression itself. The same correction lands in the `emit-findings.sh` header comment and in the
  eval case that asserted the old claim. The `negation` scope gates state their principle instead
  of a past sample count, the shape-count sentence points at the function that owns the number, and
  the action router says there is one action instead of naming unbuilt ones.
- **`audit-derivability`:** the spot-test rule states that an Agent-tool fork inherits the parent
  conversation, in all three places, instead of hedging that rule against an internal tracker issue.
- **`audit-progressive-disclosure`:** the action router says there is one action instead of naming
  an unbuilt `split` action.
- **`compress`:** removed the frontmatter justification citing guidance that does not exist and the
  gotchas provenance preamble; the scope default and the circuit breaker now state their mechanism,
  with the dated calibration record moved to the `## History` section; the request budget states a
  per-file rate rather than one past corpus size; the fixture gate keeps only its reason.
- **`extract-ssot`:** the bucket rules read as the current rules rather than a diff against an
  earlier version, in seven places across five files; the lesson Source fields are genericized;
  side-note guidance names the reader's need instead of a numeric ceiling; the survey sanity check
  no longer sets a findings floor; the worker-tiering rule drops the pinned model example; and
  `--parallel-waves` is declared in the inputs block, the flag table, and the argument hint.
- **`rename-references`:** the sweep and triage rules state their present-tense mechanism instead of
  narrating the founding incident, three bare issue numbers are gone, and the audit default is
  described by what it does rather than by compatibility with an older behavior.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1 (docs/specs/prompt-audit-skills-2026-09.md).

## [0.21.36]

### Fixed

- **`audit-derivability`, `audit-noise`, `audit-progressive-disclosure`, `compress`,
  `rename-references`:** the git pre-compute lines moved out of `## Pre-computed context` into a
  "Repository context. Gather first" body section of individual Bash calls, one command per call,
  each `head` bound kept inside its command and a failure read as an unknown value. The harness
  composes a skill's whole pre-compute block into one shell invocation, and a worktree-isolated
  session refuses a git-bearing compound command, which blocked these skills from loading inside a
  worktree. Same shape as the worktree skill's fix in #1619. Non-git pre-compute lines stay where
  they were. rename-references gathers rename pairs as two calls, unstaged and staged, each bounded
  to 15. audit-progressive-disclosure names the gathered sample.

## [0.21.35]

### Changed

- **`audit-encapsulation/detect.sh` merges three worktree filter arms into
  one.** The `.worktrees/`, `.claude/worktrees/` and `.git/worktrees/` branches
  each set `mech_filtered=1` and did nothing else, so the three `elif` arms
  become one condition. Checked over 1,681 file and text pairs; the whole-repo
  run in all four flag modes is byte-identical at 891 and 717 lines, and a
  purpose-built `.worktrees/` fixture confirms the merged arm still filters.
- **`compress/detect-caveman.sh` keeps its `head -1` truncation guard, now
  placed after the CR strip rather than before it.** The sweep removed the
  guard on the reasoning that the jq filter `.[0].id // empty` already emits at
  most one line, then restored it when that reasoning was falsified: `jq -r`
  prints a string containing a newline across several lines, so a plugin id
  carrying a newline makes the script emit a third line and break the two-line
  contract `compress/SKILL.md` Step A parses. The `\r\n` variant diverges too,
  because the existing `tr -d '\r'` strips CR but not LF. No real plugin id
  carries a newline and no fixture covers one, so the defect was latent rather
  than operational, but the guard had been dropped on a proof that does not
  hold. The new position is equivalent, since `tr` deletes characters without
  touching line boundaries. Suite green at 14 cases.

## [0.21.34]

### Fixed

- **Two suites cleaned up none of the fixture directories they created.** Both
  registered fixtures in a bash array, but the constructor runs inside a
  command substitution, so the append happened in a subshell and never reached
  the trap. Measured with an isolated `TMPDIR`, `audit-encapsulation` leaked 27
  directories per run and `audit-progressive-disclosure` 6; both now leak zero,
  including on a forced-red run and on an interrupt. The ledger is now a file,
  and its records are NUL-delimited: with newline-delimited records a newline
  inside `TMPDIR` splits one path across two records and the trap removes the
  truncated prefix, a directory outside the fixture set.
- **The caveman suite left a stub directory behind in the plugin tree.** It now
  builds under `mktemp -d`, so a run leaves the working tree unchanged.

### Changed

- **`audit-encapsulation/detect.sh` extracts `resolves_into_self()`** from two
  branches that spelled the same relative-cite resolution twice; the bodies
  differ by no code token once the one prefix is substituted. The absolute-cite
  tests were deliberately left inline, because the `.claude/skills` branch
  matches as a plain substring and the `plugins/*/skills` branch is
  root-anchored, and that difference changes what matches. Two file-non-empty guards
  whose files are re-created immediately above each loop, and a dead alias, are
  dropped.
- **`audit-noise` extracts `no_targets()` and `count_negations()`,** the latter
  replacing a pipeline written out eight times, and simplifies
  `resolve_existing_path`. The `emit-findings.sh` change is comment-only: an
  escaping note now sits above the function it describes, verified by numbering
  and hashing the non-comment lines so no awk source line moved.
- **`compress/audit-scan.sh` drops a default that could never apply,** since
  `wc -l` prints a count on every path including a failed grep.

  Both detector revisions were run over the same pristine tree of 3,523 files
  to remove the self-scan confound; output is byte-identical across ten
  invocations. The extracted predicate was compared against both original
  bodies over 284 cases with zero mismatches, and the seven rewritten emission
  blocks were reproduced by executing the originals and comparing with `cmp`.

### Known issues

- **`from the feature branch` in `noise-shapes.sh` has no trailing word
  boundary,** where every sibling alternative terminates on a digit class, so it
  also fires on "feature branching", "feature branches" and "feature
  branchless". Left unfixed while the detector is in use as a measurement
  instrument.
- **Five `for (k in declined_*)` loops iterate awk associative arrays** over a
  parsed contract surface, and POSIX leaves that order unspecified. Only one awk
  implementation is present on the machine that measured this, so no order flip
  could be exhibited; recorded as latent rather than observed.
- **One awk program uses `\x27` a few lines after a comment** stating that `\x`
  escapes are not portable across awks.

## [0.21.33]

### Fixed

- **`audit-noise`: every finding was declined as outside the repository root on a Git Bash host.**
  `emit-findings.sh` relativized Location against one anchor, `git rev-parse --show-toplevel`,
  which answers `<drive>:/Users/<user>/.../t` while the caller reached the same directory as
  `/tmp/t`. The producer fails closed, so each finding landed in the human-report-only column and
  the decline count said so in a section nothing downstream reads. It now carries the three anchors
  the `claude-config` sibling already had: the caller's own `pwd` spelling (derived by removing the
  sub-path git reports for it), git's toplevel, and `cd`-then-`pwd`.

- **A drive-letter path was treated as relative and joined to the root a second time.** The
  absolute test was `substr(abs, 1, 1) != "/"`, so `D:/repo/doc.md` became `<root>/D:/repo/doc.md`
  and was declined. The producer now shares the sibling's substr-based `is_absolute`, which admits
  a POSIX path, a UNC or root-relative backslash path, and a drive-letter path, and is written
  without a bracket expression holding `/` and `\` because the runner awk is mawk.

## [0.21.32]

### Fixed

- **`compress` `audit-scan.sh` counts path-reference occurrences, not lines.** `grep -Eoc`
  made `path_hits` a line count while the `path_dens > 8` threshold and the "cross-ref
  density %s/kw" label assume occurrences, so two refs on one line under-counted. It now
  uses `grep -Eo | wc -l`, matching the flavor-token counter. An `@`-prefixed path
  (`@docs/a.md`) is one hit: the longer `@…ext` alternative is tried before a bare `@`.
- **Signal 1 accepts a repo-relative `.claude/rules/` path.** The matcher required a
  literal `/` before `.claude/rules/`, so a target spelled from the repo root skipped
  signal 1 and fell through to flavor density. The contract test invokes the scanner
  from the fixture directory with `.claude/rules/example.md`, not an absolute
  `mktemp` path that already matched the old glob.

## [0.21.31]

### Changed

- **audit-noise: the ghost-ref bare-root exemption roster matches topic-docs v3.0.0.** `lanes/`
  (the claude-ops lanes state home, reserved in the v3 wave) and `exports/` (reserved since
  contract 2.5.2 but missing here) join `handoffs/`, `reviews/`, `running-retros/`, and
  `overengineering/` as memory-root concern names exempt in bare form; a concrete child under any
  of them still flags. Tests pin both the bare-form exemption and the child flag for the new names.

## [0.21.30]

### Fixed

- **`audit-noise`: the negation rule's worked example is now attributed to its source.** The example
  rewriting *"Do not use markdown"* into the positive form comes from Anthropic's Claude 4
  best-practices page, but `SKILL.md`'s `## Sources` section credited only Diataxis, markdownlint and
  the topic-docs convention, so a reader could not tell which text came from upstream. Found by a
  repo-wide `provenance:audit` run: three blind rubric judges reached a unanimous STANDS on C3
  (attribution adequacy), because the attribution present did not cover this derivation. The source
  is added with its read date; the pointer was fetched and identity-checked at edit time, and the
  page still carries both halves of the example. Additive only.

## [0.21.29]

### Fixed

- **`audit-derivability`: uncommitted-md probe moved out of the argument-substitution surface.**
  The pre-computed-context injection carried awk `$0` inline in SKILL.md. Skill argument
  substitution rewrites `$<digit>` placeholders anywhere in a skill body (0-based, so `$0` is the
  first argument), so any invocation carrying an argument corrupted the probe before the shell
  ran. The line now calls `scripts/uncommitted-md.sh` through `${CLAUDE_SKILL_DIR}`, which also
  removes the inline `$`-expansion the worktree-isolation guard refuses (#1687). Contract tests
  cover the listing, the rename handling, the cap, and the no-repo fallback exit.

## [0.21.28]

### Changed

- **`audit-progressive-disclosure`: the vendor numbers now carry a four-part provenance record.**
  `context/tier-model.md` tagged its constants (500/200/1,024/1,536/1%/~100 tokens/5k/25k)
  "Anthropic-prescribed" with no URL, date, or recheck trigger. A provenance paragraph under the
  size table now names each value's owning page, a verified date (2026-08-31), and per-row plus
  per-fleet-audit triggers; the SKILL.md citation-posture bullet points at that record instead of
  restating the list bare. Found in the frontmatter-alignment sweep.

## [0.21.27]

### Fixed

- **Three `.md` preview filters silently dropped every C-quoted filename.** `git status
  --porcelain` wraps any path holding a space or a metachar in double quotes, which puts the
  closing `"` past the extension and moves it off a `$` anchor. `compress` and
  `audit-progressive-disclosure` anchored with `grep '\.md$'`, `audit-derivability` with
  `awk '/\.md$/'`, so each showed the model a preview missing files the skill was about to be
  pointed at, with no signal that anything was missing. Proven by execution against a repository
  holding seven `.md` files whose names carry, respectively, nothing unusual, a space, a single
  quote, a double quote, a semicolon, a pipe, and a newline: the old anchors matched 4 of 7, the
  new `\.md"?$` anchors match 7 of 7. The correct form already shipped next door in `audit-noise`,
  which keeps its filter unchanged and was the model for the fix. A quoted record still renders
  C-quoted in the preview (`?? "with space.md"`); these lines are previews, and every one of them
  tells the reader so. LIVE and PRE-EXISTING: the anchors predate 0.21.23, 0.21.24 and 0.21.26,
  each of which reworked the shape around them and none of which touched the filters. No grant
  changed. `audit-progressive-disclosure` keeps `Bash(grep:*)`, whose leading token is still
  `grep`; `compress` and `audit-derivability` declare no `allowed-tools`.
- **`audit-derivability` was a roster addition, not a listed finding.** The report that opened this
  lane named two under-reporting `.md` filters in this plugin. Re-deriving the roster over every
  `git status --porcelain` injection in the marketplace, and again over every injection carrying an
  extension-anchored filter, found a third in `audit-derivability`, whose `awk` regex carries the
  same `$` anchor on the same unquoted porcelain. 0.21.26 fixed that probe's SIGPIPE shape and left
  its filter as it found it, so the two defects are independent and only one of them is now closed
  by that release. Same fix and same proof as the other two. Both derivations return the same six
  filtered probes and no others, so the roster is closed: four were defective, `audit-noise` and
  `code-tidying`'s `audit-comment-residue` were already correct.
- **The brace groups 0.21.26 and 0.21.24 installed are intact and still correct.** Re-ran the state
  matrix over every touched probe (healthy, at cap, no match, clean tree, outside a repo, each
  under `set -o pipefail` and `set +o pipefail`, 50 cells for this plugin): all exit 0, the at-cap
  cells render exactly the cap with no failure token, and only the outside-a-repo cells render one.
  `audit-derivability` was re-verified on the MERGED line, 0.21.26's brace group plus this
  release's filter, at 25 dirty `.md` files: 20 paths under both settings, no spurious token.

### Changed

- **Four probe labels no longer assert `empty = none`.** `audit-noise`, `compress`,
  `audit-progressive-disclosure`, and `audit-derivability` all rendered their filtered preview
  under a label positively claiming that an empty render meant no matching files. The probes never
  established that. In the brace-group form the closing `:` makes the outer `||` unreachable, so a
  failure INSIDE the group also renders empty: a filter binary off PATH, or a second `git`
  invocation that fails after the guard's copy succeeded, which models `index.lock` contention.
  `audit-derivability`'s capture keeps git's own status outside the pipeline, so it still detects an
  unavailable `git`, but its filter stage sits inside the same brace group and fails the same way.
  None of this is a regression, the earlier shapes were equally silent, but the label was making a
  claim the plumbing cannot back. The labels now read `empty = none matched or the probe returned
  nothing`. Fixing the label rather than the plumbing is deliberate: closing those states needs a
  temp file or a second capture in a block that must stay free of `$`, which costs more than the
  honesty is worth. `audit-noise`'s parity test extracts the label by stem, so the wider
  parenthetical does not disturb it; its 199 checks stay green.

## [0.21.26]

### Fixed

- **`audit-derivability`: the sixth filtered probe, missed when the other five were fixed.** 0.21.23
  made five filtered-probe injections pipefail-proof and left this one, on the reading that its
  capture-first shape was already safe. Only half of it is. The capture,
  `s=$(git status --porcelain 2>/dev/null) && …`, does carry git's own exit status outside any
  pipeline, so a genuinely unavailable `git` is still detected. But the data run that follows is
  `printf … | awk … | head -20`, an ordinary pipeline, and `head` closing the pipe at the cap kills
  `awk` with SIGPIPE. Under `set -o pipefail` that becomes the `&&` list's status and fires
  `(status unavailable)` on a healthy git.

  Reachable at 21 or more dirty `.md` files. Reproduced on a repository with 3,000 of them: without
  `pipefail` the probe renders 20 paths; with `pipefail` it renders 21 lines, the twenty-first
  being `(status unavailable)` printed under a correct listing. After the fix it renders 20 paths
  under both settings, and outside a git repository it still renders `(status unavailable)` under
  both, which is the case the token exists for.

  Only the data pipeline moves into the brace group closed by `:`; the `$s` capture stays where it
  is, because that is the part that legitimately drives the `||`. The five sites 0.21.23 fixed were
  re-verified at 3,000 dirty files under both settings and are correct as shipped.

## [0.21.25]

### Added

- **`extract-ssot`'s orchestrated-mode floor copy is now gated, not just correct.** 0.21.22
  reconciled this file's inlined `rate-limits` operable floor by hand. It is now one of the six
  registered copies the marketplace repo's `loop-lane-floor-drift-gate` lane holds against the
  reader contract that owns them, so the next floor change fails CI here rather than leaving this
  copy behind. The lane also scans every tracked file for the floor and fails on a carrier its
  registry does not name, so a later `docs-hygiene` surface that inlines the block cannot go
  unwatched. No content change to the block in this release.

## [0.21.24]

### Fixed

- **The filtered-probe guard is now pipefail-proof.** 0.21.23 shipped
  `probe >/dev/null 2>&1 && probe | filter | head -10 || echo "(git status unavailable)"`. Under
  `set -o pipefail` the `&&` list takes the pipeline's exit status, and pipefail makes that non-zero
  in two ordinary situations: `grep` matching nothing, and `git` taking SIGPIPE when `head` closes
  the pipe at the cap. Both fire the failure token on a healthy probe, which is worse than the
  defect 0.21.23 removed. The shape it replaced only ever said `none`, while this one positively
  asserts that `git status` was unavailable when it ran fine. Reproduced on a repository with 3,000
  dirty files: the 0.21.23 form prints `(git status unavailable)`. The filter pipeline now sits in a
  brace group closed by `:`, a command that cannot fail, so the `||` is reachable only by the guard
  short-circuiting. Verified on the committed lines in five states, with and without
  `set -euo pipefail`: outside a repository, with a `.git` that is not a repository, with no `git`
  on `PATH`, in a repository whose dirty files do not match, and at the cap with 15 matches.

## [0.21.23]

### Fixed

- **Three filtered-probe injections now tell a failed probe apart from a filter that matched
  nothing.** 0.21.22 normalized this plugin's one working-tree status probe, in
  `rename-references`, and recorded its filtered probes as deliberately left open
  (`docs/specs/extract-ssot-sweep-2026-08-28.md`). Two of them,
  `audit-noise` and `audit-progressive-disclosure`, piped `git status --porcelain` through a `grep`
  into `head -10` before `|| echo "none"`: `||` binds to the whole pipeline, a pipeline's status is
  its last command's, and `head` exits 0 on empty input, so the fallback could never run and a
  failed probe rendered as an empty string under a label reading `Uncommitted .md files:`.
  `compress` carried a different defect. Its fallback sat inside the brace group behind the filter
  (`{ git status --porcelain 2>/dev/null | grep '\.md$' || echo "none"; } | head -10`), where the
  exit status is `grep`'s, which is 1 both when git failed and when nothing matched, so the
  fallback did fire and printed `none` for both meanings.
  All three lines now head an `&&` list with a status-only run of their own probe
  (`git status --porcelain >/dev/null 2>&1 && git status --porcelain 2>/dev/null | … | head -10 ||
  echo "(git status unavailable)"`), so the `||` fires on probe failure alone. Each site keeps its
  own filter, its own cap of 10 and its own label noun; each label gained `empty = none` so an
  empty render reads as the filter matching nothing, and the failure token is the
  `(git status unavailable)` string the fleet's already-normalized probes use. The probe runs twice
  because the capture-first alternative in `audit-derivability` needs a `$` expansion, and a `$`
  expansion other than a bare `$HOME` in a pre-compute block makes the skill fail to load from a
  worktree-isolated agent (`session-flow` 0.17.16). The added text introduces no `$` of any kind,
  and no line here holds a `$` expansion: the only `$` characters left are the end-of-line anchors
  inside the pre-existing single-quoted `grep` patterns, which the shell never expands. Verified by
  execution: outside a repository all three print `(git status unavailable)`, inside a repository
  whose dirty files do not match they print nothing, and with 15 matching `.md` files the cap holds
  at 10 with no spurious fallback. `audit-derivability`, whose fallback was already reachable, is
  unchanged.

- **`audit-noise`'s SKILL.md parity check follows the new line shape.**
  `scripts/detect.test.sh` extracted the preview `grep` with a `sed` anchored to the entire former
  line, label and `git status --porcelain 2>/dev/null |` prefix included, so the label and probe
  change above would have left it matching nothing. It now anchors on the label stem and on the
  `| grep … | head` segment, and still extracts and executes the real expression rather than a
  restatement of it. Suite green at 199 checks.

## [0.21.22]

### Changed

- **`audit-noise`: the body-scope fence stops citing a line number that says the opposite.**
  `context/persist-findings.md` cited `plugins/skill-quality/scripts/check-skill.sh:414` as the hard
  FAIL for a dropped trigger phrase. Line 414 sits inside a comment explaining that a trigger
  **move** WARNs and never blocks; the `err` is at 462. It now names the trigger-phrase drop check
  rather than a line, matching the fix `detector-findings` 2.7.1 applied to the same claim in the
  convention doc. Whole-repo extract-ssot sweep.

- **`audit-noise`: the declined-shape count corrected from five to eight.**
  `context/persist-findings.md` and `scripts/emit-findings.sh`'s header each said the scanner marks
  six shapes and declines five, naming `citation`, `ghost-ref`, `preamble`, `enum-list` and
  `scope-meta`. `scripts/lib/noise-shapes.sh` appends eight, those five plus `plan-reference`,
  `conversational-antecedent` and `ticket-pr-residue`, and `detect.sh` drives a ninth, `negation`,
  over an accumulated paragraph. So `## Surfaces` reports declined counts for three shapes those two
  files do not list. `SKILL.md` was inconsistent rather than wrong: it says nine throughout and
  documents all three newer shapes, but one sentence said "the other five". Both context files now
  name all eight, and all three point at `audit_noise_detect_shapes_into` as the count's source
  rather than restating the number as a fact. No behavior changes. Found by the whole-repo
  extract-ssot sweep.

- **Rate-limits inline floor restored to byte-identity.** The loop-lane convention requires the
  floor's values identical across the three consuming lanes; hashing those three plus the reader
  contract they cite and this plugin's orchestrated-mode consumer found two distinct texts. The
  drift traces to two de-slop shards, which made the same two substitutions and so produced one
  drifted form rather than two; one of those substitutions replaced a clause-joining dash with a
  comma and left a splice. All five carriers now hash identically on an em-dash-free, grammatical
  form. Whole-repo extract-ssot sweep.

- **Dynamic-context probe fallback made reachable.** The working-tree-status injection piped its
  probe into `head` before `||`, so the fallback could never run and a failed probe rendered an
  empty string under a label that reads as a clean tree. The fallback now sits in a brace group with
  the probe and the cap applies outside it. Whole-repo extract-ssot sweep.

## [0.21.21]

### Changed

- **Authoring-doctrine pass over `README.md`, `skills/compress/SKILL.md`, `skills/rename-references/SKILL.md`.** Fixed pointers and cross-references that did not resolve; a recap that had drifted from the source it cites; sentences that parsed two ways. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.21.20]

### Changed

- **Shared `parse-concern-value.sh` comment cleanup.** Comment-only sync from `lib/parse-concern-value.sh`: the pre-centralization history narration in the header is now a present-tense rationale; no behavior change. Also removes confirmed comment residue (session finding-IDs and history narration) from the `audit-noise` detector scripts.

## [0.21.19]

### Changed

- **`compress`'s `audit-scan.sh` drops a duplicate glob alternative.** One pattern list matched the
  same files twice; the scan's selection is unchanged. Code-tidying sweep, behavior-preserving.
- **`audit-noise`'s `detect.sh` slices the sorted array directly.** A 14-line manual chunking loop
  is now `"${SORTED[@]:OFFSET:LIMIT}"` slices, and an unused `local tier` is gone. Same chunks,
  same output. Code-tidying sweep, behavior-preserving.
- **`audit-noise`'s `emit-findings.sh` keeps one awk counter.** A duplicate `seen` counter that
  shadowed the first was removed; emitted findings are unchanged. Code-tidying sweep,
  behavior-preserving.

## [0.21.18]

### Fixed

- **`audit-noise` no longer reports its own sibling's prescribed spoke-index shape as `enum-list`
  noise.** `audit_noise_section_exempt` exempted `## Cross-references` but not
  `## Reference index. Load on demand`, `## Context ladder (read on demand)`, or
  `## Maintenance. Load on demand`, which are the headings
  `audit-progressive-disclosure` rewrites blind pointers INTO. So applying one lane's fix converted
  it into another lane's finding, and the exemplar the doctrine itself points at,
  `plugin-quality:audit`'s `SKILL.md`, was already reporting `enum-list` against its own reference
  index. A two-column path-and-condition table is a routing table, not the consumer roster
  `enum-list` looks for. Found while applying the blind-pointer remediations across ten skills.

### Changed

- **`audit-encapsulation`, `compress` and `extract-ssot` carry a `Reference index. Load on demand`
  table instead of a `## Cross-references` bullet list.** Each row now states when to open the
  spoke, not only what it holds. All six audit skills' shared clean-tree pointer says when to open
  `context/clean-tree-fallback.md`, split by whether the skill states its own unattended branch
  locally. Docs-hygiene sweep, L2-progressive-disclosure.

## [0.21.17]

### Changed

- **Two skills-table cells split at the point that made a reader backtrack.** The `extract-ssot` row
  ran 75 words with a three-item apposition and no colon marking it; the `write-for-humans` row ran
  61. Content unchanged. Docs-hygiene sweep, L8-write-for-humans.

## [0.21.16]

### Changed

- **`audit-encapsulation`'s public-surface contract now describes the plugin-monorepo
  case.** A repo whose shipping unit is the plugin rather than the individual skill
  may treat intra-plugin sibling-skill citation as legal, because two skills that
  always ship together cannot produce the absent-path breakage the contract exists
  to prevent. The relaxation is bounded: cross-plugin path citation stays a
  violation, heading anchors stay private either way, and a repo that has not
  declared such a convention gets the unrelaxed contract.

  Without this, the audit reports 65 findings against this repository that its own
  `docs/PLUGIN-PHILOSOPHY.md` instructs authors to write, and re-reports them after
  every remediation.

## [0.21.15]

### Fixed

- **`audit-progressive-disclosure` reported 82 spokes as orphans that were cited
  all along.** `md_links()` opens with a `grep` that exits 1 when a file has no
  markdown links, which is the normal case, not an error. Under `set -euo
  pipefail` that status killed `ref_candidates()` before it reached its
  backtick branch, so every hub citing its spokes only in backticks had all of
  them reported unreachable. Measured over all 243 `SKILL.md` files, orphans
  drop from 133 to 51 with the `|| true` in place.

  The suite already asserted that a backtick-cited spoke is not orphaned, but
  its fixture hub also carried markdown links, so `md_links` succeeded and the
  broken path never ran. The new case uses a hub with backtick citations and
  nothing else.

## [0.21.14]

### Fixed

- **`audit-noise` had the same stale-`BASH_REMATCH` defect in its heading branch.**
  The fence fix in 0.21.12 left the ATX-heading branch reading `BASH_REMATCH[2]`
  after `flush_negation`. A repo-wide scan got 1024 files in before dying on a
  multi-line HTML comment followed by a heading. Where the clobbering match does
  leave two groups bound, the branch does not abort at all: it silently applies
  the wrong heading text to the section-exemption check. Captured before the
  flush, with a regression test built from the file that actually crashed.
  Swept every other `BASH_REMATCH` read in the plugin's detectors; the rest read
  consecutively with no intervening call and are unaffected.

## [0.21.13]

### Fixed

- **`audit-noise` aborted mid-run on any fence opening directly after paragraph text.**
  `detect.sh` read `BASH_REMATCH[1]` for the fence delimiter *after* calling
  `flush_negation`, which runs its own `[[ =~ ]]` matches and overwrites
  `BASH_REMATCH`. Under `set -u` the stale read killed the whole invocation, so a
  repo-wide scan stopped at the first such file and silently reported partial
  coverage. The delimiter is now captured before the flush. Regression test added.

## [0.21.12]

### Changed

- **Behavior-preserving simplification pass (repo-wide batch-simplify).** In
  `skills/compress/scripts/audit-scan.sh`, removed the dead `kw` computation (never read;
  the "/kw" in output rows is literal format text) and a stale placeholder comment; in
  `skills/audit-encapsulation/scripts/detect.sh`, deduplicated the two byte-identical
  scope-scan grep blocks into one `scan_scope()` helper (grep failure semantics preserved
  by the per-grep `|| true`). A third candidate, replacing `audit-noise/scripts/detect.sh`'s
  chunk loop with array slicing, was refuted by the run's verifier (offset/limit digit
  strings ≥ 2^63 wrap negative past the regex validation and diverge) and was NOT shipped;
  that file is unchanged. Suites green (3/77/193/35); differential runs byte-identical on
  the shipped changes.

## [0.21.11]

### Changed

- **Repo-wide `/ai-slop:audit fix` pass (#3359).** The filler-phrase examples in
  `compress/context/flavor-vs-content-matrix.md` and `write-for-humans/SKILL.md`
  quote the verbose forms they teach against; the detector's quoted-span exemption
  (ai-slop 0.4.0) now covers them marker-free, so the markers briefly added for
  them came out again in the same PR.

## [0.21.10]

### Changed

- **Instruction-surface de-slop (#2891, docs-hygiene cluster).** Rewrote this plugin's `README.md`
  and every `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. Fenced output templates, N/A cells, and quoted protocol
  examples that themselves contain an em dash are kept.

## [0.21.9]

### Fixed

- **`audit-noise` recall gap and the large-corpus false-clean path (#3129).** The
  scanner's matchers were literal tripwires (`## Why this file exists` only,
  `was renamed to` but not `Renamed from`, bullet `/slug` plus a literal em dash,
  no table form of `enum-list`) while the skill table described the shapes
  semantically. A repo-wide audit then judged *only scanner-flagged files*, so a
  corpus whose real drift used the paraphrases reported clean.

  Detection now matches preamble at any ATX level (`Why this file exists`,
  `Motivation`, `Rationale`), rename narration in both directions, `enum-list`
  tables that name a slash-command, bolded roster lines, and "the following N
  plugins". The large-corpus default judges scanner-flagged files *and* a
  bounded sample of scanner-negative files, and must not report fully-clean from
  the scanner set alone. `detect.sh` prints `status: no-targets` on stdout when
  nothing was scanned (visible even under the skill's `2>/dev/null` house
  pattern). Admission verdicts and Tier 3 "likely legitimate" rows are documented
  as judgment-pass output, which the scanner never emitted.

  False-negative fixtures: `evals/fixtures/recall-paraphrases.md`. Narrowing a
  matcher back to its literal-only form fails those cases.

## [0.21.8]

### Changed

- **Instruction-surface de-slop (#2891, shard 6).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. Fenced report and protocol templates keep their original
  punctuation. `audit-noise`'s shape table keeps the 0.21.7 wording that landed after this
  shard was cut, so that file's remaining em dashes are a follow-up rather than a revert of
  the soft-wrap / document-locator / porcelain fixes.

## [0.21.7]

### Fixed

- **`audit-noise`'s `negation` shape now accumulates a soft-wrapped sentence
  before classifying it (#3195).** 0.21.1's "the line must close its own
  sentence" gate withheld every hard-wrapped prohibition: `Do not use markdown`
  on one line with `in the summary body.` on the next never reached a verdict,
  even though no positive is paired anywhere in that sentence. That is a silent
  withhold, the one failure mode the detector-findings admission test asks this
  rule set to avoid, and in a hard-wrapped repo it takes every prohibition long
  enough to wrap.

  `detect.sh` now joins paragraph lines before the `negation` classifier runs.
  A wrapped sentence whose positive alternative sits on the continuation is not
  flagged; a wrapped sentence with no positive is flagged and attributed to the
  first physical line of that sentence (where the cue opens), so the fix action
  lands on the instruction's start rather than its wrap continuation. Every
  qualifying sentence in the paragraph is a finding (a later imperative is not
  dropped after the first). Sibling list items are separate blocks, so a later
  item cannot pair an earlier prohibition. Attribution offsets are taken on the
  unwrapped join so an earlier inline-code span cannot pull the line number
  forward. A search cursor walks the join so two identical sentences do not
  both pin to the first occurrence's line. Findings print in line-number order
  after the paragraph flush. The
  other eight shapes stay line-scoped. Frontmatter, fenced code, exempt
  sections and opt-out markers still bound the accumulation.

  The "known limitation" bullet in `SKILL.md` is removed: the limitation is
  gone, and the scope-gate bullet now describes the accumulation.

## [0.21.6]

### Fixed

- **`audit-noise`'s `negation` pairing now recognizes a positive supplied as a
  bare imperative after a separator (#3204).** Pairing was a fixed marker list
  (`instead`, `rather than`, `prefer`, `in place of`, `in favor of`), so a
  correctly paired sentence such as
  `Never confirm a load-bearing deletion — delegate to a fresh subagent` was
  reported as a finding.

  The closed function-word stoplist from #3180 now sits beside the marker list:
  a clause after an em-dash, semicolon, or colon that opens with a content word
  is an alternative. Leading adverbs (`just`, `simply`, …) are looked through
  rather than treated as the clause head, so
  `Never emit a bare summary — just mark the row` pairs too. A function-word or
  consequence clause (`because`, `the`, `and`) is not an alternative, and a transparent adverb with nothing
  after it (`Never emit a bare summary, just.`) still flags. A second
  prohibition is not an alternative (`Never call the tool directly; avoid
  invoking its wrapper.`).

  The existing carve-outs stay unchanged: hard guardrail, worked example, and
  marker-list pairing.

## [0.21.5]

### Fixed

- **`audit-noise`'s `conversational-antecedent` shape now runs `under` / `at` /
  `on` through the same document-locator predicate `in` already uses (#3192).**
  Those three followers still carried the blanket exemption #3162 narrowed only
  for `in`, so conversational residue phrased with them escaped: "as we agreed on
  Tuesday", "as we decided at the standup", "as we agreed under time pressure".

  The anaphoric-adverb followers (`above` / `below` / `earlier` / `later` /
  `previously` / `elsewhere`) stay unconditional. They name a position a future
  reader can still open. A real document locus after the narrowed prepositions
  stays exempt (`as we decided on the ADR's recommendation`), including when
  the locus is entirely inline code and the clause cut would otherwise leave
  only the punctuation that followed it. High-traffic `on` idioms that are not
  this shape (`based on`, `depends on`, `on disk`, `on the other hand`) never
  matched the antecedent pattern and stay unflagged.

## [0.21.4]

### Fixed

- **`audit-noise` now discovers uncommitted paths holding a non-ASCII or control
  byte (#3164).** This closes the residual 0.19.1 recorded at its own parse site,
  and it is the last of the class: `detect.sh` reads `git status --porcelain -z`
  instead of the v1 form.

  v1 renders such a path as a C-quoted record with C-style octal escapes: in
  `café.md`, the two UTF-8 bytes of the é arrive as the eight characters
  `\303\251`. 0.19.1 stripped the quotes and undid `\"` and `\\`, but nothing
  decoded the octal form, so the target list carried an escape sequence that names
  no file and the audit reported a clean tree over a dirty one. The `-z` form is
  documented as performing no quoting and no backslash-escaping, so every byte
  arrives verbatim and there is nothing left to decode.

  Rename handling becomes structural rather than textual. Under `-z` a rename
  emits the **new** path in the record and the **original** as a following record,
  the reverse of v1's `old -> new` display order, so that second record is
  consumed and discarded. No arrow is matched anywhere, which subsumes 0.19.1's
  `[RC]` split gate rather than competing with it.

  `--paths-file` and `--offset`/`--limit` pagination are untouched. The change is
  confined to the porcelain branch. 0.20.1's `SKILL.md` preview fix is orthogonal
  and untouched; that line still previews via `grep`, and a quoted record it now
  keeps is still displayed octal-escaped.

  Sort and dedup stay NUL-delimited (`sort -uz` into `mapfile -d ''`) so a
  newline recovered by `-z` is not split into two nonexistent targets.

  Regression cases cover a non-ASCII path, a control-byte (tab) path, a quoted
  spaced path, a rename whose new path is octal-escaped, and a rename whose origin
  record must be consumed. The rename-origin fixture renames `abcsecret.md`
  alongside a clean committed `secret.md`, so a leaked origin record would audit a
  file git never listed rather than asserting a string the run can never produce.

## [0.21.3]

### Fixed

- **`audit-noise`'s fence tracker no longer treats a nested fence as closed at
  the inner closer (#3190).** The scanner flipped a single `in_fence` boolean on
  any line beginning with three or more backticks or tildes, without recording
  the delimiter that opened the block. A four-backtick outer fence wrapping a
  three-backtick example therefore closed at the inner ` ``` `, and everything
  between the inner close and the true outer close was scanned as ordinary prose.

  The tracker now records the opening delimiter character and run length, and
  treats a later fence line as the matching close only when it uses the same
  character at a run length greater than or equal to the opener. That is
  CommonMark's close rule, which is what documentation uses to show a fenced
  example inside a fenced example. Ordinary three-backtick and tilde fences are unchanged.

  Shared pre-shape infrastructure: every finding shape inherits the corrected
  exemption, including the `ticket-pr-residue` false positive on
  `docs/conventions/finding-suppression/README.md` that surfaced the defect.

## [0.21.2]

### Fixed

- **`audit-noise`'s stated `negation` limitation described behavior the skill no longer has, in the
  wrong direction (#3195).** 0.21.1's "the line must close its own sentence" gate silently changed
  what happens to a soft-wrapped prohibition, and the "known limitation" bullet in `SKILL.md` was
  left describing 0.21.0. It claimed `Do not use markdown;` / `compose prose instead.` across two
  lines **is reported**; measured on the shipped detector it is not, because `;` never terminates a
  sentence, so the line reaches no verdict. It also claimed the error direction "is a false
  positive, never a silent withhold". That is now inverted: a hard-wrapped prohibition with no
  positive alternative anywhere in its sentence is missed entirely.

  The correction matters beyond wording. A silent withhold is the one failure mode the
  detector-findings admission test asks this rule set to avoid, and in a hard-wrapped repo it takes
  every prohibition long enough to wrap, so the bullet now names it as the shape's one departure
  from fail-safe-toward-emitting rather than reassuring a reader that coverage is safe. The
  deferral pointer is unchanged; #3195 carries the revised acceptance criteria.

  Documentation only. No detector, emitter or test behavior changes.

## [0.21.1]

### Fixed

- **`audit-noise`'s `negation` shape was unusably broad as shipped in 0.21.0 (#3201).** Measured on
  an 85-file sample of this repo's own tracked markdown: **1053 findings, 12.4 per file, 99% of all
  findings the skill produced.** The eight older shapes produced 10 between them. At that rate the
  shape swamps the human report on every run and would flood the apply relay under
  `--persist-findings`. Two scope gates bring it to **69** on the same files, with every other
  shape's count byte-identical (3/2/2/1/1/1 before and after), so the whole delta is this shape:

  - **Imperative only.** The cue must open the **sentence**, after list, blockquote,
    task-list-checkbox and emphasis markers.
    `docs-hygiene:write-for-agents` "Prompt the positive" is a rule about *instructions*, so
    descriptive prose ("Older versions do not support this flag", "the config never loads") was
    never in its scope. A mid-sentence cue is excluded by construction and that is correct. A
    correctly paired sentence puts the cue *after* its positive ("Prefer X; never Y"), so the test
    declines exactly what is already compliant.
  - **The line must close its own sentence.** This repo hard-wraps prose and the pairing rule is per
    sentence, so a continuation line cannot be shown to lack a positive that sits on the next line.
    The same test excludes a table row, which ends in `|`.

  **Both narrowings are #3180's**, established there against a 1140-file corpus sweep. That PR was
  open against the same issue while #3194 was built and merged over it; this adopts the calibration
  work rather than discarding it.

  **The cost is stated, not hidden:** a subject-led instruction ("The agent must not emit a bare
  summary") no longer selects. Pinned by an assertion so a future widening cannot pass silently.

  **The remaining gap is stated too (#3204).** The imperative gate is applied per *sentence* rather
  than per line, because a line-level gate admits the whole line on its first sentence and then lets
  a later descriptive one be reported. That is correct, and it is also why the count is 69 rather
  than the 31 a line-level gate produced: 38 genuine imperative prohibitions sit as a *later*
  sentence on their line and were being withheld. Sampling those additions found both real findings
  and a residual false-positive class: a positive alternative supplied as a bare imperative after a
  separator (`Never confirm X — delegate to Y`) is not recognized, because pairing is matched against
  a fixed marker list. #3180 solves that with a closed function-word stoplist; adopting it is #3204.

- **`emit-findings.sh`'s cell escaping is now idempotent.** A naive `gsub` double-escaped a pipe the
  source had already escaped: `a \| b` became `a \\| b`, which GFM reads as a literal backslash
  followed by a **live** delimiter, splitting the row so the fix action misreads it. This repo writes
  literal `\|` in its own tables, so the case is real rather than theoretical. Already-escaped pipes
  are parked on a sentinel and restored single-escaped. **Also identified in #3180**, which notes the
  sibling producers (`ai-slop`, `claude-config:audit-instructions`) carry the same latent defect in
  their own copies. Out of scope here, worth its own sweep.

## [0.21.0]

### Added

- **`audit-noise`: a ninth shape, `negation`, wired to the apply relay (#3123).** A prohibition with
  no positive alternative stated in the same sentence. This is the audit-side completion of a
  doctrine the fleet already adopted on the write side, in `docs-hygiene:write-for-agents` "Prompt
  the positive". Official guidance names the technique directly (*"Do not use markdown"* →
  *"Your response should be composed of smoothly flowing prose paragraphs"*). Tier 2: the treatment
  includes an edit, so it cannot be Tier 3.
- **`audit-noise` is now a conforming `detector-findings` producer**, the first in this plugin.
  `--persist-findings` writes the run's `negation` findings as a `type: review-findings` file that
  `review:fanout`'s `fix` action consumes, via the new `scripts/emit-findings.sh`, reusing the
  producer pattern #3120 established in `claude-config:audit-instructions`. Off by default; a bare
  invocation reports and stops.
- **Eval fixtures for the shape and its fences**: `negation-shapes.md` (flags, paired positives,
  hard guardrails, worked example) and `negation-trigger-fence.md` (a real negation that also quotes
  a trigger phrase from its own `description`).

### Changed

- **`audit-noise`'s read-only hard rule now distinguishes target mutation from artifact emission.**
  The rule read "No `Edit`, no `Write`, no mutating `Bash` ops", which as written forbade the
  producer contract this release adds. Shipping a detector that quietly violated its own skill's
  stated hard rule was not acceptable. The rule now states the distinction in its own text rather
  than leaving it implied: **read-only binds every audited target unconditionally**, while the
  findings artifact is a NEW file in the gitignored memory tier, written only under
  `--persist-findings`, and is a proposal for a human-gated relay rather than an applied edit. The
  rule widens exactly that far: no audited file becomes writable, and a bare invocation still
  writes nothing.
- **`negation` carries one crosswalk rule id**, `rule-negation-without-positive`, at `IMPORTANT`,
  argued from `severity.md`'s **stated-rule** limb rather than the degradation limb the sibling
  `audit-instructions` rules use: "Prompt the positive" is a rule this fleet already adopted in
  writing, so a bare prohibition violates a stated rule rather than being one working phrasing among
  several. `Auto-applicable: No`, matching both sibling rules. The repair is contained to
  `Location`, but recovering the positive target is a rewrite judgment.
- **All three negation carve-outs are evidence-gated, so an unresolved candidate is EMITTED.** A
  paired positive, a hard guardrail whose constraint a positive form cannot carry, and a worked
  example each require their evidence present on the sentence; absence selects the finding. The
  contract's admission test 2 is checked on **every** withholding boundary rather than only the one
  easiest to argue. The carve-out lives in the shared scanner, so the human report and the relay
  file give one candidate one disposition, the contract's "fall-through takes effect before the
  producer's FIRST output" for a producer with two output surfaces.
- **The negation shape reads the backtick-UNWRAPPED line, not the inline-code strip** the five older
  shapes read. A hard-guardrail marker is routinely the code span itself (`--force`, `rm -rf`), and
  stripping it would erase the very evidence the carve-out needs, turning a guardrail into a false
  finding rather than a withheld one. Found by testing the backticked case, not by inspection.
- **The negation predicates match a lowercased sentence** rather than using leading either-case
  character classes. The class form leaves a truncated word behind it that the repo's `typos` linter
  reads as a misspelling and FAILs the file on; found by running the linter.

### Fixed

Eight review findings on the shape as first written, all reproduced before being fixed:

- **The sentence splitter collapsed a whole line when it met an embedded abbreviation.** The
  left-anchored form could not skip a period not followed by whitespace (`e.g.`), so the match failed
  on the first iteration and the entire line became one "sentence". On
  `See e.g. the credential rotation policy. Never call the tool directly.` the guardrail word in the
  first clause then suppressed the real prohibition in the second, **silent finding loss**, the one
  outcome the carve-outs exist to make impossible, reached through the splitter rather than through a
  marker. Sentences are now peeled right-to-left with a greedy leading `.*`, which splits at every
  terminator that IS followed by whitespace; an abbreviation merely over-splits, and over-splitting
  only narrows the window a suppressing marker can act from. The header comment had claimed the
  opposite behavior ("over-split … the fail-safe direction") and was wrong.

- **Every marker is fenced to a whole word.** The withholding predicates matched bare substrings, so
  `secretary` satisfied the `secret` guardrail and `preferentially` satisfied the `prefer` pairing,
  each **silently dropping a real finding**, which is the one direction this rule set is built to
  make impossible. Inflections of `prefer` are enumerated so the verb still pairs; `vulnerab` stays
  deliberately stemmed but is now bounded on the left.
- **The contraction pattern is an apostrophe class, not `.`.** `don.t` matched `donut`, emitting
  ordinary prose as a Tier 2 finding.
- **The fired marker comes from the sentence that triggered.** On `Never commit a secret. Do not use
  markdown.` the first sentence is carved out, but the emitted row reported `prohibition="never"` and
  pointed review at the guardrail. `detect.sh` now carries a `Finding marker:` field, which keeps ONE
  implementation of the sentence walk instead of a second copy in the writer free to drift.
- **The out-of-repo fence fails closed on a traversing path.** The prefix test is lexical, so
  `<repo>/../outside.md` passed it while resolving outside the repository. A `..` segment now
  declines. Residual recorded at the site: a symlink inside the repo pointing out still resolves past
  a lexical test.
- **`branch:` is quoted when YAML would implicitly type it.** Git accepts `true`, `null`, `no`, `123`
  and `2026-08-23` as branch names; left plain, a consumer reads back a boolean, null, number or date
  and the relay's exact-string admission never matches the file. (The sibling
  `claude-config:audit-instructions` producer shares this gap in its own copy of `yaml_scalar`, out
  of scope here, worth a follow-up.)
- **`allowed-tools` no longer grants unscoped `Bash(git:*)`.** The scripts need exactly
  `git branch --show-current` and `git rev-parse --show-toplevel`; the blanket grant also authorized
  `git reset --hard`, `git clean -fd` and `git push --force`, mutating operations the read-only hard
  rule added in this same release disclaims, enforced in prose only. Narrowed to the two subcommands.
- **Deferred, and filed rather than dropped (#3195):** `negation` is scoped to one physical line, so
  a sentence markdown soft-wraps is judged in pieces and a positive alternative on the next line does
  not suppress the finding. The direction is a false positive, never a silent withhold. Recorded as a
  known limitation in `SKILL.md` "Hard rules" until #3195 lands.

## [0.20.1]

### Fixed

- **`audit-noise`'s `SKILL.md` preview line dropped the same paths `detect.sh` used to
  drop (#3143).** 0.19.1 fixed the porcelain parse in `detect.sh` and left the
  `Uncommitted .md files:` pre-computed-context line in `SKILL.md` untouched. That line
  previews the same discovery with `grep '\.md$'` rather than with the parse, so it shared
  the defect *class* without sharing the code, and it survived the fix that removed the
  class everywhere else.

  Git C-quotes any path it treats specially, and a quoted porcelain record ends with the
  closing quote, not `.md`. So `grep '\.md$'` matched nothing for a file named
  `my notes.md`, `notes -> draft.md`, or `back\-slash.md`, and the preview reported those
  files as absent with no signal, the same silent false negative, reaching the model one
  surface earlier. Now `grep -E '\.md"?$'`.

  The regression test **extracts the grep out of `SKILL.md` and executes it** rather than
  restating it. A restatement would keep passing while the real line rotted, which is how
  the two surfaces came apart in the first place: `detect.sh` was fixed and its preview
  was not. Verified as a discriminator: reverting only the `SKILL.md` line fails exactly
  the quoted-path assertion while the ordinary-path assertion still passes, so the case
  cannot pass vacuously.

## [0.20.0]

### Added

- **`audit-noise` gains the three residue shapes markdown had no owner for (#3125).** The code-side
  sibling `/code-tidying:audit-comment-residue` detects four residue shapes; this skill detected
  five noise shapes; the two sets did not tile the space. Only `history-narration` had a markdown
  counterpart (this skill's `citation`). `plan-reference`, `conversational-antecedent`, and
  `ticket-pr-residue` had **no detector on either side of the boundary**, so a README, rule body, or
  `CLAUDE.md` saying "as you asked, retry three times" or "see PR #45 for the rationale" was
  invisible to the whole fleet, not because a file type was skipped, but because of a gap behind an
  otherwise correct boundary. `audit-noise` is now an eight-shape classifier: `plan-reference` and
  `conversational-antecedent` at Tier 1, `ticket-pr-residue` at Tier 2.

  **The shapes went to `audit-noise` rather than widening the code skill to `.md`**, and the reason
  is a treatment conflict, not a preference. On a markdown line the code skill's `history-narration`
  and this skill's `citation` fire together with opposite rulings: `citation` says relocate to a
  `## Sources` footer, `history-narration` says delete. Two owners for one line is a precedence
  problem; one owner per file type is not. So the boundary is now explicitly by FILE TYPE, with the
  three shape *names* deliberately shared so one authoring failure keeps one name wherever it lands.
  The shapes also inherit this skill's more mature target router (`--paths-file`, offset/limit
  pagination, space-safe porcelain parsing) for free.

  **The patterns are adapted, not copied, and the adaptation is the substance of the change.** The
  code lib classifies only the extracted *comment* portion of a line; this one classifies whole
  prose, where the same words carry the instruction far more often. Measured against this repository's
  own 1136-file tracked-markdown corpus, four of the sibling's cues had to go: `per the plan`
  prefix-matches "per the planning chapter" (and a doc citing a plan artifact that still exists is a
  live cross-reference, not residue); `as planned` is a substring of "was planned", so "what was
  planned, what was done instead" self-matched; `in this change` and `in this session` are ordinary
  domain vocabulary in an agent-tooling corpus. `in this PR` survives only with a first-person actor
  behind it, which is what separates narration ("in this PR we switch the default") from a live
  referent ("the files changed in this PR"). `as we discussed` stands down in front of an anaphoric
  follower (`above`, `below`, `in §3`), which makes it an intra-document cross-reference. Those
  tightenings cut the corpus delta from 32 findings to 12.

  **`conversational-antecedent`'s follower test asks what the reference points AT**, rather than
  which preposition introduces it. A bare `in` exemption would have spared "as we decided in the
  ADR" (right) and "as we decided in favor of X" or "as we discussed in yesterday's meeting"
  (wrong: the referent there is the conversation, not a document), so `in` stands the shape down
  only ahead of a document locator: a `§` or `#anchor`, a section/chapter/step/table, a link or
  path, an inline-code reference the strip removed, or a named durable document. Tracker nouns are
  deliberately absent from that set, as are nouns for the conversation itself. A decision parked in
  an issue is provenance, which `ticket-pr-residue` owns and this shape must not launder. Followers are compared case-insensitively, so a capitalized `Above` no longer falls
  through. Both first-person actor tests, this one and `plan-reference`'s `in this PR`, admit a
  contracted pronoun in either the straight or the typographic (U+2019) apostrophe, so
  "in this PR we've already switched the default" and "as we've discussed" no longer escape the
  shape they are; `conversational-antecedent` admits only `'ve` and `'d`, the two auxiliaries its
  past-participle follower can take, which keeps the present-tense passive "as you're asked" out.

  **The actor-less passive `As requested, …` is the same shape without the pronoun**, and it is
  matched only as a clause-final adverbial. That bound is what keeps the live attribution "as
  requested by the client" and the ordinary verb phrase "was requested" out, without a second
  pattern to maintain; a closing quote does not count as the clause break, because behind one the
  words are a quoted voice rather than the page's own address to its reader.

  **`ticket-pr-residue`'s carve-out is restated in markdown terms** rather than inherited: a task-list
  checklist item (`- [ ] … #123`) and a `TODO(#123)`-family marker are never flagged, because both
  denote OUTSTANDING tracked work, where the reference is the actionable part of the line, which is
  what the code skill's sanctioned-`TODO` exception is actually about. Nothing further is carved out: the
  sanctioned home for a *provenance* citation is a `## Sources` / `## History` footer, and the
  existing section exemptions already skip those (as they skip `CHANGELOG.md`, fenced blocks, and
  frontmatter) before any shape runs, so re-implementing that as a pattern would duplicate a rule
  that already holds. An inline parenthetical (`… (tracked in #482)`) stays Tier 2 on purpose, so a
  reviewer rules on it rather than the scanner.

## [0.19.2]

### Changed

- Normalized fleet-wide framing this plugin restates (cross-vendor advisor
  fallback, untrusted-content posture, attribution/idiom prose, as touched) to the canonical
  SSOT wording, operable text kept inline with provenance-only citations (#2698).

## [0.19.1]

### Fixed

- **`audit-noise` no longer loses files whose paths git treats specially (#3143).**
  Two defects in `detect.sh`'s `git status --porcelain` parse, both of the
  silent-false-negative class: a file that should have been audited simply
  disappeared from the target list.

  The rename split fired on any record whose path contained `" -> "`, not only on
  a rename, so a file literally named `notes -> draft.md` was reduced to
  `draft.md`, a name that resolves to nothing. The split is now gated on the
  status letter in either column (`[RC]`), which is both narrower and complete.

  Separately, the unquote step undid `\"` but not `\\`. Git C-quotes a path for an
  embedded backslash too, so `back\-slash.md` stayed escaped and resolved to
  nothing. Both escapes are now undone, `\"` before `\\`.

  Regression cases cover a path containing a literal `" -> "` and a path
  containing a backslash, plus a genuine rename, to show the new gate does not
  cost the `old -> new` handling it narrows. A plain path passes either
  implementation, so neither of the first two cases is redundant. The suite also picks up the
  `unset GIT_DIR GIT_WORK_TREE GIT_CONFIG` isolation line that 0.18.3's sweep
  missed here.

  This lands the same gate and the same two-step unescape that #3140 gave
  `code-tidying/audit-comment-residue`, so the two porcelain parsers now agree
  rather than failing in opposite directions on renames.

  Known residual, recorded at the parse site: git's octal escapes (`\NNN`) for
  control and non-ASCII bytes are still not decoded, so those paths continue to
  miss. Converging the parse on `git status --porcelain -z` would close the class
  outright rather than extending the string parse again.

## [0.19.0]

### Changed

- **`extract-ssot` reports duplication at every multiplicity; the Rule of Three now gates
  artifact creation, not reporting (#3114).** One threshold had been doing two jobs. Gating
  *creation of a new SSOT artifact* at three instances is what the cited evidence supports
  (~19% failure on curated skills, ~50% on practitioner-authored ones), but the same number
  was also deciding whether the user heard about the duplication at all, so two real defect
  classes were discarded in silence: a consumer inlining a recap of an SSOT that already
  exists (N=1), and two files asserting the same contract with no declared owner, drifting
  apart (N=2).

  `identify` now rosters candidates in three labeled buckets with the instance count shown
  per candidate: **N=1** (inline recap of an existing SSOT), **N=2** (source-of-truth
  bifurcation risk), **N≥3** (Rule of Three met). `verify` Gate 1 assigns that bucket from the
  full-reproduction count and emits it in a new `bucket:` output field;
  `REFUSE-rule-of-three-fails` is retained as the reason code but now fires only against an
  *artifact-creating* remedy (`rule-file` / `new-skill` / `new-action`) below three, never
  against reporting, and never against the non-abstracting remedies. Gate 4 gains the
  intentional-vs-accidental split: a deliberate two-audience bifurcation still refuses, while
  accidental bifurcation with no declared owner PROCEEDs as the N=2 bucket's own defect.

  **Lowering the reporting threshold does not lower the abstraction threshold**, because the
  sub-three buckets offer only remedies that edit files already present. The 6-test gate is
  untouched and still governs every N≥3 extraction.

### Added

- **Two non-abstracting remedies for `extract-ssot` (#3114).** `normalize-wording` (align
  divergent phrasings onto the canonical or agreed wording in place) and `name-an-owner`
  (declare one existing file the canonical owner and make the other cite it). Neither creates
  a file. They join `trim-to-citation` and `edit-existing-rule` in the suggested-output
  vocabulary, and they are what make a rule-of-one reporting default safe.
- **Five flags on the `identify` / `batch` surfaces (#3114).** `--min-instances=<N>` (default
  `1`; `--min-instances=3` is the regression guard that reproduces the pre-bucket behavior
  exactly), `--buckets=<list>`, `--fix` (applies only `trim-to-citation` and
  `normalize-wording`, never creates an artifact), `--dry-run`, and `--yes`. Bare invocation
  stays read-only: it reports the buckets and stops.
- **Four eval expectations and two new eval cases** covering the N=1 bucket and the
  `--min-instances=3` regression guard; the former `refuse-below-rule-of-three` case is now
  `two-instances-bucketed-no-new-artifact` and asserts both halves: the candidate is
  rostered, and no new artifact is proposed below three.

### Fixed

Four defects in the bucket design above, surfaced by automated review of the shipping PR
(#3114):

- **`trim-to-citation` is part of the N=2 permitted-remedy set.** The bucket contract and the
  `verify` permitted-remedies schema had listed only `edit-existing-rule` / `name-an-owner` /
  `normalize-wording`, none of which removes two redundant recaps when the canonical home
  already exists and is complete, even though the routing rules already prescribed
  `trim-to-citation` for that case. N=2 is now described as the two shapes it actually covers:
  two consumers recapping an existing home (trim both to citations), or two files asserting one
  contract with no declared owner (name one). `REFUSE-rule-of-three-fails` is now stated
  positively, firing only against `rule-file` / `new-skill` / `new-action` below N≥3,
  instead of enumerating the remedies it spares, which is what let the set drift incomplete.
- **Sibling routing thresholds match the new entry point.** `/docs-hygiene:compress`,
  `/docs-hygiene:audit-noise`, `/docs-hygiene:audit-derivability`,
  `/docs-hygiene:write-for-agents`, and `/docs-hygiene:write-for-humans` each routed cross-file
  duplication to `/docs-hygiene:extract-ssot` only at 3+ files, so the sub-three buckets were
  unreachable from the flows that feed them. They now route repeated content at any multiplicity;
  creating a NEW artifact still waits for the third instance. `/docs-hygiene:compress`'s
  `context/integration.md` boundary note, which restated the old 3+ threshold in prose, was
  reconciled with the same rule.
- **`verify` Gate 1 counts semantic clusters by reading, not phrase grep.** A paraphrase cluster
  (`identify` forms c2/i) shares no verbatim ≥8-word phrase, so a phrase grep found only the
  file the phrase was lifted from, assigning a real N=2/N≥3 cluster to N=1 and, with no prior
  canonical, returning `REFUSE-not-found`, after which the mandatory `batch` verify filter
  dropped the candidate. Gate 1 now counts by evidence shape (phrase grep for literal clusters,
  the reading-derived canonical-truth roster for semantic ones) and gained a semantic Tier 0
  evidence form; Gate 0's `REFUSE-not-found` fires only when neither grep nor reading resolves
  any instance.
- **The `batch` per-dispatch verdict enum covers completed non-abstracting remedies.** Step 8's
  schema offered only `EXTRACTED` / `REFUSED-*` / `DEFERRED`, none of which fits a sub-three
  bucket that finished its work without creating an artifact; it gains `REMEDIED-{remedy}`, so
  the schema and the Step 10 batch-summary example agree.

## [0.18.3]

### Changed

- **Fixture-building tests clear inherited git environment (#2872).** Suites
  that build a git fixture now unset `GIT_DIR`, `GIT_WORK_TREE`, and
  `GIT_CONFIG` so an inherited environment cannot write the fixture identity
  into the caller's repository. Test-only; no plugin behavior change.

## [0.18.2]

### Fixed

- **`write-for-humans`' self-check is scoped to the standard the skill resolved, question by
  question, and the three always-rules now say why they survive one.** 0.18.0 shipped the
  seven-question completion gate unconditionally, and four of those seven restate a bundled layer:
  1 is Diátaxis, 2 and 3 are ASD-STE100, and 5 is Global English's ambiguity set. So a run that
  followed the skill to its end would have graded a project's README against the bundled standards
  *after* resolving that project's own Microsoft guide, and rewritten it to conform. That is a
  lane-1 hardcode wearing lane-2 clothing: it reverses the skill's own first instruction, and it
  falsifies two of the six evals.

  **The gate is split rather than switched off wholesale**, because the other three questions are
  not bundled-layer restatements at all: 4 restates "cut every word that does no work", and 6 and
  7 restate "write the real name". Those are the three rules the same section says survive a
  declared guide, so a gate that dropped all seven under a project guide would contradict itself
  one line later. It now says which four come from the bundled layers and stand down when a project
  guide is in force, and which three apply whichever standard was resolved.

  The section formerly headed "Three rules above the layers" is now "Three rules that survive a
  declared guide". It says why they do: they are about doing the work rather than picking a style,
  and a project guide still wins if it somehow contradicts one. The heading was the tell: it
  asserted three rules sat *above* a set the resolve rule had already called a fallback.

## [0.18.1]

### Changed

- **Cross-skill chains name the Skill tool (#3002).** `audit-encapsulation`'s SSOT-verify step,
  its rename sweep, and its post-fix checklist row; `audit-noise`'s optional reuse of the
  derivability rubric; `compress`' caveman backend selection; `extract-ssot`'s `execute` action
  row, its heading-rename sweep, its `audit-encapsulation detect` composition, and the sweep
  instructions in
  `context/anti-patterns.md`, `context/citation-form.md`, and `context/execution-checklist.md`.
  `write-for-agents` and `write-for-humans` already conformed. The derivability rubric's
  `route to …` verdict *annotations* are left alone. They annotate a verdict, they do not hand
  work off. So are the three private-surface encapsulation banners under `extract-ssot/actions/`:
  each names its OWN skill (`extract-ssot` → `extract-ssot`), which is a self-reference and an
  access-contract statement, not a cross-skill chain. Wording only; gates, verdicts, and step
  order unchanged.

## [0.18.0]

### Added

- **`write-for-humans`, the write-side doctrine for prose a person reads.** Adapted from an
  upstream cursor/plugins skill (`docs/upstream/cursor-pstack.md`, the `technical-writing` row).
  This closes a hole the plugin declared twice about itself: `write-for-agents` excludes
  human-facing docs in both its description and its "What this skill does NOT do", and nothing
  else in the marketplace claimed end-user READMEs, RFCs, release notes, or guides. Two of the
  four layers it carries, Google developer documentation style and Global English, had zero
  presence anywhere in the fleet; Diátaxis appeared three times and was never applied to pick a
  document's mode.

  **The skill resolves the consuming project's own style guide before it applies anything
  bundled.** This is the design decision the port turns on, and it came out of an adversarial
  audit of the plan. `PLUGIN-PHILOSOPHY.md:198-202` admits a shipped default "only when it is a
  good-practice value that cannot conflict in *any* repo the plugin drops into", and the draft
  plan contained its own disproof, in the form of a decision to delete two Global English rules
  because they already conflicted with this repository's measured em-dash ruling. A standard that
  must be pre-edited to stop fighting its home repo is not that class of value. So the four
  standards ship as a **named, replaceable default set** applied only when the project declares
  nothing, with the fallback stated out loud so a project can overrule it later. The punctuation
  rules stay in the set, where a consumer's own guide disables them, rather than being deleted for
  every consumer because one repository disagreed.

  Ships the Diátaxis mode picker with the don't-mix rule; three always-rules; a rhythm section
  aimed at prose that obeys every rule and still reads machine-written; one
  `reference/sentence-rules.md` spoke carrying the address, load, and ambiguity layers together
  (they apply to every sentence at once, so splitting them by standard would force three opens per
  sentence, the sibling's own co-location doctrine); `reference/sources.md` with a four-part drift
  stamp per standard, including the caveat that the ASD-STE100 layer is a principles subset and a
  document written to it is not thereby STE-conformant; a fully generic worked example carrying no
  path or symbol from any real repository; a Gotchas surface; and a seven-item self-check with an
  explicit done-condition. Six evals cover guide resolution, visible fallback, mode-mixing,
  the overruled-punctuation case, surface declines, and the write-time-only posture.

### Changed

- **`write-for-agents` now routes to its new sibling in both directions.** Its description and its
  "does NOT do" entry previously ended the human-facing exclusion without naming an owner; both now
  point at `write-for-humans`. One-directional routing is what the invocation-mode convention's own
  collision precedent forbids, so the new skill routes back. Every existing trigger phrase is
  preserved verbatim and guarded by the skill-quality trigger-continuity check; description and
  one bullet only, no behavior change.

## [0.17.2]

### Fixed

- **The `markdownlint-cli2` requirement said "the other five skills do not use it". That is wrong
  on the count and wrong on the substance.** The plugin has eight skills, so "the other" is seven; and
  `extract-ssot` does use it, naming it as one option for its ship-gate lint step. The sentence now
  names its subjects instead of counting them: `compress` is the only skill that gates its entry
  point on the linter, `extract-ssot` offers it as a lint option, and no other skill calls it. That
  is the treatment this plugin's own `audit-noise` `enum-list` shape prescribes for a hardcoded
  consumer count: a derivation or a category citation in place of a number that drifts on every
  add. Found by `scripts/check-skill-count-claims.sh`, a new fleet gate for exactly this defect;
  the count half of that gate is the mechanical counterpart to `enum-list`'s advisory half.

## [0.17.1]

### Changed

- `write-for-agents`: the restructure-before-pointer caveat now names its landed audit-side
  remediation home (`claude-memory:audit` C5 fix guidance, #2987), retiring the 0.17.0 entry's
  pending note; the principle stays stated inline so the skill remains complete when
  claude-memory is not installed.

## [0.17.0]

### Added

- New skill `write-for-agents`, the write-side complement to the audit skills:
  authoring-time doctrine firing while agent-consumed markdown is written
  (CLAUDE.md/AGENTS.md content, `.claude/rules` files, agent-loaded reference/context
  docs, navigation-pointer lines, doc-plus-pointer extractions). Inlines the adapted
  doctrine (two-loads budgeting, branch-covering front-loaded pointers,
  steps-vs-reference separation with co-location, observable completion criteria with
  premature-completion/post-completion/legwork guards, split-by-sequence,
  positive-form prompting) and points at the audit siblings, the invocation-mode
  rubric, and `curate-language` rather than restating them; the
  restructure-before-pointer caveat is stated inline pending its audit-side home
  (#2987). Ships `reference/agent-doc-surfaces.md`
  (docs-verified auto-read surface table, Claude Code v2.1.233 baseline, plus
  other-ecosystem analogues) and a 9-case eval suite gating trigger reliability
  (5 positive writing-moment cases, 3 negative route-away controls, 1 doctrine
  behavior case). Route-away fence: SKILL.md authoring, audit requests, and
  human-facing docs stay with their incumbent owners. Design contract:
  `docs/specs/write-for-agents-brief.md` (course lane 7, #2909); build issue #2962.

## [0.16.1]

### Changed

- `audit-noise` ghost-ref bare-root exemption tracks the topic-docs concern-scoped
  roster's fourth reserved name, `overengineering/` (topic-docs convention 2.5.1):
  a bare `.work/overengineering/` citation on a durable surface is not a ghost ref;
  a concrete child under it still flags.

## [0.16.0]

### Added

- **New skill `audit-progressive-disclosure`:** read-only classifier grading
  agent-facing instruction markdown against a three-tier load-cost model
  (always-loaded / invocation-loaded / on-demand). Seven finding shapes in two
  lanes: split opportunities (`oversize`, `mixed-concerns`, `tier-mismatch`)
  and hub/spoke structure defects (`blind-pointer`, `orphan-spoke`,
  `deep-nesting`, `missing-toc`), with audit-noise-style Tier 1/2/3 semantics
  and per-shape treatment guidance. Ships a deterministic `detect.sh` fact
  emitter (sizes, heading census, load-tier classification, pointer inventory,
  orphan/chain detection) with a 28-case contract test, a
  `context/tier-model.md` reference (official numbers, split triggers,
  pointer-quality criteria, citation posture), evals with three fixture sets,
  and participation in the shared clean-tree fallback. Design contract locked
  via interview + verified multi-source research over Anthropic's prescribed
  progressive-disclosure model (#2888; the contract slice was pruned before
  merge per the topic-docs convention). Notable postures: thresholds advisory
  (ceilings, not targets),
  two-band TOC treatment reflecting the official 100-vs-300-line
  inconsistency, never flagging small single-file skills for lacking spokes,
  and flagging pointer chains deeper than one level.

## [0.15.2]

### Changed

- Behavior-preserving simplifications from the repository-wide batch-simplify pass:
  duplicated helpers folded, dead code and redundant constructs removed, no functional
  change. Every group was verified by a fresh-context verifier agent against the
  plugin's own test suite.

## [0.15.1]

### Fixed

- **audit-derivability route follow-ups:** point the status board's
  `templates/sources.md` row at the knowledge skill's renamed `video-digest`
  path.

## [0.15.0]

### Fixed

- **compress (plugin-quality audit #2745):** rewrite caveman Step B as
  cross-tool-call steps (no EXIT trap / non-persistent `$tempdir`); map
  detector `unknown` → Edit fallback; require `enabled: true` (prefer
  `caveman@caveman`) in `detect-caveman.sh`; fix pre-computed `|| echo none`
  pipeline; name audit-table destination under `${CLAUDE_PLUGIN_DATA}/audit/`;
  reword signal 6 as an owned curated token list; annotate taxonomy/LATITUDE
  drift (batch = word-level; Edit fallback = full matrix); note drifted-skill
  matrix niche is unreachable via signal 1; add yield circuit breaker + top-10
  interview default; ship `scripts/audit-scan.sh` + contract tests; point eval 8
  at `evals/fixtures/terse-agent.md`; widen fixture-gate conventions; soft-block
  wording in `integration.md`; record deliberate `disable-model-invocation:
  false`.

## [0.14.7]

### Added

- **audit-derivability route follow-ups:** in-tree status board
  (`context/derivability-route-followups.md`) for the 174 route-to-sibling
  annotations from the 2026-08-15 repo-wide sweep: noise routes closed after
  re-scan + one Sources relocation; extract-ssot routes triaged
  (synced-cluster / functional-scaffold / changelog-parity / pending) without
  opening new issues (#2735).

## [0.14.6]

### Added

- **Shared clean-tree / no-scope fallback contract**
  (`context/clean-tree-fallback.md`): the offer → confirm → prescribed-defaults
  → decline-or-silence-no-op skeleton that audit-noise 0.12.0 introduced, now
  cited by `audit-noise`, `audit-derivability`, `audit-encapsulation`,
  `compress`, and `extract-ssot`, with deliberate divergences recorded
  (compress stays mutating/audit-first; encapsulation triggers on "no inherited
  scope", not only a clean tree).

### Changed

- **compress `audit` on a clean tree** offers the confirmation-gated free
  corpus audit (report-only) instead of the friendly no-op, matching the
  sibling audit skills (#2734).

## [0.14.5]

### Fixed

- **audit-noise detect:** scanner exemption gaps. Skip YAML frontmatter; require
  opt-out markers to be well-formed HTML comment lines (prose mentions no longer
  swallow following content); skip fenced code blocks and strip inline-code spans
  for citation/enum/scope matching (ghost-ref still sees unwrapped path text);
  toggle section exemption on any ATX heading level so `### Sources` exempts and
  an H1 after `## Sources` ends the exemption. Also resolve relative targets
  before `cd` to the repo root and parse spaced filenames from `git status`
  porcelain without `$NF` (#2742).

## [0.14.4]

### Fixed

- **audit-noise detect:** hoist + export convention-root resolution once per
  run so `AUDIT_NOISE_CONTRACT_ROOT` survives into the ghost-ref exemption
  check (auditor F6: a configured contract root's bare `reviews/` /
  `handoffs/` / `running-retros/` child no longer inherits the memory-root
  exemption). Per-line shape detection now uses nameref helpers instead of
  command substitutions in the hot loop (the root cause of repo-wide scan
  timeouts). `--offset` / `--limit` chunk the sorted target list so
  orchestration can fan out one process per chunk without a per-file shell
  loop (#2741).
  Missing values for `--offset`/`--limit`/`--paths-file` now exit 2 instead of
  hanging; leading-zero chunk values are normalized as decimal before arithmetic.

## [0.14.3]

### Fixed

- **audit-encapsulation detect:** relative-path cites into skill-private surfaces
  are no longer invisible. The detector matches bare `skills/<x>/...` (plugin
  README short links, including heading anchors) and `../`-prefixed cites whose
  lexical resolution lands on a private skill surface (sibling-skill links that
  never spell `skills/` in the cite text). Scripts/ carve-out and self-citation
  filtering cover the relative forms; scripts/ carve-out matches citation text
  only (not the citing file path). Regression fixtures pin both shapes so a
  future pattern regression cannot return a silent empty again (#2716).

## [0.14.2]

### Fixed

- **audit-encapsulation detect:** treat `detect.sh` as a candidate enumerator.
  Summary keys are `raw` / `mech-filtered` / `candidates`, exit 1 means
  candidates exist (not adjudicated violations), and contract/SKILL/`--help`
  language no longer invites hard-gating CI on that exit code alone. Widen the
  ERE path class so uppercase / single-char / digit-leading / underscore-leading
  skill and subdir names match (F3), while restricting segments to
  `[A-Za-z0-9_.-]+` so multi-root prose lists cannot span whitespace/punctuation
  into a false hit. Document `plugins/` in the scan-scope
  sentence and add a Recheck-triggers row for detect.sh scope drift (F5). Drop
  the unreachable `plugins/cache/` mechanical-filter branch and fix the docs
  that claimed it fired (F7). Disclose the relative-path blind spot as #2716
  (not fixed here) (#2728).

## [0.14.1]

### Fixed

- **audit-noise:** bare concern-scoped root exemption now includes
  `.work/running-retros/` alongside `.work/handoffs/` and `.work/reviews/`,
  matching the topic-docs Memory, concern-scoped tier roster (convention 2.4.4).
  Concrete children under any of those roots still flag as ghost-refs. A
  sentence-ending period after the trailing slash (`.work/running-retros/.`)
  stays bare; a hidden-file child (`.work/running-retros/.keep`) still flags
  (#2730).

## [0.14.0]

### Added

- **extract-ssot: bare invocations confirm scope before surveying.** A bare
  `/docs-hygiene:extract-ssot` with no working notes, no argument, and no conversation-implied
  scope now asks the user (prescribed defaults, recommended option first) instead of
  auto-dispatching the exhaustive survey; non-interactive sessions without an explicit scope report
  options and stop.
- **extract-ssot: orchestrated whole-repo mode (`context/orchestrated-mode.md`).** Defaults for
  multi-agent batches at whole-repo scale: single-survey inventory, worker tiering, a static
  conservative concurrency ceiling (default 2, because subscription rate-limit windows are
  shared and usually unobservable), the verbatim-inlined rate-limits operable floor with
  between-dispatch checks when the guard's snapshot is present, and wave-committed cadence.
  `actions/batch.md` Step 6 and the identify pre-flight now route through it.
- **extract-ssot:** eval 7 covers the bare confirm-scope gate (no auto-dispatch; prescribed
  defaults including path/glob-scoped survey; orchestrated-mode reference).
- **extract-ssot orchestrated-mode:** rate-limit capability detection matches the reader
  contract's per-window fail-open (one malformed window does not suppress a valid sibling trip)
  and reactive-only mode consumes `stop-events.jsonl` as well as local error text.

## [0.13.0]

### Changed

- **`audit-derivability`: the empty-target no-op now offers a repo-wide sweep.** With no argument
  and a clean tree the skill previously dead-ended ("no uncommitted .md files"). It now reports
  that, then offers escalation to a corpus sweep of all tracked markdown, confirmation-gated and
  never unprompted, with prescribed defaults (tracked `.md` scope, batched read-only subagents, low
  bounded concurrency, capped spot-tests) presented as pre-filled interview answers. Decline or
  silence preserves the old no-op outcome.
- **`audit-derivability`: `sweep` batches large corpora.** Doc-by-doc fan-out stays for a small
  corpus; a large one now groups ~15-25 documents per subagent by directory affinity, so a
  1000-doc repo needs tens of agents rather than a thousand. Default concurrency is pinned low
  (3-4), trading wall-clock for rate-limit headroom.
- **`audit-derivability`: fixes from a plugin-quality audit of the skill's first full-repo run**
  (1131 docs; 7 of 11 actionable verdicts were judged wrong or inapplicable on apply). The scoped
  `sweep` enumeration used two OR'd pathspecs and silently escalated to the whole repo. It is now one
  combined pathspec, with the trap named, plus a report-scope-and-count-before-fan-out guard.
  Functional artifacts (checklist templates, eval fixtures, scaffolds a component consumes at
  runtime) are now an explicit `out-of-scope` disposition with a one-line test, closing the source
  of five wrong verdicts. Actionable verdicts on empty/near-empty files now require a `git log`
  deliberate-state check (the empty unhobble-baseline `CLAUDE.md` case). `convert-to-pointer`
  verdicts must verify their recommended anchor exists (one shipped citing nonexistent scripts).
  Sweeps route same-basename/near-identical files into one batch and reconcile divergent verdicts
  (the linux/macos placeholder split), sample keep verdicts so false-keeps are bounded, and defer
  scope exclusions to `extract-ssot`'s codified list instead of a drifted paraphrase. The
  read-only hard rule is scoped to the repository (scratchpad ledgers are sanctioned); concurrency
  is a ceiling the runtime may cap below; the internal #1258 citation is qualified as internal;
  the pre-computed pipeline's dead `|| echo` fallback is fixed; the aggregate line gains
  routed-to-sibling and out-of-scope slots; three regression evals added (scaffold, deliberate
  state, anchor verification) and eval ids reordered.
- **`audit-derivability`: corpus output is bounded and the spot-test cap defers, never waives.**
  Sweep subagents write per-document detail to batch ledger files; the reply carries only the
  aggregate, the actionable subset (confirmed vs provisional), and ledger pointers, so a large
  corpus cannot blow the parent context or one reply. An actionable `delete`/`convert-to-pointer`
  verdict past the spot-test cap is provisional and excluded from actionable routing until its
  deferred spot-test runs, reconciling the cap with the mandatory spot-test hard rule (Codex
  review, #2695).

## [0.12.2]

### Added

- **compress:** Audit heuristic signal 6, flavor-token density per kilo-word. A repo authored
  under standing prose discipline is lean without citing any convention: the 2026-08-15
  authoring-repo run sent 9 signal-5-classified files (0-7 flavor-tokens/kw) to compression and
  all 9 reverted at 0.02-0.4% yield, while the skill's deliberately-verbose fixtures measure
  50-60/kw. Density < 5/kw now forces SKIP (expected ≤ 3%). This is the "add a 6th signal"
  branch of the pre-existing recheck trigger for consistently under-yielding signal-5 files.
- **compress:** Target-validation gate 5. During the mutating action's ENUMERATED sweeps
  (any target set the user did not name file-by-file: the empty-arg uncommitted-`.md` batch,
  directory expansion, or the repo-wide interview), paths under `evals/fixtures/` skip with
  `reason=fixture`. Fixture verbosity is deliberate test input; compressing it corrupts the eval.
  Explicitly-named single-file targets and the read-only audit action bypass the gate (naming a
  fixture is an intentional act, same philosophy as `--force`).
- **compress:** Eval scenarios 7-9 covering the three new branches: the interview fallback
  (offer, decline-exits-no-op, bounded audit output, no edit before confirmation), a signal-6
  density SKIP, and a fixture-path skip (review finding on #2700).

### Changed

- **compress:** Empty-target + clean-tree invocations in interactive sessions now fall back to a
  confirmation-gated repo-wide interview: offer, free mechanical audit (aggregates + a
  deterministic top-20 excerpt inline; full per-file table lexically sorted to a file, per the
  determinism hard rule), scope/concurrency interview with prescribed defaults
  (all COMPRESS-classified highest-yield-first; 2 concurrent subagents; always-loaded files
  excluded), instead of dead-ending at the friendly no-op. Non-interactive contexts (subagent,
  headless/CI) keep the no-op. Entry path only; per-file hard rules (semantic-diff dispatch,
  revert pass, markdownlint, `<3%` rule) are unchanged.
- **compress:** The interview fallback's audit step bounds its inline output: aggregate counts,
  dispatch-cost estimate, and top-20 highest-yield rows inline; the full per-file table goes to a
  file. On a large repo the full table runs to hundreds of KB and would truncate the confirmation
  prompt it feeds (Codex review finding on #2700).

## [0.12.1]

### Added

- **`audit-encapsulation`: no-scope confirmation + `sweep` action.** A bare invocation with no
  inherited working set, meaning no diff in flight, no prior audit notes and nothing narrowing the
  scope, now asks ONE confirmation before the repo-wide run, presenting prescribed defaults (scope: entire
  tracked repo; mode: detect + classify only; worker fan-out: off, capped at 2–3 concurrent workers
  when the user opts in and no rate-limit telemetry is readable, with pacing resolved from the
  `rate-limits` plugin's reader contract when its snapshot is present). The new `sweep`
  argument is the explicit opt-in that skips the confirmation and runs the repo-wide detect
  immediately. Eval cases 7–8 pin both behaviors.

## [0.12.0]

### Fixed

- **audit-noise:** `detect.sh` now honors the documented scope of the opt-out markers.
  `<!-- markdown-discipline-ignore -->` suppresses the whole next paragraph (through the next blank
  line) instead of only the next line, and `<!-- markdown-discipline-ignore-line -->` is
  distinguished from the bare form. Found when repo-wide-run markers on multi-line paragraphs
  failed to suppress their wrapped lines.

### Changed

- **audit-noise:** hard rules tightened from first-run findings. Tier 3 explicitly carries no
  treatment; the `-line` opt-out marker's exact-next-line semantics are documented; the ghost-ref
  treatment accepts a carrying/pruning PR number as a durable pointer alongside commit-SHA
  permalinks; the judgment pass's recurring dismissal grounds (fictional example slugs, vendored
  baselines, delete-instruction targets, self-matches) are codified; and `detect.sh` now skips
  `CHANGELOG.md` by basename, matching the long-documented exemption.
- **audit-noise:** the clean-tree default is no longer a silent no-op. With no target and a clean
  tree the skill now offers a confirmation-gated repo-wide audit with prescribed defaults
  (fixture/changelog exclusions, slice sectioning, chunked scan, flagged-files-only judgment
  fan-out with a fresh-context verification pass, report-first order). Unattended runs surface the
  offer as blocked instead of launching. Shaped by the first repo-wide run (2026-08-15: 1027 files,
  55 scanner candidates, 37 verified findings).

## [0.11.3]

### Changed

- **rename-references:** Form 13 `/plugin configure` examples and eval fixtures now use the
  marketplace-qualified id (`<old>@<marketplace>`) per
  `docs/extensibility-contract-smoke-tests.md`
  Test E (#1360).
- **Fleet docs sweep:** actionable `/plugin configure` guidance across consumer-facing plugin
  READMEs and setup skills now uses `@<marketplace>` (or `@<marketplace>` in generated blocks).

## [0.11.2]

### Fixed

- **`rename-references` Form 14 missed title-cased ATX headings (#1394).** The ATX and Setext
  title alternatives now carry `(?i)` so `# Re-Anchor` matches a container named `re-anchor`
  instead of falling through to bare Form 2. Declaration alternatives stay case-sensitive;
  `audit.md` warns against global `-i`.

## [0.11.1]

### Fixed

- **`audit-encapsulation/detect.sh` scanned vacuously in marketplace monorepos (#1889).** The
  private-surface pattern anchored only on `.claude/skills/`; this repository authors skills under
  `plugins/<plugin>/skills/`. The detector now matches both layouts, includes `plugins/` in the scan
  scope, applies the scripts/ carve-out and self-citation filter to plugin paths, and ships a
  positive-control fixture test so a future pattern regression cannot return a silent empty again.

## [0.11.0]

### Fixed

- **`/docs-hygiene:audit-noise`'s detector grant worked, but only by accident.**
  `Bash(bash *audit-noise/scripts/detect.sh*)` matched the body's
  `bash "${CLAUDE_SKILL_DIR}/scripts/detect.sh"` because its leading and trailing wildcards absorbed
  both the `bash` wrapper and the quotes around the path. That is the wildcarded-interpreter shape
  auto mode drops outright, and a rule anchored on a bare wrapper name matches that name at *any*
  path, including an unvetted copy.

  The obvious repair, dropping `bash` from the rule, would have been a straight **regression** here,
  from a working grant to a broken one. `bash` is not among the wrappers Claude Code strips before
  matching (`timeout`, `time`, `nice`, `nohup`, `stdbuf`, `command`, `builtin`, `noglob`), so a rule
  without it stops matching a body that still says `bash <path>`; and removing the wildcards without
  unquoting the body breaks the match a second way. The change is therefore **paired**: the body
  invokes the script directly and unquoted, and the rule names that same string,
  `Bash(${CLAUDE_SKILL_DIR}/scripts/detect.sh:*)`, which is narrow, anchored to this skill's own
  directory, and carried over into auto mode rather than dropped.

### Changed

- **The skill now grants the read-only commands its pre-compute pipes through** (`grep`, `head`,
  `echo`). A permission rule must match each subcommand of a compound command independently, so the
  script grant alone left the surrounding pipeline uncovered and the pre-compute prompted anyway.

### Added

- **`scripts/allowed-tools-pairing.test.sh`**, asserting the contract the fix establishes: no
  interpreter-led grant and no `${CLAUDE_PLUGIN_ROOT}` in `allowed-tools`, every bundled-script
  invocation in the skill's markdown unquoted and free of a `bash` wrapper, and every granted script
  present, executable, and actually invoked by a body.

## [0.10.1]

### Changed

- **`/docs-hygiene:compress`'s trigger phrases are now single-quoted.** Same cause as the debugging
  plugin's: escaped double quotes inside a double-quoted YAML scalar are not tracked by the
  skill-quality gate's trigger-drop protection, so `'compress this doc'`, `'tighten markdown'`,
  `'cut prose'`, `'shorten without losing meaning'` and `'trim onboarding doc'` carried no
  regression cover. Quoting only; wording unchanged.

## [0.10.0]

### Changed

- **`audit-derivability`: listing description tightened (1,161 → 876 chars).** Trimmed the
  explanatory prose from the frontmatter `description` toward the shared skill-listing budget
  (claude-code-plugins#2022, option 2). Every single-quoted trigger phrase is preserved verbatim
  (skill-quality check 3); the four-factor rubric and verdict classes are unchanged in the body.

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.9.6]

### Changed

- **`extract-ssot`'s `identify` survey prompt drops two emphasis decorations.** "Apply STRICT Tier 0
  discipline" and the `— CRITICAL` heading suffix on the discrimination rules are redundant with the
  structure that already carries that weight: the numbered forms table and the required per-candidate
  evidence fields. The requirements themselves are untouched: each candidate MUST be classified by
  repetition form, and Pass B semantic clustering is required rather than optional.

## [0.9.5]

### Fixed

- **`extract-ssot`'s volatility gate no longer rests on a cache-invalidation mechanism that does
  not operate on the surface it scopes to** (docs-hygiene 0.9.4 → 0.9.5). Anti-pattern #9 was
  "Cache invalidation cascade": extracting into an always-loaded file that gets edited often meant
  "downstream sessions' prompt caches invalidate on every edit", with a symptom of falling cache
  hit rate. Decision-framework test #3 carried the same leg, cited to the **API** prompt-caching
  page with the gloss "cache TTL hinges on stability".

  Both fail against the docs. The API page nowhere ties TTL to content stability, since TTL is an
  explicit five-minute default with a one-hour opt-in, and it is the wrong surface besides: this
  skill scopes to a consuming repository's tracked markdown, which is consumed by Claude Code
  sessions. On that surface Claude Code's own prompt-caching page is the authority, and it says
  editing an always-loaded file mid-session "does not invalidate the cache, but the edit also
  doesn't apply", while sequential sessions "share the prefix only when the git status snapshot at
  startup matches", so any commit already breaks cross-session prefix sharing and the SSOT's edit
  frequency is not the marginal driver.

  The real cost of a volatile always-loaded SSOT is propagation, and it is worth a gate. Pattern #9
  is now "Always-loaded SSOT propagation lag": a correction lands in the repo while every session
  already running keeps following the superseded version until its next `/clear`, `/compact`, or
  restart. Its symptom, mitigations, and the test #3 rationale are rewritten to that mechanism, a
  scope fence separates it from API-surface caching (where prefix volatility *does* cost an Agent
  SDK fleet sharing one prefix across machines), and a fourth mitigation tells the author to say so
  when a correction must reach live sessions. The slot number is unchanged, so the by-number
  citations to patterns #10-#13 across `actions/`, `lessons.md`, and SKILL.md are untouched;
  SKILL.md's taxonomy list carries the new name. Sources:
  <https://code.claude.com/docs/en/prompt-caching#editing-claude-md-mid-session>,
  <https://code.claude.com/docs/en/prompt-caching#cache-scope>, and
  <https://platform.claude.com/docs/en/build-with-claude/prompt-caching#cache-storage-and-sharing>
  (verified 2026-08-04).

## [0.9.4]

### Fixed

- **`compress`'s scope-boundary list no longer calls `/code-review` and `/simplify`
  "built-in".** The "Not a `/code-review` / `/simplify` shadow" bullet read "The built-in
  `/code-review` and `/simplify` review code changes", mixing two categories the official
  docs keep apart: the commands reference states "Most are built-in commands whose behavior
  is coded into the CLI" and marks both `/code-review` and `/simplify` **[Skill]**, "a
  bundled skill", while the skills page adds that bundled skills are "prompt-based" and
  that `/doctor` was "a built-in command rather than a bundled skill" before v2.1.205. The
  labels are mutually exclusive. Both surfaces are bundled skills; the bullet now says so
  (<https://code.claude.com/docs/en/skills#bundled-skills>). Scope is unchanged, and the bullet
  still excludes code review from `/compress`'s markdown-prose remit.

## [0.9.3]

### Fixed

- **`audit-noise`: the `ghost-ref` shape no longer justifies itself with a premise that is false
  for a tracked memory tier.** The shape was named "ephemeral working-directory refs" and described
  its subject as paths into "the topic-docs convention's ephemeral tiers", resting the finding on
  the memory tier being gitignored. A consuming repo may deliberately track that tier, and a real
  consumer does, by accepted ADR, with the citing files committed and reviewed, so such a reader
  could reasonably conclude the shape did not apply to them. It does: the durable reason is that
  the citing document outlives the slice, so slice retirement breaks the reference regardless of
  git posture. The row is renamed to "refs into slice-scoped working paths" and states that reason
  explicitly. Detection is unchanged: `noise-shapes.sh` never encoded the gitignore premise, so
  no path's verdict moves, and every existing exemption (slot variables, bare concern-scoped roots,
  the retired `.claude/notes/` location) is preserved.

## [0.9.2]

### Fixed

- **The shared concern-value parser no longer reads a declared key as absent over YAML key spacing.**
  `parse-concern-value.sh` anchored on the exact regex `^<key>:`, so `memory_dir : .work` (YAML
  permits whitespace before the `:`) and a root block mapping written at a uniform indent both
  resolved to the caller's fallback, substituting a value the repo never chose for one it did.
  Both shapes now resolve, matched at the document's own base indentation so a same-named key
  nested under another mapping never answers for the root one, including when the root key is
  present but deliberately empty. Synced from `lib/parse-concern-value.sh`; version bumped so installed
  copies receive it.

## [0.9.1]

### Fixed

- **Form 1's trailing boundary excludes a hyphen.** `\b` treats a hyphen as a word boundary, so
  `\B/<old>\b` matched `/context-usage` when renaming `context`, and Form 1 is Certain and sits
  on container mode's Certain allowlist, so an unrelated command went through the default
  auto-apply path and was rewritten. Slash-command and container names are kebab-case, so this
  fires constantly rather than rarely. Now uses the same consumed `([^\w-]|$)` terminator as
  Forms 13 and 15; a namespaced `/<old>:sub` still matches, a colon being a valid terminator.
- **`SKILL.md`'s slash-token gotcha states Form 1's corrected expression.** It still prescribed
  `\B/<old>\b`, the exact defect above, and `SKILL.md` is always loaded, so an agent following
  the gotcha would reintroduce it while `patterns.md` claimed it fixed.
- **Occurrence enumeration is bounded by a per-form REFERENCE REGION.** The survey emits a record
  for every `<old>` span inside a match; once the declaration alternatives accepted a trailing
  comment, a comment that mentions the thing it documents (`name: <old> # <old> before
  publishing`) produced a second record attributed to Form 14, which is Certain and exempt from the
  common-word demotion inside a manifest, so apply mode rewrote the prose. The region for those
  alternatives is the declaration VALUE; Form 7's stays the whole quoted field, whose occurrences
  are all genuine references.
- **Manifest declarations may carry an inline comment.** `name: <old> # package name` and
  `name = "<old>"  # package name` are ordinary self-documenting manifests, and the end-anchored
  declaration alternatives rejected the whole line, while filesystem evidence still selected
  container mode, so the registration went unmatched and was suppressed as residue while apply
  mode reported completion. The YAML form requires whitespace before `#`, since YAML starts a
  comment only after whitespace and `name: <old>#x` is a single scalar; TOML allows optional
  whitespace, its value being quoted. JSON is excluded, having no comment syntax.

## [0.9.0]

### Fixed

- **Precedence no longer launders a demotion into a Certain rating.** The dedup rule said a
  deduplicated line "enters the Certain bucket" unconditionally, which contradicted Form 14's
  scope rule demoting out-of-scope title matches to Ambiguous, and made eval 11's own
  expectation unachievable. A deduplicated line now enters **the owning form's bucket after its
  scope rules apply**. Precedence decides WHICH form owns a line, never how safely it is rated.
- **Apply mode terminates under container-rename mode.** `apply.md` Phase 6 completed only at
  `count == 0`, but the residue the mode rule deliberately leaves unrenamed still matches the
  token forever, so Outcome B looped indefinitely. Phase 6 now evaluates the ACTIONABLE count,
  the survey after precedence and mode, and reports residue in the hand-off summary.
- **`--include-bare-token` is registered where flags are parsed.** Phase 0b named it as the way
  to inspect suppressed residue, but it appeared in neither `SKILL.md`'s `argument-hint` nor
  `audit-modes.md`'s override table, whose contract errors on unknown flags, so the only
  documented path to the residue failed. Registered in both, audit-mode only, always Ambiguous.
- **Coverage keys on the CAPTURED token span, not the whole match span.** A match usually spans
  more than the token: Form 13's two alternatives span `/plugin install <old>@` and
  `<old>@acme-tools`, which overlap without either containing the other, so the whole-span
  coverage test kept both and scheduled two Edits on one token, the second failing because the
  first already rewrote it. Everything outside the captured `<old>` is context, not the thing
  being replaced.
- **Form 14 recognizes Setext titles.** A README may underline its title instead of using `#`.
  Both render as the primary heading, so missing the Setext shape left a container's own title
  with only a Form 2 hit, which container mode excludes, and the rename could report completion
  with the landing-page title stale.
- **Form 15's appositive accepts sentence-initial `The`.** Container prose routinely opens a
  sentence with "The `<old>` plugin ships…"; a lowercase-only `the` missed it, leaving the token
  with only a suppressed Form 2 hit. Only the article is case-flexible. The token stays
  case-sensitive, per `#1394`.
- **The survey emits one record per OCCURRENCE, not per line.** The span-dedup rule had no spans
  to compare: Grep's content mode returns matching lines and `--column` reports only the first
  match on a line, so a line-shaped record silently degraded the rule back to line-keyed dedup
  and restored the false completion it was written to prevent. Phase 2 now re-scans each returned
  line for every occurrence and emits `{file, line, start, end, pattern_form, snippet}`.
- **Form 13 matches the `marketplace` subcommand shape.** A marketplace's name sits after
  `/plugin marketplace add|update`, not directly after `/plugin`, so renaming a marketplace
  matched no position-anchored form, container mode suppressed its Form 2 hits as residue, and
  the sweep could report zero actionable stragglers while executable install instructions stayed
  stale.
- **The bare qualified-id alternative is Chain-context, not Certain.** Excluding dots is
  necessary but not sufficient: a dotless address is still an address, and this tree contains
  `auth_email: "a@b"` and `user.email t@t`, which containers named `a` or `t` would match and
  auto-rewrite. The management-verb alternative keeps Certain because its verb anchors it; the
  unanchored one is promoted only when a neighbor confirms it.
- **Form 14 recognizes JSON name declarations.** When the manifest or catalog is JSON the
  declaration is `"name": "<old>"`, a quoted key, indented, with a trailing comma, which the
  column-zero YAML alternative reaches not at all. No other container-position form reached it
  either, so container mode reduced the container's own REGISTERED name to excluded residue and
  the sweep could report zero actionable stragglers with the registration stale. The Form 14
  scope rule is now explicitly scoped to the TITLE alternatives: a manifest or catalog `name`
  declaration is exempt from it and from the common-word demotion, because the key is the
  registration rather than evidence of one. Without that exemption a repository-root catalog
  entry demotes to Ambiguous and the defect survives the fix.
- **Form 3 keeps terminal container directory paths actionable.** Every earlier path alternative
  requires something AFTER the token, an extension, a trailing slash or a known subdirectory, so
  a catalog's `"source": "./plugins/<old>"` and a README link `[…](plugins/<old>)` reached none
  of them, and apply mode could complete with the marketplace pointing at a vanished directory.
  The new alternative anchors on a bounded container-root segment and excludes an adjacent
  hyphen at both ends.
- **The survey enables multiline for Form 14's Setext alternative.** Phase 2 listed
  `multiline: true` for Form 7 only. The Setext pattern contains a literal `\n`, which ripgrep's
  single-line default REJECTS outright rather than under-matching, so the form was not
  executable through the documented pipeline at all.
- **Form 13's Chain-context demotion is stated consistently across files.** The precedence rule
  enumerated only Certain and Ambiguous, and `triage.md`'s Chain-context criteria never listed
  Form 13, so the classifier apply mode follows flattened the demotion back to Certain and
  would still auto-rewrite a dotless address. Precedence now carries a per-alternative bucket
  table, container mode defers to it, and `triage.md` registers the alternative in Bucket 2 with
  its own promotion test and a Chain-context floor.
- **Form 14 matches TOML manifest declarations.** TOML delimits with `=`, so `name = "<old>"` in
  `pyproject.toml` or `Cargo.toml` reached neither the YAML nor the JSON alternative, while the
  mode ladder already names `pyproject.toml` as evidence for selecting CONTAINER mode. The skill
  therefore routed such a package into the mode that suppresses bare-token residue while being
  unable to match the one declaration that mode depends on.
- **Form 14 matches a catalog KEYED by the container, and YAML declarations at any indentation.**
  The mode ladder names both catalog shapes, a manifest's `name`/`id` field or a key in a
  registry catalog, but only the field shape had a pattern, and the YAML alternative was anchored
  at column zero so a nested manifest entry missed. Both selected container mode while their own
  registration stayed excluded residue. The key-position alternative requires the value to OPEN an
  object or array, and is Ambiguous outside a manifest or catalog unconditionally: `"<key>": {` is
  the commonest line shape in JSON (569 in this repository alone), so the file condition is what
  keeps it from becoming a mass-rewrite vector. A YAML block-mapping catalog key stays a
  documented gap: it opens with nothing, so the only pattern reaching it would match every nested
  YAML key.
- **The survey enumerates every token span INSIDE each match.** Form 7's pattern swallows a whole
  frontmatter field and its greedy prefix binds the capture to one occurrence, so
  `description: "first <old> and then <old>"` produced a single match for two references, and no
  cursor advance recovers the other, since re-matching from inside the field cannot reproduce the
  `description:` prefix. The whole-pattern match now establishes THAT a form applies and over what
  extent; the token spans within it are the references.
- **Form 14 accepts closed ATX headings.** `# <old> #` is valid ATX and its entire content is
  still the token, but the anchor rejected the trailing hash run, leaving the title as Form 2
  residue. The run is decoration, not reference: only the token span is replaced.
- **The default hand-off discloses confirmed skips.** Phase 7 required reporting them; the success
  template at the bottom of `apply.md` listed only the residue count, so a normal run said "0
  actionable stragglers" without disclosing that occurrences were preserved by request.
- **The rescan cursor advances to the end of the captured token, not the end of the match.**
  Forms 3, 13, 15 and both delimiter-anchored Form 14 alternatives CONSUME a trailing delimiter
  rather than asserting it, because ripgrep's default engine rejects look-around, and that
  delimiter is often the LEADING one the next occurrence needs. On
  `{"name":"<old>","id":"<old>"}` a global rescan therefore emitted only the first declaration
  and the second survived as suppressed residue. Fixed once in the survey rather than in each
  regex; dropping the terminator is not an option, since without it the qualified-id form matches
  inside an email domain again.
- **Skip spans are remapped as edits apply.** A span recorded before Phase 5 does not survive the
  edit: `<old>` and `<new>` differ in length, so rewriting an accepted occurrence shifts every
  later occurrence on that line and the stored skip no longer subtracts, which is the
  non-terminating loop again, defeated by the bookkeeping added to close it. Each Edit now shifts the later
  stored spans on its line by the delta, and a carried snippet catches any mismatch.
- **The JSON declaration is delimiter-anchored, not whole-line-anchored.** A minified or compact
  manifest such as `{"name":"<old>","version":"1"}` is perfectly valid and still selects container
  mode by filesystem evidence, but a `^…$` anchor required the field to occupy the whole line and
  left the registration unmatched. Now uses the same `(^|[{,])` / `(,|}|$)` delimiters as the
  key-position shape; precision on this repository is unchanged. The YAML and TOML alternatives
  keep their end-of-line anchor deliberately, being line-oriented grammars for the shapes
  manifests actually use.
- **The mode-ladder lead-in no longer says "stop at the first rule that fires".** The conflict
  rule added below the list said to collect rules 2–4 in full and compare; the sentence
  introducing the list still said the opposite, so the contradiction stood in one file.
- **A confirmed skip no longer blocks completion.** The actionable count excluded the container
  mode's residue but not the matches a user declined at Phase 4, so a deliberate "skip this"
  re-entered Outcome B on every re-sweep and the only exits were rewriting a known false positive
  or aborting, the same non-terminating loop the residue rule closes, reached through the other
  door. The allowlist change above made it routine rather than rare by demoting Forms 4–12 to
  per-match prompts. Skips are now recorded by occurrence span, subtracted from the count, scoped
  to the sweep that asked, and reported on their own hand-off line: residue was never proposed, a
  skip was proposed and declined.
- **The catalog key anchors on the JSON delimiter, not the line start.** `^\s*` reached only the
  pretty-printed shape where the key sits alone on a line, never the compact
  `plugins: { "<old>": { … } }` that the form's own motivating example uses. The anchor is now
  `(^|[{,])`: a JSON key follows a line start, an opening brace, or a comma, and nothing else.
- **Container mode's Certain rule is enforced as an allowlist over forms.** It was applied only to
  the bare-token residue, leaving Forms 8 and 12, both Certain by default, on the auto-apply
  path: renaming a `context` plugin would rewrite the unrelated dotted key `context.timeout` and a
  `{a,context,b}` glob. Forms 1, 3 and 13–15 are the whole eligible set; every other form demotes
  to Ambiguous, reported per match rather than folded into the aggregate.
- **The survey rescans multiline matches as blocks.** Per-occurrence records were extracted by
  re-running each form's pattern against a single returned line, which reproduces nothing for
  Form 7 and Form 14's Setext alternative, so no record was emitted and the reference vanished
  between survey and triage, silently, on the two forms added because their references were being
  missed.
- **Form 14's declaration alternatives accept `id`, not only `name` and `title`.** The mode ladder
  already selects container mode on `<old>` appearing as the `name`/`id` field of a manifest, so a
  manifest identifying the container by `id` routed into the mode that suppresses bare-token
  residue while its `id` declaration stayed unmatched and excluded. The manifest/catalog condition
  on the declaration exemption is what keeps the widened key set safe, since `id="$1"` is ordinary
  shell assignment syntax, so outside a manifest an `id` match takes the scope rule and the
  common-word demotion.
- **Qualified-id promotion binds to the occurrence, not the line.** "A management verb somewhere
  on the line" promoted an unrelated dotless address to Certain in `/plugin install foo@acme;
  email t@t`, undoing the demotion. A verb that governs the occurrence is already Certain under
  the management-verb alternative, so the line-level check added no recall and only laundered.
  The sole promotion signal is now structural and per-occurrence: the occurrence IS a key in an
  `enabledPlugins` / `pluginConfigs` map.
- **The mode ladder collects conflicting evidence instead of taking first-match.** Renaming the
  `/test` action while an unrelated manifest declares `name = "test"` fired the manifest rule for
  container and never inspected the `/test` invocations. Container mode then suppressed exactly
  the actionable bare references and the rename falsely completed. Only the explicit override
  short-circuits; the filesystem, manifest and invocation rules are now collected in full and
  compared, and disagreement routes to the ask rather than to the earliest rule.
- **A raw `rg` fallback needs `--hidden`.** Container manifests live in dot-directories
  (`.claude-plugin/`), which bare `rg` skips, so the two alternatives above would return zero on
  exactly the files they exist to reach. The Grep tool and `git grep` need no flag; the
  cross-platform note now says so.
- **`--container` / `--identifier` are registered.** The Phase 0b ladder advertised them as the
  correction mechanism when evidence picks the wrong mode, but they appeared in no flag contract,
  and unknown flags are rejected, so the documented override could not be honored.
- **Forms 13 and 15 no longer match inside a hyphenated superstring.** Container IDs are
  kebab-case, but a word boundary counts a hyphen as a boundary, so renaming `usage` matched
  `context-usage@marketplace`, and renaming `context` matched `/plugin configure context-usage`.
  On Certain-rated forms that silently auto-rewrites a DIFFERENT plugin's identifier. Both ends
  of both forms now exclude an adjacent `-`. Verified against a marketplace where 32 plugin names
  are hyphenated.
- **Span coverage collapses COEQUAL matches, not only weaker ones.** Two alternatives of the same
  form can hit one occurrence: `/plugin install <old>@marketplace` matches both of Form 13's.
  Left uncollapsed the count doubles and Phase 5 schedules two targeted Edits, the second failing
  because the first already rewrote the token. Keep one per `<old>` span, widest first, earlier
  form on a tie.
- **Eval 9 no longer contradicts the span rule it predates.** It still required deduplication by
  `(file, line)` and dropping the bare-token duplicate for the whole line, so a correct
  span-based implementation would FAIL it while the line-based behavior that can falsely declare
  completion was rewarded. Rewritten around `(file, line, start, end)`.
- **Container-rename mode has a concrete selection ladder.** The mode was defined by what is
  being renamed, but nothing said how to determine that. Phase 1 resolves only the two strings,
  so an invocation like `/rename-references re-anchor to discipline` left the mode undetermined.
  Both defaults are costly: identifier mode on a container restores the Form 2 flood, container
  mode on an identifier suppresses genuinely actionable bare references. Resolution now runs an
  evidence ladder, explicit override, then a container-shaped directory with a manifest, then
  the manifest/catalog `name` field, then namespaced-invocation shape, and **asks** when none
  fires. Inferring from the token's shape is explicitly banned (hyphenation and word-likeness are
  uncorrelated with what the thing is), and the resolved mode plus the rule that fired are
  reported so a reader can see which applied. Resolved in Phase 1 by both audit and apply, before
  anything depends on it.
- **Every site stating a changed rule now agrees.** This skill states the same contract across
  `SKILL.md`, five `context/` files, and `evals/evals.json`, so a rule changed in one place left
  the others asserting its opposite. `SKILL.md` still gated the re-sweep on `count == 0` in two
  places (the always-loaded surface, which alone would have shipped the non-terminating loop the
  `apply.md` fix was meant to close), an eval still asserted the raw count and would have failed
  against the corrected skill, `triage.md`'s bucket criteria never learned that Forms 13–15 can
  be demoted, and `audit.md` defined Certain without the scope qualifier. All reconciled.
- **`patterns.md` "Phase 6" now requires that reconciliation.** After changing a rule, grep the
  whole skill directory for the claim just changed and fix every hit, evals included. An eval
  asserting superseded behavior is worse than a stale sentence, because it fails against the
  corrected skill and reads as a regression.
- **Deduplication keys on the occurrence SPAN, not the line.** A line can carry two independent
  references, as in `Use <old> via /plugin install <old>@marketplace`. Collapsing by `(file, line)`
  dropped the bare one, and because Phase 5 replaces a single span at a time, the survivor was
  then reclassified as residue, excluded by container mode, and the re-sweep declared completion
  with a live stale reference still in the file. A weaker match is now suppressed only when its
  span is COVERED BY a more-specific match's span.
- **Form 13's boundary uses no look-around.** The natural way to exclude a trailing dot is a
  negative lookahead, but ripgrep's default engine, the one this skill instructs, rejects
  look-around without `-P/--pcre2`, and `patterns.md`'s own cross-platform note already bans
  lookbehinds for the same class of reason. The form now CONSUMES a terminator,
  `([^\w.@-]|$)`, the same shape Forms 4 and 5 use.
- **`--include-bare-token` no longer over-promises on Orphans.** The override table said it
  applied to all sub-modes, but Orphans sweeps only Forms 1 and 3 and so has no bare-token
  residue to surface, and the flag silently returned the default result there. Scoped explicitly,
  and reported as not-applicable rather than silently ignored.
- **Both Phase 7 hand-off templates carry the residue count.** The actionable-count rule
  promised users an aggregate, but neither success template had a field for it and the default
  hand-off still said `0 stragglers`, so the fix prevented the loop while hiding the number it
  committed to. Emitted only under container-rename mode and only when non-zero.
- **Form 13's qualified-id form no longer matches email addresses.** `<old>@[\w.-]+` has no
  management verb anchoring it, so for a container named `info`/`admin`/`support` it matched
  contact addresses on a Certain-rated form, a silent auto-rewrite. A marketplace slug is
  kebab-case with no dots while an email domain carries a TLD dot, so the form now accepts
  `[\w-]` with a `(?![\w.-])` lookahead. Verified: `info@acme-tools` matches;
  `info@acmetools.com` and `info@example.co.uk` do not.

### Added

- **`rename-references` gains three container-position pattern forms (13–15), closing the gap
  that let six stale references survive three sweep passes (`#1283`).** Forms 1–12 assume the
  renamed token is a skill/mode identifier. When a CONTAINER renames, such as a plugin or a
  marketplace entry, the token also appears in positions none of them reach: as the argument to a
  management command (`/plugin install <old>@marketplace`, `/plugin configure <old>`), as a
  document title that IS the token (`# <old>`), and in possessive or appositive prose
  (`<old>'s effective configuration`, `the <old> plugin`). Form 1 cannot fire on the first
  shape because the slash anchors `plugin`, not `<old>`.

  Each new form is high-precision because the SURROUNDING SYNTAX admits only the naming sense:
  a management verb before the token, a `$`-anchored heading, the possessive clitic. That is
  what lets them stay Certain where bare-token Form 2 cannot be. Measured on the real fixture
  (the `re-anchor` → `discipline` rename, over that plugin's own tree): Form 2 matched **134**
  lines for **8** real defects; Forms 13–15 matched **9**, the 8 defects plus one frozen
  CHANGELOG-history line the existing "Frozen historical records" rule already excludes.

  Command-argument hits are called out as FUNCTIONAL breaks, not cosmetic ones: a reader
  following `/plugin install <old>@marketplace` gets `plugin-not-found`.

- **Container-rename mode (`patterns.md` Phase 0b), the rule that actually removes the prompt
  flood.** Precedence (below) resolves only lines the container forms ALSO matched: 8 of Form 2's
  134 on the measured fixture. The other 126 are ordinary verb uses no container form touches,
  and they fall through to Form 2's Certain default. The sweep now declares a MODE at Phase 0
  from what is being renamed. For a container, meaning a plugin, a marketplace entry or a package,
  the renamed thing is a proper name, so a bare-token occurrence is evidence of nothing; the residue
  is excluded from Certain **regardless of blocklist membership** and reported as one aggregate
  count, surfaced only behind an explicit widen and then as Ambiguous. Mode is a property of what
  is being renamed, which is why it works where the static blocklist cannot: it does not depend
  on anyone having listed the token in advance. Fixture result with mode + precedence: 8 Certain
  findings, 126 reported-not-proposed, 0 confirmation prompts.

- **Form 14 is scoped to container-owned documents.** "A heading that IS the token can only be
  naming it" holds for a coined or hyphenated name and FAILS for an ordinary-word one, verified
  against this repository: renaming a `testing` plugin matches `README.md:86` (`### Testing`, a
  marketplace category heading) and renaming `architecture` matches `plugins/miro/README.md:39`
  (`## Architecture`, an unrelated design section). Under precedence a false Certain there is
  worse than a plain Form 2 hit, because it discards the safer classification. A title match is
  Certain only in plausibly container-owned files, and always Ambiguous when the token is a
  common English word.

- **Container-position precedence, without which the new forms only ADD hits.** Forms 13–15 are
  strictly more specific than Form 2: every line they match, Form 2 matches too. The sweep now
  deduplicates by `(file, line)` after collecting and before triage: a container-position match
  takes the Certain path and its bare-token duplicate for that line is dropped as the same
  reference seen through a weaker lens, not a second finding. Only lines the container forms did
  NOT match fall through to Form 2's blocklist rule. The audit report carries the superseded
  count so the suppression is visible rather than inferred. This is what makes position an actual
  remedy for the verb collision instead of an additional lens over an unchanged prompt flood.

### Changed

- **`triage.md` records the collision class the English-verb blocklist cannot serve.** The
  blocklist holds tokens that are English verbs in general; it cannot cover a token that is a
  verb *in the consuming codebase*. Both branches fail there: omitted, every bare-token hit is
  rated Certain and the sweep proposes rewriting the verb uses; added, every hit lands ambiguous
  and the per-match confirmation rule turns a handful of defects into hundreds of prompts.
  Extending the blocklist swaps one unusable bucket for another; the remedy is position. The
  section routes to Forms 13–15 and carries the measured figures.
- **`patterns.md` Phase 6 now requires validating a new form on BOTH axes.** Recall alone is not
  evidence. Form 2 already has perfect recall on every form in the library and is still
  unusable when the token is a verb. A candidate is measured against the commit that FIXED the
  missed references (its removed lines are the defect set) for recall, and against the whole
  pre-fix tree for precision, reporting its hit count beside Form 2's on that same tree.
- **`audit.md`'s pattern-form breakdown** lists Forms 13–15 and the superseded-hit count, and its
  Survey phase applies the precedence dedup before triage runs.
- **Form 14 accepts single-quoted YAML** (`name: '<old>'`) alongside bare and double-quoted
  values, with the quotes required to PAIR, because a naive `["']?` would match the invalid `"<old>'`.
- **Form 15 allows the token to be inline code** before the possessive clitic, which in markdown
  is the common case rather than the exception: the literal `<old>'s` sequence never appears when
  the token is a code span, so without this the form missed its own motivating example.

## [0.8.7]

### Fixed

- `audit-derivability` fork-mechanism disambiguation now reads in one voice: the Hard Rules bullet
  adopts the "is the opposite" phrasing already used by the spot-test bullet, `context/rubric.md`,
  and `evals/evals.json`, replacing its divergent "is unrelated". The Gotchas self-grade bullet,
  previously the one bare "non-fork subagent" site, now names the Agent tool's `fork` subagent type
  as the forbidden mechanism, matching what `evals/evals.json` already grades on, without
  repeating the full `context: fork` explanation.

## [0.8.6]

### Fixed

- `audit-derivability` Hard Rules "never by a fork" now names the Agent tool's `fork` subagent
  type inline and distinguishes it from a skill's own `context: fork` frontmatter (which starts
  blank), matching the disambiguation already in the spot-test bullet, so the Hard Rules section is
  now self-contained for a reader landing there first.

## [0.8.5]

### Fixed

- `audit-derivability` spot-test wording no longer inverts the fork mechanism: the contamination
  risk is attributed to the Agent tool's `fork` subagent type (which inherits the invoking
  conversation), not to a skill's own `context: fork` frontmatter (which starts blank with no
  conversation access). Corrected across SKILL.md, `context/rubric.md`, and `evals/evals.json`;
  the fresh-context non-fork recommendation is unchanged.

## [0.8.4]

### Changed

- Fresh-eyes delegation sites now prefer a cross-vendor advisor when one is installed
  (e.g. the OpenAI Codex plugin, invoked per its own docs), with the fresh-context same-vendor
  subagent as the stated fallback, presence-gated per the seam-phrasing convention.

## [0.8.3]

### Changed

- Skills with `!` dynamic-context injections now declare `shell: bash` explicitly, per
  the pinned precompute convention. Bash-only pipelines must not fall through to a
  PowerShell host.

## [0.8.2] - 2026-07-21

### Fixed

- **`audit-noise`'s convention-roots scan no longer truncates a quoted
  `memory_dir`/`contract_dir` at an interior `#`, collapses interior
  whitespace, or leaves quotes unstripped.** The hand-rolled
  `${val%%#*}` + `${val//[[:space:]]/}` + ad hoc quote-peel in
  `scripts/lib/noise-shapes.sh`'s `audit_noise_convention_roots_pattern` is
  gone; resolution now routes through the shared `parse-concern-value.sh`
  helper (materialized from `lib/parse-concern-value.sh`), which resolves
  surrounding quotes and a comment-aware strip in the correct order and
  never mangles interior whitespace. Held behavior: trailing-slash
  normalization, and the `.`/`.work`/`docs/topics` default-root exclusions.

## [0.8.1] - 2026-07-21

### Added

- **`audit-noise` gates its five in-page NOISE shapes behind a whole-page
  existence pre-check** (#505). Before line-level classification, the skill
  now asks whether a reader with repository search could derive the page's
  content from the code itself; a FAIL is a deletion candidate (recommend
  relocate-then-delete, never auto-delete) and skips the in-page tier table.
  Decisions, domain language, thin navigation, and policy/wiring pages always
  pass admission. Reuses `/docs-hygiene:audit-derivability`'s rubric by
  reference for contested calls (optional namespaced skill invocation,
  degrading to the admission question standalone when unavailable). Ships as
  a portable-baseline default; a consuming repo's own declared
  documentation-existence convention overrides it via
  `/re-anchor:follow-our-standards`'s resolution ladder. Read-only, matching
  the skill's existing contract.

## [0.8.0] - 2026-07-20

### Added

- `/docs-hygiene:audit-derivability`, a read-only, document-level worth
  classifier. It asks whether a whole documentation file earns its existence:
  could a fresh agent re-derive the document's conclusions by natively exploring
  the code, config, metadata, and structure? Verdicts weigh four factors
  together (derivability, re-derivation cost, drift risk, fact ownership) and
  never derivability alone: `delete`, `convert-to-pointer`,
  `keep-as-derivation-cache` (which demotes when it carries no drift-control
  condition), or `keep-owns-facts` (rationale, decisions, constraints, and
  external facts are non-derivable). Audience-aware (agent-facing surfaces get
  the full axe; human-facing docs clear a higher bar), and a deletion other
  files depend on, or one that is contested, is confirmed by a fresh-context,
  non-fork spot-test that has not seen the document. Distinct axis from the siblings, which trim
  *inside* a document worth keeping.

## [0.7.1] - 2026-07-20

### Changed

- Documentation-only: the License section now states the plugin's own MIT
  license inline and no longer points at a `LICENSE` file at the repository
  root, which an installed consumer running from the isolated plugin cache
  cannot reach. No behavior change.

## [0.7.0] - 2026-07-18

Changed:

- `/docs-hygiene:compress`: `markdownlint-cli2` absence is now classified
  required-for-correctness, so the skill stops at the entry point with an install
  remediation instead of treating a missing ship gate like a lint failure
  (prerequisite-visibility wave).
- README gains a Requirements section declaring the runtime (Bash/git/jq
  ambient, Git Bash on native Windows), the compress-only `markdownlint-cli2`
  requirement with its absence behavior, and the optional `caveman` backend.

## [0.6.0] - 2026-07-17

Changed:

- Renamed the `declutter` skill → `audit-noise` (breaking). Update any
  `/docs-hygiene:declutter` invocations to `/docs-hygiene:audit-noise`; the
  plugin ID (`docs-hygiene`) is unchanged, only the skill's leaf name moved.
  The skill is a read-only classifier, per the marketplace naming grammar where
  `audit` = read-only report, and "declutter" remains a description trigger
  word. The detect-script env vars moved with it:
  `DECLUTTER_REPO_ROOT` → `AUDIT_NOISE_REPO_ROOT`.

## [0.5.0] - 2026-07-15

Changed:

- Renamed the `encapsulation-audit` skill → `audit-encapsulation`. Update any
  `/docs-hygiene:encapsulation-audit` invocations to `/docs-hygiene:audit-encapsulation`; the plugin ID
  (`docs-hygiene`) is unchanged, only the skill's leaf name moved.

## [0.4.0] - 2026-07-15

Added:

- Self-contained, bundled eval fixtures: compress's `audit-classification-table`
  case (`evals/fixtures/audit-fixture-dir/`) and declutter's
  `opt-out-and-section-exemptions-respected` case
  (`evals/fixtures/legit-optouts.md`), both previously unfalsifiable prose
  prompts referencing nonexistent files.
- The "add an eval case" clause, re-added to the two Gotchas/Recheck-trigger
  bullets in rename-references/SKILL.md.

## [0.3.0] - 2026-07-14

Adopt the marketplace topic-docs convention
(`docs/conventions/topic-docs/`, contract v1.0.0) in the declutter
ghost-ref detector:

- Concrete `docs/topics/<slug>/` contract-slice paths are ghost-ref
  candidates alongside `.work/<slug>/` memory slices, because contract slices
  are pruned before merge, so a durable doc citing one breaks.
- Any `.claude/notes/` citation is a ghost-ref candidate, placeholder
  form included, because the location is retired under the convention.
- The exemption widens from the bare `.work/<slug>` / `.work/<sub-slug>`
  / `.work/<TS>` tokens to the convention's citable surfaces:
  angle-bracket slot variables under `.work/` and `docs/topics/`, the
  reserved concern-scoped roots `.work/handoffs/` and `.work/reviews/`,
  and the tracked concern file `.claude/topic-docs.yaml`.
- Exemptions apply per matched path, not per line: the detector scans
  each candidate path individually, so a convention token (placeholder,
  bare concern root, concern file) no longer masks a concrete ghost ref
  sharing its line.
- The concern-root exemption narrows to the bare roots: `.work/handoffs/`
  and `.work/reviews/` are exempt only with nothing concrete after them
  (or an angle-bracket placeholder child). A concrete child such as
  `.work/reviews/pr-123-auth/20260101T000000Z-self.md` flags.
- Candidate slugs accept a digit-leading first character, matching the
  convention's `[a-z0-9-]` slug spec and its recommended date-suffixed
  slugs (`docs/topics/2026-migration/PLAN.md` flags).
- The `.claude/topic-docs.yaml` exemption clause is removed: the concern
  file matches no ghost-ref pattern, so under the per-path model it
  passes naturally instead of exempting whole lines.
- The ghost-ref block short-circuits: a literal prefilter on `.work/`,
  `docs/topics/`, and `.claude/notes/` gates the scan, which stops at
  the first flagged path.
