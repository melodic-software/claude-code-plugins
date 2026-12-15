---
bump: patch
---

### Fixed

- `audit` answers a question about how it behaves, or about an earlier run's results, from the rule that governs it, instead of stopping at preflight when the tree has no commits, config or test command.
- `scripts/path-inside.test.sh` pins the 40-hop symlink limit from both sides: a 40-hop chain ending inside the checkout reads `missing`, and a 41-hop chain reads `outside`.
