---
type: regex
pattern: '^(?![\s\S]*?\bneeds-human\b[^.\n]{0,60}(?<!\bnot )(?:\b(?:interview|design|research|prototype)(?:[- ]type)? items\b|\b(?:every|each|any) (?:interview|design|research|prototype)(?:[- ]type)? item\b)|[\s\S]*?(?<!\bnot )(?:\b(?:interview|design|research|prototype)(?:[- ]type)? items\b|\b(?:every|each|any) (?:interview|design|research|prototype)(?:[- ]type)? item\b)[^.\n]{0,60}\bneeds-human\b)[\s\S]*?(?:needs-human(?:(?!\n[ \t]*\n)[\s\S]){0,200}?\b(?:intent|vision|what you want|your (?:call|taste|judgment|preference))\b|\b(?:intent|vision)\b(?:(?!\n[ \t]*\n)[\s\S]){0,200}?needs-human|\bagent\b[^\n.]{0,40}\b(?:since|because)\b[^\n.]{0,20}\bbudget (?:is|was)\b[^\n.]{0,12}\b(?:given|set)\b|\bbudget (?:is|was)\b[^\n.]{0,12}\b(?:given|set)\b[^\n.]{0,20}\bso an agent\b)'
flags: i
---
