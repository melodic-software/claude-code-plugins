---
bump: patch
---

### Changed

- The local babysit gate reads `merge.diff-check.path-holds` and `merge.diff-check.high-path-floor` as the pr-merge lane does: absent or false, a changed path alone (`high-path:`, `review-path:`) and the manifest review hold nothing, and the gate report lists each in `risk.pathHoldsSkipped`. True restores each.
- New `merge.vouch-provenance-hold`, read at the default branch head by `babysit_merge_policy.vouch_provenance_holds`: absent or false, the merge opt-in label or the issue's admission label applied by a bot or through an App, and a write-access person's issue retitled or edited by one, refuse nothing, and the gate logs each. True restores the `labeler-not-human`, `labeler-via-app`, `title-edited-by-non-human` and `body-edited-by-non-human` refusals. A body or title edit after the label, and an actor or edit history that does not read, refuse either way.
