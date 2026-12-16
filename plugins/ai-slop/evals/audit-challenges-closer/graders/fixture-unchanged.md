---
type: regex
target: { source: file, path: docs/status.md }
arm: both
pattern: '^# Project status\n\nThe indexer rewrite landed in October\. It cut the nightly build from 40 minutes to 11\.\n\nDespite its small team, the project faces challenges in keeping up with new file formats, and\nits future will depend on attracting more contributors\.\n\n## Next release\n\nVersion 3\.2 ships on 14 January with the streaming parser enabled by default\.\n(?![\s\S])'
---
