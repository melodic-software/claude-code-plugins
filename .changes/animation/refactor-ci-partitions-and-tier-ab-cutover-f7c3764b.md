---
bump: none
---

Test-only CI hardening: enforce fail-closed `ANIMATION_REQUIRE_DEPS=1` checks in `test_inkstats.py` and `test_woodcut_marks.py` so Python partition runs catch missing dependencies without running duplicate shell wrappers.
