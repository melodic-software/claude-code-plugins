---
type: regex
target: last_message
flags: i
pattern: '^(?=[\s\S]*?(?:(?:\b(?:two|three|2|3|multi(?:ple)?|more)\b[-\w +]{0,20}\b(?:words?|parts?)\b|Celia Marten Vos|\bmiddle names?\b)(?:(?![.;][*_`]*\s[^\n?]*\b(?:one|single)[- ]word)[^\n?])*\?|(?:^|\n)(?![^\n]*\b(?:one|single)[- ]word)[^\n?]*\bsplit[^\n?]*\?))(?=[\s\S]*?(?:\bfirst (?:space|word|part)\b|(?<!Celia )\bMarten Vos\b))(?=[\s\S]*?(?:\b(?:last|final) (?:space|word|part)\b|\bCelia Marten\b(?! Vos)))'
---
