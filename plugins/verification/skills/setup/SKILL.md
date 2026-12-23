---
description: "Check or configure docs/conventions/verification.yaml (proof_level, live_workers, native_suggestions) and report where verification artifacts land."
argument-hint: "[check|apply] [proof_level=<path|live|strict>] [live_workers=<n>] [native_suggestions=<on|off>]"
user-invocable: true
disable-model-invocation: true
---

# Setup

## Purpose

Artifact placement is fixed by [`${CLAUDE_PLUGIN_ROOT}/reference/artifact-protocol.md`](${CLAUDE_PLUGIN_ROOT}/reference/artifact-protocol.md) (`<memory_dir>/<slug>/`, default `.work/`, never committed) and is not configurable. This skill checks or updates the one tracked repository settings file, `docs/conventions/verification.yaml`, for `proof_level`, `live_workers`, and `native_suggestions` ([`${CLAUDE_PLUGIN_ROOT}/reference/config.md`](${CLAUDE_PLUGIN_ROOT}/reference/config.md), `${CLAUDE_PLUGIN_ROOT}/schemas/verification.schema.json`); `apply` writes only the keys the operator names (or sets `proof_level` when asked), and re-running is idempotent (a value already in place prints `already configured`). It never runs a verification pass, never edits Claude Code user settings/`pluginConfigs` (set via `/plugin configure`), and never edits ignore files beyond a confirmed convention-home offer.

## `check` (read-only)

Report a PASS/INFO/WARN table without writing any files:

1. **Memory root:** check repo `CLAUDE.md`, `AGENTS.md`, and `.claude/rules` for a declared working-docs root; report it (or `.work/` if none) as INFO.
2. **Ignore state:** run `git check-ignore -v <memory_dir>/probe/baselines/x` (file path, not bare dir). Match = PASS (name rule). No match = INFO (first memory-slice write creates the self-ignoring `.gitignore`, so absence before any run is expected; do not write `.gitignore`).
3. **Settings file:** run `node "${CLAUDE_SKILL_DIR}/scripts/setup-apply.mjs" --check` from project root and include each printed line (`INFO` when absent, `PASS` per valid key, `WARN` per invalid/unknown key quoting file, key, value). Unknown keys do not invalidate valid keys. A WARN never stops `/verification:confirm` (invalid layer is dropped -> `proof_level` uses user option else `path`, `live_workers` -> `1`, `native_suggestions` -> `on`; fix via `apply`). Note that `/verification:confirm` reads the default branch's committed copy, so working-tree edits take effect after merge.

## `apply`

1. **Resolve values:** use given `<key>=<value>` pairs for `proof_level`, `live_workers`, `native_suggestions`. For any named key without a value, ask once (recommendation first):
   - `proof_level`: `path` (default), `live`, or `strict` (before recommending `live`/`strict`, note older plugin releases ignore this file until upgraded).
   - `live_workers`: `1` (default) or integer `>= 1` to split live drives by feature-map entry point.
   - `native_suggestions`: `on` (default) or `off`.
     With the key unset the plugin option applies, and it now defaults to `off`: recommend leaving the key unset.
   Never invent keys outside the schema and never adjust/substitute invalid values: let `setup-apply.mjs` validate and refuse them.
2. **Write:** run one call with each `<key>=<value>` quoted (or `--default <key>` per `${CLAUDE_PLUGIN_ROOT}/reference/setup-apply.md` "Defaults"):

   ```bash
   node "${CLAUDE_SKILL_DIR}/scripts/setup-apply.mjs" "proof_level=live" "live_workers=3"
   ```

   `setup-apply.mjs` enforces schema validation (`live_workers` unquoted integer `>= 1`, `proof_level` in `path|live|strict`, `native_suggestions` in `on|off`), symlink/root guards, and atomic writes, exiting 1 without modifying the file on any refusal.
3. **Diff, convention-home offer, and verify:** follow `${CLAUDE_PLUGIN_ROOT}/reference/setup-apply.md` ("A file that would change" through "Verify") with `<file>` = `docs/conventions/verification.yaml` and `<apply-script>` = `"${CLAUDE_SKILL_DIR}/scripts/setup-apply.mjs"` (show diff and wait for confirmation before `--yes`, re-read with `--check`, report whether tracked).

## Output

The `check` table. After `apply`: diff shown, written path, `check` read-back values, and whether the file is tracked.

## Next

`/verification:confirm`, which resolves `proof_level` from this file on the default branch.
