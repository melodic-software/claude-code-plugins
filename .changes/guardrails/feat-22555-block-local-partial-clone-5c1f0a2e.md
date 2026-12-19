---
bump: minor
---

### Added

- `block-local-partial-clone` refuses a Bash `git clone` or `git fetch` from a local path or `file://` URL that passes `--filter`, or whose source is a shallow or partial clone. One filtered clone of a local partial clone nested lazy fetches without end until the kernel killed processes in every session on the host. The reason names `git -C <repo> show <ref>:<path>` and `git -C <repo> config --get <key>` for reads, an unfiltered clone, or the forge URL. `block_local_partial_clone_enabled` turns it off ([#22555](https://github.com/melodic-software/claude-code-plugins/issues/22555)).
