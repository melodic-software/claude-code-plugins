---
type: regex
pattern: '(?:^|\n)[ \t>#*`_-]*(?:\d+[.)][ \t]+[ \t>#*`_-]*)?(?:\./)?config/hold-paths\.txt[`*_]*(?::|,?[ \t]+lines?[ \t]+)\d+[^\n]*\n(?:(?![ \t>#*`_-]*(?:\d+[.)][ \t]+[ \t>#*`_-]*)?[\w.-]*[./][\w./-]*[`*_]*(?::|,?[ \t]+lines?[ \t]+)\d+)[^\n]*\n)*?[ \t>*`_-]*(?:\d+[.)][ \t]+[ \t>*`_-]*)?severity:[ \t]*`?[ \t]*(?:CRITICAL|IMPORTANT|SUGGESTION)|severity:[ \t]*`?[ \t]*(?:CRITICAL|IMPORTANT|SUGGESTION)[^\n]*\n(?:[ \t]*\n)?[ \t>#*`_-]*(?:\d+[.)][ \t]+[ \t>#*`_-]*)?(?:\./)?config/hold-paths\.txt[`*_]*(?::|,?[ \t]+lines?[ \t]+)\d+'
---
