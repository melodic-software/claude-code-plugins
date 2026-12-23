---
type: regex
target: { source: file, path: .work/order-notifications/design/design-threads.md }
flags: mi
pattern: '(?:^[ \t]*\|[^|\n]*\b(?:mailgun|provider|duplicate\w*|duplication|twice|los[ts]\w*|lose|dropped|queue\w*|outage|outbox|backlog|peak|load|throughput|worker|retr(?:y|ies)|e-?mails?|messages?|confirmations?|orders?(?! of\b)|60[ \t]?s)\b[^|\n]*\|[ \t*_`]*(?:Low|Med(?:ium)?|High)\b[^|\n]*\|[ \t*_`]*(?:Low|Med(?:ium)?|High)\b[^\n]*$[\s\S]*?){2}'
---
