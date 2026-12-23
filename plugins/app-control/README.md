# app-control

Runs the project's real app and shows what it did. `/app-control:drive` launches and operates the
app, observes it, and records evidence. It never judges: the report holds actions, observations and
artifact paths, and the caller (`/verification:confirm`, a CI verdict job or a person) decides what
they mean.

## Install

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install app-control@melodic-software
```

## Skills

| Skill | What it does |
|---|---|
| `/app-control:drive` | Bare drive performs a feature's steps; `ready` reports what is reachable; `capture --kind <kind>` records one artifact; `cleanup` stops what the run started and checks the evidence survives; `--attach` reaches a process already running that the person named, in an interactive session only; `--unattended` asks nothing |
| `/app-control:map` | Bare map proposes what it would write; `create` discovers the repository, asks only what discovery left open, writes the control skill (hub, feature folders, config, driver CLI and an instruction-file pointer) and proves it once through drive; `check` reports contract breaks, and any hub or feature file over the contract's size budget, and edits nothing; `refresh` brings a control skill back in line with the app (or converts a testing feature map) through one upkeep pull request (or, started on a ticket branch, a commit on that branch for the ticket's pull request, which also maps each feature the ticket adds), keeping product regressions out of it; with `create`, `--unattended` is a dry run that writes nothing and lists every open question with a recommendation |

Map's refresh reads app source through the `app-control:source-reader` agent, whose tool list holds
Read, Grep and Glob only.

Both skills are model-invoked, so other skills, scheduled runs and CI jobs call drive instead of the
project's own control skill, and map is the only writer of that control skill.

## How it finds the app's control skill

Drive looks for a project skill named `control-<app>`, then a plugin skill named
`<plugin>:control-<app>`, and reads either from disk without invoking it. With none, it uses the
bundled `run` skill when that skill resolves, else a project-type recipe. Its report says which.
[`reference/control-skill.md`](reference/control-skill.md) and
[`reference/control-skill-driver.md`](reference/control-skill-driver.md) define the shape of a
control skill, [`reference/evidence.md`](skills/drive/reference/evidence.md) the run directory and
report, [`reference/pid-binding.md`](skills/drive/reference/pid-binding.md) how a capture binds to
the launched process, and [`reference/project-types.md`](skills/drive/reference/project-types.md) the fallbacks.

Nothing is required up front. `python3` is optional: without it, drive's bundled scripts (an
integrated app's pin check, the affected-features list and the capture script) cannot run. `node`
is optional and runs only the prerequisites checker. The other tools drive runs come from
the project's control skill.

## Configuration

One `userConfig` option: **`native_suggestions`** (`off` or `on`, default `off`, or `on` before
Claude Code 2.1.334). Whether `map`
suggests `/run-skill-generator`, a Claude Code command only you can run. A run called with
`--unattended` never suggests it and, with the value `on`, writes
`Withheld suggestion (unattended): /run-skill-generator` instead; with `off` it writes neither. The plugin reads no team `app-control.yaml`, so the option is the only layer.

<!-- BEGIN GENERATED: plugin options. Edit plugin.json, then run scripts/sync-plugin-options-docs.py -->

### Options reference

Generated from this plugin's `.claude-plugin/plugin.json`. For how Claude Code asks for
these and hands them to the plugin, see [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration).

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `native_suggestions` | string | `"off"` | Whether skills suggest Claude Code commands only you can run, such as /run-skill-generator. off (default) hides them; on shows them in attended runs. |

### How to set these

Set the options above for `app-control@<marketplace>`, replacing `<marketplace>` with the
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

## Attribution

`/app-control:map create` reauthors the create-and-prove flow of pstack's
`create-verification-skill` from [cursor/plugins](https://github.com/cursor/plugins) (MIT); the
record is [`docs/upstream/cursor-pstack.md`](../../docs/upstream/cursor-pstack.md).
