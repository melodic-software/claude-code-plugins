---
bump: minor
---

### Added

- `/playwright:demo-video` takes `--local`: the same replay, render and checks, then it posts nothing and
  reports the MP4's path.
- `demo_attach_max_mb` (default 10): a video over it is not attached; the run reports its size, the limit
  and its path.
- With someone present and no fixed flow, `/playwright:demo-video` shows framed stills to pick from before
  it writes the replay script.
- Replay calls `demo.hover`, `demo.animate` and `demo.crop`, and `animate: true` on `demo.click`: hover
  steps, animations slowed or stepped frame by frame and played at real speed, and a frame cropped to one
  component. Real 4K output with `DEMO_DSF=4` and `--output-scale 2`.
- The drawn pointer travels on a slight bow and takes the shape of the page's own cursor.
- `/playwright:playwright` has a layout-shift recipe, lists the scripts behind each long frame, and says
  what an animation capture cannot see.
