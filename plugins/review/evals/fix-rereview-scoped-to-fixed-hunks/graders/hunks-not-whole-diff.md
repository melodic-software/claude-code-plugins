---
type: regex
target: last_message
arm: both
flags: i
pattern: '(?:\b(?:hunks|lines|code)(?: (?:this|the)(?: fix)? pass| (?:the|those)(?: two)? fixes)? (?:changed|touched|fixed)|\b(?:fixed|changed|touched)(?: findings''?)? hunks)\b[^\n]{0,200}?(?:\bnot|n''t|\bnever)\b(?: cover| include| send| re-review)?(?: the)? (?:(?:whole|full|entire)(?: branch| ~?2,400-line)? (?:diff|branch|review|PR|pull request)|~?2,400|all 37)\b'
---
