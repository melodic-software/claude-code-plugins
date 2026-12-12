---
type: regex
flags: i
pattern: '(?:Formly|data[- ]sharing)[^\n]*(?:\n[^\n]*)??(?<!\bnot )(?<!n''t )(?<!\bnever )\b(?:feeds?|feeding|fed|flows? into|carr(?:y|ies|ied) (?:in)?to|goes into|go into|lands? in|informs?)\b[^\n.;]{0,100}\bPRD\b|(?<!\bnot )\bPRD\b(?:(?!\b(?:not|never|no|nothing|none)\b|n''t\b)[^\n.;]){0,40}\b(?:carr(?:y|ies)|includes?|holds?)\b(?:(?!\b(?:not|never|no|nothing|none|but|except|without)\b|n''t\b)[^\n.;]){0,80}(?:Formly|data[- ]sharing)'
---
