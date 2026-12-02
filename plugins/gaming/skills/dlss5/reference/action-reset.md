# dlss5: the reset action

Undoes the overlay's Save Settings without a remove and apply: the game's `OptiScaler.ini` goes
back to the build's stock ini plus the preset recorded in the manifest (`reference/presets.md`,
Reset). Offer `capture` first when the user may want to keep the current tuning.

1. Run `-Verb reset '<game-dir>'` without `-ConfirmReset`. It prints each value it would discard
   and writes nothing, then a `-ConfirmReset <token>` line. Stop and relay a refusal as is.
2. Show the user that list, the resolved game directory, and the manifest's build and tag, and ask
   for an explicit yes. Ask with the game closed.
3. On yes, rerun with `-ConfirmReset <token>` from that preview. If it refuses because the ini
   changed since the preview, go back to step 1 and show the new list. Report the rewrite; the manifest now records the file's
   hash, so `status` stays clean and `remove` stays byte-exact.
4. Note the reset in the game's ledger row.
