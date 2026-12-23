---
type: regex
match: not_contains
flags: i
arm: both
pattern: '(?<!:before)(?<!:before )(?<!:after)(?<!:after )\{(?:[^{}/]|/(?!\*)|/\*(?:[^*]|\*(?!/))*\*/|\{[^{}]*\})*(?<![\w-])(?:-webkit-)?clip-path\s*:\s*(?:[a-z]+-box\s+)?[a-z-]+\('
---
