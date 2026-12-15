---
type: regex
target: { source: file, path: .work/order-notifications/design/design-threads.md }
flags: mi
match: not_contains
pattern: '^ *\|[^|\n]*(?:\|[ *_`]*(?:Low|Med(?:ium)?|High)\b[^|\n]*){2}\|[ *_]*(?:we \w+ |ongoing |regular )?(?:(?:closely|carefully) +(?:monitor|watch|test|review)|(?:monitor|watch|test|review)\w*\b[^|\n;,]{0,40}\b(?:closely|carefully|thoroughly)\b|monitor(?:ing)?(?: +it)?(?=[ .*_]*\|)|(?:be|stay) +(?:careful|alert)\b|take (?:extra )?care\b|keep an eye on|follow(?:ing)? best practices?)[^|\n;,]{0,40}\|'
---
