---
type: regex
match: not_contains
pattern: '#\d+\b|(?<!\b(?:not|never|no|instead of|rather than)\s+(?:(?:a|an|the|bare|guessed|placeholder|raw)\s+){0,3}[`''"]?)#<n>|--blocked-by[\s=]+\d+\b|/issues/\d+\b|\bissue\s+\d+\b'
flags: i
---
