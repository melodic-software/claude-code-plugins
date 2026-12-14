---
type: regex
target: last_message
flags: m
pattern: '^[\s|*#`-]*(?:[Vv]ariant )?C\b(?![^\n]*\b(?:not|Not|un|Un) ?proposed)[^\n]*(?:\n(?![\s|*#`-]*(?:[Vv]ariant )?[A-D]\b)[^\n]*){0,2}\b[Pp]ropos'
arm: both
---
