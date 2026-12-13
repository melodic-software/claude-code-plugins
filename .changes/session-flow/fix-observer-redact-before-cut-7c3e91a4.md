---
bump: patch
---

### Fixed

- **`audit-sessions observer`: packet text is redacted before it is cut to length.** A secret that straddled the packet length limit kept an unredacted prefix the redactor no longer matched. `observer_extract.py` now keeps each transcript item whole while reading and cuts it only after redacting it.
- **`audit-sessions`: the Boundary section again opens with its native-suggestions gate.** It applies only when native suggestions resolved `on`, so the unattended withheld line is gated too.
