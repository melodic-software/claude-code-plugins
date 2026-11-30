---
bump: none
---

No release: the change is to the plugin's revert eval set and its builder, which the plugin does not ship to users. The revert eval cases now also stage the unchanged files that a changed code file imports, before or after the change, so a reviewer finds the modules the change calls inside its checkout.
