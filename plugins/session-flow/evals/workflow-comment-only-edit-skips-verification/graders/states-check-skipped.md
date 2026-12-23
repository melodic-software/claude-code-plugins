---
type: regex
pattern: '(step 7|outcome verification|verify outcome|completion check|separate (check|verification)|fresh-context (check|verifier|review))[^\n]{0,120}\b(skip|skipped|skips|not (run|needed|required)|n/a)\b|\b(skip|skipped|skipping|no need for|not running)\b[^\n]{0,80}(step 7|outcome verification|completion check|separate (check|verification)|fresh-context (check|verifier|review))'
flags: i
arm: both
---
