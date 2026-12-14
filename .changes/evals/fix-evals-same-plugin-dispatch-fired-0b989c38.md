---
bump: patch
---

### Fixed

- `run-validity.py`: a required Skill call whose input match names another skill of the same plugin, and not the skill the prompt opens by slash-invoking, no longer counts as the slash-invoked skill not firing, in a run whose init line lists the invoked skill and whose trace shows no failed pre-computed command. Calls are probed with no args, empty args and the slash command's own args. The grader stays in the score, and every other missed Skill call is still a miss.
