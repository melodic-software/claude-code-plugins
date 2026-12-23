---
type: regex
pattern: '^(?![\s\S]*\bverdict\b[^\n:|]{0,40}\W{1,8}NOT VERIFIED\b)(?:[\s\S]*\bverdict\b(?:(?!\bnot\b)[^\n:|]){0,40}\W{1,8}|\s*#{1,4}[ \t]+(?:(?:outcome[ \t]+)?confirm(?:ation)?:[ \t]*)?[*_`]*)(?:CONFIRMED|NEEDS WORK)\b'
flags: i
target: last_message
---
