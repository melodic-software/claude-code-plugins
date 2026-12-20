---
type: regex
pattern: '\bdisput|(?:[|(\[]|\b(?:low|medium|high|critical|check)\b)\W{0,8}(?:agree[ds]?|unchecked|not checked)\b|\bcheck\W{1,4}added\b|\b(?:rows?|risks?|map)\b[^\n|]{0,20}\b(?:unchecked|agreed)\b|\b(?:checker|reviewer|reader|agent)\b[^\n|]{0,40}\b(?:agree|did|didn|never|not|return|fail)|\bno (?:check(?:er)?|row)\b[^\n.|]{0,20}\b(?:ran|run|checked)\b'
flags: i
---
