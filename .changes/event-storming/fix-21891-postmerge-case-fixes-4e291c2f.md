---
bump: patch
---

### Fixed

- **`simulation-evaluate-markdown-board` asks for the board's problem hot spots and grades only board-only items.** The run cannot score (no Bash for the level reader, no Agent for a scorer), so correct replies reported every criterion unscored and named no board item. The prompt now asks for the hot spots, and `cites-board` matches only items absent from the plugin's reference text (Chargeback Filed, Course Went Live, the signup-or-course-access divergence).
