# Changelog

All notable changes to the `engineering-concepts` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [1.0.24] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/prerequisites.mjs`.

## [1.0.23] - 2026-12-26

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `scripts/check.mjs`.

## [1.0.22] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/prerequisites-manifest.mjs`, `lib/prerequisites.mjs`.

## [1.0.21] - 2026-12-25

### Changed

- Repoint retired `docs/contracts/` references to `lib/references/` and `lib/ecosystem-org-record.sh`; shared `standards.md` synced.

## [1.0.20] - 2026-12-25

### Changed

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- `org-standards.sh` takes the organization's standards repository from `conventions.standardsRepository` in `automation.json` first, then from `standards_repository`. Reading it needs `jq` or `node`. A name that is not `<owner>/<repo>` now gives exit 4 with the file and the fix, not exit 3.

- `org-standards.sh` reads the name of the organization's standards repository with the reader of the ecosystem records, so both follow the same rules.

- Shared `README.md` synced (standards contract 2.0.7: relocated `standards.schema.json` to `schemas/standards/standards.schema.json`); no change to this plugin's reference.

### Fixed

- A refused citation no longer cuts a rule of the organization's review criteria in half. A file pattern such as `**/REVIEW-POLICY.md` in a code span is no citation, so its line stays. A citation that leaves the standards repository now leaves out its whole list item with the items under it, its paragraph with the block that a final colon introduces, or its heading with the section. The report gives the lines and the fix.
- In the standards repository itself, the review criteria are its merged `REVIEW.md`, read once, not that file and the work tree's copy one after the other.

- A file pattern in a code span that starts with two or more backticks is no citation, so its line of the organization's review criteria stays.

- Resolve `lib/org-standards.sh` from the repository checkout when `plugins/engineering-guidance/scripts/org-standards.sh` is assembled at build time rather than committed in `main`.

## [1.0.19] - 2026-12-24

### Changed

- An empty or damaged fetch time in the organization standards cache now causes a refresh, not an error on every run.

- Shared `org-standards.sh` synced: on Bash 4.4 and later a command substitution ends at its first failing step, instead of running on.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- Removed ShellCheck `disable` comments that hid no finding; nothing a user runs changed.

- Move three awk programs of `org-standards.sh` to files beside it. Commands, output and exit codes are unchanged.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [1.0.18] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [1.0.17] - 2026-12-23

### Changed

- `/engineering-guidance:add` says to name a topic for the concern a problem raises, not the kind of advice, and `/engineering-guidance:check` says why it runs the bundled reader.

## [1.0.16] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [1.0.15] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [1.0.14] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

## [1.0.13] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

## [1.0.12] - 2026-12-19

### Fixed

- The standards reader now keeps at most two commit checkouts of each subscribed standards repository in its cache: the one in use and the most recently used other. Older checkouts are pruned after each read, so the cache no longer grows with every new commit. When a pinned ref moves and its earlier checkout was pruned, the reader says so instead of reporting the whole index as drift.

## [1.0.11] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

## [1.0.10] - 2026-12-14

### Changed

- **Standards contract 2.0.4 (clarification):** the bundled `reference/standards-contract.md` drops emphasis capitals (NOT, STOP, NEVER, DIRECTIONAL) for plain words. The layers, schema, index shape and rungs are unchanged.

## [1.0.9] - 2026-12-08

### Changed

- Sync the bundled standards contract reference with its canonical text.

## [1.0.8] - 2026-12-02

### Changed

- The shared standards-contract copy gains a `## Contents` block.

## [1.0.7] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [1.0.6] - 2026-11-30

### Changed

- `scripts/org-standards.sh` resolves a checkout's physical path once per run and checks each index row against it without forking `realpath`, unless the row's path passes through a symbolic link. It also skips the per-row `awk` escape for plain ASCII text, so `guidance --cached` and `index --cached` no longer run `realpath` or `awk` for each row. A row that is, or passes through, a link out of its checkout is still dropped.

## [1.0.5] - 2026-11-29

### Fixed

- `/engineering-guidance:load` applies a loaded position to the steps the session proposes for later work while the position's condition still holds, not only to what it writes now.

## [1.0.4] - 2026-11-29

### Fixed

- `/engineering-guidance:load` says that a loaded position which rules out a feature also rules out its stubs, hooks, placeholders and "for later" versions.

## [1.0.3] - 2026-11-29

### Fixed

- `scripts/org-standards.sh dir|index|guidance --cached` prints the cached org checkout while it is within the refresh TTL and never fetches; with no cached copy, or one past the TTL, it exits 4 and says to run without `--cached`.

## [1.0.2] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [1.0.1] - 2026-11-28

### Fixed

- `check` reports a reader finding when the reader finds no usable index without printing a reason, instead of `check: ok`.
- `check` with no argument reads `docs/conventions/standards.yaml` from the git top level, so it works from a subdirectory.

## [1.0.0] - 2026-11-28

### Added

- `/engineering-guidance:add` writes one position into its topic file in a guidance checkout the person names and opens a pull request there.
- `/engineering-guidance:check` and `scripts/check.mjs` check a guidance dir: `area.topic` ids unique, each topic file listed once and present, no frontmatter, no position in two files, files within 200 lines.

### Changed

- Renamed to `engineering-guidance`, with no alias for the earlier name. Install `engineering-guidance@<marketplace>` in its place.
- The plugin now ships no guidance or concept data. `/engineering-guidance:load` routes a problem, or named `area.topic` ids, by meaning over the org and subscribed printed guidance indexes the standards reader writes, and loads only the matched topic files.

### Removed

- The `lookup` and `adopt` skills, the concept data and its lookup and adopt scripts, the JSON schema, the adopt probe, and the `source_bar` and `exclude` plugin options.

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [0.2.5] - 2026-11-28

### Changed

- Backfilled invocation probe file (`probes/adopt.json`) and trimmed skill frontmatter descriptions (`adopt`: 439 -> 336 chars, `lookup`: 380 -> 320 chars; `load` unchanged at 329 chars; changed total 819 -> 656 chars, saving 163 chars) while preserving explicit-yes write gating, exclusions, and probe parity.

## [0.2.4] - 2026-11-28

### Changed

- Align skill `## Next`, `## Related`, `## See also`, exclusion headings (`## What this skill does not do`), and description skill tokens with the successor-routing rule.

## [0.2.3] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [0.2.2] - 2026-11-26

### Fixed

- `scripts/lookup.mjs` reports a `--user-config` file that does not exist as "user config file not found: `<path>`" instead of the bare system code `ENOENT`.

## [0.2.1] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.2.0] - 2026-11-26

### Added

- `scripts/adopt.mjs` and the `/engineering-concepts:adopt` skill write adopted standards: the shipped concepts a person or team chooses, each as one line naming the concept, its id and its official source, into `<surface>.md` in the personal layer (`~/.claude/standards/`) or the repository's team standards root, and add that file's row to the layer's index. Without `--yes` the script prints exactly the text it would write: the whole file when new or empty, the appended lines otherwise, and the index row, or the table holding it when the index has none, plus a line saying when a line break will be added to a file or index that lacks one. A new, empty or whitespace-only file's header says how to list its concepts' counterweights: the engineering-concepts lookup with `--counterweights-of` and the ids the file cites. Added lines keep a file's CRLF or LF line endings. A concept already in the file, or in another standards file of the layer or its subfolders (named in the output; symbolic links, `.git` and `node_modules` are not followed, and for the team layer a personal `*.local.md` does not count), is skipped; when the layer has an index, only the files its rows list count, since only those load, and a concept cited only in an unlisted file is adopted with a warning naming that file; an existing row is kept, a file that already cites a concept named but has no row gets one, and a file whose concepts are all cited elsewhere gets none. A replaced file keeps its mode, and a file the person cannot write is refused, never replaced. Errors name files, settings layers, options and file system failures in plain words (your saved plugin options, the repository's settings file, your personal settings file for this repository; could not be read or is not valid; permission denied, it is a folder, not a file, the file system is read-only; an unknown option or one missing its value by name); a plugin settings file that cannot be read or is not valid stops adopt, so its `exclude` and `source_bar` are never ignored, while the lookup only warns; an unreadable index or standards file, a `--user-config` that is not a JSON object, an unknown concept, a concept the `exclude` or `source_bar` setting drops (named with the setting and its layer), a surface file or index that is a symbolic link, a surface named `readme`, an empty `Applies when` text or one holding a backslash, a team root with no standards index, an unreadable `.claude/standards.yaml` or a standards root outside the repository is refused with nothing written. A file past the standards contract's 200-line budget is written with a warning. With no personal index, the file still loads, since the standards folder is then read file by file.
- `lookup.mjs --counterweights-of <id>,<id>` prints one line per counterweight and per conflict of each id, so a stage that loads an adopted standards file reads them from the shipped data instead of a copy in the file.

### Fixed

- `scripts/lookup.mjs` now reports a record whose `owner` is neither an `https://` URL nor a skill name (`plugin:skill`, optionally with a leading `/`) as malformed, with its file and line, and skips it. The records check validates every record with the lookup's own rules (`parseRecord` and `recordLines`, now exported), so the two cannot disagree on which lines are valid or where a bad line is.

## [0.1.0] - 2026-11-26

### Added

- The `engineering-concepts` plugin: shipped software engineering concepts kept as data, one JSONL file per topic under `data/`, each record a pointer to the concept's official source rather than a copied definition. `scripts/lookup.mjs` finds records by id, name or alias (a merged id kept as an alias redirects), filters by topic, concern, kind, stage and reversibility, drops records by id or topic with `--exclude`, applies `--source-bar`, and prints each record as a JSON line with its counterweights and conflicts named. `--check-sources` fetches each official source and marks an unreachable one for re-sourcing without dropping the record. A malformed record is reported on stderr with its file and line while the rest load. The `source_bar` and `exclude` settings resolve through the plugin config cascade (the plugin options, then `docs/conventions/engineering-concepts.yaml` and its `.local.yaml`): the highest valid `source_bar` wins, an invalid one falls back to the default, and every layer's `exclude` list is unioned. The `/engineering-concepts:lookup` and `/engineering-concepts:load` skills drive it. The plugin installs disabled, and no curated records ship in this release.
