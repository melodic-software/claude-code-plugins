---
bump: patch
---

### Fixed

- `harness-ops`: keep `restart-consumer.sh` `resolved_effort()` returning `unset` on deterministic `--write-script` / bare ticks (no model turn) while passing the headless `--effort` default through `opts` in `print-schedule` so headless `claude -p` ticks record `effort=low` accurately (`#21381`).
