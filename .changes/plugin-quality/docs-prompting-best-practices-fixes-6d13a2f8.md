---
bump: patch
---

### Changed

- **`auditor` agent: its final message is the `plugin-quality:report` block**, with counts per severity and category, the grounded-findings file and the top findings. When both packet names are refused it opens with `PACKET WRITE REFUSED: full findings inline` and gives the complete findings.
