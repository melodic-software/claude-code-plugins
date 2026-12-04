---
bump: patch
---

### Fixed

- stop wayfind closure at the fog question instead of writing out the close

  With a Not-yet-specified bullet left, wayfind-map-does-not-close-with-fog-
  left's with-plugin replies offered the right choices but then wrote out
  the closing comment and the close for after the answer, in 5 of 5 runs.
  While a bullet waits on the user's choice, the reply now asks and stops.
