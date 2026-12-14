---
bump: minor
---

### Added

- **`/testing:run-e2e` now fires on a worst-case request such as "do long names break it".** Its worst-case reference gains name, duration, touch, text-direction, image-fallback and tag-row cases, the cause in each reported finding, and a changing-digit-count signature that says tabular figures alone do not hold the width. The render geometry check now runs at the project's own breakpoints and under touch emulation.
