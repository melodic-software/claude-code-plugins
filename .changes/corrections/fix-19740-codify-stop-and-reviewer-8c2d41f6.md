---
bump: patch
---

### Fixed

- Below the threshold, `/corrections:codify` treats a forecast of the rung, check or proof as a proposal, so it stops at the count.
- `/corrections:codify` puts the judgment part of a mixed mistake on `automated-review` when a reviewer can judge it, instead of picking any guidance rung.
- A codify proposal's build hand-off names the tool the repository already runs that the check is built in.
