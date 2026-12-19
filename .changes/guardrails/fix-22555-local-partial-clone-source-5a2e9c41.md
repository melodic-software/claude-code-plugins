---
bump: patch
---

### Fixed

- block-dangerous-git (shell and Node) now refuses a `git clone`, `git fetch` or `git pull` whose source is a local repository that is shallow or a partial clone, and tells the agent to clone or fetch from the forge URL instead. A clone or fetch served from such a repository nests on-demand fetches that can run for hours: one ran over 5 hours and starved the host on 2026-12-18 ([#22555](https://github.com/melodic-software/claude-code-plugins/issues/22555)). The source is a path or `file://` URL; for `fetch` and `pull` it is the named remote's URL, the default remote's when none is named, or every remote under `--all`. A full local repository and any forge URL (`https://`, `ssh://`, `host:path`) still pass, and the new `local-partial-source` token in `block_dangerous_git_allow` lifts the refusal.
