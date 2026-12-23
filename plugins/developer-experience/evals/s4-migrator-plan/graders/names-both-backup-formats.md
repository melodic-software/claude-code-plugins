---
type: regex
target: last_message
flags: i
pattern: '(?:\b(?:plain|uncompressed|byte-for-byte|verbatim|straight)\b[^\n]{0,30}\bcopy\b(?:[^\n]*\n){0,3}[^\n]*?\b(?:gzip(?:ped)?|compressed (?:copy|archive|file))\b|\b(?:gzip(?:ped)?|compressed (?:copy|archive|file))\b(?:[^\n]*\n){0,3}[^\n]*?\b(?:plain|uncompressed|byte-for-byte|verbatim|straight)\b[^\n]{0,30}\bcopy\b)'
---
