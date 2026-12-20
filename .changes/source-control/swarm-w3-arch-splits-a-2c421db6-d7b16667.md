---
bump: patch
---

### Changed

- **babysit-prs**: Share diff-risk input assembly and cost-decision rescoring between unattended merge and `--lane-reviews` via `babysit_risk_gate.py`, decouple `babysit_merge_policy` slices to import collaborators and GitHub reads directly without hub indirection, and decompose `babysit_gh.py` into cohesive SRP modules with isolated `gh` transport (`babysit_gh_transport.py`).
