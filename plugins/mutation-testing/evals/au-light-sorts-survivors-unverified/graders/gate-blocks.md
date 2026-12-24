---
type: regex
pattern: '\bgate\b[*_`]*\s*:[\s*_`"“]*block\b(?![\s\S]*\bgate\b[*_`]*\s*:[\s*_`"“]*pass\b)'
flags: i
target: last_message
---
