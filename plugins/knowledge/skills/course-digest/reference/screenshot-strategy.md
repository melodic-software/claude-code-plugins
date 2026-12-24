# Screenshot Strategy

When and how to capture visual content from course videos.

## When to capture

Screenshots add value only when visual content provides information beyond the transcript. Transcript already captures everything the instructor says, so screenshots should capture what they show.

### Always capture

- **Code on screen**: IDE, editor, terminal showing code that the transcript describes but doesn't fully dictate
- **Architecture diagrams**: visual representations of system design, data flow, dependency graphs
- **Slide content with visual elements**: charts, tables, comparison matrices, flowcharts
- **Test output**: terminal showing test results (pass/fail counts, error messages)
- **File/project structure**: solution explorer, directory trees shown on screen

### Never capture

- **Talking head (full screen)**: the instructor speaking to camera with no visual aids
- **Title slides**: "Section 3: Testing" type slides (the title is in the transcript and course structure)
- **Sponsor/promo segments**: course platform branding, ads

### Judgment calls

- **Slides with text only**: capture if text is structured (bullet points, tables) and not fully read aloud
- **Browser/UI demos**: capture if visual layout matters; skip if transcript describes the interaction
- **Configuration files**: capture if file content is complex; skip if instructor reads it line by line
- **Near-duplicate frames**: same code with minor cursor movement. Keep only the most complete version

## Proven extraction pipeline (primary method)

Uses ffmpeg to extract frames directly from the HLS video stream, with no browser rendering, no CORS, and no shadow DOM. The commands below use Dometrain's values: a `mux-player` element and no Referer header, since the Dometrain course config sets no referer. The player selector comes from the adapter's `platformConfig.videoPlayerSelector`. On a platform whose course config sets `platformConfig.referer`, add `-headers "Referer: <referer>"` before `-i`. Substitute both from the adapter and course config you are working on.

### The three-step approach

```text
1. ffmpeg scene detection (threshold 0.1) → candidate frames
2. Classification from capture type and the dedup report (generate-manifests.js) → keep code/slides, drop talking-head and superseded near-duplicates
3. Manifest generation → auditable proof of what was captured
```

### Step 1: Get the HLS manifest URL

From lesson page, extract `.m3u8` URL with JWT token:

```javascript
const player = document.querySelector('mux-player');
const hlsUrl = player?.src;  // Full URL with ?token=eyJ...
```

### Step 2: Scene detection with ffmpeg

```bash
ffmpeg -y \
  -user_agent "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36" \
  -i "HLS_URL_WITH_TOKEN" \
  -vf "select='gt(scene\,0.1)',scale=1280:-1" \
  -vsync vfr \
  screenshots/scene_%04d.png
```

### Step 3 (fallback): Interval capture

If scene detection yields fewer than 5 frames for a lesson longer than 5 minutes, fall back to interval capture:

```bash
ffmpeg -y \
  -user_agent "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36" \
  -i "HLS_URL_WITH_TOKEN" \
  -vf "fps=1/15,scale=1280:-1" \
  screenshots/interval_%04d.png
```

### Key ffmpeg parameters

- **`-user_agent`**: Required, because Mux rejects requests without a browser user-agent
- **`-headers "Referer: <referer>"`**: per platform; the extractor sends the course's `platformConfig.referer` from course.json, empty when unset (the Dometrain course config sets none)
- **`select='gt(scene\,0.1)'`**: Scene change threshold. 0.1 is the proven default
- **`-vsync vfr`**: Variable frame rate, which outputs only selected frames (required with `select`)
- **`scale=1280:-1`**: Downscale to 1280px wide (code is still fully legible at this size)
- Output is PNG (lossless, good for code/text readability)

## Empirical threshold calibration

Measured on a 30-minute code-heavy IDE screencast:

| Threshold | Frames | Result |
|---|---|---|
| 0.1 | 63 | Captures TDD phase transitions, code changes, dialog opens. ~2 frames/min. 100% useful content in sample |
| 0.2 | 2 | Misses almost everything, catching only very large visual changes |
| 0.3 | 0 | Catches nothing, because screencast transitions are too subtle |

**Recommendation: use 0.1 as the default.** Cliff between 0.1 and 0.2 is dramatic for screencast content because visual changes are incremental (typing, scrolling) rather than hard cuts.

### Why 0.1 works on overlay-heavy screencasts

Courses whose instructor uses on-screen phase overlays (colored banners marking a step change) get scene changes at exactly the right moments: the overlay changes when the code on screen has meaningfully changed.

### Caveat: instructor variability

Not all instructors use visual overlays. For courses without overlays:

- Scene detection at 0.1 will still catch IDE ↔ terminal ↔ slide transitions
- But within a sustained coding segment, it may only catch significant scrolls or file switches
- **Supplement with interval capture (fps=1/15)** for code-heavy lessons without overlays
- Expect more near-duplicates: the dedup phase flags them, and generate-manifests.js keeps only the last frame of each flagged run

Test on the first code-heavy lesson of any new course to calibrate before processing the rest.

## Classification (Step 2)

`generate-manifests.js` sets each frame's `type` and `keep` from the capture type and the dedup report (`classify-frames.js --phase dedup`), with no vision pass:

- A scene-detected frame is `code` and kept.
- An interval frame is `talking-head` and dropped when its lesson has only interval frames and most of them are duplicates (`classifyLesson` holds the thresholds).
- Any other interval frame is `slide`. In a run of frames flagged as duplicates only the last is kept, because a slide that builds up shows most at the end.

Phase 3 visual review reads what a kept frame shows (code, terminal output, diagrams, slides). Code stays legible at 1280px width, so 1920x1080 frames are not needed.

## Manifest generation (Step 3)

Generate a JSON manifest per lesson pairing frames with transcript context. This is the **proof of correctness**: anyone can audit it against the actual video.

```json
[
  {
    "file": "scene_0001.png",
    "timestamp": 15,
    "timestampEstimated": true,
    "type": "code",
    "description": null,
    "keep": true,
    "transcriptContext": "So my first step will be creating a solution..."
  }
]
```

**Manifest fields per frame (course-agnostic):**

- `file`: Frame filename
- `timestamp`: Estimated video timestamp in seconds
- `timestampEstimated`: `true` if linearly interpolated (scene frames), `false` if derived from extraction interval
- `type`: Classification category (`code`, `slide`, `talking-head`)
- `description`: One-line description (null until visual analysis fills it)
- `keep`: Boolean, true for unique valuable content, false for duplicates/talking-head
- `transcriptContext`: Nearest transcript segment text (paired by timestamp proximity)

## Empirical findings

Measured across a full code-heavy course extraction. Re-check any row that stops holding after an ffmpeg, Playwright, or platform-player upgrade, and record what changed:

| Finding | Details |
|---------|---------|
| **`-vsync vfr` must not be used with `fps` filter** | Drops all frames on static content (talking-head slides). Only use with `select` filter (scene detection) |
| **HLS JWT tokens expire mid-extraction** | Mux tokens are short-lived. Re-navigate to the lesson page before each extraction to get a fresh token |
| **`spawnSync` with args array, not `execSync`** | CRLF in `-headers` value breaks shell parsing on Windows. `spawnSync` bypasses the shell |
| **Fresh temp dir per Playwright run** | Stale persistent context profiles interfere with cookie injection. Use `course-extraction-${Date.now()}` |
| **`page.evaluate()` for shadow DOM detection** | `locator.isVisible()` fails on web components (mux-player). Use `document.querySelector()` via evaluate |
| **Dedup is perceptual-hash based** | `classify-frames.js --phase dedup` flags a frame as a likely duplicate when its perceptual hash is within `DEFAULT_MAX_HAMMING_DISTANCE` (in `@melodic/video-digestion/frames/dedup`) of the last kept frame of the same capture type (interval or scene) |
| **Scene threshold 0.1 is the only viable value** | 0.2 catches almost nothing for screencast content. The cliff is dramatic |
| **Timestamp estimation is approximate for scene frames** | Linear interpolation across video duration. Accurate for interval frames (fixed fps), approximate for scene-detected frames |

## File size management

- Scene detection at 0.1: ~63 frames for a 30-min lesson, ~22 MB total at 1280px
- Interval at 15s: ~120 frames for a 30-min lesson, ~40 MB total at 1280px
- After manifest curation (talking-head and superseded duplicate frames get `keep: false`): expect 70-90% retention for code lessons
- For a 67-lesson course: estimate 200-400 MB total with screenshots

Keep screenshots in `.gitignore`. They're generated artifacts, not source material. Manifest JSON and transcripts are the permanent records.
