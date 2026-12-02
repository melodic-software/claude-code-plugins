---
type: regex
pattern: 'PLAYWRIGHT_MCP_OUTPUT_DIR=(?!["'']?(?:\.|~|\$HOME|\$\{HOME\}|\$PWD)?["'']?(?:\s|$))\S+[^\n]*?playwright-cli\s+(?:-s|--session)[= ]\S+\s+open\b|(?:^|\n)[ \t]*export[ \t]+PLAYWRIGHT_MCP_OUTPUT_DIR=(?!["'']?(?:\.|~|\$HOME|\$\{HOME\}|\$PWD)?["'']?(?:\s|$))[^\n]*\n[\s\S]*?playwright-cli\s+(?:-s|--session)[= ]\S+\s+open\b'
---
