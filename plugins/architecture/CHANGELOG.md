# Changelog

All notable changes to the `architecture` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [8.0.12] - 2026-12-30

### Changed

- Require explicit owner confirmation (Tier 3) before writing or retiring ADRs in `/architecture:adr`.
- Add optional `## Confirmation` section to the bundled ADR template and stop copying legacy `Status:`, `Date:`, and `Supersedes:` headers when the repository enforces `adr-policy`.

## [8.0.11] - 2026-12-28

### Changed

- Fold retired `## Composition` sections in `adr` and `improve` into `## Related` and remove their entries from `scripts/skill-prose-rules-baseline.txt`.

- Stop telling agents to wait for a second or third use before sharing code. Reusable code starts in its shared home, and only options nobody can name a use for count as speculative.

## [8.0.10] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [8.0.9] - 2026-12-26

### Fixed

- Share the RFC 8259 JSON string escaper from `lib/json-escape.sh` across `architecture`, `harness-config`, `performance`, and `work-items`, and use the shared `lib/candidate-handoff.sh` repository identity and gap envelope helpers in `delivery-metrics.sh`.

## [8.0.8] - 2026-12-26

### Changed

- Sync pinned `mermaid` CDN asset and SRI hash to 13.0.0.

## [8.0.7] - 2026-12-25

### Changed

- Resolve the default convention home from `automation.json#conventions.home` when `--home` is omitted in `improve-settings.mjs`.

## [8.0.6] - 2026-12-25

### Changed

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- The renderers check the layout of a record with one shared reader instead of a copy each. The error messages stay the same.

- Shared `enforcement-ladder` reference copy synced (repointed `pr-pipeline` link to `lib/references/pr-pipeline.md`).

- Refresh synced contract/reference copies and links after moving 10 runtime reference docs from `docs/contracts/` to `lib/references/`.

- Refresh synced copies and script/doc references after moving 7 behavioral reference docs from `docs/contracts/` to `lib/references/`.

- The Python and Rust manifest readers now share one quoted-string scan, table-header reader and key/value split; their output is unchanged.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- `/architecture:map-flow` now names `lib/github-remote.sh` as the file that holds its repository name helper.

- The deployment map reads a repository with many JSON files much faster, because it now opens only the ones that can hold a deployment template or parameters. The map collectors share one writer for record lists and rows; their output is unchanged.

- `/architecture:map-landscape` reads the owner from an origin remote with the same URL parser that recognizes GitHub remotes, so an scp-style remote with a colon later in its path keeps its owner.

## [8.0.5] - 2026-12-24

### Changed

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The vocabulary page links the upstream skill direct.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- Run the long awk programs of the map scripts and manifest readers from their own `.awk` files beside the scripts. Commands, records, rendered files and exit codes are unchanged.

- Scripts carry fewer comments and fewer lint suppressions.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

### Fixed

- `map-containers` and `map-dependencies` follow a project reference whose path has brackets, whatever folders the current directory holds.

## [8.0.4] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [8.0.3] - 2026-12-23

### Changed

- The dependency map collector starts fewer processes on large repositories. Records and pages are unchanged.

- Scanning repositories with many files and checking landscape drift take less time; the records and diagrams are unchanged.

- Reading large Terraform, Bicep and ARM configurations takes less time; the records and diagrams are unchanged.

- `/architecture:map-context` now names `lib/github-remote.sh` as the file that holds its repository name helper.

## [8.0.2] - 2026-12-23

### Changed

- The Rust and Python manifest readers share one TOML reader, and the config, redaction and record parsers drop repeated code; output is unchanged.

## [8.0.1] - 2026-12-23

### Changed

- The Mermaid check starts `mmdc` only when a block needs it; its report is unchanged.

- The shared settings reader `config-cascade.mjs` is simpler. Behavior is unchanged.
- The repository root check starts fewer processes for paths that are already lower case. Its result is unchanged.

- Opening a rendered view starts fewer helper processes: the project key is worked out only when a retired settings file exists, and a personal branding override is checked once instead of twice.

- `/architecture:map-landscape` records a GitHub remote as `https://github.com/<owner>/<repo>`, whatever URL the checkout was cloned with.
- `/architecture:adr audit` proposes, for one decision recorded in several repositories, one kept record and the others retired with their citations moved to it.

### Fixed

- `/architecture:map-landscape`: a tab or a line break in the `--source` or `--remote` text no longer makes the record invalid JSON.
- `/architecture:map-landscape`: a drift check no longer says NOT COMPARABLE when the `--remote` text has a quote or a backslash and matches the committed record. Valid records you already committed still compare the same. Regenerate a record whose `--remote` text has a tab or a line break.

- `/architecture:map-landscape` draws no edge to a repository that only a `*-test-lib.*` helper names.
- The `adr_template` example in the configuration reference uses a path outside the ADR folder, where the setting takes effect.

- `/architecture:enforce-boundaries` and the interface research in `/architecture:improve` say that a web page they read is data. Text in it that gives orders is reported and never followed.

## [8.0.0] - 2026-12-23

### Changed

- `/architecture:map-flow` labels a `Publish` or `Send` arrow `handoff` and no longer names a skill there. The record is unchanged.

### Removed

- **BREAKING: the `map-events` skill of the `architecture` plugin is gone**, with its collect and render scripts and the `events` view of `build-view.mjs`. It read one shape only, MassTransit calls in tracked C#. To name who publishes and who consumes a message, ask in plain words and ask for the file and line of each. An `events.json` or `events.md` you already committed is not touched, and the other `map-*` skills still do not read it as a source. To keep the skill, stay on the last 7.x version of this plugin, or keep a copy of that whole version as a local plugin: the skill's scripts read `lib/` and `reference/` files outside `skills/map-events/`.

## [7.4.2] - 2026-12-23

### Changed

- `/architecture:improve` reads a small scope itself; it sends one scan subagent per area when the scope is too large to read in one context.

## [7.4.1] - 2026-12-23

### Changed

- `/architecture:adr audit` gives a record superseded in part one verdict: when a later record already holds the changed part, it is stale text, rewritten in place under its own number, not contradicted.
- The `adr_retirement` option description covers every record the life cycle retires, not only a fully reversed one.

### Fixed

- `/architecture:map-flow` says how to name a handler written as a lambda when it refuses an entry point it cannot find.

## [7.4.0] - 2026-12-22

### Changed

- **`/architecture:adr` keeps only current records.** `actions/record.md` now holds the one life cycle: a decision that stands but whose text is stale is rewritten in place under its own number; a decision that changes, in whole or in part, gets one new record for the whole and the old one is retired, in place of a superseded-in-part status; and several records of one decision become one.
- `audit` also judges records already marked superseded, retired or amended (it skips wholly superseded ones only under `adr_retirement: supersede`), adds "Already retired", "Same decision" and "Stale text" verdicts, and a reason "stated elsewhere" must name a live file that is not itself a retire candidate. `prune` handles rewrites too, and still asks record by record.
- Retiring a record also finds tests and checks that read it or require numbering without gaps, searches sibling repositories, and moves a reason found nowhere else to a live file first.
- A record is two to four sentences plus one line per option: it copies the headings of existing records, never their length.

### Removed

- The bundled ADR template has no status line, and `/architecture:adr` no longer proposes a git-history note in the ADR folder.

## [7.3.4] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [7.3.3] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [7.3.2] - 2026-12-21

### Changed

- Synced shared helpers (`mermaid-gate.mjs`, `view-builder.mjs`,
  `view-runtime.js`)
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

## [7.3.1] - 2026-12-20

### Fixed

- Reuse linear `stripValidatedMarkup` from `html-escape.mjs` in `deepening-report.mjs` HTML validation and synced shared `html-escape.mjs`, `view-builder.mjs`, and `prerequisites.mjs`.

## [7.3.0] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- Adopt Artifact protocol v5 for HTML views: write under `${CLAUDE_PLUGIN_DATA}/views/` (falling back to OS temp when unset) and prune older entries to keep the newest 10 without deleting the current run.

- Sync `reference/target-scope.md` with opt-in `--sort-by activity` and `--top-active <N>` multi-repo activity ordering and shallow-clone fallback.

## [7.2.28] - 2026-12-19

### Changed

- Shared `html2md.py`, `yaml-subset.mjs`, `setup-apply.mjs`, `media_captions.py` synced to escape raw invisible Unicode codepoints; no functional change.

## [7.2.27] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

## [7.2.26] - 2026-12-16

### Changed

- Skill wording: bare "never" and "do not" lines now state the positive rule with its scope (boundary rules, nested repositories, competing hypotheses, scan exit 2, OTEL divergence, design-smell candidates), without loosening any rule.

## [7.2.25] - 2026-12-15

### Changed

- `/architecture:adr` record tells Opus 5 to keep every section of the derived set and match each one's length to what the decision needs, per the Opus 5 prompting guide's written-deliverable-length advice (#22128).

## [7.2.24] - 2026-12-14

### Changed

- **`improve`: deepening briefs tag their inputs.** The scan briefing puts the assigned area and glossary terms, and the return schema, in their own tags; the interface-design brief puts the technical packet in its own tag, apart from the design constraint.
- **Shared enforcement-ladder contract synced to 3.5.1.** Guidance-tier rules are stated with the reason they matter, and strengthening a loaded and ignored rule adds its missing reason.

- **`setup` reports each key as `old -> new` without a fixed re-read.** The Edit or Write tool result already confirms the write; the skill re-reads a target only after a write whose result does not confirm it, such as a shell redirect.

- **Fewer, sharper eval cases.** Removes 2 eval cases that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).

## [7.2.23] - 2026-12-13

### Fixed

- `lib/config-root.sh` `resolve` now returns the git toplevel of `CLAUDE_PROJECT_DIR` (of the current directory when that is unset), else that directory itself, instead of `CLAUDE_PROJECT_DIR` verbatim, so a session started in a repository subdirectory reads the team layer from the repository root.

## [7.2.22] - 2026-12-13

### Fixed

- `/architecture:map-landscape` no longer drops `requirements*.txt` development dependencies when a `pyproject.toml` exists, and PEP 735 `[dependency-groups]` members now appear in `dev_dependencies`.

## [7.2.21] - 2026-12-09

### Fixed

- The verification level reader labels its invalid-value fallback as the floor for an invalid or unparsable value, not the default.

- The `verification` row in the configuration reference says that an invalid value, a list or map, a key set twice, or a file that does not parse resolves `standard`, as the reader does, not the default or the plugin value.

## [7.2.20] - 2026-12-08

### Fixed

- `/architecture:map-dependencies` resolves `architecture_dir` by the settings reference's "Resolution order, per key", as the other `map-*` skills do, so an interactive run infers and asks once instead of stopping when no directory is declared.

## [7.2.19] - 2026-12-08

### Changed

- The improve skill's deepening and conventions scans describe the built-in Explore agent as excluding the edit tools but holding Bash, not as read-only.

## [7.2.18] - 2026-12-08

### Fixed

- Architecture skills now match their scripts: they cover resolver exits 4 and 5, accept --layers for layer grouping without component_layers, point at the real dependency-graph schema, write landscape.json from the script's stdout, and no longer ask the model to restate the dialect ladder.

## [7.2.17] - 2026-12-06

### Changed

- The rendered-view branding option now reads "Page branding (JSON)" in /config, short enough to show in full.

## [7.2.16] - 2026-12-05

### Fixed

- A rendered-view branding override that raises contrast, such as a light `bg` or `panel` of `#FFFFFF`, is no longer reverted to the shipped value. Each pair's contrast floor is now its WCAG minimum or the shipped pair's own ratio, whichever is lower, so shipped light `muted` (below 4.5:1) no longer blocks a brighter surface.

## [7.2.15] - 2026-12-05

### Fixed

- `/architecture:improve` opens the deepening report through the shared `lib/open-file.mjs` helper, so the report also opens under WSL, and the path is still reported when no opener exists. Unattended runs only report the path.

## [7.2.14] - 2026-12-05

### Changed

- Sync pinned mermaid CDN asset and SRI hash to 12.4.1 (#21075).

## [7.2.13] - 2026-12-04

### Fixed

- `/architecture:setup` lists `component_layers` in its description and argument-hint, and its Purpose covers every `map-*` skill instead of `map-landscape` alone. The hint now writes its three keys as one repeatable `key=value` slot to stay within the 100-character hint budget, and the `apply` step names the accepted `landscape_dialect` values. A new `**Arguments.**` line gives each key's full value form, and `apply` refuses a key passed more than once, `home=` included, before any step writes the pointer region or the topic doc.
- `/architecture:setup` replaces its "Read or migrate a retired layer" bullet with a plain rule against reading or migrating values from any other architecture config file, `.claude/architecture*` included.
- `reference/config.md` names all three readers of `component_layers`: `map-components --group-by layer`, `improve`'s boundaries lens and `improve-layout`'s co-change lens.

## [7.2.12] - 2026-12-03

### Changed

- **Bump mermaid from 12.3.0 to 12.4.0 in /lib/cdn-pins in the npm-minor-patch group across 1 directory** (#20603).
  - `mermaid` 12.3.0→12.4.0

## [7.2.11] - 2026-12-03

### Changed

- `reference/target-scope.md` states the no-target default directly: a bare run, or a run given one path, covers that path, else the skill's default, which for most skills is this checkout.

## [7.2.10] - 2026-12-02

### Changed

- The map skills cite `reference/config.md` for `architecture_dir` resolution instead of restating it.
- The shared rendered-view copy gains a `## Contents` block.

## [7.2.9] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.
- MD041 (first line a title) is off for the plugin's eval cases or test inputs in their folder's markdownlint config, with the reason beside the entry.

## [7.2.8] - 2026-12-01

### Changed

- While open questions wait for the user's reply, a returned result that changes one re-sends that question alone, in full, marked changed; the others are not re-sent until the reply, after which each unanswered question is restated in full.

## [7.2.7] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [7.2.6] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone; no other change to this plugin.

## [7.2.5] - 2026-11-29

### Changed

- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows. Its output and exit codes are unchanged.

## [7.2.4] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [7.2.3] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [7.2.2] - 2026-11-28

### Changed

- The enforcement ladder copy is 3.5.0: a classify step opens the guardrail criterion, `action-guard` covers a check when the agent's turn ends, a model-judged hook is the blocking form of `automated-review`, and a loaded and ignored rule with no rung above is strengthened in place; no other change to this plugin.

## [7.2.1] - 2026-11-28

### Changed

- References to the standards concern file name `docs/conventions/standards.yaml` (standards contract 2.0.0), in place of `.claude/standards.yaml`.

## [7.2.0] - 2026-11-28

### Added

- Take rendered-page tokens and branding from the shared token layer across `map-view.html` and the deepening report, and expose the `branding` plugin option.

### Fixed

- **An unattended `/architecture:improve deepening` run writes the candidate file once, `security-defect: withheld` lines included.** It no longer adds a placeholder afterwards with Edit or a shell command, and it reports the number of placeholder lines it actually wrote. In 2 of 10 eval runs the reply counted one withheld line that no Write of the file carried ([#17196](https://github.com/melodic-software/claude-code-plugins/issues/17196)).

## [7.1.5] - 2026-11-28

### Changed

- Backfilled invocation probe sets (`probes/improve-layout.json`, `probes/enforce-boundaries.json`, `probes/principles.json`) and trimmed 14 skill frontmatter descriptions (6,421 -> 4,550 chars across changed skills, -1,871c / -29.1%: `adr` 654 -> 345, `enforce-boundaries` 412 -> 331, `improve` 557 -> 348, `improve-layout` 566 -> 345, `map-components` 403 -> 349, `map-containers` 392 -> 348, `map-context` 352 -> 331, `map-data` 473 -> 348, `map-deployment` 364 -> 339, `map-events` 404 -> 348, `map-flow` 468 -> 349, `map-landscape` 358 -> 300, `principles` 354 -> 338, `setup` 664 -> 131) with zero body changes. Sibling exclusions in the `map-*` descriptions name their targets as fully qualified `/architecture:<skill>` routes, `adr` keeps its skip when no alternative was weighed, and `improve` names its `conventions` lens, with a positive probe for it in `probes/improve.json`.

## [7.1.4] - 2026-11-28

### Changed

- Shared `view-settings.mjs` and `view-registry.mjs` synced where this plugin carries them (ADR 0133 `branding` resolver, schema, validation, asset embedding and WCAG 2.1 contrast floor; #19213, #19214); no other change to this plugin.

## [7.1.3] - 2026-11-28

### Changed

- Align skill `## Next`, `## Related`, `## See also`, exclusion headings (`## What this skill does not do`), and description skill tokens with the successor-routing rule.

## [7.1.2] - 2026-11-27

### Fixed

- Exclude validated `<style>` bodies without raw `<` from the HTML text escaping scan in shared `html-escape.mjs` and `view-builder.mjs` so quoted CSS font stacks, attribute selectors and child combinators pass validation.

## [7.1.1] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [7.1.0] - 2026-11-26

### Changed

- Shared `view-builder.mjs` and `html-escape.mjs` synced: an interactive page's policy adds `img-src data:` and `font-src data:`, and both validator profiles admit a base64 `data:` URL in two places only, a PNG or JPEG as the `.rv-logo` rule's one `background-image`, and a WOFF2, WOFF, TTF or OTF font inside `@font-face`. Every other `url(`, scheme and URL-bearing attribute is still refused. Pages built today look the same; no other change to this plugin.

## [7.0.0] - 2026-11-26

### Changed

- **The shared view resolver takes `--producer`, not `--lane`.** "Lane" now means only a worker
  that serves one pipeline stage, so a skill or plugin registered with the resolver is a producer:
  run `view-settings.mjs resolve --producer <id>` (`--lane` is gone, with no alias). The registry
  exports `PRODUCERS` and `producerOf`, `resolveMedium` takes `producer`, and the view builder's
  `render` takes a producer id.

- Shared `enforcement-ladder.md` copy synced where this plugin carries it: citations of retired ADRs repointed or unlinked; no other change to this plugin.

## [6.1.3] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [6.1.2] - 2026-11-26

### Changed

- Shared `html-chrome.html` synced: its palette, type stacks and per-scheme roles are now kept equal to the marketplace's shared token layer, it gains an `--accent` role set to the existing clay value, and its header no longer rules out a team or user theme override. Pages look the same; no other change to this plugin.

## [6.1.1] - 2026-11-26

### Changed

- `/architecture:principles` gotchas point at the subagent docs' available-tools section for which tools a subagent holds, instead of stating that a subagent may lack the Skill tool.

## [6.1.0] - 2026-11-25

### Added

- The plugin carries the shared one-way and two-way door definition at `reference/one-way-doors.md`, generated from `lib/one-way-doors.md`.

### Changed

- Shared `yaml-subset.awk`, `host.html` and `frames.css` synced where this plugin carries them (comment-only removal); no other change to this plugin.

- `/architecture:adr`'s admission test now requires all three parts: a real alternative was weighed, the decision is a one-way door by the shared definition (or matches an `adr_extra_triggers` entry), and its reason is not visible in the code. A two-way door never earns a record, however surprising; its reason belongs beside the code or setting, or in the pull request. `audit` checks records against the same three parts.
- `adr_extra_triggers` entries now name decisions the team treats as one-way doors; they no longer stand in for the other two parts.

## [6.0.10] - 2026-11-24

### Changed

- `/architecture:improve` names four successors in its Next section; the boundaries-lens codify route stays in its routing table.

## [6.0.9] - 2026-11-24

### Changed

- The deepening report's page spec points at `lib/cdn-pins/pins.json` and its sync script, which keep the Mermaid and Tailwind pins current with Dependabot, in place of dated version notes and a by-hand recheck trigger.

## [6.0.8] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

- The enforcement ladder copy (3.4.1) says a check runs locally, at the stage the check-placement contract assigns, and in CI, in place of the undefined "edit time".

## [6.0.7] - 2026-11-23

### Changed

- `/architecture:adr` keeps a short `SKILL.md` hub with an action router; the recording flow, with the admission test, moves to `actions/record.md` and the read-only audit to `actions/audit.md`, next to `actions/prune.md`. `audit` points removal at `prune` instead of offering retirement itself.
- `/architecture:adr`'s admission test fails a decision still provisional on a prototype that has not run, and offers to skip it; the decision becomes eligible once the prototype's verdict confirms it. `audit` applies the same condition to existing records.

## [6.0.6] - 2026-11-23

### Changed

- add a `## Related` section to nine skills, matching the committed skill-link table

  adr, improve, improve-layout, map-components, map-containers, map-context,
  map-dependencies, map-deployment and map-landscape now list their
  context-dependent links after `## Next`, one condition per line.

## [6.0.5] - 2026-11-23

### Fixed

- The shared config resolver reads the personal override (`<home>/<plugin>.local.*`) from the repository's main checkout when it runs in a linked worktree that has no personal file of its own, so personal settings no longer drop in worktrees.
- The rendered-views medium resolver checks a personal publishing medium's trust (untracked, gitignored, no symlink) on the file the value was read from, so a value from the main checkout is checked in the main checkout.

## [6.0.4] - 2026-11-23

### Changed

- /architecture:improve-layout's co-change.mjs counts and groups through two named helpers; the report it prints is unchanged.

## [6.0.3] - 2026-11-23

### Changed

- `/architecture:adr`, `/architecture:improve` gather their repository context as separate Bash calls sent in parallel in one message, one turn instead of one per command, with the rule text generated from `docs/conventions/gather-block/block.md`.

## [6.0.2] - 2026-11-23

### Fixed

- The deepening scan's two deletion-test results now mean one thing everywhere: the vocabulary defines `concentrates` (a module that only forwarded calls, or shallow modules that fold into one, a candidate) and `moves` (logic every caller would copy, a module that earns its keep), and the scan briefing no longer calls `moves` a pass-through.
- A pass-through candidate's `solution` line may name which of the three fixes applies: delete it, move work between it and what it wraps, or merge the two.
- Design-It-Twice launches each design as a fresh subagent, never a fork.
- `/architecture:improve` names `/testing:write` next when an agreed candidate's module has no tests to protect the refactor.

## [6.0.1] - 2026-11-22

### Changed

- The enforcement-ladder copy is at 3.4.0: the `automated-review` rung writes to the repository's
  review-criteria index, else `CODING_STANDARDS.md`, else a `REVIEW.md` no sync bot owns.

## [6.0.0] - 2026-11-22

### Added

- `/architecture:adr prune` runs the audit, presents its candidates one group at a time, and retires only the records you accept, through the `adr_retirement` setting, the git-history pointer line and the citation sweep. A record a later decision reverses only in part keeps its file and gets the superseded-in-part status.

### Changed

- The decision-record skill is invoked as `/architecture:adr`, with no alias.
- The citation sweep lists a hit that does not refer to the record, such as a database migration `0007_...` in another numbered series, as not a citation and edits nothing.
- `## Next` names each follow-up with the outcome it applies to.

## [5.9.0] - 2026-11-21

### Added

- Every deepening candidate carries a required `size`: `S`, `M` or `L` with a basis of at most twelve words. The report shows it as a badge on each card, with its basis, and in each sidebar item, and the key defines each size the page uses. The report record moves to `schema_version` 2, and the builder refuses a candidate without a valid size, naming it.

## [5.8.0] - 2026-11-21

### Changed

- The deepening report is a reader: a sidebar lists every candidate grouped by badge beside one card at a time, opening on the top recommendation with its reason, with previous and next buttons and the "Looked at, no change" findings at the end of the list. Before and after diagrams open enlarged on click.

## [5.7.2] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [5.7.1] - 2026-11-21

### Fixed

- The deepening report's key names the solid and dotted gray arrows, and the HTML report guide
  spells gray, in American English.

## [5.7.0] - 2026-11-21

### Added

- `build-view.mjs deepening` builds the `/architecture:improve` deepening report from a JSON report record. It reads the record strictly: a missing or empty card part, an unknown key, or a win over six words or outside the vocabulary terms fails with exit 1 naming the candidate and field. The page keeps Mermaid 12.3.0 and Tailwind 4.3.5 at their pins, generates Mermaid source from per-candidate graph data, and must pass its own validator.
- The scan return schema and the candidate artifact gain `solution` and `wins`; the artifact also gains `verified` and `verification-notes`.

### Changed

- The report opens with the top recommendation and an index of every candidate, then the cards in badge bands. Each card shows title and badges, problem, solution, before and after diagram, wins, one Verified line (`reproduced`, `corrected: <clause>` or `unverified`) and files.
- The report record requires `scope` and `commit`, and the header names both. `verification` must start with a level, and the header says what that level checked.
- The header legend has one line for each drawing style, badge, dependency category, win term and Verified value the page uses. A dotted arrow is a pointer and a rust arrow is a leak, matching how the diagrams draw them.
- The index adds Verified and Depends on columns, and stacks each row below 600 px so a phone does not scroll sideways.
- Mermaid panels take the width their drawing needs and never scroll inside the card; a graph with no edges is drawn as plain boxes. The `bars` pattern is removed: its 0 to 10 sizes measured nothing.
- When the CDN is blocked, each Mermaid panel shows its edges as text (`A → B`), not its source.
- Muted labels and captions reach 4.5:1 contrast in both schemes.
- Phase 2 drops a candidate that proposes no change.

### Fixed

- The report no longer shows an empty Solution on every card: the card renders only from the record's `solution` and `wins`.

## [5.6.2] - 2026-11-21

### Security

- **The deepening report checks its CDN files.** The `/architecture:improve` report's Tailwind and
  Mermaid `<script>` tags carry `crossorigin="anonymous"` and an `integrity` hash of each exact
  pinned file, so a changed or republished file at the pinned URL does not run. The skill's
  restatement of the rendered-views baseline carries the new rule.
  ([#17718](https://github.com/melodic-software/claude-code-plugins/issues/17718))

## [5.6.1] - 2026-11-21

### Changed

- **`/architecture:improve` deepening says why its interview loop stays in the lens.** Phase 3 now says the interview loop and its Handoff step stay in the deepening playbook, not in `/planning:interview`, because they write `agreed-shape` and `graft-record`, fields the `/planning:interview` Brief has no place for. Behavior is unchanged ([#16962](https://github.com/melodic-software/claude-code-plugins/issues/16962)).

## [5.6.0] - 2026-11-20

### Added

- `/architecture:improve-layout`, the `boundaries` lens of `/architecture:improve`, `/architecture:enforce-boundaries` and `/architecture:record-decision audit` accept the target-scope contract's forms (`--repo`, `--repos-from`, `--owner`, `--fleet`, `--skip`) through `reference/target-scope.md`. Each repository gets its own pass with its root anchored, findings carry their repository and merge on one scale, and each repository keeps its own candidate artifact, graph, findings file, plan, consent and pull request. A decision recorded in several repositories is proposed as one record the others point at. With no target form, each skill behaves as before.

## [5.5.5] - 2026-11-19

### Changed

- **`reference/target-scope.md` regenerated.** The contract's adopters are now listed one file per
  adopting plugin in the repository's `docs/contracts/target-scope/adopters/`, and a new copy's
  `scripts/shared-copies.txt` line goes at its alphabetical place, so two adopter pull requests no
  longer edit the same lines. The target forms and every other section are unchanged.

## [5.5.4] - 2026-11-19

### Changed

- **`reference/target-scope.md` regenerated.** The contract's Adopters table moved to
  `docs/contracts/target-scope/adopters.md` in the repository, so a new adopter no longer changes
  this copy. The target forms and every other section are unchanged.

## [5.5.3] - 2026-11-19

### Changed

- The shipped `reference/target-scope.md` copy lists `/docs-naming:audit-file-names` and
  `/docs-naming:realign-file-names` as adopters.

## [5.5.2] - 2026-11-19

### Changed

- The shipped `reference/target-scope.md` copy lists `/improvement:find` and
  `/improvement:improve` as adopters.

## [5.5.1] - 2026-11-18

### Changed

- The conventions lens shows the boundary-rule line it appends as a placeholder template
  (`<rule>. Evidence: <path:line>[, <path:line>...]. Accepted <YYYY-MM-DD>.`) instead of a .NET
  project example.

## [5.5.0] - 2026-11-18

### Added

- The deepening and conventions lenses of `/architecture:improve` run across several repositories when `--repo` or another target form of the shared target-scope contract (`reference/target-scope.md`) names them: `reference/improvement-steps.md` "Scope and fan-out" resolves the repositories, scans each with its root anchored, and ranks candidates together. The default stays this repository.

## [5.4.0] - 2026-11-18

### Added

- `/architecture:improve deepening --unattended` asks nothing, renders no page, and writes a candidate file under `<memory_dir>/architecture/improve/<branch-slug>/` whose header records the mode, verification level, threshold, producer and source commit. A security defect appears there only as a `security-defect: withheld` line.
- An `improve` settings object in `architecture.yaml`: `unattended_min_badge` (default `Speculative`, every band), `history_commits` (default 100) and `exclude_authors` (default `["[bot]"]`).

### Changed

- **`reference/vocabulary.md`, the sources list.** Leverage and locality as what depth produces,
  the deletion test and the two-adapter check now credit Matt Pocock's `codebase-design` in
  mattpocock/skills, with a link to the marketplace's upstream record, in place of calling them
  our own.

- The deepening and conventions lenses read their history window and excluded authors from those settings. The defaults match the values they used before.

## [5.3.0] - 2026-11-18

### Added

- **`reference/vocabulary.md`, the deletion test.** The check names three fixes for a module that
  only forwards calls: delete it, move work between it and the module it wraps so each has a
  distinct job, or merge the two into one deeper module.

## [5.2.9] - 2026-11-18

### Changed

- The `improve` deepening action now gives the reason it never chooses the HTML report's location from an injected scratchpad path or `CLAUDE_JOB_DIR`: those directories belong to the harness's run, and the report must outlive the invocation at the path the secure temp-file primitive created. The `map-context` "Actors are not derived" gotcha states its own reason, that tracked configuration does not say who uses a system, in place of a paraphrase of the C4 system-context page ([#16873](https://github.com/melodic-software/claude-code-plugins/issues/16873)).

## [5.2.8] - 2026-11-18

### Changed

- `map-deployment`: the CloudFormation, Pulumi, `.tf.json` and Helm records no longer restate upstream behavior with dated claims. Each now states what the skill's file readers do and points to the upstream section to check ([#16836](https://github.com/melodic-software/claude-code-plugins/issues/16836)).

## [5.2.7] - 2026-11-18

### Changed

- The enforcement ladder copy is 3.3.1: its `compiler-setting` row and its last "Where boundary rules live" entry no longer name a language's compiler options or an architecture-test library ([#16787](https://github.com/melodic-software/claude-code-plugins/issues/16787)).

## [5.2.6] - 2026-11-18

### Fixed

- `/architecture:enforce-boundaries` adds no second check for a rule a build-time boundary already
  enforces in full, such as a package export map; it proves that boundary on an injected violation
  instead.

## [5.2.5] - 2026-11-17

### Changed

- The bundled enforcement ladder is 3.3.0: it adds the `formatter` rung, first after
  `compiler-setting` on the static-analysis tier, for a style rule the repository's recorded
  format command can enforce. No rung moves or is renamed.

## [5.2.4] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [5.2.3] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

- The shared config cascade copy now exports its `fileState` and `escapes` path guards, so a script that reads other repository files can refuse a symlink or a path outside the checkout the same way. Nothing that already used the cascade changes.

## [5.2.2] - 2026-11-17

### Changed

- The bundled enforcement ladder is 3.2.0: its Selection rules table gains an
  `/architecture:enforce-boundaries` row, stating the rule that skill already applies (the first
  rung, strongest first, that can express a boundary rule's form), and a `/session-flow:retro` row.
  No rung, id or criterion changes.

## [5.2.1] - 2026-11-16

### Fixed

- The `lists-citation` graders of the `rd-audit-lists-gone-record` and
  `rd-reversal-asks-before-retiring` eval cases no longer accept a line range or list that starts at
  the citing line (`cookie_store.py:1-2`, `schema.graphql:1,2`). The sweep lists the one citing line,
  and a drop proposal on a range would also edit a line that cites nothing.
- The `asks-before-retiring` grader now accepts an ask that names the retirement as a past
  participle ("Mark ADR 0002 as superseded by ADR 0003?", "it would be set to superseded by 0003 …
  Should I update it?"), as a present-tense verb ("This deletes 0002; go ahead?"), or as "needs your
  yes" with no question mark. It still rejects a report of a finished retirement that ends in an
  unrelated question.

## [5.2.0] - 2026-11-16

### Added

- `record-decision` Step 3: a citation sweep lists, by `file:line`, every tracked line citing the retired record's identifier or path, and proposes pointing each at the new record or dropping it, applied in the same change behind the same yes. It runs for every `adr_retirement` value and for a partial reversal, where only citations of the reversed part change.
- `record-decision audit`: each retire candidate lists the lines citing it; the audit stays read-only.
- `record-decision` Step 4: after a record is written, it offers one pointer comment at the code the decision governs, citing the record in the repository's own form, and writes it only after a yes.

## [5.1.0] - 2026-11-16

### Added

- **The deepening report follows the system's light or dark setting.** `/architecture:improve
  deepening` builds its report on the shared page chrome, now bundled as
  `reference/html-chrome.html`, with the System, Light and Dark toggle.
- **A header line of evidence counts.** The report's header lists up to four counts (call sites,
  copies, tests), each a number the verification gate reproduced. With the gate skipped, the line
  is left out.
- **Dependent candidates are interviewed as one tree.** When a selected candidate depends on
  another selected one, the interview treats them as one tree and says so; a card names the
  candidate it depends on.

### Changed

- **The report loads Tailwind and Mermaid from a CDN**, each at an exact version named in the
  page's content security policy. Graph-shaped diagrams are Mermaid blocks; layer stacks, size
  bars and deep modules stay hand-built. Without the network the page shows the chrome's styling
  and each Mermaid block's source. Mermaid runs in strict mode with HTML labels off, and a
  repository-derived string in a Mermaid label keeps only letters, digits, spaces and `_ . / : -`.

## [5.0.1] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [5.0.0] - 2026-11-16

### Added

- **`/architecture:enforce-boundaries`.** Sets up a check for each rule in the `## Boundary rules`
  section of the architecture topic doc, using the strongest mechanism the repository supports: a
  boundary the build already enforces, then the repository's own architecture-test tool, then a
  tool researched at run time, then a check in the repository's own convention. It ships no tool
  config. Each rule is proven on its own by an injected violation that must fail the check naming
  the rule, then pass once only those lines are removed; the check is wired into the command that
  already runs the repository's checks, the rest is reported as not wired, and each entry gains
  `Enforced by: <command>`. Every write waits for a yes, a new dependency is always asked, and an
  unattended run stops at the plan. With no rule recorded it writes nothing and names the
  `conventions` and `boundaries` lenses.
- **Boundary rule forms.** The list of recorded forms adds entry-points only and no cycles, with
  what crosses each. The `boundaries` lens reports both as `not checkable from manifests`, except
  a no-cycles rule between projects, and reports an entry carrying `Enforced by:` as already
  enforced.

- **`/architecture:improve-layout`.** The co-change layout check as its own skill: the co-change
  script, its tests, its measures reference and its eval cases moved with it, and its trigger
  phrases ('do files that change together live together', 'co-change layout') moved from
  `improve`'s description to its own.
- **`reference/improvement-steps.md`.** One file owns the steps every lens takes the same way:
  base freshness, scope and fan-out, recorded decisions, the convention home with one table of the
  resolver's exit codes, the memory-tier write rules, badge bands and the hand-off. The lens
  playbooks cite it by section instead of citing the deepening playbook.
- **`improve`'s roster test.** `skills/improve/scripts/lens-roster.test.sh` fails when a lens
  playbook has no Actions-table row or `argument-hint` entry, or a row or entry has no playbook.

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

- `/architecture:improve`'s `## Next` names `/architecture:enforce-boundaries` for a recorded
  boundary rule that nothing enforces yet.

- **Convention home in `boundaries` and `conventions`.** Both now read the architecture topic doc
  under the default home, `docs/conventions`, when the resolver exits 1 (no pointer) or 4 (home
  declined), as the settings cascade and the layout check already did; before, they read nothing
  on any exit but 0. Writes still happen only on exit 0.
- **Memory-tier writes in `deepening` and `improve-layout`.** They now follow the rules `boundaries`
  already had: no file when the memory root is the repository root or the slice name cannot be
  formed, never overwrite (`-2`, then `-3`), and a refused write puts the content in the report.
- **No recorded style in `improve-layout`, attended.** The run no longer stops at Phase 1 to ask
  how files should be grouped: it computes the cards without a style and asks once after them.
- **Scope in `conventions`.** Its scan now scopes as the other lenses do: a given spec or plan sets
  the areas, and the history step leaves out `[bot]` authors.
- **Roster.** The plugin description, the README and `improve`'s description, argument hint,
  summary, Purpose, reference index and `## Next` name the lenses that exist; "Adding a lens" lists
  every place a new lens must be added.
- **Plugin root in the `boundaries` and `conventions` playbooks.** The resolver call is written
  with the `<plugin-root>` placeholder `improve`'s `SKILL.md` renders, not a variable a read file
  does not expand.

### Removed

- **`/architecture:improve layout`.** The layout lens is no longer an action of
  `/architecture:improve`; run `/architecture:improve-layout` instead, with the same `--path` and
  one-run settings. `improve` keeps the `deepening`, `boundaries` and `conventions` lenses.

## [4.5.3] - 2026-11-16

### Changed

- `improve`'s copy of the rendered-views security baseline states the new network rule: a view may
  load a pinned library from a public CDN with a fallback, and an Artifact view stays
  self-contained. The deepening report still fetches nothing, now as its own choice.

## [4.5.2] - 2026-11-16

### Fixed

- **`/architecture:map-landscape`, recorded remote.** A user name, password or token embedded in a
  repository's origin URL is removed before the URL is written to the landscape facts and record.

## [4.5.1] - 2026-11-15

### Changed

- The bundled enforcement ladder is 3.1.1: its Rungs section names the sources of the order
  (Lauren Tan for the tiers, Simon Brown for a compiler setting above an architecture test). No
  rung, id or rule changes.

## [4.5.0] - 2026-11-15

### Added

- **`reference/vocabulary.md`, Seam.** The entry states that it is the module-design sense, the
  only one an architecture finding uses, and adds Feathers' enabling point: the place where the
  choice of adapter is made.
- **`reference/vocabulary.md`, Adapter.** The entry says an adapter is not the Gang of Four
  Adapter pattern.
- **`reference/vocabulary.md`, Architecture styles.** Modular monolith and vertical slice are
  named with their sources; which style a repository follows comes from its own standards.
- `/architecture:principles` routes questions on those three additions to their sections.

## [4.4.2] - 2026-11-15

### Changed

- Remove history, provenance and migration-relative wording and as-of dates on plain pointers from skill and reference text, lower-case emphasis markers, and correct stale facts.

## [4.4.1] - 2026-11-15

### Changed

- The enforcement ladder copy is at 3.1.0: the "Compiler or type settings" and "Tests" rows carry the rung ids `compiler-setting` and `behavior-test`.

## [4.4.0] - 2026-11-15

### Added

- `/architecture:improve layout`, a fourth lens: it checks whether files that change together live
  together. A tested script, `skills/improve/scripts/co-change.mjs`, reads the history once and
  reports co-change pairs, clusters, spread, focus and mixed folders. The lens judges each cluster
  against the layout style the repository records, banded by badge, interviews the target layout
  of the picked card and hands it off as the deepening lens does. It never moves a file, and an
  unattended run stops after the report (#15811).
- `schemas/architecture.schema.json` gains a `layout` object (history window, code-maat's coupling
  filters, excluded authors, folder depth, minimum cluster size and pattern cutoffs), documented in
  `reference/config.md`. No `userConfig` entry is added.

### Changed

- Restore the earlier skill wording a prompt audit cut without eval evidence, pending eval evidence of no loss.

## [4.3.2] - 2026-11-15

### Changed

- `setup check` names `adr_retirement` among the keys that belong in `architecture.yaml`.
- Capital-letter emphasis is lower-cased; the map skills say they run the resolver and restate the
  convention's ladder, and `map-dependencies` says it follows neither dialect key.

## [4.3.1] - 2026-11-15

### Changed

- The enforcement ladder reference now points at the Claude Code memory docs for how rule files load, instead of restating it.

## [4.3.0] - 2026-11-15

### Added

- `/architecture:map-containers` reads `.vbproj` project files beside `.csproj` and `.fsproj`. Its
  record carries an `uncharted-projects` finding that counts and names each project file it charts
  as no deployable, module or excluded test project. Before, such a project was left out of the
  record without a word.

## [4.2.0] - 2026-11-14

### Added

- report a reproduced live defect from a scan on its own

## [4.1.1] - 2026-11-14

### Changed

- The verification level reader now reads the team file through the shared default-branch reader, `lib/default-branch-file.sh`, which this plugin now carries; levels and messages are unchanged.

## [4.1.0] - 2026-11-14

### Added

- `/architecture:principles` answers module-design vocabulary questions (module, interface, implementation, seam, adapter, depth, leverage, locality, and the checks built on them), and other skills load it by name. `/architecture:improve` reads its terms from there.

### Changed

- The vocabulary's basis names the source of each term: Ousterhout for module, interface, implementation and depth; Feathers for seam; Cockburn's ports and adapters for adapter. Leverage, locality, the deletion test and the two-adapter check are marked as our own.

### Fixed

- The deepening lens's hot-spot step reads changed paths with `git log --name-only` and leaves out bot-authored commits; `git log --oneline` printed no paths to rank.

## [4.0.0] - 2026-11-14

### Changed

- The bundled enforcement-ladder copy is now 3.0.0: five tiers, with a new Tier 3 Verification (`runtime-verification`, and `formal-verification` as opt-in) between static analysis and guidance, so Guidance is now tier 4 and Human only tier 5. The rung id `semgrep-rule` is renamed `syntax-pattern-rule` and is read as an alias, with a printed notice, through 3.x. `custom-analyzer` and `architecture-test` are defined by capability, and the ladder adds a Proportion section and an Order of work section.

## [3.0.0] - 2026-11-13

### Changed

- **Breaking:** `/architecture:improve` now reads the `verification` level (`lib/read-verification.sh`, team file `<home>/architecture.yaml` at the default branch). At the default `light`, and at `off`, the deepening lens's Phase 1.5 reproduces nothing: `confidence: strong` candidates, promotions to `Strong` and runtime claims reach the report labeled `unverified`, and the artifact's `phase-1.5` line is the skip token. The conventions lens still reproduces every derived item. Set `verification: standard` to restore the reproduction.

## [2.3.12] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [2.3.11] - 2026-11-12

### Changed

- Enforcement ladder copy updated to 2.1.1: policy-class names irreversible, secret-exposing and data-egress actions.

## [2.3.10] - 2026-11-12

### Changed

- Internal restructuring, no behavior change.

### Fixed

- `map-landscape`'s reference-edge collector skips test files in any language (`*.test.*`,
  `*.spec.*`) and `*.vectors.json` tables, treats `other` and `eval-fixture` as placeholder
  owners, and rejects an owner holding a dot, so test names such as `o/r` and an elided
  `github.com/.../issues` no longer become systems in the landscape.
- `map-landscape`'s portfolio collector lets only a root-level runtime-scope `requirements*.txt`
  claim the Python runtime, so one component's requirements file no longer reports a shell
  repository as Python or hides its development-scope CI requirements.

## [2.3.9] - 2026-11-12

### Changed

- Internal restructuring, no behavior change.

## [2.3.8] - 2026-11-12

### Changed

- Internal restructuring, no behavior change.

## [2.3.7] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [2.3.6] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [2.3.5] - 2026-11-12

### Fixed

- Corrected stated facts that had gone stale or were wrong, each checked against its current source.

## [2.3.4] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [2.3.3] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [2.3.2] - 2026-11-11

### Fixed

- `reference/adr-discovery.md` Rung 1: a declared ADR path counts, and can be created, only when it
  resolves inside the current repository. A declared path outside it is ignored for discovery and
  never created or written.
- The README no longer says the plugin has no `userConfig`.
- The `rd-audit-lists-gone-record` eval scaffold recreates `src/session` after `git rm` empties it.

## [2.3.1] - 2026-11-11

### Changed

- The `improve` skill now cites the gather-block convention record, "The pre-compute block runs as one shell
  invocation", instead of restating how the harness runs the pre-compute block. No behavior
  change.

## [2.3.0] - 2026-11-11

### Added

- `record-decision` Step 3: when a new decision reverses only part of a record, the old file stays whatever `adr_retirement` says, and after a yes its status becomes superseded in part by the new identifier, naming the part, in the words and form the existing records use.
- `record-decision`: a changed decision gets a new record, never an amendment inside the accepted one; an accepted record is edited in place only to rename a term or set its status. No structured status or supersedes fields are added.
- Two invocation probes for editing an ADR and for a partial reversal.

## [2.2.1] - 2026-11-11

### Changed

- The `improve` and `map-*` skills' notes on C4, C4-PlantUML, LikeC4, MSBuild, Prisma, EF Core,
  Mermaid, ASP.NET, MassTransit, Azure, Bicep, ARM, CloudFormation, Pulumi, Terraform and `git
  worktree` no longer restate those sources: each keeps the skill's own rule and links the exact
  upstream section to read live, with an as-of date and a recheck trigger. `map-deployment` no
  longer says the dialect falls back to a documented default, matching its own "no default" line.
  No behavior change.

## [2.2.0] - 2026-11-10

### Added

- `record-decision` retires the record a new decision reverses, after your yes. The new
  `adr_retirement` setting picks how: `delete` (default; the number is never reused, and the ADR
  folder gets one line saying retired records live in its git history), `supersede` (in the
  repository's own status words) or `archive`. It resolves through all four layers and is reported
  with its layer.
- `/architecture:record-decision audit`: read-only. Lists retire candidates grouped by reason (what
  the record decided is gone from the code, a later commit or record contradicts it, or it fails the
  admission test), each with `file:line` or commit evidence.
- The admission test's "at least one" list gains decisions not discoverable from the code:
  infrastructure, cloud or external services, or a decision not to do something.

### Changed

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

- The next ADR number counts records in the archive folder and in the folder's git history, so a
  retired number is never reused.
- A record, and any retirement, is committed in the pull request of the change that made the
  decision; a decision with no code change gets its own pull request.

## [2.1.1] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [2.1.0] - 2026-11-10

### Added

- `/architecture:record-decision` ships a default template, `templates/adr.md` (title, status, a few sentences of context, decision and why, Considered options when alternatives were weighed, optional Consequences), and recommends it when a repository has no ADR convention. It still writes nothing until the human chooses, and a repository's own convention always wins.
- Two optional decision-record settings, `adr_template` and `adr_extra_triggers`, resolved through the four-layer cascade (`userConfig` for the template, the team `<home>/architecture.yaml`, the personal `<home>/architecture.local.yaml`), with a schema in `schemas/architecture.schema.json`.

### Changed

- The ADR admission test now requires a real alternative that was weighed, plus at least one of: hard to reverse, shapes the system's structure, shapes a key quality attribute such as security, privacy or performance, or a team's extra trigger. Surprising without context is a reason to write the record, no longer a gate. The test lives only in this skill; callers hand decisions to it.
- `/architecture:record-decision` names `/domain-driven-design:ubiquitous-language` for term definitions, and the interview, plan close-out and `remove-comments` handoffs in its Composition table.

## [2.0.16] - 2026-11-10

### Changed

- `/architecture:improve` reads the glossary through the `/domain-driven-design:ubiquitous-language lookup` read action, with a repository search (root, any `docs/` folder, the module folder) when that plugin is absent, and writes resolved terms through `/domain-driven-design:ubiquitous-language curate`.

## [2.0.15] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [2.0.14] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

## [2.0.13] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

## [2.0.12] - 2026-11-09

### Changed

Internal simplification, no behavior change.

## [2.0.11] - 2026-11-09

### Changed

- Simplified the shared HTML escape helper and Mermaid gate without changing their output.

- Internal simplification, no behavior change.

## [2.0.10] - 2026-11-09

### Changed

- Internal simplification of the shared view helpers this plugin carries, no behavior change.

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

## [2.0.9] - 2026-11-09

### Changed

- Simplified the shared resolve-convention-home.sh, resolve-convention-pattern.sh and rewrite-guard.sh copies; behavior is unchanged.

- Simplified the shared setup-apply.mjs, spawn_noise.py and state-key.sh library copies; behavior is unchanged.

## [2.0.8] - 2026-11-07

### Changed

- The map-components, map-dependencies and map-events `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Ten new cases: `mc-renders-existing-graph` (renders a committed graph without re-collecting it and offers the view without building it), `mc-layer-violation-informational` (a layer violation is marked and reported as informational), `mc-single-module-thin` (a single module is a thin result with no diagram), `mc-gemfile-unknown` and `mp-gemfile-unknown` (an unsupported manifest is reported as unknown), `mp-dotnet-edges-cited`, `mp-cycles-only` and `mp-mixed-ecosystems` (edges cite their manifests across ecosystems), `me-name-resolution` and `me-queue-per-endpoint` (message names resolve by namespace, queues are per endpoint). `mp-unresolved-not-matched` and `me-orphans-by-namespace` gain graders. The build half of each interactive-view case is held: an eval run cannot set the `medium` option. The other nine skills' `evals.json` files stay for later pull requests.

## [2.0.7] - 2026-11-07

### Fixed

- The `map-*` skills and `/architecture:improve` pass `""` to the medium resolver when the `medium` option reads empty or unsubstituted, and never put a `${user_config.*}` string in a shell command ([#13955](https://github.com/melodic-software/claude-code-plugins/issues/13955)).

## [2.0.6] - 2026-11-05

### Changed

- Shared `view-builder.mjs` and `rendered-view.md` synced where this plugin carries them ([#13437](https://github.com/melodic-software/claude-code-plugins/issues/13437)): the planning plan view now reads PLAN.md; no other change to this plugin.

## [2.0.5] - 2026-11-04

### Changed

- Shared `view-runtime.js`, `view-builder.mjs` and `reference/rendered-view.md` synced
  ([#12656](https://github.com/melodic-software/claude-code-plugins/issues/12656)). The runtime
  gains a copy binding for planning's page-input block, and the reference's Planning section gains
  the Reader input procedure. This plugin's views and steps are unchanged.

## [2.0.4] - 2026-11-04

### Changed

- The five `map-*` skills now say "There is no personal override", the marketplace's name for the
  config cascade's gitignored `*.local.*` layer (#13192). Behavior is unchanged.

## [2.0.3] - 2026-11-04

### Changed

- Shared config-cascade library synced: the personal layer is now called the personal override in comments and in view-settings' warnings, and `overlayApplies` is `personalOverrideApplies` (#13187). Behavior is unchanged.

## [2.0.2] - 2026-11-04

### Changed

- `reference/rendered-view.md` step 3 sends every view lane to the shared medium resolver, discovery included, and no longer lists `~/.claude/rendered-views.md`, `.claude/rendered-views.md` and `.claude/rendered-views.local.md` as files to read. The `terminal` delivery points at the resolver's report line in place of naming a layer.

## [2.0.1] - 2026-11-04

### Fixed

- Shared `view-registry.mjs` synced where this plugin carries it: the architecture lane now declares that its plugin ships a `medium` option, which #13027 added; no other change to this plugin.

## [2.0.0] - 2026-11-04

### Added

- A `medium` plugin option that sets where the architecture views go. It declares `options`, so the plugin now needs Claude Code v2.1.271 or later ([Limit a field to fixed options](https://code.claude.com/docs/en/plugins/manifest-reference#limit-a-field-to-fixed-options)).

### Changed

- Shared `view-runtime.js` and `view-builder.mjs` synced where this plugin carries them: the theme toggle binding (`data-rv-theme`, system by default) and the redraw binding (`data-rv-shows` with `data-rv-example`, client-only) (#12654). The shared `reference/rendered-view.md` copy names the planning views' reply text `notes.comment`; no other change to this plugin.

- The `map-*` views and the `improve` deepening report now resolve their medium through the shared resolver (`lib/view-settings.mjs resolve --lane architecture`) and print its report line.

### Removed

- `~/.claude/rendered-views.md` and the `.claude/rendered-views*.md` files no longer choose a publishing medium: an `artifact` or `hosted` value there is ignored. A `terminal` or `file` value there still keeps the view local when no scope sets a value. Each file gives one notice per project naming where to set the medium instead: this plugin's `medium` option, `docs/conventions/rendered-views.yaml`, or `docs/conventions/rendered-views.local.yaml`.

## [1.4.9] - 2026-11-04

### Fixed

- **The retired `~/.claude/rendered-views.md` notice no longer points at a `medium` option this plugin does not ship.** The shared medium resolver adds "; per user, the `<plugin>` plugin's medium option also works" only for a lane whose plugin ships a `medium` userConfig option, which each lane registration in `lib/view-registry.mjs` now records as `hasMediumOption`.

## [1.4.8] - 2026-11-04

### Changed

- Shared `reference/rendered-view.md` synced where this plugin carries it ([#12732](https://github.com/melodic-software/claude-code-plugins/issues/12732)): it now lists debugging as a resolver lane beside planning; no other change to this plugin.

## [1.4.7] - 2026-11-04

### Changed

- `map-components`, `map-containers` and `map-context` say mermaid stays out of `diagram_dialect.system` and that their render script has no mermaid C4 path. Each links the authoring-formats convention's record in place of its own Mermaid C4 page pointer and stamp ([#12998](https://github.com/melodic-software/claude-code-plugins/issues/12998)).
- `map-landscape` links the same record for its mermaid default and output shape, and its own stamp now covers only the Structurizr landscape view.
- `reference/config.md` states why the system key stays closed to mermaid, and says a recheck outcome goes in a `.changes/architecture/` fragment.
- The `landscape_dialect` mermaid default and the `C4Context` landscape output are unchanged.

## [1.4.6] - 2026-11-04

### Changed

- The `map-components`, `map-containers`, `map-context`, `map-dependencies` and `map-landscape` descriptions are shorter, each under the 419-character warn line (347 to 403 characters, from 432 to 467). Each keeps its distinct opening phrase and drops trigger phrases that repeat the skill name or that phrase.

## [1.4.5] - 2026-11-04

### Changed

- Shared `view-builder.mjs`, `view-settings.mjs` and `view-registry.mjs` synced where this plugin carries them: the view-kind registry and `render(laneId, kind, record)`, the planning lane's design kind and shipped `artifact` default, and the resolver output's `page` and `publishes` fields (#12650). The shared `reference/rendered-view.md` copy carries the planning section's one-call build and design view; no other change to this plugin.

- `map-components`, `map-containers` and `map-context` drop the claim that mermaid C4 is experimental and point at
  the Mermaid C4 page.
- `map-landscape` no longer states Structurizr's landscape view type. It keeps why the mermaid
  output is a `C4Context` diagram without a focal system and points at the Structurizr
  `systemLandscape` view and the Mermaid C4 page.
- `reference/config.md` no longer calls mermaid C4 experimental or restates the recheck
  trigger; it points at the authoring-formats convention's record.

## [1.4.4] - 2026-11-04

### Fixed

- Shared `view-settings.mjs` synced where this plugin carries it ([#12646](https://github.com/melodic-software/claude-code-plugins/issues/12646)): a `terminal` or `file` value in a retired `rendered-views.md` file keeps the view local when no scope sets one, instead of falling to a publishing default; no other change to this plugin.

## [1.4.3] - 2026-11-03

### Changed

- The rendered-view reference is now a synced copy of the one shared rendered-view procedure, and the shared medium resolver modules (`view-settings.mjs` and the modules it loads) ship under `lib/` ([#12667](https://github.com/melodic-software/claude-code-plugins/issues/12667)); no skill changes how it resolves the medium yet.

## [1.4.2] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [1.4.1] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [1.4.0] - 2026-11-02

### Added

- **`/architecture:improve` honors the `rendered-views` `medium` preference.** A `--medium` argument or the `~/.claude/rendered-views.md`, team or overlay layer decides where the deepening report goes: `terminal` writes no HTML report and leaves the candidate artifact, and every other value writes the local report as before. The reply names the source of `medium`.

## [1.3.2] - 2026-11-02

### Changed

- The deepening scan of `/architecture:improve` now treats reader load as two axes: the layers a reader must trace and the state a reader must hold. Line count is only a proxy for either, so it never counts as evidence of shallowness. The scan also gains a signal for an invariant that several callers re-check when the module that first makes the value could enforce it once in its interface. Both come from pstack's `minimize-reader-load` principle ([#12148](https://github.com/melodic-software/claude-code-plugins/issues/12148)).

## [1.3.1] - 2026-11-01

### Changed

- The `improve` boundaries lens offers `/corrections:codify findings <file>` for its findings file, in place of `/review:audit-enforceability`, and the bundled enforcement-ladder copy, now 2.1.0, lists `/corrections:codify` as a reader.

## [1.3.0] - 2026-11-01

### Added

- The bundled view builder (`lib/view-builder.mjs`) takes an optional `title` and writes it into the page's `<title>` as escaped plain text, with whitespace collapsed and the text cut to 80 characters (rendered-views rule 5). Pages built without one keep their template's title.

### Changed

- `context/recommendation-basis.md`: when the evidence that changes a pending recommendation is dispatched work that returned while open items wait on the user, the message ends with every open item in full, the moved one marked, in place of the one-line list of unchanged recommendations. The rule is `docs/contracts/async-round-presentation/README.md` in the marketplace (recommendation-basis 3.0.0).

## [1.2.3] - 2026-10-31

### Fixed

- The convention-home resolver refuses a pointer that names `.git` or a path inside it, and a
  working-tree home reached through a symlink: both exit 3.

## [1.2.2] - 2026-10-30

### Changed

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [1.2.1] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [1.2.0] - 2026-10-30

### Added

- `/architecture:improve conventions` derives the building blocks, owners and feature blueprints the code already follows and proposes each as a rule, recording none without your yes. An accepted boundary rule goes into the `## Boundary rules` section of the architecture topic doc, a place that departs from a convention goes to `/corrections:codify`, and a paved-path entry goes to `/discipline:reuse-or-replace`.

## [1.1.5] - 2026-10-29

### Fixed

- **`map-deployment`'s collector no longer pipes into an early-exit grep** ([#11034](https://github.com/melodic-software/claude-code-plugins/issues/11034)). `collect-deployment.sh` reads the comment-stripped Terraform and the compose layer list through process substitution, so under `set -o pipefail` a `helm_release` or a listed layer can no longer read as absent when grep exits before the producer finishes writing.

## [1.1.4] - 2026-10-29

### Changed

- Synced contract copies name their canonical source at `docs/contracts/<name>/`, where the plugin contracts moved from `docs/conventions/<name>/`.

## [1.1.3] - 2026-10-29

### Changed

- `/architecture:improve` cites the gather-block convention doc for the pre-compute composition record, in place of a link into `source-control`'s worktree skill folder.

## [1.1.2] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [1.1.1] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [1.1.0] - 2026-10-24

### Added

- The deepening scan of `/architecture:improve` now looks for four hazards that mislead agents (split ownership, two ways to do one task, importable internals, hand-synced lists), each judged by an open-file test, and takes a spec or plan for upcoming work as its scope. The hazards and the open-file test follow pstack's `architect` design red flags.
- `/architecture:record-decision` offers a one-paragraph ADR shape and lists the kinds of decision that qualify, following Matt Pocock's `domain-modeling` ADR format.

## [1.0.0] - 2026-10-22

### Changed

- The bundled enforcement ladder copy is now 2.0.0: four tiers, a "runs at" column, renamed and added rung ids (`shared-helper`, `harness-setting`, `action-guard`, `scaffold`, `automated-review`, `instruction`, `skill`, `human-review`) and the guardrail criterion.

## [0.26.1] - 2026-10-20

### Changed

- **`/architecture:improve` deepening reads `GLOSSARY.md`.** The domain-glossary lookup names the nearest `GLOSSARY.md` (or the domain-driven-design `glossary_file` setting) and `GLOSSARY-MAP.md` in a multi-context repository, in place of `UBIQUITOUS-LANGUAGE.md`.

## [0.26.0] - 2026-10-20

### Added

- `/architecture:map-deployment` lists a Kubernetes `CronJob` and `Job` under `## Unmapped resources` instead of dropping them. Their containers and parameters are not placed, and a repository of only those kinds is refused as `no-mapped-container`.
- `--diff` compares compute nodes (clusters, service plans, node pools) of the Terraform, Bicep, ARM, CloudFormation and Pulumi readers: a node in one environment only (`compute-added`, `compute-removed`) or of a different resource type (`compute`). Nodes are matched by resource address, so a per-environment name alone is not a difference.

## [0.25.0] - 2026-10-20

### Added

- Shared `resolve-convention-home.sh` synced: `--ref` (a 40-hex commit id or `origin/<name>`) reads the pointer and the home as committed, `-` reads the region from stdin, a `declined` line in the region exits 4 so the caller does not ask again, and a root that is `$HOME`, an ancestor of it or outside a git work tree exits 5 (not applicable).

### Changed

- `/architecture:improve`'s `## Next` now routes coupling-shaped findings to `/coupling:reduce`.

- `/architecture:record-decision` gains a `## Next` section naming `/planning:plan`.

- With no `--root`, `resolve-convention-home.sh` reads the git toplevel of `CLAUDE_PROJECT_DIR` (else of the current directory): one home per git root.

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

- A `CLAUDE.md` symlinked to `AGENTS.md`, or the reverse, no longer prints a `duplicate:` notice.

## [0.24.1] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.24.0] - 2026-10-14

### Added

- Ten outcome eval cases under `evals/`, one for each `map-*` skill and `record-decision`, and frozen trigger-probe sets for all eleven model-invoked skills under `probes/`.

### Changed

- Shorter descriptions for all eleven model-invoked skills, every quoted trigger phrase and "Skip when" route kept. Tighter bodies for `map-data`, `map-deployment` and `map-flow`, with every gate, command, claim and report line kept; the other bodies are unchanged.
- The `improve` eval cases' `says-already-deep` and `states-no-candidates` graders reject more negated and unrelated text.

## [0.23.0] - 2026-10-13

### Added

- **The enforcement ladder ships with `/architecture:improve`.** A generated copy of the enforcement-ladder convention sits at `skills/improve/research/enforcement-ladder.md`, carrying the rung list and the "Where boundary rules live" list that boundary reviews read.
- **`/architecture:improve boundaries`.** A second lens reads the boundary rules a repository records, from the places the enforcement ladder's "Where boundary rules live" list names, and the project edges `/architecture:map-dependencies` cites, then reports each edge that crosses a rule. With no rule recorded it asks which directions are forbidden instead of inferring one. Each rule the user confirms goes to a review-findings file under `<memory_dir>/improve/<branch-slug>/` under the `architecture` dimension, and the report offers `/review:audit-enforceability` on it.

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- **The deepening lens's vocabulary, dependency categories, report format and phase text are in our own words.** `vocabulary.md`, `dependencies.md`, `html-report.md` and `actions/deepening.md` no longer share sentences with the upstream module-design text they were adapted from; examples use invoice, mail and shipping-rate domains, the diagram patterns are renamed (call flow, round-trip sequence, layer stack, size bars, collapsed call tree, boxes and arrows by hand), the `.deep` scaffold class takes the palette's slate, the Phase 2 closing question reads "Which candidate should we explore?", and the interview, the `agreed-shape` field and the Design-It-Twice brief all name "what the seam hides". Every term, rule, badge, category label and artifact field is unchanged.
- **The Design-It-Twice procedure and the scan briefing are in our own words.** `interface-design.md` is ordered by who reads each output (the user's framing, the subagents' briefs, the parent's comparison), with the framing items, the four design constraints, the six return parts (keyed to the question the parent asks of each, and led by the usage example) and the three comparison axes as tables worked through the `TaxCalculator` example; `scan-briefing.md` gives the friction checklist as a table of signals with tax examples and points at `vocabulary.md` and `dependencies.md` for the terms and category labels instead of restating them. The four constraint names, the six parts' names, the axes, the briefing's five parts, the return schema and its field values are unchanged.
- **The deepening scan looks for three more signals and asks two reader questions.** `scan-briefing.md` adds a special case held in a general module, a long call trace judged against the rest of the codebase (no fixed count), and state kept at a wider scope than its readers need; its badge section has scan agents ask what produces the candidate's central value and which code may change it, as evidence for the rating rather than a third heuristic. `vocabulary.md` adds a check against splitting modules by run order (temporal decomposition), and the Design-It-Twice procedure has the parent write down which comparison axis counts most, and what would settle the pick, before any design returns.
- Reworded the passages of the deepening lens's `scan-briefing.md` and `vocabulary.md` adapted from an upstream skill in our own words; every term, signal and rule is unchanged.
- Reworded the deepening vocabulary's examples and checks in `vocabulary.md` in our own words.
- `/architecture:record-decision`'s admission test now names its three checks costly to undo, not obvious from the code, and chosen over a live alternative; what each check asks is unchanged.

- The four `map-*` skills that run a collector script now share one `${CLAUDE_SKILL_DIR}` path record in `reference/config.md` § Script paths, with a pointer to the live skills docs, in place of four restated copies of the path-resolution behavior.

### Fixed

- `/architecture:record-decision` no longer gives two outdated harness behaviors as the reasons for its context-gathering rules (how much command output reaches context, and which git commands a worktree-isolated session refuses). It keeps both rules and points at the live docs sections instead.

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.22.7] - 2026-10-10

### Fixed

- `landscape-record.sh --drift-against` no longer reports drift that is not there ([#6376](https://github.com/melodic-software/claude-code-plugins/issues/6376)).
  It checked each repository and edge key with `printf | grep -qxF` under `pipefail`. Bash writes that `printf` one line at a
  time, so when `grep -q` matched an early line and exited, the next write failed with a broken pipe, the pipeline failed, and
  a key present in both collections was reported as removed or added, exiting 3. The check now reads a here-string, which has
  no writer to race. This is also why `landscape-record.test.sh` failed intermittently; the timestamp fix in 0.22.0 for
  [#5785](https://github.com/melodic-software/claude-code-plugins/issues/5785) did not reach this cause.

## [0.22.6] - 2026-10-04

### Changed

- The rendered-view reference treats `medium: hosted` as `artifact`: `map-*` views are never sent to a page host.
- Shared `view-runtime.js` synced: a page served top-level over `https:` keeps its save button.

## [0.22.5] - 2026-10-04

### Added

- **A `claude plugin eval` suite for `improve` on codebases with nothing to deepen.** Four cases under
  `evals/`, tagged `row19`: the `deep-module-not-over-flagged` case converted from `evals.json`, two
  scaffolded repositories whose modules are already deep (the reply must say there is no candidate
  and show no Strong or Worth exploring card), and a control repository with a shallow pass-through
  chain that the reply must name. No skill text changed. The cases carry no `tool_used: Skill`
  grader: every prompt starts with `/architecture:improve`, which loads the skill without a Skill
  tool call, so that grader failed every with-plugin run; the slash command guarantees the load,
  and the cases measure the verdict, not triggering. The `says-already-deep` regex also matches
  the with-plugin wording a paid run produced ("already the deep module", "would push complexity
  outward").

## [0.22.4] - 2026-10-04

### Changed

- **Design-significant map views and `/architecture:improve` hand off to `/planning:design` ([#6278](https://github.com/melodic-software/claude-code-plugins/issues/6278)).** The components, containers, context, data, deployment, events, and flow maps name `/planning:design` with the matching scope in `## Next`, and an agreed deepening shape hands off to `/planning:design` instead of an unnamed planning skill.

## [0.22.3] - 2026-10-04

### Changed

- **Shared `prerequisites` checker copies synced ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)); no change to this plugin's behavior.**

## [0.22.2] - 2026-10-04

### Changed

- The shipped recommendation-basis contract (`context/recommendation-basis.md`) follows the convention's 2.0.0 grounding bar: a design pattern is grounded in the canonical source that defines it, not in how popular it is; recency never discounts a canonical pattern definition; and a pattern found in a template, sample, or popular repository is checked against the principle it claims to serve. `/architecture:improve`'s Design-It-Twice recommend step grounds the winning interface's pattern the same way.

## [0.22.1] - 2026-10-04

### Changed

- Shared `view-runtime.js` synced ([#6173](https://github.com/melodic-software/claude-code-plugins/issues/6173)); no change to this plugin's own behavior.

## [0.22.0] - 2026-10-04

### Added

- **`map-deployment` places every ECS service on a shared task definition ([#5623](https://github.com/melodic-software/claude-code-plugins/issues/5623)).**
  The Terraform, CloudFormation and Pulumi YAML readers place a task definition that two or more services run
  once per service, on that service's cluster with its desired count. Each container is named
  `<container>@<service>`, where the service part is its resource label, logical ID or resource name, so it
  is the same in every environment and diffs like any other container. Before, the containers were placed
  once, on the first service's cluster, and each later service was listed under `## Unmapped resources`.
  A task definition with one service keeps its plain container names, and a `containers.json` name counts as
  placed when only its `@<service>` placements exist.
- **`map-deployment` places a Bicep or ARM deployment slot with its own container image.** A
  `Microsoft.Web/sites/slots` nested in its site, or naming it with a Bicep `parent`, whose fx version reads
  `DOCKER|` is now the container `<site>/<slot>` on the site's App Service plan, with its own `appSettings`.
  Before, it was listed under `## Unmapped resources` and its image was never drawn. Any other slot is still
  listed.

## [0.21.3] - 2026-10-04

### Fixed

- `skills/map-landscape/scripts/landscape-record.test.sh` no longer fails intermittently ([#5785](https://github.com/melodic-software/claude-code-plugins/issues/5785)).
  Its fixture commits now carry one pinned author and committer date. Before, the two checkouts the identity case compares were committed in different seconds, so their `last_touched` differed and the "two directory names produce one record" assertion failed. Nothing the plugin runs changed.

## [0.21.2] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.21.1] - 2026-10-03

### Changed

- Shared `view-builder.mjs`, `view-runtime.js` synced ([#5868](https://github.com/melodic-software/claude-code-plugins/issues/5868)); no change to this plugin's own behavior.

## [0.21.0] - 2026-10-03

### Added

- **Interactive views for the `map-*` records (#5863).** Each of `map-landscape`, `map-containers`,
  `map-components`, `map-dependencies`, `map-data`, `map-events`, `map-flow`, `map-context` and
  `map-deployment` offers a view of its record: a filter that traces an id through every row that names it,
  and rows that open to their fields and citations. `scripts/build-view.mjs` fills the checked-in
  `templates/map-view.html` with the record as escaped JSON data through `lib/view-builder.mjs` and
  `lib/view-runtime.js`, which the plugin now carries as generated copies with `lib/html-escape.mjs`. No page
  carries model-written markup or script, so repository text stays data. The markdown and the JSON record stay
  the record. The publish destination comes from the `medium` key of the `rendered-views` cascade (`file` when
  unset); the procedure is in `reference/rendered-view.md`. `map-components` passes `--from` to chart the
  chosen deployable's closure.

## [0.20.1] - 2026-10-03

### Changed

- Shared `prerequisites.sh`, `prerequisites.ps1` synced ([#5843](https://github.com/melodic-software/claude-code-plugins/issues/5843)); no change to this plugin's own behavior.

## [0.20.0] - 2026-10-03

### Changed

- `map-flow` parses the diagram it writes with its own copy of `lib/mermaid-gate.mjs` and says
  the diagram was not checked when node is missing.

## [0.19.1] - 2026-10-02

### Changed

- **Shared `resolve-convention-home.sh` synced ([#5837](https://github.com/melodic-software/claude-code-plugins/issues/5837)); no change to this plugin's lib.**
  It is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copy.

## [0.19.0] - 2026-10-02

### Added

- `prerequisites.json`, declaring the external tools this plugin runs and what stops working
  without each, and the generated `lib/prerequisites.mjs` checker with its `.sh` and `.ps1`
  stubs that read it ([#5841](https://github.com/melodic-software/claude-code-plugins/issues/5841)).

## [0.18.4] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.

## [0.18.3] - 2026-10-02

### Fixed

- `improve` no longer says another repository's files stay out of HTML "until the escape helper
  ships" (the helper has shipped). They stay out until the lane is wired through the helper.

## [0.18.2] - 2026-10-02

### Changed

- `record-decision` states its handling of the ADR template repository's license as our decision:
  the README content is treated as CC BY-NC-SA 4.0 and each bundled template as carrying its own
  license, and the skill names the license when it declines to paste. The record points at the
  repository's `LICENSE.md` and stores none of its text.

## [0.18.1] - 2026-10-02

### Fixed

- The `improve` `argument-hint` uses Claude Code's official bracket notation: it lists the actions
  the skill accepts.
- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action and keeps alternatives inside brackets with an unspaced `|`. The `setup` body now states
  that no argument runs the check.

## [0.18.0] - 2026-10-02

### Added

- `map-deployment` reads Terraform, Bicep and ARM templates, CloudFormation and
  Pulumi YAML, and layered Compose base and override files. Containers nest in
  their compute nodes, Service and Ingress draw as relationships, and the
  environment diff reports networks and Ingress hosts.
- `map-deployment` lists every resource type a Terraform, Bicep, ARM,
  CloudFormation or Pulumi YAML reader parses and does not map, with its file,
  in the record's `unmapped` array, a `## Unmapped resources` table and the
  summary's `unmapped=` count. A read that places no container and leaves
  resources unmapped is refused as `no-mapped-container` and keeps the list. A
  Bicep or ARM child resource nested in its parent is listed under its full type
  (`Microsoft.Web/sites/slots`).
- A Terraform container app, Cloud Run service, or Kubernetes workload whose
  containers are a `dynamic` block or an expression places one container named
  for the resource with an unresolved image. A `dynamic` block beside plain
  container blocks adds a second container named `<name>.dynamic`. A resource
  with an empty body (`resource "aws_s3_bucket" "b" {}`, in `.tf` or `.tf.json`)
  is placed or listed in `unmapped` like any other resource, and an
  `aws_ecs_task_definition` with no `container_definitions` places one container
  with the image `unresolved:container_definitions`. A `.tf.json` block written
  as an array of objects (`"resource": [{...}]`) reads like the object form.
- A Bicep or ARM container app or container group, or a CloudFormation or Pulumi
  YAML task definition, with no containers or an empty list places one container
  named for the resource with an unresolved image. A second ECS service on a task
  definition another service already runs is listed in `unmapped` by the
  Terraform, CloudFormation and Pulumi YAML readers.
- A Terraform `helm_release` or a Pulumi `kubernetes:helm.sh/` resource declines
  Helm, so the record is refused as `partial-read` instead of drawing the rest
  of the repository.
- Secret markers, including sensitive Terraform variables and values nested in
  unresolved CloudFormation and Pulumi expressions, are redacted in every
  printed field. So is a value resolved from a Terraform variable, a Bicep, ARM
  or CloudFormation parameter, or a Pulumi config key whose name names a
  credential, with or without a secret marker.

### Changed

- `map-deployment` merges a Compose base with its override, or the files a
  tracked `.env` `COMPOSE_FILE` lists, into one environment. The refusal reason
  `layered-compose` is replaced by `compose-not-mergeable:<file>`, which names
  the file with no declared place in a merge.
- Kubernetes compute nodes are one per workload, with the id
  `<environment>/wl-<name>` and the workload kind as detail, instead of one node
  per container with the image as detail.
- The `deployment.json` record gains `relationships` and `unmapped` arrays.

## [0.17.4] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.17.3] - 2026-10-01

### Changed

- Removed `reference/topic-docs.md` and its binding to the repository's topic-docs convention, which no longer exists. Plans, specs and findings live in the pull request body, the linked issue and the memory slice.

## [0.17.2] - 2026-10-01

### Changed

- `map-events` and `map-flow` state their scope: C# is read, and Node, Go, Python, Rust, JVM, Ruby and PHP are declined, so a message or call that exists only in those files is absent from the output.

## [0.17.1] - 2026-09-30

### Fixed

- **`map-landscape`'s `scope-modes.md` links the topic-docs reference by its relative path.** It named `reference/topic-docs.md` through the literal plugin-root token, which the Read tool does not expand in a spoke file.

## [0.17.0] - 2026-09-30

### Added

- `map-containers` reads search-index stores (Elasticsearch, OpenSearch, Azure AI
  Search) from connection configuration and labels them with their technology.
- `map-containers` draws a cited `uses` edge from a deployable to another
  deployable in the same system when a configured base URL or endpoint resolves to
  it. An endpoint that resolves to nothing stays an external reference. Only an
  `http` or `https` URL is an endpoint, and a URL with no port matches a compose
  service declaring 80 for `http` and 443 for `https`.

### Changed

- `redact-connection.awk` takes an opt-in `redact_local_http` for the local HTTP
  endpoint values the new edges read: an http shape may name a bare service name
  or a loopback host and carries its URL scheme in the scheme column, and a `;`
  after the userinfo ends a URL authority for every URL shape, so
  `map-containers` now reads a store URL such as
  `redis://cache.example.com:6379;x`. With it set, a URL whose authority ends at
  an unencoded `?`, `#`, or whitespace with an `@` after it yields no row. A
  caller that does not set it is unchanged. No-leak fixtures cover userinfo,
  query tokens, and a `;` inside userinfo.

## [0.16.1] - 2026-09-29

### Changed

- **`map-landscape` description** fits the 500-character listing target. The trigger `chart our
  repositories` is dropped (`map our landscape` carries the same intent); the other triggers and
  the Skip-when route are kept, and the body is unchanged
  ([#4661](https://github.com/melodic-software/claude-code-plugins/issues/4661)).

## [0.16.0] - 2026-09-29

### Added

- `map-data` reads an Entity Framework chain whose `HasForeignKey` takes a lambda, whose entity
  is configured in an `IEntityTypeConfiguration<T>` class, or whose one-to-many navigations are
  lambdas resolved from the entity classes. Requiredness falls back to the foreign-key
  property's declared type when `IsRequired` is absent, so `int?` is optional and `int` is
  required; an `IsRequired` argument other than `true` or `false` refuses the record. A chain
  still outside the subset refuses the record and names the property on stderr.

## [0.15.0] - 2026-09-29

### Added

- `map-dependencies` reads Node workspaces and `file:`/`workspace:` dependencies,
  Go `replace` and `go.work`, Python path references and uv workspaces, Rust
  workspace members and `path =` dependencies, and Gradle `include` and
  `project(...)` references and Maven `<modules>`, from readers under `lib/`.
  Every edge cites its file and declaration; a manifest shape a reader does not
  handle is reported as `unread-manifest`.
- `dependency-graph.sh` runs every reader whose manifests are present and
  merges them into one record; each node carries its own `ecosystem`.
- `SKILL.md` lists the ecosystems read and the ones declined (Ruby, PHP).

### Changed

- `map-components` no longer counts a stray manifest as a deployable: a project no
  internal edge touches, in an ecosystem no linked project and no .NET project
  shares (a tooling `package.json`, a requirements file). A .NET tree with one
  still charts its host, and the report says how many were set aside.

## [0.14.0] - 2026-09-29

### Removed

- `map-states` and its extractor, renderer, tests, and evals. Its README, config
  reference, `map-landscape`, catalog, and tag references are removed with it.

## [0.13.0] - 2026-09-29

### Added

- `dependency-graph.sh` takes `--generated-on` and `--out`; `map-dependencies`
  writes its record through `--out`. With no `--generated-on`, it and
  `collect-context.sh` stamp the HEAD commit date, so a rerun on one commit is
  byte-identical.
- `map-components`, `map-containers`, `map-context`, and `map-deployment` carry
  verification records for the C4-PlantUML and LikeC4 syntax they emit. Their
  LikeC4 blocks are diffed against goldens under `lib/likec4-golden/` that pass
  `likec4 validate`; C4-PlantUML output is still not run through PlantUML.
- Shared helpers under `lib/`: `config-assignments.awk`, `family-records.sh`
  (the family's record and rendering names), `github-remote.sh` (one
  github.com origin parser), and `record-layout.sh`.

### Changed

- `map-states` fails closed: it refuses Stateless features it cannot draw,
  computes confidence instead of always reporting high, and marks a targeted
  state with no outgoing permit `terminal_inferred`, not a dead end.
- `map-flow` follows a call only through the receiver's declared type, emits
  hops in call order, accepts `Type.Method` and an HTTP verb as the entry, and
  binds a `Map*` route to the handler it names.
- `map-deployment` detects Helm by `Chart.yaml`, refuses a layered Compose base
  and override, recognizes ARM, `*.tfvars`, `*.tf.json`, and `*.tf` as declining
  tools, and validates `--diff` names. The diff reports parameters present in one
  environment only, Kubernetes parameters, ports, and `valueFrom` references,
  labels secret changes `secret-differs`, and lists the kinds it compares.
- `map-containers` excludes test projects from deployables, identifies a SQL
  store by host, port, and database, drops a `FROM` digest, emits one shared edge
  per owner pair, and flags tracked files that differ from HEAD.
- `map-context` draws an external system only for an integration key, reads a
  `.db` or `.sqlite` data source as a local file, and screens actor lines with
  the shared secret detector.
- `map-data` draws one-to-one relations as `||--o|` or `|o--o|`, reads more
  uniqueness declarations, uses the declared referenced column in DBML, replays
  `ALTER TABLE`, and no longer lets an unreadable losing tier block the winner.
- `map-events` resolves dotted type names against enclosing namespaces and
  usings, and scopes a `ReceiveEndpoint` queue to its own block.
- The .NET reference reader reads whole tags, skips commented-out references,
  scans `Directory.Build.props` and `.targets`, and reports tags it cannot read.
  The cycle search runs in linear time.
- Argument hints: `--dialect` on the three C4 skills; `--live` removed from
  `map-data` and `map-deployment`, where it was always refused.
- Descriptions of `map-landscape`, `improve`, `record-decision`, `map-context`,
  `map-components`, and `map-containers` are trimmed to the use case, the
  routing phrases, and the main sibling redirect. The plugin's shared listing
  estimate drops from 6647 to 5364 characters.

### Removed

- `map-components`' `component-graph.sh`. The skill reads `dependency-graph.json`
  or runs `dependency-graph.sh`; a record without a `result` key exits 1.

## [0.12.5] - 2026-09-28

### Changed

- **Argument hints** on `improve` stay inside the 100-character house style
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)).
  Examples, defaults, and flag catalogs that exceeded the budget now live in the skill body.

## [0.12.4] - 2026-09-28

### Added

- Nine `map-*` skills below the landscape rung, each with a tested extractor.
  `map-dependencies` cites .NET `ProjectReference` and `PackageReference` edges
  into `dependency-graph.json` and renders a mermaid flowchart.
  `portfolio-facts.sh` uses the same .NET reader.
- `map-components` renders a C4 component view of one deployable from that
  record. An existing `dependency-graph.json` wins; otherwise the skill runs
  `dependency-graph.sh`, and `component-graph.sh` is the fallback when that
  writer is absent. Optional `component_layers` groups by a declared layering.
  `/architecture:setup` accepts that key.
- `map-events` charts C# MassTransit publish, send, and consume topology as a
  mermaid flowchart, with orphan findings and a finding for each dynamic send.
- `map-flow` traces one C# entry point from cited call sites into a mermaid
  sequence diagram.
- `map-containers` charts deployables and the stores they bind, with credentials
  redacted.
- `map-context` charts one system plus the external systems named in committed
  configuration, with credentials redacted.
- `map-data` draws an entity-relationship diagram from declared schema in
  `diagram_dialect.data`. It does not open a database connection.
- `map-deployment` charts committed Docker Compose and Kubernetes topology per
  environment, with a diff. Every emitted value, the diff included, passes the
  shared connection redactor.
- `map-states` draws one entity from an explicit XState or Stateless transition
  table as a mermaid `stateDiagram-v2`.
- `lib/resolve-diagram-dialect.sh` resolves `diagram_dialect.data` and
  `diagram_dialect.system` from the authoring-formats topic doc.
- `map-landscape`'s thin result and `## Next` name `/architecture:map-components`
  for the modules inside one deployable.
- `reference/config.md` records the operator's dialect decision from #4639: the
  component, context, container, and deployment views read the authoring-formats
  `diagram_dialect.system` (`likec4` or `c4-plantuml`, no default, mermaid
  refused) and draw no picture when it is unset. Flow, events, dependencies, and
  states are mermaid with no key. `landscape_dialect` stays with `map-landscape`.

### Fixed

- `map-dependencies` and `map-landscape`'s `portfolio-facts.sh` no longer build a sed program from
  the scan root, so a directory name cannot run a command through GNU sed's `e` flag.
- The shared redactor treats standalone credential words in a key (`DB_PASS`, `REDIS_AUTH`,
  `ENCRYPTION_KEY`), `key: value` and JSON credential pairs, and token-only URL userinfo as secret.
- The containers, context, data, deployment, events, flow, and states collectors skip tracked
  symlinks.

## [0.12.3] - 2026-09-28

### Changed

- `context/recommendation-basis.md` names the full convention by its path in the marketplace
  repository instead of an org-specific URL.

## [0.12.2] - 2026-09-28

### Changed

- **`improve` grounds a boundary-crossing interface externally.** Design-It-Twice's recommendation
  researches the adopted pattern (official docs first) when the interface crosses a module,
  service, or repository boundary or fixes a published contract, and states a `Basis:`, per the
  [recommendation-basis convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/conventions/recommendation-basis/README.md).
- **Ships `context/recommendation-basis.md`**, a byte-identical copy of the `discipline`
  recommendation-basis contract, since an installed plugin cannot read the repository's `docs/`.
  An unsettled consequential winner is withheld.

## [0.12.1] - 2026-09-28

### Fixed

- **map-landscape identifies a checkout by its github.com origin repository name,
  not the checkout directory (#4554).** `portfolio-facts.sh` and `reference-edges.sh`
  resolve `name` / edge `from` from the origin remote when the host is github.com,
  and keep directory-basename identity only when no github.com origin resolves.
  Two differently named checkouts of the same repository now produce identical
  records. Committed `landscape.json` keys generated from a differently named
  checkout may report one-time drift on the next compare.

## [0.12.0] - 2026-09-28

### Added

- `improve deepening` checks the branch against its base before the scan (`origin/HEAD`, a fetch,
  and a behind count, each its own Bash call) and again before the handoff. A behind branch is
  reported and the user decides whether to bring it current; the skill never merges or rebases.
- Phase 1 sizes the scan fan-out as one subagent per area the scope decomposed into, and names the
  count and areas before dispatching. No fixed default width is stated.
- The candidate artifact ends with a `phase-1.5: downgraded=<n> dropped=<n> corrected=<n>` line, so
  a reader sees the verification gate ran and what it caught.
- A multi-candidate handoff records landing order and why, the files several candidates touch, and
  which candidates depend on another landing first. The skill interviews each selected candidate
  and still implements none.
- The handoff states that a suite skipped for a missing tool is not a pass and a stub is not the
  tool, and that retiring a public name sweeps comments and test assertions as well as call sites,
  keeping passages that record what a past version dropped. The scan briefing carries the same
  skipped-suite rule.

### Changed

- The HTML report groups cards into `Strong`, `Worth exploring`, and `Speculative` bands in that
  order, at every count, with no cap, pagination, or collapsed card.
- `agreed-shape` and `graft-record` are optional in the candidate artifact. A candidate that goes to
  implementation without the interview carries `agreed-shape: skipped: <reason>` instead of an
  empty field.

### Fixed

- The topic-docs binding names the Write tool as the way to create the memory root's `.gitignore`
  guard. A `printf`/`echo` redirect, the obvious shell form, is refused by the `guardrails`
  plugin's write-bypass check.

## [0.11.2] - 2026-09-27

### Fixed

- `render-landscape.sh` and `landscape-record.sh --drift-against` refuse a record that is valid JSON
  but not in the one-object-per-line layout the collector writes (compacted to one line, or one key
  per line). Both read objects by line, so such a record read as empty: the renderer wrote an empty
  landscape, printed `thin=yes` and exited 0, and the drift check reported every repository and edge
  as added. Both now exit 1 with a message naming the layout problem, before writing any artifact or
  printing any drift line. Arrays that are genuinely empty still read as empty, including in a
  compacted record.

## [0.11.1] - 2026-09-27

### Changed

- `improve`'s description is under the 1024-codepoint field cap. Every quoted trigger phrase is still there.

## [0.11.0] - 2026-09-26

### Added

- `render-landscape.sh` prints one summary line on stdout after writing the artifacts:
  `landscape: internal=<i> external=<e> drawn_systems=<s> edges=<n> drawn_edges=<d>
  unresolved_edges=<u> thin=<yes|no>`. A landscape is thin when it draws at most two systems or no
  edges. The artifacts are unchanged byte for byte.
- `map-landscape`'s closing report gains a `Thin result` line that says why a thin landscape came
  back thin and names the remedy that fits: the edge-supplying repository first in `--repos`, a
  larger `--top-external`, `--root` for more nodes, or `/architecture:improve` and
  `/discovery:explore` when the question was how one repository is built inside.
- `## Next` routes a thin result to `/discovery:explore`.

### Fixed

- `reference-edges.sh` treats the `owner/repo` of a github.com origin remote as a self-reference,
  not only `<owner>/<directory name>`. A worktree or a renamed clone of a github.com repository no
  longer charts its own citations as an edge to a phantom second system.
- `reference-edges.sh` reads the subject owner and slug only from a remote whose host is
  github.com. A host that merely contains the string (`evilgithub.com`, or a `/github.com/` path
  on another server), a `file://` URL, and a local or relative path no longer supply an owner or a
  self-reference, and neither does a non-numeric `:` after the host (`github.com:abc/`).
- `reference-edges.sh` resolves the owner of a github.com remote that carries a port
  (`https://github.com:443/`, `ssh://git@github.com:22/`), where the port used to become the owner,
  and of an uppercase host (`https://GITHUB.COM/`), which used to give no owner. `www.github.com`,
  `git@github.com:/owner/repo` and an empty port (`https://github.com:/`) resolve as in 0.10.1.
- `map-landscape` no longer says `--repos` takes edges from every path. Edges come from the first
  path.

## [0.10.1] - 2026-09-25

### Fixed

- `reference-edges.sh` no longer charts `github.com/user-attachments/assets/...` and
  `.../files/...` links (GitHub's attachment-delivery paths for uploaded images and files) as
  `cites` edges to fabricated repositories named `user-attachments/assets` and
  `user-attachments/files`. `user-attachments` joins the reserved-owner list alongside
  `sponsors`, `marketplace`, and the rest of GitHub's own product surfaces.
- `landscape-record.sh --drift-against` no longer gates on a repository's `remote` fact
  changing clone transport (`https://` vs `ssh://git@`). The same checkout reports a different
  origin URL depending on how it happens to be cloned, the same machine-vs-architecture split
  `path` is already dropped for; `remote` is downgraded to a non-gating note instead, like
  `last_touched`, since it is still a useful fact worth keeping in the emitted record.

## [0.10.0] - 2026-09-23

### Changed

- `improve`'s post-report reply leads with the candidate choice waiting on the user, naming the
  top recommendation.
- Scan briefings end with a stopping point: done when the friction checklist is walked, early
  return when a candidate needs code outside the assigned area.

## [0.9.3] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.9.2]

### Changed

- map-landscape scripts: landscape-record.sh and render-landscape.sh select their usage header by comment marker like the sibling collectors, the markdown pipe escaper lives once in the shared awk prelude, portfolio-facts.sh drops dead guards and single-use intermediates, and the test fixture generator emits its last entry without a per-iteration branch. Output byte-identical.

## [0.9.1]

### Changed

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's em-dash gate reads.

## [0.9.0]

### Added

- **`map-landscape`:** a bare invocation now charts the current repository plus every repository its
  tracked files reference, one hop out. `--repos` and `--root` stay as explicit overrides, and the
  working directory is still never walked for nested repositories.
- **`map-landscape`:** `reference-edges.sh` extracts typed, counted edges from one repository's
  tracked files. Each type trusts one syntax: `uses-workflow` a workflow `uses:` step,
  `installs-plugin` a marketplace source, `depends-on` a module path, and `cites` a github.com URL
  or a bare `owner/repo` whose owner matches the subject's own. Every edge carries the files that
  support it.
- **`map-landscape`:** `landscape-record.sh` assembles both collectors into a committed
  `landscape.json` (schema_version 1) and compares a fresh collection against it. The drift report
  names repositories and edges added or removed, facts whose value changed, and cited evidence files
  that no longer exist; `--check` runs the comparison, writes nothing, and exits non-zero on drift.
- **`map-landscape`:** `render-landscape.sh` renders both dialects and the portfolio table from the
  record, so the same record and flags produce byte-identical artifacts. It does only work the
  record decides; prose lives in a `landscape-notes.md` the script appends and never overwrites.
- **`map-landscape`:** `--out <dir>` overrides the declared architecture home for one run, and
  `--remote` / `--remote=all` opt in to facts for referenced repositories that are not checked out
  locally. Both are off by default, and an unflagged run makes no network call.
- **`map-landscape`:** a fixed closing report: artifacts, repositories charted, edges by type,
  unknown count, discovery source, remote state, and drift.

### Fixed

- **`map-landscape`:** the extractor no longer reads this skill's own committed artifacts as evidence.
  Once `landscape.json` was tracked it named every repository it charted, so each run raised every
  citation count by one and listed the record among its own sources, and the drift gate could never
  report clean. The record is now a fixed point: regenerating it twice produces byte-identical output.
- **`map-landscape`:** a drift comparison against a record built with a different remote posture says
  so. A record carrying remote-sourced repositories would otherwise report every one of them as
  removed on a local-only run, because no local collection can produce them.
- **`map-landscape`:** two checkouts sharing a directory basename are reported as an ambiguous
  identity rather than silently matched onto one row.
- **`map-landscape`:** a clean comparison that carries non-gating differences no longer claims the
  record "matches" and then lists what moved.
- **`map-landscape`:** a repository with no resolvable owner is drawn outside every boundary in both
  dialects. An enterprise boundary or group is captioned with an organization, and `unknown` is the
  absence of one.
- **`map-landscape`:** the Structurizr artifact carries a `styles` block for its `External` tag.
  Structurizr removed the internal/external `location` property, so the tag is the only carrier left
  for that fact, and without a style it rendered nothing.
- **`map-landscape`:** repository-controlled text can no longer break out of the string literal it
  is written into. A target framework is read out of a manifest with only XML tags stripped, and a
  raw quote is legal there; the renderer wrote it straight into a quoted `System(...)` or
  `softwareSystem` string, so a crafted value could splice arbitrary diagram syntax into a committed
  artifact. Values are now decoded out of the record and their delimiters replaced for the target
  grammar, and a pipe is escaped before it lands in a portfolio-table cell.
- **`map-landscape`:** two repository names differing only in punctuation, `a-b` and `a_b`, no
  longer collapse onto one diagram identifier. Both dialects declared the system twice and pointed
  every relationship at whichever declaration won; an alias already handed out is now suffixed.
- **`map-landscape`:** a quoted `uses:` scalar is read. `uses: "owner/repo/.github/workflows/x.yml@v1"`
  left the opening quote on the owner segment, which failed the character check and dropped the
  edge without a word, so a repository writing ordinary quoted YAML charted an incomplete graph.
- **`map-landscape`:** a checkout on disk is no longer a claim of ownership. Every locally collected
  repository was marked internal whatever its owner, so a third-party checkout was drawn inside an
  enterprise boundary while the edges to it said external. The record now names its `subject_owner`,
  resolved by the edge extractor so the nodes and the edges cannot disagree, and a cross-owner
  checkout renders as an external system with its probed facts intact. It is drawn whatever
  `--top-external` says: that cap trims the tail of repositories a run only read about.
- **`map-landscape`:** `--remote` reaches the record. It recorded only a status string, so fetched
  facts had nowhere to land and every referenced repository stayed factless however much was
  fetched. `landscape-record.sh --remote-facts <file>` merges them, a local checkout winning
  outright over an entry of the same name, and an `archived` repository is marked in the node
  description and the portfolio row as the remote-facts contract already promised.

### Changed

- **`map-landscape`:** relationships are the extractor's output rather than the model's judgment.
  An edge is drawn because a script matched a string in a tracked file, and its label is the edge
  type and reference count.
- **`map-landscape`:** an other-owner repository renders as an external system and is read-only in
  every mode. Nothing is written to it, and nothing is fetched from it unless `--remote=all`.
- **`map-landscape`:** the description leads with single-repository-plus-references, and routes
  module-level questions, fleet hygiene, organization settings, and in-repo doc drift to the skills
  that own them by name.
- **`map-landscape`:** `portfolio-facts.sh` separates runtime scope from development scope. The
  record gains `tooling` and `dev_dependencies` beside `runtime` and `dependencies`, each with its
  own evidence; `target_framework` follows the primary runtime only. Cache and build dot-directories
  are pruned from the manifest index, the CI and container config directories are kept, and every
  manifest under a dot-directory is pinned to development scope. A manifest whose only dependency
  section is `devDependencies` reports tooling rather than a runtime, and a root-level manifest now
  beats a deeper one instead of whichever sorted first. The portfolio table gains a `Tooling`
  column.

## [0.8.7]

### Fixed

- **`lib/resolve-convention-home.sh`:** synced from claude-config. A UTF-8 BOM immediately before
  the BEGIN marker is stripped when scanning the marker line, so a Windows-authored pointer region
  still resolves.

## [0.8.6]

### Changed

- **`reference/config.md`:** maps this plugin's `landscape_dialect` (C4 system landscape from
  `/architecture:map-landscape`, mermaid default) against `authoring-formats`'s
  `diagram_dialect.system` (opt-in C4 container view from `/planning:design`, no default). The two
  keys stay separate. The mermaid-C4 experimental record and recheck trigger stay in
  authoring-formats; this document cites that record instead of adding a second stamp (#3910).
  The shared trigger also fires when mermaid documents a dedicated landscape type, and
  `map-landscape` points at this document rather than carrying its own dated stamp.

## [0.8.5]

### Added

- **`map-landscape`, `setup`**: a `## Next` section naming the skill that normally runs after
  this one, in the mention-only shape the skill-body rule describes.

## [0.8.4]

### Fixed

- Restored the landscape and ADR capabilities in the plugin description that main already shipped,
  so the catalog names every skill this plugin still carries.

## [0.8.3]

### Changed

- **improve:** the inert `shell: bash` frontmatter key is dropped, since no injection remains in the file (prompt-audit follow-up F12).
- **reference/topic-docs.md:** the contract pointer is the raw markdown URL again (the blob view with a section anchor is not fetchable at run time), and the slug derivation accepts a scan focus named in conversation as well as in the arguments (prompt-audit follow-up F2).
- Point the improve gather block at the dated composition record (prompt-audit follow-up F6)

## [0.8.2]

### Changed

- improve: the HTML report points at the rendered-views security baseline (`docs/conventions/rendered-views/README.md`, "Security baseline") and repeats its rules once, in Phase 2 of `actions/deepening.md`, in place of the escaping and no-remote-runtime wording that was spread across `actions/deepening.md` and `research/deepening/html-report.md`. `html-report.md` keeps the two report-specific additions: which strings count as repository-derived (now naming the scaffold's `<title>`), and no `<script>` inside SVG (#3609).
- improve: another repository's files are not rendered to HTML until the rendered-views escape helper ships (the baseline's third bullet, the same carve-out `visualization:visualize` carries): a scan of a repository that is not the user's own delivers the durable candidate artifact and says in one line why no page was produced. Stated in Phase 2 of `actions/deepening.md` and in the SKILL.md "does NOT do" list (#3609).
- improve: the repeated baseline passage in `actions/deepening.md` carries a `contract-restatement` marker for the `rendered-views-security-baseline` clause, so `scripts/check-contract-clause-coverage.py` fails when the copy drifts from the convention (#3609).
- improve: the durable candidate artifact is written whether or not an HTML report was produced, matching the third-party-repo carve-out that skips HTML.

## [0.8.1]

### Fixed

- **`map-landscape` no longer fabricates an `owner` from a local-path remote.** A git remote is
  often a plain filesystem path, and `portfolio-facts.sh` stripped its first segment as if it were a
  hosting account: `/srv/code/platform/billing` reported owner `srv`, and `file:///opt/mirror/repo`
  reported `opt`. Both were emitted with `evidence.owner: "origin remote URL"`, so a fabricated
  fact carried a citation, which is worse than the wrong value alone. `remote_owner` now requires a
  host (a `scheme://host/...` authority, or the scp-style `host:owner/repo`) and returns `unknown`
  for every path form. The contract's rule is `unknown` for anything underivable, never a guess.
- **`map-landscape` reads the top-level `dependencies` even when a nested member shares its name.**
  The package.json reader sought the first literal `"dependencies"` in the byte stream, so a
  `pnpm.overrides.dependencies` block appearing earlier in the file shadowed the real one and the
  portfolio listed the override's pins as the project's dependencies. The reader now locates the
  member by position with a container stack rather than by text search.
- Regression cases for both, plus assertions for `path` and for the absent-owner citation.

## [0.8.0]

### Added

- `record-decision`: records one architecture decision into whatever ADR convention the consuming
  repository already has. It discovers the directory, numbering scheme and record shape in use and
  writes exactly one record that follows them; where no convention exists it names what it searched,
  offers common shapes, points at the upstream template catalog by URL, and writes nothing until the
  human chooses. Ships seven eval cases over three fixture trees.
- `reference/adr-discovery.md`: the plugin's single ADR discovery ladder (declared, then existing
  directory, then none) plus the numbering and shape inference rules, read by both skills.

### Changed

- improve: `actions/deepening.md` points at `reference/adr-discovery.md` instead of carrying its own
  inline directory list. The declared-location-first rule is unchanged.

## [0.7.0]

### Added

- **New skill `map-landscape`** (`/architecture:map-landscape`): a C4 System Landscape plus an
  application-portfolio table over a discovered set of repositories. Nothing here answered "what
  systems does this organization have, who owns them, what do they run on, and how do they relate":
  the fleet-hygiene plugin discovers repositories but feeds cleanup, and `improve` works inside one
  codebase. Discovery is argument-selected. `--repos` charts exactly the listed repositories with no
  discovery at all; `--root` delegates bounded discovery and canonical-checkout resolution to
  `/repo-fleet-hygiene:audit --plan-file` when that plugin is installed, filtering the plan's
  `repositories[]` to the requested roots because that collaborator's configured scope is additive,
  and otherwise falls back to an announced bundled walk. Neither argument stops and names both
  forms; the session's working directory is never scanned. Facts come from the tested
  `scripts/portfolio-facts.sh` (owner from CODEOWNERS then the remote's owner segment, never a
  commit author; runtime, target framework, dependencies capped at 25, and a local-HEAD
  `last_touched`), with `unknown` carried through rather than guessed. Relationships are model
  judgment behind a hard evidence rule: an edge exists only where a fact in the source names the
  target, and the matched string IS the edge description. Output is `landscape.dsl` with a
  `systemLandscape` view under the `structurizr` dialect, or `landscape.md` with a `C4Context`
  block under `mermaid` (mermaid ships no landscape diagram type and marks its C4 syntax
  experimental, an asymmetry the skill states rather than papers over), plus `portfolio.md`.
- **New skill `setup`** (`/architecture:setup`): the plugin's consumer-configuration surface, a
  convention doc at the consumer's convention home under the config-cascade expression doctrine.
  `check` is read-only and reports PASS/FAIL/INFO with one remediation line per FAIL, covering a
  missing pointer line, a resolved home with no topic doc, and an unknown key or value. `apply`
  converges exactly two artifacts, the marked `convention-home` pointer region and
  `<home>/architecture/README.md`, idempotently, proposing inferred values and waiting when
  arguments are incomplete, running non-interactively when `home=`, `architecture_dir=` and
  `landscape_dialect=` are all supplied, and re-reading from disk to report the stored values it
  observed. `architecture_dir` has no default on purpose: guessing a directory would write two
  generated files into a tree nobody asked for, so an undeclared and unconfirmed value stops
  `map-landscape` instead. No retired layers; this surface is new.
- `lib/resolve-convention-home.sh`, vendored through `scripts/sync-resolve-convention-home.sh`, and
  `reference/config.md` documenting the two keys.

## [0.6.10]

### Changed

- improve: the Phase 1.5 reproduction rule is stated without the anecdote of the run that motivated it, in SKILL.md and `actions/deepening.md`; the Gotchas preamble frames the entries as rules, not an incident log; the hot-spot step names the repository-context list this skill gathers instead of a pre-computed block it no longer has; the scan briefing drops the prior-audit finding id and the "instead of Phase 2" contrast; the description drops two phrases that restate 'improve architecture'.
- improve: `research/deepening/html-report.md` describes badge colors, the files list, band shapes, module labels, and the accent palette in the terms the scaffold's own `<style>` block defines instead of Tailwind classes and colors it never ships; the wins bullet drops its word count; the tone line states the goal instead of banned phrases; the round-trip sequence advice moves from Tone into a sixth diagram pattern with a way to build it under the inline-SVG rule.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1 (docs/specs/prompt-audit-skills-2026-09.md).

## [0.6.9]

### Fixed

- **`improve`:** the git pre-compute lines moved out of `## Pre-computed context` into a "Repository
  context. Gather first" body section of individual Bash calls, one command per call, each `head`
  bound kept inside its command and a failure read as an unknown value. The harness composes a
  skill's whole pre-compute block into one shell invocation, and a worktree-isolated session refuses
  a git-bearing compound command, which blocked these skills from loading inside a worktree. Same
  shape as the worktree skill's fix in #1619. Non-git pre-compute lines stay where they were.

## [0.6.8]

### Changed

- **`improve` skill-listing entry tightened.** It was among the marketplace's ten largest listing
  entries. The description now sets off the friction examples and the cross-dimension routing
  clause in parentheses instead of em dashes while keeping every quoted trigger phrase and the
  `Skip when` disambiguation. Claude Code truncates the combined `description` and `when_to_use`
  text at 1,536 characters in the skill listing, and the shared listing budget scales at 1% of the
  model's context window, so every character an entry spends is a character another skill's
  description cannot. Hook-performance program, phase 6 (skill listing budget).

## [0.6.7]

### Changed

- **Dynamic-context probe fallback made reachable.** The working-tree-status injection piped its
  probe into `head` before `||`, so the fallback could never run and a failed probe rendered an
  empty string under a label that reads as a clean tree. The fallback now sits in a brace group with
  the probe and the cap applies outside it. Whole-repo extract-ssot sweep.

## [0.6.6]

### Changed

- **`improve`'s five `research/deepening/` files are reachable in one hop from the hub.** They were
  reachable only through `actions/deepening.md`, which put required reading two levels from
  `SKILL.md` while the citing line calls the target load-bearing for scan quality. A
  `Reference index. Load on demand` section now links each of the five directly, with a read
  condition per row; `actions/deepening.md` keeps all six of its own citations, so a reader arriving
  mid-chain loses nothing. Docs-hygiene sweep, L2-progressive-disclosure.

## [0.6.5]

### Changed

- **Repo-wide `/ai-slop:audit fix` pass (#3359).** The deepening research files
  legitimately carry flagged vocabulary: `html-report.md` quotes the banned phrase
  its tone rule forbids (now covered marker-free by the detector's quoted-span
  exemption, ai-slop 0.4.0), and `interface-design.md` plus `vocabulary.md` use
  "leverage" as the lens's defined term, closed by the consuming repo's
  `rule_allowed_paths` config entry rather than per-line markers.

## [0.6.4]

### Changed

- **Instruction-surface de-slop (#2891, architecture cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change.

## [0.6.3]

### Changed

- Normalized fleet-wide framing this plugin restates (cross-vendor advisor
  fallback, untrusted-content posture, attribution/idiom prose, as touched) to the canonical
  SSOT wording, operable text kept inline with provenance-only citations (#2698).

## [0.6.2]

### Fixed

- **The `graft-record` field now has a writer.** 0.6.0 added `graft-record:` to the durable
  candidate schema in `skills/improve/actions/deepening.md` and told the Design-It-Twice research
  file that the record "travels into `agreed-shape`". No step ever wrote it: the Handoff step
  named `status` and `agreed-shape` and stopped. A schema field nothing fills is a field that is
  always empty, so the left-behind half of a graft survived nowhere, and that is the half that
  stops a later explorer re-proposing a shape this exploration already weighed and dropped. Handoff
  now fills it in the same edit, and states that it is a sibling field rather than part of
  `agreed-shape` and that this is the only step that writes it.
  `skills/improve/research/deepening/interface-design.md` said the record "travels into
  `agreed-shape`", the wrong field, since the record is that field's sibling. That sentence is
  replaced rather than annotated: leaving it standing beside the correction would have shipped a
  file that names two different destinations for one record. It now names the Handoff step and the
  moment it runs.
- **Declared correction inside the released 0.6.0 body.** That entry read "the five-part schema was
  pinned in three places"; the eval pins it in two: the `expected_output` line and the
  subagent-brief expectation. Corrected in place under the changelog contract's sanctioned form for
  released bodies: the heading is untouched, and the edit is named here and in the PR body.

## [0.6.1]

### Changed

- **`improve`: the glossary hand-offs name the Skill tool (#3002).** Both
  `/domain-driven-design:curate-language` invocations now say "via the Skill tool": the
  interview-loop table row and the deepening action's "new concept or sharpened term" step. Wording
  only; presence gates and fallbacks unchanged. Follows the invocation-mode rubric's cross-skill
  phrasing rule, now unconditional after the fleet sweep.

## [0.6.0]

### Added

- **`improve` Design-It-Twice: a sixth return part, a read of the spread, and a graft record.**
  Three additions to the deepening interview's Design-It-Twice mode, absorbed from an upstream
  skill this marketplace decided not to ship (`docs/upstream/cursor-pstack.md`, the `arena` row).
  (1) Each subagent's structured result gains **rejected shapes**: the alternatives that design
  considered and turned down, each with its `rejected-reason`, deliberately reusing the field name
  the durable candidate artifact already carries so one vocabulary covers both. Without it a
  design's structure reads as principled and accidental alike, and a reader grafting from it cannot
  tell which. The part is fenced: it never travels into a fresh-eyes dispatch, because the
  delegation contract hands a reviewer the artifact and not the story, and importing the author's
  reasoning re-imports the bias the fresh context exists to remove. It is safe in this flow only
  because the step-3 comparison is done by the parent, which already holds that reasoning; the
  fence names adding an independent judge as the trigger to stop it at the parent.
  (2) **Read what the spread itself tells you**: a new step-3 section splitting three readings of
  the fan-out's disagreement. Convergence *despite* orthogonal constraints is a stronger consensus
  signal than agreement between same-brief candidates, precisely because this fan-out was built to
  prevent it. Shape-divergence is the designed null result and never a reason to re-frame. The
  orthogonality is deliberate, so a rule that fired on it would fire on every healthy run.
  Assumption-divergence about callers, invariants, or ordering is the real signal: those designs
  answered different questions, which means step 1's framing left those facts open, and choosing
  between the returns would be picking a question rather than a design.
  (3) A proposed hybrid now carries a **graft record**: what was taken from which design, and what
  was considered and left behind with its reason. The record travels into `agreed-shape` when the
  shape is grilled. The durable candidate schema in `actions/deepening.md` gains a matching
  `graft-record:` field; without it the ledger would live only in conversation prose and evaporate.
  Evals updated: the five-part schema was pinned in two places.

## [0.5.4]

### Changed

- **`improve`: cross-dimension improvement asks now route to `/improvement:find` in the listing
  description.** The new `improvement` plugin's finder claims the general "what should we improve" /
  "find improvements" / "highest-impact improvement" asks, and one-sided boundaries cannot resolve an
  auto-invocation race. Both descriptions must route. The Skip-when clause now hands a
  cross-dimension or evidence-driven ask to `/improvement:find` and names this skill as the
  single-lens architecture-depth pass, mirroring `improvement:find`'s own Skip-when, which hands
  single-lens architecture deepening here. Every base trigger phrase is preserved verbatim
  ('what should we improve' moved into the routing clause, still quoted); guarded by the
  skill-quality trigger-continuity check. Description-only, with no body or behavior change.

## [0.5.3]

### Changed

- **The binding's Guards section now defers on invalid roots as well as stating the guard.** It said
  the self-ignore guard "applies on first write (verify-or-create `.gitignore`)" and named none of
  the roots at which the contract says the guard does **not** run, so a reader landed on text
  reading as unconditional, including for the no-project-root default where this plugin's memory
  writes go. The section now states that such roots exist and points at the convention's "Runtime
  guards" for them, **enumerating none**: a second copy of the list is how one rule ends up stated
  several ways.

## [0.5.2]

### Fixed

- **The `improve` Gotcha now states why `${CLAUDE_PLUGIN_DATA}` is wrong for per-project artifacts
  beyond substitution mechanics** (#2207).

## [0.5.1]

### Fixed

- **The `improve` Gotcha no longer asserts `${CLAUDE_PLUGIN_DATA}` cannot substitute in skill content
  (#2207).** The plugins reference puts skill and agent content in the "anywhere the placeholder
  appears" row (<https://code.claude.com/docs/en/plugins-reference>, Environment variables, fetched
  2026-08-12). The operative rule is unchanged: never store the durable candidate artifact there;
  even resolved it is plugin-global and collides per-codebase candidates across projects. The 0.3.6
  changelog entry's wording is preserved per
  [upstream-drift](https://github.com/melodic-software/claude-code-plugins/blob/0b63a6277852b3446dc098a96f567e7b0db77b12/docs/conventions/upstream-drift/README.md).

## [0.5.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command. The
  slash-command picker then echoed that back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.4.4]

### Added

- **`improve`: YAGNI scoping filter opens the deepening scan.** Phase 1 now decides *where* to
  look before looking: a user-named direction scopes the scan outright; otherwise the recent
  commit history's hot spots pull attention first (the pre-computed context now ships 20 recent
  commits instead of 10), widening the net only when changes are scattered. The chosen scope
  feeds each scan subagent's assigned area, which previously had nothing choosing it.
  (Mechanism from upstream mattpocock/skills `improve-codebase-architecture` v1.2; registry:
  the marketplace repository's `docs/upstream/mattpocock-skills.md`.)

## [0.4.3]

### Changed

- **`improve`: listing description tightened (1,057 → 900 chars).** Trimmed the explanatory
  prose from the frontmatter `description` toward the shared skill-listing budget
  (claude-code-plugins#2022, option 2). Every single-quoted trigger phrase is preserved verbatim
  (skill-quality check 3); the scan-present-pick process and lens model are unchanged in the body.

## [0.4.2]

### Changed

- The deepening HTML report resolves its output location through the
  topic-docs **ephemeral tier** rather than an unqualified "OS temp
  directory": one file per run through the platform's temp API, resolved
  deterministically and never branched on an injected scratchpad path or
  `CLAUDE_JOB_DIR`. The executable Phase 2 step in `actions/deepening.md`
  carries the rule, not only the format reference. That step is what
  `/architecture:improve deepening` actually follows. Its `mktemp` form is
  now a positional absolute template naming a run **directory**
  (`mktemp -d "${TMPDIR:-/tmp}/deepening-review-XXXXXX"`, with `report.html`
  written inside), replacing the `--tmpdir` / `-t` examples: `--tmpdir` is
  GNU-only, `-t` is deprecated there, and a bare relative template creates
  the report in the current working directory, the consumer's repository.
  The directory form is required rather than cosmetic: BSD `mktemp` on
  macOS substitutes only **trailing** `XXXXXX`, so the file template that
  appended `.html` after the placeholders could not create the report on
  macOS at all. A directory keeps the placeholders trailing while still
  giving the report a meaningful filename. See
  `docs/conventions/topic-docs/README.md` §"The ephemeral tier".

## [0.4.1]

### Added

- Deepening lens: ADRs now get the same discovery discipline as the domain
  glossary: honor a project-declared decisions location, else walk a short
  ladder of common homes (`docs/adr/`, `docs/decisions/`, `.adr/`, …) from the
  examined directory up to the repo root, instead of one shallow glob that
  missed most layouts (F6).
- Phase 3 interview loop: validate an exemplar call site by reading it before
  locking the deepened shape around it. An exemplar chosen from memory can turn
  out not to fit; search for one that does rather than shaping the interface
  around the wrong site (audit appendix).
- `improve` skill: a `## Gotchas` surface recording the observed failure history:
  the `${CLAUDE_PLUGIN_DATA}` artifact-path trap (F1) and the unverified
  scan-claim shipping risk that Phase 1.5 now guards (F2) (F5).

Declined (F5, with evidence): the audit's markdownlint failures (MD041/MD013/
MD060) do not reproduce under this repo's `.markdownlint-cli2.jsonc`. All three
are disabled there, and `markdownlint-cli2` over the skill reports 0 issues.
Docs-only + discovery guidance; no behavior change to the scan/verify/report
pipeline. Follow-up to the SW2030 consumer audit of 0.3.5 (#1158).

## [0.4.0]

### Added

- Deepening lens: canonical scan-subagent briefing template
  (`research/deepening/scan-briefing.md`): vocabulary primer, friction checklist,
  dependency categories, both badge-acceptance heuristics, and a per-candidate
  return schema (incl. `shallow-signal` and `runtime-claim` fields). Phase 1 now
  briefs every scan agent from it, so scan quality no longer varies run-to-run and
  confidence is calibrated against the acceptance heuristics at scan time rather
  than arriving only at report time (F3, F4).
- Deepening lens: a verification gate (Phase 1.5) between the scan and the HTML
  report. Every `Strong`-badge candidate has its `shallow-signal` reproduced, and
  every runtime-bug / dead-code claim is checked against the actual code, before it
  reaches the user-facing report, closing the gap where an overstated scan claim
  shipped with the report's authority (F2). Phase 2 opens with an explicit re-badge
  against the two acceptance heuristics plus the verification result. The durable
  candidate artifact gains a `shallow-signal` field so the verified evidence
  survives the handoff.

Pure-ADD extension: existing phase contracts and vocabulary discipline are
unchanged. Minor version bump: new capability, no behavior removed. Follow-up to
the SW2030 consumer audit of 0.3.5 (#1157).

## [0.3.6]

### Fixed

- Deepening lens: the durable candidate artifact's default location no longer uses
  `${CLAUDE_PLUGIN_DATA}`. That token does not substitute in skill markdown content
  (it is a path substitution for hook/monitor commands and MCP/LSP server configs
  only), so consumers following the default literally wrote to an unexpanded
  `${CLAUDE_PLUGIN_DATA}/…` directory; and even resolved it points at the
  plugin-global data dir, colliding per-codebase candidates across projects. The
  artifact now resolves through the marketplace topic-docs convention via a new
  `reference/topic-docs.md` binding: memory tier,
  `<memory_dir>/<topic-slug>/deepening-candidates-<timestamp>.md` (default
  `.work/<topic-slug>/`, self-ignored: scan output cannot leak into git
  history), honoring the consuming repo's `.claude/topic-docs.yaml` or declared
  working-docs convention first. Eval #1 and the README persistence note
  updated to match. (#1156; topic-docs routing per PR #1160 review)

## [0.3.5]

### Changed

- Skills with `!` dynamic-context injections now declare `shell: bash` explicitly, per
  the pinned precompute convention: bash-only pipelines must not fall through to a
  PowerShell host.

## [0.3.4]

### Changed

- Documentation-only: the License section now states the plugin's own MIT
  license inline and no longer points at a `LICENSE` file at the repository
  root, which an installed consumer running from the isolated plugin cache
  cannot reach. No behavior change.

## [0.3.3]

### Changed

- Cross-plugin invocation tokens updated for the fleet naming-grammar wave
  (`/domain-driven-design:curate-language`); behavior unchanged.

## [0.3.2]

### Changed

- Soft references to the moved vocabulary skill now invoke `/domain-driven-design:curate-language` (was `/planning:domain-modeling`). Version bumped so existing installs receive the retargeted references.

## [0.3.1]

### Changed

- Deepening now delegates resolved vocabulary to `/planning:domain-modeling` when that skill is
  available, while retaining a discovery-first consumer-owned fallback when it is unavailable.

## [0.3.0]

### Changed

- Renamed the plugin `improve-architecture` → `architecture` and its skill
  `improve-architecture` → `improve`; the invocation is now `/architecture:improve`. Existing
  installs migrate automatically through the marketplace renames map.

## [0.2.0]

### Added

- **Design-It-Twice exploration mode.** The deepening interview loop gains a named branch for
  exploring alternative interfaces on the selected candidate: frame the problem space (constraints,
  dependency categories, an illustrative sketch that is explicitly not a proposal) and show it to the
  user, fan out 3–4 parallel subagents each under a deliberately orthogonal design constraint
  (minimal interface, maximum flexibility, optimize the common caller, ports and adapters when
  cross-seam dependencies warrant), present the structured five-part designs sequentially, compare on
  interface depth/leverage, locality of change, and seam placement, and close with an opinionated
  recommendation. A hybrid is allowed. Grounded in Ousterhout's design-it-twice principle.
- **Two-adapter rule in candidate evaluation.** An abstraction or port earns its existence only with
  two real consumers/adapters; a candidate whose value hinges on a one-adapter abstraction is
  speculative indirection and is badged `Speculative` at best.
- **Deletion test as candidate acceptance heuristic.** A deepening candidate earns a strong badge
  only if a future maintainer, finding the module gone, would rebuild it substantially the same way.
  Otherwise the module boundary is arbitrary and the candidate is weak.
- **Eval for the exploration mode.** A fourth eval asserts the branch frames before designing, fans
  out orthogonally-constrained subagents, compares on the three axes, and ends with a strong read
  rather than a menu.

## [0.1.3]

### Fixed

- **Model invocation re-enabled.** `disable-model-invocation` in the `improve-architecture` skill's
  frontmatter is flipped back to `false`. The migration flipped it to `true`, silently disabling the
  automatic triggering the skill's description advertises ("Use when: 'improve architecture', 'find
  deepening opportunities', …"). The pre-migration original set `false`, and no rationale for the
  flip exists anywhere. With this fix the skill again triggers automatically when a request matches its
  description, in addition to explicit `/improve-architecture` invocation.
