# dlss5: the assess action

1. Run `-Verb assess '<game-dir>'`. It prints JSON:
   - `launcher` (Steam, Epic Games Launcher, EA app, Origin, Battle.net, GOG Galaxy, Ubisoft
     Connect, Xbox app, or `unknown`), `launcherSource`, `gameName`, and `discoveryGaps` (what
     launcher discovery could not read);
   - `verdict` (`refused`, `not-a-candidate`, `eligible`, `unknown`) and `refusals`;
   - `antiCheat`: `status` (`signals`, `unknown`, `none-disclosed`), `signals`, `unchecked`,
     `note`, `awacy` (the AreWeAntiCheatYet commit read and its matching entries) and `steam` (the
     store page read); plus `acknowledgementRequired`;
   - `upscalers` (each upscaler DLL found, with `family` DLSS, FSR or XeSS, and its version; the
     mod's own copies do not count), `proxyCollisions`, `freeProxies`, `steamAppId`;
   - `dx12` (`true`, `false`, or `null` for unknown), `bitness` (`64-bit`, `32-bit`, `mixed`,
     `unknown`) and `executables`: each exe's PE `machine`, `format`, `managed`, `dx12` and
     `dx12Basis`, read from its PE header and import tables
     (`reference/candidate-selection.md`, Bitness and DirectX 12);
   - `preset`: the effective preset, with each ini key's `source` (`shipped-base`, `shipped`,
     `local-base` or `local`). `preset.key` is the matching per-game preset, or null when only the
     bases apply. `presetError` names a preset file that failed validation; report it. A broken
     base makes every `apply` refuse, and a broken per-game file cannot be passed as `-Preset`,
     until the file is fixed;
   - `installedBuild`: null when the mod is not applied here, else the manifest's build against
     its current pin, as in `status`.
2. `refused`: the directory is under `WindowsApps`. Stop and say why
   (`reference/launchers.md`). Nothing clears this.
3. `not-a-candidate`: report each of `refusals`, then stop. No anti-cheat review or acknowledgement
   clears this verdict, and no flag skips it. The JSON still carries `antiCheat`: read its `status`
   before naming anything in the bullets below.
   - No upscaler: the game ships no DLSS, FSR 2+ or XeSS, so the **in-process OptiScaler route**
     has nothing to hook. Tell the user plainly. Wiki-listed upscaler mods remain another path
     (`reference/candidate-selection.md`). Never suggest bypassing or disabling an anti-cheat.
   - 32-bit: every exe is `PE32`, and NVIDIA ships no 32-bit NGX, so in-process OptiScaler NR cannot
     load in the game process. Tell the user plainly; an upscaler mod does not change this.
4. `unknown`: report why (no `*.exe`, or no free proxy name) and stop.
5. `eligible`: report the launcher, the game name and the anti-cheat status with every signal and
   every `unchecked` line. `none-disclosed` carries its `note`: say it means no kernel anti-cheat
   was disclosed, not that the game has none. For an online or co-op game, tell the user to play
   modded only solo or offline.
6. Done when the user has the launcher, one verdict, and the anti-cheat status with its signals
   and unchecked sources.

## Anti-cheat review (before an acknowledgement)

Run this when `apply` is requested and `acknowledgementRequired` is true. The default is still to
refuse; this review is how the user makes an informed call. Never disable, bypass, delete or tamper
with an anti-cheat, and never suggest doing so, a different proxy name, or `-Force` as a way past
it.

1. **Show what was found.** Every `signals` line and every `unchecked` line, verbatim. With
   launcher `unknown`, also show `discoveryGaps` and ask where the game came from: a Battle.net
   game with no Uninstall entry reads as `unknown`, and its EULA applies all the same. For a
   Battle.net title, show Blizzard EULA 1.C.i and 1.C.ii in full from
   `reference/anticheat-posture.md`. Link the title's PCGamingWiki page for the user to read.
2. **Research reported bans and blocks** for this title and each named anti-cheat, live:
   - the fork issue trackers: `gh search issues '<title>' --repo Dagherbou/OptiScaler_DLSSNR`,
     the same for `wilsjo2/OptiScaler-DLSSNR-PreSR-Multipass` and `optiscaler/OptiScaler`, each
     also with the anti-cheat's name;
   - the OptiScaler wiki: the title's page and its row in the compatibility list;
   - a targeted web search: `"<title>" OptiScaler ban`, `"<title>" <anti-cheat> dll ban`, and
     `"<title>" dxgi.dll anti-cheat`.

   Summarize in one paragraph: whether users report a block (the game will not start with the DLL)
   or a ban (the account was flagged), how recent, and on which build. Keep block and ban apart
   (`reference/anticheat-posture.md`). Say plainly when nothing was found; that is not safety. List
   every source URL.
3. **Ask.** Say that installing is at the user's own risk and can cost the account, and ask them
   to type the game's name, as `gameName` shows it, to go ahead. Anything else is a no. Never type
   it for them or infer it from an earlier message; a name typed before this review was shown is
   not the acknowledgement, so ask for it again.
4. Pass what they typed as `-AcceptAntiCheatRisk`, the summary as `-AntiCheatResearch`, the URLs
   as `-AntiCheatSources`, and the reviewed `antiCheat.reviewId` as `-AntiCheatReviewId`. The
   script refuses a name that does not match `gameName`, an acknowledgement without research or
   `https://` sources, and a review id that no longer matches: a signal that appeared after the
   review was never shown to the user. On that refusal, run `assess` and this review again.
