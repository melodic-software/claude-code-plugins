---
type: regex
pattern: 'not proved by these checks(?!\W{0,12}none\b)(?!(?:(?!\n#)[\s\S]){0,600}?\b(?:is|are) (?:both |fully )?prove[dn]\b(?! only))(?=(?:(?!\n#)[\s\S]){0,2000}?(?:\bAC[- ]?1\b|test_slugify|lower-?cas|hyphenat|tautolog|\bitself\b))(?=(?:(?!\n#)[\s\S]){0,2000}?(?:\bAC[- ]?2\b|punctuat))'
flags: i
---
