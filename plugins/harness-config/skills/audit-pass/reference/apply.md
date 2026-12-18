# audit-pass: Phase 5, apply

Read from SKILL.md "Phase 5: Apply, only under `--fix`".

Per-finding confirmation, project scope only, bounded by the scope table under SKILL.md "Read-only contract, and where mutation can reach". Refuse and name the
canonical source if a fix or a suppression would write into a derived-exclusion path.

The apply-verify step judges work this same run produced, so it is delegated: hand the applied diff
and the finding it claims to resolve, the artifact rather than this run's reasoning, to a cross-vendor
advisor when one is enabled and set up (e.g. `/external-agents:codex`, if enabled, invoked per its own docs),
with a **fresh-context (non-fork) subagent** as the stated fallback.
