---
bump: patch
---

### Fixed

- **`generate`: the reference files agree on editing `slides-data.js`.** `slide-generation.md` no longer says the generated file must not be hand-edited, which contradicted `build-pipeline.md`: add a provider in `PROVIDER_LOGOS`, and review edits to `slides-data.js` rebuild with `node run.js --skip-emit` until the next emit overwrites them. The header `emit-slides-data.js` writes into `slides-data.js` says the same.
- **`generate`: stale pipeline facts corrected.** The emit row in `build-pipeline.md` says the emitter resolves bundled logos rather than fetching them, the `lib/url-policy.js` row names what the file does, and the bundled slug list drops the `firecrawl` row, which named no bundled asset.
