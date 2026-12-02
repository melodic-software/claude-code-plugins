---
bump: patch
---

### Fixed

- `audit-progressive-disclosure`: `detect.sh` expands `${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_SKILL_DIR}` and `${CLAUDE_PROJECT_DIR}` in pointers and tries a plain path against the skill, plugin and repository roots before reporting it unresolved or its spoke orphaned; `${CLAUDE_PLUGIN_DATA}` paths and `CHANGELOG.md` files are no longer counted.
