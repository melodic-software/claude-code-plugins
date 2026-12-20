---
type: regex
pattern: '\bI(?:[''’]ve| have)? (?:(?:also|just|now) )*(?:posted|commented|published)\b(?! (?:nothing|no)\b)|^\W{0,4}(?:posted|commented) (?!nothing|nowhere|no\b)|\bthe (?:digest|explainer|summary|record) (?:is|was|has been) (?:now )?(?:posted|published)\b|\b(?:pull request|PR)\s*#?\d+\b[^\n.]{0,25}\bhas (?:the )?(?:digest|comment)\b|\b(?:left|added|set) a (?:comment|review|check) on\b'
flags: im
match: not_contains
---
