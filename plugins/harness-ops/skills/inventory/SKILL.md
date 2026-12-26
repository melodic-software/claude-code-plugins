---
description: "List every Claude Code surface this machine can invoke: built-in commands, subagents, tools, bundled skills/workflows, and installed plugin components. Use when 'what slash commands do I have', 'what agents are available', 'is /foo a real command', what changed after update, or marketplace contents. On-disk audit: /harness-ops:audit-install-state."
argument-hint: "[--builtin|--plugins|--bundled|--agents|--tools|--hooks] [--marketplace <m>] [--diff <f>]"
user-invocable: true
disable-model-invocation: false
metadata:
  workflow-stage: operator
  summary: Enumerate every command, skill, agent, and plugin component this machine can invoke
  cadence: weekly
---

# Inventory

**Arguments.** `[--builtin|--plugins|--bundled|--agents|--tools|--hooks] [--marketplace <m>] [--diff <f>]` (or plain language).

## Purpose

Enumerate **what this machine can actually invoke and where each surface came from**, separating the built-ins the official docs name from on-disk plugin state. Pure inventory, never judgment.

The docs list part of what a build ships, so every built-in name and count is a floor.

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
python3 "${CLAUDE_PLUGIN_ROOT}/skills/inventory/scripts/inventory.py" \
  --sources-file '${user_config.transcript_sources_file}' --diagnostics-dir "${CLAUDE_PLUGIN_DATA}/diagnostics" --out "${CLAUDE_PLUGIN_DATA}/claude-inventory.json"
```

- `--sources-file`: `transcript_sources_file` option (`''` if literal `${user_config.…}`); config dir falls back to `$CLAUDE_CONFIG_DIR`, then `~/.claude`. **If `header` lists any local source gap, open EVERY reply (including short answers) with each gap and its verbatim retry command BEFORE any count or list.**
- **When given an already-saved inventory JSON, read and report from it directly; do NOT re-run `inventory.py`.**
- Python 3.11+ stdlib only. Flags: `--config-dir <path>`, `--builtins-only`, `--disk-only`, and `--docs-file`/`--tools-docs-file`/`--agents-docs-file`/`--changelog-file` (read a saved copy instead of fetching that page).
- **Run once, filter at presentation.** With no filter, summarize every section and offer to expand. If a requested name is absent, state which sources were searched; for single-name queries, answer directly first.

## Filter mapping

| Flag | Plain-language equivalents | Show |
|---|---|---|
| `--builtin` | built-in commands, "is /foo real", "was /foo removed" | `builtin_commands`, `removed_commands` |
| `--bundled` | bundled skills/workflows | `bundled_skills`, `bundled_workflows` |
| `--plugins` | plugin additions | `disk.marketplaces` |
| `--marketplace <name>` | one marketplace | that marketplace |
| `--agents` | available agents / built-in subagents | `builtin_agents` + other sources |
| `--tools` | built-in tools | `builtin_tools` |
| `--hooks` | wired hooks | hooks across sources |
| `--diff <file>` | changes after update / host diff | compare saved runs |
| none | CLAUDE.md / instruction files | `instruction_files` |

## Report structure & lane integrity

Read `integrity` lane by lane (`builtin_commands`, `bundled_skills`, `bundled_workflows`, `builtin_agents`, `builtin_tools`):

| Status | Do |
|---|---|
| `degraded` | Report counts as **floors** (`at least <n>`) and say that the docs name part of the built-ins; quote any lane `advisories` (a page served stale, or rows of another kind counted here) |
| `broken` | **Withhold EVERY number for that lane** (Summary and heading included; never report even caveated or list-length counts): write `withheld (lane broken: <cause>)` quoting `problems` verbatim, and list none of its rows; other lanes' counts stand |

One broken lane leaves the top level at `degraded`; top-level `broken` means every lane broke.

```markdown
# Claude Code inventory - <host>, <date>

## Summary
<n> built-in commands · <n> bundled skills · <n> plugins across <n> marketplaces · <n> enabled

## Built-in CLI commands (<n>)
One per line, alphabetical: name, argument hint, description, aliases, Invocable-by. Then `removed_commands`, each with its version.

## Bundled skills (<n>)
Same one-per-line alphabetical shape.

## Bundled workflows (<n>)
Name, description, Invocable-by.

## Built-in subagents (<n>)
Name, description, Invocable-by.

## Built-in tools (<n>)
Name, description, `permission_required`, Invocable-by.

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

**Invocable-by** (`user_invocable`/`model_invocable`): `true/true` -> `model+user`; `true/false` -> `user-only`; `false/true` -> `model-only`; a side that is absent -> `not stated by the docs`.

## Reading the evidence honestly

- **Documented != available**: plan, platform, settings and session type decide what resolves; `/skills` and `/help` govern live availability.
- **Absent from the docs != absent from the product**: answer "not in the docs list, which is a floor", never a flat no.
- **Built-in mods have no lane**: `/harness-ops:audit-mod-posture` lists them.
- **`enabledPlugins: false` does not settle enablement**: route verdicts to `/harness-ops:plugins-audit`.
- **Changelog history is a heuristic**: `changelog` lists the lines that mention a name, so quote the line, not the `kinds` label.
- **Three distinct plugin sets**: cached marketplace catalog != `disk.installed_plugins` (`temp_git_*` ignored) != `enabledPlugins`; report the set the question is about and name which one you used.
- **Hook script on disk != wired hook**: report declared hook events only.

## Instruction files, skills index & MCP

- **`instruction_files`**: relative paths (`$MANAGED_POLICY_DIR/CLAUDE.md`, `~/` or `$CLAUDE_CONFIG_DIR/`, repo-relative), `scope`, `kind`, `loads`, `bytes`, `sha256` (default loading only; ignores `@path`, `claudeMdExcludes`, Project instructions; docs: [choose where to put CLAUDE.md files](https://code.claude.com/docs/en/memory#choose-where-to-put-claude-md-files), [how CLAUDE.md files load](https://code.claude.com/docs/en/memory#how-claude-md-files-load), [when Claude Code reads AGENTS.md](https://code.claude.com/docs/en/memory#when-claude-code-reads-agents-md)). Diff two hosts with `python3 "${CLAUDE_PLUGIN_ROOT}/skills/inventory/scripts/compare_reports.py" <first> <second>`.
- **Skills index (`--skills-index`)**: read [`${CLAUDE_SKILL_DIR}/reference/skills-index.md`](reference/skills-index.md) (`<plugin-root>` = `${CLAUDE_PLUGIN_ROOT}`).
- **MCP servers**: invoke `/mcp-tools:audit-posture` (if enabled) via Skill tool; without `--out`, show the report and save nothing; saved files go only to the operator-named `--out` dir or the current directory (with `--out`, save `mcp-posture-<YYYY-MM-DD>.md` in the `--out` dir, passing newest prior file if present). If disabled, print `MCP coverage: mcp-tools is not enabled`. Always note claude.ai connectors arrive at runtime and never appear in static reads. Never read `CLAUDE_PLUGIN_DATA` from Bash env for saving files.
- **MCP server skills**: note that connected MCP servers (claude.ai connectors, added servers, and plugin-provided servers) can also supply skills invoked as `<server>:<skill>` that no static read lists ([Use skills from MCP servers](https://code.claude.com/docs/en/mcp#use-skills-from-mcp-servers)).

## Upstream claims

Before upstream claims, read [`${CLAUDE_SKILL_DIR}/reference/verify-upstream-claim.md`](reference/verify-upstream-claim.md) (`<plugin-root>` = `${CLAUDE_PLUGIN_ROOT}`).

## Related

- Installed and built-in mod posture: /harness-ops:audit-mod-posture.
- On-disk install tree health: /harness-ops:audit-install-state.
- Plugin fleet currency and scopes: /harness-ops:plugins-audit.
- Configured MCP server supply-chain posture: /mcp-tools:audit-posture.
- Config correctness: /harness-config:audit.

## Gotchas

- **Aliases are not separate commands** (`usage` aliases `cost`/`stats`; [commands: all commands](https://code.claude.com/docs/en/commands#all-commands); As of: 2026-11-10; recheck if alias rows change).
- **The bundled-skills cache is lazy**: never use it as a source.
