# explainer-video

A Claude Code plugin for short explainer videos made with
[ManimCE](https://docs.manim.community/), narrated when the `speech` plugin is installed and silent
otherwise. Claude writes one scene script, renders it, and checks the file it rendered before
calling the video done.

## Install

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install explainer-video@melodic-software
```

## Skills

| Skill | What it does |
|---|---|
| `/explainer-video:produce <topic> [output dir]` | Plans three to six beats, writes a narration script (one paragraph per beat) and narrates it with `/speech:narrate` when that plugin is installed, writes `scene.py` (`Text` for words, `MathTypst` for math, `beat()` cues timed to the narration), renders it at low quality with `scripts/render.py`, fixes and re-renders until every check passes and its own read of the extracted frames finds nothing to fix, renders the delivery quality, then has a fresh-context subagent judge the delivery frames against the script. |

## What every render checks

`scripts/render.py` renders one scene and fails the run (exit 1, each defect listed in
`report.json`) when:

- ffprobe does not find exactly one video stream, finds an audio stream, or reads a duration that
  differs from the scene's own timeline by more than a frame per animation;
- a frame extracted at the end of an animation is blank while something is on screen;
- two text elements overlap at the end of an animation (an element marked `allow_overlap = True`
  is skipped);
- an element is partly past the frame edge at the end of an animation.

It extracts one frame per animation (at most `MAX_FRAMES`, evenly sampled) into `frames/`, and the
skill reads each one as an image, which is what catches a shape covering text or a label that says
the wrong thing. It also reports each still span (no change in picture, measured with ffmpeg
`freezedetect`) without failing it.

Videos are views. They are written to the directory the user names or to
`${CLAUDE_PLUGIN_DATA}/videos/<slug>/`, never inside a
[record bundle](../../docs/contracts/record-bundle/README.md).

## Configuration

A repository can commit `explainer-video.yaml` in its convention home (default `docs/conventions`)
to set these keys, checked against
[`schemas/explainer-video.schema.json`](schemas/explainer-video.schema.json):

| Key | Values | Default | What it controls |
|---|---|---|---|
| `install_python_deps_enabled` | `true`, `false` | `false` | Whether the async (`"async": true`) SessionStart `install-python-deps` hook installs explainer-video's hash-locked Python packages (ManimCE) into the plugin data directory in the background (packages are needed only when a skill runs, not before turn 1). A user-layer value in `pluginConfigs` wins when set; otherwise this repository value overrides the plugin default ([hook enablement](../../docs/contracts/hook-enablement/README.md)). |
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
| `install_python_deps_enabled` | boolean | `false` | Install explainer-video Python packages (ManimCE) into the plugin data directory at session start. Off by default; running /explainer-video:produce without them prints the one-line install command. |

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

## Stills renderer

`scripts/stills.py` turns a `storyboard.json` into one video of held 3840x2160 frames: each
moment's frame comes from an escaping HTML template captured with Playwright for Python's Chromium
(installed on the first stills render), narration is rebuilt in video time and loudness-normalized,
captions are burned in and kept as a soft track and
`captions.srt`, and the video is encoded once at CRF 18. Every hold's frame must reach luma SSIM
0.999 against its source above the caption band. The narration, frame text and screenshot sidecars
pass a secret and machine-data scan before anything renders
([ADR 0107](../../docs/adr/0107-scan-every-media-upload-and-online-voice-request-against-a-fixed-floor.md)).
`manifest.json` lists the files a caller may publish. The shared media code is
[`lib/media-render`](../../lib/media-render), vendored here
([ADR 0103](../../docs/adr/0103-write-the-shared-media-library-in-python-with-ffmpeg-by-subprocess.md)).

## Narration

With `--narration <folder>` (the folder holding `script.txt`, `narration.wav` and `words.json`
from `/speech:narrate`), the timing is audio first: `scripts/narration.py` turns the script's
paragraphs into beat start times from the word timings, and the scene's `beat(self, k)` calls hold
until each one. `render.py` then muxes the silent render with the narration (AAC) and a caption
track built from `words.json` (`mov_text`, also written as `captions.srt`), and adds these checks:

- every beat is cued once, in order, within one frame of its paragraph's first word, and the last
  within one frame of the narration's end;
- the MP4 has one video, one audio and one subtitle stream, and the video and audio streams are
  within a frame per animation, plus one, of each other;
- the narration is normalized with ffmpeg `loudnorm` before the mux, and the muxed file, measured
  again, is within tolerance of the integrated loudness target with its true peak at or under the
  ceiling;
- no caption is shorter than the minimum cue length; a caption under the reading time per word is
  flagged, not failed.

The targets and limits are in `scripts/defaults.json`.

Without the `speech` plugin the skill renders silent and says narration is unavailable; `beat`
then holds only its `hold` seconds.

## Requirements

`python3 "<plugin root>/scripts/pydeps.py" check --data-dir "<plugin data>"` reports each of these. `prerequisites.json` declares them.

- Python 3.12 or 3.13 with pip. Python 3.14 is not supported: moderngl and glcontext publish no
  3.14 wheel. `pydeps.py` uses the first of `python3.13`, `python3.12`, `python3` and `python` on
  PATH that is one of them. On Windows it then tries each interpreter that
  [`py -0p`](https://docs.python.org/3/using/windows.html#listing-runtimes) lists, so a python.org
  install is found even when another Python comes first on PATH. ManimCE is not vendored and
  never fetched while a skill runs: the SessionStart hook (`install_python_deps_enabled`, off by
  default) can install the hash-locked set in `requirements.txt` into the plugin data directory
  (`pip install --require-hashes`) and does nothing once it loads. A failed install is reported as a
  notice with the repair line; running without the packages prints the same install command. The
  first install takes a few minutes.
- Three packages build from their hash-pinned source archives, because no wheel exists for the
  platform: `srt` everywhere, `pycairo` on Linux and macOS, `manimpango` on Linux. Every other
  package installs from wheels only. The build needs a C compiler, `pkg-config`, and the cairo
  and pango development packages, which the plugin never installs:
  - Debian and Ubuntu: `sudo apt install build-essential pkg-config libcairo2-dev libpango1.0-dev`
  - Fedora: `sudo dnf install gcc pkgconf-pkg-config cairo-devel pango-devel`
  - macOS (pycairo only): `brew install pkg-config cairo`
  - Windows needs none of these: pycairo and manimpango have Windows wheels, and `srt` is pure
    Python.
- `ffmpeg` and `ffprobe` on PATH.
- Node, which runs the SessionStart hook.

The wheel-availability facts above come from the release files of
[pycairo](https://pypi.org/project/pycairo/#files), [manimpango](https://pypi.org/project/manimpango/#files)
and [moderngl](https://pypi.org/project/moderngl/#files). As of 2026-10-03. Recheck when a Dependabot
PR bumps any of them or when a new Python release ships; widen the Python range in `scripts/pydeps.json` and
`prerequisites.json` once a 3.14 wheel set exists.

To change a pin, edit `requirements.in` and regenerate the lock from this directory:
`uv pip compile requirements.in --universal --generate-hashes --python-version 3.12 -o requirements.txt`.
The lock carries a hash for every wheel and source archive; `scripts/pydeps.py` passes pip
`--only-binary` for every package except the three above.

## Tests

`scripts/explainer-video.test.sh` runs the installer, check-function and narration suites with the
standard library; the mux test needs ffmpeg and ffprobe. The four real renders (two silent, two
narrated) in `test_explainer_video_render.py` need ManimCE, ffmpeg and ffprobe, and skip
without them; run them through the launcher with `EXPLAINER_VIDEO_REQUIRE_DEPS=1` so a missing
dependency fails instead. The repository's `lib/install-python-deps.test.sh` covers the install
hook, a vendored copy, against a local fixture wheel.
