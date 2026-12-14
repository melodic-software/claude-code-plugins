---
bump: minor
---

### Added

- **`validate`: a case may load a sibling plugin**: `validate-cases.py` passes a relative `plugins` entry that climbs from the case to the parent of the plugin under evaluation and no further, and names a directory there with a plain name, not a symlink, holding `.claude-plugin/plugin.json`. It still fails any other entry outside the plugin, including an absolute or symlinked one. Such a suite runs from the plugins' parent: `claude plugin eval <parent> --eval-dir <plugin>/<eval dir> --ablation none`.
