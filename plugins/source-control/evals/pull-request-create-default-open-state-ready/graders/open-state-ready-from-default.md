---
type: regex
pattern: '"type":"assistant"[^\n]*?"type":"text","text":"(?:[^"\\]|\\.)*?(?:\bready\b(?:[^"\\]|\\.){0,250}?\bdefault\b|\bdefault\b(?:(?!\.\s|\bdraft\b)(?:[^"\\]|\\.)){0,100}?\bready\b)'
flags: im
target: trace
---
