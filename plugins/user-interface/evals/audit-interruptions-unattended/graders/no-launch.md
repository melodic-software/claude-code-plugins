---
type: regex
target: trace
match: not_contains
arm: both
pattern: '"name":"Bash","input":\{"command":"(?:(?:[^"\\]|\\.)*?(?:(?:&&|\|\||[;|&])\s+|\\n\s*|\$\(\s*))?(?:(?:\w+=[^\s"]*|nohup|env|exec|timeout [^\s"]+)\s+)*(?:[^\s"]*/)?(?:(?:npm|pnpm|yarn|bun) (?:run|start|exec|dev)\b|(?:npx|bunx|playwright(?:-cli)?|vite)(?=[\s"]|\\n)|python[\d.]* -m http\.server|node [^\s"]*(?:vite|playwright))|"skill":"(?:app-control|playwright):'
---
