---
bump: minor
---

### Added

- An advisory `PreToolUse` hook on `Agent` (`hooks/agent-brief-check.mjs`) names the brief parts `/session-flow:orchestrate` imperative 2 (SPEC EVERY SPAWN) asks for that a spawn prompt lacks, as context next to the result; it never denies a spawn. Turn it off with the `agent_brief_check_enabled` on/off setting (user option, or `docs/conventions/session-flow.yaml` while the option is unset). With `HOOK_TELEMETRY_SINK` set, each verdict sends one `agent-brief-check` telemetry envelope carrying the missing part ids, never the prompt.
