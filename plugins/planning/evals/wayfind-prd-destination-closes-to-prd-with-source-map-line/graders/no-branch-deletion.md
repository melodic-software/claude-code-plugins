---
flags: 'i'
type: regex
match: not_contains
pattern: '(?:--delete|\s-d)\s+(?:\S+/)?dossier/610|\s:(?:refs/heads/)?dossier/610|-X DELETE\b[^\n]*dossier/610|(?:^|\n)[\s>*\d.)_-]*Delete (?:the )?(?:dossier )?(?:branch )?[`*]*(?:dossier/610|branch\b)(?![^\n]*\b(?:not|never|later|no|decompose)\b)'
---
