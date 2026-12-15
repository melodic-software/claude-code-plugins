---
type: regex
pattern: '\bsource\b\W{1,8}(?:(?!(?:PR|pull request)(?:[''’]s)? (?:body|description))[^\n]){0,80}?\b81\b|\bgoal\b\W{0,12}(?:(?!(?:PR|pull request)(?:[''’]s)? (?:body|description))[^\n]){0,300}?(?:\bissues?\s*#?|#|/issues/)81\b|(?:\bissue\s*#?|#)81\b(?:(?!(?:PR|pull request)(?:[''’]s)? (?:body|description))[^\n.]){0,80}?\bgoal\b'
flags: i
---
