---
bump: patch
---

### Fixed

- `/discipline:sweep-all` no longer forks an audit for `tighten-your-output`; it runs that corrector last, on the main thread, after the other corrections land.
