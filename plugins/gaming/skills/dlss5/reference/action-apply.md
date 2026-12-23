# dlss5: the apply action

1. Run the whole `assess` action. Stop on verdict `refused`, `not-a-candidate` or `unknown` (an
   anti-cheat status of `unknown` is not a stop; it runs the review). When
   `acknowledgementRequired` is true, run the anti-cheat review in [action-assess.md](action-assess.md); stop unless the user typed
   the name.
2. Pick the proxy: the preset's `proxy` when `freeProxies` lists it, else `freeProxies` with
   `dxgi.dll` first; for an Xbox app game, `winmm.dll` first (`reference/launchers.md`). Cyberpunk
   2077 uses `dxgi.dll`, never `dbghelp.dll`: its `bin\x64\dbghelp.dll` is a stock game file.
3. `preset.key` null in the assess JSON (no per-game preset): offer the research step below before
   applying with the bases alone. The user may decline; that is a valid apply.
4. Confirm. Show the resolved absolute game directory (`gameDir` from the assess JSON), the
   launcher, the build and its tag (`wilsjo2` unless the user chose the `dagherbou` fallback; the
   tag from that build's `.provisioned.json` under the data directory's `builds` folder, which is
   what apply installs). When that file is unavailable (for example, working from pasted output),
   do not name a tag as the one that will install: show the SKILL.md "Volatile specifics" pin
   labeled as the current pin, not the provisioned tag, and ask the user for the provisioned tag
   (the `.provisioned.json` contents) before confirming. Then show the
   proxy name, the `assess` verdict, the anti-cheat status
   (and, when acknowledged, the typed name), and the preset: its key (or "bases only"), and each
   ini key as `[Section] Key=Value` with its source and its `why`. Then ask for an explicit yes.
   The typed game name is the risk acknowledgement, not this confirmation; ask for both. One
   confirmation covers one game; never batch several games under one yes.
5. Run `-Verb apply '<game-dir>' -Build <build> -Proxy <proxy>`, plus `-Preset <key>` when
   `preset.key` is not null, plus the four acknowledgement parameters when the review ran. The
   script rereads every anti-cheat source and refuses before any write on: an existing manifest
   (`remove` first), no `*.exe`, a `WindowsApps` path, every `*.exe` 32-bit (not a candidate),
   over 2000 files, no upscaler DLL (not a candidate), a preset key off the allow-list or allow-listed only for another build,
   `AutoCapture` in a preset, a value of the wrong type, one hotkey bound to two actions, a
   destination
   collision, a missing build file (run `/gaming:setup apply`), a refused runtime DLL, an
   anti-cheat status other than `none-disclosed` without a matching acknowledgement, or a folder
   its write probe cannot write. Report a refusal as is; never route around it.
6. Print the setup guide: the preset's `manual` lines from the apply output, numbered, under the
   game's title. These are the settings the script cannot write. With no preset, point to the
   baseline in `reference/tuning-guide.md`.
7. Add the game's row to `LEDGER.md` in the data directory (see SKILL.md "Ledger").
8. Tell the user how to confirm it runs: launch the game on DX12, enable Neural Rendering in the
   overlay after the game has loaded, then look for `DLSS-NR cost` lines in
   `<game-dir>\OptiScaler.log`. The overlay key is Insert unless the preset sets
   `[Menu] ShortcutKey`; then name that key, here and wherever a preset's `manual` line says
   Insert. Name the Neural Rendering toggle key too when `[DlssNr] ToggleKey` is set.

## Research a preset (no preset matched)

1. Start from the `assess` JSON: `upscalers`, `dx12` (`null` is unknown, not DX11; read the
   game's API from a trusted source then), `steamAppId`, and the engine the path suggests.
2. Read only the trusted sources in the "Per-game config sources" table of
   `reference/candidate-selection.md`: the OptiScaler wiki's per-game page, the forks' README and
   `INSTALL-DLSSNR.md` game notes, and the fork issue trackers (one user's values each). Never use
   a source that table marks untrusted, such as FlashAust-authored guide issues or SEO mod sites.
   Never apply an NGX registry edit.
3. Sort each finding. An ini key on the allow-list in `reference/presets.md` with a trusted source
   goes in `ini`, with its condition in `why`. An in-game setting goes in `manual`. A claim with
   conflicting reports stays out, or goes in `manual` as "try either" with both sources.
4. Write `presets\<key>.json` in the data directory in the format of `reference/presets.md`, with <!-- portability-ok: Windows path, not a shell regex -->
   a `match` on the `steamAppId` when `assess` reported one, else on the game's `*.exe` name in
   the exe directory (`match.exe`), each source's URL and today's date, and a `recheck`. Rerun
   `assess` and confirm it reports the preset with no `presetError`.
5. Note in the ledger row that the preset is local and was researched today.
6. When the preset would help other users, suggest an issue on this plugin's repository carrying
   the file and its sources, so it can ship after review (`reference/presets.md`, Community
   presets).
