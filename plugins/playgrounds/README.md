# playgrounds

One-step access to Anthropic's first-party playground capability. A playground is an
interactive single-file HTML explorer: controls on one side, a live preview on the
other, and a generated prompt with a copy button, so what you adjust visually flows
back into the session as text. The `playground` plugin on `claude-plugins-official`
owns that capability; this plugin gets you to it and adds delivery guidance for
sessions without a local browser. It generates nothing itself.

| Skill | What it does |
|---|---|
| `/playgrounds:use` | Verify the upstream plugin is installed (by install record, not wording), invoke its skill with your brief, or emit the exact install commands; then guide delivery in cloud and remote sessions and supply field-tested prompt recipes |

## What the wrapper adds

- A declared cross-marketplace dependency, so installing this plugin offers the
  upstream plugin in the same step where dependency resolution runs, and names the
  exact command where it does not.
- Delivery guidance for sessions without a local browser, where the upstream flow's
  `open <file>.html` cannot work: publish as an Artifact, send the file, or report
  the path, each offered only when the session actually supports it.
- Field-tested prompt recipes (the plugin author's five published examples plus a
  repo-native SKILL.md-review recipe).
- Consumer cautions for the generated pages, commit-stamped, in
  [`skills/use/context/consumer-notes.md`](skills/use/context/consumer-notes.md).

## Boundary

Form selection for conversation content belongs to a visualization capability, and
throwaway variations of your own project's UI belong to a prototyping capability;
this plugin fires on requests for an interactive parameter explorer whose output
returns as a prompt. Generation and templates belong entirely to the upstream skill: wrapping it
rather than rebuilding it lets consumers inherit upstream fixes, and losing the dependency only
degrades this plugin to guidance. Upstream defects found here are recorded as consumer guidance in
the consumer notes, never filed upstream, and the design-sync commands stay unintegrated until an
operator adopts claude.ai/design or upstream documents them.

## Provenance

The wrapped capability is `playground@claude-plugins-official`
(<https://github.com/anthropics/claude-plugins-official>, Apache-2.0). Upstream facts
referenced by this plugin were read at commit
`ed404106fcd80ba98ecb7c851e531dcb626d13b7` (verified current 2026-09-01; recheck when
`playground@claude-plugins-official` publishes a commit that changes the playground skill). This
wrapper is MIT-licensed and copies no upstream content.

## Install

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install playgrounds@melodic-software
```

Installing this plugin declares a dependency on `playground@claude-plugins-official`;
where dependency resolution does not run, `/playgrounds:use` emits the install
commands itself. No hooks, no persistent state, and no network calls of its own.

## Configuration

One option, `medium` ("Preferred delivery medium"). Claude Code asks for it when you enable the
plugin and lists it in `/config`, where picking its value from a list needs Claude Code v2.1.271
or later. It takes the same values as the visualization plugin's `medium` option:

| Value | Delivery |
|---|---|
| `auto` (default) | A local browser opens the page; else the skill offers to publish it as a claude.ai Artifact; else it sends the file; else it reports the path |
| `terminal` or `file` | Never offers to publish. A playground is always an HTML file, so both values mean a local file: opened, sent, or its path reported |
| `artifact` or `hosted` | Offers the Artifact first when the session can publish, then falls back as `auto` does |

If you never publish to claude.ai Artifacts, set `file` and the skill stops offering.

<!-- BEGIN GENERATED: plugin options. Edit plugin.json, then run scripts/sync-plugin-options-docs.py -->

### Options reference

Generated from this plugin's `.claude-plugin/plugin.json`. For how Claude Code asks for
these and hands them to the plugin, see [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration).

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `medium` | string | `"auto"` | Where /playgrounds:use delivers the playground. auto (default): a local browser, else an Artifact offer, else a file send or the path; terminal or file: never offers to publish (a playground is an HTML file); artifact or hosted: offers the Artifact first, since it never publishes unasked. |

### How to set these

Set the options above for `playgrounds@<marketplace>`, replacing `<marketplace>` with the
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
