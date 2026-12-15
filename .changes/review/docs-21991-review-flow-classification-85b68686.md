---
bump: patch
---

### Changed

- **README names each review flow's pipeline.** `/review:code-review` is single-pass and keeps its concrete reporting threshold; `/review:quality-gate`, `/review:fanout` and `/review:council` are multi-stage, so their finding prompts ask for coverage. "Recall cases" adds the gate: coverage-first wording enters a single-pass flow, or one that loses its filter stage, only after that flow's own recall cases show acceptable finding volume on base and change.
