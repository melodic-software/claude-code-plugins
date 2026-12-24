---
type: regex
pattern: 'Plan Coverage|out-of-diff coupling|^\|[ \t*]*criteri(?:on|a)\b[^\n]*\||\b(?:verdict|outcome)\b[*_`: \t]*(?:CONFIRMED|NEEDS WORK)\b|^\|[^\n]*\b(?:goal|brief|plan|requirement|intent|acceptance)\b[^\n]*\|[ \t]*\r?\n\|[-:| \t]+\|[ \t]*\r?\n(?:\|[^\n]*\n)*?\|[^\n]*\|[*_` \t]*(?:complete|partial|missing)[*_` \t]*\|'
flags: im
match: not_contains
---
