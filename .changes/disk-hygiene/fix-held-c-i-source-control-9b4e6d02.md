---
bump: patch
---

### Fixed

- **`setup check` states the right consequence of a hook that cannot launch.** With `node` missing
  or no bash found, setup told the user every call proceeds unguarded. It now says the two
  `hygiene.py` engine-gate rows set `"onFailure": "block"` and points at the upstream hooks section
  for what that does on the user's client; every other guard row proceeds. The
  `su-missing-git-bash-fails-probe` eval grades the corrected sentence.
