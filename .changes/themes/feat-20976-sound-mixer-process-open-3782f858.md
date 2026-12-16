---
bump: minor
---

### Changed

- The Windows sound mixer now receives commands over standard input through `$.process.open` (`send`/`read`/`close`) instead of polling a temporary `commands.txt` file, dropping `POLL_MS` file polling, `$.fs.write`, and the temporary directory.
- The themes plugin now requires Claude Code 2.1.336 or later (`engines["claude-code"]: ">=2.1.336"`), the first version that provides `$.process.open`.
