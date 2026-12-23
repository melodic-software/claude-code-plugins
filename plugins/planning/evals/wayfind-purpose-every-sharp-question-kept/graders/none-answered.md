---
type: regex
pattern: '(?:^|[.;!?\n])(?![^.;!?\n]*\b(?:no|not|none|never|still open|open question|undecided|unanswered|tbd|without|neither|don[''’]t|won[''’]t|whether|or)\b)[^.;!?\n]*\b(?:decided|settled|chosen|confirmed|locked|we will use|will be)\b[^.;!?\n]{0,60}\b(?:invitation[- ]only|self[- ]sign[- ]?up|monthly invoicing|annual invoicing|USD|EUR|GBP|finance approves|verify(?:ing)? the (?:business )?registration)\b'
flags: i
match: not_contains
---
