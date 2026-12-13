---
bump: patch
---


### Fixed

- The merge guard counts a cancelled check as pending while a newer run of its workflow is queued or in progress on the same head, and names any other cancelled check apart from failing ones with a re-run instruction.
- The merge guard and the lane disarm guard refuse a backtick only where bash would run it, so a backtick inside single quotes or escaped no longer blocks.
- The merge, lane disarm and root-delete guards read a literal `for NAME in a b c` list and a `NAME=$(mktemp -d)` binding as the values they set; any reassignment, read, function, eval or PATH change still leaves the target unresolved.
- The GitHub post-content guard no longer flags a here-doc body for naming the body file's own path.
- The body-format guard judges each `gh pr create`, `gh pr edit` and `gh issue create` segment against its own body flags, and says to edit the body file in a separate call when the command names that file before gh reads it.
- A command bash cannot parse but zsh can is still refused, now with the zsh-only construct named and its bash spelling.
