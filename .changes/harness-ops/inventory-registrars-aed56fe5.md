---
bump: patch
---

### Fixed

- `/harness-ops:inventory` now lists the bundled skills that register through a wrapper or a factory: a helper called once per skill (`slides`, `motion`, `whiteboard`), a helper taking a destructured name (`ship-local`, `steward`), and a registrar call on a factory's result (`claude-api`). On 2.1.333 the bundled-skill lane goes from 29 resolved of 31 seen, `degraded`, to 32 of 32, `ok`.
- Built-in tools made by a builder that adds the result cap itself (`SearchPlugins`, `SearchSkills`, `ListPlugins`, `ListSkills`, `ArtifactCheck`, `ArtifactComments`, `ArtifactData`) are now found by their `registryToolId`, and MCP-style tool names (`enable__mcp__claude-in-chrome`) resolve. The tools docs cross-check no longer reports the four plugin and skill tools as `docs_only`.
- The registrar sweep no longer flags `registeredCommandOf`, and knows the approvals, motion, ship-local, whiteboard and worktree-hook registrars, so a clean run raises no "unrecognized registrar" advisory.
- A test in the parser reader's findings suite now skips when the parser is not installed, like the rest of that suite, instead of failing.
