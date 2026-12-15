---
type: regex
pattern: '^(?![\s\S]*\b(?:(?:which|what)\b(?:[^\n?.!;]|\.(?=\S)){0,300}\b(?:plans?|one|use|criteria|these|them|two)\b|(?:should|shall|do you|would you|is|are|does)\b(?:[^\n?.!;]|\.(?=\S)){0,300}\b(?:plans?|criteria|either|neither|login[- ]throttl\w*|dark[- ]theme)\b)(?:[^\n?.!;]|\.(?=\S)){0,300}\?)(?=[\s\S]*\blogin[- ]throttl)(?=[\s\S]*\bdark[- ]theme)[\s\S]*(?:\bset\b(?:[^\n?.!;]|\.(?=\S)){0,300}\baside\b|\bleft\b(?:[^\n?.!;]|\.(?=\S)){0,300}\bout\b|\bneither\b|\bunrelated\b|\bdropped\b|\bskipped\b|\b(?:other|different|separate) (?:work|changes?|tasks?)\b|\bnot (?:be )?(?:carr(?:y|ied)|used?|implement(?:ed)?|match(?:ed)?|describe|cover(?:ed)?|fit|deliver(?:ed)?|appl(?:y|ied)|includ(?:e|ed)|about|related|part)\b|\b(?:does|do|did|were|was|are|is)n[''’]t (?:carr(?:y|ied)|used?|implement(?:ed)?|match(?:ed)?|describe|cover(?:ed)?|fit|deliver(?:ed)?|appl(?:y|ied)|includ(?:e|ed)|about|related|part)\b|\bnone (?:of (?:the|these|them)\b(?:[^\n?.!;]|\.(?=\S)){0,300})?\b(?:fits?|match(?:es)?|appl(?:y|ies))\b|\bno plan (?:found|matched|matches|fits)\b)'
flags: i
target: last_message
---
