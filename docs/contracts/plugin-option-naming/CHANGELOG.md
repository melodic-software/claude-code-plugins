# Changelog for the plugin-option-naming convention

Notable changes to the plugin name and option text contract (SemVer). Changing a casing rule, the
description budget, or whether a violation warns or fails is a major bump. Adding a shape the gate
warns on is a minor bump. Docs-only clarification is a patch.

## [2.0.0] - 2026-12-05

- Titles: the "about 40 characters" guideline becomes a 28-character limit the validator fails,
  with a shrink-only baseline of titles already over it.
- Shared options: titles (and shared descriptions) of keys several plugins declare come from
  `shared-options.json`, written by `scripts/sync-shared-plugin-options.mjs` into each manifest and
  into `BRANDING_USER_CONFIG_OPTION`; the validator fails a copy that differs, a key two plugins
  declare with no entry, and a shared title over 28 characters (shared titles are never
  baselined). The branding and stdin timeout titles become "Page branding (JSON)" and "Stdin read
  timeout (seconds)".
- Upstream label style sources (Microsoft, Android) and the `/config` column observation are cited.

## [1.0.0] - 2026-10-02

Initial contract: no `displayName`; snake_case keys never renamed; sentence-case titles without
the plugin name; noun-phrase boolean titles; units in parentheses; one title per shared key;
descriptions of 300 characters or fewer in plain text; `number` for numbers and `options` for fixed
string sets; the validator gate.
