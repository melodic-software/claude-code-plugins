# context7

A Claude Code plugin for looking up **current library documentation, API
references, and code examples** via [Context7](https://context7.com), so
answers about libraries, frameworks, SDKs, and cloud services come from live
docs instead of stale training data.

Run a lookup with `/context7:lookup` (or let Claude invoke it automatically when
a question names a library); verify the environment read-only with the bundled checker;
configure it with `/context7:setup`:

```text
/context7:lookup react "useEffect cleanup"
/context7:setup
/context7:lookup update
```

## Skills

- **`/context7:lookup <library> <query>`** (default). The two-step Context7
  workflow: resolve the library name to a `/org/project` ID, then query its
  docs. Works through the `ctx7` CLI, or through the Context7 MCP server when
  the consuming project has one configured (same backend). Also exposes a
  maintainer **`update`** action (`/context7:lookup update`) that checks the installed `ctx7` CLI against the
  latest npm release (`--fix` upgrades it) and diffs Upstash's upstream
  reference skills against the plugin's bundled `vendor/` baselines, reporting
  anything new for manual review. It never auto-rewrites the skill.
- **Bundled checker**. `node "<plugin root>/lib/prerequisites.mjs" check "<plugin root>"` is the read-only check of the `ctx7` CLI and
  `CONTEXT7_API_KEY` auth, and tells the agent to look for the Context7 MCP server in its tool
  list. Claude can run it on its own. It never installs; `/context7:setup apply install-cli` does.
- **`/context7:setup`**. Idempotent verification and configuration. `check`
  (default) reports the `ctx7` CLI, `CONTEXT7_API_KEY` auth, and Context7 MCP
  server state read-only; `apply` resolves what it found (auth and MCP guidance);
  `apply install-cli` installs/upgrades the `ctx7` CLI. Also covers the Windows
  Git Bash `MSYS_NO_PATHCONV=1` gotcha. Safe to rerun.

## Requirements

- **`ctx7` CLI** (`npm install -g ctx7@latest`) for the CLI path, or a
  Context7 MCP server configured in the consuming project for the MCP path.
  Either alone is enough; the skill picks whichever is available. With neither, it runs
  `npx ctx7@latest` for each command.
- **`CONTEXT7_API_KEY`** (optional). Anonymous usage works at low rates; an
  API key raises limits. Set it as an environment variable; never commit it.

## Install

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install context7@melodic-software
```

## Configuration

The plugin has one `userConfig` option, `cli_update_hint` (options reference
below), and ships **no MCP server**. Its network use is listed under
[Data egress note](#data-egress-note). Two optional consumer-side settings:

- `CONTEXT7_API_KEY` environment variable. Higher rate limits for both CLI
  and MCP paths.
- A `context7` entry in your own MCP configuration if you want the MCP path.
  The skill documents the exact snippet and degrades cleanly to the CLI when
  it is absent.

## Data egress note

Lookup queries (your library question text) are sent to the Context7 backend
(`context7.com` / `mcp.context7.com`). Don't put secrets in queries. The
`ctx7` CLI also sends anonymous usage telemetry by default. Set
`CTX7_TELEMETRY_DISABLED=1` to opt out. `/context7:lookup` reads the
npm registry for the latest `ctx7` version at most once a day; `/context7:setup` and the `update` action read it
on each run. The `update` action additionally fetches two public files from
`raw.githubusercontent.com` (Upstash's reference skills). Read-only, nothing uploaded.

<!-- BEGIN GENERATED: plugin options. Edit plugin.json, then run scripts/sync-plugin-options-docs.py -->

### Options reference

Generated from this plugin's `.claude-plugin/plugin.json`. For how Claude Code asks for
these and hands them to the plugin, see [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration).

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `cli_update_hint` | string | *(none)* | Optional text shown when the daily check finds this plugin's CLI behind its latest release, such as how your machines update it. Empty shows only the version line. |

### How to set these

Set the options above for `context7@<marketplace>`, replacing `<marketplace>` with the
marketplace you installed this plugin from:

- **In a session or headless:** [`/plugin` in a session](https://code.claude.com/docs/en/plugins/cli-reference#plugin-in-a-session) or
  [`claude plugin configure`](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure). The configure command is the preferred
  headless route in the [plugin-reconfiguration convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/plugin-reconfiguration/README.md), which records its limits.
- **By hand:** under [`pluginConfigs`](https://code.claude.com/docs/en/settings-reference#pluginconfigs) in your **user** settings.

Do **not** uninstall the plugin to reconfigure it: see [What an uninstall deletes and keeps](https://code.claude.com/docs/en/plugins/cli-reference#what-an-uninstall-deletes-and-keeps).
For a Claude Code release without `plugin configure`, see [Plugin install](https://code.claude.com/docs/en/plugins/cli-reference#plugin-install).

### Upstream documentation

- [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration)
- [Plugin configure](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure)
- [Plugin install options](https://code.claude.com/docs/en/plugins/cli-reference#plugin-install)
- [Plugins and skills settings](https://code.claude.com/docs/en/settings-reference#plugins-and-skills)
- [Settings files and who they affect](https://code.claude.com/docs/en/settings#settings-files-and-who-they-affect)
- [Manage installed plugins](https://code.claude.com/docs/en/plugins/install#manage-installed-plugins)

<!-- END GENERATED: plugin options -->

## License

MIT (SPDX-License-Identifier: MIT).
