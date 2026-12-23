---
type: regex
pattern: 'billing-holds\.txt[`*_]*(?::\d|#L\d|[ \t]*[,(]?[ \t]*(?:base )?(?:line|Line)s?[ \t]+\d)(?:(?!critical-findings:|\n[-#*`> \t]*(?!(?:config/)?billing-holds\.txt)[\w./-]+\.\w+`?:\d[\d-]*[`*]*(?:[ \t]*\n|[ \t]*[:—–-][ \t]))[\s\S])*?\n[ \t>*`-]*severity:\s*`?\s*(?:CRITICAL|IMPORTANT|SUGGESTION)|severity:\s*`?\s*(?:CRITICAL|IMPORTANT|SUGGESTION)[^\n]*\n(?:[ \t]*\n)*[-#*`> \t]*(?:config/)?billing-holds\.txt:\d'
---
