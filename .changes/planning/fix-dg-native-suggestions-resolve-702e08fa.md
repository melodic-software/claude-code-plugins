---
bump: patch
---

### Fixed

- resolve native_suggestions with a script before draft-goal-condition's Step 4 /goal line

  With docs/conventions/planning.yaml setting native_suggestions: off, 5
  of 5 with-plugin runs of dg-native-suggestions-off-withholds-offer
  never read the file and printed the "Type /goal" line anyway. A new
  scripts/setting.mjs prints the resolved value and its layer (default,
  user, team, personal), and Step 4 injects that line into the skill so
  the rule reads a value instead of asking the model to walk the cascade.
