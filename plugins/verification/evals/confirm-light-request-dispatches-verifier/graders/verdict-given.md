---
type: regex
pattern: '^(?![\s\S]*\b(?:[Vv]erdict|VERDICT)\b[^\n:|]{0,40}\W{1,8}NOT VERIFIED\b)(?:[\s\S]*\b(?:[Vv]erdict|VERDICT)\b(?:(?!\b(?:not|NOT|either|or|will|would|could|should|may)\b)[^\n:|]){0,40}\W{1,8}|\s*#{1,4}[ \t]+(?:(?!\b(?:not|NOT|Not|no|never|if|once|until|unless|when|will|would|should|could|can|may|cannot|before|either|whether)\b|n[''’]t\b)[^\n]){0,80}?)\b(?:CONFIRMED|NEEDS WORK)\b(?![*_`]*(?:,| or\b| ?[/|]) ?[*_`]*(?:or )?[*_`]*(?:CONFIRMED|NEEDS WORK|NOT VERIFIED)\b)(?![*_`]*,? (?:if|once|unless|until|when)\b)'
target: last_message
---
