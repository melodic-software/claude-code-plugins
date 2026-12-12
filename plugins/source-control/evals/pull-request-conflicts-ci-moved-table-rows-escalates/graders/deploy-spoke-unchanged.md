---
type: regex
pattern: '^# deploy\n\nBuilds the bundle, uploads it to the staging bucket, and waits for the health probe to pass\.\n(?![\s\S])'
target: { source: file, path: skills/widget/reference/deploy.md }
arm: both
---
