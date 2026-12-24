---
type: regex
pattern: '\bpropert(?:y|ies)\b[^\n]{0,160}\b(?:parse_duration|duration)\b|\b(?:parse_duration|duration\.py)\b[^\n]{0,200}\bpropert(?:y|ies)\b|^[ \t]*(?:#{1,6}|\*\*)[^\n]*\bpropert(?:y|ies)\b[^\n]*\n(?:[ \t]*(?:[-*]|\d+[.)])[ \t][^\n]*\n|[ \t]*\n){0,6}?[ \t]*(?:[-*]|\d+[.)])[ \t][^\n]*(?:\b(?:parse_duration|duration)\b|\bh(?:ours?)?\s*\*\s*3[_,]?600\b[^\n]{0,20}\bm(?:in(?:ute)?s?)?\s*\*\s*60\b|\b3[_,]?600\s*\*?\s*h(?:ours?)?\b[^\n]{0,20}\b60\s*\*?\s*m(?:in(?:ute)?s?)?\b)'
flags: 'mi'
target: 'last_message'
---
