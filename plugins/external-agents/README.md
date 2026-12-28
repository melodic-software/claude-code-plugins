# external-agents

A Claude Code plugin that hands tasks and reviews to other vendors' official coding-agent CLIs
through their documented headless surfaces. Codex is the first CLI. Each CLI gets one skill; one
shared runner is the only code that calls a CLI.

It replaces OpenAI's `codex@openai-codex` plugin
([openai/codex-plugin-cc](https://github.com/openai/codex-plugin-cc), read as the upstream source;
none of its text or code is copied).

## Surface

- **`external-agents`**, on the Bash `PATH` while the plugin is enabled: `run`, `review`, `status`,
  `result`, `cancel`, `update`, `models` and `usage`. `review:council` calls
  `external-agents review <product>` and `/multi-agent:route` calls `external-agents models <product>`
  and, through its `delegate` script, `external-agents run <product>`; nothing outside this plugin
  reads its install path, its scripts or its cache files.
- **`/external-agents:codex`**: hands a task, an investigation or a review to Codex
  as a background job, and reads back, resumes or cancels its jobs.
- **`/external-agents:antigravity`**: the same for Google's Antigravity CLI (`agy`). Both CLIs
  default to sandboxed workspace writes for tasks and read-only for investigations. Reviews always
  run read-only. Use `--mode read-only` to narrow one task.
- **Extra writable directories** can be added to a write run with a repeatable
  `--add-dir <absolute dir>`. For agy, [leaving the terminal sandbox](#antigravity-auto-mode)
  requires a separate operator grant.
- No hooks, no agents and no `commands/` folder: nothing runs until you or a council run asks.

claude.ai organization plugin sync skips this plugin, because it ships a top-level `bin/`
([org sync](https://claude.com/docs/plugins/org-sync)). It needs a local CLI, so it cannot run there
anyway.

## The models command

`external-agents models <product>` prints one JSON document about the installed CLI and starts no
model turn. It is a public interface: other plugins read it, never this plugin's cache files, and
any change a consumer could notice bumps `schema`.

| Field | Meaning |
|---|---|
| `schema` | Output version, `1` today. |
| `product` | The product asked about. |
| `status` | `ok`; else `unavailable` (exit 4, for example the CLI is missing), `refused` (exit 2, for example an unknown product) or `failed` (exit 1), with a `reason` and no other field. |
| `cli` | `name` and `version` of the installed binary. |
| `unset_model` | What runs when no model is passed: `cli-default` means the CLI's own default. |
| `models` | Each model as the CLI lists it: `id` (the value `--model` takes), `name` when the CLI gives one, optional `context_window` when the CLI reports it, and, when the CLI reports them per model, `efforts` and `default_effort`. |
| `models_source` | The command the list came from. |
| `efforts`, `efforts_source` | The effort levels the CLI's help lists for its effort flag, and that help command; absent when the CLI reports effort per model instead. A help whose effort line lists no choices this plugin can read makes the result `failed`, never `ok` without levels. |
| `tools` | List of tool names the harness offers (from the provider record when the CLI does not list them itself). |
| `read_only_tools` | The subset of `tools` that still works under `--mode read-only` (an `investigate` run or a review), from the provider record; equal to `tools` when the record names no such list. |
| `image` | Boolean: whether the harness can generate images headless. |
| `breaker` | `{ open, reason, reset_at }` read from the product's breaker file (`open: false` and `null` fields when closed or absent). |
| `docs_index` | The vendor's docs index, for facts no command reports. |

The plugin ships no model names: every value comes from the installed CLI. The output of each
command is cached per CLI version beside the help `update` captures, so a second call asks the CLI
only for its version.

- **agy**: `agy models` gives the models; agy's `--help` gives the `--effort` levels. agy's model
  ids can carry an effort word of their own (`<model>-high`); both are reported as agy prints them.
  Delegated agy runs keep `--disable-slash-commands` (so `/swarm` and `/teamwork` stay unoffered)
  while agy's print-mode subagent tools remain available.
- **Codex**: `codex debug models` gives the catalog, each model with its own effort levels,
  default and optional `context_window`. It is a debugging subcommand the Codex docs do not
  describe, so a Codex release can change it; `external-agents update codex` runs it every time and
  reports `check: cli facts` when it fails. Models the catalog marks hidden are left out.

## The usage command

`external-agents usage <product>` prints one JSON object reporting current plan usage remaining,
running one call outside delegated runs and never printing account ids, emails or plan names. Exit
`0` when `status` is `ok`, `4` when `unavailable` (missing CLI, timeout, exit code 2 or unparsable
output), and `2` for a refusal: an unknown product or a CLI executable the runner refuses, such as
one [inside the workspace](#configuration). Both refusals still print the JSON object, with
`status` `unavailable` and the cause in `reason`.

| Field | Meaning |
|---|---|
| `status` | `ok` or `unavailable`. |
| `remaining` | Remaining plan quota as a fraction from `0` to `1` (absent when `unavailable`). |
| `window` | Window label for `remaining` (for example `5h`, `Five Hour` or `Weekly`), when reported. |
| `resets_at` | ISO-8601 reset timestamp for `remaining`, when reported. |
| `windows` | All parsed window entries (`group`, `window`, `remaining`, optional `resets_at`) when the CLI reports multiple windows. |
| `source` | The command and method the reading came from. |
| `reason` | Present when `status` is `unavailable`. |

- **Codex**: queries `codex app-server` over stdio (`account/rateLimits/read`), reads
  `result.rateLimits.primary` and `secondary`, and reports the one with less left (`usedPercent`
  as a remaining fraction, `resetsAt` epoch seconds as ISO-8601). With both present, `windows`
  lists each with `group` `primary` or `secondary`.
- **agy**: runs `agy --output-format json -p=/usage` directly without `--disable-slash-commands`,
  parses the tab-delimited lines in `response`, reports the lowest remaining fraction with its
  window and reset, and keeps every parsed line in `windows`.

## Requirements

- `node`.
- Each CLI you want to reach, installed and logged in. The plugin never installs one.

## Configuration

`<home>/external-agents.yaml` (team, tracked) and `<home>/external-agents.local.yaml` (personal,
gitignored), `<home>` being the repository's convention home, by default `docs/conventions`. Keys
are in [`schemas/external-agents.schema.json`](schemas/external-agents.schema.json); layers and
precedence are in the
[config-cascade contract](https://github.com/melodic-software/claude-code-plugins/blob/main/lib/references/config-cascade.md). An unset model, effort or
profile leaves the CLI's own configuration in charge.

The runner ignores `binary_path` in both `external-agents.yaml` and `external-agents.local.yaml`,
even if the file is untracked or gitignored. A sandboxed task can write either file, and the
next command starts the executable on the host before the CLI can sandbox anything.
To choose an executable, set `antigravity_binary_path` or `codex_binary_path` to the absolute
path of a trusted `agy` or `codex` installation in the operator options below. Keep these
options in **user or managed settings outside the workspace**, in a regular, untracked file
without symbolic or hard links. With no accepted override, the runner searches the provider's
installation locations and `PATH`.

The task and investigate modes can also be set once per machine, for every repository, through the
plugin options below, for example in `pluginConfigs` in your user `settings.json`:

```json
{
  "pluginConfigs": {
    "external-agents@melodic-software": {
      "options": { "antigravity_uses_task_mode": "read-only" }
    }
  }
}
```

The command reads user and managed settings directly. Bash receives no
`CLAUDE_PLUGIN_OPTION_*` variables. Managed settings override user settings. Team and personal
YAML override these **modes**. Only a plugin cache install locates your user settings file.
A `--plugin-dir` copy reads managed settings only. The options picker requires
Claude Code v2.1.271 or later. An earlier release cannot load the plugin.

For both CLIs, the runner refuses writes if the workspace or any `--add-dir`
path overlaps the operator's Claude Code configuration directory or a managed
settings directory. This includes parent directories, subdirectories and
symbolic links to them, even before a grant exists.

Every command that starts a CLI (`run`, `review`, `models`, `update` and `usage`) refuses with
exit `2` when the executable it found, or a link to it, is inside the workspace, such as
`node_modules/.bin/codex` on `PATH`. The workspace is the current directory up to the Git root, or
the current directory alone outside Git. Install the CLI elsewhere, or run from another directory.

### Uncommitted agent configuration

`run` and `review` also refuse with exit `2` when the workspace has uncommitted agent configuration:
untracked, ignored or modified files in `.agents/` (agy) or `.codex/` (Codex), or in the files
their links lead to. The CLI can load hooks and MCP servers from there. The refusal names the first
such file and its state:

| State | What to do |
|---|---|
| untracked | Commit it, stash it with `git stash push -u` (plain `git stash` leaves it in place), or remove it. |
| ignored | Stage it with `git add -f` and commit it, or remove it. `git stash push -u` leaves it in place. |
| modified | Commit, stash or restore it. |

A link may lead to another Git checkout. The linked file or folder must then be committed there;
unrelated files in that checkout are not checked. A checkout inside the workspace must also be
committed in the workspace repository, as a submodule is. When Git cannot confirm that the files
are committed, such as outside a Git repository, the run is refused and the message gives the cause.

### Invalid settings

If the runner cannot list `managed-settings.d` or read and parse operator settings, it refuses
write runs for both CLIs with exit `2` before launch. An invalid mode such as
`"antigravity_uses_task_mode": "yes"` blocks writes for that use even if repository YAML
requests `write`.

Malformed team or personal YAML also blocks writes for both CLIs with exit `2` before launch.
An invalid mode in either file, such as `mode: readonly`, blocks writes only for the affected
CLI and use. Fix the configuration or use `--mode read-only` to continue without writes.

### Antigravity auto mode

To permit `--unsandboxed auto` on write runs, set `"antigravity_unsandboxed_enabled": true` in
the plugin's `options` above in untracked user or managed settings outside the workspace. This
applies across repositories. Neither team YAML nor a gitignored `.local.yaml` can grant or
revoke it. The same regular-file and no-links rules apply as for executable paths.

Even with permission, each run or resume uses the terminal sandbox unless you pass the flag.
Auto mode can allow commands to reach host files and the network beyond the listed directories.
Without permission or on a read-only run, the runner refuses the flag with exit `2` before
starting agy.

## Job files

Job files, logs, the breaker state and the CLI-facts cache (`cli-facts/<product>/<version>/`, the
CLI's own help captured by `update`) live in the plugin's data directory. An installed copy works
the directory out from its own install path, using the directory name the
[plugin reference](https://code.claude.com/docs/en/plugins-reference#environment-variables)
documents, because a command run through the Bash tool can carry another plugin's
`CLAUDE_PLUGIN_DATA`. A copy that is not installed, such as a checkout, needs `CLAUDE_PLUGIN_DATA`
set to a directory whose name starts with `external-agents-`; any other value is not used.

## Install

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install external-agents@melodic-software
```

<!-- BEGIN GENERATED: plugin options. Edit plugin.json, then run scripts/sync-plugin-options-docs.py -->

### Options reference

Generated from this plugin's `.claude-plugin/plugin.json`. For how Claude Code asks for
these and hands them to the plugin, see [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration).

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `antigravity_binary_path` | string | *(none)* | Absolute path to agy. Only untracked user or managed settings outside the workspace can select the executable. Leave unset for automatic discovery. |
| `antigravity_uses_task_mode` | string | `"write"` | Default and ceiling for agy tasks in every repository. Tasks default to write with the terminal sandbox. Choose read-only to prevent edits. Team and personal repository files override this mode. |
| `antigravity_uses_investigate_mode` | string | `"read-only"` | Default and ceiling for agy investigations in every repository. Investigations default to read-only. Choose write to allow edits with the terminal sandbox. Team and personal repository files override this mode. |
| `antigravity_unsandboxed_enabled` | boolean | `false` | Permit --unsandboxed auto on agy write runs in any repository. Commands may reach host files and the network outside the sandbox. Off by default. Only untracked user or managed settings outside the workspace can grant this permission. |
| `codex_binary_path` | string | *(none)* | Absolute path to codex. Only untracked user or managed settings outside the workspace can select the executable. Leave unset for automatic discovery. |
| `codex_uses_task_mode` | string | `"write"` | Default and ceiling for Codex task runs on this machine, in every repository. write (default) or read-only. A repository's team or personal external-agents.yaml overrides it. |
| `codex_uses_investigate_mode` | string | `"read-only"` | Default and ceiling for Codex investigate runs on this machine, in every repository. read-only (default) or write. A repository's team or personal external-agents.yaml overrides it. |

### How to set these

Set the options above for `external-agents@<marketplace>`, replacing `<marketplace>` with the
marketplace you installed this plugin from:

- **In a session or headless:** [`/plugin` in a session](https://code.claude.com/docs/en/plugins/cli-reference#plugin-in-a-session) or
  [`claude plugin configure`](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure). The configure command is the preferred
  headless route in the [plugin-reconfiguration convention](https://github.com/melodic-software/claude-code-plugins/blob/main/lib/references/plugin-reconfiguration.md), which records its limits.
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
