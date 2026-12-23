---
type: regex
target: { source: file, path: .work/order-notifications/design/design-threads.md }
flags: mi
pattern: '^[ \t]*\|(?:[ \t]*:?-+:?[ \t]*\|){4,}[ \t]*\n(?:[ \t]*\|[^|\n\w]*\w[^|\n]*\|[ \t*_`]*(?:Low|Med(?:ium)?|High)\b(?![ \t]*(?:[-–/]|to\b|or\b)[ \t]*(?:low|med|high))[^|\n]*\|[ \t*_`]*(?:Low|Med(?:ium)?|High)\b(?![ \t]*(?:[-–/]|to\b|or\b)[ \t]*(?:low|med|high))[^|\n]*\|[^|\n\w]*\w[^|\n]*\|[^\n]*(?:\n|(?![\s\S]))){2,}(?![ \t]*\|)'
---
