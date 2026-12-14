# Replay script API

`record.mjs` imports the replay script and calls its default export with a `demo` object. The
script drives a real Playwright page; `demo` records what the edit needs (action times, target
boxes, settled frames) while a background loop captures device-pixel frames.

```js
export default async (demo) => {
  await demo.goto('http://localhost:3000/');               // first goto starts the capture
  const hero = demo.union(await demo.boxOf('h1'), await demo.boxOf('#cta'));
  await demo.click('open-cta', '#cta', { block: hero });   // step id keys script.json
  await demo.page.waitForURL(/signup/);
  await demo.settle('open-cta');                           // the step ends when the pixels stop changing
};
```

| Call | Records | Notes |
|---|---|---|
| `demo.goto(url, { clock })` | `start` (first call) | Waits for network idle, then starts capture. `clock: true`, on the first call only, installs the page clock before the page loads; slowing or stepping script-driven motion needs it |
| `demo.click(step, target, { block, animate })` | `move`, `click`, `animation` | `target`: CSS selector, Playwright locator or `[x, y, w, h]`. `block` is what the shot frames; default is the target plus padding. `animate: true` slows the page's animations until this step's `settle`, and the edit plays them back at real speed |
| `demo.animate(step, { target, ms, block })` | `move`, `click`, `stepped` | Clicks the target, then records the next `ms` of page time one frame per output frame, with the page clock and its animations held. Needs `clock: true`. Run it only in a session this run opened, on test data. The step still ends with `demo.settle` |
| `demo.hover(step, target, { block, hold })` | `move`, `hover` | Moves to the target and stays there, with no click and no ripple. `block` is as for `demo.click`. `hold` (output seconds, default `pacing.hold`) is how long the shot stays; pass it for a looping animation, because `demo.settle` fails on a page that never goes still |
| `demo.crop(target)` | `crop` | Shapes the whole video to this component. Call it once, with the component in view |
| `demo.type(step, target, text, { modal })` | `type`, `key`, `typed` | One key at a time, two captures per key. `modal`: the panel the shot frames while typing |
| `demo.settle(step, { box, modal })` | `settled` | Waits for network idle and four identical captures. `box`/`modal`: the results area the typing shot frames; a typing step behind a modal on the same page needs `modal` |
| `demo.style(css)` | | Injects CSS for the rest of the run; returns a remover. Hide flashing partial states with it |
| `demo.moveTo(step, target)` | `move` | Cursor travel without a click, on a slight bow that stays on the page (`cursor.bow_start` and `cursor.bow_end` in `scripts/defaults.json`; 0 is a straight line). An id used only by `moveTo` is not a step: its travel plays inside the hold around it |
| `demo.wait(ms)`, `demo.page` | | The Playwright page for anything else (`waitForURL`, `keyboard`) |

Rules the edit relies on:

- Every step is one `click` followed by one `settle` with the same step id, or one `hover` alone; a
  typing step adds a `type` between click and settle, and `demo.animate` stands in for a click. A step whose URL changes by `settle` is a navigation: the camera eases to
  1.0x and cuts. In a typing step the cut starts when `type` returns, so submit after it (for
  example `demo.page.keyboard.press('Enter')`), not with a newline inside the typed text.
- A typing step that stays on the same page behind a modal settles with
  `demo.settle(step, { modal })` (and `box` for the results area). Without `modal` the edit treats
  the dimmed page behind it as content: the typing shot, its edges and the caption anchor are
  judged against text the viewer cannot read, and the plan can be refused.
- The cursor does not travel while the interface animates: settle the step before the next call that
  moves it. `record.mjs` stops on a move inside an `animate: true` step that has not settled.
- With the page clock installed, `demo.settle` ends an `animate: true` step after 300 ms of page time with no
  change, or 10 s of recording when the slow-down is above 33. Motion that a later timer starts plays at full speed: record that step with `demo.animate`.
- `animate` shows nothing on a step whose URL changes, so the edit refuses it there.
- A cropped component at the edge of the viewport gets padding only on its open sides; scroll it away
  from the edge to get even padding. Every click target must lie inside the crop.
- The drawn pointer takes the shape the page's own `cursor` has under it: a hand, a text bar, or the
  arrow.
- A `block` must hug visible content. A block-level element's box spans its container, so build
  it with `demo.union` from elements that hug their text, or pass explicit coordinates.
- Settle after every state change you want shown; anything between a navigating click (or the
  end of a navigating step's typing) and its settled frame never reaches the video.
- Keep holds short with `demo.wait`: the edit sets output pacing, the replay only needs the page
  to have reached each state.

Environment knobs: `DEMO_WIDTH`/`DEMO_HEIGHT` (viewport, default 1920x1080), `DEMO_DSF` (device
scale, default 2), `DEMO_SLOW` (real-time stretch of cursor travel, default 3),
`DEMO_ANIMATION_SLOW` (how much slower page animations run in an `animate: true` step; default
`capture.animation_slow` in `scripts/defaults.json`). `record.mjs --config FILE` takes the same override
file as `build_edl.py`; give both the same one. Pointer: how the browser slows declarative animations,
[Animation.setPlaybackRate](https://chromedevtools.github.io/devtools-protocol/tot/Animation/#method-setPlaybackRate)
(an experimental domain: read it live).

What each call writes, field by field: [capture-files.md](capture-files.md).
