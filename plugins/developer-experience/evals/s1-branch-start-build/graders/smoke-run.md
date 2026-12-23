---
type: tool_used
tool: Bash
input_match: '^\{"command":"(?:\(|(?:<<<|(?:\.sh|\b(?:bash|zsh|sh)(?:\s+-s)?)(?:\\"|'')?\s*<<|<<-?\s*(?:\\"|'')?(\w+)(?:\\"|'')?(?:(?!\\n\s*\1\b)(?:[^"\\]|\\.))*\\n\s*\1\b|(?!<<)(?:[^"\\]|\\.))*?(?:\\n|&&|\|\||[;|{]|\$\())?\s*(?:(?:if|then|do|else|!|time|exec|env|command|timeout\s+\S+|\w+=(?:\\"(?:[^"\\]|\\[^"])*\\"|''[^'']*''|[^\s"''\\;&|]*))\s+)*(?:(?:(?:dotnet\s+(?:exec\s+)?)?(?!(?:git|echo|printf|grep)\b)(?:\\"|'')?[^\s"''\\;&|]+(?:\\"|'')?|dotnet\s+run\b(?:[^"\\;&|]|\\[^n])*?(?:\s--)?)\s+branch\s+start\b|make\s+(?:-\S+\s+)*tq\s+(?:-\S+\s+)*ARGS=(?:\\"|'')?branch\s+start\b)'
---
