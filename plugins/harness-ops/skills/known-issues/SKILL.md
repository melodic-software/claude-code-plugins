---
description: "Lookup and track known Claude product issues: GitHub bug search, service health, model quality checks, persistent registry. Actions: status (default), search FEATURE, check-all, scan, list, quality, create. Use when 'is this broken', 'troubleshoot Claude Code', 'scan repo for issues', workarounds, feature behaves unexpectedly, or file a bug."
argument-hint: "<status|search|check-all|scan|list|quality|create> [args]"
user-invocable: true
disable-model-invocation: false
shell: bash
metadata:
  workflow-stage: anytime
  summary: Look up and track known Claude product issues, health, and workarounds
---

**Arguments.** `<status|search|check-all|scan|list|quality|create> [args]`. Full form: `<action> [args]`. Actions: status (default), search, check-all, scan, list, quality, create. e.g., 'search Stop hook', 'check-all', 'create bug "title"'

## Pre-computed context

Claude Code version: !`claude --version 2>/dev/null || echo "unknown"`

## Variables

Arguments: `$ARGUMENTS`

## Purpose

Claude Code ships frequently. Features that worked last week may have new bugs today. This skill serves three purposes:

1. **Quick health check**. Snapshot of registry health and model quality (no args needed)
2. **Proactive search**. Find known bugs before you build on top of a feature
3. **Issue registry**. Maintain single source of truth for the Claude product GitHub issues you track, record what they block, and create follow-up work items when bugs are fixed

## Data Files

The issue registry (`registry.json`) persists in the **registry directory**. By default this is the
plugin's per-machine data directory (`${CLAUDE_PLUGIN_DATA}`, survives plugin updates). A repository
can keep the registry inside itself, git-tracked and team-shared, with `registry_dir` in its
`harness-ops.yaml` team file (convention home, default `docs/conventions`); one person can set it with
the `registry_dir` plugin option or the personal `harness-ops.local.yaml`. The personal file beats the
team file, which beats the option.

**Registry location. Apply to every `registry_manager.py` invocation:** resolve it once per action,
before the first registry call:

```bash
node "${CLAUDE_PLUGIN_ROOT}/scripts/registry-dir.mjs" --project "${CLAUDE_PROJECT_DIR}" --user-registry-dir '${user_config.registry_dir}'
```

It prints JSON: `layer` (`default`, `userConfig`, `team` or `local`), `path` (the file that set it),
`data_dir`, and `errors`.

- `data_dir` is a path → pass `--data-dir "<data_dir>"` exactly as printed. The script has already
  checked containment and that the value holds only letters, digits, `.`, `_`, `-`, `/` and `\`, so
  nothing in it runs in the shell; do not join or normalize it yourself.
- `data_dir` is null → pass `--data-dir "${CLAUDE_PLUGIN_DATA}"`. We never trust an inherited
  `CLAUDE_PLUGIN_DATA` to be this plugin's, so the script uses one only when it names harness-ops.
  Which processes receive the variable is read live from
  [plugins manifest reference: where each variable resolves](https://code.claude.com/docs/en/plugins/manifest-reference#where-each-variable-resolves).
- `errors` is non-empty → each names a layer, file, key and value that was dropped (an uncontained
  path, a character outside that set, or a value that is not a string). Show every one to the user with the layer that won instead,
  and direct `/harness-ops:setup`. A dropped team or option value resolves to the plugin data
  directory, never to the layer below it.
- The script cannot run (no `node`) → stop the registry action and say so; do not guess a directory.

| File | Purpose | Who edits |
| --- | --- | --- |
| `<registry-dir>/registry.json` | All tracked Claude product GitHub issues with status, category, affected files, and what's blocked | Skill (on search/`scan --add`/check-all), via `scripts/registry_manager.py`. See the registry-location rule above |

Read `context/registry-schema.md` for the full `registry.json` schema and field enums.

## Action Router

The first token of `$ARGUMENTS` is the action:

| Action | Description |
| --- | --- |
| `status` | Registry stats + quality snapshot. Default with no args |
| `search` | Search GitHub Issues for bugs on one feature |
| `check-all` | Check every tracked registry issue; find newly resolved ones, create follow-up TODOs |
| `scan` | Grep the current repo for GitHub issue references and report untracked ones (read-only); `scan --add` also registers them |
| `list` | All tracked issues grouped by status and category |
| `quality` | Benchmarks + status page + recent GitHub degradation reports |
| `create` | Draft and file a GitHub issue on anthropics/claude-code in its template format |

When the first token is not an action, run `search` with the whole argument as the feature name.

---

## Action: `status`

Read `context/action-status.md` for full status process and output format. Default action when no args.

---

## Action: `search`

Read `context/action-search.md` for full search process, flags, and output format.

---

## Action: `check-all`

Read `context/action-check-all.md` for full check-all process and output format.

---

## Action: `scan`

Read `context/action-scan.md` for full scan process and output format.

---

## Action: `quality`

Read `context/action-quality.md` for full quality check process, sources, and output format.

---

## Action: `list`

Read `context/action-list.md` for full list process and output format.

---

## Action: `create`

Read `context/action-create.md` for full issue creation process, mandatory gates, and safety rules.
For a newly found Claude Code defect, offer the `SendFeedback` route in the Boundary section below
before Gate 1.

---

## Boundary, the bundled `debug` skill and the built-in `SendFeedback` tool

Two native surfaces sit beside this skill when Claude Code itself misbehaves.

- **`debug` (bundled skill)**: turns on debug logging for this session and diagnoses Claude Code
  from it (the `/debug` row of
  [commands: all commands](https://code.claude.com/docs/en/commands#all-commands)). It is reserved
  for the person to run; the model does not invoke it.
- **`SendFeedback` (built-in tool)**: the model drafts a feedback report about Claude Code and
  queues it on the person's machine; nothing is sent until the person reviews and sends it. What
  turns it off and where drafts go:
  [tools reference: SendFeedback tool behavior](https://code.claude.com/docs/en/tools-reference#sendfeedback-tool-behavior).
- **This skill (marketplace plugin).** Searches and tracks public Claude product issues in a
  registry, and files one with `create` on explicit confirmation.

**Native suggestions** are on unless `native_suggestions` resolves `off`: a personal `<home>/harness-ops.local.yaml` value wins over the team `<home>/harness-ops.yaml` value (`<home>` is what `bash "${CLAUDE_PLUGIN_ROOT}/lib/resolve-convention-home.sh"` prints, `docs/conventions` on exit 1; on any other exit skip both files, as `${CLAUDE_PLUGIN_ROOT}/scripts/registry-dir.mjs` does), which wins over the per-user value `${user_config.native_suggestions}` (a literal unexpanded token means unset); with none set they are on. A value other than `on` or `off` is named and that layer dropped: a valid higher layer still wins, otherwise `on`, never a lower layer's value. When off, skip the offer below and write nothing in its place.

**Routing, `debug`.** When the problem is Claude Code misbehaving in this session (a hook, a tool
call, a permission), offer it to the person: If /debug is available in your session (gate basis: `disableBundledSkills` or a `skillOverrides` entry can hide it) and native suggestions are on (`native_suggestions`, [Configuration](../../README.md#configuration)), you can run it instead of or alongside this skill.
When the caller passes `--unattended`, omit the offer, write
`Withheld suggestion (unattended): /debug` in the output, and do not ask.

**Routing, `SendFeedback`.** When the `SendFeedback` tool resolves in this session and the session
has found a Claude Code defect no tracked issue covers, offer it as the report route before
`create`: it drafts locally, files no public issue, and leaves sending to the person. Draft only on
the person's yes. `create` still runs when the person asks for a public issue, and the registry
keeps its own entry for every GitHub issue, filed or found, as before.

**Mutation gate.** `debug` changes the session's logging; this skill never runs it. `SendFeedback`
writes a local draft only; sending stays the person's act.

---

## Repos Reference

| Product | Repo | When to search |
|---------|------|----------------|
| Claude Code | `anthropics/claude-code` | Default. Hooks, skills, settings, plugins, tools |
| Python SDK | `anthropics/anthropic-sdk-python` | Python API client issues |
| TypeScript SDK | `anthropics/anthropic-sdk-typescript` | Node.js API client issues |
| C# SDK | `anthropics/anthropic-sdk-csharp` | .NET API client issues <!-- portability-ok: R3/R6 official Anthropic SDK catalog --> |
| MCP Protocol | `modelcontextprotocol/python-sdk` | MCP server/client issues |
| Azure MCP | `microsoft/mcp` | Azure MCP server issues |

## Integration Points

### With your work-item tracker

- `check-all` proposes follow-up work items for resolved issues (file them with whatever
  tracker the consumer project uses, e.g. `gh issue create`, after user confirmation)
- `search` suggests monitoring items for open issues worth watching

### With the consumer project's workarounds docs

If the consumer project documents Claude Code quirks/workarounds (e.g. in `CLAUDE.md` or a
rules file), cross-reference: `search` checks findings against it, `scan` surfaces documented
issues not yet in the registry, and a resolved issue's follow-up TODO includes cleaning up the
now-obsolete workaround. Skip silently when no such doc exists.

### With plan review

When stress-testing a plan that builds on a Claude Code mechanism, run `search` for that
mechanism first. Known bugs reshape plans cheaply before implementation.

### With `/bugs:write` (if enabled)

For bugs in your code (not Claude Code itself), use the `bugs` plugin's skill instead;
without it, write up the defect manually. This skill covers Claude product issues only.

## Spoke paths

The `context/` files write this skill's directory as `<skill-dir>`, which is `${CLAUDE_SKILL_DIR}`.
Put that path in place of the placeholder before running a command or writing it into a brief. Those
files arrive through the Read tool as plain bytes, so a `${…}` token in them would reach the Bash
tool unsubstituted, and the Bash tool's environment has no `CLAUDE_SKILL_DIR` to expand it from.
The same table says the Bash tool's environment does not receive `CLAUDE_PLUGIN_DATA`, which the
registry-location rule relies on. Basis: the plugins reference,
<https://code.claude.com/docs/en/plugins/manifest-reference#where-each-variable-resolves>.

## Related

- Bugs in your own repo code: /bugs:write.
- Local telemetry and hook logs: /harness-ops:observability.
- Integrating new Claude Code features: /harness-ops:changelog.
- Filing follow-up items for resolved issues: /work-items:track.

## What This Skill Does Not Do

- **Does not read local telemetry**. OTEL store, collector, hooks, ccusage → invoke `/harness-ops:observability` via the Skill tool
- **Does not fix bugs**. Reports and tracks them
- **Does not test features**. Searches for known issues
- **Issue creation requires explicit confirmation**. `create` action always shows draft first, never auto-files
- **Does not monitor continuously**. Re-run `check-all` periodically (e.g. from a recurring work item or schedule)
