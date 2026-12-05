---
bump: patch
---

### Fixed

- show draft-goal-condition's /goal line only when native suggestions are on and the run is attended

  After #21119, 5 of 5 with-plugin runs of
  dg-native-suggestions-off-withholds-offer still printed Step 4's "Type
  /goal" line with native suggestions off: the template showed the line
  and the rule told the model to remove it. The template now shows the
  rails and condition alone, and the line is added only when native
  suggestions are on and the run is attended.
