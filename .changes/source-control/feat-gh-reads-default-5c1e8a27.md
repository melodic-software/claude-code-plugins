---
bump: minor
---

### Changed

- The plugin's bash scripts now send GitHub reads through `lib/gh-reads.sh` by default, on every bash host: each read gets a line in `${XDG_STATE_HOME:-~/.local/state}/source-control/gh-calls.log`, a repeated REST GET goes out with `If-None-Match` and replays its stored answer on a 304, and a rate-limited answer starts a cool-down during which reads exit 75 without calling GitHub. Writes, and every call on a bash older than 4 or with no writable state folder, still run plain `gh`. `SOURCE_CONTROL_GH=gh` opts out; any other `SOURCE_CONTROL_GH` command still overrides.
- `SOURCE_CONTROL_GH=gh` no longer warns when gh is missing from PATH; the script's own missing-gh message is the one printed.
