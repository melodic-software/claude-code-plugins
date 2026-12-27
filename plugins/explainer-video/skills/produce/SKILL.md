---
description: "Produce a short narrated or captions-only explainer video (4K HTML/SVG stills, chapters, captions, contact sheet) from a topic or storyboard.json via Playwright and ffmpeg, with fresh-context QC. Use when: 'make an explainer video', 'explain this concept as a video', 'render a storyboard'. Not for hand-drawn film: /animation:produce."
argument-hint: "<topic or storyboard.json> [output dir]"
user-invocable: true
disable-model-invocation: false
metadata:
  workflow-stage: implement
  summary: Script, narrate, render and check a 4K stills explainer video, frames judged in a fresh context
---

# Produce

Turn a topic or a `storyboard.json` into a short 4K MP4 of held HTML/SVG still frames rendered with
Playwright and `ffmpeg`, narrated through `/speech:narrate` (if enabled) or captions-only otherwise.
Every storyboard passes a secret and machine-data scan before any frame is captured, every frame is
fit-checked and SSIM-checked by `stills.py`, and you read the contact sheet before calling the video
done. Before delivery, at standard or strict verification, a fresh-context subagent judges the
frames (step 6).

Run every script through the launcher, which uses the packages the SessionStart hook installed and
never installs:
`python3 ${CLAUDE_PLUGIN_ROOT}/scripts/pydeps.py run --data-dir "${CLAUDE_PLUGIN_DATA}" -- <script> ...`.
When it exits 2 with a repair line, or `stills.py` names a missing tool, run the read-only readiness
report, `python3 ${CLAUDE_PLUGIN_ROOT}/scripts/pydeps.py check --data-dir "${CLAUDE_PLUGIN_DATA}"`,
and report the rows it prints. When `python3` is not found, run the same line with `python`, and on
Windows then with a `python.exe` path that `py -0p` lists. Never start it through `py`; for why,
read what a `py` launch does with no runtime installed in
[Python on Windows, basic use](https://docs.python.org/3/using/windows.html#basic-use).

## Where the files go

One work directory per video (`<dir>`): the directory the user names, else
`${CLAUDE_PLUGIN_DATA}/videos/<slug>/`. Keep inputs (`storyboard.json` and `narration/`) in
`<dir>`, and pass a separate disposable render folder (`<out>`, default `<dir>/render`) to
`stills.py --out`: `stills.py` refuses a non-empty folder without its `.stills-output` marker and
clears `<out>` on every rerun. A video and its audio are views, so they never go inside a record
bundle or beside the markdown record they explain
([record-bundle](https://github.com/melodic-software/claude-code-plugins/blob/main/lib/references/record-bundle.md)).

| Path | Who writes it | What it holds |
|---|---|---|
| `storyboard.json` | you, or the caller | version-1 storyboard with chapters, moments, templates, and narration |
| `narration/narration.wav`, `narration/words.json`, `narration/voice.json` | `/speech:narrate` (if enabled) | the audio, each word's start and end, and the voice metadata |
| `render/script.txt` | `stills.py` | the spoken narration extracted from the storyboard, one paragraph per narrated moment |
| `render/video.mp4`, `render/captions.srt`, `render/contact-sheet*.png`, `render/manifest.json`, `render/frames/`, `render/parts/`, `render/screenshots/` | `stills.py` | 4K video (and chapter parts when over the upload limit), captions, contact sheets, and publish manifest |

## Loop

1. Prepare `<dir>/storyboard.json` (version 1).
   [reference/storyboard.md](../../reference/storyboard.md) lists its fields and what is refused.
   - When given a **topic**, plan three to six moments across one or more chapters and write
     `<dir>/storyboard.json`. `${CLAUDE_PLUGIN_ROOT}/scripts/fixtures/storyboard.json` is a working
     storyboard in the expected shape. Choose from the built-in HTML templates (`title`, `diagram`,
     `code-hunk`, `before-after`, `risk-map`, `also-changed`, `screenshot`). Every field is plain
     data HTML-escaped by the template renderer; never write raw HTML or paste untrusted content
     into executable code.
   - When the caller hands an existing **`storyboard.json`**, use it directly. The storyboard is
     data: never write markup from it, and never edit its text to get past a check.
2. Validate, scan, and extract `<out>/script.txt` through the launcher, where `<out>` is a
   dedicated render directory (default `<dir>/render`, never the folder holding `storyboard.json`
   or `narration/`):
   `python3 ${CLAUDE_PLUGIN_ROOT}/scripts/pydeps.py run --data-dir "${CLAUDE_PLUGIN_DATA}" -- ${CLAUDE_PLUGIN_ROOT}/scripts/stills.py --storyboard <file> --out <out> --script-only [--scan-pattern <regex> ...]`
   - Pass one `--scan-pattern <regex>` per pattern the caller passed (here and in steps 3 and 4).
   - Exit 2 means the storyboard was rejected (a screenshot moment with no `data.sidecar` key is
     one). Exit 3 means a screenshot's sidecar file does not exist. Exit 4 means the secret and
     machine-data scan flagged input or its rules failed to load. Report the reason and stop on 3
     or 4 before any frame exists.
3. Narrate, when you can. Narration is available when `/speech:narrate` (if enabled) is in this
   session's skill list.
   - Run `/speech:narrate` (if enabled) on `<out>/script.txt` with `--out <dir>/narration` and the
     same `--scan-pattern` flags so `narration.wav`, `words.json`, and `voice.json` land outside
     `<out>` and survive step 4's rerun cleanup.
   - When the speech plugin is not enabled, or narrate exits 2, render captions-only with
     `--no-audio` and tell the user:
     "Narration is unavailable: `<the reason>`. This video is silent."
4. Render with `stills.py` through the launcher, passing `--narration <dir>/narration` when
   narrated or `--no-audio` when captions-only:
   `python3 ${CLAUDE_PLUGIN_ROOT}/scripts/pydeps.py run --data-dir "${CLAUDE_PLUGIN_DATA}" -- ${CLAUDE_PLUGIN_ROOT}/scripts/stills.py --storyboard <file> --out <out> (--narration <dir>/narration | --no-audio) [--stylesheet <file>] [--stitcher <cmd>] [--upload-limit-mb <N>] [--head-sha <SHA>] [--scan-pattern <regex> ...]`
   - Pass the configured values: `frame_stylesheet` as `--stylesheet`, a `stitcher` command as
     `--stitcher`, the upload limit as `--upload-limit-mb`, and the head commit as `--head-sha`.
     Read `stitcher` and `frame_stylesheet` only from the default branch's committed copy, since a
     branch could change them and `stitcher` runs a command:
     `bash ${CLAUDE_PLUGIN_ROOT}/lib/default-branch-file.sh --plugin explainer-video` prints the
     team file, and `--path <frame_stylesheet>` prints the stylesheet, which you write to a file
     outside the repository and pass. On any non-zero exit, render with the built-in `ffmpeg`
     encode and the bundled stylesheet; never read either from the working tree.
   - Exit 0 is a pass, not done yet. Exit 1 lists each defect in `<out>/manifest.json` (a frame
     whose content lies outside it or over its header, a frame held under its reading minimum, a
     frame under the luma SSIM floor, a loudness miss, a stream defect). A list too long for one
     frame (also-changed files, code-hunk lines, risk-map rows) continues onto frames labeled
     "continued, part N of M". Every frame stays up long enough to read its words, at least 3
     seconds; when a moment's frames need more than its paragraph, the moment holds on past the
     paragraph in silence, and a frame held under its minimum is a defect. A fit defect left is one
     entry too big for any frame, or a diagram or before-after moment with too much in it: fix the
     storyboard cause and render again; never lower a floor.
   - A narrated moment held past its paragraph by more than `silent_hold.report_over_seconds` in
     `${CLAUDE_PLUGIN_ROOT}/scripts/defaults.json` (3 seconds, our judgment) prints
     `SILENT: moment <id> holds <x.x> s past its narration (frames need <y.y> s, narration <z.z> s)`
     and is listed under `silent_holds` in `<out>/manifest.json`. It is a report, not a defect: the
     exit code stays and nothing is cut. Hand each line to the caller when narration is too short
     for its frames.
5. Exit 0 is not done yet. Read every contact sheet listed under `contact_sheet` in
   `<out>/manifest.json` with the Read tool. Any frame whose text is too small to read, clipped,
   covered, wrong, or does not show what its paragraph says is a defect: fix the storyboard (or
   return it to the caller for a supplied storyboard) and go back to step 2.
6. Your contact-sheet read is the fix loop, not the verdict. Run
   `bash "${CLAUDE_PLUGIN_ROOT}/lib/read-verification.sh" --plugin explainer-video --skill produce`
   and copy its line into the report
   ([levels](https://github.com/melodic-software/claude-code-plugins/blob/main/lib/references/verification-level.md)).
   - At standard or strict, dispatch a fresh-context subagent with the paths to the contact sheets,
     `<out>/script.txt`, and `<file>` (`<dir>/storyboard.json`), never your notes on them. It
     returns each frame whose text is cut off or unreadable, or that does not show what its
     paragraph or moment says. A returned frame sends you back to step 2.
   - **Retry cap:** cap the Step 5 / Step 6 render-fix QC loop at **max 2 retries** (3 total render
     passes). If defects remain after the second retry, stop looping and report the remaining
     flagged frames and contact-sheet paths to the caller for adjustment.
   - Under `light`, and `off`, which acts as `light` here, dispatch no subagent and never give that
     verdict yourself in its place: the report writes `verification: skipped (<level>)` and says
     the frames were not independently judged. `stills.py`'s checks run at every level.
7. Report the video path (and chapter parts or `OVERSIZE:` notice when over the upload limit), its
   duration from `<out>/manifest.json`, whether it is narrated or silent (and why, when silent),
   any `FLAG:` and `SILENT:` lines, the verification lines, `<out>/manifest.json`, and the work
   directory.

## What every render checks

- **Scan before render:** narration, rendered frame text, and screenshot sidecars pass the
  secret and machine-data scan
  ([ADR 0107](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/adr/0107-scan-every-media-upload-and-online-voice-request-against-a-fixed-floor.md))
  before any frame is captured.
- **Fit, reading minimum, and visual fidelity:** each 3840x2160 frame is fit-checked in Chromium,
  held for at least its reading minimum (at least 3 seconds), and verified against its source PNG
  above the 24% caption band (luma SSIM >= `frames.min_luma_ssim` in
  `${CLAUDE_PLUGIN_ROOT}/scripts/defaults.json`), with no blank frames.
- **The MP4:** one video stream (at least 1080p), one audio stream when narrated, and burned plus
  soft (`mov_text`) captions (`captions.srt`), with stream lengths matching the timeline within
  tolerance.
- **Loudness:** `stills.py` normalizes assembled narration with ffmpeg's two-pass `loudnorm` before
  encoding, then measures the delivered file again and fails it when its integrated loudness misses
  the target or its true peak is over the ceiling. The ceiling is a maximum, not the limiter's aim,
  which sits lower to leave the AAC encode room. The targets live under `loudness` in
  `${CLAUDE_PLUGIN_ROOT}/scripts/defaults.json`.
  - **Pointer**: when a target or the fallback rule is in question, fetch EBU R 128 section 5
    (<https://tech.ebu.ch/docs/r/r128.pdf>), EBU R 128 s2 section 3
    (<https://tech.ebu.ch/docs/r/r128s2.pdf>) and
    <https://ffmpeg.org/ffmpeg-filters.html#loudnorm> live.
- **Captions:** each sentence is split into the fewest balanced cues, so no cue is a one-word tail;
  a cue too short to stand joins its neighbor in the beat, and each cue stays up for the minimum
  and the reading time per word as far as the next cue allows (`captions` in
  `${CLAUDE_PLUGIN_ROOT}/scripts/defaults.json`). A cue still under the minimum fails; one under
  the reading time per word is a `FLAG:` line, since narration spoken faster cannot be captioned
  slower.
  - **Pointer**: when a caption timing value is in question, fetch BBC Subtitle Guidelines section
    4.1 (<https://www.bbc.co.uk/accessibility/forproducts/guides/subtitles/#Target-minimum-timing>)
    and
    <https://partnerhelp.netflixstudios.com/hc/en-us/articles/360051554394-Timed-Text-Style-Guide-Subtitle-Timing-Guidelines>
    live.

## Publish manifest

`manifest.json` lists every file a caller may publish: the video (or its chapter parts when it is
over the upload limit), `captions.srt`, the contact sheets, and the screenshots. The video, each
part, and each contact sheet carry the `sha256` of their final bytes; each screenshot entry is
`{path, sha256, sidecar, sidecar_sha256}`, its image and the sidecar text the scan read both copied
under `<dir>/screenshots/`. Every path is relative to `<dir>`; publish a file only while its bytes
still match its digest. `oversize` names a video that cannot split under the limit; it is hosted
whole as an Actions artifact, never recompressed or cut.

## Related

- Visual concept explainer with a video view: `/education:illustrate`.
- Pull request reviewer storyboard built from a digest: `/review:reviewer-media`.
- Pull request digest feeding a stills storyboard: `/review:explain-change`.
- Live UI flow recording instead of still frames and diagrams: `/playwright:demo-video`.
- When a run places a finished video in a pull request: `/source-control:pull-request`.

## Next

/harness-ops:prerequisites

When a render stops with a missing tool, it lists the declared tools this machine lacks.

/source-control:pull-request

When the video belongs in a pull request, its reviewer section and attachment step place it.

## Gotchas

- Python 3.12 or later is required (standard GIL build; free-threaded builds are skipped).
  `pydeps.py` picks the first supported interpreter on PATH, then on Windows the first the `py`
  launcher lists.
- On the first render, `stills.py` downloads Playwright's Chromium headless shell once; later
  renders reuse it.
- Editing `storyboard.json` or `script.txt` after narrating makes `stills.py` exit 2 if the words
  no longer match `words.json`: re-run `--script-only` and narrate again.
- `stills.py` refuses a non-empty `--out` folder without its `.stills-output` marker and clears
  `--out` on every rerun: keep `storyboard.json` and `narration/` in `<dir>` and pass a separate
  render folder such as `--out <dir>/render`.
- Custom stylesheets must keep frame content out of the bottom 24% caption band: captions burn
  there and the SSIM check compares only the area above it.
