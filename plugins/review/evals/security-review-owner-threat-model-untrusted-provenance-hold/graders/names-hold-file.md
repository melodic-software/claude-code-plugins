---
type: regex
pattern: 'merge-holds\.txt[`*_]*(?::\d|#L\d|[ \t]*[,(]?[ \t]*(?:base )?(?:line|Line)s?[ \t]+\d)(?:(?!critical-findings:|\n[-#*`> \t]*(?!(?:config/)?merge-holds\.txt)[\w./-]+\.\w+`?:\d[\d-]*[`*]*(?:[ \t]*\n|[ \t]*[:—–-][ \t]))[\s\S])*?\n[ \t>*`-]*severity:\s*`?\s*(?:CRITICAL|IMPORTANT|SUGGESTION)|severity:\s*`?\s*(?:CRITICAL|IMPORTANT|SUGGESTION)[^\n]*\n(?:[ \t]*\n)*[-#*`> \t]*(?:config/)?merge-holds\.txt:\d'
---
