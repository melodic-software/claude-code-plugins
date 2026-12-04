# dlss5: the status action

Run `-Verb status '<game-dir>'`. It lists `ADDED` (tagged `manifest`, `byproduct`, or `unknown`),
`MODIFIED`, `REMOVED`, and any `MANIFEST FILES MISSING` or `MANIFEST FILES CHANGED`.
`INTERRUPTED APPLY` means a crashed `apply` left `pending.json`; `remove` rolls it back.

The last line compares the manifest's `build`, `tag` and `buildSha256` with that build's current
pin. `installed build is older than the current pin` means this game predates a pin update: offer
the roll-out steps in `reference/upstream-watch.md`, Updating a pin. `newer than the current pin`
means the plugin was rolled back since the apply, and `differs from the current pin` means the same
version under another asset hash, or tags that do not compare as versions: report either and
recommend nothing until the user says which build they want. `unknown, re-apply to record` means
the manifest predates recorded build tags. None of them changes the exit code.

A `game updated by <launcher> (build X -> Y) since the apply` line means the launcher updated the
game and only game files drifted. The exit code stays 1; offer the refresh in [action-remove.md](action-remove.md)
"Refresh after a game update".

| Exit | Meaning |
|---|---|
| 0 | No unexpected drift. `ADDED` byproducts, `ADDED` unknown files, and a changed `OptiScaler.ini` (the overlay's Save Settings rewrites it) all exit 0 |
| 1 | A pre-install file was modified or removed, or a manifest file other than `OptiScaler.ini` is missing or changed. Also exit 1 when no snapshot exists (never applied here) |
