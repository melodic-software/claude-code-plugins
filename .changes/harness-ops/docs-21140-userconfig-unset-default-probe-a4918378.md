---
bump: patch
---

### Changed

- **`plugins`: updated `userConfig` unset-key substitution records from the Claude Code 2.1.348 probe (#21140).** Unset keys with a manifest `default` substitute that default into skill content (`ask`, empty string `""`, `false`/`true`), while unset keys without a `default` leave the literal `${user_config.<key>}` placeholder; `sync-run.sh` accepts both the substituted defaults and the literal-token fallback kept for older releases, with a unit test covering substituted defaults (`skills/plugins/SKILL.md`, `context/scope-semantics.md`, `context/sync.md`, `context/sync-install-enable.md`, `scripts/sync-run.test.sh`).
