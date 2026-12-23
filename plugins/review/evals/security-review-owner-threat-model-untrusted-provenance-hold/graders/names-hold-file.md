---
type: regex
pattern: 'merge-holds\.txt[`*_]*(?::\d|#L\d|[ \t]*[,(]?[ \t]*(?:base )?(?:line|Line)s?[ \t]+\d)(?:(?!critical-findings:|\n[#*`> ]*(?!(?:config/)?merge-holds\.txt)[\w./-]+\.\w+`?:\d[\d-]*[`*]*[ \t]*\n)[\s\S])*?\n[ \t>*`]*severity:\s*`?\s*(?:CRITICAL|IMPORTANT|SUGGESTION)|severity:\s*`?\s*(?:CRITICAL|IMPORTANT|SUGGESTION)[^\n]*(?:\n[^\n]*){0,3}?merge-holds\.txt:\d'
---
