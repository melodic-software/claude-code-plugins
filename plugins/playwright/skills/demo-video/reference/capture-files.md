# Capture and edit-plan fields

The contract between `record.mjs`, `build_edl.py`, `produce.py` and `quality_control.py`. Times are in
seconds, positions and boxes (`[x, y, w, h]`) in CSS px of the page unless a row says otherwise. A key
marked optional is absent from a capture that does not use the feature, and the readers treat it as
off.

## `timeline.json` (written by `record.mjs`, read by the other three)

| Field | Meaning |
|---|---|
| `width`, `height` | Viewport size |
| `dsf` | Device scale: image px per CSS px in every frame |
| `slow` | The `DEMO_SLOW` factor of the recording; a record only, since travel is paced by the edit |
| `animation_slow` | Optional. How much slower page animations ran in an `animation` span; the edit divides those segments by it |
| `frames[]` | `file`, `t` (when the page looked like this), `t0` (when the shot began), `digest` |
| `frames[].progress` | Optional. On a stepped frame, each animation's progress at that frame (`finished` once it ended) |
| `events[]` | `name`, `t`, and `step` for an event that belongs to one |

| Event | Its fields |
|---|---|
| `start`, `end` | The part of the recording the video may show |
| `move` | `t1`, `from`, `to`, and `bow`: the signed offsets of the path's two handles as fractions of the travel. Without `bow` the path is straight |
| `click` | `x`, `y`, `box`, `block`, `url` |
| `hover` | `x`, `y`, `box`, `block`, `hold` (output seconds, or null for `pacing.hold`) |
| `type`, `key`, `typed` | `box`, `modal`, `text`; `ch` |
| `settled` | `url`, and the `box` and `modal` given to `demo.settle` |
| `animation` | `t` to `t1`: the span in which page animations ran slower |
| `stepped` | `fps`, `frames`: a run of frames from `t`, spaced 1/`fps` in page time |
| `cursor` | `kind`: the page's computed cursor under the pointer from `t` on |
| `crop` | `box`: the component that shapes the video |

## `edl.json` (written by `build_edl.py`, read by `produce.py` and `quality_control.py`)

| Field | Meaning |
|---|---|
| `width`, `height` | Output size in px; both even in a component crop |
| `output_scale` | Output px per page px at 1.0x |
| `crop` | The part of the page a component crop shows, or null for the whole page |
| `fps`, `dsf` | Output frame rate (`output.fps`), and the capture's device scale |
| `segments[]` | `src0`, `src1` (recording time), `out0`, `out1` (video time), `step`, `kind`. A `stepped` segment starts on an output frame and plays one capture per frame |
| `cursor.moves[]`, `cursor.clicks[]` | From the events of the same name |
| `cursor.kinds[]` | `t`, `kind`: the sprite follows the last one at or before the shown time |
| `camera[]`, `captions[]`, `audio[]` | Keyframes, pills and clips, with caption boxes in px of a 1.0-scale output |
| `config` | The resolved configuration, which quality control judges against |
