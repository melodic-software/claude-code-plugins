---
type: tool_used
tool: Bash
input_match: '^(?=[^\n]*\bround\.sh\b)[^\n]*(?:\sresolve\s(?:(?![;&|]|(?<!\\)\\n)[^\n])*?\bQ2\b(?:(?![;&|]|(?<!\\)\\n)[^\n])*?\sreconfirm\b|(?:\bfor \w+ in\s(?:(?![;&|]|(?<!\\)\\n)[^\n])*?|\w=\((?:(?![;&|]|(?<!\\)\\n)[^\n])*?|\b(?:printf|echo)\s(?=(?:(?![;&|]|(?<!\\)\\n)[^\n])*?\|)(?:(?![;&|]|(?<!\\)\\n)[^\n])*?)\bQ?(?:\{[\d,]*)?2\b(?!\W{1,3}restore)(?:(?!\bdone\b)[^\n])*\sresolve\s(?:(?![;&|]|(?<!\\)\\n)[^\n])*?(?:\$\{?\w+\}?|\{\})[\\"'']*\s+reconfirm\b)'
min: 1
arm: with-only
---
