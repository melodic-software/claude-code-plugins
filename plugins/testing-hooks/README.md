# testing-hooks

The [`testing`](https://github.com/melodic-software/claude-code-plugins/blob/main/plugins/testing/README.md) plugin's edit guard as its own plugin. It is hooks only: no
skills, so it can stay on in every session while the testing skills are enabled only when needed.
Neither plugin depends on the other; enable either, or both.

## Contents

- [What it does](#what-it-does)
- [Install](#install)
- [Requirements](#requirements)
- [Configuration](#configuration)

## What it does

| Hook | Event | Does |
|---|---|---|
| `test-weaken` | PreToolUse, Write and Edit on a test file | Names the test blocks and assertions the edit removes, an expected value it changes, or a skip it adds, as context for Claude. With `test-weaken-block: error` in the testing config, it denies an added skip or a removed test block unless the new text adds a `test-change: <reason>` comment. It never asks. |

The hook is off until you turn on `test_guards_enabled`. Its rows match the test file names the
shipped adapters claim; `/testing:setup check` lists any consumer glob the rows skip. It reads
the same testing config as `/testing:audit` (`docs/conventions/testing.yaml` and its cascade, see
the [testing README](https://github.com/melodic-software/claude-code-plugins/blob/main/plugins/testing/README.md#configuration)), and finds the changes with a copy of the
`/testing:audit` scanner. The scanner, its adapters and the config resolver are copies of the
`testing` plugin's files (`scripts/shared-copies.txt`); `skills/audit/` here holds only those
copies, with no `SKILL.md`.

In a session that loads a mod, don't rely on this plugin's `PreToolUse` hook alone.

- **Pointer**: when a mod is installed beside this plugin, read
  [where settings hooks run in the order](https://code.claude.com/docs/en/plugins/mods/events#where-settings-hooks-run-in-the-order)
  and
  [precedence among rules, hooks, and mods](https://code.claude.com/docs/en/permissions#precedence-among-rules-hooks-and-mods)
  live for how a mod can skip or override these hooks.

## Install

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install testing-hooks@melodic-software
```

The `testing` plugin no longer ships this hook. If you turned on `test_guards_enabled` for
`testing@melodic-software`, set it for `testing-hooks@melodic-software` instead; the old setting
does nothing.

## Requirements

- **Node.js** on `PATH`. The hook row launches through `node hooks/exec-bash.mjs`, which finds
  Bash. A missing `node` is a hook launch error, not a skip notice.
- **jq** on `PATH`. Without it, the hook skips its work.

## Configuration

<!-- BEGIN GENERATED: plugin options. Edit plugin.json, then run scripts/sync-plugin-options-docs.py -->

### Options reference

Generated from this plugin's `.claude-plugin/plugin.json`. For how Claude Code asks for
these and hands them to the plugin, see [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration).

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `test_guards_enabled` | boolean | `false` | Adds an advisory note when an edit removes tests or assertions, adds a skip or changes an expected value, and, only with rules test-weaken-block: error, denies an added skip or removed test block that adds no test-change: marker; it never asks, and is off by default. |
| `stdin_read_timeout` | number, *min 1* | `2` | Idle bound on reading the hook payload from stdin: how long the pipe may go silent before the hook gives up and fails open |

### How to set these

Set the options above for `testing-hooks@<marketplace>`, replacing `<marketplace>` with the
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
