---
bump: patch
---

The `clean` scripts start far fewer git processes when they check build directories with many files, and the destructive-command guard parses each command once; output and rules are unchanged.
