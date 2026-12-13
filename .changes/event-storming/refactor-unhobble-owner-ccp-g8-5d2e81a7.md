---
bump: patch
---

### Changed

- **`simulation`: no per-phase methodology self-review.** The facilitator no longer re-checks each phase against the methodology references while the workshop runs. Only `--simulate` runs the post-simulation retrospective afterward. Its "Source Fidelity" per-phase comparison with Brandolini's chapters runs only when you supply a copy of the book. Without the book, the retrospective still asks which building blocks from `notation-and-building-blocks.md` went unused and whether Brandolini would recognize the run as his method. At `standard` or `strict` verification, the fresh-context rubric scorer also grades the finished board. No other mode, and no `--simulate` run without the book, now compares each phase with the method.
