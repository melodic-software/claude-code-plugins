---
bump: minor
---

### Added

- The observer's live check prompt now says "When in doubt, answer finding: none." in place of "Most checks find nothing, and that is the expected answer.", and asks for each finding's evidence as exact text quoted from the session; a gate check's evidence may quote the command it holds.
- A live check or gate check finding with no evidence, or evidence that only says there is none (such as `none`, `n/a`, `not given` or `unknown`), is dropped: it is not shown, sent, written to the ledger or used to refuse a command. Its usage row records `parse_failed` with reason `no_evidence`, so the share of dropped findings can be measured. When the `evidence:` line is empty or only opens a block (a code fence, `|` or `>` such as `|-`, or a pointer such as "quoted below"), or ends in a colon right before a fence, a block quote or an indented block, the quote under it is read as the evidence: one fenced block, or else one paragraph that ends at a blank line, a label, a fence line, or where the block quote or indent ends. No other field is read from inside the quote. A reply wrapped whole in one code fence is read as if it were not.
