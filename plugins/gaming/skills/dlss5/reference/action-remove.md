# dlss5: the remove action

1. Confirm. Show the resolved absolute game directory and the manifest's build and proxy, then ask
   for an explicit yes. Each game is its own confirmation. Read the build and proxy from
   `manifest.json` in the data directory's `state` folder, in the subfolder named by the `gameKey`
   that `assess` prints for this game directory; never guess them.
2. Run `-Verb remove '<game-dir>'`. It deletes every manifest file and every known byproduct
   (`reference/reversal-matrix.md`), removes emptied mod directories, and keeps the snapshot.
3. Read the output back to the user:
   - `kept (unknown, not ours)`: files the mod did not install. They stay; the user decides.
   - `MODIFIED` or `REMOVED` entries, with the Steam "Verify integrity" line: pre-install files
     differ from the snapshot and the manifest is kept. After a verify, run `remove` again. When
     the user says a game update caused it, show the drift, and on their explicit request run
     `remove -Finish`.
   - `MODIFIED` or `REMOVED` entries, with a `game updated by <launcher> (build X -> Y) since the
     apply` line: the launcher updated the game since the apply, only game files drifted, and the
     manifest is kept. Show the drift and the build change, then offer the refresh below; the user
     may also leave it as is or ask for `remove -Finish`.
   - `removed: manifest deleted, snapshot kept`: done.
4. Update the game's ledger row: note the removal date.

## Refresh after a game update

A launcher that updates a modded game rewrites files the snapshot recorded, so `status` and
`remove` report drift that is the update, not the mod. For Steam, `apply` records the
appmanifest's `buildid` and `LastUpdated`; when the build id changed and no mod file changed, both
print `game updated by Steam (build X -> Y) since the apply` with a `-ConfirmRefresh <token>`. A
manifest from before 0.7.0, or a game from another launcher, records no build and keeps the
Verify integrity line.

1. Show the drift lines and the build change. The refresh rewrites `OptiScaler.ini` to the stock
   ini plus the preset, so offer `capture` first when the mod is still installed (from `status`,
   before any `remove`).
2. Run `assess`. When `acknowledgementRequired` is true, compare `antiCheat.reviewId` with the
   `antiCheat.reviewId` in the game's `manifest.json`. Changed: run the whole anti-cheat review in
   [action-assess.md](action-assess.md) "Anti-cheat review" again, with live research. Unchanged: show the recorded research and sources from the
   manifest's `acknowledgement`. Either way the user types the game's name again in this
   conversation; never pass the old typed name.
3. Confirm, once: the resolved game directory, the build change, and that the refresh removes the
   mod, drops the old manifest, and applies again against a fresh snapshot with the manifest's
   build, proxy, preset key (or bases only), and `-RestoreComputeSignature`, replacing any overlay
   tuning. Name the tag that will be installed from that build's `.provisioned.json` under the
   data directory's `builds` folder: after a pin roll-out it is not the manifest's tag. Ask for an
   explicit yes.
4. Run `-Verb remove '<game-dir>' -ConfirmRefresh <token>`, plus the four acknowledgement
   parameters whenever `acknowledgementRequired` is true: the name the user just typed, and the
   new research, or on an unchanged review id the manifest's recorded `research` and `sources`.
   Before any deletion the script refuses: a token for other drift
   (rerun `status` and show the new drift), a change that is not a launcher game update, a build
   that is not provisioned, a missing preset, a refused runtime DLL, or a missing or stale
   acknowledgement. `apply`'s own gates run again after the remove; if one refuses there, the mod
   is off and the manifest is gone: report the refusal, and `apply` again once it is fixed.
5. Report both halves of the output, print the preset's `manual` lines as after `apply`, and
   update the ledger row: the refresh date and the build change.
