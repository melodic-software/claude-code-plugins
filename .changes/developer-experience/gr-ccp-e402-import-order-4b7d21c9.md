---
bump: none
---

Python files set the module path inside the `sys.path.insert` step, so their E402 lint waivers are gone; nothing a user runs changed.
