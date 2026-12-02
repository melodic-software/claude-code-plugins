---
bump: patch
---

### Changed

- The step-away hooks (permission prompt, MCP question, turn end, prompt submit) start only node for a session with no away state: a new `hooks/away-gate.mjs` reads the session id and exits when `<plugin data>/away/<session>/state.json` is missing, instead of starting bash and Python on every prompt and turn end whenever any session was away. An away session's decisions are unchanged: the gate passes its payload byte for byte to the same `exec-bash.mjs` and `run-away-hook.sh` row.
