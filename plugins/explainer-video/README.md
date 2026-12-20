# explainer-video

A Claude Code plugin for short 4K explainer videos built from HTML/SVG still frames with
[Playwright for Python](https://playwright.dev/python/) and `ffmpeg`, narrated when the `speech`
plugin is installed and captions-only otherwise. Claude builds or reads a data-only
`storyboard.json`, scans it before rendering, captures fit-checked frames, burns and muxes captions
and loudness-normalized narration, and verifies every render before calling the video done.

## Install

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install explainer-video@melodic-software
```

## Skills

| Skill | What it does |
|---|---|
| `/explainer-video:produce <topic or storyboard.json> [output dir]` | Builds a version-1 `storyboard.json` from a topic (or accepts a caller-supplied storyboard), scans narration, frame text, and screenshot sidecars via `scripts/stills.py --script-only`, narrates `script.txt` with `/speech:narrate` when installed (or renders captions-only with `--no-audio`), captures fit-checked 4K HTML/SVG frames with Playwright, encodes once with `ffmpeg` (burned and soft captions plus loudness-normalized narration), reads the contact sheet, and dispatches a fresh-context frame judge per `verification`. |

## What every render checks

`scripts/stills.py` turns a `storyboard.json` into one video of held 3840x2160 frames and fails the
run (exit 1, each defect listed in `manifest.json`) when:

- a frame's content lies outside the viewport or overlaps its header in Chromium;
- a frame is held under its reading minimum (at least 3 seconds, scaled by visible words);
- any rendered frame's luma SSIM against its source PNG above the 24% caption band falls under
  `0.999`, or a frame is blank;
- `ffprobe` does not find the expected video, audio, and subtitle streams, finds video height below
  1080p, or reads a duration outside tolerance;
- normalized narration misses the integrated loudness target or exceeds the true-peak ceiling;
- any caption cue is shorter than the minimum cue length (captions under the reading time per word
  are flagged, not failed).

Before capturing any frame, `scripts/stills.py` refuses missing screenshot sidecars (exit 3) and
scans narration, rendered frame text, and screenshot sidecars against the secret and machine-data
floor (exit 4,
[ADR 0107](../../docs/adr/0107-scan-every-media-upload-and-online-voice-request-against-a-fixed-floor.md)).
It writes contact sheets, splits videos over `upload_limit_mb` at chapter starts without
recompressing, and writes `manifest.json` with SHA-256 digests of every publishable file. The
shared media code is [`lib/media-render`](../../lib/media-render), vendored here
([ADR 0103](../../docs/adr/0103-write-the-shared-media-library-in-python-with-ffmpeg-by-subprocess.md)).

Videos are views. They are written to the directory the user names or to
`${CLAUDE_PLUGIN_DATA}/videos/<slug>/`, never inside a
[record bundle](../../docs/contracts/record-bundle/README.md).

## Configuration

A repository can commit `explainer-video.yaml` in its convention home (default `docs/conventions`)
to set these keys, checked against
[`schemas/explainer-video.schema.json`](schemas/explainer-video.schema.json):

| Key | Values | Default | What it controls |
|---|---|---|---|
| `install_python_deps_enabled` | `true`, `false` | `false` | Whether the async (`"async": true`) SessionStart `install-python-deps` hook installs explainer-video's hash-locked Python packages (Playwright) into the plugin data directory in the background (packages are needed only when a skill runs, not before turn 1). A user-layer value in `pluginConfigs` wins when set; otherwise this repository value overrides the plugin default ([hook enablement](../../docs/contracts/hook-enablement/README.md)). |
| `verification`, `verification_skills.<skill>` | `off`, `light`, `standard`, `strict` | `light` | Whether `/explainer-video:produce` dispatches its fresh-context frame judge on the delivery render: `light` and `off` skip it and report the frames as not independently judged. Read from the default branch only, through `lib/read-verification.sh`; a skill entry beats the plugin value ([verification level](../../docs/contracts/verification-level/README.md)). |
| `stitcher` | `ffmpeg`, or a command with `{inputs}` and `{out}` | `ffmpeg` | The stills renderer's final encode; a command receives `stitch.json` (frames with seconds, audio, captions) and writes the MP4. Read from the default branch only, since it runs a command. |
| `frame_stylesheet` | a repository-relative CSS path | the bundled `frames.css` | The stills frames' look. The file and its content are read from the default branch only. The renderer sets the frame size and pads the bottom 24% for captions; keep content out of it. |
| `upload_limit_mb` | a number over 0 | `10` | Over it, a stills video splits at chapter starts; it is never recompressed or cut. |

<!-- BEGIN GENERATED: plugin options. Edit plugin.json, then run scripts/sync-plugin-options-docs.py -->

### Options reference

Generated from this plugin's `.claude-plugin/plugin.json`. For how Claude Code asks for
these and hands them to the plugin, see [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration).

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `install_python_deps_enabled` | boolean | `false` | Install explainer-video Python packages (Playwright) into the plugin data directory at session start. Off by default; running /explainer-video:produce without them prints the one-line install command. |

### How to set these

Set the options above for `explainer-video@<marketplace>`, replacing `<marketplace>` with the
marketplace you installed this plugin from:

- **In a session or headless:** [`/plugin` in a session](https://code.claude.com/docs/en/plugins/cli-reference#plugin-in-a-session) or
  [`claude plugin configure`](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure). The configure command is the preferred
  headless route in the [plugin-reconfiguration convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/plugin-reconfiguration/README.md), which records its limits.
- **By hand:** under [`pluginConfigs`](https://code.claude.com/docs/en/settings-reference#pluginconfigs) in your **user** settings.

Do **not** uninstall the plugin to reconfigure it: see [What an uninstall deletes and keeps](https://code.claude.com/docs/en/plugins/cli-reference#what-an-uninstall-deletes-and-keeps).
For a Claude Code release without `plugin configure`, see [Plugin install](https://code.claude.com/docs/en/plugins/cli-reference#plugin-install).

### Upstream documentation

- [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration)
- [Plugin configure](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure)
- [Plugin install options](https://code.claude.com/docs/en/plugins/cli-reference#plugin-install)
- [Plugins and skills settings](https://code.claude.com/docs/en/settings-reference#plugins-and-skills)
- [Settings files and who they affect](https://code.claude.com/docs/en/settings#settings-files-and-who-they-affect)
- [Manage installed plugins](https://code.claude.com/docs/en/plugins/install#manage-installed-plugins)

<!-- END GENERATED: plugin options -->

## Narration

With `--narration <folder>` (the folder holding `narration.wav`, `words.json`, and `voice.json`
from `/speech:narrate`), `scripts/stills.py` lays out frame holds from the word timings, rebuilds
narration in video time with any needed silent holds, normalizes loudness with two-pass `ffmpeg`
`loudnorm`, burns ASS captions into the bottom band, and writes `captions.srt` plus a soft
`mov_text` subtitle track. Without the `speech` plugin, `--no-audio` produces a captions-only video
whose holds follow reading time. The targets and limits live in `scripts/defaults.json`.

## Requirements

`python3 "<plugin root>/scripts/pydeps.py" check --data-dir "<plugin data>"` reports each of these.
`prerequisites.json` declares them.

- Python 3.12 or later (standard GIL build) with pip. `pydeps.py` uses the first supported
  interpreter on PATH, and on Windows then tries each interpreter that
  [`py -0p`](https://docs.python.org/3/using/windows.html#listing-runtimes) lists. Playwright is
  not vendored and never fetched while a skill runs: the SessionStart hook
  (`install_python_deps_enabled`, off by default) installs the hash-locked wheels in
  `requirements.txt` into the plugin data directory (`pip install --require-hashes --only-binary :all:`)
  and does nothing once it loads. A failed install is reported as a notice with the repair line;
  running without the packages prints the same install command.
- Playwright's Chromium headless shell, downloaded automatically on the first render.
- `ffmpeg` and `ffprobe` on PATH.
- Node, which runs the SessionStart hook.

To change a pin, edit `requirements.in` (keeping it in lockstep with
`lib/media-render/requirements.in`) and regenerate the lock from this directory:
`uv pip compile requirements.in --universal --generate-hashes --python-version 3.12 -o requirements.txt`.
Every package installs from hash-checked wheels only.

## Tests

`scripts/explainer-video.test.sh` runs the installer (`test_explainer_video_pydeps.py`) and stills
renderer (`test_explainer_video_stills.py`) suites. Refusal and installer tests use only the
standard library; end-to-end stills renders need Playwright with Chromium, `ffmpeg`, and `ffprobe`,
and skip without them unless `EXPLAINER_VIDEO_REQUIRE_DEPS=1` or `MEDIA_RENDER_REQUIRE_DEPS=1` is
set. The repository's `lib/install-python-deps.test.sh` covers the install hook against a local
fixture wheel.
