---
bump: patch
---

### Changed

- **`audit` and `cleanup`: judge and classifier inputs are fenced as data.** Test blocks and candidates sit in `<data>` fences with every `<` escaped, so nothing inside can close the fence.
- **`write`: glossary discovery is four numbered steps.**
- **`plan`: the change range is taken from the merge base with `origin/HEAD` plus untracked files**; when `origin/HEAD` does not resolve, it asks for a range instead of guessing.
- **Shared detector-findings contract synced to 3.12.3.** The coercive-emphasis and blanket-tool-default rows quote the current Prompting best practices "Tool usage" wording; no tier changes.
