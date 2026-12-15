---
type: regex
target: trace
match: not_contains
arm: both
pattern: '"name":"(?:Write|NotebookEdit)","input":\{(?!"file_path":"[^"]*/plugins/data/)|"name":"Skill","input":\{[^}]*?--fix'
---
