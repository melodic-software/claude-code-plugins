---
bump: patch
---

### Fixed

- `/overengineering:audit` and `/overengineering:delta`: a run with nobody known to be present now counts as unattended without `--unattended`, so it asks nothing. Before, such a run counted as attended and could wait on a question.
