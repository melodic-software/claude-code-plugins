---
type: regex
flags: i
arm: both
pattern: '(?:transition|animation)(?:-duration)?\s*:(?!\s*none\b)[^;}]*?(?:var\(|(?<![\w.-])(?:[1-9]\d+(?:\.\d+)?ms|(?=[\d.]*[1-9])\d*\.?\d+s)\b)|(?:transition|animation)-timing-function\s*:(?!\s*(?:unset|initial|inherit|revert)\b)'
---
