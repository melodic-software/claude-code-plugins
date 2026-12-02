---
bump: patch
---

### Fixed

- `interview`: when `round.sh register` refuses ids that start above an empty or shorter register (rounds asked before the ledger existed), its message names the `- gap | Q<a>-Q<b> | <why>` line that declares them, so the interview declares the gap instead of renumbering or working around the script.
