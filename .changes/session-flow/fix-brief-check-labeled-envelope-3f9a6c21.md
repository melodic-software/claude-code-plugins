---
bump: patch
---

### Fixed

- The agent brief-check hook adds no note to a labeled envelope sent to a plugin agent, such as discovery's `discovery:researcher` dispatch. A prompt counts as a labeled envelope when `subagent_type` is `<plugin>:<agent>` and every non-blank line is a `Label: value` field, at least four of them; that agent's definition owns its outcome gate, stop rules and return shape. Built-in agent types and prose prompts are still checked. Telemetry keeps `verdict` and `missing` as the cue match and adds `skipped: "labeled-envelope"` when the note was withheld.
