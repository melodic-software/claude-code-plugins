# Let plugins ship Claude Code mods, with no local limit on what a mod may do

Some plugins need session events, context beside a tool result, or their own place in the
interface. They used to get these through a status-line script that wrote files for hooks to read
back. A mod, a hooks module that Claude Code runs inside its own process, does it natively, so any
plugin may ship one and use every capability Claude Code gives it.

We accept the cost: mods are not sandboxed. Even where Claude Code's
[built-in guard](https://code.claude.com/docs/en/plugins/mods/admin#know-what-happens-by-default)
loads, a mod's own file, program and tool calls can skip permission rules and `PreToolUse` hooks.
Where the guard is absent, an installed mod can also approve many of Claude's calls that `deny`
rules, `ask` rules or `PreToolUse` hooks would stop.

## Considered options

- **Local scope rules** (no unfiltered `tool.call` hook, no network calls, guards kept as settings
  hooks, each mod in its own plugin): each forbids something Claude Code permits, and keeping guards
  as settings hooks would have kept the status-line workaround.
- **Keep the settings hook running beside the mod as a fallback**: two live copies of one behavior
  can disagree.
- **Wait until every early-access warning is gone**: a README in the upstream source still had one,
  but the published docs did not and mods were already on by default.

## Consequences

- The guard loads only on a machine with managed settings or a `managed-mcp.json` file, or in a
  session signed in to a Team or Enterprise plan. Anywhere else, this marketplace's own guard hooks
  stop a call by Claude only if no installed mod approves it. Nowhere can they be relied on to stop
  a call a mod makes itself.
- A plugin converts to a mod only when the mod matches every behavior it replaces, and the old hook
  goes in the same change. Behavior that must work with mods off stays a settings hook.
