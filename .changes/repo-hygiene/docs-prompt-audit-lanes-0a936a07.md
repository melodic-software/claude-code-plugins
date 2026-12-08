---
bump: patch
---

### Fixed

- clean: the branch audit no longer tells the agent to delete a remote branch with `git push origin --delete`; it reports the branch to the operator, matching the skill's rule that it deletes no remote branch, and the invocation-forms reference now covers every context file that runs a script instead of listing six.
