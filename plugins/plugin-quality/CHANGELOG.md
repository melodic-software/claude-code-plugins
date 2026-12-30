# Changelog

All notable changes to the `plugin-quality` plugin.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project
adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.1.10] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/prerequisites.mjs`.

## [1.1.9] - 2026-12-28

### Changed

- Switch `auditor` from `model: opus` to `model: inherit`. `/plugin-quality:audit` passes `model: opus` when the session runs on a weaker model, so an audit still runs at `opus` or stronger and a stronger session is not capped.
- Read a packet file back only when a formatter notice fires for it, since `markdown-format` now skips plugin data paths. The packet contract says that a silent third-party formatter's first rewrite goes undetected.

## [1.1.8] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [1.1.7] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/context-zone.fixtures.mjs`, `lib/docs-cache-notes.sh`, `lib/docs-lookup-procedure.md`, `lib/prerequisites-manifest.mjs`, `lib/prerequisites.mjs`, `lib/read-verification.sh`.

## [1.1.6] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/references/config-locations.md`, `lib/resolve-convention-home.sh`.

## [1.1.5] - 2026-12-25

### Changed

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- Support `lib/references/<topic>.md` resolution in `collect-standards.sh` ahead of `docs/contracts/` and update tests.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

### Fixed

- The issue house style is also found in a repository that names its standards repository in `automation.json` (`conventions.standardsRepository`), not only in `docs/conventions/source-control.yaml`.

## [1.1.4] - 2026-12-24

### Changed

- The standards audit finds the convention home without a temporary folder.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The auditor agent links the docs reading rules at their new place.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- Move the section scan of `docs-cache.sh` to `docs-cache-sections.awk` and its note query to `docs-cache-notes.jq`. Commands, output and exit codes are unchanged.

- The larger awk, jq, Python and Node programs that shell scripts carried inside quotes now ship as files beside those scripts; what the scripts print and how they exit stays the same.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [1.1.3] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [1.1.2] - 2026-12-23

### Changed

- The packet seal starts fewer helper processes. Its output and exit codes are unchanged.

## [1.1.1] - 2026-12-23

### Changed

- The retired-convention check starts far fewer processes while it reads its manifest. Its output is unchanged.
- The repository root check starts fewer processes for paths that are already lower case. Its result is unchanged.
- Fetching upstream docs pages starts fewer processes and reads the page index once per run. The results are unchanged.

## [1.1.0] - 2026-12-23

### Changed

- `/plugin-quality:audit` keeps one review pass over its findings. Step 5 no longer runs `review:fanout` or `review:quality-gate`, the second check against official docs (the auditor already checks each claim in step 2), or the read of the current model's guidance. The evidence and category checks, `skill-quality:check` for a skill, and the fresh-context attempt to refute each finding stay, and the `verification` level still governs that attempt.
- Step 5 researches only the findings the auditor left as open questions. One call per finding stays the default, and one batched pass is still allowed for two or more. A finding whose checked `tier-0` or `tier-1` record from the auditor supports both its claim and its suggested change is not researched again, and that record can make the change `agent-ready`.
- Whether a suggested change needs to exist, and whether a smaller one covers it, is now answered in the step 4 contract at every effort level, not only at `high` and above.

### Removed

- The audit no longer looks for a compaction marker in `~/.claude/context-guard/`, the directory the `context-usage` plugin used before its rename. The `context-usage` changelog says how to move that directory by hand.

## [1.0.36] - 2026-12-23

### Removed

- The context-zone reader reads snapshots only from `~/.claude/context-usage/`, no longer from `~/.claude/context-guard/`, which the `context-usage` plugin used before its rename. If you still run that plugin under its old name, install `context-usage@melodic-software` in its place; until then the zone reads as unknown.

## [1.0.35] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [1.0.34] - 2026-12-21

### Changed

- Synced shared `lib/` `html2md.py` with canonical Ruff cleanups.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [1.0.33] - 2026-12-20

### Changed

- Reword agent descriptions from dispatch-exclusivity claims to intent wording (`Written for ...`).

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

## [1.0.32] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- Sync shared `lib/check-retirements.sh` with machine-scope allowlist, containment checks, and explicit `--apply` support; no change to this plugin's retirement records.

## [1.0.31] - 2026-12-19

### Changed

- Shared `html2md.py`, `yaml-subset.mjs`, `setup-apply.mjs`, `media_captions.py` synced to escape raw invisible Unicode codepoints; no functional change.

## [1.0.30] - 2026-12-19

### Changed

- Test suites resolve the binaries they put in a tool folder past Claude Code's rm stand-in, so they no longer hang when run from an agent shell; adds the shared `real-tool.sh` test helper. No runtime change.

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- `docs-lookup-procedure`: the fetch step removes its output directory in the same call unless a read page was not cached, so fetch directories no longer pile up in temp.

## [1.0.29] - 2026-12-16

### Fixed

- The Windows install hint for Python names `Python.Python.3.14` in place of the outdated `Python.Python.3.12`.

## [1.0.28] - 2026-12-16

### Changed

- Skill wording: bare "never" and "do not" lines now state the positive rule with its scope, so the model reads the exception the rule meant rather than an absolute ban, without loosening any rule.

- The `report` skill line "Never restate this schema in your report." now reads "Fill the schema's fields; leave the schema text itself out of the report." The three `report` copies stay byte-identical.

## [1.0.27] - 2026-12-14

### Changed

- The shared docs lookup (`fetch-docs.sh`, `docs-cache.sh` and its procedure, where this plugin carries them) honors `Retry-After`. A page answered with HTTP 429, or 503 with `Retry-After`, is asked again at most 3 times: after the time the header gives, in seconds or as an HTTP date, or after a short jittered backoff when the header is missing or unreadable. A page whose `Retry-After` is over 60 seconds is not asked again in that run. `--max-retry-wait <seconds>` bounds the waits of a whole run. The manifest record of each page adds `retry_after`, the raw header, and `retry_wait_seconds`, the total seconds waited.

## [1.0.26] - 2026-12-14

### Changed

- **`auditor` agent: its final message is the `plugin-quality:report` block**, with counts per severity and category, the grounded-findings file and the top findings. When both packet names are refused it opens with `PACKET WRITE REFUSED: full findings inline` and gives the complete findings.

## [1.0.25] - 2026-12-13

### Fixed

- **`auditor` agent: the sentence on why it holds Write is whole again.** It now says the heavy-zone contract depends on the agent persisting its own findings so the main thread can stay summary-only; the words naming what it persists had dropped out.

## [1.0.24] - 2026-12-13

### Fixed

- `lib/config-root.sh` `resolve` now returns the git toplevel of `CLAUDE_PROJECT_DIR` (of the current directory when that is unset), else that directory itself, instead of `CLAUDE_PROJECT_DIR` verbatim, so a session started in a repository subdirectory reads the team layer from the repository root.

## [1.0.23] - 2026-12-09

### Changed

- The report return contract keeps the 4,096-byte ceiling on a returned message and no longer states a 3,400-byte target.

### Fixed

- The verification level reader labels its invalid-value fallback as the floor for an invalid or unparsable value, not the default.

- `/plugin-quality:audit` runs moderate dispatch when no fresh context snapshot exists, with a notice; `zone_behavior: always-conservative` forces the heavy row with its own notice.

## [1.0.22] - 2026-12-08

### Fixed

- `/plugin-quality:audit`'s evidence-packet reference describes `markdown-format` as the per-edit `PostToolUse` hook on `Write|Edit` it registers, not a `PostToolBatch` hook.

## [1.0.21] - 2026-12-08

### Fixed

- The plugin's copy of the `report` return contract (`skills/report/SKILL.md`) is synced from discovery: the parent now writes the artifact's verification line from the verifier's grade rather than its run verdict.

## [1.0.20] - 2026-12-08

### Fixed

- Audits now record their research sources and draft ledgers inside the evidence packet, so the category collector stops rejecting tier-0 and tier-1 findings. Setup check and the config reference also cover the resolver's declined and not-applicable exits, and the local fallback writes item.md inside the packet.

## [1.0.19] - 2026-12-07

### Changed

- Synced shared `context-zone.fixtures.mjs` constant cleanup for enforcing `no-magic-ids` with no behavior change.

## [1.0.18] - 2026-12-05

### Changed

- The audit context-gate and the setup context-usage probe describe `scripts/context-zone.sh` as a generated copy of the shared `lib/context-zone.sh` reader: it prints the zone the context-usage module published, and `unknown` when the snapshot is absent or past its `valid_until`, and holds no band or staleness value.
- The zones drift suite checks the snapshot path and the `zone`, `valid_until` and `session_id` fields the reader reads instead of band values.

## [1.0.17] - 2026-12-04

### Changed

- The bundled `scripts/context-zone.sh` copy no longer rescales the percentage edges by a snapshot's `bands.auto_compact_window`: context-usage now measures `used_percentage` against the auto-compact window itself. A snapshot written by an earlier context-usage under a lowered auto-compact window now reads as of the full window, so update context-usage with this release.

## [1.0.16] - 2026-12-03

### Changed

- The audit skill gains a Boundary section that names the built-in `/status` command: a broken file `/status` shows is a lead, and the audit is where the component gets evidence and a fix. The skill never runs `/status`; the decision and its pointers live in `reference/native-status.md`.

## [1.0.15] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [1.0.14] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [1.0.13] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone; no other change to this plugin.

## [1.0.12] - 2026-11-29

### Changed

- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows. Its output and exit codes are unchanged.

## [1.0.11] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [1.0.10] - 2026-11-28

### Changed

- Synced shared `docs-cache.sh` (drift, heading-change, and unquoted warnings; `read --index`; `summary put --model/--session`; `max_notes_per_key` cap and expired-note GC) and `docs-lookup-procedure.md` where this plugin carries them ([#19786](https://github.com/melodic-software/claude-code-plugins/issues/19786)).

## [1.0.9] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [1.0.8] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [1.0.7] - 2026-11-28

### Changed

- References to the standards concern file name `docs/conventions/standards.yaml` (standards contract 2.0.0), in place of `.claude/standards.yaml`.

## [1.0.6] - 2026-11-28

### Changed

- Trim skill frontmatter descriptions across `audit` (905 -> 347 chars) and `setup` (693 -> 144 chars), reducing changed description length from 1,598 to 491 characters (-1,107 chars; plugin total 1,801 -> 694 chars with `report` unchanged at 203 chars).

## [1.0.5] - 2026-11-28

### Changed

- Align skill `## Next`, `## Related`, `## See also`, exclusion headings (`## What this skill does not do`), and description skill tokens with the successor-routing rule.

## [1.0.4] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [1.0.3] - 2026-11-26

### Changed

- The `plugin-quality:auditor` agent points at the tools reference's WebFetch section for how WebFetch reads a page, instead of describing its truncation ([#19075](https://github.com/melodic-software/claude-code-plugins/issues/19075)).

## [1.0.2] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [1.0.1] - 2026-11-25

### Changed

- Shared `yaml-subset.awk`, `host.html` and `frames.css` synced where this plugin carries them (comment-only removal); no other change to this plugin.

## [1.0.0] - 2026-11-25

### Removed

- The `/plugin-quality:audit arm` entry. The session-flow observer runs by itself when session-flow's `observer_enabled` is on, so `arm` now launches nothing and says so.

## [0.22.8] - 2026-11-25

### Changed

- The issue house style also reads `issue-tracker.md` from the org layer, the standards repository `standards_repository` names, when the repository has none of its own.

## [0.22.7] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [0.22.6] - 2026-11-24

### Changed

- `/plugin-quality:audit` now carries a `## Related` section that lists the skills to reach for in
  nearby situations, one condition per line. The instruction to walk the recurring-concerns
  checklist before finalizing findings moves into the skill's reference index row for that file,
  which keeps the skill within its line cap.

## [0.22.5] - 2026-11-23

### Changed

- Shared `html2md.py` and `suppression-scan.py` synced where this plugin carries them: comments removed, no behavior change.

## [0.22.4] - 2026-11-23

### Changed

- Synced shared `fetch-docs.sh` and `docs-cache.sh` with opt-in generic-profile `--expect` and `--render-fallback` support behind the `renderer` master setting (default `none`), and declared `firecrawl` as an optional CLI prerequisite.

## [0.22.3] - 2026-11-21

### Changed

- Carries a generated copy of the config-cascade contract's config locations page at `reference/config-locations.md`, the one list of where plugin config lives.

## [0.22.2] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [0.22.1] - 2026-11-20

### Changed

- `audit` session mode gives its own reason for discovering targets by skill invocations only: the
  ledger's `plugin_usage` counts skills and attributes no hook run to a plugin. It no longer
  restates the claim about how a transcript records hook commands.

## [0.22.0] - 2026-11-19

### Added

- `standards_repo` in `<home>/plugin-quality.yaml` (`owner/repo`) names the shared standards repository the auditor checks a component against when a local checkout of it exists. Unset, no standards repository resolves; the auditor no longer looks for one organization's standards checkout.

## [0.21.10] - 2026-11-19

### Changed

- The audit's config checklist and evidence-packet reference no longer restate how monitor output reaches Claude, how the plugin data-dir id is formed, or what the sub-agents "Available tools" section covers; each keeps its pointer.

## [0.21.9] - 2026-11-18

### Fixed

- The config audit's silent no-op key check points at the 2.1.323 changelog entry and an
  archived capture of the manifest reference, in place of the removed "Default settings" section,
  and flags every key but `agent` as a no-op and `agent` itself as deprecated, since 2.1.323
  removed `subagentStatusLine` and deprecated a plugin's `agent`.

## [0.21.8] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [0.21.7] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [0.21.6] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [0.21.5] - 2026-11-16

### Changed

- The seam-phrasing probe cites the contract's availability-condition sentence, still grades a convention worded as an installed-ness condition, and accepts an enabled-wording gate.

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [0.21.4] - 2026-11-15

### Changed

- Audit and setup skill text, config reference and the packet-prune script comments read in plain case instead of capital-letter emphasis.
- The README lists Write among the audit agent's tools (for the evidence packet only), and the config reference states the inbox schema match with an as-of date and recheck trigger.

## [0.21.3] - 2026-11-15

### Changed

- The two session-flow eval stubs carry the `running-retro` description without 'checkpoint this session', matching the shipped skill.

## [0.21.2] - 2026-11-15

### Changed

- The audit skill says capability tier, the glossary's term, in place of model tier.

## [0.21.1] - 2026-11-14

### Changed

- The verification level reader now reads the team file through the shared default-branch reader, `lib/default-branch-file.sh`, which this plugin now carries; levels and messages are unchanged.

## [0.21.0] - 2026-11-13

### Changed

- **Breaking:** `/plugin-quality:audit`'s adversarial re-examination seam now reads the `verification` level (`lib/read-verification.sh`, new team file `<home>/plugin-quality.yaml`, schema `schemas/plugin-quality.schema.json`). `standard` keeps its `high`-effort gate and `strict` runs it at every effort. At the default `light`, and at `off`, it runs at no effort, and the emitted item says `verification: skipped (<level>)` and labels each finding `unverified`. Set `verification: standard` to restore the seam.

## [0.20.10] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.7.19], [0.7.17] now name the rate-limit windows plugin by its current name, `rate-limits`.

## [0.20.9] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [0.20.8] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.1.0], [0.3.0], [0.7.11], [0.7.19], [0.7.21], [0.13.6], [0.13.8], [0.13.9], [0.14.7], [0.18.10] now name the context-usage plugin by its current name.
- References to the context-window plugin use its new name, context-usage: the `/context-usage` commands, the `mcp__context-usage__status` tool and the `~/.claude/context-usage/` directory.
- The vendored zone resolver reads `~/.claude/context-usage/`, falling back to the directory the plugin used before its rename while a session started before the update still writes there; it reads `zones.json` from `~/.claude/context-usage/`, else from the directory the plugin used before its rename.
- The audit's compaction override also honors a session's marker in the directory the context plugin used before its rename.

## [0.20.7] - 2026-11-12

### Changed

- Corrected in place: the released entries [0.15.1] now name the spell-check plugin `spelling`, its current name.

## [0.20.6] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [0.20.5] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.20.4] - 2026-11-12

### Changed

- The audit skill's session-mode reference reads role labels only from the `tracker` mapping of `docs/conventions/work-items.yaml`, matching the work-items seam, which no longer reads a repo-root `.work-item-tracker.json`.

## [0.20.3] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.20.2] - 2026-11-11

### Changed

- The report skill keeps its rule that `preload_token` is the only evidence a preloaded skill reached the agent, and points at the subagents page's "Preload skills into subagents" section for what happens to a `skills:` entry that does not load instead of restating it. Its Agent-result basis link now names the "Subagent output scanning" section. No behavior change.

## [0.20.1] - 2026-11-11

### Changed

- The audit's evidence-packet note on `markdown-format` now describes the hook as it runs today: a once-per-batch row that picks up the Markdown paths a batch edited, scoped and failing closed as before. No behavior change.

## [0.20.0] - 2026-11-10

### Changed

- The context-zone rows of the audit's dispatch table and the setup check use the renamed zones:
  `light`, `moderate` and `heavy` (formerly `smart`, `acceptable` and `dumb`). The bundled resolver
  prints the new words and reads old `zones.json` key names for one release.

## [0.19.7] - 2026-11-09

### Changed

- The `auditor` model and effort pin record is rechecked against the Claude Fable 5.2 release; no pin changes.

## [0.19.6] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

## [0.19.5] - 2026-11-09

### Changed

- Simplified the internals of the docs fetcher script; its behavior is unchanged.

## [0.19.4] - 2026-11-09

### Changed

- Simplified the shared resolve-convention-home.sh, resolve-convention-pattern.sh and rewrite-guard.sh copies; behavior is unchanged.

- Simplified `context-zone.sh` and `docs-cache.sh`: the zone combination is now a max over band ranks, and the docs cache shares one routine for warning on a bad summary or note file. Outputs, exit codes and messages are unchanged.

## [0.19.3] - 2026-11-09

### Changed

- The audit's default owner-decision label is `needs-owner-decision` alone.

## [0.19.2] - 2026-11-08

### Changed

- Shared `check-retirements.sh` synced where this plugin carries it ([#14251](https://github.com/melodic-software/claude-code-plugins/issues/14251)): it accepts a `block` record kind, which cleans one YAML key and its indented value instead of the whole file. No other change to this plugin.

## [0.19.1] - 2026-11-08

### Changed

- The audit's default owner-decision label is `needs-owner-decision` or `status: needs-decision`, whichever the repository declares.

## [0.19.0] - 2026-11-08

### Changed

- `/plugin-quality:audit` reads the repository's house style before drafting a work item for a tracker and applies it.

## [0.18.19] - 2026-11-08

### Changed

- The audit's research gate takes its two labels from the target repository's tracker binding, `config.role_labels` in `work-items.yaml`. A suggested change that cleared research files under the `autonomous-eligible` role (default: `agent-ready`), and any other under the `owner-decision` role (default: `status: needs-decision`).

## [0.18.18] - 2026-11-05

### Fixed

- `lib/check-retirements.sh` skips `kind: file` records, and refuses `--clean` of one, when the root is `$HOME` or not inside a git work tree ([#13504](https://github.com/melodic-software/claude-code-plugins/issues/13504)). There a `.claude/<name>.json` path is the live user-global layer, not a retired team file; stderr reports `<id>: skipped: root is not a repository`.

## [0.18.17] - 2026-11-05

### Changed

- aim dispatched-agent reports at 3,400 bytes under the 4,096 cap

  Over the 48 h after the cap shipped, capped implementer reports had a
  median body of 4,059 bytes and a p90 of 4,764: half still exceeded
  4,096. Agents aim at the stated number and overshoot it, so the
  contract now states a 3,400-byte aim and keeps 4,096 as the limit.

  Refs: #12469

## [0.18.16] - 2026-11-05

### Changed

- The skill audit's triggering and progressive-disclosure checks grade against `/playbooks:skill-authoring` and route listing-budget drops to `/harness-ops:audit-skill-visibility` and the disclosure audit to `/docs-hygiene:audit-progressive-disclosure`, in place of restating those rules.

## [0.18.15] - 2026-11-04

### Changed

- Prose uses the vocabulary the planning chain settled on (scope, fallback chain, personal override, the Brief), and names the file or setting it means.

## [0.18.14] - 2026-11-04

### Changed

- The config reference, the `audit` and `setup` skills and evals and the `plugin-quality-r002`
  retirement note now call the retired `.claude/plugin-quality.local.md` file a personal override,
  the marketplace's name for the config cascade's gitignored layer (#13192). The setup eval is
  renamed `retirement-r002-personal-override-warns-never-silent`. Behavior is unchanged.

## [0.18.13] - 2026-11-04

### Fixed

- `fetch-docs.sh --profile generic`: a `text/plain` answer to a URL whose path ends in `.md` is
  read as markdown on the first request, so a host that serves `.md` files as `text/plain` no
  longer leaves the page unread `unexpected-content-type`
  ([#13354](https://github.com/melodic-software/claude-code-plugins/issues/13354)). A `text/plain`
  answer for any other path is still refused.

## [0.18.12] - 2026-11-04

### Fixed

- Shared `fetch-docs.sh` synced where this plugin carries it ([#12945](https://github.com/melodic-software/claude-code-plugins/issues/12945)): with `--profile generic`, an x.com or twitter.com page that is X's logged-out shell (`redirect_after_login` links and no article text) is now `unread` with reason `login-wall` instead of `read`, whether fetched or served from the cache or a fixture, and is never cached; no other change to this plugin.

## [0.18.11] - 2026-11-03

### Fixed

- **The docs lookup removes its output directory.** The reading procedure's step 1 makes the
  `--out` directory with `mktemp -d`; it now tells the reader to remove that directory by its
  literal path when the lookup ends. Each lookup used to leave one `tmp.*` directory, up to
  1.2 MB, in the OS temp folder
  ([#9571](https://github.com/melodic-software/claude-code-plugins/issues/9571)).

## [0.18.10] - 2026-11-03

### Fixed

- The context gate's copy of `scripts/context-zone.sh` now follows a lowered auto-compact window. When context-usage's snapshot carries `bands.auto_compact_window`, the resolver scales its percentage edges by that window over `context_window_size`, so the gate reads the same zone context-usage publishes (#12854).

## [0.18.9] - 2026-11-03

### Changed

- Tidied the audit collectors: one per-heading state reset in collect-categories.sh, a guard clause and a single declaration alternation in collect-standards.sh, with a test that pins the `declare -x` and `typeset -x` forms.

## [0.18.8] - 2026-11-03

### Changed

- The `/plugin-quality:audit` command, config and hook lenses and its recurring-concerns checklist
  no longer restate upstream behavior (what a command file and a skill each produce, where a
  `sensitive` value is stored, which plugin `settings.json` keys take effect, how LSP entries
  fail, what a hook matcher matches, and whether `.claude/` is protected). Each keeps its own check
  and links the upstream section with an as-of date and a recheck trigger. The LSP check now
  validates each `.lsp.json` entry against the `lspServers` field table.

## [0.18.7] - 2026-11-03

### Changed

- The return contract (`/plugin-quality:report`) caps a dispatched agent's whole final message at 4,096 bytes; detail that does not fit goes in the agent's artifact.

## [0.18.6] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.18.5] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.18.4] - 2026-11-02

### Changed

- Point the fork, model-resolution and `${CLAUDE_EFFORT}` claims in the audit skill and its agent at their upstream sections, with as-of dates and recheck triggers.

## [0.18.3] - 2026-11-01

### Changed

- The `audit` invocation probe `neg-train-01` words its sample skill location without a cross-plugin skill path; it keeps the same words, so its listing-overlap score is unchanged.

## [0.18.2] - 2026-11-01

### Changed

- The frozen trigger probes for `audit` and `report` name only same-plugin competitors, so a rewrite in another plugin cannot move their scores ([#6588](https://github.com/melodic-software/claude-code-plugins/issues/6588)). Both descriptions are unchanged: in held-out trigger probes on Opus, a shorter `report` description lost one positive query (fired in 21 of 24 positive runs, 23 of 24 before), and the shorter `audit` description could not be measured, because the eval sandbox denied file reads outside it on three negative queries in both versions.

## [0.18.1] - 2026-10-31

### Fixed

- `/plugin-quality:audit session` again forbids a second parser when the ledger or its `plugin_usage` key is missing: it takes no usage count over the transcript, even when the operator urges one. ([#5819](https://github.com/melodic-software/claude-code-plugins/issues/5819))

## [0.18.0] - 2026-10-31

### Changed

- `/plugin-quality:audit session` reads `plugin_usage` from the session's running-retro ledger instead of searching installed plugins for session-flow's parser and running it by path. With no ledger or no key it tells the operator to run `/session-flow:running-retro` and re-run; with session-flow absent it reports the missing capability and the by-name form. ([#5819](https://github.com/melodic-software/claude-code-plugins/issues/5819))

### Fixed

- The convention-home resolver refuses a pointer that names `.git` or a path inside it, and a
  working-tree home reached through a symlink: both exit 3.

## [0.17.8] - 2026-10-30

### Changed

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- The audit's session-mode reference points to `/session-flow:recommend-skills` (formerly `show-options`) for the untruncated catalog.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.17.7] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.17.6] - 2026-10-29

### Fixed

- **`collect-standards.sh` and the retirement check no longer pipe into an early-exit grep** ([#11034](https://github.com/melodic-software/claude-code-plugins/issues/11034)). The `disable-model-invocation` probe reads the frontmatter through process substitution, and `lib/check-retirements.sh` checks each record's fields with a here-string, so under `set -o pipefail` a match can no longer read as a miss when grep exits before the producer finishes writing.

## [0.17.5] - 2026-10-28

### Fixed

- The audit standards probes read a contract from `docs/contracts/<topic>/README.md` when it exists and fall back to the convention home, so a contract moved out of `docs/conventions/` is graded from its content, not the stub left at its old path.

## [0.17.4] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.17.3] - 2026-10-25

### Changed

- **The audit categories name `/discovery:research` for the source tiers.** The tier-name note cites the skill instead of a path into the discovery plugin's skill folder.

## [0.17.2] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.17.1] - 2026-10-25

### Added

- Trigger probe sets under `probes/` for the two model-invoked skills (`audit`, `report`), written blind from their current descriptions and frozen as the baseline for a later description rewrite. No skill behavior changes.

## [0.17.0] - 2026-10-23

### Added

- The `report` return contract has a core `next:` field after `counts:`: suggested follow-ups, each a `/plugin:skill` with arguments and a one-line reason, `[]` when there are none. The contract also says to pair every code in text a person reads with its plain name.

## [0.16.1] - 2026-10-22

### Fixed

- The `packet-seal.sh` contract suite no longer fails at random on `sealed-at=` lines: its exact-line check now reads a here-string instead of a pipe into `grep -q`, which could exit before `printf` finished writing and fail the pipeline under `pipefail`.

## [0.16.0] - 2026-10-20

### Added

- Shared `resolve-convention-home.sh` synced: `--ref` (a 40-hex commit id or `origin/<name>`) reads the pointer and the home as committed, `-` reads the region from stdin, a `declined` line in the region exits 4 so the caller does not ask again, and a root that is `$HOME`, an ancestor of it or outside a git work tree exits 5 (not applicable).

### Changed

- With no `--root`, `resolve-convention-home.sh` reads the git toplevel of `CLAUDE_PROJECT_DIR` (else of the current directory): one home per git root.
- The audit's `collect-standards.sh` treats the resolver's declined (4) and not-applicable (5) exits as an unresolved home, so it states the fallback instead of failing.

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

- A `CLAUDE.md` symlinked to `AGENTS.md`, or the reverse, no longer prints a `duplicate:` notice.

## [0.15.2] - 2026-10-16

### Fixed

- `lib/check-retirements.sh` finds and cleans a `.git/` leftover, such as a retired git hook,
  when run from a linked worktree: such a path resolves under `git rev-parse --git-common-dir`.

## [0.15.1] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.
- The evidence-packet reference and `packet-seal.sh` no longer cite `spelling` as a formatter that rewrites packet files in session; `markdown-format` remains the example, since spelling now reports at commit time.

## [0.15.0] - 2026-10-14

### Added

- `audit` allows one batched research pass in place of one call per finding when two or more findings qualify. Sources save under one packet directory, and each finding keeps its own `research:` record, graded unchanged by `collect-categories.sh`.

## [0.14.10] - 2026-10-13

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- `/plugin-quality:audit` and the `auditor` agent point at the exact Claude Code docs sections (hook exit codes, `PostToolUse` and matchers, placeholder resolution, `plugin validate --json`, monitors, mod calls and events, skill and command name precedence, forked and cloud skill loading, subagent model order, settings scopes) with an as-of date and recheck trigger instead of restating them. The `PostToolUse`, placeholder and report-filename-guardrail records now live once in `evidence-packet.md`, and the agent, skill and `packet-seal.sh` cite them.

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

## [0.14.9] - 2026-10-11

### Changed

- auditor: the model and effort pin record is rechecked against its upstream pages after the latest model release and re-dated; the pin is unchanged.

## [0.14.8] - 2026-10-10

### Fixed

- The shared docs cache detects GNU `mv` from a here-string instead of `mv --version | grep -q GNU`. Under `pipefail` an early `grep -q` exit can break the pipe and fail the check, so a GNU `mv` was taken for a non-GNU one and directory renames took the check-and-undo fallback.

## [0.14.7] - 2026-10-09

### Changed

- **The bundled zone resolver's 1M-window token band reads `dumb` past 500000 tokens, not 250000 ([#6644](https://github.com/melodic-software/claude-code-plugins/issues/6644)),** synced from context-usage's reader contract.

## [0.14.6] - 2026-10-08

### Changed

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Verification records carry recheck triggers specific to each claim, and citations of retired code.claude.com pages or drifted claims point at the live sections.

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

## [0.14.5] - 2026-10-07

### Changed

- **The docs lookup procedure no longer asks for a coverage check before answering
  ([#6501](https://github.com/melodic-software/claude-code-plugins/issues/6501)).** The step that
  sliced extra sections for each uncovered part of the question is removed from
  `reference/docs-lookup-procedure.md`: its re-measure in
  [#6538](https://github.com/melodic-software/claude-code-plugins/pull/6538) used more bytes than
  its pre-registered cost limit allowed.

## [0.14.4] - 2026-10-07

### Fixed

- **The shared docs lookup scripts run on Bash 3.2
  ([#6496](https://github.com/melodic-software/claude-code-plugins/issues/6496)).** `scripts/fetch-docs.sh`
  and `scripts/docs-cache.sh` no longer use `${x,,}`, `${x^^}`, `declare -A` or `printf '%(...)T'`,
  which stock macOS Bash 3.2 rejects, so a docs lookup there no longer exits with `bad substitution`.

## [0.14.3] - 2026-10-07

### Security

- `scripts/fetch-docs.sh` runs curl with `-q`, so a `~/.curlrc` option such as `insecure` or
  `proxy` no longer reaches its requests, and takes `--public-only`, which refuses a host that
  resolves to a non-global address and pins the request to the checked one
  ([#6488](https://github.com/melodic-software/claude-code-plugins/issues/6488),
  [#6486](https://github.com/melodic-software/claude-code-plugins/issues/6486)).

## [0.14.2] - 2026-10-07

### Changed

- **The docs lookup procedure checks every part of the question against the sections it read
  before answering ([#6487](https://github.com/melodic-software/claude-code-plugins/issues/6487)).**
  Step 3 of `reference/docs-lookup-procedure.md`, synced from the shared copy, now has the reader
  slice the sections for any part of the question none of its slices covers, and the section of
  every item when the question asks the same thing for each of many events, options or keys.

## [0.14.1] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.14.0] - 2026-10-07

### Changed

- **The `auditor` reads docs through the shared docs lookup ([#6484](https://github.com/melodic-software/claude-code-plugins/issues/6484)).** Step 3's rung-1 route is now `scripts/fetch-docs.sh --cache` in place of a hand-written `curl` and `llms.txt` check. The auditor reads the manifest: only `state: read` grounds a claim, an `unread` page with reason `not-in-index` sends it to the successor slug, any other unread reason falls back to rung-2 `WebFetch`, and `stale: true` bytes are stated and never ground an absence. Citations name the channel as "rung-1 `fetch-docs.sh` read (cached, validated `<time>`)" in both the agent and the audit skill. The tool-honesty note says the script also writes the page into the shared user-scope docs cache, its own store; step 3 says the auditor writes no summaries or notes there.
- **Prerequisites:** `python3` is declared optional for pages served only as HTML, and the `curl` and `jq` entries describe the fetcher's fallback ([#6484](https://github.com/melodic-software/claude-code-plugins/issues/6484)).

## [0.13.9] - 2026-10-04

### Fixed

- **Resolver test copy synced from context-usage: its shared-fixture cases no longer depend on how fast they run ([#6214](https://github.com/melodic-software/claude-code-plugins/issues/6214)).** No change to the resolver.

## [0.13.8] - 2026-10-04

### Changed

- **Shared `context-zone.sh` resolver synced to context-usage's tighter token bands.** Shipped defaults are now 100000/150000 on a 200000 window and 128000/250000 on a 1000000 window; the resolver tests and the zones inline-drift check follow.

## [0.13.7] - 2026-10-04

### Changed

- **Shared `prerequisites` checker copies synced ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)); no change to this plugin's behavior.**

## [0.13.6] - 2026-10-03

### Changed

- **Shared `context-zone.sh` resolver synced.** A `zones.json` that sets no percentage edges and
  holds only known keys (`token_bands`, `actions`, `approach_margin`, `thresholds`) now keeps the
  shipped percentage bands silently instead of printing the malformed notice; an unknown key still
  warns. Its comments now name context-usage's mod, not the retired statusline tee, as the
  snapshot writer. Its resolver test now runs the shared fixture cases too.
- **`/plugin-quality:setup` and the audit evidence packet name context-usage's mod as the snapshot
  writer.** Setup no longer reads `statusLine` from every settings scope to tell a structural
  `unknown` from a broken one; it follows the context-usage reader contract: no
  `mcp__context-usage__status` tool is structural, and the tool present with no fresh snapshot
  after a tool call is a real defect. Statusline wiring is never the remediation.

## [0.13.5] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.13.4] - 2026-10-03

### Fixed

- `collect-categories.sh` accepts a Windows drive-form `saved=` path (`C:/...`) when `cygpath` is
  on PATH, and prints `research-corroborator-duplicate-url` when a corroborator repeats a URL
  already counted. A `cygpath` or `realpath` failure leaves the packet directory unchanged and
  still rejects a path outside it
  ([#5942](https://github.com/melodic-software/claude-code-plugins/issues/5942)).

## [0.13.3] - 2026-10-03

### Changed

- Shared `prerequisites.sh`, `prerequisites.ps1` synced ([#5843](https://github.com/melodic-software/claude-code-plugins/issues/5843)); no change to this plugin's own behavior.

## [0.13.2] - 2026-10-03

### Changed

- **A mod audit reads the running build's declarations.** When the target ships a mod, step 1
  loads the built-in `plugin-authoring` skill and records the declaration-file path that skill
  names (as of 2026-10-03, `types/claude-code.d.ts`) in the packet, and the auditor reads event
  and call meanings from that path before the docs pages. A missing or dead path falls back to
  the pages and is recorded.

## [0.13.1] - 2026-10-02

### Changed

- **Shared `check-retirements.sh`, `context-zone.sh`, `resolve-convention-home.sh` synced ([#5837](https://github.com/melodic-software/claude-code-plugins/issues/5837)); no change to this plugin's lib and scripts.**
  Each is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copies.
  The zones-inline-drift suite comment now names that generator.

## [0.13.0] - 2026-10-02

### Added

- `prerequisites.json`, declaring the external tools this plugin runs and what stops working
  without each, and the generated `lib/prerequisites.mjs` checker with its `.sh` and `.ps1`
  stubs that read it ([#5842](https://github.com/melodic-software/claude-code-plugins/issues/5842)).

## [0.12.3] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.
- The `audit` skill description no longer contains angle brackets: placeholders such as `<X>` are now uppercase words. The Agent Skills spec forbids XML tags in a description, and claude.ai strips them.
- `skills/audit/reference/component-types/skill.md` is now `skill-component.md`. claude.ai matches `SKILL.md` without regard to case and rejected the file as a skill without frontmatter.

## [0.12.2] - 2026-10-02

### Changed

- **`auditor` records why it pins `model: opus` and `effort: high`.** The record points at the
  model-config `high` row and the advisor capability rule, as of 2026-10-02, rechecked at the next
  model release. The pins are unchanged.

## [0.12.1] - 2026-10-02

### Fixed

- `audit` detects an unsubstituted effort placeholder without listing the effort levels.

## [0.12.0] - 2026-10-02

### Added

- Auditing a plugin that ships a mod (a hook config with `"modules"`) now reviews the `hooks:`
  and `calls:` lines `claude plugin validate` reports as the mod's trust surface. Under `--json`
  those lines are in the hooks content's `notes`, which the auditor previously did not read.

## [0.11.3] - 2026-10-02

### Fixed

- The `audit` `argument-hint` uses Claude Code's official bracket notation: it keeps alternatives
  inside brackets with an unspaced `|`.
- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action and keeps alternatives inside brackets with an unspaced `|`. The `setup` body now states
  that no argument runs the check.

## [0.11.2] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.11.1] - 2026-09-30

### Fixed

- **`audit`'s `evidence-packet.md` runs the packet scripts from a path that resolves.** The prune and seal commands cited `scripts/packet-prune.sh` and `scripts/packet-seal.sh` through the literal plugin-root token, which does not expand in a reference file. They now read `<plugin-root>/scripts/...`, and `SKILL.md` gains a `## Spoke paths` section saying `<plugin-root>` is the plugin's root directory.

## [0.11.0] - 2026-09-30

### Added

- **Standards alignment covers discipline postures and the standards repository
  ([#4239](https://github.com/melodic-software/claude-code-plugins/issues/4239)).** The auditor
  checks a component against the `discipline:*` correctors the session lists (skipped and stated
  when absent) and against the `standards` repository where one resolves, and cites each in the
  Standards alignment ledger. `reference/categories.md` accepts `discipline:<name>` and
  `<standards path>:<line>` as the convention value.

### Changed

- **Research covers every finding's claim, and tier records are checked.** Every Errors,
  Improvements and Quality of life finding carries a research line, not only those with a
  remediation, and a claim that cannot meet the bar is an open question. A tier record names the
  fetched bytes as `<url> saved=<path> span=<span>`, and `collect-categories.sh` checks that the
  saved file resolves inside the ledger's directory, exists, is non-empty and holds a non-empty span, for the primary and each distinct
  corroborator. The effort table says which claims get research at `low`, `medium` and `high`.

## [0.10.0] - 2026-09-29

### Added

- **Audit findings carry errors, improvements, quality of life and standards alignment
  ([#4239](https://github.com/melodic-software/claude-code-plugins/issues/4239)).** The auditor
  ledgers every component under the three categories (`reference/categories.md`), the
  `collect-categories.sh` and `collect-standards.sh` collectors cite the resolved convention home
  (an unresolved home is stated, nothing inferred), and each component-type lens gains a
  `## Categories` section. Step 3 grades the ledger before it is presented. The standards
  collector reports prose-graded seam-phrasing hits as `candidate` leads the auditor confirms, and
  the ledger carries blindspots, unverified claims and doc-worthy gotchas under their own headings.
- **Research gate on remediations.** A remediation at or above the effort tier's severity floor
  needs a research line (`/discovery:research` when installed, the manual discipline otherwise);
  one without it, or with an open question, is emitted as `needs-decision`, never `agent-ready`.
  Audit-style plugins also get their emitted-finding samples validated, and a false one is graded
  `verdict: false`.

## [0.9.0] - 2026-09-29

### Added

- **`/plugin-quality:audit` gains `session` and `arm` modes ([#3999](https://github.com/melodic-software/claude-code-plugins/issues/3999)).**
  `session` discovers the plugins and skills the session used through the session-flow retro
  transcript parser, confirms the list with the operator, and runs the existing pipeline over the
  union. `arm` starts the session-flow running-retro observer at session start and records the
  armed state. Both are operator-invoked only, with no hook.
- **Evidence bar and research gate.** A candidate with no session artifact is listed as `unfiled`
  with its reason and never emitted. A suggested change is labeled agent-ready only after a
  `/discovery:research` pass with its source tiers recorded; otherwise it files as needs-decision.
- **Review seams named by role** (adversarial re-examination, upstream conformance, the current
  model's adaptation chapter, scope challenge), presence-gated and resolved at run time, each with an
  absent-fallback line, plus a "What this composes" section. Detail lives in
  `reference/session-mode.md`; five evals cover the new behavior.

## [0.8.0] - 2026-09-29

### Added

- **`packet-seal.sh` records the seal moment ([#3867](https://github.com/melodic-software/claude-code-plugins/issues/3867)).**
  `record` and each `--acknowledge-divergence` generation write a first line
  `# sealed-at <UTC ISO-8601>`, and `verify` prints `sealed-at=<value>` (and
  `gen-sealed-at=<value>` when a generation exists) before the summary. The value is
  self-attested and unsigned. A manifest without the header verifies as before and reports
  `sealed-at=unknown`.

### Fixed

- **`verify` reads the latest generation manifest ([#3357](https://github.com/melodic-software/claude-code-plugins/issues/3357)).**
  It still grades `packet.sha256` as before, then grades every entry of the highest-numbered
  `packet.sha256.<n>` as `GEN-MATCH`, `GEN-CHANGED` or `GEN-MISSING`, prints
  `ACKNOWLEDGED generation=<n>` so the incident stays visible, and no longer reports a
  generation manifest as `UNSEALED`. Exit codes are unchanged.
- **`record --acknowledge-divergence` no longer dead-ends after a restore.** With a
  generation in place it writes the next generation over the current bytes instead of exiting 2,
  so notes added after the altered file is restored can be sealed. An ordinary `record` is still
  refused once a generation exists, and its message says later notes are sealed into a
  generation. A symlinked generation manifest, or one whose number is past 18 digits, exits 2
  instead of being read or wrapped. A look-alike name such as `packet.sha256.2x` is now sealed, and a file the previous
  generation sealed that has since been deleted is reported as `GEN-MISSING`.

### Changed

- **The write-once and seal-time doctrine has one owner**:
  `skills/audit/reference/evidence-packet.md` "What a sealed packet asserts".
  `agents/auditor.md`, `skills/audit/SKILL.md` and `recurring-concerns.md` point at it, and the
  retention note names `item*.md` to match `packet-prune.sh`.
- **`auditor` records the basis for its `claude plugin validate --json` floor** (Claude Code
  2.1.259, from the Claude Code changelog), with an as-of date and a recheck trigger.
- **Declared corrections to released entries.** 0.7.28 no longer describes the repo script
  `scripts/validate-plugins.sh`, which is not part of the plugin. 0.7.29 was byte-identical to
  0.7.28 and shipped no plugin change; its entry now says so.

## [0.7.33] - 2026-09-28

### Changed

- **Argument hints** on `audit` stay inside the 100-character house style
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)).
  Examples, defaults, and flag catalogs that exceeded the budget now live in the skill body.

## [0.7.32] - 2026-09-28

### Changed

- **A sealed evidence packet asserts bytes at last `record`, not current world state
  ([#3867](https://github.com/melodic-software/claude-code-plugins/issues/3867)).**
  `skills/audit/reference/evidence-packet.md` lists what `packet-seal.sh verify` proves, how a
  later nonce or `evidence-<n>.md` is a newer snapshot, and that the producing session has no
  obligation to re-seal when the audited world moves.

## [0.7.31] - 2026-09-28

### Changed

- **Hardcoded-consumer-specifics doctrine owner (#4583).** `docs/plugin-philosophy.md` owns the rule;
  recurring-concerns §5 routes instead of restating.

## [0.7.30] - 2026-09-28

### Added

- **`packet-seal.sh record --acknowledge-divergence` writes `packet.sha256.<n>`
  and leaves `packet.sha256` in place (#3357).** A reseal over CHANGED bytes
  still refuses, and the error now says the original manifest stays permanently
  unsealable so later notes remain UNSEALED. The generation is a forward record,
  not a laundered seal. `verify` still reports CHANGED against `packet.sha256`.
  Once a generation exists, an ordinary `record` is refused even if the altered
  bytes are restored, so the acknowledged divergence cannot be laundered.
- **`packet-prune.sh` retains `item*.md`, not only `item.md` (#3357).** A second
  owner's `item-<owner>.md` in the same packet is a deliverable.

### Changed

- **`verify` must be read unpiped (#3357).** The resume rule says a pipe such as
  `| tail` reports the wrong exit code, and to capture `${PIPESTATUS[0]}`.
- **The auditor raises a timeline question when live state contradicts a packet
  claim (#3357).** It does not publish that contradiction as a correction.
- **Step 5 reports seam resolution (#3357).** Each presence-gated seam is used
  or fell back, with why, including a disabled `skill-quality:check`.

## [0.7.29] - 2026-09-28

0.7.29 carries no plugin change. It recorded the #4027 closure only ([#5162](https://github.com/melodic-software/claude-code-plugins/pull/5162)).

## [0.7.28] - 2026-09-28

### Changed

- **`auditor` runs `claude plugin validate --json`** ([#4027](https://github.com/melodic-software/claude-code-plugins/issues/4027)). The report's per-file `errors` and `warnings` are the reading. The flag needs Claude Code 2.1.259 or later.

## [0.7.27] - 2026-09-28

### Changed

- **Write-once is a documented discipline, not a filesystem guarantee (#3866).** The packet
  contract, the `auditor` prompt, and the recurring-concerns checklist now state that the
  producing agent can break write-once, that `packet-seal.sh verify` detects after the fact,
  and that an in-place edit is terminal for that packet (`record` refuses to reseal). Mechanical
  chmod or a sealed-file write proxy is unpaid. A sealed packet asserts bytes at seal time, not
  current world state, which unblocks the snapshot question on #3867.

## [0.7.26] - 2026-09-28

### Changed

- **`audit` recurring-concerns §4 (#4584).** Route SSOT doctrine to `/docs-hygiene:extract-ssot` and
  `docs/plugin-philosophy.md` One owner per value; keep only the component-scoped detection cue.

## [0.7.25] - 2026-09-27

### Added

- `report` ships a byte-identical copy of discovery's return contract. `auditor` preloads `plugin-quality:report`.

## [0.7.24] - 2026-09-27

### Fixed

- The `auditor` agent pins `model: opus`, so a dispatch that passes no `model` no longer runs on the orchestrator's model. The agent audit checklist's Model check now asks that a definition name its model explicitly and that `inherit` carry a stated reason on the model line. `audit` Step 2 passes the session's own model as the per-call `model` when the session resolves above `opus`, so the verdict never runs below the session's tier.

## [0.7.23] - 2026-09-25

### Changed

- Prompt audit for Claude Fable 5.1 and Opus 5.5: removed dated prompt patterns (history narration, migration-relative phrasing, stale references, stacked emphasis) from model-read reference text. Behavior and contracts are unchanged.
- Comment-only pass with /code-tidying:dissolve-comments: restating comments, history narration and ticket back-references removed from scripts and tests, over-budget rationale shortened. Every edit is certified comment-only by a token-level proof, so behavior is unchanged; the removed text is recorded in the commit bodies.

## [0.7.22] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.7.21]

### Changed

- The citation and zones drift suites and the packet prune and seal contract suites source one scripts/test-helpers.sh with a lane initializer per assertion shape instead of four inline copies; context-zone.test.sh stays the registered twin of its context-usage canonical. Output and exit codes are byte-identical.

## [0.7.20]

### Changed

- The formatter and lint hook suites fold run_hook onto run_hook_env, drop a dead tool-probe guard line, and extract their repeated jq context reads and trace counts into small helpers; the statusline suites share one run_env; stale narration is trimmed from four hook comments. Every suite's output is byte-identical apart from timings, and the context-zone twins stay identical.

## [0.7.19]

### Changed

- The context-usage statusline, compose-wiring, and context-zone test suites route repeated invocations through their existing run helpers, and the registered rate-limits and plugin-quality twins of the two canonical suites carry the same change.

## [0.7.18]

### Changed

- Probe the digest tool once at startup and inline the symlink test in packet-seal, merge the escaped-path guard in packet-prune and trim the drift suites (behavior unchanged).

## [0.7.17]

### Changed

- compose-statusline-wiring.sh reuses its shim-prefix recognizer when peeling a prefix and returns its syntax and shell tests directly; the compose, context-zone and statusline test suites read fixture files without a cat fork and share the mv shim builder; rate-limits's statusline-tee.sh resolves the tee enablement verdict once instead of in three branches. Synced copies refreshed. No behavior change.

## [0.7.16]

### Changed

- Refreshes this plugin's vendored copy of the shared check-retirements.sh helper from the canonical claude-config source after a behavior-preserving simplification: the dead top-level record field pre-initialization is gone (reset_record assigns every field before the first read), the unreachable length guards in strip_quotes are gone, and its test suite gained a shared fixture helper. Output, exit codes, and all 194 suite checks are unchanged.

## [0.7.15]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.7.14]

### Changed

- **`audit`: description prose no longer addresses the reader.** Anthropic's skill-authoring guidance keeps first and second person out of a description because it is injected into the system prompt; the rewritten clauses name the user, the session, or the repository instead. Quoted trigger phrases are unchanged.

## [0.7.13]

### Changed

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's em-dash gate reads.
- **The auditor agent's link to the `upstream-drift` convention is repointed.** That convention's
  fetch-route heading lost its doubled anchor separator when its em dash went, so the agent now
  cites `#reading-the-basis-the-fetch-route`.

## [0.7.12]

### Fixed

- **`lib/resolve-convention-home.sh`:** synced from claude-config. A UTF-8 BOM immediately before
  the BEGIN marker is stripped when scanning the marker line, so a Windows-authored pointer region
  still resolves.

## [0.7.11]

### Changed

- The audit context-gate and the setup context-usage probe now run `scripts/context-zone.sh`, a byte-identical synced copy of the context-usage zone resolver, instead of resolving the zone by hand from inlined band tables, a staleness window, a token-shape version floor and a combination rule; the copy and its `context-zone.test.sh` are registered in `scripts/cross-plugin-source-registry.txt` and held byte-identical by the new `scripts/sync-context-zone.sh --check` (prompt-audit follow-up F19).
- `scripts/zones-inline-drift.test.sh` now asserts the ten floor phrases against the synced resolver and the evidence-degraded marker path against the audit skill body, closing the resolver-versus-contract gap that byte-identity alone does not cover (prompt-audit follow-up F19).
- audit, auditor: dated records for the two live doc-page titles and the fork and cloud-scoping claims, and a recheck trigger for the six dated stamps that lacked one (prompt-audit follow-up F6)

## [0.7.10]

### Added

- **`audit`:** an Effort subsection that reads the caller's effort level through the
  `${CLAUDE_EFFORT}` substitution and uses it to select which step 5 review seams run. `low` runs
  `skill-quality:check` alone and skips the `review:fanout` / `review:quality-gate` breadth pass
  together with its absent-seam fallback, `medium` adds that pass over findings at or above the
  run's severity floor (a Step 4 contract-lock decision; unattended it defaults to every in-scope
  finding), and `high` and above run every seam, so behavior at the default level is
  unchanged. The context zone still decides *where* a seam runs and outranks effort on that
  question, so no effort level buys an inline review the dumb or unknown row requires be dispatched,
  and none trims an evidence flush. Steps 1 through 4 run in full at every level, and a run that
  skips the breadth pass says so beside the seam list in the write-up.

## [0.7.9]

### Changed

- audit: dropped the plan caveat and issue number from the step 2 dispatch rule, repointed four "above" references at `references/evidence-packet.md`, restated the slug and packet-count narration as current mechanism, replaced the "v1 value of interactivity" marker, rewrote the rung-4 and verb-contract notes as current rules, deleted the maintainer-addressed "Extending this skill" section, merged two near-synonym description triggers, lowered all-caps emphasis, and added a parallel-dispatch instruction for multi-target runs.
- audit references: dated the formatter-scope claim in `evidence-packet.md` with a recheck trigger, restated the `findings.md` fallback and the escape list as current facts, and removed the "Growable stub" maintainer lines from the five component-type lenses and the recurring-concerns preamble.
- auditor agent: dropped the hardcoded formatter count, stated the two-field citation rule once instead of four times, and lowered all-caps emphasis.
- setup: removed the doctrine-pilot aside and the retirement-manifest justification, and restated the retired-layer and dual-read sentences without "no longer" or "still".
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1 (docs/specs/prompt-audit-skills-2026-09.md).

## [0.7.8]

### Changed

- **`packet-seal.sh`: the seal loop's parallel counter removed.** `count` tracked exactly the
  number of entries the loop wrote, so the reported total now reads `${#files[@]}` directly.
  Output is identical because every arm of that loop that does not print a manifest line exits
  non-zero, so reaching the summary means each enumerated entry was written. No output or exit
  code changed.

## [0.7.7]

### Changed

- **audit:** rename the spoke directory `references/` to `reference/` so it
  matches the fleet majority (#3546).

## [0.7.6]

### Changed

- Convention-doc migration pilot (Phase 2d, ADR 0018). The team config surface moves from the dedicated `.claude/plugin-quality.md` cascade to a topic doc at the consumer's convention home (`<home>/plugin-quality/README.md`), bound by the config-cascade pointer line and resolved via the bundled `lib/resolve-convention-home.sh`. Ships `retirements.yaml` (`plugin-quality-r001` migrate for the tracked file, `plugin-quality-r002` delete for the overlay) with the synced `lib/check-retirements.sh`; setup `check` reports the resolver outcomes distinctly and the retirement findings, `apply` converges the pointer-line region and the topic doc with per-record gated cleanup. The retired user-global and overlay layers are no longer read anywhere, and their presence WARNs rather than being silently ignored; the dual-read window (old tracked file present) reads the file as authority with a visible WARN until cleaned.

## [0.7.5]

### Changed

- **`audit`: command frontmatter is graded against the live reference, not a hardcoded field
  pair.** `references/component-types/command.md` named `argument-hint` and `allowed-tools` as
  the frontmatter to read, uncited; it now points at the skills page's frontmatter reference
  (fetched at audit time) with the commands page for the legacy form, so the audit tracks the
  current field set instead of a two-field snapshot. Found in the 2026-08-31
  frontmatter-alignment sweep.

## [0.7.4]

### Changed

- **Comment-residue cleanup (`/code-tidying:audit-comment-residue`).** History narration, plan/session references, and stale back-references in code comments rewritten as present-tense rationale or removed. Comment-only, no behavior change.

## [0.7.3]

### Changed

- **`audit`'s evidence-packet specification moves to `references/evidence-packet.md`.** The packet
  layout, the `audit-notes.md` filename constraint, and the write-once discipline were 178 lines of
  specification sitting above the workflow that uses them. They are now one reference file with its
  own table of contents, carried on the skill's existing `Load when` index. The hub keeps the
  packet path and names the three things the spoke owns, because getting any of them wrong corrupts
  an audit silently rather than failing it. Docs-hygiene sweep, L2-progressive-disclosure.

## [0.7.2]

### Changed

- **The audit skill's six steps are a numbered list.** They were an inline 77-word sentence with
  seven clause interrupters; a sequence takes a numbered list. Docs-hygiene sweep,
  L8-write-for-humans.

## [0.7.1]

### Changed

- **Behavior-preserving simplification pass (repo-wide batch-simplify).** Comment-only
  corrections in `scripts/packet-seal.sh` (the `digest_of` doc now says it emits the bare
  hex digest, which it does; the enumeration comment says find-walk, not glob) and a typo
  fix in `packet-seal.test.sh`'s section header. Proven byte-identical outside comments
  with `--help` output unchanged; all 52 contract checks green.

## [0.7.0]

### Added

- **Doc-worthy gotcha harvest (#3359 retrospective).** The `auditor` agent's return contract
  gains a fourth field: operational lessons the evidence packet shows real usage hit (improvised
  workarounds, undocumented escapes that worked, repeatable failure triggers) that the audited
  component's own docs do not carry, each graded general (candidate doc addition, with a stated
  home) or situational (recorded only). The skill lens gains the matching check. An ai-slop
  audit surfaced this gap: the session's most valuable outputs were exactly such gotchas, and
  nothing in the return shape asked for them.

## [0.6.10]

### Changed

- **Instruction-surface de-slop (#2891, plugin-quality cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change.

## [0.6.9]

### Changed

- **Audit packet write-once justification matches measured hook reach (#3128
  S3).** Formatters do not match `Write|Edit` unconditionally and
  `hook::read_file_path` fails closed outside a project dir / git worktree.
  Config discovery is file-anchored / target-path-anchored, not cwd-anchored.
  The residual is a `$HOME`-rooted session with a home-level markdownlint
  config. The write-once / read-back / seal apparatus is kept against that
  residual; sealing proves non-alteration after write, never truth at write
  time.

## [0.6.8]

### Changed

- Normalized fleet-wide framing this plugin restates (cross-vendor advisor
  fallback, untrusted-content posture, attribution/idiom prose, all as touched) to the canonical
  SSOT wording, operable text kept inline with provenance-only citations (#2698).

## [0.6.7]

### Changed

- **Emitted work-item bodies keep the retrieval channel on every doc citation
  (#2864).** `reference/config.md`'s markdown-item body schema asked only for
  "evidence + doc citations". The auditor's output contract and `audit` step 3
  already require URL, fetch date, retrieval channel, and a byte count or line
  number, and treat a citation missing either field as unverified. The
  emit schema then dropped those fields, so a maintainer reading the filed item
  could not tell a rung-1 `curl` from summarizer output. The body schema now
  requires the same four citation parts, and a citation that omits the channel
  or the count is emitted as **unverified**.

## [0.6.6]

### Changed

- **Hooks-reference fragment retarget (#2907).** The audit hook checklist cited
  `code.claude.com/docs/en/hooks#exit-codes`. That heading is gone; the current parent section is
  `#exit-code-output`. Link only. No audit-step change.

## [0.6.5]

### Changed

- **Explicit `disable-model-invocation` on `audit` (#2968).** The skill now states the
  invocation mode the harness already applied for an absent key (`false`), so the choice is
  auditable and gated by `skill-quality:check` check 24. No behavior change. Rubric:
  `docs/conventions/invocation-mode/README.md`.

## [0.6.4]

Supersedes an intra-development entry of this same branch that was never published: it described an
intermediate state of this work that review then reversed, so the two would have contradicted each
other inside one release. Folded into this entry, which describes what actually ships. The `0.6.3`
number went to the repository-wide batch-simplify pass that landed on `main` while this branch was
in review, so this work ships as `0.6.4` and that entry is kept below unchanged.

### Changed

- **The `auditor` grounds harness claims on the raw-markdown `curl` route, not `WebFetch`
  (issue 2854).** Step 3 of `agents/auditor.md` prescribed `WebFetch` as the default for every
  harness-behavior claim a finding rests on. That is rung 2 of the ladder in
  `docs/conventions/upstream-drift/README.md`, which the convention labels *degraded* and which
  truncates long pages silently, which makes "not in the response" indistinguishable from "not on
  the page". The step now names the convention's rung-1 route (`curl` the `.md` channel to a file,
  search the file locally) as the default and cites that convention as the owning record. The
  tool-honesty note was amended in step: the step-3 `curl` joins Bash's enumerated uses, and the
  network clause now permits it alongside `WebFetch` instead of capping network reach at `WebFetch`.
  Realized cost that motivated this: two fabricated doc quotes, each grounding a finding, reached filed-ready
  drafts in one audit chain, both attributed verbatim to the hooks reference, neither present in it.
- **A quotation must survive a literal substring search of the fetched bytes, the FULL span that
  gets emitted, not a fragment of it.** A check on a *distinctive fragment* proves the fragment and
  nothing around it, so a genuine fragment spliced into a recalled surrounding sentence would clear
  it: the very fabrication this change exists to stop. Step 3 requires the complete quoted span
  exactly as it will appear in the finding to match under `grep -c -F` against the saved file, and
  says what to do when the wording crosses a newline (`grep -F` is line-oriented): quote the single
  line carrying the claim, or emit each line as its own separately-verified span.
  Never verify one line and emit more.
- **`WebFetch` is a real rung-2 fallback, in two cases, and never a dead end.** It applies where the
  `.md` channel does not resolve for the page **or** where `curl` is not installed on the host
  (`command -v curl`). The rung-1 command is mandatory but not universally present, and a Git Bash
  or Linux host without it would otherwise lose doc grounding entirely, having previously worked
  through the built-in fetch tool. Either case is **recorded as rung 2**, and a rung-2 read grounds
  a claim on the same terms as rung 1: the full emitted span matches, and the read shows it arrived
  whole. A claim is unverified when **no** channel produced the bytes, when the read arrived
  truncated, or when the emitted span did not match, never when the preferred channel was merely
  unavailable. Rung 2 still never grounds an **absence** claim, because its truncation is silent.
  `README.md`'s Requirements section declares `curl` in the same optional-with-degradation shape it
  already uses for `gh` and `jq`.
- **The step stands alone from a plugin cache.** The auditor often runs from an installed plugin
  cache, where this repo's convention file may not be on disk, so a step that only pointed at it
  could be unexecutable. The rules the step needs are stated inline (the rung-1 route, the
  canonical-slug and first-heading identity checks that make an absence assertable, including the
  carve-out that a differently-worded title is still the right page, and the substring check), with the
  convention named as the owning record for the full text rather than as a required dereference. The
  agent's closing contract and its network clause were widened to match: both previously forbade the
  fetch and the scratch file the new step requires.
- **Doc citations carry their retrieval channel AND a byte count or line number, enforced at both
  ends.** The agent's output contract requires both alongside the URL and fetch date, and states
  what a rung-2 read records in place of a `wc -c` byte count so the two rungs are held to a
  contract each can actually satisfy. `skills/audit/SKILL.md` step 3 records a finding whose citation
  omits **either** field as unverified, since a channel with no count and no line is a half-citation.
  The requirement binds where the output is consumed, not only where it is produced. The rung-2
  substitute obeys the same "either" rule: its retrieved size and its arrived-whole confirmation are
  independently mandatory, so a rung-2 read carrying a size but no closing-section confirmation is
  unverified rather than grounded. Such a read is silently truncated, the one failure rung 2 cannot
  detect for itself.

## [0.6.3]

### Changed

- Behavior-preserving simplifications from the repository-wide batch-simplify pass:
  duplicated helpers folded, dead code and redundant constructs removed, no functional
  change. Every group was verified by a fresh-context verifier agent against the
  plugin's own test suite.

## [0.6.2]

### Changed

- **Adopt upstream-drift stamp on hook audit exit-code semantics (#2297 carrier 1).** The
  component-type checklist now carries basis, as-of date, and a recheck trigger for the
  PreToolUse/PostToolUse exit-code contract instead of an unstamped harness assertion.

## [0.6.1]

### Changed

- **Upstream doc stamps re-verified against the live pages (2026-08-10).** Each dated claim below was re-checked against the complete raw markdown source of the page it cites (`https://code.claude.com/docs/en/<page>.md`), not a summarized fetch, and each was confirmed by a verbatim quote before its stamp was refreshed. No claim changed; only the verification dates moved.

  - `scripts/packet-seal.sh`, `agents/auditor.md`, `skills/audit/SKILL.md`: `PostToolUse`
    firing after a tool call succeeds, and a matcher keying on the tool name, both still stated in
    the hooks reference. The tamper-evidence rationale is unchanged.
  - `skills/audit/references/component-types/config.md`: the monitor `when` trigger, its
    `"always"` default, and `"on-skill-invoke:<skill-name>"` (plugins reference, monitors).

## [0.6.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.5.1] - 2026-08-08

### Changed

- **`audit`'s description drops its shouted trigger qualifier.** "Use WHENEVER you are vetting,
  reviewing, stress-testing, or hardening a plugin component" now reads "Use when vetting, …"; the
  concrete trigger phrases listed immediately after are what actually route the skill, so the
  emphasis added nothing.

## [0.5.0] - 2026-08-04

### Added

- **Config lens covers plugin-shipped harness config files.** The plugins guide
  (<https://code.claude.com/docs/en/plugins>, fetched 2026-08-04) specifies three plugin-root
  config surfaces the lens predated, each with a silent failure mode worth auditing:
  `settings.json` (only `agent` and `subagentStatusLine` supported; unknown keys silently ignored;
  wins over `settings` in `plugin.json`), `.lsp.json` (an invalid entry is skipped, and only
  `claude --debug` says why; a failed start surfaces in the `/plugin` Errors tab), and
  `monitors/monitors.json` (start governed by the `when` trigger: `"always"` default vs
  `"on-skill-invoke:<skill-name>"`; every stdout line reaches Claude as a notification).
  `config.md` now names the surfaces and their checks, and the hub's index row routes them there.

## [0.4.0] - 2026-07-31

### Added

- **`scripts/packet-prune.sh`: retention as a mechanism instead of prose (#1808).** The rule was
  a sentence telling the model to "delete packet directories older than 30 days": an unbounded
  recursive delete, over the one tree that also holds the only durable copy of an unattended run's
  emitted work item, left entirely to model obedience. The two safety properties now live in the
  script and hold whether or not the paragraph is read: it is **dry-run by default**, and it
  **never deletes a packet containing `item.md`** at any age, because step 6's unattended clause
  sends every unattended run to rung 4 and makes that file the sole copy of the audit's entire
  output. Age is graded from the nonce directory NAME, not mtime, so retention does not depend on
  the same in-place mutation the packet exists to resist; an ungradable name is reported and kept.
  "Ungradable" is decided by round-tripping the calendar value through `date`, not by the name's
  character shape: `00000000T000000Z` matches the nonce pattern exactly, names no instant that
  exists, and sorts below every cutoff, so a shape-only test classified it `DELETE` and `--apply`
  destroyed it. That is the precise fail-closed violation the rule exists to prevent. A value the
  implementation rejects (GNU) or silently normalizes to another day (BSD turns Feb 31 into Mar 3)
  cannot round-trip identically, and any uncertainty routes to `UNPARSABLE`, never to `DELETE`.
  Failing closed silently would be its own defect: a `date` that exists but cannot
  round-trip would grade every packet ungradable, stopping retention forever while still reporting
  success. So the already-validated cutoff is run through the same path at startup, and a userland
  that cannot reproduce a known-good nonce is refused with exit 2 like a missing `date`. That
  self-check is also the only thing that can catch a broken BSD branch, which no GNU-only CI reaches.
  The root must be named `evidence`, so a mistyped path is refused before anything is walked, and
  containment is re-established **per candidate** by canonicalizing it. Checking only the root let
  a symlinked session directory yield a path whose real location is outside the tree, which an
  independent review reproduced as an `rm -rf` outside the evidence root. Such candidates report
  `ESCAPED` and are skipped; deletion targets the canonical path. The `item.md` search is recursive
  and case-insensitive, because a deliverable one directory down is exactly as unrecoverable. A
  delete that fails is its own `FAILED` verdict and exits 1, so an incomplete retention pass is not
  indistinguishable from a clean one; a dry run reports `would-delete=` rather than `deleted=`.
- **`scripts/packet-seal.sh`: tamper-evidence for packet files (#1808).** `record` writes a
  `packet.sha256` manifest; `verify` reports `MATCH`/`CHANGED`/`MISSING`/`UNSEALED` per file and
  fails closed on a packet it cannot grade. The resume rule and the `auditor` both verify before
  trusting packet content. Altered and merely-unsealed are **separate exit codes** (1 vs 3): a
  packet legitimately gains files after its last seal: `contract.md` at step 4 and `item.md` at step
  6, both of which now re-seal. Collapsing the two codes would have made the ordinary interrupted-run
  packet, the exact case resume exists for, report as tampered. `record` refuses to reseal over an
  already-divergent file rather than laundering the rewrite into a fresh digest, enumeration covers
  everything that is not a directory (a `-type f` walk could not see symlinks, so an all-symlink
  packet sealed zero files and then verified "intact"), and a symlink packet entry is refused
  outright rather than digested, the whole class and not just escaping links, because resolving a
  target portably would need GNU-only `readlink -f` and a packet never legitimately holds a link.
  Exit 0 states its own limit: nothing changed *since the seal*, which is not a claim the content
  is pristine.

### Fixed

- **The resume rule no longer breaks on a multi-target audit (#1808).** It re-derived the packet
  path by re-sanitizing the raw argument into a single expected slug, while the packet model, slug
  rule, and `argument-hint` were all singular. A request like "audit the plugins we used" resolves
  to several components, the run reasonably allocates one conforming packet per component, and the
  re-derived slug then matches **no directory at all**, so a post-compaction resume concludes the
  findings are missing from a run that produced six packets. Fan-out is now documented behavior
  rather than an undocumented improvisation: the argument resolves to a LIST of targets, each gets
  its own packet under a slug derived from the **resolved component identity** (capped at 64
  characters, which also retires the Windows 260-character path hazard), and resume
  **enumerates** the session directory instead of deriving one slug. Enumeration reads no pointer,
  so unlike a name taken from packet content it cannot be *steered* by audited content, but it is
  not unconditionally trustworthy: the `auditor` holds Write, so an auditor subverted by an
  injection could plant a sibling slug that enumeration would pick up. Resume therefore reports the
  enumerated slug set rather than silently consuming it. Enumeration is also **grouped by run**: a
  session directory accumulates every audit that session ran, so taking every slug and
  independently picking each one's latest nonce mixed runs: audit A, later audit only B, and
  resuming B also loaded A's packet and carried its stale findings into the union contract and the
  emit. The run nonce is the discriminator, now pinned as one value computed once at run start and
  reused for every target packet, and advanced when the name is already taken so two runs in the
  same second cannot share one (re-deriving it per target would straddle a second boundary and
  split one run into several; sharing it would merge two). Resume groups the enumerated pairs by
  nonce, one nonce to one run, and never unions across groups. Selection is deliberately *not* a
  bare greatest-nonce rule: a later run that died in step 1 leaves a findings-less packet whose
  nonce outsorts everything, and picking on that alone would report an earlier run's complete
  sealed packets as missing. Every group is reported with its slug set and whether it holds
  grounded findings, the selected group is named along with the reason, and an unselected group is
  set aside visibly rather than reduced to a count, which is also what keeps a planted slug under
  an attacker-chosen high nonce from silently becoming the whole selection.
- **Packet files are declared write-once, and their mutation by sibling hooks is now detectable
  (#1808).** The guardrail section anticipated a write being *rejected*; the likelier event is the
  write succeeding and the content being rewritten underneath it. `PostToolUse` runs after a tool
  call succeeds, may rewrite content, and matches on **tool name**
  (<https://code.claude.com/docs/en/hooks>, fetched 2026-07-31), so every sibling plugin
  registering `Write|Edit` post-processes every packet write, and two such formatters ship in this
  fleet. Observed damage hit verbatim quotations and code-span identifiers, the two content
  classes a packet exists to preserve, and it is silent with respect to the artifact: the notice
  goes to the *session*, the very context the packet outlives. Three rules now apply: write once
  (a correction is a new file, since the autocorrect has no memory and reverts hand-repairs),
  read back immediately after each write, and seal. The scope is stated honestly: the digest
  cannot detect the FIRST in-place rewrite (any later tool call necessarily hashes the
  already-rewritten bytes), and the read-back is that detector. What the digest does do is turn
  every divergence after the seal from silent into reported. Three tempting escapes are recorded as disproved rather than
  left to be re-proposed: a non-`.md` extension, a `typos`/`markdownlint` opt-out, and a shell
  redirect that dodges the matcher (a hook bypass the fleet's own guardrails block by design).
- **The `${CLAUDE_PLUGIN_DATA}` harness claim was false (#1808).** The packet section asserted the
  token "does NOT substitute in skill markdown"; the plugins reference puts skill and agent content
  in the "anywhere the placeholder appears" row alongside hook and monitor commands
  (<https://code.claude.com/docs/en/plugins-reference>, fetched 2026-07-31). Corrected in place.
  The prescribed manual derivation was itself doc-correct and is kept as the fallback. Fixed here
  rather than deferred because this release's script invocations use `${CLAUDE_PLUGIN_ROOT}` in the
  same files, which the false claim would have told a reader could not work.
- **The backstop persist seals last, after the provenance write (#1808).** Step 3's
  both-writes-refused path sealed immediately after writing the recovered findings and only then
  created `evidence-<n>.md`, so following it literally left the provenance file written past the
  last seal, and the resume rule's mandatory verify then reported `UNSEALED` (exit 3) on *every*
  backstop-recovered packet. The packet class whose provenance most needs to be trustworthy was the
  one class that always arrived partly unsealed. The step now writes the findings, reads them back,
  records the provenance, and seals **once, after every write the step makes**, matching write-once
  rule 3's "when a step's packet writes are complete".
- **The `auditor` enumerates `evidence*.md` instead of assuming `evidence.md` (#1808).** Real
  packets carry supplementary `evidence-<n>.md` files, and the write-once rule above makes more of
  them, so a read of one assumed name that fails is not evidence the packet is empty.

## [0.3.1] - 2026-07-30

### Fixed

- **The dispatching session now verifies the packet's grounded findings landed, and persists them
  when the `auditor` could not (#1674).** 0.2.0 moved the packet filename out of the report-name
  class and 0.2.1 taught the resume rule the fallback name, but neither closed the case where
  *every* packet write is refused inside the subagent. The `auditor` was told to return its
  findings as text; nothing told the main session to catch them, so the compaction-surviving
  guarantee held only when the operator happened to re-persist the returned text by hand, an
  undocumented step. Step 3 now opens with a persist-check: probe the Resume rule's closed set of
  grounded-findings basenames, and on the `auditor`'s documented both-names-refused return, write
  the returned findings verbatim into the packet (`audit-notes.md`, falling back to
  `audit-data.md`) before presenting or advancing. This is a backstop, not a relocation. The
  dispatching session is itself a subagent under a loop lane, so the filename rule remains the
  primary defense.
- **A refused main-thread write is now a named blocker, not a shrug.** When the dispatching
  session's own writes are refused too, step 3 reproduces the findings inline and stops before the
  contract lock, rather than locking a contract over findings that exist nowhere durable, the
  same ungrounded contract the resume rule already refuses to carry.
- **The both-names-refused return got a machine-visible marker.** `agents/auditor.md` now requires
  that return to open with the literal ASCII line `PACKET WRITE REFUSED: full findings inline` and to
  carry the COMPLETE findings in place of the summary form, since a refusal mentioned in passing
  reads as a successful run with a caveat and a one-line-per-finding summary is not a ledger the
  main session can persist on the agent's behalf. Step 3 correspondingly refuses to write a
  summary into the packet under a closed-set name: presence of one of those names is precisely
  what tells a resumed session the grounded findings exist, so doing so would forge the ledger
  instead of recovering it.
- **Backstop-persisted findings carry their provenance.** The backstop write keys on a
  marker-string match with no independent confirmation a write was attempted and refused, so step
  3 records the backstop path in `evidence.md`, and step 4's unattended contract lock marks each
  such finding `backstop-persisted: unverified` rather than extending the severities-stand-as-is
  rule to the least-verified route into the packet.

## [0.3.0] - 2026-07-26

### Changed

- **Context-gate migrated to the context-usage reader contract's v2 band shape (#1475).** The
  gate now understands the token shape: `zones.json` validity is evaluated per shape (percentage
  keys as before; optional `token_bands` with per-window-class rows, where absent is valid
  zero-config), the inlined fallback floor carries both the percentage bands (50/75) and the
  window-class token bands (200k class 100000/160000, 1M class 200000/400000, over occupancy =
  `total_input_tokens + total_output_tokens`), and the reader contract's combination rule is
  inlined verbatim: when both shapes are computable, the worse zone wins (conservative-min); when
  only one is computable, it stands alone; when neither is, the zone is unknown. This removes the
  documented split-brain hazard where a token-shape `zones.json` would have been rejected
  wholesale in favor of the stale inlined 50/75 table. The compaction override now also
  recognizes context-usage's new evidence-degraded marker
  (`~/.claude/context-usage/context/<session_id>.compacted`). The inlined token shape also carries
  the contract's version floor: it is computable only when the snapshot's `cli_version` is present,
  purely numeric dotted, and >= 2.1.132, because before that release the token fields were
  cumulative session totals and a cumulative value below the window size is indistinguishable from
  a real occupancy.

### Added

- **`scripts/zones-inline-drift.test.sh`**, the consumer-lane drift check the reader contract's
  "Inline-floor ownership" rule has always named but nothing implemented: asserts every
  inlined floor phrase the gate depends on (staleness window, snapshot/zones/marker paths, both band
  shapes, the token-shape version floor, the combination-rule sentence) appears in BOTH this skill
  and the context-usage reader contract after normalization. Runs in the repo's plugin-gate CI job via the shared
  `*.test.sh` discovery; SKIPs cleanly in an installed plugin cache where the sibling contract
  file is unreachable.

## [0.2.2] - 2026-07-29

### Changed

- **`auditor` agent pins `effort: high`.** The auditor is a consequential-verdict lane; the pin
  keeps its audits from silently degrading when the dispatching session runs at a lowered effort
  level, per the marketplace effort-tier rules (PLUGIN-PHILOSOPHY.md, "Effort tiers").

## [0.2.1] - 2026-07-26

### Fixed

- **The compaction resume rule could not find the packet's findings file after the rename fallback
  fired (#1592).** 0.2.0 documented a fallback that writes the grounded findings to `audit-data.md`
  when the subagent report-file guardrail also rejects `audit-notes.md`, but the resume rule
  accepted only `audit-notes.md` or a legacy `findings.md`. A compaction after that fallback
  therefore dropped the findings file from the deterministic recovery path, the exact loss the
  packet exists to prevent, even though the substitution had been recorded in `evidence.md`.

  The rule now probes a **closed set** of three basenames: `audit-notes.md`, `audit-data.md`, and
  the legacy `findings.md`. The rename fallback may only choose from that set, so resume never
  needs a pointer telling it what to open. Raised in review on #1569; the fix missed that PR's merge.

  Two further review findings on the fix itself shaped the final design:

  - **The findings pointer must not come from `evidence.md` (P1, prompt injection).** An earlier
    revision had resume read the filename recorded there. `evidence.md` records what the audited
    component printed, which is DATA under audit per the skill's own standing untrusted-content
    posture. A forged substitution record could have redirected a post-compaction resume onto an
    attacker-chosen file and suppressed or replaced the real findings. Closing the name set removes
    the pointer, and with it the injection surface; the `evidence.md` note is now explicitly a
    courtesy for human readers, not an input.
  - **A missing findings file must be surfaced, not shrugged off (P2).** An earlier revision told a
    resumed session to treat every non-empty packet file as in-scope rather than concluding the
    findings were gone, which would let an interrupted auditor (dispatch died before persisting, or
    every write refused) flow into contract lock and emit with no grounded findings at all. Every
    initialized packet already holds a non-empty `evidence.md`, so "some file exists" was never
    evidence that findings do. Resume now stops and re-runs step 2 when none of the closed set is
    present.

## [0.2.0] - 2026-07-26

### Changed

- **The evidence packet's grounded-findings file is renamed `findings.md` → `audit-notes.md`
  (#1565).** Some subagent contexts run a Write-tool guardrail that rejects report-shaped
  *filenames*: "Subagents should return findings as text, not write report files". The
  packet write is refused for what the file is called, not what it contains or where it goes. Both
  writers in this workflow can sit inside such a context: the `auditor` of step 2 is a subagent by
  construction, and the dispatching session is one whenever the skill is invoked from a loop lane
  or another agent, so "let the main thread write it" is not a fallback that reliably exists. The
  rename was verified empirically this session: `findings.md` and `analysis.md` were both rejected
  from a subagent, while byte-identical content written as `audit-notes.md`, `audit-packet-data.md`
  and `packet-findings.json` all succeeded. The guardrail keys on the filename alone. The
  compaction resume rule now reads `audit-notes.md` **or** a legacy `findings.md`, so packets
  already on disk stay recoverable. The guardrail is documented in the skill as **observed
  harness behavior, not documented behavior**: it appears on no official page (sub-agents
  reference checked 2026-07-26, <https://code.claude.com/docs/en/sub-agents>, which documents
  write restriction only at tool-access granularity via `disallowedTools`), so a filename outside
  the report/summary/findings/analysis class is the primary defense and a second rename is the
  documented backstop.

### Added

- **Step 4 (contract lock) gains an autonomous-invocation clause (#1566).** The step was
  written as unconditionally interactive with no branch for an unattended dispatch, so every
  loop-lane invocation re-improvised its own fallback. It now performs the step from derived
  answers rather than skipping it, using the same two rules `/work-items:setup` applies on its
  unattended path: a decision whose recommended answer is safe resolves to it silently and is
  recorded as auto-resolved; a decision with no safe default is reported as a named blocker rather
  than guessed. A per-decision table covers scope, severity calibration, named assumptions, and
  emit target. `contract.md` records `autonomous: true` so a later reader can tell which answers
  came from a human.

  The emit-target row does **not** block when the ladder's rungs 1–2 both miss. An earlier revision
  of this entry called an unresolved target a blocker, which contradicted step 6. That step sends
  every unattended run to rung 4 regardless of whether 1–2 resolved, and `reference/config.md`
  names "no repo" as one of rung 4's own entry conditions. Blocking would have stranded exactly the
  targetless runs rung 4 exists for: a plugin loaded with `--plugin-dir` has no marketplace
  registration to infer from and no tracked config, and is the case most likely to be audited
  unattended. The row now records which rung would have been taken, or that none resolved, and the
  emit lands on rung 4 either way.
- **Step 6 (egress gate) gains an autonomous-invocation clause that does NOT relax the gate
  (#1566).** The originating report proposed treating step 6 as having "the identical issue" as
  step 4; that half is **refuted**. Step 4 has no external side effect, so deriving its answers is
  safe; step 6's draft+confirm surface is the recorded override that lets a read-only `audit` verb
  mutate at all, and an absent confirmer is not an implicit confirmation. An unattended run
  therefore falls to sink-ladder rung 4 unconditionally: the complete item is written locally as
  `item.md` and the run reports the rung and identity it would have used, then stops. No auto-file
  mode is introduced: rung 4 was already the one path the gate does not cover, because it produces
  no external effect.
- Two evals covering both clauses, including an anti-pattern eval asserting that an unattended
  invocation must not emit externally.

## [0.1.2] - 2026-07-25

### Changed

- `skills/audit` step 2 no longer justifies its dispatch by what a fork inherits. Three successive
  rationales for rejecting `context: fork` were each defeated in review, so the requirement is now
  stated as an invariant the step must satisfy: a context that carries the evidence packet but
  **not** this session's conversation history or prior reasoning, plus a named dispatch target that
  makes the dispatch site auditable. The `auditor` agent supplies both, and the packet crossing the
  boundary is deliberate, since the agent reads it as ground truth. The framing holds either way on
  #1258, which reports the Agent tool's `fork` subagent type not inheriting the conversation in
  practice, against its documentation.

## [0.1.1] - 2026-07-24

### Fixed

- `skills/audit` step 2 no longer claims a fork "would inherit this session's degraded history".
  That is false for a skill's `context: fork` frontmatter, which starts the subagent with no
  conversation history; conversation inheritance belongs to the Agent tool's separate `fork`
  subagent type. The step now names that type explicitly and also forbids running inline.
- `skills/audit/references/component-types/skill.md` composition lens no longer asserts that a
  forked sub-skill "loses history" as a defect; it asks whether the inline-vs-`context: fork`
  choice matches what the step needs, and names the mechanism.
- `agents/auditor.md` says why it has no conversation history, that it is a named subagent rather
  than a conversation fork, instead of leaving "by design" for the reader to interpret.

## [0.1.0] - 2026-07-24

### Added

- `skills/audit`: six-step post-use component audit (`/plugin-quality:audit
  <plugin>[:<component>]`): evidence capture into a compaction-proof packet, map+ground in the
  fresh `auditor` subagent with per-topic fresh-docs verification, blindspot + candidates,
  interactive contract lock, presence-gated review seams, sink emit behind the draft+confirm
  egress gate (acting `gh` account surfaced). Context-gate over context-usage snapshots with a
  per-zone decision table; conservative on unknown. Evals incl. conservative-dispatch and
  prompt-injection anti-pattern cases.
- `agents/auditor.md`: fresh-context audit specialist (steps 2–3) with an honest Bash grant and
  the standing untrusted-content instruction.
- `skills/audit/references/`: recurring-concerns checklist + five component-type lenses, ported
  from the retiring machine-local skill and generalized.
- `reference/config.md`: `.claude/plugin-quality.md` cascade surface (per-key override), sink
  resolution ladder, markdown item schema (byte-compatible with the cross-terminal handoff inbox
  contract), work-items seam boundary.
- `skills/setup`: `check` (gh + acting account, context-usage seam → dispatch mode, config
  provenance) / `apply` (tracked config only), with evals.
