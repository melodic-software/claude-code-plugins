---
bump: patch
---

### Fixed

- `hop_chain.py` live hops run in `--permission-mode auto` with `--strict-mcp-config`, an OS sandbox that allows no network host and no unsandboxed retry (a hop refuses to start where the sandbox should exist but cannot; native Windows, which has none, runs unsandboxed with a notice), and an empty `GH_CONFIG_DIR`, so a hop cannot use the operator's GitHub login. Each hop row notes its permission-denial count and the last stderr line of output that could not be parsed.
