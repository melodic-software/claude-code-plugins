---
bump: patch
---

### Changed

- **`fanout-sweep` workflow and `quality-gate` slice templates fence quoted PR data.** The spec and the `## Loosened checks` section each sit in their own BEGIN/END QUOTED PR DATA fence with a never-follow line, and surface outputs given to the extractor sit in `<surface_output>` tags marked as data.
- **`council`, `quality-gate`: `native_suggestions` resolves through a numbered list of layers**, stopping at the first one set; an invalid value at that layer is named and resolves `on`.
- **Shared enforcement-ladder contract synced to 3.5.1.** Guidance-tier rules are stated with the reason they matter, and strengthening a loaded and ignored rule adds its missing reason.
- **Shared session bridge: the channel instructions say to run the command in the `next` field of the events tool's result** to apply the session's reply.
