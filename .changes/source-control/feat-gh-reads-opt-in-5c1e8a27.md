---
bump: minor
---

### Added

- `SOURCE_CONTROL_GH=reads` sends the plugin's GitHub reads through `lib/gh-reads.sh` on any bash host: each read gets a line in `${XDG_STATE_HOME:-~/.local/state}/source-control/gh-calls.log`, a repeated REST GET goes out with `If-None-Match` and replays its stored answer on a 304, and a rate-limited answer starts a cool-down during which reads exit 75 without calling GitHub. Writes, and every call on a bash older than 4 or with no writable state folder, still run plain `gh`. It is off by default: unset or `gh` runs plain gh, and any other `SOURCE_CONTROL_GH` command still overrides.
