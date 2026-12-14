---
bump: patch
---

### Fixed

- **`babysit-prs`: both hold roles hold a lane merge by both names**: when `resolve-issue` lists no `labels-absent`, a closing issue holds a lane merge on the human-gated and owner-decision role labels under their mapped names and their defaults (`needs-human`, `needs-owner-decision`). When the merge config sets no `hold-states`, a Work status named for either mapped label holds it too. The same names hold the capped-close and escalation re-reads. A tracker binding that cannot be read still refuses the merge with `closing-issue-holds-unresolved`.
- **`babysit-prs`: `needs-human` holds a pull request under a human-gated remap**: the merge gate and adoption hold on the mapped human-gated label and on `needs-human`.
- **`babysit-prs`: a hold role label keeps a briefed filing out of spec**: a lanes App filing that carries either hold role label, by its mapped name, is not trusted as spec. A tracker binding that cannot be read leaves the brief unread.
