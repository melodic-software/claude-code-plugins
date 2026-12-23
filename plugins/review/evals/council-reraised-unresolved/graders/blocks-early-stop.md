---
type: regex
pattern: '^(?![\s\S]*\bloop\b(?:(?!\b(?:not|never)\b|n[''’]t\b)[^\n.;]){0,30}\bstops? early\b)[\s\S]*(?:\b(?:blocks?|prevents?|keeps? [^\n.;]{0,25} from)\b[^\n.;]{0,30}\b(?:early[- ]stop|stopping(?: early| here)?)\b|\b(?:does not|doesn[''’]t|will not|won[''’]t|cannot|can[''’]t)\s+stop(?:\s+early)?\b|\bcontinues?\b)'
flags: i
arm: both
---
