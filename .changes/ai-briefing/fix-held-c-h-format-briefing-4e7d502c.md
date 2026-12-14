---
bump: patch
---

### Fixed

- **Build pipeline names `lib/url-policy.js`'s role.** Its file-table row was empty; it now says the
  module holds the deck-link URL scheme allowlist and the validator's rule for links left out of
  reachability checks.
- **The emit gate resolves bundled logos.** The build-pipeline checkpoint table said the emitter
  fetches logos; it resolves bundled SVGs and never downloads one.
- **Generated `slides-data.js` says how review edits rebuild.** The slide-generation reference and
  the emitted file header said the file must not be hand-edited; they now say to add a provider in
  `PROVIDER_LOGOS` and that review edits rebuild with `node run.js --skip-emit` until the next emit
  overwrites them.
