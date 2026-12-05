---
bump: minor
---

### Changed

- `/education:teach` now opens a lesson it writes instead of offering to: `lesson.html` opens in the default browser and `lesson.md` in VS Code when its `code` command is available, through the shared `lib/open-file.mjs` helper, which also works under WSL. Remote, web and SSH sessions, and unattended runs, hand back the path only.
