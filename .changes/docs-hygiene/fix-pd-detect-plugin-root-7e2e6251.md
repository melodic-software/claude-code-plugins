---
bump: patch
---

### Fixed

- `audit-progressive-disclosure`: `detect.sh` expands `${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_SKILL_DIR}` and `${CLAUDE_PROJECT_DIR}` in pointers, reporting one whose root it cannot find as unresolved, and tries a backtick path against the skill, plugin and repository roots before reporting it unresolved or its spoke orphaned; markdown links still resolve from their own folder. `${CLAUDE_PLUGIN_DATA}` paths and `CHANGELOG.md` files are no longer counted.
