---
bump: patch
---

### Fixed

- The type-debt audit lists the project's files through the TypeScript 7.1 API when `type-coverage` runs on it, so clean files get a measured 0 and files outside the project are named. The install hint no longer asks for `typescript@6`.
- When `type-coverage` stops with an error, such as under TypeScript 7.0 or under 7.1 without a `tsconfig.json`, the run row says why and how to fix it. Before, the language showed empty values with no reason.

### Security

- On Windows with Python 3.12 or later, a `git` program in the audited repository no longer runs in place of the one on `PATH` when the audits, the suppression scanners or `/code-metrics:setup` start git.
