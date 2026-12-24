---
bump: patch
---

### Changed

- `/session-flow:handoff` and `/session-flow:continue-in-background` no longer ask the retired
  `plugin-profiles` plugin for a launch command or a restore entry. `--settings-file` and
  `--start-command` still take any settings file and start command, and a handoff saved earlier with a
  profile command still opens.
