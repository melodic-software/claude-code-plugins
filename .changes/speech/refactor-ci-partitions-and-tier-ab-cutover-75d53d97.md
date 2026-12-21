---
bump: none
---

Test-only CI hardening: enforce fail-closed `SPEECH_REQUIRE_DEPS=1` checks in `test_narrate.py` so Python partition runs catch missing dependencies without running duplicate shell wrappers.
