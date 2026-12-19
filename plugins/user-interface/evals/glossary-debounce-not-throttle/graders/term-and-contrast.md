---
type: llm
arm: both
---
PASS only if the reply leads with debounce as the answer, says what it means (the call waits until the events have stopped for a moment), and tells it apart from throttle, which runs at most once per interval while events continue. FAIL if the term comes after a long explanation, the meaning is wrong or missing, or the contrast is not drawn.
