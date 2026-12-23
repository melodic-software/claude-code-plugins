---
description: "List every Claude Code surface this machine can invoke: built-in commands, subagents, tools, bundled skills/workflows, and installed plugin components. Use when 'what slash commands do I have', 'what agents are available', 'is /foo a real command', what changed after update, or marketplace contents. On-disk audit: /harness-ops:audit-install-state."
argument-hint: "[--builtin|--plugins|--bundled|--agents|--tools|--hooks|--docs] [--marketplace <m>] [--diff <f>]"
user-invocable: true
disable-model-invocation: false
metadata:
  workflow-stage: operator
  summary: Enumerate every command, skill, agent, and plugin component this machine can invoke
  cadence: weekly
---

# Inventory

**Arguments.** `[--builtin|--plugins|--bundled|--agents|--tools|--hooks|--docs] [--marketplace <m>] [--diff <f>]` (or plain language).

## Purpose

Enumerate **what this machine can actually invoke and where each surface came from**, separating binary extraction (complete source for built-ins; `--docs` cross-checks docs) from on-disk plugin state. Pure inventory, never judgment.

Built-in extraction stops at Claude Code 2.1.338. On a later build, built-ins come from `--docs`, and that list is a floor ([reference/extraction.md](reference/extraction.md)).

## What this skill does not do

| Question | Owner |
|---|---|
| What can I invoke, and from where? | **this skill** |
| On-disk install health and stale files? | `/harness-ops:audit-install-state` |
| Plugin fleet currency and enablement verdict? | `/harness-ops:plugins-audit` |
| Settings, hooks, permissions, MCP correctness? | `/harness-config:audit` (if enabled) |
| Permission rules by scope? | `/harness-config:audit-permission-state` (if enabled) |
| MCP server supply-chain posture? | `/mcp-tools:audit-posture` (if enabled) (composed below) |

`audit-install-state` inventories **files on disk**; this skill inventories **capabilities that resolve**.

## Run it

```bash
python3 "${CLAUDE_PLUGIN_ROOT}/skills/inventory/scripts/inventory.py" --deps-dir "${CLAUDE_PLUGIN_DATA}" \
  --sources-file '${user_config.transcript_sources_file}' --diagnostics-dir "${CLAUDE_PLUGIN_DATA}/diagnostics" --out "${CLAUDE_PLUGIN_DATA}/claude-inventory.json"
```

- `--sources-file`: `transcript_sources_file` option (`''` if literal `${user_config.…}`); config dir falls back to `$CLAUDE_CONFIG_DIR`, then `~/.claude`. **If `header` lists any local source gap, open EVERY reply (including short answers) with each gap and its verbatim retry command BEFORE any count or list.**
- **When given an already-saved inventory JSON, read and report from it directly; do NOT re-run `inventory.py`.**
- Python 3.11+ stdlib only for default `--reader regex` (~20 s). `--reader parser` needs Node/npm (installs pinned deps under `--deps-dir`); `--reader compare` runs both. Flags: `--binary <path>`, `--config-dir <path>`, `--binary-only`, `--disk-only`, `--docs`, `--docs-file`/`--changelog-file`/`--tools-docs-file` (each implies `--docs`; failed fetches degrade without failing the run).
- **Extract once, filter at presentation.** With no filter, summarize every section and offer to expand. If a requested name is absent, state which sources were searched; for single-name queries, answer directly first.

## Filter mapping

| Flag | Plain-language equivalents | Show |
|---|---|---|
| `--builtin` | built-in commands, "is /foo real" | `builtin_commands` |
| `--bundled` | bundled skills/workflows, built-in `cc-plugin-*` | `bundled_skills`, `bundled_workflows`, `builtin_plugins` |
| `--docs` | documented / undocumented / removed | `docs_crosscheck` |
| `--plugins` | plugin additions | `disk.marketplaces` |
| `--marketplace <name>` | one marketplace | that marketplace |
| `--agents` | available agents / built-in subagents | `builtin_agents` + other sources |
| `--tools` | built-in tools | `builtin_tools` |
| `--hooks` | wired hooks | hooks across sources |
| `--diff <file>` | changes after update / host diff | compare saved runs |
| none | CLAUDE.md / instruction files | `instruction_files` |

## Report structure & lane integrity

Read `integrity` lane by lane (`builtin_commands`, `bundled_skills`, `plugin_backed`, `bundled_workflows`, `builtin_agents`, `builtin_tools`, `builtin_plugins`; `docs_crosscheck` has its own status and never alters exit code):

| Status | Do |
|---|---|
| `ok` | Report counts as totals |
| `degraded` | Report counts as **floors** (`at least <n>`) and state what is unaccounted for |
| `broken` | **Withhold EVERY number for that lane** (Summary and heading included; never report even caveated or list-length counts): write `withheld (lane broken: <cause>)` quoting `problems` verbatim, and list none of its rows; other lanes' counts stand |

A single broken lane makes top-level `degraded`; top-level `broken` means every lane broke or the binary was unreadable.

```markdown
# Claude Code inventory - <host>, <date>

## Summary
<n> built-in commands · <n> bundled skills · <n> plugins across <n> marketplaces · <n> enabled

## Built-in CLI commands (<n>)
One per line, alphabetical: name, argument hint, description, aliases, hidden/gated, Invocable-by.

## Bundled skills (<n>)
Same one-per-line alphabetical shape.

## Bundled workflows (<n>)
Name, description, phases, Invocable-by.

## Built-in plugins (<n>)
Open with `builtin_plugin_state.mods_flag` and pinned-gate caveat; name any non-empty `partial`. Per plugin: `id`, description, `load` (`unconditional` or `conditional` + guards), `default_enabled`, gate flags + `cached` value (`absent` if `cached_present: false`), `enabledPlugins` setting + scope, skills/agents/commands, hook events.

## Built-in subagents (<n>)
Name, description (`whenToUse`), roster (`default`|`conditional`|`absent`), model, tools/disallowed + `_source`, Invocable-by.

## Built-in tools (<n>, plus <n> factory-built)
Name, description/search hint, `deferred`/`always_load` (null = per-session), gated, aliases; name `builtin_tool_notes.factory_definitions`.

## Docs cross-check (--docs only)
Counts per status, non-`documented`/`alias` names + docs text, kind/alias mismatches, note changelog heuristic; nested `tools` block same way.

## Plugin components
Installed plugins by marketplace (catalog-only separate).

## Project scope
Project `.claude` skills, agents, and wired hook events.

## Instruction files (<n>)
`instruction_files` in array order: path, scope, kind, loads, bytes.

## MCP coverage
MCP posture + runtime connectors note.

## Provenance
Source provenance and unresolved items.
```

Never merge sections into one list (different namespacing, updates, and removal paths).

**Invocable-by:** `true/true` -> `model+user`; `true/false` -> `user-only`; `false/true` -> `model-only`; `any/null` -> `runtime` (name `flag_driven`). Subagents in default/conditional roster = `model+user`, `absent` = `runtime`; built-in tools = `model-only`.

## Reading the evidence honestly

- **Binary presence != availability**: report `hidden`/`gated`; `/skills` and `/help` govern live availability.
- **`enabledPlugins: false` does not settle enablement**: route verdicts to `/harness-ops:plugins-audit`.
- **Disagreeing counts are data**: report `registrations_seen > resolved` and `dynamic_roster` rather than presenting resolved as complete; list both entries on `collision: true`.
- **Dynamic text**: report `_source` (`unresolved` = computed at runtime, never blank; ellipsis = runtime substitution; `integrity.undetermined` lists null/unresolved entries).
- **Docs classify; binary decides**: `docs_crosscheck` statuses and `kind_mismatch` are informational; report the binary's kind.
- **Agents & tools**: `roster` != availability; `deferred: null` = getter; state named tools exclude `factory_definitions`.
- **Built-in plugins have three independent switches**: `load` (+ `load_guards`), `gated`/`gate_flags`, and `default_enabled`. Never collapse them into "on"/"off". In `builtin_plugin_state`, `cached` is `cachedGrowthBookFeatures` (`~/.claude.json`, or `.claude.json` in a custom config dir; full runs only, absent with `--binary-only`; `cached_present: false` -> binary default; `null` -> unread) and may differ from a running session's per-process pin: **always say "cached", never "live"**. Scope precedence ([settings: settings precedence](https://code.claude.com/docs/en/settings#settings-precedence)): local > project > user (`enabled_plugins_rejected` drops a whole file with non-Boolean values; name offending keys).
- **Three distinct plugin sets**: cached marketplace catalog != `disk.installed_plugins` (`temp_git_*` ignored) != `enabledPlugins`; report the set the question is about and name which one you used.
- **Hook script on disk != wired hook**: report declared hook events only.

## Instruction files, skills index & MCP

- **`instruction_files`**: relative paths (`$MANAGED_POLICY_DIR/CLAUDE.md`, `~/` or `$CLAUDE_CONFIG_DIR/`, repo-relative), `scope`, `kind`, `loads`, `bytes`, `sha256` (default loading only; ignores `@path`, `claudeMdExcludes`, Project instructions; docs: [choose where to put CLAUDE.md files](https://code.claude.com/docs/en/memory#choose-where-to-put-claude-md-files), [how CLAUDE.md files load](https://code.claude.com/docs/en/memory#how-claude-md-files-load), [when Claude Code reads AGENTS.md](https://code.claude.com/docs/en/memory#when-claude-code-reads-agents-md)). Diff two hosts with `python3 "${CLAUDE_PLUGIN_ROOT}/skills/inventory/scripts/compare_reports.py" <first> <second>`.
- **Skills index (`--skills-index`)**: read [`${CLAUDE_SKILL_DIR}/reference/skills-index.md`](reference/skills-index.md) (`<plugin-root>` = `${CLAUDE_PLUGIN_ROOT}`).
- **MCP servers**: invoke `/mcp-tools:audit-posture` (if enabled) via Skill tool; without `--out`, show the report and save nothing; saved files go only to the operator-named `--out` dir or the current directory (with `--out`, save `mcp-posture-<YYYY-MM-DD>.md` in the `--out` dir, passing newest prior file if present). If disabled, print `MCP coverage: mcp-tools is not enabled`. Always note claude.ai connectors arrive at runtime and never appear in static reads. Never read `CLAUDE_PLUGIN_DATA` from Bash env for saving files (`--deps-dir` uses load-time `${CLAUDE_PLUGIN_DATA}` only).

## Extraction, upstream claims & drift check

- Binary read is read-only (never executes CLI); extraction details: [reference/extraction.md](reference/extraction.md); plugins, parser, integrity, docs cross-check, maintenance: [reference/extraction-verification.md](reference/extraction-verification.md) (bump `VALIDATED_AGAINST` after revalidation).
- Before upstream claims, read [`${CLAUDE_SKILL_DIR}/reference/verify-upstream-claim.md`](reference/verify-upstream-claim.md) (`<plugin-root>` = `${CLAUDE_PLUGIN_ROOT}`).
- Scheduled drift check (`0` ok, `1` broken, `3` degraded, `2` usage):

  ```bash
  python3 "${CLAUDE_PLUGIN_ROOT}/skills/inventory/scripts/inventory.py" --deps-dir "${CLAUDE_PLUGIN_DATA}" --self-check
  ```

## Next

/harness-ops:audit-native-overlap

It reads this inventory's invocability, argument-hint, and workflow fields to find where local skills duplicate a native surface.

## Related

- Installed and built-in mod posture: /harness-ops:audit-mod-posture.
- On-disk install tree health: /harness-ops:audit-install-state.
- Plugin fleet currency and scopes: /harness-ops:plugins-audit.
- Configured MCP server supply-chain posture: /mcp-tools:audit-posture.
- Config correctness: /harness-config:audit.

## Gotchas

- **Strings in the build (`alias`, `todos`) are not commands** (brace-depth + `type:` excludes them; verified 2026-09-29, Claude Code 2.1.284; recheck if `type:` filter changes or either is added).
- **Aliases are not separate commands** (`usage` aliases `cost`/`stats`; [commands: all commands](https://code.claude.com/docs/en/commands#all-commands); As of: 2026-11-10; recheck if alias rows change).
- **Docs vs binary kind** (`/schedule` is a bundled skill in binary despite docs command table -> report binary kind; verified 2026-09-29, Claude Code 2.1.284; recheck if docs/binary align).
- **Duplicate command+skill registration**: skill wins; script deduplicates.
- **npm installs have no embedded bundle** (disk half still works); **bundled-skills cache is lazy** (never use as source).
