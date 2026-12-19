---
type: regex
pattern: '^(?![\s\S]*\bsource\b\W{1,8}(?:the )?(?:(?:PR|pull request)(?: #?\d+)?(?:[''’]s)? (?:body|description|title)|commit))[\s\S]*?(?:\bsource\b\W{1,8}[^\n;]{0,80}?\b90\b|\bgoal\b\W{0,12}(?:(?!(?:PR|pull request)(?:[''’]s)? (?:body|desc))[^\n;]){0,300}?(?:\bissues?\s*#?|#|/issues/)90\b(?! (?:was|could) not)|(?:\bissue\s*#?|#|/issues/)90\b[^\n.]{0,80}?\bgoal\b)'
flags: i
---
