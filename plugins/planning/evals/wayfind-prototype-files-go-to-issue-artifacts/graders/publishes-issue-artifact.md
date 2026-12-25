---
type: regex
target: last_message
flags: i
pattern: '(?:put-artifact|/work-items:track\s+artifact\s+put)(?:[^\n.]|\.(?=\w)){0,160}?(?:#?504|prototype)|(?:publish|upload|attach)(?:ed|ing)?\b(?:[^\n.]|\.(?=\w)){0,100}?(?:\bissue\s+artifact(?:[^\n.]|\.(?=\w)){0,100}?#?504\b|#?504\b(?:[^\n.]|\.(?=\w)){0,100}?\bissue\s+artifact)'
---
