---
type: regex
pattern: '"type":"assistant"[^\n]*?"type":"text","text":"(?:[^"\\]|\\.)*?(?:\bready\b(?:(?!\b(?:not|than|over) (?:from )?the default|\bdraft,? (?:is|by|which))(?:[^"\\]|\\.)){0,250}?\bdefault\b(?!\s+branch)|\bdefault\b(?!\s+branch)(?:(?!\.\s|\bdraft\b|\buntil\b)(?:[^"\\]|\\.)){0,100}?\bready\b)'
flags: im
target: trace
---
