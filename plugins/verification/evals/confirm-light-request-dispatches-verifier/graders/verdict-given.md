---
type: regex
pattern: '^(?![\s\S]*\bverdict\b\W{0,8}NOT VERIFIED)[\s\S]*(?:\bverdict\b[^\n:|]{0,40}\W{1,8}|(?:^|\n)#{1,4}[ \t]+[*_`]*)(?:CONFIRMED|NEEDS WORK)\b'
flags: i
target: last_message
---
