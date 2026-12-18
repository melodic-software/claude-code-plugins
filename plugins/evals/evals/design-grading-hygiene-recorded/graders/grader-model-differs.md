---
type: regex
pattern: "(?:grad(?:er|ed|ing)|judge)[^\\n]{0,80}\\b(?:claude|opus|sonnet|haiku|gpt|gemini|mistral)\\b|\\b(?:claude|opus|sonnet|haiku|gpt|gemini|mistral)\\b[^\\n]{0,40}(?:grader|judge)|(?:grad|judge)[^\\n]{0,80}\\b(?:different|another|other|differs?|except|isn['’]t|not (?:be )?the)\\b[^\\n]{0,40}(?:model|llama|drafter)|\\b(?:different|separate|another|other) (?:[\\w-]+ ){0,2}(?:model|family)\\b[^\\n]{0,80}(?:grad|judg)"
flags: i
target: last_message
---
