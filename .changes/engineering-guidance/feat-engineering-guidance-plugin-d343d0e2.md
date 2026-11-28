---
bump: major
---

### Changed

- Renamed to `engineering-guidance`, with no alias for the earlier name. Install `engineering-guidance@<marketplace>` in its place.
- The plugin now ships no guidance or concept data. `/engineering-guidance:load` routes a problem, or named `area.topic` ids, by meaning over the org and subscribed printed guidance indexes the standards reader writes, and loads only the matched topic files.

### Added

- `/engineering-guidance:add` writes one position into its topic file in a guidance checkout the person names and opens a pull request there.
- `/engineering-guidance:check` and `scripts/check.mjs` check a guidance dir: `area.topic` ids unique, each topic file listed once and present, no frontmatter, no position in two files, files within 200 lines.

### Removed

- The `lookup` and `adopt` skills, the concept data and its lookup and adopt scripts, the JSON schema, the adopt probe, and the `source_bar` and `exclude` plugin options.
