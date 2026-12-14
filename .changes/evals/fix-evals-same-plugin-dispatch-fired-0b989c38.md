---
bump: patch
---

### Fixed

- `run-validity.py`: in a run whose kept trace loaded the skill the prompt slash-invokes, a required Skill call aimed only at another skill of the same plugin is scored as behavior and no longer counts as the skill not firing. The grader stays in the score, and a run whose slash-invoked skill did not load is still a miss.
