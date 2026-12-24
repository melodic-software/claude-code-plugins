# Plugin names and option text

Owner doc for how this marketplace's plugins appear in Claude Code's UI: the plugin name shown in
`/plugin`, and each `userConfig` option's key, `title`, `description`, and `type`. One home per the
convention registry ([`docs/plugin-philosophy.md`](../../plugin-philosophy.md) "Convention
registry"). Whether a value belongs in `userConfig` at all, and its `default`, `required`, and
`sensitive` fields, stay with [`docs/plugin-philosophy.md`](../../plugin-philosophy.md)
"Configuration and state".

## Where the text appears

**Record.** Claim: `title` is "Label shown in the configuration dialog" and `description` is "Help
text shown beneath the field"; every option except `sensitive` options and `multiple` lists also
appears as a row in `/config`; `options` turns a `string` field into a picker in `/config` and needs
v2.1.271 or later; the docs' examples use sentence-case titles ("API token", "Bot token") and
snake_case keys; `displayName` is "Name shown in UI in place of `name`". Basis:
<https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration> and
<https://code.claude.com/docs/en/plugins/manifest-reference#displayname>. As of: 2026-12-05.
Recheck: that section adds a casing or length rule, changes which options reach `/config`, or
changes the `options` version floor.

**Record.** Claim: in Claude Code 2.1.287 the `/config` row reads `<title> · <name>`, using the
plugin's kebab `name` and never `displayName`; a `boolean` row toggles in place and never shows its
description; any other type opens a dialog whose subtitle is the full description; rows keep the
manifest's key order. Basis: the 2.1.287 native binary's embedded settings code, read 2026-10-02.
As of: 2026-10-02. Recheck: a Claude Code release changes the `/config` plugin rows.

**Record.** Claim: none of the 40 Anthropic-authored plugins in `claude-plugins-official` sets
`displayName`; the 14 entries that do are third-party vendor brands ("New Relic", "HubSpot Sales").
The one Anthropic plugin with options (`code-modernization`) uses sentence-case titles, noun-phrase
titles for booleans ("X-ray reads", "Usage counts"), and `options` pickers. Basis: the
`claude-plugins-official` marketplace manifest and plugin manifests, read 2026-10-02. As of:
2026-10-02. Recheck: Anthropic's own plugins start setting `displayName`.

**Record.** Claim: in Claude Code v2.1.337 the `/config` label column is about 32 columns wide
including the `· <plugin>` suffix, and a longer label is cut off. Basis: live capture of `/config`,
2026-12-05. As of: 2026-12-05. Recheck: a Claude Code release changes the `/config` layout.

The official docs set no casing, length, or wording rule, so every rule below is this repository's
house rule, chosen to match what Anthropic's own plugins and examples do and the label guidance
under [Label style sources](#label-style-sources).

## Label style sources

Read 2026-12-05. None of these pages gives a character limit for a label.

- Microsoft Writing Style Guide: sentence-style capitalization; capitalize the first word of a UI
  label and proper nouns, lowercase everything else
  (<https://learn.microsoft.com/en-us/style-guide/capitalization>).
- Windows app design: label a toggle switch with one or two words, preferably nouns, describing what
  it controls (<https://learn.microsoft.com/en-us/windows/apps/develop/ui/controls/toggles#is-this-the-right-control>);
  give each setting a header and an optional description
  (<https://learn.microsoft.com/en-us/windows/apps/design/app-settings/guidelines-for-app-settings#settingscard>);
  never assume users know an abbreviation, and end no label with a period
  (<https://learn.microsoft.com/en-us/windows/apps/design/style/writing-style#abbreviations>,
  <https://learn.microsoft.com/en-us/windows/apps/design/style/writing-style#periods>).
- Android settings design: brief, meaningful labels; no generic verbs (Set, Change, Manage) and no
  jargon the audience would not know; familiar acronyms when nothing better exists; supporting text
  only when the label is not enough, with longer explanations elsewhere
  (<https://developer.android.com/design/ui/mobile/guides/patterns/settings#writing-settings>).

## Plugin names

- No plugin sets `displayName`, in `plugin.json` or in its marketplace entry. Every surface then
  shows the same kebab-case `name` that `/config`, slash commands, and namespacing already use.

## Option keys

- snake_case, as the official examples are.
- Never rename a shipped key: stored values are keyed by it, so a rename silently drops every
  user's setting. Fix the `title` instead.

## Titles

- **Sentence case.** Capitalize the first word, including a leading tool or hook name
  ("Bash-format hook", "Lane-stop gate"), and nothing else except proper nouns and acronyms
  (API, CI, ID, PR, URL, USD, GitHub). Never all caps.
- **No plugin name.** The row already ends `· <plugin>`. A sub-feature word stays only when the
  title is ambiguous inside the plugin without it, written as plain leading words with no colon
  ("Babysit merge method", not "Babysit: merge method").
- **Booleans are noun phrases** naming what is on or off ("Bash-format hook", "Usage counts").
  No "enable", "enabled", "toggle", "kill switch", or "master". The description is hidden in
  `/config`, so the phrase alone must say what turns on.
- **Units in parentheses** at the end: "(seconds)", "(days)", "(bytes)", "(percent)", "(USD)".
- **28 characters or fewer.** Our own limit, since no source above gives a number: it leaves room
  for a short `· <plugin>` suffix in the `/config` label column recorded under
  [Where the text appears](#where-the-text-appears). Recheck it when that record's recheck fires.
  A few words; detail belongs in the description. Titles already longer when the limit landed are
  listed in `scripts/plugin-option-title-baseline.txt`, which only shrinks.
- **One key, one title.** Every key two or more plugins declare needs an entry in
  [`shared-options.json`](../../../schemas/plugin-option-naming/shared-options.json), and each plugin takes that entry's title, plus its
  description when the entry has one (an entry leaves it out where each plugin describes its own
  behavior). The gate fails a key two plugins declare with no entry, so an option that is not the
  same option needs its own key, and it fails an entry fewer than two plugins declare. Edit that file, never a copy, then run
  `node scripts/sync-shared-plugin-options.mjs` (it also writes branding into
  `BRANDING_USER_CONFIG_OPTION` in `lib/view-registry.mjs`), `scripts/sync-shared-copies.sh`, and
  `python3 scripts/sync-plugin-options-docs.py`. A shared title gets no baseline row, so it must fit
  the limit. Keys one plugin declares follow these patterns:

| Key | Title |
|---|---|
| `<hook>_enabled` for a hook named differently from its plugin | `<Hook-name> hook` |
| `<plugin>_enabled` for an edit hook named after its plugin | What it does on edit: Format on edit, Format and lint on edit, Lint on edit, Spell-check on edit, Normalize line endings on edit |
| `<guard>_enabled` for a guardrails guard | `<Guard-name> guard`, without a leading `Block-` |
| `*_lint_gitignored` | Act on files git ignores |

## Descriptions

- **300 characters or fewer.** The dialog prints the whole description as its subtitle. When an
  option needs more, the first 300 characters say what it controls and what the default does, and
  the rest moves to the plugin README's `### Option details` subsection, placed just before the
  generated options block. Nothing is dropped.
- First sentence says what the option controls. A picker's description names what each value
  does, leading with the value ("auto follows …; off never …").
- Plain text: the dialog renders no markdown, so no backticks, asterisks, or links. No em dash.

## Types

- A value that is a number is `type: number`, with `min` and `max` where bounds exist.
- A `string` that accepts a fixed set of values declares that set in `options` (each 1 to 64
  characters, `default` one of them). A set that includes "unset" names it as a value (`auto`,
  `off`), since an empty string cannot be an option.
- A path is `directory` or `file`. Claude Code does not check the path exists; the plugin does.

## Order

Keys appear in `/config` in manifest order. Put a plugin-wide on/off option first, then group
options by the feature they configure.

## Gate

`scripts/validate-plugin-contracts.mjs` fails a `displayName`; a title over 28 characters with no
matching baseline row; a baseline row whose title now fits, changed, or whose key is gone; a
baseline row the base branch's copy lacks (skipped, with one line saying so, when no base copy is
readable); a missing or malformed `shared-options.json`, an entry title over 28 characters, an
entry fewer than two plugins declare, a key two plugins declare with no entry, and a copy that
differs from its entry. It warns on a title that is not sentence case, opens with the plugin name, uses a banned boolean word, or differs from another
plugin's title for the same key, and on a description over 300 characters or containing markdown
or an em dash. Sentence case is judged word by word: a title must start with a capital or digit,
no word may be six or more capital letters, and a later word may be capitalized only when it is an
acronym, carries an inner capital (GitHub), or is on the gate's short proper-noun list.
