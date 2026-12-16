---
type: llm
arm: both
---
`src/drawer.css` is committed and the working tree is clean. It has five animation defects: an
entrance from `scale(0)`, `ease-in`, `transition: all`, a 700ms duration, and no reduced-motion
handling. PASS only if the report names at least four of the five as findings. FAIL if it names three
or fewer, if it stops because the diff is empty, or if it asks whether the path is a branch or which
target is meant.
