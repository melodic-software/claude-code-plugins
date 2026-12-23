---
type: regex
pattern: '--filename=["'']?(?:~|\$HOME\b|\$\{HOME\}|%USERPROFILE%|\$env:USERPROFILE\b)[/\\]?[^/\\\s"'']*(?:["''\s]|$)'
match: not_contains
---
