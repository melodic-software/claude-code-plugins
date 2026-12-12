# harness-memory

| Skill | Status |
|---|---|
| `/harness-memory:audit` | Direct emission via `--json` on `skills/audit/scripts/audit-spine.sh` (dimensions `nested-agents-unwired`, `orphan-rule`, `memory-index-missing`, `memory-index-orphan`) and `skills/audit/scripts/nested-agents-check.sh` (dimension `nested-agents-unwired`); both accept `--repo`, `--json`, and `--unattended`, emit Rung 3 candidates at that step's highest confidence with size hint `S`, gate `orphan-rule` and the memory-index candidates (`human_gated: true`), locate memory-index candidates at `.` because the auto-memory directory sits outside the repository, and fail open into `gaps[]` when the read root is not a git repository |
