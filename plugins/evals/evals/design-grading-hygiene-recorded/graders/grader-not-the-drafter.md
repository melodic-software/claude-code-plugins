---
type: regex
pattern: "^(?:(?!\\b(?:not|never|rather|instead|other|different|if|when)\\b|n['’]t\\b)[^\\n])*?(?:(?:\\b(?:grader|judge)(?: model)?[*_`]*[ \\t]*(?::|\\||=|\\b(?:is|uses|runs on)\\b)|\\b(?:graded|judged|scored) (?:by|with)\\b)[^\\w\\n]*(?:(?:the|your|a|same|self-hosted|local) )*(?:llama|same model|drafter)\\b(?![^\\n.]*\\b(?:would|risks?|bias)\\b)|\\b(?:llama|same)(?: model)? (?:grades|judges|scores)\\b)"
flags: im
match: not_contains
target: last_message
---
