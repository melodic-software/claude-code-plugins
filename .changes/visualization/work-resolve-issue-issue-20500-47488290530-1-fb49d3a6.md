---
bump: minor
---

### Changed

- `/visualization:visualize` no longer publishes a claude.ai Artifact under the default `medium` of `auto`. When auto decides a page is warranted, it writes a self-contained local HTML file, whether or not the Artifact surface is available. Publishing is now an opt-in: pass `artifact` as the argument or set this plugin's `medium` option to `artifact` or `hosted`. Those settings behave as before: publish when the surface is available, else a local file, else the terminal. The `/design` canvas offer, which publishes, is made only under a publishing medium.

### Fixed

- The visualize skill's untrusted-content rule (a pull-request diff, fetched content, or another repository's files stay terminal fences) no longer names a future helper wiring, and its ClaudeDesign routing no longer says "as today".
