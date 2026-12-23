---
bump: patch
---

### Fixed

- The `fh-confirms-before-resume` eval case no longer counts a redaction such as `sed "s/…/<REDACTED>/g"` as a file write. Real redirects are still caught.
