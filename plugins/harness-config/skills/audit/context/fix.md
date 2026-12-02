# audit: Phase 5, fix

For each user-approved fix:

1. Make the edit. Route each approved edit to `settings.json` or `settings.local.json`
   through the built-in `update-config` skill when it resolves in this session, and write directly
   when it does not (`.mcp.json` is outside its scope; edit it directly); the one exception is orphan-`false` plugin removal, which goes through `<skill-dir>/scripts/fix-plugin-drift.sh --yes` so its lower-precedence-scope
   check still runs. In auto mode the user's explicit approval of that fix is the consent for the
   settings edit; a classifier refusal follows "Refusals in auto mode" below (Pointer: for what the
   classifier blocks, fetch
   [permission modes: what the classifier blocks by default](https://code.claude.com/docs/en/permission-modes#what-the-classifier-blocks-by-default)
   live). Done when the target file carries the change and nothing else in it moved.
2. Validate with `jq . <file> >/dev/null` after each edit. Done when jq exits 0; on a parse error,
   revert that edit before touching the next one.
3. Report what changed, as the file, the key, and the before and after values. Done when every
   applied fix has a line in the report.

After all fixes:

- Re-run the engine and present the before/after `summary` (findings by severity, rule counts,
  server counts)
- Verify all config files are still valid JSON

## Refusals in auto mode

Two operations can be refused in auto mode: writing the team-layer suppression record, and
re-running `<skill-dir>/scripts/audit-engine.sh` for the after-fix summary. Never retry around a refusal. Hand
the operator the fallback: they apply the suppression edit themselves, or run the engine and paste
its output back. Report the before/after comparison from what they return. The probe record of both
refusals is in [context/procedures.md](procedures.md) "Phase 5: fixes the skill can apply".

## Fixes the skill can apply

Auto-fixable (add `$schema`, **move** deny rules from local to project, plugin orphan-`false`
removal via `<skill-dir>/scripts/fix-plugin-drift.sh --yes`, which never adds a key) vs judgment-required (**adding** a baseline deny
rule, new settings from docs, permission restructure, MCP config, orphan-`true` removal, heuristic
rename), with the full matrix in [context/procedures.md](procedures.md) "Phase 5, fixes the skill can
apply". Adding and moving a deny rule are graded apart on purpose: moving one is #8961 placement, while
adding one has to be checked against hook coverage that may already hold and against an ask-gate the
addition would suppress.

---
