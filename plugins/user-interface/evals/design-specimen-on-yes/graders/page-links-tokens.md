---
type: regex
flags: i
target: { source: file, path: specimen/index.html }
arm: both
pattern: '^(?=[\s\S]*tokens\.css)(?=[\s\S]*var\((?:--(?:text|primary)\)|(?:--)?\$\{|["''`]\s*\+))'
---
