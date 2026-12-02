# dlss5: the tune action

The fork's in-game overlay (Insert) is the tuning surface, and its Save Settings rewrites
`OptiScaler.ini`, which `status` already treats as expected. Start from the game's preset: read
`preset` from `manifest.json` in the game's state folder (or from `assess` before an apply), and
print its `manual` lines as the setup guide. Then walk the user through
`reference/tuning-guide.md`: the baseline first, then one change at a time. When the user is happy
and has pressed Save Settings, offer `capture` to keep the result. A hotkey or picture default the
user wants in every game belongs in the local base, `presets\_base.json` in the data directory; <!-- portability-ok: Windows path, not a shell regex -->
offer to write it there (hotkeys: `reference/presets.md`). If the user wants an ini edit instead,
make it with the game closed. `[DlssNr] AutoCapture` stays `false`. Record what changed in the
ledger row's ini deltas and visual verdict columns.
