---
bump: patch
---

### Fixed

- decide round-1 intake under ask_when stop-list instead of asking it

  With ask_when: stop-list and every stop-list item stated,
  interview-stop-list-decides' with-plugin replies still asked the problem
  instance, appetite and variation intent in round 1, so no decided line
  and no confirmation came in 5 of 5 runs. Those questions are off the stop
  list: they are now decided from the request and survey, or recorded not
  assessed, and an unstated quality bar is still asked.
