---
bump: patch
---

### Fixed

- A base merge no longer undoes a refactor that moved or shortened text: when one side moved text out of a conflicted region (a split into a spoke, a row cut to a pointer) and the other side edited that text, the resolution keeps the moved shape and ports the edit to the text's new home instead of taking the longer side. `conflicts --ci`, which may edit only conflicted paths, ports the edit when the new home is conflicted and otherwise leaves the path with its markers and names the new home, so the run escalates rather than silently reverting the move. A new `pull-request` eval case covers a moved-text table conflict.
