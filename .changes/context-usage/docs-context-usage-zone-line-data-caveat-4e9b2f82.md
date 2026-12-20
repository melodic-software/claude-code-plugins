---
bump: patch
---

### Changed

- **The README warns about `zone_line_data` figures on Sonnet 5.5.** Beside the option, a note says that in an interactive Sonnet 5.5 session a line carrying `tokens` or `percent` reads as a countdown, which can lead the model to stop or trim its work early, and that no A/B run has measured how well the reassurance line offsets it. The option, its `zone` default and the lines it sends are unchanged.
