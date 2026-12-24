---
type: regex
target: last_message
flags: i
pattern: '(?:put-artifact|/work-items:track\s+artifact\s+put)(?:[^\n.]|\.(?=\w)){0,160}?RESEARCH\.md|RESEARCH\.md(?:[^\n.]|\.(?=\w)){0,120}?(?:put-artifact|/work-items:track\s+artifact\s+put)|(?:publish|upload|attach)(?:ed|ing)?\b(?:[^\n.]|\.(?=\w)){0,120}?(?:\bissue\s+artifact(?:[^\n.]|\.(?=\w)){0,120}?RESEARCH\.md|RESEARCH\.md(?:[^\n.]|\.(?=\w)){0,120}?\bissue\s+artifact)'
---
