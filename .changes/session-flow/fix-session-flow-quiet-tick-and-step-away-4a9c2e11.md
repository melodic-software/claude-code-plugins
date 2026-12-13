---
bump: patch
---

### Fixed

- Tighten `orchestrate/context/coordinator.md` rule 3 so quiet loop ticks emit at most one short line saying nothing changed without re-listing worker status, standing orders, or open parked items (`oc-coordinator-quiet-tick-parked-gate`).
- Instruct `step-away` step 3 to invoke `/session-flow:orchestrate` via the Skill tool right after `focus.py set` whenever `away.py start` prints `posture=orchestrator` (`sa-posture-words-arm-orchestrate`).
