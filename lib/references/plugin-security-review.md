# Plugin security review

A plugin runs with its user's rights and updates itself. Every new plugin, and every version that adds a trust surface, therefore passes this security review. A surface that can't be justified is refused.

1. **Code execution (hooks, scripts, `allowed-tools`).** Check which programs start and whether a hook only advises or blocks. No `eval`, no download piped into a shell, no outbound network, no untrusted text unquoted in a shell, and a switch that turns a hook off. A skill's `allowed-tools` runs without a prompt, even in a workspace that the user never trusted, so each entry names only the command that its scripts need. A wildcard for an interpreter (`Bash`, `Bash(*)`, `Bash(python*)`) is refused outright; `harness-config:audit-permission-grants` finds it.
2. **MCP servers.** Check who runs the server, the transport, which data leaves the machine, how it authenticates, and why a local `stdio` server can't do it. A token is never hardcoded. A remote server of a third party needs a recorded decision that names the vendor, the data that leaves and the token's scope.
3. **`userConfig`.** A secret is marked `sensitive: true`; every other value is readable. Every option is documented.
4. **Cache isolation.** A plugin reads its own files in `${CLAUDE_PLUGIN_ROOT}`, keeps state in `${CLAUDE_PLUGIN_DATA}`, and touches the consumer's files only inside `${CLAUDE_PROJECT_DIR}`. No `../`, no constructed absolute path. In `~/.claude/` it reads only its own documented configuration, and writes only its own documented `~/.claude/<plugin>/` folder, for files that other plugins or the status line read by path. Another plugin may read those files as untrusted data.
5. **Data that leaves the machine, and telemetry.** Telemetry is off until the user opts in, never writes to a hook's output, and sends only the documented fields. Any other outbound call is named and justified.
6. **Origin and trust in third parties.** Check author, license and source. An `archive` marketplace entry needs a `sha256` pin, which `scripts/validate-plugin-contracts.mjs` enforces; without it, one address can deliver other content on every install.
7. **The main thread:** an `agent` in `settings.json`, and a `bin/` at the top.

A plugin that touches surface 2, 5, 6 or 7 gets a recorded accept or deny with its reason, as a row below.

## Accepted

A new trust surface re-opens every row. The [full reviews up to 2026-12-27](https://github.com/melodic-software/claude-code-plugins/blob/8b5c850ec4a/docs/plugin-acceptance-security-reviews.md) hold the evidence.

| Plugin | Date | Accepted because | Also re-opened by |
| --- | --- | --- | --- |
| `github` | 2026-07-21 | Uses the consumer's own `gh` login. Every write and browser action is confirmed one by one, and fetched text is data, never an instruction | |
| `plugin-quality` | 2026-07-24 | Its only write that leaves the machine is `gh issue create`, after the user confirms draft, repository and account | |
| `context-usage`, `rate-limits` | 2026-07-24, mods 2026-10-03 | Mods write the same files in the same folders; no zone or limit decides anything about security | |
| `x` | 2026-07-24 | Sends one rebuilt public address to two converters, without credentials | Pre-approval of Bash or PowerShell, the deferred `PreToolUse` hook, an MCP server |
| `wizard` | 2026-08-09 | A person approves the stages, the agent never runs the generated script, the library stops without a terminal, `open_url` takes `https` only, and the `.env` and `gh` writes are hardened | Weakening any of these five |
| `formal-verification` | 2026-11-15 | Two typed downloads with checksums; upstream code at a pinned commit | A lane or job that runs the model checker, new people who may open pull requests, a new download source |
| `songwriting` | 2026-12-15 | Sends only the query text to `api.datamuse.com` | Sending the optional key, a new host, changed terms of Datamuse |

## Named readers

- `docs/plugin-philosophy.md`, `README.md`
