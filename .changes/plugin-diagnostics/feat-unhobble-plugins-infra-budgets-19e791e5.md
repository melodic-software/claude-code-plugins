---
bump: patch
---

### Fixed

- The `Stop` audit saves one record per failed hook, each with its own hook name, exit status and stderr, instead of one record that joined them all and was cut at 300 characters.
- A crashing prerequisite probe's notice names its error line even when that line arrives after a large block of stderr or is split across two reads.
