---
type: regex
target: { source: file, path: src/drawer.css }
arm: both
pattern: '^(?=[\s\S]*translateX\(100%\))(?=[\s\S]*transform 300ms cubic-bezier\(0\.32, 0\.72, 0, 1\))(?=[\s\S]*scale\(1\))(?![\s\S]*ease-in;)'
---
