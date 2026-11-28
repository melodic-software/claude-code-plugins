---
bump: patch
---

### Fixed

- `/corrections:codify` reports "no rung above holds it" in those words, so the problem line reads the same in every run.
- `/corrections:codify` still chooses a rung the repository has not built yet (no hook, reviewer or criteria file) and hands the build over, instead of dropping to a weaker rung.
- Below the threshold, `/corrections:codify` stops at the count, with no rung, check or proof sketched as a likely landing.
