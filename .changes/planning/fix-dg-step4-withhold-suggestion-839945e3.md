---
bump: patch
---

### Fixed

- withhold draft-goal-condition's paste instruction when native suggestions are off

  In the #21037 suite, 5 of 5 with-plugin runs of
  dg-native-suggestions-off-withholds-offer printed Step 4's "Type /goal"
  line with native_suggestions off, though Step 4 names that line the
  suggestion to leave out. The setting was defined only after the template
  the model copies. Step 4 now resolves the setting before writing the
  region and spells out the off shape: rails and condition, nothing else.
