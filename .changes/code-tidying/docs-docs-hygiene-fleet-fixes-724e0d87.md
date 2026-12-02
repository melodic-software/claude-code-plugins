---
bump: patch
---

### Changed

- `/code-tidying:setup` `check inspect` and `apply install-git-hooks`: the shared install procedure now lives in `reference/git-hook-decisions.md` beside the decisions table, and the skill names only its own entries and notes.
- `/code-tidying:remove-comments`: the shipped keep list is now the marketplace contract `docs/contracts/comment-keep-list/README.md`, bundled at the same skill path as a generated copy; the README links the contract.
- Links into another skill's files drop the heading anchor and name the section in prose, so a heading rename in that skill breaks no link.
