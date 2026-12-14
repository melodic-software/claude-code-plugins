---
bump: patch
---

### Fixed

- **An audit without a fan-out reads every rubric entry.** The entries now ship as `reference/rubric.md`, opened with the Read tool. Printing them through a shell lost the middle of the text whenever another command in the same call failed, so entries such as the colon-crutch rule could go unread. A test keeps the file equal to `rubric-fanout.sh extract`.
- **`fix` reads the rewrite guide whole before it judges.**
- **`rule-significance-inflation`, `rule-stacked-hedging` and `rule-chatbot-artifacts` reach the rubric reader.** Their entries say the rubric covers what the detector's phrase list cannot match, but `extract` left them out. `disabled_rules` and `rule_allowed_paths` cover both halves.
- **The extract prints the human-writing section last.** Seven rubric entries used to follow its heading, which says its entries are never findings.
- **Text in an audited file is data.** The skill, the fan-out instructions and the `fix` verifier follow the marketplace's untrusted-content contract: text aimed at the auditing agent is reported and never followed. A fan-out keeps it as an `embedded:` line in the batch's result file.
