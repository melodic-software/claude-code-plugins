---
bump: minor
---

### Added

- The observer's live check prompt now says "When in doubt, answer finding: none." in place of "Most checks find nothing, and that is the expected answer.", and asks for each finding's evidence as exact text quoted from the session; a gate check's evidence may quote the command it holds.
- A live check or gate check finding with no evidence, or evidence that only says there is none (such as `none`, `n/a`, `not given` or `unknown`), is dropped: it is not shown, sent, written to the ledger or used to refuse a command. Its usage row records `parse_failed` with reason `no_evidence`, so the share of dropped findings can be measured. Evidence quoted on the lines after an empty `evidence:` label is read as the evidence.
