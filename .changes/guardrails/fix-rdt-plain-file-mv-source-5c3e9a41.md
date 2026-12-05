---
bump: patch
---

### Changed

- block-root-delete-target judges an `mv` source that resolves at hook time to an existing regular file the way it judges a non-recursive `rm` of that file, so moving one file out of another checkout, such as `mv <other checkout>/README.md <other checkout>/.work/README.md` or the same move through a variable bound to a literal earlier in the command, no longer asks with a reason that calls it a recursive delete. A directory, glob, symlink or junction, missing or `.git` source still asks, as do a source under `~/.claude`, a `block_root_delete_target_protected_trees` entry or another session's scratchpad, a destination left with an unresolved variable, and a `-t` move or one `xargs` or `parallel` feeds.
