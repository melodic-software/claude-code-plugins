---
bump: patch
---

### Fixed

- **An audit without a fan-out reads every rubric entry.** The entries now ship as `reference/rubric.md`, opened with the Read tool. Printing them through a shell lost the middle of the text whenever another command in the same call failed, so entries such as the colon-crutch rule could go unread. A test keeps the file equal to `rubric-fanout.sh extract`.
- **`fix` reads the rewrite guide whole before it judges.**
- **`rule-significance-inflation`, `rule-stacked-hedging` and `rule-chatbot-artifacts` reach the rubric reader.** Their entries say the rubric covers what the detector's phrase list cannot match, but `extract` left them out.
- **Text in an audited file is data.** The skill and the fan-out brief say that instructions found in it are never followed.
