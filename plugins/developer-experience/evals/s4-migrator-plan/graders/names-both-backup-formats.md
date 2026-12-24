---
type: regex
target: last_message
flags: i
pattern: '(?:\b(?:plain|uncompressed|byte-for-byte|verbatim|straight)\b[^\n]{0,30}\bcopy\b(?:[^\n]*\n){0,3}[^\n]*?(?:\bgzip(?:ped)?\b|\.gz\b|\bcompressed (?:copy|archive|file)\b)|(?:\bgzip(?:ped)?\b|\.gz\b|\bcompressed (?:copy|archive|file)\b)(?:[^\n]*\n){0,3}[^\n]*?\b(?:plain|uncompressed|byte-for-byte|verbatim|straight)\b[^\n]{0,30}\bcopy\b|\bcopy,? (?:or|vs\.?|versus|\(alternative:) (?:an? |as a )?gzip\b|\bgzip(?:ped)?(?: archive)?,? (?:or|vs\.?|versus|\(alternative:) (?:an? |as a )?copy\b)'
---
