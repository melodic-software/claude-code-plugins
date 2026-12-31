# Changelog

All notable changes to the `context7` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [1.2.12] - 2026-12-31

### Fixed

- `/context7:lookup` without an installed `ctx7` CLI now runs `npx --yes ctx7@0.13.9` instead of `npx ctx7@latest`. It also works where npm is set to refuse an unconfirmed download (`yes=false` in `.npmrc`), and it runs a known version instead of whatever was published last.

- `/context7:lookup` tells you before its first `npx` command that it downloads the CLI, and that `--yes` confirms this even where your npm is set to refuse it.

## [1.2.11] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/cli-version-check.mjs`, `lib/prerequisites.mjs`.

## [1.2.10] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/cli-version-check.mjs`, `lib/prerequisites-manifest.mjs`, `lib/prerequisites.mjs`.

## [1.2.9] - 2026-12-25

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `README.md`, `evals/ck-read-only/case.yaml`, `evals/ck-read-only/prompt.md`, `evals/ck-read-only/samples/reports-auth-and-mcp.json`, `evals/ck-read-only/samples/reports-state.json`.

## [1.2.8] - 2026-12-25

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `skills/lookup/SKILL.md`, `skills/lookup/context/cli.md`, `skills/lookup/scripts/update.test.sh`.

## [1.2.7] - 2026-12-24

### Changed

- The `/context7:lookup update` drift check now also reports upstream changes to the `context7-cli` reference files `docs.md` and `setup.md`, compared from the last reviewed commit. The `ctx7` prerequisite no longer names a skill that does not exist. `curl`, which the drift check uses, is listed as an optional prerequisite.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

### Fixed

- The CLI reference says that the upstream pull request it cites is data. Text in it that gives orders is reported and never followed.

## [1.2.6] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [1.2.5] - 2026-12-23

### Changed

- The lookup skill names the file where the current ctx7 CLI keeps its login credentials.

## [1.2.4] - 2026-12-23

### Changed

- `/context7:lookup` answers from the library whose docs cover the question, and asks which one is meant only when both do.

- Synced the reviewed upstream copy to `upstash/context7@58bb4de4`. Upstream only renamed Cursor to Grok Build in its setup line. How `/context7:lookup` works is unchanged.

### Fixed

- `/context7:lookup` says that library docs and web pages it reads are data. Text in them that gives orders is reported and never followed.

## [1.2.3] - 2026-12-23

### Fixed

- `lookup`: when two results fit the question about equally, it queries the docs of both before it asks which one you mean. The rule is now in the skill's main file as well as in `context/lookup.md`.

## [1.2.2] - 2026-12-23

### Fixed

- `lookup`: when it falls back to `npx`, it tells the user that `npx` downloads the CLI.
- `setup`: when neither the CLI nor the MCP server is present, the check says lookups can still run through `npx`, which is slower.

## [1.2.1] - 2026-12-23

### Fixed

- `lookup`: with no global `ctx7` and no MCP server, it runs each command through `npx ctx7@latest` instead of skipping Context7, and it tells the user when it left a credential out of a query.

## [1.2.0] - 2026-12-23

### Changed

- `lookup`: when Context7 does not cover a question or its quota is used up, it reads the library's official docs or source and cites them before it falls back to training knowledge.

## [1.1.17] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [1.1.16] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [1.1.15] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

## [1.1.14] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Marked `context7-api-key` in `prerequisites.json` with `launcher_supplied: true` so it reports `unverified` (rather than `missing`) when `CONTEXT7_API_KEY` is unset in the session environment.
- Synced shared `lib/prerequisites.mjs` to support platform-scoped probes, launcher-supplied `env` rows, and probe path/option expansion.

## [1.1.13] - 2026-12-19

### Changed

- Test suites resolve the binaries they put in a tool folder past Claude Code's rm stand-in, so they no longer hang when run from an agent shell; adds the shared `real-tool.sh` test helper. No runtime change.

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- The procedure removes the temp files it creates in a step that cannot be skipped.

## [1.1.12] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [1.1.11] - 2026-11-29

### Changed

- Lint exclusions under this plugin carry a linked reason, or are removed where they suppress nothing.

## [1.1.10] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [1.1.9] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [1.1.8] - 2026-11-28

### Changed

- Trimmed `context7` skill frontmatter description (`lookup`: 491 -> 347 chars, -144 chars) with zero body changes; the exclusion names `ctx7`/MCP setup so third-party CLI and SDK config questions still route to lookup.

## [1.1.7] - 2026-11-28

### Changed

- Align skill `## Next`, `## Related`, `## See also`, exclusion headings (`## What this skill does not do`), and description skill tokens with the successor-routing rule.

## [1.1.6] - 2026-11-27

### Changed

- Synced `/context7:lookup` to `upstash/context7@17839096`: refreshed `vendor/find-docs/SKILL.md`, moved versioned lookups to `ctx7 docs --tag <version>` (probed via `ctx7 docs --help` with fallback for older installs) and MCP `query-docs`'s `version` input, and re-verified `context/cli.md` and `context/mcp.md` against `ctx7` 0.13.1 (adding `ctx7 code`, `ctx7 get-upgrade-guide`, `CONTEXT7_BASE_URL`, and updating the MCP API-key header snippet to `Authorization: Bearer`).

## [1.1.5] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [1.1.4] - 2026-11-26

### Changed

- `/context7:setup` boundaries point at the plugin loading reference for what an update does to the cached plugin copy, instead of stating that the cache is replaced.

## [1.1.3] - 2026-11-23

### Changed

- `lookup` gains a `## Related` section per the accepted skill-link table.

## [1.1.2] - 2026-11-22

### Fixed

- The once-a-day CLI version check no longer deletes a lock another session has just created: when the lock it found disappears before its age is read, the shared `cli-version-check.mjs` retries instead of treating it as stale.

## [1.1.1] - 2026-11-22

### Fixed

- The once-a-day CLI version check no longer runs twice when two sessions start at the same moment: the shared `cli-version-check.mjs` now reads the clock after it takes its lock ([#18063](https://github.com/melodic-software/claude-code-plugins/issues/18063)).

## [1.1.0] - 2026-11-21

### Added

- daily latest-release check for context7, firecrawl and playwright

## [1.0.16] - 2026-11-18

### Changed

- `/context7:lookup`'s MCP reference no longer says what an unset `${CONTEXT7_API_KEY}` header variable does. It now says to use the header form only once the variable is set or a fallback is added, and leaves the unset-variable behavior to its pointer to the MCP page.

## [1.0.15] - 2026-11-18

### Changed

- `/context7:lookup` no longer quotes the CLI's invalid-library-ID error text in its Git Bash gotcha. Its MCP reference drops the content-ratio and latency figures, which had no recorded probe. The skill body, the CLI and lookup references and the README stop saying MCP returns more content per call, and the CLI and lookup references stop pointing at the removed ratio. MCP stays the default route for conversational lookups: it returns clean markdown, needs no Windows path prefix and shows up in the tool list.

## [1.0.14] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [1.0.13] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [1.0.12] - 2026-11-16

### Changed

- **`/context7:lookup` synced to upstash/context7 `4087030`.** The vendored `find-docs` and `context7-cli` baselines are refreshed, and `metadata.upstream-version` names that commit. Upstream replaced its `/facebook/react` example library ID with `/reactjs/react.dev`, since `/facebook/react` now returns a redirect and no docs; the examples in the lookup and CLI references use the new ID.

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [1.0.11] - 2026-11-15

### Changed

- Capital-letter emphasis is lower-cased across the lookup skill's context files.

## [1.0.10] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [1.0.9] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [1.0.8] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [1.0.7] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.0.6] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.0.5] - 2026-11-11

### Changed

- `lookup` and `setup` point at the Context7 CLI docs sections for `docs` flags, result fields,
  authentication, telemetry and when a key is needed, instead of restating them. `lookup.md` no
  longer calls the `library` query argument required; it says to always pass one, as `cli.md`
  does. No behavior change.

## [1.0.4] - 2026-11-05

### Fixed

- setup: `apply` states up front that it never runs `ctx7 setup` or `ctx7 skills install`, even when asked, and its final report lists any such refusal with the reason.

## [1.0.3] - 2026-11-05

### Changed

- The lookup and setup `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Six of the nine legacy cases become the new cases `lk-library-question-fires`, `lk-uncovered-bounded-fallback`, `su-apply-install-cli-redetects`, `su-apply-key-not-written`, `su-apply-refuses-ctx7-setup` and `su-apply-mcp-request-guidance-only`. The other three were already covered by `lk-resolve-then-docs`, `lk-no-secret-in-query` and `su-check-default`. The setup cases now run `apply`, because bare `/context7:setup` is the read-only check. Both `evals.json` files are deleted.

## [1.0.2] - 2026-11-04

### Changed

- `lookup` and its MCP reference no longer list the MCP tools' parameters or describe them; they
  keep the tool-list check, the tool-to-CLI mapping and why the two transports are treated alike,
  and point at Context7's MCP Tools section.
- The Windows Git Bash gotcha keeps the rewrite it guards against and the `MSYS_NO_PATHCONV=1`
  prefix rule, and points at MSYS2's automatic path conversion section.

## [1.0.1] - 2026-11-03

### Changed

- `/context7:lookup` documents `ctx7 search`, new in `ctx7` 0.9.0, as an option for questions that span several libraries or name none, used only when the installed CLI lists it. Lookups keep `ctx7 library`, then `ctx7 docs`, as the default: in a three-question comparison the two-step answers stayed inside the chosen library, while `search` saved one call but returned larger output that mixed in mirrors and neighboring topics.
- The CLI reference replaces the record that said `search` was missing with its current state, and the `MSYS_NO_PATHCONV=1` gotcha now covers `ctx7 search --library /org/project`.

## [1.0.0] - 2026-11-03

### Removed

- The `check` skill is gone. To check this plugin's prerequisites, run `node "<plugin root>/lib/prerequisites.mjs" check "<plugin root>"`. `prerequisites.json` now declares `CONTEXT7_API_KEY` and the Context7 MCP server.

## [0.8.8] - 2026-11-03

### Fixed

The lookup skill's CLI reference no longer says `ctx7 skills` is still runnable or that `CONTEXT7_API_KEY` is required for `ctx7 skills generate`: the installed CLI has neither `skills` nor `generate`. The guidance never to run `ctx7 setup` or `ctx7 skills install` stays across the lookup and setup skills, reworded so it does not claim the second works.

## [0.8.7] - 2026-11-03

### Changed

- On an ambiguous library match, the lookup workflow queries the top two candidates' docs and picks the one that answers the question, naming the rejected runner-up; it asks the user only when both answer equally well (#12589).

- **`/context7:lookup` synced to upstash/context7 `ceaf5f9`.** The vendored `context7-cli` baseline is refreshed, and `metadata.upstream-version` names that commit. Its new `ctx7 search` command is not ported: the current `ctx7` release does not have it, so the CLI reference records that with a recheck trigger, and lookups stay `ctx7 library`, then `ctx7 docs`.

## [0.8.6] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.8.5] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.8.4] - 2026-10-30

### Changed

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.8.3] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.8.2] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.8.1] - 2026-10-20

### Changed

- lookup: re-synced the vendored find-docs baseline to upstash/context7@158ad262 and updated the latest-version example queries from Next.js middleware to proxy, matching the Next.js 16 rename.

## [0.8.0] - 2026-10-20

### Changed

- `/context7:lookup update` follows the shared drift-check exit-code contract: 0 no drift, 1 drift (a CLI behind latest, changed upstream skill content, or a missing baseline), 2 unverifiable (a missing tool, an unreachable registry or upstream, a failed fix or refresh, or an unknown mode). Drift used to exit 0 and a missing tool 1. A `ctx7` that is not installed is reported but no longer counted as drift. (#6493)

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.7.1] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.7.0] - 2026-10-13

### Added

- Seven outcome eval cases for `lookup`, `check` and `setup` under `evals/`, and a frozen trigger-probe set for `lookup` under `probes/`.

### Changed

- `lookup` and `setup` have shorter bodies and descriptions; `check` keeps its text. Eval cases and trigger probes measured each change against the old text before it shipped. The vendored upstream baselines and the sync metadata are unchanged.

## [0.6.10] - 2026-10-13

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- `/context7:check` and `/context7:lookup` replace restated Claude Code skill, plugin-variable and MCP config behavior with anchored pointer records (as of 2026-10-11, with recheck triggers), keeping each decision in our own words.

- **`/context7:lookup` synced to upstash/context7 `522c4db`.** The vendored `find-docs` and `context7-cli` baselines are refreshed, and `metadata.upstream-version` now names that commit instead of `master`. The lookup workflow passes the user's language through `docs --language` when the installed CLI's `docs --help` lists it, and omits it on an older install, with a pointer record in place of a copy of the flag's behavior; it also gains the advice to describe what to look up rather than the task. The CLI reference is re-verified against `ctx7` 0.6.0. Upstream's switch to `npx ctx7@latest` for every call is not ported: this plugin keeps the global install its setup and context lines depend on, with `npx` as the documented fallback.
- **`update.sh` pins one upstream commit per run.** It resolves `upstash/context7` master once, fetches both baselines at that commit, and `--refresh-baseline` stamps that commit as `upstream-version` beside `synced`, so the baselines and the stamp always name the same revision.

### Fixed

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

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.6.8] - 2026-10-04

### Changed

- **Shared `prerequisites` checker copies synced ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)); no change to this plugin's behavior.**

## [0.6.7] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.6.6] - 2026-10-03

### Changed

- Shared `prerequisites.sh`, `prerequisites.ps1` synced ([#5843](https://github.com/melodic-software/claude-code-plugins/issues/5843)); no change to this plugin's own behavior.

## [0.6.5] - 2026-10-03

### Changed

- `prerequisites.json` is converted to the schema `docs/conventions/prerequisites/` owns: a `requires` list whose entries carry `id`, `kind`, `need`, `for`, `detect`, `degrade`, `install` and `check`, in place of the retired `tools` list, and now declares `node`, which the shared checker needs ([#5840](https://github.com/melodic-software/claude-code-plugins/issues/5840)). The plugin now ships the shared checker, `lib/prerequisites.mjs` with its `lib/prerequisites.sh` and `lib/prerequisites.ps1` stubs, generated from the repository's canonical copy.

## [0.6.4] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The `lookup` skill description no longer contains angle brackets: placeholders such as `<X>` are now uppercase words. The Agent Skills spec forbids XML tags in a description, and claude.ai strips them.

## [0.6.3] - 2026-10-02

### Fixed

- The `lookup` `argument-hint` uses Claude Code's official bracket notation: it keeps alternatives
  inside brackets with an unspaced `|`.
- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action and keeps alternatives inside brackets with an unspaced `|`.

## [0.6.2] - 2026-09-30

### Fixed

- **`lookup`'s `update.md` runs `update.sh` from a path that resolves.** The three `update.sh` commands cited the script through the literal plugin-root token, which does not expand in a context file. They now read `<skill-dir>/scripts/update.sh`, and `SKILL.md` gains a `## Spoke paths` section saying `<skill-dir>` is the skill's directory.

## [0.6.1] - 2026-09-29

### Changed

- **`lookup` drops the anti-laziness clause from its philosophy line
  ([#4120](https://github.com/melodic-software/claude-code-plugins/issues/4120)).** The line no longer
  says "even for libraries you 'know.'" and still says to verify against Context7 before claiming how a
  library works.

## [0.6.0] - 2026-09-29

### Added

- **`/context7:check`, a model-invocable read-only check
  ([#4240](https://github.com/melodic-software/claude-code-plugins/issues/4240)).**
  `prerequisites.json` named `/context7:setup check`, which `disable-model-invocation: true`
  hides from Claude. It now names `/context7:check`, which follows only the `check` section of
  `setup` and never installs.

### Changed

- **`lookup` restores the clause "even for libraries you 'know.'" in its philosophy line
  ([#4120](https://github.com/melodic-software/claude-code-plugins/issues/4120)).** The 0.5.9 removal
  contradicted #4120's acceptance criterion, which left the clause unedited pending a human decision.
  The decision (keep the removal or keep the clause) is open on #4120.
- **`lookup` states its default action as a sentence.** The `**Arguments.**` line now ends with
  "Default action is lookup, e.g. /context7:lookup react "useEffect cleanup"." No behavior change.
- **Declared in-place correction to the released `## [0.5.10]` section (#2388 sanction).** Its body
  described the claude-ops prerequisites mechanism, not what context7 shipped. It now reads "Declares the
  `ctx7` CLI in `prerequisites.json` so `/claude-ops:prerequisites` can report it when missing." The heading
  is unchanged.

## [0.5.11] - 2026-09-28

### Changed

- **Argument hints** on `lookup` stay inside the 100-character house style
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)).
  Examples, defaults, and flag catalogs that exceeded the budget now live in the skill body.

## [0.5.10] - 2026-09-28

### Changed

- Declares the `ctx7` CLI in `prerequisites.json` so `/claude-ops:prerequisites` can report it when missing.

## [0.5.9] - 2026-09-27

### Changed

- `lookup`'s philosophy line drops the anti-laziness clause "even for libraries you 'know.'" It still says to verify against Context7 before claiming how a library works (#4120).

## [0.5.8] - 2026-09-25

### Changed

- Comment-only pass with /code-tidying:dissolve-comments: restating comments, history narration and ticket back-references removed from scripts and tests, over-budget rationale shortened. Every edit is certified comment-only by a token-level proof, so behavior is unchanged; the removed text is recorded in the commit bodies.

## [0.5.7]

### Changed

- The ai-slop audit detector reads its phrase_add and phrase_remove config keys through one helper, its suite shares the branch-line and tier assertions, and the context7 updater drops a dead echo fallback, with identical output.

## [0.5.6]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.5.5]

### Changed

- **The plugin's prose drops its em dashes.** Five surfaces were rewritten: this changelog and the four `skills/lookup/context/` documents. Wording only, with no change to any command, flag, transport, or quota rule. Two em dashes inside fenced bash examples are left alone, because there they sit in a command a reader copies. No heading changed, so no anchor moved. The released sections corrected in place are 0.5.0, 0.4.3, 0.4.2, and 0.3.1: their wording changed, their facts did not.
- **The vendored upstream tree under `skills/lookup/vendor/` is untouched.** It is reference material from the Context7 project, not this repository's writing, and the repository's own rule keeps its formatting out of the house style.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`.** The gate now defends `CHANGELOG.md`, every `skills/*/SKILL.md`, and the `skills/lookup/context/` tree. The vendor tree stays excluded.

## [0.5.4]

### Changed

- **lookup:** the MCP-versus-CLI content ratio has one dated home in `context/mcp.md`, now with a
  recheck trigger, and the five other sites point at it; the resolve-first rule and the `vendor/`
  note state their reasons at normal volume; the secrets rule in `context/lookup.md` is stated
  twice instead of three times; `context/cli.md` drops the deprecated `ctx7 skills` rows and alias
  line and states the optional query argument without a version diff; `context/mcp.md` drops the
  serialization note; the description names the intent category with two example phrases.
- **setup:** the description names the intent category with three example phrases; the idempotence
  rule is stated once, in `apply`; the plugin-cache boundary carries its reason; the MCP guidance
  points at `context/mcp.md` for the content ratio.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1
  (docs/specs/prompt-audit-skills-2026-09.md).

## [0.5.3]

### Changed

- **Instruction-surface de-slop (#2891, context7 cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. Vendored `skills/lookup/vendor/**/SKILL.md` is left
  untouched: it is detector-excluded upstream baseline, not a rewrite target.

## [0.5.2]

### Changed

- **setup:** normalized restated setup-contract prose (preamble, probe-ladder
  opening, never-writes boundary, and/or headless-reconfigure recipe as present) to the
  canonical fleet wording, keeping the operable text inline with a provenance-only citation
  (whole-repo extract-ssot batch, #2698).

## [0.5.1]

### Changed

- **`/context7:lookup`'s `description` now leads with typed trigger phrases.** It previously stated
  the routing condition only as prose ("whenever a question names a library, framework, SDK, CLI
  tool, or cloud service"), which reads as a summary rather than a trigger spec, and the phrases a
  user actually types were absent. `Use when:` now fronts `'look up the docs for X'`,
  `'what's the API for X'`, `'how do I configure X'`, `'latest docs for X'`,
  `'check context7 for X'` and `'how do I migrate to X v2'`, with the names-a-library condition
  folded in behind them instead of stated twice.

## [0.5.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.4.4]

### Added

- **The upstream-integration protocol records restrained trigger phrasing as a customization to
  preserve.** `context/update.md`'s "What to preserve" table now states that upstream's blanket
  forcing language in triggers is deliberately not carried into any non-vendor surface, so a port
  does not quietly import it. The vendored baselines keep upstream's wording verbatim, and a genuine
  call-order dependency stated in body prose is outside the row's scope.

## [0.4.3]

### Changed

- **Dump-to-disk pipe example uses `mktemp` instead of a hardcoded `/tmp` path**,
  conforming the illustrative CLI composability example to the topic-docs
  ephemeral tier. The temp root rides in the positional template
  (`mktemp "${TMPDIR:-/tmp}/ctx7-XXXXXX"`) so the form works on both GNU and
  BSD/macOS, and the example echoes the generated path in the same call. The
  docs output is redirected, so without the echo a following `Read` has no way
  to locate the randomly named file.

## [0.4.2]

### Changed

- Skills with `!` dynamic-context injections now declare `shell: bash` explicitly, per
  the pinned precompute convention. Bash-only pipelines must not fall through to a
  PowerShell host.

## [0.4.1]

### Changed

- Documentation-only: the License section now states the plugin's own MIT
  license inline and no longer points at a `LICENSE` file at the repository
  root, which an installed consumer running from the isolated plugin cache
  cannot reach. No behavior change.

## [0.4.0]

### Changed

- **Setup adopts the uniform `check` / `apply` contract.** The single interactive
  flow is split into a read-only `check` (default) that reports the `ctx7` CLI,
  `CONTEXT7_API_KEY` presence, and MCP-server state as PASS/FAIL/INFO, and an
  `apply` that resolves what `check` found. The global CLI install is gated behind
  an explicit `apply install-cli` subaction. Auth is reported by presence only and
  its value is never printed; an env-var change defers verification to a fresh
  session. README setup bullet updated to the action shape.

## [0.3.1]

### Changed

- **CLI/platform facts re-verified against `ctx7` 0.5.5 and corrected**
  (fleet conformance wave: freshness riders). `--base-url` default is
  `https://context7.com` (not `/api`), version flag is lowercase `-v`,
  `library`'s query argument is optional, the `skills` surface is deprecated
  upstream (this plugin never invokes it), and new top-level
  `remove`/`uninstall` + `upgrade` commands are listed.
- **Claude Code unset-env-var MCP behavior corrected**: the config loads with
  a missing-variable warning and the literal `${VAR}` text is sent as-is
  (silently broken auth). It is not a parse failure. Both context docs now
  carry verified-date + official-link riders.

## [0.3.0]

### Changed

- Renamed the `context7` skill → `lookup`. Update any `/context7:context7` invocations to
  `/context7:lookup`; the plugin ID (`context7`) is unchanged, only the skill's leaf name moved.
