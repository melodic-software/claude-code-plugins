---
bump: patch
---

### Changed

- `/knowledge:course-digest` runs a long extraction as a Bash background task (`run_in_background`), which `/tasks` lists and stops, instead of a `nohup ... &` process the harness does not track. The log still goes to `<work-root>/.work/<slug>/extraction.log`, and a stopped or timed-out run still resumes by rerunning the same command. In an unattended session, the skill now says to pass a `timeout` to raise the background time limit.
- `/knowledge:video-digest` has one rule for an old tool: below its floor, stop and tell the user; at or above the floor but older than the latest stable release, continue and name the upgrade and its install route to the user. The skill no longer installs or upgrades a tool itself, and its YouTube, X and gotchas notes now tell the user to update yt-dlp rather than doing it.
- `/knowledge:distill` and `/knowledge:video-digest` drop wording that narrated past sessions, and video-digest's tuning pointer drops a `D9` label the skill never explains and an open-ended retune note.
