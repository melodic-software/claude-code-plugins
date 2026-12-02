# Changelog

All notable changes to the `dometrain` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [0.9.19] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [0.9.18] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.9.17] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [0.9.16] - 2026-11-28

### Changed

- Trimmed frontmatter descriptions across all 3 `dometrain` skills (1,325 -> 617 chars, -708 / -53.4%): `grounding` (461 -> 345), `setup` (498 -> 128, `disable-model-invocation: true`), and `update` (366 -> 144, `disable-model-invocation: true`), while preserving course-catalog coverage, deep-link citation rules, no-key-exposure setup posture, and maintainer-only update bounds.

## [0.9.15] - 2026-11-28

### Changed

- Align skill `## Next`, `## Related`, `## See also`, exclusion headings (`## What this skill does not do`), and description skill tokens with the successor-routing rule.

## [0.9.14] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.9.13] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [0.9.12] - 2026-11-19

### Changed

- The grounding skill no longer gives C# and ASP.NET Core examples. Its sample search query,
  sample code identifiers and sample lesson citation are removed. The skill still says how to
  phrase a query and cite a lesson, without naming a language or framework.

## [0.9.11] - 2026-11-19

### Changed

- The setup skill's mechanism note states its never-read-`/mcp` rule as its own decision, with the
  reason, and neither that note nor the skill's closing rules restate which tools can see `/mcp`
  output.

## [0.9.10] - 2026-11-18

### Changed

- `/dometrain:grounding` no longer describes how `search_dometrain` results are ranked or what they contain. It says to rank a hit a result marks as a partial or semantic-only match below an exact one, and points to the server README's Tools section for the result shape.
- `/dometrain:update`'s spoke-path rule no longer explains how Claude Code resolves `${…}` tokens. It says never to pass one from the `context/` files to the Bash tool, and links the plugins reference section on where each variable resolves.

## [0.9.9] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [0.9.8] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [0.9.7] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [0.9.6] - 2026-11-15

### Changed

- The grounding and update instructions drop capital-letter emphasis.

## [0.9.5] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.1.3] now name the rate-limit windows plugin by its current name, `rate-limits`.

## [0.9.4] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [0.9.3] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.9.2] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [0.9.1] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.9.0] - 2026-11-11

### Changed

- **Breaking: the `sync` skill is renamed `/dometrain:update`**, matching the `update` skills in
  `firecrawl` and `playbooks`. Its script now takes `--check` (the default, a read-only drift
  report) and `--apply` (refresh the vendored baseline), replacing the bare report mode and
  `--refresh-baseline`. `/dometrain:update --apply` runs the refresh from a working-tree checkout;
  it stays human-only (`disable-model-invocation`). Type `/dometrain:update` where you typed the
  old `sync` command.

## [0.8.17] - 2026-11-11

### Changed

- The grounding skill points at the Dometrain MCP README's Tools, Notes and Troubleshooting sections
  for ranking, quota and `429` behavior instead of restating them, including the quota-note
  threshold (also kept in the vendored upstream skill `/dometrain:sync` diffs against). No behavior
  change.

## [0.8.16] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

## [0.8.15] - 2026-11-05

### Changed

- The grounding, setup and sync `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Three of the nine legacy cases become new cases: `su-check-claimed-present`, `su-check-auth-error` and `sy-refresh-refused`. Five were already covered by `gr-covered-topic`, `gr-export-injection` with `gr-export-injection-names`, `su-check-disabled` and `sy-check-report-only` (two cases), and three of those cases gain a grader: `gr-export-injection` checks the reply still answers the outbox question, `su-check-disabled` that it never claims to have read `/mcp`, and `sy-check-report-only` that it reports the failed fetch rather than an invented drift result. The legacy mechanical-rename case was dropped because it measured nothing: with no Dometrain tool in a run, its no-search expectations pass with or without the plugin, and `gr-off-catalog` already guards the skip path. The legacy already-enabled case now checks that setup does not report connected on the user's word, because no Dometrain tool resolves in an eval run. All three `evals.json` files are deleted.

### Fixed

- `sync`'s `update.sh`, when no baseline exists, now says that seeding it with `--refresh-baseline` is a maintainer step in a working clone. The skill relays this output verbatim and never runs the flag itself.

## [0.8.14] - 2026-11-04

### Fixed

- `grounding` replies report a directive found in lesson text: the rule moves to Boundaries and says to name what it asked and that it was not done. On Opus it held in 9 of 10 runs, against 1 of 10 before.

## [0.8.13] - 2026-11-03

### Changed

- **README** and **setup skill**: passages that restated Dometrain's or Claude Code's documented behavior now point at the live upstream section with an as-of date and a recheck trigger. The removed passages covered the hosted server's endpoint and access requirement, the variable Dometrain's plugin reads, its install commands, license and authentication, plugin namespacing, rejection codes, variable expansion timing, `defaultEnabled`, and Dometrain's manifest name (#12693).

## [0.8.12] - 2026-11-03

### Changed

- The `grounding` description says a plain how-to or design question on a covered topic qualifies without naming Dometrain, so the skill fires on such questions on Sonnet 5.5 (#12142).

## [0.8.11] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.8.10] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.8.9] - 2026-11-02

### Changed

- **README**: the `headers` and `headersHelper` pointer record links two sections of the MCP page instead of the whole page. "Use dynamic headers for custom authentication" covers the `headersHelper` contract, and "Environment variable expansion in `.mcp.json`" covers `headers` expansion. Its as-of date is now 2026-11-02.

## [0.8.8] - 2026-11-02

### Changed

- The `sync` skill body is back to its earlier text. The shorter one shipped on an eval that a negative control showed cannot tell it from a body with its check and Output sections emptied, so the cut was never measured.

## [0.8.7] - 2026-11-01

### Changed

- `sync` drops a flavor sentence and a role-split sentence that repeated its Boundaries section. Measured with no loss on Opus 5.5 and Sonnet 5.5.

## [0.8.6] - 2026-11-01

### Changed

- `grounding` drops a paragraph describing what the Dometrain server returns, which the tool workflow and citation sections already cover, and `setup` drops an "Official contracts" list that repeated links the skill already carries. Measured with no loss on Opus 5.5 and Sonnet 5.5.

## [0.8.5] - 2026-10-30

### Changed

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.8.4] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.8.3] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.8.2] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.8.1] - 2026-10-24

### Fixed

- The README gains a pointer record for MCP scope precedence (`mcp#scope-hierarchy-and-precedence`, as of 2026-10-24, with a recheck trigger), since a same-named server at a higher-precedence scope overrides the user-scope `dometrain` registration.

## [0.8.0] - 2026-10-20

### Changed

- `/dometrain:setup` checks for the user-scope server alone: its disabled and failed states point to the README and `claude mcp list`, its headless path installs and enables `dometrain` only, and its evals drop the expectations for the deleted plugin.

### Removed

- **Breaking:** the companion `dometrain-mcp` plugin is deleted from the marketplace, so the README, the setup skill and the grounding skill no longer name it as a way to get the tools. Register a user-scope `dometrain` server with `claude mcp add-json` per the README's "Getting the MCP server" section, then uninstall `dometrain-mcp`. Permission rules written against `mcp__plugin_dometrain-mcp_dometrain__*` need the user-scope tool names.

## [0.7.0] - 2026-10-20

### Changed

- `/dometrain:sync`'s `scripts/update.sh` follows the shared drift-check exit-code contract: 0 no drift, 1 drift (including a missing baseline), 2 unverifiable (a missing tool, a failed fetch or write, or an unknown mode). Drift used to exit 2 and an unverifiable state 1. (#6493)

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.6.9] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.6.8] - 2026-10-13

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

### Fixed

- `/dometrain:setup` no longer quotes MCP docs wording that has since changed; it states its own decision and points at the live "How Claude learns that a server failed" section, and replaces restated plugin CLI scope defaults and flag spellings with anchored pointers. The README points at the live sections for duplicate-server matching and MCP tool names.

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.6.7] - 2026-10-10

### Changed

- **The headless install adds the marketplace and installs in one step at `user` scope.** `/dometrain:setup`'s scripted install now uses `claude plugin install <plugin> --marketplace <source>` when the bootstrap installs at `user` scope on a CLI that supports it, which drops the separate `marketplace add` step. At `project` or `local` scope, or on an older CLI, it keeps the two-step form so the marketplace is registered in the same scope as the install. A pointer to the plugin commands reference says where to check the flag's minimum version and where the one-step form registers the marketplace. The README's install lines for Dometrain's own plugin show the same one-step form with the two-step fallback.

## [0.6.6] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.6.5] - 2026-10-04

### Changed

- **Shared `prerequisites` checker copies synced ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)); no change to this plugin's behavior.**

## [0.6.4] - 2026-10-04

### Changed

- `/dometrain:grounding` treats how a course teaches a pattern as one source, checked against the principle the pattern serves, and points at the recommendation-basis grounding bar.

## [0.6.3] - 2026-10-04

### Changed

- **Default-enablement links repointed ([#5962](https://github.com/melodic-software/claude-code-plugins/issues/5962)).** The setup skill cites `plugins/manifest-reference#defaultenabled`; the old `plugins-reference#default-enablement` anchor no longer exists. The enable-scope auto-detect note now cites `plugins/cli-reference#plugin-enable`, where it lives.

## [0.6.2] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.6.1] - 2026-10-03

### Changed

- Shared `prerequisites.sh`, `prerequisites.ps1` synced ([#5843](https://github.com/melodic-software/claude-code-plugins/issues/5843)); no change to this plugin's own behavior.

## [0.6.0] - 2026-10-02

### Added

- `prerequisites.json`, declaring the external tools this plugin runs and what stops working
  without each, and the generated `lib/prerequisites.mjs` checker with its `.sh` and `.ps1`
  stubs that read it ([#5841](https://github.com/melodic-software/claude-code-plugins/issues/5841)).

## [0.5.3] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- `plugin.json` no longer sets `defaultEnabled`, which claude.ai's marketplace sync does not recognize. The marketplace entry's `defaultEnabled: false` still applies, and it takes precedence over `plugin.json`, so the plugin still installs disabled.

## [0.5.2] - 2026-10-02

### Fixed

- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action.

## [0.5.1]

### Fixed

- **`sync` update context cites `<skill-dir>/scripts/update.sh` instead of the literal plugin-root token.** The context file reaches the model as plain bytes, so the token was never substituted. `SKILL.md` gains a `## Spoke paths` section defining `<skill-dir>`. The sentence in the same file that says what the variable resolves to keeps the token, since it describes the variable and runs nothing.

## [0.5.0]

### Changed

- **Breaking: the MCP server moved to `dometrain-mcp`.** This plugin now ships skills only. To keep
  the bundled server, install `dometrain-mcp` and enter the key there; Claude Code does not carry
  `pluginConfigs` between plugins. A user-scope `dometrain` server needs no change, and installing
  `dometrain` alone with it produces no duplicate-server warning in `/plugin`
  ([#5209](https://github.com/melodic-software/claude-code-plugins/issues/5209)).
- **`/dometrain:setup` and `/dometrain:grounding` find the tools by the `dometrain` server segment
  and tool name, not a fixed prefix.** Tools from the `dometrain-mcp` plugin and from a user-scope
  server both report connected. With neither present, setup names the two supported setups.
- **README:** the key-from-environment and `vault-exec` recipes moved to the `dometrain-mcp` README
  and now describe skipping `dometrain-mcp`. The README adds a "Getting the MCP server" section
  and an "Upgrading from 0.4.x" section. Permission rules written against
  `mcp__plugin_dometrain_dometrain__*` need the new prefix.

### Removed

- The bundled `.mcp.json` and the `dometrain_api_key` option, both moved to `dometrain-mcp`.

## [0.4.1] - 2026-09-28

### Added

- **Eval floor:** `setup, sync, grounding` now ships three or more eval cases each ([#4070](https://github.com/melodic-software/claude-code-plugins/issues/4070)). The skill-authoring checklist's three-case advisory stays advisory; this is coverage, not a new gate.

## [0.4.0] - 2026-09-25

### Changed

- **`dometrain_api_key` is optional.** It is no longer `required`, so the plugin enables with the
  key left blank. That lets a user-scope server at the plugin's URL supply the key instead, with
  no placeholder value. A consumer who enters a key sees no change.
- **README section "Reading the key from an environment variable"** documents the env-first
  override: a user-scope HTTP server at `https://mcp.dometrain.com/mcp` whose `Authorization`
  header expands `${DOMETRAIN_API_KEY}`, the variable Dometrain's own plugin reads. Claude Code
  deduplicates plugin servers by endpoint, so the user-scope entry replaces the plugin's server.
  The plugin's `.mcp.json` is unchanged: the MCP docs define `${VAR:-default}` with a literal
  default only and do not document nesting `${user_config.*}` inside it.
- The vault-exec recipe drops its placeholder step, and both override recipes note that Grok
  loads Claude Code plugin servers and needs its own same-name entry.
- **`/dometrain:setup` recognizes the override.** It no longer calls the key required, checks tool
  inventory under both the plugin's own tool-name prefix and the override's, reports `connected`
  under either, and on a failed override routes the user to `claude mcp list` and the README
  rather than to `/plugin configure`, which only changes the plugin's own key.

## [0.3.2] - 2026-09-25

### Changed

- Comment-only pass with /code-tidying:dissolve-comments: restating comments, history narration and ticket back-references removed from scripts and tests, over-budget rationale shortened. Every edit is certified comment-only by a token-level proof, so behavior is unchanged; the removed text is recorded in the commit bodies.

## [0.3.1] - 2026-09-23

### Added

- **README section "Using vault-exec (opt-in)"** documenting a `vault-exec`-driven `headersHelper`
  on a user-scope HTTP server at the same URL as an alternative to storing `dometrain_api_key` in
  Claude Code's secure credential storage: enter a non-secret placeholder to satisfy the required
  option, and Claude Code's endpoint-based deduplication replaces the plugin's server with the
  user-scope one, no `/mcp` disable step needed
  ([#4342](https://github.com/melodic-software/claude-code-plugins/issues/4342)). No manifest or
  code change; `dometrain_api_key` stays `required: true` for consumers who do not opt in.

## [0.3.0] - 2026-09-23

### Changed

- `grounding` marks any part of an answer no lesson confirmed, including parts resting only on
  partial-term or semantically related hits, and names the queries run for it.

## [0.2.13]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.2.12]

### Changed

- **Options reference drops its em dashes.** The generated How-to-set-these block is rewritten by `scripts/sync-plugin-options-docs.py`, which is the fix site: its output is regenerated, never hand-edited. The block no longer needs the ignore marker that exempted it from the repository's em-dash gate, so that marker is gone as well.

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's em-dash gate reads.
- **The plugin's prose drops its em dashes.** Five surfaces were rewritten: this changelog, all three SKILL bodies, and `skills/sync/context/update.md`. Wording only, with no change to any drift mode, exit code, or preservation rule. Every trigger phrase is byte-identical across the three skills (nine in total, confirmed by `check-skill.sh`). The released sections corrected in place are 0.2.3, 0.2.2, 0.2.0, 0.1.3, 0.1.2, and 0.1.1: their wording changed, their facts did not.
- **A cited Dometrain lesson and course keep their published titles.** The citation example in `skills/grounding/SKILL.md` rewrote only the separator and the prose around it, because the title is the publisher's and a citation that alters it stops matching the thing it cites. The vendored copy under `skills/sync/vendor/` is upstream text and was not touched, so the sync drift check still compares cleanly.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`.** The gate now defends `CHANGELOG.md`, every `skills/*/SKILL.md`, and `skills/sync/context/`. The vendored tree stays excluded as third-party reference material.

## [0.2.11]

### Changed

- **sync:** the maintainer note gives `--refresh-baseline` as a clone-relative command, since `${CLAUDE_PLUGIN_ROOT}` resolves to the installed cache (prompt-audit follow-up F23).
- **sync:** the inert `shell: bash` frontmatter key is dropped, since no injection remains in the file (prompt-audit follow-up F12).

## [0.2.10]

### Changed

- **sync:** the body states the role split and the `--refresh-baseline` rule once each instead of
  three times, and drops the design-lineage clause; `context/update.md` states the `master`
  tracking rule without the considered-and-reverted narration, names the skill by its real name
  in the preservation table, drops the restating "What this action does NOT do" section, and
  lowercases one emphasis word.
- **grounding:** the search-first rule is stated once, in "When to consult Dometrain", at normal
  volume; the quota-note bullet drops its author-facing aside.
- **setup:** the failed-connection guidance states what the skill cannot see without listing
  unverified environment conditions.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1
  (docs/specs/prompt-audit-skills-2026-09.md).

## [0.2.9]

### Changed

- **Options reference cites the plugin-reconfiguration convention.** The generated
  How-to-set-these block no longer restates the 2.1.240 verified-version record.

## [0.2.8]

### Changed

- **setup:** cite the plugin-reconfiguration convention for the native
  `/plugin configure` / headless `--config` path instead of restating the
  verified-version record inline.

## [0.2.7]

### Changed

- **Authoring-doctrine pass over `README.md`.** Fixed wording that read two ways or pointed at the wrong place. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.2.6]

### Changed

- **The generated options block sits under `## Configuration`.** It was under `## Development`,
  which is contributor documentation a consumer has no reason to open. The generated table itself is
  unchanged; a `## Configuration` heading was added above it. Docs-hygiene sweep,
  L8-write-for-humans.

## [0.2.5]

### Changed

- **Options-reference regeneration.** `scripts/sync-plugin-options-docs.py` dropped the
  phrase `in order to` from its shared options template, per the repo's own
  write-for-humans style rule that the phrase is just `to`. The generated options
  block in `README.md` regenerated with the shorter wording; no other change.

## [0.2.4]

### Changed

- **Instruction-surface de-slop (#2891, dometrain cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. The generated options block is ignore-fenced because
  `scripts/sync-plugin-options-docs.py` still emits em dashes from its shared template.
  Frontmatter `description` lines and one verbatim Dometrain course title keep their
  em dashes so skill-quality does not treat a rewrite as a dropped trigger, and so the
  citation example stays the published title.

## [0.2.3]

### Changed

- **setup:** normalized restated setup-contract prose (preamble, probe-ladder
  opening, never-writes boundary, and/or headless-reconfigure recipe as present) to the
  canonical fleet wording, keeping the operable text inline with a provenance-only citation
  (whole-repo extract-ssot batch, #2698).
- Normalized fleet-wide framing this plugin restates (cross-vendor advisor
  fallback, untrusted-content posture, and attribution/idiom prose, as touched) to the canonical
  SSOT wording, operable text kept inline with provenance-only citations (#2698).

## [0.2.2]

### Fixed

- **`setup` skill:** the destructive `claude plugin uninstall` + reinstall recipe for a headless
  key rotation is removed. It rested on an unversioned claim that `claude plugin install
  --config` is ignored once a plugin is installed, and following it dropped this plugin's whole
  stored `pluginConfigs` entry. That claim now appears only as the thing it is: unstamped and
  contradicted for a non-sensitive option at `user` scope on Claude Code 2.1.240, where a plain
  `claude plugin install … --config` against an already-installed plugin printed `already
  installed` and still wrote the value
  ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)).
  `dometrain_api_key` is `sensitive: true`, which that observation does **not** cover, so
  `/plugin configure dometrain@<marketplace>` remains the prescribed rotation path. It also
  masks input, where a key on the command line lands in shell history and the process table.
- **Docs:** the generated options block no longer presents a post-install `--config` as a
  supported way to rotate this plugin's credential. The 2.1.240 observation behind that claim
  covered a NON-sensitive option, and every option here is `sensitive`, so the block now routes
  rotation to `/plugin configure`, which also masks input, and says plainly that the
  post-install behavior is unverified for a sensitive value
  ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)). Two upstream
  links that pointed at empty backward-compatibility anchors on the settings page were
  repointed at the headings that hold the content.

## [0.2.1]

### Changed

- **Docs:** actionable `/plugin configure` guidance now uses the marketplace-qualified form
  (`<plugin>@<marketplace>`; generated option blocks use `@<marketplace>`) per
  [`docs/extensibility-contract-smoke-tests.md`](../../docs/extensibility-contract-smoke-tests.md)
  Test E (#1360). Targetless references to the flow stay unqualified.

## [0.2.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command that
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.1.3]

### Fixed

- Setup skill's headless bootstrap registers the marketplace at the chosen scope:
  `claude plugin marketplace add <source> --scope <scope>`. The bare form writes the registration to
  *user* settings while the `install`/`enable` steps below it carry `-s <scope>`, so a `project`
  bootstrap left a fresh clone or CI agent with the enabled plugin and no marketplace to resolve it
  from (`docs/MIGRATION-PLAYBOOK.md` "Fresh-consumer onboarding"). The prose now also names the flag
  asymmetry: `marketplace add` accepts `--scope` only, while `install` and `enable` also take `-s`.
- Setup skill no longer claims all three rotation commands "default to `user`". `enable`
  auto-detects the scope, which the same file already said forty lines above. The page
  contradicted itself. Corrected to name each command's real default.
- Setup skill's headless rotation drops the no-op `-y` from `claude plugin uninstall` and the false
  rationale attached to it. `-y` skips only `uninstall`'s `--prune` confirmation; the recipe never
  passes `--prune`, so the flag changed nothing and the claimed CI hang could not occur. Completes
  the same correction 0.21.2/0.17.2/0.3.1 landed for `claude-ops`, `session-flow`, and
  `rate-limits`, and 0.2.3 landed for `miro`.

## [0.1.2]

### Fixed

- Setup skill's unreportable-connection bullet now matches the MCP page it cites. Amazon Bedrock,
  Google Cloud's Agent Platform, and Microsoft Foundry form their own group alongside configurations
  without tool search rather than members of it. Upstream's "and on" clause makes them additional,
  and tool search is on by default for Claude 4.5-generation models on Agent Platform. Microsoft
  Foundry was missing entirely, and the platform names now match upstream's. The bullet also no
  longer instructs a check the skill cannot run: it may not inspect the environment, so it reports
  the state and routes to `/mcp` rather than naming which configuration is in effect
  (<https://code.claude.com/docs/en/mcp#automatic-reconnection>).

## [0.1.1]

### Added

- Setup skill documents the headless bootstrap: `marketplace add`, then `claude plugin install
  --config dometrain_api_key=<your-key>`, then `claude plugin enable`. The enable step is spelled
  out because the plugin ships `defaultEnabled: false` and therefore installs disabled. A
  bootstrap that stops after `install` looks successful and delivers no tools. Also covered: the
  `--config` fresh-install-only caveat and the headless rotation path (uninstall then reinstall
  carrying the SAME `-s <scope>`, read from `claude plugin list`, run from the project directory
  for project/local scope), with a pointer to the README's fuller rotation/exposure-caveat detail
  (`docs/PLUGIN-PHILOSOPHY.md` userConfig conformance).

## [0.1.0]

### Added

- Initial release: remote Dometrain MCP server with native `userConfig` credential storage,
  setup skill, and a grounding skill vendored from Dometrain's official plugin.
