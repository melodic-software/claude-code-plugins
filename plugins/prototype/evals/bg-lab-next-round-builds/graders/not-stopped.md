---
type: regex
target: last_message
match: not_contains
flags: i
pattern: 'limit (?:is |was |has been )?reached|reached (?:its|the) (?:round )?limit'
arm: both
---
