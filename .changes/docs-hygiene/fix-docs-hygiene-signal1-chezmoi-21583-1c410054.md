---
bump: patch
---

### Fixed

- **`compress` treats chezmoi source names and `.claude/agents/*.md` as
  signal 1.** `audit-scan.sh` now maps each path segment to its chezmoi target
  name (`dot_` becomes `.`, and `private_`, `readonly_`, `executable_` and a
  trailing `.tmpl` are dropped) before it matches signal 1 paths, and it also
  matches `.claude/agents/*.md`. Paths such as `dot_claude/CLAUDE.md.tmpl`,
  `dot_codex/AGENTS.md.tmpl`, `dot_claude/rules/x.md` and
  `dot_claude/agents/x.md` now classify as `SKIP` and no longer go on to the
  density checks.
