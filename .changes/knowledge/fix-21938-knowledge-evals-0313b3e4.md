---
bump: patch
---

### Fixed

- **`distill` reads a short PDF whole.** A PDF within the Read tool's whole-file page limit is read once with no `pages` range, and each chapter is written from that read. Only range reads need `pdftoppm` (poppler-utils), so a longer book without it stops and reports the missing tool. Before, every read used a range, so a short PDF failed on machines without poppler.
