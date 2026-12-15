---
bump: patch
---

### Fixed

- `run-validity.py`'s skill-fired check no longer reads a required call to a skill the plugin does not have, such as `claude-api`, as the plugin's own skill firing. A run whose only required Skill graders name such a skill now fired when the skill its prompt slash-invokes loaded, or, with no such prompt, when its trace holds a call to one of the plugin's skills that returned without an error. Before, a missed outside call made the run INVALID, and a passed one read as fired even when the plugin's skill never ran. A grader stays in the check when its pattern does not give the skill's name literally after a `"skill"` key or before an `"args"` key, when the slash-invoked skill did not load, and when the case also forbids a Skill call that could be to one of the plugin's skills.
