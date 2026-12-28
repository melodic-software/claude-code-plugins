# Review every new trust surface of a plugin, and deny by default

A plugin runs with its user's rights and updates itself. Every new plugin, and every version that adds a trust surface, therefore passes a security review that refuses what it does not expressly allow:

1. **Code execution:** hooks, scripts and a skill's `allowed-tools`, which takes effect at user scope even in an untrusted workspace. A wildcard grant for an interpreter, such as `Bash(*)` or `Bash(python*)`, is refused outright.
2. **MCP servers.**
3. **`userConfig`:** a secret is marked `sensitive: true`.
4. **Cache isolation:** only `${CLAUDE_PLUGIN_ROOT}` and `${CLAUDE_PLUGIN_DATA}`. The one exception is documented user-wide configuration in `~/.claude/`.
5. **Data that leaves the machine, and telemetry:** only when the user opts in.
6. **Origin and trust in third parties:** an `archive` marketplace entry needs a `sha256` pin, which `scripts/validate-plugin-contracts.mjs` enforces.
7. **The main thread:** an `agent` in `settings.json`, and a `bin/` at the top.
