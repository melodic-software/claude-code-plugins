---
bump: patch
---

### Fixed

- `audit-automation-gaps`' `inventory.sh` skips git-ignored paths at a git working tree's top level, as `permission-rule-check.sh` does, so a gitignored scratch copy or nested clone no longer adds plugin roots, skills, agents, hook manifests, hook scripts or `.mcp.json` servers to the counts. Files under the project's own `.claude/` are still counted, because Claude Code loads them whether or not git ignores them, and managed-settings drop-ins outside the repository are still read. A note states how many git-ignored paths the walks skipped. When git cannot check a walk, as with an embedded repository or submodule, that walk keeps every path it found and a note says so.
- `inventory.sh` reads a v2 module-format `hooks/hooks.json`, one with a `modules` list and no `hooks` key, as a manifest with no settings hooks instead of reporting its hooks block as the wrong shape and flooring the `plugin-hooks-json` row. A note counts the manifests that load modules, whose handlers are registered in code this script does not read.
