---
bump: none
---

Eval-only change: 28 `h2-bakeoff-*` cases that run the bundled `/code-review high` and the `review:code-review` lane skill over the 14 planted-defect fixtures the `fanout-diversity` cases use. A deterministic grader counts a catch when a finding at IMPORTANT or CRITICAL names the planted `file:line` (within one line); the fixtures that plant nothing pass only with no IMPORTANT or CRITICAL finding.
