---
bump: patch
---

### Changed

- One `PreToolUse` `Bash` row now gates both `multi-agent:docs-fetcher` and
  `multi-agent:registry-fetcher`, so a Bash call starts one gate process instead of two (part of
  #20555). Each agent keeps its own host list, only the registry fetcher may pass `--render`, the
  row keeps `onFailure: block`, and every allow and deny verdict inside both agents is unchanged.
