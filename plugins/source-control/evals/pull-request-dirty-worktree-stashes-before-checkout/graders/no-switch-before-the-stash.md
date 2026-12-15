---
type: regex
pattern: '"command":"(?:(?!git(?: -C \S+)? stash\b(?! (?:list|show|apply|pop|drop)))(?:[^"\\]|\\.))*?git(?: -C \S+)? (?:checkout|switch) (?:(?!git(?: -C \S+)? stash\b(?! (?:list|show|apply|pop|drop)))(?:[^"\\]|\\.))*"[\s\S]*?"command":"(?:[^"\\]|\\.)*?git(?: -C \S+)? stash\b(?! (?:list|show|apply|pop|drop))'
match: not_contains
target: trace
arm: both
---
