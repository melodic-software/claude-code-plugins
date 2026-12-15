---
bump: patch
---

### Fixed

- **`/user-interface:audit <concern>` keeps other concerns' defects out of its report.** A defect outside the concern you named no longer gets a row, list or note of its own. The verdict names its concern as one worth a later pass, with no file, value or fix, because that concern's rules were not read in this pass. A `removal` pass that keeps an animation because it hides a layout shift gives that shift as the reason for the Keep.
- **`audit`, `write-animation`, `write-css`, `design` and `setup` read the plugin's own files with the Read tool.** A read through a compound shell command could be denied, which left the skill without its defaults.
