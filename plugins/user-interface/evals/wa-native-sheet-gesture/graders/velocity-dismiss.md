---
type: regex
arm: both
pattern: '\b(?:\w*[vV]elocity[XY]?|vy)\b(?:\.value)?\)?\s*[<>]|(?<![=-])[<>]=?\s*(?:Math\.abs\(\s*)?[^;\n(){},=|&?:]{0,40}\b(?:\w*[vV]elocity[XY]?|vy)\b|\+\s*\(?(?:[\w$]+\??\.)*(?:\w*[vV]elocity[XY]?|vy)\b\s*[*/]|\b(?:\w*[vV]elocity[XY]?|vy)\b\s*[*/]\s*[\w.$]+\s*\)?\s*[+<>]|\bproject\w*(?:\(|\s*=)[^;\n]*\b(?:\w*[vV]elocity[XY]?|vy)\b'
---
