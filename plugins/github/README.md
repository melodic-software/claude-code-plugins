# github

A Claude Code plugin for the **GitHub settings/admin plane**: audit, review, advise, and guided
setup/management for the authenticated user across organizations, repositories, and enterprises.
It covers consistency, drift, standards conformance, and cost control.

Everything is grounded at runtime: live state comes from the consumer's own `gh` CLI session, and
mechanics come from freshly fetched official GitHub documentation. The plugin ships **zero vendored
GitHub knowledge**: no endpoint tables, scope lists, or prices, so it cannot go stale against
GitHub's weekly-moving surface. Where a fetch fails or an area is out of the current credential's
reach, the skills say so honestly instead of guessing.

| Skill | Status | What it does |
|---|---|---|
| `/github:audit <area…> [--apply]` | shipped | Read-only findings over one, several, or all coverage areas: current-state review, drift vs declared conventions, standards conformance, cost signals. |
| `/github:advise <topic> [--apply]` | shipped | Forward-looking guidance and hand-holding ("how should I configure X", "walk me through Y"), plus proactive in-session suggestions. |
| `/github:setup` | shipped | Verify prerequisites (`gh` present and authenticated, config layers) and write consumer config. `check` and `apply`, user-invoked only. |

Areas are **arguments, not skills**. The coverage matrix (rulesets, billing, security model,
Actions policy, webhooks, packages, and the rest) lives in
[`reference/areas.md`](reference/areas.md), and every area routes through the same
[`reference/method-ladder.md`](reference/method-ladder.md). Primary-tier areas additionally carry
a dedicated method recipe under [`reference/recipes/`](reference/recipes/). Those recipes hold curated audit
checklists, drift procedures, and posture heuristics, still with zero vendored GitHub mechanics.

## Verb contract

This plugin follows the marketplace verb grammar: `audit` is a read-only findings report. A bare
invocation performs **zero mutations** (no write-capable `gh api` flags, no non-GET methods, no
GraphQL mutations). It additionally declares one new verb at this coupling site:

- **`advise`** is read-only advisory guidance. Distinct discovery intent from `audit`:
  design/forward-looking ("how should I…") where `audit` is current-state/backward-looking
  ("what is…", "what drifted…").

Mutation is only ever reachable behind the explicit `--apply` override argument, resolves through
the consumer's declared change routing (the `--apply` resolution flow in
[`reference/change-routing.md`](reference/change-routing.md)), and keeps the user in the loop for
every write.

## Prerequisites

- **`gh` CLI, authenticated by you.** The plugin uses your own `gh` session and never stores
  credentials. When a token scope or credential modality cannot reach an area, the skill names the
  gate and recommends the remediation for you to run yourself.

## Consumer configuration

Unconfigured consumers work read-only out of the box: change routing defaults to **propose-only**
(proposed changes are emitted as exact commands or diffs, never executed). Consumer config lives in
`.claude/github/` and layers user-global → team → personal override:

- [`reference/change-routing.md`](reference/change-routing.md). `routing.yaml`: how proposed
  changes leave the session (`propose` / `guided-apply` / `handoff`), with a team policy floor on
  write-posture keys that personal layers can tighten but never loosen.
- [`reference/conventions-file.md`](reference/conventions-file.md). `conventions.md`: the
  declared standards your audits compare against.

For settings surfaces that turn out to be UI-only (no CLI, no API), the skills may **offer**
opt-in browser automation over your own authenticated session. Never auto-fired, every action
individually confirmed, mechanics in
[`reference/browser-automation.md`](reference/browser-automation.md). One plugin setting,
`offer_browser_automation` (boolean, default `true`, prompted when you enable the plugin),
suppresses the offer when `false`. That is an advisory gate honored by the skills, not a runtime
kill-switch; the hard gate is the per-action user confirm. Guided manual steps with a deep link
remain the always-available fallback.

A second setting, `native_suggestions` (`off` or `on`, default `off`, or `on` before Claude Code
2.1.334), controls whether `/github:advise`
suggests `/install-github-app`, a Claude Code command only you can run. It is a plugin option only:
this plugin has no team yaml. A run called with `--unattended` never suggests it and, with
the value `on`, writes `Withheld suggestion (unattended): /install-github-app` instead; with `off` it
writes neither.

`/github:setup` writes both files interactively and recommends the one-line recursive personal
override gitignore (`.claude/**/*.local.*`); it never edits your `.gitignore`.

## Install

Add the marketplace and install `github` as the root README's
[Use this marketplace](https://github.com/melodic-software/claude-code-plugins/blob/main/README.md#use-this-marketplace) section shows.

## Configuration

<!-- BEGIN GENERATED: plugin options. Edit plugin.json, then run scripts/sync-plugin-options-docs.py -->

### Options reference

Generated from this plugin's `.claude-plugin/plugin.json`. For how Claude Code asks for
these and hands them to the plugin, see [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration).

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `offer_browser_automation` | boolean | `true` | When a settings surface is UI-only, offer opt-in browser automation (never auto-fired; every action individually confirmed). Set false to suppress the offer entirely. Advisory: honored by the skills' prose, layered under the per-action confirm. |
| `native_suggestions` | string | `"off"` | Whether skills suggest Claude Code commands only you can run, such as /install-github-app. off (default) hides them; on shows them in attended runs. |

### How to set these

Set the options above for `github@<marketplace>`, replacing `<marketplace>` with the
marketplace you installed this plugin from:

- **In a session or headless:** [`/plugin` in a session](https://code.claude.com/docs/en/plugins/cli-reference#plugin-in-a-session) or
  [`claude plugin configure`](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure). The configure command is the preferred
  headless route in this marketplace's plugin-reconfiguration convention (`docs/contracts/plugin-reconfiguration/README.md`), which records its limits.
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
