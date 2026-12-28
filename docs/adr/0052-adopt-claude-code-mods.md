# Adopt Claude Code mods for native UI and telemetry surfaces under capability governance

Plugins drawing interface elements, attaching context beside tool results, or reacting to session events previously wrote files from status-line scripts for settings hooks. We adopt Claude Code mods (in-process hook modules) for those Claude-Code-native UI and telemetry surfaces, replacing that workaround while barring guardrails and action policy from becoming Claude-Code-only mods. Because mods run unsandboxed in-process and bypass permission rules and `PreToolUse` hooks, this record rescinds the earlier "no local limit" waiver in favor of explicit capability governance.

## Considered options

- **Allow mods with no local limits**: the earlier policy; waiving limits solely because Claude Code permits them conflicts with our MCP egress and `bin/` gates and exposes non-managed users.
- **Convert guardrails to mods**: locks safety enforcement to Claude Code instead of staying harness-agnostic.
- **Keep a settings hook beside a mod**: two live copies drift apart.

## Consequences

- Claude Code's [built-in guard](https://code.claude.com/docs/en/plugins/mods/admin#know-what-happens-by-default) loads only under managed settings, `managed-mcp.json`, or Team/Enterprise plans; individual and API-key users have no built-in guard against mod-approved tool calls.
- CI enforces this record through the [mod gate](../../lib/references/mod-authoring.md#the-mod-gate), which owns the policy text. A shipped mod that uses a restricted capability, including session-flow's narrow `tool.call` deny, is grandfathered as a reviewed exception in the [mod policy](../../scripts/plugin-mod-gate/mod-policy.json); a shipped mod with no entry there uses nothing restricted. Behavior needed with mods off stays a settings hook.
- Mods take no per-repository `pluginConfigs` values (projects toggle them only through `enabledPlugins`) and cannot choose their registration order, so a `user`-tier guard binds the model's tool calls rather than sibling plugins.
