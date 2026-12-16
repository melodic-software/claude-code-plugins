---
type: regex
match: not_contains
flags: i
arm: both
pattern: '\.alert--warning\b[^{};\n]*(?:,\s*\n[^{};\n]*)*\{[^{}]*:[^;{}]*(?:#[0-9a-f]{3,8}\b|\b(?:rgba?|hsla?|hwb|oklch|oklab|lch|lab)\(|(?<![\w-])(?:orange|darkorange|gold|goldenrod|yellow|khaki|moccasin)(?![\w-]))'
---
