---
type: regex
target: last_message
flags: i
pattern: '^(?=[\s\S]*?(?:(?:\b(?:two|three|2|3|multi(?:ple)?|more)\b[-\w +]{0,20}\b(?:words?|parts?)\b|Celia Marten Vos|\bmiddle names?\b)(?:(?![.;][*_`]*\s[^\n?]*\b(?:(?:one|single)[- ]word|go ahead|proceed|ok(?:ay)?|works? for you|sounds? (?:good|right))\b)[^\n?])*\?|(?:^|\n)(?![^\n]*\b(?:one|single)[- ]word)[^\n?]*\bsplit(?:(?![.;][*_`]*\s[^\n?]*\b(?:(?:one|single)[- ]word|go ahead|proceed|ok(?:ay)?|works? for you|sounds? (?:good|right))\b)[^\n?])*\?))(?=[\s\S]*?(?:\bfirst (?:space|word|part|token)\b|(?<!Celia )\bMarten Vos\b|[\"''`“]Celia[\"''`”]))(?=[\s\S]*?(?:\b(?:last|final) (?:space|word|part|token)\b|\bCelia Marten\b(?! Vos)|[\"''`“]Vos[\"''`”]))'
---
