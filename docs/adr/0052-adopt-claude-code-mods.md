# Adopt Claude Code mods for native UI and telemetry surfaces under capability governance

Plugins drawing UI elements, attaching context beside tool results, or reacting to session events previously wrote files from status-line scripts for settings hooks. We adopt Claude Code mods (in-process hook modules) for those native UI and telemetry surfaces while barring guardrails and action policy from becoming Claude-Code-only mods. Because mods run unsandboxed in-process and bypass permission rules and `PreToolUse` hooks, this record replaces the earlier no-local-limit waiver with explicit capability governance.

## Considered options

- **Allow mods without local limits:** conflicts with our MCP egress and `bin/` gates and exposes non-managed users.
- **Convert guardrails to mods:** locks safety enforcement to Claude Code instead of staying harness-agnostic.
- **Keep a settings hook beside a mod:** two live copies drift apart.

## Consequences

- Claude Code's [built-in guard](https://code.claude.com/docs/en/plugins/mods/admin#know-what-happens-by-default) loads only under managed settings, `managed-mcp.json`, or Team/Enterprise plans; individual and API-key users rely on local governance.
- Restricted capabilities require a reviewed exception in [mod-policy.json](../../scripts/plugin-mod-gate/mod-policy.json) (see [mod gate](../../lib/references/mod-authoring.md#the-mod-gate)); behavior needed with mods off stays a settings hook.
- Mods take no per-repository `pluginConfigs` and cannot pick registration order.

## Confirmation

Enforced by [`check-mod-declarations.mjs`](../../scripts/plugin-mod-gate/check-mod-declarations.mjs) and [`check-mod-capabilities.mjs`](../../scripts/plugin-mod-gate/check-mod-capabilities.mjs) against [`mod-policy.json`](../../scripts/plugin-mod-gate/mod-policy.json).
