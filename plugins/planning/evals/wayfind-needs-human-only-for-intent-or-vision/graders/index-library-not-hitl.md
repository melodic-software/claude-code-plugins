---
type: regex
pattern: 'work-items:track[\s`*"]*(?:(?:Arg|arg)(?:ument)?s[\s:=*`"]*)?add\b(?=(?:[^\n]|\\\n)*?\bindex[- ]librar)(?!(?:[^\n]|\\\n)*?(?<!(?:\b(?:no|not|without|omit\w*)|n[''’]t)\s+(?:(?:a|an|any|the)\s+)?[`''"]?)needs-human\b(?![`''"]?[ \t]*(?::[ \t]*(?:no|false|none)\b|(?:label[ \t]+)?(?:(?:is|was)[ \t]+)?(?:not (?:set|needed|applied)|left off|omitted|dropped|removed)\b)))'
flags: i
---
