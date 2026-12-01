---
bump: minor
---

### Changed

- `/review:quality-gate` `self` and `code` modes now run the bundled `code-review` skill first, when it resolves in an attended session, and `security` mode runs the plugin-backed `security-review` command first; each mode's own reviewer still runs, and the native findings are verified and folded into the same report, marked `native`. The step passes an explicit `high` effort level and never `max`, `ultra`, `--fix`, `--comment` or `--post`, is skipped under `--worktree`, `--base`, `--report-only` and the new `--unattended` flag, and opens the report with a result block that says whether it ran and why not. A whole-repository security scan still routes to `/claude-security:claude-security` (if enabled). A `## Boundary` section and `reference/native-surfaces.md` hold the decisions and their live pointers.
