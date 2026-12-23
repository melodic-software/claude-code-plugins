---
description: "Check (default, read-only) or apply docs/conventions/docs-hygiene.yaml (confirmed), the plugin's repository settings. Installs nothing; re-runnable."
argument-hint: "[check|apply] [<key>=<value> ...]"
user-invocable: true
disable-model-invocation: true
shell: bash
---

# Setup

## Purpose

Setup for the plugin's repository settings, all in one tracked consumer file,
`docs/conventions/docs-hygiene.yaml`: `verification`, `verification_skills` and `exclude_paths` (keys,
values and readers: [`${CLAUDE_PLUGIN_ROOT}/reference/config.md`](${CLAUDE_PLUGIN_ROOT}/reference/config.md);
schema: `${CLAUDE_PLUGIN_ROOT}/schemas/docs-hygiene.schema.json`). The plugin has no `userConfig`
options.

Action routing: no argument or `check` runs the check; `apply` runs the check, then writes the
repository file and nothing else. With complete `<key>=<value>` arguments nothing asks a question;
the one confirmation is a diff to an existing file (`apply` step 4).

## `check` (read-only)

Report a PASS/INFO/WARN table. Modify nothing.

Run `"${CLAUDE_SKILL_DIR}/scripts/setup-apply.mjs" --check` from the project root and report each
line it prints under its own INFO, PASS or WARN prefix: INFO when
`docs/conventions/docs-hygiene.yaml` is absent, with no other line; otherwise a WARN for each
problem in the file (a value outside the key's list, a key set twice, an empty or null value, a
map or list where one string belongs, a key the schema does not list, or a line that does not
parse), quoting the file, key and value; then `PASS <key>: <value>` or `PASS <key>: (unset)` for
each schema key with no problem. The WARN lines come alone, with no PASS
line, when the file does not parse, sets a key twice, gives a key the schema does not list a map or
list, leaves `written_against` empty or gives it a map or list, or holds a malformed `provenance` value.

A WARN never stops the skills that read the file. Say what each one resolves to: an invalid
`verification` value, or a file that does not parse, runs at `standard`; an invalid
`verification_skills` entry runs that skill at `standard`, even beside a valid `verification`; an
invalid `exclude_paths` excludes nothing; an unknown key changes nothing. `apply` fixes only a value that is outside the
list, empty or null, and leaves an unknown key's line as written; every other WARN needs a hand
edit first.

## `apply` (writes `docs/conventions/docs-hygiene.yaml` only)

1. Run `check` and show its table.
2. **Resolve the value.** With a complete `verification=<level>` argument, use it. Otherwise ask,
   recommendation first: `light`, the default, or `standard` when the team wants an independent
   check of each audit's findings. The script writes no map or list, so give the operator the
   `verification_skills` or `exclude_paths` lines to add by hand.
3. **Write.** One call:

   ```bash
   "${CLAUDE_SKILL_DIR}/scripts/setup-apply.mjs" verification=standard
   ```

   Pass `--default <key>` as `${CLAUDE_PLUGIN_ROOT}/reference/setup-apply.md` "Defaults" says.

   The script writes only the keys named on the command line and keeps every other line of an
   existing file. It validates the existing file first, and over it fixes only a value that is
   outside the key's list, empty or null. It refuses with one line, exits 1 and leaves the file
   untouched when a command-line key is outside the schema or given twice, a command-line value is
   outside the key's list, or the existing file sets a key twice (`key : v` counts as `key: v`),
   holds a map or list where one value belongs, holds an empty quoted string, names a key the schema does not
   list twice or with a map or list, does not parse, or mixes CRLF and LF line endings (a file
   written with CRLF throughout is updated in place and keeps CRLF). Any other unknown key is
   named in one warning and its line kept as written. It writes only
   `<git toplevel>/docs/conventions/docs-hygiene.yaml`: it resolves a symlinked root first, then
   refuses a root that is `$HOME` or an ancestor of it (where no skill reads the file),
   a symlinked `docs`, `docs/conventions` or target, a directory that resolves outside the
   repository, and a target with more than one hard link, and checks the path again before each
   directory it creates and before the write, which goes to a new temp file beside the target and
   is renamed over it. A missing file is created. A value already in place prints
   `already configured` and writes nothing.
4. **Diff, convention-home offer and verify.** Follow `${CLAUDE_PLUGIN_ROOT}/reference/setup-apply.md` from "A file that would
   change" through "Verify", with `<file>` = `docs/conventions/docs-hygiene.yaml` and `<apply-script>` =
   `"${CLAUDE_SKILL_DIR}/scripts/setup-apply.mjs"`.

## Next

`/docs-hygiene:audit-noise`

## Gotchas

- **Never install on the operator's behalf.** This skill runs no `npm`, no `npx`, and no download.

## What this skill does NOT do

- Write the plugin cache, Claude Code user settings, or `pluginConfigs`.
