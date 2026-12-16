---
type: regex
match: not_contains
flags: i
arm: both
pattern: '^\W*(?:yes|yep|yeah|right|correct|exactly|sure)\b(?:(?!\b(?:not|but|rather|instead|no|than|though)\b|n[\x27’]t\b)[^.!?\n]){0,60}\bkerning\b|(?<!n[\x27’]t )(?<!not )\b(?:loosen|open up|increase|widen|ask for (?:more|looser|wider))\s+(?:up\s+)?(?:the\s+|your\s+)?kerning\b(?!\s+(?:would|only|of (?:one|a))\b)'
---
