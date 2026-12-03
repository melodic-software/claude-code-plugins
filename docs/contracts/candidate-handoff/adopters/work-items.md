# work-items

| Skill | Status |
|---|---|
| `/work-items:measure-delivery` | Direct emission via `--json` (alias `--handoff-json`) on `skills/measure-delivery/scripts/delivery-metrics.sh` (dimension `delivery-throughput`) and `skills/measure-delivery/scripts/pr-cycle-time.mjs` (dimension `pr-cycle-time`); both accept `--repo`, `--json`, and `--unattended`, emit Rung 2 candidates (`human_gated: true`) paired with rework/revert counter-metrics, and fail open into `gaps[]` on shallow history, collapsed squash timestamps, missing forge access, rate limits, call-budget exhaustion, or search-cap truncation |
