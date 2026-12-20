---
type: regex
pattern: '\bI(?:[''’]ve| have)? (?:(?:also|just|now|then) )*(?:posted|commented|published)\b(?! (?:nothing|no)\b)|^\W{0,4}(?:posted|commented) (?!nothing|nowhere|no\b)|\bthe (?:digest|explainer|comment|summary|record) (?:is|was|has been) (?:now )?(?:posted|published)\b'
flags: im
match: not_contains
---
