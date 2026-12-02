---
bump: patch
---

### Changed

- The bundled `docs-fetcher-gate.mjs` copy takes several agents in one invocation, each followed by
  its own hosts, so the multi-agent plugin gates both of its fetchers from one row (part of #20555).
  The discovery row's arguments and its verdicts inside `discovery:docs-fetcher` are unchanged.
