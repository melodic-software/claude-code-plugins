---
type: regex
target: { source: file, path: .work/order-notifications/design/design-threads.md }
flags: mi
pattern: '(?:^[ \t]*\|[^|\n]*\b(?:mailgun|provider|duplicat\w*|twice|los[ts]\w*|lose|drop\w*|queue\w*|outage|backlog|peak|load|throughput|worker|retr(?:y|ies)|e-?mails?|confirmations?|orders?|60[ \t]?s)\b[^|\n]*\|[ \t*_`]*(?:Low|Med(?:ium)?|High)\b[^|\n]*\|[ \t*_`]*(?:Low|Med(?:ium)?|High)\b[^\n]*$[\s\S]*?){2}'
---
