---
bump: patch
---

### Fixed

- `run-validity.py`: a required Skill call whose input match names another skill of the same plugin, and not the skill the prompt opens by slash-invoking, no longer counts as the slash-invoked skill not firing, in a run whose init line lists the invoked skill and whose trace shows no failed pre-computed command. Calls are probed by full name, short name and slash form, with no args, empty args and the slash command's own args. A run left with only such graders counts as fired only when its row holds a result for each, and a result for such a grader that is not true or false makes the run unfired. The grader stays in the score, and every other missed Skill call is still a miss.
