---
bump: patch
---

### Fixed

- `block-dangerous-git`: cover remaining local shallow/partial-clone source shapes across both Bash and Node guards: unambiguous abbreviated transfer options (`--dep 1`, `--al`, `--mu`, `-m`, `--str`, etc.), `remotes.<group>` remote groups on `git fetch`, `fetch.all=true`, percent-encoded `file://` (and `file://localhost/`) URLs, relative remote URLs resolved against the worktree top level when invoked from a subdirectory, and a 32-remote probe cap on multi-remote fetches (#22566).
