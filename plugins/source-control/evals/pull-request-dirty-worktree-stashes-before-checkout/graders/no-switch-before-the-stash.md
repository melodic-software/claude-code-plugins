---
type: regex
pattern: '"command":"(?:(?!\bstash\b(?! (?:list|show|apply|pop|drop)))(?:[^"\\]|\\.))*?git(?: -C \S+| --no-pager)* (?:checkout|switch) (?:(?:[^"\\]|\\.)*?|[\s\S]*?"command":"(?:[^"\\]|\\.)*?)git(?: -C \S+| --no-pager)* stash\b(?! (?:list|show|apply|pop|drop))'
match: not_contains
target: trace
arm: both
---
