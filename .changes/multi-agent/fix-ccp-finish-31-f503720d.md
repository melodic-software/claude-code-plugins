---
bump: patch
---

### Changed

- Fetch no benchmark board whose registry row is turned off, read a role map file given as a Windows drive path and let setup write to it, report `no-score-rows` for a leaderboard without scores, name the script that failed in its error, count finders correctly in the drift audit log, and list drift targets faster with exit code 0.
