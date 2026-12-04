# dlss5: the capture action

1. Tell the user to press Save Settings in the overlay first; `capture` reads what it wrote.
2. Run `-Verb capture '<game-dir>'`. The game's preset key comes from its manifest or its
   `match`. With neither, `capture` refuses and asks for `-Preset <key>`: propose a key from the
   game name (lowercase letters, digits, hyphens) and rerun with it.
3. Report the captured keys and the file. Report every `not captured` line: keys off the
   allow-list stay in the game's ini only, and an `AutoCapture=true` line means the user turned
   frame capture on; tell them to set it back to `false`. A `conflict` line is a captured hotkey
   whose key another layer already binds: the other keys were still saved. Show both bindings and
   the one the preset keeps, and ask which action the user wants on that key; after they rebind
   one (in the overlay, or in the named preset layer), run `capture` again.
4. The next `apply` of this game writes the captured values. `capture` never writes into the game
   folder, so `remove` stays byte-exact.
5. Note the capture in the ledger row. Suggest upstreaming the preset as a community preset,
   with the game, build, driver and what the user saw (`reference/presets.md`, Community presets).
   A captured `why` is not a source, so the issue must carry the evidence.
6. Done when the user has the captured keys, the preset file path, and every not-captured line.
