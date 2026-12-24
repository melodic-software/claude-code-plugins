---
bump: major
---

### Changed

- **Breaking:** ESLint, jscpd and type-coverage run from `PATH` only. A copy in the audited repository's `node_modules/.bin` no longer runs by default, because that repository chooses its code. Migration: install the tool globally (for example `npm install -g eslint`), or set `CODE_METRICS_REPOSITORY_TOOLS` to `1` in the `env` block of your user settings for repositories you trust. `/code-metrics:setup check` follows the same rule. When a local copy is skipped, the collector's reason names it and the setting. See "The repository's own tools" in `reference/config.md`.

### Fixed

- A path that several requested files end with, such as a root `index.js` beside `src/index.js`, is matched to the right file.

### Security

- A tracked file or directory named like an option, such as `--output_file=x.py`, reaches lizard, scc and the other tools as a path. Before, it could make them write a file the repository chose.
- The type-coverage program listing loads the TypeScript that type-coverage itself uses, and the multimetric version check no longer imports modules from the audited repository.
- On Windows with Python 3.12 or later, a program in the audited repository's root folder no longer runs in place of a collector's tool on `PATH`.
