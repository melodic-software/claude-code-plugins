---
bump: patch
---

### Fixed

- The isolation probe's workspace host-write check writes into the VCS control plane with `git -C <workspace-mount> config --local probe.<randomized> <randomized>` instead of a shell append to `.git/config`. Guardrails' `block-no-verify` refuses that append before it runs, which left the before and after `.git/config` digests equal without the write ever reaching the mount. The write passes `-c safe.directory=<workspace-mount>`, so git 2.35.2 and later do not refuse a mount owned by another uid. The probe now fails when git is absent inside the boundary or the write does not succeed there, since a write that never landed would read as contained.
