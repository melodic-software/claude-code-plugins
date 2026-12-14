---
bump: patch
---

### Fixed

- **`babysit-prs`: both hold roles hold a lane merge by both names**: when `resolve-issue` lists no `labels-absent`, a closing issue holds a lane merge on the human-gated and owner-decision role labels under their mapped names and their defaults (`needs-human`, `needs-owner-decision`). A Work status holds it wherever the tracker seam holds one, besides the merge config's own `hold-states`: on the binding's `hold_states`, or, when the binding lists none, on the defaults and both mapped role names. A binding `hold_states` that cannot be read, or that the seam rejects, refuses the merge. The same names hold the capped-close and escalation re-reads. A tracker binding that cannot be read still refuses the merge with `closing-issue-holds-unresolved`. A `labels-absent` list that `resolve-issue` sets is used as written, with no role names added.
- **`babysit-prs`: an unset Work status leaves the hold to the labels**: a closing issue whose Work status is unset is held by any hold label, including one `models.issue-status` maps, as the tracker seam's autonomous frontier reads it. With the Work status set, a mapped label still holds nothing.
- **`babysit-prs`: `needs-human` holds a pull request under a human-gated remap**: the merge gate and adoption hold on the mapped human-gated label and on `needs-human`.
- **`babysit-prs`: a hold role label keeps a briefed filing out of spec**: a lanes App filing that carries either hold role label, by its mapped name, is not trusted as spec. A tracker binding that cannot be read leaves the brief unread. With `models.issue-status`, a filing whose Work status is a hold state is not trusted as spec either, and a Work status that cannot be read leaves the brief unread.
