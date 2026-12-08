---
bump: patch
---

### Fixed

- `hop_chain.py` live hops run in `--permission-mode auto` with `--strict-mcp-config` and an OS sandbox with no network host allowed and no unsandboxed retry. A hop refuses to start where the sandbox should exist but cannot; native Windows has none, so live hops there refuse to run unless the operator passes `--allow-unsandboxed-windows` (WSL2 runs them sandboxed), and with it they run unsandboxed with a notice and `sandbox off` in their TSV row. Live hops require Claude Code 2.1.219 or later. A hop can no longer write the plugin under test, and a change to the plugin tree fails the hop and stops the run. A hop also stops before it starts when the fixture holds Claude Code project config. Stored credentials (`~/.ssh`, `~/.aws`, `~/.azure`, the gh config, git's credential stores, `~/.netrc`, `~/.docker/config.json`, Claude's credential file) are unreadable to the file tools everywhere and to shell commands on sandboxed platforms, and gh and git get empty configs with no terminal prompt. Each row notes its permission-denial count and the last stderr line of output that could not be parsed. The harness checks the plugin tree before it runs any plugin code after a hop, runs `save_point.py` with the allowlisted environment and no bytecode cache from the plugin tree, and on an interrupt kills the hop's process tree and still cleans up unless `--keep`.
