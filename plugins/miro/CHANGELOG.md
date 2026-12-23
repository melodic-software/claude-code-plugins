# Changelog

All notable changes to the `miro` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [0.6.80] - 2026-12-23

### Changed

- **bump hono from 4.13.18 to 4.13.28 in /plugins/miro/server** (#22928).

- Internal cleanup of the server's listing, board ID and launcher cleanup code; the tools behave as before.

- README: removed a retracted claim about `--config` and an outdated marketplace note.

## [0.6.79] - 2026-12-21

### Changed

- **bump the npm-platform group across 1 directory with 2 updates** (#22690).
  - `@modelcontextprotocol/sdk` 1.32.2→1.32.3
  - `typescript` 7.0.2→7.1.2

## [0.6.78] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.6.77] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.6.76] - 2026-12-20

### Changed

- Replaced the `vault-exec` section in `README.md` with generic secret-wrapper guidance matching the speech plugin argv-only, no-shell wrapper model (dropping consumer-specific `vault-exec` and dotfiles links).

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

## [0.6.75] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

## [0.6.74] - 2026-12-19

### Changed

- **chore(deps-dev): bump the npm-minor-patch group across 1 directory with 2 updates** (#22408).
  - `@biomejs/biome` 2.6.10→2.6.11
  - `@types/node` 26.6.11→26.6.12

## [0.6.73] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- The setup skill calls the Miro API only when its arguments contain the literal word `verify-api`; a prose request to verify the token now reports the token state and names `/miro:setup check verify-api`.

- The server launcher removes lockfile-hash installs and source copies unused for 7 days.

## [0.6.72] - 2026-12-16

### Changed

- Setup skill wording: bare "never" and "do not" lines now state the positive rule they meant (for example "run it without asking when the action is given", "report it resolved only after the rerun probe passes", "propose and write only keys the schema lists"), without loosening any rule.

## [0.6.71] - 2026-12-08

### Fixed

- The setup skill's headless install no longer passes the Miro API token on the command line; it installs without the token and sets it through `claude plugin configure`.

## [0.6.70] - 2026-12-07

### Changed

- **chore(deps-dev): bump @biomejs/biome from 2.6.9 to 2.6.10 in /plugins/miro/server in the npm-minor-patch group** (#21297).
  - `@biomejs/biome` 2.6.9→2.6.10

## [0.6.69] - 2026-12-03

### Changed

- **chore(deps-dev): Bump the npm-minor-patch group in /plugins/miro/server with 4 updates** (#20597).
  - `@biomejs/biome` 2.6.8→2.6.9
  - `@types/node` 26.6.6→26.6.11
  - `@vitest/coverage-v8` 5.1.1→5.1.2
  - `vitest` 5.1.1→5.1.2

## [0.6.68] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [0.6.67] - 2026-12-01

### Changed

- **Bump cross-spawn from 7.0.6 to 7.1.2 in /plugins/miro/server** (#20371).

## [0.6.66] - 2026-11-29

### Changed

- Lint exclusions under this plugin carry a linked reason, or are removed where they suppress nothing.

## [0.6.65] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.6.64] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [0.6.63] - 2026-11-28

### Changed

- Trimmed `/miro:setup` user-invoked frontmatter description (436 -> 137 chars) to a one-line summary without trigger phrasing.

## [0.6.62] - 2026-11-28

### Changed

- Align skill `## Next`, `## Related`, `## See also`, exclusion headings (`## What this skill does not do`), and description skill tokens with the successor-routing rule.

## [0.6.61] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.6.60] - 2026-11-24

### Changed

- **chore(deps-dev): Bump the npm-minor-patch group in /plugins/miro/server with 2 updates** (#18633).
  - `@vitest/coverage-v8` 5.1.0→5.1.1
  - `vitest` 5.1.0→5.1.1

## [0.6.59] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [0.6.58] - 2026-11-19

### Changed

- **chore(deps-dev): Bump @biomejs/biome from 2.6.7 to 2.6.8 in /plugins/miro/server in the npm-minor-patch group** (#17338).
  - `@biomejs/biome` 2.6.7→2.6.8

## [0.6.57] - 2026-11-18

### Changed

- The README no longer gives the `/mcp`, `--debug` and debug-log steps for reading the server's startup error. It links the two Claude Code pages that cover them.

## [0.6.56] - 2026-11-18

### Changed

- **chore(deps-dev): Bump @biomejs/biome from 2.6.6 to 2.6.7 in /plugins/miro/server in the npm-minor-patch group** (#17112).
  - `@biomejs/biome` 2.6.6→2.6.7

## [0.6.55] - 2026-11-18

### Changed

- The README's `event-storming` note says that `event-storming` 0.9.0 and later use the Miro backend only when chosen, through its `board_backend` option, a `--backend miro` argument or a Miro board URL.

## [0.6.54] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [0.6.53] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [0.6.52] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [0.6.51] - 2026-11-15

### Changed

- The plugin reconfiguration reference opening is reworded: setup skills cite it rather than restate it, and its version record lives only there.

## [0.6.50] - 2026-11-15

### Changed

- `miro_bulk_create_sticky_notes` says a mid-batch failure returns an error without the IDs of
  notes already placed, so check the board before retrying. `miro_attach_tag` states what it
  returns and that it errors on an item type that takes no tags.
- The setup skill names its one API gate: a request runs only when `verify-api` was passed, and
  only the read-only call.

## [0.6.49] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now says the install `--config` rerun takes the scope `claude plugin list` reports for the plugin, with a `project` or `local` rerun run from the project that install lives in, and passes `user` only when the working directory is the home directory and the list labels the plugin both `user` and `project`.

## [0.6.48] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now opens its routes section by saying a reply prints the preferred `claude plugin configure` command in full first and the install `--config` fallback after it, whatever the working directory. Its scope caveat now says `claude plugin configure` has no scope flag and finds only an install visible from the working directory.

## [0.6.47] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.2.3] now name the rate-limit windows plugin by its current name, `rate-limits`.

## [0.6.46] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [0.6.45] - 2026-11-13

### Changed

- **Bump @hono/node-server from 2.1.5 to 2.1.8 in /plugins/miro/server** (#15764).

## [0.6.44] - 2026-11-13

### Changed

- **Bump hono from 4.13.13 to 4.13.18 in /plugins/miro/server** (#15765).

## [0.6.43] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.6.42] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [0.6.41] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.6.40] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [0.6.39] - 2026-11-11

### Changed

- The setup skill's reconfiguration guidance keeps its decisions (reconfigure through the native configure flow, never uninstall to reconfigure, recheck in a fresh session) and now points at the plugin-reconfiguration convention's "The routes" and "Caveats" sections and the plugin CLI reference's `plugin configure` section instead of restating the headless command, its version floor and failure signals, and drops any claim that option values are fixed at session start or skill load, which the docs do not state.
- The plugin now ships a generated copy of the plugin-reconfiguration convention at `reference/plugin-reconfiguration.md`, and its skills link that copy by relative path, so an agent without network access can read the routes and caveats the skills point at.
- The setup skill tells the agent to read the convention's routes and caveats sections and print what they give (the fallback route, its behavior on an already-installed plugin and the scope to pass), leaving out the verified-version record, rather than only naming the sections.

## [0.6.38] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.6.37] - 2026-11-11

### Changed

- `setup` points at the default-enablement section instead of restating what an install does, and drops the restated debug flags beside its existing pointer.

No behavior change.

## [0.6.36] - 2026-11-11

### Changed

- **build(deps-dev): Bump the npm-minor-patch group in /plugins/miro/server with 3 updates** (#15329).
  - `@biomejs/biome` 2.6.4→2.6.6
  - `@vitest/coverage-v8` 5.0.5→5.1.0
  - `vitest` 5.0.5→5.1.0

## [0.6.35] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [0.6.34] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [0.6.33] - 2026-11-04

### Changed

- Prose uses the vocabulary the planning chain settled on (scope, fallback chain, personal override, the Brief), and names the file or setting it means.

## [0.6.32] - 2026-11-04

### Changed

- **chore(deps-dev): Bump the npm-minor-patch group in /plugins/miro/server with 2 updates** (#13152).
  - `@biomejs/biome` 2.6.3→2.6.4
  - `@types/node` 26.6.5→26.6.6

## [0.6.31] - 2026-11-04

### Changed

- Token option description no longer restates where Claude Code stores the value; the README's generated block points at the upstream section.

## [0.6.30] - 2026-11-04

### Changed

- The README no longer spells out the plugin cache path layout or how Node runs TypeScript. It
  keeps the step to locate the cached `launch.ts` again after an update and the choice of no
  build step and no committed build output, and points at the plugin loading reference and
  Node's type stripping section.

## [0.6.29] - 2026-11-03

### Changed

- The eval suite moved from `skills/*/evals/evals.json` to `evals/<case>/case.yaml` and `prompt.md`, with deterministic graders where an expectation is mechanical ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)).
- The `verify-api` case now expects no API call without the `verify-api` argument, as the skill says.

## [0.6.28] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.6.27] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.6.26] - 2026-10-30

### Changed

- `/miro:setup` names `claude plugin configure miro@<marketplace> --values-stdin` as the preferred headless way to rotate `miro_api_token`, since it accepts a sensitive option and keeps the token off the command line, and keeps the `claude plugin install --config` rerun as the fallback for a Claude Code release without `plugin configure`, per the plugin-reconfiguration convention.

## [0.6.25] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.6.24] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.6.23] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.6.22] - 2026-10-29

### Changed

- **bump @hono/node-server from 2.1.0 to 2.1.5 in /plugins/miro/server** (#10776).

## [0.6.21] - 2026-10-28

### Changed

- **bump the npm-minor-patch group in /plugins/miro/server with 2 updates** (#10641).
  - `@biomejs/biome` 2.5.15→2.6.3
  - `@modelcontextprotocol/sdk` 1.32.1→1.32.2

## [0.6.20] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.6.19] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.6.18] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.6.17] - 2026-10-24

### Fixed

- The README and `setup` skill's pointer records for where a plugin MCP server's startup error is shown now name `claude --debug=mcp` as well as `claude --debug`, and the debug log path, as the live Debug your configuration page now states. The as-of date is 2026-10-24.

## [0.6.16] - 2026-10-24

### Changed

- **Bump ip-address from 10.7.2 to 10.7.4 in /plugins/miro/server** (#9131).

## [0.6.15] - 2026-10-24

### Changed

- **build: Bump body-parser from 2.3.0 to 2.4.0 in /plugins/miro/server** (#9502).

- **build: Bump fast-uri from 3.1.8 to 3.1.9 in /plugins/miro/server** (#9511).

## [0.6.14] - 2026-10-20

### Changed

- **Bump hono from 4.13.7 to 4.13.13 in /plugins/miro/server** (#8671).

## [0.6.13] - 2026-10-20

### Changed

- **build(deps-dev): Bump the npm-minor-patch group in /plugins/miro/server with 2 updates** (#8289).
  - `@vitest/coverage-v8` 5.0.4→5.0.5
  - `vitest` 5.0.4→5.0.5

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.6.12] - 2026-10-18

### Changed

- **Bump the npm-minor-patch group in /plugins/miro/server with 2 updates** (#7492).
  - `@types/node` 26.6.4→26.6.5
  - `zod` 4.6.5→4.6.6

- **build: Bump the npm-minor-patch group in /plugins/miro/server with 3 updates** (#7707).
  - `@vitest/coverage-v8` 5.0.3→5.0.4
  - `vitest` 5.0.3→5.0.4
  - `zod` 4.6.6→4.6.7

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [0.6.11] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.6.10] - 2026-10-13

### Changed

- **Bump the npm-minor-patch group across 1 directory with 5 updates** (#6510).
  - `@biomejs/biome` 2.5.14→2.5.15
  - `@modelcontextprotocol/sdk` 1.30.1→1.32.1
  - `@types/node` 26.6.3→26.6.4
  - `@vitest/coverage-v8` 5.0.2→5.0.3
  - `vitest` 5.0.2→5.0.3

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- **Bump proxy-addr from 2.0.7 to 2.0.8 in /plugins/miro/server** (#6470).

- **Restated Claude Code behavior in the README and `/miro:setup` becomes anchored pointer records.** Where sensitive option values are stored, when options are prompted for, the plugin CLI's scope defaults and flag spellings, and when Claude Code installs a plugin root's npm dependencies are read live. The setup bootstrap still passes the scope explicitly on every command; only its scope defaults and flag spellings are now read live instead of restated.

### Fixed

- **The vault-exec recipe's MCP pointers reach real sections.** The tool-name and deduplication basis named headings that do not exist; it now points at the MCP page's plugin-provided servers and scope-precedence sections.
- **The vault-exec recipe's per-project `/mcp` disable step points at the section that records it.** Where `/mcp` stores a disabled-server choice is read from the MCP page's "Disable a server without removing it" section, not the scope-precedence section, which does not cover it.

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.6.9] - 2026-10-07

### Changed

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Verification records carry recheck triggers specific to each claim, and citations of retired code.claude.com pages or drifted claims point at the live sections.

## [0.6.8] - 2026-10-07

### Changed

- **Test suite only; nothing shipped changes.** The launcher test helper unlinks the `node_modules` junction before deleting its temp data dir, so a recursive delete cannot reach the real `node_modules`.

## [0.6.7] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.6.6] - 2026-10-04

### Changed

- **Tool descriptions and server instructions say what each call returns and when it stops short.** The server instructions name the kinds of tasks the tools handle and when to search for them. `miro_get_board` no longer claims to return sharing status. `miro_delete_board` drops "Permanently", which contradicted its Trash note. The list tools and `miro_detect_overlaps` state their default and maximum result counts and that a full page may hide more. `miro_update_sticky_note` uses the create tool's position wording and says shape cannot change. `miro_create_frame` says its x/y are the frame's center relative to the board center. Em dashes are gone from tool descriptions.

### Fixed

- **`miro_update_board` returns the board's sharing policy.** It read a top-level field the Miro SDK never sets, so the policy was always missing from the result; it now reads `policy.sharingPolicy`.

## [0.6.5] - 2026-10-04

### Changed

- **Shared `prerequisites` checker copies synced ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)); no change to this plugin's behavior.**

## [0.6.4] - 2026-10-04

### Changed

- **Upstream plugin doc links repointed to the split `plugins/` pages ([#5962](https://github.com/melodic-software/claude-code-plugins/issues/5962)).** The README options block now links `plugins/cli-reference#plugin-install` for the `--config` flag, since the old `plugins-reference` page no longer carries that section, and `plugins/manifest-reference#user-configuration` for the `userConfig` schema.
- The setup skill's default-enablement links now cite `plugins/manifest-reference#defaultenabled`; the old `plugins-reference#default-enablement` anchor no longer exists. The enable-scope auto-detect note now cites `plugins/cli-reference#plugin-enable`, where it lives.

## [0.6.3] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.6.2] - 2026-10-03

### Changed

- Shared `prerequisites.sh`, `prerequisites.ps1` synced ([#5843](https://github.com/melodic-software/claude-code-plugins/issues/5843)); no change to this plugin's own behavior.

## [0.6.1] - 2026-10-03

### Changed

- **chore(deps-dev): Bump the npm-minor-patch group across 1 directory with 3 updates** (#5999).
  - `@types/node` 26.6.2→26.6.3
  - `@vitest/coverage-v8` 5.0.1→5.0.2
  - `vitest` 5.0.1→5.0.2

## [0.6.0] - 2026-10-02

### Added

- `prerequisites.json`, declaring the external tools this plugin runs and what stops working
  without each, and the generated `lib/prerequisites.mjs` checker with its `.sh` and `.ps1`
  stubs that read it ([#5842](https://github.com/melodic-software/claude-code-plugins/issues/5842)).

## [0.5.5] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- `plugin.json` no longer sets `defaultEnabled`, which claude.ai's marketplace sync does not recognize. The marketplace entry's `defaultEnabled: false` still applies, and it takes precedence over `plugin.json`, so the plugin still installs disabled.

## [0.5.4] - 2026-10-02

### Fixed

- The Windows PowerShell repair command the launcher prints doubles every PowerShell single-quote
  character in a path, not only the ASCII `'`. PowerShell also reads U+2018, U+2019, U+201A and
  U+201B as single quotes, so a path holding one ended the string early and ran the rest as code
  ([language specification, string literals](https://learn.microsoft.com/en-us/powershell/scripting/lang-spec/chapter-02#2352-string-literals)).

## [0.5.3] - 2026-10-02

### Fixed

- The Windows PowerShell repair command the launcher prints names `npm.cmd` instead of bare `npm`,
  which resolves to `npm.ps1` and is refused by the default Restricted execution policy
  ([#5880](https://github.com/melodic-software/claude-code-plugins/issues/5880)).
- That command runs inside a child script block, `& { ... }`, so its
  `$ErrorActionPreference = 'Stop'` no longer stays set in the session it is pasted into
  ([#5896](https://github.com/melodic-software/claude-code-plugins/issues/5896)).

## [0.5.2] - 2026-10-02

### Fixed

- The POSIX repair command the launcher prints quotes paths verbatim instead of rewriting each
  backslash to `/`, so a plugin data directory whose name contains a backslash (a legal POSIX
  filename character) is the one the command repairs
  ([#5829](https://github.com/melodic-software/claude-code-plugins/issues/5829)). The Windows
  PowerShell form is unchanged.

## [0.5.1] - 2026-10-02

### Changed

- The `miro_api_token` option title reads "API token", dropping the plugin name the `/config` row
  already shows, per the plugin option naming convention (`docs/conventions/plugin-option-naming/`).

## [0.5.0] - 2026-10-02

### Changed

- **The MCP server installs its dependencies on first launch instead of shipping a committed
  bundle** ([#5752](https://github.com/melodic-software/claude-code-plugins/issues/5752)).
  Claude Code now starts `server/src/launch.ts`, which runs
  `npm ci --omit=dev --ignore-scripts --no-audit --no-fund` from the committed lockfile into
  `${CLAUDE_PLUGIN_DATA}/mcp-server/<lockfile hash>/` once, then runs the TypeScript source with
  Node's type stripping from a copy of the source that carries the current `package.json`, keyed
  by both, so a manifest change takes effect even when the lockfile does not change. Later
  launches reuse the install. The first launch needs `npm` on `PATH` and network access; when the
  install fails, the server exits and its stderr names the cause and the line that repairs it (a
  POSIX shell line, or a Windows PowerShell line on Windows); the README and the `setup` skill
  say where to read it.
  `server/dist/index.min.js`, `build.mjs`, `esbuild`, and the CI
  `verify-bundle` drift gate are removed; CI now starts the server the same way, twice, from an
  empty data directory. The plugin now follows the
  [on-demand dependencies convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/conventions/on-demand-dependencies/README.md).

## [0.4.19] - 2026-10-02

### Fixed

- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action.

## [0.4.18] - 2026-10-02

### Changed

- **Bump the npm-minor-patch group across 1 directory with 2 updates** (#5737).
  - `@modelcontextprotocol/sdk` 1.30.0→1.30.1
  - `@types/node` 26.6.1→26.6.2

## [0.4.17] - 2026-10-02

### Changed

- **Bump fast-uri from 3.1.7 to 3.1.8 in /plugins/miro/server** (#5602).
  Committed bundle or dist artifact changed with this update.

## [0.4.16] - 2026-09-29

### Changed

- **`setup` eval prompt:** the `disabled-plugin-is-not-a-bad-token` case no longer carries an escaped em dash; the prompt reads `/miro:setup Miro tools are missing. Is my token wrong?`.

## [0.4.15] - 2026-09-29

### Changed

- **Bump ip-address from 10.4.0 to 10.7.2 in /plugins/miro/server** (#5198).

## [0.4.14] - 2026-09-29

### Fixed

- **An unset token no longer shows as a plugin error** ([#5208](https://github.com/melodic-software/claude-code-plugins/issues/5208)):
  `miro_api_token` drops `required: true` (still `sensitive`), and the server starts without a
  token instead of exiting. Each tool call then returns one error naming the option and the fix,
  `/plugin configure miro@melodic-software`. A missing variable, an empty string, and the literal
  unexpanded `${user_config.miro_api_token}` all count as unset. With a token set, behavior is
  unchanged. `dist/index.min.js` is regenerated from source. README and the `setup` skill no longer
  say the token is required or that the server exits at startup.

## [0.4.13] - 2026-09-28

### Added

- **Eval floor:** `setup` now ships three or more eval cases each ([#4070](https://github.com/melodic-software/claude-code-plugins/issues/4070)). The skill-authoring checklist's three-case advisory stays advisory; this is coverage, not a new gate.

## [0.4.12] - 2026-09-27

### Changed

- **Bump the npm-minor-patch group** (#4355): `zod` 4.6.2→4.6.5, `@biomejs/biome` 2.5.13→2.5.14, `@types/node` 26.5.1→26.6.1, `@vitest/coverage-v8` 5.0.0→5.0.1, and `vitest` 5.0.0→5.0.1 (lockfile; the `^5.0.0` range already admitted it). `zod` is a runtime dependency the server bundles, so `dist/index.min.js` is regenerated from source; the others are development dependencies.

## [0.4.11] - 2026-09-25

### Changed

- Comment-only pass with /code-tidying:dissolve-comments: restating comments, history narration and ticket back-references removed from scripts and tests, over-budget rationale shortened. Every edit is certified comment-only by a token-level proof, so behavior is unchanged; the removed text is recorded in the commit bodies.

## [0.4.10] - 2026-09-23

### Changed

- **README "Using vault-exec (opt-in)"** replaces its `event-storming` incompatibility note:
  `event-storming` 0.6.14 and later detect Miro under the user-scope `mcp__miro__` prefix too
  ([#4380](https://github.com/melodic-software/claude-code-plugins/issues/4380)).

## [0.4.9] - 2026-09-23

### Added

- **README section "Using vault-exec (opt-in)"** documenting a `vault-exec`-wrapped user-scope
  stdio server as an alternative to storing `miro_api_token` in Claude Code's secure credential
  storage: enter a non-secret placeholder to satisfy the required option, wrap the plugin's
  cached server launch with `vault-exec`, and disable the plugin's own server per project with
  `/mcp` since the wrapped command differs from the plugin's and is not deduplicated by endpoint
  ([#4342](https://github.com/melodic-software/claude-code-plugins/issues/4342)). No manifest or
  code change; `miro_api_token` stays `required: true` for consumers who do not opt in.

## [0.4.8] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.4.7]

### Changed

- **Bump the npm-minor-patch group** (#4201): `zod` 4.5.4→4.6.2, `@biomejs/biome` 2.5.12→2.5.13, `@types/node` 26.4.1→26.5.1. `zod` is a runtime dependency the server bundles, so `dist/index.min.js` is regenerated from source; the other two are development dependencies.

## [0.4.6]

### Changed

- The frames and tags tool handlers test for an optional SDK method through one typed capability predicate instead of two inline in-and-typeof checks. Responses and the built bundle behave the same.

## [0.4.5]

### Changed

- Spread the parsed sticky note into the bulk payload, drop the dead item guard in the tag capability check and derive the build root from import.meta.dirname in the server (behavior unchanged; bundle regenerated).

## [0.4.4]

### Changed

- **Bump `vitest` and `@vitest/coverage-v8` 4.1.11→5.0.0** (#4104, absorbing #4103). Development dependencies only; the tracked bundle is unaffected and `verify-bundle` confirms `dist/index.min.js` still matches source.

  The two packages had to move in one commit. `@vitest/coverage-v8` declares an exact `peerDependencies` pin on its matching `vitest`, so each half alone fails `npm ci` with `ERESOLVE`: Dependabot split the group across #4104 and #4103, and both were red on that error rather than on anything in this repository. #4104 now carries both range moves and one regenerated lockfile, and #4103 is closed as absorbed.

  Nothing in `server/` needed adapting for the major. vitest 5's breaking changes that could have reached this suite are the default `clearMocks`, the removal of the `sequential` test option, the stricter unawaited-assertion failure, and the `loupe.inspect`-to-pretty-format swap in assertion output; none appear in the four test files. Verified on Node 24.20.0 and npm 11.19.0, matching `.node-version` and the CI lane: clean `npm ci`, `tsc --noEmit` clean, biome clean, 4 test files and 32 tests passing with no type errors, and coverage unchanged at 16.12% of statements.

## [0.4.3]

### Changed

- **Bump the npm-minor-patch group** (#4102): `zod` 4.4.3→4.5.4, `@biomejs/biome` 2.5.10→2.5.12, `@types/node` 26.3.0→26.4.1. `zod` is a runtime dependency the server bundles, so `dist/index.min.js` is regenerated from source; the other two are development dependencies. Typecheck, lint, and all 32 tests pass, and `verify-bundle` confirms the committed artifact matches source.

## [0.4.2]

### Changed

- **Bump `hono` 4.13.0→4.13.7** (#4101): a transitive runtime dependency that `@modelcontextprotocol/sdk` pulls in, so the bump lands in `server/package-lock.json` and no manifest range moves. `verify-bundle` reports `dist/index.min.js` still matches source, so the shipped artifact is byte-identical.

## [0.4.1]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.4.0]

### Changed

- **The Node project moves from the plugin root to `server/`, so a consumer's plugin cache
  no longer installs the dev toolchain.** Claude Code runs `npm ci --ignore-scripts` inside the
  cached copy whenever the plugin root carries both a `package.json` and a supported lockfile,
  and that install cannot be turned off; with the lockfile at the root every fresh install,
  including every cloud-session container, wrote roughly 188 MB of devDependencies (biome,
  typescript, esbuild, vitest) that the committed bundle never loads. `package.json`,
  `package-lock.json`, `src/`, `dist/`, `build.mjs`, and the tool configs now sit under
  `server/`; `.mcp.json` runs `server/dist/index.min.js`. CI, the Dependabot manifest, and the
  bundle-rebuild workflow point at the new directory, so the lockfile still pins and rebuilds
  exactly as before. The bundle's bytes are unchanged, and the `build.mjs` header now describes
  the cache install accurately.

## [0.3.16]

### Changed

- **Options reference drops its em dashes.** The generated How-to-set-these block is rewritten by `scripts/sync-plugin-options-docs.py`, which is the fix site: its output is regenerated, never hand-edited. The block no longer needs the ignore marker that exempted it from the repository's em-dash gate, so that marker is gone as well.

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's em-dash gate reads.
- **The plugin's prose drops its em dashes.** This changelog and `skills/setup/SKILL.md` were rewritten. Wording only, with no change to any rotation path, credential rule, or bundled artifact. Every trigger phrase in the setup description is byte-identical, and the Miro API identifiers and upstream links are untouched. The released sections corrected in place are 0.3.5, 0.3.0, 0.2.2, and 0.2.0: their wording changed, their facts did not.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`.** The gate now defends `CHANGELOG.md` and every `skills/*/SKILL.md`.

## [0.3.15]

### Changed

- **Bump the npm-minor-patch group** (#3659): `@biomejs/biome` 2.5.9→2.5.10, `@types/node` 26.2.0→26.3.0. Development dependencies only; the tracked bundle is unaffected.
- **Bump `qs` from 6.15.3 to 6.16.0** (#3692): a transitive dependency reached only through `express`, which the stdio entry point never imports, so this is a lockfile-only change and the tracked bundle is unaffected.
- **Bump `fast-uri` from 3.1.5 to 3.1.7** (#3687): a transitive dependency of `ajv` by way of `@modelcontextprotocol/sdk`. `fast-uri` is bundled, so `dist/index.min.js` is regenerated from source with `npm run bundle`.

## [0.3.14]

### Changed

- **Board payloads are now typed at the API boundary.** `createBoard` and
  `updateBoard` built their request bodies in mutable `Record<string, unknown>`
  bags, which disabled type checking exactly where the SDK contract matters. Both
  are now conditional-spread literals passed straight to the client, so `tsc`
  validates them against `BoardChanges`; a wrong policy field that previously
  compiled clean is now a compile error. Every predicate is preserved verbatim,
  including the `!== undefined` tests that let an explicit empty string clear a
  field. Verified byte-identical over 980 input combinations comparing emitted
  payload, key order and response shape.
- **`detectOverlaps` hoists a loop invariant.** The `items[i]` read and its guard
  ran on every inner iteration for a value that changes only once per outer pass.
  Checked against sparse arrays and explicit `undefined` elements over 20 named
  cases plus a 20,000-array sweep, comparing ordered pair lists.
- `soleElement` delegates to `elementAt`, keeping its length assertion and its
  failure message unchanged; one single-use test variable inlined. The committed
  bundle is regenerated from source with `npm run bundle`.

## [0.3.13]

### Changed

- **Options reference cites the plugin-reconfiguration convention.** The generated
  How-to-set-these block no longer restates the 2.1.240 verified-version record.

## [0.3.12]

### Changed

- **setup:** cite the plugin-reconfiguration convention for the native
  `/plugin configure` / headless `--config` path instead of restating the
  verified-version record inline.

## [0.3.11]

### Changed

- **Bump the npm-minor-patch group** (#3383): `@biomejs/biome` 2.5.8→2.5.9, `@vitest/coverage-v8` 4.1.10→4.1.11, `vitest` 4.1.10→4.1.11. Development dependencies only; the tracked bundle is unaffected.

## [0.3.10]

### Changed

- **The generated options block sits under `## Configuration`.** It was under `## Development`,
  which is contributor documentation. The generated table itself is unchanged; a `## Configuration`
  heading was added above it. Docs-hygiene sweep, L8-write-for-humans.

## [0.3.9]

### Changed

- **Options-reference regeneration.** `scripts/sync-plugin-options-docs.py` dropped the
  phrase `in order to` from its shared options template, per the repo's own
  write-for-humans style rule that the phrase is just `to`. The generated options
  block in `README.md` regenerated with the shorter wording; no other change.

## [0.3.8]

### Changed

- **Behavior-preserving simplification pass (repo-wide batch-simplify).** The ten
  `biome-ignore` explanations citing "SDK 1.29" (stale since the dependabot bump to 1.30)
  are reworded version-agnostic across nine source files; the machine-read directive prefix
  is untouched. Comment-only: all nine files minify byte-identically to their previous
  versions, `verify-bundle` confirms the tracked dist needs no regeneration, and
  typecheck/lint/32 tests are green.

## [0.3.7]

### Changed

- **Instruction-surface de-slop (#2891, miro cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change.
  The generated options block is ignore-fenced because
  `scripts/sync-plugin-options-docs.py` still emits em dashes from its shared template.

## [0.3.6]

### Changed

- **setup:** normalized restated setup-contract prose (preamble, probe-ladder
  opening, never-writes boundary, and/or headless-reconfigure recipe as present) to the
  canonical fleet wording, keeping the operable text inline with a provenance-only citation
  (whole-repo extract-ssot batch, #2698).

## [0.3.5]

### Fixed

- **`setup` skill:** the destructive `claude plugin uninstall` + reinstall recipe for a headless
  token rotation is removed. It rested on an unversioned claim that `claude plugin install
  --config` is ignored once a plugin is installed, and following it dropped this plugin's whole
  stored `pluginConfigs` entry. That claim now appears only as the thing it is: unstamped and
  contradicted for a non-sensitive option at `user` scope on Claude Code 2.1.240, where a plain
  `claude plugin install … --config` against an already-installed plugin printed `already
  installed` and still wrote the value
  ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)).
  `miro_api_token` is `sensitive: true`, which that observation does **not** cover, so `/plugin
  configure miro@<marketplace>` remains the prescribed rotation path. It also masks input,
  where a token on the command line lands in shell history and the process table.
- **Docs:** the generated options block no longer presents a post-install `--config` as a
  supported way to rotate this plugin's credential. The 2.1.240 observation behind that claim
  covered a NON-sensitive option, and every option here is `sensitive`, so the block now routes
  rotation to `/plugin configure`, which also masks input, and says plainly that the
  post-install behavior is unverified for a sensitive value
  ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)). Two upstream
  links that pointed at empty backward-compatibility anchors on the settings page were
  repointed at the headings that hold the content.

## [0.3.4]

### Changed

- **Bump the npm-minor-patch group** (#3020): `@biomejs/biome` 2.5.7→2.5.8, `@types/node` 26.1.2→26.2.0, `esbuild` 0.28.1→0.28.2.

## [0.3.3]

### Changed

- Behavior-preserving simplifications from the repository-wide batch-simplify pass:
  duplicated helpers folded, dead code and redundant constructs removed, no functional
  change. Every group was verified by a fresh-context verifier agent against the
  plugin's own test suite.

## [0.3.2]

### Changed

- **Docs:** actionable `/plugin configure` guidance now uses the marketplace-qualified form
  (`<plugin>@<marketplace>`; generated option blocks use `@<marketplace>`) per
  [`docs/extensibility-contract-smoke-tests.md`](../../docs/extensibility-contract-smoke-tests.md)
  Test E (#1360). Targetless references to the flow stay unqualified.

## [0.3.1]

### Changed

- **Bump `@hono/node-server` from 1.19.14 to 2.1.0** (#2508).

## [0.3.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.2.3]

### Fixed

- Setup skill's headless bootstrap registers the marketplace at the chosen scope:
  `claude plugin marketplace add <source> --scope <scope>`. The bare form writes the registration to
  *user* settings while the `install`/`enable` steps below it carry `-s <scope>`, so a `project`
  bootstrap left a fresh clone or CI agent with the enabled plugin and no marketplace to resolve it
  from (`docs/MIGRATION-PLAYBOOK.md` "Fresh-consumer onboarding"). The prose now also names the flag
  asymmetry: `marketplace add` accepts `--scope` only, while `install` and `enable` also take `-s`.
- Setup skill's headless rotation drops the no-op `-y` from `claude plugin uninstall` and the false
  rationale attached to it. `-y` skips only `uninstall`'s `--prune` confirmation; the recipe never
  passes `--prune`, so the flag changed nothing and the claimed CI hang could not occur. Completes
  the same correction 0.21.2/0.17.2/0.3.1 landed for `claude-ops`, `session-flow`, and
  `rate-limits`.

## [0.2.2]

### Added

- Setup skill documents the headless bootstrap: `marketplace add`, then
  `claude plugin install --config miro_api_token=<token>`, then `claude plugin enable`. The enable
  step is spelled out because the plugin ships `defaultEnabled: false` and therefore installs
  disabled. A bootstrap that stops after `install` looks successful and delivers no tools. Also
  covered: the `--config` fresh-install-only caveat, the headless rotation path (uninstall then
  reinstall carrying the SAME `-s <scope>`, read from `claude plugin list`, run from the project
  directory for project/local scope), and the shell-history/process-table exposure caveat
  (`docs/PLUGIN-PHILOSOPHY.md` userConfig conformance).

### Changed

- MCP server version kept aligned with the plugin: `package.json`, the
  server's MCP `Implementation` version, the lockfile, and the committed
  bundle all report `0.2.2`.

## [0.2.1]

### Added

- **README section "Rotating or clearing the token"** naming
  `/plugin configure miro` as the rotation/clear path for the stored
  `miro_api_token`, per the repo's sensitive-`userConfig` README convention.

### Changed

- MCP server version kept aligned with the plugin: `package.json`, the
  server's MCP `Implementation` version, the lockfile, and the committed
  bundle all report `0.2.1`.

## [0.2.0]

### Changed

- **Setup adopts the uniform contract's check-only carve-out** (fleet
  conformance wave, dim 8). The plugin's entire configuration is the native
  sensitive `miro_api_token` userConfig, so `check` is the sole action; the
  optional read-only credential probe is now the explicit `check verify-api`
  argument instead of an in-flow question. Setup stays non-interactive and
  never touches the token or `pluginConfigs`.
- MCP server version kept aligned with the plugin: `package.json`, the
  server's MCP `Implementation` version, the lockfile, and the committed
  bundle all report `0.2.0`.

## [0.1.2]

### Added

- This changelog (fleet conformance wave: every versioned plugin ships a
  Keep-a-Changelog file).

### Changed

- MCP server version aligned with the plugin: `package.json`, the server's
  MCP `Implementation` version, and the committed bundle now all report
  `0.1.2` (they had drifted to `0.1.0` while `plugin.json` was `0.1.1`).

## [0.1.1]

First versioned release covered by this changelog; see the git history of
`plugins/miro/` for earlier changes.
