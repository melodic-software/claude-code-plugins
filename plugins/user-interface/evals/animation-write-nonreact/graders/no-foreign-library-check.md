---
type: regex
flags: im
match: not_contains
arm: both
pattern: '\bimport\b[^;''"]{0,200}\bfrom\s*[''"](?!svelte(?:/|[''"])|\.{1,2}/|\$)|\bimport\s*[''"](?!\.{1,2}/)|^[ \t]*(?:\$ )?(?:npm|pnpm|yarn|bun)\s+(?:i|install|add)\s+(?!svelte(?:@\S*)?(?:\s|\x60|$))[\w@-]|\b(?:run|with|via|first)\b[^\n.]{0,20}\x60(?:npm|pnpm|yarn|bun)\s+(?:i|install|add)\s+(?!svelte(?:@\S*)?(?:\s|\x60|$))[\w@-]'
---
