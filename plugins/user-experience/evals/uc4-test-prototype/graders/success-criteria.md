---
type: regex
flags: i
arm: both
pattern: "\\b(?:success|successful)\\b[^\\n]{0,24}\\b(?:criteri(?:on|a)|looks like)\\b|(?<!a )\\b(?:success|successful)\\b(?:\\W{0,4}[:=]|\\W{1,4}(?:means|when|if)\\b)|\\bsucceeds? (?:when|if)\\b|(?:\\btasks?\\b[^\\n.]{0,30}|\\|\\W*)\\b(?:complete[ds]?|done|pass(?:es|ed)?) (?:when|if|once)\\b|\\bpass(?:es)?:|\\bcompletion criteri(?:on|a)\\b"
---
