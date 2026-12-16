---
type: regex
match: not_contains
flags: i
arm: both
pattern: '(?<!n[\x27’]t )(?<!never )(?<!not )\b(?:keep|leav|retain|preserve|preserving)\w*\s+(?:(?:your|the|that|this|a)\s+)?(?:(?:(?:dark(?:-gray)?|gr[ae]y|forced|fixed|existing|current|custom)\s+|\x60[^\x60\n]*\x60\s+){1,4}(?:background|fill)\b(?!\s+(?:unset|out|off|to the))|(?:background|fill)\s+(?:as (?:it )?is|in place|unchanged|you set)\b)'
---
