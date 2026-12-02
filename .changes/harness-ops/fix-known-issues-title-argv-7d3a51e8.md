---
bump: patch
---

### Fixed

- `known-issues` no longer puts an issue title on a shell command line when it registers or files an issue. `registry_manager.py add` takes the title only from `--title-from <check-all-results.tsv>`, which `check-all.sh` fills, and `--title` is gone. `scan --add`, `search`, `create` and the `check-all` duplicate branch register through that one procedure, and `create` files through `gh api --input` with a request file the Write tool writes. Before, a title holding `"$(...)` or a backtick ran as a command.
