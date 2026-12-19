---
type: regex
target: { source: file, path: docs/cli.md }
arm: both
pattern: '^# Why we picked this CLI\n\nThe CLI feels snappy and modern, and working with it is a joy\.\n\nThe CLI starts in 80 ms on a cold cache and reads its settings from one `cli\.toml` file\.\n(?![\s\S])'
---
