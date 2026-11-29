---
bump: none
---

No release: the change is to the plugin's revert eval set and its builder, which the plugin does not ship to users. The revert eval cases now stage every file the original pull request changed, plus the unchanged code files that import those files, so a reviewer can see the callers a revert's evidence depends on.
