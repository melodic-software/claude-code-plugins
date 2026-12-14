---
bump: patch
---

### Fixed

- **`distill` reads a short PDF whole.** Phase 1.2 now says to read a PDF within the Read tool's whole-file page limit without a `pages` range, since only range reads need `pdftoppm` (poppler-utils); a longer book without it reports the missing tool. Before, every read used a range, so a short PDF failed on machines without poppler.
