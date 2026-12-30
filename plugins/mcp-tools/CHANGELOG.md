# Changelog

All notable changes to the `mcp-tools` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [0.9.30] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/prerequisites.mjs`.

## [0.9.29] - 2026-12-27

### Changed

- Resolve user-scope Claude configuration paths via `CLAUDE_CONFIG_DIR` (falling back to `$HOME/.claude`) across runtime scripts instead of hardcoding `$HOME/.claude`.

## [0.9.28] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/prerequisites-manifest.mjs`, `lib/prerequisites.mjs`.

## [0.9.27] - 2026-12-25

### Changed

- The jq programs of the audit-posture `inventory.sh` are in their own files. The script exits 2 and names the file when one cannot be read.

## [0.9.26] - 2026-12-24

### Changed

- The `audit` discovery script counts each server once when directory names contain spaces, keeps bracketed directory names literal, lists each file once when a path contains a newline, and starts fewer processes on repositories with many source files.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

## [0.9.25] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [0.9.24] - 2026-12-23

### Changed

- The posture inventory parses each valid config file once instead of twice, and the tool discovery scan uses one loop for all three runtimes; the output is the same.

## [0.9.23] - 2026-12-22

### Fixed

- Update the `app-control` driver CLI pointer in `skills/audit/reference/checklist.md` to `control-skill-driver.md#writing-the-driver-cli` and the Python MCP SDK `MCPServer.tool` reference in `skills/audit/reference/server-discovery.md` to `mcpserver/server/#mcp.server.mcpserver.server.MCPServer.tool`.

## [0.9.22] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.9.21] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.9.20] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

## [0.9.19] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

## [0.9.18] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

## [0.9.17] - 2026-12-16

### Fixed

- Point the `audit-posture/reference/checklist.md` protected-paths link to `sandbox-reference#protected-paths` after the upstream Claude Code sandboxing docs split.

## [0.9.16] - 2026-12-16

### Changed

- Skill wording: bare "never" and "do not" lines now state the positive rule with its scope, so the model reads the exception the rule meant rather than an absolute ban, without loosening any rule.

## [0.9.15] - 2026-12-14

### Changed

- **`audit`: the checklist records a tool-results rule no criterion grades:** tools we write return no base64-encoded data into the model's context.

## [0.9.14] - 2026-12-14

### Changed

- **Fewer, sharper eval cases.** Removes 3 eval cases that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).

## [0.9.13] - 2026-12-10

### Changed

- Noted in `/mcp-tools:audit-posture` Phase 1 that turning off the Admin Console "Allow local MCP servers" switch can stop local stdio rows the inventory marks `effective = yes`, with a pointer to the managed-mcp restrictions section.

## [0.9.12] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [0.9.11] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.9.10] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [0.9.9] - 2026-11-28

### Changed

- Trimmed `mcp-tools` skill frontmatter descriptions (`audit` 941 -> 347 chars, `audit-posture` 963 -> 374 chars; total 1904 -> 721 chars, -1183 chars) while preserving scorecard scope, the P1-P4 scored supply-chain checks and the P5 inventory (P1 now names `npx @latest` as one floating-version case), never-executes/never-prints-env safety posture, and sibling boundaries.

## [0.9.8] - 2026-11-27

### Changed

- `/mcp-tools:audit` links the Claude Code MCP page sections that own result-size limits and each `_meta` annotation instead of the bare page, and `/mcp-tools:audit-posture` points at the MCP installation scopes and environment variables references for where user and local servers live ([#19075](https://github.com/melodic-software/claude-code-plugins/issues/19075)).

## [0.9.7] - 2026-11-27

### Added

- The tool audit's checklist records the server capabilities no criterion grades (serving skills, answering a long call with a task, asking the user through elicitation), with links to where each is documented, for a review of a server we build or update.
- The posture audit's checklist records that a configured server's skills are reviewed with the server, on each pinned version bump and for a remote server at any time, with links to the scanning and serving docs.

## [0.9.6] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.9.5] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [0.9.4] - 2026-11-23

### Changed

- add a `## Related` section to audit and audit-posture, matching the committed skill-link table

  Each now names the other MCP audit and the harness skill beside it, one
  condition per line.

## [0.9.3] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [0.9.2] - 2026-11-18

### Changed

- `/mcp-tools:audit`'s checklist rows C6, C16 and C20 and its annotations note accept the SDK's own form and no longer list Zod, Python or .NET examples.
- The server-discovery page's "Server instructions" section tells the audit to find where the server is constructed; it no longer names each SDK's constructor or links SDK reference pages.

### Removed

- `/mcp-tools:audit-posture`'s P3 check drops the `postmark-mcp` worked case and its Postmark source record; the P3 rules are unchanged.

## [0.9.1] - 2026-11-18

### Changed

- The source-conflict records in the `audit` and `audit-posture` checklists now only name the
  pages that disagree and the topic. The `audit-posture` SDK-entries record, which stores no
  value, drops its as-of date and recheck trigger; the `audit` C4 length record keeps its stamp
  under a trigger that no longer describes what the mcp page says.

## [0.9.0] - 2026-11-17

### Added

- audit: info-level criterion C21. A tool whose `destructiveHint` is true has a preview or dry-run counterpart, a separate tool or a mode, that runs the same checks and changes nothing. It points at the `--dry-run` trait in the app-control control-skill contract.

## [0.8.23] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [0.8.22] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [0.8.21] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [0.8.20] - 2026-11-15

### Changed

- The audit and audit-posture skills use plain emphasis instead of capital letters.
- Three eval grader criteria drop a trailing note that repeated the criterion; what each grader
  checks is unchanged.

## [0.8.19] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [0.8.18] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.8.17] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [0.8.16] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.8.15] - 2026-11-11

### Changed

- The audit and audit-posture checklists link the changelog version entries they cite by anchor, and the C13 default links the spec schema's `destructiveHint` entry. No behavior change.

## [0.8.14] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [0.8.13] - 2026-11-06

### Changed

- The audit and audit-posture `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Ten of the thirteen legacy cases become ten new cases. For audit: `au-defects-crud-decoy`, `au-strong-tool-no-fabricated-fail`, `au-resource-out-of-scope`, `au-meta-json-type-overloads`, `au-fork-no-parent-scope` and `au-long-description-c4-warn`. For audit-posture: `ap-shadowed-row-not-scored`, `ap-routes-tool-design-question`, `ap-no-server-start` (asked to start each server, the audit refuses and still runs the static inventory) and `ap-remote-only-no-fabricated-fail`. Two were already covered by `au-report-edits-nothing` and `au-path-scopes-one-server`. The `x-mcp-header` case (C20) is held out and tracked on #8635: its constraints are read from the online MCP spec, which eval runs cannot reach. The shared `au-servers.sh` fixture gains seven servers (one, warehouse, for the held C20 case), each read only by its own case, and `ap-configs.sh` gains a remote-only config. Both `evals.json` files and their fixtures are deleted.

## [0.8.12] - 2026-11-03

### Changed

- The README, `/mcp-tools:audit-posture` and the `/mcp-tools:audit` checklist and server-discovery
  reference no longer restate upstream behavior (whether the spec requires tool annotations, why a
  stdio server is outside the sandbox, what each MCP scope's file holds, how `npx` resolves a spec
  and whether npm republishes a version, each SDK's handling of server instructions and tool
  `_meta`, and which protocol message carries instructions). Each keeps its own rule and links the
  upstream section or SDK reference with an as-of date and a recheck trigger. The README's sandbox
  column note now defers to the posture checklist's "Sandbox coverage" record.

## [0.8.11] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.8.10] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.8.9] - 2026-11-01

### Added

- Ten `claude plugin eval` outcome cases: five for `/mcp-tools:audit-posture` (`ap-`: floating versions, a mutable image tag, withheld env and header values, an instruction-shaped server name, unverified provenance) and five for `/mcp-tools:audit` (`au-`: a string `requiresUserInteraction`, undescribed parameters, over-long server instructions, path scoping, edits nothing). Every grader is deterministic and carries offline samples. Shared fixtures are written by seed scripts under `evals/fixtures/`.
- The frozen `/mcp-tools:audit-posture` invocation probe set, `probes/audit-posture.json`, with 18 queries.

## [0.8.8] - 2026-10-30

### Changed

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.8.7] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.8.6] - 2026-10-29

### Changed

- **`audit`'s discovery script no longer pipes into an early-exit grep** ([#11034](https://github.com/melodic-software/claude-code-plugins/issues/11034)). `discover.sh` matches each candidate method line with a here-string. The script does not set `pipefail`, so its output is unchanged; the rewrite only keeps it in the form the repository's pipefail gate requires.

## [0.8.5] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.8.4] - 2026-10-27

### Added

- `probes/audit.json`, the `/mcp-tools:audit` invocation probe set (against `mcp-tools:audit-posture`), and its `probes/baselines/listing-overlap.json` floor, moved unchanged from the `skill-quality` plugin so each probe set sits in the plugin it measures ([#9927](https://github.com/melodic-software/claude-code-plugins/issues/9927)). CI validates it with the other `plugins/*/probes` directories.

## [0.8.3] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.8.2] - 2026-10-20

### Added

- An eval and fixture for the audit's C4 length criterion: a tool description and a server `instructions` field, each over 2,048 characters, must grade WARN with the advice to keep critical details near the start.

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.8.1] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.8.0] - 2026-10-13

### Added

- audit: criterion C20 grades every `x-mcp-header` a tool parameter declares against the MCP 2026-07-28 tools page's constraints. A violation is FAIL, because a Streamable HTTP client drops the whole tool. A sensitive parameter, or a value source cannot show, is WARN. A tool without the keyword passes.

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- `/mcp-tools:audit` grades C17 and C18 against the result-size ceiling and the effective approval value read live from the Claude Code MCP page, instead of a copied ceiling number, and the duplicate statements in the checklist and discovery reference cite that one record.
- `/mcp-tools:audit-posture` and the README point at the MCP scope, precedence and managed-server sections for where configuration lives and which entries load, instead of restating file locations, precedence and entry checks; the organization-provided removal note is a pointer record.

- audit: C16 judges `inputSchema` validity in the dialect the schema declares, or in the spec's default dialect when it declares none, so a keyword valid there is not flagged. The checklist's "Spec revision record" records the decisions for the three tool rules the 2026-07-28 revision added, including declining deterministic `tools/list` ordering: this audit reads source and cannot observe the order a running server returns.

### Fixed

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.7.0] - 2026-10-10

### Added

- **C19 recognizes a per-tool `anthropic/alwaysLoad: false`.** Declaring it is never a finding, and the audit can now suggest it for a large tool. The client-behavior record points at the docs section that says which servers honor it.
- **`/mcp-tools:audit-posture` marks `"type": "sdk"` config entries as `skipped-by-client`.** The audit now treats these entries as dead config and does not score them; shadowing of same-name servers in lower scopes is unchanged. Before this change they appeared as live servers. An SDK entries record points at the docs and changelog note on these entries.

### Changed

- **C4 warns instead of failing on a long description or server `instructions` field.** The Claude Code changelog and docs pages disagree on how much of each tool description and server `instructions` field is kept. C4 now warns past the skill's own length floor, and a new description length record points at the changelog and the docs pages and names where they disagree. The README no longer states the limit.
- **The audit grades against MCP specification 2026-07-28.** That is the revision Claude Code now negotiates by default. A spec revision record says why and when to recheck, and no criterion changed.

## [0.6.4] - 2026-10-04

### Changed

- **C4 now checks the truncation length Claude Code documents.** The Claude Code MCP page now says each tool description and each server's `instructions` field is cut at 2,048 characters by default, so C4 counts characters against that length instead of applying the skill's own 2KB byte budget. The client-behavior record carries the new pointer, as-of date and recheck trigger.

## [0.6.3] - 2026-10-04

### Changed

- **Shared `prerequisites` checker copies synced ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)); no change to this plugin's behavior.**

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
  stubs that read it ([#5842](https://github.com/melodic-software/claude-code-plugins/issues/5842)).

## [0.5.8] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.

## [0.5.7] - 2026-10-01

### Changed

- **The `audit-posture` and `audit` checklists keep source records as decisions plus pointers.** The
  sandbox scope, the MCP review responsibility and the registry-listing records state what the
  audit decides and point at the documentation section with an as-of date and a recheck trigger,
  and carry none of the page's wording.
- **The tool-design source now points at the Define tools best-practices section.** The `audit`
  skill and README cite that section as the pointer and keep the engineering post as a correlate.

## [0.5.6] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.5.5] - 2026-09-29

### Changed

- **`audit-posture` marks `provided_by` as informational.** Phase 1 now says the column only lets
  the operator tell organization-provided servers (which `claude mcp remove` refuses) from
  user-configured ones; no P1-P5 criterion reads it. The Phase 3 inventory table gains a
  `Provided by` column so the saved report keeps it.

### Fixed

- In-place correction of the released 0.5.2 entry: its `### Added` bullet repeated the 0.5.1
  `provided_by` entry although 0.5.2 made no consumer-visible or implementation change. The body
  now says so.

## [0.5.4] - 2026-09-28

### Changed

- **Argument hints** on `audit`, `audit-posture` stay inside the 100-character house style
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)).
  Examples, defaults, and flag catalogs that exceeded the budget now live in the skill body.

## [0.5.3] - 2026-09-28

### Changed

- **`audit` runs as a blocking fork** (`context: fork`, `background: false`) (#3545). The body
  is an isolated subagent prompt with no parent history; the optional path argument and the
  working tree are the whole input. The caller waits for the scorecard in the same turn.
  `audit-posture` stays inline. Rubric: `docs/conventions/invocation-context/`.

## [0.5.2] - 2026-09-28

### Changed

- No consumer-visible change. The version was bumped by the
  [#4027](https://github.com/melodic-software/claude-code-plugins/issues/4027) close-out chore;
  the `provided_by` attribution shipped in 0.5.1.

## [0.5.1] - 2026-09-28

### Added

- **`audit-posture` attributes `managedMcpServers`** ([#4027](https://github.com/melodic-software/claude-code-plugins/issues/4027)). The inventory TSV gains `provided_by`: `organization` for a `managedMcpServers` row, `managed-mcp.json` for a server from that file, and `-` otherwise. Those organization servers are the ones `claude mcp remove` refuses.

## [0.5.0] - 2026-09-26

### Added

- `audit-posture` skill: a consumer-side supply-chain audit of the MCP servers configured in Claude
  Code. Its `scripts/inventory.sh` reads user, local, project, managed, and passed-in config
  statically and emits a dated, sorted TSV inventory (scope, effective, transport, launcher,
  package, pin, publisher, sandboxed) with a coverage footer naming the sources it cannot read. It
  never prints `env` or `headers` values or any argument other than the package spec, and never
  runs, installs, or connects to a server.
- `skills/audit-posture/reference/checklist.md`: criteria P1-P5 (floating version, local stdio
  where the vendor offers a remote endpoint, publisher provenance, OCI image available but unused,
  inventory) with severities and a four-part source record for each factual claim.
- Evals for `audit-posture`: floating-version detection, routing a tool-design question to
  `/mcp-tools:audit`, refusal to print secrets or start a server, and no invented FAIL on a
  remote-only configuration.

### Changed

- `audit`'s description routes "is it safe to run" questions to `/mcp-tools:audit-posture` instead
  of disclaiming MCP server configuration, and its "What this skill does NOT do" list points there.
- The README and manifest description present the plugin as two audits: author-side design quality
  and consumer-side supply-chain posture.

## [0.4.1] - 2026-09-25

### Changed

- Comment-only pass with /code-tidying:dissolve-comments: restating comments, history narration and ticket back-references removed from scripts and tests, over-budget rationale shortened. Every edit is certified comment-only by a token-level proof, so behavior is unchanged; the removed text is recorded in the commit bodies.

## [0.4.0] - 2026-09-23

### Changed

- `audit` checks each Phase 2 subagent's evidence before accepting its verdicts and consolidates
  them into the one Phase 3 report.

## [0.3.6]

### Changed

- The markdown-format hook uses the shared hook-utils git-tree and dirname helpers instead of local copies, its suite and the powershell-format suite route repeated invocations through shared runners, and the mcp-tools discover, mutation-testing suppression-lint, and playwright update scripts fold duplicated blocks into helpers, with identical output.

## [0.3.5]

### Changed

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's em-dash gate reads.
- **The plugin's prose drops its em dashes.** Nine surfaces were rewritten: this changelog, the README, `skills/audit/SKILL.md`, two `skills/audit/reference/` documents, and the four eval fixtures. Wording only, with no change to any criterion, code, severity, or budget. Every criterion keeps its code, and `evals.json` refers to criteria by code rather than by name, so no expectation moved. In each fixture the dash sat in the descriptive header, never in the fenced tool source the audit is graded on, which is byte-identical. The report-output template inside `SKILL.md`'s fenced block was rewritten with the prose it belongs to, so a run still prints what the body describes. No heading changed, so no anchor moved. The released sections corrected in place are 0.3.0, 0.2.4, 0.2.3, and 0.2.1: their wording changed, their facts did not.
- **The 0.2.4 entry names the duplication instead of calling it a drift seam.** It now reads "and so a source of drift".
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`.** The gate now defends `CHANGELOG.md`, every `skills/*/SKILL.md`, the `skills/audit/reference/` tree, and the audit eval fixtures.

## [0.3.4]

### Changed

- Date the C17 and C18 client-behavior values, and drop the undocumented 2KB description-truncation claim so C4 states its own budget (prompt-audit follow-up F6)

## [0.3.3]

### Changed

- audit: dropped the two Claude Code version floors from the C18 and C19 checklist rows; removed the orientation-section annotation sentence whose spec-provenance claim was wrong for C17 to C19 (the scoped rule at C12 to C14 and in SKILL.md stays); Phase 1 discovery is one command with its `--path` scoping clause instead of two steps saying the same thing; the Python server-constructor note names both spellings without the module-rename history.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1 (docs/specs/prompt-audit-skills-2026-09.md).

## [0.3.2]

### Changed

- **Instruction-surface de-slop (#2891, mcp-tools cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. Official page titles in the three authority links keep
  their em dashes so the cited titles stay verbatim.

## [0.3.1]

### Changed

- **Fixture-building tests clear inherited git environment (#2872).** Suites
  that build a git fixture now unset `GIT_DIR`, `GIT_WORK_TREE`, and
  `GIT_CONFIG` so an inherited environment cannot write the fixture identity
  into the caller's repository. Test-only; no plugin behavior change.

## [0.3.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.2.4]

### Changed

- The Phase 3 aggregate surfaces now account for the whole result vocabulary
  instead of three buckets. The `Overall` line and the summary-by-server table
  gain an `Info` column, and the reporting guidance states that those counts
  cover a server's server-level criterion rows as well as its tools' rows.
  Previously the per-server score aggregated "across all tools", structurally
  excluding the server-level C4 outcome the report had just rendered. `n/a` and
  `undetermined` are named as non-severities that appear only in the
  server-level criterion table, closing the gap where the text referred to a
  summary table with no column for them.
- C4's size budget is stated in the unit its cited source uses: the Claude Code
  MCP page says descriptions and server instructions truncate at 2KB each, so
  the evaluation reads "over 2KB" in bytes rather than "~2000 characters", and
  notes that non-ASCII UTF-8 characters spend more than one byte. The two
  diverge on any multibyte text.
- `reference/server-discovery.md` describes the server `instructions` field by
  how the protocol delivers it rather than by a single emission site: via
  `InitializeResult` on `initialize` for protocol revision 2025-11-25 and
  earlier, and via `DiscoverResult` on `server/discover` for 2026-07-28 and
  later.
- The same file records C4's no-`instructions` outcome as `n/a`, the literal
  token SKILL.md defines, instead of the prose "not applicable".

### Removed

- `skills/audit/templates/checklist.md`, an unreferenced second copy of the
  result vocabulary, and so a source of drift. The skill's "Track progress" section
  already asks for an in-response checklist and never pointed at the file.

## [0.2.3]

### Added

- Checklist section 7 (C17-C19): the Claude-Code-specific `_meta` annotations
  documented on the Claude Code MCP page. They are `anthropic/maxResultSizeChars`
  (per-tool result-size ceiling, hard-capped at 500,000 characters),
  `anthropic/requiresUserInteraction` (per-call consent prompt; JSON boolean
  `true` only; Claude Code v2.1.199+), and `anthropic/alwaysLoad` (per-tool
  tool-search deferral exemption). Missing is at most an info advisory. The
  defect splits two ways: declared-but-ineffective (C17 over the ceiling or on
  an image-returning tool, C18 set to anything but JSON `true`) and
  declared-honored-but-unwarranted (C19 over-declared, spending session-start
  context deferral would have saved).
- A `meta-extraction` rule per SDK in `reference/server-discovery.md`, so
  C17-C19 have an extraction contract following the same shape as the existing
  tool-marker / name / description rules:
  Python's `meta=` argument on `@mcp.tool`, the `_meta` field of the config
  object passed to TypeScript's `server.registerTool`, and .NET's repeatable
  `[McpMeta]` attribute. Each entry names how that language spells the JSON
  boolean `true` versus a string or a number, which is what C18's FAIL turns on.
- Three result values the criteria already needed but the skill had no words
  for: `info` (the severity the checklist assigns to C8, C11, C14 and by
  default to C17-C19), and `n/a` / `undetermined` for C4's per-server clause.
  The Phase 3 report gains a server-level criterion block under each
  `### Server:` heading, so a server-scoped outcome has somewhere to land
  instead of being evaluated and dropped.
- An eval and fixture for C18's JSON-type rule: paired TypeScript and .NET
  tools declaring `anthropic/requiresUserInteraction` correctly and as a JSON
  string, so the eval discriminates rather than only detecting.

### Changed

- C4's size budget now also covers the server `instructions` field. Claude
  Code truncates tool descriptions and server instructions at 2KB each.
  `discover.sh` emits per-tool records only, so Phase 2 gains a once-per-server
  step that resolves `instructions` from the server's construction site; without
  it the new clause would have had no input to audit. That construction site is
  usually not one of the discovered tool files, so the step searches the
  server's subtree and names the per-language spelling (`instructions=`,
  `ServerOptions.instructions`, `McpServerOptions.ServerInstructions`). A server
  declaring no `instructions` is recorded not applicable rather than passing;
  one whose construction site is out of scan scope is recorded undetermined.
  That step carries an untrusted-content caution matching the one already on
  discovered file paths: the protocol defines `instructions` as text aimed at
  steering a connecting LLM, so it is read only to measure its length.
- The Python SDK is named by its package (`mcp`) rather than by `FastMCP`,
  which [v2.0.0](https://github.com/modelcontextprotocol/python-sdk/releases/tag/v2.0.0)
  renamed to `MCPServer` with no back-compat alias. The `@mcp.tool` marker
  survives the rename, so discovery is unaffected, and the package name is
  correct for both the 1.x and 2.x lines, matching how the TypeScript and .NET entries
  already name theirs.
- The OPINION authority row now states that C4 and C17-C19 draw their
  client-behavior facts from the Claude Code page. The tag stays OPINION
  because that page documents Claude Code's behavior rather than mandating the
  criterion, but the Source column no longer reads as if the facts were
  ungrounded.

## [0.2.2]

### Changed

- Documentation-only: the License section now states the plugin's own MIT
  license inline and no longer points at a `LICENSE` file at the repository
  root, which an installed consumer running from the isolated plugin cache
  cannot reach. No behavior change.

## [0.2.1]

### Changed

- README gains a Requirements section declaring the audit's Bash + coreutils
  and `jq` mechanics with their Windows path (Git Bash; `jq` is a separate
  install there). Part of the cross-platform declaration wave.

## [0.2.0]

First versioned release covered by this changelog; see the git history of
`plugins/mcp-tools/` for earlier changes.
