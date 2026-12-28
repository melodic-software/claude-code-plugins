---
description: "Check (default, read-only) observer prerequisites/config or apply confirmed docs/conventions/session-flow.yaml. Installs nothing; re-runnable."
argument-hint: "[check|apply] [<key>=<value> ...]"
user-invocable: true
disable-model-invocation: true
---

# Setup

## Purpose

Two kinds of configuration. The **session observer** (see
[`${CLAUDE_PLUGIN_ROOT}/reference/observer.md`](${CLAUDE_PLUGIN_ROOT}/reference/observer.md)) has
runtime prerequisites (Node.js, Python 3.10+, `jq`) and native `userConfig` tunables; setup reports
both and writes neither (writing `pluginConfigs` is what the setup contract forbids). The plugin
also owns one tracked consumer file, `docs/conventions/session-flow.yaml`, the repository layer of
the keys skills read in their own text (keys, values and layers:
[`${CLAUDE_PLUGIN_ROOT}/reference/config.md`](${CLAUDE_PLUGIN_ROOT}/reference/config.md); schema:
`${CLAUDE_PLUGIN_ROOT}/schemas/session-flow.schema.json`). `check` reports that file; `apply`
writes it and nothing else.

Action routing: no argument or `check` runs the check; `apply` runs the check, then writes.
Re-running either reads the current state again.

## `check` (read-only)

The observer's files are the single source of truth for what they require and how they degrade:
the module `${CLAUDE_PLUGIN_ROOT}/hooks/register.tsx`, the catch-up hook
`${CLAUDE_PLUGIN_ROOT}/hooks/observer-catchup.sh`, its launcher
`${CLAUDE_PLUGIN_ROOT}/skills/running-retro/scripts/arm_observer.py`, and `observer.py` beside it.

**Read it first.** Probe what it actually does, don't recite this file. Then run each probe via
Bash and report a PASS/FAIL/INFO table with one remediation line per FAIL. Do not modify anything.

When the observer is disabled (`observer_enabled` off), every
prerequisite absence downgrades from FAIL to INFO, the hook exits through its opt-in gate before
touching anything, so a deliberately disabled plugin is not broken. Report the probes informationally
and note that re-enabling restores the FAIL semantics.

1. **Node.js on PATH**, every hook row runs through `node ${CLAUDE_PLUGIN_ROOT}/hooks/exec-bash.mjs`.
   Probe `node --version` through Bash. FAIL if absent: the catch-up hook does not launch. Remediation: install Node.js on PATH (<https://nodejs.org/en/download>).
2. **Python 3.10+**, the catch-up launcher and `observer.py` are stdlib-only Python 3.10+. Probe the same interpreter
   detection the hook uses (`python3` then `python`, requiring `sys.version_info >= (3, 10)`). FAIL if
   none qualifies: without it the hook silently skips the catch-up. Remediation: install Python 3.10+ on PATH.
3. **`jq`**, the SessionStart hook parses its stdin (`session_id`, `transcript_path`, `source`,
   `agent_type`) with `jq`. FAIL if absent: the hook exits early and no catch-up runs. Remediation:
   install `jq` (<https://jqlang.org/download/>).
4. **`claude` CLI on PATH**, the catch-up analysis invokes `claude -p`. INFO if absent: the catch-up
   distills and keeps observations under its plugin work dir but writes no ledger; live checks are
   unaffected.
5. **Observer config**. Report the effective value of each native key (an unexpanded `${user_config.…}`
   token or empty means the default): `${user_config.observer_enabled}` (default off),
   `${user_config.observer_step_check}` (default off), `${user_config.observer_turn_end_check}`
   (default off), `${user_config.observer_analysis_enabled}` (default on), `${user_config.observer_analysis_model}`
   and `${user_config.observer_analysis_effort}` (defaults: read each key's `default` from
   `${CLAUDE_PLUGIN_ROOT}/.claude-plugin/plugin.json` `userConfig`, never from memory),
   `${user_config.observer_analysis_bare}` (default off), `${user_config.observer_min_lines}`
   (default from plugin.json, as above), `${user_config.observer_idle_seconds}` (default 900). Call out two hazards: `observer_analysis_bare` on is a FAIL on an OAuth-login install (what bare
   mode does with OAuth credentials:
   <https://code.claude.com/docs/en/headless#start-faster-with-bare-mode>);
   `observer_idle_seconds` below the machine's longest expected
   single turn risks a catch-up of a session still running in another terminal.
6. **Hook registration**. INFO: confirm the plugin is enabled for this project (`/plugin` → Installed)
   rather than parsing settings files. The module and the SessionStart hook do nothing unless `observer_enabled` is on.
7. **Repository settings.** Run `node "${CLAUDE_SKILL_DIR}/scripts/setup-apply.mjs" --check` from
   the project root. INFO when `docs/conventions/session-flow.yaml` is absent (every key comes from
   `userConfig` or its default); PASS with each key's value when the file validates; WARN, never
   FAIL, when it does not (an invalid value, an unknown or repeated key, an empty or non-scalar
   value, or a path that is not a plain file), quoting the line the script prints. An invalid
   value never stops a session-flow skill: the skill names it and drops that layer. An unknown key
   is named and ignored, and the valid keys still print. `apply` overwrites only a value that is
   out of the list, empty or null; it refuses every other shape (a repeated key, an unknown key
   holding a map or list, a map or list, an empty quoted string), which the operator fixes by
   hand.
8. **Away settings.** Report the effective value of each key `/session-flow:step-away` reads (an
   unexpanded `${user_config.…}` token or empty means the default, read from
   `${CLAUDE_PLUGIN_ROOT}/.claude-plugin/plugin.json` `userConfig`, never from memory):
   `${user_config.away_night_start}`, `${user_config.away_report_by_workday}`,
   `${user_config.away_report_by_day_off}`, `${user_config.away_days_off}`,
   `${user_config.away_watched_folders}` and `${user_config.away_orchestrate}`, one INFO row each.
   For the watched folders, test each listed folder with a read-only `test -d`: PASS when every
   watched folder exists, WARN naming each missing one (the scan skips a missing folder, so files
   written there go unreported), INFO when the value is empty (the home folder is scanned). Nothing
   is written.
9. **Retired conventions**, when this plugin ships `retirements.yaml`: run
   `bash "${CLAUDE_PLUGIN_ROOT}/lib/check-retirements.sh" --manifest "${CLAUDE_PLUGIN_ROOT}/retirements.yaml"`.
   Exit 0 → PASS. Exit 1 → one finding per TSV row: `migrate` is FAIL, `delete`/`remove-line`
   WARN, `report-only` INFO; remediation is `apply`. Exit 2 → FAIL, never silent. Bash unavailable
   → report the step UNKNOWN with remediation, never green.

## `apply` (writes `docs/conventions/session-flow.yaml` only)

1. Run `check` and show its table.
2. **Resolve the values.** With complete `<key>=<value>` arguments, use them. Otherwise ask one key
   at a time, recommendation first, from the table in `${CLAUDE_PLUGIN_ROOT}/reference/config.md`
   (`worker_continuation`: `resume`, the default, unless the team wants each new unit in a fresh
   worker; `wip_commit`: `false`, the default, unless the team wants a pause
   handoff to make one local `chore(wip):` commit, an unquoted `true` or `false`;
   `implementation_route`: `local`, the default, unless the repository's unattended automation lanes
   take published items from implement through ship, then `automation`;
   `transcript_scope`: leave it unset unless the team wants to narrow every member's
   `/session-flow:find-handoff` and `/session-flow:recall` scans to `worktree` or `repo`, since
   this key can only narrow a user's option, never widen it; `native_suggestions`: leave it
   unset (`off`, the plugin option's default) unless the team wants a line suggesting a Claude Code
   command only the person can run, then `on`; `verification`: `light`, the default, unless the team wants the verifier dispatch
   (`standard`) or the optional passes too (`strict`), read from the default branch's committed
   copy only; `compact_focus_enabled` and `resume_context_enabled` (default on), and
   `agent_brief_check_enabled` (default off): leave them unset unless the team wants the other value
   while a member's own option is unset, an unquoted boolean; `retro_lenses`, `recall_report_kinds` and `recall_doc_paths`: their defaults
   unless the team names a value). `verification_skills` and `observer` take a map and
   `extra_concern_dirs` a list; the script refuses them as arguments, so the operator edits them
   into the file by hand and `check` validates them. Propose and write only keys the schema lists.
3. **Write.** One call with every value:

   ```bash
   node "${CLAUDE_SKILL_DIR}/scripts/setup-apply.mjs" worker_continuation=respawn
   ```

   Pass `--default <key>` as `${CLAUDE_PLUGIN_ROOT}/reference/setup-apply.md` "Defaults" says.

   The script checks each value against the schema, refuses a key given twice, validates the
   existing file first (refusing it unless every problem is a value out of the list, empty or
   null, or an unknown key it names in one warning and keeps as written), and validates the whole
   resulting file (no repeated key, one non-empty scalar per key) before it writes; any refusal
   exits 1 and writes nothing. It writes only `<git toplevel>/docs/conventions/session-flow.yaml`:
   it resolves a symlinked root first, then refuses a root that is `$HOME` or an ancestor of it, a
   symlink on that path, on `docs` or on `docs/conventions`, a directory resolving outside the
   repository, and a target with more than one hard link, and writes through a temp file renamed
   into place. A missing file is created. A value already in place prints `already configured` and
   writes nothing.
4. **Diff, convention-home offer and verify.** Follow `${CLAUDE_PLUGIN_ROOT}/reference/setup-apply.md` from "A file that would
   change" through "Verify", with `<file>` = `docs/conventions/session-flow.yaml` and `<apply-script>` =
   `"${CLAUDE_SKILL_DIR}/scripts/setup-apply.mjs"`.
5. **Retired-convention cleanup.** After normal convergence, re-run detection; per finding,
   individually gated: `delete`/`remove-line` → show the operator what would go, confirm, then
   `--clean <id>` (adding `--apply` for machine-scope records), report what was removed; `migrate`
   → carry content per the record's `successor`, confirm, then `--clean <id> --i-migrated`. Re-run
   detection last and report the final state. Repeated declines route to the finding-suppression
   convention, never a new consumer-side file.

## Remediation guidance (printed by `check`; the operator applies it)

For the observer there is no write path. For each FAIL, `check` closes by offering the remediation: install the missing
tool, or route observer reconfiguration through Claude Code's native flow.
Do not write the plugin cache, Claude Code user settings, or `pluginConfigs`.

Reconfigure the observer's `userConfig` keys through Claude Code's native flow, interactively with
`/plugin configure session-flow@<marketplace>` or by a headless route, as the marketplace's
plugin-reconfiguration convention gives them in
[§ The routes](../../reference/plugin-reconfiguration.md#the-routes)
(it owns the verified-version record). Apply the scope and failure-signal caveats in its
[§ Caveats every setup skill's short form carries](../../reference/plugin-reconfiguration.md#caveats-every-setup-skills-short-form-carries).
Read both sections and print what they give, the fallback route, its behavior on an
already-installed plugin and the scope to pass included, rather than only naming them, and
leave out the verified-version record.
Never uninstall to reconfigure; that section links what an uninstall deletes. Afterwards rerun
`check` in a **fresh session**, since a same-session `check` can still show the old value, and
report the observed effective value, never an unobserved change.

- **Pointer**: for the headless command's flags, how it reports a saved or refused value, and
  when a saved value applies, fetch
  [plugin CLI reference § plugin configure](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure)
  live.

## Output

`check`: the PASS/FAIL/INFO/WARN table with one remediation line per FAIL. `apply`: the table
before and after, the diff when one was shown, the written path, and whether the file is tracked.

## Next

`/session-flow:orchestrate`, which reads `worker_continuation`; `/session-flow:retro`, whose session mode
reads `retro_lenses`; `/session-flow:handoff`, which reads
`wip_commit`; `/session-flow:find-handoff` and `/session-flow:recall`, which read `transcript_scope`;
`/session-flow:recall`, which also reads `recall_report_kinds` and `recall_doc_paths`;
`/session-flow:workflow`, which reads `implementation_route`;
`/session-flow:orchestrate`, `/session-flow:workflow pre-pr` and `/session-flow:retro`, which read
`verification` and `verification_skills`; the skills that suggest a Claude Code command only the
person can run, which read `native_suggestions`; `/session-flow:tidy-work`, which reads
`extra_concern_dirs`; the compact-focus, resume-context and agent brief-check hooks, which read
`compact_focus_enabled`, `resume_context_enabled` and `agent_brief_check_enabled`; the session
observer, which reads `observer`; `/session-flow:step-away`, which reads the `away_*` keys.

## Gotchas

- **Prerequisites are the observer's, plus `jq` for retro's docs reads, Python 3.10+ for most
  skills' scripts and `gh` for `/session-flow:handoff`, `/session-flow:orient`,
  `/session-flow:reanchor` and `/session-flow:tidy-work` (without `gh`, `clean` keeps every
  attributed item).** `${CLAUDE_PLUGIN_ROOT}/prerequisites.json` lists every skill and hook that
  runs `python3` or `gh` and what each does without it: `/session-flow:find-handoff` lists fewer
  transcript directories, and the save-point skills fall back to writing and reading the file by
  hand. The repository settings, their values and the skill that reads each are
  the rows of the table in `${CLAUDE_PLUGIN_ROOT}/reference/config.md` whose level rule names the
  repository file; for `transcript_scope` the narrower layer wins, as that file says.
- **The repository file reaches the team only once committed.** `apply` leaves it uncommitted on
  purpose, and the tracked-file pair says so.
- **`observer_analysis_bare` and auth.** Leave it off unless auth is an env-var API key (why: the
  bare-mode pointer in `check` step 5). Full detail in
  `${CLAUDE_PLUGIN_ROOT}/reference/observer-analysis.md`.
