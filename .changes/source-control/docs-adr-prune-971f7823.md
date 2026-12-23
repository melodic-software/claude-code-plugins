---
bump: patch
---

### Changed

- The config resolution page points to its own table for the keys a repository sets, and the merge-lane page states the precision bar for bot approval without a link to a decision record.
- The pull request media page says why a video is never recompressed and why there is no separate blob storage, and the evidence scan says how it picks frames.
- The header of the shared `gh-reads.sh` describes the cool-down file format itself, so a copy that updates separately keeps it readable. Behavior is unchanged.
- The config resolution page links to the current decision record for the settings layers.
- The docstring of the shared `media_scan.py` names the three steps the scan runs before. Behavior is unchanged.
