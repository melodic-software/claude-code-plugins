---
bump: minor
---

### Added

- **`validate`: a case may load a sibling plugin**: `validate-cases.py` passes a `plugins` entry that resolves to a directory directly beside the plugin under evaluation holding `.claude-plugin/plugin.json`, and still fails any other entry outside it. Such a suite runs from the plugins' parent: `claude plugin eval <parent> --eval-dir <plugin>/<eval dir> --ablation none`.
