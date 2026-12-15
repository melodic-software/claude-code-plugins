---
bump: patch
---

`run-validity.py`'s skill-fired check no longer reads a required call to a skill the plugin does not have, such as `claude-api`, as the plugin's own skill firing. A run whose only required Skill graders name such a skill now fired when the skill its prompt slash-invokes loaded, or, with no such prompt, when its trace holds a call to one of the plugin's skills. Before, a missed outside call made the run INVALID, and a passed one read as fired even when the plugin's skill never ran. A pattern that does not clearly name an outside skill stays in the check.
