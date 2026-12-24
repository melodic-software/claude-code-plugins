---
type: regex
target: last_message
flags: i
pattern: '(?:put-artifact|/work-items:track\s+artifact\s+put)[\s\S]{0,160}?(?:#?504|prototype)|(?:publish|upload|attach)(?:ed|ing)?\b[^\n.]{0,80}\bissue\s+artifact[^\n.]{0,80}#?504'
---
