---
bump: none
---

Eval cases only. 83 cases whose skill did not fire on their natural-language prompt now start with `Use the user-interface:[skill] skill.`, as the gate cases already do, so each measures what its skill does; the probes under `probes/` keep measuring routing. The `no-write` grader of 11 `audit` cases no longer counts the skill's own config file under its plugin data folder as a write. No skill behavior changes.
