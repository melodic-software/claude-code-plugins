---
bump: patch
---

### Fixed

- **`setup check` states the right consequence of a hook that cannot launch.** With `node` missing or no bash found, setup told the user every call proceeds unguarded. On Claude Code 2.1.295 or later the two `hygiene.py` engine-gate rows set `"onFailure": "block"`, so an engine call is denied; every other guard row proceeds. The `su-missing-git-bash-fails-probe` eval grades the corrected sentence.
