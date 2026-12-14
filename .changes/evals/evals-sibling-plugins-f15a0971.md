---
bump: minor
---

### Added

- **`validate`: a case may load a sibling plugin**: when the plugin under evaluation is the suite's parent directory, `validate-cases.py` passes a relative `plugins` entry that climbs from the case to the plugin's parent and no further, and names a directory there with a plain name (letters, digits, `_`, `-`) that reaches `.claude-plugin/plugin.json` through no symlink. It still fails any other entry outside the plugin, including an absolute or symlinked one. Such a suite runs from the plugins' parent: `claude plugin eval <parent> --eval-dir <plugin>/<eval dir> --ablation none`.
