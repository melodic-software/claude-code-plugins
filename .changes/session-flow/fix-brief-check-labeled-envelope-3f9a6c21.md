---
bump: patch
---

### Fixed

- The agent brief-check hook adds no note to a labeled envelope sent to a plugin agent, such as discovery's `discovery:researcher` dispatch. A prompt counts as a labeled envelope when `subagent_type` is `<plugin>:<agent>` and every non-blank line is a bare one-line `Label: value` field, at least three of them, so a three-line verifier envelope is covered too. The hook treats such a prompt as a contract dispatch whose agent definition carries the outcome gate, stop rules and return shape. Built-in agent types and prose prompts are still checked. Telemetry keeps `verdict` and `missing` as the cue match and adds `skipped: "labeled-envelope"` when the note was withheld.
