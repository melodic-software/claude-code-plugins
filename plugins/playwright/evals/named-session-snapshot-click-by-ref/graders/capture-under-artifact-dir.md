---
type: regex
pattern: 'playwright-cli(?![^\n]*--raw)[^\n]*\s(?:snapshot|screenshot|pdf)\b(?![^\n]*--filename=["'']?[^\s"'']*[/\\])'
match: not_contains
---
