---
bump: minor
---

### Added

- `visualize` renders Mermaid on a local page without `mmdc`. `lib/mermaid-inline.mjs install` stores one pinned Mermaid browser bundle in the plugin data directory, refusing bytes whose hash is not the pinned one. `embed` checks that hash again, then writes the page with the bundle inline, so the page renders offline and loads nothing from the network. A missing or changed bundle writes no page, and the reply carries the Mermaid source as before. `mmdc` stays the optional path to static SVG.
