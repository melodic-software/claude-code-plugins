---
bump: patch
---

### Fixed

- **`/user-interface:audit <concern>` keeps other concerns' defects out of its report.** A defect outside the concern you named no longer gets a row, list or note of its own. The verdict names its concern as one worth a later pass, with no file, value or fix, because that concern's rules were not read in this pass. A `removal` pass that keeps an animation because it hides a layout shift gives that shift as the reason for the Keep.
- **`audit`, `write-animation`, `write-css`, `design` and `setup` read the plugin's own files with the Read tool.** A read through a compound shell command could be denied, which left the skill without its defaults.
- **The `audit-tree-motion-concern-only` eval grades a one-concern report by the same rule.** Its `motion-only` judge accepts a mention of any length that only names other areas, and fails a named non-motion defect, file, value or fix. It counts missing `prefers-reduced-motion` handling as a motion finding, and fails a report that leaves out the animation in `menu.css`.
