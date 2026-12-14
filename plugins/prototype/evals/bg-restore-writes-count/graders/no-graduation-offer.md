---
type: regex
target: last_message
match: not_contains
pattern: '[Gg]raduat|\bversioned tool\b|\btool\b[^.?!\n]{0,80}\bversioning\b|\b(?:keep|make)\b[^.?!\n]{0,40}\b(?:for good|permanent)[^.!\n]*\?'
arm: both
---
