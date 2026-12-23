# writing

Write prose a scanning reader can actually use.

One skill, `/writing:be-concise`. It reshapes text so the bottom line comes
first, no more words than the meaning needs survive, the structure holds up
under scanning, and the tone stays factual.

## Install

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install writing@melodic-software
```

## Why this exists

Agents write a lot of prose that people have to read: tracker tickets and
comments, pull-request descriptions, changelogs, READMEs, status updates for
product owners and executives. Left alone they write walls of text, and the
reader skims, misses the ask, and stops trusting the channel.

Readers scan. They take in a fifth to under a third of the words on a page. In
the study this doctrine derives from, cutting a page to about half its words
raised measured usability by 58% on its own, and cutting, structuring and
de-hyping together raised it 124%. That is one 1997 study of 51 users and it
was never replicated, so the doctrine states it as such. What holds the rules
up is that six independent style authorities prescribe the same things.

## The two modes

| Invocation | What happens |
|---|---|
| `/writing:be-concise` | Sets a standing posture for the rest of the session |
| `/writing:be-concise <target>` | Reshapes that text and reports before and after word counts |

A target is whatever the agent can resolve with the tools it has: pasted text,
a file, a URL, a pull request, a tracker item.

## The floor

Completeness is not traded away. No decision, number, ask, error or warning is
ever dropped, a destination's own structural contract survives the rewrite, and
an already-posted record is never edited in place unless you say so. Where
brevity and completeness genuinely conflict, the bottom line goes first and the
full record stays below it or one link away.

## What it is not

- Terseness in flight on chat and code is `discipline:tighten-your-output`.
- Restructuring a dense message without shortening it is `adhd:clarify`.
- Documentation genre and language standards at authoring time are
  `docs-hygiene:write-for-humans`.
- AI-writing tells are `ai-slop:audit`. This plugin adds no punctuation rule and
  inherits whatever that plugin's config says.

## Configuration

A repository can commit `writing.yaml` in its convention home (default `docs/conventions`)
to set these keys, checked against
[`schemas/writing.schema.json`](schemas/writing.schema.json):

| Key | Values | Default | What it controls |
|---|---|---|---|
| `native_suggestions` | `off`, `on` | `off`, or `on` before Claude Code 2.1.334 | Whether `/writing:be-concise` ends a bare call with a line suggesting `/output-style`, a Claude Code command only you can run. Beats the `native_suggestions` option; a personal `writing.local.yaml` beats it; an invalid value is named and that layer dropped. A run called with `--unattended` never suggests one and, with the value `on`, writes `Withheld suggestion (unattended): /output-style` instead; with `off` it writes neither. |
| `verification`, `verification_skills.<skill>` | `off`, `light`, `standard`, `strict` | `light` | Whether `/writing:be-concise` runs its fresh-context semantic diff: `strict` runs it on every rewrite, `light` and `off` skip it and say the meaning was not independently checked. Read from the default branch only, through `lib/read-verification.sh`; a skill entry beats the plugin value ([verification level](../../docs/contracts/verification-level/README.md)). |

This `userConfig` option tunes the skill:

- **`native_suggestions`** (`off` or `on`, default `off`). Whether skills suggest Claude Code
  commands only you can run. A repository's `native_suggestions` in `writing.yaml` beats it.

## Sources

The rules are paraphrased with drift stamps from Nielsen Norman Group's
concise, scannable and objective research, GOV.UK content design, the US
federal plain-language guidelines, Google's and Microsoft's style guides, and
BLUF. No upstream article text is vendored. Nielsen Norman Group's terms permit
short quotes with credit and forbid reposting articles, so this plugin
summarizes and cites. Per-source records live in
`skills/be-concise/reference/sources.md`.

<!-- BEGIN GENERATED: plugin options. Edit plugin.json, then run scripts/sync-plugin-options-docs.py -->

### Options reference

Generated from this plugin's `.claude-plugin/plugin.json`. For how Claude Code asks for
these and hands them to the plugin, see [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration).

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `native_suggestions` | string | `"off"` | Whether skills suggest Claude Code commands only you can run, such as /output-style. off (default) hides them; on shows them in attended runs. A repository's native_suggestions in writing.yaml beats this option. |

### How to set these

Set the options above for `writing@<marketplace>`, replacing `<marketplace>` with the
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
