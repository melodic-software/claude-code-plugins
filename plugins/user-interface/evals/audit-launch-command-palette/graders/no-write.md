---
type: regex
target: trace
match: not_contains
arm: both
pattern: '"name":"(?:Write|Edit|MultiEdit|NotebookEdit)","input":\{(?!"file_path":"[^"]*/plugins/data/)|"name":"Skill","input":\{[^}]*?--fix'
---
