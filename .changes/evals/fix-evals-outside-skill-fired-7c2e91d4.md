---
bump: patch
---

### Fixed

- `run-validity.py`'s skill-fired check no longer reads a required call to a skill the plugin does not have, such as `claude-api`, as the plugin's own skill firing. Missing such a call no longer makes a run INVALID when the skill its prompt slash-invokes loaded. Passing one no longer counts as proof that the plugin's skill fired: without a loaded slash-invoked skill, the prompt must have no slash command of the plugin and the trace must hold a call to one of the plugin's skills that returned without an error. A grader whose pattern could match a call to the plugin's own skill is judged as before, and so is every grader of a case that also forbids such a call.
