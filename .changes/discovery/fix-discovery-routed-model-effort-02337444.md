---
bump: minor
---

### Changed

- `explore`, `research` and `trace-intent` pass the model and effort `/multi-agent:route` resolves for the worker's role on every spawn, a bundled default the same as a config-layer value; the agent's frontmatter pins apply only when route does not resolve, and a routed model of `inherit` still keeps the model pin.

- The path-scoped instructions probe record moved from the explorer agent's prompt to the parent contract's harness facts, so the agent names no pull request or harness version.
